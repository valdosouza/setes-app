import 'package:flutter/foundation.dart';

/// SessionContext ÚNICO do app (decisão 17 do Framework de Configurações —
/// substituto das variáveis globais GB_* do Delphi).
///
/// - Preenchido a partir do bloco `context` da resposta do login e
///   RE-HIDRATADO via GET /api/core/me na entrada da Home (cobre refresh e
///   troca de institution) — ver HomePage.initState.
/// - Somente LEITURA para as telas (uso é UX apenas, ex.: travar o filtro
///   de vendedor na lista de Clientes); o enforcement é SEMPRE da API.
/// - Limpo no logout / sobrescrito a cada nova sessão.
/// - PROIBIDO variável global solta: valor novo de sessão = campo novo AQUI
///   + resolver em setes-api src/shared/session-context (caminho único).
class SessionContext extends ChangeNotifier {
  bool _isSalesman = false;

  /// O usuário logado é vendedor na institution corrente (tb_salesman —
  /// decisão 15; herança por PK tb_user.id = tb_entity.id = tb_salesman.id).
  bool get isSalesman => _isSalesman;

  String? _sourceKind;
  String? _catalogOwner;

  /// Origem dos cadastros do estabelecimento da sessão: 'W' (Web) ou 'D'
  /// (ERP Desktop) — D-OI10. null = a API não informou.
  String? get sourceKind => _sourceKind;

  /// Dono do catálogo de base, derivado da origem PELA API ('web' |
  /// 'desktop' — D-PR70). null = a API não informou.
  String? get catalogOwner => _catalogOwner;

  /// O catálogo de base é do ERP Desktop. Só ORIENTA a tela: nada trava por
  /// causa da origem (D-PR77 — a guarda saiu). Sai do dono, nunca da letra.
  bool get isCatalogDesktopOwned => _catalogOwner == 'desktop';

  /// Aplica o bloco `context` vindo da API (login ou /api/core/me).
  void applyJson(Map<String, dynamic>? json) {
    _isSalesman = json?['isSalesman'] == true;
    final sourceKind = json?['sourceKind'];
    final catalogOwner = json?['catalogOwner'];
    _sourceKind = sourceKind is String ? sourceKind : null;
    _catalogOwner = catalogOwner is String ? catalogOwner : null;
    notifyListeners();
  }

  void clear() {
    _isSalesman = false;
    _sourceKind = null;
    _catalogOwner = null;
    notifyListeners();
  }
}
