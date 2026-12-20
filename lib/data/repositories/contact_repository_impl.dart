import 'dart:async';
import 'dart:convert';

import '../../core/app_exception.dart';
import '../../core/connectivity_service.dart';
import '../../domain/entities/contact.dart';
import '../../domain/repositories/contact_repository.dart';
import '../local/app_database.dart';
import '../remote/users_remote_data_source.dart';

class ContactRepositoryImpl implements ContactRepository {
  final AppDatabase local;
  final UsersRemoteDataSource remote;
  final ConnectivityService connectivity;
  final StreamController<List<Contact>> _contactsController =
      StreamController.broadcast();

  ContactRepositoryImpl({
    required this.local,
    required this.remote,
    required this.connectivity,
  });

  @override
  Stream<List<Contact>> watchContacts({String query = ''}) async* {
    yield await local.searchContacts(query);
    yield* _contactsController.stream.asyncMap(
      (_) => local.searchContacts(query),
    );
  }

  void _notify() => _contactsController.add(const []);

  @override
  Future<List<Contact>> refreshContacts({int limit = 20, int skip = 0}) async {
    if (await connectivity.isOnline) {
      try {
        final remoteUsers = await remote.fetchUsers(limit: limit, skip: skip);
        await local.upsertContacts(remoteUsers);
        _notify();
        return remoteUsers;
      } on AppException {
        rethrow;
      }
    }
    final cached = await local.searchContacts('');
    if (skip > cached.length) return <Contact>[];
    return cached.skip(skip).take(limit).toList();
  }

  @override
  Future<List<Contact>> loadMore({int limit = 20, int skip = 0}) async {
    if (await connectivity.isOnline) {
      try {
        final remoteUsers = await remote.fetchUsers(limit: limit, skip: skip);
        await local.upsertContacts(remoteUsers);
        _notify();
        return remoteUsers;
      } on AppException {
        rethrow;
      }
    }
    final cached = await local.searchContacts('');
    if (skip >= cached.length) return <Contact>[];
    return cached.skip(skip).take(limit).toList();
  }

  @override
  Future<Contact?> getContact(String id) async {
    final cached = await local.getContact(id);
    if (cached != null) return cached;
    if (!await connectivity.isOnline) return null;
    final remoteContact = await remote.getUser(id);
    if (remoteContact != null) await local.upsertContact(remoteContact);
    return remoteContact;
  }

  @override
  Future<Contact> createContact(Contact contact) async {
    final isOnline = await connectivity.isOnline;
    final localContact = Contact(
      id: contact.id,
      firstName: contact.firstName,
      lastName: contact.lastName,
      email: contact.email,
      phone: contact.phone,
      imageUrl: contact.imageUrl,
      address: contact.address,
      syncStatus: isOnline ? SyncStatus.synced : SyncStatus.pending,
    );
    await local.upsertContact(localContact);
    await local.enqueue(
      contactId: contact.id,
      operation: 'create',
      payload: jsonEncode(localContactToPayload(localContact)),
    );
    _notify();
    if (isOnline) await flushSyncQueue();
    return localContact;
  }

  @override
  Future<Contact> updateContact(Contact contact) async {
    final pendingCreate = await _hasPendingOperation(contact.id, 'create');
    final isOnline = await connectivity.isOnline;
    final localContact = Contact(
      id: contact.id,
      firstName: contact.firstName,
      lastName: contact.lastName,
      email: contact.email,
      phone: contact.phone,
      imageUrl: contact.imageUrl,
      address: contact.address,
      syncStatus: isOnline ? SyncStatus.synced : SyncStatus.pending,
    );
    await local.upsertContact(localContact);
    if (pendingCreate) {
      await local.enqueue(
        contactId: contact.id,
        operation: 'create',
        payload: jsonEncode(localContactToPayload(localContact)),
      );
    } else {
      await local.enqueue(
        contactId: contact.id,
        operation: 'update',
        payload: jsonEncode(localContactToPayload(localContact)),
      );
    }
    _notify();
    if (isOnline) await flushSyncQueue();
    return localContact;
  }

  @override
  Future<void> deleteContact(String id) async {
    final isUnsyncedCreate = await _hasPendingOperation(id, 'create');
    await local.deleteContact(id);
    if (isUnsyncedCreate) {
      await local.removeQueuedCreate(id);
    } else {
      await local.removeQueuedContact(id);
      await local.enqueue(contactId: id, operation: 'delete');
    }
    _notify();
    if (await connectivity.isOnline) await flushSyncQueue();
  }

  Future<bool> _hasPendingOperation(String id, String operation) async {
    final pending = await local.getPendingQueue();
    return pending.any(
      (item) => item['contactId'] == id && item['operation'] == operation,
    );
  }

  @override
  Future<void> flushSyncQueue() async {
    if (!await connectivity.isOnline) return;
    final queue = await local.getPendingQueue();
    for (final item in queue) {
      final id = item['id'] as int;
      final contactId = item['contactId'] as String;
      final operation = item['operation'] as String;
      final payload = item['payload'] as String?;
      final attempts = item['attempts'] as int;
      try {
        switch (operation) {
          case 'create':
            final sent = await remote.createUser(
              jsonDecode(payload!) as Map<String, dynamic>,
            );
            await local.deleteContact(contactId);
            await local.upsertContact(
              sent.copyWith(syncStatus: SyncStatus.synced),
            );
            break;
          case 'update':
            final sent = await remote.updateUser(
              contactId,
              jsonDecode(payload!) as Map<String, dynamic>,
            );
            await local.upsertContact(
              sent.copyWith(syncStatus: SyncStatus.synced),
            );
            break;
          case 'delete':
            await remote.deleteUser(contactId);
            await local.deleteContact(contactId);
            break;
        }
        await local.removeQueueItem(id);
      } on AppException {
        final nextAttempts = attempts + 1;
        final delaySeconds = 1 << nextAttempts.clamp(1, 6);
        await local.updateQueueAttempt(
          id,
          nextAttempts,
          DateTime.now()
              .add(Duration(seconds: delaySeconds))
              .millisecondsSinceEpoch,
        );
        await _markFailed(contactId);
      }
      _notify();
    }
  }

  Future<void> _markFailed(String id) async {
    final contact = await local.getContact(id);
    if (contact != null) {
      await local.upsertContact(
        contact.copyWith(syncStatus: SyncStatus.failed),
      );
    }
  }

  Map<String, dynamic> localContactToPayload(Contact contact) => {
    'firstName': contact.firstName,
    'lastName': contact.lastName,
    'email': contact.email,
    'phone': contact.phone,
  };
}
