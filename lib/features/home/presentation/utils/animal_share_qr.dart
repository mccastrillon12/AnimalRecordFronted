import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:qr/qr.dart';

Future<Uint8List> createAnimalShareQr(String url) async {
  final highCorrection = QrCode.fromData(
    data: url,
    errorCorrectLevel: QrErrorCorrectLevel.H,
  );
  var code = highCorrection;
  if (highCorrection.typeNumber > 6) {
    final quartileCorrection = QrCode.fromData(
      data: url,
      errorCorrectLevel: QrErrorCorrectLevel.Q,
    );
    if (quartileCorrection.typeNumber <= 6) code = quartileCorrection;
  }
  final qr = QrImage(code);
  const moduleSize = 12.0;
  const quietZone = 4;
  final size = (qr.moduleCount + 2 * quietZone) * moduleSize;

  // Larger QR versions can have an alignment pattern in the center.
  final logo = qr.typeNumber <= 6
      ? await vg.loadPicture(
          const SvgAssetLoader('assets/icons/share.svg'),
          null,
        )
      : null;
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawColor(const ui.Color(0xFFFFFFFF), ui.BlendMode.src);
  final ink = ui.Paint()..color = const ui.Color(0xFF000000);
  for (var row = 0; row < qr.moduleCount; row++) {
    for (var column = 0; column < qr.moduleCount; column++) {
      if (qr.isDark(row, column)) {
        canvas.drawRect(
          ui.Rect.fromLTWH(
            (column + quietZone) * moduleSize,
            (row + quietZone) * moduleSize,
            moduleSize,
            moduleSize,
          ),
          ink,
        );
      }
    }
  }

  if (logo != null) {
    final logoModules = qr.moduleCount ~/ 12 * 2 + 1;
    final scale = logoModules * moduleSize / logo.size.width;
    canvas.save();
    canvas.translate(
      (size - logo.size.width * scale) / 2,
      (size - logo.size.height * scale) / 2,
    );
    canvas.scale(scale);
    canvas.drawPicture(logo.picture);
    canvas.restore();
  }

  final picture = recorder.endRecording();
  try {
    final image = await picture.toImage(size.toInt(), size.toInt());
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) throw StateError('No se pudo generar el código QR.');
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } finally {
      image.dispose();
    }
  } finally {
    picture.dispose();
    logo?.picture.dispose();
  }
}
