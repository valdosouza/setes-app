// setes-app:CONV.E1.P1 (Vault: projetos/setes-app/SUBJECT/AUTH/ficha-conv-e1-p1-cadastro-existente.md §6, mudança 3; D-UC24): a
// `RegisterFormPage` ganha o `submit()` público, para um botão da página (o "Continuar" da inclusão de usuário) salvar quando o ✓ da
// barra está fora (`canSave: false`). Faz o mesmo que o ✓: valida um campo por vez e chama o `onSave`; respeita o mesmo privilégio
// do ✓ (CrudPrivileges sobre CurrentInterface — molde de `crud_privileges_test.dart`).

import 'dart:convert';
import 'dart:io';

import 'package:core/core.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/translations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:setes_validators/setes_validators.dart';
import 'package:setes_web/app/shared/register/register_form_page.dart';
import 'package:setes_web/app/shared/session/current_interface.dart';

final _key = GlobalKey<RegisterFormPageState>();

Future<List<Map<String, String>>> _pump(WidgetTester tester) async {
  final saved = <Map<String, String>>[];
  await tester.pumpWidget(MaterialApp(
    home: RegisterFormPage(
      key: _key,
      title: 'Usuário',
      fields: [
        RegisterField(name: 'email', label: 'E-mail', validator: SetesValidators.required()),
      ],
      onSave: saved.add,
      onCancel: () {},
      creating: true,
      canSave: false,
    ),
  ));
  await tester.pumpAndSettle();
  return saved;
}

void main() {
  setUpAll(() {
    final json = jsonDecode(File('assets/translations/pt.json').readAsStringSync()) as Map<String, dynamic>;
    Localization.load(const Locale('pt'), translations: Translations(json));
  });
  tearDown(CurrentInterface.reset);

  testWidgets('campo obrigatório vazio: o submit() mostra a pendência e não chama o onSave', (tester) async {
    final saved = await _pump(tester);
    _key.currentState!.submit();
    await tester.pumpAndSettle();
    expect(saved, isEmpty);
    expect(find.byType(Dialog), findsOneWidget, reason: 'a pendência vai à ponte, como no ✓');
  });

  testWidgets('campo preenchido: o submit() chama o onSave com os valores, mesmo com o ✓ fora (canSave: false)', (tester) async {
    final saved = await _pump(tester);
    await tester.enterText(find.byType(TextFormField), 'ana@x.com');
    _key.currentState!.submit();
    await tester.pumpAndSettle();
    expect(saved, [
      {'email': 'ana@x.com'},
    ]);
  });

  testWidgets('sem o privilégio de salvar (INSERIR), o submit() não chama o onSave', (tester) async {
    CurrentInterface.value = const MenuInterface(id: 9, description: 'Usuários', i18nKey: 'users', privileges: ['VISUALIZAR']);
    final saved = await _pump(tester);
    await tester.enterText(find.byType(TextFormField), 'ana@x.com');
    _key.currentState!.submit();
    await tester.pumpAndSettle();
    expect(saved, isEmpty);
  });
}
