import 'dart:convert';
import 'dart:io';

import 'package:core/core.dart';
// Carga direta das traduções no teste (sem o widget EasyLocalization) —
// mesmo recurso do invoice_sequence_page_test e do adversarial_r11_gate_test.
// ignore: implementation_imports
import 'package:easy_localization/src/localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/translations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// setes-app:CONV.E1.P3 mudança 1: o perfil do vínculo tem texto em pt e en
/// (`auth.profile.*`), e um valor fora dos três do contrato não aparece.
Map<String, dynamic> _load(String lang) =>
    jsonDecode(File('assets/translations/$lang.json').readAsStringSync()) as Map<String, dynamic>;

void main() {
  final pt = _load('pt');
  final en = _load('en');

  tearDown(() => Localization.load(const Locale('pt'), translations: Translations(pt)));

  test('em pt, cada perfil do contrato tem o seu texto', () {
    Localization.load(const Locale('pt'), translations: Translations(pt));
    expect(profileLabel('super'), 'Super');
    expect(profileLabel('admin'), 'Administrador');
    expect(profileLabel('user'), 'Usuário');
  });

  test('em en, cada perfil do contrato tem o seu texto', () {
    Localization.load(const Locale('en'), translations: Translations(en));
    expect(profileLabel('super'), 'Super');
    expect(profileLabel('admin'), 'Administrator');
    expect(profileLabel('user'), 'User');
  });

  test('perfil fora do contrato, vazio ou ausente não aparece', () {
    Localization.load(const Locale('pt'), translations: Translations(pt));
    expect(profileLabel('regular'), isEmpty);
    expect(profileLabel('Admin'), isEmpty);
    expect(profileLabel(''), isEmpty);
    expect(profileLabel(null), isEmpty);
  });
}
