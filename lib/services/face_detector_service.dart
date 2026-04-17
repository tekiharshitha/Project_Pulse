import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'platform_stub.dart';
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

class FaceDetectorService {
  final FaceDetector _faceDetector = FaceDetector(
    options: FaceDetectorOptions(
      enableContours: false,
      enableLandmarks: false,
      enableClassification: false,
      enableTracking: true,
      performanceMode: FaceDetectorMode.fast, // prioritize speed over accuracy
    ),
  );

  final _orientations = {
    DeviceOrientation.portraitUp: 0,
    DeviceOrientation.landscapeLeft: 90,
    DeviceOrientation.portraitDown: 180,
    DeviceOrientation.landscapeRight: 270,
  };

  bool _isProcessing = false;

  Future<Face?> processCameraImage(CameraImage image, CameraController controller) async {
    if (_isProcessing) return null;
    _isProcessing = true;

    try {
      // Don't attempt native camera image conversion on web.
      if (kIsWeb) return null;

      final inputImage = _inputImageFromCameraImage(image, controller);
      if (inputImage == null) return null;

      final faces = await _faceDetector.processImage(inputImage);
      
      if (faces.isNotEmpty) {
        // Return the first detected face (usually the largest/closest)
        return faces.first;
      }
    } catch (e) {
      debugPrint('Error detecting faces: $e');
    } finally {
      _isProcessing = false;
    }
    
    return null;
  }

  InputImage? _inputImageFromCameraImage(
      CameraImage image, CameraController? controller) {
    if (controller == null) return null;

    final camera = controller.description;
    final sensorOrientation = camera.sensorOrientation;
    
    InputImageRotation? rotation;
  if (!kIsWeb && isIOS) {
      rotation = InputImageRotationValue.fromRawValue(sensorOrientation);
  } else if (!kIsWeb && isAndroid) {
      var rotationCompensation = _orientations[controller.value.deviceOrientation];
      if (rotationCompensation == null) return null;
      if (camera.lensDirection == CameraLensDirection.front) {
        // front-facing
        rotationCompensation = (sensorOrientation + rotationCompensation) % 360;
      } else {
        // back-facing
        rotationCompensation =
            (sensorOrientation - rotationCompensation + 360) % 360;
      }
      rotation = InputImageRotationValue.fromRawValue(rotationCompensation);
    }
    if (rotation == null) return null;

    final format = InputImageFormatValue.fromRawValue(image.format.raw);
    if (format == null ||
  (!kIsWeb && isAndroid && format != InputImageFormat.nv21 && format != InputImageFormat.yuv420) ||
  (!kIsWeb && isIOS && format != InputImageFormat.bgra8888)) {
      return null;
    }

    if (image.planes.isEmpty) return null;

    // For Android (YUV420) convert planes to NV21 byte layout expected by ML Kit
    if (isAndroid) {
      try {
        final nv21 = _convertYUV420ToNV21(image);
        return InputImage.fromBytes(
          bytes: nv21,
          metadata: InputImageMetadata(
            size: Size(image.width.toDouble(), image.height.toDouble()),
            rotation: rotation,
            format: InputImageFormat.nv21,
            bytesPerRow: image.planes[0].bytesPerRow,
          ),
        );
      } catch (e) {
        debugPrint('Failed to convert YUV420 to NV21: $e');
        return null;
      }
    }

    // For iOS BGRA, the first plane contains BGRA bytes
    if (isIOS) {
      return InputImage.fromBytes(
        bytes: image.planes[0].bytes,
        metadata: InputImageMetadata(
          size: Size(image.width.toDouble(), image.height.toDouble()),
          rotation: rotation,
          format: InputImageFormat.bgra8888,
          bytesPerRow: image.planes[0].bytesPerRow,
        ),
      );
    }

    return null;
  }

  /// Convert YUV420 (CameraImage.planes) to NV21 byte buffer which ML Kit
  /// expects on Android. This interleaves V and U bytes after the Y plane.
  Uint8List _convertYUV420ToNV21(CameraImage image) {
    final Plane yPlane = image.planes[0];
    final Plane uPlane = image.planes[1];
    final Plane vPlane = image.planes[2];

    final int ySize = yPlane.bytes.length;
    final int uSize = uPlane.bytes.length;
    final int vSize = vPlane.bytes.length;

    final nv21 = Uint8List(ySize + uSize + vSize);
    int index = 0;

    // copy Y
    nv21.setRange(0, ySize, yPlane.bytes);
    index = ySize;

    // Interleave V and U (NV21 = Y + VU)
    for (int i = 0; i < vSize && (index + 1) < nv21.length; i++) {
      nv21[index++] = vPlane.bytes[i];
      if (index < nv21.length) nv21[index++] = uPlane.bytes[i];
    }

    return nv21;
  }

  void dispose() {
    _faceDetector.close();
  }
}
