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
                final messenger = ScaffoldMessenger.maybeOf(context);
                showDialog<void>(
                  context: context,
                  builder: (_) => _EditProfileDialog(
                    fieldLabel: text,
                    initialValue: detailsText,
                    profileType: typeDetails,
                    messenger: messenger,
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

class _EditProfileDialog extends StatefulWidget {
  final String fieldLabel;
  final String initialValue;
  final String profileType;
  final ScaffoldMessengerState? messenger;

  const _EditProfileDialog({
    required this.fieldLabel,
    required this.initialValue,
    required this.profileType,
    required this.messenger,
  });

  @override
  State<_EditProfileDialog> createState() => _EditProfileDialogState();
}

class _EditProfileDialogState extends State<_EditProfileDialog> {
  late final TextEditingController _controller;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final newText = _controller.text.trim();
    final user = FirebaseAuth.instance.currentUser;
    if (newText.isEmpty || user == null) return;

    setState(() => _saving = true);
    try {
      await updateUserProfile(
        user.uid,
        EditProfileDetails(
          profileType: widget.profileType,
          editText: newText,
        ),
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      widget.messenger?.showSnackBar(
        SnackBar(
          content: Text('${widget.fieldLabel} updated successfully!'),
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
      }
      widget.messenger?.showSnackBar(
        SnackBar(
          content: Text('Failed to update ${widget.fieldLabel}: $e'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Edit ${widget.fieldLabel}'),
      content: TextField(
        controller: _controller,
        enabled: !_saving,
        decoration: InputDecoration(
          hintText: 'Enter new ${widget.fieldLabel}',
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Save'),
        ),
      ],
    );
  }
}
