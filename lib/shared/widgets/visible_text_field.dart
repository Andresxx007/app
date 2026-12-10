import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/theme.dart';

/// [TextField] con color, cursor y padding explícitos.
/// Evita el texto “invisible” cuando el fill del tema + escala de comodidad
/// recortan o confunden el contraste del input.
class VisibleTextField extends StatelessWidget {
  const VisibleTextField({
    super.key,
    this.controller,
    this.focusNode,
    this.decoration = const InputDecoration(),
    this.keyboardType,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.none,
    this.autofocus = false,
    this.onSubmitted,
    this.onChanged,
    this.inputFormatters,
    this.maxLines = 1,
    this.minLines,
    this.enabled = true,
    this.readOnly = false,
    this.obscureText = false,
    this.textAlign = TextAlign.start,
  });

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final InputDecoration decoration;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;
  final bool autofocus;
  final ValueChanged<String>? onSubmitted;
  final ValueChanged<String>? onChanged;
  final List<TextInputFormatter>? inputFormatters;
  final int? maxLines;
  final int? minLines;
  final bool enabled;
  final bool readOnly;
  final bool obscureText;
  final TextAlign textAlign;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final base = decoration;
    return TextField(
      controller: controller,
      focusNode: focusNode,
      autofocus: autofocus,
      enabled: enabled,
      readOnly: readOnly,
      obscureText: obscureText,
      textAlign: textAlign,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      textCapitalization: textCapitalization,
      inputFormatters: inputFormatters,
      maxLines: maxLines,
      minLines: minLines,
      onSubmitted: onSubmitted,
      onChanged: onChanged,
      cursorColor: tokens.accent,
      style: TextStyle(
        fontFamily: 'Manrope',
        fontSize: 17,
        fontWeight: FontWeight.w600,
        color: tokens.text,
        height: 1.3,
      ),
      decoration: base.copyWith(
        isDense: false,
        filled: true,
        fillColor: base.fillColor ?? tokens.pageBackground,
        contentPadding: base.contentPadding ??
            const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        labelStyle: base.labelStyle ??
            TextStyle(
              fontFamily: 'Manrope',
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: tokens.mutedText,
            ),
        floatingLabelStyle: base.floatingLabelStyle ??
            TextStyle(
              fontFamily: 'Manrope',
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: tokens.accent,
            ),
        hintStyle: base.hintStyle ??
            TextStyle(
              fontFamily: 'Manrope',
              fontSize: 16,
              fontWeight: FontWeight.w500,
              color: tokens.mutedText,
            ),
      ),
    );
  }
}
