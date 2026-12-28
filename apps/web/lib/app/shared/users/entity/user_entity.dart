/// Entidades do cadastro de Usuário — COMPARTILHADAS (regra de promoção:
/// usadas pelo módulo users E pela aba Usuários do Estabelecimento,
/// workflow 2026-07-12). O cadastro grava a cadeia do LOGIN: tb_entity +
/// tb_user (senha MD5 no backend) + tb_mailing grupo 2 (email de login) +
/// vínculos tb_institution_has_user (sem vínculo ativo o login devolve 403).
library;

/// Linha da pesquisa (GET /api/users).
class UserListItem {
  const UserListItem({
    required this.id,
    this.name,
    this.email,
    this.active = true,
    this.kind,
    this.invite,
  });

  factory UserListItem.fromJson(Map<String, dynamic> json) => UserListItem(
        id:     (json['id'] as num).toInt(),
        name:   json['name'] as String?,
        email:  json['email'] as String?,
        active: json['active'] == 'S',
        kind:   json['kind'] as String?,
        invite: json['invite'] as String?,
      );

  final int id;
  final String? name;
  final String? email;
  final bool active;

  /// Perfil do vínculo com o institution do filtro (aba do Estabelecimento).
  final String? kind;

  /// setes-app:CONV.E1.P1 (D-UC14, D-UC15): o estado do convite do vínculo em foco — `pending`, `withdrawn`, `accepted` ou nulo
  /// (sem convite). A auth-api manda o nome nulo enquanto o convite nunca foi aceito (A-UC4).
  final String? invite;

  /// Convite ainda não aceito nem retirado: a lista mostra "aguardando aceite" (T3).
  bool get invitePending => invite == 'pending';
}

/// Usuário completo (GET /api/users/:id) + payload do POST/PUT.
/// [password] é SÓ de envio (a API nunca devolve a senha). D-PV48 (2026-10-27):
/// a senha se define UMA vez, na criação da credencial — no PUT só vai para
/// conta SEM credencial ([hasCredential] falso: usuário vindo do sincronizador —
/// A-PV23); depois, só o titular troca, pelo "Esqueci minha senha".
/// D-PV19/D-UC2 (2026-10-20): [active] é do VÍNCULO com o estabelecimento em
/// foco (admin = o do JWT; super = o institutionId passado ao GET/PUT); null =
/// sem foco (a tela global do Super) — não se mostra nem se envia. O e-mail de
/// login é IMUTÁVEL (a API recusa a troca — 409 LOGIN_EMAIL_IMMUTABLE) e a
/// exclusão de usuário não existe (D-UC1: inativa-se o vínculo).
class UserEntity {
  const UserEntity({
    this.id,
    required this.nameCompany,
    required this.nickTrade,
    required this.email,
    this.password,
    this.active,
    this.hasCredential = false,
    this.invite,
  });

  factory UserEntity.fromJson(Map<String, dynamic> json) => UserEntity(
        id:          (json['id'] as num).toInt(),
        nameCompany: json['nameCompany'] as String? ?? '',
        nickTrade:   json['nickTrade'] as String? ?? '',
        email:       json['email'] as String? ?? '',
        active:      json['active'] == null ? null : json['active'] == 'S',
        hasCredential: json['hasCredential'] == true,
        invite: json['invite'] as String?,
      );

  final int? id;
  final String nameCompany;
  final String nickTrade;
  final String email;
  final String? password;
  final bool? active;

  /// A credencial já existe (há senha)? Só leitura — a API nunca devolve o hash.
  final bool hasCredential;

  /// setes-app:CONV.E1.P1: o estado do convite do vínculo em foco (como em [UserListItem.invite]). Só leitura.
  final String? invite;

  /// Convite ainda não aceito nem retirado: o formulário abre no ramo convidado (T2).
  bool get invitePending => invite == 'pending';

  Map<String, dynamic> toJson() => {
        'nameCompany': nameCompany,
        'nickTrade':   nickTrade,
        'email':       email,
        if (password != null && password!.isNotEmpty) 'password': password,
        if (active != null) 'active': active! ? 'S' : 'N',
      };
}

/// Um privilégio do catálogo da interface + concessão ao usuário
/// (ACL — workflow 2026-07-12).
class UserPrivilegeGrant {
  const UserPrivilegeGrant({
    required this.privilegeId,
    this.description,
    this.granted = false,
  });

  factory UserPrivilegeGrant.fromJson(Map<String, dynamic> json) =>
      UserPrivilegeGrant(
        privilegeId: (json['privilegeId'] as num).toInt(),
        description: json['description'] as String?,
        granted:     json['granted'] == 'S',
      );

  final int privilegeId;
  final String? description;
  final bool granted;

  UserPrivilegeGrant copyWith({bool? granted}) => UserPrivilegeGrant(
        privilegeId: privilegeId,
        description: description,
        granted: granted ?? this.granted,
      );
}

/// Interface CONTRATADA pelo institution alvo + privilégios do catálogo
/// com a concessão ao usuário (tela de Privilégios de Acesso).
class UserInterfacePrivileges {
  const UserInterfacePrivileges({
    required this.interfaceId,
    this.description,
    this.i18nKey,
    this.groupDefault,
    this.moduleNames,
    this.privileges = const [],
  });

  factory UserInterfacePrivileges.fromJson(Map<String, dynamic> json) =>
      UserInterfacePrivileges(
        interfaceId:  (json['interfaceId'] as num).toInt(),
        description:  json['description'] as String?,
        i18nKey:      json['i18nKey'] as String?,
        groupDefault: json['groupDefault'] as String?,
        moduleNames:  json['moduleNames'] as String?,
        privileges: (json['privileges'] as List<dynamic>? ?? [])
            .map((e) => UserPrivilegeGrant.fromJson(e as Map<String, dynamic>))
            .toList(),
      );

  final int interfaceId;
  final String? description;
  final String? i18nKey;
  final String? groupDefault;

  /// Módulos do cliente que contêm a interface — filtro da tela.
  final String? moduleNames;
  final List<UserPrivilegeGrant> privileges;

  UserInterfacePrivileges copyWith({List<UserPrivilegeGrant>? privileges}) =>
      UserInterfacePrivileges(
        interfaceId: interfaceId,
        description: description,
        i18nKey: i18nKey,
        groupDefault: groupDefault,
        moduleNames: moduleNames,
        privileges: privileges ?? this.privileges,
      );
}

/// Linha da seção Estabelecimentos: catálogo + situação do vínculo
/// (kind = perfil na institution, vira o role do JWT).
class UserInstitutionGrant {
  const UserInstitutionGrant({
    required this.institutionId,
    this.name,
    this.schemaName = '',
    this.kind,
    this.granted = false,
  });

  factory UserInstitutionGrant.fromJson(Map<String, dynamic> json) =>
      UserInstitutionGrant(
        institutionId: (json['institutionId'] as num).toInt(),
        name:          json['name'] as String?,
        schemaName:    json['schemaName'] as String? ?? '',
        kind:          json['kind'] as String?,
        granted:       json['granted'] == 'S',
      );

  final int institutionId;
  final String? name;
  final String schemaName;
  final String? kind;
  final bool granted;

  UserInstitutionGrant copyWith({String? kind, bool? granted}) =>
      UserInstitutionGrant(
        institutionId: institutionId,
        name: name,
        schemaName: schemaName,
        kind: kind ?? this.kind,
        granted: granted ?? this.granted,
      );
}
