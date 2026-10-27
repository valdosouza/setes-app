import 'package:core/core.dart';
import 'package:dartz/dartz.dart';

import '../entity/terminal_entity.dart';
import '../repository/terminal_repository.dart';

class TerminalPost {
  const TerminalPost({required this.repository});

  final TerminalRepository repository;

  Future<Either<Failure, int>> call(TerminalEntity terminal) =>
      repository.post(terminal);
}
