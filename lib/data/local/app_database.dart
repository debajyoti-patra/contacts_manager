import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import '../../domain/entities/contact.dart';
import '../models/contact_model.dart';

class AppDatabase {
  static const _databaseName = 'contacts_manager.db';
  static const _databaseVersion = 1;
  Database? _database;

  Future<Database> get database async {
    _database ??= await _open();
    return _database!;
  }

  Future<Database> _open() async {
    final path = join(await getDatabasesPath(), _databaseName);
    return openDatabase(
      path,
      version: _databaseVersion,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE contacts (
            id TEXT PRIMARY KEY,
            firstName TEXT NOT NULL,
            lastName TEXT NOT NULL,
            email TEXT NOT NULL,
            phone TEXT NOT NULL,
            imageUrl TEXT NOT NULL,
            address TEXT NOT NULL,
            syncStatus TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE sync_queue (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            contactId TEXT NOT NULL,
            operation TEXT NOT NULL,
            payload TEXT,
            attempts INTEGER NOT NULL DEFAULT 0,
            nextRetryAt INTEGER NOT NULL DEFAULT 0,
            createdAt INTEGER NOT NULL
          )
        ''');
        await db.execute(
          'CREATE INDEX idx_contacts_name ON contacts(firstName, lastName)',
        );
      },
    );
  }

  Future<void> upsertContacts(List<ContactModel> contacts) async {
    final db = await database;
    await db.transaction((txn) async {
      for (final contact in contacts) {
        final existing = await txn.query(
          'contacts',
          where: 'id = ?',
          whereArgs: [contact.id],
          limit: 1,
        );
        if (existing.isNotEmpty &&
            existing.first['syncStatus'] != SyncStatus.synced.name) {
          continue;
        }
        await txn.insert(
          'contacts',
          _contactMap(contact),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  Future<void> upsertContact(Contact contact) async {
    final db = await database;
    await db.insert(
      'contacts',
      _contactMap(contact),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> upsertContactAndQueue(
    Contact contact, {
    required String operation,
    required String payload,
  }) async {
    final db = await database;
    await db.transaction((txn) async {
      final queued = await txn.query(
        'sync_queue',
        columns: ['operation'],
        where: 'contactId = ?',
        whereArgs: [contact.id],
      );
      final isQueuedCreate = queued.any(
        (item) => item['operation'] == 'create',
      );
      final queuedOperation = operation == 'update' && isQueuedCreate
          ? 'create'
          : operation;

      await txn.insert(
        'contacts',
        _contactMap(contact),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await txn.delete(
        'sync_queue',
        where: 'contactId = ?',
        whereArgs: [contact.id],
      );
      await txn.insert('sync_queue', {
        'contactId': contact.id,
        'operation': queuedOperation,
        'payload': payload,
        'attempts': 0,
        'nextRetryAt': 0,
        'createdAt': DateTime.now().millisecondsSinceEpoch,
      });
    });
  }

  Future<void> deleteContactAndQueue(String contactId) async {
    final db = await database;
    await db.transaction((txn) async {
      final queued = await txn.query(
        'sync_queue',
        columns: ['operation'],
        where: 'contactId = ?',
        whereArgs: [contactId],
      );
      final isQueuedCreate = queued.any(
        (item) => item['operation'] == 'create',
      );

      await txn.delete('contacts', where: 'id = ?', whereArgs: [contactId]);
      await txn.delete(
        'sync_queue',
        where: 'contactId = ?',
        whereArgs: [contactId],
      );
      if (!isQueuedCreate) {
        await txn.insert('sync_queue', {
          'contactId': contactId,
          'operation': 'delete',
          'payload': null,
          'attempts': 0,
          'nextRetryAt': 0,
          'createdAt': DateTime.now().millisecondsSinceEpoch,
        });
      }
    });
  }

  Future<void> deleteContact(String id) async {
    final db = await database;
    await db.delete('contacts', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<ContactModel>> searchContacts(String query) async {
    final db = await database;
    final term = '%${query.trim().toLowerCase()}%';
    final rows = query.trim().isEmpty
        ? await db.query('contacts', orderBy: 'firstName COLLATE NOCASE')
        : await db.query(
            'contacts',
            where: 'LOWER(firstName || \' \' || lastName) LIKE ? OR LOWER(email) LIKE ?',
            whereArgs: [term, term],
            orderBy: 'firstName COLLATE NOCASE',
          );
    return rows.map(_contactFromMap).toList();
  }

  Future<List<ContactModel>> getContactsPage({
    required int limit,
    required int offset,
  }) async {
    final db = await database;
    final rows = await db.query(
      'contacts',
      orderBy: 'firstName COLLATE NOCASE, lastName COLLATE NOCASE, id',
      limit: limit,
      offset: offset,
    );
    return rows.map(_contactFromMap).toList();
  }

  Future<ContactModel?> getContact(String id) async {
    final db = await database;
    final rows = await db.query(
      'contacts',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : _contactFromMap(rows.first);
  }

  Future<List<Map<String, Object?>>> getPendingQueue() async {
    final db = await database;
    final now = DateTime.now().millisecondsSinceEpoch;
    return db.query(
      'sync_queue',
      where: 'nextRetryAt <= ?',
      whereArgs: [now],
      orderBy: 'createdAt ASC, id ASC',
    );
  }

  Future<int?> getNextRetryAt() async {
    final db = await database;
    final rows = await db.rawQuery(
      'SELECT MIN(nextRetryAt) AS nextRetryAt FROM sync_queue WHERE attempts > 0',
    );
    return rows.first['nextRetryAt'] as int?;
  }

  Future<int> failedSyncCount() async {
    final db = await database;
    return Sqflite.firstIntValue(
          await db.rawQuery(
            'SELECT COUNT(*) FROM sync_queue WHERE attempts > 0',
          ),
        ) ??
        0;
  }

  Future<void> updateQueueAttempt(int id, int attempts, int nextRetryAt) async {
    final db = await database;
    await db.update(
      'sync_queue',
      {'attempts': attempts, 'nextRetryAt': nextRetryAt},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> removeQueueItem(int id) async {
    final db = await database;
    await db.delete('sync_queue', where: 'id = ?', whereArgs: [id]);
  }

  Future<int> pendingQueueCount() async {
    final db = await database;
    return Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM sync_queue'),
        ) ??
        0;
  }

  Map<String, Object?> _contactMap(Contact contact) => {
    'id': contact.id,
    'firstName': contact.firstName,
    'lastName': contact.lastName,
    'email': contact.email,
    'phone': contact.phone,
    'imageUrl': contact.imageUrl,
    'address': contact.address,
    'syncStatus': contact.syncStatus.name,
  };

  ContactModel _contactFromMap(Map<String, Object?> map) {
    return ContactModel(
      id: map['id'] as String,
      firstName: map['firstName'] as String,
      lastName: map['lastName'] as String,
      email: map['email'] as String,
      phone: map['phone'] as String,
      imageUrl: map['imageUrl'] as String,
      address: map['address'] as String,
      syncStatus: SyncStatus.values.firstWhere(
        (status) => status.name == map['syncStatus'],
        orElse: () => SyncStatus.synced,
      ),
    );
  }
}
