import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:guitar_tuner/pitch_detector.dart';
import 'package:guitar_tuner/tuning.dart';

Float32List tone(double f, {int n = 4096, double sr = 44100}) {
  final b = Float32List(n);
  for (var i = 0; i < n; i++) {
    final t = i / sr;
    b[i] = 0.4 * math.sin(2 * math.pi * f * t) + 0.2 * math.sin(4 * math.pi * f * t) + 0.1 * math.sin(6 * math.pi * f * t);
  }
  return b;
}

void main() {
  final d = PitchDetector(sampleRate: 44100);
  test('detects all standard strings within 0.5 cents-ish', () {
    for (final f in [82.41, 110.0, 146.83, 196.0, 246.94, 329.63]) {
      final got = d.detect(tone(f))!;
      expect((1200 * math.log(got / f) / math.ln2).abs(), lessThan(1.0), reason: '$f -> $got');
    }
  });
  test('silence returns null', () => expect(d.detect(Float32List(4096)), isNull));
  test('matches string and cents', () {
    final r = matchString(112.0, tunings.first, 440);
    expect(r.stringIndex, 1);
    expect(r.cents, greaterThan(0));
  });
}
