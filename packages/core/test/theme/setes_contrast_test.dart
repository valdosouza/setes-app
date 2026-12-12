import 'package:core/core.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

/// UX.E2.P1: a régua de contraste com os limites da regra (UX-CTR-01 e
/// UX-CTR-02).
void main() {
  test('R-formula: preto e branco dão 21:1; #767676 no branco, 4,54:1', () {
    expect(
      SetesContrast.ratio(const Color(0xFF000000), const Color(0xFFFFFFFF)),
      closeTo(21.0, 0.005),
    );
    expect(
      SetesContrast.ratio(const Color(0xFF767676), const Color(0xFFFFFFFF)),
      closeTo(4.54, 0.005),
    );
  });

  test('R-simetria: a razão é a mesma nos dois sentidos', () {
    const a = Color(0xFF2E6DA4);
    const b = Color(0xFFE6E8EE);
    expect(SetesContrast.ratio(a, b), SetesContrast.ratio(b, a));
    expect(SetesContrast.ratio(a, a), 1.0);
  });

  test('R-limites: texto grande só com 24 px, ou 18,66 px em negrito', () {
    expect(SetesContrast.text, 4.5);
    expect(SetesContrast.largeText, 3.0);
    expect(SetesContrast.nonText, 3.0);

    expect(SetesContrast.minimumFor(const TextStyle(fontSize: 24)), 3.0);
    expect(
      SetesContrast.minimumFor(
          const TextStyle(fontSize: 18.66, fontWeight: FontWeight.w700)),
      3.0,
    );
    expect(
      SetesContrast.minimumFor(
          const TextStyle(fontSize: 18.66, fontWeight: FontWeight.w600)),
      4.5,
    );
    // 14 px em negrito NÃO é texto grande pela regra (a diretriz pronta do
    // flutter_test o trataria como grande)
    expect(
      SetesContrast.minimumFor(
          const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
      4.5,
    );
    expect(SetesContrast.minimumFor(const TextStyle()), 4.5);
    expect(SetesContrast.minimumFor(null), 4.5);
  });
}
