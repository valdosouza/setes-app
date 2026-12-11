import 'package:core/core.dart';
import 'package:equatable/equatable.dart';

/// Entidades da tela 'invoice-sequence-control' — Controle de sequência de
/// notas (setes-app:NFE.E1.P3; D-NE250, D-NE258, D-NE300 a D-NE302). Espelho do
/// `GET /api/invoice-sequence-control` do setes-api (setes-api:NFE.E1.P6): um
/// item por número do intervalo pedido, com o que o fisco registrou para ele.
/// A tela não decide situação: só mostra o que a consulta devolve (RF-NFE-60).

/// O que o fisco registrou para o número (D-NE301: não existe "pendente" na
/// tabela de controle — o número sem registro sai como [missing]).
enum InvoiceSequenceSituation {
  authorized('authorized'),
  cancelled('cancelled'),
  denied('denied'),
  voided('voided'),
  missing('missing');

  const InvoiceSequenceSituation(this.wire);

  /// O valor no fio (`situation` do item).
  final String wire;

  /// O valor do fio — situação desconhecida é resposta ilegível, nunca um
  /// "faltando" calado (a tela diria que o número está livre).
  static InvoiceSequenceSituation parse(Object? v) {
    for (final s in values) {
      if (s.wire == v) return s;
    }
    throw FormatException('situation desconhecida: $v');
  }
}

/// Um número da sequência pedida.
class InvoiceSequenceItem extends Equatable {
  const InvoiceSequenceItem({
    required this.number,
    required this.situation,
    this.orderId,
    this.accessKey,
    this.dtRecord,
    this.note,
    this.pendingOrderId,
  });

  final int number;
  final InvoiceSequenceSituation situation;

  /// O **id** do pedido (= a nota) dono do número — não o número da venda;
  /// nulo no número que falta e no inutilizado.
  final int? orderId;
  final String? accessKey;

  /// Quando o fisco registrou a situação, na hora do estabelecimento.
  final String? dtRecord;
  final String? note;

  /// Só no número que falta: o **id** do pedido cuja nota usa o número sem
  /// registro do fisco (rejeitada, sem resposta, cancelada só no ERP com o
  /// pedido aberto — D-NE308).
  final int? pendingOrderId;

  /// O "número gerado" da T1: falta no fisco, mas um pedido o está usando.
  bool get inUse => situation == InvoiceSequenceSituation.missing && pendingOrderId != null;

  /// O pedido cujo "No fisco" a linha abre (D-NE281; Q-NFE-P3-6): o dono do
  /// número ou, no número em uso, o pedido ao lado. Nulo = a linha não abre.
  int? get panelInvoiceId => switch (situation) {
        InvoiceSequenceSituation.voided => null,
        InvoiceSequenceSituation.missing => pendingOrderId,
        _ => orderId,
      };

  factory InvoiceSequenceItem.fromJson(Map<String, dynamic> json) {
    final number = jsonInt(json['number']);
    if (number == null) throw FormatException('number ausente: ${json['number']}');
    return InvoiceSequenceItem(
      number: number,
      situation: InvoiceSequenceSituation.parse(json['situation']),
      orderId: jsonInt(json['orderId']),
      accessKey: json['accessKey']?.toString(),
      dtRecord: json['dtRecord']?.toString(),
      note: json['note']?.toString(),
      pendingOrderId: jsonInt(json['pendingOrderId']),
    );
  }

  @override
  List<Object?> get props => [number, situation, orderId, accessKey, dtRecord, note, pendingOrderId];
}

/// O filtro da consulta (o modelo é fixo: 55 — o único numerado na
/// transmissão). Espelho do DTO do setes-api (`invoice-sequence-control.dto.ts`).
class InvoiceSequenceQuery extends Equatable {
  const InvoiceSequenceQuery({
    required this.serie,
    required this.environment,
    required this.from,
    required this.to,
  });

  static const model = '55';
  static const serieMax = 999;
  static const numberMax = 999999999;

  /// No máximo 1.000 números por consulta (S7 do setes-api:NFE.E1.P6).
  static const rangeMax = 1000;

  final int serie;

  /// 'H' (homologação) ou 'P' (produção) — sequências separadas.
  final String environment;
  final int from;
  final int to;

  /// A chave i18n do primeiro erro do filtro (o espelho local do DTO), ou
  /// nulo quando a consulta pode ir.
  String? get invalidKey {
    if (serie < 0 || serie > serieMax) return 'forms.invoiceSequence.errors.serie';
    if (environment != 'H' && environment != 'P') return 'forms.invoiceSequence.errors.environment';
    if (from < 1 || from > numberMax || to < 1 || to > numberMax) return 'forms.invoiceSequence.errors.number';
    if (to < from) return 'forms.invoiceSequence.errors.order';
    if (to - from + 1 > rangeMax) return 'forms.invoiceSequence.errors.range';
    return null;
  }

  Map<String, String> get queryParameters => {
        'model': model,
        'serie': '$serie',
        'environment': environment,
        'from': '$from',
        'to': '$to',
      };

  @override
  List<Object?> get props => [serie, environment, from, to];
}
