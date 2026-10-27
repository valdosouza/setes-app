import 'package:core/core.dart';
import 'package:flutter_modular/flutter_modular.dart';

import '../../shared/search/search_criteria_datasource.dart';
import 'data/datasource/terminal_datasource.dart';
import 'data/repository/terminal_repository_impl.dart';
import 'domain/repository/terminal_repository.dart';
import 'domain/usecase/terminal_delete.dart';
import 'domain/usecase/terminal_getlist.dart';
import 'domain/usecase/terminal_post.dart';
import 'domain/usecase/terminal_put.dart';
import 'presentation/bloc/terminal_bloc.dart';
import 'presentation/page/terminal_page.dart';

/// Módulo da interface 'terminals' (1 interface = 1 módulo —
/// ARQUITETURA_MODULOS.md). Tela ESTRUTURAL do grupo Sistema (D-TM14):
/// o admin do estabelecimento registra o servidor local e os PDVs; a web é
/// sempre o terminal 0 ("Internet"), que não aparece aqui (D-TM16).
/// Montado como ModuleRoute filho do Home; o título chega via arguments.
class TerminalsModule extends Module {
  @override
  List<Bind> get binds => [
        Bind.lazySingleton<TerminalDatasource>(
            (i) => TerminalDatasourceImpl(client: i.get<ApiClient>())),
        Bind.lazySingleton<TerminalRepository>(
            (i) => TerminalRepositoryImpl(datasource: i.get<TerminalDatasource>())),
        Bind.factory<TerminalGetlist>(
            (i) => TerminalGetlist(repository: i.get<TerminalRepository>())),
        Bind.factory<TerminalPost>(
            (i) => TerminalPost(repository: i.get<TerminalRepository>())),
        Bind.factory<TerminalPut>(
            (i) => TerminalPut(repository: i.get<TerminalRepository>())),
        Bind.factory<TerminalDelete>(
            (i) => TerminalDelete(repository: i.get<TerminalRepository>())),
        Bind.singleton<TerminalBloc>((i) => TerminalBloc(
              getlist: i.get<TerminalGetlist>(),
              post:    i.get<TerminalPost>(),
              put:     i.get<TerminalPut>(),
              delete:  i.get<TerminalDelete>(),
            )),
        // Pesquisa avançada (D-BA2) — amarrada ao /api do PRÓPRIO módulo
        Bind.lazySingleton<SearchCriteriaDatasource>((i) =>
            SearchCriteriaDatasourceImpl(
                client: i.get<ApiClient>(), basePath: '/api/terminals')),
      ];

  @override
  List<ModularRoute> get routes => [
        ChildRoute('/', child: (_, args) => TerminalPage(
              title: args.data as String? ??
                  trCatalog('terminals', 'Terminals', prefix: 'menu.interfaces'),
            )),
      ];
}
