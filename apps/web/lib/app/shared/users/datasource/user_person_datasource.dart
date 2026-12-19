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

  /// AUTH.E3.P3 (D-AU25): cria SÓ a pessoa e o ator, sem senha — `nameCompany`, `nickTrade` e `email` (o setes-api recusa com 400
  /// `password`, `active`, `institutionId` e `kind`). Devolve o id do ator, que vai à 2ª chamada da auth-api.
  Future<int> create(UserEntity user);

  /// AUTH.E3.P3: edita SÓ a pessoa (nome, apelido; o e-mail vai como está — o de login é imutável, D-PV19). O "ativo" e a 1ª senha
  /// são da auth-api ([UserDatasource.update]).
  Future<void> update(UserEntity user);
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

  @override
  Future<int> create(UserEntity user) async {
    final json = await client.post('/api/users', _person(user));
    return (json['data']['id'] as num).toInt();
  }

  @override
  Future<void> update(UserEntity user) async {
    await client.put('/api/users/${user.id}', _person(user));
  }

  /// O corpo do setes-api desde o `setes-api:AUTH.E7.P2`: só a pessoa.
  static Map<String, dynamic> _person(UserEntity user) => {
        'nameCompany': user.nameCompany,
        'nickTrade': user.nickTrade,
        'email': user.email,
      };
}
