import 'package:care_companion/home.dart';
import 'package:flutter/material.dart';

class CaregiverMedicationDashboard extends StatelessWidget {
  final String caregiverId;
  final String caregiverName;

  const CaregiverMedicationDashboard({
    super.key,
    required this.caregiverId,
    required this.caregiverName,
  });

  @override
  Widget build(BuildContext context) {
    // Navigate to the HomePage as a dashboard for the caregiver user,
    // with view-only access level (elderly can only view, not manage caregiver medications).
    return HomePage(
      targetUserId: caregiverId,
      targetUserName: caregiverName,
      accessLevel: 'view', // Elderly can only view caregiver medications
    );
  }
}

