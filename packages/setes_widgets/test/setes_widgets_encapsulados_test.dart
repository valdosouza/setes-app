// setes-app:BASE.E7.P1 (decisão 11): cada Setes* monta o widget do Flutter que
// encapsula com os parâmetros que a tela passou — e, sem eles, com o padrão do
// Flutter (a troca não pode mudar a aparência das telas).
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:setes_widgets/setes_widgets.dart';

Widget _wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

T _one<T extends Widget>(WidgetTester tester) => tester.widget<T>(find.byType(T));

void main() {
  testWidgets('SetesIcon repassa ícone, medida e cor', (tester) async {
    await tester.pumpWidget(_wrap(const SetesIcon(Icons.add, size: 20, color: Colors.red)));
    final icon = _one<Icon>(tester);
    expect(icon.icon, Icons.add);
    expect(icon.size, 20);
    expect(icon.color, Colors.red);
  });

  testWidgets('SetesDivider repassa a altura', (tester) async {
    await tester.pumpWidget(_wrap(const SetesDivider(height: 32)));
    expect(_one<Divider>(tester).height, 32);
  });

  testWidgets('SetesAlertDialog e SetesDialog montam o diálogo do Flutter', (tester) async {
    await tester.pumpWidget(_wrap(const SetesAlertDialog(
      title: SetesText('Título'),
      content: SetesText('Conteúdo'),
      actions: [SetesText('Ok')],
    )));
    final dialog = _one<AlertDialog>(tester);
    expect(dialog.actions, hasLength(1));
    expect(find.text('Conteúdo'), findsOneWidget);

    await tester.pumpWidget(_wrap(const SetesDialog(child: SetesText('Livre'))));
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text('Livre'), findsOneWidget);
  });

  testWidgets('SetesAppBar repassa título, ações, leading e automaticallyImplyLeading', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: SetesScaffold(
        appBar: SetesAppBar(
          title: SetesText('Barra'),
          actions: [SetesIcon(Icons.save)],
          automaticallyImplyLeading: false,
        ),
        body: SizedBox(),
      ),
    ));
    final bar = _one<AppBar>(tester);
    expect(bar.automaticallyImplyLeading, isFalse);
    expect(bar.actions, hasLength(1));
    expect(find.text('Barra'), findsOneWidget);
    expect(const SetesAppBar().preferredSize, AppBar().preferredSize);
  });

  testWidgets('SetesAppBar segue a altura da barra do tema (modo compacto) no Scaffold', (tester) async {
    const corpo = Key('corpo');
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(appBarTheme: const AppBarTheme(toolbarHeight: 48)),
      home: const SetesScaffold(
        appBar: SetesAppBar(title: SetesText('Compacta')),
        body: SizedBox.expand(key: corpo),
      ),
    ));
    expect(tester.getSize(find.byType(AppBar)).height, 48);
    expect(tester.getTopLeft(find.byKey(corpo)).dy, 48);
  });

  testWidgets('SetesTab, SetesTabBar e SetesTabBarView montam as abas com a altura do Tab', (tester) async {
    await tester.pumpWidget(_wrap(const DefaultTabController(
      length: 2,
      child: Column(children: [
        SetesTabBar(
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: [
            SetesTab(text: 'Um'),
            SetesTab(text: 'Dois', icon: Icons.add, iconSize: 20),
          ],
        ),
        Expanded(
          child: SetesTabBarView(children: [SetesText('Aba 1'), SetesText('Aba 2')]),
        ),
      ]),
    )));
    final bar = _one<TabBar>(tester);
    expect(bar.isScrollable, isTrue);
    expect(bar.tabAlignment, TabAlignment.start);
    expect(find.byType(Tab), findsNWidgets(2));
    expect(tester.widget<Icon>(find.byIcon(Icons.add)).size, 20);
    expect(find.text('Aba 1'), findsOneWidget);
    // Mesma medida que o Tab do Flutter (texto; texto e ícone).
    expect(const SetesTab(text: 'a').preferredSize, const Tab(text: 'a').preferredSize);
    expect(const SetesTab(text: 'a', icon: Icons.add).preferredSize,
        const Tab(text: 'a', icon: Icon(Icons.add)).preferredSize);
    expect(
      const SetesTabBar(tabs: [SetesTab(text: 'a', icon: Icons.add)]).preferredSize,
      const TabBar(tabs: [Tab(text: 'a', icon: Icon(Icons.add))]).preferredSize,
    );
  });

  // setes-app:BASE.E7.P2 (SETES-APP#3): o círculo só leva a inicial de um tipo.
  testWidgets('SetesAvatar.initial mostra a inicial do tipo no círculo, e ? quando vazio',
      (tester) async {
    await tester.pumpWidget(_wrap(const SetesAvatar.initial('Residencial')));
    expect(_one<CircleAvatar>(tester).radius, isNull);
    expect(find.descendant(of: find.byType(CircleAvatar), matching: find.text('R')),
        findsOneWidget);
    await tester.pumpWidget(_wrap(const SetesAvatar.initial('')));
    expect(find.descendant(of: find.byType(CircleAvatar), matching: find.text('?')),
        findsOneWidget);
  });

  testWidgets('SetesBadge e o selo do SetesIconButton', (tester) async {
    var pressed = 0;
    await tester.pumpWidget(_wrap(SetesIconButton(
      icon: Icons.manage_search,
      onPressed: () => pressed++,
      badgeLabel: '3',
      badgeVisible: false,
    )));
    final badge = _one<Badge>(tester);
    expect(badge.isLabelVisible, isFalse);
    await tester.tap(find.byType(IconButton));
    expect(pressed, 1);
  });

  testWidgets('SetesIconButton põe medida e cor no ícone, não no botão', (tester) async {
    await tester.pumpWidget(_wrap(SetesIconButton(
      icon: Icons.check,
      onPressed: () {},
      iconSize: 30,
      iconColor: Colors.white,
    )));
    final icon = _one<Icon>(tester);
    expect(icon.size, 30);
    expect(icon.color, Colors.white);
    expect(_one<IconButton>(tester).iconSize, isNull);
    expect(_one<IconButton>(tester).color, isNull);
    expect(find.byType(Badge), findsNothing);
  });

  testWidgets('SetesFloatingActionButton: sem heroTag fica o padrão; com heroTag, o informado', (tester) async {
    await tester.pumpWidget(_wrap(SetesFloatingActionButton(icon: Icons.add, onPressed: () {})));
    expect(_one<FloatingActionButton>(tester).heroTag,
        FloatingActionButton(onPressed: () {}).heroTag);

    await tester.pumpWidget(_wrap(SetesFloatingActionButton(
      icon: Icons.add,
      onPressed: () {},
      heroTag: 'tag',
      tooltip: 'Novo',
    )));
    final fab = _one<FloatingActionButton>(tester);
    expect(fab.heroTag, 'tag');
    expect(fab.tooltip, 'Novo');
  });

  testWidgets('SetesSegmentedButton monta os segmentos e devolve a escolha', (tester) async {
    Set<String>? escolha;
    await tester.pumpWidget(_wrap(SetesSegmentedButton<String>(
      segments: const [
        SetesSegment(value: 'F', label: 'Física'),
        SetesSegment(value: 'J', label: 'Jurídica', icon: Icons.business),
      ],
      selected: const {'F'},
      onSelectionChanged: (s) => escolha = s,
    )));
    expect(_one<SegmentedButton<String>>(tester).style, isNull);
    await tester.tap(find.text('Jurídica'));
    expect(escolha, {'J'});
  });

  testWidgets('SetesTooltip, SetesChip, SetesExpansionTile e SetesDrawer', (tester) async {
    await tester.pumpWidget(_wrap(const SetesTooltip(message: 'Dica', child: SetesText('x'))));
    expect(_one<Tooltip>(tester).message, 'Dica');

    var removido = false;
    await tester.pumpWidget(_wrap(SetesChip(label: 'Base', input: true, onDeleted: () => removido = true)));
    expect(find.byType(InputChip), findsOneWidget);
    _one<InputChip>(tester).onDeleted!();
    expect(removido, isTrue);
    await tester.pumpWidget(_wrap(const SetesChip(label: 'Base')));
    expect(find.byType(Chip), findsOneWidget);

    await tester.pumpWidget(_wrap(const SetesExpansionTile(
      title: SetesText('Grupo'),
      children: [SetesText('Item')],
    )));
    expect(find.byType(ExpansionTile), findsOneWidget);

    await tester.pumpWidget(_wrap(const SetesDrawer(child: SetesText('Menu'))));
    expect(find.byType(Drawer), findsOneWidget);
  });

  testWidgets('SetesImage.memory repassa medida, encaixe e gaplessPlayback', (tester) async {
    final png = Uint8List.fromList(const [
      0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
      0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, 0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
      0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
      0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
      0x42, 0x60, 0x82,
    ]);
    await tester.pumpWidget(_wrap(SetesImage.memory(png, height: 70, fit: BoxFit.contain, gaplessPlayback: true)));
    final image = _one<Image>(tester);
    expect(image.height, 70);
    expect(image.fit, BoxFit.contain);
    expect(image.gaplessPlayback, isTrue);
    expect(const SetesImage.asset('a.png', height: 70).assetName, 'a.png');
  });

  testWidgets('SetesPopupMenuButton e os itens abrem o menu do Flutter', (tester) async {
    String? escolhido;
    await tester.pumpWidget(_wrap(SetesPopupMenuButton<String>(
      icon: Icons.language,
      onSelected: (v) => escolhido = v,
      itemBuilder: (_) => const [
        SetesCheckedPopupMenuItem(value: 'pt', checked: true, child: SetesText('Português')),
        SetesPopupMenuDivider(),
        SetesPopupMenuItem(value: 'en', child: SetesText('English')),
      ],
    )));
    await tester.tap(find.byIcon(Icons.language));
    await tester.pumpAndSettle();
    expect(find.byWidgetPredicate((w) => w is PopupMenuDivider), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is CheckedPopupMenuItem<String>), findsOneWidget);
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(escolhido, 'en');
  });

  testWidgets('SetesDropdownButton: lista enxuta sem sublinhado', (tester) async {
    int? escolhido;
    await tester.pumpWidget(_wrap(SetesDropdownButton<int>(
      value: 20,
      items: const [10, 20, 50],
      onChanged: (v) => escolhido = v,
    )));
    final dd = _one<DropdownButton<int>>(tester);
    expect(dd.underline, isA<SizedBox>());
    expect(dd.items, hasLength(3));
    await tester.tap(find.text('20'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('50').last);
    await tester.pumpAndSettle();
    expect(escolhido, 50);
  });

  testWidgets('SetesDropdown: padrão com borda e esticado; sem os dois, como o campo cru', (tester) async {
    await tester.pumpWidget(_wrap(SetesDropdown<int>(label: 'Nível', items: const [1, 2], onChanged: (_) {})));
    expect(_one<DropdownButtonFormField<int>>(tester).decoration.border, isA<OutlineInputBorder>());

    await tester.pumpWidget(_wrap(SetesDropdown<int>(
      label: 'Nível',
      items: const [1, 2],
      onChanged: (_) {},
      outlined: false,
      isExpanded: false,
    )));
    expect(_one<DropdownButtonFormField<int>>(tester).decoration.border, isNull);
  });

  testWidgets('SetesScaffold: appBar, botão flutuante e cor de fundo', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: SetesScaffold(
        appBar: const SetesAppBar(title: SetesText('Tela')),
        floatingActionButton: SetesFloatingActionButton(icon: Icons.add, onPressed: () {}),
        backgroundColor: Colors.transparent,
        body: const SizedBox(),
      ),
    ));
    final scaffold = _one<Scaffold>(tester);
    expect(scaffold.appBar, isA<SetesAppBar>());
    expect(scaffold.floatingActionButton, isNotNull);
    expect(scaffold.backgroundColor, Colors.transparent);
  });

  testWidgets('SetesButton: filled, text com ícone e o estilo montado por dentro', (tester) async {
    await tester.pumpWidget(_wrap(SetesButton(label: 'Salvar', kind: SetesButtonKind.filled, onPressed: () {})));
    expect(find.byType(FilledButton), findsOneWidget);
    expect(_one<FilledButton>(tester).style, isNull);

    await tester.pumpWidget(_wrap(SetesButton(
      label: 'Nível',
      kind: SetesButtonKind.text,
      icon: Icons.add,
      onPressed: () {},
    )));
    expect(find.byType(TextButton), findsOneWidget);
    expect(find.byIcon(Icons.add), findsOneWidget);

    await tester.pumpWidget(_wrap(SetesButton(
      label: 'ENTRAR',
      onPressed: () {},
      backgroundColor: const Color(0xFF3E9B4F),
      foregroundColor: Colors.white,
      borderRadius: 26,
    )));
    final style = _one<ElevatedButton>(tester).style!;
    expect(style.backgroundColor!.resolve({}), const Color(0xFF3E9B4F));
    expect(style.foregroundColor!.resolve({}), Colors.white);
  });

  testWidgets('SetesButton carregando: giro com a cor e a medida pedidas', (tester) async {
    await tester.pumpWidget(_wrap(SetesButton(
      label: 'ENTRAR',
      loading: true,
      loadingColor: Colors.white,
      loadingSize: 22,
      onPressed: () {},
    )));
    expect(_one<CircularProgressIndicator>(tester).color, Colors.white);
    expect(tester.getSize(find.byType(SetesCircularProgressIndicator)), const Size(22, 22));
  });

  testWidgets('SetesCheckbox.box: a caixa sem rótulo, com as cores repassadas', (tester) async {
    bool? valor;
    await tester.pumpWidget(_wrap(SetesCheckbox.box(
      value: false,
      onChanged: (v) => valor = v,
      checkColor: Colors.blue,
    )));
    expect(find.byType(CheckboxListTile), findsNothing);
    expect(_one<Checkbox>(tester).checkColor, Colors.blue);
    await tester.tap(find.byType(Checkbox));
    expect(valor, isTrue);
  });

  testWidgets('SetesCard: margem repassada e margem interna zero quando pedida', (tester) async {
    await tester.pumpWidget(_wrap(const SetesCard(
      margin: EdgeInsets.zero,
      padding: EdgeInsets.zero,
      child: SetesText('Cartão'),
    )));
    expect(_one<Card>(tester).margin, EdgeInsets.zero);
    expect(tester.getTopLeft(find.text('Cartão')), tester.getTopLeft(find.byType(Card)));
  });

  testWidgets('SetesCircularProgressIndicator repassa a cor', (tester) async {
    await tester.pumpWidget(_wrap(const SetesCircularProgressIndicator(color: Colors.white)));
    expect(_one<CircularProgressIndicator>(tester).color, Colors.white);
  });

  testWidgets('SetesSwitch: dense padrão true; null = o padrão do SwitchListTile', (tester) async {
    await tester.pumpWidget(_wrap(SetesSwitch(label: 'Ativo', value: true, onChanged: (_) {})));
    expect(_one<SwitchListTile>(tester).dense, isTrue);
    await tester.pumpWidget(_wrap(SetesSwitch(label: 'Ativo', value: true, onChanged: (_) {}, dense: null)));
    expect(_one<SwitchListTile>(tester).dense, isNull);
  });

  testWidgets('SetesTextField.custom usa a decoração e o estilo da tela', (tester) async {
    await tester.pumpWidget(_wrap(const SetesTextField.custom(
      decoration: InputDecoration(hintText: 'Usuário', border: InputBorder.none),
      style: TextStyle(color: Colors.white),
    )));
    expect(find.text('Usuário'), findsOneWidget);
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.decoration!.border, InputBorder.none);
    expect(field.style!.color, Colors.white);
  });

  testWidgets('showSetesDatePicker abre o seletor de data do Flutter', (tester) async {
    late BuildContext ctx;
    await tester.pumpWidget(_wrap(Builder(builder: (c) {
      ctx = c;
      return const SizedBox();
    })));
    showSetesDatePicker(
      context: ctx,
      initialDate: DateTime(2026, 12, 3),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    await tester.pumpAndSettle();
    expect(find.byType(DatePickerDialog), findsOneWidget);
  });
}
