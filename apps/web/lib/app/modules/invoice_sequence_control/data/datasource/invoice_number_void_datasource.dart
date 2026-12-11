import 'package:core/core.dart';

import '../../domain/entity/number_void_entity.dart';

/// Datasource da inutilização: fala SÓ com a nfe-api (D-F4 — o setes-api nunca
/// chama a API fiscal; o app é o cliente direto). Fica no módulo, não em
/// `shared/fiscal`, para não mexer na peça comum do "No fisco".
abstract class InvoiceNumberVoidDatasource {
  /// `POST /v1/nfe/voids`. Os erros chegam como [Failure] com o código da
  /// nfe-api e o `fields` em lista (`voidId`, `next`, `authorityCode`).
  Future<NumberVoidResult> requestVoid(NumberVoidRequest request);

  /// `GET /v1/emitter` (admin). O 403 `ADMIN_REQUIRED` é resposta, não falha:
  /// vira [NfeEmitterAccess.notAdmin]. Outro erro sai como [Failure].
  Future<NfeEmitterAccess> emitter();
}

class InvoiceNumberVoidDatasourceImpl implements InvoiceNumberVoidDatasource {
  const InvoiceNumberVoidDatasourceImpl({required this.client});

  final NfeApiClient client;

  static const _service = 'nfe-api';
  static const adminRequired = 'ADMIN_REQUIRED';

  T _read<T>(Map<String, dynamic> json, T Function(Map<String, dynamic>) parse) {
    final data = envelopeData(json, service: _service);
    try {
      return parse(data);
    } catch (e) {
      throw invalidResponseFailure(e, service: _service);
    }
  }

  @override
  Future<NumberVoidResult> requestVoid(NumberVoidRequest request) async =>
      _read(await client.post('/v1/nfe/voids', request.toJson()), NumberVoidResult.fromJson);

  @override
  Future<NfeEmitterAccess> emitter() async {
    try {
      return _read(await client.get('/v1/emitter'), NfeEmitterAccess.fromJson);
    } on Failure catch (f) {
      if (f.statusCode == 403 && f.code == adminRequired) return const NfeEmitterAccess.notAdmin();
      rethrow;
    }
  }
}
