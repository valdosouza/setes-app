import 'package:core/core.dart';
import 'package:dartz/dartz.dart';

import '../entity/invoice_sequence_entity.dart';
import '../entity/number_void_entity.dart';
import '../repository/invoice_sequence_repository.dart';

/// A situação de cada número do intervalo (setes-api).
class InvoiceSequenceGetlist {
  const InvoiceSequenceGetlist({required this.repository});

  final InvoiceSequenceRepository repository;

  Future<Either<Failure, List<InvoiceSequenceItem>>> call(InvoiceSequenceQuery query) =>
      repository.getList(query);
}

/// O que o emitente diz sobre inutilizar (admin e ambiente do 55 — nfe-api).
class InvoiceSequenceEmitterGet {
  const InvoiceSequenceEmitterGet({required this.repository});

  final InvoiceSequenceRepository repository;

  Future<Either<Failure, NfeEmitterAccess>> call() => repository.emitter();
}

/// Inutiliza uma faixa (nfe-api).
class InvoiceSequenceVoid {
  const InvoiceSequenceVoid({required this.repository});

  final InvoiceSequenceRepository repository;

  Future<Either<Failure, NumberVoidResult>> call(NumberVoidRequest request) =>
      repository.requestVoid(request);
}
