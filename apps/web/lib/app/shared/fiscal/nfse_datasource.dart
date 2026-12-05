import 'package:core/core.dart';

import 'nfse_fiscal_entity.dart';

/// Datasource da NFS-e do PEDIDO (NFE.E1.P1, mudança 4b; D-F235) — fala SÓ
/// com a nfse-api (D-F4): `GET/POST /v1/nfse/invoices/{id}…`, com o
/// [NfseApiClient] (base `NFSE_API_URL`, o MESMO token do login). A nfse-api
/// atende o ramo `orders` (`BRANCH_INTERFACES`) e confere o privilégio dele
/// (403 `PRIVILEGE_REQUIRED`).
///
/// Só os atos que o pedido mostra: ler, transmitir, consultar, XML e DANFSe.
/// O cancelar da NFS-e no pedido fica com a saga do cancelamento conjugado
/// (NFE.E1.P2; Valdo, 2026-12-05, "Sim, sem o cancelar"). A OS segue com o
/// datasource dela (`ServiceOrderNfseDatasource`), que tem o cancelar, a
/// reconferência e as pendentes.
///
/// Identidade: o `invoiceId` da nfse-api é o id do pedido (D1).
abstract class NfseDatasource {
  /// A voz do fisco sobre a NFS-e (estado, tentativa vigente, linha do tempo).
  Future<NfseFiscalView> getView(int invoiceId);

  /// Transmite o DPS (201 só com autorizada). 422 `FISCAL_DPS_REJECTED` traz
  /// os E0xxx em fields[]; 502/503 = desfecho DESCONHECIDO (releia e consulte).
  Future<NfseTransmitResult> transmit(int invoiceId);

  /// Consulta ativa (grava a voz nova — idempotente).
  Future<NfseRefreshResult> refresh(int invoiceId);

  Future<String> xml(int invoiceId);

  /// DANFSe em PDF, base64.
  Future<String> danfse(int invoiceId);
}

class NfseDatasourceImpl implements NfseDatasource {
  const NfseDatasourceImpl({required this.client});

  final NfseApiClient client;

  static const _base = '/v1/nfse/invoices';

  /// `{ ok: true, data: {…} }` ou falha técnica — nunca `{}` virando
  /// "não transmitida"/"autorizada" (F2B-ADV-04).
  Map<String, dynamic> _data(Map<String, dynamic> json) => envelopeData(json, service: 'nfse-api');

  @override
  Future<NfseFiscalView> getView(int invoiceId) async =>
      NfseFiscalView.fromJson(_data(await client.get('$_base/$invoiceId')));

  @override
  Future<NfseTransmitResult> transmit(int invoiceId) async =>
      NfseTransmitResult.fromJson(_data(await client.post('$_base/$invoiceId/transmit', const {})));

  @override
  Future<NfseRefreshResult> refresh(int invoiceId) async =>
      NfseRefreshResult.fromJson(_data(await client.post('$_base/$invoiceId/refresh', const {})));

  @override
  Future<String> xml(int invoiceId) async =>
      _data(await client.get('$_base/$invoiceId/xml'))['xml']?.toString() ?? '';

  @override
  Future<String> danfse(int invoiceId) async =>
      _data(await client.get('$_base/$invoiceId/danfse'))['pdfBase64']?.toString() ?? '';
}
