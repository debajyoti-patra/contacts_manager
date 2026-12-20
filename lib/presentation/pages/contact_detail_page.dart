import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/dependency_injection.dart';
import '../../domain/entities/contact.dart';
import '../../domain/repositories/contact_repository.dart';

class ContactDetailPage extends StatefulWidget {
  final String contactId;
  const ContactDetailPage({super.key, required this.contactId});

  @override
  State<ContactDetailPage> createState() => _ContactDetailPageState();
}

class _ContactDetailPageState extends State<ContactDetailPage> {
  late final ContactRepository _repository;

  @override
  void initState() {
    super.initState();
    _repository = getIt<ContactRepository>();
  }

  Future<bool> _confirmDelete(BuildContext context) async {
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Delete contact?'),
            content: const Text('This contact will be removed immediately.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Delete'),
              ),
            ],
          ),
        ) ??
        false;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Contact details'),
        actions: [
          IconButton(
            tooltip: 'Edit',
            onPressed: () => context.push('/contacts/${widget.contactId}/edit'),
            icon: const Icon(Icons.edit),
          ),
        ],
      ),
      body: FutureBuilder<Contact?>(
        future: _repository.getContact(widget.contactId),
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final contact = snapshot.data;
          if (contact == null) {
            return const Center(child: Text('Contact not found'));
          }
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              CircleAvatar(
                radius: 48,
                backgroundImage: contact.imageUrl.isEmpty
                    ? null
                    : CachedNetworkImageProvider(contact.imageUrl),
                child: contact.imageUrl.isEmpty
                    ? Text(
                        contact.fullName.isEmpty
                            ? '?'
                            : contact.fullName.characters.first.toUpperCase(),
                        style: const TextStyle(fontSize: 30),
                      )
                    : null,
              ),
              const SizedBox(height: 16),
              Text(
                contact.fullName,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 24),
              _InfoTile(
                icon: Icons.email,
                label: 'Email',
                value: contact.email,
              ),
              _InfoTile(
                icon: Icons.phone,
                label: 'Phone',
                value: contact.phone,
              ),
              _InfoTile(
                icon: Icons.location_on,
                label: 'Address',
                value: contact.address,
              ),
              const SizedBox(height: 24),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                onPressed: () async {
                  if (!await _confirmDelete(context)) return;
                  await _repository.deleteContact(contact.id);
                  if (context.mounted) context.go('/');
                },
                icon: const Icon(Icons.delete),
                label: const Text('Delete contact'),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _InfoTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  const _InfoTile({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: Icon(icon),
        title: Text(label),
        subtitle: Text(value.isEmpty ? 'Not provided' : value),
      ),
    );
  }
}
