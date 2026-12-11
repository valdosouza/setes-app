import 'package:core/core.dart';
import 'package:dartz/dartz.dart';

import '../entity/invoice_sequence_entity.dart';
import '../entity/number_void_entity.dart';

/// Contrato do repositório da tela de sequência (Either/dartz): a consulta do
/// setes-api e, na nfe-api, o emitente e a inutilização.
abstract class InvoiceSequenceRepository {
  Future<Either<Failure, List<InvoiceSequenceItem>>> getList(InvoiceSequenceQuery query);
  Future<Either<Failure, NfeEmitterAccess>> emitter();
  Future<Either<Failure, NumberVoidResult>> requestVoid(NumberVoidRequest request);
}
