import '../entities/contact.dart';

abstract interface class ContactRepository {
  Stream<List<Contact>> watchContacts({String query = ''});
  Future<List<Contact>> refreshContacts({int limit = 20, int skip = 0});
  Future<List<Contact>> loadMore({int limit = 20, int skip = 0});
  Future<Contact?> getContact(String id);
  Future<int> failedSyncCount();
  Future<Contact> createContact(Contact contact);
  Future<Contact> updateContact(Contact contact);
  Future<void> deleteContact(String id);
  Future<void> flushSyncQueue();
}
