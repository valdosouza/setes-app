// setes-app:PAG.E2.P2.T1 — a ordenação em 14 cadastros. Um teste só para todos: monta o MÓDULO REAL de cada tela (binds, página, bloc,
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
import 'package:setes_web/app/modules/bank_accounts/bank_accounts_module.dart';
import 'package:setes_web/app/modules/bank_charge_agreements/bank_charge_agreements_module.dart';
import 'package:setes_web/app/modules/banks/banks_module.dart';
import 'package:setes_web/app/modules/carriers/carriers_module.dart';
import 'package:setes_web/app/modules/collaborators/collaborators_module.dart';
import 'package:setes_web/app/modules/contracts/contracts_module.dart';
import 'package:setes_web/app/modules/merchandise/merchandise_module.dart';
import 'package:setes_web/app/modules/payment_types/payment_types_module.dart';
import 'package:setes_web/app/modules/price_lists/price_lists_module.dart';
import 'package:setes_web/app/modules/providers/providers_module.dart';
import 'package:setes_web/app/modules/salesmen/salesmen_module.dart';
import 'package:setes_web/app/modules/service_tax_rules/service_tax_rules_module.dart';
import 'package:setes_web/app/modules/settlement_rules/settlement_rules_module.dart';
import 'package:setes_web/app/modules/tax_rules/tax_rules_module.dart';
import 'package:setes_web/app/shared/register/list_sort_control.dart';
import 'package:setes_web/app/shared/register/register_search_page.dart';
import 'package:setes_web/app/shared/search/search_criterion.dart';

import 'support/memory_preferences.dart';

class _ApiMock extends Mock implements ApiClient {}

/// Uma tela: o módulo dela e os campos que a API oferece, na ordem da API.
class _Screen {
  const _Screen(this.list, this.module, this.fields);

  /// Chave da lista — a mesma da rota `/api/<list>` e da preferência.
  final String list;
  final Module Function() module;
  final List<String> fields;

  List<Map<String, String>> get options => [
        for (final f in fields) {'key': f, 'labelKey': 'sort.$list.$f', 'initialDirection': 'asc'},
      ];

  String get saved => '${fields.first}:desc';
}

const _role = ['code', 'nickTrade', 'nameCompany'];

final _screens = [
  _Screen('carriers', CarriersModule.new, _role),
  _Screen('collaborators', CollaboratorsModule.new, _role),
  _Screen('providers', ProvidersModule.new, _role),
  _Screen('salesmen', SalesmenModule.new, _role),
  _Screen('banks', BanksModule.new, ['number', 'description']),
  _Screen('bank-accounts', BankAccountsModule.new, ['bankNumber', 'bankDescription', 'agency', 'number']),
  _Screen('bank-charge-agreements', BankChargeAgreementsModule.new, ['code', 'agreement', 'bankAccount']),
  _Screen('settlement-rules', SettlementRulesModule.new,
      ['paymentType', 'bankAccount', 'feeRate', 'paymentTerm', 'expirationDate']),
  _Screen('payment-types', PaymentTypesModule.new, ['idNfce', 'description']),
  _Screen('price-lists', PriceListsModule.new, ['code', 'description', 'validity']),
  _Screen('contracts', ContractsModule.new, ['code', 'customerName', 'dtStart', 'dtEnd', 'monthlyValue']),
  _Screen('merchandise', MerchandiseModule.new, ['code', 'description', 'identifier', 'categoryDescription']),
  _Screen('tax-rules', TaxRulesModule.new, ['code', 'ncm', 'productName', 'stateName']),
  _Screen('service-tax-rules', ServiceTaxRulesModule.new, ['code', 'serviceList', 'cityName', 'aliq']),
];

/// O registro 7 aberto pela tela (Vendedores e Produtos leem só o que têm).
const _record = {
  'id': 7, 'nickTrade': 'Ana', 'identifier': 'A-7', 'description': 'Arruela', 'kind': 'P', 'categoryId': 3, 'brandId': 5,
  'active': 'S', 'origin': '0', 'purpose': '1', 'st': false,
  'baseUnit': {'measureId': 1, 'measureAbbreviation': 'UN', 'measureDescription': 'Unidade'},
  'prices': <dynamic>[],
};

/// O módulo da tela com o que o AppModule lhe daria.
class _Host extends Module {
  _Host(this.target, this.api, this.prefs);
  final Module target;
  final ApiClient api;
  final MemoryPreferences prefs;

  @override
  List<Bind> get binds => [
        Bind.instance<ApiClient>(api),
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

/// A API que não aceita ordem nenhuma: responde sempre na padrão.
late bool _refuseSort;

ApiClient _api(_Screen screen) {
  final api = _ApiMock();
  when(() => api.get(any())).thenAnswer((call) async {
    final path = call.positionalArguments[0] as String;
    if (path.endsWith('/search-criteria')) return {'ok': true, 'data': <dynamic>[]};
    if (path == '/api/merchandise/price-lists') return {'ok': true, 'data': <dynamic>[]};
    if (path == '/api/tax-rules/catalogs') return {'ok': true, 'data': <String, dynamic>{}};
    if (path == '/api/${screen.list}/7') return {'ok': true, 'data': _record};
    if (!path.startsWith('/api/${screen.list}?page=') && !path.startsWith('/api/${screen.list}?filter=')) {
      throw const NetworkFailure();
    }
    _asked.add(path);
    final n = _asked.length;
    await _gates[n]?.future;
    final query = Uri.parse(path).queryParameters;
    return {
      'ok': true,
      'data': [
        {'id': 7},
      ],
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

Future<void> _open(WidgetTester tester, _Screen screen, {String query = ''}) async {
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
    home: Builder(builder: (context) => route.child!(context, Modular.args.copyWith(uri: Uri.parse('/$query')))),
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

/// Abre um formulário: o novo; em Vendedores, que nasce da escolha de um
/// colaborador, o registro da linha.
void _openForm(_Screen screen, RegisterSearchPage<dynamic> page) =>
    screen.list == 'salesmen' ? (page as dynamic).onView(page.items.first) : page.onNew!();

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
  });

  test('as 14 listas do passo, com 48 campos, cada uma com a sua chave de preferência', () {
    expect(_screens, hasLength(14));
    expect(_screens.expand((s) => s.fields), hasLength(48));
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

      testWidgets('a API não aceitou a ordem gravada: mostra a padrão e não apaga a escolha', (tester) async {
        _refuseSort = true;
        await _open(tester, screen);
        expect(_page(tester).sort, isNull);
        expect(_page(tester).loading, isFalse);
        expect(_prefs.values['list_sort.${screen.list}'], saved);
      });
    });
  }

  testWidgets('merchandise aberto pela ficha (?id=N): a volta à lista já sai na ordem gravada', (tester) async {
    final screen = _screens.firstWhere((s) => s.list == 'merchandise');
    _prefs = MemoryPreferences({'list_sort.merchandise': screen.saved});
    await _open(tester, screen, query: '?id=7');
    expect(_asked, isEmpty, reason: 'só a ficha é pedida na abertura');
    expect(_listPage, findsNothing);
    await _back(tester);
    expect(_asked, ['/api/merchandise?page=1&sort=${Uri.encodeComponent(screen.saved)}']);
  });

  group('as opções são as que o setes-api declara, com nome nos dois idiomas', () {
    final api = Directory(Platform.environment['SETES_API_DIR'] ?? '../../../setes-api');
    final skip = api.existsSync() ? false : 'setes-api ausente (defina SETES_API_DIR)';
    for (final screen in _screens) {
      test(screen.list, () {
        final keys = screen.fields == _role
            ? [
                for (final m in RegExp(r"\{ key: '(\w+)', labelKey: `sort\.")
                    .allMatches(File('${api.path}/src/shared/entity/entity-list-sorting.ts').readAsStringSync()))
                  m.group(1)!,
              ]
            : [
                for (final m in RegExp("\\{ key: '(\\w+)', labelKey: 'sort\\.${screen.list}\\.(\\w+)'")
                    .allMatches(File('${api.path}/src/modules/${screen.list}/${screen.list}.repository.ts').readAsStringSync()))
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
