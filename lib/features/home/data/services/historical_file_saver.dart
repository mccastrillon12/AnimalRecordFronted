import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:animal_record/features/home/domain/services/historical_file_save_service.dart';

class HistoricalFileSaver implements HistoricalFileSaveService {
  static const _mobileDownloads = MethodChannel(
    'com.animalrecord/file_download',
  );

  @override
  Future<bool> save(
    List<int> downloadedBytes,
    String suggestedName, {
    String? successNotificationTitle,
  }) async {
    if (downloadedBytes.isEmpty) throw const FormatException('Archivo vacío');
    final bytes = Uint8List.fromList(downloadedBytes);
    final safeName = suggestedName.trim().replaceAll(
      RegExp(r'[<>:"/\\|?*\x00-\x1F]'),
      '_',
    );
    final fileName = safeName.isEmpty ? 'historico.bin' : safeName;
    if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      final mimeType = fileName.toLowerCase().endsWith('.xlsx')
          ? 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
          : 'application/octet-stream';
      final result = await _mobileDownloads.invokeMethod<String>('saveFile', {
        'fileName': fileName,
        'mimeType': mimeType,
        'bytes': bytes,
        if (successNotificationTitle != null) 'keepPreview': true,
      });
      if (result == null) return false;
      if (successNotificationTitle != null) {
        try {
          await _mobileDownloads.invokeMethod<void>('notifyDownloadComplete', {
            'title': successNotificationTitle,
            'fileName': fileName,
            'mimeType': mimeType,
            'savedFile': result,
          });
        } on PlatformException {
          // Notification delivery is independent of the completed save.
        } on MissingPluginException {
          // A native build without notification support can still save files.
        }
      }
      return true;
    }
    return await FilePicker.saveFile(
          dialogTitle: 'Guardar archivo histórico',
          fileName: fileName,
          type: FileType.any,
          bytes: bytes,
        ) !=
        null;
  }
}
