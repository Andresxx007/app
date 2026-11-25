import 'package:bitacora/core/db/database.dart';
import 'package:bitacora/core/money/bcb_rate.dart';
import 'package:bitacora/core/money/fx_service.dart';
import 'package:flutter_test/flutter_test.dart';

const _bcbSnippet = '''
      <!-- 1) Tipo de cambio oficial automático -->
      <article class="bcb-kpi2-card is-tc-oficial">
        <div class="bcb-kpi2-hd">
          <p class="bcb-kpi2-name">Tipo de cambio oficial</p>
          <div class="bcb-kpi2-sub">Bolivianos por dólar estadounidense</div>
          <div class="bcb-kpi2-asof">
                          <time datetime="2026-11-24">MARTES 24 DE NOVIEMBRE, 2026</time>
                      </div>
        </div>
        <div class="bcb-kpi2-body">
          <div class="bcb-tco-value">
                          <div class="bcb-tco-amount">
                <!--<span class="bcb-tco-bs">Bs</span>-->
                <span class="bcb-tco-num">11,78</span>
              </div>
          </div>
        </div>
      </article>
''';

ExchangeRate _row(int id, String kind, int e4, DateTime date,
    {String? label}) {
  return ExchangeRate(
    id: id,
    kind: kind,
    bobPerUsdE4: e4,
    date: date,
    sourceLabel: label ?? (kind == 'parallel' ? 'paralelo' : 'oficial'),
  );
}

void main() {
  group('BCB', () {
    test('lee valor y fecha de la tarjeta oficial', () {
      final r = parseBcbHtml('<html>$_bcbSnippet</html>');
      expect(r, isNotNull);
      expect(r!.rateE4, 117800);
      expect(r.publishedOn, DateTime(2026, 11, 24));
    });

    test('ignora el CSS que repite el nombre lejos de la tarjeta', () {
      final css = '<style>/* Tipo de cambio oficial */ '
          '.bcb-tco-num{color:#fff;font-size:54px;}'
          '${' ' * 9000}</style>';
      final r = parseBcbHtml('<html>$css$_bcbSnippet</html>');
      expect(r, isNotNull);
      expect(r!.rateE4, 117800);
      expect(r.publishedOn, DateTime(2026, 11, 24));
    });

    test('si la página cambia, no inventa un valor', () {
      expect(parseBcbHtml('<html><p>nada por aquí</p></html>'), isNull);
      expect(
        parseBcbHtml('Tipo de cambio oficial <span>sin número</span>'),
        isNull,
      );
    });

    test('rechaza cifras fuera de rango', () {
      const bad = 'Tipo de cambio oficial <span class="bcb-tco-num">0,50</span>';
      expect(parseBcbHtml(bad), isNull);
    });
  });

  group('FxRates', () {
    final now = DateTime(2026, 11, 24, 12);

    test('sin filas no hay tipo de cambio ni valores de ejemplo', () {
      final r = FxService.fromRows(const []);
      expect(r.hasAny, isFalse);
      expect(r.activeE4('parallel'), 0);
      expect(r.activeKind('official'), isNull);
      expect(r.staleDays('official', now), isNull);
    });

    test('usa el más reciente de cada tipo', () {
      final r = FxService.fromRows([
        _row(4, 'official', 117800, DateTime(2026, 11, 24)),
        _row(3, 'parallel', 118000, DateTime(2026, 11, 22)),
        _row(2, 'official', 117500, DateTime(2026, 11, 20)),
      ]);
      expect(r.officialE4, 117800);
      expect(r.parallelE4, 118000);
      expect(r.activeE4('official'), 117800);
      expect(r.activeE4('parallel'), 118000);
    });

    test('si falta el preferido usa el otro', () {
      final r = FxService.fromRows([
        _row(1, 'official', 117800, DateTime(2026, 11, 24)),
      ]);
      expect(r.activeKind('parallel'), 'official');
      expect(r.activeE4('parallel'), 117800);
    });

    test('desactualizado solo después de 3 días', () {
      FxRates at(DateTime d) =>
          FxService.fromRows([_row(1, 'official', 117800, d)]);
      expect(at(DateTime(2026, 11, 21)).staleDays('official', now), isNull);
      expect(at(DateTime(2026, 11, 20)).staleDays('official', now), 4);
      expect(at(DateTime(2026, 11, 24)).staleDays('official', now), isNull);
    });

    test('segundo valor solo si difiere más de 2 %', () {
      final close = FxService.fromRows([
        _row(1, 'official', 117800, DateTime(2026, 11, 24)),
        _row(2, 'parallel', 119000, DateTime(2026, 11, 24)),
      ]);
      expect(close.meaningfulSecond('official'), isNull);

      final far = FxService.fromRows([
        _row(1, 'official', 69600, DateTime(2026, 11, 24)),
        _row(2, 'parallel', 117800, DateTime(2026, 11, 24)),
      ]);
      expect(far.meaningfulSecond('official')?.kind, 'parallel');
      expect(far.meaningfulSecond('official')?.rateE4, 117800);

      final single = FxService.fromRows([
        _row(1, 'official', 117800, DateTime(2026, 11, 24)),
      ]);
      expect(single.meaningfulSecond('official'), isNull);
    });

    test('guarda la etiqueta de origen', () {
      final r = FxService.fromRows([
        _row(1, 'official', 117800, DateTime(2026, 11, 24), label: 'otro'),
      ]);
      expect(r.activeSource('official'), 'otro');
      expect(fxSourceDisplay('otro'), 'Otro');
    });
  });
}
