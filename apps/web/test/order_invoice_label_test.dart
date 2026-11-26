import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:setes_web/app/modules/orders/presentation/page/order_invoice_label.dart';

String _tr(String lang, OrderInvoiceLabel l) {
  Map<String, dynamic> m = jsonDecode(File('assets/translations/$lang.json').readAsStringSync());
  for (final p in l.key.split('.')) {
    m = (m[p] is Map) ? m[p] as Map<String, dynamic> : {'': m[p]};
    if (m.containsKey('')) break;
  }
  var t = m[''] as String;
  for (final a in l.args) {
    t = t.replaceFirst('{}', a);
  }
  return t;
}

void main() {
  group('lista', () {
    test('55 sem número', () {
      final l = orderListInvoiceLabel(model: '55', number: null)!;
      expect(_tr('pt', l), 'NF-e (55) — sem número ainda (sai ao transmitir)');
      expect(_tr('en', l), startsWith('NF-e (55) — no number yet'));
    });
    test('55 com número (após transmitir)', () {
      expect(_tr('pt', orderListInvoiceLabel(model: '55', number: '9')!), 'NF-e 9');
    });
    test('SE mostra o número', () {
      final l = orderListInvoiceLabel(model: 'SE', number: '123')!;
      expect(_tr('pt', l), 'Nota de serviço (SE) nº 123');
      expect(_tr('en', l), 'Service invoice (SE) no. 123');
    });
    test('65 mostra modelo e número', () {
      expect(_tr('pt', orderListInvoiceLabel(model: '65', number: '5')!), 'Nota 65 nº 5');
    });
    test('sem nota = nada', () {
      expect(orderListInvoiceLabel(), isNull);
      expect(orderListInvoiceLabel(model: 'SE', number: ''), isNull);
    });
  });

  group('aviso do faturamento', () {
    test('55 sem número, nos dois ramos', () {
      final a = orderBilledNotice(model: '55', invoiceNumber: '');
      expect(_tr('pt', a), 'NF-e (55) gerada — sem número ainda (sai ao transmitir)');
      final b = orderBilledNotice(model: '55', invoiceNumber: '', withoutIbscbsReasons: 'X');
      expect(_tr('pt', b), endsWith('saiu SEM o grupo IBS/CBS: X'));
      expect(_tr('en', b), endsWith('left WITHOUT the IBS/CBS group: X'));
    });
    test('SE e 55 numerado mantêm o texto de sempre', () {
      expect(_tr('pt', orderBilledNotice(model: 'SE', invoiceNumber: '12')), 'Fatura 12 gerada');
      expect(_tr('pt', orderBilledNotice(model: '55', invoiceNumber: '3')), 'Fatura 3 gerada');
      expect(_tr('pt', orderBilledNotice(model: 'SE', invoiceNumber: '12', withoutIbscbsReasons: 'Y')),
          'Fatura 12 gerada — saiu SEM o grupo IBS/CBS: Y');
    });
  });
}
