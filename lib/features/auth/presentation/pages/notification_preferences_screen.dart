import 'package:animal_record/core/constants/app_routes.dart';
import 'package:animal_record/core/injection_container.dart' as di;
import 'package:animal_record/core/notifications/data/firebase_push_notifications.dart';
import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_spacing.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:animal_record/core/utils/error_display.dart';
import 'package:animal_record/core/widgets/buttons/app_close_button.dart';
import 'package:animal_record/core/widgets/inputs/labeled_toggle.dart';
import 'package:animal_record/core/widgets/layout/modal_page_layout.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum _Preference {
  agenda('Recordatorios de Agenda'),
  drafts('Recordatorios de Borradores'),
  account('Sobre Mi cuenta'),
  updates('Actualizaciones del producto'),
  marketing('Marketing');

  const _Preference(this.label);
  final String label;
}

class NotificationPreferencesScreen extends StatefulWidget {
  const NotificationPreferencesScreen({super.key, required this.accountId})
    : _preview = false;

  const NotificationPreferencesScreen._preview()
    : accountId = null,
      _preview = true;

  final bool _preview;

  final String? accountId;

  static const _returnKey = 'notifications.settingsReturn';

  static String? get _pendingAccount {
    final pending = di.sl<SharedPreferences>().getString(_returnKey);
    if (pending == null) return null;
    final separator = pending.lastIndexOf(':');
    if (separator <= 0) return null;
    final expires = int.tryParse(pending.substring(separator + 1));
    if (expires == null || expires <= DateTime.now().millisecondsSinceEpoch) {
      return null;
    }
    return pending.substring(0, separator);
  }

  static bool get hasPendingReturn => _pendingAccount != null;

  // Keep the same layout while authentication runs, without account data.
  static const restoring = IgnorePointer(
    child: NotificationPreferencesScreen._preview(),
  );

  static void open(BuildContext context, String? accountId) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => NotificationPreferencesScreen(accountId: accountId),
      ),
    );
  }

  // Revoking permission in system settings can restart the app.
  static void restoreAfterSettings(BuildContext context, String? accountId) {
    final preferences = di.sl<SharedPreferences>();
    if (!preferences.containsKey(_returnKey)) return;
    final pending = _pendingAccount;
    preferences.remove(_returnKey);
    if (accountId == null || accountId != pending) return;
    if (ModalRoute.of(context)?.isCurrent != true) return;
    Navigator.of(context).pushNamed(AppRoutes.profile);
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        transitionDuration: Duration.zero,
        pageBuilder: (_, _, _) =>
            NotificationPreferencesScreen(accountId: accountId),
      ),
    );
  }

  @override
  State<NotificationPreferencesScreen> createState() =>
      _NotificationPreferencesScreenState();
}

class _NotificationPreferencesScreenState
    extends State<NotificationPreferencesScreen> {
  final _push = di.sl<FirebasePushNotifications>();
  final _preferences = di.sl<SharedPreferences>();
  final _settingsLink = TapGestureRecognizer();
  AppLifecycleListener? _lifecycle;
  bool? _enabled;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    if (widget._preview) return;
    _settingsLink.onTap = _openSettings;
    _lifecycle = AppLifecycleListener(
      onResume: () {
        _clearPendingReturn();
        _refreshPermission();
      },
    );
    _refreshPermission();
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    _settingsLink.dispose();
    super.dispose();
  }

  void _clearPendingReturn() {
    const key = NotificationPreferencesScreen._returnKey;
    if (_preferences.containsKey(key)) _preferences.remove(key);
  }

  Future<void> _refreshPermission() async {
    bool? enabled;
    try {
      enabled = await _push.notificationsEnabled().timeout(
        const Duration(seconds: 10),
      );
    } catch (_) {
      enabled = null;
    }
    if (mounted) {
      setState(() {
        _enabled = enabled;
        _loading = false;
      });
    }
  }

  Future<void> _openSettings() async {
    try {
      final accountId = widget.accountId;
      if (accountId != null && accountId.isNotEmpty) {
        final expires = DateTime.now().add(const Duration(minutes: 10));
        final saved = await _preferences.setString(
          NotificationPreferencesScreen._returnKey,
          '$accountId:${expires.millisecondsSinceEpoch}',
        );
        if (!saved || !mounted) {
          _clearPendingReturn();
          if (mounted) {
            ErrorDisplay.showError(
              context,
              'No se pudo preparar el regreso a Notificaciones.',
            );
          }
          return;
        }
      }
      if (!mounted) return;
      if (await _push.openNotificationSettings()) return;
    } catch (_) {
      // The system may not expose a settings activity.
    }
    _clearPendingReturn();
    if (mounted) {
      ErrorDisplay.showError(
        context,
        'No se pudieron abrir los ajustes del dispositivo.',
      );
    }
  }

  @override
  Widget build(BuildContext context) => _preferencesPage(context);

  Widget _preferencesPage(BuildContext context) => ModalPageLayout(
    title: 'Notificaciones',
    titleStyle: AppTypography.body1,
    titlePadding: const EdgeInsets.only(top: 72, bottom: AppSpacing.l),
    backgroundColor: AppColors.white,
    bottomSafeAreaColor: AppColors.white,
    panelTopRadius: 16,
    trailingIcon: Semantics(
      label: 'Cerrar',
      button: true,
      child: const AppCloseButton(
        showText: false,
        contentColor: AppColors.greyIconos,
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _section('Push'),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 36),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  spacing: AppSpacing.xs,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('Notificaciones push', style: AppTypography.body4),
                    Text(
                      _loading
                          ? ''
                          : switch (_enabled) {
                              true => 'Habilitadas',
                              false => 'Deshabilitadas',
                              null => 'No disponible',
                            },
                      textAlign: TextAlign.end,
                      style: AppTypography.body6.copyWith(
                        color: AppColors.greyBordes,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.s),
              Text.rich(
                TextSpan(
                  style: AppTypography.body6.copyWith(height: 1.5),
                  children: [
                    const TextSpan(
                      text:
                          'Recibe notificaciones por fuera de AnimalRecord.\nPara modificarlas, ve a las ',
                    ),
                    TextSpan(
                      text: 'configuraciones del dispositivo',
                      recognizer: _settingsLink,
                      style: const TextStyle(
                        color: AppColors.semanticAzulMedio,
                        decoration: TextDecoration.underline,
                        decorationColor: AppColors.semanticAzulMedio,
                      ),
                    ),
                    const TextSpan(text: '.'),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.l),
              _toggle(_Preference.agenda, push: true),
              _toggle(_Preference.drafts, push: true),
              _toggle(_Preference.account, push: true),
            ],
          ),
        ),
        _section('Correo electrónico'),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _toggle(_Preference.updates),
              Text(
                'Sé el primero en conocer nuestras novedades, actualizaciones y cambios.',
                style: AppTypography.body6.copyWith(height: 1.5),
              ),
              const SizedBox(height: AppSpacing.xs),
              _toggle(_Preference.marketing),
              Text(
                'Notifícame sobre publicaciones y ofertas.',
                style: AppTypography.body6.copyWith(height: 1.5),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _section(String label) => ColoredBox(
    color: AppColors.bgBlancoAntiFlash,
    child: Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.l,
        vertical: AppSpacing.xs,
      ),
      child: Text(label, style: AppTypography.body4),
    ),
  );

  Widget _toggle(_Preference preference, {bool push = false}) {
    if (widget._preview) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.s),
        child: Row(
          children: [
            Expanded(
              child: Text(
                preference.label,
                style: AppTypography.body4.copyWith(
                  color: AppColors.greyTextos,
                ),
              ),
            ),
            const SizedBox(
              width: 44 + AppSpacing.xs,
              height: AppSpacing.iconSizeSmall,
            ),
          ],
        ),
      );
    }
    final key = 'notifications.${widget.accountId}.${preference.name}';
    final value =
        _preferences.getBool(key) ?? (preference != _Preference.marketing);
    final enabled = widget.accountId != null && (!push || _enabled == true);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s),
      child: LabeledToggle(
        label: preference.label,
        trailing: true,
        value: value,
        activeColor: AppColors.semanticAzulMedio.withValues(
          alpha: enabled ? 1 : .16,
        ),
        onChanged: enabled ? (next) => _save(key, next) : null,
      ),
    );
  }

  Future<void> _save(String key, bool value) async {
    try {
      if (await _preferences.setBool(key, value)) {
        if (mounted) setState(() {});
        return;
      }
    } catch (_) {
      // Surface storage failures without confirming a change.
    }
    if (mounted) {
      ErrorDisplay.showError(context, 'No se pudo guardar la preferencia.');
    }
  }
}
