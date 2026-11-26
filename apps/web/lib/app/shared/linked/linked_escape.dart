import 'package:flutter_modular/flutter_modular.dart';

import '../routing/route_fallback.dart';

/// Rota de escape de um módulo de interface COM SUB-ROTAS (telas vinculadas
/// tipo B, `ChildRoute('/:id/<x>')` — D-PR25 §10.5 item 1): vai por ÚLTIMO
/// nas rotas do módulo e leva o endereço desconhecido dentro dele
/// (`/home/<m>/nada/x/`) à própria LISTA ([listRoute], ex. `/home/merchandise/`).
///
/// O escape da casa continua NOS FILHOS do `HomeModule` (conhecimento
/// negativo do laço, `ARQUITETURA_MODULOS.md` "Rota de escape");
/// `test/route_fallback_linked_test.dart` mede que a casa nasce 1 vez.
ModularRoute linkedModuleEscape(String listRoute) =>
    WildcardRoute(child: (_, __) => RouteFallback(to: listRoute));
