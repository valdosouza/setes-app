// NFE.E1.P1 mudança 5: o "No fisco" da NF-e na devolução faturada (ramo
// `order-returns`, D-NE25) — o mesmo do pedido, SEM o cancelar (Q-P10-1,
// Valdo 2026-12-05, "Sim, sem o cancelar": o CANCELAR da devolução só existe
// no setes-api:NFE.E1.P11; um `can('CANCELAR')` nesta tela reprovaria a cerca
// D-PV51). A seção em si é provada no nfe_fiscal_section_test.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:setes_web/app/modules/order_returns/domain/entity/order_return_entity.dart';

void main() {
  test('o detalhe da devolução lê invoiceDtEmission (setes-api:NFE.E1.P10); ausente = nulo', () {
    expect(OrderReturnFull.fromJson({'id': 2, 'invoiceDtEmission': '2026-12-01'}).invoiceDtEmission, '2026-12-01');
    expect(OrderReturnFull.fromJson({'id': 2, 'invoiceDtEmission': null}).invoiceDtEmission, isNull);
    expect(OrderReturnFull.fromJson({'id': 2}).invoiceDtEmission, isNull);
  });

  test('a tela da devolução monta o "No fisco" com transmitir e consultar, sem nenhum cancelar', () {
    final src = File('lib/app/modules/order_returns/presentation/page/order_return_page.dart').readAsStringSync();
    expect(src, contains('NfeFiscalPanel('));
    expect(src, contains("canTransmit: CurrentInterface.can('TRANSMITIR')"));
    expect(src, contains("canConsult: CurrentInterface.can('CONSULTAR')"));
    expect(RegExp(r'''can\(\s*['"]CANCELAR['"]''').hasMatch(src), isFalse);
    expect(src, isNot(contains('canCancelAtAuthority')));
    expect(src, isNot(contains('onApplyLocalCancel')));
  });

  // NFE.E1.P2 mudança 5: no pedido o "Cancelar NF-e no fisco" virou callback
  // da página (que lê o plano antes); a devolução segue sem o cancelar
  test('a devolução segue sem o cancelar: não passa o callback nem abre o diálogo do motivo', () {
    final src = File('lib/app/modules/order_returns/presentation/page/order_return_page.dart').readAsStringSync();
    expect(src, isNot(contains('onCancelAtAuthority')));
    expect(src, isNot(contains('showAuthorityCancelDialog')));
    expect(src, isNot(contains('OrderAuthorityCancel')));
  });
}
