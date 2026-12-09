import 'dart:math' as math;
import 'dart:typed_data';

/// YIN pitch detector (de Cheveigné & Kawahara, 2002) with parabolic
/// interpolation. Returns null when the signal is too quiet or unvoiced.
class PitchDetector {
  PitchDetector({
    required this.sampleRate,
    this.minFreq = 60,
    this.maxFreq = 1000,
    this.threshold = 0.12,
    this.minRms = 0.008,
  });

  final double sampleRate;
  final double minFreq;
  final double maxFreq;
  final double threshold;
  final double minRms;

  /// [buffer] must hold at least `windowSize + sampleRate/minFreq` samples,
  /// normalised to -1..1. [windowSize] is the integration window.
  double? detect(Float32List buffer, {int windowSize = 2048}) {
    final tauMax = math.min((sampleRate / minFreq).ceil(), buffer.length - windowSize - 1);
    final tauMin = math.max(2, (sampleRate / maxFreq).floor());
    if (tauMax <= tauMin + 2) return null;

    double energy = 0;
    for (var i = 0; i < windowSize; i++) {
      energy += buffer[i] * buffer[i];
    }
    if (math.sqrt(energy / windowSize) < minRms) return null;

    // Difference function.
    final d = Float64List(tauMax + 1);
    for (var tau = 1; tau <= tauMax; tau++) {
      double sum = 0;
      for (var i = 0; i < windowSize; i++) {
        final delta = buffer[i] - buffer[i + tau];
        sum += delta * delta;
      }
      d[tau] = sum;
    }

    // Cumulative mean normalised difference.
    final cmnd = Float64List(tauMax + 1);
    cmnd[0] = 1;
    double running = 0;
    for (var tau = 1; tau <= tauMax; tau++) {
      running += d[tau];
      cmnd[tau] = running == 0 ? 1 : d[tau] * tau / running;
    }

    // First dip below threshold, walking down to its local minimum.
    int tauEstimate = -1;
    for (var tau = tauMin; tau < tauMax; tau++) {
      if (cmnd[tau] < threshold) {
        while (tau + 1 < tauMax && cmnd[tau + 1] < cmnd[tau]) {
          tau++;
        }
        tauEstimate = tau;
        break;
      }
    }
    if (tauEstimate == -1) return null;

    // Parabolic interpolation for sub-sample accuracy.
    double better = tauEstimate.toDouble();
    if (tauEstimate > 1 && tauEstimate < tauMax) {
      final s0 = cmnd[tauEstimate - 1];
      final s1 = cmnd[tauEstimate];
      final s2 = cmnd[tauEstimate + 1];
      final denom = 2 * (2 * s1 - s2 - s0);
      if (denom != 0) better += (s2 - s0) / denom;
    }
    return sampleRate / better;
  }
}
