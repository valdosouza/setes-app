import 'package:core/core.dart';
import 'package:equatable/equatable.dart';

import 'fiscal_state.dart';

/// Entidades da VOZ do fisco da NF-e (nfe-api — `openapi/nfe-api.v1.yaml`;
/// NFE.E1.P1). O app é cliente DIRETO da nfe-api (D-F4) e NUNCA decide fato
/// fiscal (D-F142): o `state` e a tentativa vigente vêm do servidor; o kind é
/// só RÓTULO. Identidade: o `invoiceId` da nfe-api é o id do pedido (ou da
/// devolução) — a nota tem o MESMO id.

/// Uma tentativa ao fisco (linha de `transmissions`).
class NfeTransmission extends Equatable {
  const NfeTransmission({
    required this.attempt,
    this.environment,
    this.accessKey,
    this.authorizer,
    this.dhEmi,
    this.receipt,
    this.protocol,
    this.dhAuthorization,
    this.lastKind,
    this.lastCode,
    this.number,
    this.serie,
    this.notRegisteredAt,
  });

  final int attempt;

  /// 'H' homologação · 'P' produção — só rótulo.
  final String? environment;
  final String? accessKey;
  final String? authorizer;
  final String? dhEmi;

  /// nRec — só se em processamento (103/105).
  final String? receipt;
  final String? protocol;
  final String? dhAuthorization;
  final String? lastKind;

  /// cStat cru (3 ou 4 dígitos).
  final String? lastCode;

  /// nNF — lido da chave pelo servidor.
  final String? number;
  final String? serie;

  /// Fato da rota `reconfirm` (o fisco não registrou) — nunca voz.
  final String? notRegisteredAt;

  factory NfeTransmission.fromJson(Map<String, dynamic> json) => NfeTransmission(
        attempt:         jsonInt(json['attempt']) ?? 0,
        environment:     json['environment'] as String?,
        accessKey:       json['accessKey']?.toString(),
        authorizer:      json['authorizer']?.toString(),
        dhEmi:           json['dhEmi']?.toString(),
        receipt:         json['receipt']?.toString(),
        protocol:        json['protocol']?.toString(),
        dhAuthorization: json['dhAuthorization']?.toString(),
        lastKind:        json['lastKind'] as String?,
        lastCode:        json['lastCode']?.toString(),
        number:          json['number']?.toString(),
        serie:           json['serie']?.toString(),
        notRegisteredAt: json['notRegisteredAt']?.toString(),
      );

  @override
  List<Object?> get props => [
        attempt, environment, accessKey, authorizer, dhEmi, receipt, protocol,
        dhAuthorization, lastKind, lastCode, number, serie, notRegisteredAt,
      ];
}

/// Uma fala do fisco (linha de `voices`) — append-only.
class NfeVoice extends Equatable {
  const NfeVoice({
    required this.attempt,
    required this.event,
    required this.kind,
    this.authorityCode,
    this.message,
    this.dh,
    this.source,
  });

  final int attempt;
  final int event;
  final String kind;

  /// cStat cru do fisco.
  final String? authorityCode;
  final String? message;

  /// Instante da VOZ do fisco (null nos fatos nossos — K da reserva, N).
  final String? dh;

  /// 'P' resposta direta · 'Q' consulta.
  final String? source;

  factory NfeVoice.fromJson(Map<String, dynamic> json) => NfeVoice(
        attempt:       jsonInt(json['attempt']) ?? 0,
        event:         jsonInt(json['event']) ?? 0,
        kind:          json['kind'] as String? ?? '',
        authorityCode: json['authorityCode']?.toString(),
        message:       json['message'] as String?,
        dh:            json['dh']?.toString(),
        source:        json['source'] as String?,
      );

  @override
  List<Object?> get props => [attempt, event, kind, authorityCode, message, dh, source];
}

/// Evento do DOCUMENTO no fisco (hoje só o 110111, cancelamento).
class NfeDocumentEvent extends Equatable {
  const NfeDocumentEvent({
    required this.eventType,
    required this.sequence,
    required this.kind,
    this.authorityCode,
    this.protocol,
    this.dh,
  });

  final String eventType;
  final int sequence;
  final String kind;
  final String? authorityCode;
  final String? protocol;
  final String? dh;

  factory NfeDocumentEvent.fromJson(Map<String, dynamic> json) => NfeDocumentEvent(
        eventType:     json['eventType']?.toString() ?? '',
        sequence:      jsonInt(json['sequence']) ?? 0,
        kind:          json['kind'] as String? ?? '',
        authorityCode: json['authorityCode']?.toString(),
        protocol:      json['protocol']?.toString(),
        dh:            json['dh']?.toString(),
      );

  @override
  List<Object?> get props => [eventType, sequence, kind, authorityCode, protocol, dh];
}

List<T> _list<T>(Object? raw, T Function(Map<String, dynamic>) fromJson) => [
      for (final e in raw is List ? raw : const [])
        if (e is Map<String, dynamic>) fromJson(e),
    ];

/// A VOZ do fisco sobre a nota (`GET /v1/nfe/invoices/{id}`).
class NfeFiscalView extends Equatable {
  const NfeFiscalView({
    this.state = FiscalState.none,
    this.authorityRecorded = false,
    this.currentAttempt,
    this.transmissions = const [],
    this.voices = const [],
    this.documentEvents = const [],
    this.localCancelPending = false,
    this.cancelDeadline,
    this.xmlAvailable = false,
    this.danfeAvailable = false,
  });

  /// Estado derivado pelo servidor (D-F142) — a tela escolhe os botões por ele.
  final String state;

  /// D-NE56: o fisco REGISTROU a nota (A ou D) — o número está queimado.
  final bool authorityRecorded;
  final int? currentAttempt;
  final List<NfeTransmission> transmissions;
  final List<NfeVoice> voices;
  final List<NfeDocumentEvent> documentEvents;

  /// Voz C (ou D) sem o C local aplicado pelo setes-api (DERIVADO — D-F28).
  final bool localCancelPending;

  /// Fim do prazo da UF — AVISO (a recusa é da SEFAZ).
  final String? cancelDeadline;
  final bool xmlAvailable;
  final bool danfeAvailable;

  /// A tentativa vigente — pelo número que o SERVIDOR escolheu (nunca
  /// `transmissions.last`).
  NfeTransmission? get current {
    for (final t in transmissions) {
      if (t.attempt == currentAttempt) return t;
    }
    return null;
  }

  /// O número da NF-e para o selo: o da tentativa vigente (o servidor o lê da
  /// chave); vazio/ausente = sem número ainda.
  String? get number {
    final n = current?.number;
    return n == null || n.isEmpty ? null : n;
  }

  bool get canTransmitState => FiscalState.transmittable.contains(state);

  factory NfeFiscalView.fromJson(Map<String, dynamic> json) => NfeFiscalView(
        state:              json['state'] is String ? json['state'] as String : FiscalState.unknown,
        authorityRecorded:  json['authorityRecorded'] == true,
        currentAttempt:     jsonInt(json['currentAttempt']),
        transmissions:      _list(json['transmissions'], NfeTransmission.fromJson),
        voices:             _list(json['voices'], NfeVoice.fromJson),
        documentEvents:     _list(json['documentEvents'], NfeDocumentEvent.fromJson),
        localCancelPending: json['localCancelPending'] == true,
        cancelDeadline:     json['cancelDeadline']?.toString(),
        xmlAvailable:       json['xmlAvailable'] == true,
        danfeAvailable:     json['danfeAvailable'] == true,
      );

  @override
  List<Object?> get props => [
        state, authorityRecorded, currentAttempt, transmissions, voices,
        documentEvents, localCancelPending, cancelDeadline, xmlAvailable,
        danfeAvailable,
      ];
}

/// Resultado do transmitir (`POST …/transmit`: 201 autorizada, 202 em
/// processamento). 150 em [authorityCode] = autorizada FORA DE PRAZO.
class NfeTransmitResult extends Equatable {
  const NfeTransmitResult({
    required this.invoiceId,
    this.attempt = 0,
    this.accessKey,
    this.number,
    this.serie,
    this.protocol,
    this.receipt,
    this.kind,
    this.authorityCode,
    this.incident,
  });

  final int invoiceId;
  final int attempt;
  final String? accessKey;
  final String? number;
  final String? serie;
  final String? protocol;
  final String? receipt;

  /// 'A' autorizada · 'P' em processamento — só para escolher a mensagem.
  final String? kind;
  final String? authorityCode;

  /// Pendência crítica (digVal, arquivo em conflito): pede a mão de alguém.
  final String? incident;

  bool get authorizedLate => authorityCode == '150';

  factory NfeTransmitResult.fromJson(Map<String, dynamic> json) => NfeTransmitResult(
        invoiceId:     jsonInt(json['invoiceId']) ?? 0,
        attempt:       jsonInt(json['attempt']) ?? 0,
        accessKey:     json['accessKey']?.toString(),
        number:        json['number']?.toString(),
        serie:         json['serie']?.toString(),
        protocol:      json['protocol']?.toString(),
        receipt:       json['receipt']?.toString(),
        kind:          json['kind'] as String?,
        authorityCode: json['authorityCode']?.toString(),
        incident:      json['incident']?.toString(),
      );

  @override
  List<Object?> get props =>
      [invoiceId, attempt, accessKey, number, serie, protocol, receipt, kind, authorityCode, incident];
}

/// Resultado da consulta (`POST …/refresh`).
class NfeRefreshResult extends Equatable {
  const NfeRefreshResult({
    this.changed = false,
    this.kind,
    this.accessKey,
    this.reason,
    this.incident,
    this.notRegistered = false,
    this.next,
    this.localCancelPending = false,
  });

  /// true = a consulta trouxe voz nova.
  final bool changed;
  final String? kind;
  final String? accessKey;

  /// Por que nada foi gravado (ambíguo, 217, 106…).
  final String? reason;
  final String? incident;

  /// 217 com a nossa chave: a consulta NÃO grava; só o `reconfirm`.
  final bool notRegistered;

  /// 'consult-key' · 'consult-receipt'.
  final String? next;
  final bool localCancelPending;

  factory NfeRefreshResult.fromJson(Map<String, dynamic> json) => NfeRefreshResult(
        changed:            json['changed'] == true,
        kind:               json['kind'] as String?,
        accessKey:          json['accessKey']?.toString(),
        reason:             json['reason']?.toString(),
        incident:           json['incident']?.toString(),
        notRegistered:      json['notRegistered'] == true,
        next:               json['next']?.toString(),
        localCancelPending: json['localCancelPending'] == true,
      );

  @override
  List<Object?> get props =>
      [changed, kind, accessKey, reason, incident, notRegistered, next, localCancelPending];
}

/// Resultado do reconfirmar (`POST …/reconfirm`, D-NE235).
class NfeReconfirmResult extends Equatable {
  const NfeReconfirmResult({this.recorded = false, this.reason, this.detail});

  /// true = o fato "o fisco não registrou" foi gravado agora.
  final bool recorded;
  final String? reason;
  final String? detail;

  factory NfeReconfirmResult.fromJson(Map<String, dynamic> json) => NfeReconfirmResult(
        recorded: json['recorded'] == true,
        reason:   json['reason']?.toString(),
        detail:   json['detail']?.toString(),
      );

  @override
  List<Object?> get props => [recorded, reason, detail];
}

/// Resultado do cancelamento NO FISCO (`POST …/cancel`). O efeito na nota é o
/// PRÓXIMO passo (o ERP aplica o C local — [applyLocalCancel]).
class NfeCancelResult extends Equatable {
  const NfeCancelResult({
    required this.invoiceId,
    this.atAuthority = true,
    this.state,
    this.protocol,
    this.warnings = const [],
    this.applyLocalCancel = false,
    this.incident,
  });

  final int invoiceId;

  /// false = a voz C já existia (idempotente).
  final bool atAuthority;
  final String? state;
  final String? protocol;

  /// Inclui `FISCAL_CANCEL_DEADLINE` (prazo da UF vencido: só avisa).
  final List<String> warnings;
  final bool applyLocalCancel;
  final String? incident;

  factory NfeCancelResult.fromJson(Map<String, dynamic> json) => NfeCancelResult(
        invoiceId:        jsonInt(json['invoiceId']) ?? 0,
        atAuthority:      json['atAuthority'] != false,
        state:            json['state']?.toString(),
        protocol:         json['protocol']?.toString(),
        warnings: [
          for (final w in json['warnings'] is List ? json['warnings'] as List : const [])
            if (w.toString().isNotEmpty) w.toString(),
        ],
        applyLocalCancel: json['nextStep'] == 'apply-local-cancel',
        incident:         json['incident']?.toString(),
      );

  @override
  List<Object?> get props =>
      [invoiceId, atAuthority, state, protocol, warnings, applyLocalCancel, incident];
}

/// XML da NF-e (`GET …/xml`): o procNFe e, se cancelada, o procEventoNFe.
class NfeXml extends Equatable {
  const NfeXml({required this.accessKey, required this.procNfe, this.cancelEvent});

  final String accessKey;
  final String procNfe;
  final String? cancelEvent;

  factory NfeXml.fromJson(Map<String, dynamic> json) => NfeXml(
        accessKey:   json['accessKey']?.toString() ?? '',
        procNfe:     json['procNFe']?.toString() ?? '',
        cancelEvent: json['cancelEvent']?.toString(),
      );

  @override
  List<Object?> get props => [accessKey, procNfe, cancelEvent];
}
