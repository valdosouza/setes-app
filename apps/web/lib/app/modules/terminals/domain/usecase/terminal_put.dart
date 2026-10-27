import 'package:core/core.dart';
import 'package:dartz/dartz.dart';

import '../entity/terminal_entity.dart';
import '../repository/terminal_repository.dart';

class TerminalPut {
  const TerminalPut({required this.repository});

  final TerminalRepository repository;

  Future<Either<Failure, Unit>> call(TerminalEntity terminal) =>
      repository.put(terminal);
}
