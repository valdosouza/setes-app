import 'package:easy_localization/easy_localization.dart';

import '../../domain/entity/service_order_fiscal_entity.dart';

// rótulos comuns (kind, origem, ambiente, data) moraram aqui até a NFE.E1.P1
export '../../../../shared/fiscal/fiscal_format.dart';

/// Rótulo do ESTADO da NFS-e (o `state` derivado pelo servidor) — na linha da
/// lista e na seção. Autorizada com número mostra o nº; homologação é sempre
/// sinalizada (não vale como documento). `unavailable` = a voz do fisco
/// ilegível agora (D-F130 — a lista não cai). Estado desconhecido = neutro.
String fiscalSealLabel(String state, {String? nfseNumber, String? environment}) {
  final base = switch (state) {
    NfseState.none => 'forms.serviceOrder.fiscalStateNone'.tr(),
    NfseState.authorized => (nfseNumber == null || nfseNumber.isEmpty)
        ? 'forms.serviceOrder.fiscalKindAuthorized'.tr()
        : 'forms.serviceOrder.fiscalSealAuthorized'.tr(args: [nfseNumber]),
    NfseState.rejected => 'forms.serviceOrder.fiscalKindRejected'.tr(),
    NfseState.failed => 'forms.serviceOrder.fiscalKindFailed'.tr(),
    NfseState.cancelled => 'forms.serviceOrder.fiscalKindCancelled'.tr(),
    NfseState.cancelInFlight => 'forms.serviceOrder.fiscalKindCancelInFlight'.tr(),
    NfseState.inFlight || NfseState.processing => 'forms.serviceOrder.fiscalKindInFlight'.tr(),
    NfseState.unavailable => 'forms.serviceOrder.fiscalStateUnavailable'.tr(),
    _ => 'forms.serviceOrder.fiscalStateUnknown'.tr(),
  };
  return environment == 'H'
      ? '$base · ${'forms.serviceOrder.fiscalEnvRestricted'.tr()}'
      : base;
}
