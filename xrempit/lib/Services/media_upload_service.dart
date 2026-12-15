import 'dart:typed_data';
import 'package:image_picker/image_picker.dart';

class MediaUploadService {
  final ImagePicker _picker = ImagePicker();

  /// Pick from camera or gallery/folder
  Future<({XFile file, Uint8List bytes})?> pickImage(
    ImageSource source, {
    double? maxWidth,
    double? maxHeight,
    int imageQuality = 80,
  }) async {
    final XFile? picked = await _picker.pickImage(
      source: source,
      maxWidth: maxWidth,
      maxHeight: maxHeight,
      imageQuality: imageQuality,
    );

    if (picked == null) return null;

    final bytes = await picked.readAsBytes();
    return (file: picked, bytes: bytes);
  }
}