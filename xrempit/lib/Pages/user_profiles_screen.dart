import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';

import '../Components/dev_user_switcher.dart';
import '../Components/profile_block.dart';
import '../Models/user_role.dart';
import '../Services/fetch_profile_service.dart';
import '../Services/firestore_service.dart';
import '../Theme/app_theme.dart';

class UserProfilesScreen extends StatefulWidget {
  const UserProfilesScreen({super.key});

  @override
  State<UserProfilesScreen> createState() => _UserProfilesScreenState();
}

class _UserProfilesScreenState extends State<UserProfilesScreen> {
  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    final theme = Theme.of(context);
    final statusColors = XRempitStatusColors.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('User Profile'),
        actions: const [
          ThemeToggleButton(color: Color(0xFFF8FAFC)),
        ],
      ),
      body: user == null
          ? const Center(child: Text('Not signed in'))
          : StreamBuilder<DocumentSnapshot>(
              stream: firestoreDb.collection('users').doc(user.uid).snapshots(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                } else if (snapshot.hasError) {
                  return Center(child: Text('Error: ${snapshot.error}'));
                } else if (!snapshot.hasData || !snapshot.data!.exists) {
                  return const Center(child: Text('No user data found'));
                }

                final data =
                    snapshot.data!.data() as Map<String, dynamic>? ?? {};
                final userInfo = UserProfileDetails.fromMap(data);
                final parsedRole = parseUserRole(userInfo.role);
                final isPolice = parsedRole == UserRole.police;
                final isAdmin = parsedRole == UserRole.admin;
                final avatarIcon = isAdmin
                    ? Icons.admin_panel_settings_outlined
                    : isPolice
                        ? Icons.local_police_outlined
                        : Icons.person_outline;
                final avatarColor = isAdmin
                    ? theme.colorScheme.primary
                    : isPolice
                        ? statusColors.inProgress
                        : theme.colorScheme.secondary;
                final fallbackTitle = isAdmin
                    ? 'Admin HQ'
                    : isPolice
                        ? 'Police Officer'
                        : 'Civilian Reporter';
                final roleLabel = isAdmin
                    ? 'Admin HQ'
                    : isPolice
                        ? 'Police Officer'
                        : 'Civilian';
                final createdDate = DateTime.tryParse(userInfo.timeCreated);
                final formattedTimestamp = createdDate != null
                    ? DateFormat('dd/MM/yyyy \'at\' HH:mm:ss')
                        .format(createdDate)
                    : 'Unknown';

                return SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: Column(
                        children: [
                          CircleAvatar(
                            radius: 42,
                            backgroundColor:
                                avatarColor.withValues(alpha: 0.14),
                            child: Icon(
                              avatarIcon,
                              size: 46,
                              color: avatarColor,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            userInfo.username.isNotEmpty
                                ? userInfo.username
                                : fallbackTitle,
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 20),
                          ProfileBlock(
                            text: 'Username',
                            detailsText: userInfo.username,
                            typeDetails: 'name',
                            isEditable: true,
                          ),
                          if (isAdmin || isPolice)
                            ProfileBlock(
                              text: 'Role',
                              detailsText: roleLabel,
                              typeDetails: 'role',
                              isEditable: false,
                            ),
                          if (isPolice) ...[
                            ProfileBlock(
                              text: 'Badge Number',
                              detailsText: userInfo.badgeNumber,
                              typeDetails: 'badgeNumber',
                              isEditable: false,
                            ),
                            ProfileBlock(
                              text: 'Police Station / Unit',
                              detailsText: userInfo.station,
                              typeDetails: 'station',
                              isEditable: false,
                            ),
                          ],
                          if (!isAdmin && !isPolice) ...[
                            ProfileBlock(
                              text: 'Course',
                              detailsText: userInfo.course,
                              typeDetails: 'course',
                              isEditable: true,
                            ),
                            ProfileBlock(
                              text: 'Emergency Contact',
                              detailsText: userInfo.emergencyContact,
                              typeDetails: 'emergency_contact',
                              isEditable: true,
                            ),
                          ],
                          ProfileBlock(
                            text: 'Email',
                            detailsText: userInfo.email,
                            typeDetails: 'email',
                            isEditable: false,
                          ),
                          ProfileBlock(
                            text: 'Account Created On',
                            detailsText: formattedTimestamp,
                            typeDetails: 'createdAt',
                            isEditable: false,
                          ),
                          const SizedBox(height: 10),
                          ValueListenableBuilder<ThemeMode>(
                            valueListenable: appThemeMode,
                            builder: (context, mode, _) {
                              final isDark = Theme.of(context).brightness ==
                                  Brightness.dark;
                              return Container(
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.surface,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: statusColors.cardBorder,
                                  ),
                                ),
                                child: SwitchListTile(
                                  title: const Text(
                                    'Dark Mode',
                                    style: TextStyle(fontWeight: FontWeight.w600),
                                  ),
                                  subtitle: Text(
                                    isDark
                                        ? 'Dark theme enabled'
                                        : 'Light theme enabled',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: statusColors.mutedText,
                                    ),
                                  ),
                                  value: isDark,
                                  onChanged: (_) => toggleAppTheme(context),
                                ),
                              );
                            },
                          ),
                          if (isAdmin &&
                              DevUserSwitcherOverlay.isDevModeAvailable(
                                context,
                              )) ...[
                            const SizedBox(height: 10),
                            ValueListenableBuilder<bool>(
                              valueListenable: devModeEnabled,
                              builder: (context, isDebugOn, _) {
                                return Container(
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.surface,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: isDebugOn
                                          ? statusColors.radarAccent
                                          : statusColors.cardBorder,
                                    ),
                                  ),
                                  child: SwitchListTile(
                                    secondary: Icon(
                                      Icons.bug_report_outlined,
                                      color: isDebugOn
                                          ? statusColors.radarAccent
                                          : statusColors.mutedText,
                                    ),
                                    title: const Text(
                                      'Debug Mode',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    subtitle: Text(
                                      isDebugOn
                                          ? 'User switcher & GPS simulation active'
                                          : 'Enable user switcher & GPS simulation',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        color: statusColors.mutedText,
                                      ),
                                    ),
                                    value: isDebugOn,
                                    onChanged: (value) {
                                      devModeEnabled.value = value;
                                    },
                                  ),
                                );
                              },
                            ),
                          ],
                          const SizedBox(height: 24),
                          SizedBox(
                            width: double.infinity,
                            height: 48,
                            child: OutlinedButton.icon(
                              onPressed: () async {
                                final navigator = Navigator.of(context);
                                await FirebaseAuth.instance.signOut();
                                if (mounted) {
                                  navigator.popUntil((route) => route.isFirst);
                                }
                              },
                              icon: const Icon(Icons.logout),
                              label: const Text('Logout'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}
