import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:path/path.dart' as p;

List<CameraDescription> _cameras = [];

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  _cameras = await availableCameras();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: PanicDemoPage(),
    );
  }
}

class PanicDemoPage extends StatefulWidget {
  const PanicDemoPage({super.key});

  @override
  State<PanicDemoPage> createState() => _PanicDemoPageState();
}

class _PanicDemoPageState extends State<PanicDemoPage> {
  CameraController? _controller;
  bool _isRecording = false;
  bool _isInitializingCamera = false;
  String? _lastVideoPath;
  String? _errorMsg;

  DateTime? _stopLongPressStart;

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _initCamera() async {
    try {
      setState(() {
        _isInitializingCamera = true;
        _errorMsg = null;
      });

      // Pedir permisos
      final camStatus = await Permission.camera.request();
      final micStatus = await Permission.microphone.request();
      final storageStatus = await Permission.storage.request();

      if (!camStatus.isGranted ||
          !micStatus.isGranted ||
          !storageStatus.isGranted) {
        setState(() {
          _errorMsg =
          'Se necesitan permisos de cámara, micrófono y almacenamiento para grabar.';
          _isInitializingCamera = false;
        });
        return;
      }

      if (_cameras.isEmpty) {
        setState(() {
          _errorMsg = 'No se encontraron cámaras en el dispositivo.';
          _isInitializingCamera = false;
        });
        return;
      }

      final backCamera = _cameras.firstWhere(
            (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => _cameras.first,
      );

      final controller = CameraController(
        backCamera,
        ResolutionPreset.medium,
        enableAudio: true,
      );

      await controller.initialize();

      if (!mounted) return;

      _controller?.dispose();
      _controller = controller;

      setState(() {
        _isInitializingCamera = false;
      });
    } catch (e) {
      setState(() {
        _errorMsg = 'Error inicializando cámara: $e';
        _isInitializingCamera = false;
      });
    }
  }

  Future<void> _startEmergencyRecording() async {
    if (_isRecording) return;

    // Si la cámara no está lista, inicializarla primero
    if (_controller == null || !_controller!.value.isInitialized) {
      await _initCamera();
      if (_controller == null || !_controller!.value.isInitialized) {
        // Hubo error o no dio permisos
        return;
      }
    }

    try {
      await _controller!.startVideoRecording();
      setState(() {
        _isRecording = true;
        _lastVideoPath = null;
      });
      _showSnackBar('🔴 Grabando emergencia...');
    } catch (e) {
      _showSnackBar('Error al iniciar grabación: $e');
    }
  }

  Future<void> _stopEmergencyRecording() async {
    if (_controller == null ||
        !_controller!.value.isInitialized ||
        !_controller!.value.isRecordingVideo) {
      return;
    }

    try {
      final XFile rawFile = await _controller!.stopVideoRecording();

      // Carpeta pública: /storage/emulated/0/Download/PanicSOS
      final Directory baseDir = Directory('/storage/emulated/0/Download');
      if (!await baseDir.exists()) {
        await baseDir.create(recursive: true);
      }

      final String dirPath = p.join(baseDir.path, 'PanicSOS');
      await Directory(dirPath).create(recursive: true);

      final String fileName = '${DateTime.now().millisecondsSinceEpoch}.mp4';
      final String newPath = p.join(dirPath, fileName);

      final File movedFile = await File(rawFile.path).copy(newPath);

      setState(() {
        _isRecording = false;
        _lastVideoPath = movedFile.path;
      });

      _showSnackBar('✅ Grabación guardada en:\n${movedFile.path}');
    } catch (e) {
      _showSnackBar('Error al detener grabación: $e');
      setState(() {
        _isRecording = false;
      });
    }
  }

  void _onStopLongPressStart(LongPressStartDetails details) {
    if (!_isRecording) return;
    _stopLongPressStart = DateTime.now();
  }

  Future<void> _onStopLongPressEnd(LongPressEndDetails details) async {
    if (!_isRecording || _stopLongPressStart == null) return;

    final held = DateTime.now().difference(_stopLongPressStart!);
    _stopLongPressStart = null;

    if (held.inSeconds >= 3) {
      await _stopEmergencyRecording();
    } else {
      _showSnackBar('Mantén presionado al menos 3 segundos para detener.');
    }
  }

  void _showSnackBar(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white, // pantalla en blanco
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (_errorMsg != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16.0),
                    child: Text(
                      _errorMsg!,
                      style: const TextStyle(color: Colors.red),
                      textAlign: TextAlign.center,
                    ),
                  ),
                if (_isInitializingCamera)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 16.0),
                    child: Text(
                      'Inicializando cámara...',
                      style: TextStyle(fontSize: 14),
                    ),
                  ),
                Text(
                  _isRecording ? 'EMERGENCIA EN CURSO' : 'Modo seguro',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: _isRecording ? Colors.red : Colors.black87,
                  ),
                ),
                const SizedBox(height: 32),
                // Botón SOS
                GestureDetector(
                  onTap: _isRecording
                      ? null
                      : () async {
                    await _startEmergencyRecording();
                  },
                  child: Container(
                    width: 180,
                    height: 180,
                    decoration: BoxDecoration(
                      color: _isRecording ? Colors.red.shade200 : Colors.red,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.2),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    alignment: Alignment.center,
                    child: const Text(
                      'SOS',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 48,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 4,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 32),
                // Botón de detener con long press 3 segundos
                Opacity(
                  opacity: _isRecording ? 1.0 : 0.4,
                  child: IgnorePointer(
                    ignoring: !_isRecording,
                    child: GestureDetector(
                      onLongPressStart: _onStopLongPressStart,
                      onLongPressEnd: _onStopLongPressEnd,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 24, vertical: 16),
                        decoration: BoxDecoration(
                          color: Colors.black87,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Text(
                          'Mantén presionado 3 segundos\npara DETENER',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                if (_lastVideoPath != null) ...[
                  const Text(
                    'Última grabación guardada:',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _lastVideoPath!,
                    style: const TextStyle(fontSize: 11),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Este archivo se guarda en la carpeta\nDownload/PanicSOS del dispositivo.',
                    style: TextStyle(fontSize: 11),
                    textAlign: TextAlign.center,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
