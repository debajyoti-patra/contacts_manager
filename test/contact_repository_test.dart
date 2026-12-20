import 'package:contacts_manager/core/app_exception.dart';
import 'package:contacts_manager/core/connectivity_service.dart';
import 'package:contacts_manager/data/local/app_database.dart';
import 'package:contacts_manager/data/models/contact_model.dart';
import 'package:contacts_manager/data/remote/users_remote_data_source.dart';
import 'package:contacts_manager/data/repositories/contact_repository_impl.dart';
import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockAppDatabase extends Mock implements AppDatabase {}

class MockRemote extends Mock implements UsersRemoteDataSource {}

class MockConnectivity extends Mock implements ConnectivityService {}

void main() {
  late MockAppDatabase local;
  late MockRemote remote;
  late MockConnectivity connectivity;
  late ContactRepositoryImpl repository;

  setUpAll(() {
    registerFallbackValue(
      const Contact(
        id: 'fallback',
        firstName: '',
        lastName: '',
        email: '',
        phone: '',
      ),
    );
  });

  setUp(() {
    local = MockAppDatabase();
    remote = MockRemote();
    connectivity = MockConnectivity();
    repository = ContactRepositoryImpl(
      local: local,
      remote: remote,
      connectivity: connectivity,
    );
  });

  test('create stores locally and queues when offline', () async {
    when(() => connectivity.isOnline).thenAnswer((_) async => false);
    when(
      () => local.upsertContactAndQueue(
        any(),
        operation: any(named: 'operation'),
        payload: any(named: 'payload'),
      ),
    ).thenAnswer((_) async {});
    when(() => local.getContact('local-1')).thenAnswer(
      (_) async => const ContactModel(
        id: 'local-1',
        firstName: 'Ada',
        lastName: 'Lovelace',
        email: 'ada@example.com',
        phone: '123456789',
        syncStatus: SyncStatus.pending,
      ),
    );
    const contact = Contact(
      id: 'local-1',
      firstName: 'Ada',
      lastName: 'Lovelace',
      email: 'ada@example.com',
      phone: '123456789',
    );

    final result = await repository.createContact(contact);

    expect(result.syncStatus, SyncStatus.pending);
    verify(
      () => local.upsertContactAndQueue(
        any(that: predicate<Contact>((contact) => contact.id == 'local-1')),
        operation: 'create',
        payload: any(named: 'payload'),
      ),
    ).called(1);
  });

  test('sync failure increments attempts and marks contact failed', () async {
    when(() => connectivity.isOnline).thenAnswer((_) async => true);
    when(() => local.getNextRetryAt()).thenAnswer((_) async => null);
    when(() => local.getPendingQueue()).thenAnswer(
      (_) async => [
        {
          'id': 7,
          'contactId': '1',
          'operation': 'update',
          'payload': '{"firstName":"Ada"}',
          'attempts': 1,
        },
      ],
    );
    when(() => remote.updateUser(any(), any()))
        .thenThrow(const AppException('Request failed'));
    when(() => local.updateQueueAttempt(any(), any(), any()))
        .thenAnswer((_) async {});
    when(() => local.getContact(any())).thenAnswer(
      (_) async => const ContactModel(
        id: '1',
        firstName: 'Ada',
        lastName: '',
        email: '',
        phone: '',
      ),
    );
    when(() => local.upsertContact(any())).thenAnswer((_) async {});

    await repository.flushSyncQueue();

    verify(() => local.updateQueueAttempt(any(), 2, any())).called(1);
    verify(
      () => local.upsertContact(
        any(
          that: predicate<Contact>(
            (contact) => contact.syncStatus == SyncStatus.failed,
          ),
        ),
      ),
    ).called(1);
  });

  test(
    'offline search reads matching contacts from the local database',
    () async {
      when(() => connectivity.isOnline).thenAnswer((_) async => false);
      when(() => local.searchContacts('ada')).thenAnswer(
        (_) async => const [
          ContactModel(
            id: '1',
            firstName: 'Ada',
            lastName: 'Lovelace',
            email: 'ada@example.com',
            phone: '',
          ),
        ],
      );

      final results = await repository.watchContacts(query: 'ada').first;

      expect(results, hasLength(1));
      expect(results.first.fullName, 'Ada Lovelace');
      verify(() => local.searchContacts('ada')).called(1);
    },
  );

  test(
    'delete removes locally and queues server reconciliation offline',
    () async {
      when(() => connectivity.isOnline).thenAnswer((_) async => false);
      when(() => local.deleteContactAndQueue('1')).thenAnswer((_) async {});

      await repository.deleteContact('1');

      verify(() => local.deleteContactAndQueue('1')).called(1);
      verifyNever(() => remote.deleteUser(any()));
    },
  );

  test('online page results are read back from local storage', () async {
    const networkContact = ContactModel(
      id: '1',
      firstName: 'Network value',
      lastName: '',
      email: '',
      phone: '',
    );
    const localContact = ContactModel(
      id: '1',
      firstName: 'Local value',
      lastName: '',
      email: '',
      phone: '',
      syncStatus: SyncStatus.pending,
    );
    when(() => connectivity.isOnline).thenAnswer((_) async => true);
    when(() => remote.fetchUsers(limit: 20, skip: 0))
        .thenAnswer((_) async => [networkContact]);
    when(() => local.upsertContacts(any())).thenAnswer((_) async {});
    when(() => local.getContact('1')).thenAnswer((_) async => localContact);

    final page = await repository.refreshContacts();

    expect(page.single.firstName, 'Local value');
    expect(page.single.syncStatus, SyncStatus.pending);
    verify(() => local.getContact('1')).called(1);
  });

  test('edit is saved atomically with an update operation', () async {
    const existing = Contact(
      id: 'local-1',
      firstName: 'Ada',
      lastName: '',
      email: '',
      phone: '',
    );
    const edited = ContactModel(
      id: 'local-1',
      firstName: 'Ada Byron',
      lastName: '',
      email: '',
      phone: '',
      syncStatus: SyncStatus.pending,
    );
    when(() => connectivity.isOnline).thenAnswer((_) async => false);
    when(
      () => local.upsertContactAndQueue(
        any(),
        operation: any(named: 'operation'),
        payload: any(named: 'payload'),
      ),
    ).thenAnswer((_) async {});
    when(() => local.getContact('local-1')).thenAnswer((_) async => edited);

    final result = await repository.updateContact(
      existing.copyWith(firstName: 'Ada Byron'),
    );

    expect(result.firstName, 'Ada Byron');
    verify(
      () => local.upsertContactAndQueue(
        any(that: predicate<Contact>((contact) => contact.id == 'local-1')),
        operation: 'update',
        payload: any(named: 'payload'),
      ),
    ).called(1);
  });
}
