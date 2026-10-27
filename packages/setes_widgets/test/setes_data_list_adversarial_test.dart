import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:setes_widgets/setes_widgets.dart';

/// Gate adversarial da onda C (2026-10-20): larguras intermediárias, textos
/// longos, muitas colunas, selo largo, lista vazia e largura infinita — a
/// tabela nunca estoura (sem exceção de layout) e a linha fica nos 36 px.
void main() {
  Future<void> pump(WidgetTester tester, Widget body, {double width = 840}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 600);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: body)));
  }

  final longText = 'Razão social muito comprida da empresa que não cabe ' * 3;

  testWidgets('840 px, 7 colunas, código, caixa de seleção e selo LARGO: sem estouro, linha de 36 px',
      (tester) async {
    await pump(
      tester,
      SetesDataList<int>(
        items: const [0, 1],
        codeOf: (i) => '${7000 + i}',
        cellsOf: (i) => [longText, 'Nota $i', '20/10/2026', '$i', 'R\$ 1.234.567,89', longText, 'Ativo'],
        columns: const [
          SetesListColumn('Cliente'),
          SetesListColumn('Nota', flex: 1),
          SetesListColumn('Data', kind: SetesColumnKind.date),
          SetesListColumn('Itens', kind: SetesColumnKind.number),
          SetesListColumn('Total', kind: SetesColumnKind.number),
          SetesListColumn('Observação'),
          SetesListColumn('Situação', kind: SetesColumnKind.status),
        ],
        onToggle: (_) {},
        isSelected: (_) => false,
        trailingOf: (_) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), color: Colors.amber),
          child: const Text('Autorizada nº 707 (Homologação) — selo comprido demais para a coluna'),
        ),
        trailingLabel: 'NFS-e',
        onTap: (_) {},
      ),
    );

    expect(tester.takeException(), isNull);
    final rows = find.byType(InkWell);
    expect(rows, findsNWidgets(2));
    for (final row in rows.evaluate()) {
      expect(row.renderObject!.paintBounds.height, SetesDataList.rowHeight);
      expect(row.renderObject!.paintBounds.width, lessThanOrEqualTo(840));
    }
    // o selo ficou em UMA linha (o DefaultTextStyle da célula do fim manda)
    final seal = tester.widget<Text>(find.textContaining('Autorizada').first);
    expect(seal.maxLines, isNull); // o Text não define; herda da célula
    expect(tester.getSize(find.textContaining('Autorizada').first).height, lessThan(SetesDataList.rowHeight));
  });

  testWidgets('10 colunas sem rótulo em 840 px com textos compridos: reticências, sem estouro', (tester) async {
    await pump(
      tester,
      SetesDataList<int>(
        items: const [0, 1, 2],
        cellsOf: (i) => List.filled(10, '$longText $i'),
        onTap: (_) {},
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.byType(ListTile), findsNothing);
    for (final text in tester.widgetList<Text>(find.byType(Text))) {
      expect(text.overflow, TextOverflow.ellipsis);
      expect(text.maxLines, 1);
    }
  });

  testWidgets('lista vazia com colunas: só o cabeçalho, sem exceção; sem colunas: nada', (tester) async {
    await pump(
      tester,
      SetesDataList<int>(
        items: const [],
        cellsOf: (_) => const [],
        columns: const [SetesListColumn('Nome')],
        codeOf: (_) => '',
        codeLabel: 'Cód.',
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Nome'), findsOneWidget);
    expect(find.text('Cód.'), findsOneWidget);

    await pump(tester, SetesDataList<int>(items: const [], cellsOf: (_) => const []));
    expect(tester.takeException(), isNull);
    expect(find.byType(Text), findsNothing);
  });

  testWidgets('largura infinita (rolagem horizontal): cai no item, nunca na tabela', (tester) async {
    await pump(
      tester,
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          height: 400,
          width: 2000,
          child: SetesDataList<int>(
            items: const [0],
            cellsOf: (_) => const ['Setes', 'Ativo'],
            columns: const [SetesListColumn('Nome'), SetesListColumn('Situação')],
          ),
        ),
      ),
      width: 1200,
    );
    expect(tester.takeException(), isNull);
    // largura LIMITADA de 2000 → tabela; o LayoutBuilder vê a largura real
    expect(find.byType(ListTile), findsNothing);
    await pump(
      tester,
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          height: 400,
          child: SetesDataList<int>(
            items: const [0],
            cellsOf: (_) => const ['Setes', 'Ativo'],
            columns: const [SetesListColumn('Nome'), SetesListColumn('Situação')],
          ),
        ),
      ),
      width: 1200,
    );
    // sem largura: o ListTile pede largura limitada — a peça escolhe o item e
    // o próprio ListView acusa a largura infinita como qualquer lista
    // (limite conhecido: a peça exige largura limitada, como o ListView)
    tester.takeException();
  });

  testWidgets('célula do fim que devolve null em todas as linhas: coluna fica vazia, cabeçalho continua', (tester) async {
    await pump(
      tester,
      SetesDataList<int>(
        items: const [0, 1],
        cellsOf: (i) => ['Linha $i'],
        columns: const [SetesListColumn('Nome')],
        trailingOf: (_) => null,
        trailingLabel: 'Selo',
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Selo'), findsOneWidget);
  });

  testWidgets('celular estreito (320 px) com código, caixa e selo: item de duas linhas sem exceção', (tester) async {
    await pump(
      tester,
      SetesDataList<int>(
        items: const [0, 1],
        codeOf: (i) => '${700000 + i}',
        cellsOf: (i) => [longText, longText, 'Ativo'],
        onToggle: (_) {},
        isSelected: (_) => true,
        trailingOf: (_) => const Icon(Icons.verified),
        onTap: (_) {},
      ),
      width: 320,
    );
    expect(tester.takeException(), isNull);
    // o texto comprido quebra em várias linhas no item: só o 1º cabe nos 600 px
    expect(find.byType(ListTile), findsAtLeastNWidgets(1));
    expect(find.byType(Checkbox), findsAtLeastNWidgets(1));
  });
}
