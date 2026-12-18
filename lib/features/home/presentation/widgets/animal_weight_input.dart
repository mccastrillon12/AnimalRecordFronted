import 'package:animal_record/core/widgets/inputs/custom_text_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

CustomTextField animalWeightInput({
  required TextEditingController controller,
  required String unit,
  bool enabled = true,
  ValueChanged<String>? onChanged,
  ValueChanged<String?>? onErrorChanged,
  String? Function(String?)? validator,
}) => CustomTextField(
  label: '',
  hint: '- $unit',
  suffixText: unit,
  suffixTextWhenNotEmpty: true,
  controller: controller,
  enabled: enabled,
  keyboardType: const TextInputType.numberWithOptions(decimal: true),
  maxLength: 7,
  inputFormatters: [
    TextInputFormatter.withFunction(
      (oldValue, newValue) =>
          newValue.copyWith(text: newValue.text.replaceAll('.', ',')),
    ),
  ],
  strictValidation: true,
  allowPattern: RegExp(r'^[0-9,]+$'),
  patternErrorMessage: 'Solo se permiten números y comas.',
  hideErrorText: onErrorChanged != null,
  onErrorChanged: onErrorChanged,
  onChanged: onChanged,
  validator: validator,
);

void syncAnimalWeight(
  String text,
  TextEditingController target, {
  required bool fromKg,
}) {
  if (text.trim().isEmpty) {
    target.clear();
    return;
  }
  final value = double.tryParse(text.trim().replaceAll(',', '.'));
  if (value == null) return;
  final converted = fromKg ? value * 2.20462 : value / 2.20462;
  target.text = converted.toStringAsFixed(2).replaceAll('.', ',');
}
