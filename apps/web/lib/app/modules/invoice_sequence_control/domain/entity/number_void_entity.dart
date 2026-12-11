import 'package:core/core.dart';
import 'package:equatable/equatable.dart';

/// A inutilização de uma faixa pela nfe-api (`POST /v1/nfe/voids`; D-E14:
/// ato do admin; vale no ambiente da habilitação do 55 — o corpo não leva
/// ambiente).
class NumberVoidRequest extends Equatable {
  const NumberVoidRequest({
    required this.serie,
    required this.from,
    required this.to,
    required this.reason,
    this.year,
  });

  /// O tamanho do motivo do DTO da nfe-api (`TJust`). O app não confere
  /// acento nem caractere (Q-NFE-P2-4): a nfe-api recusa e a tela mostra.
  static const reasonMin = 15;
  static const reasonMax = 255;

  final int serie;
  final int from;
  final int to;
  final String reason;

  /// Nulo no 1º envio: a nfe-api usa o ano corrente na zona do
  /// estabelecimento. O reenvio repete o ano lido do `voidId` da resposta.
  final int? year;

  NumberVoidRequest withYear(int? year) =>
      NumberVoidRequest(serie: serie, from: from, to: to, reason: reason, year: year);

  /// O corpo do DTO (`additionalProperties: false`): série em texto, sem
  /// `year` quando nulo.
  Map<String, dynamic> toJson() => {
        'serie': '$serie',
        if (year != null) 'year': year,
        'from': from,
        'to': to,
        'reason': reason,
      };

  @override
  List<Object?> get props => [serie, from, to, reason, year];
}

/// A faixa lida do Id do `infInut` (43 posições: `ID` + cUF(2) + AA(2) +
/// CNPJ(14) + mod(2) + série(3) + de(9) + até(9) — nfe-api
/// `src/nfe/number-void.ts`).
class VoidRange extends Equatable {
  const VoidRange({required this.year, required this.serie, required this.from, required this.to});

  final int year;
  final int serie;
  final int from;
  final int to;

  /// Nulo quando o texto não é um Id de 43.
  static VoidRange? parse(String? id) {
    if (id == null || id.length != 43 || !id.startsWith('ID')) return null;
    final yy = int.tryParse(id.substring(4, 6));
    final serie = int.tryParse(id.substring(22, 25));
    final from = int.tryParse(id.substring(25, 34));
    final to = int.tryParse(id.substring(34, 43));
    if (yy == null || serie == null || from == null || to == null) return null;
    return VoidRange(year: 2000 + yy, serie: serie, from: from, to: to);
  }

  bool sameRangeAs(NumberVoidRequest r) => serie == r.serie && from == r.from && to == r.to;

  @override
  List<Object?> get props => [year, serie, from, to];
}

/// O 201 da inutilização (`NumberVoid`): 102 homologada ou 563 (a mesma
/// faixa já inutilizada — D-NE40).
class NumberVoidResult extends Equatable {
  const NumberVoidResult({
    required this.serie,
    required this.from,
    required this.to,
    this.year,
    this.environment,
    this.voidId,
    this.state,
    this.authorityCode,
    this.protocol,
  });

  final int serie;
  final int from;
  final int to;
  final int? year;
  final String? environment;
  final String? voidId;
  final String? state;
  final String? authorityCode;
  final String? protocol;

  factory NumberVoidResult.fromJson(Map<String, dynamic> json) {
    final serie = jsonInt(json['serie']);
    final from = jsonInt(json['from']);
    final to = jsonInt(json['to']);
    if (serie == null || from == null || to == null) throw const FormatException('faixa ausente na inutilização');
    return NumberVoidResult(
      serie: serie,
      from: from,
      to: to,
      year: jsonInt(json['year']),
      environment: json['environment']?.toString(),
      voidId: json['voidId']?.toString(),
      state: json['state']?.toString(),
      authorityCode: json['authorityCode']?.toString(),
      protocol: json['protocol']?.toString(),
    );
  }

  @override
  List<Object?> get props => [serie, from, to, year, environment, voidId, state, authorityCode, protocol];
}

/// O que o `GET /v1/emitter` diz sobre inutilizar (Q-NFE-P3-1: o botão só no
/// ambiente da habilitação do 55).
enum NfeEmitterAccessKind {
  /// Ainda não lido.
  unknown,

  /// 403 `ADMIN_REQUIRED`: não é admin (o botão some, sem mensagem).
  notAdmin,

  /// 401, 503, rede ou resposta ilegível: não foi possível ler o emitente.
  unavailable,

  /// Admin, mas sem emissor do 55 habilitado.
  notEnabled,

  /// Admin com o 55 habilitado em [NfeEmitterAccess.environment].
  enabled,
}

class NfeEmitterAccess extends Equatable {
  const NfeEmitterAccess._(this.kind, [this.environment]);

  const NfeEmitterAccess.unknown() : this._(NfeEmitterAccessKind.unknown);
  const NfeEmitterAccess.notAdmin() : this._(NfeEmitterAccessKind.notAdmin);
  const NfeEmitterAccess.unavailable() : this._(NfeEmitterAccessKind.unavailable);
  const NfeEmitterAccess.notEnabled() : this._(NfeEmitterAccessKind.notEnabled);
  const NfeEmitterAccess.enabled(String environment) : this._(NfeEmitterAccessKind.enabled, environment);

  final NfeEmitterAccessKind kind;

  /// O ambiente da habilitação do 55 ('H' ou 'P'), só em [NfeEmitterAccessKind.enabled].
  final String? environment;

  /// Lê o `data` do `GET /v1/emitter`: o emissor do 55 com `enabled`.
  factory NfeEmitterAccess.fromJson(Map<String, dynamic> json) {
    final issuers = json['issuers'];
    if (issuers is! List) throw const FormatException('issuers ausente no emitente');
    for (final i in issuers.whereType<Map<String, dynamic>>()) {
      if (i['model']?.toString() != '55') continue;
      final env = i['environment']?.toString();
      if (i['enabled'] == true && (env == 'H' || env == 'P')) return NfeEmitterAccess.enabled(env!);
    }
    return const NfeEmitterAccess.notEnabled();
  }

  @override
  List<Object?> get props => [kind, environment];
}
