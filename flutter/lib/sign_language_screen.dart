import 'dart:io';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:http/http.dart' as http;
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:record/record.dart';
import 'package:path_provider/path_provider.dart';

class SignLanguageScreen extends StatefulWidget {
  const SignLanguageScreen({super.key});

  @override
  State<SignLanguageScreen> createState() => _SignLanguageScreenState();
}

class _SignLanguageScreenState extends State<SignLanguageScreen> {
  final AudioRecorder _audioRecorder = AudioRecorder();
  VideoPlayerController? _controller;

  // State variables
  bool _isRecording = false;
  bool _isProcessing = false;
  String _statusText = "Press microphone to speak";
  String _rawText = "";
  String _correctedText = "";
  String _islText = "";
  List<String> _videoQueue = [];
  int _currentVideoIndex = 0;

  @override
  void dispose() {
    _controller?.dispose();
    _audioRecorder.dispose();
    WakelockPlus.disable();
    super.dispose();
  }

  // --- Audio Recording ---

  Future<void> _startRecording() async {
    // Stop any playing video immediately
    _controller?.pause();
    _controller?.dispose();
    _controller = null;
    WakelockPlus.disable();

    try {
      if (await _audioRecorder.hasPermission()) {
        final Directory appDir = await getApplicationDocumentsDirectory();
        // Use unique filename to avoid caching issues
        final String filePath =
            '${appDir.path}/audio_${DateTime.now().millisecondsSinceEpoch}.wav';

        // Start recording
        await _audioRecorder.start(
            const RecordConfig(encoder: AudioEncoder.wav),
            path: filePath);

        setState(() {
          _isRecording = true;
          _statusText = "Listening...";
          _rawText = "";
          _correctedText = "";
          _islText = "";
          _videoQueue = [];
          _currentVideoIndex = 0;
        });
      }
    } catch (e) {
      setState(() {
        _statusText = "Error starting recording: $e";
      });
    }
  }

  Future<void> _stopRecording() async {
    try {
      final path = await _audioRecorder.stop();
      setState(() {
        _isRecording = false;
        _statusText = "Processing audio...";
        _isProcessing = true;
      });

      if (path != null) {
        print("Audio recorded to: $path");
        await _processAudio(path);
      }
    } catch (e) {
      setState(() {
        _statusText = "Error stopping recording: $e";
        _isProcessing = false;
      });
    }
  }

  // --- API Integration ---

  Future<void> _processAudio(String filePath) async {
    try {
      // 1. Transcribe
      final transcribeUri = Uri.parse('http://127.0.0.1:8001/transcribe');
      final request = http.MultipartRequest('POST', transcribeUri)
        ..files.add(await http.MultipartFile.fromPath('file', filePath));

      print("Sending audio to: $transcribeUri");
      final streamedResponse = await request.send();
      final response = await http.Response.fromStream(streamedResponse);
      print("Transcribe Response: ${response.body}");

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final raw = data['raw_text'] ?? "";
        setState(() {
          _rawText = raw;
          _statusText = "Correcting text...";
        });

        // 2. Correct (Optional but requested)
        await _correctText(raw);
      } else {
        throw Exception("Transcription failed: ${response.statusCode}");
      }

      // Cleanup audio file
      final file = File(filePath);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (e) {
      setState(() {
        _statusText = "Error: $e";
        _isProcessing = false;
      });
    }
  }

  Future<void> _correctText(String text) async {
    try {
      final correctUri = Uri.parse('http://127.0.0.1:8001/correct');
      final response = await http.post(
        correctUri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'text': text}),
      );
      print("Correct Response: ${response.body}");

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final corrected = data['corrected_text'] ?? text;
        setState(() {
          _correctedText = corrected;
          _statusText = "Generating animation...";
        });

        // 3. Get Animation Sequence
        await _getAnimationSequence(corrected);
      } else {
        // Fallback to raw text if correction fails
        await _getAnimationSequence(text);
      }
    } catch (e) {
      print("Correction error: $e");
      await _getAnimationSequence(text);
    }
  }

  Future<void> _getAnimationSequence(String text) async {
    try {
      final a2slUri = Uri.parse('http://127.0.0.1:8001/a2sl');
      print("Getting animation for: $text");
      final response = await http.post(
        a2slUri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'sentence': text}),
      );
      print("Animation Response: ${response.body}");

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final videos = List<String>.from(data['video_sequence']);
        final glossSentence = data['gloss_sentence'] ?? "";

        setState(() {
          _videoQueue = videos;
          _islText = glossSentence;
          _currentVideoIndex = 0;
          _isProcessing = false;
          _statusText = "Playing animation";
        });

        print("Video Queue: $_videoQueue");
        _playVideo();
      } else {
        throw Exception("Animation API failed");
      }
    } catch (e) {
      setState(() {
        _statusText = "Error getting animations: $e";
        _isProcessing = false;
      });
    }
  }

  // --- Video Playback ---

  // --- Video Playback ---

  // --- Video Playback ---

  Future<void> _playVideo() async {
    if (_currentVideoIndex >= _videoQueue.length) {
      WakelockPlus.disable();
      // Ensure controller is cleared to avoid build errors with stale index
      _controller?.dispose();
      _controller = null;
      setState(() {
        _statusText = "Finished playback";
      });
      return;
    }

    if (_controller != null) {
      await _controller!.dispose();
      _controller = null;
    }

    final videoName = _videoQueue[_currentVideoIndex];
    final assetPath = "assets/$videoName";
    print("Playing video: $assetPath");

    // Update status to show what's playing (Debug info for User)
    setState(() {
      _statusText =
          "Playing ${_currentVideoIndex + 1}/${_videoQueue.length}: $videoName";
    });

    final controller = VideoPlayerController.asset(assetPath);
    _controller = controller;

    try {
      await controller.initialize();
      if (!mounted) return;

      setState(() {}); // Trigger rebuild with new controller
      WakelockPlus.enable();
      await controller.play();

      bool isMovedToNext = false;
      controller.addListener(() {
        if (controller != _controller) return;

        if (!isMovedToNext &&
            controller.value.isInitialized &&
            controller.value.position >= controller.value.duration) {
          isMovedToNext = true;
          _currentVideoIndex++;
          _playVideo();
        }
      });
    } catch (e) {
      print("Error playing video $assetPath: $e");
      setState(() {
        _statusText = "Error playing $videoName";
      });
      if (mounted) {
        _currentVideoIndex++;
        _playVideo();
      }
    }
  }

  // --- UI ---

  @override
  Widget build(BuildContext context) {
    return Scaffold(
        body: Row(
      children: [
        // Left Panel: Input & Text
        Expanded(
          flex: 2,
          child: Container(
            padding: const EdgeInsets.all(32),
            color: Theme.of(context).colorScheme.surface,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  "Audio Input",
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                ),
                const SizedBox(height: 48),

                // Microphone Button
                Center(
                  child: GestureDetector(
                    onLongPress: _startRecording,
                    onLongPressUp: _stopRecording,
                    // For desktop, maybe a toggle is better? Let's implement toggle for click.
                    onTap: () {
                      if (_isRecording) {
                        _stopRecording();
                      } else {
                        _startRecording();
                      }
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      width: 120,
                      height: 120,
                      decoration: BoxDecoration(
                        color: _isRecording
                            ? Colors.redAccent
                            : Theme.of(context).colorScheme.primary,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: (_isRecording
                                    ? Colors.redAccent
                                    : Colors.indigo)
                                .withOpacity(0.5),
                            blurRadius: 20,
                            spreadRadius: 5,
                          )
                        ],
                      ),
                      child: Icon(
                        _isRecording ? Icons.stop : Icons.mic,
                        size: 48,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Center(
                  child: Text(
                    _statusText,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          color: Colors.grey[400],
                        ),
                  ),
                ),
                const SizedBox(height: 48),

                // Transcribed Text Card
                if (_rawText.isNotEmpty)
                  _buildTextCard(context, "You said:", _rawText, false),

                const SizedBox(height: 16),

                // ISL Gloss Sentence Card
                if (_islText.isNotEmpty)
                  _buildTextCard(
                      context, "ISL Gloss Sentence:", _islText, true),
              ],
            ),
          ),
        ),

        // Right Panel: Animation
        Expanded(
          flex: 3,
          child: Container(
            color: Colors.black,
            child: Center(
              child: _controller != null && _controller!.value.isInitialized
                  ? AspectRatio(
                      aspectRatio: _controller!.value.aspectRatio,
                      child: VideoPlayer(
                        _controller!,
                        key: ValueKey(
                            "$_currentVideoIndex${_videoQueue[_currentVideoIndex]}"),
                      ),
                    )
                  : Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.accessibility_new,
                            size: 80, color: Colors.grey[800]),
                        const SizedBox(height: 16),
                        Text(
                          "Waiting for input...",
                          style:
                              TextStyle(color: Colors.grey[800], fontSize: 18),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ],
    ));
  }

  Widget _buildTextCard(
      BuildContext context, String label, String text, bool isHighlight) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isHighlight
            ? Theme.of(context).colorScheme.primary.withOpacity(0.1)
            : Colors.grey[900],
        borderRadius: BorderRadius.circular(12),
        border: isHighlight
            ? Border.all(
                color: Theme.of(context).colorScheme.primary.withOpacity(0.5))
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: isHighlight
                  ? Theme.of(context).colorScheme.primary
                  : Colors.grey,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            text,
            style: const TextStyle(fontSize: 18, color: Colors.white),
          ),
        ],
      ),
    );
  }
}
