import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Writes [bytes] to a temporary file, opens the system share sheet and
/// deletes the temporary file afterwards (exports never linger on disk).
Future<ShareResultStatus> shareTempFile(List<int> bytes, String fileName, {String? mimeType, String? text}) async {
  final dir = await getTemporaryDirectory();
  final file = File(p.join(dir.path, fileName));
  await file.writeAsBytes(bytes, flush: true);
  try {
    final r = await SharePlus.instance.share(ShareParams(
      files: [XFile(file.path, mimeType: mimeType, name: fileName)],
      text: text,
      subject: fileName,
    ));
    return r.status;
  } finally {
    if (file.existsSync()) await file.delete();
  }
}

/// Shares an existing private file (e.g. a vault document) without copying it.
Future<void> shareExistingFile(String path, {String? mimeType, String? text}) =>
    SharePlus.instance.share(ShareParams(files: [XFile(path, mimeType: mimeType)], text: text));
