import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../Services/edit_profile_service.dart';
import '../Theme/app_theme.dart';

class ProfileBlock extends StatelessWidget {
  final String text;
  final String detailsText;
  final String typeDetails;
  final bool isEditable;

  const ProfileBlock({
    super.key,
    required this.text,
    required this.detailsText,
    required this.typeDetails,
    required this.isEditable,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColors = XRempitStatusColors.of(context);

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 5),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: statusColors.cardBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  text,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: statusColors.mutedText,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  detailsText.trim().isEmpty ? 'Not set' : detailsText,
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                    color: detailsText.trim().isEmpty
                        ? statusColors.mutedText
                        : theme.colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
          if (isEditable)
            IconButton(
              icon: Icon(
                Icons.edit_outlined,
                color: theme.colorScheme.secondary,
              ),
              tooltip: 'Edit $text',
              onPressed: () {
                final controller = TextEditingController(text: detailsText);

                showDialog(
                  context: context,
                  builder: (dialogContext) {
                    return AlertDialog(
                      title: Text('Edit $text'),
                      content: TextField(
                        controller: controller,
                        decoration: InputDecoration(
                          hintText: 'Enter new $text',
                        ),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(dialogContext),
                          child: const Text('Cancel'),
                        ),
                        ElevatedButton(
                          onPressed: () async {
                            final newText = controller.text.trim();
                            final user = FirebaseAuth.instance.currentUser;
                            if (newText.isEmpty || user == null) return;

                            final messenger = ScaffoldMessenger.of(context);
                            final dialogNavigator = Navigator.of(dialogContext);

                            final editDetails = EditProfileDetails(
                              profileType: typeDetails,
                              editText: newText,
                            );

                            try {
                              await updateUserProfile(user.uid, editDetails);
                              if (!dialogContext.mounted) return;
                              dialogNavigator.pop();
                              messenger.showSnackBar(
                                SnackBar(
                                  content: Text('$text updated successfully!'),
                                  duration: const Duration(seconds: 2),
                                ),
                              );
                            } catch (e) {
                              messenger.showSnackBar(
                                SnackBar(
                                  content: Text('Failed to update $text: $e'),
                                ),
                              );
                            }
                          },
                          child: const Text('Save'),
                        ),
                      ],
                    );
                  },
                ).whenComplete(controller.dispose);
              },
            ),
        ],
      ),
    );
  }
}
