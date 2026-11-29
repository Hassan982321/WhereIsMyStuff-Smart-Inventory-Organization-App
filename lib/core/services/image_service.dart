import 'dart:io';

import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../errors/failure.dart';
import '../utils/ids.dart';

/// A compressed image saved in the app's private documents folder.
class SavedImage {
  const SavedImage({required this.path, required this.bytes, this.width, this.height});
  final String path;
  final int bytes;
  final int? width;
  final int? height;
}

/// Picks photos from the camera/gallery and stores compressed copies
/// (≤ 1600 px, JPEG q80, ≤ 2 MB) privately on the device.
class ImageService {
  ImageService({ImagePicker? picker}) : _picker = picker ?? ImagePicker();
  final ImagePicker _picker;

  static const maxBytes = 2 * 1024 * 1024;
  static const maxDimension = 1600;

  Future<Directory> _dir(String folder) async {
    final base = await getApplicationDocumentsDirectory();
    final d = Directory(p.join(base.path, folder));
    if (!d.existsSync()) await d.create(recursive: true);
    return d;
  }

  Future<SavedImage?> pick(ImageSource source, {String folder = 'images'}) async {
    final x = await _picker.pickImage(source: source, requestFullMetadata: false);
    if (x == null) return null;
    return compressAndSave(x.path, folder: folder);
  }

  Future<List<SavedImage>> pickMultiple({String folder = 'images', int limit = 8}) async {
    final xs = await _picker.pickMultiImage(requestFullMetadata: false, limit: limit);
    final out = <SavedImage>[];
    for (final x in xs.take(limit)) {
      out.add(await compressAndSave(x.path, folder: folder));
    }
    return out;
  }

  Future<SavedImage> compressAndSave(String sourcePath, {String folder = 'images'}) async {
    final dir = await _dir(folder);
    final target = p.join(dir.path, '${newId()}.jpg');
    var quality = 80;
    XFile? out;
    for (var attempt = 0; attempt < 4; attempt++) {
      out = await FlutterImageCompress.compressAndGetFile(
        sourcePath,
        target,
        minWidth: maxDimension,
        minHeight: maxDimension,
        quality: quality,
        format: CompressFormat.jpeg,
        keepExif: false,
      );
      if (out == null) break;
      if (await out.length() <= maxBytes) break;
      quality -= 15;
    }
    if (out == null) throw const AppException('This image could not be processed. Try another photo.');
    final size = await out.length();
    if (size > maxBytes) throw const AppException('This image is too large.');
    return SavedImage(path: out.path, bytes: size);
  }

  /// Copies a picked file (e.g. a PDF) into private storage.
  Future<String> importFile(String sourcePath, {String folder = 'documents'}) async {
    final dir = await _dir(folder);
    final ext = p.extension(sourcePath).toLowerCase();
    final target = p.join(dir.path, '${newId()}$ext');
    await File(sourcePath).copy(target);
    return target;
  }

  Future<void> deleteFile(String? path) async {
    if (path == null) return;
    final f = File(path);
    if (f.existsSync()) await f.delete();
  }
}

final imageServiceProvider = Provider<ImageService>((ref) => ImageService());
