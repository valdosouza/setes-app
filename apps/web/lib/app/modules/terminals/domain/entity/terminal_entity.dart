import 'package:equatable/equatable.dart';

/// Tipo do terminal (tb_terminal.kind — D-TM9): L = servidor local do
/// desktop · P = PDV. O W (web) NÃO é escolha: a web é o terminal 0,
/// constante sem linha (D-TM16, rótulo "Internet").
class TerminalKind {
  const TerminalKind._();

  static const localServer = 'L';
  static const pdv = 'P';
  static const values = [localServer, pdv];

  /// Chave i18n do rótulo (forms.terminal.kindLocalServer / kindPdv).
  static String labelKey(String kind) => kind == localServer
      ? 'forms.terminal.kindLocalServer'
      : 'forms.terminal.kindPdv';
}

/// Terminal do estabelecimento (schema do cliente, tb_terminal — frente
/// tb_terminal, onda 0; Infra-IA/prompts/prompt_frente_terminal.md §9).
/// Um terminal é o ESPAÇO DE NUMERAÇÃO do movimento: cada instalação que
/// sincroniza (servidor local, PDV) recebe aqui o seu número, cunhado pela
/// web (MAX+1 — código só leitura). O vínculo com a base ([paired] /
/// [pairedAt]) é escrito só pelo setes-sync no pareamento (D-TM11) — a
/// tela apenas mostra.
class TerminalEntity extends Equatable {
  const TerminalEntity({
    required this.id,
    required this.description,
    required this.kind,
    this.active = true,
    this.paired = false,
    this.pairedAt,
  });

  /// Número do terminal gerado pelo backend (0 = ainda não gerado, na
  /// inclusão; a web é o 0 e nunca aparece na lista).
  final int id;
  final String description;

  /// [TerminalKind.localServer] | [TerminalKind.pdv].
  final String kind;
  final bool active;

  /// true = uma base já detém este terminal (tipo travado, exclusão
  /// recusada — A-TM3/D-TM11).
  final bool paired;

  /// Instante do pareamento na hora do estabelecimento
  /// ('YYYY-MM-DD HH:MM:SS') ou null.
  final String? pairedAt;

  bool get isLocalServer => kind == TerminalKind.localServer;

  /// 'YYYY-MM-DD HH:MM:SS' → 'DD/MM/YYYY HH:MM' (só apresentação; null se
  /// a forma não for a do contrato).
  String? get pairedAtLabel {
    final v = pairedAt;
    if (v == null) return null;
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})[ T](\d{2}):(\d{2})').firstMatch(v);
    if (m == null) return v;
    return '${m[3]}/${m[2]}/${m[1]} ${m[4]}:${m[5]}';
  }

  factory TerminalEntity.fromJson(Map<String, dynamic> json) => TerminalEntity(
        id:          (json['id'] as num).toInt(),
        description: json['description'] as String? ?? '',
        kind:        json['kind'] as String? ?? TerminalKind.pdv,
        active:      (json['active'] as String? ?? 'S') == 'S',
        paired:      json['paired'] == true || json['paired'] == 1,
        pairedAt:    json['pairedAt'] as String?,
      );

  /// Body do POST/PUT — o id nunca vai (cunhado pelo backend / PK da rota).
  Map<String, dynamic> toBody() => {
        'description': description,
        'kind':        kind,
        'active':      active ? 'S' : 'N',
      };

  @override
  List<Object?> get props => [id, description, kind, active, paired, pairedAt];
}
