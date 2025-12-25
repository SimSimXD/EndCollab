import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../home.dart';
import 'signup.dart';
import '../services/app_localizations.dart';
import '../services/onesignal_service.dart';
import '../FamilyConnect/AcceptInvitationScreen.dart';

class LoginPage extends StatefulWidget {
  final bool hasPendingInvitation;
  
  const LoginPage({super.key, this.hasPendingInvitation = false});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _passwordVisible = false;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    // Note: Dialog is shown in main.dart after navigation, not here
    // to avoid duplicate dialogs
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            children: [
              const SizedBox(height: 40),


              const SizedBox(height: 60),


              // Logo
              Center(
                child: Image.asset(
                  'assets/images/logo-only.png',
                  width: 447,
                  height: 202,
                ),
              ),

              Text(
                AppLocalizations.of(context)!.translate('login'),
                style: TextStyle(
                  fontSize: 48,
                  fontWeight: FontWeight.w700,
                  color: Colors.black,
                ),
              ),

              const SizedBox(height: 40),

              // Email
              _buildTextField(
                hintText: AppLocalizations.of(context)!.translate('email'),
                prefixIcon: Icons.email_outlined,
                isPassword: false,
                controller: _emailController,
              ),

              const SizedBox(height: 10),

              // Password
              _buildTextField(
                hintText: AppLocalizations.of(context)!.translate('password'),
                prefixIcon: Icons.lock_outline,
                isPassword: true,
                controller: _passwordController,
                isPasswordVisible: _passwordVisible,
                onToggleVisibility: () {
                  setState(() {
                    _passwordVisible = !_passwordVisible;
                  });
                },
              ),
              const SizedBox(height: 10),
              // Forgot Password
              Align(
                alignment: Alignment.centerRight,
                child: GestureDetector(
                  onTap: _forgotPassword,
                  child: Text(
                    AppLocalizations.of(context)!.translate('forgot_password'),
                    style: TextStyle(
                      color: Color(0xFF2E96B2),
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 20),

              // Login Button
              Container(
                width: 130,
                height: 51,
                decoration: BoxDecoration(
                  color: const Color(0xFF2E96B2),
                  borderRadius: BorderRadius.circular(25),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.3),
                      blurRadius: 6,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: TextButton(
                  onPressed: _isLoading ? null : _login,
                  child: _isLoading
                      ? const CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 2,
                  )
                      : Text(
                    AppLocalizations.of(context)!.translate('login'),
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 20),
              // OR Divider
              Row(
                children: [
                  Expanded(child: Divider(color: Colors.grey[300])),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text(
                      AppLocalizations.of(context)!.translate('or'),
                      style: TextStyle(color: Colors.grey[600]),
                    ),
                  ),
                  Expanded(child: Divider(color: Colors.grey[300])),
                ],
              ),

              const SizedBox(height: 20),

              // Navigate to Sign Up
              GestureDetector(
                onTap: () {
                  Navigator.pushReplacement(
                    context,
                    MaterialPageRoute(builder: (_) => const SignUpPage()),
                  );
                },
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.person_add_alt_1,
                        color: Color(0xFF2E96B2), size: 18),
                    SizedBox(width: 8),
                    Text(
                      AppLocalizations.of(context)!.translate('create_account'),
                      style: TextStyle(
                        color: Color(0xFF2E96B2),
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 30),
            ],
          ),
        ),
      ),
    );
  }

  // TextField builder (same as Sign Up)
  Widget _buildTextField({
    required String hintText,
    required IconData prefixIcon,
    required bool isPassword,
    required TextEditingController controller,
    bool isPasswordVisible = false,
    VoidCallback? onToggleVisibility,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.2),
            blurRadius: 10,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: TextField(
        controller: controller,
        obscureText: isPassword ? !isPasswordVisible : false,
        decoration: InputDecoration(
          hintText: hintText,
          hintStyle: const TextStyle(color: Colors.grey, fontSize: 20),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: BorderSide.none,
          ),
          filled: true,
          fillColor: Colors.white,
          prefixIcon: Icon(prefixIcon, color: const Color(0xFF2E96B2)),
          suffixIcon: isPassword
              ? IconButton(
            icon: Icon(
              isPasswordVisible
                  ? Icons.visibility
                  : Icons.visibility_off,
              color: const Color(0xFF2E96B2),
            ),
            onPressed: onToggleVisibility,
          )
              : null,
        ),
      ),
    );
  }

  // Login logic
  Future<void> _login() async {
    setState(() => _isLoading = true);

    try {
      final userCredential = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: _emailController.text.trim(),
        password: _passwordController.text.trim(),
      );

      // Set OneSignal External User ID after successful login
      if (userCredential.user != null) {
        try {
          // Set External User ID for OneSignal
          await OneSignalService.setExternalUserId(userCredential.user!.uid);
        } catch (e) {
          print('⚠️ [Login] Could not set OneSignal External User ID: $e');
        }
      }

      // Check for pending invitation before navigating
      final prefs = await SharedPreferences.getInstance();
      final pendingCode = prefs.getString('pending_invitation_code');
      
      if (pendingCode != null && pendingCode.isNotEmpty) {
        // Clear the pending invitation code
        await prefs.remove('pending_invitation_code');
        
        // Navigate to accept invitation screen
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(
            builder: (_) => AcceptInvitationScreen(invitationId: pendingCode, autoAccept: true),
          ),
          (route) => false,
        );
      } else {
        // No pending invitation - navigate to home
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => HomePage()),
        );
      }
    } on FirebaseAuthException catch (e) {
      String errorMessage = AppLocalizations.of(context)!.translate('login_failed');
      
      if (e.code == 'user-not-found' || e.code == 'wrong-password' || e.code == 'invalid-credential') {
        errorMessage = AppLocalizations.of(context)!.translate('login_failed');
      } else if (e.code == 'invalid-email') {
        errorMessage = AppLocalizations.of(context)!.translate('invalid_email');
      } else if (e.code == 'user-disabled') {
        errorMessage = AppLocalizations.of(context)!.translate('operation_not_allowed');
      } else if (e.code == 'too-many-requests') {
        errorMessage = AppLocalizations.of(context)!.translate('error_occurred');
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            errorMessage,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 16,
            ),
          ),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }

    setState(() => _isLoading = false);
  }

  void _forgotPassword() async {
    if (_emailController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context)!.translate('enter_email'),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(
        email: _emailController.text.trim(),
      );

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context)!.translate('reset_email_sent'),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          backgroundColor: Colors.green,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context)!.translate('failed_reset_email'),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }
}
