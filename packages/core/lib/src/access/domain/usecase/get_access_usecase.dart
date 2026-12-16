import 'package:dartz/dartz.dart';

import '../../../error/failure.dart';
import '../entity/session_access.dart';
import '../repository/access_repository.dart';

/// O perfil, o "sou admin ou super" e os verbos por tela da sessão (AUTH.E3.P2; D-AU3 (3)).
class GetAccessUsecase {
  const GetAccessUsecase({required this.repository});

  final AccessRepository repository;

  Future<Either<Failure, SessionAccess>> call() => repository.getAccess();
}
