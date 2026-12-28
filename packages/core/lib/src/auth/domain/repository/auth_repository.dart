import 'package:dartz/dartz.dart';

import '../../../error/failure.dart';
import '../entity/auth_session.dart';
import '../entity/session_user.dart';

/// domain nunca importa de data ou presentation (decisão 12).
abstract class AuthRepository {
  Future<Either<Failure, AuthSession>> login(String email, String password);

  Future<Either<Failure, String>> selectInstitution(
    String selectionToken,
    int institutionId,
  );

  Future<Either<Failure, SessionUser>> getMe();

  Future<Either<Failure, Unit>> recoveryPassword(String email);

  Future<Either<Failure, Unit>> changePassword(String email, String code, String newPassword);

  /// "Minha senha" do titular logado (CONV.E1.P2; D-UC8): a senha atual → o código vai ao e-mail de login.
  Future<Either<Failure, Unit>> requestMyPasswordCode(String currentPassword);

  /// "Minha senha": o código e a senha nova; a auth-api derruba as sessões abertas, esta inclusive (D-EA7).
  Future<Either<Failure, Unit>> changeMyPassword(String code, String newPassword);
}
