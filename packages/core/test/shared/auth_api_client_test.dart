// AUTH.E3.P1 (mudança 2; D-AU7 + D-F148): a auth-api é a EMISSORA do token
// desde a A2. O 401 dela com o token da sessão expira a sessão; o 401 do
// setes-api pergunta a ela (por `GET /v1/access`) antes. O cliente dela tolera
// a resposta sem `ok` da `/v1/access` (escolha da ficha). Nada fala com
// servidor: MockClient do package:http.

import 'dart:convert';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response _json(int status, Object body) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

/// O corpo da `GET /v1/access` da auth-api v0.4.0 (`src/verdict/verdict.ts:64-67`): sem `ok`.
const _access = {'profile': 'admin', 'vendor': false, 'isSuper': false, 'isAdmin': true, 'interfaces': <Object>[]};

void main() {
  test('o 401 da auth-api com o token da sessão EXPIRA a sessão (ela é a emissora)', () async {
    final session = ProductToken()..value = 'T';
    var expired = 0;
    session.addExpiredListener(() => expired++);
    final auth = AuthApiClient(
        client: MockClient((_) async => _json(401, {'error': 'Sessão revogada', 'code': 'SESSION_REVOKED'})),
        baseUrl: 'http://auth',
        session: session);
    await expectLater(auth.get('/v1/users'), throwsA(isA<UnauthorizedFailure>()));
    expect([expired, session.value], [1, null]);
  });

  test('o 401 do setes-api pergunta à auth-api (GET /v1/access, mesmo Bearer) e NÃO expira quando ela aceita', () async {
    final session = ProductToken()..value = 'T';
    var expired = 0;
    session.addExpiredListener(() => expired++);
    final authCalls = <String>[];
    final auth = AuthApiClient(
        client: MockClient((req) async {
          authCalls.add('${req.method} ${req.url.path} ${req.headers['Authorization']}');
          return _json(200, _access);
        }),
        baseUrl: 'http://auth',
        session: session);
    session.confirmer = auth.sessionAlive; // como o AppWidget liga
    final erp = ApiClient(
        client: MockClient((_) async => _json(401, {'error': 'Token assinado com chave desconhecida', 'code': 'UNAUTHORIZED'})),
        baseUrl: 'http://erp',
        session: session);
    await expectLater(erp.get('/api/customers'),
        throwsA(isA<Failure>().having((f) => f.code, 'code', ClientFailureCodes.sessionNotAccepted)));
    expect(authCalls, ['GET /v1/access Bearer T']);
    expect([expired, session.value], [0, 'T']);
  });

  test('o 401 do setes-api expira a sessão só quando a auth-api TAMBÉM recusa', () async {
    final session = ProductToken()..value = 'T';
    var expired = 0;
    session.addExpiredListener(() => expired++);
    final auth = AuthApiClient(
        client: MockClient((_) async => _json(401, {'error': 'Sessão revogada', 'code': 'SESSION_REVOKED'})),
        baseUrl: 'http://auth',
        session: session);
    session.confirmer = auth.sessionAlive;
    final erp = ApiClient(
        client: MockClient((_) async => _json(401, {'error': 'Token expirado', 'code': 'UNAUTHORIZED'})),
        baseUrl: 'http://erp',
        session: session);
    await expectLater(erp.get('/api/customers'), throwsA(isA<UnauthorizedFailure>()));
    expect([expired, session.value], [1, null]);
  });

  test('a GET /v1/access de 200 SEM `ok` passa (envelope tolerante) e o sessionAlive diz viva', () async {
    final auth = AuthApiClient(
        client: MockClient((_) async => _json(200, _access)),
        baseUrl: 'http://auth',
        session: ProductToken()..value = 'T');
    expect((await auth.get('/v1/access'))['profile'], 'admin');
    expect(await auth.sessionAlive(), isTrue);
  });

  test('erro que não é 401 (rede, 503) não prova a morte: o sessionAlive diz viva', () async {
    final auth = AuthApiClient(
        client: MockClient((_) async => _json(503, {'error': 'Serviço indisponível', 'code': 'SESSION_UNAVAILABLE'})),
        baseUrl: 'http://auth',
        session: ProductToken()..value = 'T');
    expect(await auth.sessionAlive(), isTrue);
  });

  test('sem base (AUTH_API_URL fora do build) é falha de configuração, nunca rede', () async {
    final auth = AuthApiClient(client: MockClient((_) async => _json(200, _access)), baseUrl: '', session: ProductToken());
    await expectLater(auth.get('/v1/access'),
        throwsA(isA<Failure>().having((f) => f.code, 'code', ClientFailureCodes.configuration)));
    expect(AuthApiClient(session: ProductToken()).serviceLabel, 'auth-api');
  });
}
