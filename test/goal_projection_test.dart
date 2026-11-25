import 'package:bitacora/core/money/goal_projection.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 11, 25, 12);
  DateTime ago(int days) => now.subtract(Duration(days: days));

  group('proyección de metas (cálculos hechos a mano)', () {
    test('caso 1: 2 aportes en 30 días → 45 días → enero de 2027', () {
      // Faltan Bs 600. Ritmo: Bs 400 en 30 días = Bs 13,33 por día.
      // 600 / 13,33 = 45 días. 25 nov + 45 días = 9 ene 2027.
      final date = projectGoalDate(
        targetCents: 100000,
        savedCents: 40000,
        contributions: [
          (date: ago(30), cents: 20000),
          (date: ago(10), cents: 20000),
        ],
        now: now,
      );
      expect(date, DateTime(2027, 1, 9, 12));
      expect(
        goalPhrase(
          targetCents: 100000,
          savedCents: 40000,
          contributions: [
            (date: ago(30), cents: 20000),
            (date: ago(10), cents: 20000),
          ],
          now: now,
        ),
        'A este ritmo llegas en enero de 2027.',
      );
    });

    test('caso 2: un solo aporte reciente usa mínimo 7 días', () {
      // Faltan Bs 400. Bs 100 en 7 días → 400 / (100/7) = 28 días.
      // 25 nov + 28 días = 23 dic 2026 (mismo año: solo el mes).
      final c = [(date: ago(3), cents: 10000)];
      expect(
        projectGoalDate(
          targetCents: 50000,
          savedCents: 10000,
          contributions: c,
          now: now,
        ),
        DateTime(2026, 12, 23, 12),
      );
      expect(
        goalPhrase(
          targetCents: 50000,
          savedCents: 10000,
          contributions: c,
          now: now,
        ),
        'A este ritmo llegas en diciembre.',
      );
    });

    test('caso 3: ritmo de los últimos 90 días; más de 5 años avisa', () {
      // Aporte viejo (hace 200 días) queda fuera de la ventana de 90.
      // En la ventana: Bs 90 en 90 días = Bs 1 por día.
      // Faltan Bs 9.410 → 9.410 días (más de 5 años).
      final c = [(date: ago(200), cents: 50000), (date: ago(60), cents: 9000)];
      expect(
        goalPhrase(
          targetCents: 1000000,
          savedCents: 59000,
          contributions: c,
          now: now,
        ),
        'Con este ritmo tardarías más de 5 años. Prueba subir el aporte.',
      );
    });
  });

  group('casos sin frase', () {
    test('sin aportes no hay fecha ni frase', () {
      expect(
        projectGoalDate(
          targetCents: 1000,
          savedCents: 0,
          contributions: const [],
          now: now,
        ),
        isNull,
      );
      expect(
        goalPhrase(
          targetCents: 1000,
          savedCents: 0,
          contributions: const [],
          now: now,
        ),
        isNull,
      );
    });

    test('solo aportes fuera de la ventana: no hay ritmo', () {
      expect(
        projectGoalDate(
          targetCents: 100000,
          savedCents: 10000,
          contributions: [(date: ago(200), cents: 10000)],
          now: now,
        ),
        isNull,
      );
    });

    test('meta cumplida: la fecha es hoy y no hay frase', () {
      final c = [(date: ago(5), cents: 100000)];
      expect(
        projectGoalDate(
          targetCents: 100000,
          savedCents: 100000,
          contributions: c,
          now: now,
        ),
        now,
      );
      expect(
        goalPhrase(
          targetCents: 100000,
          savedCents: 100000,
          contributions: c,
          now: now,
        ),
        isNull,
      );
    });
  });

  test('redondeo: un centavo por día igual da un número entero de días', () {
    // Faltan 5 centavos con 1 centavo en 7 días → 35 días exactos.
    final date = projectGoalDate(
      targetCents: 10,
      savedCents: 5,
      contributions: [(date: ago(1), cents: 1)],
      now: now,
    );
    expect(date!.difference(now).inDays, 35);
    // Faltan 3 centavos con 2 en 7 días → 10,5 → se redondea hacia arriba: 11.
    final up = projectGoalDate(
      targetCents: 10,
      savedCents: 7,
      contributions: [(date: ago(1), cents: 2)],
      now: now,
    );
    expect(up!.difference(now).inDays, 11);
  });
}
