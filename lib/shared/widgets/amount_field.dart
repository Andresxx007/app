import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'visible_text_field.dart';

class AmountField extends StatelessWidget {
  const AmountField({
    super.key,
    required this.controller,
    required this.label,
    this.currencyHint = 'Bs',
    this.onChanged,
  });

  final TextEditingController controller;
  final String label;
  final String currencyHint;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    return VisibleTextField(
      controller: controller,
      onChanged: onChanged,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
      ],
      decoration: InputDecoration(
        labelText: label,
        prefixText: '$currencyHint ',
        hintText: '0,00',
      ),
    );
  }
}
