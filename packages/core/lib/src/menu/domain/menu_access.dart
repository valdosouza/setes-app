import '../../access/domain/entity/session_access.dart';
import 'entity/menu_entity.dart';

/// O menu do usuário (AUTH.E3.P2; D-AU1/D-AU2 + D-AU3 (3)): o ARRANJO vem do setes-api (`GET /api/core/menus` — módulos, grupos,
/// posição) e o VEREDITO da auth-api (`GET /v1/access` — que telas e que verbos). Fica a tela que o veredito lista com `VISUALIZAR`
/// (a mesma regra do setes-api, `core.service.ts:166`), com os verbos do veredito no lugar dos do arranjo — eles viram os botões da
/// tela (D-PV17, `CurrentInterface.can`). Tela sem chave fica fora: o veredito não tem como liberá-la (falha fechada, como a auth-api).
/// Módulo que fica sem tela sai. A ordem e o agrupamento são os do arranjo, e a tela que está em mais de um módulo segue em cada um
/// (MENU.E3.P1): nada é deduplicado aqui.
List<MenuModule> applyAccess(List<MenuModule> arrangement, SessionAccess access) {
  final modules = <MenuModule>[];
  for (final module in arrangement) {
    final interfaces = <MenuInterface>[];
    for (final item in module.interfaces) {
      final key = item.i18nKey;
      if (key == null || key.isEmpty) continue;
      final privileges = access.privilegesOf(key);
      if (!privileges.contains('VISUALIZAR')) continue;
      interfaces.add(MenuInterface(
        id: item.id,
        description: item.description,
        i18nKey: key,
        buttonAction: item.buttonAction,
        imgIndex: item.imgIndex,
        privileges: privileges,
      ));
    }
    if (interfaces.isEmpty) continue;
    modules.add(MenuModule(id: module.id, description: module.description, icon: module.icon, interfaces: interfaces));
  }
  return modules;
}
