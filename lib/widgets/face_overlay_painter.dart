import 'package:flutter/material.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

class FaceOverlayPainter extends CustomPainter {
  final Face? face;
  final Size imageSize;
  final InputImageRotation rotation;

  FaceOverlayPainter({
    required this.face,
    required this.imageSize,
    required this.rotation,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (face == null) return;

    final Paint paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0
      ..color = Colors.greenAccent;

    // We also draw the forehead ROI that we are watching
    final Paint roiPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..color = Colors.redAccent.withOpacity(0.7);

    final double scaleX = size.width / imageSize.width;
    final double scaleY = size.height / imageSize.height;

    Rect scaleRect(Rect rect) {
      return Rect.fromLTRB(
        rect.left * scaleX,
        rect.top * scaleY,
        rect.right * scaleX,
        rect.bottom * scaleY,
      );
    }

    // This handles rotation based on whether the camera is front facing, etc.
    // For simplicity, assuming the preview widget handles natural orientation, 
    // we just scale the face bounding box to the display size.
    // (In robust setups, coordinates must be transformed based on image rotation).
    // The native CameraPreview often rotates it for us, so simple scaling usually suffices 
    // if imageSize given is adjusted for rotation.
    
    // Swap width/height if 90/270 degrees
    bool isRotated = rotation == InputImageRotation.rotation90deg || rotation == InputImageRotation.rotation270deg;
    
    double scaledScaleX = size.width / (isRotated ? imageSize.height : imageSize.width);
    double scaledScaleY = size.height / (isRotated ? imageSize.width : imageSize.height);

    double translateX(double x) {
      switch (rotation) {
        case InputImageRotation.rotation90deg:
          return x * scaledScaleX;
        case InputImageRotation.rotation270deg:
          return size.width - (x * scaledScaleX);
        case InputImageRotation.rotation180deg:
          return size.width - (x * scaledScaleX);
        case InputImageRotation.rotation0deg:
        default:
          return size.width - (x * scaledScaleX); // Mirror front camera X
      }
    }

    double translateY(double y) {
      switch (rotation) {
        case InputImageRotation.rotation90deg:
          return y * scaledScaleY;
        case InputImageRotation.rotation270deg:
          return size.height - (y * scaledScaleY);
        case InputImageRotation.rotation180deg:
          return size.height - (y * scaledScaleY);
        case InputImageRotation.rotation0deg:
        default:
          return y * scaledScaleY;
      }
    }

    final box = face!.boundingBox;

    // Calculate forehead ROI correctly mirroring standard front-cam mirror logic
    final double roiWidth = box.width * 0.4;
    final double roiHeight = box.height * 0.2;
    final double roiLeft = box.left + (box.width - roiWidth) / 2.0;
    final double roiTop = box.top + (box.height * 0.05);

    final transformedBox = Rect.fromLTRB(
      translateX(box.right),
      translateY(box.top),
      translateX(box.left),
      translateY(box.bottom),
    );

    final transformedRoi = Rect.fromLTRB(
      translateX(roiLeft + roiWidth),
      translateY(roiTop),
      translateX(roiLeft),
      translateY(roiTop + roiHeight),
    );

    canvas.drawRect(transformedBox, paint);
    canvas.drawRect(transformedRoi, roiPaint);
  }

  @override
  bool shouldRepaint(FaceOverlayPainter oldPainter) {
    return oldPainter.face != face || oldPainter.imageSize != imageSize;
  }
}
