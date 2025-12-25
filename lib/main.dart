import 'package:care_companion/services/enhanced_medication_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'AccountManagement/StartPage.dart';
import 'firebase_options.dart'; // <-- IMPORTANT
import 'AccountManagement/login.dart';
import 'AccountManagement/signup.dart';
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
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:care_companion/services/text_size_provider.dart';
import 'package:care_companion/services/language_provider.dart';
import 'package:care_companion/services/accessibility_provider.dart';
import 'package:care_companion/services/app_localizations.dart';
import 'package:provider/provider.dart';

// Global navigator key for navigation from anywhere (including background handlers)
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await dotenv.load(fileName: ".env");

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

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  static const String _deepLinkChannelName = 'care_companion/deep_links';
  static const String _deepLinkMethodInvitation = 'invitation_link';

  MethodChannel? _deepLinkChannel;
  String? _lastHandledInvitation;
  bool _dialogShown = false; // Flag to prevent duplicate dialogs
  
  void _showLoginDialog() {
    if (_dialogShown) return; // Prevent duplicate
    final context = navigatorKey.currentContext;
    if (context == null) return;
    
    _dialogShown = true;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        title: Row(
          children: [
            Icon(Icons.info_outline, color: const Color(0xFF2E96B2), size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                AppLocalizations.of(context)!.translate('invitation_received') ?? 'Invitation Received',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          AppLocalizations.of(context)!.translate('login_to_accept_invitation') ?? 
          'Please log in to accept the invitation.',
          style: const TextStyle(fontSize: 16),
        ),
        actions: [
          TextButton(
            onPressed: () {
              _dialogShown = false; // Reset flag
              Navigator.of(context).pop();
            },
            child: Text(
              AppLocalizations.of(context)!.translate('ok') ?? 'OK',
              style: TextStyle(
                color: const Color(0xFF2E96B2),
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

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
      print('🔗 [Deep Link] Method called: ${call.method}');
      print('🔗 [Deep Link] Arguments: ${call.arguments}');
      
      if (call.method == _deepLinkMethodInvitation) {
        final String? link = call.arguments as String?;
        print('🔗 [Deep Link] Received link: $link');
        
        if (link == null || link.isEmpty) {
          print('⚠️ [Deep Link] Link is null or empty');
          return;
        }
        
        try {
          final uri = Uri.parse(link);
          print('🔗 [Deep Link] Parsed URI: scheme=${uri.scheme}, host=${uri.host}, path=${uri.path}');
          _handleInvitationLink(uri);
        } catch (e) {
          print('❌ [Deep Link] Failed to parse deep link: $e');
        }
      } else {
        print('⚠️ [Deep Link] Unknown method: ${call.method}');
      }
    });
  }

  Future<void> _handleInvitationLink(Uri uri) async {
    print('🔗 [Deep Link] Handling invitation link: $uri');
    
    final code = _extractInvitationCode(uri);
    print('🔗 [Deep Link] Extracted code: $code');
    
    if (code == null) {
      print('⚠️ [Deep Link] Could not extract invitation code from URI');
      return;
    }

    // Reset last handled invitation after a delay to allow re-handling
    // This prevents duplicate navigations but allows retries after 5 seconds
    if (_lastHandledInvitation == code) {
      print('⚠️ [Deep Link] Code $code was already handled recently, skipping...');
      return;
    }
    _lastHandledInvitation = code;
    
    // Reset after 5 seconds to allow retry
    Future.delayed(const Duration(seconds: 5), () {
      if (_lastHandledInvitation == code) {
        _lastHandledInvitation = null;
        print('🔗 [Deep Link] Reset last handled invitation, ready for retry');
      }
    });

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
      // User is not logged in - check if invitation target exists
      // Store invitation code first
      SharedPreferences.getInstance().then((prefs) {
        prefs.setString('pending_invitation_code', code);
      });

      // Fetch invitation data to check if target user exists
      try {
        final invitationDoc = await FirebaseFirestore.instance
            .collection('invitations')
            .doc(code)
            .get();

        if (!invitationDoc.exists) {
          // Invalid invitation code - navigate to login
          Future.microtask(() {
            navigatorKey.currentState?.pushAndRemoveUntil(
              MaterialPageRoute(
                builder: (_) => LoginPage(hasPendingInvitation: true),
              ),
              (route) => false,
            );
            
            // Show dialog after navigation completes
            WidgetsBinding.instance.addPostFrameCallback((_) {
              Future.delayed(const Duration(milliseconds: 300), () {
                _showLoginDialog();
              });
            });
          });
          return;
        }

        final invitationData = invitationDoc.data() as Map<String, dynamic>? ?? {};
        final targetEmail = (invitationData['toEmail']?.toString() ?? '').toLowerCase().trim();
        final targetPhone = invitationData['targetPhone']?.toString() ?? '';

        // Check if a user exists with this email or phone
        bool userExists = false;
        
        if (targetEmail.isNotEmpty) {
          // Check by email
          final emailQuery = await FirebaseFirestore.instance
              .collection('users')
              .where('UserEmail', isEqualTo: targetEmail)
              .limit(1)
              .get();
          
          if (emailQuery.docs.isNotEmpty) {
            userExists = true;
          }
        }

        // If email check didn't find user, check by phone
        if (!userExists && targetPhone.isNotEmpty) {
          final normalizedPhone = _normalizePhoneNumber(targetPhone);
          final allUsersSnapshot = await FirebaseFirestore.instance
              .collection('users')
              .get();
          
          for (var doc in allUsersSnapshot.docs) {
            final userData = doc.data();
            final storedPhone = userData['UserContact']?.toString() ?? userData['phone']?.toString() ?? '';
            
            if (storedPhone.isNotEmpty && _phoneNumbersMatch(storedPhone, normalizedPhone)) {
              userExists = true;
              break;
            }
          }
        }

        // Navigate based on whether user exists
        Future.microtask(() {
          if (userExists) {
            // User exists - navigate to login page and show dialog
            navigatorKey.currentState?.pushAndRemoveUntil(
              MaterialPageRoute(
                builder: (_) => LoginPage(hasPendingInvitation: true),
              ),
              (route) => false,
            );
            
            // Show dialog after navigation completes
            WidgetsBinding.instance.addPostFrameCallback((_) {
              Future.delayed(const Duration(milliseconds: 300), () {
                _showLoginDialog();
              });
            });
          } else {
            // User doesn't exist - navigate to signup page (will show error message)
            navigatorKey.currentState?.pushAndRemoveUntil(
              MaterialPageRoute(
                builder: (_) => SignUpPage(),
              ),
              (route) => false,
            );
          }
        });
      } catch (e) {
        print('Error checking invitation target: $e');
        // On error, default to login page
        Future.microtask(() {
          navigatorKey.currentState?.pushAndRemoveUntil(
            MaterialPageRoute(
              builder: (_) => LoginPage(hasPendingInvitation: true),
            ),
            (route) => false,
          );
          
          // Show dialog after navigation completes
          WidgetsBinding.instance.addPostFrameCallback((_) {
            Future.delayed(const Duration(milliseconds: 300), () {
              _showLoginDialog();
            });
          });
        });
      }
    }
  }

  String? _extractInvitationCode(Uri uri) {
    print('🔗 [Deep Link] Extracting code from URI: scheme=${uri.scheme}, host=${uri.host}, path=${uri.path}, segments=${uri.pathSegments}');
    
    // Custom scheme: carecompanion://invitation/<code>
    if (uri.scheme == 'carecompanion') {
      print('🔗 [Deep Link] Custom scheme detected');
      if (uri.host == 'invitation' && uri.pathSegments.isNotEmpty) {
        final code = uri.pathSegments.last;
        print('🔗 [Deep Link] Extracted code from custom scheme: $code');
        return code;
      }
      // Also handle: carecompanion://invitation/ABC123 (where host is empty and path is /invitation/ABC123)
      if (uri.pathSegments.length >= 2 && uri.pathSegments[0] == 'invitation') {
        final code = uri.pathSegments[1];
        print('🔗 [Deep Link] Extracted code from custom scheme (path format): $code');
        return code;
      }
    }

    // HTTPS universal link: https://carecompanion-6417b.web.app/invitation/<code>
    // or https://carecompanion.app/invitation/<code>
    if (uri.scheme == 'https' || uri.scheme == 'http') {
      print('🔗 [Deep Link] HTTPS scheme detected, host: ${uri.host}');
      
      if (uri.host == 'carecompanion-6417b.web.app' || 
          uri.host == 'carecompanion.app' ||
          uri.host.contains('carecompanion') ||
          uri.host.contains('web.app')) {
        print('🔗 [Deep Link] Matching host found');
        
        if (uri.pathSegments.isNotEmpty) {
          print('🔗 [Deep Link] Path segments: ${uri.pathSegments}');
          if (uri.pathSegments.first == 'invitation' &&
              uri.pathSegments.length >= 2) {
            final code = uri.pathSegments[1];
            print('🔗 [Deep Link] Extracted code from HTTPS: $code');
            return code;
          }
        }
        
        // Fallback to ?code=XXXXXX
        final codeParam = uri.queryParameters['code'];
        if (codeParam != null && codeParam.length == 6) {
          print('🔗 [Deep Link] Extracted code from query parameter: $codeParam');
          return codeParam;
        }
      }
    }
    
    print('⚠️ [Deep Link] Could not extract code from URI');
    return null;
  }

  // Normalize phone number for comparison
  String _normalizePhoneNumber(String phone) {
    if (phone.isEmpty) return '';
    String normalized = phone.replaceAll(RegExp(r'[^\d+]'), '');
    if (normalized.startsWith('+')) {
      return normalized;
    }
    return '+$normalized';
  }

  // Check if phone numbers match (handles different formats)
  bool _phoneNumbersMatch(String phone1, String phone2) {
    if (phone1.isEmpty || phone2.isEmpty) return false;
    String normalized1 = _normalizePhoneNumber(phone1);
    String normalized2 = _normalizePhoneNumber(phone2);
    return normalized1 == normalized2;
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
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
  
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    // Re-initialize deep link channel when app comes to foreground
    // This ensures deep links work even when app is already running
    if (state == AppLifecycleState.resumed) {
      print('🔗 [Deep Link] App resumed, re-initializing deep link channel');
      _initDeepLinkChannel();
      
      // Also request the platform to check for pending deep links
      // This helps catch deep links that were clicked while app was in background
      Future.microtask(() async {
        try {
          final result = await _deepLinkChannel?.invokeMethod('getInitialLink');
          if (result != null && result is String && result.isNotEmpty) {
            print('🔗 [Deep Link] Found pending link on resume: $result');
            final uri = Uri.parse(result);
            _handleInvitationLink(uri);
          }
        } catch (e) {
          // Method might not exist on platform, that's okay
          print('🔗 [Deep Link] getInitialLink not available: $e');
        }
      });
    }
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