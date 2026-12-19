// setes-app:AUTH.E3.P1.T1 (mudança 5) — as telas de acesso falam com a
// auth-api por datasource dedicado, e o que ainda é do setes-api fica num
// datasource irmão (D-F4: um datasource por API, nunca cruza; F2B-SOC-08).
// Uma linha por chamada da tabela da ficha
// (Vault: projetos/setes-app/SUBJECT/AUTH/ficha-auth-e3-p1-datasource-auth-api.md §6, mudança 5):
// a BASE (http://auth = auth-api, http://erp = setes-api) e o CAMINHO.
// O corpo das respostas é provado nos testes de cada tela; aqui vale para
// onde a chamada vai. Nada fala com servidor: MockClient do package:http.

import 'dart:convert';
import 'dart:io';

import 'package:core/core.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/translations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
// ignore: depend_on_referenced_packages
import 'package:http/testing.dart';
import 'package:setes_web/app/modules/institution_interfaces/data/datasource/institution_interfaces_datasource.dart';
import 'package:setes_web/app/modules/institutions/data/datasource/institution_license_datasource.dart';
import 'package:setes_web/app/modules/institutions/presentation/widget/institution_users_tab.dart';
import 'package:setes_web/app/modules/interfaces/data/datasource/interface_config_catalog_datasource.dart';
import 'package:setes_web/app/modules/interfaces/data/datasource/interface_datasource.dart';
import 'package:setes_web/app/modules/interfaces/domain/entity/interface_config_catalog_entity.dart';
import 'package:setes_web/app/modules/interfaces/domain/entity/interface_entity.dart';
import 'package:setes_web/app/modules/privileges/data/datasource/privilege_datasource.dart';
import 'package:setes_web/app/modules/privileges/domain/entity/privilege_entity.dart';
import 'package:setes_web/app/shared/search/search_criteria_datasource.dart';
import 'package:setes_web/app/shared/search/search_criterion.dart';
import 'package:setes_web/app/shared/users/datasource/user_datasource.dart';
import 'package:setes_web/app/shared/users/datasource/user_person_datasource.dart';
import 'package:setes_web/app/shared/users/entity/user_entity.dart';

import 'support/two_api_rig.dart';

/// Os dois clientes do produto sobre o MESMO registro de chamadas: cada linha
/// é `MÉTODO base caminho?query`.
class _Rig {
  _Rig() {
    final session = ProductToken()..value = 'T';
    auth = AuthApiClient(client: _mock('http://auth'), baseUrl: 'http://auth', session: session);
    erp = ApiClient(client: _mock('http://erp'), baseUrl: 'http://erp', session: session);
  }

  final calls = <String>[];
  late final AuthApiClient auth;
  late final ApiClient erp;

  MockClient _mock(String base) => MockClient((req) async {
        final query = req.url.hasQuery ? '?${req.url.query}' : '';
        calls.add('${req.method} $base${req.url.path}$query');
        return http.Response(jsonEncode({'ok': true, 'data': <Object>[]}), 200,
            headers: {'content-type': 'application/json'});
      });

  /// Roda a chamada e devolve o que ela pediu. A resposta genérica pode não
  /// servir ao parser da chamada — isso é dos testes de cada tela.
  Future<List<String>> call(Future<Object?> Function() run) async {
    calls.clear();
    try {
      await run();
    } catch (_) {/* o parser da resposta não é o assunto aqui */}
    return List.of(calls);
  }
}

const _user = UserEntity(id: 9, nameCompany: 'Ana', nickTrade: 'ana', email: 'ana@x.com');

void main() {
  group('usuários', () {
    test('lista, ficha, privilégios e vínculos: auth-api (/v1/users)', () async {
      final rig = _Rig();
      final ds = UserDatasourceImpl(client: rig.auth);
      expect((await rig.call(() => ds.getList(''))).single, startsWith('GET http://auth/v1/users?'));
      expect(await rig.call(() => ds.get(9)), ['GET http://auth/v1/users/9']);
      expect(await rig.call(() => ds.get(9, institutionId: 3)), ['GET http://auth/v1/users/9?institutionId=3']);
      expect(await rig.call(() => ds.getPrivileges(9)), ['GET http://auth/v1/users/9/privileges']);
      expect(await rig.call(() => ds.setPrivileges(9, 30, [6, 2])), ['PUT http://auth/v1/users/9/privileges/30']);
      expect(await rig.call(() => ds.getInstitutions(9)), ['GET http://auth/v1/users/9/institutions']);
      expect(await rig.call(() => ds.setInstitutions(9, [(institutionId: 3, kind: 'admin')])),
          ['PUT http://auth/v1/users/9/institutions']);
    });

    test('criar e editar: setes-api (/api/users) pelo UserPersonDatasource — P-AUTH-2', () async {
      final rig = _Rig();
      final ds = UserPersonDatasourceImpl(client: rig.erp);
      expect(await rig.call(() => ds.post(_user, institutionId: 3, kind: 'admin')), ['POST http://erp/api/users']);
      expect(await rig.call(() => ds.put(_user, institutionId: 3)), ['PUT http://erp/api/users/9']);
    });
  });

  // setes-app:AUTH.E3.P3 (mudança 1 da ficha): as chamadas novas, com o CORPO — o rig das duas APIs grava o que foi enviado.
  group('AUTH.E3.P3 — as chamadas novas, com o corpo', () {
    test('auth-api: as duas chamadas do admitUser e o PUT do acesso (/v1/users)', () async {
      final rig = TwoApiRig();
      final ds = UserDatasourceImpl(client: rig.auth);
      rig.on('POST http://auth/v1/users', 200, {
        'ok': true,
        'data': {'outcome': 'invited', 'userId': 5, 'invite': 'pending'},
      });
      expect(await ds.admitByEmail(email: 'ana@x.com', institutionId: 3, kind: 'user'), (invited: true, userId: 5));
      rig.on('POST http://auth/v1/users', 201, {
        'ok': true,
        'data': {'outcome': 'admitted', 'userId': 41},
      });
      expect(
          await ds.admitActor(userId: 41, email: 'ana@x.com', password: 'Senha#2026x', institutionId: 3, kind: 'user'),
          (invited: false, userId: 41));
      await ds.update(9, active: false, institutionId: 3);
      await ds.update(9, password: 'Senha#2026x', email: 'ana@x.com');
      expect(rig.pairs, [
        ['POST http://auth/v1/users', {'email': 'ana@x.com', 'institutionId': 3, 'kind': 'user'}],
        [
          'POST http://auth/v1/users',
          {'userId': 41, 'email': 'ana@x.com', 'password': 'Senha#2026x', 'institutionId': 3, 'kind': 'user'},
        ],
        ['PUT http://auth/v1/users/9', {'active': 'N', 'institutionId': 3}],
        ['PUT http://auth/v1/users/9', {'password': 'Senha#2026x', 'email': 'ana@x.com'}],
      ]);
    });

    test('auth-api: o onboarding marca a 1ª chamada; sem estabelecimento nem perfil, o corpo leva só o e-mail', () async {
      final rig = TwoApiRig();
      final ds = UserDatasourceImpl(client: rig.auth);
      rig.on('POST http://auth/v1/users', 200, {
        'ok': true,
        'data': {'outcome': 'invited', 'userId': 5, 'invite': 'pending'},
      });
      rig.on('POST http://auth/v1/users', 200, {
        'ok': true,
        'data': {'outcome': 'invited', 'userId': 5, 'invite': 'pending'},
      });
      await ds.admitByEmail(email: 'adm@x.com', institutionId: 7, kind: 'admin', onboarding: true);
      await ds.admitByEmail(email: 'ana@x.com');
      expect(rig.pairs, [
        ['POST http://auth/v1/users', {'email': 'adm@x.com', 'institutionId': 7, 'kind': 'admin', 'onboarding': true}],
        ['POST http://auth/v1/users', {'email': 'ana@x.com'}],
      ]);
    });

    test('auth-api: o e-mail novo responde 409 ACTOR_REQUIRED — a Failure sobe com o código', () async {
      final rig = TwoApiRig();
      final ds = UserDatasourceImpl(client: rig.auth);
      rig.on('POST http://auth/v1/users', 409, {
        'ok': false,
        'error': 'Sem credencial com este e-mail',
        'code': 'ACTOR_REQUIRED',
        'fields': [
          {'field': 'email', 'message': 'Sem credencial com este e-mail'},
        ],
      });
      await expectLater(
          ds.admitByEmail(email: 'novo@x.com'),
          throwsA(isA<Failure>()
              .having((f) => f.statusCode, 'statusCode', 409)
              .having((f) => f.code, 'code', 'ACTOR_REQUIRED')));
    });

    test('setes-api: criar e editar SÓ a pessoa (/api/users), pelo UserPersonDatasource', () async {
      final rig = TwoApiRig();
      final ds = UserPersonDatasourceImpl(client: rig.erp);
      rig.on('POST http://erp/api/users', 201, {
        'ok': true,
        'data': {'id': 41},
      });
      const withAccess = UserEntity(
          id: 9, nameCompany: 'Ana', nickTrade: 'ana', email: 'ana@x.com', password: 'Senha#2026x', active: false);
      expect(await ds.create(withAccess), 41);
      await ds.update(withAccess);
      expect(rig.pairs, [
        ['POST http://erp/api/users', {'nameCompany': 'Ana', 'nickTrade': 'ana', 'email': 'ana@x.com'}],
        ['PUT http://erp/api/users/9', {'nameCompany': 'Ana', 'nickTrade': 'ana', 'email': 'ana@x.com'}],
      ]);
    });

    test('auth-api: as estruturais do estabelecimento (/v1/institutions/:id/structural-interfaces)', () async {
      final rig = TwoApiRig();
      await InstitutionLicenseDatasource(client: rig.auth).grantStructural(7);
      expect(rig.pairs, [
        ['POST http://auth/v1/institutions/7/structural-interfaces', <String, Object>{}],
      ]);
    });
  });

  test('privilégios: lista, criar, editar e apagar na auth-api (/v1/privileges)', () async {
    final rig = _Rig();
    final ds = PrivilegeDatasourceImpl(client: rig.auth);
    expect((await rig.call(() => ds.getList(''))).single, startsWith('GET http://auth/v1/privileges?'));
    expect(await rig.call(() => ds.post(const PrivilegeEntity(id: 0, description: 'X'))), ['POST http://auth/v1/privileges']);
    expect(await rig.call(() => ds.put(const PrivilegeEntity(id: 4, description: 'X'))), ['PUT http://auth/v1/privileges/4']);
    expect(await rig.call(() => ds.delete(4)), ['DELETE http://auth/v1/privileges/4']);
  });

  group('interfaces', () {
    test('lista, criar, editar, apagar e o catálogo de privilégios: auth-api', () async {
      final rig = _Rig();
      final ds = InterfaceDatasourceImpl(client: rig.auth);
      expect((await rig.call(() => ds.getList(''))).single, startsWith('GET http://auth/v1/interfaces?'));
      expect(await rig.call(() => ds.post(const InterfaceEntity(id: 0, description: 'X'))), ['POST http://auth/v1/interfaces']);
      expect(await rig.call(() => ds.put(const InterfaceEntity(id: 30, description: 'X'))), ['PUT http://auth/v1/interfaces/30']);
      expect(await rig.call(() => ds.delete(30)), ['DELETE http://auth/v1/interfaces/30']);
      expect(await rig.call(ds.getPrivileges), ['GET http://auth/v1/privileges?pageSize=100']);
    });

    test('configurações: setes-api (/api/interfaces/:id/configs) pelo InterfaceConfigCatalogDatasource', () async {
      final rig = _Rig();
      final ds = InterfaceConfigCatalogDatasourceImpl(client: rig.erp);
      const config = InterfaceConfigCatalogEntity(
          name: 'grl_x', description: 'X', kind: 'String', defaultContent: '', scope: 'I');
      expect(await rig.call(() => ds.getConfigs(30)), ['GET http://erp/api/interfaces/30/configs']);
      expect(await rig.call(() => ds.saveConfig(30, config)), ['PUT http://erp/api/interfaces/30/configs/grl_x']);
      expect(await rig.call(() => ds.deleteConfig(30, 'grl_x')), ['DELETE http://erp/api/interfaces/30/configs/grl_x']);
    });
  });

  test('licença do estabelecimento: auth-api (/v1/institutions/:id/interfaces)', () async {
    final rig = _Rig();
    final ds = InstitutionLicenseDatasource(client: rig.auth);
    expect(await rig.call(() => ds.getInterfaces(3)), ['GET http://auth/v1/institutions/3/interfaces']);
    expect(await rig.call(() => ds.setInterface(3, 30, true)), ['PUT http://auth/v1/institutions/3/interfaces/30']);
  });

  test('"Interfaces dos clientes": auth-api (/v1/institution-interfaces)', () async {
    final rig = _Rig();
    final ds = InstitutionInterfacesDatasourceImpl(client: rig.auth);
    expect((await rig.call(() => ds.list(''))).single, startsWith('GET http://auth/v1/institution-interfaces?'));
    expect(await rig.call(() => ds.getInterfaces(3)), ['GET http://auth/v1/institution-interfaces/3']);
    expect(await rig.call(() => ds.setInterface(3, 30, false)),
        ['PUT http://auth/v1/institution-interfaces/3/interfaces/30']);
  });

  test('pesquisa avançada de usuários, privilégios e interfaces: auth-api (/v1/<módulo>/search-criteria)', () async {
    final rig = _Rig();
    for (final module in ['users', 'privileges', 'interfaces']) {
      final ds = AuthSearchCriteriaDatasourceImpl(client: rig.auth, basePath: '/v1/$module');
      expect(await rig.call(ds.criteria), ['GET http://auth/v1/$module/search-criteria']);
    }
    // a busca do estabelecimento (lookup servido pelo critério de usuários)
    final users = AuthSearchCriteriaDatasourceImpl(client: rig.auth, basePath: '/v1/users');
    expect(await rig.call(() => users.lookup('/v1/users/institution-lookup', 'ma')),
        ['GET http://auth/v1/users/institution-lookup?filter=ma']);
    // o lookup do setes-api não vale na auth-api (fora do módulo)
    expect(() => users.lookup('/api/users/institution-lookup', ''), throwsArgumentError);
  });

  group('aba Usuários do estabelecimento', () {
    setUpAll(() {
      final json = jsonDecode(File('assets/translations/pt.json').readAsStringSync()) as Map<String, dynamic>;
      Localization.load(const Locale('pt'), translations: Translations(json));
    });

    testWidgets('lista e ficha na auth-api; editar vai ao setes-api (UserPersonDatasource)', (tester) async {
      final users = _FakeUsers();
      final person = _FakePerson();
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(body: InstitutionUsersTab(institutionId: 3, datasource: users, personDatasource: person))));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ana'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();
      expect(users.calls, ['getList 3', 'get 9 3', 'getList 3']);
      expect(person.calls, ['put 9 3']);
    });

    testWidgets('criar vai ao setes-api com o vínculo implícito (institutionId + kind)', (tester) async {
      final users = _FakeUsers();
      final person = _FakePerson();
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(body: InstitutionUsersTab(institutionId: 3, datasource: users, personDatasource: person))));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'Bia');
      await tester.enterText(fields.at(1), 'bia');
      await tester.enterText(fields.at(2), 'bia@x.com');
      await tester.enterText(fields.at(3), 'Gestao#2027Forte');
      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();
      expect(person.calls, ['post bia@x.com 3 admin']);
      expect(users.calls.where((c) => c.startsWith('get ')), isEmpty);
    });
  });
}

class _FakeUsers implements UserDatasource {
  final calls = <String>[];

  @override
  Future<PagedResult<UserListItem>> getList(String filter,
      {int? institutionId,
      int page = 1,
      int? pageSize,
      SearchCriteriaValues criteria = SearchCriteriaValues.empty}) async {
    calls.add('getList $institutionId');
    return PagedResult(
        items: const [UserListItem(id: 9, name: 'Ana', email: 'ana@x.com', kind: 'admin')], total: 1, page: 1, pageSize: 50);
  }

  @override
  Future<UserEntity> get(int id, {int? institutionId}) async {
    calls.add('get $id $institutionId');
    return const UserEntity(
        id: 9, nameCompany: 'Ana', nickTrade: 'ana', email: 'ana@x.com', active: true, hasCredential: true);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

class _FakePerson implements UserPersonDatasource {
  final calls = <String>[];

  @override
  Future<int> post(UserEntity user, {int? institutionId, String? kind}) async {
    calls.add('post ${user.email} $institutionId $kind');
    return 10;
  }

  @override
  Future<void> put(UserEntity user, {int? institutionId}) async {
    calls.add('put ${user.id} $institutionId');
  }

  @override
  Future<int> create(UserEntity user) async {
    calls.add('create ${user.email}');
    return 10;
  }

  @override
  Future<void> update(UserEntity user) async {
    calls.add('update ${user.id}');
  }
}
