import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:equatable/equatable.dart';

class ContactsState extends Equatable {
  final List<Contact> contacts;
  final bool isLoading;
  final bool isLoadingMore;
  final bool isRefreshing;
  final bool hasMore;
  final int failedSyncCount;
  final String? loadMoreError;
  final String query;
  final String? error;

  const ContactsState({
    this.contacts = const [],
    this.isLoading = false,
    this.isLoadingMore = false,
    this.isRefreshing = false,
    this.hasMore = true,
    this.failedSyncCount = 0,
    this.loadMoreError,
    this.query = '',
    this.error,
  });

  ContactsState copyWith({
    List<Contact>? contacts,
    bool? isLoading,
    bool? isLoadingMore,
    bool? isRefreshing,
    bool? hasMore,
    int? failedSyncCount,
    String? loadMoreError,
    String? query,
    String? error,
  }) {
    return ContactsState(
      contacts: contacts ?? this.contacts,
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      hasMore: hasMore ?? this.hasMore,
      failedSyncCount: failedSyncCount ?? this.failedSyncCount,
      loadMoreError: loadMoreError,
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
    failedSyncCount,
    loadMoreError,
    query,
    error,
  ];
}
