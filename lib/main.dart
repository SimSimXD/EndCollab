import 'package:care_companion/services/enhanced_medication_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:firebase_core/firebase_core.dart';
import 'AccountManagement/StartPage.dart';
import 'firebase_options.dart'; // <-- IMPORTANT
import 'AccountManagement/login.dart';
import 'home.dart';
import 'database/food_database.dart';
import 'ReminderModule/notificationService.dart';
import 'ReminderModule/notificationDialog.dart';
import 'ReminderModule/safetyNet.dart';
import 'FamilyConnect/firebase_messaging_service.dart';
import 'FamilyConnect/SOSLiveMapScreen.dart';
import 'FamilyConnect/NotificationsScreen.dart';
import 'ReminderModule/reminderRepository.dart'; // <--- ADDED IMPORT FOR SYNC

import 'package:care_companion/services/text_size_provider.dart';
import 'package:care_companion/services/language_provider.dart';
import 'package:care_companion/services/accessibility_provider.dart';
import 'package:care_companion/services/app_localizations.dart';
import 'package:provider/provider.dart';

// Global navigator key for navigation from anywhere (including background handlers)
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize Firebase FIRST (required before FCM)
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    print('✅ Firebase initialized successfully');
  } catch (e) {
    print('❌ Firebase initialization failed: $e');
  }

  // Set navigator key for FirebaseMessagingService
  FirebaseMessagingService.navigatorKey = navigatorKey;

  // Initialize Firebase Cloud Messaging EARLY (before other services)
  try {
    final messagingService = FirebaseMessagingService();
    await messagingService.initialize();
    print('✅ FirebaseMessagingService initialised successfully');
  } catch (e) {
    print('❌ FirebaseMessagingService initialisation failed: $e');
  }

  // Initialise shared local notifications so the reminder module
  // can be launched from anywhere inside the main app.
  // This handles the "Heads-up" banner logic on Android/iOS
  try {
    await NotificationService().init();
    print('✅ NotificationService initialised successfully');
  } catch (e) {
    print('❌ NotificationService initialisation failed: $e');
  }

  await FoodDatabase.loadCSV();
  await EnhancedMedicationService.initialize();

  // --- ADDED: SYNC ALARMS ON STARTUP ---
  // This wipes all scheduled alarms and re-adds only the active ones.
  // Critical for fixing "Ghost Notifications" after disabling a reminder.
  try {
    final repo = ReminderRepository();
    // No await needed here, let it run in background so app launches fast
    repo.synchronizeNotifications();
    print('🔄 Notification Sync initiated in background');
  } catch (e) {
    print("❌ Sync error: $e");
  }
  // -------------------------------------

  // Start Safety Net Monitoring
  // This ensures the background timer starts checking for missed meds immediately
  SafetyNetService().startMonitoring();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => TextSizeProvider()),
        ChangeNotifierProvider(create: (_) => LanguageProvider()),
        ChangeNotifierProvider(create: (_) => AccessibilityProvider()),
      ],
      child: const MyApp(),
    ),
  );
}

// Convert to StatefulWidget to handle init state listeners
class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  @override
  void initState() {
    super.initState();

    // Global Listener
    // This catches the tap when user clicks the "Heads-up" banner from outside the app
    NotificationService().onNotificationStream.listen((data) {
      if (data['type'] == 'reminder' && navigatorKey.currentContext != null) {

        // We use the Navigator Key to push a Dialog Route
        // This ensures it displays over ANY screen (Home, Meal Log, etc.)
        showGeneralDialog(
          context: navigatorKey.currentContext!,
          barrierDismissible: false,
          barrierLabel: "Notification",
          pageBuilder: (ctx, a1, a2) {
            return Container(); // Not used
          },
          transitionBuilder: (ctx, a1, a2, child) {
            // Add a nice scale animation for the pop-up
            return Transform.scale(
              scale: Curves.easeOutBack.transform(a1.value),
              child: NotificationDialog(data: data),
            );
          },
          transitionDuration: const Duration(milliseconds: 300),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Consumer3<TextSizeProvider, LanguageProvider, AccessibilityProvider>(
      builder: (context, textSizeProvider, languageProvider, accessibilityProvider, child) {
        return MaterialApp(
          navigatorKey: navigatorKey,
          debugShowCheckedModeBanner: false,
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
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) {
            final mediaQueryData = MediaQuery.of(context);
            Widget wrappedChild = MediaQuery(
              data: mediaQueryData.copyWith(
                textScaler: TextScaler.linear(textSizeProvider.textScaleFactor),
              ),
              child: child!,
            );

            if (accessibilityProvider.eyeProtection) {
              return Stack(
                children: [
                  wrappedChild,
                  IgnorePointer(
                    child: Container(
                      color: Colors.amber.withOpacity(0.15),
                    ),
                  ),
                ],
              );
            }
            return wrappedChild;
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