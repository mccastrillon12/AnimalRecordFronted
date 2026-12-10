import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const _mobileDownloads = MethodChannel('com.animalrecord/file_download');

Future<String?> saveFileBytes({
  required String fileName,
  required String mimeType,
  required String extension,
  required Uint8List bytes,
  String dialogTitle = 'Guardar archivo',
}) {
  if (!kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS)) {
    return _mobileDownloads.invokeMethod<String>('saveFile', {
      'fileName': fileName,
      'mimeType': mimeType,
      'bytes': bytes,
    });
  }

  return FilePicker.saveFile(
    dialogTitle: dialogTitle,
    fileName: fileName,
    type: FileType.custom,
    allowedExtensions: [extension],
    bytes: bytes,
  );
}
