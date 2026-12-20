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
  Timer? _retryTimer;
  bool _isFlushing = false;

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
        return await _readFetchedContacts(remoteUsers);
      } on AppException {
        final cached = await local.getContactsPage(limit: limit, offset: skip);
        if (cached.isEmpty) rethrow;
        return cached;
      }
    }
    return local.getContactsPage(limit: limit, offset: skip);
  }

  @override
  Future<List<Contact>> loadMore({int limit = 20, int skip = 0}) async {
    if (await connectivity.isOnline) {
      try {
        final remoteUsers = await remote.fetchUsers(limit: limit, skip: skip);
        await local.upsertContacts(remoteUsers);
        return await _readFetchedContacts(remoteUsers);
      } on AppException {
        final cached = await local.getContactsPage(limit: limit, offset: skip);
        if (cached.isEmpty) rethrow;
        return cached;
      }
    }
    return local.getContactsPage(limit: limit, offset: skip);
  }

  Future<List<Contact>> _readFetchedContacts(List<Contact> fetched) async {
    final contacts = <Contact>[];
    for (final item in fetched) {
      final contact = await local.getContact(item.id);
      if (contact != null) contacts.add(contact);
    }
    return contacts;
  }

  @override
  Future<Contact?> getContact(String id) async {
    final cached = await local.getContact(id);
    if (cached != null) return cached;
    if (!await connectivity.isOnline) return null;
    final remoteContact = await remote.getUser(id);
    if (remoteContact == null) return null;
    await local.upsertContact(remoteContact);
    return local.getContact(id);
  }

  @override
  Future<int> failedSyncCount() => local.failedSyncCount();

  @override
  Future<Contact> createContact(Contact contact) async {
    final localContact = contact.copyWith(syncStatus: SyncStatus.pending);
    await local.upsertContactAndQueue(
      localContact,
      operation: 'create',
      payload: jsonEncode(localContactToPayload(localContact)),
    );
    _notify();
    if (await connectivity.isOnline) await flushSyncQueue();
    return await local.getContact(contact.id) ?? localContact;
  }

  @override
  Future<Contact> updateContact(Contact contact) async {
    final localContact = contact.copyWith(syncStatus: SyncStatus.pending);
    await local.upsertContactAndQueue(
      localContact,
      operation: 'update',
      payload: jsonEncode(localContactToPayload(localContact)),
    );
    _notify();
    if (await connectivity.isOnline) await flushSyncQueue();
    return await local.getContact(contact.id) ?? localContact;
  }

  @override
  Future<void> deleteContact(String id) async {
    await local.deleteContactAndQueue(id);
    _notify();
    if (await connectivity.isOnline) unawaited(flushSyncQueue());
  }

  @override
  Future<void> flushSyncQueue() async {
    if (_isFlushing || !await connectivity.isOnline) return;
    _isFlushing = true;
    try {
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
              await remote.createUser(
                jsonDecode(payload!) as Map<String, dynamic>,
              );
              final current = await local.getContact(contactId);
              if (current != null) {
                await local.upsertContact(
                  current.copyWith(syncStatus: SyncStatus.synced),
                );
              }
              break;
            case 'update':
              await remote.updateUser(
                contactId,
                jsonDecode(payload!) as Map<String, dynamic>,
              );
              final current = await local.getContact(contactId);
              if (current != null) {
                await local.upsertContact(
                  current.copyWith(syncStatus: SyncStatus.synced),
                );
              }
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
    } finally {
      _isFlushing = false;
      _scheduleRetry();
    }
  }

  void _scheduleRetry() {
    _retryTimer?.cancel();
    unawaited(_scheduleNextRetry());
  }

  Future<void> _scheduleNextRetry() async {
    if (!await connectivity.isOnline) return;
    final nextRetryAt = await local.getNextRetryAt();
    if (nextRetryAt == null) return;
    final delay = nextRetryAt - DateTime.now().millisecondsSinceEpoch;
    _retryTimer = Timer(
      Duration(milliseconds: delay > 0 ? delay : 0),
      () => unawaited(flushSyncQueue()),
    );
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
