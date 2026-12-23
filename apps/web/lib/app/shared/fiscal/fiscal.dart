/// Peça comum do "No fisco" — NFS-e (OS e pedido com serviço) e NF-e (pedido e
/// devolução), NFE.E1.P1 — e do cancelamento da nota (o plano, o datasource
/// do ERP e a saga), NFE.E1.P2 — e do aviso ao ERP depois de cada ação da NF-e no fisco
/// (`fiscal_number_datasource.dart`), NFE.E1.P7.
library;

export 'authority_cancel_dialog.dart';
export 'fiscal_format.dart';
export 'fiscal_number_datasource.dart';
export 'fiscal_state.dart';
export 'invoice_cancel_datasource.dart';
export 'invoice_cancel_plan.dart';
export 'invoice_cancel_saga.dart';
export 'nfe_datasource.dart';
export 'nfe_fiscal_cubit.dart';
export 'nfe_fiscal_entity.dart';
export 'nfe_fiscal_section.dart';
export 'nfse_datasource.dart';
export 'nfse_fiscal_cubit.dart';
export 'nfse_fiscal_entity.dart';
export 'nfse_fiscal_section.dart';
