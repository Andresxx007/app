import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

/// Idioma de la app: español de Bolivia.
///
/// Sin estos delegados, `MaterialApp` solo trae textos en inglés y cualquier
/// `showDatePicker(locale: es_BO)` falla con «No MaterialLocalizations found».
const appLocale = Locale('es', 'BO');

const appSupportedLocales = <Locale>[
  Locale('es', 'BO'),
  Locale('es'),
];

const appLocalizationsDelegates = <LocalizationsDelegate<dynamic>>[
  ...GlobalMaterialLocalizations.delegates,
];
