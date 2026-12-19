import 'package:core/core.dart';
import 'package:easy_localization/easy_localization.dart';

/// setes-app:AUTH.E3.P3 (D-AU25): o onboarding parou DEPOIS de criado o estabelecimento [institutionId] — ele existe, inativo, e
/// refazer o POST daria 409 de schema em uso; a tela abre a edição dele. [actorId]: a pessoa do administrador criada sem acesso (a
/// 2ª chamada da auth-api falhou) — o Super conclui à mão, na tela de Usuários (P-AUTH-14). Carrega a falha da etapa que parou,
/// como está (mensagem, status, campos, código e rastro).
class OnboardingFailure extends Failure {
  OnboardingFailure({required this.institutionId, this.actorId, required Failure cause})
      : super(
          message: cause.message,
          statusCode: cause.statusCode,
          fields: cause.fields,
          code: cause.code,
          supportRef: cause.supportRef,
        );

  final int institutionId;
  final int? actorId;

  @override
  List<Object?> get props => [...super.props, institutionId, actorId];
}

/// O prefixo da mensagem do onboarding interrompido: traduzido, com o código do estabelecimento e, se houver, o da pessoa do
/// administrador — vai no `about` da ponte (`showFailureFeedback`), à frente da falha da etapa. Nulo para outra falha. A página o
/// testa ANTES do ramo que ancora o `fields` no campo (esse caminho não leva prefixo, e os códigos se perderiam).
String? onboardingNotice(Failure failure) {
  if (failure is! OnboardingFailure) return null;
  final incomplete = 'forms.institution.onboardingIncomplete'.tr(args: ['${failure.institutionId}']);
  final actor = failure.actorId;
  return actor == null ? incomplete : '$incomplete${'forms.institution.onboardingActorPending'.tr(args: ['$actor'])}';
}
