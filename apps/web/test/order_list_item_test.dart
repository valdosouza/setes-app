import 'package:flutter_test/flutter_test.dart';
import 'package:setes_web/app/modules/orders/domain/entity/order_entity.dart';

void main() {
  const base = {'id': 7, 'customerId': 1, 'salesmanId': 2, 'status': 'F'};

  test('lê modelo e número da nota', () {
    final o = OrderListItem.fromJson({...base, 'invoiceModel': 'SE', 'invoiceNumber': '123'});
    expect(o.invoiceModel, 'SE');
    expect(o.invoiceNumber, '123');
  });

  test('55 sem número: modelo vem, número nulo', () {
    final o = OrderListItem.fromJson({...base, 'invoiceModel': '55', 'invoiceNumber': null});
    expect(o.invoiceModel, '55');
    expect(o.invoiceNumber, isNull);
  });

  test('API antiga (campos ausentes) = nulos', () {
    final o = OrderListItem.fromJson(base);
    expect(o.invoiceModel, isNull);
    expect(o.invoiceNumber, isNull);
  });
}
