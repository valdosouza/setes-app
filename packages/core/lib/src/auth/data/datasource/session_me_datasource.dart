import '../../../shared/http/api_client.dart';
import '../../domain/entity/session_user.dart';

/// A identificação do usuário logado (UserBadge da home, re-hidratação do
/// `SessionContext` na entrada da Home): `GET /api/core/me` do setes-api — o
/// `session-context` (vendedor, origem dos cadastros) é dele (D-AU1). Separado
/// do [AuthRemoteDatasource], que fala só com a auth-api (AUTH.E3.P1; D-F4 —
/// datasource dedicado por API).
class SessionMeDatasource {
  const SessionMeDatasource({required this.client});

  final ApiClient client;

  Future<SessionUser> getMe() async {
    final json = envelopeOk(await client.get('/api/core/me'), service: 'setes-api');
    final data = json['data'] as Map<String, dynamic>? ?? {};
    return SessionUser(
      userId: (data['userId'] as num?)?.toInt() ?? 0,
      name: data['name'] as String? ?? '',
      role: data['role'] as String? ?? '',
      institutionId: (data['institutionId'] as num?)?.toInt() ?? 0,
      institutionName: data['institutionName'] as String?,
      context: data['context'] as Map<String, dynamic>?,
    );
  }
}
