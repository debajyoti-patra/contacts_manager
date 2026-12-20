import 'package:equatable/equatable.dart';

import '../../domain/entities/contact.dart';

abstract class ContactsEvent extends Equatable {
  const ContactsEvent();
  @override
  List<Object?> get props => [];
}

class ContactsLoadRequested extends ContactsEvent {}

class ContactsRefreshRequested extends ContactsEvent {}

class ContactsLoadMoreRequested extends ContactsEvent {
  final bool retry;
  const ContactsLoadMoreRequested({this.retry = false});

  @override
  List<Object?> get props => [retry];
}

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

class ContactsLocalContactsChanged extends ContactsEvent {
  final List<Contact> contacts;
  const ContactsLocalContactsChanged(this.contacts);
  @override
  List<Object?> get props => [contacts];
}
