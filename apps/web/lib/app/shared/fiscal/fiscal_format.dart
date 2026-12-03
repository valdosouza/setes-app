import 'package:easy_localization/easy_localization.dart';

import 'fiscal_state.dart';

/// Rótulos da linha do tempo "No fisco" — peça comum de NFS-e e NF-e
/// (NFE.E1.P1). As chaves seguem `forms.serviceOrder.fiscal*` (vieram da F2b da
/// OS; mudar a chave é decisão à parte). Kind desconhecido passa cru (API mais
/// nova que o build).

/// Rótulo do kind de UMA fala do fisco (linha do tempo); null = enviado sem
/// resposta.
String fiscalKindLabel(String? kind) => switch (kind) {
      FiscalTransmissionKind.sent => 'forms.serviceOrder.fiscalKindSent'.tr(),
      FiscalTransmissionKind.processing => 'forms.fiscal.kindProcessing'.tr(),
      FiscalTransmissionKind.authorized =>
        'forms.serviceOrder.fiscalKindAuthorized'.tr(),
      FiscalTransmissionKind.rejected =>
        'forms.serviceOrder.fiscalKindRejected'.tr(),
      FiscalTransmissionKind.denied => 'forms.fiscal.kindDenied'.tr(),
      FiscalTransmissionKind.cancelled =>
        'forms.serviceOrder.fiscalKindCancelled'.tr(),
      FiscalTransmissionKind.cancelInFlight =>
        'forms.serviceOrder.fiscalKindCancelInFlight'.tr(),
      FiscalTransmissionKind.failed => 'forms.serviceOrder.fiscalKindFailed'.tr(),
      // D-N17: o cancelamento NÃO aconteceu — o documento segue autorizado
      FiscalTransmissionKind.notCancelled =>
        'forms.serviceOrder.fiscalKindNotCancelled'.tr(),
      null => 'forms.serviceOrder.fiscalKindInFlight'.tr(),
      _ => kind,
    };

/// Origem da fala do fisco (P resposta direta · Q consulta).
String fiscalSourceLabel(String? source) => switch (source) {
      'P' => 'forms.serviceOrder.fiscalSrcDirect'.tr(),
      'Q' => 'forms.serviceOrder.fiscalSrcQuery'.tr(),
      _ => source ?? '',
    };

/// Ambiente da tentativa (H produção restrita · P produção) — só rótulo.
String fiscalEnvironmentLabel(String? environment) => switch (environment) {
      'P' => 'forms.serviceOrder.fiscalEnvProduction'.tr(),
      'H' => 'forms.serviceOrder.fiscalEnvRestricted'.tr(),
      _ => '',
    };

/// Data/hora do fisco (ISO 'yyyy-MM-ddTHH:mm:ss...') → 'dd/MM/yyyy HH:mm';
/// só data → 'dd/MM/yyyy'; formato desconhecido passa intacto.
String fiscalDateTimeToDisplay(String? iso) {
  if (iso == null || iso.isEmpty) return '';
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})(?:[T ](\d{2}):(\d{2}))?')
      .firstMatch(iso);
  if (m == null) return iso;
  final date = '${m.group(3)}/${m.group(2)}/${m.group(1)}';
  return m.group(4) == null ? date : '$date ${m.group(4)}:${m.group(5)}';
}

/// Selo da NF-e (D-NE280, Valdo 2026-11-24): "Sem NF-e", "NF-e {número}",
/// "Em processamento no fisco" (`processing`) e "Denegada" (`denied`, na cor
/// de erro — a cor é de quem desenha); os demais iguais aos da NFS-e.
/// Homologação é sempre sinalizada (não vale como documento). Estado
/// desconhecido = neutro.
String nfeSealLabel(String state, {String? number, String? environment}) {
  final base = switch (state) {
    FiscalState.none => 'forms.fiscal.nfeStateNone'.tr(),
    FiscalState.authorized => (number == null || number.isEmpty)
        ? 'forms.serviceOrder.fiscalKindAuthorized'.tr()
        : 'forms.fiscal.nfeSealAuthorized'.tr(args: [number]),
    FiscalState.processing => 'forms.fiscal.stateProcessing'.tr(),
    FiscalState.denied => 'forms.fiscal.stateDenied'.tr(),
    FiscalState.rejected => 'forms.serviceOrder.fiscalKindRejected'.tr(),
    FiscalState.failed => 'forms.serviceOrder.fiscalKindFailed'.tr(),
    FiscalState.cancelled => 'forms.serviceOrder.fiscalKindCancelled'.tr(),
    FiscalState.cancelInFlight =>
      'forms.serviceOrder.fiscalKindCancelInFlight'.tr(),
    FiscalState.inFlight => 'forms.serviceOrder.fiscalKindInFlight'.tr(),
    FiscalState.unavailable => 'forms.serviceOrder.fiscalStateUnavailable'.tr(),
    _ => 'forms.serviceOrder.fiscalStateUnknown'.tr(),
  };
  return environment == 'H'
      ? '$base · ${'forms.serviceOrder.fiscalEnvRestricted'.tr()}'
      : base;
}
