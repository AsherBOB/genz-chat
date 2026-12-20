import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core/e2ee_service.dart';
import 'core/env.dart';
import 'core/gnz_theme.dart';
import 'screens/auth_screen.dart';
import 'screens/chat_list_screen.dart';
import 'services/genesis_service.dart';
import 'services/push_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Env.validate();

  await Firebase.initializeApp();
  await Supabase.initialize(
    url: Env.supabaseUrl,
    anonKey: Env.supabaseAnonKey,
  );

  await PushService().init();
  // Fire-and-forget warmup so Render wakes GENESIS AI before user taps FAB
  GenesisService().warmup();

  final user = Supabase.instance.client.auth.currentUser;
  if (user != null) {
    E2eeService().ensureIdentityKeyRegistered(user.id);
  }

  runApp(const GnzApp());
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
      home: session != null ? const ChatListScreen() : const AuthScreen(),
    );
  }
}
