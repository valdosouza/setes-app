// setes-app:BASE.E7.P2 (SETES-APP#2 e #3): o código do registro na linha de
// lista é texto numa linha só, alinhado à direita, numa coluna com a largura
// do maior código em tela.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:setes_widgets/setes_widgets.dart';

Widget _wrap(Widget child, {double textScale = 1}) => MaterialApp(
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: Scaffold(body: Center(child: child)),
        ),
      ),
    );

Future<Size> _sizeOf(WidgetTester tester, String code,
    {String? widest, double textScale = 1}) async {
  await tester.pumpWidget(
      _wrap(SetesRowCode(code, widest: widest), textScale: textScale));
  return tester.getSize(find.byType(SetesRowCode));
}

void main() {
  const codes = ['7', '1058', '1000779', '123456789'];

  testWidgets(
      '(a) códigos de 1, 4, 7 e 9 dígitos com o mesmo widest têm a mesma largura e uma linha só',
      (tester) async {
    final widest = SetesRowCode.widestOf(codes);
    final sizes = <Size>[];
    for (final code in codes) {
      sizes.add(await _sizeOf(tester, code, widest: widest));
      final text = tester.widget<Text>(find.text(code));
      expect(text.maxLines, 1);
      expect(text.softWrap, isFalse);
    }
    expect(sizes.map((s) => s.width).toSet(), hasLength(1));
    expect(sizes.map((s) => s.height).toSet(), hasLength(1),
        reason: 'uma linha só: a altura não muda com o tamanho do código');
  });

  testWidgets('(b) o texto ocupa a coluna e alinha no fim dela',
      (tester) async {
    final column =
        await _sizeOf(tester, '7', widest: SetesRowCode.widestOf(codes));
    expect(tester.widget<Text>(find.text('7')).textAlign, TextAlign.end);
    expect(tester.getSize(find.text('7')).width, column.width);
    expect(tester.getTopRight(find.text('7')).dx,
        tester.getTopRight(find.byType(SetesRowCode)).dx);
  });

  testWidgets(
      '(c) sem widest, um código de 1 dígito reserva a largura de 4 algarismos, e um de 5 reserva mais',
      (tester) async {
    final one = await _sizeOf(tester, '7');
    final four = await _sizeOf(tester, '0000');
    final five = await _sizeOf(tester, '00000');
    expect(one.width, four.width);
    expect(five.width, greaterThan(four.width));
  });

  testWidgets(
      '(d) 13 algarismos não passam da largura de 12 e o texto corta no fim, com reticências',
      (tester) async {
    final twelve = await _sizeOf(tester, '0' * 12);
    final thirteen = await _sizeOf(tester, '0' * 13);
    expect(thirteen.width, twelve.width);
    expect(tester.widget<Text>(find.text('0' * 13)).overflow,
        TextOverflow.ellipsis);
  });

  testWidgets('(e) com o texto em dobro a coluna dobra (o espaço entre letras do tema não escala)',
      (tester) async {
    final normal = await _sizeOf(tester, '1000779');
    final doubled = await _sizeOf(tester, '1000779', textScale: 2);
    expect(doubled.width, closeTo(normal.width * 2, 4));
  });

  testWidgets(
      '(f) um código mais comprido que o widest entregue reserva a própria largura',
      (tester) async {
    final short = await _sizeOf(tester, '1000779', widest: '7');
    final own = await _sizeOf(tester, '1000779');
    expect(short.width, own.width);
  });

  test('(g) widestOf devolve o código de mais caracteres', () {
    expect(SetesRowCode.widestOf(codes), '123456789');
    expect(SetesRowCode.widestOf(const []), '');
  });

  testWidgets('(h) a cor e o tamanho da fonte vêm do tema', (tester) async {
    await tester.pumpWidget(_wrap(const SetesRowCode('7')));
    final theme = Theme.of(tester.element(find.byType(SetesRowCode)));
    final style = tester.widget<Text>(find.text('7')).style!;
    expect(style.color, theme.colorScheme.onSurfaceVariant);
    expect(style.fontSize, theme.textTheme.bodyMedium!.fontSize);
  });
}
