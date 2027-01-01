// setes-app:PAG.E2.P3.T1 — a ordenação em mais 10 telas atendidas pelo setes-api. Um teste só para todos: monta o MÓDULO REAL de cada tela (binds, página, bloc,
// usecase, repository e datasource) sobre um ApiClient simulado e as preferências em memória, e confere a URL que chega à API.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:core/core.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/translations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:setes_web/app/modules/cfop/cfop_module.dart';
import 'package:setes_web/app/modules/cities/cities_module.dart';
import 'package:setes_web/app/modules/countries/countries_module.dart';
import 'package:setes_web/app/modules/institutions/institutions_module.dart';
import 'package:setes_web/app/modules/interface_configs/interface_configs_module.dart';
import 'package:setes_web/app/modules/interface_fields/interface_fields_module.dart';
import 'package:setes_web/app/modules/modules/modules_module.dart';
import 'package:setes_web/app/modules/service_list/service_list_module.dart';
import 'package:setes_web/app/modules/services/services_module.dart';
import 'package:setes_web/app/modules/states/states_module.dart';
import 'package:setes_web/app/shared/register/list_sort_control.dart';
import 'package:setes_web/app/shared/register/register_search_page.dart';
import 'package:setes_web/app/shared/search/search_criterion.dart';
import 'package:setes_web/app/shared/users/datasource/user_datasource.dart';
import 'package:setes_web/app/shared/users/user_admission.dart';

import 'support/memory_preferences.dart';

class _ApiMock extends Mock implements ApiClient {}

class _AuthApiMock extends Mock implements AuthApiClient {}

class _UserDatasourceMock extends Mock implements UserDatasource {}

class _UserAdmissionMock extends Mock implements UserAdmission {}

/// Uma tela: o módulo dela, os campos que a API oferece (na ordem da API) e a linha que ela lista.
class _Screen {
  const _Screen(this.list, this.module, this.fields, [this.row = const {'id': 7, 'description': 'Arruela', 'name': 'Ana', 'tbStateId': 1, 'tbCountryId': 1}]);

  /// Chave da lista — a mesma da rota `/api/<list>` e da preferência.
  final String list;
  final Module Function() module;
  final List<String> fields;
  final Map<String, dynamic> row;

  /// As duas vitrines não têm "novo": abrem a tela adquirida da linha.
  bool get isVitrine => list.startsWith('interface-');

  List<Map<String, String>> get options => [
        for (final f in fields) {'key': f, 'labelKey': 'sort.$list.$f', 'initialDirection': 'asc'},
      ];

  String get saved => '${fields.first}:desc';
}

const _code = {'id': '1.01', 'description': 'Arruela', 'active': 'S'};
const _iface = {'id': 7, 'description': 'Banks', 'i18nKey': 'banks', 'acquired': 'S'};

final _screens = [
  _Screen('services', ServicesModule.new, ['code', 'description', 'identifier', 'categoryDescription']),
  _Screen('institutions', InstitutionsModule.new, ['code', 'nickTrade', 'schemaName']),
  _Screen('cfop', CfopModule.new, ['code', 'description'], _code),
  _Screen('cities', CitiesModule.new, ['code', 'name', 'stateName']),
  _Screen('countries', CountriesModule.new, ['code', 'name']),
  _Screen('states', StatesModule.new, ['code', 'name', 'abbreviation', 'countryName']),
  _Screen('service-list', ServiceListModule.new, ['code', 'description'], _code),
  _Screen('modules', ModulesModule.new, ['code', 'description']),
  _Screen('interface-configs', InterfaceConfigsModule.new, ['code', 'technicalName'], _iface),
  _Screen('interface-fields', InterfaceFieldsModule.new, ['code', 'technicalName'], _iface),
];

/// O módulo da tela com o que o AppModule lhe daria.
class _Host extends Module {
  _Host(this.target, this.api, this.prefs);
  final Module target;
  final ApiClient api;
  final MemoryPreferences prefs;

  @override
  List<Bind> get binds => [
        Bind.instance<ApiClient>(api),
        Bind.instance<AuthApiClient>(_AuthApiMock()),
        Bind.instance<UserDatasource>(_UserDatasourceMock()),
        Bind.instance<UserAdmission>(_UserAdmissionMock()),
        Bind.instance<ListSortPreference>(prefs.listSort()),
        ...target.binds,
      ];
}

Map<String, dynamic> _load(String lang) =>
    jsonDecode(File('assets/translations/$lang.json').readAsStringSync()) as Map<String, dynamic>;

late MemoryPreferences _prefs;
late List<String> _asked;

/// Quando presente, a resposta do n-ésimo pedido da lista espera a vez dela.
late Map<int, Completer<void>> _gates;

/// Quando presente, as telas elegíveis de Módulos esperam por ele.
Completer<void>? _lookupGate;

/// A API que não aceita ordem nenhuma: responde sempre na padrão.
late bool _refuseSort;

ApiClient _api(_Screen screen) {
  final api = _ApiMock();
  when(() => api.get(any())).thenAnswer((call) async {
    final path = call.positionalArguments[0] as String;
    if (path.endsWith('/search-criteria')) return {'ok': true, 'data': <dynamic>[]};
    if (path == '/api/modules/interface-lookup') await _lookupGate?.future;
    if (path == '/api/services/price-lists' || path == '/api/modules/interface-lookup') return {'ok': true, 'data': <dynamic>[]};
    if (screen.isVitrine && path == '/api/${screen.list}/7') return {'ok': true, 'data': <dynamic>[]};
    if (!path.startsWith('/api/${screen.list}?page=') && !path.startsWith('/api/${screen.list}?filter=')) {
      throw const NetworkFailure();
    }
    _asked.add(path);
    final n = _asked.length;
    await _gates[n]?.future;
    final query = Uri.parse(path).queryParameters;
    return {
      'ok': true,
      'data': [screen.row],
      'page': int.parse(query['page']!),
      'pageSize': int.parse(query['pageSize'] ?? '20'),
      'total': 100,
      'sort': _refuseSort ? null : query['sort'],
      'sortOptions': screen.options,
    };
  });
  return api;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

Future<void> _open(WidgetTester tester, _Screen screen, {Object? data}) async {
  tester.view.physicalSize = const Size(1600, 1200);
  tester.view.devicePixelRatio = 1;
  final target = screen.module();
  Modular.init(_Host(target, _api(screen), _prefs));
  addTearDown(() {
    try {
      Modular.destroy();
    } catch (_) {}
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  final route = target.routes.whereType<ChildRoute>().first;
  await tester.pumpWidget(MaterialApp(
    home: Builder(builder: (context) => route.child!(context, Modular.args.copyWith(uri: Uri.parse('/'), data: data))),
  ));
  await _settle(tester);
}

/// Sai da tela: a visita acabou (o bloc é do módulo).
Future<void> _leave(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  Modular.destroy();
  await tester.pump();
}

Finder get _listPage => find.byWidgetPredicate((w) => w is RegisterSearchPage);
RegisterSearchPage<dynamic> _page(WidgetTester tester) =>
    tester.widget(_listPage) as RegisterSearchPage<dynamic>;

Map<String, String> _last() => Uri.parse(_asked.last).queryParameters;

ListSort _sort(String text) => ListSort.tryParse(text)!;

/// Escolhe [label] no "Ordenar por", pela tela.
Future<void> _choose(WidgetTester tester, String label) async {
  await tester.tap(find.descendant(of: find.byType(ListSortControl), matching: find.byIcon(Icons.arrow_drop_down)));
  await _settle(tester);
  await tester.tap(find.text(label).last);
  await _settle(tester);
}

/// Sai da lista: um registro novo ou, nas vitrines, a tela da linha.
void _openForm(_Screen screen, RegisterSearchPage<dynamic> page) =>
    screen.isVitrine ? (page as dynamic).onView(page.items.first) : page.onNew!();

Future<void> _back(WidgetTester tester) async {
  await tester.tap(find.byIcon(Icons.arrow_back_ios_rounded).first);
  await _settle(tester);
}

void main() {
  final pt = _load('pt');

  setUp(() {
    Localization.load(const Locale('pt'), translations: Translations(pt));
    _asked = [];
    _gates = {};
    _refuseSort = false;
    _lookupGate = null;
  });

  test('as 10 listas do passo, com 26 campos, cada uma com a sua chave de preferência', () {
    expect(_screens, hasLength(10));
    expect(_screens.expand((s) => s.fields), hasLength(26));
    expect({for (final s in _screens) s.list}.difference(ListSortKeys.values.toSet()), isEmpty);
  });

  for (final screen in _screens) {
    final labels = ((pt['sort'] as Map)[screen.list] as Map?)?.cast<String, String>() ?? const {};
    final saved = screen.saved;
    final other = screen.fields[1];

    group(screen.list, () {
      setUp(() => _prefs = MemoryPreferences({'list_sort.${screen.list}': saved}));

      testWidgets('abre na ordem gravada, numa chamada só, e mostra as opções traduzidas', (tester) async {
        await _open(tester, screen);
        expect(_asked, ['/api/${screen.list}?page=1&sort=${Uri.encodeComponent(saved)}']);
        expect(_page(tester).sort, _sort(saved));
        expect(labels.keys.toSet(), screen.fields.toSet());
        expect(find.descendant(of: find.byType(ListSortControl), matching: find.text(labels[screen.fields.first]!)),
            findsWidgets);
      });

      testWidgets('trocar volta à página 1, mantém filtro, critérios e tamanho, e grava; a visita seguinte abre nela',
          (tester) async {
        await _open(tester, screen);
        _page(tester).onFilterChanged('ana');
        await _settle(tester);
        _page(tester).onCriteriaChanged!(const SearchCriteriaValues({'x': 'y'}));
        await _settle(tester);
        _page(tester).onPageSizeChanged!(50);
        await _settle(tester);
        _page(tester).onPageChanged!(2);
        await _settle(tester);
        expect(_last()['page'], '2');

        await _choose(tester, labels[other]!);
        final asked = _last();
        expect(asked['page'], '1');
        expect(asked['filter'], 'ana');
        expect(asked['pageSize'], '50');
        expect(jsonDecode(asked['criteria']!), {'x': 'y'});
        expect(asked['sort'], '$other:asc');
        expect(_prefs.values['list_sort.${screen.list}'], '$other:asc');

        await _leave(tester);
        await _open(tester, screen);
        expect(_asked.last, '/api/${screen.list}?page=1&sort=${Uri.encodeComponent('$other:asc')}');
      });

      testWidgets('voltar à ordem padrão pede sem ordem e grava vazio', (tester) async {
        await _open(tester, screen);
        await _choose(tester, 'register.sortDefault'.split('.').fold<dynamic>(pt, (m, k) => (m as Map)[k]) as String);
        expect(_last().containsKey('sort'), isFalse);
        expect(_prefs.values['list_sort.${screen.list}'], '');
      });

      testWidgets('ficha nova e volta: a lista continua na ordem e no filtro', (tester) async {
        await _open(tester, screen);
        _page(tester).onFilterChanged('ana');
        await _settle(tester);
        final before = _asked.last;
        _openForm(screen, _page(tester));
        await _settle(tester);
        expect(_listPage, findsNothing);
        await _back(tester);
        expect(_listPage, findsOneWidget);
        expect(Uri.parse(_asked.last).queryParameters,
            {...Uri.parse(before).queryParameters, 'pageSize': '20'});
      });

      testWidgets('preferência fora do ar: abre na padrão, e trocar funciona', (tester) async {
        _prefs.fail = true;
        await _open(tester, screen);
        expect(_asked, ['/api/${screen.list}?page=1']);
        await _choose(tester, labels[other]!);
        expect(_last()['sort'], '$other:asc');
      });

      testWidgets('duas trocas rápidas com as respostas invertidas: vale a última', (tester) async {
        await _open(tester, screen);
        final page = _page(tester);
        _gates = {2: Completer<void>(), 3: Completer<void>()};
        page.onSortChanged!(_sort(saved).reversed);
        await _settle(tester);
        page.onSortChanged!(_sort('$other:asc'));
        await _settle(tester);
        _gates[3]!.complete();
        await _settle(tester);
        _gates[2]!.complete();
        await _settle(tester);
        expect(_page(tester).sort, _sort('$other:asc'));
        expect(_page(tester).loading, isFalse);
      });

      testWidgets('começar um registro invalida a carga que ainda não voltou', (tester) async {
        await _open(tester, screen);
        final page = _page(tester);
        _gates = {2: Completer<void>()};
        page.onSortChanged!(_sort(saved).reversed);
        await _settle(tester);
        _openForm(screen, page);
        await _settle(tester);
        _gates[2]!.complete();
        await _settle(tester);
        expect(_listPage, findsNothing, reason: 'a lista velha não cobre a ficha');
      });

      testWidgets('a página pedida antes de a preferência responder é conservada', (tester) async {
        final gate = _prefs.readGate = Completer<void>();
        await _open(tester, screen);
        _page(tester).onPageChanged!(3);
        await _settle(tester);
        expect(_asked, isEmpty);
        gate.complete();
        await _settle(tester);
        expect(_asked, ['/api/${screen.list}?page=3&sort=${Uri.encodeComponent(saved)}']);
      });

      testWidgets('a API não aceitou a ordem gravada: mostra a padrão e não apaga a escolha', (tester) async {
        _refuseSort = true;
        await _open(tester, screen);
        expect(_page(tester).sort, isNull);
        expect(_page(tester).loading, isFalse);
        expect(_prefs.values['list_sort.${screen.list}'], saved);
      });
    });
  }

  group('Configurações de tela aberta pela engrenagem', () {
    final screen = _screens.firstWhere((s) => s.list == 'interface-configs');
    final sorted = '/api/interface-configs?page=1&sort=${Uri.encodeComponent(screen.saved)}';
    setUp(() => _prefs = MemoryPreferences({'list_sort.interface-configs': screen.saved}));

    testWidgets('a busca da tela não leva a ordem, e a volta à lista sai na ordem gravada', (tester) async {
      await _open(tester, screen, data: {'moduleKey': 'banks'});
      expect(_asked, ['/api/interface-configs?page=1&pageSize=100']);
      expect(_listPage, findsNothing);
      await _back(tester);
      expect(_asked.last, sorted);
      expect(_page(tester).sort, _sort(screen.saved));
    });

    testWidgets('sem correspondência: a lista abre na ordem gravada', (tester) async {
      await _open(tester, screen, data: {'moduleKey': 'nada'});
      expect(_asked, ['/api/interface-configs?page=1&pageSize=100', sorted]);
      expect(_page(tester).loading, isFalse);
    });
  });

  testWidgets('Módulos: a carga em voo cai no toque em "novo", ainda à espera das telas elegíveis', (tester) async {
    final screen = _screens.firstWhere((s) => s.list == 'modules');
    _prefs = MemoryPreferences();
    _lookupGate = Completer<void>();
    await _open(tester, screen);
    final page = _page(tester);
    _gates = {2: Completer<void>()};
    page.onSortChanged!(_sort('code:desc'));
    await _settle(tester);
    page.onNew!();
    await _settle(tester);
    _gates[2]!.complete();
    await _settle(tester);
    expect(_page(tester).loading, isTrue, reason: 'a resposta velha não aparece enquanto o formulário espera');
    _lookupGate!.complete();
    await _settle(tester);
    expect(_listPage, findsNothing);
  });

  group('as opções são as que o setes-api declara, com nome nos dois idiomas', () {
    final api = Directory(Platform.environment['SETES_API_DIR'] ?? '../../../setes-api');
    final skip = api.existsSync() ? false : 'setes-api ausente (defina SETES_API_DIR)';
    for (final screen in _screens) {
      test(screen.list, () {
        final source = screen.isVitrine
            ? 'src/shared/interface-vitrine/interface-vitrine.repository.ts'
            : 'src/modules/${screen.list}/${screen.list}.repository.ts';
        final label = screen.isVitrine ? r'`sort\.\$\{moduleKey\}\.' : "'sort\\.${screen.list}\\.";
        final keys = [
          for (final m in RegExp("\\{ key: '(\\w+)', labelKey: $label").allMatches(File('${api.path}/$source').readAsStringSync()))
            m.group(1)!,
        ];
        expect(keys, screen.fields);
        for (final lang in ['pt', 'en']) {
          final texts = (_load(lang)['sort'] as Map)[screen.list] as Map;
          expect(texts.keys.toSet(), keys.toSet(), reason: lang);
          expect(texts.values.toSet(), hasLength(keys.length), reason: '$lang: nome repetido ou vazio');
          expect(texts.values, everyElement(isNotEmpty));
        }
      }, skip: skip);
    }
  });
}
