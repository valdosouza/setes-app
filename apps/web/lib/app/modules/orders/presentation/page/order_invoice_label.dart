/// Texto da nota gerada na lista de vendas e no aviso do faturamento
/// (NFE.E1.P4, PM-22). Função pura: devolve a CHAVE i18n e os argumentos;
/// quem chama traduz. O 55 nasce sem número fiscal (D-NE257: o número sai na
/// transmissão), por isso "sem número ainda"; SE/65 mostram o número.
library;

/// Chave i18n + argumentos de um rótulo de nota.
class OrderInvoiceLabel {
  const OrderInvoiceLabel(this.key, [this.args = const []]);

  final String       key;
  final List<String> args;

  @override
  bool operator ==(Object other) =>
      other is OrderInvoiceLabel && other.key == key && _same(other.args, args);

  @override
  int get hashCode => Object.hash(key, Object.hashAll(args));

  static bool _same(List<String> a, List<String> b) =>
      a.length == b.length && [for (var i = 0; i < a.length; i++) a[i] == b[i]].every((e) => e);
}

String _clean(String? v) => v?.trim() ?? '';

/// Linha da lista: null quando o pedido não gerou nota (aberto, ou API antiga).
OrderInvoiceLabel? orderListInvoiceLabel({String? model, String? number}) {
  final m = _clean(model);
  final n = _clean(number);
  if (m.isEmpty) return null;
  if (m == '55') {
    return n.isEmpty
        ? const OrderInvoiceLabel('forms.order.invoiceNfeNoNumber')
        : OrderInvoiceLabel('forms.order.invoiceNfeNumber', [n]);
  }
  if (n.isEmpty) return null;
  if (m == 'SE') return OrderInvoiceLabel('forms.order.invoiceServiceNumber', [n]);
  return OrderInvoiceLabel('forms.order.invoiceOtherNumber', [m, n]);
}

/// Aviso do faturamento. [withoutIbscbsReasons] != null = ramo "saiu SEM o
/// grupo IBS/CBS". Nota que não é 55 sem número mantém o texto de sempre.
OrderInvoiceLabel orderBilledNotice({
  required String model,
  required String invoiceNumber,
  String? withoutIbscbsReasons,
}) {
  final n = _clean(invoiceNumber);
  final noNumber55 = _clean(model) == '55' && n.isEmpty;
  if (withoutIbscbsReasons != null) {
    return noNumber55
        ? OrderInvoiceLabel('forms.order.invoiceGeneratedNfeNoNumberNoIbscbs', [withoutIbscbsReasons])
        : OrderInvoiceLabel('forms.order.invoiceGeneratedNoIbscbs', [n, withoutIbscbsReasons]);
  }
  return noNumber55
      ? const OrderInvoiceLabel('forms.order.invoiceGeneratedNfeNoNumber')
      : OrderInvoiceLabel('forms.order.invoiceGenerated', [n]);
}
