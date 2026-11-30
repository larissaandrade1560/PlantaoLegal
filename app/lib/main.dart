import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'data/local/local_store.dart';
import 'data/repositories/firebase_auth_repository.dart';
import 'data/services/local_notification_service.dart';
import 'data/services/notification_service.dart';
import 'firebase_options.dart';
import 'presentation/providers/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('pt_BR');
  Intl.defaultLocale = 'pt_BR';

  final prefs = await SharedPreferences.getInstance();

  FirebaseFirestore? firestore;
  FirebaseAuth? auth;
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    auth = FirebaseAuth.instance;
    firestore = FirebaseFirestore.instance;
    // A persistência offline é feita pelo nosso armazenamento local + fila;
    // o cache do Firestore fica desligado para não sincronizar fora do Wi-Fi.
    firestore.settings = const Settings(persistenceEnabled: false);
  } catch (e) {
    debugPrint('Falha ao inicializar Firebase: $e');
  }

  final NotificationService notificacoes = kIsWeb
      ? const NoopNotificationService()
      : LocalNotificationService();
  try {
    await notificacoes.inicializar();
  } catch (e) {
    debugPrint('Falha ao inicializar notificações: $e');
  }

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        firestoreProvider.overrideWithValue(firestore),
        notificationServiceProvider.overrideWithValue(notificacoes),
        if (auth != null && firestore != null)
          authRepositoryProvider.overrideWithValue(
            FirebaseAuthRepository(auth, firestore, LocalStore(prefs)),
          ),
      ],
      child: const PlantaoLegalApp(),
    ),
  );
}
