// Telas vinculadas (D-PR25 — prompt_modulo_products.md §10.1 e §10.5 item 6; PROD.E2.P1.T3): a `RegisterFormPage` ganha o espaço do
// painel de cartões ABAIXO das abas — fora do TabBarView, visível com qualquer aba aberta — e sem o painel nada muda.
import 'dart:convert';
import 'dart:io';

// ignore: implementation_imports
import 'package:easy_localization/src/localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/translations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:setes_web/app/shared/register/register_form_page.dart';
import 'package:setes_web/app/shared/session/current_interface.dart';

const _panelKey = Key('painel-vinculos');

Widget _page({Widget? panel, List<RegisterTab> tabs = const []}) => MaterialApp(
      home: RegisterFormPage(
        title: 'Mercadoria',
        fields: const [RegisterField(name: 'description', label: 'Descrição')],
        onSave: (_) {},
        onCancel: () {},
        creating: false,
        extraChildren: const [Text('EXTRA-PRINCIPAL')],
        extraTabs: tabs,
        linkedPanel: panel,
      ),
    );

const _tabs = [RegisterTab(label: 'Fiscal', child: Text('CONTEUDO-FISCAL'))];
const _panel = SizedBox(key: _panelKey, height: 40, child: Text('PAINEL'));

void main() {
  setUpAll(() {
    final json = jsonDecode(File('assets/translations/pt.json').readAsStringSync()) as Map<String, dynamic>;
    Localization.load(const Locale('pt'), translations: Translations(json));
  });
  tearDown(CurrentInterface.reset);

  testWidgets('com abas: o painel fica FORA do TabBarView e segue visível ao trocar de aba', (tester) async {
    await tester.pumpWidget(_page(panel: _panel, tabs: _tabs));
    await tester.pumpAndSettle();
    expect(find.byKey(_panelKey), findsOneWidget);
    expect(find.descendant(of: find.byType(TabBarView), matching: find.byKey(_panelKey)), findsNothing);
    // abaixo das abas: o topo do painel fica abaixo da barra de abas e do conteúdo
    expect(tester.getTopLeft(find.byKey(_panelKey)).dy, greaterThan(tester.getBottomLeft(find.byType(TabBar)).dy));

    await tester.tap(find.text('Fiscal'));
    await tester.pumpAndSettle();
    expect(find.text('CONTEUDO-FISCAL'), findsOneWidget);
    expect(find.byKey(_panelKey), findsOneWidget);
  });

  testWidgets('aba única: o painel fica abaixo do formulário, fora do ListView dos campos', (tester) async {
    await tester.pumpWidget(_page(panel: _panel));
    await tester.pumpAndSettle();
    expect(find.byKey(_panelKey), findsOneWidget);
    expect(find.descendant(of: find.byType(ListView), matching: find.byKey(_panelKey)), findsNothing);
    expect(find.text('EXTRA-PRINCIPAL'), findsOneWidget);
  });

  testWidgets('sem painel: nada muda (sem divisória extra, extraChildren na aba principal como sempre)', (tester) async {
    await tester.pumpWidget(_page(tabs: _tabs));
    await tester.pumpAndSettle();
    expect(find.byKey(_panelKey), findsNothing);
    expect(find.byType(Divider), findsNothing);
    expect(find.descendant(of: find.byType(TabBarView), matching: find.text('EXTRA-PRINCIPAL')), findsOneWidget);
  });
}
