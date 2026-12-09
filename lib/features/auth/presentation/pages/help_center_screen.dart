import 'package:animal_record/core/injection_container.dart' as di;
import 'package:animal_record/core/network/api_client.dart';
import 'package:animal_record/core/network/api_exception.dart';
import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_spacing.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:animal_record/core/utils/error_display.dart';
import 'package:animal_record/core/widgets/buttons/app_back_button.dart';
import 'package:animal_record/core/widgets/buttons/app_close_button.dart';
import 'package:animal_record/core/widgets/buttons/custom_button.dart';
import 'package:animal_record/core/widgets/display/menu_item_row.dart';
import 'package:animal_record/core/widgets/inputs/custom_text_field.dart';
import 'package:animal_record/core/widgets/layout/modal_page_layout.dart';
import 'package:animal_record/features/home/presentation/widgets/animal_record_search_field.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../content/help_articles.dart';

class HelpCenterScreen extends StatelessWidget {
  const HelpCenterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return _HelpPage(
      title: 'Centro de ayuda',
      showClose: true,
      children: [
        MenuItemRow(
          title: 'Preguntas frecuentes',
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const _QuestionsScreen()),
          ),
        ),
        const SizedBox(height: AppSpacing.l),
        MenuItemRow(
          title: 'Contáctanos',
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const _ContactScreen()),
          ),
        ),
      ],
    );
  }
}

class _ContactScreen extends StatefulWidget {
  const _ContactScreen();

  @override
  State<_ContactScreen> createState() => _ContactScreenState();
}

class _ContactScreenState extends State<_ContactScreen> {
  static const _maxMessageLength = 4000;
  final _messageController = TextEditingController();
  String? _attemptedMessage;
  String? _idempotencyKey;
  String? _feedback;
  bool _sending = false;
  bool _pending = false;

  String get _message => _messageController.text.trim();
  bool get _isMessageValid =>
      _message.isNotEmpty && _message.length <= _maxMessageLength;

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_sending || !_isMessageValid) return;

    final message = _message;
    if (message != _attemptedMessage) {
      _attemptedMessage = message;
      _idempotencyKey = const Uuid().v4();
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _sending = true;
      _feedback = null;
    });

    var sent = false;
    int? statusCode;
    try {
      final response = await di.sl<ApiClient>().post<Map<String, dynamic>>(
        '/support/contact',
        data: {'message': message},
        options: Options(headers: {'Idempotency-Key': _idempotencyKey!}),
      );
      sent = response.statusCode == 200 && response.data?['status'] == 'SENT';
    } on ApiException catch (error) {
      statusCode = error.statusCode;
    } on Exception {
      // An interrupted request can still have been received by the server.
    }

    if (!mounted) return;
    if (sent) _messageController.clear();
    setState(() {
      _sending = false;
      _pending = statusCode == 409;
      if (sent) {
        _attemptedMessage = null;
        _idempotencyKey = null;
      } else {
        _feedback = switch (statusCode) {
          409 => 'Tu mensaje sigue en proceso. Puedes comprobar su estado.',
          429 =>
            'Alcanzaste el límite de 5 envíos por cuenta en un bloque de '
                '15 minutos. Inténtalo más tarde.',
          _ => 'No pudimos confirmar el envío. Puedes intentarlo de nuevo.',
        };
      }
    });
    if (sent) ErrorDisplay.showSuccess(context, 'Mensaje enviado.');
  }

  @override
  Widget build(BuildContext context) {
    return _HelpPage(
      title: 'Contáctanos',
      bottomChild: CustomButton(
        text: _pending && _message == _attemptedMessage
            ? 'Comprobar envío'
            : 'Enviar',
        isLoading: _sending,
        onPressed: _isMessageValid && !_sending ? _send : null,
      ),
      children: [
        Text(
          'Déjanos saber cómo podemos mejorar. Puede que nos comuniquemos '
          'contigo para solicitar más información.',
          style: AppTypography.body4,
        ),
        const SizedBox(height: AppSpacing.l),
        CustomTextField(
          label: '',
          hint: 'Explica tus ideas o preguntas',
          controller: _messageController,
          enabled: !_sending,
          maxLength: TextField.noMaxLength,
          maxLines: 4,
          keyboardType: TextInputType.multiline,
          textInputAction: TextInputAction.newline,
          textCapitalization: TextCapitalization.sentences,
          errorText: _message.length > _maxMessageLength
              ? 'El mensaje debe tener máximo 4000 caracteres.'
              : null,
          onChanged: (_) => setState(() => _feedback = null),
        ),
        if (_feedback != null) ...[
          const SizedBox(height: AppSpacing.m),
          Semantics(
            liveRegion: true,
            child: Text(_feedback!, style: AppTypography.body4),
          ),
        ],
      ],
    );
  }
}

class _QuestionsScreen extends StatefulWidget {
  const _QuestionsScreen();

  @override
  State<_QuestionsScreen> createState() => _QuestionsScreenState();
}

class _QuestionsScreenState extends State<_QuestionsScreen> {
  static const _pageSize = 6;
  static final _accentedVowels = RegExp('[áéíóúü]');
  final _searchController = TextEditingController();
  int _visibleCount = _pageSize;

  String _normalize(String text) => text.toLowerCase().replaceAllMapped(
    _accentedVowels,
    (match) => 'aeiouu'['áéíóúü'.indexOf(match[0]!)],
  );

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _normalize(_searchController.text.trim());
    final results = helpArticles
        .where((article) => _normalize(article.question).contains(query))
        .toList();

    return _HelpPage(
      title: 'Preguntas frecuentes',
      children: [
        Text(
          'Resuelve tus dudas o envíanos tu consulta.',
          style: AppTypography.body4,
        ),
        const SizedBox(height: AppSpacing.xl),
        AnimalRecordSearchField(
          controller: _searchController,
          textInputAction: TextInputAction.search,
          onChanged: (_) => setState(() => _visibleCount = _pageSize),
        ),
        const SizedBox(height: AppSpacing.m),
        if (results.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.m),
            child: Text(
              'No se encontraron preguntas.',
              style: AppTypography.body4,
            ),
          ),
        for (final article in results.take(_visibleCount))
          ListTile(
            title: Text(article.question, style: AppTypography.body4),
            onTap: () {
              FocusScope.of(context).unfocus();
              _openArticle(context, article);
            },
          ),
        if (results.length > _visibleCount)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => setState(() => _visibleCount += _pageSize),
              child: Text(
                'Ver más',
                style: AppTypography.body4Bold.copyWith(
                  color: AppColors.primaryFrances,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

void _openArticle(BuildContext context, HelpArticle article) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => _HelpPage(
        title: article.question,
        children: [SelectableText(article.answer, style: AppTypography.body4)],
      ),
    ),
  );
}

class _HelpPage extends StatelessWidget {
  const _HelpPage({
    required this.title,
    required this.children,
    this.showClose = false,
    this.bottomChild,
  });

  final String title;
  final List<Widget> children;
  final bool showClose;
  final Widget? bottomChild;

  @override
  Widget build(BuildContext context) {
    final list = ListView(
      primary: showClose ? null : true,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.l,
        0,
        AppSpacing.l,
        AppSpacing.l,
      ),
      children: children,
    );

    return ModalPageLayout(
      title: title,
      titleStyle: showClose ? AppTypography.heading2 : AppTypography.body4Bold,
      titlePadding: EdgeInsets.fromLTRB(
        AppSpacing.l,
        80,
        AppSpacing.l,
        bottomChild == null ? AppSpacing.xl : AppSpacing.l,
      ),
      panelTopRadius: AppSpacing.m,
      bottomSafeAreaColor: AppColors.white,
      bottomChild: bottomChild,
      bottomPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.l),
      scrollBody: false,
      trailingIcon: showClose
          ? const AppCloseButton(showText: false)
          : const SizedBox.shrink(),
      headerChildren: [
        if (!showClose)
          const Positioned(
            top: AppSpacing.xl,
            left: AppSpacing.l,
            child: SizedBox(
              width: 48,
              child: AppBackButton(
                color: AppColors.greyMedio,
                alignment: Alignment.centerLeft,
              ),
            ),
          ),
      ],
      child: showClose
          ? list
          : ScrollConfiguration(
              behavior: ScrollConfiguration.of(
                context,
              ).copyWith(scrollbars: false),
              child: RawScrollbar(
                thumbColor: AppColors.greyMedio.withValues(alpha: 0.45),
                radius: const Radius.circular(2),
                thickness: 2,
                thumbVisibility: true,
                interactive: false,
                crossAxisMargin: AppSpacing.xxs,
                scrollbarOrientation: ScrollbarOrientation.right,
                child: list,
              ),
            ),
    );
  }
}
