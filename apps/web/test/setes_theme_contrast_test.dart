// UX.E2.P1 (lacunas 1 e 21 da matriz de experiência de uso): o contraste do
// tema chega ao mínimo do AA — 4,5:1 no texto, 3:1 no texto grande, no ícone e
// na borda (UX-CTR-01, UX-CTR-02) —, medido com os limites da regra
// (SetesContrast), e não com o textContrastGuideline do flutter_test, que trata
// 14 px em negrito como texto grande. Fica ao lado do teste de guarda do
// design system (SETES-APP#6). Se uma cor do tema cair abaixo, a mensagem diz a
// cor, o fundo e a razão.
//
// Os estados do botão de texto (mouse em cima e foco do teclado) contam cada
// um sozinho (Q-UX-E2P1-4); o toque fica de fora (Q-UX-E2P1-5). A camada do
// estado é a que o próprio Flutter pinta: o overlayColor do InkWell do botão.
import 'package:core/core.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:setes_widgets/setes_widgets.dart';

String _hex(Color c) => SetesTheme.colorToHex(c);

/// Confere [fg] sobre [bg] e anota a falha com a cor, o fundo e a razão.
void _check(List<String> failures, String what, Color fg, Color bg, double min) {
  final Color shown = Color.alphaBlend(fg, bg);
  final double r = SetesContrast.ratio(shown, bg);
  if (r < min) {
    failures.add('$what: ${_hex(shown)} sobre ${_hex(bg)} = '
        '${r.toStringAsFixed(2)}:1 (mínimo ${min.toStringAsFixed(1)}:1)');
  }
}

/// As superfícies claras do tema (S2 da ficha): toda cor de texto, parada,
/// passa em todas, do fundo da tela à superfície mais escura.
Map<String, Color> _surfaces(ThemeData theme) {
  final s = theme.colorScheme;
  return {
    'fundo da tela': theme.scaffoldBackgroundColor,
    'surface': s.surface,
    'surfaceContainerLowest': s.surfaceContainerLowest,
    'surfaceContainerLow': s.surfaceContainerLow,
    'surfaceContainer': s.surfaceContainer,
    'surfaceContainerHigh': s.surfaceContainerHigh,
    'surfaceContainerHighest': s.surfaceContainerHighest,
    'branco': Colors.white,
  };
}

/// A cor que o Material pinta (com o tom da elevação, se houver).
Color _painted(Material m) => ElevationOverlay.applySurfaceTint(
    m.color ?? Colors.transparent, m.surfaceTintColor, m.elevation);

Color _textColor(WidgetTester tester, String text) {
  final rich = tester.widget<RichText>(find.byWidgetPredicate(
      (w) => w is RichText && w.text.toPlainText() == text));
  return rich.text.style!.color!;
}

Color _iconColor(WidgetTester tester, Finder icon) {
  final rich = tester
      .widget<RichText>(find.descendant(of: icon, matching: find.byType(RichText)));
  return rich.text.style!.color!;
}

/// O fundo do diálogo aberto (o Material do AlertDialog).
Color _dialogColor(WidgetTester tester) => _painted(tester.widget<Material>(
    find.descendant(of: find.byType(AlertDialog), matching: find.byType(Material))
        .first));

void main() {
  final ThemeData theme = SetesTheme.build(compact: true);

  group('cores do tema, paradas', () {
    test('T-texto: cada cor de texto passa em cada superfície clara', () {
      final tokens = theme.extension<SetesTokens>()!;
      final t = theme.textTheme;
      final s = theme.colorScheme;
      final Map<String, (Color, double)> texts = {
        'bodySmall': (t.bodySmall!.color!, SetesContrast.minimumFor(t.bodySmall)),
        'bodyMedium': (t.bodyMedium!.color!, SetesContrast.minimumFor(t.bodyMedium)),
        'titleMedium': (t.titleMedium!.color!, SetesContrast.minimumFor(t.titleMedium)),
        'titleLarge': (t.titleLarge!.color!, SetesContrast.minimumFor(t.titleLarge)),
        'scheme.error': (s.error, SetesContrast.text),
        'onSurface': (s.onSurface, SetesContrast.text),
        'onSurfaceVariant': (s.onSurfaceVariant, SetesContrast.text),
        'SetesColors.blueText': (SetesColors.blueText, SetesContrast.text),
        'token success': (tokens.success, SetesContrast.text),
        'token warning': (tokens.warning, SetesContrast.text),
        'token danger': (tokens.danger, SetesContrast.text),
        'token info': (tokens.info, SetesContrast.text),
      };
      final failures = <String>[];
      for (final text in texts.entries) {
        for (final surface in _surfaces(theme).entries) {
          _check(failures, '${text.key} em ${surface.key}', text.value.$1,
              surface.value, text.value.$2);
        }
      }
      expect(failures, isEmpty, reason: failures.join('\n'));
    });

    test('T-borda: a borda do campo (outline) passa 3:1 em cada superfície', () {
      final failures = <String>[];
      for (final surface in _surfaces(theme).entries) {
        _check(failures, 'outline em ${surface.key}', theme.colorScheme.outline,
            surface.value, SetesContrast.nonText);
      }
      expect(failures, isEmpty, reason: failures.join('\n'));
    });

    test('T-barra: a barra é o azul da logomarca, com o branco a 4,5:1', () {
      final bar = theme.appBarTheme.backgroundColor!;
      expect(bar, SetesColors.blue);
      final failures = <String>[];
      _check(failures, 'texto da barra', theme.appBarTheme.foregroundColor!, bar,
          SetesContrast.text);
      expect(failures, isEmpty, reason: failures.join('\n'));
    });

    test('T-primaria-intacta: o tom de texto não vaza para a primária', () {
      // Q-UX-E2P1-2 ("só no texto"): barra, caixas, borda de foco e botão
      // preenchido ficam no azul da logomarca.
      expect(theme.colorScheme.primary, SetesColors.blue);
    });

    test('T-azul-padrao: o tom de texto vale só para o azul padrão', () {
      Map<String, Color?> textColors(ThemeData th) => {
            'botão de texto':
                th.textButtonTheme.style!.foregroundColor!.resolve(<WidgetState>{}),
            'botão contornado':
                th.outlinedButtonTheme.style!.foregroundColor!.resolve(<WidgetState>{}),
            'botão elevado':
                th.elevatedButtonTheme.style!.foregroundColor!.resolve(<WidgetState>{}),
            'aba selecionada': th.tabBarTheme.labelColor,
            'item selecionado': th.listTileTheme.selectedColor,
            'rótulo em foco': WidgetStateProperty.resolveAs<TextStyle?>(
                    th.inputDecorationTheme.floatingLabelStyle,
                    <WidgetState>{WidgetState.focused})
                ?.color,
            'hoje do calendário':
                th.datePickerTheme.todayForegroundColor?.resolve(<WidgetState>{}),
          };

      // S5: o azul padrão gravado pelo cliente na paleta é o azul padrão.
      final standard = textColors(SetesTheme.build(
          primary: SetesTheme.colorFromHex('#2E6DA4'), compact: true));
      expect(standard, {for (final k in standard.keys) k: SetesColors.blueText});
      // Outra cor de cliente segue como veio (UX.E3.P4).
      const teal = Color(0xFF00838F);
      final client = textColors(SetesTheme.build(primary: teal, compact: true));
      expect(client, {for (final k in client.keys) k: teal});
    });
  });

  group('componentes montados', () {
    testWidgets('W-menu: item selecionado nas duas colunas do menu',
        (tester) async {
      final failures = <String>[];
      final columns = {
        'coluna dos módulos (surfaceContainerHighest)':
            theme.colorScheme.surfaceContainerHighest,
        'coluna das telas (surfaceContainerHigh)':
            theme.colorScheme.surfaceContainerHigh,
      };
      for (final column in columns.entries) {
        await tester.pumpWidget(MaterialApp(
          theme: theme,
          home: Material(
            color: column.value,
            child: const SetesListTile(
              selected: true,
              leading: SetesIcon(Icons.apps_outlined),
              title: SetesText('Cadastros'),
            ),
          ),
        ));
        await tester.pumpAndSettle();
        _check(failures, 'texto em ${column.key}',
            _textColor(tester, 'Cadastros'), column.value, SetesContrast.text);
        _check(failures, 'ícone em ${column.key}',
            _iconColor(tester, find.byType(Icon)), column.value,
            SetesContrast.nonText);
      }
      expect(failures, isEmpty, reason: failures.join('\n'));
    });

    testWidgets('W-dialogo: botão de texto parado, com o mouse e com foco',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: const Scaffold(body: SizedBox.expand()),
      ));
      final BuildContext context = tester.element(find.byType(Scaffold));
      final failures = <String>[];

      Future<void> checkButtons(String dialog, List<String> labels) async {
        await tester.pumpAndSettle();
        final Color background = _dialogColor(tester);
        for (final label in labels) {
          final button = find.widgetWithText(TextButton, label);
          final ink = tester.widget<InkWell>(
              find.descendant(of: button, matching: find.byType(InkWell)));

          _check(failures, '$dialog, "$label" parado',
              _textColor(tester, label), background, SetesContrast.text);

          // Mouse em cima (sozinho).
          final mouse =
              await tester.createGesture(kind: PointerDeviceKind.mouse);
          await mouse.addPointer(location: Offset.zero);
          await mouse.moveTo(tester.getCenter(button));
          await tester.pumpAndSettle();
          final hovered = Color.alphaBlend(
              ink.overlayColor!.resolve(<WidgetState>{WidgetState.hovered})!,
              background);
          _check(failures, '$dialog, "$label" com o mouse',
              _textColor(tester, label), hovered, SetesContrast.text);
          await mouse.removePointer();
          await tester.pumpAndSettle();

          // Foco do teclado (sozinho).
          FocusManager.instance.highlightStrategy =
              FocusHighlightStrategy.alwaysTraditional;
          Focus.of(tester.element(find.descendant(
                  of: button, matching: find.byType(RichText))))
              .requestFocus();
          await tester.pumpAndSettle();
          final focused = Color.alphaBlend(
              ink.overlayColor!.resolve(<WidgetState>{WidgetState.focused})!,
              background);
          _check(failures, '$dialog, "$label" com foco',
              _textColor(tester, label), focused, SetesContrast.text);
          FocusManager.instance.primaryFocus?.unfocus();
          FocusManager.instance.highlightStrategy =
              FocusHighlightStrategy.automatic;
          await tester.pumpAndSettle();
        }
      }

      showSetesMessage(context,
          kind: SetesMessageKind.info, message: 'Mensagem', okLabel: 'OK');
      await checkButtons('mensagem', ['OK']);
      await tester.tap(find.widgetWithText(TextButton, 'OK'));
      await tester.pumpAndSettle();

      showSetesDecision(context,
          message: 'Pergunta',
          yesLabel: 'Sim',
          noLabel: 'Não',
          cancelLabel: 'Cancelar');
      await checkButtons('decisão', ['Cancelar', 'Não', 'Sim']);

      expect(failures, isEmpty, reason: failures.join('\n'));
    });

    testWidgets('W-botoes: elevado e contornado dentro do diálogo',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: Scaffold(
          body: Center(
            child: AlertDialog(
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SetesButton(label: 'Salvar', onPressed: () {}),
                  SetesButton(
                      label: 'Voltar',
                      kind: SetesButtonKind.secondary,
                      onPressed: () {}),
                ],
              ),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      final Color dialog = _dialogColor(tester);
      final failures = <String>[];
      for (final (type, label) in [
        (ElevatedButton, 'Salvar'),
        (OutlinedButton, 'Voltar'),
      ]) {
        final material = tester.widget<Material>(find
            .descendant(
                of: find.widgetWithText(type, label),
                matching: find.byType(Material))
            .first);
        final Color background = Color.alphaBlend(_painted(material), dialog);
        _check(failures, '"$label" ($type)', _textColor(tester, label),
            background, SetesContrast.text);
      }
      expect(failures, isEmpty, reason: failures.join('\n'));
    });

    testWidgets('W-campo-erro: o erro do campo no fundo da tela e no diálogo',
        (tester) async {
      const field = SetesTextField.custom(
        decoration: InputDecoration(labelText: 'Nome', errorText: 'Obrigatório'),
      );
      final failures = <String>[];

      await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: const Scaffold(body: Center(child: field)),
      ));
      await tester.pumpAndSettle();
      _check(failures, 'erro no fundo da tela',
          _textColor(tester, 'Obrigatório'), theme.scaffoldBackgroundColor,
          SetesContrast.text);

      await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: const Scaffold(body: Center(child: AlertDialog(content: field))),
      ));
      await tester.pumpAndSettle();
      _check(failures, 'erro no diálogo', _textColor(tester, 'Obrigatório'),
          _dialogColor(tester), SetesContrast.text);

      expect(failures, isEmpty, reason: failures.join('\n'));
    });

    testWidgets('W-campo-apoio: o texto de apoio no fundo da tela e no diálogo',
        (tester) async {
      // Campo separado do erro: com errorText, o Material não monta o apoio.
      const field = SetesTextField.custom(
        decoration: InputDecoration(labelText: 'Nome', helperText: 'Apoio'),
      );
      final failures = <String>[];

      await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: const Scaffold(body: Center(child: field)),
      ));
      await tester.pumpAndSettle();
      _check(failures, 'apoio no fundo da tela', _textColor(tester, 'Apoio'),
          theme.scaffoldBackgroundColor, SetesContrast.text);

      await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: const Scaffold(body: Center(child: AlertDialog(content: field))),
      ));
      await tester.pumpAndSettle();
      _check(failures, 'apoio no diálogo', _textColor(tester, 'Apoio'),
          _dialogColor(tester), SetesContrast.text);

      expect(failures, isEmpty, reason: failures.join('\n'));
    });

    testWidgets('W-rotulo-foco: o rótulo que sobe, com foco, no diálogo',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: const Scaffold(
          body: Center(
            child: AlertDialog(
              content: SetesTextField.custom(
                decoration: InputDecoration(labelText: 'Nome'),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      expect(tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
          isTrue);

      final failures = <String>[];
      _check(failures, 'rótulo em foco no diálogo', _textColor(tester, 'Nome'),
          _dialogColor(tester), SetesContrast.text);
      expect(failures, isEmpty, reason: failures.join('\n'));
    });

    testWidgets(
        'W-calendario: o "hoje", o ano corrente e o mês e ano do topo '
        '(Q-UX-E2P1-6)', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: const Scaffold(body: SizedBox.expand()),
      ));
      final BuildContext context = tester.element(find.byType(Scaffold));
      final failures = <String>[];
      Color dialog() => _painted(tester.widget<Material>(find
          .descendant(of: find.byType(Dialog), matching: find.byType(Material))
          .first));

      // O dia 12 é hoje e não está selecionado (o selecionado é o dia 1).
      showDatePicker(
        context: context,
        initialDate: DateTime(2026, 12, 1),
        firstDate: DateTime(2020),
        lastDate: DateTime(2030, 12, 31),
        currentDate: DateTime(2026, 12, 12),
      );
      await tester.pumpAndSettle();
      _check(failures, '"hoje" (12) no calendário', _textColor(tester, '12'),
          dialog(), SetesContrast.text);
      _check(failures, 'mês e ano do topo', _textColor(tester, 'December 2026'),
          dialog(), SetesContrast.text);
      Navigator.of(tester.element(find.text('12'))).pop();
      await tester.pumpAndSettle();

      // Na grade de anos, 2026 é o ano corrente e não está selecionado.
      showDatePicker(
        context: context,
        initialDate: DateTime(2025, 6, 1),
        firstDate: DateTime(2020),
        lastDate: DateTime(2030, 12, 31),
        currentDate: DateTime(2026, 12, 12),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('June 2025'));
      await tester.pumpAndSettle();
      _check(failures, 'ano corrente (2026) na grade', _textColor(tester, '2026'),
          dialog(), SetesContrast.text);

      expect(failures, isEmpty, reason: failures.join('\n'));
    });

    testWidgets('W-aba: o rótulo da aba selecionada', (tester) async {
      final failures = <String>[];
      final backgrounds = {
        'fundo da tela': theme.scaffoldBackgroundColor,
        'surfaceContainerHigh': theme.colorScheme.surfaceContainerHigh,
      };
      for (final background in backgrounds.entries) {
        await tester.pumpWidget(MaterialApp(
          theme: theme,
          home: Material(
            color: background.value,
            child: const DefaultTabController(
              length: 2,
              child: SetesTabBar(
                  tabs: [SetesTab(text: 'Geral'), SetesTab(text: 'Fiscal')]),
            ),
          ),
        ));
        await tester.pumpAndSettle();
        _check(failures, 'aba selecionada em ${background.key}',
            _textColor(tester, 'Geral'), background.value, SetesContrast.text);
      }
      expect(failures, isEmpty, reason: failures.join('\n'));
    });
  });
}
