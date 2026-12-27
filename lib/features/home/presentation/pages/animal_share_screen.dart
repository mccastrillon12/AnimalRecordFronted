import 'package:animal_record/core/network/api_exception.dart';
import 'package:animal_record/core/theme/app_borders.dart';
import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_spacing.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:animal_record/core/utils/error_display.dart';
import 'package:animal_record/core/utils/save_file_bytes.dart';
import 'package:animal_record/core/widgets/buttons/app_back_button.dart';
import 'package:animal_record/features/auth/domain/entities/user_entity.dart';
import 'package:animal_record/features/home/data/services/animal_share_service.dart';
import 'package:animal_record/features/home/presentation/models/animal_model.dart';
import 'package:animal_record/features/home/presentation/pages/animal_share_info_screen.dart';
import 'package:animal_record/features/home/presentation/utils/animal_share_qr.dart';
import 'package:animal_record/features/home/presentation/widgets/animal_action_button.dart';
import 'package:flutter/cupertino.dart' show CupertinoSwitch;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

class AnimalShareScreen extends StatefulWidget {
  final AnimalModel animal;
  final AnimalShareService service;
  final UserEntity? owner;
  final Future<Uint8List> Function(String) createQr;

  const AnimalShareScreen({
    super.key,
    required this.animal,
    required this.service,
    this.owner,
    this.createQr = createAnimalShareQr,
  });

  @override
  State<AnimalShareScreen> createState() => _AnimalShareScreenState();
}

class _AnimalShareScreenState extends State<AnimalShareScreen> {
  AnimalShareSettings? _settings;
  Uint8List? _qr;
  bool _loading = false;
  Future<bool>? _pendingPreferences;
  bool _openingLinkAction = false;

  String get _animalId => widget.animal.id;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final settings = await widget.service.read(_animalId);
      if (!mounted) return;
      await _applySettings(
        settings.url == null
            ? await widget.service.create(_animalId)
            : settings,
      );
    } catch (_) {
      if (mounted) {
        ErrorDisplay.showError(context, 'No se pudo cargar el enlace.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _applySettings(AnimalShareSettings settings) async {
    if (!mounted) return;
    final url = settings.url;
    var qr = _qr;
    if (url == null) {
      qr = null;
    } else if (url != _settings?.url || qr == null) {
      qr = await widget.createQr(url);
    }
    if (!mounted) return;
    setState(() {
      _settings = settings;
      _qr = qr;
    });
  }

  Future<void> _savePreferences({
    required bool showPhone,
    required bool showEmail,
  }) async {
    if (_pendingPreferences != null) return;
    final save = _persistPreferences(
      showPhone: showPhone,
      showEmail: showEmail,
    );
    setState(() {
      _pendingPreferences = save;
    });
    try {
      await save;
    } finally {
      if (mounted) setState(() => _pendingPreferences = null);
    }
  }

  Future<bool> _persistPreferences({
    required bool showPhone,
    required bool showEmail,
  }) async {
    try {
      await _applySettings(
        await widget.service.update(
          _animalId,
          showPhone: showPhone,
          showEmail: showEmail,
        ),
      );
      return true;
    } catch (error) {
      if (!mounted) return false;
      if (error is ApiException && error.statusCode == 409) {
        try {
          await _applySettings(await widget.service.read(_animalId));
          if (mounted) {
            ErrorDisplay.showError(
              context,
              'El enlace cambió. Revisa la configuración actual.',
            );
          }
          return false;
        } catch (_) {
          if (!mounted) return false;
          setState(() {
            _settings = null;
            _qr = null;
          });
        }
      }
      if (mounted) {
        ErrorDisplay.showError(context, 'No se pudo guardar la configuración.');
      }
      return false;
    }
  }

  Future<void> _useLink(
    Future<void> Function(String url, Uint8List qr) action, {
    required String failure,
  }) async {
    if (_openingLinkAction) return;
    _openingLinkAction = true;
    try {
      final pending = _pendingPreferences;
      if (pending != null && !await pending) return;
      if (!mounted) return;
      final url = _settings?.url;
      final qr = _qr;
      if (url != null && qr != null) await action(url, qr);
    } catch (_) {
      if (mounted) ErrorDisplay.showError(context, failure);
    } finally {
      _openingLinkAction = false;
    }
  }

  Future<void> _openInfo() async {
    if (_openingLinkAction) return;
    _openingLinkAction = true;
    try {
      final pending = _pendingPreferences;
      if (pending != null && !await pending) return;
      if (!mounted) return;
      final settings = _settings;
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => AnimalShareInfoScreen(
            animal: widget.animal,
            owner: widget.owner,
            showPhone: settings?.showPhone ?? false,
            showEmail: settings?.showEmail ?? false,
          ),
        ),
      );
    } finally {
      _openingLinkAction = false;
    }
  }

  Future<void> _share(BuildContext buttonContext) {
    final box = buttonContext.findRenderObject()! as RenderBox;
    final origin = box.localToGlobal(Offset.zero) & box.size;
    return _useLink((url, _) async {
      await SharePlus.instance.share(
        ShareParams(
          text: url,
          title: widget.animal.name,
          sharePositionOrigin: origin,
        ),
      );
    }, failure: 'No se pudo compartir el enlace.');
  }

  Future<void> _copyLink() => _useLink((url, _) async {
    await Clipboard.setData(ClipboardData(text: url));
    if (mounted) ErrorDisplay.showSuccess(context, 'Enlace copiado.');
  }, failure: 'No se pudo copiar el enlace.');

  Future<void> _downloadQr() => _useLink((_, qr) async {
    final code = widget.animal.code.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final saved = await saveFileBytes(
      fileName: 'QR-$code.png',
      mimeType: 'image/png',
      extension: 'png',
      bytes: qr,
      dialogTitle: 'Guardar código QR',
    );
    if (mounted && saved != null) {
      ErrorDisplay.showSuccess(context, 'Código QR guardado.');
    }
  }, failure: 'No se pudo guardar el código QR.');

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, viewport) =>
        _buildScreen(viewport.maxWidth > viewport.maxHeight),
  );

  Widget _buildScreen(bool landscape) {
    final settings = _settings;
    final hasLink = settings?.url != null;
    final bodyStyle = AppTypography.body4.copyWith(color: AppColors.white);

    final header = Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.m,
            landscape ? AppSpacing.xxs : AppSpacing.xl,
            AppSpacing.m,
            0,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const AppBackButton(label: 'Atrás'),
              TextButton.icon(
                onPressed: _openInfo,
                iconAlignment: IconAlignment.end,
                icon: const Icon(Icons.visibility, size: 22),
                label: const Text('Ver Info.'),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.white,
                  disabledForegroundColor: AppColors.greyBordes,
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: landscape ? AppSpacing.xxs : AppSpacing.l),
        Text(
          'Compartir',
          style: AppTypography.heading1.copyWith(color: AppColors.white),
        ),
        SizedBox(height: landscape ? AppSpacing.s : AppSpacing.xxl),
      ],
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: Scaffold(
        body: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: AppColors.backgroundDegrade,
          ),
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: landscape ? 900 : 480),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final qrSize = landscape
                        ? (constraints.maxHeight - 176).clamp(144.0, 288.0)
                        : 288.0;
                    final content = hasLink
                        ? ListView(
                            padding: EdgeInsets.zero,
                            children: [
                              if (landscape) header,
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  AppSpacing.l,
                                  0,
                                  AppSpacing.l,
                                  AppSpacing.l,
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: _linkContents(
                                    settings!,
                                    bodyStyle,
                                    qrSize,
                                  ),
                                ),
                              ),
                            ],
                          )
                        : _buildPlaceholder(settings == null, bodyStyle);
                    if (landscape && hasLink) return content;
                    return Column(
                      children: [
                        header,
                        Expanded(child: content),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPlaceholder(bool loadFailed, TextStyle style) {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.white),
      );
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.l),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              loadFailed
                  ? 'No se pudo cargar el enlace.'
                  : 'El animal no tiene un enlace disponible.',
              textAlign: TextAlign.center,
              style: style,
            ),
            const SizedBox(height: AppSpacing.m),
            FilledButton(
              onPressed: _load,
              child: Text(loadFailed ? 'Reintentar' : 'Generar enlace'),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _linkContents(
    AnimalShareSettings settings,
    TextStyle bodyStyle,
    double qrSize,
  ) {
    final animal = widget.animal;
    return [
      Container(
        margin: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.s,
          AppSpacing.xs,
          AppSpacing.s,
          AppSpacing.l,
        ),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: AppBorders.medium(),
        ),
        child: Column(
          children: [
            Image.memory(
              _qr!,
              width: qrSize,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.none,
              semanticLabel: 'Código QR del perfil de ${animal.name}',
            ),
            const SizedBox(height: AppSpacing.xxs),
            Text(
              '${animal.name} - ${animal.code}',
              textAlign: TextAlign.center,
              style: AppTypography.body1,
            ),
          ],
        ),
      ),
      SizedBox(height: qrSize < 288 ? AppSpacing.m : AppSpacing.xxl),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Builder(
              builder: (context) => AnimalActionButton(
                iconPath: 'assets/icons/vuesax-bold-send-2.svg',
                label: 'Compartir',
                onTap: () => _share(context),
              ),
            ),
          ),
          Expanded(
            child: AnimalActionButton(
              iconPath: 'assets/icons/vuesax-bold-link-circle.svg',
              label: 'Copiar enlace',
              onTap: _copyLink,
            ),
          ),
          Expanded(
            child: AnimalActionButton(
              iconPath: 'assets/icons/vuesax-bold-receive-square1.svg',
              label: 'Descargar QR',
              onTap: _downloadQr,
            ),
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.xl),
      Text(
        'Configuraciones',
        style: bodyStyle.copyWith(fontWeight: FontWeight.w600),
      ),
      const SizedBox(height: AppSpacing.xxs),
      Text(
        'Enciende o apaga las siguientes configuraciones dependiendo de qué tipo de información personal quieres compartir.',
        style: AppTypography.body6.copyWith(
          color: AppColors.white,
          height: 1.55,
        ),
      ),
      const SizedBox(height: AppSpacing.m),
      _preference(
        'Mostrar número celular',
        settings.showPhone,
        (value) =>
            _savePreferences(showPhone: value, showEmail: settings.showEmail),
        bodyStyle,
      ),
      _preference(
        'Mostrar correo electrónico',
        settings.showEmail,
        (value) =>
            _savePreferences(showPhone: settings.showPhone, showEmail: value),
        bodyStyle,
      ),
    ];
  }

  Widget _preference(
    String label,
    bool value,
    ValueChanged<bool> onChanged,
    TextStyle style,
  ) => MergeSemantics(
    child: Row(
      children: [
        SizedBox(
          width: 66,
          height: 46,
          child: Center(
            child: Transform.scale(
              scale: 0.72,
              transformHitTests: false,
              child: CupertinoSwitch(
                value: value,
                onChanged: _pendingPreferences == null ? onChanged : null,
                activeTrackColor: AppColors.primaryFrances,
                inactiveTrackColor: AppColors.greyMedio,
              ),
            ),
          ),
        ),
        Expanded(child: Text(label, style: style)),
      ],
    ),
  );
}
