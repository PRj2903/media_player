import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'dart:io' show Platform;

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Flutter Media Player',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
        useMaterial3: true,
      ),
      home: const MusicPlayerScreen(),
    );
  }
}

class MusicPlayerScreen extends StatefulWidget {
  const MusicPlayerScreen({super.key});

  @override
  State<MusicPlayerScreen> createState() => _MusicPlayerScreenState();
}

class _MusicPlayerScreenState extends State<MusicPlayerScreen> {
  final AudioPlayer _audioPlayer = AudioPlayer();
  List<PlatformFile>? _playlist;
  int _currentIndex = 0;
  bool _isPlaying = false;

  @override
  void initState() {
    super.initState();
    _audioPlayer.playerStateStream.listen((state) {
      if (mounted) {
        setState(() {
          _isPlaying = state.playing;
        });
      }
    });
  }

  @override
  void dispose() {
    _audioPlayer.dispose();
    super.dispose();
  }

  Future<void> _pickFiles() async {
    debugPrint("Attempting to pick files...");
    try {
      if (!kIsWeb && Platform.isAndroid) {
        // Request both to cover all Android versions
        Map<Permission, PermissionStatus> statuses = await [
          Permission.storage,
          Permission.audio,
        ].request();
        debugPrint("Storage: ${statuses[Permission.storage]}, Audio: ${statuses[Permission.audio]}");
      }

      // Using FileType.any can sometimes bypass filter issues on certain devices
      // We can filter the extensions manually if needed, but let's try FileType.audio first again
      // with a fallback to any if it fails.
      FilePickerResult? result = await FilePicker.pickFiles(
        type: FileType.any,
        allowMultiple: true,
        withData: kIsWeb, // Required for web to get file content
      );

      if (result != null) {
        debugPrint("Selected ${result.files.length} files");
        setState(() {
          _playlist = result.files;
          _currentIndex = 0;
        });
        _playCurrent();
      } else {
        debugPrint("Picker returned null (user likely canceled or system error)");
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Picker closed without selection')),
          );
        }
      }
    } catch (e) {
      debugPrint("Exception in _pickFiles: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    }
  }

  Future<void> _playCurrent() async {
    if (_playlist == null || _playlist!.isEmpty) return;

    final file = _playlist![_currentIndex];
    debugPrint("Playing file: ${file.name}");

    try {
      if (kIsWeb) {
        if (file.bytes != null) {
          await _audioPlayer.setAudioSource(
            AudioSource.uri(Uri.dataFromBytes(file.bytes!, mimeType: 'audio/mpeg')),
          );
        } else {
          throw Exception("File data not available on web");
        }
      } else {
        if (file.path != null) {
          await _audioPlayer.setFilePath(file.path!);
        } else {
          throw Exception("File path not available");
        }
      }
      _audioPlayer.play();
    } catch (e) {
      debugPrint("Error loading audio: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error playing file: $e')),
        );
      }
    }
  }

  void _togglePlayPause() {
    if (_isPlaying) {
      _audioPlayer.pause();
    } else {
      _audioPlayer.play();
    }
  }

  void _next() {
    if (_playlist != null && _currentIndex < _playlist!.length - 1) {
      setState(() {
        _currentIndex++;
      });
      _playCurrent();
    }
  }

  void _previous() {
    if (_playlist != null && _currentIndex > 0) {
      setState(() {
        _currentIndex--;
      });
      _playCurrent();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Media Player'),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
      ),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (_playlist != null && _playlist!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.all(16.0),
                child: Text(
                  'Playing: ${_playlist![_currentIndex].name}',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  textAlign: TextAlign.center,
                ),
              )
            else
              const Text('No music selected'),
            const SizedBox(height: 40),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  icon: const Icon(Icons.skip_previous, size: 48),
                  onPressed: _playlist != null ? _previous : null,
                ),
                IconButton(
                  icon: Icon(
                    _isPlaying ? Icons.pause_circle_filled : Icons.play_circle_filled,
                    size: 64,
                  ),
                  onPressed: _playlist != null ? _togglePlayPause : null,
                ),
                IconButton(
                  icon: const Icon(Icons.skip_next, size: 48),
                  onPressed: _playlist != null ? _next : null,
                ),
              ],
            ),
            const SizedBox(height: 20),
            StreamBuilder<Duration>(
              stream: _audioPlayer.positionStream,
              builder: (context, snapshot) {
                final position = snapshot.data ?? Duration.zero;
                final duration = _audioPlayer.duration ?? Duration.zero;
                return Column(
                  children: [
                    Slider(
                      value: position.inMilliseconds.toDouble(),
                      max: duration.inMilliseconds.toDouble() > 0
                          ? duration.inMilliseconds.toDouble()
                          : 1.0,
                      onChanged: (value) {
                        _audioPlayer.seek(Duration(milliseconds: value.toInt()));
                      },
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24.0),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(_formatDuration(position)),
                          Text(_formatDuration(duration)),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _pickFiles,
        tooltip: 'Pick Music',
        child: const Icon(Icons.library_music),
      ),
    );
  }

  String _formatDuration(Duration duration) {
    String twoDigits(int n) => n.toString().padLeft(2, "0");
    String twoDigitMinutes = twoDigits(duration.inMinutes.remainder(60));
    String twoDigitSeconds = twoDigits(duration.inSeconds.remainder(60));
    return "${twoDigits(duration.inHours)}:$twoDigitMinutes:$twoDigitSeconds";
  }
}
