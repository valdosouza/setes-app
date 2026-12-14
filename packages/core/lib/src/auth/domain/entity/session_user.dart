import 'package:equatable/equatable.dart';

/// Usuário logado (GET /api/core/me do setes-api) — a IDENTIDADE e o contexto
/// de sessão, exibidos no UserBadge da home. O perfil e o "sou admin ou super"
/// NÃO moram aqui: vêm do veredito da auth-api (`SessionAccess`, `GET
/// /v1/access` — AUTH.E3.P2, D-AU3 (3)).
class SessionUser extends Equatable {
  const SessionUser({
    required this.userId,
    required this.name,
    required this.institutionId,
    this.institutionName,
    this.context,
  });

  final int userId;
  final String name;
  final int institutionId;
  final String? institutionName;

  /// Estado de sessão derivado (decisão 17 do Framework de Configurações,
  /// ex.: isSalesman) — re-hidrata o SessionContext do app no refresh.
  final Map<String, dynamic>? context;

  @override
  List<Object?> get props =>
      [userId, name, institutionId, institutionName, context];
}
