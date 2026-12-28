import 'package:core/core.dart';
import 'package:easy_localization/easy_localization.dart';

import 'datasource/user_datasource.dart';
import 'datasource/user_person_datasource.dart';
import 'entity/user_entity.dart';

/// A admissão parou na 2ª chamada da auth-api: a pessoa e o ator JÁ estão no setes-api ([actorId]) e o acesso não foi gravado.
/// Salvar de novo com o [actorId] faz só a 2ª chamada (P-AUTH-11). Carrega a falha da auth-api como está (mensagem, status,
/// campos, código e rastro).
class AdmissionFailure extends Failure {
  AdmissionFailure({required this.actorId, required Failure cause})
      : super(
          message: cause.message,
          statusCode: cause.statusCode,
          fields: cause.fields,
          code: cause.code,
          supportRef: cause.supportRef,
        );

  final int actorId;

  @override
  List<Object?> get props => [...super.props, actorId];
}

/// O prefixo da mensagem quando a admissão parou depois de criada a pessoa (P-AUTH-11): traduzido, com o código do ator — vai no
/// `about` da ponte (`showFailureFeedback`), à frente da falha da auth-api. Nulo para outra falha. Quem mostra a falha testa isto
/// ANTES do ramo que ancora o `fields` no campo (esse caminho não leva prefixo, e o código se perderia).
String? admissionNotice(Failure failure) =>
    failure is AdmissionFailure ? 'forms.user.actorPending'.tr(args: ['${failure.actorId}']) : null;

/// setes-app:AUTH.E3.P3 — criar e editar usuário nas DUAS APIs, na ordem da D-AU25 (o app compõe; cada API grava na própria
/// transação, e todo estado intermediário é legítimo). A pessoa e o ator são do setes-api ([person]); a credencial, o vínculo e o
/// "ativo" são da auth-api ([access]) — D-AU1, D-F4. Compartilhado (tela de Usuários, aba Usuários do Estabelecimento e o
/// onboarding): bind global no AppModule. Lança [Failure], como os datasources.
class UserAdmission {
  const UserAdmission({required this.access, required this.person});

  final UserDatasource access;
  final UserPersonDatasource person;

  /// O `code` do 409 da 1ª chamada para o e-mail que ainda não é login: o setes-api cria o ator e vem a 2ª chamada.
  static const actorRequired = 'ACTOR_REQUIRED';

  /// Cria: a auth-api diz se o e-mail já é login (vira convite e acaba) → o setes-api cria a pessoa e o ator sem senha → a auth-api
  /// grava a credencial (com a senha de [user]) e o vínculo. Com [actorId] (a pessoa já criada numa tentativa anterior), só a 2ª
  /// chamada. Sem [institutionId]/[kind], a auth-api usa o estabelecimento do token e o perfil `user`; [onboarding] marca o 1º admin
  /// do estabelecimento novo (só na 1ª chamada — a 2ª o recusaria). A falha da 2ª sobe como [AdmissionFailure].
  Future<UserAdmissionOutcome> admit(UserEntity user,
      {int? institutionId, String? kind, bool onboarding = false, int? actorId}) async {
    var actor = actorId;
    if (actor == null) {
      try {
        return await access.admitByEmail(
            email: user.email, institutionId: institutionId, kind: kind, onboarding: onboarding);
      } on Failure catch (failure) {
        if (failure.code != actorRequired) rethrow;
      }
      actor = await person.create(user);
    }
    try {
      return await access.admitActor(
          userId: actor, email: user.email, password: user.password ?? '', institutionId: institutionId, kind: kind);
    } on Failure catch (failure) {
      throw AdmissionFailure(actorId: actor, cause: failure);
    }
  }

  /// setes-app:CONV.E1.P1 (D-UC24): o "Continuar" depois do e-mail — SÓ a 1ª chamada. E-mail que já é login → o convite nasce ali
  /// (a auth-api grava e avisa o dono) e volta o id do dono; e-mail novo (409 `ACTOR_REQUIRED`) → nulo, nada gravado, nada no
  /// setes-api. Outra falha sobe como está (o 409 genérico da conta de super, `USER_ALREADY_LINKED`...). Só o admin, na tela de
  /// Usuários: sem estabelecimento nem perfil, a auth-api usa o do token e o perfil `user` (A-UC3).
  Future<int?> probe(String email) async {
    try {
      final outcome = await access.admitByEmail(email: email);
      return outcome.invited ? outcome.userId : null;
    } on Failure catch (failure) {
      if (failure.code == actorRequired) return null;
      rethrow;
    }
  }

  /// Edita: a pessoa no setes-api (nome e apelido) → o "ativo" do vínculo e a 1ª senha na auth-api, só quando [user] os traz.
  /// [institutionId] = o vínculo alvo do "ativo" (o super informa; o admin vai ao do token). A 1ª senha vai com o e-mail de login.
  Future<void> edit(UserEntity user, {int? institutionId}) async {
    await person.update(user);
    final active = user.active;
    final password = user.password != null && user.password!.isNotEmpty ? user.password : null;
    if (active == null && password == null) return;
    await access.update(user.id!,
        active: active,
        institutionId: active == null ? null : institutionId,
        password: password,
        email: password == null ? null : user.email);
  }
}
