import 'dart:typed_data';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

class CameraService extends StatefulWidget {
  final ResolutionPreset resolution;

  const CameraService({
    super.key,
    this.resolution = ResolutionPreset.high,
  });

  @override
  State<CameraService> createState() => _CameraServiceState();
}

class _CameraServiceState extends State<CameraService>
    with WidgetsBindingObserver {
  List<CameraDescription> cameras = [];
  CameraController? cameraController;
  int _selectedCameraIndex = 0;
  bool _isCapturing = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _setupCameraController();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    cameraController?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    final controller = cameraController;
    if (controller == null || !controller.value.isInitialized) {
      return;
    }

    if (state == AppLifecycleState.inactive) {
      cameraController = null;
      controller.dispose();
    } else if (state == AppLifecycleState.resumed) {
      _setupCameraController(cameraIndex: _selectedCameraIndex);
    }
  }

  Future<void> _capturePhoto() async {
    final controller = cameraController;
    if (controller == null ||
        !controller.value.isInitialized ||
        _isCapturing) {
      return;
    }

    setState(() => _isCapturing = true);
    try {
      final XFile picture = await controller.takePicture();
      final Uint8List bytes = await picture.readAsBytes();
      if (!mounted) return;
      Navigator.pop(context, (bytes: bytes, name: picture.name));
    } catch (e) {
      if (!mounted) return;
      setState(() => _isCapturing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to capture photo: $e')),
      );
    }
  }

  Future<void> _switchCamera() async {
    if (cameras.length < 2 || _isCapturing) return;
    final nextIndex = (_selectedCameraIndex + 1) % cameras.length;
    await _setupCameraController(cameraIndex: nextIndex);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Take Photo')),
      backgroundColor: Colors.black,
      body: _buildUI(),
    );
  }

  Widget _buildUI() {
    if (_errorMessage != null) {
      return SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.videocam_off_outlined,
                  color: Colors.white70,
                  size: 48,
                ),
                const SizedBox(height: 12),
                Text(
                  _errorMessage!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 15),
                ),
                const SizedBox(height: 18),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white54),
                      ),
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Close'),
                    ),
                    const SizedBox(width: 12),
                    ElevatedButton(
                      onPressed: () => _setupCameraController(
                        cameraIndex: _selectedCameraIndex,
                      ),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    }

    final controller = cameraController;
    if (controller == null || !controller.value.isInitialized) {
      return const Stack(
        fit: StackFit.expand,
        children: [
          Center(
            child: CircularProgressIndicator(color: Colors.white),
          ),
        ],
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final rawRatio = controller.value.aspectRatio;
        final sensorRatio =
            (rawRatio.isFinite && rawRatio > 0) ? rawRatio : (16 / 9);
        final isPortraitViewport = constraints.maxHeight > constraints.maxWidth;
        final previewRatio =
            (isPortraitViewport && sensorRatio > 1)
                ? (1 / sensorRatio)
                : sensorRatio;

        return Stack(
          fit: StackFit.expand,
          children: [
            ClipRect(
              child: FittedBox(
                fit: BoxFit.cover,
                child: SizedBox(
                  width: 1000,
                  height: 1000 / previewRatio,
                  child: CameraPreview(controller),
                ),
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton.filled(
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.black54,
                          foregroundColor: Colors.white,
                        ),
                        tooltip: 'Close Camera',
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close),
                      ),
                      if (cameras.length > 1)
                        IconButton.filled(
                          style: IconButton.styleFrom(
                            backgroundColor: Colors.black54,
                            foregroundColor: Colors.white,
                          ),
                          tooltip: 'Switch Camera',
                          onPressed: _switchCamera,
                          icon: const Icon(Icons.cameraswitch_outlined),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            IconButton(
              onPressed: () async {
                final XFile picture = await cameraController!.takePicture();
                final Uint8List bytes = await picture.readAsBytes();
                if (!mounted) return;
                Navigator.pop(context, (bytes: bytes, name: picture.name));
              },
              iconSize: 100,
              icon: Icon(
                Icons.camera,
                color: Theme.of(context).colorScheme.onSurface,
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [Colors.black87, Colors.transparent],
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: GestureDetector(
                        onTap: _isCapturing ? null : _capturePhoto,
                        child: Container(
                          width: 76,
                          height: 76,
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white,
                              width: 4,
                            ),
                          ),
                          child: Container(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color:
                                  _isCapturing ? Colors.white54 : Colors.white,
                            ),
                            child: _isCapturing
                                ? const Center(
                                    child: SizedBox(
                                      width: 24,
                                      height: 24,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.5,
                                        color: Colors.black87,
                                      ),
                                    ),
                                  )
                                : null,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _setupCameraController({int cameraIndex = 0}) async {
    try {
      if (mounted) {
        setState(() => _errorMessage = null);
      }
      final List<CameraDescription> detectedCameras = await availableCameras();
      if (!mounted) return;
      if (detectedCameras.isEmpty) {
        setState(() => _errorMessage = 'No camera found on this device.');
        return;
      }

      final safeIndex = cameraIndex % detectedCameras.length;
      final previous = cameraController;
      cameraController = null;
      await previous?.dispose();

      final controller = CameraController(
        detectedCameras.first,
        widget.resolution,
        detectedCameras[safeIndex],
        ResolutionPreset.high,
        enableAudio: false,
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }

      setState(() {
        cameras = detectedCameras;
        _selectedCameraIndex = safeIndex;
        cameraController = controller;
      });
    } catch (e) {
      debugPrint('Camera setup error: $e');
      if (mounted) {
        setState(() => _errorMessage = 'Unable to open camera: $e');
      }
    }
  }
}
