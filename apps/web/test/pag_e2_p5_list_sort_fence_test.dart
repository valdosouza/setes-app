// CERCA da ordenação (setes-app:PAG.E2.P5.T1, `SETES-APP#55`): toda tela de lista paginada nasce com o "Ordenar por" e com o
// `ListRequest`. Na fábrica `RegisterSearchPage` os parâmetros da ordem são opcionais: sem este teste, a tela que esquece não avisa.
//
// O teste lê as fontes de `lib/`, sem os comentários, e falha com arquivo, linha e o que falta:
//   R1 `RegisterSearchPage(` ou `ListFilterBar(` sem `sort`, `sortOptions` e `onSortChanged`, ou com um deles vazio;
//   R2 arquivo com `RegisterPagingBar(` e menos barras de filtro que ordenam do que barras de página;
//   R3 método de datasource que devolve `PagedResult` sem receber o `ListRequest`, ou que o recebe sem usar o `toQueryParams()`;
//   R4 `page=` ou `pageSize=` escrito à mão num texto, ou `'page':` num mapa, em vez do `ListRequest.toQueryParams()`;
//   R5 módulo em que alguma lista que ordena não lê (`sortOf`) e grava (`saveSort`) a sua chave de `ListSortKeys`, ou chave de dois módulos;
//   R6 chave de `ListSortKeys` fora de `values`, sem uso, ou sem os rótulos `sort.<lista>` iguais em pt e en;
//   R7 módulo com mais pedidos de lista (`ListRequest` → `PagedResult`) do que listas que ordenam: paginação feita à mão.
//
// Reprovou a sua tela? A receita está na skill `criar-formulario-cadastro.md` ("ORDENAÇÃO OBRIGATÓRIA em tela nova"). Só entra em
// [_exceptions] o que NÃO é tela de lista paginada, com o motivo.
//
// O que ela NÃO vê: se a API oferece os campos, se o bloc se comporta bem, e a lista que não devolve `PagedResult`. Isso é do teste de comportamento que cada tela nova ganha
// (`pag_e2_p2_register_sort_test.dart` e os irmãos dele).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Um uso fora da regra que é aceito: quantas vezes e por quê. Exceção que sumiu ou mudou de quantidade também reprova.
class _Exception {
  const _Exception(this.count, this.reason);
  final int count;
  final String reason;
}

const _lookup = 'lista de apoio: pede até 100 linhas de uma vez, sem barra de página';

const _exceptions = <String, _Exception>{
  'lib/app/modules/settlements/presentation/page/settlement_page.dart R1':
      _Exception(1, 'a barra de filtro enquanto nenhuma das duas listas carregou: ainda não há lista para ordenar'),
  'lib/app/modules/service_orders/data/datasource/service_order_nfse_datasource.dart R3':
      _Exception(2, 'a fila de pendências fiscais do lote da OS, lida inteira pelo app; não é tela de lista'),
  'lib/app/modules/service_orders/data/datasource/service_order_nfse_datasource.dart R4':
      _Exception(1, 'a mesma fila de pendências fiscais'),
  'lib/app/modules/cashier/data/datasource/cashier_datasource.dart R4': _Exception(1, _lookup),
  'lib/app/modules/contracts/data/datasource/contract_datasource.dart R4': _Exception(1, _lookup),
  'lib/app/modules/interfaces/data/datasource/interface_datasource.dart R4':
      _Exception(1, 'as caixas de marcar dos privilégios da tela, pedidas de uma vez'),
  'lib/app/modules/order_returns/data/datasource/order_return_datasource.dart R4':
      _Exception(1, 'lista de apoio: as 50 primeiras notas que podem ser devolvidas'),
  'lib/app/shared/lookup/datasource/city_lookup_datasource.dart R4': _Exception(1, _lookup),
  'lib/app/shared/lookup/datasource/country_lookup_datasource.dart R4': _Exception(1, _lookup),
  'lib/app/shared/lookup/datasource/state_lookup_datasource.dart R4': _Exception(1, _lookup),
};

/// A fábrica: recebe a ordem da tela e a repassa. Não é tela.
const _factory = 'lib/app/shared/register/';

class ListSortHit {
  const ListSortHit(this.file, this.line, this.rule, this.what);
  final String file;
  final int line;
  final String rule;
  final String what;
  String get key => '$file $rule';
  @override
  String toString() => '$file:$line · $rule · $what';
}

/// A fonte com os comentários em branco ([code]) e também com os textos em branco ([bare]), nas mesmas posições.
class _Source {
  _Source(String source) {
    final code = source.split(''), bare = source.split('');
    void blank(List<String> out, int i) {
      if (source[i] != '\n') out[i] = ' ';
    }

    // Pilha dos textos abertos; `null` = código dentro de um `${…}`, com a profundidade das chaves ao lado.
    final stack = <({String quote, bool raw})?>[];
    final depth = <int>[];
    var i = 0;
    while (i < source.length) {
      final text = stack.isEmpty ? null : stack.last;
      if (text != null) {
        if (source.startsWith(text.quote, i)) {
          for (var k = 0; k < text.quote.length; k++) {
            blank(bare, i + k);
          }
          i += text.quote.length;
          stack.removeLast();
          continue;
        }
        if (!text.raw && source[i] == r'\' && i + 1 < source.length) {
          blank(bare, i);
          blank(bare, i + 1);
          i += 2;
          continue;
        }
        if (!text.raw && source.startsWith(r'${', i)) {
          blank(bare, i);
          blank(bare, i + 1);
          stack.add(null);
          depth.add(1);
          i += 2;
          continue;
        }
        blank(bare, i++);
        continue;
      }
      if (source.startsWith('//', i)) {
        while (i < source.length && source[i] != '\n') {
          blank(code, i);
          blank(bare, i++);
        }
        continue;
      }
      if (source.startsWith('/*', i)) {
        final end = source.indexOf('*/', i + 2);
        final stop = end < 0 ? source.length : end + 2;
        while (i < stop) {
          blank(code, i);
          blank(bare, i++);
        }
        continue;
      }
      if (source[i] == "'" || source[i] == '"') {
        final q = source[i];
        final quote = source.startsWith(q * 3, i) ? q * 3 : q;
        final raw = i > 0 && source[i - 1] == 'r' && (i < 2 || !RegExp(r'\w').hasMatch(source[i - 2]));
        stack.add((quote: quote, raw: raw));
        for (var k = 0; k < quote.length; k++) {
          blank(bare, i + k);
        }
        i += quote.length;
        continue;
      }
      if (depth.isNotEmpty) {
        if (source[i] == '{') depth.last++;
        if (source[i] == '}' && --depth.last == 0) {
          depth.removeLast();
          stack.removeLast();
          blank(bare, i++);
          continue;
        }
      }
      i++;
    }
    this.code = code.join();
    this.bare = bare.join();
  }

  late final String code;
  late final String bare;

  int lineAt(int at) => '\n'.allMatches(code.substring(0, at)).length + 1;

  /// O que está entre o parêntese em [open] e o par dele, partido nas vírgulas de fora.
  List<String> argumentsAt(int open) {
    final parts = <String>[];
    var level = 0, start = open + 1;
    for (var i = open; i < bare.length; i++) {
      final c = bare[i];
      if ('([{'.contains(c)) level++;
      if (')]}'.contains(c) && --level == 0) {
        parts.add(bare.substring(start, i).trim());
        break;
      }
      if (c == ',' && level == 1) {
        parts.add(bare.substring(start, i).trim());
        start = i + 1;
      }
    }
    return parts.where((p) => p.isNotEmpty).toList();
  }

  Map<String, String> namedArgumentsAt(int open) => {
        for (final p in argumentsAt(open))
          if (RegExp(r'^(\w+)\s*:(?!:)').firstMatch(p) case final m?) m.group(1)!: p.substring(m.end).trim(),
      };
}

/// Chamada do construtor, com ou sem o tipo da linha (`X<A>(`, `X<Map<String, B>>(`).
RegExp _callOf(String names) => RegExp('(?<![\\w.\$])(?:$names)\\s*(?:<[^()]*?>)?\\s*\\((?!\\s*\\{)');

final _ordered = _callOf('RegisterSearchPage|ListFilterBar');
final _pagingBar = _callOf('RegisterPagingBar');
final _filterBar = _callOf('ListFilterBar');
final _pagedMethod = RegExp(r'PagedResult<[^;=(){}]*>>?\s+(\w+)\s*(\()');
final _handPaging = RegExp(r"""\b(?:page|pageSize)=|['"](?:page|pageSize)['"]\s*:""");
final _empty = RegExp(r'^(?:null|(?:const\s*)?(?:<\w+>\s*)?\[\s*\]|\([\w\s?]*\)\s*\{\s*\})$');
final _read = RegExp(r'\bsortOf\(\s*ListSortKeys\.(\w+)');
final _write = RegExp(r'\bsaveSort\(\s*ListSortKeys\.(\w+)');

/// O que falta na chamada para a lista ordenar; vazio = ordena.
List<String> _missingSort(_Source s, Match call) {
  final args = s.namedArgumentsAt(call.end - 1);
  return [
    for (final name in const ['sort', 'sortOptions', 'onSortChanged'])
      if (!args.containsKey(name) || _empty.hasMatch(args[name]!)) name,
  ];
}

/// R1 a R5 e R7 sobre as fontes (caminho com `/` → conteúdo).
List<ListSortHit> listSortHitsIn(Map<String, String> sources) {
  final hits = <ListSortHit>[];
  final lists = <String, int>{}; // módulo → listas que ordenam
  final requests = <String, Set<String>>{}; // módulo → métodos que pedem uma lista paginada
  final reads = <String, Set<String>>{}, writes = <String, Set<String>>{};
  for (final MapEntry(key: file, value: text) in sources.entries) {
    final s = _Source(text);
    final module = RegExp(r'^lib/app/modules/\w+/').stringMatch(file);
    void hit(int at, String rule, String what) => hits.add(ListSortHit(file, s.lineAt(at), rule, what));

    if (!file.startsWith(_factory)) {
      for (final m in _ordered.allMatches(s.bare)) {
        final missing = _missingSort(s, m);
        if (missing.isNotEmpty) {
          hit(m.start, 'R1', 'lista sem o "Ordenar por": falta ${missing.join(', ')}');
        } else if (module != null) {
          lists[module] = (lists[module] ?? 0) + 1;
        }
      }
      final bars = _pagingBar.allMatches(s.bare).toList();
      final sorted = _filterBar.allMatches(s.bare).where((m) => _missingSort(s, m).isEmpty).length;
      if (bars.length > sorted) {
        hit(bars.last.start, 'R2', '${bars.length} barra(s) de página para $sorted "ListFilterBar" que ordena(m)');
      }
    }
    for (final m in _pagedMethod.allMatches(s.bare)) {
      if (!file.contains('/datasource/')) continue;
      final takesRequest = s.argumentsAt(m.end - 1).any((a) => RegExp(r'\bListRequest\s+\w+').hasMatch(a));
      if (!takesRequest) {
        hit(m.start, 'R3', '${m.group(1)}() devolve PagedResult sem receber o ListRequest');
      } else {
        if (module != null) (requests[module] ??= {}).add(m.group(1)!);
        if (!s.bare.contains('.toQueryParams()')) hit(m.start, 'R3', '${m.group(1)}() não usa o ListRequest.toQueryParams()');
      }
    }
    // Só dentro de texto: o que sumiu de `bare` e ficou em `code`. Um alarme por linha e por parâmetro do mesmo pedido.
    var last = -1000;
    for (final m in _handPaging.allMatches(s.code)) {
      if (!const ['', ':'].contains(s.bare.substring(m.start, m.end).trim())) continue;
      if (m.start - last > 80) hit(m.start, 'R4', '"${m.group(0)}" escrito à mão: use ListRequest.toQueryParams()');
      last = m.start;
    }
    if (module != null) {
      (reads[module] ??= {}).addAll(_read.allMatches(s.bare).map((m) => m.group(1)!));
      (writes[module] ??= {}).addAll(_write.allMatches(s.bare).map((m) => m.group(1)!));
    }
  }
  lists.forEach((module, count) {
    final kept = reads[module]!.intersection(writes[module]!);
    if (kept.length < count) {
      hits.add(ListSortHit(module, 1, 'R5', '$count lista(s) e ${kept.length} chave(s) de ListSortKeys lida(s) com sortOf e gravada(s) com saveSort'));
    }
  });
  requests.forEach((module, methods) {
    final ordered = lists[module] ?? 0;
    if (methods.length > ordered) {
      hits.add(ListSortHit(module, 1, 'R7', 'pede ${methods.length} lista(s) paginada(s) (${methods.join(', ')}) e ordena $ordered'));
    }
  });
  final owners = <String, Set<String>>{};
  writes.forEach((module, keys) {
    for (final k in keys) {
      (owners[k] ??= {}).add(module);
    }
  });
  owners.forEach((key, modules) {
    if (modules.length > 1) hits.add(ListSortHit(modules.last, 1, 'R5', 'ListSortKeys.$key já é de ${modules.first}'));
  });
  return hits;
}

/// R6: [keys] é a fonte de `ListSortKeys`; [used], os nomes lidos e gravados no app; [pt] e [en], os blocos `sort`.
List<String> sortKeyHits(String keys, Set<String> used, Map<String, dynamic> pt, Map<String, dynamic> en) {
  final s = _Source(keys);
  final body = s.code.substring(s.code.indexOf('class ListSortKeys'), s.code.indexOf('class ListSortPreference'));
  final declared = {
    for (final m in RegExp(r"static const (\w+) = '([^']+)'").allMatches(body)) m.group(1)!: m.group(2)!,
  };
  final values = body.substring(body.indexOf('values = [')).split(RegExp(r'[\s,\[\];}]+')).toSet();
  return [
    for (final MapEntry(key: name, value: list) in declared.entries) ...[
      if (!values.contains(name)) '$name: fora de ListSortKeys.values',
      if (!used.contains(name)) '$name: nenhuma lista lê e grava esta chave',
      if (pt[list] is! Map || (pt[list] as Map).isEmpty) '$name: sem os rótulos sort.$list em pt.json',
      if (pt[list] is Map && en[list] is Map && !_sameKeys(pt[list] as Map, en[list] as Map))
        '$name: sort.$list tem campos diferentes em pt.json e en.json',
      if (en[list] is! Map || (en[list] as Map).isEmpty) '$name: sem os rótulos sort.$list em en.json',
    ],
    for (final list in {...pt.keys, ...en.keys})
      if (!declared.containsValue(list)) 'sort.$list: rótulos de uma lista que não está em ListSortKeys',
  ];
}

bool _sameKeys(Map a, Map b) => a.length == b.length && a.keys.every(b.containsKey);

Map<String, String> _libSources() {
  final dir = Directory('lib');
  expect(dir.existsSync(), isTrue, reason: 'rode de apps/web');
  return {
    for (final f in dir.listSync(recursive: true).whereType<File>())
      if (f.path.endsWith('.dart')) f.path.replaceAll(r'\', '/'): f.readAsStringSync(),
  };
}

Map<String, dynamic> _sortLabels(String lang) =>
    (jsonDecode(File('assets/translations/$lang.json').readAsStringSync()) as Map<String, dynamic>)['sort']
        as Map<String, dynamic>;

/// As regras acusadas numa fonte de exemplo.
List<String> _rules(Map<String, String> sources) => listSortHitsIn(sources).map((h) => h.rule).toList();

const _page = 'lib/app/modules/holidays/presentation/page/holiday_page.dart';
const _bloc = 'lib/app/modules/holidays/presentation/bloc/holiday_bloc.dart';
const _datasource = 'lib/app/modules/holidays/data/datasource/holiday_datasource.dart';
const _sortArgs = 'sort: state.request.sort, sortOptions: state.sortOptions, onSortChanged: (s) => _bloc.add(X(s))';
const _goodBloc = 'final a = pref.sortOf(ListSortKeys.holidays); void b() => pref.saveSort(ListSortKeys.holidays, s);';
const _goodPage = 'final w = RegisterSearchPage<Holiday>(items: const [], $_sortArgs);';
const _goodDatasource = 'Future<PagedResult<Holiday>> getList(ListRequest request) => go(request.toQueryParams());';

void main() {
  test('toda lista paginada do app tem o ListRequest e o "Ordenar por", ou é exceção com motivo', () {
    final sources = _libSources();
    final found = <String, List<ListSortHit>>{};
    for (final h in listSortHitsIn(sources)) {
      (found[h.key] ??= []).add(h);
    }
    final problems = <String>[
      for (final MapEntry(:key, value: hits) in found.entries)
        if (hits.length != (_exceptions[key]?.count ?? 0)) ...hits.map((h) => '$h'),
      for (final MapEntry(:key, value: e) in _exceptions.entries) ...[
        if (e.reason.trim().isEmpty) '$key: exceção sem motivo',
        if (!found.containsKey(key)) '$key: a exceção não existe mais, tire-a daqui',
      ],
    ];
    expect(problems, isEmpty, reason: problems.join('\n'));
  });

  test('a cerca enxerga as listas que existem: uma chave por lista', () {
    final all = _libSources();
    final keys = File('../../packages/core/lib/src/preference/domain/list_sort_preference.dart').readAsStringSync();
    final bare = [for (final text in all.values) _Source(text).bare];
    final read = {for (final b in bare) ..._read.allMatches(b).map((m) => m.group(1)!)};
    final written = {for (final b in bare) ..._write.allMatches(b).map((m) => m.group(1)!)};
    final problems = sortKeyHits(keys, read.intersection(written), _sortLabels('pt'), _sortLabels('en'));
    expect(problems, isEmpty, reason: problems.join('\n'));

    var lists = 0;
    all.forEach((file, text) {
      if (file.startsWith(_factory)) return;
      final s = _Source(text);
      lists += _ordered.allMatches(s.bare).where((m) => _missingSort(s, m).isEmpty).length;
    });
    expect(lists, read.length, reason: 'cada lista que ordena tem a sua chave');
    expect(lists, greaterThanOrEqualTo(36), reason: 'a cerca parou de enxergar listas que existiam em 2027-01-01');
  });

  group('a cerca reprova', () {
    test('e deixa passar a tela certa', () {
      expect(_rules({_page: _goodPage, _bloc: _goodBloc, _datasource: _goodDatasource}), isEmpty);
    });

    test('R1: a tela da fábrica sem um dos três, com ele vazio ou só num comentário', () {
      for (final bad in [
        'RegisterSearchPage<Holiday>(items: const [])',
        'RegisterSearchPage(items: const [])',
        'RegisterSearchPage<Map<String, Holiday>>(items: const [])',
        'RegisterSearchPage<Holiday>(${_sortArgs.replaceFirst('sort: state.request.sort, ', '')})',
        'RegisterSearchPage<Holiday>(${_sortArgs.replaceFirst('state.sortOptions', 'const []')})',
        'RegisterSearchPage<Holiday>(${_sortArgs.replaceFirst('state.sortOptions', 'const <ListSortOption>[]')})',
        'RegisterSearchPage<Holiday>(sort: null, sortOptions: state.sortOptions, onSortChanged: null)',
        'RegisterSearchPage<Holiday>(sort: s, sortOptions: o, onSortChanged: (_) {})',
        'RegisterSearchPage<Holiday>(items: const [], /* $_sortArgs */)',
        'RegisterSearchPage<Holiday>(items: const [],\n// $_sortArgs\n)',
        "RegisterSearchPage<Holiday>(title: '$_sortArgs')",
        'RegisterSearchPage<Holiday>(banner: Other($_sortArgs))',
      ]) {
        expect(_rules({_page: 'final w = $bad;', _bloc: _goodBloc}), ['R1'], reason: bad);
      }
    });

    test('R1 e R2: a tela de processo que pagina e não ordena', () {
      expect(_rules({_page: 'final w = [RegisterPagingBar(page: 1)];'}), ['R2']);
      expect(_rules({_page: 'final w = [ListFilterBar(filter: f), RegisterPagingBar(page: 1)];'}), ['R1', 'R2']);
      expect(_rules({_page: 'final w = [ListFilterBar(filter: f, $_sortArgs), RegisterPagingBar(page: 1)];', _bloc: _goodBloc}), isEmpty);
    });

    test('R3: o datasource com parâmetros soltos', () {
      expect(_rules({_datasource: 'Future<PagedResult<Holiday>> getList(String filter, {int page = 1, int? pageSize});'}), ['R3']);
      expect(_rules({_page: _goodPage, _bloc: _goodBloc, _datasource: 'Future<PagedResult<Holiday>> getList(ListRequest request) => go();'}),
          ['R3'], reason: 'a ordem não chega à API');
      const split = 'Future<PagedResult<Holiday>> getList(\n  String status, ListRequest request, {int? id}) => go(request.toQueryParams());';
      expect(_rules({_page: _goodPage, _bloc: _goodBloc, _datasource: split}), isEmpty);
    });

    test('R4: a página escrita à mão no endereço, uma vez por pedido', () {
      expect(_rules({_datasource: r"final u = '/api/holidays?page=$page&pageSize=$size';"}), ['R4']);
      expect(_rules({_datasource: r"final u = '/api/holidays?${[if (a) 'page=1'].join('&')}';"}), ['R4']);
      expect(_rules({_datasource: r"final u = Uri(queryParameters: {'page': '$page', 'pageSize': '$size'});"}), ['R4']);
      expect(_rules({_datasource: '// page=1 é o padrão\nfinal page=1;'}), isEmpty);
    });

    test('R5: a escolha que não é lida, não é gravada, ou é de uma lista só', () {
      expect(_rules({_page: _goodPage}), ['R5']);
      expect(_rules({_page: _goodPage, _bloc: 'final a = pref.sortOf(ListSortKeys.holidays);'}), ['R5']);
      expect(_rules({_page: _goodPage, _bloc: 'void b() => pref.saveSort(ListSortKeys.holidays, s);'}), ['R5']);
      expect(_rules({_page: '$_goodPage $_goodPage', _bloc: _goodBloc}), ['R5']);
    });

    test('R5: a chave copiada do módulo que serviu de molde', () {
      const other = 'lib/app/modules/banks/presentation/bloc/bank_bloc.dart';
      expect(_rules({_page: _goodPage, _bloc: _goodBloc, other: _goodBloc}), ['R5']);
    });

    test('R7: a lista paginada por rolagem ou por barra própria, sem o controle', () {
      expect(_rules({_page: 'final w = ListView.builder();', _bloc: _goodBloc, _datasource: _goodDatasource}), ['R7']);
    });

    test('R6: a chave fora de values, sem uso ou sem rótulo igual nos dois idiomas', () {
      const keys = "class ListSortKeys { static const a = 'a-b'; static const values = [a]; } class ListSortPreference {}";
      const ok = {'a-b': {'code': 'Código'}};
      expect(sortKeyHits(keys, {'a'}, ok, ok), isEmpty);
      expect(sortKeyHits(keys.replaceFirst('[a]', '[]'), {'a'}, ok, ok), hasLength(1));
      expect(sortKeyHits(keys, {}, ok, ok), hasLength(1));
      expect(sortKeyHits(keys, {'a'}, ok, {}), hasLength(1));
      expect(sortKeyHits(keys, {'a'}, ok, const {'a-b': {'name': 'Name'}}), hasLength(1));
      expect(sortKeyHits(keys, {'a'}, const {...ok, 'x': {'code': 'C'}}, ok), hasLength(1));
    });
  });
}
