import 'package:core/core.dart';

import '../../search/search_criterion.dart';
import '../entity/user_entity.dart';

/// O que o `admitUser` da auth-api respondeu: [invited] = o e-mail já era login e virou convite (nada a criar no setes-api);
/// senão, o ator foi admitido (credencial e vínculo gravados). [userId] = o dono do login, ou o ator admitido.
typedef UserAdmissionOutcome = ({bool invited, int userId});

/// Datasource remoto de Usuário: `/v1/users` na auth-api (AUTH.E3.P1, D-AU1:
/// o vínculo, a credencial e a concessão são dela) — COMPARTILHADO (regra de
/// promoção: módulo users + aba Usuários do Estabelecimento). Bind GLOBAL no
/// AppModule. Guard da API: adminGuard — super opera qualquer institution;
/// admin do cliente é FORÇADO à do JWT. Criar e editar a pessoa ficam no
/// setes-api, pelo [UserPersonDatasource] (D-F4; as duas APIs nessas telas são
/// do AUTH.E3.P3).
abstract class UserDatasource {
  /// [institutionId] restringe aos vinculados (aba do Estabelecimento);
  /// para o admin do cliente a API força a institution do JWT.
  /// Página da lista (paginação D3): [pageSize] null deixa a API resolver a
  /// config page_size do usuário (D4).
  /// [criteria] = pesquisa avançada (D-BA1) — soma em E com [filter].
  Future<PagedResult<UserListItem>> getList(String filter,
      {int? institutionId,
      int page = 1,
      int? pageSize,
      SearchCriteriaValues criteria = SearchCriteriaValues.empty});
  /// [institutionId] = o vínculo em foco para o "ativo" (D-UC2; só o super escolhe — o admin tem o alvo forçado ao JWT).
  Future<UserEntity> get(int id, {int? institutionId});

  /// Privilégios de acesso do usuário no institution alvo (ACL —
  /// workflow 2026-07-12). [institutionId] obrigatório para o super;
  /// admin do cliente é forçado ao JWT (pode omitir).
  Future<List<UserInterfacePrivileges>> getPrivileges(int userId,
      {int? institutionId});

  /// Sincroniza os privilégios de UMA interface (concede a lista, revoga o
  /// resto; VISUALIZAR decide o menu do usuário regular).
  Future<void> setPrivileges(int userId, int interfaceId,
      List<int> privilegeIds, {int? institutionId});

  /// Vínculos multi-institution (EXCLUSIVO do super — 403 para admin).
  Future<List<UserInstitutionGrant>> getInstitutions(int userId);

  /// Sincroniza: concede a lista (com kind), revoga (soft) as demais.
  Future<void> setInstitutions(
      int userId, List<({int institutionId, String kind})> links);

  /// AUTH.E3.P3, a 1ª chamada do `admitUser` (D-AU25): o e-mail que já é login vira convite; o e-mail novo responde 409
  /// `ACTOR_REQUIRED` (a [Failure] sobe) e nada é gravado. [onboarding] = o 1º admin do estabelecimento novo (só o Super, D-UC22).
  /// Sem [institutionId]/[kind], a auth-api usa o estabelecimento do token (admin) e o perfil `user`.
  Future<UserAdmissionOutcome> admitByEmail({required String email, int? institutionId, String? kind, bool onboarding = false});

  /// AUTH.E3.P3, a 2ª chamada: o ator que o setes-api acabou de criar + a senha inicial. Só ator virgem (D-AU33); o Super sempre
  /// informa o [institutionId] (D-AU34). Nunca leva `onboarding` (o corpo é estrito).
  Future<UserAdmissionOutcome> admitActor(
      {required int userId, required String email, required String password, int? institutionId, String? kind});

  /// AUTH.E3.P3: `PUT /v1/users/:id` — o "ativo" do vínculo ([institutionId] = o alvo, só o super informa; D-UC2) e a 1ª senha do
  /// ator sem credencial (A-PV23, D-PV48), com o e-mail de login do cadastro.
  Future<void> update(int id, {bool? active, int? institutionId, String? password, String? email});
}

class UserDatasourceImpl implements UserDatasource {
  const UserDatasourceImpl({required this.client});

  final AuthApiClient client;

  @override
  Future<PagedResult<UserListItem>> getList(String filter,
      {int? institutionId,
      int page = 1,
      int? pageSize,
      SearchCriteriaValues criteria = SearchCriteriaValues.empty}) async {
    final params = [
      if (filter.isNotEmpty) 'filter=${Uri.encodeComponent(filter)}',
      if (institutionId != null) 'institutionId=$institutionId',
      'page=$page',
      if (pageSize != null) 'pageSize=$pageSize',
      if (!criteria.isEmpty) criteria.toQueryParam(),
    ];
    final json = await client.get('/v1/users?${params.join('&')}');
    return PagedResult.fromJson(json, UserListItem.fromJson);
  }

  @override
  Future<UserEntity> get(int id, {int? institutionId}) async {
    final query = institutionId != null ? '?institutionId=$institutionId' : '';
    final json = await client.get('/v1/users/$id$query');
    return UserEntity.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<List<UserInterfacePrivileges>> getPrivileges(int userId,
      {int? institutionId}) async {
    final query = institutionId != null ? '?institutionId=$institutionId' : '';
    final json = await client.get('/v1/users/$userId/privileges$query');
    final data = json['data'] as List<dynamic>? ?? [];
    return data
        .map((e) => UserInterfacePrivileges.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<void> setPrivileges(int userId, int interfaceId,
      List<int> privilegeIds, {int? institutionId}) async {
    await client.put('/v1/users/$userId/privileges/$interfaceId', {
      if (institutionId != null) 'institutionId': institutionId,
      'privilegeIds': privilegeIds,
    });
  }

  @override
  Future<List<UserInstitutionGrant>> getInstitutions(int userId) async {
    final json = await client.get('/v1/users/$userId/institutions');
    final data = json['data'] as List<dynamic>? ?? [];
    return data
        .map((e) => UserInstitutionGrant.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<void> setInstitutions(
      int userId, List<({int institutionId, String kind})> links) async {
    await client.put('/v1/users/$userId/institutions', {
      'links': [
        for (final link in links)
          {'institutionId': link.institutionId, 'kind': link.kind},
      ],
    });
  }

  @override
  Future<UserAdmissionOutcome> admitByEmail(
      {required String email, int? institutionId, String? kind, bool onboarding = false}) async {
    final json = await client.post('/v1/users', {
      'email': email,
      if (institutionId != null) 'institutionId': institutionId,
      if (kind != null) 'kind': kind,
      if (onboarding) 'onboarding': true,
    });
    return _outcome(json);
  }

  @override
  Future<UserAdmissionOutcome> admitActor(
      {required int userId, required String email, required String password, int? institutionId, String? kind}) async {
    final json = await client.post('/v1/users', {
      'userId': userId,
      'email': email,
      'password': password,
      if (institutionId != null) 'institutionId': institutionId,
      if (kind != null) 'kind': kind,
    });
    return _outcome(json);
  }

  @override
  Future<void> update(int id, {bool? active, int? institutionId, String? password, String? email}) async {
    await client.put('/v1/users/$id', {
      if (active != null) 'active': active ? 'S' : 'N',
      if (institutionId != null) 'institutionId': institutionId,
      if (password != null) 'password': password,
      if (email != null) 'email': email,
    });
  }

  static UserAdmissionOutcome _outcome(Map<String, dynamic> json) {
    final data = json['data'] as Map<String, dynamic>;
    return (invited: data['outcome'] == 'invited', userId: (data['userId'] as num).toInt());
  }
}
