import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:Visaif/src/features/browser/browser_screen.dart';
import 'package:Visaif/src/features/profiles/profiles_screen.dart';
import 'package:Visaif/src/features/settings/settings_screen.dart';

class VisaifApp extends StatelessWidget {
  const VisaifApp({super.key});

  @override
  Widget build(BuildContext context) {
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, __) => const BrowserScreen()),
        GoRoute(path: '/profiles', builder: (_, __) => const ProfilesScreen()),
        GoRoute(path: '/settings', builder: (_, __) => const SettingsScreen()),
      ],
    );

    return MaterialApp.router(
      title: 'Visaif',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
      routerConfig: router,
    );
  }
}
