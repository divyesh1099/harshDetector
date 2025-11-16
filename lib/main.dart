// lib/main.dart

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:device_policy_manager/device_policy_manager.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:tensorflow_face_verification/tensorflow_face_verification.dart';

/// Simple model for a registered face
class FaceEntry {
  final String id;
  final String name;
  final String imagePath; // stored photo file
  final bool isBlocked;   // true → block this person
  final List<double> embedding; // 128D FaceNet vector

  FaceEntry({
    required this.id,
    required this.name,
    required this.imagePath,
    required this.isBlocked,
    required this.embedding,
  });

  FaceEntry copyWith({
    String? name,
    String? imagePath,
    bool? isBlocked,
    List<double>? embedding,
  }) {
    return FaceEntry(
      id: id,
      name: name ?? this.name,
      imagePath: imagePath ?? this.imagePath,
      isBlocked: isBlocked ?? this.isBlocked,
      embedding: embedding ?? this.embedding,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'imagePath': imagePath,
    'isBlocked': isBlocked,
    'embedding': embedding,
  };

  factory FaceEntry.fromJson(Map<String, dynamic> json) {
    final embRaw = json['embedding'] as List<dynamic>;
    return FaceEntry(
      id: json['id'] as String,
      name: json['name'] as String,
      imagePath: json['imagePath'] as String,
      isBlocked: json['isBlocked'] as bool,
      embedding: embRaw.map((e) => (e as num).toDouble()).toList(),
    );
  }
}

/// Local JSON storage for faces
class FaceStorage {
  static const _fileName = 'faces.json';

  late File _file;
  final List<FaceEntry> _faces = [];

  Future<void> init() async {
    final dir = await getApplicationDocumentsDirectory();
    _file = File('${dir.path}/$_fileName');

    if (await _file.exists()) {
      try {
        final txt = await _file.readAsString();
        if (txt.trim().isNotEmpty) {
          final decoded = jsonDecode(txt) as Map<String, dynamic>;
          final facesJson = decoded['faces'] as List<dynamic>? ?? [];
          _faces
            ..clear()
            ..addAll(
              facesJson
                  .map((e) => FaceEntry.fromJson(e as Map<String, dynamic>)),
            );
        }
      } catch (_) {
        // Corrupt file → start fresh
        _faces.clear();
      }
    } else {
      await _file.create(recursive: true);
    }
  }

  List<FaceEntry> get faces => List.unmodifiable(_faces);

  List<FaceEntry> get blockedFaces =>
      _faces.where((f) => f.isBlocked).toList(growable: false);

  List<FaceEntry> get allowedFaces =>
      _faces.where((f) => !f.isBlocked).toList(growable: false);

  Future<void> _save() async {
    final jsonMap = {
      'faces': _faces.map((f) => f.toJson()).toList(),
    };
    await _file.writeAsString(jsonEncode(jsonMap));
  }

  Future<void> addFace(FaceEntry entry) async {
    _faces.add(entry);
    await _save();
  }

  Future<void> removeFace(String id) async {
    _faces.removeWhere((f) => f.id == id);
    await _save();
  }

  Future<void> toggleBlocked(String id) async {
    final index = _faces.indexWhere((f) => f.id == id);
    if (index == -1) return;
    final current = _faces[index];
    _faces[index] = current.copyWith(isBlocked: !current.isBlocked);
    await _save();
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Init cameras: prefer front camera
  final cameras = await availableCameras();
  if (cameras.isEmpty) {
    throw Exception('No cameras available on this device');
  }
  final frontCamera = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
    orElse: () => cameras.first,
  );

  // Init FaceNet model (facenet.tflite)
  await FaceVerification.init(modelPath: 'assets/models/facenet.tflite');

  // Init storage
  final storage = FaceStorage();
  await storage.init();

  runApp(FaceGuardianApp(
    cameraDescription: frontCamera,
    storage: storage,
  ));
}

class FaceGuardianApp extends StatelessWidget {
  final CameraDescription cameraDescription;
  final FaceStorage storage;

  const FaceGuardianApp({
    super.key,
    required this.cameraDescription,
    required this.storage,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Face Guardian',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
        useMaterial3: true,
      ),
      home: HomeScreen(
        cameraDescription: cameraDescription,
        storage: storage,
      ),
    );
  }
}

class HomeScreen extends StatefulWidget {
  final CameraDescription cameraDescription;
  final FaceStorage storage;

  const HomeScreen({
    super.key,
    required this.cameraDescription,
    required this.storage,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool? _adminGranted;

  @override
  void initState() {
    super.initState();
    _checkAdmin();
  }

  Future<void> _checkAdmin() async {
    final granted = await DevicePolicyManager.isPermissionGranted();
    if (!mounted) return;
    setState(() {
      _adminGranted = granted;
    });
  }

  Future<void> _requestAdmin() async {
    final granted = await DevicePolicyManager.requestPermession(
      'harshDetector needs admin permission to lock the screen '
          'when an unauthorized face is detected.',
    );
    if (!mounted) return;
    setState(() {
      _adminGranted = granted ?? false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final adminText = _adminGranted == null
        ? 'Checking…'
        : _adminGranted == true
        ? 'Admin permission granted ✅'
        : 'Not granted. Tap Enable to allow locking.';

    return Scaffold(
      appBar: AppBar(
        title: const Text('harshDetector'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            // 🟢 Device admin status card
            Card(
              child: ListTile(
                title: const Text('Device Admin permission'),
                subtitle: Text(adminText),
                // 🔥 Hide the button once admin is granted
                trailing: (_adminGranted == true)
                    ? null
                    : ElevatedButton(
                  onPressed: _requestAdmin,
                  child: const Text('Enable'),
                ),
              ),
            ),

            const SizedBox(height: 16),

            // 🟣 Admin panel
            ElevatedButton.icon(
              onPressed: () async {
                await Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => AdminPanelScreen(
                      storage: widget.storage,
                      cameraDescription: widget.cameraDescription,
                    ),
                  ),
                );
                setState(() {}); // refresh counts
              },
              icon: const Icon(Icons.admin_panel_settings),
              label: const Text('Admin Panel (manage faces)'),
            ),

            const SizedBox(height: 16),

            // 🔴 Guard mode
            ElevatedButton.icon(
              onPressed: () async {
                final granted =
                    _adminGranted == true ||
                        await DevicePolicyManager.isPermissionGranted();

                if (!granted && mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Admin permission not granted. App cannot lock the screen yet.',
                      ),
                    ),
                  );
                }

                await Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => GuardScreen(
                      storage: widget.storage,
                      cameraDescription: widget.cameraDescription,
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.privacy_tip),
              label: const Text('Start Guard Mode'),
            ),

            const SizedBox(height: 24),

            Text(
              'harshDetector keeps Harsh away from your phone 😈📱\n\n'
                  '• Admin permission lets the app lock the device.\n'
                  '• Guard Mode only works while the app is open.\n'
                  '• All face checks run locally on this device.',
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class AdminPanelScreen extends StatefulWidget {
  final FaceStorage storage;
  final CameraDescription cameraDescription;

  const AdminPanelScreen({
    super.key,
    required this.storage,
    required this.cameraDescription,
  });

  @override
  State<AdminPanelScreen> createState() => _AdminPanelScreenState();
}

class _AdminPanelScreenState extends State<AdminPanelScreen> {
  bool _isSaving = false;

  @override
  Widget build(BuildContext context) {
    final faces = widget.storage.faces;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin Panel'),
      ),
      body: Stack(
        children: [
          Column(
            children: [
              ListTile(
                title: const Text('Registered faces'),
                subtitle: Text(
                    'Total: ${faces.length} • Blocked: ${widget.storage.blockedFaces.length}'),
              ),
              const Divider(height: 1),
              Expanded(
                child: faces.isEmpty
                    ? const Center(
                  child: Text('No faces registered yet.'),
                )
                    : ListView.separated(
                  itemCount: faces.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final face = faces[index];
                    return ListTile(
                      leading: CircleAvatar(
                        child: Text(face.name.isNotEmpty
                            ? face.name[0].toUpperCase()
                            : '?'),
                      ),
                      title: Text(face.name),
                      subtitle: Text(
                        face.isBlocked ? 'BLOCKED' : 'ALLOWED',
                        style: TextStyle(
                          color: face.isBlocked
                              ? Colors.red
                              : Colors.green,
                        ),
                      ),
                      trailing: Wrap(
                        spacing: 8,
                        children: [
                          IconButton(
                            icon: Icon(
                              face.isBlocked
                                  ? Icons.lock_person
                                  : Icons.lock_open,
                            ),
                            onPressed: () async {
                              await widget.storage
                                  .toggleBlocked(face.id);
                              setState(() {});
                            },
                            tooltip: face.isBlocked
                                ? 'Mark as allowed'
                                : 'Mark as blocked',
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete),
                            onPressed: () async {
                              await widget.storage.removeFace(face.id);
                              setState(() {});
                            },
                            tooltip: 'Delete face',
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
          if (_isSaving)
            Container(
              color: Colors.black.withOpacity(0.4),
              child: const Center(
                child: CircularProgressIndicator(),
              ),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _isSaving ? null : _addFaceFlow,
        icon: const Icon(Icons.add_a_photo),
        label: const Text('Add face'),
      ),
    );
  }

  Future<void> _addFaceFlow() async {
    // 1) Ask for name + blocked/allowed
    final config = await showDialog<_NewFaceConfig>(
      context: context,
      builder: (context) => const _AddFaceDialog(),
    );
    if (config == null) return;

    // 2) Capture face photo
    final imagePath = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => CaptureFaceScreen(
          cameraDescription: widget.cameraDescription,
          title: 'Capture face of ${config.name}',
        ),
      ),
    );

    if (imagePath == null) return;

    setState(() => _isSaving = true);
    try {
      final file = File(imagePath);

      // 3) Extract face region & embedding using FaceVerification
      final faceImage =
      await FaceVerification.instance.extractFaceRegion(file);
      if (faceImage == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('No face detected. Try again.')),
          );
        }
        return;
      }

      final embedding =
      await FaceVerification.instance.extractFaceEmbedding(faceImage);

      final entry = FaceEntry(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        name: config.name,
        imagePath: imagePath,
        isBlocked: config.isBlocked,
        embedding: embedding,
      );

      await widget.storage.addFace(entry);

      if (mounted) {
        setState(() {});
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                'Saved face for ${config.name} as ${config.isBlocked ? 'BLOCKED' : 'ALLOWED'}.'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error saving face: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }
}

class _NewFaceConfig {
  final String name;
  final bool isBlocked;
  const _NewFaceConfig({required this.name, required this.isBlocked});
}

class _AddFaceDialog extends StatefulWidget {
  const _AddFaceDialog();

  @override
  State<_AddFaceDialog> createState() => _AddFaceDialogState();
}

class _AddFaceDialogState extends State<_AddFaceDialog> {
  final _controller = TextEditingController();
  bool _isBlocked = true;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('New face'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _controller,
            decoration: const InputDecoration(
              labelText: 'Person name',
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Expanded(child: Text('Blocked (cannot use phone)')),
              Switch(
                value: _isBlocked,
                onChanged: (v) => setState(() => _isBlocked = v),
              ),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop<_NewFaceConfig>(null),
          child: const Text('CANCEL'),
        ),
        ElevatedButton(
          onPressed: () {
            final name = _controller.text.trim();
            if (name.isEmpty) return;
            Navigator.of(context).pop<_NewFaceConfig>(
              _NewFaceConfig(name: name, isBlocked: _isBlocked),
            );
          },
          child: const Text('NEXT'),
        ),
      ],
    );
  }
}

/// Simple camera screen to capture a single face photo
class CaptureFaceScreen extends StatefulWidget {
  final CameraDescription cameraDescription;
  final String title;

  const CaptureFaceScreen({
    super.key,
    required this.cameraDescription,
    required this.title,
  });

  @override
  State<CaptureFaceScreen> createState() => _CaptureFaceScreenState();
}

class _CaptureFaceScreenState extends State<CaptureFaceScreen> {
  CameraController? _controller;
  Future<void>? _initFuture;
  bool _isCapturing = false;

  @override
  void initState() {
    super.initState();
    _controller = CameraController(
      widget.cameraDescription,
      ResolutionPreset.medium,
      enableAudio: false,
    );
    _initFuture = _controller!.initialize();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _capture() async {
    if (_controller == null || _isCapturing) return;
    setState(() => _isCapturing = true);

    try {
      await _initFuture;
      final picture = await _controller!.takePicture();
      if (!mounted) return;
      Navigator.of(context).pop<String>(picture.path);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Capture failed: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isCapturing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
      ),
      body: FutureBuilder<void>(
        future: _initFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (_controller == null || !_controller!.value.isInitialized) {
            return const Center(child: Text('Camera not available'));
          }
          return Stack(
            children: [
              Center(
                child: AspectRatio(
                  aspectRatio: _controller!.value.aspectRatio,
                  child: CameraPreview(_controller!),
                ),
              ),
              Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: ElevatedButton.icon(
                    onPressed: _isCapturing ? null : _capture,
                    icon: const Icon(Icons.camera),
                    label: const Text('Capture'),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Guard mode – periodically scans front camera and locks on blocked/unknown face
class GuardScreen extends StatefulWidget {
  final FaceStorage storage;
  final CameraDescription cameraDescription;

  const GuardScreen({
    super.key,
    required this.storage,
    required this.cameraDescription,
  });

  @override
  State<GuardScreen> createState() => _GuardScreenState();
}

class _GuardScreenState extends State<GuardScreen> {
  CameraController? _controller;
  Future<void>? _initFuture;
  Timer? _timer;
  bool _isProcessing = false;
  String _status = 'Initializing camera…';

  static const double _similarityThreshold = 0.6; // tune as needed

  @override
  void initState() {
    super.initState();
    _startCamera();
  }

  Future<void> _startCamera() async {
    _controller = CameraController(
      widget.cameraDescription,
      ResolutionPreset.low,
      enableAudio: false,
    );
    _initFuture = _controller!.initialize();
    await _initFuture;
    if (!mounted) return;
    setState(() => _status = 'Guard mode active. Scanning…');

    // Scan every 3 seconds
    _timer = Timer.periodic(const Duration(seconds: 3), (_) {
      _scanOnce();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _lockDevice(String reason) async {
    final granted = await DevicePolicyManager.isPermissionGranted();
    if (!granted) {
      if (mounted) {
        setState(() => _status =
        'Unauthorized face detected ($reason), but admin permission not granted.');
      }
      return;
    }
    await DevicePolicyManager.lockNow();
    // Device locks immediately; any status change may not be visible.
  }

  Future<void> _scanOnce() async {
    if (_isProcessing) return;
    if (_controller == null || !_controller!.value.isInitialized) return;
    if (widget.storage.faces.isEmpty) {
      if (mounted) {
        setState(() => _status =
        'Guard mode ON but no faces registered. Everyone will be treated as unknown.');
      }
    }

    _isProcessing = true;
    try {
      final picture = await _controller!.takePicture();
      final file = File(picture.path);

      final faceImg =
      await FaceVerification.instance.extractFaceRegion(file);
      // Clean up
      try {
        if (await file.exists()) {
          await file.delete();
        }
      } catch (_) {}

      if (faceImg == null) {
        if (mounted) {
          setState(() => _status = 'No face in frame. Holding…');
        }
        return;
      }

      final embedding =
      await FaceVerification.instance.extractFaceEmbedding(faceImg);

      // Compare to all stored faces and find best match
      FaceEntry? bestMatch;
      double bestScore = -1;

      for (final face in widget.storage.faces) {
        final score = await FaceVerification.instance.getSimilarityScore(
          face.embedding,
          embedding,
        );
        if (score > bestScore) {
          bestScore = score;
          bestMatch = face;
        }
      }

      if (!mounted) return;

      if (bestMatch == null || bestScore < _similarityThreshold) {
        // Unknown person
        setState(() => _status =
        'Unknown face detected (score=$bestScore). Locking device…');
        await _lockDevice('unknown');
      } else if (bestMatch.isBlocked) {
        setState(() => _status =
        'Blocked person "${bestMatch!.name}" detected (score=$bestScore). Locking device…');
        await _lockDevice('blocked: ${bestMatch!.name}');
      } else {
        setState(() => _status =
        'Allowed person "${bestMatch!.name}" detected (score=$bestScore).');
      }
    } catch (e) {
      if (mounted) {
        setState(() => _status = 'Error during scan: $e');
      }
    } finally {
      _isProcessing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Guard Mode'),
      ),
      body: FutureBuilder<void>(
        future: _initFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (_controller == null || !_controller!.value.isInitialized) {
            return const Center(child: Text('Camera not available'));
          }

          return Column(
            children: [
              Expanded(
                child: Center(
                  child: AspectRatio(
                    aspectRatio: _controller!.value.aspectRatio,
                    child: CameraPreview(_controller!),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  _status,
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
