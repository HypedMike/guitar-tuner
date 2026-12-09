import 'dart:math' as math;

const noteNames = ['C', 'C♯', 'D', 'D♯', 'E', 'F', 'F♯', 'G', 'G♯', 'A', 'A♯', 'B'];

/// MIDI note number (A4 = 69) for a frequency, fractional.
double midiFromFreq(double f, double a4) => 69 + 12 * (math.log(f / a4) / math.ln2);

double freqFromMidi(int midi, double a4) => a4 * math.pow(2, (midi - 69) / 12).toDouble();

String noteLabel(int midi) => '${noteNames[midi % 12]}${(midi ~/ 12) - 1}';

class GuitarString {
  const GuitarString(this.midi);
  final int midi;
  String get name => noteNames[midi % 12];
  String get label => noteLabel(midi);
}

class Tuning {
  const Tuning(this.name, this.strings);
  final String name;
  final List<GuitarString> strings; // low to high
}

const tunings = <Tuning>[
  Tuning('Standard (EADGBE)', [GuitarString(40), GuitarString(45), GuitarString(50), GuitarString(55), GuitarString(59), GuitarString(64)]),
  Tuning('Drop D', [GuitarString(38), GuitarString(45), GuitarString(50), GuitarString(55), GuitarString(59), GuitarString(64)]),
  Tuning('Half step down', [GuitarString(39), GuitarString(44), GuitarString(49), GuitarString(54), GuitarString(58), GuitarString(63)]),
  Tuning('Open G (DGDGBD)', [GuitarString(38), GuitarString(43), GuitarString(50), GuitarString(55), GuitarString(59), GuitarString(62)]),
  Tuning('DADGAD', [GuitarString(38), GuitarString(45), GuitarString(50), GuitarString(55), GuitarString(57), GuitarString(62)]),
];

class TuneResult {
  TuneResult(this.freq, this.stringIndex, this.cents, this.target);
  final double freq;
  final int stringIndex;
  final double cents; // negative = flat
  final double target;
}

/// Finds the closest string of [tuning] (by pitch distance) and the cents offset.
TuneResult matchString(double freq, Tuning tuning, double a4) {
  final midi = midiFromFreq(freq, a4);
  var best = 0;
  var bestDist = double.infinity;
  for (var i = 0; i < tuning.strings.length; i++) {
    final dist = (midi - tuning.strings[i].midi).abs();
    if (dist < bestDist) {
      bestDist = dist;
      best = i;
    }
  }
  final target = freqFromMidi(tuning.strings[best].midi, a4);
  final cents = 1200 * (math.log(freq / target) / math.ln2);
  return TuneResult(freq, best, cents, target);
}
