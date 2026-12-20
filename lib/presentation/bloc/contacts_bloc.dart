import 'dart:async';

import 'package:contacts_manager/presentation/bloc/contacts_event.dart';
import 'package:contacts_manager/presentation/bloc/contacts_state.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/contact.dart';
import '../../domain/repositories/contact_repository.dart';

class ContactsBloc extends Bloc<ContactsEvent, ContactsState> {
  final ContactRepository repository;
  StreamSubscription<List<Contact>>? _watchSubscription;
  int _loadedCount = 0;
  int _searchSequence = 0;

  ContactsBloc(this.repository) : super(const ContactsState()) {
    on<ContactsLoadRequested>(_onLoad);
    on<ContactsRefreshRequested>(_onRefresh);
    on<ContactsLoadMoreRequested>(_onLoadMore);
    on<ContactsSearchRequested>(_onSearch);
    on<ContactsDeleted>(_onDelete);
    on<ContactsLocalContactsChanged>(_onLocalContactsChanged);

    var isInitialSnapshot = true;
    _watchSubscription = repository.watchContacts().listen((contacts) {
      if (isInitialSnapshot) {
        isInitialSnapshot = false;
        return;
      }
      add(ContactsLocalContactsChanged(contacts));
    });
  }

  Future<void> _onLoad(
    ContactsLoadRequested event,
    Emitter<ContactsState> emit,
  ) async {
    emit(state.copyWith(isLoading: state.contacts.isEmpty, error: null));
    try {
      if (state.query.isNotEmpty) {
        final contacts = await repository
            .watchContacts(query: state.query)
            .first;
        _loadedCount = contacts.length;
        emit(
          state.copyWith(
            contacts: contacts,
            isLoading: false,
            hasMore: false,
            error: null,
          ),
        );
        return;
      }
      final page = await repository.refreshContacts(limit: 20, skip: 0);
      _loadedCount = page.length;
      final contacts = await _includeUnsynced(page);
      emit(
        state.copyWith(
          contacts: contacts,
          isLoading: false,
          hasMore: page.length >= 20,
          error: null,
        ),
      );
    } catch (error) {
      emit(state.copyWith(isLoading: false, error: error.toString()));
    }
  }

  Future<void> _onRefresh(
    ContactsRefreshRequested event,
    Emitter<ContactsState> emit,
  ) async {
    emit(state.copyWith(isRefreshing: true, error: null));
    try {
      if (state.query.isNotEmpty) {
        final contacts = await repository
            .watchContacts(query: state.query)
            .first;
        _loadedCount = contacts.length;
        emit(
          state.copyWith(
            contacts: contacts,
            isRefreshing: false,
            hasMore: false,
            error: null,
          ),
        );
        return;
      }
      final page = await repository.refreshContacts(limit: 20, skip: 0);
      _loadedCount = page.length;
      final contacts = await _includeUnsynced(page);
      emit(
        state.copyWith(
          contacts: contacts,
          isRefreshing: false,
          hasMore: page.length >= 20,
          error: null,
        ),
      );
    } catch (error) {
      emit(state.copyWith(isRefreshing: false, error: error.toString()));
    }
  }

  Future<void> _onLoadMore(
    ContactsLoadMoreRequested event,
    Emitter<ContactsState> emit,
  ) async {
    if (state.isLoadingMore ||
        state.isLoading ||
        state.isRefreshing ||
        !state.hasMore ||
        state.query.isNotEmpty ||
        (state.loadMoreError != null && !event.retry)) {
      return;
    }
    emit(state.copyWith(isLoadingMore: true, loadMoreError: null));
    try {
      final contacts = await repository.loadMore(limit: 20, skip: _loadedCount);
      _loadedCount += contacts.length;
      final existingIds = state.contacts.map((contact) => contact.id).toSet();
      final newContacts = contacts
          .where((contact) => !existingIds.contains(contact.id))
          .toList();
      emit(
        state.copyWith(
          contacts: [...state.contacts, ...newContacts],
          isLoadingMore: false,
          hasMore: contacts.length >= 20,
          loadMoreError: null,
        ),
      );
    } catch (error) {
      emit(
        state.copyWith(isLoadingMore: false, loadMoreError: error.toString()),
      );
    }
  }

  Future<void> _onSearch(
    ContactsSearchRequested event,
    Emitter<ContactsState> emit,
  ) async {
    final sequence = ++_searchSequence;
    emit(state.copyWith(query: event.query, error: null));
    await Future<void>.delayed(const Duration(milliseconds: 350));
    if (emit.isDone || sequence != _searchSequence) return;
    emit(state.copyWith(query: event.query, isLoading: true, error: null));
    try {
      final page = event.query.trim().isEmpty
          ? await repository.refreshContacts(limit: 20, skip: 0)
          : await repository.watchContacts(query: event.query).first;
      final contacts = event.query.trim().isEmpty
          ? await _includeUnsynced(page)
          : page;
      if (!emit.isDone && sequence == _searchSequence) {
        _loadedCount = page.length;
        emit(
          state.copyWith(
            contacts: contacts,
            isLoading: false,
            hasMore: event.query.trim().isEmpty && page.length >= 20,
            error: null,
          ),
        );
      }
    } catch (error) {
      if (!emit.isDone && sequence == _searchSequence) {
        emit(state.copyWith(isLoading: false, error: error.toString()));
      }
    }
  }

  Future<void> _onDelete(
    ContactsDeleted event,
    Emitter<ContactsState> emit,
  ) async {
    final optimistic = state.contacts
        .where((contact) => contact.id != event.id)
        .toList();
    emit(state.copyWith(contacts: optimistic));
    await repository.deleteContact(event.id);
  }

  Future<void> _onLocalContactsChanged(
    ContactsLocalContactsChanged event,
    Emitter<ContactsState> emit,
  ) async {
    final contactsById = {
      for (final contact in event.contacts) contact.id: contact,
    };
    final visibleIds = state.contacts.map((contact) => contact.id).toSet();
    final updated = state.contacts
        .where((contact) => contactsById.containsKey(contact.id))
        .map((contact) => contactsById[contact.id]!)
        .toList();
    final deletedServerContacts = state.contacts
        .where(
          (contact) =>
              !contactsById.containsKey(contact.id) &&
              contact.syncStatus == SyncStatus.synced,
        )
        .length;
    _loadedCount = _loadedCount > deletedServerContacts
        ? _loadedCount - deletedServerContacts
        : 0;
    final additions = event.contacts.where(
      (contact) =>
          !visibleIds.contains(contact.id) &&
          contact.syncStatus != SyncStatus.synced,
    );
    final failedSyncCount = await repository.failedSyncCount();
    if (!emit.isDone) {
      emit(
        state.copyWith(
          contacts: [...updated, ...additions],
          failedSyncCount: failedSyncCount,
        ),
      );
    }
  }

  Future<List<Contact>> _includeUnsynced(List<Contact> page) async {
    final localContacts = await repository.watchContacts().first;
    final pageIds = page.map((contact) => contact.id).toSet();
    final unsynced = localContacts.where(
      (contact) =>
          contact.syncStatus != SyncStatus.synced &&
          !pageIds.contains(contact.id),
    );
    return [...unsynced, ...page];
  }

  @override
  Future<void> close() {
    _watchSubscription?.cancel();
    return super.close();
  }
}
