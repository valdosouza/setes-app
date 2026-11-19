import 'package:core/core.dart';
import 'package:flutter_modular/flutter_modular.dart';

import 'linked_route.dart';

/// Navegador da peça — no app é o `Modular.to.navigate`; o teste injeta um
/// falso.
typedef LinkedNavigate = void Function(String url, Object? title);

void _modularNavigate(String url, Object? title) =>
    Modular.to.navigate(url, arguments: title);

/// Abre a tela vinculada tipo C (D-PR25, §10.5 item 2): navega pela ROTA da
/// interface de destino — nenhum import entre módulos — levando o critério
/// inicial no vocabulário da Pesquisa Avançada do destino e a rota de volta.
/// O título vai como `arguments`, como no `navigateToInterface` (o destino
/// monta o cabeçalho com `args.data`); o privilégio da tela se religa pelo
/// caminho (`CurrentInterface.bindRoute`, D-PV17).
///
/// Interface sem rota → não navega e devolve false.
bool openLinkedInterface(
  String i18nKey,
  Map<String, Object?> criteria,
  String? returnTo, {
  LinkedNavigate? navigate,
}) {
  final url =
      linkedInterfaceUrl(i18nKey, criteria: criteria, returnTo: returnTo);
  if (url == null) return false;
  final title = trCatalog(i18nKey, i18nKey, prefix: 'menu.interfaces');
  (navigate ?? _modularNavigate)(url, title);
  return true;
}
