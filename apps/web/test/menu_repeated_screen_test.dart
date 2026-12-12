// A mesma tela em mais de um módulo (setes-app:MENU.E3.P1, PM-29; `SETES-APP#26`, `#27` e `#31`): o setes-api manda a tela
// vinculada a dois módulos do cliente em cada um deles, com o mesmo `id` e os mesmos privilégios. O shell REAL (`ContentHome`)
// prova: a tela aparece nos dois módulos, na coluna e na gaveta; aberta por qualquer um deles é a mesma rota, a mesma tela e os
// mesmos botões (`CurrentInterface.can`); e o menu marca o módulo DE ONDE ela foi aberta (`UX-NAV-02`) — também quando a tela foi
// aberta pela gaveta e a janela alargou depois. Antes da correção a gaveta gravava só a tela, e a coluna mostrava o módulo que
// estava aberto antes (com a cópia da tela de lá marcada, ou nada marcado). O Modular é um só por arquivo: um `testWidgets` só.
import 'package:core/core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:setes_web/app/modules/home/presentation/bloc/menu_bloc.dart';
import 'package:setes_web/app/shared/session/current_interface.dart';
import 'package:setes_widgets/setes_widgets.dart';

import 'support/home_shell_harness.dart';

/// Clientes nos dois módulos: o mesmo item (mesmo `id`, chave e privilégios), como o setes-api o manda.
const _customers = MenuInterface(id: 7, description: 'Clientes', i18nKey: 'customers', privileges: ['VISUALIZAR', 'INSERIR']);

/// Boletos com a chave nula (a real, `bank-slips`, tem rota que o apoio não tem): o clique vai para `/home/pending/`.
const _menu = [
  MenuModule(id: 1, description: 'Vendas', interfaces: [
    MenuInterface(id: 5, description: 'Pedidos de Venda'),
    _customers,
  ]),
  MenuModule(id: 2, description: 'Contas a Receber', interfaces: [
    _customers,
    MenuInterface(id: 9, description: 'Boletos'),
  ]),
];

const _wide = Size(1366, 768);
const _narrow = Size(375, 812);

/// O item da coluna de módulos (o cabeçalho da 2ª coluna também escreve o nome do módulo, mas não é `ListTile`).
Finder _moduleTile(String module) => find.widgetWithText(ListTile, module);

/// O item da tela dentro da 2ª coluna (a do módulo aberto).
Finder _screenTile(String screen) => find.widgetWithText(ListTile, screen);

bool _selected(WidgetTester tester, Finder tile) => tester.widget<ListTile>(tile).selected;

void _expectSameScreen(String where) {
  expect(Modular.to.path, '/home/customers/', reason: '$where: a rota é a da tela, sem o módulo');
  expect(find.byType(FormLike), findsOneWidget, reason: '$where: a mesma tela');
  expect(CurrentInterface.value?.id, 7, reason: '$where: a interface dos botões é a de Clientes');
  expect(CurrentInterface.can('INSERIR'), isTrue, reason: '$where: os mesmos botões');
  expect(CurrentInterface.can('EXCLUIR'), isFalse, reason: '$where: os mesmos botões');
}

/// Abre o ☰ e, dentro do grupo [module], a tela [screen].
Future<void> _openFromDrawer(WidgetTester tester, String module, String screen) async {
  await tester.tap(find.byIcon(Icons.menu));
  await settleShell(tester);
  final group = find.widgetWithText(SetesExpansionTile, module);
  final inGroup = find.descendant(of: group, matching: find.text(screen));
  if (inGroup.evaluate().isEmpty) {
    await tester.tap(find.descendant(of: group, matching: find.text(module)));
    await settleShell(tester);
  }
  await tester.tap(inGroup);
  await tester.pumpAndSettle();
  expect(find.byType(Drawer), findsNothing, reason: 'o clique na tela fecha a gaveta');
}

void main() {
  setUpAll(loadPtTranslations);
  setUp(() {
    CurrentInterface.value = null;
    CurrentInterface.menu = null;
  });

  testWidgets('a tela repetida abre igual pelos dois módulos e o menu marca o módulo de onde ela foi aberta', (tester) async {
    final bloc = buildMenuBloc(menu: _menu);
    await bootShell(tester, size: _wide, shell: () => testShell(bloc), initialRoute: '/home/');
    expect(formBuilds, 0, reason: 'o app nasce sem tela aberta');

    // (a) Coluna: Clientes em "Vendas" e em "Contas a Receber" — a mesma rota, a mesma tela, os mesmos botões, marcada em cada um.
    await tester.tap(_moduleTile('Vendas'));
    await settleShell(tester);
    expect(_screenTile('Clientes'), findsOneWidget, reason: '(a) Clientes em Vendas');
    await tester.tap(_screenTile('Clientes'));
    await tester.pumpAndSettle();
    expect(formBuilds, 1, reason: '(a) o clique abre a tela');
    _expectSameScreen('(a) por Vendas');
    expect(_selected(tester, _screenTile('Clientes')), isTrue, reason: '(a) Clientes marcado em Vendas');

    await tester.tap(_moduleTile('Contas a Receber'));
    await settleShell(tester);
    expect(_screenTile('Clientes'), findsOneWidget, reason: '(a) Clientes também em Contas a Receber');
    await tester.tap(_screenTile('Clientes'));
    await tester.pumpAndSettle();
    _expectSameScreen('(a) por Contas a Receber');
    expect(_selected(tester, _moduleTile('Contas a Receber')), isTrue);
    expect(_selected(tester, _screenTile('Clientes')), isTrue, reason: '(a) Clientes marcado em Contas a Receber');

    // (b) Gaveta: os dois grupos mostram Clientes; o de "Contas a Receber" abre a mesma tela.
    await resizeShell(tester, _narrow);
    await tester.tap(find.byIcon(Icons.menu));
    await settleShell(tester);
    for (final module in ['Vendas', 'Contas a Receber']) {
      await tester.tap(find.descendant(of: find.widgetWithText(SetesExpansionTile, module), matching: find.text(module)));
      await settleShell(tester);
    }
    expect(find.text('Clientes'), findsNWidgets(2), reason: '(b) Clientes nos dois grupos da gaveta');
    await tester.tap(find.descendant(of: find.widgetWithText(SetesExpansionTile, 'Contas a Receber'), matching: find.text('Clientes')));
    await tester.pumpAndSettle();
    expect(find.byType(Drawer), findsNothing, reason: '(b) o clique fecha a gaveta');
    _expectSameScreen('(b) pela gaveta');

    // (c') Tela NÃO repetida, da gaveta para a coluna: Boletos aberto pela gaveta com "Vendas" aberto na coluna.
    await resizeShell(tester, _wide);
    await tester.tap(_moduleTile('Vendas'));
    await settleShell(tester);
    await resizeShell(tester, _narrow);
    await _openFromDrawer(tester, 'Contas a Receber', 'Boletos');
    expect(Modular.to.path, '/home/pending/', reason: "(c') Boletos não tem rota");
    expect(find.text('pending'), findsOneWidget);
    await resizeShell(tester, _wide);
    expect(_selected(tester, _moduleTile('Contas a Receber')), isTrue, reason: "(c') a coluna abre o módulo de onde Boletos veio");
    expect(_selected(tester, _screenTile('Boletos')), isTrue, reason: "(c') e Boletos marcado nele");

    // (c) Tela repetida, da gaveta para a coluna — o achado da ficha: Clientes aberto pela gaveta em "Contas a Receber".
    await resizeShell(tester, _wide);
    await tester.tap(_moduleTile('Vendas'));
    await settleShell(tester);
    await resizeShell(tester, _narrow);
    await _openFromDrawer(tester, 'Contas a Receber', 'Clientes');
    _expectSameScreen('(c) pela gaveta');
    await resizeShell(tester, _wide);
    expect(_selected(tester, _moduleTile('Contas a Receber')), isTrue, reason: '(c) a coluna abre o módulo de onde Clientes veio');
    expect(_selected(tester, _moduleTile('Vendas')), isFalse, reason: '(c) não o que estava aberto antes');
    expect(_selected(tester, _screenTile('Clientes')), isTrue, reason: '(c) e Clientes marcado nele');

    await tearDownShell(tester, bloc);
  });

  group('(d) bloc', () {
    Future<MenuBloc> loadedBloc() async {
      final bloc = buildMenuBloc(menu: _menu);
      await bloc.stream.firstWhere((s) => s is MenuLoaded);
      addTearDown(bloc.close);
      return bloc;
    }

    Future<MenuLoaded> send(MenuBloc bloc, MenuEvent event) async {
      bloc.add(event);
      await pumpEventQueue();
      return bloc.state as MenuLoaded;
    }

    test('a tela com o módulo grava os dois; sem o módulo, o de antes fica', () async {
      final bloc = await loadedBloc();
      var state = await send(bloc, const MenuModuleSelected(index: 0));
      state = await send(bloc, const MenuInterfaceSelected(interfaceItem: _customers, moduleIndex: 1));
      expect(state.selectedModuleIndex, 1);
      expect(state.selectedInterface?.id, 7);
      state = await send(bloc, const MenuInterfaceSelected(interfaceItem: _customers));
      expect(state.selectedModuleIndex, 1, reason: 'sem o módulo (clique de hoje), o módulo aberto não muda');
    });

    test('com o módulo, a 2ª coluna recolhida se mostra de novo (como no clique de módulo); sem ele, segue recolhida', () async {
      final bloc = await loadedBloc();
      await send(bloc, const MenuModuleSelected(index: 0));
      var state = await send(bloc, const MenuInterfacesCollapseToggled());
      expect(state.interfacesCollapsed, isTrue);
      state = await send(bloc, const MenuInterfaceSelected(interfaceItem: _customers));
      expect(state.interfacesCollapsed, isTrue, reason: 'sem o módulo: não mexe no recolher');
      state = await send(bloc, const MenuInterfaceSelected(interfaceItem: _customers, moduleIndex: 1));
      expect(state.interfacesCollapsed, isFalse, reason: 'outro módulo: mostra');
      state = await send(bloc, const MenuInterfacesCollapseToggled());
      state = await send(bloc, const MenuInterfaceSelected(interfaceItem: _customers, moduleIndex: 1));
      expect(state.interfacesCollapsed, isFalse, reason: 'o mesmo módulo: mostra também');
    });
  });

  test('(e) F5 ou link direto: a rota liga a tela repetida ao item de id 7 com os mesmos botões', () {
    CurrentInterface.menu = _menu;
    CurrentInterface.bindRoute('/home/customers/');
    expect(CurrentInterface.value?.id, 7);
    expect(CurrentInterface.can('INSERIR'), isTrue);
    expect(CurrentInterface.can('EXCLUIR'), isFalse);
  });
}
