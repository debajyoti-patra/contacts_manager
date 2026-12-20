import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:equatable/equatable.dart';

import '../../domain/entities/contact.dart';
import '../../domain/repositories/contact_repository.dart';

abstract class ContactsEvent extends Equatable {
  const ContactsEvent();
  @override
  List<Object?> get props => [];
}

class ContactsLoadRequested extends ContactsEvent {}

class ContactsRefreshRequested extends ContactsEvent {}

class ContactsLoadMoreRequested extends ContactsEvent {}

class ContactsSearchRequested extends ContactsEvent {
  final String query;
  const ContactsSearchRequested(this.query);
  @override
  List<Object?> get props => [query];
}

class ContactsDeleted extends ContactsEvent {
  final String id;
  const ContactsDeleted(this.id);
  @override
  List<Object?> get props => [id];
}

class ContactsState extends Equatable {
  final List<Contact> contacts;
  final bool isLoading;
  final bool isLoadingMore;
  final bool isRefreshing;
  final bool hasMore;
  final String query;
  final String? error;

  const ContactsState({
    this.contacts = const [],
    this.isLoading = false,
    this.isLoadingMore = false,
    this.isRefreshing = false,
    this.hasMore = true,
    this.query = '',
    this.error,
  });

  ContactsState copyWith({
    List<Contact>? contacts,
    bool? isLoading,
    bool? isLoadingMore,
    bool? isRefreshing,
    bool? hasMore,
    String? query,
    String? error,
  }) {
    return ContactsState(
      contacts: contacts ?? this.contacts,
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      hasMore: hasMore ?? this.hasMore,
      query: query ?? this.query,
      error: error,
    );
  }

  @override
  List<Object?> get props => [
    contacts,
    isLoading,
    isLoadingMore,
    isRefreshing,
    hasMore,
    query,
    error,
  ];
}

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

    _watchSubscription = repository.watchContacts().listen((_) async {
      add(ContactsLoadRequested());
    });
  }

  Future<void> _onLoad(
    ContactsLoadRequested event,
    Emitter<ContactsState> emit,
  ) async {
    emit(state.copyWith(isLoading: state.contacts.isEmpty, error: null));
    try {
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
    if (state.isLoadingMore || !state.hasMore || state.query.isNotEmpty) return;
    emit(state.copyWith(isLoadingMore: true));
    try {
      final contacts = await repository.loadMore(limit: 20, skip: _loadedCount);
      _loadedCount = contacts.length;
      emit(
        state.copyWith(
          contacts: contacts,
          isLoadingMore: false,
          hasMore: contacts.length > state.contacts.length,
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
    final completer = Completer<void>();
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      emit(state.copyWith(query: event.query, isLoading: true, error: null));
      try {
        final contacts = await repository
            .watchContacts(query: event.query)
            .first;
        if (event.query == state.query) {
          emit(
            state.copyWith(
              contacts: contacts,
              isLoading: false,
              hasMore: false,
              error: null,
            ),
          );
        }
      } catch (error) {
        if (event.query == state.query) {
          emit(state.copyWith(isLoading: false, error: error.toString()));
        }
      }
      completer.complete();
    });
    await completer.future;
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

  @override
  Future<void> close() {
    _debounce?.cancel();
    _watchSubscription?.cancel();
    return super.close();
  }
}
