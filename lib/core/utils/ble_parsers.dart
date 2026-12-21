/// Pure parsers for the two standard Bluetooth SIG GATT profiles Fit One
/// reads directly: Heart Rate (service 0x180D, characteristic 0x2A37) and
/// Weight Scale (service 0x181D, characteristic 0x2A9D).
///
/// They take the raw notification bytes and return null for anything
/// malformed, so a noisy or non-standard device can never crash the app.
library;

/// One Heart Rate Measurement notification.
class HeartRateReading {
  const HeartRateReading({
    required this.bpm,
    this.sensorContact,
    this.energyExpendedKj,
    this.rrIntervalsMs = const [],
  });

  final int bpm;

  /// True/false when the strap reports skin contact, null when it does not
  /// support contact detection.
  final bool? sensorContact;
  final int? energyExpendedKj;

  /// Beat-to-beat intervals in milliseconds (sent in 1/1024 s units).
  final List<double> rrIntervalsMs;
}

/// One Weight Measurement notification, always converted to kilograms.
class WeightReading {
  const WeightReading({
    required this.weightKg,
    required this.reportedInPounds,
    this.timestamp,
    this.userId,
    this.bmi,
    this.heightM,
  });

  final double weightKg;

  /// The scale sent pounds (imperial flag); [weightKg] is already converted.
  final bool reportedInPounds;
  final DateTime? timestamp;
  final int? userId;
  final double? bmi;
  final double? heightM;
}

abstract final class BleUuids {
  static const heartRateService = '180d';
  static const heartRateMeasurement = '2a37';
  static const weightScaleService = '181d';
  static const weightMeasurement = '2a9d';

  /// Matches a 16-bit short id against a full or short UUID string, e.g.
  /// '2a37' against '00002a37-0000-1000-8000-00805f9b34fb'.
  static bool matches(String uuid, String shortId) {
    final u = uuid.toLowerCase();
    return u == shortId || u.startsWith('0000$shortId-');
  }
}

int _u16(List<int> b, int i) => b[i] | (b[i + 1] << 8);

/// Parses characteristic 0x2A37.
///
/// Flags byte: bit 0 = value is uint16 (else uint8); bits 1-2 = sensor
/// contact (bit 2 says it is supported, bit 1 says contact is made);
/// bit 3 = energy expended uint16 follows; bit 4 = RR intervals follow.
HeartRateReading? parseHeartRateMeasurement(List<int> bytes) {
  if (bytes.length < 2) return null;
  final flags = bytes[0];
  final is16 = flags & 0x01 != 0;
  var i = 1;
  int bpm;
  if (is16) {
    if (bytes.length < 3) return null;
    bpm = _u16(bytes, 1);
    i = 3;
  } else {
    bpm = bytes[1];
    i = 2;
  }
  // 0 means "no reading yet"; anything above 300 is not a human heart.
  if (bpm <= 0 || bpm > 300) return null;

  final contactSupported = flags & 0x04 != 0;
  final contact = contactSupported ? flags & 0x02 != 0 : null;

  int? energy;
  if (flags & 0x08 != 0) {
    if (bytes.length < i + 2) return null;
    energy = _u16(bytes, i);
    i += 2;
  }

  final rr = <double>[];
  if (flags & 0x10 != 0) {
    while (i + 1 < bytes.length) {
      rr.add(_u16(bytes, i) * 1000 / 1024);
      i += 2;
    }
  }
  return HeartRateReading(
    bpm: bpm,
    sensorContact: contact,
    energyExpendedKj: energy,
    rrIntervalsMs: rr,
  );
}

const double _kgPerLb = 0.45359237;

/// Parses characteristic 0x2A9D.
///
/// Flags byte: bit 0 = imperial (lb, resolution 0.01) else SI (kg,
/// resolution 0.005); bit 1 = timestamp (7 bytes) present; bit 2 = user id
/// (1 byte) present; bit 3 = BMI (0.1) and height (0.001 m or 0.1 in)
/// present. A weight of 0xFFFF means "measurement unsuccessful".
WeightReading? parseWeightMeasurement(List<int> bytes) {
  if (bytes.length < 3) return null;
  final flags = bytes[0];
  final imperial = flags & 0x01 != 0;
  final raw = _u16(bytes, 1);
  if (raw == 0xFFFF || raw == 0) return null;
  var i = 3;

  DateTime? ts;
  if (flags & 0x02 != 0) {
    if (bytes.length < i + 7) return null;
    final year = _u16(bytes, i);
    final month = bytes[i + 2];
    final day = bytes[i + 3];
    if (year >= 1582 && month >= 1 && month <= 12 && day >= 1 && day <= 31) {
      ts = DateTime(year, month, day, bytes[i + 4], bytes[i + 5], bytes[i + 6]);
    }
    i += 7;
  }

  int? userId;
  if (flags & 0x04 != 0) {
    if (bytes.length < i + 1) return null;
    userId = bytes[i] == 0xFF ? null : bytes[i];
    i += 1;
  }

  double? bmi;
  double? heightM;
  if (flags & 0x08 != 0) {
    if (bytes.length < i + 4) return null;
    bmi = _u16(bytes, i) * 0.1;
    final h = _u16(bytes, i + 2);
    heightM = imperial ? h * 0.1 * 0.0254 : h * 0.001;
    i += 4;
  }

  final kg = imperial ? raw * 0.01 * _kgPerLb : raw * 0.005;
  if (kg < 2 || kg > 400) return null;
  return WeightReading(
    weightKg: double.parse(kg.toStringAsFixed(2)),
    reportedInPounds: imperial,
    timestamp: ts,
    userId: userId,
    bmi: bmi,
    heightM: heightM,
  );
}

/// The five common heart rate training zones, as a share of max heart rate.
enum HeartRateZone {
  rest('Rest', 0),
  warmUp('Warm-up', 1),
  fatBurn('Fat burn', 2),
  cardio('Cardio', 3),
  hard('Hard', 4),
  peak('Peak', 5);

  const HeartRateZone(this.label, this.number);
  final String label;
  final int number;

  /// Zone for [bpm] with max heart rate 220 minus [age] (age clamped 13-90).
  /// Below 50% of max is [rest].
  static HeartRateZone of(int bpm, {required int age}) {
    final maxHr = 220 - age.clamp(13, 90);
    final pct = bpm / maxHr;
    if (pct < 0.5) return rest;
    if (pct < 0.6) return warmUp;
    if (pct < 0.7) return fatBurn;
    if (pct < 0.8) return cardio;
    if (pct < 0.9) return hard;
    return peak;
  }
}

/// Running average and maximum of heart rate samples during a workout.
class HeartRateStats {
  int _count = 0;
  int _sum = 0;
  int _max = 0;

  void add(int bpm) {
    if (bpm <= 0 || bpm > 300) return;
    _count++;
    _sum += bpm;
    if (bpm > _max) _max = bpm;
  }

  int get samples => _count;
  int? get average => _count == 0 ? null : (_sum / _count).round();
  int? get maximum => _count == 0 ? null : _max;
}
