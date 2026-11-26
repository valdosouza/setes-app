// SetesDropdown em formulário (setes-app:PROD.E3 — campo "Origem dos
// cadastros"): [enabled] false trava a escolha; [validator], [focusNode] e
// [fieldKey] ligam o campo à marca/foco da pendência. Quem não passa os
// parâmetros novos segue como antes.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:setes_widgets/setes_widgets.dart';

void main() {
  Widget wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

  testWidgets('padrão: habilitado, abre a lista e propaga a escolha', (tester) async {
    String? chosen;
    await tester.pumpWidget(wrap(SetesDropdown<String>(
      label: 'Origem',
      items: const ['W', 'D'],
      itemLabel: (v) => v == 'W' ? 'Web' : 'ERP Desktop',
      onChanged: (v) => chosen = v,
    )));
    await tester.tap(find.byType(SetesDropdown<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ERP Desktop').last);
    await tester.pumpAndSettle();
    expect(chosen, 'D');
  });

  testWidgets('enabled: false mostra o valor, não abre a lista e não chama onChanged', (tester) async {
    var calls = 0;
    await tester.pumpWidget(wrap(SetesDropdown<String>(
      label: 'Origem',
      value: 'W',
      items: const ['W', 'D'],
      itemLabel: (v) => v == 'W' ? 'Web' : 'ERP Desktop',
      enabled: false,
      onChanged: (_) => calls++,
    )));
    expect(find.text('Web'), findsOneWidget);
    await tester.tap(find.byType(SetesDropdown<String>), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('ERP Desktop'), findsNothing);
    expect(calls, 0);
  });

  testWidgets('validator + fieldKey: validar marca o erro só neste campo', (tester) async {
    final fieldKey = GlobalKey<FormFieldState<String>>();
    await tester.pumpWidget(wrap(SetesDropdown<String>(
      label: 'Origem',
      items: const ['W', 'D'],
      fieldKey: fieldKey,
      validator: (v) => v == null ? 'Obrigatório' : null,
      onChanged: (_) {},
    )));
    expect(find.text('Obrigatório'), findsNothing);
    expect(fieldKey.currentState!.validate(), isFalse);
    await tester.pump();
    expect(find.text('Obrigatório'), findsOneWidget);
  });

  testWidgets('a marca da pendência some quando o usuário escolhe um valor', (tester) async {
    final fieldKey = GlobalKey<FormFieldState<String>>();
    await tester.pumpWidget(wrap(SetesDropdown<String>(
      label: 'Origem',
      items: const ['W', 'D'],
      itemLabel: (v) => v == 'W' ? 'Web' : 'ERP Desktop',
      fieldKey: fieldKey,
      validator: (v) => v == null ? 'Obrigatório' : null,
      onChanged: (_) {},
    )));
    fieldKey.currentState!.validate();
    await tester.pump();
    expect(find.text('Obrigatório'), findsOneWidget);

    await tester.tap(find.byType(SetesDropdown<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Web').last);
    await tester.pumpAndSettle();
    expect(find.text('Obrigatório'), findsNothing);
  });

  testWidgets('focusNode: o foco programático chega ao campo', (tester) async {
    final focusNode = FocusNode();
    addTearDown(focusNode.dispose);
    await tester.pumpWidget(wrap(SetesDropdown<String>(
      label: 'Origem',
      items: const ['W', 'D'],
      focusNode: focusNode,
      onChanged: (_) {},
    )));
    focusNode.requestFocus();
    await tester.pump();
    expect(focusNode.hasFocus, isTrue);
  });
}
