import 'package:bloc_test/bloc_test.dart';
import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/presentation/bloc/contacts_bloc.dart';
import 'package:contacts_manager/presentation/bloc/contacts_event.dart';
import 'package:contacts_manager/presentation/bloc/contacts_state.dart';
import 'package:contacts_manager/presentation/pages/contact_form_page.dart';
import 'package:contacts_manager/presentation/pages/contacts_list_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockContactsBloc extends MockBloc<ContactsEvent, ContactsState>
    implements ContactsBloc {}

void main() {
  testWidgets('long unusual names fit a narrow large-text layout', (
    tester,
  ) async {
    final bloc = _MockContactsBloc();
    const name =
        '長い名前 👩🏽‍💻 Contact-Name-That-Has-No-Spaces-'
        'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    final contact = Contact(
      id: 'long-name',
      firstName: name,
      lastName: '',
      email: 'avery.long.email.address@example.test',
      phone: '+1 (555) 555-1212',
    );
    final initialState = ContactsState(contacts: [contact]);
    when(() => bloc.state).thenReturn(initialState);
    whenListen(
      bloc,
      const Stream<ContactsState>.empty(),
      initialState: initialState,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 480),
            textScaler: TextScaler.linear(2),
          ),
          child: SizedBox(
            width: 320,
            height: 480,
            child: BlocProvider<ContactsBloc>.value(
              value: bloc,
              child: const ContactsListPage(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(name), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(480, 320),
            textScaler: TextScaler.linear(2),
          ),
          child: SizedBox(
            width: 480,
            height: 320,
            child: BlocProvider<ContactsBloc>.value(
              value: bloc,
              child: const ContactsListPage(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('form remains scrollable in a short high-text-scale layout', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 320),
            textScaler: TextScaler.linear(2),
          ),
          child: const SizedBox(
            width: 320,
            height: 320,
            child: ContactFormPage(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('first-name')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
