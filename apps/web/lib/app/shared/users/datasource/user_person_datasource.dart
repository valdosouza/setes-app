import 'package:core/core.dart';

import '../entity/user_entity.dart';

/// Criar e editar o usuário no setes-api (`POST/PUT /api/users`), como hoje:
/// a pessoa e o ator são dele (D-AU1). Separado do [UserDatasource] (a
/// auth-api) — AUTH.E3.P1; D-F4: um datasource por API. A ordem das duas APIs
/// ao criar e ao editar (D-AU25) é do AUTH.E3.P3 (P-AUTH-2).
abstract class UserPersonDatasource {
  /// A API gera o id (MAX+1 da tb_entity) e aplica o MD5 da senha.
  /// [institutionId]+[kind] criam o vínculo na MESMA transação (workflow
  /// 2026-07-12 — primeiro admin do cliente nasce já vinculado).
  Future<int> post(UserEntity user, {int? institutionId, String? kind});
  /// [institutionId] = o vínculo alvo do "ativo" (super). D-PV19/D-UC1: a exclusão de usuário NÃO existe.
  Future<void> put(UserEntity user, {int? institutionId});
}

class UserPersonDatasourceImpl implements UserPersonDatasource {
  const UserPersonDatasourceImpl({required this.client});

  final ApiClient client;

  @override
  Future<int> post(UserEntity user, {int? institutionId, String? kind}) async {
    final json = await client.post('/api/users', {
      ...user.toJson(),
      if (institutionId != null) 'institutionId': institutionId,
      if (kind != null) 'kind': kind,
    });
    return (json['data']['id'] as num).toInt();
  }

  @override
  Future<void> put(UserEntity user, {int? institutionId}) async {
    await client.put('/api/users/${user.id}', {
      ...user.toJson(),
      if (institutionId != null) 'institutionId': institutionId,
    });
  }
}
