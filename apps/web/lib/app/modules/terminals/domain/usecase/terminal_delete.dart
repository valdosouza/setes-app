import 'package:core/core.dart';
import 'package:dartz/dartz.dart';

import '../repository/terminal_repository.dart';

class TerminalDelete {
  const TerminalDelete({required this.repository});

  final TerminalRepository repository;

  Future<Either<Failure, Unit>> call(int id) => repository.delete(id);
}
