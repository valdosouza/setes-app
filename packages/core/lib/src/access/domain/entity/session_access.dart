import 'package:equatable/equatable.dart';

/// O veredito da sessão, de `GET /v1/access` da auth-api (AUTH.E3.P2; D-AU3 (3)): o perfil, o "sou admin ou super" e, por tela, os
/// verbos que o usuário exerce nela. É a fonte do menu, dos botões e do modo super no app (o arranjo do menu segue no setes-api —
/// D-AU1/D-AU2). Contrato: `contract/access-vector.json` da auth-api.
class SessionAccess extends Equatable {
  const SessionAccess({
    required this.profile,
    required this.vendor,
    required this.isSuper,
    required this.isAdmin,
    this.interfaces = const [],
  });

  /// `super`, `admin` ou `user` (os três do contrato).
  final String profile;

  /// Usuário da Setes (o estabelecimento do fornecedor). Não é o vendedor da sessão (`isSalesman`, que vem do `/api/core/me`).
  final bool vendor;

  /// Perfil super no estabelecimento da Setes (a regra é da auth-api: `src/http/guards.ts:22-24`).
  final bool isSuper;

  /// Super ou admin (`src/http/guards.ts:27-29`).
  final bool isAdmin;

  /// As telas que o usuário alcança, cada uma com os verbos dele (nome literal do catálogo).
  final List<AccessInterface> interfaces;

  /// Os verbos da tela [interfaceKey] (vazio = a tela não foi liberada).
  List<String> privilegesOf(String? interfaceKey) {
    if (interfaceKey == null) return const [];
    for (final item in interfaces) {
      if (item.interfaceKey == interfaceKey) return item.privileges;
    }
    return const [];
  }

  @override
  List<Object?> get props => [profile, vendor, isSuper, isAdmin, interfaces];
}

/// Uma tela do veredito: a chave (`i18n_key` da `tb_interface`, a mesma do `i18nKey` do menu) e os verbos permitidos.
class AccessInterface extends Equatable {
  const AccessInterface({
    required this.interfaceId,
    required this.interfaceKey,
    this.privileges = const [],
  });

  final int interfaceId;
  final String interfaceKey;
  final List<String> privileges;

  @override
  List<Object?> get props => [interfaceId, interfaceKey, privileges];
}
