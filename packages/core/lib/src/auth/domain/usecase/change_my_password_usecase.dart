import 'package:dartz/dartz.dart';

import '../../../error/failure.dart';
import '../repository/auth_repository.dart';

/// "Minha senha", passo 2 (CONV.E1.P2; D-UC8): o código e a senha nova. A auth-api derruba as sessões abertas, esta inclusive (D-EA7).
class ChangeMyPasswordUsecase {
  const ChangeMyPasswordUsecase({required this.repository});

  final AuthRepository repository;

  Future<Either<Failure, Unit>> call(String code, String newPassword) => repository.changeMyPassword(code, newPassword);
}
