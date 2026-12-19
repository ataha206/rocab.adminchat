import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import 'core/push.dart';
import 'core/session.dart';
import 'core/tls.dart';
import 'screens/conversations_screen.dart';
import 'screens/login_screen.dart';
import 'splash/rocab_splash_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Bundled CA roots for every HttpClient (package:http included); see core/tls.dart.
  HttpOverrides.global = AppHttpOverrides();
  await initTlsTrustStore();
  await Session.load();
  runApp(const AdminChatApp());
  // Registers this device for support notifications (no-op until login).
  // Never awaited before runApp: a push call that does not answer would leave
  // the app on a white screen.
  unawaited(Push.init());
}

class AdminChatApp extends StatelessWidget {
  const AdminChatApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Support',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF128C7E),
          primary: const Color(0xFF075E54),
          secondary: const Color(0xFF25D366),
        ),
        useMaterial3: true,
        fontFamily: 'ExpoArabic',
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF075E54),
          foregroundColor: Colors.white,
          elevation: 0,
        ),
        floatingActionButtonTheme: const FloatingActionButtonThemeData(
          backgroundColor: Color(0xFF25D366),
          foregroundColor: Colors.white,
        ),
      ),
      builder: (context, child) =>
          Directionality(textDirection: TextDirection.rtl, child: child!),
      home: const _SplashGate(),
    );
  }
}

/// Plays the Rocab brand intro (same animation as the rider app), then routes
/// to login or the conversations list.
class _SplashGate extends StatelessWidget {
  const _SplashGate();

  @override
  Widget build(BuildContext context) {
    // Material supplies the DefaultTextStyle; without it Flutter paints the
    // splash texts with the "missing ancestor" style (yellow double underline).
    return Material(
      color: Colors.black,
      child: RocabSplashVisual(
        onAnimationCompleted: () {
          Navigator.of(context).pushReplacement(MaterialPageRoute(
            builder: (_) => Session.isLoggedIn
                ? const ConversationsScreen()
                : const LoginScreen(),
          ));
        },
      ),
    );
  }
}
