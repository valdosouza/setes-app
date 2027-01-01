// setes-app:PAG.E2.P6.T1 — a ordenação nas quatro telas atendidas pela auth-api. Um teste só para todas: monta o MÓDULO REAL de cada tela (binds, página, bloc,
// usecase, repository e datasource) sobre um AuthApiClient simulado e as preferências em memória, e confere a URL que chega à API.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:core/core.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/translations.dart';
import 'package:dartz/dartz.dart' show Left;
import 'package:flutter/material.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:setes_web/app/modules/institution_interfaces/institution_interfaces_module.dart';
import 'package:setes_web/app/modules/institutions/presentation/widget/institution_users_tab.dart';
import 'package:setes_web/app/modules/interfaces/interfaces_module.dart';
import 'package:setes_web/app/modules/privileges/privileges_module.dart';
import 'package:setes_web/app/modules/users/presentation/bloc/user_bloc.dart';
import 'package:setes_web/app/modules/users/users_module.dart';
import 'package:setes_web/app/shared/register/list_sort_control.dart';
import 'package:setes_web/app/shared/register/register_search_page.dart';
import 'package:setes_web/app/shared/search/search_criterion.dart';
import 'package:setes_web/app/shared/users/datasource/user_datasource.dart';
import 'package:setes_web/app/shared/users/user_admission.dart';

import 'support/memory_preferences.dart';

class _ApiMock extends Mock implements ApiClient {}

class _AuthApiMock extends Mock implements AuthApiClient {}

class _UserAdmissionMock extends Mock implements UserAdmission {}

class _AccessMock extends Mock implements GetAccessUsecase {}

/// Uma tela: o módulo dela, os campos que a API oferece (na ordem da API) e a linha que ela lista.
class _Screen {
  const _Screen(this.list, this.module, this.fields, [this.row = const {'id': 7, 'description': 'Arruela', 'name': 'Ana', 'active': 'S'}]);

  /// Chave da lista — a mesma da rota `/v1/<list>` e da preferência.
  final String list;
  final Module Function() module;
  final List<String> fields;
  final Map<String, dynamic> row;

  /// Só "Telas por estabelecimento" não tem pesquisa avançada.
  bool get hasCriteria => list != 'institution-interfaces';

  List<Map<String, String>> get options => [
        for (final f in fields) {'key': f, 'labelKey': 'sort.$list.$f', 'initialDirection': 'asc'},
      ];

  String get saved => '${fields.first}:desc';
}

final _screens = [
  _Screen('users', UsersModule.new, ['code', 'name', 'email'],
      const {'id': 7, 'name': 'Ana', 'nameCompany': 'Ana', 'nickTrade': 'Ana', 'email': 'ana@x.com', 'active': 'S'}),
  _Screen('privileges', PrivilegesModule.new, ['code', 'description']),
  _Screen('interfaces', InterfacesModule.new, ['code', 'description', 'groupDefault', 'i18nKey']),
  _Screen('institution-interfaces', InstitutionInterfacesModule.new, ['code', 'name']),
];

/// O módulo da tela com o que o AppModule lhe daria.
class _Host extends Module {
  _Host(this.target, this.api, this.prefs);
  final Module target;
  final AuthApiClient api;
  final MemoryPreferences prefs;

  @override
  List<Bind> get binds => [
        Bind.instance<ApiClient>(_erp()),
        Bind.instance<AuthApiClient>(api),
        Bind.instance<UserDatasource>(UserDatasourceImpl(client: api)),
        Bind.instance<GetAccessUsecase>(_access()),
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

/// A leitura do registro (`/v1/<list>/7`) falha.
late bool _refuseRecord;

/// Quando presente, a leitura do usuário espera por ele.
Completer<void>? _recordGate;

/// A API que não aceita ordem nenhuma: responde sempre na padrão.
late bool _refuseSort;

/// O setes-api não lista nada nestas telas: só as configurações e os campos, vazios.
ApiClient _erp() {
  final api = _ApiMock();
  when(() => api.get(any())).thenAnswer((_) async => {'ok': true, 'data': <dynamic>[]});
  return api;
}

GetAccessUsecase _access() {
  final access = _AccessMock();
  when(access.call).thenAnswer((_) async => const Left(NetworkFailure()));
  return access;
}

AuthApiClient _api(_Screen screen) {
  final api = _AuthApiMock();
  when(() => api.get(any())).thenAnswer((call) async {
    final path = call.positionalArguments[0] as String;
    if (path == '/v1/users/7') {
      await _recordGate?.future;
      return _refuseRecord ? throw const NetworkFailure() : {'ok': true, 'data': screen.row};
    }
    if (!path.startsWith('/v1/${screen.list}?') || path == '/v1/privileges?pageSize=100') return {'ok': true, 'data': <dynamic>[]};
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

/// Sai da lista: abre o registro da linha.
void _openForm(RegisterSearchPage<dynamic> page) => (page as dynamic).onView(page.items.first);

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
    _refuseRecord = false;
    _recordGate = null;
  });

  test('as 4 listas do passo, com 11 campos, cada uma com a sua chave de preferência', () {
    expect(_screens, hasLength(4));
    expect(_screens.expand((s) => s.fields), hasLength(11));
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
        expect(_asked, ['/v1/${screen.list}?page=1&sort=${Uri.encodeComponent(saved)}']);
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
        if (screen.hasCriteria) {
          _page(tester).onCriteriaChanged!(const SearchCriteriaValues({'x': 'y'}));
          await _settle(tester);
        }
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
        expect(asked['criteria'], screen.hasCriteria ? '{"x":"y"}' : isNull);
        expect(asked['sort'], '$other:asc');
        expect(_prefs.values['list_sort.${screen.list}'], '$other:asc');

        await _leave(tester);
        await _open(tester, screen);
        expect(_asked.last, '/v1/${screen.list}?page=1&sort=${Uri.encodeComponent('$other:asc')}');
      });

      testWidgets('voltar à ordem padrão pede sem ordem e grava vazio', (tester) async {
        await _open(tester, screen);
        await _choose(tester, 'register.sortDefault'.split('.').fold<dynamic>(pt, (m, k) => (m as Map)[k]) as String);
        expect(_last().containsKey('sort'), isFalse);
        expect(_prefs.values['list_sort.${screen.list}'], '');
      });

      testWidgets('abrir um registro e voltar: a lista continua na ordem e no filtro', (tester) async {
        await _open(tester, screen);
        _page(tester).onFilterChanged('ana');
        await _settle(tester);
        final before = _asked.last;
        _openForm(_page(tester));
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
        expect(_asked, ['/v1/${screen.list}?page=1']);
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

      testWidgets('abrir um registro invalida a carga que ainda não voltou', (tester) async {
        await _open(tester, screen);
        final page = _page(tester);
        _gates = {2: Completer<void>()};
        page.onSortChanged!(_sort(saved).reversed);
        await _settle(tester);
        _openForm(page);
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
        expect(_asked, ['/v1/${screen.list}?page=3&sort=${Uri.encodeComponent(saved)}']);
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

  group('Usuários', () {
    final screen = _screens.firstWhere((s) => s.list == 'users');
    setUp(() => _prefs = MemoryPreferences({'list_sort.users': 'email:desc'}));

    testWidgets('a abertura do usuário falha: a lista volta com as linhas, a paginação e a ordem', (tester) async {
      await _open(tester, screen);
      _refuseRecord = true;
      _openForm(_page(tester));
      await _settle(tester);
      expect(_asked, hasLength(1), reason: 'não precisa pedir a lista de novo');
      expect(_page(tester).items, hasLength(1));
      expect(_page(tester).total, 100);
      expect(_page(tester).loading, isFalse);
      expect(_page(tester).sort, _sort('email:desc'));
    });

    testWidgets('a abertura falha com a lista ainda carregando: carrega de novo, na ordem escolhida', (tester) async {
      await _open(tester, screen);
      final page = _page(tester);
      _refuseRecord = true;
      _gates = {2: Completer<void>()};
      page.onSortChanged!(_sort('name:asc'));
      await _settle(tester);
      _openForm(page);
      await _settle(tester);
      expect(_last()['sort'], 'name:asc');
      expect(_asked, hasLength(3));
      expect(_page(tester).loading, isFalse);
      expect(_page(tester).items, hasLength(1));
      _gates[2]!.complete();
      await _settle(tester);
      expect(_page(tester).sort, _sort('name:asc'));
    });

    testWidgets('o "novo" também invalida a carga que ainda não voltou', (tester) async {
      await _open(tester, screen);
      _gates = {2: Completer<void>()};
      _page(tester).onSortChanged!(_sort('name:asc'));
      await _settle(tester);
      Modular.get<UserBloc>().add(const UserNewPressed());
      await _settle(tester);
      _gates[2]!.complete();
      await _settle(tester);
      expect(_listPage, findsNothing);
    });

    testWidgets('a carga em voo cai no toque na linha, com a leitura do usuário ainda pendente', (tester) async {
      await _open(tester, screen);
      final page = _page(tester);
      _gates = {2: Completer<void>()};
      _recordGate = Completer<void>();
      page.onSortChanged!(_sort('name:asc'));
      await _settle(tester);
      _openForm(page);
      await _settle(tester);
      _gates[2]!.complete();
      await _settle(tester);
      expect(_page(tester).loading, isTrue, reason: 'a resposta velha não aparece enquanto o usuário é lido');
      _recordGate!.complete();
      await _settle(tester);
      expect(_listPage, findsNothing);
    });

    testWidgets('a aba Usuários do Estabelecimento pede a mesma URL de antes, sem ordem', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: InstitutionUsersTab(
              institutionId: 3, datasource: UserDatasourceImpl(client: _api(screen)), admission: _UserAdmissionMock()),
        ),
      ));
      await _settle(tester);
      expect(_asked, ['/v1/users?institutionId=3&page=1&pageSize=100']);
    });
  });

  group('as opções são as que a auth-api declara, com nome nos dois idiomas', () {
    final api = Directory(Platform.environment['AUTH_API_DIR'] ?? '../../../auth-api');
    final skip = api.existsSync() ? false : 'auth-api ausente (defina AUTH_API_DIR)';
    const sources = {
      'users': 'src/users/users.repository.ts',
      'privileges': 'src/registry/privileges.ts',
      'interfaces': 'src/registry/interfaces.ts',
      'institution-interfaces': 'src/license/license.ts',
    };
    for (final screen in _screens) {
      test(screen.list, () {
        final source = File('${api.path}/${sources[screen.list]}').readAsStringSync();
        final keys = [
          for (final m in RegExp("\\{ key: '(\\w+)', labelKey: 'sort\\.${screen.list}\\.").allMatches(source)) m.group(1)!,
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
