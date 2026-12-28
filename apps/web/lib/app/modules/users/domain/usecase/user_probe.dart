import 'package:core/core.dart';
import 'package:dartz/dartz.dart';

import '../repository/user_repository.dart';

/// setes-app:CONV.E1.P1 (D-UC24): o "Continuar" depois do e-mail na inclusão — o id do dono quando o e-mail virou convite; nulo
/// quando é novo (nada gravado).
class UserProbe {
  const UserProbe({required this.repository});

  final UserRepository repository;

  Future<Either<Failure, int?>> call(String email) => repository.probe(email);
}
