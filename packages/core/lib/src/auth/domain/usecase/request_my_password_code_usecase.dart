import 'package:dartz/dartz.dart';

import '../../../error/failure.dart';
import '../repository/auth_repository.dart';

/// "Minha senha", passo 1 (CONV.E1.P2; D-UC8): a senha atual → o código vai ao e-mail de login.
class RequestMyPasswordCodeUsecase {
  const RequestMyPasswordCodeUsecase({required this.repository});

  final AuthRepository repository;

  Future<Either<Failure, Unit>> call(String currentPassword) => repository.requestMyPasswordCode(currentPassword);
}
