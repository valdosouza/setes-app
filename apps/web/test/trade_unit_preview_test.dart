// PROD.E2.P3.T2 (ficha `projetos/setes-app/SUBJECT/PROD/ficha-prod-e2-p3-unidades-gtin.md`, ordem item 2): a PRÉVIA FISCAL da
// sub-rota "Unidades e GTIN" (prompt_modulo_products.md §12.1: qTrib = qCom × fator(vendido) ÷ fator(tributável); tributável vazia =
// o próprio vendido — D-PR16) e os avisos SEM bloquear da decisão do Valdo de 2026-11-20 — (a) 885/886 quando um GTIN existe e o
// outro não; (b) I12/893 quando a tributável não é a menor unidade com GTIN (RF-NFE-10/11).

import 'package:flutter_test/flutter_test.dart';
import 'package:setes_web/app/modules/merchandise/domain/trade_unit_preview.dart';

const _un = TradeUnitPreviewLevel(level: 1, abbreviation: 'UN', factor: 1, gtin: '7891234567895');
const _cx = TradeUnitPreviewLevel(level: 2, abbreviation: 'CX', factor: 12, gtin: '17891234567892');

void main() {
  test('tributável vazia, vendendo a CX: tudo da CX, qTrib 1 e aviso (b) — a UN tem GTIN e fator menor', () {
    final cx = tradeUnitPreview(const [_un, _cx], null)[1];
    expect([cx.uCom, cx.cEan, cx.uTrib, cx.cEanTrib], ['CX', '17891234567892', 'CX', '17891234567892']);
    expect(cx.qTribPerUnit, 1);
    expect(cx.gtinPairMismatch, isFalse);
    expect(cx.taxableNotSmallestGtin, isTrue);
  });

  test('tributável = nível 1, vendendo a CX: uTrib UN, cEANTrib da UN, qTrib 12 (2 CX → 24), sem aviso', () {
    final cx = tradeUnitPreview(const [_un, _cx], 1)[1];
    expect([cx.uCom, cx.cEan, cx.uTrib, cx.cEanTrib], ['CX', '17891234567892', 'UN', '7891234567895']);
    expect(cx.qTribPerUnit, 12);
    expect(2 * cx.qTribPerUnit!, 24);
    expect(cx.hasWarning, isFalse);
  });

  test('CX sem GTIN, tributável = nível 1, vendendo a CX: "SEM GTIN" só na tela e aviso (a)', () {
    const cxNoGtin = TradeUnitPreviewLevel(level: 2, abbreviation: 'CX', factor: 12);
    final cx = tradeUnitPreview(const [_un, cxNoGtin], 1)[1];
    expect(cx.cEan, noGtinLiteral);
    expect(cx.cEanTrib, '7891234567895');
    expect(cx.gtinPairMismatch, isTrue);
    expect(cx.taxableNotSmallestGtin, isFalse);
  });

  test('GLP: kg × botijão de 13, sem GTIN, tributável kg, vendendo o botijão → qTrib 13, sem aviso', () {
    const kg = TradeUnitPreviewLevel(level: 1, abbreviation: 'KG', factor: 1);
    const p13 = TradeUnitPreviewLevel(level: 2, abbreviation: 'BJ', factor: 13);
    final bj = tradeUnitPreview(const [kg, p13], 1)[1];
    expect([bj.uCom, bj.uTrib, bj.cEan, bj.cEanTrib], ['BJ', 'KG', noGtinLiteral, noGtinLiteral]);
    expect(bj.qTribPerUnit, 13);
    expect(bj.hasWarning, isFalse);
  });

  test('UN com GTIN, CX sem GTIN, tributável 2: a linha que vende a UN mostra (a) e (b); tributável 1 tira o (b)', () {
    const cxNoGtin = TradeUnitPreviewLevel(level: 2, abbreviation: 'CX', factor: 12);
    final un = tradeUnitPreview(const [_un, cxNoGtin], 2)[0];
    expect(un.gtinPairMismatch, isTrue);
    expect(un.taxableNotSmallestGtin, isTrue);
    expect(un.qTribPerUnit, closeTo(1 / 12, 1e-12));
    final un1 = tradeUnitPreview(const [_un, cxNoGtin], 1)[0];
    expect(un1.taxableNotSmallestGtin, isFalse);
  });

  test('linha nova (sem número) e fator vazio: qTrib null; tributável apontando nível ausente = o próprio vendido', () {
    const fresh = TradeUnitPreviewLevel(abbreviation: 'PC', factor: null);
    final lines = tradeUnitPreview(const [_un, fresh], 9);
    expect(lines[1].taxableIndex, 1);
    expect(lines[1].qTribPerUnit, isNull);
  });
}
