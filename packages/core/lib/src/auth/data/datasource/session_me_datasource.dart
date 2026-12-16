import '../../../shared/http/api_client.dart';
import '../../domain/entity/session_user.dart';

/// A identificação do usuário logado (UserBadge da home, re-hidratação do
/// `SessionContext` na entrada da Home): `GET /api/core/me` do setes-api — o
/// `session-context` (vendedor, origem dos cadastros) é dele (D-AU1). Separado
/// do [AuthRemoteDatasource], que fala só com a auth-api (AUTH.E3.P1; D-F4 —
/// datasource dedicado por API). O perfil (`role`) que o `/me` ainda devolve não
/// é lido: o "sou admin ou super" é o veredito da auth-api (`GET /v1/access`,
/// AUTH.E3.P2).
class SessionMeDatasource {
  const SessionMeDatasource({required this.client});

  final ApiClient client;

  Future<SessionUser> getMe() async {
    final json = envelopeOk(await client.get('/api/core/me'), service: 'setes-api');
    final data = json['data'] as Map<String, dynamic>? ?? {};
    return SessionUser(
      userId: (data['userId'] as num?)?.toInt() ?? 0,
      name: data['name'] as String? ?? '',
      institutionId: (data['institutionId'] as num?)?.toInt() ?? 0,
      institutionName: data['institutionName'] as String?,
      context: data['context'] as Map<String, dynamic>?,
    );
  }
}
