import 'dart:async';

import 'package:contacts_manager/presentation/bloc/contacts_event.dart';
import 'package:contacts_manager/presentation/bloc/contacts_state.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/contact.dart';
import '../../domain/repositories/contact_repository.dart';

class ContactsBloc extends Bloc<ContactsEvent, ContactsState> {
  final ContactRepository repository;
  StreamSubscription<List<Contact>>? _watchSubscription;
  Timer? _debounce;
  int _loadedCount = 0;

  ContactsBloc(this.repository) : super(const ContactsState()) {
    on<ContactsLoadRequested>(_onLoad);
    on<ContactsRefreshRequested>(_onRefresh);
    on<ContactsLoadMoreRequested>(_onLoadMore);
    on<ContactsSearchRequested>(_onSearch);
    on<ContactsDeleted>(_onDelete);
    on<ContactsLocalContactsChanged>(_onLocalContactsChanged);

    _watchSubscription = repository.watchContacts().listen((contacts) {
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
      final contacts = await repository.refreshContacts(limit: 20, skip: 0);
      _loadedCount = contacts.length;
      emit(
        state.copyWith(
          contacts: contacts,
          isLoading: false,
          hasMore: contacts.length >= 20,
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
      final contacts = await repository.refreshContacts(limit: 20, skip: 0);
      _loadedCount = contacts.length;
      emit(
        state.copyWith(
          contacts: contacts,
          isRefreshing: false,
          hasMore: contacts.length >= 20,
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
        state.query.isNotEmpty) {
      return;
    }
    emit(state.copyWith(isLoadingMore: true));
    try {
      final contacts = await repository.loadMore(limit: 20, skip: _loadedCount);
      _loadedCount += contacts.length;
      emit(
        state.copyWith(
          contacts: [...state.contacts, ...contacts],
          isLoadingMore: false,
          hasMore: contacts.length >= 20,
          error: null,
        ),
      );
    } catch (error) {
      emit(state.copyWith(isLoadingMore: false, error: error.toString()));
    }
  }

  Future<void> _onSearch(
    ContactsSearchRequested event,
    Emitter<ContactsState> emit,
  ) async {
    _debounce?.cancel();
    emit(state.copyWith(query: event.query, error: null));
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      emit(state.copyWith(query: event.query, isLoading: true, error: null));
      try {
        final contacts = event.query.trim().isEmpty
            ? await repository.refreshContacts(limit: 20, skip: 0)
            : await repository.watchContacts(query: event.query).first;
        if (!emit.isDone && event.query == state.query) {
          _loadedCount = contacts.length;
          emit(
            state.copyWith(
              contacts: contacts,
              isLoading: false,
              hasMore: event.query.trim().isEmpty && contacts.length >= 20,
              error: null,
            ),
          );
        }
      } catch (error) {
        if (!emit.isDone && event.query == state.query) {
          emit(state.copyWith(isLoading: false, error: error.toString()));
        }
      }
    });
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

  void _onLocalContactsChanged(
    ContactsLocalContactsChanged event,
    Emitter<ContactsState> emit,
  ) {
    if (state.contacts.isEmpty) return;
    final contactsById = {
      for (final contact in event.contacts) contact.id: contact,
    };
    final hasDeletedContact = state.contacts.any(
      (contact) => !contactsById.containsKey(contact.id),
    );
    if (hasDeletedContact) {
      final updated = state.contacts
          .where((contact) => contactsById.containsKey(contact.id))
          .map((contact) => contactsById[contact.id]!)
          .toList();
      _loadedCount = updated.length;
      emit(state.copyWith(contacts: updated));
      return;
    }
    add(ContactsLoadRequested());
  }

  @override
  Future<void> close() {
    _debounce?.cancel();
    _watchSubscription?.cancel();
    return super.close();
  }
}
