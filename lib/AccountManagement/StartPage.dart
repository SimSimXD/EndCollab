import 'package:flutter/material.dart';
import '../AccountManagement/login.dart';
import '../AccountManagement/signup.dart';
import '../services/app_localizations.dart';

class StartPage extends StatelessWidget {
  const StartPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [

              // LOGO
              Image.asset(
                'assets/images/logo-only.png',
                width: 447,
                height: 202,
              ),

              Text(
                  AppLocalizations.of(context)!.translate('hello'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 48,
                    fontWeight: FontWeight.w700,
                  ),
              ),

              Text(
                AppLocalizations.of(context)!.translate('welcome_msg'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFF605D5D),
                ),
              ),

              const SizedBox(height: 30),

              // LOGIN BUTTON
              Container(
                width: 344,
                height: 51,
                decoration: BoxDecoration(
                  color: Color(0xFF2E96B2),
                  borderRadius: BorderRadius.circular(25),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.5),
                      blurRadius: 6,
                      offset: Offset(0, 3),
                    ),
                  ],
                ),
                child: TextButton(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => LoginPage()),
                    );
                  },
                  child: Text(
                    AppLocalizations.of(context)!.translate('login'),
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),

              SizedBox(height: 30),

              // SIGN UP BUTTON
              Container(
                width: 344,
                height: 51,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(25),
                  border: Border.all(
                    color: Color(0xFF2E96B2),
                    width: 2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.5),
                      blurRadius: 5,
                      offset: Offset(1, 3),
                    ),
                  ],
                ),
                child: TextButton(
                  onPressed: () {
                     Navigator.push(context,
                       MaterialPageRoute(builder: (_) => SignUpPage()),
                     );
                  },
                  child: Text(
                    AppLocalizations.of(context)!.translate('signup'),
                    style: TextStyle(
                      color: Color(0xFF2E96B2),
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
