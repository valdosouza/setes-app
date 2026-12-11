// setes-app:NFE.E1.P3 mudança 3 (T1): a rota `/home/invoice-sequence-control` está registrada (`interface_routes.dart` +
// `home_module.dart`), o nome da tela existe no menu em pt e en, e as chaves `forms.invoiceSequence.*` são as mesmas nos dois
// idiomas — inclusive as que a régua da inutilização (`void_notice.dart`) e as situações montam por nome.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:setes_web/app/modules/home/interface_routes.dart';
import 'package:setes_web/app/modules/invoice_sequence_control/presentation/bloc/void_notice.dart';

Map<String, dynamic> _load(String lang) =>
    jsonDecode(File('assets/translations/$lang.json').readAsStringSync()) as Map<String, dynamic>;

/// Valor da chave pontilhada (ou null).
Object? _at(Map<String, dynamic> json, String key) {
  Object? node = json;
  for (final part in key.split('.')) {
    if (node is! Map<String, dynamic> || !node.containsKey(part)) return null;
    node = node[part];
  }
  return node;
}

/// Todas as chaves-folha sob um nó.
Set<String> _leaves(Object? node, [String prefix = '']) {
  if (node is! Map<String, dynamic>) return {prefix};
  return {
    for (final e in node.entries) ..._leaves(e.value, prefix.isEmpty ? e.key : '$prefix.${e.key}'),
  };
}

void main() {
  final langs = {'pt': _load('pt'), 'en': _load('en')};

  test('rota /home/invoice-sequence-control registrada no interfaceRoutes', () {
    expect(interfaceRoutes['invoice-sequence-control'], '/home/invoice-sequence-control/');
  });

  test('home_module.dart monta o InvoiceSequenceControlModule em /invoice-sequence-control', () {
    final src = File('lib/app/modules/home/home_module.dart').readAsStringSync();
    expect(src, contains("import '../invoice_sequence_control/invoice_sequence_control_module.dart';"));
    expect(src, contains("ModuleRoute('/invoice-sequence-control', module: InvoiceSequenceControlModule())"));
  });

  test('menu.interfaces.invoice-sequence-control existe em pt e en', () {
    expect(_at(langs['pt']!, 'menu.interfaces.invoice-sequence-control'), 'Controle de Sequência de Notas');
    expect(_at(langs['en']!, 'menu.interfaces.invoice-sequence-control'), 'Invoice Sequence Control');
  });

  test('forms.invoiceSequence tem as mesmas chaves em pt e en, todas com texto', () {
    final pt = _leaves(_at(langs['pt']!, 'forms.invoiceSequence'));
    final en = _leaves(_at(langs['en']!, 'forms.invoiceSequence'));
    expect(pt, isNotEmpty);
    expect(pt.difference(en), isEmpty, reason: 'só em pt');
    expect(en.difference(pt), isEmpty, reason: 'só em en');
    for (final lang in langs.keys) {
      for (final leaf in pt) {
        final v = _at(langs[lang]!, 'forms.invoiceSequence.$leaf');
        expect(v is String && v.isNotEmpty, isTrue, reason: '$lang: forms.invoiceSequence.$leaf');
      }
    }
  });

  test('cada linha da régua e cada situação tem a sua chave', () {
    final keys = [
      for (final k in VoidNoticeKind.values) VoidNotice(k).key,
      for (final s in ['authorized', 'cancelled', 'denied', 'voided', 'inUse', 'missing'])
        'forms.invoiceSequence.situations.$s',
      for (final e in ['serie', 'environment', 'number', 'order', 'range']) 'forms.invoiceSequence.errors.$e',
      for (final a in ['notEnabled', 'emitterUnavailable', 'otherEnvironment']) 'forms.invoiceSequence.availability.$a',
    ];
    for (final lang in langs.keys) {
      for (final key in keys) {
        expect(_at(langs[lang]!, key), isA<String>(), reason: '$lang: $key');
      }
    }
  });
}
