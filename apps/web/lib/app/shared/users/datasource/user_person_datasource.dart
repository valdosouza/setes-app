import 'package:core/core.dart';

import '../entity/user_entity.dart';

/// A pessoa e o ator do usuário no setes-api (`POST/PUT /api/users`): são dele
/// (D-AU1). Separado do [UserDatasource] (a auth-api: credencial, vínculo,
/// "ativo") — AUTH.E3.P1; D-F4: um datasource por API. Criar e editar compõem
/// os dois na ordem da D-AU25 pela `UserAdmission` (AUTH.E3.P3).
/// D-PV19/D-UC1: a exclusão de usuário NÃO existe.
abstract class UserPersonDatasource {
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
