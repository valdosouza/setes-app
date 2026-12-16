import 'package:dartz/dartz.dart';

import '../../../error/failure.dart';
import '../../../shared/http/api_client.dart' show invalidResponseFailure;
import '../../domain/entity/session_access.dart';
import '../../domain/repository/access_repository.dart';
import '../datasource/access_remote_datasource.dart';

class AccessRepositoryImpl implements AccessRepository {
  const AccessRepositoryImpl({required this.datasource});

  final AccessRemoteDatasource datasource;

  @override
  Future<Either<Failure, SessionAccess>> getAccess() async {
    try {
      return Right(await datasource.getAccess());
    } on Failure catch (f) {
      return Left(f);
    } catch (e) {
      return Left(invalidResponseFailure(e, service: 'auth-api'));   // D-F210: erro de LEITURA, nunca "rede" nem acesso vazio
    }
  }
}
