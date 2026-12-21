import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

/// Reads width, height and colour type from a PNG header.
({int w, int h, int colorType}) _png(String path) {
  final b = File(path).readAsBytesSync();
  final d = ByteData.sublistView(Uint8List.fromList(b.sublist(0, 33)));
  return (w: d.getUint32(16), h: d.getUint32(20), colorType: b[25]);
}

void main() {
  test(
    'source icons exist: opaque 1024 square and a transparent foreground',
    () {
      final full = _png('assets/icon/icon.png');
      expect((full.w, full.h), (1024, 1024));
      expect(
        full.colorType,
        2,
        reason: 'RGB, no alpha (iOS rejects transparent icons)',
      );
      final fg = _png('assets/icon/icon_foreground.png');
      expect((fg.w, fg.h), (1024, 1024));
      expect(fg.colorType, 6, reason: 'RGBA so the background shows through');
    },
  );

  test('Android has an adaptive icon and every density', () {
    const res = 'android/app/src/main/res';
    final xml = File('$res/mipmap-anydpi-v26/ic_launcher.xml')
        .readAsStringSync();
    expect(xml, contains('adaptive-icon'));
    expect(xml, contains('ic_launcher_foreground'));
    for (final d in ['mdpi', 'hdpi', 'xhdpi', 'xxhdpi', 'xxxhdpi']) {
      expect(
        File('$res/mipmap-$d/ic_launcher.png').existsSync(),
        isTrue,
        reason: d,
      );
    }
    expect(
      File('android/app/src/main/AndroidManifest.xml').readAsStringSync(),
      contains('android:icon="@mipmap/ic_launcher"'),
    );
    expect(
      File('$res/values/colors.xml').readAsStringSync(),
      contains('0D0F14'),
    );
  });

  test('iOS marketing icon is 1024 and opaque; the config is in pubspec', () {
    final ios = _png(
      'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png',
    );
    expect((ios.w, ios.h), (1024, 1024));
    expect(ios.colorType, 2);
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('flutter_launcher_icons:'));
    expect(pubspec, contains('assets/icon/icon.png'));
  });
}
