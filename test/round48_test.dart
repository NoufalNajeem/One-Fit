import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Round 48: guards for the clean-up, so it stays clean.
void main() {
  final lib = [
    for (final f in Directory('lib').listSync(recursive: true))
      if (f is File && f.path.endsWith('.dart')) f,
  ];
  String source() => lib.map((f) => f.readAsStringSync()).join('\n');

  test('every font weight used is bundled (fetching is off)', () {
    final fonts = Directory('assets/google_fonts')
        .listSync()
        .map((f) => f.uri.pathSegments.last)
        .toSet();
    expect(fonts, {
      'Manrope-Regular.ttf',
      'Manrope-Medium.ttf',
      'Manrope-SemiBold.ttf',
      'Manrope-Bold.ttf',
      'BarlowSemiCondensed-Bold.ttf',
    });
    final weights = RegExp(r'FontWeight\.w(\d)00')
        .allMatches(source())
        .map((m) => int.parse(m.group(1)!))
        .toSet();
    // Manrope 400 to 700 and Barlow 700 are bundled; nothing else is.
    expect(weights.difference({4, 5, 6, 7}), isEmpty);
  });

  test('exercise photos are WebP, all used, none missing', () {
    final data = jsonDecode(
      File('assets/data/exercises.json').readAsStringSync(),
    ) as List;
    final used = {
      for (final e in data.cast<Map>())
        for (final p in (e['imageAssetPaths'] as List? ?? const []))
          p as String,
    };
    final files = {
      for (final f in Directory('assets/exercises').listSync())
        'assets/exercises/${f.uri.pathSegments.last}',
    };
    expect(files.every((f) => f.endsWith('.webp')), isTrue);
    expect(files.difference(used), isEmpty, reason: 'unused photos');
    expect(used.difference(files), isEmpty, reason: 'missing photos');
  });

  test('Lucide icons only; no unused icon package', () {
    expect(source().contains(RegExp(r'\bIcons\.')), isFalse);
    expect(source().contains('CupertinoIcons.'), isFalse);
    expect(
      File('pubspec.yaml').readAsStringSync(),
      isNot(contains('cupertino_icons')),
    );
  });

  test('every data file is loaded somewhere', () {
    final src = source();
    for (final f in Directory('assets/data').listSync()) {
      final name = f.uri.pathSegments.last;
      expect(src, contains(name), reason: name);
    }
  });
}
