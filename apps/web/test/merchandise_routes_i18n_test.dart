// PROD.E2.P2.T2 (ficha `projetos/setes-app/SUBJECT/PROD/ficha-prod-e2-p2-lista-ficha-3-abas.md`, ordem item 1): a rota
// `/home/merchandise` está registrada (`interface_routes.dart` + `home_module.dart`) e as chaves de i18n do módulo existem em pt
// e en. As chaves da PESQUISA AVANÇADA vêm da API (setes-api, branch merchandise, `merchandise.repository.ts:31-41` —
// MERCHANDISE_SEARCH_CRITERIA): a lista abaixo é ESCRITA aqui de propósito (o app não lê o código da API), e os critérios
// `options` pedem as chaves `<labelKey>Options.<valor>` que o `search_criterion.dart` monta.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:setes_web/app/modules/home/interface_routes.dart';
import 'package:setes_web/app/modules/merchandise/presentation/page/merchandise_page.dart';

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

/// Todas as chaves-folha sob um nó (ex.: 'forms.merchandise' → {'tabMain', 'kindOptions.P', …}).
Set<String> _leaves(Object? node, [String prefix = '']) {
  if (node is! Map<String, dynamic>) return {prefix};
  return {
    for (final e in node.entries) ..._leaves(e.value, prefix.isEmpty ? e.key : '$prefix.${e.key}'),
  };
}

/// Os 10 critérios da API (key → tipo; domínio dos `options`).
const _apiCriteria = <String, List<String>>{
  'description': [],
  'identifier': [],
  'kind': ['P', 'M'],
  'category': [],
  'brand': [],
  'ncm': [],
  'cest': [],
  'origin': merchandiseOrigins,
  'purpose': merchandisePurposes,
  'active': [],
};

void main() {
  final langs = {'pt': _load('pt'), 'en': _load('en')};

  test('rota /home/merchandise registrada no interfaceRoutes', () {
    expect(interfaceRoutes['merchandise'], '/home/merchandise/');
  });

  test('home_module.dart monta o MerchandiseModule em /merchandise', () {
    final src = File('lib/app/modules/home/home_module.dart').readAsStringSync();
    expect(src, contains("import '../merchandise/merchandise_module.dart';"));
    expect(src, contains("ModuleRoute('/merchandise', module: MerchandiseModule())"));
  });

  test('menu.interfaces.merchandise existe em pt e en', () {
    expect(_at(langs['pt']!, 'menu.interfaces.merchandise'), 'Produtos');
    expect(_at(langs['en']!, 'menu.interfaces.merchandise'), 'Products');
  });

  test('pesquisa avançada: as 10 labelKey e as 19 chaves de opção existem em pt e en', () {
    final keys = <String>[
      for (final e in _apiCriteria.entries) ...[
        'search.merchandise.${e.key}',
        for (final v in e.value) 'search.merchandise.${e.key}Options.$v',
      ],
    ];
    expect(keys.length, 10 + 2 + 9 + 8);
    for (final lang in langs.entries) {
      for (final key in keys) {
        expect(_at(lang.value, key), isA<String>(), reason: '${lang.key}: $key');
      }
    }
  });

  test('toda chave literal do módulo (forms.merchandise.*, forms.taxRules.origin/purpose) existe em pt e en', () {
    final dir = Directory('lib/app/modules/merchandise');
    final used = <String>{};
    final literal = RegExp(r"'((?:forms\.merchandise|search\.merchandise|lookup|register)\.[A-Za-z0-9_.]+)'");
    for (final f in dir.listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      used.addAll(literal.allMatches(f.readAsStringSync()).map((m) => m.group(1)!));
    }
    // chaves montadas no código (`'forms.taxRules.origin$code'`) — o domínio é o da API
    used.addAll([for (final c in merchandiseOrigins) 'forms.taxRules.origin$c']);
    used.addAll([for (final c in merchandisePurposes) 'forms.taxRules.purpose$c']);
    expect(used.where((k) => k.startsWith('forms.merchandise.')).length, greaterThan(30));
    for (final lang in langs.entries) {
      for (final key in used) {
        expect(_at(lang.value, key), isA<String>(), reason: '${lang.key}: $key');
      }
    }
  });

  test('forms.merchandise e search.merchandise têm o MESMO conjunto de chaves em pt e en', () {
    for (final node in ['forms.merchandise', 'search.merchandise']) {
      expect(_leaves(_at(langs['pt']!, node)), _leaves(_at(langs['en']!, node)), reason: node);
    }
  });

  test('selo da aba Fiscal diz "passível", nunca "tem ST" (RF-NFE-08; decisão do Valdo 2026-11-20)', () {
    expect(_at(langs['pt']!, 'forms.merchandise.stSeal'), 'Passível de ST (CEST informado)');
  });
}
