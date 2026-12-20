import 'package:contacts_manager/presentation/pages/contact_form_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
}
