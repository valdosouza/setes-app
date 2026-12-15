// PROD.E2.P4.T3 (ficha `projetos/setes-app/SUBJECT/PROD/ficha-prod-e2-p4-painel-de-vinculos.md`, ordem item 1): a
// `RegisterFormShell` — casca da ficha HÍBRIDA (abas próprias, molde do `services`/`merchandise`) — ganha o `linkedPanel`
// opcional ABAIXO do conteúdo, fora do TabBarView (a mesma regra do `RegisterFormPage.linkedPanel`, P1.T3); null = nada muda.
// E a peça `LinkedPanel` (cartões com até 280 px, cabe em 320 px — UX-RSP-03).
import 'dart:convert';
import 'dart:io';

// ignore: implementation_imports
import 'package:easy_localization/src/localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/translations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:setes_web/app/shared/linked/linked_card.dart';
import 'package:setes_web/app/shared/linked/linked_panel.dart';
import 'package:setes_web/app/shared/register/register_form_shell.dart';
import 'package:setes_web/app/shared/session/current_interface.dart';
import 'package:setes_widgets/setes_widgets.dart';

const _panelKey = Key('painel-vinculos');
const _childKey = Key('conteudo-da-ficha');

/// Ficha híbrida de mentira: barra de abas + TabBarView, como a do `merchandise`.
class _TabbedChild extends StatelessWidget {
  const _TabbedChild();

  @override
  Widget build(BuildContext context) => const DefaultTabController(
        length: 2,
        child: Column(
          key: _childKey,
          children: [
            SetesTabBar(tabs: [SetesTab(text: 'Principal'), SetesTab(text: 'Fiscal')]),
            Expanded(
              child: SetesTabBarView(children: [
                Center(child: Text('CONTEUDO-PRINCIPAL')),
                Center(child: Text('CONTEUDO-FISCAL')),
              ]),
            ),
          ],
        ),
      );
}

Widget _shell({Widget? panel, Widget child = const _TabbedChild()}) => MaterialApp(
      home: RegisterFormShell(
        title: 'Produtos',
        onBack: () {},
        onSave: () {},
        creating: false,
        linkedPanel: panel,
        child: child,
      ),
    );

const _panel = SizedBox(key: _panelKey, height: 40, child: Text('PAINEL'));

LinkedCard _card(String titleKey, int count) =>
    LinkedCard(icon: Icons.link, titleKey: titleKey, count: count, onOpen: () {});

void main() {
  setUpAll(() {
    final json = jsonDecode(File('assets/translations/pt.json').readAsStringSync()) as Map<String, dynamic>;
    Localization.load(const Locale('pt'), translations: Translations(json));
  });
  tearDown(CurrentInterface.reset);

  testWidgets('(a) com abas: o painel fica FORA do TabBarView e segue visível ao trocar de aba', (tester) async {
    await tester.pumpWidget(_shell(panel: _panel));
    await tester.pumpAndSettle();
    expect(find.byKey(_panelKey), findsOneWidget);
    expect(find.descendant(of: find.byType(SetesTabBarView), matching: find.byKey(_panelKey)), findsNothing);

    await tester.tap(find.text('Fiscal'));
    await tester.pumpAndSettle();
    expect(find.text('CONTEUDO-FISCAL'), findsOneWidget);
    expect(find.byKey(_panelKey), findsOneWidget);
  });

  testWidgets('(b) o painel fica ABAIXO do conteúdo, com uma divisória entre os dois', (tester) async {
    await tester.pumpWidget(_shell(panel: _panel));
    await tester.pumpAndSettle();
    final childTop = tester.getTopLeft(find.byKey(_childKey)).dy;
    final childBottom = tester.getBottomLeft(find.byKey(_childKey)).dy;
    final panelTop = tester.getTopLeft(find.byKey(_panelKey)).dy;
    expect(panelTop, greaterThan(childTop));
    expect(panelTop, greaterThanOrEqualTo(childBottom));
    expect(find.byType(SetesDivider), findsOneWidget);
    final dividerTop = tester.getTopLeft(find.byType(SetesDivider)).dy;
    expect(dividerTop, greaterThanOrEqualTo(childBottom));
    expect(dividerTop, lessThanOrEqualTo(panelTop));
  });

  testWidgets('(c) sem painel: o conteúdo é o corpo direto da casca, sem divisória acrescentada', (tester) async {
    await tester.pumpWidget(_shell());
    await tester.pumpAndSettle();
    expect(find.byKey(_panelKey), findsNothing);
    expect(find.byType(SetesDivider), findsNothing);
    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.body, isA<_TabbedChild>());
  });

  testWidgets('(d) LinkedPanel: dois cartões numa tela de 320 × 640 sem estouro; lista vazia não desenha nada', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_shell(
      panel: LinkedPanel(cards: [
        _card('forms.merchandise.tradeUnits.title', 2),
        _card('menu.interfaces.tax-rules', 3),
      ]),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Unidades e GTIN'), findsOneWidget);
    expect(find.text('Regras de Tributação'), findsOneWidget);
    for (final card in tester.widgetList<LinkedCard>(find.byType(LinkedCard))) {
      expect(tester.getSize(find.byWidget(card)).width, lessThanOrEqualTo(LinkedPanel.cardMaxWidth));
    }

    await tester.pumpWidget(_shell(panel: const LinkedPanel(cards: [])));
    await tester.pumpAndSettle();
    expect(find.byType(LinkedCard), findsNothing);
    expect(
      find.descendant(of: find.byType(LinkedPanel), matching: find.byType(Wrap)),
      findsNothing,
    );
  });
}
