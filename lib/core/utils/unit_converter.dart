import '../models/fitness_models.dart';

/// Pure metric/imperial conversion helpers.
/// Canonical data is always stored in metric (kg, cm, ml, kcal).
abstract final class UnitConverter {
  static const double _kgToLbFactor = 2.20462;
  static const double _cmPerInch = 2.54;
  static const double _mlPerFlOz = 29.5735;

  static double kgToLb(double kg) => kg * _kgToLbFactor;
  static double lbToKg(double lb) => lb / _kgToLbFactor;

  static ({int feet, int inches}) cmToFeetInches(double cm) {
    final totalInches = (cm / _cmPerInch).round();
    return (feet: totalInches ~/ 12, inches: totalInches % 12);
  }

  static double feetInchesToCm(int feet, int inches) {
    return ((feet * 12) + inches) * _cmPerInch;
  }

  static double mlToFlOz(num ml) => ml / _mlPerFlOz;
  static int flOzToMl(double flOz) => (flOz * _mlPerFlOz).round();

  static String formatWeight(double kg, UnitSystem units) {
    if (units == UnitSystem.imperial) {
      return '${kgToLb(kg).toStringAsFixed(1)} lb';
    }
    return '${kg.toStringAsFixed(1)} kg';
  }

  static String formatHeight(double cm, UnitSystem units) {
    if (units == UnitSystem.imperial) {
      final fi = cmToFeetInches(cm);
      return '${fi.feet} ft ${fi.inches} in';
    }
    return '${cm.round()} cm';
  }

  static String formatWater(int ml, UnitSystem units) {
    if (units == UnitSystem.imperial) {
      return '${mlToFlOz(ml).toStringAsFixed(1)} fl oz';
    }
    return '$ml ml';
  }
}
