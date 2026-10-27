import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:setes_widgets/setes_widgets.dart';

/// Onda C da densidade (2026-10-20): a lista vira TABELA quando a área
/// disponível chega aos 840 px (o corte do menu ao lado, D-DL7) e continua
/// o item de duas linhas abaixo disso. A peça só desenha — seleção, toque e
/// paginação são do dono.
void main() {
  final rows = <List<String>>[
    ['Setes', 'Setes Sistemas Ltda', 'Ativo'],
    ['A.S.M', 'A.S.M Alimentos', 'Inativo'],
  ];
  final codes = ['1', '2'];

  Future<void> pump(
    WidgetTester tester, {
    required double width,
    List<SetesListColumn>? columns,
    List<List<String>>? items,
    bool withCode = true,
    void Function(int)? onTap,
    void Function(int)? onToggle,
    Set<int> selected = const {},
    Widget? Function(int)? trailingOf,
    String? Function(int)? subtitleOf,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 600);
    addTearDown(tester.view.reset);
    final data = items ?? rows;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SetesDataList<int>(
          items: [for (var i = 0; i < data.length; i++) i],
          cellsOf: (i) => data[i],
          columns: columns,
          codeOf: withCode ? (i) => codes[i] : null,
          codeLabel: 'Cód.',
          onTap: onTap,
          onToggle: onToggle,
          isSelected: (i) => selected.contains(i),
          trailingOf: trailingOf,
          trailingLabel: trailingOf == null ? null : 'Selo',
          subtitleOf: subtitleOf,
        ),
      ),
    ));
  }

  final columns = [
    const SetesListColumn('Nome'),
    const SetesListColumn('Razão Social'),
    const SetesListColumn('Situação', kind: SetesColumnKind.status),
  ];

  group('desktop (área ≥ 840 px) — tabela', () {
    testWidgets('cabeçalho com os rótulos, uma linha de 36 px por registro',
        (tester) async {
      await pump(tester, width: 1000, columns: columns);

      for (final label in ['Cód.', 'Nome', 'Razão Social', 'Situação']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.byType(ListTile), findsNothing);
      expect(find.byType(CircleAvatar), findsNothing);

      final first = find.ancestor(
          of: find.text('Setes Sistemas Ltda'), matching: find.byType(InkWell));
      final second = find.ancestor(
          of: find.text('A.S.M Alimentos'), matching: find.byType(InkWell));
      expect(tester.getSize(first.first).height, SetesDataList.rowHeight);
      // 36 da linha + 1 do divisor
      expect(tester.getTopLeft(second.first).dy - tester.getTopLeft(first.first).dy,
          SetesDataList.rowHeight + 1);
      // a linha nunca passa da largura disponível
      expect(tester.getRect(first.first).right, lessThanOrEqualTo(1000));
      expect(tester.takeException(), isNull);
    });

    testWidgets('alinhamento pelo tipo: número à direita, data no centro, texto à esquerda',
        (tester) async {
      await pump(
        tester,
        width: 1000,
        columns: const [
          SetesListColumn('Cliente'),
          SetesListColumn('Data', kind: SetesColumnKind.date),
          SetesListColumn('Total', kind: SetesColumnKind.number),
        ],
        items: [
          ['Setes', '20/10/2026', 'R\$ 250,00'],
        ],
      );

      Text textOf(String data) => tester.widget<Text>(find.text(data));
      expect(textOf('Setes').textAlign, TextAlign.start);
      expect(textOf('20/10/2026').textAlign, TextAlign.center);
      expect(textOf('R\$ 250,00').textAlign, TextAlign.end);
      expect(textOf('Total').textAlign, TextAlign.end); // o cabeçalho acompanha
      expect(textOf('1').textAlign, TextAlign.end); // código à direita
      // a coluna do código vem antes das demais
      expect(tester.getTopLeft(find.text('1')).dx,
          lessThan(tester.getTopLeft(find.text('Setes')).dx));
    });

    testWidgets('sem colunas declaradas: sem cabeçalho, colunas da maior linha, célula que falta fica vazia',
        (tester) async {
      await pump(tester, width: 900, items: [
        ['Descrição A', 'Saída'],
        ['Descrição B', 'Resumo B', 'Entrada'],
      ]);

      expect(find.text('Cód.'), findsNothing);
      expect(find.byType(ListTile), findsNothing);
      // a 2ª célula da linha A fica na MESMA coluna da 2ª célula da linha B
      expect(tester.getTopLeft(find.text('Saída')).dx,
          tester.getTopLeft(find.text('Resumo B')).dx);
      expect(find.text('Entrada'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('com colunas declaradas, célula que sobra entra na última',
        (tester) async {
      await pump(
        tester,
        width: 900,
        columns: const [SetesListColumn('Nome'), SetesListColumn('Resto')],
        items: [
          ['Setes', 'um', 'dois', ''],
        ],
      );
      expect(find.text('um · dois'), findsOneWidget);
    });

    testWidgets('toque na linha e caixa de seleção do lote', (tester) async {
      final taps = <int>[];
      final toggles = <int>[];
      await pump(
        tester,
        width: 1000,
        columns: columns,
        onTap: taps.add,
        onToggle: toggles.add,
        selected: const {1},
      );

      expect(find.byType(Checkbox), findsNWidgets(2));
      final boxes = tester.widgetList<Checkbox>(find.byType(Checkbox)).toList();
      expect(boxes[0].value, isFalse);
      expect(boxes[1].value, isTrue);
      // a caixa cabe na linha de 36 px
      expect(tester.getSize(find.byType(Checkbox).first).height,
          lessThanOrEqualTo(SetesDataList.rowHeight));

      await tester.tap(find.byType(Checkbox).first);
      await tester.pump();
      expect(toggles, [0]);
      expect(taps, isEmpty); // marcar não abre a linha

      await tester.tap(find.text('A.S.M Alimentos'));
      await tester.pump();
      expect(taps, [1]);
    });

    testWidgets('sem onTap a linha não reage; o widget do fim entra como última coluna',
        (tester) async {
      await pump(
        tester,
        width: 1000,
        columns: columns,
        trailingOf: (i) => i == 0 ? const Icon(Icons.verified, key: ValueKey('seal')) : null,
      );
      expect(find.text('Selo'), findsOneWidget);
      expect(find.byKey(const ValueKey('seal')), findsOneWidget);
      final seal = tester.getRect(find.byKey(const ValueKey('seal')));
      expect(seal.right, lessThanOrEqualTo(1000));
      expect(seal.left, greaterThan(tester.getRect(find.text('Ativo')).left));
      await tester.tap(find.text('Setes Sistemas Ltda'));
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  });

  group('celular (área < 840 px) — item de duas linhas', () {
    testWidgets('avatar com o código, título e subtítulo com as demais células',
        (tester) async {
      final taps = <int>[];
      await pump(tester, width: 400, columns: columns, onTap: taps.add);

      expect(find.byType(ListTile), findsNWidgets(2));
      expect(find.byType(CircleAvatar), findsNWidgets(2));
      expect(find.text('Nome'), findsNothing); // os rótulos não aparecem
      expect(find.text('Setes Sistemas Ltda · Ativo'), findsOneWidget);
      expect(find.text('A.S.M Alimentos · Inativo'), findsOneWidget);

      await tester.tap(find.text('A.S.M'));
      await tester.pump();
      expect(taps, [1]);
    });

    testWidgets('839 px ainda é item; 840 px já é tabela', (tester) async {
      await pump(tester, width: 839, columns: columns);
      expect(find.byType(ListTile), findsNWidgets(2));
      await pump(tester, width: 840, columns: columns);
      expect(find.byType(ListTile), findsNothing);
      expect(find.text('Nome'), findsOneWidget);
    });

    testWidgets('célula vazia não deixa " · " solto; subtítulo próprio vale no celular',
        (tester) async {
      await pump(tester, width: 400, items: [
        ['Setes', '', 'Ativo'],
      ]);
      expect(find.text('Ativo'), findsOneWidget);
      expect(find.textContaining(' · '), findsNothing);

      await pump(tester, width: 400, items: [
        ['Setes', '2', '250'],
      ], subtitleOf: (_) => 'Itens: 2 · Total: 250');
      expect(find.text('Itens: 2 · Total: 250'), findsOneWidget);
      expect(find.text('2'), findsNothing);
    });

    testWidgets('caixa de seleção antes do avatar; linha marcada fica selecionada',
        (tester) async {
      final toggles = <int>[];
      await pump(tester, width: 400, onToggle: toggles.add, selected: const {0});
      expect(find.byType(Checkbox), findsNWidgets(2));
      final tile = tester.widget<ListTile>(find.byType(ListTile).first);
      expect(tile.selected, isTrue);
      expect(tester.getTopLeft(find.byType(Checkbox).first).dx,
          lessThan(tester.getTopLeft(find.byType(CircleAvatar).first).dx));
      await tester.tap(find.byType(Checkbox).last);
      await tester.pump();
      expect(toggles, [1]);
    });
  });
}
