import 'package:core/core.dart';
import 'package:equatable/equatable.dart';

import '../../domain/entity/number_void_entity.dart';

/// O que a tela diz depois de pedir uma inutilização — a régua da ficha do
/// NFE.E1.P3 (§5). Os códigos são os da nfe-api (`src/nfe/void-range.ts`,
/// `src/modules/operations/operations.service.ts`); os textos são suposição
/// confirmada no "sim" da ficha (Valdo, 2026-12-11).
enum VoidNoticeKind {
  /// 201 (102 ou 563): a faixa saiu; a tela refaz a consulta (D-NE309).
  done,

  /// 400 `VALIDATION_FAILED` (o DTO): a frase de cada campo.
  invalid,

  /// 4xx da nfe-api sem tratamento próprio (422 `FISCAL_DOCUMENT_INVALID`,
  /// `FISCAL_EMITTER_INCOMPLETE`, os 409 da faixa, do emissor e do
  /// certificado): a frase da nfe-api.
  refused,

  /// 422 `FISCAL_VOID_REJECTED`: o fisco recusou (com o código).
  rejected,

  /// 409 `FISCAL_VOID_IN_FLIGHT` da mesma série e faixa: esperar e reenviar
  /// com o ano do pedido pendente.
  inFlightSame,

  /// 409 `FISCAL_VOID_IN_FLIGHT` de outra faixa: diz qual está pendente.
  inFlightOther,

  /// 409 `RESOURCE_BUSY` ou 429 (disjuntor): tentar de novo em instantes.
  busy,

  /// 502/503 com `next = resend-same-range`: a faixa ficou pendente.
  pending,

  /// 502 `FISCAL_AUTHORITY_AUTH_FAILED`: credencial ou cadeia recusada; a
  /// faixa ficou pendente.
  authFailed,

  /// 503 sem `next`: nada ficou pendente.
  unavailable,

  /// 403 `ADMIN_REQUIRED`.
  notAdmin,

  /// 415, rede, resposta ilegível ou outro: a falha técnica da casa.
  failed,
}

class VoidNotice extends Equatable {
  const VoidNotice(this.kind, {this.args = const [], this.failure, this.resend});

  final VoidNoticeKind kind;

  /// Os argumentos da mensagem (faixa, ano, código do fisco).
  final List<String> args;

  /// A falha da nfe-api, quando a tela mostra a frase dela.
  final Failure? failure;

  /// O pedido do botão "Reenviar" (mesma faixa e motivo; o ano lido do
  /// `voidId`), quando a régua o oferece.
  final NumberVoidRequest? resend;

  /// A chave i18n da mensagem.
  String get key => 'forms.invoiceSequence.void.${kind.name}';

  @override
  List<Object?> get props => [kind, args, failure, resend];
}

/// O valor de `fields.next` do pedido em voo (`operations.service.ts:99`).
const resendSameRange = 'resend-same-range';

/// A régua: a falha da nfe-api → o que a tela diz e se oferece reenvio.
/// [sent] é o pedido que falhou (o reenvio repete série, faixa e motivo).
VoidNotice voidNoticeOf(Failure f, NumberVoidRequest sent) {
  // decide pelo `next`, não pelo código: só o pedido em voo deixa a faixa pendente
  if (f.fieldMessage('next') == resendSameRange) {
    final range = VoidRange.parse(f.fieldMessage('voidId'));
    return VoidNotice(VoidNoticeKind.pending, failure: f, resend: sent.withYear(range?.year ?? sent.year));
  }
  switch (f.code) {
    case 'FISCAL_AUTHORITY_AUTH_FAILED':
      return VoidNotice(VoidNoticeKind.authFailed, failure: f, resend: sent);
    case 'FISCAL_VOID_IN_FLIGHT':
      final range = VoidRange.parse(f.fieldMessage('voidId'));
      if (range == null) return VoidNotice(VoidNoticeKind.refused, failure: f);
      if (range.sameRangeAs(sent)) {
        return VoidNotice(VoidNoticeKind.inFlightSame,
            args: ['${range.year}'], failure: f, resend: sent.withYear(range.year));
      }
      return VoidNotice(VoidNoticeKind.inFlightOther,
          args: ['${range.serie}', '${range.from}', '${range.to}', '${range.year}'], failure: f);
    case 'VALIDATION_FAILED':
      return VoidNotice(VoidNoticeKind.invalid, failure: f);
    case 'FISCAL_VOID_REJECTED':
      return VoidNotice(VoidNoticeKind.rejected, args: [f.fieldMessage('authorityCode') ?? ''], failure: f);
    case 'RESOURCE_BUSY':
      return const VoidNotice(VoidNoticeKind.busy);
    case 'ADMIN_REQUIRED':
      return const VoidNotice(VoidNoticeKind.notAdmin);
  }
  final status = f.statusCode;
  if (status == 429) return const VoidNotice(VoidNoticeKind.busy);
  if (status == 503) return VoidNotice(VoidNoticeKind.unavailable, failure: f);
  if (status != null && status >= 400 && status < 500 && status != 401 && status != 415) {
    return VoidNotice(VoidNoticeKind.refused, failure: f);
  }
  return VoidNotice(VoidNoticeKind.failed, failure: f);
}
