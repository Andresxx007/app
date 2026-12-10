import 'package:bitacora/app/locale.dart';
import 'package:bitacora/app/theme.dart';
import 'package:bitacora/core/db/database.dart';
import 'package:bitacora/core/providers.dart';
import 'package:bitacora/features/cuenta/mi_cuenta_screen.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('Mi cuenta muestra perfil y atajos, no queda vacía', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: buildTheme(Brightness.light),
          locale: appLocale,
          supportedLocales: appSupportedLocales,
          localizationsDelegates: appLocalizationsDelegates,
          home: const MiCuentaScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Mi cuenta'), findsOneWidget);
    expect(find.text('Cuentas y tarjetas'), findsOneWidget);
    expect(find.text('Mi plata'), findsOneWidget);
    expect(find.text('Personalizar'), findsOneWidget);
    expect(find.text('SEGURIDAD Y ACCESO'), findsOneWidget);
    expect(find.text('PARÁMETROS DE FINANZAS'), findsOneWidget);
    expect(find.text('MÓDULOS'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 50));
    await db.close();
  });
}
