import 'package:core/core.dart';
import 'package:equatable/equatable.dart';

// O AVISO ao ERP depois de cada ação da NF-e no fisco (NFE.E1.P7; D-NE302):
// `POST /api/billing/{orderId}/fiscal-number` do setes-api. O ERP lê a voz
// publicada do banco fiscal e, se o fisco REGISTROU a nota (autorizada,
// cancelada ou denegada), leva o número à nota, grava a linha do controle de
// sequência e troca o número dos títulos (D-NE259, D-NE303). O app só avisa:
// quem decide se há o que copiar é o servidor. Repetir não muda nada.

/// Tempo-limite do aviso (S6 da ficha): o desfecho do fisco espera o ERP por
/// no máximo isto — o `ApiClient` não tem tempo-limite próprio.
const fiscalNumberNoticeTimeout = Duration(seconds: 10);

/// A resposta da cópia: [invoiceNumber] e [situation] nulos = o fisco ainda
/// não registrou a nota (rejeitada, em processamento, nunca transmitida).
class FiscalNumberResult extends Equatable {
  const FiscalNumberResult({
    this.orderId = 0,
    this.invoiceNumber,
    this.situation,
    this.billsRenumbered = 0,
  });

  final int orderId;
  final String? invoiceNumber;

  /// `authorized` | `cancelled` | `denied` — ou nulo (nada a copiar ainda).
  final String? situation;

  /// Quantos títulos passaram de `pedido/pedido-parcela` a `pedido/nota-parcela`.
  final int billsRenumbered;

  factory FiscalNumberResult.fromJson(Map<String, dynamic> json) => FiscalNumberResult(
        orderId: jsonInt(json['orderId']) ?? 0,
        invoiceNumber: json['invoiceNumber']?.toString(),
        situation: json['situation']?.toString(),
        billsRenumbered: jsonInt(json['billsRenumbered']) ?? 0,
      );

  @override
  List<Object?> get props => [orderId, invoiceNumber, situation, billsRenumbered];
}

/// Datasource do aviso — fala SÓ com o setes-api (D-F4: a NF-e em si é do
/// `NfeDatasource`). O método LANÇA (a `Failure` da API ou a falha técnica da
/// leitura); quem chama decide o que fazer com a falha — nas peças do "No
/// fisco" ela é engolida ([notifyErpFiscalNumber]).
abstract class FiscalNumberDatasource {
  /// Pede ao ERP a cópia do número fiscal da nota do [orderId] (pedido ou
  /// devolução). Sem corpo. 403 sem a interface do ramo contratada; 404 sem
  /// nota; 409 `INVOICE_NUMBER_CONFLICT`/`RESOURCE_BUSY`; 503 com a voz do
  /// fisco ilegível.
  Future<FiscalNumberResult> copy(int orderId);
}

class FiscalNumberDatasourceImpl implements FiscalNumberDatasource {
  const FiscalNumberDatasourceImpl({required this.client});

  final ApiClient client;

  @override
  Future<FiscalNumberResult> copy(int orderId) async => FiscalNumberResult.fromJson(
      envelopeData(await client.post('/api/billing/$orderId/fiscal-number', const {}), service: 'setes-api'));
}

/// O aviso das peças do "No fisco" (o cubit da NF-e e a saga do
/// cancelamento): chama [FiscalNumberDatasource.copy] com o tempo-limite
/// [fiscalNumberNoticeTimeout] e ENGOLE qualquer falha, o estouro do tempo
/// inclusive (S1 da ficha: a falha do aviso nunca muda o desfecho do ato no
/// fisco; a consulta da sequência copia de novo ao abrir — D-NE302).
/// [datasource] nulo = não avisa.
Future<void> notifyErpFiscalNumber(FiscalNumberDatasource? datasource, int orderId) async {
  if (datasource == null) return;
  try {
    await datasource.copy(orderId).timeout(fiscalNumberNoticeTimeout);
  } catch (_) {
    // calado por desenho (S1)
  }
}
