import '../../../shared/http/api_client.dart';
import '../../domain/entity/session_access.dart';

/// O veredito da sessão na auth-api (AUTH.E3.P2; D-AU3 (3)): `GET /v1/access`, lido VIVO a cada carga (D-AU8 — a rota responde
/// `Cache-Control: no-store`). Datasource dedicado da auth-api (D-F4): pede o [AuthApiClient], nunca o do setes-api.
///
/// A rota responde SEM `ok` (`{ profile, vendor, isSuper, isAdmin, interfaces }`), então não passa pelo `envelopeOk` (a D-F216 é das
/// rotas do setes-api): a leitura ESTRITA do corpo faz o papel do `ok`. Corpo fora do contrato lança [FormatException] — o repositório
/// o converte em falha de leitura (D-F210). Nunca devolve um acesso vazio no lugar de um erro (a lista vazia diria "sem acesso").
class AccessRemoteDatasource {
  const AccessRemoteDatasource({required this.client});

  final AuthApiClient client;

  static const _profiles = {'super', 'admin', 'user'};

  Future<SessionAccess> getAccess() async => parse(await client.get('/v1/access'));

  /// Lê o corpo da `/v1/access` pelo contrato (`contract/access-vector.json` da auth-api).
  static SessionAccess parse(Map<String, dynamic> json) {
    final profile = json['profile'];
    if (profile is! String || !_profiles.contains(profile)) {
      throw FormatException('/v1/access: profile fora do contrato ($profile)');
    }
    final interfaces = json['interfaces'];
    if (interfaces is! List) throw const FormatException('/v1/access: interfaces não é lista');
    return SessionAccess(
      profile: profile,
      vendor: _bool(json, 'vendor'),
      isSuper: _bool(json, 'isSuper'),
      isAdmin: _bool(json, 'isAdmin'),
      interfaces: [for (final item in interfaces) _interface(item)],
    );
  }

  static bool _bool(Map<String, dynamic> json, String field) {
    final value = json[field];
    if (value is! bool) throw FormatException('/v1/access: $field não é booleano ($value)');
    return value;
  }

  static AccessInterface _interface(Object? item) {
    if (item is! Map) throw const FormatException('/v1/access: item de interfaces não é objeto');
    final id = item['interfaceId'];
    final key = item['interfaceKey'];
    final privileges = item['privileges'];
    if (id is! int) throw FormatException('/v1/access: interfaceId não é inteiro ($id)');
    if (key is! String || key.isEmpty) throw FormatException('/v1/access: interfaceKey não é texto ($key)');
    if (privileges is! List || privileges.any((p) => p is! String)) {
      throw FormatException('/v1/access: privileges de $key não é lista de textos');
    }
    return AccessInterface(interfaceId: id, interfaceKey: key, privileges: List<String>.unmodifiable(privileges.cast<String>()));
  }
}
