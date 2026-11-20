import 'package:flutter/material.dart';

import '../../app/theme.dart';

enum CardStyle {
  cash,
  bnb,
  bcp,
  union,
  mercantil,
  bancosol,
  ganadero,
  bisa,
  fassil,
  economico,
  otroBanco,
  yape,
  yolo,
  altoke,
  tigo,
  qr,
  otraWallet,
}

/// Plantillas locales inspiradas en bancos/billeteras de Bolivia.
class BankTemplate {
  const BankTemplate({
    required this.code,
    required this.label,
    required this.type,
    required this.icon,
    required this.colorA,
    required this.colorB,
    required this.style,
    this.accent = Colors.white,
    this.darkText = false,
    this.customizable = false,
  });

  final String code;
  final String label;
  final String type; // cash | bank | wallet
  final IconData icon;
  final Color colorA;
  final Color colorB;
  final Color accent;
  final bool darkText;
  final CardStyle style;
  final bool customizable;

  BankTemplate copyWith({
    String? code,
    String? label,
    String? type,
    IconData? icon,
    Color? colorA,
    Color? colorB,
    Color? accent,
    bool? darkText,
    CardStyle? style,
    bool? customizable,
  }) {
    return BankTemplate(
      code: code ?? this.code,
      label: label ?? this.label,
      type: type ?? this.type,
      icon: icon ?? this.icon,
      colorA: colorA ?? this.colorA,
      colorB: colorB ?? this.colorB,
      accent: accent ?? this.accent,
      darkText: darkText ?? this.darkText,
      style: style ?? this.style,
      customizable: customizable ?? this.customizable,
    );
  }
}

/// Paleta para cuentas personalizadas.
const customCardPalette = <Color>[
  Color(0xFF1565C0),
  Color(0xFF0D47A1),
  Color(0xFF00838F),
  Color(0xFF00695C),
  Color(0xFF2E7D32),
  Color(0xFF558B2F),
  Color(0xFFEE1C25),
  Color(0xFFC62828),
  Color(0xFFE65100),
  Color(0xFFF9A825),
  Color(0xFF6A1B9A),
  Color(0xFF4527A0),
  Color(0xFFAD1457),
  Color(0xFF37474F),
  Color(0xFF455A64),
  Color(0xFF5D4037),
];

Color darkenColor(Color c, [double amount = 0.22]) {
  final h = HSLColor.fromColor(c);
  return h
      .withLightness((h.lightness - amount).clamp(0.0, 1.0))
      .toColor();
}

const bankTemplates = <BankTemplate>[
  BankTemplate(
    code: 'cash',
    label: 'Efectivo',
    type: 'cash',
    icon: Icons.payments_rounded,
    colorA: Color(0xFF1F9D57),
    colorB: Color(0xFF0B6B3A),
    style: CardStyle.cash,
  ),
  BankTemplate(
    code: 'bnb',
    label: 'BNB',
    type: 'bank',
    icon: Icons.credit_card_rounded,
    colorA: Color(0xFF1B1F4A),
    colorB: Color(0xFF7B1FA2),
    accent: Color(0xFF00E5C8),
    style: CardStyle.bnb,
  ),
  BankTemplate(
    code: 'bcp',
    label: 'BCP',
    type: 'bank',
    icon: Icons.credit_card_rounded,
    colorA: Color(0xFF003A70),
    colorB: Color(0xFF0A6CBC),
    accent: Color(0xFFF38B00),
    style: CardStyle.bcp,
  ),
  BankTemplate(
    code: 'union',
    label: 'Banco Unión',
    type: 'bank',
    icon: Icons.credit_card_rounded,
    colorA: Color(0xFF1E88E5),
    colorB: Color(0xFF0D47A1),
    accent: Color(0xFFFF9800),
    style: CardStyle.union,
  ),
  BankTemplate(
    code: 'mercantil',
    label: 'Mercantil Santa Cruz',
    type: 'bank',
    icon: Icons.credit_card_rounded,
    colorA: Color(0xFF0B6B3A),
    colorB: Color(0xFF145A32),
    accent: Color(0xFF66BB6A),
    style: CardStyle.mercantil,
  ),
  BankTemplate(
    code: 'bancosol',
    label: 'BancoSol',
    type: 'bank',
    icon: Icons.credit_card_rounded,
    colorA: Color(0xFF6A1B9A),
    colorB: Color(0xFF4A148C),
    accent: Color(0xFFFFB300),
    style: CardStyle.bancosol,
  ),
  BankTemplate(
    code: 'ganadero',
    label: 'Banco Ganadero',
    type: 'bank',
    icon: Icons.credit_card_rounded,
    colorA: Color(0xFF1B5E20),
    colorB: Color(0xFF43A047),
    accent: Color(0xFFC6FF00),
    style: CardStyle.ganadero,
  ),
  BankTemplate(
    code: 'bisa',
    label: 'Banco Bisa',
    type: 'bank',
    icon: Icons.credit_card_rounded,
    colorA: Color(0xFFFFFFFF),
    colorB: Color(0xFFE8EEF8),
    accent: Color(0xFF001C71),
    darkText: true,
    style: CardStyle.bisa,
  ),
  BankTemplate(
    code: 'fassil',
    label: 'Banco Fassil',
    type: 'bank',
    icon: Icons.credit_card_rounded,
    colorA: Color(0xFF00ACC1),
    colorB: Color(0xFF01579B),
    style: CardStyle.fassil,
  ),
  BankTemplate(
    code: 'economico',
    label: 'Banco Económico',
    type: 'bank',
    icon: Icons.credit_card_rounded,
    colorA: Color(0xFFEE1C25),
    colorB: Color(0xFFC62828),
    accent: Color(0xFFFFCDD2),
    style: CardStyle.economico,
  ),
  BankTemplate(
    code: 'otro_banco',
    label: 'Mi banco',
    type: 'bank',
    icon: Icons.add_business_rounded,
    colorA: Color(0xFF1565C0),
    colorB: Color(0xFF0D47A1),
    style: CardStyle.otroBanco,
    customizable: true,
  ),
  BankTemplate(
    code: 'yape',
    label: 'Yape',
    type: 'wallet',
    icon: Icons.chat_bubble_rounded,
    colorA: Color(0xFF742284),
    colorB: Color(0xFF5A1A6A),
    accent: Color(0xFF00D1B2),
    style: CardStyle.yape,
  ),
  BankTemplate(
    code: 'yolo',
    label: 'Yolo Pago',
    type: 'wallet',
    icon: Icons.bolt_rounded,
    colorA: Color(0xFF7B2CBF),
    colorB: Color(0xFF5A189A),
    accent: Color(0xFFF97316),
    style: CardStyle.yolo,
  ),
  BankTemplate(
    code: 'altoke',
    label: 'Altoke',
    type: 'wallet',
    icon: Icons.sentiment_satisfied_alt_rounded,
    colorA: Color(0xFFFF6A00),
    colorB: Color(0xFFE65100),
    accent: Color(0xFF00E5FF),
    style: CardStyle.altoke,
  ),
  BankTemplate(
    code: 'tigo',
    label: 'Tigo Money',
    type: 'wallet',
    icon: Icons.phone_android_rounded,
    colorA: Color(0xFF0057A8),
    colorB: Color(0xFF003B73),
    accent: Color(0xFF4FC3F7),
    style: CardStyle.tigo,
  ),
  BankTemplate(
    code: 'qr',
    label: 'Billetera QR',
    type: 'wallet',
    icon: Icons.qr_code_scanner_rounded,
    colorA: Color(0xFF0277BD),
    colorB: Color(0xFF01579B),
    style: CardStyle.qr,
  ),
  BankTemplate(
    code: 'otra_wallet',
    label: 'Mi billetera',
    type: 'wallet',
    icon: Icons.palette_rounded,
    colorA: Color(0xFF00838F),
    colorB: Color(0xFF006064),
    style: CardStyle.otraWallet,
    customizable: true,
  ),
];

BankTemplate? templateByCode(String? code) {
  if (code == null) return null;
  for (final t in bankTemplates) {
    if (t.code == code) return t;
  }
  return null;
}

BankTemplate templateForAccount({
  required String type,
  String? bankCode,
  String? accountName,
  int? cardColor,
}) {
  final known = templateByCode(bankCode);
  if (known != null) {
    if (known.customizable && cardColor != null) {
      final c = Color(cardColor);
      return known.copyWith(
        label: (accountName != null && accountName.trim().isNotEmpty)
            ? accountName.trim()
            : known.label,
        colorA: c,
        colorB: darkenColor(c),
      );
    }
    if (known.customizable &&
        accountName != null &&
        accountName.trim().isNotEmpty) {
      return known.copyWith(label: accountName.trim());
    }
    return known;
  }

  final colors = colorsForAccount(type: type, bankCode: bankCode);
  final base = cardColor != null ? Color(cardColor) : colors.first;
  return BankTemplate(
    code: bankCode ?? type,
    label: (accountName != null && accountName.trim().isNotEmpty)
        ? accountName.trim()
        : (type == 'cash'
            ? 'Efectivo'
            : (type == 'wallet' ? 'Billetera' : 'Banco')),
    type: type,
    icon: iconForAccount(type: type, bankCode: bankCode),
    colorA: base,
    colorB: cardColor != null ? darkenColor(base) : colors.last,
    style: type == 'cash'
        ? CardStyle.cash
        : (type == 'wallet' ? CardStyle.otraWallet : CardStyle.otroBanco),
    customizable: true,
  );
}

IconData iconForAccount({required String type, String? bankCode}) {
  return templateByCode(bankCode)?.icon ??
      switch (type) {
        'cash' => Icons.payments_rounded,
        'wallet' => Icons.account_balance_wallet_rounded,
        _ => Icons.credit_card_rounded,
      };
}

List<Color> colorsForAccount({
  required String type,
  String? bankCode,
  int? cardColor,
}) {
  if (cardColor != null) {
    final c = Color(cardColor);
    return [c, darkenColor(c)];
  }
  final t = templateByCode(bankCode);
  if (t != null) return [t.colorA, t.colorB];
  return switch (type) {
    'cash' => const [Color(0xFF1F9D57), Color(0xFF0B6B3A)],
    'wallet' => const [Color(0xFF00838F), Color(0xFF006064)],
    _ => const [AppColors.royal, AppColors.navy],
  };
}
