import 'package:core/core.dart';

import '../../domain/entity/invoice_sequence_entity.dart';

/// Datasource da consulta da sequência: fala SÓ com o setes-api
/// (`GET /api/invoice-sequence-control`, guarda VISUALIZAR da interface
/// `invoice-sequence-control` — setes-api:NFE.E1.P6). O GET grava por desenho
/// (D-NE302, D-NE309): confere de novo as notas e as inutilizadas antes de listar.
abstract class InvoiceSequenceDatasource {
  /// Um item por número do intervalo. Resposta fora do envelope de lista ou
  /// item ilegível = falha técnica (nunca "lista vazia" calada).
  Future<List<InvoiceSequenceItem>> getList(InvoiceSequenceQuery query);
}

class InvoiceSequenceDatasourceImpl implements InvoiceSequenceDatasource {
  const InvoiceSequenceDatasourceImpl({required this.client});

  final ApiClient client;

  static const _path = '/api/invoice-sequence-control';
  static const _service = 'setes-api';

  @override
  Future<List<InvoiceSequenceItem>> getList(InvoiceSequenceQuery query) async {
    final uri = Uri(path: _path, queryParameters: query.queryParameters);
    // `data: [...]` — o envelopeData exige objeto e recusaria toda resposta boa
    final json = envelopePage(await client.get(uri.toString()), service: _service);
    try {
      return (json['data'] as List<dynamic>)
          .map((e) => InvoiceSequenceItem.fromJson(e as Map<String, dynamic>))
          .toList();
    } on Failure {
      rethrow;
    } catch (e) {
      throw invalidResponseFailure(e, service: _service);
    }
  }
}
