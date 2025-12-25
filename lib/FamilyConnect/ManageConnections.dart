import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'Invitation.dart';
import 'ElderlyMedicationDashboard.dart';
import 'CaregiverMedicationDashboard.dart';
import 'ViewProfilePage.dart';
import '../services/app_localizations.dart';

class ManageConnections extends StatefulWidget {
  const ManageConnections({super.key});

  @override
  State<ManageConnections> createState() => _ManageConnectionsState();
}

class _ManageConnectionsState extends State<ManageConnections> {
  final Color primaryColor = const Color(0xFF2E96B2);
  List<Map<String, dynamic>> _elderlyConnections = [];
  List<Map<String, dynamic>> _caregiverConnections = [];
  bool _isLoading = true;
  int _currentTab = 0;

  @override
  void initState() {
    super.initState();
    _loadConnections();
  }

  Future<void> _loadConnections() async {
    try {
      final User? user = FirebaseAuth.instance.currentUser;
      if (user == null) return;

      // Load elderly connections
      final elderlySnapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('elderlyConnections')
          .get();

      // Load caregiver connections
      final caregiverSnapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('caregiverConnections')
          .get();

      // For elderly connections, fetch access level from each elderly's caregiverConnections collection
      List<Map<String, dynamic>> elderlyWithAccessLevel = [];
      for (var doc in elderlySnapshot.docs) {
        final data = doc.data();
        final elderlyId = data['elderlyUserId'] ?? data['elderlyId'] ?? doc.id;
        
        // Fetch access level from elderly's caregiverConnections collection
        String accessLevel = 'view'; // Default
        try {
          final accessDoc = await FirebaseFirestore.instance
              .collection('users')
              .doc(elderlyId.toString())
              .collection('caregiverConnections')
              .doc(user.uid)
              .get();
          
          if (accessDoc.exists) {
            final accessData = accessDoc.data();
            if (accessData != null && accessData.containsKey('accessLevel')) {
              accessLevel = accessData['accessLevel'] ?? 'view';
            }
          }
        } catch (e) {
          print("Error fetching access level for elderly $elderlyId: $e");
        }
        
        elderlyWithAccessLevel.add({
          ...data,
          'id': doc.id,
          'elderlyUserId': elderlyId.toString(), // Ensure elderlyUserId is set
          'accessLevel': accessLevel, // Add fetched access level
        });
      }

      setState(() {
        _elderlyConnections = elderlyWithAccessLevel;

        _caregiverConnections = caregiverSnapshot.docs
            .map((doc) => {
          ...doc.data(),
          'id': doc.id, // Add document ID for deletion
        })
            .toList();

        _isLoading = false;
      });
    } catch (e) {
      print("Error loading connections: $e");
      setState(() => _isLoading = false);
    }
  }

  Future<void> _removeConnection(String connectionUserId, String collectionName) async {
    try {
      final User? user = FirebaseAuth.instance.currentUser;
      if (user == null) return;

      final currentUserId = user.uid;

      // Validate connectionUserId is not empty
      if (connectionUserId.isEmpty) {
        print("Error: connectionUserId is empty");
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to remove connection: Invalid user ID'),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }

      // Determine the reciprocal collection
      // If current user is removing an elderly connection, the reciprocal is caregiverConnections
      // If current user is removing a caregiver connection, the reciprocal is elderlyConnections
      final reciprocalCollection = collectionName == 'elderlyConnections'
          ? 'caregiverConnections'
          : 'elderlyConnections';

      print("Removing connection:");
      print("  Current user: $currentUserId");
      print("  Connection user: $connectionUserId");
      print("  Current user's collection: $collectionName");
      print("  Reciprocal collection: $reciprocalCollection");

      // Use batch write to ensure both deletions happen atomically
      final batch = FirebaseFirestore.instance.batch();

      // 1) Remove from CURRENT user's connections
      final currentUserRef = FirebaseFirestore.instance
          .collection('users')
          .doc(currentUserId)
          .collection(collectionName)
          .doc(connectionUserId);
      batch.delete(currentUserRef);

      // 2) Remove RECIPROCAL connection from the OTHER user
      final otherUserRef = FirebaseFirestore.instance
          .collection('users')
          .doc(connectionUserId)
          .collection(reciprocalCollection)
          .doc(currentUserId);
      batch.delete(otherUserRef);

      // Commit both deletions atomically
      await batch.commit();

      print("Successfully removed connection from both sides");

      // Reload the connections for this screen
      await _loadConnections();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.translate('connection_removed')),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      print("Error removing connection: $e");
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to remove connection: ${e.toString()}'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _showRemoveDialog(String userId, String name, String type) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
        title: Row(
          children: [
            Container(
              padding: EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.red.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(Icons.person_remove, color: Colors.red),
            ),
            SizedBox(width: 12),
            Text(
              AppLocalizations.of(context)!.translate('remove_connection'),
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
          ],
        ),
        content: Text(
          AppLocalizations.of(context)!.translate('remove_confirm_msg').replaceAll('{name}', name),
          style: TextStyle(color: Colors.grey[600], fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              AppLocalizations.of(context)!.translate('cancel'),
              style: TextStyle(color: Colors.grey[600], fontWeight: FontWeight.w500),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              padding: EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            ),
            onPressed: () async {
              Navigator.pop(context);
              final collection = type == 'elderly' ? 'elderlyConnections' : 'caregiverConnections';
              await _removeConnection(userId, collection);
            },
            child: Text(AppLocalizations.of(context)!.translate('remove_btn'), style: TextStyle(fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  Widget _buildConnectionCard(Map<String, dynamic> connection, String type) {
    final name = type == 'elderly'
        ? connection['elderlyName'] ?? 'Unknown'
        : connection['caregiverName'] ?? 'Unknown';

    // Extract userId: for elderly, use elderlyUserId or doc.id; for caregiver, use doc.id (which is the caregiver's user ID)
    final userId = type == 'elderly'
        ? (connection['elderlyUserId'] ?? connection['elderlyId'] ?? connection['id'] ?? '')
        : (connection['caregiverUserId'] ?? connection['id'] ?? '');

    final status = connection['status'] ?? 'connected';
    final accessLevel = connection['accessLevel'] ?? 'view';
    final email = connection['${type}Email'] ?? '';

    return Container(
      margin: EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 15,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: ListTile(
        contentPadding: EdgeInsets.all(16),
        leading: Container(
          width: 50,
          height: 50,
          decoration: BoxDecoration(
            color: primaryColor.withOpacity(0.1),
            shape: BoxShape.circle,
          ),
          child: Icon(
            type == 'elderly' ? Icons.elderly : Icons.health_and_safety,
            color: primaryColor,
            size: 24,
          ),
        ),
        title: Text(
          name,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 16,
            color: Colors.grey[800],
          ),
        ),
        subtitle: Padding(
          padding: EdgeInsets.only(top: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (email.isNotEmpty) ...[
                Text(
                  email,
                  style: TextStyle(
                    color: Colors.grey[600],
                    fontSize: 12,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                SizedBox(height: 4),
              ],
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  // Status badge
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: status == 'pending'
                          ? Colors.orange.withOpacity(0.1)
                          : Colors.green.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      status == 'pending' 
                          ? AppLocalizations.of(context)!.translate('pending') 
                          : AppLocalizations.of(context)!.translate('connected'),
                      style: TextStyle(
                        color: status == 'pending' ? Colors.orange : Colors.green,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  // Access level badge (for both caregivers and elderly)
                  // For elderly: shows what caregiver can do with elderly's data
                  // For caregivers: shows what elderly can do with caregiver's data
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: primaryColor.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      type == 'elderly'
                          ? (accessLevel == 'manage' 
                              ? 'Can Manage Medications' 
                              : 'View Only Medications')
                          : (accessLevel == 'manage' 
                              ? 'Can Manage Medications' 
                              : 'View Only Medications'),
                      style: TextStyle(
                        color: primaryColor,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        trailing: status == 'connected'
            ? PopupMenuButton<String>(
          icon: Icon(Icons.more_vert, color: Colors.grey),
          onSelected: (value) => _handleMenuAction(value, userId, name, type, accessLevel),
          itemBuilder: (context) => [
            // Show "Medication" for caregivers, "View Medication" for elderly
            PopupMenuItem(
              value: 'view_medications',
              child: Row(
                children: [
                  Icon(Icons.medication, color: primaryColor, size: 20),
                  SizedBox(width: 8),
                  Text(type == 'caregiver' 
                      ? AppLocalizations.of(context)!.translate('medications')
                      : AppLocalizations.of(context)!.translate('medications')),
                ],
              ),
            ),
            PopupMenuItem(
              value: 'view_profile',
              child: Row(
                children: [
                  Icon(Icons.visibility, color: primaryColor, size: 20),
                  SizedBox(width: 8),
                  Text(AppLocalizations.of(context)!.translate('view_profile')),
                ],
              ),
            ),
            PopupMenuDivider(),
            PopupMenuItem(
              value: 'delete_connection',
              child: Row(
                children: [
                  Icon(Icons.person_remove, color: Colors.red, size: 20),
                  SizedBox(width: 8),
                  Text(
                    AppLocalizations.of(context)!.translate('remove_connection'),
                    style: TextStyle(color: Colors.red),
                  ),
                ],
              ),
            ),
          ],
        )
            : Container(
                padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.grey.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  AppLocalizations.of(context)!.translate('waiting'),
                  style: TextStyle(
                    color: Colors.grey,
                    fontSize: 10,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
      ),
    );
  }

  void _handleMenuAction(String action, String userId, String name, String type, String accessLevel) {
    switch (action) {
      case 'view_profile':
        _viewProfile(userId, name, type, accessLevel);
        break;
      case 'view_medications':
        _viewMedications(userId, name, accessLevel, type);
        break;
      case 'delete_connection':
        _showRemoveDialog(userId, name, type);
        break;
    }
  }

  void _viewProfile(String userId, String name, String type, String accessLevel) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ViewProfilePage(
          userId: userId,
          userName: name,
          accessLevel: type == 'caregiver' ? accessLevel : null,
          connectionType: type,
        ),
      ),
    );
  }

  Future<void> _viewMedications(String userId, String name, String accessLevel, String type) async {
    if (type == 'elderly') {
      // For elderly connections, fetch the actual access level from the elderly's caregiverConnections collection
      String fetchedAccessLevel = accessLevel;
      
      if (userId.isNotEmpty) {
        try {
          final currentUser = FirebaseAuth.instance.currentUser;
          if (currentUser != null) {
            // Path: users/{elderlyId}/caregiverConnections/{caregiverId}
            final accessDoc = await FirebaseFirestore.instance
                .collection('users')
                .doc(userId)
                .collection('caregiverConnections')
                .doc(currentUser.uid)
                .get();

            if (accessDoc.exists) {
              final data = accessDoc.data();
              if (data != null && data.containsKey('accessLevel')) {
                fetchedAccessLevel = data['accessLevel'] ?? 'view';
              }
            }
          }
        } catch (e) {
          print("Error fetching access level: $e");
          // Fallback to the passed accessLevel if fetch fails
        }
      }

      if (context.mounted) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => ElderlyMedicationDashboard(
              elderlyId: userId,
              elderlyName: name,
              accessLevel: fetchedAccessLevel,
            ),
          ),
        );
      }
    } else if (type == 'caregiver') {
      // For caregiver connections, elderly can only view (not manage)
      if (context.mounted) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => CaregiverMedicationDashboard(
              caregiverId: userId,
              caregiverName: name,
            ),
          ),
        );
      }
    }
  }

  Widget _buildConnectionList(List<Map<String, dynamic>> connections, String type) {
    if (connections.isEmpty) {
      return _buildEmptyState(type);
    }

    return RefreshIndicator(
      onRefresh: _loadConnections,
      color: primaryColor,
      child: ListView.builder(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20),
        itemCount: connections.length,
        itemBuilder: (context, index) {
          return _buildConnectionCard(connections[index], type);
        },
      ),
    );
  }

  Widget _buildEmptyState(String type) {
    final isElderly = type == 'elderly';
    final icon = isElderly ? Icons.elderly_outlined : Icons.health_and_safety_outlined;
    final title = isElderly 
        ? AppLocalizations.of(context)!.translate('no_elderly_connections_title')
        : AppLocalizations.of(context)!.translate('no_caregiver_connections_title');
    final description = isElderly
        ? AppLocalizations.of(context)!.translate('add_elderly_msg')
        : AppLocalizations.of(context)!.translate('invite_caregivers_msg');
    final buttonText = isElderly 
        ? AppLocalizations.of(context)!.translate('add_elderly_button')
        : AppLocalizations.of(context)!.translate('invite_caregiver_button');

    return Center(
      child: SingleChildScrollView(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                color: primaryColor.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                size: 60,
                color: primaryColor.withOpacity(0.5),
              ),
            ),
            SizedBox(height: 24),
            Text(
              title,
              style: TextStyle(
                fontSize: 20,
                color: Colors.grey[700],
                fontWeight: FontWeight.w600,
              ),
            ),
            SizedBox(height: 8),
            Text(
              description,
              style: TextStyle(
                color: Colors.grey[500],
                fontSize: 14,
              ),
              textAlign: TextAlign.center,
            ),
            SizedBox(height: 24),
            ElevatedButton(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => InvitationScreen(targetUserType: type), // UPDATED HERE
                  ),
                ).then((_) => _loadConnections());
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: primaryColor,
                foregroundColor: Colors.white,
                padding: EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                elevation: 2,
              ),
              child: Text(
                buttonText,
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatisticsCard() {
    return Container(
      margin: EdgeInsets.all(20),
      padding: EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 15,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: _buildStatItem(
              count: _elderlyConnections.length.toString(),
              label: AppLocalizations.of(context)!.translate('elderly_count_tab'),
              color: primaryColor,
            ),
          ),
          Container(
            width: 1,
            height: 40,
            color: Colors.grey[300],
          ),
          Expanded(
            child: _buildStatItem(
              count: _caregiverConnections.length.toString(),
              label: AppLocalizations.of(context)!.translate('caregivers_count_tab'),
              color: Colors.orange,
            ),
          ),
          Container(
            width: 1,
            height: 40,
            color: Colors.grey[300],
          ),
          Expanded(
            child: _buildStatItem(
              count: (_elderlyConnections.length + _caregiverConnections.length).toString(),
              label: AppLocalizations.of(context)!.translate('total'),
              color: Colors.green,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatItem({required String count, required String label, required Color color}) {
    return Column(
      children: [
        Text(
          count,
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: Colors.grey[600],
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: Colors.white,
        body: Column(
          children: [
            // Header
            Container(
              color: primaryColor,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          GestureDetector(
                            onTap: () => Navigator.pop(context),
                            child: Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Center(
                                child: Icon(Icons.arrow_back, color: primaryColor),
                              ),
                            ),
                          ),
                          SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(height: 6),
                                Text(
                                  AppLocalizations.of(context)!.translate('manage_connections_title'),
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 20,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                SizedBox(height: 8),
                                Text(
                                  AppLocalizations.of(context)!.translate('manage_connections_desc'),
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 20),
                      TabBar(
                        labelColor: Colors.white,
                        unselectedLabelColor: Colors.white70,
                        indicatorColor: Colors.white,
                        indicatorWeight: 3,
                        labelStyle: TextStyle(fontWeight: FontWeight.w600),
                        unselectedLabelStyle: TextStyle(fontWeight: FontWeight.normal),
                        onTap: (index) {
                          setState(() {
                            _currentTab = index; // Update current tab
                          });
                        },
                        tabs: [
                          Tab(
                            text: AppLocalizations.of(context)!.translate('elderly_count').replaceAll('{count}', _elderlyConnections.length.toString()),
                          ),
                          Tab(
                            text: AppLocalizations.of(context)!.translate('caregivers_count').replaceAll('{count}', _caregiverConnections.length.toString()),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            // ... rest of your code
            // Content
            Expanded(
              child: Container(
                color: Color(0xFFF8FAFB),
                child: Column(
                  children: [
                    // Statistics Card
                    _buildStatisticsCard(),
                    SizedBox(height: 8),
                    // Tab Content
                    Expanded(
                      child: TabBarView(
                        children: [
                          // Elderly Tab
                          _isLoading
                              ? Center(child: CircularProgressIndicator(color: primaryColor))
                              : _buildConnectionList(_elderlyConnections, 'elderly'),
                          // Caregivers Tab
                          _isLoading
                              ? Center(child: CircularProgressIndicator(color: primaryColor))
                              : _buildConnectionList(_caregiverConnections, 'caregiver'),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton(
          onPressed: () {
            final type = _currentTab == 0 ? 'elderly' : 'caregiver';
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => InvitationScreen(targetUserType: type),
              ),
            ).then((_) => _loadConnections());
          },
          backgroundColor: primaryColor,
          foregroundColor: Colors.white,
          child: Icon(Icons.add, size: 28),
          elevation: 4,
        ),
      ),
    );
  }
}

// Profile Dialog Widget
class _ProfileDialog extends StatelessWidget {
  final String name;
  final String email;
  final String age;
  final String contact;
  final String? accessLevel;

  const _ProfileDialog({
    required this.name,
    required this.email,
    required this.age,
    required this.contact,
    this.accessLevel,
  });

  @override
  Widget build(BuildContext context) {
    final primaryColor = const Color(0xFF2E96B2);
    
    return Dialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
      ),
      child: Container(
        padding: EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              children: [
                Container(
                  padding: EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: primaryColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(Icons.person, color: primaryColor, size: 24),
                ),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    AppLocalizations.of(context)!.translate('view_profile'),
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Colors.grey[800],
                    ),
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.close, color: Colors.grey),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            SizedBox(height: 24),
            
            // Profile Information
            _buildProfileItem(
              icon: Icons.person_outline,
              label: AppLocalizations.of(context)!.translate('name'),
              value: name,
              primaryColor: primaryColor,
            ),
            SizedBox(height: 16),
            _buildProfileItem(
              icon: Icons.email_outlined,
              label: AppLocalizations.of(context)!.translate('email'),
              value: email.isNotEmpty ? email : 'Not set',
              primaryColor: primaryColor,
            ),
            SizedBox(height: 16),
            _buildProfileItem(
              icon: Icons.cake_outlined,
              label: AppLocalizations.of(context)!.translate('age'),
              value: age,
              primaryColor: primaryColor,
            ),
            SizedBox(height: 16),
            _buildProfileItem(
              icon: Icons.phone_outlined,
              label: AppLocalizations.of(context)!.translate('contact'),
              value: contact,
              primaryColor: primaryColor,
            ),
            
            // Access Level (only for caregivers)
            if (accessLevel != null) ...[
              SizedBox(height: 16),
              _buildProfileItem(
                icon: Icons.security,
                label: AppLocalizations.of(context)!.translate('access_level'),
                value: accessLevel == 'manage' 
                    ? AppLocalizations.of(context)!.translate('manage_access')
                    : AppLocalizations.of(context)!.translate('view_only'),
                primaryColor: primaryColor,
              ),
            ],
            
            SizedBox(height: 24),
            
            // Close Button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => Navigator.pop(context),
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryColor,
                  foregroundColor: Colors.white,
                  padding: EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  AppLocalizations.of(context)!.translate('cancel'),
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProfileItem({
    required IconData icon,
    required String label,
    required String value,
    required Color primaryColor,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: primaryColor.withOpacity(0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: primaryColor, size: 20),
        ),
        SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey[600],
                  fontWeight: FontWeight.w500,
                ),
              ),
              SizedBox(height: 4),
              Text(
                value,
                style: TextStyle(
                  fontSize: 16,
                  color: Colors.grey[800],
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}