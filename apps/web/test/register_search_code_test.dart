// setes-app:BASE.E7.P2 (SETES-APP#2): na lista da fábrica de cadastros o
// código do registro é texto alinhado à direita (SetesRowCode), numa coluna
// com a largura do maior código da página — nunca um círculo de tamanho fixo.

import 'dart:convert';
import 'dart:io';

// ignore: implementation_imports
import 'package:easy_localization/src/localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/translations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:setes_web/app/shared/register/register_search_page.dart';
import 'package:setes_widgets/setes_widgets.dart';

Future<void> _pump(WidgetTester tester,
        {String Function(int item)? avatarBuilder}) =>
    tester.pumpWidget(MaterialApp(
      home: RegisterSearchPage<int>(
        title: 'Pedidos',
        items: const [7, 1000779],
        rowBuilder: (i) => ['Cliente $i'],
        onFilterChanged: (_) {},
        onView: (_) {},
        avatarBuilder: avatarBuilder,
      ),
    ));

void main() {
  setUpAll(() {
    final json =
        jsonDecode(File('assets/translations/pt.json').readAsStringSync())
            as Map<String, dynamic>;
    Localization.load(const Locale('pt'), translations: Translations(json));
  });

  testWidgets(
      'os códigos 7 e 1000779 saem no SetesRowCode, na mesma largura e numa linha só, sem círculo',
      (tester) async {
    await _pump(tester, avatarBuilder: (i) => '$i');

    final codes = find.byType(SetesRowCode);
    expect(codes, findsNWidgets(2));
    for (final code in ['7', '1000779']) {
      final text = find.descendant(of: codes, matching: find.text(code));
      expect(text, findsOneWidget);
      expect(tester.widget<Text>(text).maxLines, 1);
    }
    final short = tester.getSize(codes.at(0));
    final long = tester.getSize(codes.at(1));
    expect(short.width, long.width,
        reason: 'a coluna tem a largura do maior código da página');
    expect(short.height, long.height);
    expect(find.byType(CircleAvatar), findsNothing);
  });

  testWidgets('sem avatarBuilder a linha não tem código', (tester) async {
    await _pump(tester);
    expect(find.text('Cliente 7'), findsOneWidget);
    expect(find.byType(SetesRowCode), findsNothing);
  });
}
