// setes-app:AUTH.E3.P3 — o rig das duas APIs (Vault: projetos/setes-app/SUBJECT/AUTH/ficha-auth-e3-p3-usuario-e-onboarding-nas-duas-apis.md
// §6): o `AuthApiClient` (base http://auth = auth-api) e o `ApiClient` (base http://erp = setes-api) de verdade, sobre `MockClient`, com
// UM registro de chamadas para os dois — a ordem intercalada das duas APIs (D-AU25) fica à vista. Cada chamada guarda a linha
// `MÉTODO base caminho?query` e o corpo decodificado; as respostas são roteirizadas por `MÉTODO base caminho`, sem a query (fila: cada
// chamada consome a próxima; sem roteiro, 200 `{ok: true, data: {}}`). Molde: o `_Rig` de `auth_api_datasources_test.dart`, que só
// registra a linha. Nada fala com servidor.

import 'dart:convert';

import 'package:core/core.dart';
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
// ignore: depend_on_referenced_packages
import 'package:http/testing.dart';

/// Uma chamada feita: a [line] (`MÉTODO base caminho?query`) e o [body] decodificado (null quando não houve corpo).
class RigCall {
  const RigCall(this.line, this.body);

  final String line;
  final Object? body;

  /// Para o `expect` com igualdade profunda: `[linha, corpo]`.
  List<Object?> get pair => [line, body];

  @override
  String toString() => body == null ? line : '$line $body';
}

class TwoApiRig {
  TwoApiRig() {
    final session = ProductToken()..value = 'T';
    auth = AuthApiClient(client: _mock('http://auth'), baseUrl: 'http://auth', session: session);
    erp = ApiClient(client: _mock('http://erp'), baseUrl: 'http://erp', session: session);
  }

  final calls = <RigCall>[];
  final _script = <String, List<(int, Object)>>{};
  late final AuthApiClient auth;
  late final ApiClient erp;

  /// A próxima chamada a [route] (`MÉTODO base caminho`, sem a query — ex.: `POST http://auth/v1/users`) responde [status] e [body].
  void on(String route, int status, Object body) => _script.putIfAbsent(route, () => []).add((status, body));

  /// As linhas, na ordem.
  List<String> get lines => [for (final c in calls) c.line];

  /// `[linha, corpo]` de cada chamada, na ordem.
  List<List<Object?>> get pairs => [for (final c in calls) c.pair];

  MockClient _mock(String base) => MockClient((req) async {
        final route = '${req.method} $base${req.url.path}';
        final query = req.url.hasQuery ? '?${req.url.query}' : '';
        calls.add(RigCall('$route$query', req.body.isEmpty ? null : jsonDecode(req.body)));
        final queue = _script[route];
        final (status, body) = queue != null && queue.isNotEmpty
            ? queue.removeAt(0)
            : (200, <String, Object>{'ok': true, 'data': <String, Object>{}});
        return http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});
      });
}
