import 'package:equatable/equatable.dart';

import '../../../../shared/entity/domain/object_entity.dart';
import '../../../../shared/entity/domain/object_entity_fiscal.dart';

/// Linha da PESQUISA de Estabelecimentos (GET /api/institutions).
class InstitutionListItem extends Equatable {
  const InstitutionListItem({
    required this.id,
    this.nickTrade,
    this.nameCompany,
    required this.schemaName,
    this.active = false,
  });

  final int     id;
  final String? nickTrade;
  final String? nameCompany;
  final String  schemaName;
  final bool    active;

  factory InstitutionListItem.fromJson(Map<String, dynamic> json) =>
      InstitutionListItem(
        id:          (json['id'] as num).toInt(),
        nickTrade:   json['nickTrade'] as String?,
        nameCompany: json['nameCompany'] as String?,
        schemaName:  json['schemaName'] as String? ?? '',
        active:      (json['active'] as String?) == 'S',
      );

  @override
  List<Object?> get props => [id, nickTrade, nameCompany, schemaName, active];
}

/// Primeiro administrador do cliente, informado na INCLUSÃO do
/// estabelecimento (A2, 2026-08-15 — o cliente nunca nasce sem dono). Desde
/// o AUTH.E3.P3 o app o cria DEPOIS do POST, nas duas APIs (UserAdmission,
/// D-AU25); não viaja no corpo do estabelecimento. Não existe na edição: a
/// manutenção dos usuários é da aba Usuários / do cadastro de Usuários.
class InstitutionAdmin extends Equatable {
  const InstitutionAdmin({
    this.nameCompany = '',
    this.nickTrade   = '',
    this.email       = '',
    this.password    = '',
  });

  final String nameCompany;
  final String nickTrade;
  final String email;
  final String password;

  InstitutionAdmin copyWith({
    String? nameCompany,
    String? nickTrade,
    String? email,
    String? password,
  }) =>
      InstitutionAdmin(
        nameCompany: nameCompany ?? this.nameCompany,
        nickTrade:   nickTrade   ?? this.nickTrade,
        email:       email       ?? this.email,
        password:    password    ?? this.password,
      );

  Map<String, dynamic> toJson() => {
        'nameCompany': nameCompany.trim(),
        'nickTrade':   nickTrade.trim(),
        'email':       email.trim(),
        'password':    password,
      };

  @override
  List<Object?> get props => [nameCompany, nickTrade, email, password];
}

/// Concreta da cadeia de entidade fiscal (skill cadastro-entidade-fiscal.md):
/// ObjectEntity → ObjectEntityFiscal → ObjectInstitution (tb_institution).
///
/// schema_name: padrão `setes_<nome>`, informado na inclusão e IMUTÁVEL na
/// edição. [active]: na inclusão o estabelecimento nasce inativo e o app o
/// ativa no fim do onboarding (D-AU25, AUTH.E3.P3).
class ObjectInstitution extends ObjectEntityFiscal {
  const ObjectInstitution({
    this.id,
    this.schemaName = '',
    this.active = false,
    this.recordedActive = false,
    this.admin = const InstitutionAdmin(),
    this.sourceKind,
    this.recordedSourceKind,
    this.transitionEndedAt,
    this.transitionEndedByName,
    super.nameCompany,
    super.nickTrade,
    super.aniversary,
    super.addresses,
    super.phones,
    super.socialMedia,
    super.personType,
    super.person,
    super.company,
    super.noDoc,
  });

  /// null = inclusão (id nasce MAX+1 de tb_entity no backend; com CPF/CNPJ
  /// já conhecido a API REAPROVEITA a entity — Fase 3, decisão 9).
  final int?   id;
  final String schemaName;
  final bool   active;

  /// O "ativo" GRAVADO na API — só o [fromJson] preenche e nunca viaja (como o
  /// [recordedSourceKind]). Gravado inativo e ativo no rascunho = a ativação
  /// pela edição, que concede antes as interfaces estruturais (AUTH.E3.P3).
  final bool   recordedActive;

  /// Só do rascunho da INCLUSÃO: o app o admite nas duas APIs depois do POST
  /// (AUTH.E3.P3) — nunca viaja no corpo do estabelecimento; o GET nunca
  /// devolve credencial.
  final InstitutionAdmin admin;

  /// Letras da ORIGEM DOS CADASTROS (D-OI10) — o único lugar do app que as
  /// conhece: W = a web é dona do catálogo · D = o ERP Desktop é dono.
  static const sourceKindWeb = 'W';
  static const sourceKindDesktop = 'D';

  /// Origem dos cadastros ESCOLHIDA no rascunho (D-PR66). Obrigatória na
  /// inclusão; na edição só troca de D para W, pelo salvar (D-PR73/D-PR76).
  final String? sourceKind;

  /// Origem GRAVADA na API — só o [fromJson] preenche e nunca viaja. É ela
  /// (não a do rascunho) que diz o que a tela deixa trocar.
  final String? recordedSourceKind;

  /// Troca D → W já feita: quando (ISO, como a API manda) e por quem
  /// (D-PR75 — sem motivo). Só leitura.
  final String? transitionEndedAt;
  final String? transitionEndedByName;

  /// Gravado como ERP Desktop: o único caso em que a origem ainda troca.
  bool get canSwitchToWeb => recordedSourceKind == sourceKindDesktop;

  factory ObjectInstitution.fromJson(Map<String, dynamic> json) {
    final entity = json['entity'] as Map<String, dynamic>? ?? const {};
    return ObjectInstitution(
      id:          (json['id'] as num?)?.toInt(),
      schemaName:  json['schemaName'] as String? ?? '',
      active:      (json['active'] as String?) == 'S',
      recordedActive: (json['active'] as String?) == 'S',
      sourceKind:            json['sourceKind'] as String?,
      recordedSourceKind:    json['sourceKind'] as String?,
      transitionEndedAt:     json['transitionEndedAt'] as String?,
      transitionEndedByName: json['transitionEndedByName'] as String?,
      nameCompany: entity['nameCompany'] as String? ?? '',
      nickTrade:   entity['nickTrade'] as String? ?? '',
      aniversary:  entity['aniversary'] as String?,
      personType:  json['personType'] as String? ?? 'J',
      person: json['person'] != null
          ? PersonData.fromJson(json['person'] as Map<String, dynamic>)
          : null,
      company: json['company'] != null
          ? CompanyData.fromJson(json['company'] as Map<String, dynamic>)
          : null,
      noDoc: json['noDoc'] != null
          ? NoDocData.fromJson(json['noDoc'] as Map<String, dynamic>)
          : null,
      addresses: ObjectEntity.listFromJson(
          json['addresses'], EntityAddress.fromJson),
      phones: ObjectEntity.listFromJson(json['phones'], EntityPhone.fromJson),
      socialMedia: ObjectEntity.listFromJson(
          json['socialMedia'], EntitySocialMedia.fromJson),
    );
  }

  /// Body do POST/PUT (institutions.dto.ts). schemaName só vai na INCLUSÃO
  /// (imutável na edição); active só vai na EDIÇÃO (na inclusão a ativação é
  /// o último passo do onboarding, por PUT — D-AU25).
  Map<String, dynamic> toJson({required bool creating}) => {
        'entity': entityToJson(),
        ...fiscalToJson(),
        'addresses':   addresses.map((a) => a.toJson()).toList(),
        'phones':      phones.map((p) => p.toJson()).toList(),
        'socialMedia': socialMedia.map((s) => s.toJson()).toList(),
        if (creating) 'schemaName': schemaName.trim(),
        // O admin inicial NÃO viaja: desde o setes-api:AUTH.E7.P2 o POST não o
        // tem (o DTO o descartaria) — o app o cria depois, nas duas APIs
        // (UserAdmission, D-AU25, AUTH.E3.P3).
        if (!creating) 'active': active ? 'S' : 'N',
        // Origem dos cadastros: obrigatória no POST; no PUT, igual ao gravado
        // passa e D → W é a troca (D-PR76). Nula não viaja (o DTO recusa null).
        if (sourceKind != null) 'sourceKind': sourceKind,
      };

  @override
  ObjectInstitution copyWith({
    String? nameCompany,
    String? nickTrade,
    String? Function()? aniversary,
    List<EntityAddress>? addresses,
    List<EntityPhone>? phones,
    List<EntitySocialMedia>? socialMedia,
    String? personType,
    PersonData? person,
    CompanyData? company,
    NoDocData? noDoc,
    String? schemaName,
    bool? active,
    InstitutionAdmin? admin,
    String? sourceKind,
  }) =>
      ObjectInstitution(
        id:          id,
        schemaName:  schemaName ?? this.schemaName,
        active:      active ?? this.active,
        recordedActive: recordedActive,
        admin:       admin ?? this.admin,
        sourceKind:            sourceKind ?? this.sourceKind,
        recordedSourceKind:    recordedSourceKind,
        transitionEndedAt:     transitionEndedAt,
        transitionEndedByName: transitionEndedByName,
        nameCompany: nameCompany ?? this.nameCompany,
        nickTrade:   nickTrade ?? this.nickTrade,
        aniversary:  aniversary != null ? aniversary() : this.aniversary,
        addresses:   addresses ?? this.addresses,
        phones:      phones ?? this.phones,
        socialMedia: socialMedia ?? this.socialMedia,
        personType:  personType ?? this.personType,
        person:      person ?? this.person,
        company:     company ?? this.company,
        noDoc:       noDoc ?? this.noDoc,
      );

  /// Merge da fatia editada pela EntityMainTab (aba compartilhada devolve
  /// ObjectEntityFiscal — os campos do concreto são preservados).
  ObjectInstitution mergeFiscal(ObjectEntityFiscal fiscal) =>
      ObjectInstitution(
        id:          id,
        schemaName:  schemaName,
        active:      active,
        recordedActive: recordedActive,
        admin:       admin,
        sourceKind:            sourceKind,
        recordedSourceKind:    recordedSourceKind,
        transitionEndedAt:     transitionEndedAt,
        transitionEndedByName: transitionEndedByName,
        nameCompany: fiscal.nameCompany,
        nickTrade:   fiscal.nickTrade,
        aniversary:  fiscal.aniversary,
        addresses:   fiscal.addresses,
        phones:      fiscal.phones,
        socialMedia: fiscal.socialMedia,
        personType:  fiscal.personType,
        person:      fiscal.person,
        company:     fiscal.company,
        noDoc:       fiscal.noDoc,
      );

  @override
  List<Object?> get props => [
        ...super.props,
        id,
        schemaName,
        active,
        recordedActive,
        admin,
        sourceKind,
        recordedSourceKind,
        transitionEndedAt,
        transitionEndedByName,
      ];
}
