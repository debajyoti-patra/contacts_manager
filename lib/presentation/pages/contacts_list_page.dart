import 'package:cached_network_image/cached_network_image.dart';
import 'package:contacts_manager/presentation/bloc/contacts_event.dart';
import 'package:contacts_manager/presentation/bloc/contacts_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../domain/entities/contact.dart';
import '../bloc/contacts_bloc.dart';

class ContactsListPage extends StatefulWidget {
  const ContactsListPage({super.key});

  @override
  State<ContactsListPage> createState() => _ContactsListPageState();
}

class _ContactsListPageState extends State<ContactsListPage> {
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  void _onScroll() {
    if (context.read<ContactsBloc>().state.loadMoreError != null) return;
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 300) {
      context.read<ContactsBloc>().add(ContactsLoadMoreRequested());
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Contacts')),
      floatingActionButton: FloatingActionButton(
        onPressed: () => context.push('/contacts/new'),
        child: const Icon(Icons.add),
      ),
      body: BlocBuilder<ContactsBloc, ContactsState>(
        builder: (context, state) {
          final slivers = <Widget>[
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: TextField(
                  key: const Key('search-field'),
                  decoration: InputDecoration(
                    hintText: 'Search name or email',
                    prefixIcon: const Icon(Icons.search),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onChanged: (value) => context.read<ContactsBloc>().add(
                    ContactsSearchRequested(value),
                  ),
                ),
              ),
            ),
          ];

          if (state.failedSyncCount > 0) {
            final colors = Theme.of(context).colorScheme;
            slivers.add(
              SliverToBoxAdapter(
                child: Container(
                  width: double.infinity,
                  margin: const EdgeInsets.symmetric(horizontal: 16),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: colors.errorContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.sync_problem, color: colors.onErrorContainer),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          '${state.failedSyncCount} change(s) could not sync yet. '
                          'They will retry automatically.',
                          style: TextStyle(color: colors.onErrorContainer),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }

          if (state.error != null && state.contacts.isNotEmpty) {
            slivers.add(
              SliverToBoxAdapter(
                child: MaterialBanner(
                  content: Text(state.error!),
                  leading: const Icon(Icons.cloud_off),
                  actions: [
                    TextButton(
                      onPressed: () => context.read<ContactsBloc>().add(
                        ContactsLoadRequested(),
                      ),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            );
          }

          if (state.isLoading && state.contacts.isEmpty) {
            slivers.add(
              const SliverFillRemaining(
                child: Center(child: CircularProgressIndicator()),
              ),
            );
          } else if (state.error != null && state.contacts.isEmpty) {
            slivers.add(
              SliverFillRemaining(
                hasScrollBody: false,
                child: _ErrorState(
                  message: state.error!,
                  onRetry: () =>
                      context.read<ContactsBloc>().add(ContactsLoadRequested()),
                ),
              ),
            );
          } else if (state.contacts.isEmpty) {
            slivers.add(
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Column(
                    key: const Key('empty-contacts-state'),
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.person_off_outlined,
                        size: 48,
                        color: Theme.of(context).colorScheme.outline,
                      ),
                      const SizedBox(height: 12),
                      const Text('No contacts found'),
                    ],
                  ),
                ),
              ),
            );
          } else {
            slivers.add(
              SliverList.builder(
                itemCount: state.contacts.length,
                itemBuilder: (context, index) =>
                    _ContactTile(contact: state.contacts[index]),
              ),
            );
            if (state.loadMoreError != null) {
              slivers.add(
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        Text(
                          'Could not load more contacts: '
                          '${state.loadMoreError}',
                          textAlign: TextAlign.center,
                        ),
                        TextButton.icon(
                          onPressed: () => context.read<ContactsBloc>().add(
                            const ContactsLoadMoreRequested(retry: true),
                          ),
                          icon: const Icon(Icons.refresh),
                          label: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            } else if (state.isLoadingMore) {
              slivers.add(
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(
                      key: Key('contacts-loading-more'),
                      child: SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  ),
                ),
              );
            }
          }

          return RefreshIndicator(
            onRefresh: () async {
              context.read<ContactsBloc>().add(ContactsRefreshRequested());
            },
            child: CustomScrollView(
              controller: _scrollController,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: slivers,
            ),
          );
        },
      ),
    );
  }
}

class _ContactTile extends StatelessWidget {
  final Contact contact;
  const _ContactTile({required this.contact});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      leading: CircleAvatar(
        radius: 26,
        backgroundColor: Theme.of(context).colorScheme.primaryContainer,
        child: contact.imageUrl.trim().isEmpty
            ? Text(
                contact.fullName.trim().isEmpty
                    ? '?'
                    : contact.fullName.trim().characters.first.toUpperCase(),
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onPrimaryContainer,
                ),
              )
            : ClipOval(
                child: CachedNetworkImage(
                  imageUrl: contact.imageUrl,
                  width: 52,
                  height: 52,
                  fit: BoxFit.cover,
                  placeholder: (context, url) => const Center(
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                  errorWidget: (context, url, error) => Center(
                    child: Text(
                      contact.fullName.trim().isEmpty
                          ? '?'
                          : contact.fullName
                                .trim()
                                .characters
                                .first
                                .toUpperCase(),
                    ),
                  ),
                ),
              ),
      ),
      title: Text(
        contact.fullName.isEmpty ? 'Unnamed contact' : contact.fullName,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        '${contact.email.isEmpty ? 'No email' : contact.email}\n'
        '${contact.phone.isEmpty ? 'No phone' : contact.phone}',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            contact.syncStatus == SyncStatus.synced
                ? Icons.cloud_done
                : contact.syncStatus == SyncStatus.failed
                ? Icons.error_outline
                : Icons.cloud_upload_outlined,
            color: contact.syncStatus == SyncStatus.failed ? Colors.red : null,
          ),
          Text(
            contact.syncStatus.name,
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ],
      ),
      onTap: () => context.push('/contacts/${contact.id}'),
      onLongPress: () => context.push('/contacts/${contact.id}/edit'),
    );
  }
}

class _ErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorState({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.wifi_off, size: 48),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}
