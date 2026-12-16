// setes-app:PROD.E3.P1.T2 — o app lê `sourceKind` e `catalogOwner` do bloco
// `context` da sessão (login e GET /api/core/me). D-PR77: a guarda saiu —
// o SessionContext só INFORMA a tela; nada trava por causa da origem.
// O dono sai de `catalogOwner` (derivado pela API — D-PR70), nunca da letra.

import 'dart:convert';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
// ignore: depend_on_referenced_packages
import 'package:http/testing.dart';
import 'package:setes_web/app/shared/session/session_context.dart';

void main() {
  test('origem D / dono desktop: o catálogo é do ERP Desktop', () {
    final session = SessionContext()
      ..applyJson({'isSalesman': false, 'sourceKind': 'D', 'catalogOwner': 'desktop'});
    expect(session.sourceKind, 'D');
    expect(session.catalogOwner, 'desktop');
    expect(session.isCatalogDesktopOwned, isTrue);
    expect(session.isSalesman, isFalse);
  });

  test('origem W / dono web: o catálogo não é do ERP Desktop', () {
    final session = SessionContext()
      ..applyJson({'isSalesman': true, 'sourceKind': 'W', 'catalogOwner': 'web'});
    expect(session.sourceKind, 'W');
    expect(session.catalogOwner, 'web');
    expect(session.isCatalogDesktopOwned, isFalse);
    expect(session.isSalesman, isTrue);
  });

  test('o dono sai de catalogOwner, nunca da letra: D sem dono informado não vira desktop', () {
    final session = SessionContext()..applyJson({'sourceKind': 'D'});
    expect(session.sourceKind, 'D');
    expect(session.catalogOwner, isNull);
    expect(session.isCatalogDesktopOwned, isFalse);
  });

  test('bloco sem os campos, com null ou com tipo errado: nulos e falso (API antiga não quebra)', () {
    final session = SessionContext()..applyJson({'isSalesman': true});
    expect([session.sourceKind, session.catalogOwner, session.isCatalogDesktopOwned], [null, null, false]);

    session.applyJson({'sourceKind': null, 'catalogOwner': null});
    expect([session.sourceKind, session.catalogOwner, session.isCatalogDesktopOwned], [null, null, false]);

    session.applyJson({'sourceKind': 1, 'catalogOwner': true});
    expect([session.sourceKind, session.catalogOwner, session.isCatalogDesktopOwned], [null, null, false]);

    session.applyJson(null);
    expect([session.sourceKind, session.catalogOwner, session.isCatalogDesktopOwned], [null, null, false]);
  });

  test('nova sessão sobrescreve a anterior e clear() zera', () {
    final session = SessionContext()
      ..applyJson({'sourceKind': 'D', 'catalogOwner': 'desktop'})
      ..applyJson({'sourceKind': 'W', 'catalogOwner': 'web'});
    expect(session.isCatalogDesktopOwned, isFalse);

    session
      ..applyJson({'sourceKind': 'D', 'catalogOwner': 'desktop'})
      ..clear();
    expect([session.sourceKind, session.catalogOwner, session.isCatalogDesktopOwned], [null, null, false]);
  });

  test('applyJson e clear avisam os ouvintes', () {
    final session = SessionContext();
    var calls = 0;
    session.addListener(() => calls++);
    session.applyJson({'sourceKind': 'D', 'catalogOwner': 'desktop'});
    session.clear();
    expect(calls, 2);
  });

  // AUTH.E3.P1.T3: com o login na auth-api (que devolve `context: { profile }`, sem `isSalesman`), os fatos da sessão vêm do
  // setes-api — pelo caminho público que a Home usa (`GetMeUsecase` → `SessionContext.applyJson`, home_page.dart:72).
  test('AUTH.E3.P1.T3: depois do login na auth-api, vendedor, origem e dono vêm do /api/core/me do setes-api', () async {
    http.Response json(Object body) => http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
    final token = ProductToken();
    final authCalls = <String>[];
    final erpCalls = <String>[];
    final auth = AuthApiClient(
        client: MockClient((req) async {
          authCalls.add(req.url.path);
          return json({'ok': true, 'token': 'FINAL', 'context': {'profile': 'admin'}});
        }),
        baseUrl: 'http://auth',
        session: token);
    final erp = ApiClient(
        client: MockClient((req) async {
          erpCalls.add(req.url.path);
          return json({
            'ok': true,
            'data': {'userId': 3, 'name': 'Ana', 'role': 'user', 'institutionId': 7,
              'context': {'isSalesman': true, 'sourceKind': 'D', 'catalogOwner': 'desktop'}},
          });
        }),
        baseUrl: 'http://erp',
        session: token);
    final repo = AuthRepositoryImpl(datasource: AuthRemoteDatasource(client: auth), meDatasource: SessionMeDatasource(client: erp));

    final login = (await repo.login('a@b.c', 'x')).getOrElse(() => throw StateError('login'));
    expect(login.context, {'profile': 'admin'}); // a auth-api não traz o vendedor
    token.value = login.token;

    final session = SessionContext();
    (await GetMeUsecase(repository: repo)()).fold((_) => fail('me falhou'), (me) => session.applyJson(me.context));
    expect([session.isSalesman, session.sourceKind, session.catalogOwner], [true, 'D', 'desktop']);
    expect(authCalls, ['/v1/login']);
    expect(erpCalls, ['/api/core/me']);
  });
}
