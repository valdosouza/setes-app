import 'package:core/core.dart';

import 'nfe_fiscal_entity.dart';

/// Datasource da NF-e — fala SÓ com a nfe-api (D-F4, NFE.E1.P1):
/// `GET/POST /v1/nfe/invoices/{id}…`. Recebe o [NfeApiClient] (base
/// `NFE_API_URL`, o MESMO token do login); nunca toca o setes-api — o efeito na
/// nota e o plano de cancelamento são do ERP. Vale para os dois ramos (pedido e
/// devolução): o privilégio é o da interface do ramo e quem confere é o
/// servidor (403 `PRIVILEGE_REQUIRED`).
///
/// Identidade: o `invoiceId` da nfe-api é o id do pedido (ou da devolução).
abstract class NfeDatasource {
  /// A voz do fisco sobre a nota (estado, tentativas, vozes, eventos).
  Future<NfeFiscalView> getView(int invoiceId);

  /// Transmite a NF-e (201 autorizada; 202 em processamento). 409/422/502/503
  /// chegam como [Failure] com o código da nfe-api; 502/503 = desfecho
  /// DESCONHECIDO (a tentativa pode estar em voo — releia e consulte).
  Future<NfeTransmitResult> transmit(int invoiceId);

  /// Consulta ativa (grava a voz nova — idempotente). [all] = as chaves de
  /// TODAS as tentativas (o 539 — D-NE36).
  Future<NfeRefreshResult> refresh(int invoiceId, {bool all = false});

  /// Reconfirma o 217 — grava o fato "o fisco não registrou" (D-NE235).
  Future<NfeReconfirmResult> reconfirm(int invoiceId);

  /// Cancela a NF-e NO FISCO (motivo de 15 a 255 caracteres — TJust).
  Future<NfeCancelResult> cancel(int invoiceId, String reason);

  Future<NfeXml> xml(int invoiceId);

  /// DANFE em PDF, base64 (carimbo CANCELADA pela voz C; "SEM VALOR FISCAL" em H).
  Future<String> danfe(int invoiceId);
}

class NfeDatasourceImpl implements NfeDatasource {
  const NfeDatasourceImpl({required this.client});

  final NfeApiClient client;

  static const _base = '/v1/nfe/invoices';

  /// `{ ok: true, data: {…} }` ou falha técnica — nunca `{}` virando
  /// "nunca transmitida"/"autorizada".
  Map<String, dynamic> _data(Map<String, dynamic> json) => envelopeData(json, service: 'nfe-api');

  @override
  Future<NfeFiscalView> getView(int invoiceId) async =>
      NfeFiscalView.fromJson(_data(await client.get('$_base/$invoiceId')));

  @override
  Future<NfeTransmitResult> transmit(int invoiceId) async =>
      NfeTransmitResult.fromJson(_data(await client.post('$_base/$invoiceId/transmit', const {})));

  @override
  Future<NfeRefreshResult> refresh(int invoiceId, {bool all = false}) async =>
      NfeRefreshResult.fromJson(
          _data(await client.post('$_base/$invoiceId/refresh${all ? '?all=true' : ''}', const {})));

  @override
  Future<NfeReconfirmResult> reconfirm(int invoiceId) async =>
      NfeReconfirmResult.fromJson(_data(await client.post('$_base/$invoiceId/reconfirm', const {})));

  @override
  Future<NfeCancelResult> cancel(int invoiceId, String reason) async =>
      NfeCancelResult.fromJson(_data(await client.post('$_base/$invoiceId/cancel', {'reason': reason})));

  @override
  Future<NfeXml> xml(int invoiceId) async => NfeXml.fromJson(_data(await client.get('$_base/$invoiceId/xml')));

  @override
  Future<String> danfe(int invoiceId) async =>
      _data(await client.get('$_base/$invoiceId/danfe'))['pdfBase64']?.toString() ?? '';
}
