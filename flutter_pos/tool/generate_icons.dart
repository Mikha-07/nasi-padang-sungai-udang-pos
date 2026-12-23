import 'dart:io';

import 'package:image/image.dart' as img;

// Run from the Flutter project root after changing assets/jpos_launcher.png.
void main() {
  final source = img.decodePng(
    File('assets/jpos_launcher.png').readAsBytesSync(),
  )!;
  void write(String path, int size) {
    final canvas = img.Image(width: size, height: size, numChannels: 3);
    img.fill(canvas, color: img.ColorRgb8(255, 248, 239));
    final scaled = img.copyResize(
      source,
      width: size,
      height: size,
      interpolation: img.Interpolation.cubic,
    );
    img.compositeImage(canvas, scaled);
    File(path).writeAsBytesSync(img.encodePng(canvas));
  }

  const sizes = {
    'mdpi': 48,
    'hdpi': 72,
    'xhdpi': 96,
    'xxhdpi': 144,
    'xxxhdpi': 192,
  };
  for (final entry in sizes.entries) {
    write(
      'android/app/src/main/res/mipmap-${entry.key}/ic_launcher.png',
      entry.value,
    );
  }
  final icons = Directory('ios/Runner/Assets.xcassets/AppIcon.appiconset');
  for (final file in icons.listSync().whereType<File>()) {
    final match = RegExp(r'Icon-App-([\d.]+)x[\d.]+@([\d.]+)x\.png')
        .firstMatch(file.path);
    if (match != null) {
      write(
        file.path,
        (double.parse(match[1]!) * double.parse(match[2]!)).round(),
      );
    }
  }
}
