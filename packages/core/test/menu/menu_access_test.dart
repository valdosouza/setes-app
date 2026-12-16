// AUTH.E3.P2 (mudança 2; D-AU1/D-AU2 + D-AU3 (3)): o menu do app = o ARRANJO do setes-api (`GET /api/core/menus`) com o VEREDITO da
// auth-api (`GET /v1/access`). Fica a tela que o veredito lista com VISUALIZAR, com os verbos DELE (os botões), mesmo quando o setes-api
// manda outros; tela sem chave fica fora; módulo vazio sai; a tela em dois módulos (MENU.E3.P1) segue nos dois; falha de qualquer lado
// é falha, nunca menu vazio. O veredito é o do contrato da auth-api (`contract/access-vector.json`: `AUTH_API_DIR` ou a pasta irmã
// `../../../auth-api`). Nada fala com servidor: um MockClient por base.

import 'dart:convert';
import 'dart:io';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response _json(int status, Object body) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

Map<String, Map<String, dynamic>> _vectorResponses() {
  final dir = Platform.environment['AUTH_API_DIR'] ?? '../../../auth-api';
  final file = File('$dir/contract/access-vector.json');
  if (!file.existsSync()) throw StateError('vetor da auth-api não encontrado em ${file.path} (defina AUTH_API_DIR)');
  final json = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  return {
    for (final c in (json['cases'] as List).cast<Map<String, dynamic>>())
      c['name'] as String: c['response'] as Map<String, dynamic>,
  };
}

const _allVerbs = ['INSERIR', 'ALTERAR', 'VISUALIZAR', 'EXCLUIR'];

Map<String, Object?> _screen(int id, String? key) =>
    {'id': id, 'description': 'Tela $id', 'i18nKey': key, 'buttonAction': null, 'imgIndex': null, 'privileges': _allVerbs};

/// O arranjo do setes-api da ficha (§6, mudança 2): todas as telas com os quatro verbos.
final _arrangement = {
  'ok': true,
  'data': [
    {
      'module': {'id': 1, 'description': 'Cadastros', 'icon': 'person'},
      'interfaces': [_screen(10, 'customers'), _screen(12, 'reports')],
    },
    {
      'module': {'id': 2, 'description': 'Vendas', 'icon': null},
      'interfaces': [_screen(11, 'sales'), _screen(10, 'customers')],
    },
    {
      'module': {'id': 3, 'description': 'Relatórios', 'icon': null},
      'interfaces': [_screen(12, 'reports'), _screen(99, null)],
    },
    {
      'module': {'id': null, 'description': 'Super', 'icon': null},
      'interfaces': [_screen(14, 'institution-interfaces')],
    },
  ],
};

AccessMenuRepository _repo({required MockClient erp, required MockClient auth}) {
  final session = ProductToken()..value = 'T';
  return AccessMenuRepository(
    arrangement: MenuRepositoryImpl(
        datasource: MenuRemoteDatasource(client: ApiClient(client: erp, baseUrl: 'http://erp', session: session))),
    access: AccessRepositoryImpl(
        datasource: AccessRemoteDatasource(client: AuthApiClient(client: auth, baseUrl: 'http://auth', session: session))),
  );
}

MockClient _erpOk() => MockClient((req) async {
      expect(req.url.toString(), 'http://erp/api/core/menus');
      return _json(200, _arrangement);
    });

MockClient _authWith(Map<String, dynamic> response) => MockClient((req) async {
      expect(req.url.toString(), 'http://auth/v1/access');
      return _json(200, response);
    });

/// O menu como texto: `Módulo: chave[verbos]`, na ordem.
List<String> _render(List<MenuModule> menu) => [
      for (final m in menu)
        for (final i in m.interfaces) '${m.description}: ${i.i18nKey}[${i.privileges.join(',')}]',
    ];

Future<List<MenuModule>> _menu(AccessMenuRepository repo) async =>
    (await repo.getMenus()).fold((l) => fail('falhou: ${l.code} ${l.message}'), (r) => r);

void main() {
  final responses = _vectorResponses();

  test('caso "user": só customers, com os verbos da auth-api (não os do setes-api), nos dois módulos onde está', () async {
    final menu = await _menu(_repo(erp: _erpOk(), auth: _authWith(responses['user']!)));
    expect(_render(menu), [
      'Cadastros: customers[INSERIR,VISUALIZAR]',
      'Vendas: customers[INSERIR,VISUALIZAR]',
    ]);
    // sales tem só CONFIGURAR (sem VISUALIZAR); reports e a tela sem chave não estão no veredito; Relatórios e Super ficaram vazios
    expect(menu.map((m) => m.description), ['Cadastros', 'Vendas']);
    expect(menu.first.interfaces.single.can('ALTERAR'), isFalse);
    expect(menu.first.interfaces.single.can('EXCLUIR'), isFalse);
  });

  test('caso "admin": customers e sales com os verbos da auth-api; Relatórios e Super fora', () async {
    final menu = await _menu(_repo(erp: _erpOk(), auth: _authWith(responses['admin']!)));
    expect(_render(menu), [
      'Cadastros: customers[INSERIR,ALTERAR,VISUALIZAR]',
      'Vendas: sales[VISUALIZAR,CONFIGURAR]',
      'Vendas: customers[INSERIR,ALTERAR,VISUALIZAR]',
    ]);
  });

  test('caso "super": customers, sales e institution-interfaces (grupo padrão Super); Relatórios fora', () async {
    final menu = await _menu(_repo(erp: _erpOk(), auth: _authWith(responses['super']!)));
    expect(_render(menu), [
      'Cadastros: customers[INSERIR,VISUALIZAR]',
      'Vendas: sales[VISUALIZAR,CONFIGURAR]',
      'Vendas: customers[INSERIR,VISUALIZAR]',
      'Super: institution-interfaces[ALTERAR,VISUALIZAR]',
    ]);
    expect(menu.last.id, isNull, reason: 'o grupo padrão segue sem id, como vem do setes-api');
  });

  test('o resto do item e do módulo é o do arranjo (id, descrição, ícone, ordem)', () async {
    final menu = await _menu(_repo(erp: _erpOk(), auth: _authWith(responses['admin']!)));
    expect([menu.first.id, menu.first.description, menu.first.icon], [1, 'Cadastros', 'person']);
    expect([menu.first.interfaces.single.id, menu.first.interfaces.single.description], [10, 'Tela 10']);
  });

  test('a /v1/access falhando (503) é falha, nunca menu vazio', () async {
    final result = await _repo(
      erp: _erpOk(),
      auth: MockClient((_) async => _json(503, {'error': 'Serviço indisponível', 'code': 'SESSION_UNAVAILABLE'})),
    ).getMenus();
    expect(result.fold((l) => [l.statusCode, l.code], (r) => r), [503, 'SESSION_UNAVAILABLE']);
  });

  test('a /v1/access fora do contrato é falha de leitura da auth-api, nunca menu vazio', () async {
    final result = await _repo(erp: _erpOk(), auth: _authWith({'profile': 'admin'})).getMenus();
    expect(result.fold((l) => [l.code, l.supportRef], (r) => r),
        [ClientFailureCodes.invalidResponse, invalidResponseCode('auth-api')]);
  });

  test('o /api/core/menus falhando é falha, nunca menu vazio (mesmo com o veredito certo)', () async {
    final result = await _repo(
      erp: MockClient((_) async => _json(500, {'error': 'Erro interno', 'code': 'INTERNAL'})),
      auth: _authWith(responses['admin']!),
    ).getMenus();
    expect(result.fold((l) => [l.statusCode, l.code], (r) => r), [500, 'INTERNAL']);
  });

  test('applyAccess puro: veredito vazio = menu vazio (o usuário sem tela nenhuma), e a tela sem chave nunca entra', () {
    const arrangement = [
      MenuModule(id: 1, description: 'A', interfaces: [
        MenuInterface(id: 1, description: 'sem chave', privileges: _allVerbs),
        MenuInterface(id: 2, description: 'chave vazia', i18nKey: '', privileges: _allVerbs),
      ]),
    ];
    const nothing = SessionAccess(profile: 'user', vendor: false, isSuper: false, isAdmin: false);
    expect(applyAccess(arrangement, nothing), isEmpty);
    const everything = SessionAccess(profile: 'admin', vendor: false, isSuper: false, isAdmin: true, interfaces: [
      AccessInterface(interfaceId: 1, interfaceKey: '', privileges: ['VISUALIZAR']),
    ]);
    expect(applyAccess(arrangement, everything), isEmpty);
  });
}
