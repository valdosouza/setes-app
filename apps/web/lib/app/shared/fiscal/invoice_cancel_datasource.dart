import 'package:core/core.dart';

import 'invoice_cancel_plan.dart';

/// Datasource do CANCELAMENTO da nota no ERP — fala SÓ com o setes-api
/// (`/api/billing/*`): o PLANO (consultivo, sem gravar nada — D-F128/D-F131) e
/// o cancelamento da nota. Peça comum de `shared/fiscal` (NFE.E1.P2; D-F139: o
/// pedido é o 2º consumidor); a OS segue com o datasource dela
/// (`ServiceOrderInvoiceDatasource`) até a NFE.E1.P5. Nunca fala com um fisco
/// (D-F4): a NF-e é do `NfeDatasource` e a NFS-e do `NfseDatasource`.
///
/// Os métodos LANÇAM (a `Failure` da API ou a falha técnica da leitura); quem
/// converte e diz em que estágio parou é a saga do cancelamento.
abstract class InvoiceCancelDatasource {
  /// O MESMO plano do POST, sem gravar nada: bloqueios, uma barreira fiscal
  /// por ramo da nota e o que seria desfeito. 403 sem CANCELAR (D-F131).
  /// Plano sem `orderId` leva o id pedido; plano de OUTRO documento é falha
  /// técnica (nunca autoriza ir ao fisco — F2B-ADV-09, F2B-RG-05).
  Future<InvoiceCancelPlan> cancelPlan(int orderId);

  /// Cancela a nota no ERP (`POST /api/billing/cancel {orderId, reason}`). Com
  /// nota autorizada num fisco, só DEPOIS do cancelamento lá (D-F28: o fisco
  /// fala primeiro); senão o servidor recusa com 409 `INVOICE_CANCEL_BLOCKED`
  /// e os `fields[]`.
  Future<InvoiceCancelResult> cancel(int orderId, String reason);
}

class InvoiceCancelDatasourceImpl implements InvoiceCancelDatasource {
  const InvoiceCancelDatasourceImpl({required this.client});

  final ApiClient client;

  /// `{ ok: true, data: {…} }` ou falha técnica — o plano e o cancelamento
  /// decidem, nunca sobre `{}` (F2B-ADV-04). As rotas `/api/billing/*`
  /// respondem sempre pelo `sendOk`.
  Map<String, dynamic> _data(Map<String, dynamic> json) => envelopeData(json, service: 'setes-api');

  @override
  Future<InvoiceCancelPlan> cancelPlan(int orderId) async {
    final plan = InvoiceCancelPlan.fromJson(_data(await client.get('/api/billing/$orderId/cancel-plan')));
    if (plan.orderId == 0) return plan.withOrderId(orderId);
    if (plan.orderId != orderId) {
      throw invalidResponseFailure('plano do documento ${plan.orderId} na resposta do documento $orderId',
          service: 'setes-api');
    }
    return plan;
  }

  @override
  Future<InvoiceCancelResult> cancel(int orderId, String reason) async =>
      InvoiceCancelResult.fromJson(
          _data(await client.post('/api/billing/cancel', {'orderId': orderId, 'reason': reason})));
}
