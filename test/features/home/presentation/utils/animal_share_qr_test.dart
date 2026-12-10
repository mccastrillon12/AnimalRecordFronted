import 'dart:ui' as ui;

import 'package:animal_record/features/home/presentation/utils/animal_share_qr.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('generates a square PNG with the share logo and a quiet zone', () async {
    final png = await createAnimalShareQr('https://example.com/shared/Brownie');
    final codec = await ui.instantiateImageCodec(png);
    final image = (await codec.getNextFrame()).image;
    addTearDown(codec.dispose);
    addTearDown(image.dispose);

    expect(image.width, image.height);
    final pixels = (await image.toByteData())!.buffer.asUint32List();
    final center = image.width ~/ 2;
    expect(pixels[0], 0xFFFFFFFF);
    expect(pixels[(center + 20) * image.width + center - 18], 0xFFFFFFFF);
    expect(pixels[(center + 12) * image.width + center - 18], 0xFF000000);
  });
}
