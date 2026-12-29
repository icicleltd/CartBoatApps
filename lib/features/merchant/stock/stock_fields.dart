import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// 1500.0 -> "1500", 12.5 -> "12.5": a number as it is typed into a field.
String fmtNum(num v) => v % 1 == 0 ? v.toInt().toString() : v.toString();

/// A numeric text field (whole numbers, or decimals with `decimal`).
///
/// A bare "0" (a default) empties itself when the field is tapped, so typing "12"
/// doesn't end up as "012"; left empty, the 0 comes back.
class NumberField extends StatefulWidget {
  const NumberField({
    super.key,
    required this.controller,
    required this.label,
    this.onChanged,
    this.decimal = false,
    this.enabled = true,
    this.errorText,
    this.prefixText,
    this.hintText,
  });

  final TextEditingController controller;
  final String label;
  final VoidCallback? onChanged;
  final bool decimal;
  final bool enabled;
  final String? errorText;
  final String? prefixText;
  final String? hintText;

  @override
  State<NumberField> createState() => _NumberFieldState();
}

class _NumberFieldState extends State<NumberField> {
  final _focus = FocusNode();
  bool _clearedZero = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
  }

  void _onFocus() {
    final c = widget.controller;
    if (_focus.hasFocus) {
      if (c.text.trim() == '0') {
        _clearedZero = true;
        c.clear();
        widget.onChanged?.call();
      }
    } else if (_clearedZero) {
      _clearedZero = false;
      if (c.text.trim().isEmpty) {
        c.text = '0';
        widget.onChanged?.call();
      }
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: widget.controller,
      focusNode: _focus,
      enabled: widget.enabled,
      onChanged: (_) => widget.onChanged?.call(),
      keyboardType: TextInputType.numberWithOptions(decimal: widget.decimal),
      inputFormatters: [FilteringTextInputFormatter.allow(widget.decimal ? RegExp(r'^\d*\.?\d{0,2}') : RegExp(r'\d*'))],
      decoration: InputDecoration(
        labelText: widget.label,
        errorText: widget.errorText,
        errorMaxLines: 2,
        prefixText: widget.prefixText,
        hintText: widget.hintText,
      ),
    );
  }
}
