import 'dart:typed_data';

import "package:flutter/material.dart";
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';

import '../Components/text_file_mng.dart';
import '../Services/fetch_location_service.dart';
import '../Services/fetch_profile_service.dart';
import '../Services/type_report_counter_service.dart';
import '../Services/firestore_service.dart';
import '../Services/media_upload_service.dart';
import 'camera_screen.dart';

class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key});

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  String category = "Illegal Racing";

  final TextEditingController detailsCtrl = TextEditingController();
  final TextEditingController locCtrl = TextEditingController();

  final MediaUploadService _mediaService = MediaUploadService();
  Uint8List? selectedImageBytes;
  String? selectedImageName;

  bool isLoading = false;

  Future<void> _pickFromGallery() async {
    final result = await _mediaService.pickImage(ImageSource.gallery);
    if (result != null) {
      setState(() {
        selectedImageBytes = result.bytes;
        selectedImageName = result.file.name;
      });
    }
  }

  Future<void> _openCamera() async {
    final result = await Navigator.push<({Uint8List bytes, String name})> (
      context,
      MaterialPageRoute(builder: (_) => const CameraService())
    );

    if (result != null && mounted) {
      setState(() {
        selectedImageBytes = result.bytes;
        selectedImageName = result.name;
      });
    }
  }

  @override
  void dispose() {
    detailsCtrl.dispose();
    locCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Report Sightings')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            DropdownButton<String>(
              value: category,
              itemHeight: 56,
              items: ["Illegal Racing", "Gathering", "Accident", "Other"].map((e) {
                return DropdownMenuItem(value: e, child: Text(e));
              }).toList(),
              onChanged: (val) {
                if (val == null) return;
                setState(() {
                  category = val;
                });
              },
            ),
            const SizedBox(height: 16),
            if (selectedImageBytes != null) ...[
              Image.memory(
                selectedImageBytes!,
                height: 240,
                cacheWidth: 400,
                fit: BoxFit.cover,
              ),
              const SizedBox(height: 16),
            ],
            OutlinedButton.icon(
              onPressed: isLoading ? null : _openCamera,
              icon: const Icon(Icons.camera_alt),
              label: const Text('Take Photo'),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: isLoading ? null : _pickFromGallery,
              icon: const Icon(Icons.folder_open),
              label: Text(selectedImageName ?? 'Choose Image from Folder'),
            ),
            const SizedBox(height: 16),
            TextFieldMng(
              controller: detailsCtrl,
              obscureText: false,
              hintText: "Describe incident (Optional)",
            ),
            const SizedBox(height: 16),
            TextFieldMng(
              controller: locCtrl,
              obscureText: false,
              hintText: "Location (Optional)",
            ),
            const SizedBox(height: 32),
            ElevatedButton(
              onPressed: isLoading
                  ? null
                  : () {
                      submitReport(
                        category,
                        detailsCtrl.text.trim(),
                        locCtrl.text.trim(),
                      );
                    },
              child: isLoading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Submit Report'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> addReport(
    String userName,
    String userId,
    String type,
    String details,
    String location,
    String reportId,
  ) async {
    final locDetails = await getCurrentLocation();
    debugPrint("Location fetched: $locDetails");

    final GeoPoint geoPoint = locDetails != null
        ? GeoPoint(locDetails.latitude, locDetails.longitude)
        : const GeoPoint(0, 0);

    await firestoreDb.collection("reports").add({
      "Details": details,
      "ID": reportId,
      "Location": location,
      "GeoPoint": geoPoint,
      "Status": "Pending",
      "Time": FieldValue.serverTimestamp(),
      "Type": type,
      "Username": userName,
      "UserID": userId,
    });

    debugPrint("Report submitted successfully.");
  }

  void _showDialogMessage(String title, String message) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> submitReport(
    String category,
    String details,
    String location,
  ) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      _showDialogMessage('Error', 'Please sign in before submitting a report.');
      return;
    }

    setState(() => isLoading = true);

    try {
      final userInfo = await fetchUserInfo(user.uid);
      final reportId = await generateCustomReportId(category);

      await addReport(
        userInfo.username,
        user.uid,
        category,
        details,
        location,
        reportId,
      );

      if (!mounted) return;
      detailsCtrl.clear();
      locCtrl.clear();
      setState(() {
        selectedImageBytes = null;
        selectedImageName = null;
      });
      _showDialogMessage('Success', 'Report Submitted!');
    } catch (e) {
      debugPrint("Error submitting report: $e");
      if (!mounted) return;
      _showDialogMessage('Error', 'Failed to submit report: $e');
    } finally {
      if (mounted) {
        setState(() => isLoading = false);
      }
    }
  }
}