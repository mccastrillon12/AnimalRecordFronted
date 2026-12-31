import 'package:animal_record/core/theme/app_colors.dart';
import 'package:animal_record/core/theme/app_typography.dart';
import 'package:animal_record/core/utils/mixed_email_phone_input_formatter.dart';
import 'package:animal_record/core/utils/validation_utils.dart';
import 'package:animal_record/core/widgets/inputs/custom_text_field.dart';
import 'package:flutter/material.dart';

import 'register_steps/registration_field.dart';

class EmailOrPhoneField extends StatefulWidget {
  const EmailOrPhoneField({
    super.key,
    required this.controller,
    this.showPrefix = false,
  });

  final TextEditingController controller;
  final bool showPrefix;

  @override
  State<EmailOrPhoneField> createState() => _EmailOrPhoneFieldState();
}

class _EmailOrPhoneFieldState extends State<EmailOrPhoneField> {
  bool _edited = false;

  @override
  Widget build(BuildContext context) {
    return registrationField(
      (editing) => CustomTextField(
        label: 'Correo electrónico o celular',
        hint: 'Correo / Celular',
        controller: widget.controller,
        labelStyle: AppTypography.body6,
        borderColor: AppColors.greyMedio,
        keyboardType: TextInputType.emailAddress,
        maxLength: 50,
        inputFormatters: [MixedEmailPhoneInputFormatter()],
        onChanged: (_) => _edited = true,
        errorText: !editing && _edited
            ? ValidationUtils.validateEmailOrPhone(widget.controller.text)
            : null,
        prefixIcon: widget.showPrefix
            ? Padding(
                padding: const EdgeInsets.only(left: 12, right: 4),
                child: Text(
                  '(+57)',
                  style: AppTypography.body4.copyWith(
                    color: AppColors.greyBordes,
                  ),
                ),
              )
            : null,
      ),
    );
  }
}
