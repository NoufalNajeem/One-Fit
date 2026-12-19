import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

enum PhotoOrigin { camera, gallery }

/// Where a photo comes from. The real implementation uses the system camera
/// or gallery; tests substitute a fake so no platform channel is needed.
abstract class PhotoSource {
  /// Returns the picked file path, or null if the user cancelled.
  /// Throws if the platform call fails.
  Future<String?> pick(PhotoOrigin origin);
}

class ImagePickerPhotoSource implements PhotoSource {
  const ImagePickerPhotoSource();

  @override
  Future<String?> pick(PhotoOrigin origin) async {
    final file = await ImagePicker().pickImage(
      source: origin == PhotoOrigin.camera
          ? ImageSource.camera
          : ImageSource.gallery,
      maxWidth: 1600,
      imageQuality: 85,
    );
    return file?.path;
  }
}

/// Copies picked photos into the app's private documents folder so they
/// survive the picker's temporary cache being cleared. Nothing is uploaded.
class ProgressPhotoStore {
  ProgressPhotoStore({Future<Directory> Function()? baseDir})
      : _baseDir = baseDir ?? _defaultDir;

  final Future<Directory> Function() _baseDir;
  Directory? _dir;

  static Future<Directory> _defaultDir() async {
    final docs = await getApplicationDocumentsDirectory();
    return Directory('${docs.path}/progress_photos');
  }

  /// Resolves and creates the folder. Call before using [fileSync].
  Future<void> ensureReady() async {
    final d = await _baseDir();
    if (!await d.exists()) await d.create(recursive: true);
    _dir = d;
  }

  /// File for [fileName]. Only valid after [ensureReady] completed.
  File fileSync(String fileName) => File('${_dir!.path}/$fileName');

  static const _allowedExtensions = {'.jpg', '.jpeg', '.png', '.webp', '.heic'};

  /// Copies [sourcePath] into the store and returns the stored file name.
  Future<String> save(String sourcePath, String id) async {
    await ensureReady();
    final dot = sourcePath.lastIndexOf('.');
    final rawExt = dot >= 0 ? sourcePath.substring(dot).toLowerCase() : '';
    final ext = _allowedExtensions.contains(rawExt) ? rawExt : '.jpg';
    final name = '$id$ext';
    await File(sourcePath).copy('${_dir!.path}/$name');
    return name;
  }

  Future<void> delete(String fileName) async {
    await ensureReady();
    final f = fileSync(fileName);
    if (await f.exists()) await f.delete();
  }

  Future<void> deleteAll() async {
    final d = await _baseDir();
    if (await d.exists()) await d.delete(recursive: true);
    _dir = null;
  }
}
