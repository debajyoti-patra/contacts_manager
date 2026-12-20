import 'package:contacts_manager/presentation/bloc/contacts_event.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'core/dependency_injection.dart';
import 'presentation/bloc/contacts_bloc.dart';
import 'presentation/pages/contact_detail_page.dart';
import 'presentation/pages/contact_form_page.dart';
import 'presentation/pages/contacts_list_page.dart';

final appRouter = GoRouter(
  initialLocation: '/',
  routes: [
    GoRoute(
      path: '/',
      builder: (context, state) => BlocProvider(
        create: (_) => getIt<ContactsBloc>()..add(ContactsLoadRequested()),
        child: const ContactsListPage(),
      ),
    ),
    GoRoute(
      path: '/contacts/new',
      builder: (context, state) => const ContactFormPage(),
    ),
    GoRoute(
      path: '/contacts/:id',
      builder: (context, state) =>
          ContactDetailPage(contactId: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/contacts/:id/edit',
      builder: (context, state) =>
          ContactFormPage(contactId: state.pathParameters['id']),
    ),
  ],
);
