import 'package:dartz/dartz.dart';

import '../../../error/failure.dart';
import '../../../shared/http/api_client.dart' show invalidResponseFailure;
import '../../domain/entity/auth_session.dart';
import '../../domain/entity/session_user.dart';
import '../../domain/repository/auth_repository.dart';
import '../datasource/auth_remote_datasource.dart';
import '../datasource/session_me_datasource.dart';

class AuthRepositoryImpl implements AuthRepository {
  const AuthRepositoryImpl({required this.datasource, required this.meDatasource});

  /// auth-api: login, seleção e senha (AUTH.E3.P1).
  final AuthRemoteDatasource datasource;

  /// setes-api: `/api/core/me` (o `session-context` é dele — D-AU1).
  final SessionMeDatasource meDatasource;

  @override
  Future<Either<Failure, AuthSession>> login(String email, String password) async {
    try {
      return Right(await datasource.login(email, password));
    } on Failure catch (f) {
      return Left(f);
    } catch (e) {
      return Left(invalidResponseFailure(e, service: 'auth-api'));   // D-F210: erro de LEITURA, nunca "rede" (a rede chega como Failure)
    }
  }

  @override
  Future<Either<Failure, String>> selectInstitution(
    String selectionToken,
    int institutionId,
  ) async {
    try {
      return Right(await datasource.selectInstitution(selectionToken, institutionId));
    } on Failure catch (f) {
      return Left(f);
    } catch (e) {
      return Left(invalidResponseFailure(e, service: 'auth-api'));   // D-F210: erro de LEITURA, nunca "rede" (a rede chega como Failure)
    }
  }

  @override
  Future<Either<Failure, SessionUser>> getMe() async {
    try {
      return Right(await meDatasource.getMe());
    } on Failure catch (f) {
      return Left(f);
    } catch (e) {
      return Left(invalidResponseFailure(e, service: 'setes-api'));   // D-F210: erro de LEITURA, nunca "rede" (a rede chega como Failure)
    }
  }

  @override
  Future<Either<Failure, Unit>> recoveryPassword(String email) async {
    try {
      await datasource.recoveryPassword(email);
      return const Right(unit);
    } on Failure catch (f) {
      return Left(f);
    } catch (e) {
      return Left(invalidResponseFailure(e, service: 'auth-api'));   // D-F210: erro de LEITURA, nunca "rede" (a rede chega como Failure)
    }
  }

  @override
  Future<Either<Failure, Unit>> changePassword(
      String email, String code, String newPassword) async {
    try {
      await datasource.changePassword(email, code, newPassword);
      return const Right(unit);
    } on Failure catch (f) {
      return Left(f);
    } catch (e) {
      return Left(invalidResponseFailure(e, service: 'auth-api'));   // D-F210: erro de LEITURA, nunca "rede" (a rede chega como Failure)
    }
  }

  @override
  Future<Either<Failure, Unit>> requestMyPasswordCode(String currentPassword) async {
    try {
      await datasource.requestMyPasswordCode(currentPassword);
      return const Right(unit);
    } on Failure catch (f) {
      return Left(f);
    } catch (e) {
      return Left(invalidResponseFailure(e, service: 'auth-api'));   // D-F210: erro de LEITURA, nunca "rede" (a rede chega como Failure)
    }
  }

  @override
  Future<Either<Failure, Unit>> changeMyPassword(String code, String newPassword) async {
    try {
      await datasource.changeMyPassword(code, newPassword);
      return const Right(unit);
    } on Failure catch (f) {
      return Left(f);
    } catch (e) {
      return Left(invalidResponseFailure(e, service: 'auth-api'));   // D-F210: erro de LEITURA, nunca "rede" (a rede chega como Failure)
    }
  }
}
