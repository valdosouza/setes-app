// UX.E2.P1 (lacuna 1): o ENTRAR das telas de acesso. O rótulo é branco, de
// 14 px em negrito — pela regra não é texto grande (UX-CTR-01), então pede
// 4,5:1 —, parado, com o mouse em cima e com o foco do teclado, cada estado
// sozinho (Q-UX-E2P1-4); o toque fica de fora (Q-UX-E2P1-5). A camada do
// estado é a que o Flutter pinta: o overlayColor do InkWell do botão.
import 'package:core/core.dart';
// ignore: implementation_imports
import 'package:core/src/auth/presentation/content/auth_field.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('W-entrar: rótulo branco parado, com o mouse e com foco',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: SetesTheme.build(compact: true),
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 320,
            child: AuthPrimaryButton(label: 'Entrar', onPressed: () {}),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    final button = find.byType(ElevatedButton);
    final label = find.descendant(of: button, matching: find.byType(RichText));
    final ink = tester
        .widget<InkWell>(find.descendant(of: button, matching: find.byType(InkWell)));
    final failures = <String>[];

    Color background() => tester
        .widget<Material>(
            find.descendant(of: button, matching: find.byType(Material)).first)
        .color!;
    TextStyle labelStyle() => tester.widget<RichText>(label).text.style!;

    void check(String state, Color bg) {
      final style = labelStyle();
      final double min = SetesContrast.minimumFor(style);
      final double r = SetesContrast.ratio(style.color!, bg);
      if (r < min) {
        failures.add('ENTRAR $state: ${SetesTheme.colorToHex(style.color!)} '
            'sobre ${SetesTheme.colorToHex(bg)} = ${r.toStringAsFixed(2)}:1 '
            '(mínimo ${min.toStringAsFixed(1)}:1)');
      }
    }

    // 14 px em negrito: o mínimo é o do texto comum.
    expect(SetesContrast.minimumFor(labelStyle()), SetesContrast.text);

    check('parado', background());

    // Mouse em cima (sozinho).
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(button));
    await tester.pumpAndSettle();
    check(
        'com o mouse',
        Color.alphaBlend(
            ink.overlayColor!.resolve(<WidgetState>{WidgetState.hovered})!,
            background()));
    await mouse.removePointer();
    await tester.pumpAndSettle();

    // Foco do teclado (sozinho).
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTraditional;
    Focus.of(tester.element(label)).requestFocus();
    await tester.pumpAndSettle();
    check(
        'com foco',
        Color.alphaBlend(
            ink.overlayColor!.resolve(<WidgetState>{WidgetState.focused})!,
            background()));
    FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic;

    expect(failures, isEmpty, reason: failures.join('\n'));
  });
}
