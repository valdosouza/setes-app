// AUTH.E3.P1 (mudança 3; D-AU1/D-AU7, D-F4): login, seleção de
// estabelecimento, recuperação e troca de senha vão à BASE da auth-api, em
// `/v1/…`; a seleção leva o token de SELEÇÃO e nunca o da sessão; o
// `/api/core/me` (session-context) vai ao setes-api, pelo SessionMeDatasource.
// As respostas copiam as rotas da auth-api v0.4.0 (`src/login/auth.routes.ts:
// 130,196,257,323`). Nada fala com servidor: MockClient do package:http.

import 'dart:convert';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response _json(int status, Object body) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

void main() {
  late List<String> authCalls;
  late List<String> erpCalls;
  late ProductToken session;
  late AuthRepositoryImpl repo;

  setUp(() {
    authCalls = [];
    erpCalls = [];
    session = ProductToken()..value = 'SESSAO';
    final auth = AuthApiClient(
        client: MockClient((req) async {
          authCalls.add('${req.method} ${req.url.host}${req.url.path} ${req.headers['Authorization']} ${req.body}');
          switch (req.url.path) {
            case '/v1/login':
              return _json(200, {
                'ok': true, 'select': true, 'selectionToken': 'SELECAO',
                'institutions': [{'institutionId': 7, 'schemaName': 'setes_7', 'name': 'Loja', 'profile': 'admin'}],
              });
            case '/v1/select-institution':
              return _json(200, {'ok': true, 'token': 'FINAL', 'context': {'profile': 'admin'}});
            default:
              return _json(200, {'ok': true});
          }
        }),
        baseUrl: 'http://auth',
        session: session);
    final erp = ApiClient(
        client: MockClient((req) async {
          erpCalls.add('${req.method} ${req.url.host}${req.url.path} ${req.headers['Authorization']}');
          return _json(200, {
            'ok': true,
            'data': {'userId': 3, 'name': 'Ana', 'role': 'user', 'institutionId': 7, 'context': {'isSalesman': true}},
          });
        }),
        baseUrl: 'http://erp',
        session: session);
    repo = AuthRepositoryImpl(datasource: AuthRemoteDatasource(client: auth), meDatasource: SessionMeDatasource(client: erp));
  });

  test('login, seleção, recuperação e troca de senha vão à auth-api, em /v1, sem o Bearer da sessão (a seleção com o de seleção)', () async {
    final login = (await repo.login('a@b.c', 'x')).getOrElse(() => throw StateError('login falhou'));
    expect(login.selectionToken, 'SELECAO');
    expect((await repo.selectInstitution('SELECAO', 7)).getOrElse(() => ''), 'FINAL');
    expect((await repo.recoveryPassword('a@b.c')).isRight(), isTrue);
    expect((await repo.changePassword('a@b.c', '123456', 'Nova#Senha9')).isRight(), isTrue);
    expect(authCalls, [
      'POST auth/v1/login null {"email":"a@b.c","password":"x"}',
      'POST auth/v1/select-institution Bearer SELECAO {"institutionId":7}',
      'POST auth/v1/recovery-password null {"email":"a@b.c"}',
      'POST auth/v1/change-password null {"email":"a@b.c","code":"123456","newPassword":"Nova#Senha9"}',
    ]);
    expect(erpCalls, isEmpty);
  });

  test('o /api/core/me vai ao setes-api (o session-context é dele) com o Bearer da sessão, nunca à auth-api', () async {
    final me = (await repo.getMe()).getOrElse(() => throw StateError('me falhou'));
    expect([me.userId, me.context?['isSalesman']], [3, true]);
    expect(erpCalls, ['GET erp/api/core/me Bearer SESSAO']);
    expect(authCalls, isEmpty);
  });
}
