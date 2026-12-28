// CONV.E1.P2 (mudança 1; D-UC8/D-UC7): a "minha senha" do titular logado vai à auth-api, em `/v1/my-password/code` (a senha atual,
// 202) e `/v1/my-password` (o código e a senha nova, 200 com `reauth`), as duas COM o Bearer da sessão (não estão na lista das rotas
// públicas). As recusas chegam como `Left` com o `code` e os `fields` do envelope; a recusa da senha atual (422) NÃO derruba a sessão.
// Respostas copiadas da auth-api `main` ad69413 (`src/login/auth.routes.ts:419-468`, `src/login/auth.service.ts:951-955,1012-1041`).
// Nada fala com servidor: MockClient do package:http.

import 'dart:convert';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response _json(int status, Object body) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

void main() {
  late List<String> calls;
  late ProductToken session;
  late http.Response Function(http.Request req) answer;

  AuthRepositoryImpl repo() {
    final auth = AuthApiClient(
        client: MockClient((req) async {
          calls.add('${req.method} ${req.url.path} ${req.headers['Authorization']} ${req.body}');
          return answer(req);
        }),
        baseUrl: 'http://auth',
        session: session);
    final erp = ApiClient(client: MockClient((_) async => _json(404, {})), baseUrl: 'http://erp', session: session);
    return AuthRepositoryImpl(datasource: AuthRemoteDatasource(client: auth), meDatasource: SessionMeDatasource(client: erp));
  }

  setUp(() {
    calls = [];
    session = ProductToken()..value = 'SESSAO';
    answer = (req) => req.url.path == '/v1/my-password/code' ? _json(202, {'ok': true}) : _json(200, {'ok': true, 'reauth': true});
  });

  test('(a)(b) o pedido do código e a troca vão à auth-api com o Bearer da sessão, nos corpos da rota', () async {
    final r = repo();
    expect((await r.requestMyPasswordCode('Atual#Senha1')).isRight(), isTrue);
    expect((await r.changeMyPassword('123456', 'Nova#Senha9')).isRight(), isTrue);
    expect(calls, [
      'POST /v1/my-password/code Bearer SESSAO {"currentPassword":"Atual#Senha1"}',
      'POST /v1/my-password Bearer SESSAO {"code":"123456","newPassword":"Nova#Senha9"}',
    ]);
  });

  test('(c) a senha atual recusada (422 MY_PASSWORD_REFUSED) vira Left com o código, o texto e o campo, e a sessão continua', () async {
    answer = (_) => _json(422, {
          'error': 'Senha atual incorreta. Depois de várias tentativas a conta fica bloqueada por alguns minutos.',
          'code': 'MY_PASSWORD_REFUSED',
          'fields': [{'field': 'currentPassword', 'message': 'Senha atual incorreta.'}],
        });
    final failure = (await repo().requestMyPasswordCode('errada')).fold((f) => f, (_) => throw StateError('devia recusar'));
    expect([failure.statusCode, failure.code, failure.fieldMessage('currentPassword')], [422, 'MY_PASSWORD_REFUSED', 'Senha atual incorreta.']);
    expect(failure.message, startsWith('Senha atual incorreta'));
    expect(session.value, 'SESSAO');
  });

  test('(d) o teto de códigos (429 MY_PASSWORD_CODE_CAPPED) vira Left sem campo', () async {
    answer = (_) => _json(429, {'error': 'Muitos códigos pedidos para esta conta — peça de novo mais tarde', 'code': 'MY_PASSWORD_CODE_CAPPED'});
    final failure = (await repo().requestMyPasswordCode('Atual#Senha1')).fold((f) => f, (_) => throw StateError('devia recusar'));
    expect([failure.statusCode, failure.code, failure.fields], [429, 'MY_PASSWORD_CODE_CAPPED', isEmpty]);
    expect(session.value, 'SESSAO');
  });

  test('(e) a política (400 no newPassword) e o código inválido (422 no code) chegam no Failure.fields', () async {
    answer = (_) => _json(400, {
          'error': 'A senha não pode conter o seu e-mail',
          'code': 'VALIDATION_FAILED',
          'fields': [{'field': 'newPassword', 'message': 'A senha não pode conter o seu e-mail'}],
        });
    final policy = (await repo().changeMyPassword('123456', 'joao1234')).fold((f) => f, (_) => throw StateError('devia recusar'));
    expect(policy.fieldMessage('newPassword'), 'A senha não pode conter o seu e-mail');

    answer = (_) => _json(422, {
          'error': 'Código inválido ou expirado',
          'code': 'MY_PASSWORD_CODE_INVALID',
          'fields': [{'field': 'code', 'message': 'Código inválido ou expirado'}],
        });
    final code = (await repo().changeMyPassword('000000', 'Nova#Senha9')).fold((f) => f, (_) => throw StateError('devia recusar'));
    expect([code.code, code.fieldMessage('code')], ['MY_PASSWORD_CODE_INVALID', 'Código inválido ou expirado']);
    expect(session.value, 'SESSAO');
  });

  test('o 2xx fora do envelope { ok: true } é falha técnica da auth-api, nunca "senha trocada" calado', () async {
    answer = (_) => http.Response('<html>proxy</html>', 200);
    final failure = (await repo().changeMyPassword('123456', 'Nova#Senha9')).fold((f) => f, (_) => throw StateError('devia recusar'));
    expect(failure.code, ClientFailureCodes.invalidResponse);
  });
}
