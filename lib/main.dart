
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:firebase_core/firebase_core.dart';

import 'core/e2ee_service.dart';
import 'core/env.dart';
import 'core/gnz_theme.dart';
import 'screens/auth_screen.dart';
import 'screens/chat_list_screen.dart';
import 'services/genesis_service.dart';
import 'services/push_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    if (Env.supabaseUrl.isEmpty || Env.supabaseAnonKey.isEmpty) {
      throw Exception('Supabase configuration is missing.');
    }

    // Initialize Firebase and push notifications on Android/iOS.
    // Web push requires separate Firebase web configuration.
    if (!kIsWeb) {
      await Firebase.initializeApp();
      await PushService().init();
    }

    await Supabase.initialize(
      url: Env.supabaseUrl,
      anonKey: Env.supabaseAnonKey,
    );

    GenesisService().warmup();

    final user = Supabase.instance.client.auth.currentUser;

    if (user != null && !kIsWeb) {
      E2eeService().ensureIdentityKeyRegistered(user.id);
    }

    runApp(const GnzApp());
  } catch (error, stack) {
    debugPrint('GNZ STARTUP ERROR: $error');
    debugPrintStack(stackTrace: stack);

    runApp(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          backgroundColor: const Color(0xFF080B14),
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'GNZ could not start.\n\n$error',
                style: const TextStyle(color: Colors.white),
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class GnzApp extends StatelessWidget {
  const GnzApp({super.key});

  @override
  Widget build(BuildContext context) {
    final session = Supabase.instance.client.auth.currentSession;

    return MaterialApp(
      title: 'GNZ',
      debugShowCheckedModeBanner: false,
      theme: GnzTheme.build(),
      home: session != null
          ? const ChatListScreen()
          : const AuthScreen(),
    );
  }
}
