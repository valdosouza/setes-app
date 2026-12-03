import 'package:flutter_test/flutter_test.dart';

import 'package:setes_web/app/modules/service_orders/domain/entity/service_order_fiscal_entity.dart'
    as via_os;
import 'package:setes_web/app/shared/fiscal/fiscal.dart';

/// NFE.E1.P1 mudança 2: o estado e os kinds do "No fisco" moram em
/// `shared/fiscal` e a OS (NFS-e) segue enxergando os mesmos valores.
void main() {
  test('a OS e a peça comum enxergam os MESMOS estados', () {
    expect(via_os.NfseState.authorized, FiscalState.authorized);
    expect(via_os.NfseState.transmittable, FiscalState.transmittable);
    expect(via_os.NfseState.cancelInFlight, 'cancel_in_flight');
    expect(via_os.FiscalState.denied, 'denied');
  });

  test('só nunca transmitida, rejeitada ou com falha cabe transmitir de novo', () {
    expect(FiscalState.transmittable, {'none', 'rejected', 'failed'});
    expect(FiscalState.transmittable.contains(FiscalState.denied), isFalse);
    expect(FiscalState.transmittable.contains(FiscalState.processing), isFalse);
  });

  test('os kinds da NF-e (P e D) existem ao lado dos da NFS-e', () {
    expect(FiscalTransmissionKind.processing, 'P');
    expect(FiscalTransmissionKind.denied, 'D');
    expect(FiscalTransmissionKind.authorized, 'A');
  });

  test('data do fisco: ISO com hora, só data e formato desconhecido', () {
    expect(fiscalDateTimeToDisplay('2026-11-30T14:05:09-03:00'), '30/11/2026 14:05');
    expect(fiscalDateTimeToDisplay('2026-11-30'), '30/11/2026');
    expect(fiscalDateTimeToDisplay('ontem'), 'ontem');
    expect(fiscalDateTimeToDisplay(null), '');
  });
}
