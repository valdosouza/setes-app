import 'package:dartz/dartz.dart';

import '../../../error/failure.dart';
import '../entity/session_access.dart';

/// O veredito da sessão (AUTH.E3.P2): `GET /v1/access` da auth-api.
abstract class AccessRepository {
  Future<Either<Failure, SessionAccess>> getAccess();
}
