// AUTH.E3.P2 (mudança 1; D-AU3 (3)): o veredito da sessão vem da `GET /v1/access` da auth-api — o perfil, o "sou admin ou super" e os
// verbos por tela. As respostas são as do CONTRATO da auth-api (`contract/access-vector.json`, lido do repositório dela, só leitura:
// `AUTH_API_DIR` ou a pasta irmã `../../../auth-api`; sem o arquivo, falha alto). Corpo fora do contrato e falha da rota viram erro,
// nunca um acesso vazio (a lista vazia diria "sem acesso"). Nada fala com servidor: MockClient do package:http.

import 'dart:convert';
import 'dart:io';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response _json(int status, Object body) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

/// Os casos do vetor do contrato da auth-api (`super`, `admin`, `user`).
List<Map<String, dynamic>> _vectorCases() {
  final dir = Platform.environment['AUTH_API_DIR'] ?? '../../../auth-api';
  final file = File('$dir/contract/access-vector.json');
  if (!file.existsSync()) throw StateError('vetor da auth-api não encontrado em ${file.path} (defina AUTH_API_DIR)');
  final json = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  return (json['cases'] as List).cast<Map<String, dynamic>>();
}

AccessRepositoryImpl _repo(MockClient client, {ProductToken? session}) => AccessRepositoryImpl(
    datasource: AccessRemoteDatasource(
        client: AuthApiClient(client: client, baseUrl: 'http://auth', session: session ?? (ProductToken()..value = 'T'))));

Future<Failure> _left(AccessRepositoryImpl repo) async =>
    (await repo.getAccess()).fold((l) => l, (r) => fail('esperava falha, veio $r'));

void main() {
  final cases = _vectorCases();

  test('o vetor tem os três perfis do contrato', () {
    expect(cases.map((c) => c['name']), containsAll(['super', 'admin', 'user']));
  });

  for (final c in cases) {
    test('caso "${c['name']}" do vetor: a resposta vira o SessionAccess do contrato, lido na base da auth-api', () async {
      final calls = <String>[];
      final response = c['response'] as Map<String, dynamic>;
      final repo = _repo(MockClient((req) async {
        calls.add('${req.method} ${req.url} ${req.headers['Authorization']}');
        return _json(200, response);
      }));

      final access = (await repo.getAccess()).fold((l) => fail('falhou: ${l.code} ${l.message}'), (r) => r);

      expect(calls, ['GET http://auth/v1/access Bearer T']);
      expect(access.profile, response['profile']);
      expect(access.vendor, response['vendor']);
      expect(access.isSuper, response['isSuper']);
      expect(access.isAdmin, response['isAdmin']);
      final expected = (response['interfaces'] as List).cast<Map<String, dynamic>>();
      expect(access.interfaces.map((i) => [i.interfaceId, i.interfaceKey, i.privileges]).toList(),
          expected.map((i) => [i['interfaceId'], i['interfaceKey'], (i['privileges'] as List).cast<String>()]).toList());
      for (final i in expected) {
        expect(access.privilegesOf(i['interfaceKey'] as String), (i['privileges'] as List).cast<String>());
      }
      expect(access.privilegesOf('fora-do-veredito'), isEmpty);
      expect(access.privilegesOf(null), isEmpty);
    });
  }

  test('o "sou admin ou super" é o da auth-api, por perfil', () async {
    final byName = {for (final c in cases) c['name']: c['response'] as Map<String, dynamic>};
    Future<SessionAccess> read(String name) async =>
        (await _repo(MockClient((_) async => _json(200, byName[name]!))).getAccess()).fold((l) => fail('$l'), (r) => r);
    final superAccess = await read('super');
    final admin = await read('admin');
    final user = await read('user');
    expect([superAccess.isSuper, superAccess.isAdmin], [true, true]);
    expect([admin.isSuper, admin.isAdmin], [false, true]);
    expect([user.isSuper, user.isAdmin], [false, false]);
  });

  group('corpo fora do contrato é erro de LEITURA da auth-api, nunca acesso vazio (D-F210)', () {
    const ok = {
      'profile': 'admin',
      'vendor': false,
      'isSuper': false,
      'isAdmin': true,
      'interfaces': [
        {'interfaceId': 10, 'interfaceKey': 'customers', 'privileges': ['VISUALIZAR']},
      ],
    };
    Map<String, dynamic> without(String field) => Map<String, dynamic>.of(ok)..remove(field);
    Map<String, dynamic> withField(String field, Object? value) => Map<String, dynamic>.of(ok)..[field] = value;
    Map<String, dynamic> withItem(Map<String, Object?> item) => withField('interfaces', [item]);

    final broken = <String, Object>{
      'sem interfaces': without('interfaces'),
      'interfaces que não é lista': withField('interfaces', {'customers': ['VISUALIZAR']}),
      'profile desconhecido': withField('profile', 'root'),
      'profile ausente': without('profile'),
      'isSuper ausente': without('isSuper'),
      'isAdmin em texto': withField('isAdmin', 'true'),
      'vendor nulo': withField('vendor', null),
      'item sem interfaceKey': withItem({'interfaceId': 10, 'privileges': ['VISUALIZAR']}),
      'item com interfaceId em texto': withItem({'interfaceId': '10', 'interfaceKey': 'customers', 'privileges': ['VISUALIZAR']}),
      'item com privileges em texto': withItem({'interfaceId': 10, 'interfaceKey': 'customers', 'privileges': 'VISUALIZAR'}),
      'item com privilege que não é texto': withItem({'interfaceId': 10, 'interfaceKey': 'customers', 'privileges': [3]}),
      'item que não é objeto': withField('interfaces', ['customers']),
      'corpo que não é objeto (lista)': <Object>[ok],
    };
    broken.forEach((name, body) {
      test(name, () async {
        final f = await _left(_repo(MockClient((_) async => _json(200, body))));
        expect(f.code, ClientFailureCodes.invalidResponse);
        expect(f.supportRef, invalidResponseCode('auth-api'));
      });
    });

    test('o corpo certo passa (controle)', () async {
      final access = (await _repo(MockClient((_) async => _json(200, ok))).getAccess()).fold((l) => fail('$l'), (r) => r);
      expect(access.privilegesOf('customers'), ['VISUALIZAR']);
    });
  });

  test('503 SESSION_UNAVAILABLE é falha com o código do servidor, nunca acesso vazio', () async {
    final f = await _left(_repo(MockClient(
        (_) async => _json(503, {'error': 'Serviço indisponível — tente novamente', 'code': 'SESSION_UNAVAILABLE'}))));
    expect([f.statusCode, f.code], [503, 'SESSION_UNAVAILABLE']);
  });

  test('401 é UnauthorizedFailure e EXPIRA a sessão (a auth-api é a emissora)', () async {
    final session = ProductToken()..value = 'T';
    var expired = 0;
    session.addExpiredListener(() => expired++);
    final f = await _left(_repo(
        MockClient((_) async => _json(401, {'error': 'Sessão revogada', 'code': 'SESSION_REVOKED'})),
        session: session));
    expect(f, isA<UnauthorizedFailure>());
    expect([expired, session.value], [1, null]);
  });
}
