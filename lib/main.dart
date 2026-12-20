import 'dart:async';

import 'package:flutter/material.dart';

import 'app_router.dart';
import 'core/connectivity_service.dart';
import 'core/dependency_injection.dart';
import 'domain/repositories/contact_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await configureDependencies();
  runApp(const ContactsManagerApp());
}

class ContactsManagerApp extends StatefulWidget {
  const ContactsManagerApp({super.key});

  @override
  State<ContactsManagerApp> createState() => _ContactsManagerAppState();
}

class _ContactsManagerAppState extends State<ContactsManagerApp> {
  StreamSubscription<bool>? _connectivitySubscription;

  @override
  void initState() {
    super.initState();
    final repository = getIt<ContactRepository>();
    unawaited(repository.flushSyncQueue());
    _connectivitySubscription = getIt<ConnectivityService>().onStatusChanged
        .listen((online) {
          if (online) unawaited(repository.flushSyncQueue());
        });
  }

  @override
  void dispose() {
    _connectivitySubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF246BFD);
    return MaterialApp.router(
      title: 'Contacts Manager',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: seed),
        inputDecorationTheme: const InputDecorationTheme(filled: true),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: seed,
          brightness: Brightness.dark,
        ),
      ),
      routerConfig: appRouter,
    );
  }
}
