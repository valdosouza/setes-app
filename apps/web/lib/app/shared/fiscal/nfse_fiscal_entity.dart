import 'package:core/core.dart';
import 'package:equatable/equatable.dart';

import '../ibscbs/ibscbs.dart';
import 'fiscal_state.dart';

/// A VOZ do fisco sobre a NFS-e (nfse-api — `GET /v1/nfse/invoices/{id}` e os
/// resultados de transmitir e consultar) — peça comum de `shared/fiscal`
/// (NFE.E1.P1, mudança 4b; D-F235): a OS e o pedido com serviço leem a MESMA
/// voz. Moraram em `service_orders/domain/entity/service_order_fiscal_entity.dart`
/// até a NFE.E1.P1, onde os nomes antigos seguem como `typedef`.
///
/// O app NUNCA decide fato fiscal (D-F142): o estado vem do servidor
/// (`state`, `currentAttempt`); o kind é só RÓTULO na linha do tempo.
/// Identidade: o `invoiceId` da nfse-api é o id do pedido (D1).

/// Uma tentativa ao fisco (linha de `transmissions` da nfse-api). Os campos
/// do último evento resumem a tentativa — só para EXIBIÇÃO.
class NfseTransmission extends Equatable {
  const NfseTransmission({
    required this.attempt,
    this.environment,
    this.dpsId,
    this.accessKey,
    this.nfseNumber,
    this.dhProc,
    this.createdAt,
    this.lastQueriedAt,
    this.lastKind,
    this.lastCode,
    this.lastMessage,
    this.lastDh,
  });

  final int attempt;

  /// 'H' produção restrita (homologação) · 'P' produção — só rótulo.
  final String? environment;
  final String? dpsId;
  final String? accessKey;
  final String? nfseNumber;
  final String? dhProc;
  final String? createdAt;
  final String? lastQueriedAt;
  final String? lastKind;
  final String? lastCode;
  final String? lastMessage;
  final String? lastDh;

  factory NfseTransmission.fromJson(Map<String, dynamic> json) =>
      NfseTransmission(
        attempt:       jsonInt(json['attempt']) ?? 0,
        environment:   json['environment'] as String?,
        dpsId:         json['dpsId']?.toString(),
        accessKey:     json['accessKey']?.toString(),
        nfseNumber:    json['nfseNumber']?.toString(),
        dhProc:        json['dhProc']?.toString(),
        createdAt:     json['createdAt']?.toString(),
        lastQueriedAt: json['lastQueriedAt']?.toString(),
        lastKind:      json['lastKind'] as String?,
        lastCode:      json['lastCode']?.toString(),
        lastMessage:   json['lastMessage'] as String?,
        lastDh:        json['lastDh']?.toString(),
      );

  @override
  List<Object?> get props => [
        attempt, environment, dpsId, accessKey, nfseNumber, dhProc, createdAt,
        lastQueriedAt, lastKind, lastCode, lastMessage, lastDh,
      ];
}

/// Uma fala do fisco (linha de `events` da nfse-api) — append-only.
class NfseEvent extends Equatable {
  const NfseEvent({
    required this.attempt,
    required this.event,
    required this.kind,
    this.authorityCode,
    this.message,
    this.dh,
    this.source,
    this.createdAt,
  });

  final int attempt;
  final int event;
  final String kind;

  /// Código CRU do fisco (E0xxx, tpEvento do cancelamento…).
  final String? authorityCode;
  final String? message;

  /// Instante da VOZ do fisco (null nos fatos nossos — K da reserva, N).
  final String? dh;

  /// 'P' resposta direta · 'Q' consulta.
  final String? source;
  final String? createdAt;

  factory NfseEvent.fromJson(Map<String, dynamic> json) =>
      NfseEvent(
        attempt:       jsonInt(json['attempt']) ?? 0,
        event:         jsonInt(json['event']) ?? 0,
        kind:          json['kind'] as String? ?? '',
        authorityCode: json['authorityCode']?.toString(),
        message:       json['message'] as String?,
        dh:            json['dh']?.toString(),
        source:        json['source'] as String?,
        createdAt:     json['createdAt']?.toString(),
      );

  @override
  List<Object?> get props =>
      [attempt, event, kind, authorityCode, message, dh, source, createdAt];
}

/// D-F67/D-F76: a NFS-e vigente foi cancelada por SUBSTITUIÇÃO no fisco
/// (e105102) — existe uma SUBSTITUTA que o ERP não conhece. A decisão humana
/// (manter × cancelar) é do ERP (na OS, `ServiceOrderFiscalEffect`).
class NfseSubstitution extends Equatable {
  const NfseSubstitution({this.substituteAccessKey});

  /// Chave da SUBSTITUTA — null = XML do evento indisponível (a tela diz
  /// "indisponível", nunca inventa).
  final String? substituteAccessKey;

  bool get hasSubstituteKey =>
      substituteAccessKey != null && substituteAccessKey!.isNotEmpty;

  factory NfseSubstitution.fromJson(Map<String, dynamic> json) =>
      NfseSubstitution(
          substituteAccessKey: json['substituteAccessKey']?.toString());

  @override
  List<Object?> get props => [substituteAccessKey];
}

T? _optionalBlock<T>(
        Object? raw, T Function(Map<String, dynamic> json) fromJson) =>
    raw is Map<String, dynamic> ? fromJson(raw) : null;

/// A VOZ do fisco sobre a nota (nfse-api — `GET /v1/nfse/invoices/{id}`).
class NfseFiscalView extends Equatable {
  const NfseFiscalView({
    this.state = NfseState.none,
    this.currentAttempt,
    this.transmissions = const [],
    this.events = const [],
    this.localCancelPending = false,
    this.substitution,
    this.xmlAvailable = false,
    this.danfseAvailable = false,
    this.ibscbs,
  });

  /// Estado derivado pelo núcleo (D-F142) — a tela escolhe os botões por ele.
  final String state;

  /// D-F142: a tentativa VIGENTE (`currentOf` do núcleo — a registrada pelo
  /// fisco, senão a última). null = nunca transmitida nesta vida.
  final int? currentAttempt;
  final List<NfseTransmission> transmissions;
  final List<NfseEvent> events;

  /// Voz C do fisco sem o C local (a nfse-api diz; o ERP dá o efeito exato).
  final bool localCancelPending;
  final NfseSubstitution? substitution;
  final bool xmlAvailable;
  final bool danfseAvailable;

  /// IB-3 (D-IB75/D-IB77): a declaração IBS/CBS ENVIADA (do XML autorizado) e os VALORES que o fisco calculou — só exibição; null =
  /// sem NFS-e nesta vida (ou nfse-api anterior).
  final IbscbsFiscal? ibscbs;

  /// A tentativa vigente — pelo número que o SERVIDOR escolheu (nunca
  /// `transmissions.last`: a registrada pode não ser a última).
  NfseTransmission? get current {
    for (final t in transmissions) {
      if (t.attempt == currentAttempt) return t;
    }
    return null;
  }

  bool get isSubstituted => substitution != null;

  bool get canTransmitState => NfseState.transmittable.contains(state);

  factory NfseFiscalView.fromJson(Map<String, dynamic> json) =>
      NfseFiscalView(
        state:          json['state'] is String ? json['state'] as String : NfseState.unknown,
        currentAttempt: jsonInt(json['currentAttempt']),
        transmissions: (json['transmissions'] as List<dynamic>? ?? [])
            .map((e) => NfseTransmission.fromJson(
                e as Map<String, dynamic>))
            .toList(),
        events: (json['events'] as List<dynamic>? ?? [])
            .map((e) =>
                NfseEvent.fromJson(e as Map<String, dynamic>))
            .toList(),
        localCancelPending: json['localCancelPending'] == true,
        substitution: _optionalBlock(
            json['substitution'], NfseSubstitution.fromJson),
        xmlAvailable:    json['xmlAvailable'] == true,
        danfseAvailable: json['danfseAvailable'] == true,
        ibscbs:          IbscbsFiscal.fromJson(json['ibscbs']),
      );

  @override
  List<Object?> get props => [
        state, currentAttempt, transmissions, events, localCancelPending,
        substitution, xmlAvailable, danfseAvailable, ibscbs,
      ];
}

/// Resultado do Transmitir (nfse-api — 201 só com A).
class NfseTransmitResult extends Equatable {
  const NfseTransmitResult({
    required this.invoiceId,
    this.attempt = 0,
    this.accessKey,
    this.nfseNumber,
  });

  final int invoiceId;
  final int attempt;
  final String? accessKey;
  final String? nfseNumber;

  factory NfseTransmitResult.fromJson(Map<String, dynamic> json) =>
      NfseTransmitResult(
        invoiceId:  jsonInt(json['invoiceId']) ?? 0,
        attempt:    jsonInt(json['attempt']) ?? 0,
        accessKey:  json['accessKey']?.toString(),
        nfseNumber: json['nfseNumber']?.toString(),
      );

  @override
  List<Object?> get props => [invoiceId, attempt, accessKey, nfseNumber];
}

/// Resultado do Consultar (nfse-api — `POST …/refresh`).
class NfseRefreshResult extends Equatable {
  const NfseRefreshResult({
    this.changed = false,
    this.kind,
    this.accessKey,
  });

  /// true = a consulta trouxe voz nova.
  final bool changed;

  /// Kind da voz nova — só para escolher a mensagem.
  final String? kind;
  final String? accessKey;

  factory NfseRefreshResult.fromJson(Map<String, dynamic> json) =>
      NfseRefreshResult(
        changed:   json['changed'] == true,
        kind:      json['kind'] as String?,
        accessKey: json['accessKey']?.toString(),
      );

  @override
  List<Object?> get props => [changed, kind, accessKey];
}

/// Resultado do cancelamento NO FISCO (nfse-api — `POST …/cancel`; NFE.E1.P2).
/// O efeito na nota é o PRÓXIMO passo (`POST /api/billing/cancel` no ERP —
/// D-F28).
class NfseCancelResult extends Equatable {
  const NfseCancelResult({
    required this.invoiceId,
    this.atAuthority = true,
    this.warnings = const [],
  });

  final int invoiceId;

  /// false = a voz C já existia (idempotente).
  final bool atAuthority;
  final List<String> warnings;

  factory NfseCancelResult.fromJson(Map<String, dynamic> json) =>
      NfseCancelResult(
        invoiceId:   jsonInt(json['invoiceId']) ?? 0,
        atAuthority: json['atAuthority'] != false,
        warnings: (json['warnings'] as List<dynamic>? ?? [])
            .map((w) => w.toString())
            .where((w) => w.isNotEmpty)
            .toList(),
      );

  @override
  List<Object?> get props => [invoiceId, atAuthority, warnings];
}
