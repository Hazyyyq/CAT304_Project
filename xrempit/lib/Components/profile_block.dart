import 'package:flutter/material.dart';

import 'package:firebase_auth/firebase_auth.dart';
//import 'package:xrempit/comp_manager/FetchMng/FetchProfile.dart';
import '../Services/edit_profile_service.dart';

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
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 8),
              color: Colors.grey[200],
              padding: const EdgeInsets.fromLTRB(10, 14, 10, 14),
              child: Text(
                '$text: $detailsText',
                style: const TextStyle(fontSize: 18),
              ),
            ),
          ),
          if (isEditable)
            IconButton(
              icon: const Icon(Icons.edit),
              onPressed: () {
                debugPrint("Edit button pressed for $text details: $typeDetails");
                final TextEditingController controller =
                    TextEditingController(text: detailsText);

                showDialog(
                  context: context,
                  builder: (dialogContext) {
                    return AlertDialog(
                      title: Text('Edit $text'),
                      content: TextField(
                        controller: controller,
                        decoration: InputDecoration(hintText: 'Enter new $text'),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(dialogContext),
                          child: const Text('Cancel'),
                        ),
                        TextButton(
                          onPressed: () async {
                            final newText = controller.text.trim();
                            final user = FirebaseAuth.instance.currentUser;
                            if (newText.isEmpty || user == null) return;

                            final messenger =
                                ScaffoldMessenger.of(context);
                            final dialogNavigator =
                                Navigator.of(dialogContext);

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