import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb, debugPrint;
import 'platform_stub.dart';
import 'package:camera/camera.dart';

class CameraService {
  CameraController? _controller;
  CameraController? get controller => _controller;

  final _imageStreamController = StreamController<CameraImage>.broadcast();
  Stream<CameraImage> get imageStream => _imageStreamController.stream;

  bool _isInitialized = false;
  bool get isInitialized => _isInitialized;

  List<CameraDescription> _cameras = [];

  Future<void> initialize() async {
    if (_isInitialized) return;

    try {
      _cameras = await availableCameras();
      
      // Find front camera
      final frontCamera = _cameras.firstWhere(
        (camera) => camera.lensDirection == CameraLensDirection.front,
        orElse: () => _cameras.first,
      );

      _controller = CameraController(
        frontCamera,
        ResolutionPreset.low, // Lower resolution is better for >30fps processing
        enableAudio: false,
    imageFormatGroup: (!kIsWeb && isAndroid)
      ? ImageFormatGroup.yuv420
      : ImageFormatGroup.bgra8888,
      );

      await _controller!.initialize();
      
      // Lock focus and exposure if possible
      try {
        await _controller!.setFocusMode(FocusMode.locked);
        await _controller!.setExposureMode(ExposureMode.locked);
      } catch (e) {
        debugPrint('Failed to lock focus/exposure: $e');
      }

      _isInitialized = true;
    } catch (e) {
      debugPrint('Camera initialization error: $e');
      rethrow;
    }
  }

  Future<void> startImageStream() async {
    if (_controller == null || !_controller!.value.isInitialized) return;
    if (_controller!.value.isStreamingImages) return;

    // On web the camera plugin may not support image streaming.
    if (kIsWeb) {
      debugPrint('startImageStream: image streaming is not supported on web for this controller.');
      return;
    }

    try {
      await _controller!.startImageStream((CameraImage image) {
        _imageStreamController.add(image);
      });
    } catch (e) {
      debugPrint('Failed to start image stream: $e');
    }
  }

  Future<void> stopImageStream() async {
    if (_controller != null && _controller!.value.isStreamingImages) {
      await _controller!.stopImageStream();
    }
  }

  void dispose() {
    stopImageStream();
    _controller?.dispose();
    _imageStreamController.close();
    _isInitialized = false;
  }
}
