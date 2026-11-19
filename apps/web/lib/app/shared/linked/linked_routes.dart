/// Registro i18nKey → rota do módulo que a peça de telas vinculadas usa
/// (D-PR25, `prompt_modulo_products.md` §10.5 item 6: "resolvendo a rota
/// pela `interface_routes.dart`").
///
/// O `HomeModule` o preenche com `interfaceRoutes` ao nascer — assim a peça
/// em `shared/` resolve a rota sem importar de `modules/` (contrato de
/// genericidade de `shared/`).
abstract final class LinkedRoutes {
  static Map<String, String> routes = const {};
}
