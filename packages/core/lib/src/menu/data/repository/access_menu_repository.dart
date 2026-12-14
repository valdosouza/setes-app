import 'package:dartz/dartz.dart';

import '../../../access/domain/entity/session_access.dart';
import '../../../access/domain/repository/access_repository.dart';
import '../../../error/failure.dart';
import '../../domain/entity/menu_entity.dart';
import '../../domain/menu_access.dart';
import '../../domain/repository/menu_repository.dart';

/// O menu de verdade do app (AUTH.E3.P2): o arranjo do setes-api ([arrangement], o `MenuRepositoryImpl` sobre o `/api/core/menus`)
/// filtrado e com os verbos do veredito da auth-api ([access], `GET /v1/access`) — [applyAccess]. Um repositório por API (D-F4); este
/// só compõe. Lê os dois ao mesmo tempo; se um falha, devolve a falha (o `MenuBloc` mostra o erro): nunca um menu vazio no lugar dela.
class AccessMenuRepository implements MenuRepository {
  const AccessMenuRepository({required this.arrangement, required this.access});

  final MenuRepository arrangement;
  final AccessRepository access;

  @override
  Future<Either<Failure, List<MenuModule>>> getMenus() async {
    final menusFuture = arrangement.getMenus();
    final accessFuture = access.getAccess();
    final menus = await menusFuture;
    final verdict = await accessFuture;
    return menus.fold(
      (failure) => Left<Failure, List<MenuModule>>(failure),
      (modules) => verdict.fold(
        (failure) => Left<Failure, List<MenuModule>>(failure),
        (SessionAccess a) => Right<Failure, List<MenuModule>>(applyAccess(modules, a)),
      ),
    );
  }
}
