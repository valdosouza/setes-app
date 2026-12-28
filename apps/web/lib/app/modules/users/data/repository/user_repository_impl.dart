import 'package:core/core.dart';
import 'package:dartz/dartz.dart';

import '../../../../shared/search/search_criterion.dart';
import '../../../../shared/users/entity/user_entity.dart';
import '../../domain/repository/user_repository.dart';
import '../../../../shared/users/datasource/user_datasource.dart';
import '../../../../shared/users/user_admission.dart';

class UserRepositoryImpl implements UserRepository {
  const UserRepositoryImpl({required this.datasource, required this.admission});

  /// auth-api: lista e ficha (AUTH.E3.P1).
  final UserDatasource datasource;

  /// Criar e editar nas duas APIs, na ordem da D-AU25 (AUTH.E3.P3). Na tela de Usuários só o admin cria (P-AUTH-10): sem
  /// estabelecimento nem perfil, a auth-api usa o do token e o perfil `user`.
  final UserAdmission admission;

  Future<Either<Failure, T>> _guard<T>(Future<T> Function() run) async {
    try {
      return Right(await run());
    } on Failure catch (failure) {
      return Left(failure);
    } catch (err) {
      return Left(Failure(message: err.toString()));
    }
  }

  @override
  Future<Either<Failure, PagedResult<UserListItem>>> getList(String filter,
          {int page = 1,
          int? pageSize,
          SearchCriteriaValues criteria = SearchCriteriaValues.empty}) =>
      _guard(() => datasource.getList(filter,
          page: page, pageSize: pageSize, criteria: criteria));

  @override
  Future<Either<Failure, UserEntity>> get(int id) =>
      _guard(() => datasource.get(id));

  @override
  Future<Either<Failure, int>> post(UserEntity user, {int? actorId}) =>
      _guard(() async => (await admission.admit(user, actorId: actorId)).userId);

  @override
  Future<Either<Failure, Unit>> put(UserEntity user) => _guard(() async {
        await admission.edit(user);
        return unit;
      });

  @override
  Future<Either<Failure, int?>> probe(String email) => _guard(() => admission.probe(email));

}
