import 'dart:math' as math;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'platform_stub.dart';
import 'package:camera/camera.dart';
import 'package:fftea/fftea.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

class SignalData {
  final double bpm;
  final double rmssd;
  final double amplitude;

  SignalData({required this.bpm, required this.rmssd, required this.amplitude});
}

class SignalProcessor {
  // rPPG constants
  static const int _windowSize = 256; // Power of 2 for FFT
  static const double _minHz = 0.7; // ~42 BPM
  static const double _maxHz = 4.0; // ~240 BPM

  final List<double> _greenValues = [];
  final List<DateTime> _timestamps = [];
  
  bool get isReady => _greenValues.length >= _windowSize;
  int get bufferLength => _greenValues.length;

  /// Process an incoming camera frame given the detected face bounding box.
  /// Extracts the average Green pixel value from the forehead ROI.
  void processFrame(CameraImage image, Face face) {
    if (image.planes.isEmpty) return;

    // Estimate forehead region
    // The face bounding box typically covers eyebrows to chin.
    // We take the top 20-30% of the bounding box, centered horizontally.
    final box = face.boundingBox;
    
    // Safety checks for bounds
    if (box.top < 0 || box.left < 0 || box.right > image.width || box.bottom > image.height) return;

    final double roiWidth = box.width * 0.4;
    final double roiHeight = box.height * 0.2;
    final double roiLeft = box.left + (box.width - roiWidth) / 2.0;
    final double roiTop = box.top + (box.height * 0.05); // slightly below the very top

    final int startX = roiLeft.toInt().clamp(0, image.width - 1);
    final int startY = roiTop.toInt().clamp(0, image.height - 1);
    final int endX = (roiLeft + roiWidth).toInt().clamp(0, image.width - 1);
    final int endY = (roiTop + roiHeight).toInt().clamp(0, image.height - 1);

    double greenSum = 0;
    int pixelCount = 0;
    
    // Performance Optimization: Subsampling
    // Instead of iterating every pixel, we skip some to maintain 30FPS in Dart.
    const int step = 2; 

  if (!kIsWeb && isAndroid && image.format.group == ImageFormatGroup.yuv420) {
      // In YUV420, the Y plane (Luminance) is highly correlated with the Green channel.
      // For rPPG, using the Y channel directly is often sufficient and extremely fast!
      // Y plane is planes[0].
      final yPlane = image.planes[0];
      final bytesPerRow = yPlane.bytesPerRow;
      final bytes = yPlane.bytes;

      for (int y = startY; y < endY; y += step) {
        int rowOffset = y * bytesPerRow;
        for (int x = startX; x < endX; x += step) {
          int index = rowOffset + x;
          if (index < bytes.length) {
            greenSum += bytes[index];
            pixelCount++;
          }
        }
      }
  } else if (!kIsWeb && isIOS && image.format.group == ImageFormatGroup.bgra8888) {
      // BGRA format. Each pixel is 4 bytes: B, G, R, A.
      final plane = image.planes[0];
      final bytesPerRow = plane.bytesPerRow;
      final bytes = plane.bytes;

      for (int y = startY; y < endY; y += step) {
        int rowOffset = y * bytesPerRow;
        for (int x = startX; x < endX; x += step) {
          int index = rowOffset + (x * 4);
          if (index + 1 < bytes.length) {
            // Index 0: B, Index 1: G, Index 2: R, Index 3: A
            greenSum += bytes[index + 1]; 
            pixelCount++;
          }
        }
      }
    } else {
      // Unsupported format for direct byte manipulation. Avoid crashing.
      return;
    }

    if (pixelCount > 0) {
      final avgGreen = greenSum / pixelCount;
      _greenValues.add(avgGreen);
      _timestamps.add(DateTime.now());

      if (_greenValues.length > _windowSize) {
        _greenValues.removeAt(0);
        _timestamps.removeAt(0);
      }
    }
  }


  /// Calculates the BPM and HRV features using FFT
  SignalData? computeFeatures() {
    if (!isReady) return null;

    final duration = _timestamps.last.difference(_timestamps.first).inMilliseconds;
    if (duration == 0) return null;
    final double fps = (_windowSize - 1) / (duration / 1000.0);

    if (fps < 5) return null;

    List<double> signal = List.from(_greenValues);
    
    // Calculate raw amplitude before detrending
    double rawMax = signal.reduce(math.max);
    double rawMin = signal.reduce(math.min);
    double rawAmplitude = rawMax - rawMin;

    double mean = signal.reduce((a, b) => a + b) / signal.length;
    for (int i = 0; i < signal.length; i++) {
      signal[i] -= mean;
    }

    // Peak detection for RR intervals (HRV - RMSSD)
    // Find local maxima to measure beat-to-beat variations
    List<int> peakIndices = [];
    for (int i = 1; i < signal.length - 1; i++) {
      if (signal[i] > signal[i - 1] && signal[i] > signal[i + 1] && signal[i] > (rawAmplitude * 0.1)) {
        peakIndices.add(i);
      }
    }

    double rmssd = 0;
    if (peakIndices.length > 2) {
      List<double> rrIntervalsMs = [];
      for (int i = 1; i < peakIndices.length; i++) {
        double intervalFrames = (peakIndices[i] - peakIndices[i - 1]).toDouble();
        double intervalSecs = intervalFrames / fps;
        rrIntervalsMs.add(intervalSecs * 1000.0);
      }

      double sumSqDiff = 0;
      for (int i = 1; i < rrIntervalsMs.length; i++) {
        double diff = rrIntervalsMs[i] - rrIntervalsMs[i - 1];
        sumSqDiff += (diff * diff);
      }
      rmssd = math.sqrt(sumSqDiff / (rrIntervalsMs.length - 1));
    }

    // Apply Hamming Window
    for (int i = 0; i < signal.length; i++) {
      signal[i] *= 0.54 - 0.46 * math.cos((2 * math.pi * i) / (signal.length - 1));
    }

    final fft = FFT(_windowSize);
    final freqs = fft.realFft(signal);
    
    double maxMagnitude = 0;
    int maxIndex = -1;
    final double freqResolution = fps / _windowSize;

    for (int i = 1; i < freqs.length; i++) {
        final real = freqs[i].x;
        final imag = freqs[i].y;
        final magnitude = math.sqrt(real * real + imag * imag);

        final frequency = i * freqResolution;

        if (frequency >= _minHz && frequency <= _maxHz) {
          if (magnitude > maxMagnitude) {
            maxMagnitude = magnitude;
            maxIndex = i;
          }
        }
    }

    if (maxIndex != -1) {
      final peakFrequency = maxIndex * freqResolution;
      final bpm = peakFrequency * 60;
      return SignalData(bpm: bpm, rmssd: rmssd, amplitude: rawAmplitude);
    }

    return null;
  }

  /// Returns the normalized recent signal for visualization in the UI.
  List<double> getNormalizedWaveform() {
    if (_greenValues.isEmpty) return [];
    
    final List<double> signal = List.from(_greenValues);
    if (signal.length < 2) return signal;

    double minVal = signal.reduce(math.min);
    double maxVal = signal.reduce(math.max);
    double range = maxVal - minVal;
    if (range == 0) range = 1;

    for (int i = 0; i < signal.length; i++) {
      signal[i] = ((signal[i] - minVal) / range) * 2 - 1; // Normalize between -1 and 1
    }
    
    return signal;
  }

  void clearReplicas() {
    _greenValues.clear();
    _timestamps.clear();
  }
}
