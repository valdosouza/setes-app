import 'package:flutter/material.dart';

import '../billing/cancel_invoice_dialog.dart';
import 'invoice_cancel_plan.dart';

/// Motivo do cancelamento NO FISCO (TJust da NF-e — nfe-api: 15 a 255).
const int nfeCancelReasonMin = 15;

/// O diálogo do motivo do cancelamento NO FISCO de UM documento (NFE.E1.P2 —
/// os botões "Cancelar NF-e no fisco" e "Cancelar NFS-e no fisco" do "No
/// fisco"): o diálogo de sempre do cancelamento, com o título do documento do
/// [branch]. RF-NFE-80: o mínimo de 15 segue o fisco que vai receber o motivo
/// — só a NF-e ([InvoiceBranch.merchandise]); a nfse-api completa o curto.
///
/// Quem abre é a PÁGINA do documento, depois do plano (D-F29): os painéis não
/// vão ao fisco para cancelar. Devolve o motivo; null = o humano desistiu.
Future<String?> showAuthorityCancelDialog(BuildContext context, String documentNumber, InvoiceBranch branch) {
  final nfe = branch == InvoiceBranch.merchandise;
  return showCancelInvoiceDialog(
    context,
    documentNumber,
    titleKey: nfe ? 'forms.fiscal.nfeCancelTitle' : 'forms.fiscal.nfseCancelTitle',
    explainKey: 'forms.fiscal.nfeCancelExplain',
    confirmKey: 'forms.fiscal.nfeCancelConfirm',
    minLength: nfe ? nfeCancelReasonMin : null,
    tooShortKey: nfe ? 'forms.fiscal.nfeCancelReasonTooShort' : null,
  );
}
