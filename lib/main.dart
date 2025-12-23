import 'package:care_companion/services/enhanced_medication_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:shared_preferences/shared_preferences.dart';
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
import 'FamilyConnect/AcceptInvitationScreen.dart';
import 'services/onesignal_service.dart';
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

  // Initialize OneSignal
  try {
    await OneSignalService.initialize(
      appId: 'c580cc95-afb9-49aa-a898-74e1120cf190', // Your OneSignal App ID
      restApiKey: 'os_v2_app_ywamzfnpxfe2vkeyotqredhrsdkxj3adjm4er2ev5cxgtaawrxbj2fnrmtlixgb7v5xhniepjrvrtmyhcxsxhzrraeicfvqepfupkyi', // Your REST API Key
    );
    print('✅ OneSignalService initialised successfully');
  } catch (e) {
    print('❌ OneSignalService initialisation failed: $e');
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
  static const String _deepLinkChannelName = 'care_companion/deep_links';
  static const String _deepLinkMethodInvitation = 'invitation_link';

  MethodChannel? _deepLinkChannel;
  String? _lastHandledInvitation;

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
    _initDeepLinkChannel();
  }

  void _initDeepLinkChannel() {
    _deepLinkChannel = const MethodChannel(_deepLinkChannelName);
    _deepLinkChannel!.setMethodCallHandler((MethodCall call) async {
      if (call.method == _deepLinkMethodInvitation) {
        final String? link = call.arguments as String?;
        if (link == null || link.isEmpty) return;
        try {
          final uri = Uri.parse(link);
          _handleInvitationLink(uri);
        } catch (e) {
          print('Failed to parse deep link: $e');
        }
      }
    });
  }

  Future<void> _handleInvitationLink(Uri uri) async {
    final code = _extractInvitationCode(uri);
    if (code == null) return;

    // Prevent duplicate navigations for the same code
    if (_lastHandledInvitation == code) return;
    _lastHandledInvitation = code;

    // Check if user is logged in
    final User? currentUser = FirebaseAuth.instance.currentUser;

    if (currentUser != null) {
      // User is logged in - navigate directly to accept invitation
      // Use microtask instead of addPostFrameCallback for faster navigation
      Future.microtask(() {
        navigatorKey.currentState?.push(
          MaterialPageRoute(
            builder: (_) => AcceptInvitationScreen(invitationId: code, autoAccept: true),
          ),
        );
      });
    } else {
      // User is not logged in - store invitation code and navigate to login
      // Don't await SharedPreferences - do it in background
      SharedPreferences.getInstance().then((prefs) {
        prefs.setString('pending_invitation_code', code);
      });

      // Navigate immediately without waiting for SharedPreferences
      Future.microtask(() {
        navigatorKey.currentState?.pushAndRemoveUntil(
          MaterialPageRoute(
            builder: (_) => LoginPage(hasPendingInvitation: true),
          ),
              (route) => false,
        );
      });
    }
  }

  String? _extractInvitationCode(Uri uri) {
    // Custom scheme: carecompanion://invitation/<code>
    if (uri.scheme == 'carecompanion') {
      if (uri.host == 'invitation' && uri.pathSegments.isNotEmpty) {
        return uri.pathSegments.last;
      }
    }

    // HTTPS universal link: https://carecompanion.app/invitation/<code>
    if ((uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host == 'carecompanion.app') {
      if (uri.pathSegments.isNotEmpty) {
        if (uri.pathSegments.first == 'invitation' &&
            uri.pathSegments.length >= 2) {
          return uri.pathSegments[1];
        }
      }
      // Fallback to ?code=XXXXXX
      final codeParam = uri.queryParameters['code'];
      if (codeParam != null && codeParam.length == 6) {
        return codeParam;
      }
    }
    return null;
  }

  Future<void> _checkPendingInvitationAfterLogin() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final pendingCode = prefs.getString('pending_invitation_code');

      if (pendingCode != null && pendingCode.isNotEmpty) {
        // Clear the pending invitation (don't await - do in background)
        prefs.remove('pending_invitation_code');

        // Navigate immediately without delay
        Future.microtask(() {
          navigatorKey.currentState?.push(
            MaterialPageRoute(
              builder: (_) => AcceptInvitationScreen(invitationId: pendingCode, autoAccept: true),
            ),
          );
        });
      }
    } catch (e) {
      print('Error checking pending invitation: $e');
    }
  }

  @override
  void dispose() {
    super.dispose();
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
                // Check for pending invitation after login
                _checkPendingInvitationAfterLogin();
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