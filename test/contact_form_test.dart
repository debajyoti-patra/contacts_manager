import 'dart:async';

import 'package:contacts_manager/core/dependency_injection.dart';
import 'package:contacts_manager/presentation/pages/contact_form_page.dart';
import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/domain/repositories/contact_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

class _MockContactRepository extends Mock implements ContactRepository {}

void main() {
  setUpAll(() {
    registerFallbackValue(
      const Contact(
        id: 'fallback',
        firstName: '',
        lastName: '',
        email: '',
        phone: '',
      ),
    );
  });

  testWidgets('contact form validates name and email', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ContactFormPage()));
    await tester.pump();

    expect(find.text('Create contact'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('email')), 'not-an-email');
    await tester.ensureVisible(find.byKey(const Key('phone')));
    await tester.enterText(find.byKey(const Key('phone')), '1234567');
    await tester.tap(find.text('Save'));
    await tester.pump();

    expect(find.text('Name is required'), findsOneWidget);
    expect(find.text('Enter a valid email'), findsOneWidget);
    expect(find.text('Enter a valid phone number'), findsOneWidget);
  });

  testWidgets('double-tapping save submits one create request', (tester) async {
    await getIt.reset();
    final repository = _MockContactRepository();
    final saveCompleter = Completer<Contact>();
    when(() => repository.createContact(any()))
        .thenAnswer((_) => saveCompleter.future);
    getIt.registerSingleton<ContactRepository>(repository);
    final router = GoRouter(
      initialLocation: '/create',
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => const Scaffold(body: Text('Home')),
        ),
        GoRoute(
          path: '/create',
          builder: (context, state) => const ContactFormPage(),
        ),
      ],
    );
    addTearDown(() async {
      router.dispose();
      await getIt.reset();
    });

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('first-name')), 'Ada');
    final saveButton = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Save'),
    );
    saveButton.onPressed!();
    saveButton.onPressed!();
    await tester.pump();

    verify(() => repository.createContact(any())).called(1);
    expect(find.text('Saving...'), findsOneWidget);

    saveCompleter.complete(
      const Contact(
        id: 'local-1',
        firstName: 'Ada',
        lastName: '',
        email: '',
        phone: '',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
  });
}
