import 'package:animal_record/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:animal_record/features/auth/presentation/bloc/auth_state.dart';
import 'package:animal_record/features/auth/presentation/pages/profile_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Auth extends Mock implements AuthBloc {}

void main() {
  testWidgets('el perfil abre la política y la solicitud de eliminación', (
    tester,
  ) async {
    final urls = <String>[];
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      expect(call.method, 'launch');
      urls.add(call.arguments['url'] as String);
      return true;
    });
    final auth = _Auth();
    when(() => auth.state).thenReturn(AuthInitial());
    when(() => auth.stream).thenAnswer((_) => const Stream.empty());
    await tester.pumpWidget(
      BlocProvider<AuthBloc>.value(
        value: auth,
        child: const MaterialApp(home: ProfileScreen()),
      ),
    );
    final terms = find.text('Términos y Políticas');
    final removal = find.text('Eliminar cuenta');
    await tester.ensureVisible(find.text('Cerrar sesión'));
    await tester.pumpAndSettle();
    final tiles = tester.widgetList<ListTile>(find.byType(ListTile)).toList();
    final index = tiles.indexWhere(
      (t) => (t.title as Text).data == 'Términos y Políticas',
    );
    expect(index, greaterThanOrEqualTo(0));
    expect((tiles[index + 1].title as Text).data, 'Eliminar cuenta');
    expect((tiles[index + 2].title as Text).data, 'Cerrar sesión');
    expect(
      tester.widget<Text>(terms).style,
      tester.widget<Text>(removal).style,
    );
    expect(
      (tiles[index + 1].leading as SvgPicture).colorFilter,
      (tiles[index].leading as SvgPicture).colorFilter,
    );
    await tester.tap(terms);
    await tester.pump();
    await tester.tap(removal);
    await tester.pump();
    expect(urls, [
      'https://animalrecord.app/privacidad',
      'https://animalrecord.app/privacidad#eliminar-cuenta',
    ]);
  });
}
