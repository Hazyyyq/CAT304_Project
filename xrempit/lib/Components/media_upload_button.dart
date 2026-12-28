import 'package:flutter/material.dart';

class MediaUploadButtons extends StatelessWidget {
  final VoidCallback onPhotoPressed;
  final VoidCallback onVideoPressed;
  final VoidCallback onFilePressed;

  const MediaUploadButtons({
    super.key,
    required this.onPhotoPressed,
    required this.onVideoPressed,
    required this.onFilePressed,
  });

  @override
  Widget build(BuildContext context) {
    final iconColor = Theme.of(context).colorScheme.onSurface;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          IconButton(
            onPressed: onPhotoPressed,
            icon: Icon(Icons.photo_outlined, color: iconColor),
            tooltip: 'Send Photo',
          ),
          IconButton(
            onPressed: onVideoPressed,
            icon: Icon(Icons.videocam_outlined, color: iconColor),
            tooltip: 'Send Video',
          ),
          IconButton(
            onPressed: onFilePressed,
            icon: Icon(Icons.attach_file, color: iconColor),
            tooltip: 'Send File',
          ),
        ],
      ),
    );
  }
}