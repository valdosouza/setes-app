import 'package:core/core.dart';
import 'package:dartz/dartz.dart';

import '../../../../shared/search/search_criterion.dart';
import '../../../../shared/users/entity/user_entity.dart';
import '../../domain/repository/user_repository.dart';
import '../../../../shared/users/datasource/user_datasource.dart';
import '../../../../shared/users/datasource/user_person_datasource.dart';

class UserRepositoryImpl implements UserRepository {
  const UserRepositoryImpl({required this.datasource, required this.personDatasource});

  /// auth-api: lista e ficha (AUTH.E3.P1).
  final UserDatasource datasource;

  /// setes-api: criar e editar (AUTH.E3.P3 leva as duas APIs).
  final UserPersonDatasource personDatasource;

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
  Future<Either<Failure, int>> post(UserEntity user) =>
      _guard(() => personDatasource.post(user));

  @override
  Future<Either<Failure, Unit>> put(UserEntity user) => _guard(() async {
        await personDatasource.put(user);
        return unit;
      });

}
