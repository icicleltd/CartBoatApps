import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// 1500.0 -> "1500", 12.5 -> "12.5": a number as it is typed into a field.
String fmtNum(num v) => v % 1 == 0 ? v.toInt().toString() : v.toString();

/// A numeric text field (whole numbers, or decimals with `decimal`).
class NumberField extends StatelessWidget {
  const NumberField({
    super.key,
    required this.controller,
    required this.label,
    this.onChanged,
    this.decimal = false,
    this.enabled = true,
    this.errorText,
    this.prefixText,
  });

  final TextEditingController controller;
  final String label;
  final VoidCallback? onChanged;
  final bool decimal;
  final bool enabled;
  final String? errorText;
  final String? prefixText;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      enabled: enabled,
      onChanged: (_) => onChanged?.call(),
      keyboardType: TextInputType.numberWithOptions(decimal: decimal),
      inputFormatters: [FilteringTextInputFormatter.allow(decimal ? RegExp(r'^\d*\.?\d{0,2}') : RegExp(r'\d*'))],
      decoration: InputDecoration(labelText: label, errorText: errorText, errorMaxLines: 2, prefixText: prefixText),
    );
  }
}
