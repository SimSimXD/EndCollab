import 'package:care_companion/home.dart';
import 'package:flutter/material.dart';

class ElderlyMedicationDashboard extends StatelessWidget {
  final String elderlyId;
  final String elderlyName;
  final String accessLevel;

  const ElderlyMedicationDashboard({
    super.key,
    required this.elderlyId,
    required this.elderlyName,
    required this.accessLevel,
  });

  @override
  Widget build(BuildContext context) {
    // Navigate to the HomePage as a dashboard for the elderly user,
    // passing the access level to control features.
    return HomePage(
      targetUserId: elderlyId,
      targetUserName: elderlyName,
      accessLevel: accessLevel,
    );
  }
}