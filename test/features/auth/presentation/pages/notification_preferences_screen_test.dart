import 'dart:async';

import 'package:animal_record/core/constants/app_routes.dart';
import 'package:animal_record/core/injection_container.dart' as di;
import 'package:animal_record/core/notifications/data/firebase_push_notifications.dart';
import 'package:animal_record/core/widgets/buttons/app_close_button.dart';
import 'package:animal_record/core/widgets/feedback/app_loading_indicator.dart';
import 'package:animal_record/core/widgets/inputs/labeled_toggle.dart';
import 'package:animal_record/features/auth/domain/entities/user_entity.dart';
import 'package:animal_record/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:animal_record/features/auth/presentation/bloc/auth_state.dart';
import 'package:animal_record/features/auth/presentation/pages/notification_preferences_screen.dart';
import 'package:animal_record/features/auth/presentation/pages/profile_screen.dart';
import 'package:animal_record/features/auth/presentation/pages/splash_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Push extends Mock implements FirebasePushNotifications {}

class _Auth extends Mock implements AuthBloc {}

void main() {
  late _Push push;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    di.sl.registerSingleton<SharedPreferences>(
      await SharedPreferences.getInstance(),
    );
    push = _Push();
    when(push.notificationsEnabled).thenAnswer((_) async => false);
    di.sl.registerSingleton<FirebasePushNotifications>(push);
  });
  tearDown(() => di.sl.reset());

  Future<void> openSettings(WidgetTester tester) async {
    when(push.openNotificationSettings).thenAnswer((_) async => true);
    const link = 'configuraciones del dispositivo';
    final paragraph = tester.renderObject<RenderParagraph>(
      find.textContaining(link, findRichText: true),
    );
    final start = paragraph.text.toPlainText().indexOf(link);
    final boxes = paragraph.getBoxesForSelection(
      TextSelection(baseOffset: start, extentOffset: start + link.length),
    );
    await tester.tapAt(paragraph.localToGlobal(boxes.first.toRect().center));
    await tester.pump();
    await tester.pump();
    expect(find.byType(AppLoadingIndicator), findsNothing);
    expect(find.text('Notificaciones push'), findsOneWidget);
    verify(push.openNotificationSettings).called(1);
  }

  testWidgets('revoking permission restores preferences once after restart', (
    tester,
  ) async {
    when(push.notificationsEnabled).thenAnswer((_) async => true);
    await tester.pumpWidget(
      const MaterialApp(home: NotificationPreferencesScreen(accountId: 'a')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Habilitadas'), findsOneWidget);
    await openSettings(tester);
    await tester.pumpWidget(const SizedBox.shrink());
    final auth = _Auth();
    when(() => auth.state).thenReturn(AuthInitial());
    when(() => auth.stream).thenAnswer((_) => const Stream.empty());
    await tester.pumpWidget(
      BlocProvider<AuthBloc>.value(
        value: auth,
        child: const MaterialApp(home: SplashScreen()),
      ),
    );
    await tester.pump();
    expect(find.byType(AppLoadingIndicator), findsNothing);
    expect(find.text('Notificaciones push'), findsOneWidget);
    expect(find.byType(LabeledToggle), findsNothing);
    expect(find.text('Recordatorios de Agenda'), findsOneWidget);
    expect(find.text('Habilitadas'), findsNothing);
    expect(find.text('Deshabilitadas'), findsNothing);
    expect(find.byType(Image), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    final permission = Completer<bool>();
    when(push.notificationsEnabled).thenAnswer((_) => permission.future);
    await tester.pumpWidget(
      MaterialApp(
        routes: {AppRoutes.profile: (_) => const Text('Perfil')},
        home: const Text('Inicio'),
      ),
    );
    final home = tester.element(find.text('Inicio'));
    NotificationPreferencesScreen.restoreAfterSettings(home, 'a');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.byType(AppLoadingIndicator), findsNothing);
    expect(find.text('Notificaciones push'), findsOneWidget);
    expect(find.text('Perfil'), findsNothing);
    expect(find.text('Inicio'), findsNothing);
    expect(find.text('No disponible'), findsNothing);
    permission.complete(false);
    await tester.pumpAndSettle();
    expect(find.text('Deshabilitadas'), findsOneWidget);
    await tester.tap(find.byType(AppCloseButton));
    await tester.pumpAndSettle();
    expect(find.text('Perfil'), findsOneWidget);
    Navigator.pop(tester.element(find.text('Perfil')));
    await tester.pumpAndSettle();
    NotificationPreferencesScreen.restoreAfterSettings(home, 'a');
    await tester.pumpAndSettle();
    expect(find.text('Inicio'), findsOneWidget);
  });

  testWidgets('another account cannot restore a pending settings return', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: NotificationPreferencesScreen(accountId: 'a')),
    );
    await tester.pumpAndSettle();
    await openSettings(tester);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(const MaterialApp(home: Text('Inicio')));
    final home = tester.element(find.text('Inicio'));
    NotificationPreferencesScreen.restoreAfterSettings(home, 'b');
    NotificationPreferencesScreen.restoreAfterSettings(home, 'a');
    await tester.pumpAndSettle();
    expect(find.text('Inicio'), findsOneWidget);
    expect(find.byType(NotificationPreferencesScreen), findsNothing);
  });

  testWidgets('profile opens preferences and refreshes permission on resume', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 932));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final auth = _Auth();
    when(() => auth.state).thenReturn(
      AuthSuccess(UserEntity.empty().copyWith(id: 'a', name: 'Ana')),
    );
    when(() => auth.stream).thenAnswer((_) => const Stream.empty());
    await tester.pumpWidget(
      BlocProvider<AuthBloc>.value(
        value: auth,
        child: const MaterialApp(home: ProfileScreen()),
      ),
    );
    await tester.tap(find.text('Notificaciones'));
    await tester.pumpAndSettle();
    expect(find.text('Deshabilitadas'), findsOneWidget);
    final toggles = find.byType(LabeledToggle);
    expect(toggles, findsNWidgets(5));
    for (final toggle in tester.widgetList<LabeledToggle>(toggles).take(3)) {
      expect(toggle.onChanged, isNull);
    }
    await openSettings(tester);
    when(push.notificationsEnabled).thenAnswer((_) async => true);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Habilitadas'), findsOneWidget);
    expect(
      di.sl<SharedPreferences>().containsKey('notifications.settingsReturn'),
      isFalse,
    );
    await openSettings(tester);
    final disabled = Completer<bool>();
    when(push.notificationsEnabled).thenAnswer((_) => disabled.future);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(find.text('Notificaciones push'), findsOneWidget);
    expect(find.byType(AppLoadingIndicator), findsNothing);
    disabled.complete(false);
    await tester.pumpAndSettle();
    expect(find.text('Deshabilitadas'), findsOneWidget);
    expect(tester.widget<LabeledToggle>(toggles.first).onChanged, isNull);
    await openSettings(tester);
    when(push.notificationsEnabled).thenAnswer((_) async => true);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Recordatorios de Agenda'));
    await tester.pumpAndSettle();
    expect(tester.widget<LabeledToggle>(toggles.first).value, isFalse);
    await tester.tap(find.byType(AppCloseButton));
    await tester.pumpAndSettle();
    expect(find.byType(ProfileScreen), findsOneWidget);
  });

  testWidgets(
    'email choices are local to the account and scroll on small screens',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 568));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      Future<void> open(String id) async {
        await tester.pumpWidget(
          MaterialApp(
            home: NotificationPreferencesScreen(
              key: ValueKey(id),
              accountId: id,
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Marketing'));
        await tester.pumpAndSettle();
      }

      bool marketing() =>
          tester.widget<LabeledToggle>(find.byType(LabeledToggle).last).value;
      await open('a');
      expect(marketing(), isFalse);
      await tester.tap(find.text('Marketing'));
      await tester.pumpAndSettle();
      expect(marketing(), isTrue);
      await open('b');
      expect(marketing(), isFalse);
      await open('a');
      expect(marketing(), isTrue);
    },
  );
}
