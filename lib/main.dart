import 'package:care_companion/services/enhanced_medication_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'AccountManagement/StartPage.dart';
import 'firebase_options.dart'; // <-- IMPORTANT
import 'AccountManagement/login.dart';
import 'home.dart';
import 'database/food_database.dart';
import 'ReminderModule/notificationService.dart';
import 'FamilyConnect/firebase_messaging_service.dart';

import 'package:care_companion/services/text_size_provider.dart';
import 'package:care_companion/services/language_provider.dart';
import 'package:provider/provider.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform, // <-- REQUIRED
    );
    print('✅ Firebase initialized successfully');
  } catch (e) {
    print('❌ Firebase initialization failed: $e');
  }

  // Initialize Firebase Cloud Messaging for SOS and other push alerts
  try {
    final messagingService = FirebaseMessagingService();
    await messagingService.initialize();
    print('✅ FirebaseMessagingService initialised successfully');
  } catch (e) {
    print('❌ FirebaseMessagingService initialisation failed: $e');
  }

  // Initialise shared local notifications so the reminder module
  // can be launched from anywhere inside the main app.
  try {
    await NotificationService().init();
    print('✅ NotificationService initialised successfully');
  } catch (e) {
    print('❌ NotificationService initialisation failed: $e');
  }

  await FoodDatabase.loadCSV();
  await EnhancedMedicationService.initialize();
  
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => TextSizeProvider()),
        ChangeNotifierProvider(create: (_) => LanguageProvider()),
      ],
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer2<TextSizeProvider, LanguageProvider>(
      builder: (context, textSizeProvider, languageProvider, child) {
        return MaterialApp(
          title: 'CareCompanion',
          theme: ThemeData(
            colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
            useMaterial3: true,
          ),
          locale: languageProvider.currentLocale,
          supportedLocales: const [
            Locale('en', 'US'),
            Locale('zh', 'CN'),
            Locale('es', 'ES'),
            Locale('ms', 'MY'),
            Locale('ta', 'IN'),
          ],
          localizationsDelegates: const [
            // Add localization delegates here if using intl
          ],
          builder: (context, child) {
            final mediaQueryData = MediaQuery.of(context);
            return MediaQuery(
              data: mediaQueryData.copyWith(
                textScaler: TextScaler.linear(textSizeProvider.textScaleFactor),
              ),
              child: child!,
            );
          },
          home: StreamBuilder<User?>(
            stream: FirebaseAuth.instance.authStateChanges(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }

              if (snapshot.hasData) {
                return HomePage(); // User logged in
              } else {
                return StartPage(); // User not logged in
              }
            },
          ),
        );
      },
    );
  }
}
