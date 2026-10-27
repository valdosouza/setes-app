// Seção TIPO / ATIVO / PAREAMENTO do formulário de Terminal (módulo terminals —
// frente tb_terminal, onda 0): servidor local × PDV escolhido por radio (D-TM9),
// ativo por switch, pareamento SÓ LEITURA ("Pareado em …" / "Livre" — D-TM11);
// terminal pareado não troca de tipo (A-TM3) e a tela avisa que inativar o
// servidor local é o ato de encerrar a transição (D-TM10).
import 'dart:convert';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
// Carga direta das traduções no teste (sem o widget EasyLocalization).
// ignore: implementation_imports
import 'package:easy_localization/src/localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/translations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:setes_web/app/modules/terminals/presentation/widget/terminal_details_section.dart';

void loadPt() {
  final json = jsonDecode(File('assets/translations/pt.json').readAsStringSync()) as Map<String, dynamic>;
  Localization.load(const Locale('pt'), translations: Translations(json));
}

Widget host(Widget child) => MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: Padding(padding: const EdgeInsets.all(16), child: child))),
    );

void main() {
  setUpAll(loadPt);

  testWidgets('PDV livre: radios dos dois tipos, switch ativo, "Livre"; escolher Servidor local e desligar o ativo disparam os callbacks',
      (tester) async {
    final kinds = <String>[];
    final actives = <bool>[];
    await tester.pumpWidget(host(TerminalDetailsSection(
      kind: 'P', active: true, paired: false,
      onKindChanged: kinds.add, onActiveChanged: actives.add,
    )));

    expect(find.text('forms.terminal.kindLocalServer'.tr()), findsOneWidget);
    expect(find.text('forms.terminal.kindPdv'.tr()), findsOneWidget);
    expect(find.text('forms.terminal.free'.tr()), findsOneWidget);
    expect(find.text('forms.terminal.kindHelp'.tr()), findsOneWidget);
    expect(find.byType(Switch), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);

    await tester.tap(find.text('forms.terminal.kindLocalServer'.tr()));
    await tester.pump();
    expect(kinds, ['L']);

    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect(actives, [false]);
  });

  testWidgets('Servidor local PAREADO: "Pareado em", tipo travado (tocar PDV não muda) e o aviso de que inativar é o ato',
      (tester) async {
    final kinds = <String>[];
    await tester.pumpWidget(host(TerminalDetailsSection(
      kind: 'L', active: true, paired: true, pairedAtLabel: '21/10/2026 09:00',
      onKindChanged: kinds.add, onActiveChanged: (_) {},
    )));

    expect(find.text('forms.terminal.pairedAt'.tr(args: ['21/10/2026 09:00'])), findsOneWidget);
    expect(find.text('forms.terminal.kindLocked'.tr()), findsOneWidget);
    expect(find.text('forms.terminal.activeLocalServerHint'.tr()), findsOneWidget);
    expect(find.text('forms.terminal.free'.tr()), findsNothing);

    await tester.tap(find.text('forms.terminal.kindPdv'.tr()), warnIfMissed: false);
    await tester.pump();
    expect(kinds, isEmpty);
  });

  test('as chaves usadas existem no pt.json (nenhuma cai no fallback da própria chave)', () {
    for (final key in [
      'forms.terminal.kind', 'forms.terminal.kindLocalServer', 'forms.terminal.kindPdv', 'forms.terminal.kindHelp',
      'forms.terminal.kindLocked', 'forms.terminal.active', 'forms.terminal.activeLocalServerHint', 'forms.terminal.pairing',
      'forms.terminal.pairedAt', 'forms.terminal.free', 'forms.terminal.webBanner', 'forms.terminal.code',
      'forms.terminal.description', 'forms.terminal.paired', 'forms.terminal.notPaired', 'forms.terminal.inactive',
      'menu.interfaces.terminals', 'search.terminals.description', 'search.terminals.kind', 'search.terminals.active',
      'search.terminals.paired',
    ]) {
      expect(key.tr(), isNot(key), reason: 'chave $key sem tradução');
    }
  });
}
