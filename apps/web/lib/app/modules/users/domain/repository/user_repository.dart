import 'package:core/core.dart';
import 'package:dartz/dartz.dart';

import '../../../../shared/search/search_criterion.dart';
import '../../../../shared/users/entity/user_entity.dart';

/// Contrato do repositório de Usuário (decisão 12: `Either<Failure, T>`).
/// Vínculos com institutions ficam no datasource (seção autônoma — mesmo
/// precedente da aba Interfaces do Estabelecimento).
abstract class UserRepository {
  Future<Either<Failure, PagedResult<UserListItem>>> getList(String filter,
      {int page, int? pageSize, SearchCriteriaValues criteria});
  Future<Either<Failure, UserEntity>> get(int id);
  /// AUTH.E3.P3: cria nas duas APIs (D-AU25). [actorId] = a pessoa já criada numa tentativa anterior (P-AUTH-11): só a 2ª chamada.
  Future<Either<Failure, int>> post(UserEntity user, {int? actorId});
  Future<Either<Failure, Unit>> put(UserEntity user);

  /// setes-app:CONV.E1.P1 (D-UC24): o "Continuar" — o id do dono quando o e-mail virou convite; nulo quando é novo (nada gravado).
  Future<Either<Failure, int?>> probe(String email);
}
