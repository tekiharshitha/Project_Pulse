import 'dart:async';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:permission_handler/permission_handler.dart';

import '../services/camera_service.dart';
import '../services/face_detector_service.dart';
import '../services/signal_processor.dart';
import '../services/ai_inference_service.dart';
import '../widgets/face_overlay_painter.dart';
import '../widgets/pulse_chart.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final CameraService _cameraService = CameraService();
  final FaceDetectorService _faceDetectorService = FaceDetectorService();
  final SignalProcessor _signalProcessor = SignalProcessor();
  final AIInferenceService _aiService = AIInferenceService();

  bool _isInitializing = true;
  Face? _currentFace;
  
  // AI State Variables
  double? _bpm;
  double _signalQuality = 0.0;
  String _stressLevel = "--";
  List<double> _waveform = [];
  Timer? _metricsTimer;

  String get _statusText {
    if (_currentFace == null) return "AI: Face not detected. Please face the camera.";
    if (!_signalProcessor.isReady) return "AI: Processing pulses... Please hold still (${_signalProcessor.bufferLength}/256)";
    
    if (_signalQuality < 0.3) return "AI: Poor quality. Increase lighting or stay still.";
    if (_signalQuality < 0.7) return "AI: Moderate signal. Gathering more data.";
    return "AI: Stable connection. Monitoring viltals.";
  }

  @override
  void initState() {
    super.initState();
    _initSystem();
  }

  Future<void> _initSystem() async {
    final status = await Permission.camera.request();
    if (!status.isGranted) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Camera permission is required')),
        );
      }
      return;
    }

    await _aiService.initialize();
    await _cameraService.initialize();
    
    _cameraService.imageStream.listen((CameraImage image) async {
      final face = await _faceDetectorService.processCameraImage(
        image, 
        _cameraService.controller!
      );
      
      if (mounted) {
        setState(() {
          _currentFace = face;
        });

        if (face != null) {
          _signalProcessor.processFrame(image, face);
        }
      }
    });

    await _cameraService.startImageStream();

    _metricsTimer = Timer.periodic(const Duration(milliseconds: 500), (timer) {
      if (!mounted) return;
      
      setState(() {
        _waveform = _signalProcessor.getNormalizedWaveform();
        final rawData = _signalProcessor.computeFeatures();
        
        if (rawData != null) {
          // AI INFERENCE AUGMENTATION
          final aiResult = _aiService.analyzeFeatures(
            normalizedWaveform: _waveform,
            baseBpm: rawData.bpm,
            rmssd: rawData.rmssd,
            rawAmplitude: rawData.amplitude,
          );
          
          _bpm = aiResult.refinedBpm;
          _signalQuality = aiResult.signalQuality;
          _stressLevel = aiResult.stressLevel;
        }
      });
    });

    setState(() {
      _isInitializing = false;
    });
  }

  @override
  void dispose() {
    _metricsTimer?.cancel();
    _cameraService.dispose();
    _faceDetectorService.dispose();
    _aiService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_isInitializing || _cameraService.controller == null) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(child: CircularProgressIndicator(color: Colors.redAccent)),
      );
    }

    final size = MediaQuery.of(context).size;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Transform.scale(
            scale: 1.0,
            child: Center(
              child: CameraPreview(_cameraService.controller!),
            ),
          ),
          if (_currentFace != null)
             Positioned.fill(
                child: CustomPaint(
                  painter: FaceOverlayPainter(
                    face: _currentFace,
                    imageSize: Size(
                      _cameraService.controller!.value.previewSize!.height,
                      _cameraService.controller!.value.previewSize!.width,
                    ),
                    rotation: InputImageRotation.rotation270deg,
                  ),
                ),
             ),
          SafeArea(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _buildTopPanel(),
                _buildBottomPanel(size),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopPanel() {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      decoration: BoxDecoration(
        color: Colors.black54,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white24),
      ),
      child: Column(
        children: [
          const Text(
            "PulseCam AI",
            style: TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _statusText,
            style: TextStyle(
              color: _currentFace != null && _signalQuality > 0.5
                  ? Colors.greenAccent 
                  : Colors.orangeAccent,
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomPanel(Size size) {
    return Container(
      height: 320,
      width: size.width,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [
            Colors.black.withOpacity(0.95),
            Colors.black.withOpacity(0.0),
          ],
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          // AI Stats Row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _buildMetricPill("Quality", "${(_signalQuality * 100).toStringAsFixed(0)}%", 
                _signalQuality > 0.7 ? Colors.blueAccent : Colors.orangeAccent),
              _buildMetricPill("Stress", _stressLevel, 
                _stressLevel == "Low" ? Colors.greenAccent : (_stressLevel == "High" ? Colors.redAccent : Colors.orangeAccent)),
            ],
          ),
          const SizedBox(height: 20),
          
          // BPM Display
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              const Icon(Icons.favorite, color: Colors.redAccent, size: 48),
              const SizedBox(width: 12),
              Text(
                _bpm != null ? _bpm!.toStringAsFixed(0) : "--",
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 72,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                "BPM",
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 24,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          
          const SizedBox(height: 24),
          
          // Chart
          SizedBox(
            height: 80,
            child: _waveform.isEmpty 
              ? const SizedBox.shrink()
              : PulseChart(dataPoints: _waveform),
          ),
        ],
      ),
    );
  }

  Widget _buildMetricPill(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.5)),
      ),
      child: Row(
        children: [
          Text(
            "$label: ",
            style: const TextStyle(color: Colors.white70, fontSize: 14),
          ),
          Text(
            value,
            style: TextStyle(color: color, fontSize: 16, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }
}
