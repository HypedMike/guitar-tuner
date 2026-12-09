import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';

import 'pitch_detector.dart';
import 'tuning.dart';

void main() => runApp(const TunerApp());

class TunerApp extends StatelessWidget {
  const TunerApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Guitar Tuner',
        debugShowCheckedModeBanner: false,
        theme: ThemeData.dark(useMaterial3: true).copyWith(
          scaffoldBackgroundColor: const Color(0xFF111418),
          colorScheme: ColorScheme.fromSeed(seedColor: Colors.tealAccent, brightness: Brightness.dark),
        ),
        home: const TunerPage(),
      );
}

class TunerPage extends StatefulWidget {
  const TunerPage({super.key});
  @override
  State<TunerPage> createState() => _TunerPageState();
}

class _TunerPageState extends State<TunerPage> with WidgetsBindingObserver {
  static const sampleRate = 44100;
  static const bufferSize = 4096;
  static const hop = 1024;
  static const inTune = 5.0; // cents

  final _recorder = AudioRecorder();
  final _detector = PitchDetector(sampleRate: sampleRate.toDouble());
  final _ring = Float32List(bufferSize);
  int _filled = 0, _sinceDetect = 0;
  StreamSubscription<Uint8List>? _sub;

  Tuning _tuning = tunings.first;
  double _a4 = 440;
  bool _permissionDenied = false;
  bool _listening = false;

  TuneResult? _result;
  double _smoothCents = 0;
  final List<double> _recent = [];
  DateTime _lastHit = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _decay;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _decay = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (_result != null && DateTime.now().difference(_lastHit).inMilliseconds > 900) {
        setState(() => _result = null);
      }
    });
    _start();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _start();
    } else if (state == AppLifecycleState.paused) {
      _stop();
    }
  }

  Future<void> _start() async {
    if (_listening) return;
    final status = await Permission.microphone.request();
    if (!status.isGranted) {
      if (mounted) setState(() => _permissionDenied = true);
      return;
    }
    final stream = await _recorder.startStream(const RecordConfig(
      encoder: AudioEncoder.pcm16bits,
      sampleRate: sampleRate,
      numChannels: 1,
      echoCancel: false,
      noiseSuppress: false,
      autoGain: false,
    ));
    _sub = stream.listen(_onAudio);
    if (mounted) setState(() { _permissionDenied = false; _listening = true; });
  }

  Future<void> _stop() async {
    await _sub?.cancel();
    _sub = null;
    if (_listening) await _recorder.stop();
    _listening = false;
    _filled = 0;
  }

  void _onAudio(Uint8List bytes) {
    final data = bytes.buffer.asByteData(bytes.offsetInBytes, bytes.lengthInBytes - bytes.lengthInBytes % 2);
    final n = data.lengthInBytes ~/ 2;
    if (n >= bufferSize) {
      for (var i = 0; i < bufferSize; i++) {
        _ring[i] = data.getInt16((n - bufferSize + i) * 2, Endian.little) / 32768.0;
      }
    } else {
      _ring.setRange(0, bufferSize - n, _ring, n);
      for (var i = 0; i < n; i++) {
        _ring[bufferSize - n + i] = data.getInt16(i * 2, Endian.little) / 32768.0;
      }
    }
    _filled = math.min(bufferSize, _filled + n);
    _sinceDetect += n;
    if (_filled < bufferSize || _sinceDetect < hop) return;
    _sinceDetect = 0;

    final f = _detector.detect(_ring);
    if (f == null || !mounted) return;
    // Median filter over recent estimates rejects octave glitches.
    _recent.add(f);
    if (_recent.length > 5) _recent.removeAt(0);
    final sorted = [..._recent]..sort();
    final med = sorted[sorted.length ~/ 2];
    final r = matchString(med, _tuning, _a4);
    _lastHit = DateTime.now();
    setState(() {
      final switched = _result == null || _result!.stringIndex != r.stringIndex;
      _smoothCents = switched ? r.cents : _smoothCents * 0.6 + r.cents * 0.4;
      _result = r;
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _decay?.cancel();
    _stop();
    _recorder.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = _result;
    final cents = r == null ? 0.0 : _smoothCents.clamp(-50.0, 50.0);
    final ok = r != null && cents.abs() <= inTune;
    final color = r == null
        ? Colors.white24
        : ok
            ? Colors.greenAccent
            : cents.abs() < 20
                ? Colors.amberAccent
                : Colors.redAccent;
    final strings = _tuning.strings;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Guitar Tuner'),
        backgroundColor: Colors.transparent,
        actions: [
          IconButton(icon: const Icon(Icons.tune), tooltip: 'A4 reference', onPressed: _pickA4),
        ],
      ),
      body: SafeArea(
        child: _permissionDenied
            ? _permissionView()
            : Padding(
                padding: const EdgeInsets.all(20),
                child: Column(children: [
                  DropdownButton<Tuning>(
                    value: _tuning,
                    isExpanded: true,
                    items: [for (final t in tunings) DropdownMenuItem(value: t, child: Text(t.name))],
                    onChanged: (t) => setState(() { _tuning = t!; _result = null; }),
                  ),
                  const Spacer(),
                  Text(r == null ? '–' : strings[r.stringIndex].name,
                      style: TextStyle(fontSize: 120, fontWeight: FontWeight.w300, color: color)),
                  Text(r == null ? 'Pluck a string' : '${strings[r.stringIndex].label} · ${r.freq.toStringAsFixed(1)} Hz',
                      style: const TextStyle(fontSize: 18, color: Colors.white70)),
                  const SizedBox(height: 24),
                  SizedBox(height: 90, width: double.infinity, child: CustomPaint(painter: _MeterPainter(r == null ? null : cents.toDouble(), color))),
                  const SizedBox(height: 8),
                  Text(
                    r == null ? '' : ok ? 'In tune' : cents < 0 ? 'Too low – tighten  ↑' : 'Too high – loosen  ↓',
                    style: TextStyle(fontSize: 20, color: color),
                  ),
                  Text(r == null ? '' : '${cents >= 0 ? '+' : ''}${cents.toStringAsFixed(0)} cents',
                      style: const TextStyle(color: Colors.white54)),
                  const Spacer(),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      for (var i = 0; i < strings.length; i++)
                        _StringChip(
                          label: strings[i].name,
                          active: r?.stringIndex == i,
                          tuned: r?.stringIndex == i && ok,
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text('A4 = ${_a4.round()} Hz', style: const TextStyle(color: Colors.white38)),
                ]),
              ),
      ),
    );
  }

  Widget _permissionView() => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.mic_off, size: 64),
          const SizedBox(height: 16),
          const Text('Microphone access is needed to hear your guitar.'),
          const SizedBox(height: 16),
          FilledButton(onPressed: openAppSettings, child: const Text('Open settings')),
          TextButton(onPressed: _start, child: const Text('Try again')),
        ]),
      );

  Future<void> _pickA4() async {
    var v = _a4;
    await showDialog<void>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setD) => AlertDialog(
          title: Text('Reference A4: ${v.round()} Hz'),
          content: Slider(
            min: 415, max: 466, divisions: 51, value: v,
            onChanged: (x) { setD(() => v = x); setState(() => _a4 = x); },
          ),
          actions: [
            TextButton(onPressed: () { setD(() => v = 440); setState(() => _a4 = 440); }, child: const Text('Reset 440')),
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Done')),
          ],
        ),
      ),
    );
  }
}

class _StringChip extends StatelessWidget {
  const _StringChip({required this.label, required this.active, required this.tuned});
  final String label;
  final bool active, tuned;
  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width: 48, height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: tuned ? Colors.greenAccent : active ? Colors.white24 : Colors.transparent,
          border: Border.all(color: Colors.white38),
        ),
        child: Text(label, style: TextStyle(fontSize: 18, color: tuned ? Colors.black : Colors.white)),
      );
}

class _MeterPainter extends CustomPainter {
  _MeterPainter(this.cents, this.color);
  final double? cents;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, mid = w / 2;
    final tick = Paint()..color = Colors.white38..strokeWidth = 2;
    for (var c = -50; c <= 50; c += 10) {
      final x = mid + c / 50 * (mid - 8);
      final h = c == 0 ? 36.0 : 18.0;
      canvas.drawLine(Offset(x, size.height - h), Offset(x, size.height), tick);
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(mid, size.height - 18), width: 2 * (5 / 50) * (mid - 8), height: 36), const Radius.circular(4)),
      Paint()..color = Colors.greenAccent.withValues(alpha: 0.15),
    );
    if (cents != null) {
      final x = mid + cents! / 50 * (mid - 8);
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), Paint()..color = color..strokeWidth = 5..strokeCap = StrokeCap.round);
    }
  }

  @override
  bool shouldRepaint(_MeterPainter o) => o.cents != cents || o.color != color;
}
