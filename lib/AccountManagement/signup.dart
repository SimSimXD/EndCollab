import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../home.dart';
import 'profile.dart';
import 'login.dart';
import '../services/app_localizations.dart';


class SignUpPage extends StatefulWidget {
  const SignUpPage({super.key});

  @override
  State<SignUpPage> createState() => _SignUpPageState();
}

class _SignUpPageState extends State<SignUpPage> {
  String? _pendingInvitationCode;
  Map<String, dynamic>? _pendingInvitationData;
  bool _checkingInvitation = true;
  
  // Create controllers to capture text input
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _confirmPasswordController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _checkPendingInvitation();
  }

  Future<void> _checkPendingInvitation() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final pendingCode = prefs.getString('pending_invitation_code');
      
      if (pendingCode != null && pendingCode.isNotEmpty) {
        // Fetch invitation data
        final invitationDoc = await FirebaseFirestore.instance
            .collection('invitations')
            .doc(pendingCode)
            .get();
        
        if (invitationDoc.exists) {
          setState(() {
            _pendingInvitationCode = pendingCode;
            _pendingInvitationData = invitationDoc.data();
            _checkingInvitation = false;
          });
          
          // Show error message
          WidgetsBinding.instance.addPostFrameCallback((_) {
            final inviterName = _pendingInvitationData!['fromUserName'] ?? 'the sender';
            final role = _pendingInvitationData!['targetUserType'] == 'elderly'
                ? AppLocalizations.of(context)!.translate('elderly_role')
                : AppLocalizations.of(context)!.translate('caregiver_role');
            
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  AppLocalizations.of(context)!.translate('cannot_connect_without_account')
                      .replaceAll('{sender}', inviterName)
                      .replaceAll('{role}', role),
                ),
                backgroundColor: Colors.red,
                duration: const Duration(seconds: 5),
              ),
            );
          });
        } else {
          setState(() {
            _checkingInvitation = false;
          });
        }
      } else {
        setState(() {
          _checkingInvitation = false;
        });
      }
    } catch (e) {
      print('Error checking pending invitation: $e');
      setState(() {
        _checkingInvitation = false;
      });
    }
  }

  @override
  void dispose() {
    // Clean up controllers when widget is disposed
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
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
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox(height: 40),


              const SizedBox(height: 60),


              // LOGO at center
              Center(
                child: Image.asset(
                  'assets/images/logo-only.png',
                  width: 447,
                  height: 202,
                  fit: BoxFit.contain,
                ),
              ),

              // "Sign Up" text below logo
              Text(
                AppLocalizations.of(context)!.translate('signup'),
                style: TextStyle(
                  fontSize: 48,
                  fontWeight: FontWeight.w700,
                  color: Colors.black,
                ),
              ),

              const SizedBox(height: 40),

              // Name Field
              _buildTextField(
                hintText: AppLocalizations.of(context)!.translate('name'),
                prefixIcon: Icons.person_outline,
                isPassword: false,
                controller: _nameController,
              ),

              const SizedBox(height: 20),

              // Email Field
              _buildTextField(
                hintText: AppLocalizations.of(context)!.translate('email'),
                prefixIcon: Icons.email_outlined,
                isPassword: false,
                controller: _emailController,
              ),

              const SizedBox(height: 20),

              // Password Field
              _buildTextField(
                hintText: AppLocalizations.of(context)!.translate('password'),
                prefixIcon: Icons.lock_outline,
                isPassword: true,
                controller: _passwordController,
              ),

              const SizedBox(height: 20),

              // Confirm Password Field
              _buildTextField(
                hintText: AppLocalizations.of(context)!.translate('confirm_password'),
                prefixIcon: Icons.lock_outline,
                isPassword: true,
                controller: _confirmPasswordController,
              ),

              const SizedBox(height: 40),

              // Sign Up Button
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
                  onPressed: () {
                    _signUpUser();
                  },
                  child: Text(
                    AppLocalizations.of(context)!.translate('signup'),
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
                  Expanded(
                    child: Divider(
                      color: Colors.grey[300],
                      thickness: 1,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text(
                      AppLocalizations.of(context)!.translate('or'),
                      style: TextStyle(
                        color: Colors.grey[600],
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Divider(
                      color: Colors.grey[300],
                      thickness: 1,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 20),

              // Back to Login Button
              GestureDetector(
                onTap: () {
                  Navigator.pushReplacement(
                    context,
                    MaterialPageRoute(builder: (_) => LoginPage()), // Navigate to login page
                  );
                },
                child: Container(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.arrow_back_ios_rounded,
                        color: Color(0xFF2E96B2),
                        size: 16,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        AppLocalizations.of(context)!.translate('back_to_login'),
                        style: TextStyle(
                          color: const Color(0xFF2E96B2),
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 30),
            ],
          ),
        ),
      ),
    );
  }

  // Helper method to build text fields
  Widget _buildTextField({
    required String hintText,
    required IconData prefixIcon,
    required bool isPassword,
    required TextEditingController controller,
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
        obscureText: isPassword,
        decoration: InputDecoration(
          hintText: hintText,
          hintStyle: const TextStyle(
            color: Colors.grey,
            fontSize: 20,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: BorderSide.none,
          ),
          filled: true,
          fillColor: Colors.white,
          prefixIcon: Icon(prefixIcon, color: const Color(0xFF2E96B2)),
          contentPadding: const EdgeInsets.symmetric(vertical: 15, horizontal: 20),
        ),
      ),
    );
  }

  // Add this method to handle sign up
  void _signUpUser() async {
    // Get the values from text fields
    String name = _nameController.text.trim();
    String email = _emailController.text.trim();
    String password = _passwordController.text;
    String confirmPassword = _confirmPasswordController.text;

    // Basic validation
    if (name.isEmpty || email.isEmpty || password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context)!.translate('fill_all_fields'),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          backgroundColor: Colors.orange,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (password != confirmPassword) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context)!.translate('passwords_mismatch'),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    // Validate password strength
    if (password.length < 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context)!.translate('password_short'),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    try {
      // Show loading indicator
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const Center(
          child: CircularProgressIndicator(
            color: Color(0xFF2E96B2),
          ),
        ),
      );

      // Create user with Firebase Auth
      UserCredential userCredential = await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );

      // Store additional user data in Firestore with correct field names
      await FirebaseFirestore.instance
          .collection('users')
          .doc(userCredential.user!.uid)
          .set({
        'UserName': name,        // Changed from 'name' to 'UserName'
        'UserEmail': email,      // Changed from 'email' to 'UserEmail'
        'UserAge': '',           // Initialize as empty
        'UserContact': '',       // Initialize as empty
        'createdAt': DateTime.now(),
      });

      // Close loading dialog
      Navigator.pop(context);

      // Navigate to home page or show success message
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context)!.translate('account_created'))),
      );

      // Redirect new user to complete profile first
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const ProfilePage(isFromSignup: true)),
        (route) => false,
      );

    } on FirebaseAuthException catch (e) {
      // Close loading dialog if still showing
      if (Navigator.canPop(context)) Navigator.pop(context);

      String errorMessage = AppLocalizations.of(context)!.translate('error_occurred');
      if (e.code == 'weak-password') {
        errorMessage = AppLocalizations.of(context)!.translate('weak_password');
      } else if (e.code == 'email-already-in-use') {
        errorMessage = AppLocalizations.of(context)!.translate('email_in_use');
      } else if (e.code == 'invalid-email') {
        errorMessage = AppLocalizations.of(context)!.translate('invalid_email');
      } else if (e.code == 'operation-not-allowed') {
        errorMessage = AppLocalizations.of(context)!.translate('operation_not_allowed');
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
    } catch (e) {
      // Close loading dialog if still showing
      if (Navigator.canPop(context)) Navigator.pop(context);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Error: ${e.toString()}',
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
  }
}