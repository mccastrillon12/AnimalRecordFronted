import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:animal_record/core/theme/app_spacing.dart';
import 'package:animal_record/core/theme/app_borders.dart';

class CustomTextField extends StatefulWidget {
  final String label;
  final String? hint;
  final TextEditingController? controller;
  final bool isPassword;
  final TextInputType keyboardType;
  final String? Function(String?)? validator;
  final Widget? suffixIcon;
  final String? suffixText;
  final TextStyle? suffixStyle;
  final bool suffixTextWhenNotEmpty;
  final Widget? prefixIcon;
  final String? prefixText;
  final TextStyle? labelStyle;
  final Color? optionalLabelColor;
  final TextStyle? hintStyle;
  final InputBorder? border;
  final InputBorder? enabledBorder;
  final InputBorder? focusedBorder;
  final Color? borderColor;
  final bool? obscureText;
  final VoidCallback? onToggleVisibility;
  final int? maxLength;
  final int maxLines;
  final List<TextInputFormatter>? inputFormatters;
  final VoidCallback? onEditingComplete;
  final TextInputAction? textInputAction;
  final String? errorText;
  final bool? enabled;
  final ValueChanged<String>? onSubmitted;
  final FocusNode? focusNode;
  final String? initialValue;
  final ValueChanged<String>? onChanged;
  final Duration? validationDelay;
  final bool hideErrorText;
  final bool enforceMaxLength;
  final RegExp? allowPattern;
  final String? patternErrorMessage;
  final bool strictValidation;
  final ValueChanged<String?>? onErrorChanged;

  final TextCapitalization textCapitalization;

  const CustomTextField({
    super.key,
    required this.label,
    this.hint,
    this.controller,
    this.isPassword = false,
    this.keyboardType = TextInputType.text,
    this.textCapitalization = TextCapitalization.none,
    this.validator,
    this.suffixIcon,
    this.suffixText,
    this.suffixStyle,
    this.suffixTextWhenNotEmpty = false,
    this.prefixIcon,
    this.prefixText,
    this.labelStyle,
    this.optionalLabelColor,
    this.hintStyle,
    this.border,
    this.enabledBorder,
    this.focusedBorder,
    this.borderColor,
    this.obscureText,
    this.onToggleVisibility,
    this.maxLength,
    this.maxLines = 1,
    this.inputFormatters,
    this.onEditingComplete,
    this.textInputAction,
    this.errorText,
    this.enabled,
    this.onSubmitted,
    this.focusNode,
    this.initialValue,
    this.onChanged,
    this.validationDelay,
    this.hideErrorText = false,
    this.enforceMaxLength = true,
    this.allowPattern,
    this.patternErrorMessage,
    this.strictValidation = false,
    this.onErrorChanged,
  });

  @override
  State<CustomTextField> createState() => _CustomTextFieldState();
}

class _CustomTextFieldState extends State<CustomTextField> {
  late FocusNode _focusNode;
  Timer? _validationTimer;

  String? _internalErrorText;

  @override
  void initState() {
    super.initState();
    _focusNode = widget.focusNode ?? FocusNode();
    _focusNode.addListener(_onFocusChange);
    _addControllerListener();
  }

  @override
  void didUpdateWidget(covariant CustomTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller ||
        oldWidget.suffixTextWhenNotEmpty != widget.suffixTextWhenNotEmpty) {
      if (oldWidget.suffixTextWhenNotEmpty) {
        oldWidget.controller?.removeListener(_onControllerChanged);
      }
      _addControllerListener();
    }
  }

  void _addControllerListener() {
    if (widget.suffixTextWhenNotEmpty) {
      widget.controller?.addListener(_onControllerChanged);
    }
  }

  void _onControllerChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChange);
    if (widget.suffixTextWhenNotEmpty) {
      widget.controller?.removeListener(_onControllerChanged);
    }
    _validationTimer?.cancel();
    if (widget.focusNode == null) {
      _focusNode.dispose();
    }
    super.dispose();
  }

  void _runAutoValidation() {
    if (!mounted) return;
    final text = widget.controller?.text.trim() ?? '';

    String? error;
    if (widget.validator != null) {
      error = widget.validator!(text);
    }

    if (_internalErrorText != error) {
      setState(() => _internalErrorText = error);
      widget.onErrorChanged?.call(error);
    }
  }

  void _onFocusChange() {
    if (!_focusNode.hasFocus) {
      _runAutoValidation();
    }
  }

  void _onChanged(String val) {
    if (widget.validationDelay != null) {
      final text = val.trim();
      final newError = widget.validator?.call(text);

      if (newError == null) {
        // If valid or empty, clear immediately
        _validationTimer?.cancel();
        if (_internalErrorText != null) {
          setState(() => _internalErrorText = null);
          widget.onErrorChanged?.call(null);
        }
      } else {
        if (_internalErrorText != null) {
          // If already showing an error, update it immediately to stay responsive
          _validationTimer?.cancel();
          setState(() => _internalErrorText = newError);
          widget.onErrorChanged?.call(newError);
        } else {
          // If no error is showing, use the delay
          _validationTimer?.cancel();
          _validationTimer = Timer(widget.validationDelay!, () {
            _runAutoValidation();
          });
        }
      }
    } else if (_internalErrorText != null) {
      _runAutoValidation();
    }
    widget.onChanged?.call(val);
  }

  @override
  Widget build(BuildContext context) {
    final defaultBorder = OutlineInputBorder(
      borderRadius: AppBorders.small(),
      borderSide: const BorderSide(color: AppColors.greyBordes, width: 1.0),
    );

    final errorBorder = OutlineInputBorder(
      borderRadius: AppBorders.small(),
      borderSide: const BorderSide(color: AppColors.error, width: 1.0),
    );

    final currentErrorText = widget.errorText ?? _internalErrorText;

    List<TextInputFormatter> formatters =
        widget.inputFormatters?.toList() ?? [];
    if (widget.strictValidation) {
      formatters.add(
        ErrorTriggeringTextInputFormatter(
          allowPattern: widget.allowPattern,
          patternErrorMessage: widget.patternErrorMessage,
          maxLength: widget.maxLength,
          onError: (error) {
            if (_internalErrorText != error) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) {
                  setState(() => _internalErrorText = error);
                  widget.onErrorChanged?.call(error);
                }
              });
            }
          },
          onSuccess: () {
            if (_internalErrorText != null && widget.errorText == null) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) {
                  setState(() => _internalErrorText = null);
                  widget.onErrorChanged?.call(null);
                }
              });
            }
          },
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.label.isNotEmpty)
          SizedBox(
            height: 18,
            child: Align(
              alignment: Alignment.centerLeft,
              child: RichText(
                text: TextSpan(
                  children: [
                    TextSpan(
                      text: widget.label
                          .replaceAll(' (Opcional)', '')
                          .replaceAll('(Opcional)', '')
                          .replaceAll('(opcional)', '')
                          .trim(),
                      style: (widget.labelStyle ?? AppTypography.body6),
                    ),
                    if (widget.label.toLowerCase().contains('(opcional)'))
                      TextSpan(
                        text: widget.label.contains('(opcional)')
                            ? ' (opcional)'
                            : ' (Opcional)',
                        style: (widget.labelStyle ?? AppTypography.body6)
                            .copyWith(
                              color:
                                  widget.optionalLabelColor ??
                                  AppColors.greyBordes,
                            ),
                      ),
                  ],
                ),
              ),
            ),
          ),

        if (widget.label.isNotEmpty)
          const SizedBox(height: AppSpacing.inputTopPadding),

        Padding(
          padding: const EdgeInsets.only(top: 0),
          child: SizedBox(
            height: widget.maxLines == 1 ? AppSpacing.inputHeight : null,
            child: TextFormField(
              controller: widget.controller,
              initialValue: widget.initialValue,
              focusNode: _focusNode,
              enabled: widget.enabled,
              onTap: () {
                // If another field currently has focus, dismiss keyboard first
                // then re-request focus on this field after a microtask.
                final currentFocus = FocusManager.instance.primaryFocus;
                if (currentFocus != null &&
                    currentFocus != _focusNode &&
                    currentFocus.hasPrimaryFocus) {
                  currentFocus.unfocus();
                  Future.microtask(() {
                    if (mounted) _focusNode.requestFocus();
                  });
                }
              },
              obscureText: widget.obscureText ?? widget.isPassword,
              keyboardType: widget.keyboardType,
              textCapitalization: widget.textCapitalization,
              validator: widget.validator,
              onChanged: _onChanged,
              maxLength: widget.maxLength ?? (widget.isPassword ? 20 : 50),
              maxLines: widget.maxLines,
              maxLengthEnforcement: MaxLengthEnforcement.enforced,
              buildCounter:
                  (
                    context, {
                    required currentLength,
                    required isFocused,
                    maxLength,
                  }) => null,
              inputFormatters: formatters,
              onFieldSubmitted: widget.onSubmitted,
              onEditingComplete: widget.onEditingComplete,
              textInputAction: widget.textInputAction,
              textAlignVertical: TextAlignVertical.center,
              style: AppTypography.inputValue(enabled: widget.enabled ?? true),
              decoration: InputDecoration(
                filled: true,
                fillColor: (widget.enabled ?? true)
                    ? AppColors.white
                    : const Color(0xFFF5F6FA),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  vertical: 10,
                  horizontal: 12,
                ),
                prefixIconConstraints: const BoxConstraints(
                  minWidth: 0,
                  minHeight: 0,
                ),
                hintText: (widget.enabled ?? true) ? widget.hint : null,

                errorText: null,
                hintStyle:
                    widget.hintStyle ??
                    AppTypography.body4.copyWith(color: AppColors.greyBordes),
                suffixText:
                    widget.suffixTextWhenNotEmpty &&
                        (widget.controller?.text.isEmpty ?? true)
                    ? null
                    : widget.suffixText,
                suffixStyle:
                    widget.suffixStyle ??
                    AppTypography.body4.copyWith(color: AppColors.greyBordes),
                prefixIcon: widget.prefixIcon,

                prefix: widget.prefixText != null
                    ? Text(
                        '${widget.prefixText} ',
                        style: AppTypography.body4.copyWith(
                          color: AppColors.greyMedio,
                        ),
                      )
                    : null,
                suffixIcon:
                    widget.suffixIcon ??
                    (widget.isPassword
                        ? IconButton(
                            icon: Image.asset(
                              (widget.obscureText ?? true)
                                  ? 'assets/icons/vuesax-bold-eye.png'
                                  : 'assets/icons/vuesax-bold-eye-slash.png',
                              width: 20,
                              height: 20,
                              color: AppColors.greyMedio,
                            ),
                            onPressed: widget.onToggleVisibility,
                          )
                        : null),
                border: currentErrorText != null
                    ? errorBorder
                    : (widget.enabled ?? true)
                    ? (widget.border ?? defaultBorder)
                    : OutlineInputBorder(
                        borderRadius: AppBorders.small(),
                        borderSide: const BorderSide(
                          color: Color(0xFFE8E9EC),
                          width: 1.0,
                        ),
                      ),
                enabledBorder: currentErrorText != null
                    ? errorBorder
                    : (widget.enabledBorder ?? defaultBorder),
                focusedBorder: currentErrorText != null
                    ? errorBorder
                    : (widget.focusedBorder ?? defaultBorder),
                disabledBorder: OutlineInputBorder(
                  borderRadius: AppBorders.small(),
                  borderSide: const BorderSide(
                    color: Color(0xFFE8E9EC),
                    width: 1.0,
                  ),
                ),
              ),
            ),
          ),
        ),

        if (currentErrorText != null && !widget.hideErrorText) ...[
          const SizedBox(height: 4),
          Text(
            currentErrorText,
            style: AppTypography.body5.copyWith(
              color: AppColors.error,
              height: 1.2,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ],
    );
  }
}

class ErrorTriggeringTextInputFormatter extends TextInputFormatter {
  final RegExp? allowPattern;
  final String? patternErrorMessage;
  final int? maxLength;
  final void Function(String) onError;
  final VoidCallback onSuccess;

  ErrorTriggeringTextInputFormatter({
    this.allowPattern,
    this.patternErrorMessage,
    this.maxLength,
    required this.onError,
    required this.onSuccess,
  });

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (newValue.text.isEmpty) {
      onSuccess();
      return newValue;
    }

    if (maxLength != null && newValue.text.length > maxLength!) {
      onError('Este campo recibe un máximo de $maxLength caracteres.');
      return oldValue;
    }

    if (allowPattern != null && !allowPattern!.hasMatch(newValue.text)) {
      onError(
        patternErrorMessage ?? 'Los caracteres permitidos son: A-Z, a-z, 0-9.',
      );
      return oldValue;
    }

    onSuccess();
    return newValue;
  }
}
