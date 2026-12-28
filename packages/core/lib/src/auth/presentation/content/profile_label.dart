import 'package:easy_localization/easy_localization.dart';

/// Perfil do vínculo traduzido para a tela (setes-app:CONV.E1.P3, Q-UC17;
/// W1 e W4 da frente do usuário convidado): a escolha do estabelecimento e a
/// linha "empresa · perfil" do menu do usuário mostravam `super`/`admin`/`user`
/// crus. Só os três perfis do contrato (`vw_user_link.profile`) têm texto;
/// qualquer outro valor, ou `null`, devolve vazio e a tela não mostra perfil.
/// As chaves vão escritas por inteiro: a cerca do catálogo só enxerga chave
/// literal (`apps/web/test/adversarial_lf_gate_test.dart`).
String profileLabel(String? profile) {
  switch (profile) {
    case 'super':
      return 'auth.profile.super'.tr();
    case 'admin':
      return 'auth.profile.admin'.tr();
    case 'user':
      return 'auth.profile.user'.tr();
    default:
      return '';
  }
}
