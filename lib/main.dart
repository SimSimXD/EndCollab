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
import 'FamilyConnect/firebase_messaging_service.dart';
import 'FamilyConnect/SOSLiveMapScreen.dart';
import 'FamilyConnect/NotificationsScreen.dart';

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
    NotificationService().onNotificationStream.listen((data) {
      if (data['type'] == 'reminder' && navigatorKey.currentContext != null) {

        // We use the Navigator Key to push a Dialog Route
        // This ensures it displays over ANY screen (Home, Meal Log, etc.)
        showGeneralDialog(
          context: navigatorKey.currentContext!,
          barrierDismissible: true,
          barrierLabel: "Notification",
          pageBuilder: (ctx, a1, a2) {
            return Container(); // Not used
          },
          transitionBuilder: (ctx, a1, a2, child) {
            // Add a nice scale animation for the pop-up
            return Transform.scale(
              scale: Curves.easeOutBack.transform(a1.value),
              child: NotificationDialog(data: data), // <--- Uses your new Widget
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

// --- NEW WIDGET: The Pop-up Dialog ---
class NotificationDialog extends StatelessWidget {
  final Map<String, dynamic> data;
  const NotificationDialog({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    final Color primary = const Color(0xFF2E96B2);
    final Color secondary = const Color(0xFF3AA8C6);

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [primary, secondary],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(24),
                  topRight: Radius.circular(24),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.2),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.notifications_active, color: Colors.white, size: 24),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      "Time for Medication!",
                      style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            ),
            // Content
            Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  Text(
                    data['time'] ?? 'Now',
                    style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Colors.grey.shade900),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    data['medication'] ?? 'Medication',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.grey.shade800),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.check_circle, color: primary, size: 20),
                      const SizedBox(width: 8),
                      Text(
                        data['dosage'] ?? '',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: primary),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  // Simple Close Button (Since logic is complex, just let user acknowledge for now)
                  // In a real app, you would wire these buttons to your ReminderRepository logic
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(context),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: const Text("OK, I've Taken It"),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}