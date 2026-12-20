import 'dart:async';

import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/domain/repositories/contact_repository.dart';
import 'package:contacts_manager/presentation/bloc/contacts_bloc.dart';
import 'package:contacts_manager/presentation/bloc/contacts_event.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeContactRepository implements ContactRepository {
  final List<String> searchedQueries = [];
  final Map<String, Completer<List<Contact>>> searchResponses = {};
  List<Contact> firstPage = [];
  List<Contact> nextPage = [];
  bool failNextPage = false;
  int loadMoreCalls = 0;

  @override
  Stream<List<Contact>> watchContacts({String query = ''}) {
    if (query.isEmpty) return Stream.value(const []);
    searchedQueries.add(query);
    final response = Completer<List<Contact>>();
    searchResponses[query] = response;
    return Stream.fromFuture(response.future);
  }

  @override
  Future<List<Contact>> refreshContacts({int limit = 20, int skip = 0}) async =>
      firstPage;

  @override
  Future<List<Contact>> loadMore({int limit = 20, int skip = 0}) async {
    loadMoreCalls++;
    if (failNextPage) throw Exception('Connection lost');
    return nextPage;
  }

  @override
  Future<int> failedSyncCount() async => 0;

  @override
  Future<Contact?> getContact(String id) async => null;

  @override
  Future<Contact> createContact(Contact contact) async => contact;

  @override
  Future<Contact> updateContact(Contact contact) async => contact;

  @override
  Future<void> deleteContact(String id) async {}

  @override
  Future<void> flushSyncQueue() async {}
}

void main() {
  test('empty offline first load completes without an error', () async {
    final repository = _FakeContactRepository();
    final bloc = ContactsBloc(repository);
    addTearDown(bloc.close);

    bloc.add(ContactsLoadRequested());
    final state = await bloc.stream.firstWhere(
      (state) => !state.isLoading && state.contacts.isEmpty,
    );

    expect(state.error, isNull);
    expect(repository.firstPage, isEmpty);
  });

  test('debounces search and ignores an older in-flight response', () async {
    final repository = _FakeContactRepository();
    final bloc = ContactsBloc(repository);
    addTearDown(bloc.close);
    final emittedContacts = <List<Contact>>[];
    final subscription = bloc.stream.listen(
      (state) => emittedContacts.add(state.contacts),
    );
    addTearDown(subscription.cancel);

    bloc
      ..add(const ContactsSearchRequested('a'))
      ..add(const ContactsSearchRequested('ada'));
    await Future<void>.delayed(const Duration(milliseconds: 400));
    expect(repository.searchedQueries, ['ada']);
    repository.searchResponses['ada']!.complete([
      const Contact(
        id: 'ada',
        firstName: 'Ada',
        lastName: '',
        email: '',
        phone: '',
      ),
    ]);
    await bloc.stream.firstWhere((state) => state.contacts.length == 1);

    bloc.add(const ContactsSearchRequested('old'));
    await Future<void>.delayed(const Duration(milliseconds: 400));
    bloc.add(const ContactsSearchRequested('new'));
    await Future<void>.delayed(const Duration(milliseconds: 400));
    repository.searchResponses['old']!.complete([
      const Contact(
        id: 'old',
        firstName: 'Old result',
        lastName: '',
        email: '',
        phone: '',
      ),
    ]);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(bloc.state.contacts.map((contact) => contact.id), ['ada']);

    repository.searchResponses['new']!.complete([
      const Contact(
        id: 'new',
        firstName: 'New result',
        lastName: '',
        email: '',
        phone: '',
      ),
    ]);
    await bloc.stream.firstWhere(
      (state) => state.contacts.any((contact) => contact.id == 'new'),
    );
    expect(
      emittedContacts
          .expand((contacts) => contacts)
          .any((contact) => contact.id == 'old'),
      isFalse,
    );
  });

  test(
    'pagination failure stays visible and retries only on user action',
    () async {
      final repository = _FakeContactRepository()
        ..firstPage = List.generate(
          20,
          (index) => Contact(
            id: '$index',
            firstName: 'Contact $index',
            lastName: '',
            email: '',
            phone: '',
          ),
        )
        ..failNextPage = true;
      final bloc = ContactsBloc(repository);
      addTearDown(bloc.close);

      bloc.add(ContactsLoadRequested());
      await bloc.stream.firstWhere((state) => state.contacts.length == 20);
      bloc.add(ContactsLoadMoreRequested());
      final failed = await bloc.stream.firstWhere(
        (state) => state.loadMoreError != null,
      );
      expect(failed.contacts, hasLength(20));

      bloc.add(ContactsLoadMoreRequested());
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(repository.loadMoreCalls, 1);

      repository
        ..failNextPage = false
        ..nextPage = [
          const Contact(
            id: 'next',
            firstName: 'Next',
            lastName: '',
            email: '',
            phone: '',
          ),
        ];
      bloc.add(const ContactsLoadMoreRequested(retry: true));
      final recovered = await bloc.stream.firstWhere(
        (state) => state.contacts.length == 21,
      );
      expect(recovered.loadMoreError, isNull);
    },
  );
}
