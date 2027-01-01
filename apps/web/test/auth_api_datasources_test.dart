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
import 'package:easy_localization/easy_localization.dart';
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
import 'package:setes_web/app/shared/users/datasource/user_datasource.dart';
import 'package:setes_web/app/shared/users/datasource/user_person_datasource.dart';
import 'package:setes_web/app/shared/users/entity/user_entity.dart';
import 'package:setes_web/app/shared/users/user_admission.dart';
import 'package:setes_widgets/setes_widgets.dart';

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

void main() {
  group('usuários', () {
    test('lista, ficha, privilégios e vínculos: auth-api (/v1/users)', () async {
      final rig = _Rig();
      final ds = UserDatasourceImpl(client: rig.auth);
      expect((await rig.call(() => ds.getList(const ListRequest()))).single, startsWith('GET http://auth/v1/users?'));
      expect(await rig.call(() => ds.get(9)), ['GET http://auth/v1/users/9']);
      expect(await rig.call(() => ds.get(9, institutionId: 3)), ['GET http://auth/v1/users/9?institutionId=3']);
      expect(await rig.call(() => ds.getPrivileges(9)), ['GET http://auth/v1/users/9/privileges']);
      expect(await rig.call(() => ds.setPrivileges(9, 30, [6, 2])), ['PUT http://auth/v1/users/9/privileges/30']);
      expect(await rig.call(() => ds.getInstitutions(9)), ['GET http://auth/v1/users/9/institutions']);
      expect(await rig.call(() => ds.setInstitutions(9, [(institutionId: 3, kind: 'admin')])),
          ['PUT http://auth/v1/users/9/institutions']);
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
    expect((await rig.call(() => ds.getList(const ListRequest()))).single, startsWith('GET http://auth/v1/privileges?'));
    expect(await rig.call(() => ds.post(const PrivilegeEntity(id: 0, description: 'X'))), ['POST http://auth/v1/privileges']);
    expect(await rig.call(() => ds.put(const PrivilegeEntity(id: 4, description: 'X'))), ['PUT http://auth/v1/privileges/4']);
    expect(await rig.call(() => ds.delete(4)), ['DELETE http://auth/v1/privileges/4']);
  });

  group('interfaces', () {
    test('lista, criar, editar, apagar e o catálogo de privilégios: auth-api', () async {
      final rig = _Rig();
      final ds = InterfaceDatasourceImpl(client: rig.auth);
      expect((await rig.call(() => ds.getList(const ListRequest()))).single, startsWith('GET http://auth/v1/interfaces?'));
      expect(await rig.call(() => ds.post(const InterfaceEntity(id: 0, description: 'X'))), ['POST http://auth/v1/interfaces']);
      expect(await rig.call(() => ds.put(const InterfaceEntity(id: 30, description: 'X'))), ['PUT http://auth/v1/interfaces/30']);
      expect(await rig.call(() => ds.delete(30)), ['DELETE http://auth/v1/interfaces/30']);
      expect(await rig.call(ds.getPrivileges), ['GET http://auth/v1/privileges?pageSize=100']);
    });

    // setes-app:AUTH.E4.P1 (mudança 1 da ficha): a marca "tela só da Setes" no corpo, e lida da auth-api.
    test('a marca vendorOnly vai no corpo do POST e do PUT; sem ela, o PUT não manda a chave', () async {
      final rig = TwoApiRig();
      final ds = InterfaceDatasourceImpl(client: rig.auth);
      rig.on('POST http://auth/v1/interfaces', 201, {
        'ok': true,
        'data': {'id': 31},
      });
      expect(await ds.post(const InterfaceEntity(id: 0, description: 'X', kind: 'T', vendorOnly: 'N')), 31);
      await ds.put(const InterfaceEntity(id: 30, description: 'X', kind: 'T', vendorOnly: 'S'));
      await ds.put(const InterfaceEntity(id: 30, description: 'X', kind: 'T'));
      final bodies = [for (final c in rig.calls) c.body as Map<String, dynamic>];
      expect(rig.lines, ['POST http://auth/v1/interfaces', 'PUT http://auth/v1/interfaces/30', 'PUT http://auth/v1/interfaces/30']);
      expect(bodies[0]['vendorOnly'], 'N');
      expect(bodies[1]['vendorOnly'], 'S');
      expect(bodies[2].containsKey('vendorOnly'), isFalse);
    });

    test('InterfaceEntity.fromJson lê a marca e a deixa nula quando não vem', () {
      expect(InterfaceEntity.fromJson({'id': 1, 'description': 'A', 'vendorOnly': 'S'}).vendorOnly, 'S');
      expect(InterfaceEntity.fromJson({'id': 2, 'description': 'B', 'vendorOnly': 'N'}).vendorOnly, 'N');
      expect(InterfaceEntity.fromJson({'id': 3, 'description': 'C'}).vendorOnly, isNull);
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
    expect((await rig.call(() => ds.list(const ListRequest()))).single, startsWith('GET http://auth/v1/institution-interfaces?'));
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

  // AUTH.E3.P3 (mudança 4 da ficha): a aba cria e edita pelas DUAS APIs, na ordem da D-AU25, com o vínculo implícito
  // (institutionId + kind). A UserAdmission e os datasources são os de verdade, sobre o rig: UM registro, a ordem intercalada à vista.
  group('aba Usuários do estabelecimento (AUTH.E3.P3: as duas APIs, na ordem da D-AU25)', () {
    setUpAll(() {
      final json = jsonDecode(File('assets/translations/pt.json').readAsStringSync()) as Map<String, dynamic>;
      Localization.load(const Locale('pt'), translations: Translations(json));
    });

    const listLine = 'GET http://auth/v1/users?institutionId=3&page=1&pageSize=100';
    const authUsers = 'POST http://auth/v1/users';
    const erpUsers = 'POST http://erp/api/users';
    const actorRequired = {
      'ok': false,
      'error': 'Sem credencial com este e-mail',
      'code': 'ACTOR_REQUIRED',
      'fields': [
        {'field': 'email', 'message': 'Sem credencial com este e-mail'},
      ],
    };

    /// O rig com a lista do estabelecimento 3 respondida [lists] vezes (a abertura e cada recarga): o 9, "Ana", perfil admin.
    TwoApiRig tabRig({int lists = 2}) {
      final rig = TwoApiRig();
      for (var i = 0; i < lists; i++) {
        rig.on('GET http://auth/v1/users', 200, {
          'ok': true,
          'data': [
            {'id': 9, 'name': 'Ana', 'email': 'ana@x.com', 'kind': 'admin', 'active': 'S'},
          ],
          'page': 1,
          'pageSize': 100,
          'total': 1,
        });
      }
      return rig;
    }

    Widget tab(TwoApiRig rig) {
      final access = UserDatasourceImpl(client: rig.auth);
      return MaterialApp(
          home: Scaffold(
              body: InstitutionUsersTab(
                  institutionId: 3,
                  datasource: access,
                  admission: UserAdmission(access: access, person: UserPersonDatasourceImpl(client: rig.erp)))));
    }

    Future<void> fillNew(WidgetTester tester) async {
      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'Bia');
      await tester.enterText(fields.at(1), 'bia');
      await tester.enterText(fields.at(2), 'bia@x.com');
      await tester.enterText(fields.at(3), 'Gestao#2027Forte');
    }

    List<List<Object?>> posts(TwoApiRig rig) => [for (final c in rig.calls) if (c.line.startsWith('POST')) c.pair];

    testWidgets('editar: lista e ficha na auth-api → a pessoa no setes-api → o "ativo" do vínculo na auth-api', (tester) async {
      final rig = tabRig()
        ..on('GET http://auth/v1/users/9', 200, {
          'ok': true,
          'data': {'id': 9, 'nameCompany': 'Ana', 'nickTrade': 'ana', 'email': 'ana@x.com', 'active': 'S', 'hasCredential': true},
        });
      await tester.pumpWidget(tab(rig));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ana'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();
      expect(rig.pairs, [
        [listLine, null],
        ['GET http://auth/v1/users/9?institutionId=3', null],
        ['PUT http://erp/api/users/9', {'nameCompany': 'Ana', 'nickTrade': 'ana', 'email': 'ana@x.com'}],
        ['PUT http://auth/v1/users/9', {'active': 'S', 'institutionId': 3}],
        [listLine, null],
      ]);
    });

    testWidgets('criar: a auth-api, a pessoa no setes-api e o acesso na auth-api, com o vínculo implícito; sem a caixa "Ativo"',
        (tester) async {
      final rig = tabRig()
        ..on(authUsers, 409, actorRequired)
        ..on(erpUsers, 201, {
          'ok': true,
          'data': {'id': 41},
        })
        ..on(authUsers, 201, {
          'ok': true,
          'data': {'outcome': 'admitted', 'userId': 41},
        });
      await tester.pumpWidget(tab(rig));
      await tester.pumpAndSettle();
      await fillNew(tester);
      expect(find.text('forms.user.active'.tr()), findsNothing, reason: 'P-AUTH-12: o usuário nasce ativo');
      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();
      expect(posts(rig), [
        [authUsers, {'email': 'bia@x.com', 'institutionId': 3, 'kind': 'admin'}],
        [erpUsers, {'nameCompany': 'Bia', 'nickTrade': 'bia', 'email': 'bia@x.com'}],
        [
          authUsers,
          {'userId': 41, 'email': 'bia@x.com', 'password': 'Gestao#2027Forte', 'institutionId': 3, 'kind': 'admin'},
        ],
      ]);
      expect(rig.lines.where((line) => line.startsWith('GET http://auth/v1/users/')), isEmpty);
      expect(rig.lines.last, listLine, reason: 'a lista recarrega depois de salvar');
    });

    testWidgets('criar, a 2ª chamada falha (P-AUTH-11): o dialog fica, a mensagem traz o código, nome, apelido e e-mail travam; '
        'salvar de novo faz só a 2ª', (tester) async {
      final rig = tabRig()
        ..on(authUsers, 409, actorRequired)
        ..on(erpUsers, 201, {
          'ok': true,
          'data': {'id': 41},
        })
        ..on(authUsers, 503, {'ok': false, 'error': 'Indisponível'})
        ..on(authUsers, 201, {
          'ok': true,
          'data': {'outcome': 'admitted', 'userId': 41},
        });
      await tester.pumpWidget(tab(rig));
      await tester.pumpAndSettle();
      await fillNew(tester);
      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();
      expect(find.textContaining('código 41'), findsOneWidget, reason: 'o código da pessoa vai à frente da falha');
      await tester.tap(find.text('register.ok'.tr()));
      await tester.pumpAndSettle();
      final readOnly = {
        for (final field in tester.widgetList<SetesTextField>(find.byType(SetesTextField))) field.label: field.readOnly,
      };
      expect([
        readOnly['forms.user.name'.tr()],
        readOnly['forms.user.nick'.tr()],
        readOnly['forms.user.email'.tr()],
        readOnly['forms.user.password'.tr()],
      ], [true, true, true, false]);

      rig.calls.clear();
      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();
      expect(posts(rig), [
        [
          authUsers,
          {'userId': 41, 'email': 'bia@x.com', 'password': 'Gestao#2027Forte', 'institutionId': 3, 'kind': 'admin'},
        ],
      ]);
      expect(find.text('forms.institution.userDialogTitle'.tr()), findsNothing, reason: 'concluído, o dialog fecha');
    });
  });
}
