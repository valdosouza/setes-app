import 'package:core/core.dart';
import 'package:dartz/dartz.dart';

import '../../domain/entity/invoice_sequence_entity.dart';
import '../../domain/entity/number_void_entity.dart';
import '../../domain/repository/invoice_sequence_repository.dart';
import '../datasource/invoice_number_void_datasource.dart';
import '../datasource/invoice_sequence_datasource.dart';

class InvoiceSequenceRepositoryImpl implements InvoiceSequenceRepository {
  const InvoiceSequenceRepositoryImpl({required this.sequence, required this.voids});

  final InvoiceSequenceDatasource sequence;
  final InvoiceNumberVoidDatasource voids;

  Future<Either<Failure, T>> _guard<T>(Future<T> Function() run) async {
    try {
      return Right(await run());
    } on Failure catch (failure) {
      return Left(failure);
    } catch (err) {
      return Left(Failure(message: err.toString()));
    }
  }

  @override
  Future<Either<Failure, List<InvoiceSequenceItem>>> getList(InvoiceSequenceQuery query) =>
      _guard(() => sequence.getList(query));

  @override
  Future<Either<Failure, NfeEmitterAccess>> emitter() => _guard(voids.emitter);

  @override
  Future<Either<Failure, NumberVoidResult>> requestVoid(NumberVoidRequest request) =>
      _guard(() => voids.requestVoid(request));
}
