// PROD.E2.P2 (ficha `projetos/setes-app/SUBJECT/PROD/ficha-prod-e2-p2-lista-ficha-3-abas.md`, ordem item 2):
// "criar na hora" OPCIONAL na lista de apoio `showSetesLookup` (D-PR5 marca; D-PR28 medida e embalagem). Sem `onCreate` nada
// muda nas chamadas que já existem; com ele, a linha "criar" aparece só com filtro digitado e sem item de rótulo igual, o toque
// chama `onCreate(filtro)` e o item devolvido fecha a lista; null ou erro mantêm a lista aberta.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:setes_widgets/setes_widgets.dart';

class _Item {
  const _Item(this.id, this.name);
  final int id;
  final String name;
}

const _base = [_Item(1, 'Nestlé'), _Item(2, 'Acme Plus')];

Future<List<_Item>> _search(String filter) async => _base
    .where((i) => i.name.toLowerCase().contains(filter.trim().toLowerCase()))
    .toList();

/// Abre a lista num botão e guarda o que ela devolveu em [result].
Future<void> _open(
  WidgetTester tester, {
  Future<_Item?> Function(String filter)? onCreate,
  required void Function(_Item? picked) result,
}) async {
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () async => result(await showSetesLookup<_Item>(
            context: context,
            title: 'Marcas',
            filterHint: 'Filtrar',
            emptyText: 'Nada',
            onSearch: _search,
            itemId: (i) => i.id,
            itemLabel: (i) => i.name,
            onCreate: onCreate,
            createLabel: onCreate == null ? null : (f) => 'Criar «$f»',
          )),
          child: const Text('abrir'),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
}

final _createRow = find.byKey(const ValueKey('setes-lookup-create'));

void main() {
  testWidgets('sem onCreate: nenhuma linha "criar", mesmo com filtro sem resultado', (tester) async {
    await _open(tester, result: (_) {});
    await tester.enterText(find.byType(TextField), 'Zeta');
    await tester.pumpAndSettle();
    expect(_createRow, findsNothing);
    expect(find.text('Nada'), findsOneWidget);
  });

  testWidgets('com onCreate e filtro vazio: sem linha "criar"', (tester) async {
    await _open(tester, onCreate: (f) async => _Item(9, f), result: (_) {});
    expect(_createRow, findsNothing);
    await tester.enterText(find.byType(TextField), '   ');
    await tester.pumpAndSettle();
    expect(_createRow, findsNothing);
  });

  testWidgets('filtro "Acme" sem item igual: a linha aparece, o toque cria e devolve o item', (tester) async {
    final calls = <String>[];
    _Item? picked;
    await _open(tester,
        onCreate: (f) async {
          calls.add(f);
          return _Item(9, f);
        },
        result: (p) => picked = p);
    await tester.enterText(find.byType(TextField), ' Acme ');
    await tester.pumpAndSettle();
    // "Acme Plus" contém o filtro, mas não é IGUAL: a linha "criar" aparece
    expect(find.text('Criar «Acme»'), findsOneWidget);
    await tester.tap(_createRow);
    await tester.pumpAndSettle();
    expect(calls, ['Acme']);
    expect(picked?.id, 9);
    expect(picked?.name, 'Acme');
    expect(find.text('Marcas'), findsNothing); // lista fechada
  });

  testWidgets('filtro igual a um item (sem caixa nem espaços): sem linha "criar"', (tester) async {
    await _open(tester, onCreate: (f) async => _Item(9, f), result: (_) {});
    await tester.enterText(find.byType(TextField), 'nestlé ');
    await tester.pumpAndSettle();
    expect(_createRow, findsNothing);
    expect(find.text('Nestlé'), findsOneWidget);
  });

  testWidgets('onCreate devolve null: a lista fica aberta', (tester) async {
    var closed = false;
    await _open(tester, onCreate: (f) async => null, result: (_) => closed = true);
    await tester.enterText(find.byType(TextField), 'Zeta');
    await tester.pumpAndSettle();
    await tester.tap(_createRow);
    await tester.pumpAndSettle();
    expect(closed, isFalse);
    expect(find.text('Marcas'), findsOneWidget);
    expect(_createRow, findsOneWidget); // pode tentar de novo
  });

  testWidgets('onCreate lança: a lista fica aberta e não quebra', (tester) async {
    var closed = false;
    await _open(tester,
        onCreate: (f) async => throw Exception('403 PRIVILEGE_REQUIRED'),
        result: (_) => closed = true);
    await tester.enterText(find.byType(TextField), 'Zeta');
    await tester.pumpAndSettle();
    await tester.tap(_createRow);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(closed, isFalse);
    expect(find.text('Marcas'), findsOneWidget);
  });
}
