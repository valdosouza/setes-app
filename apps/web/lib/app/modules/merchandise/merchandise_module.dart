import 'package:core/core.dart';
import 'package:flutter_modular/flutter_modular.dart';

import '../../shared/search/search_criteria_datasource.dart';
import 'data/datasource/merchandise_datasource.dart';
import 'data/datasource/merchandise_lookup_datasource.dart';
import 'data/repository/merchandise_repository_impl.dart';
import 'domain/repository/merchandise_repository.dart';
import 'domain/usecase/merchandise_delete.dart';
import 'domain/usecase/merchandise_get.dart';
import 'domain/usecase/merchandise_getlist.dart';
import 'domain/usecase/merchandise_post.dart';
import 'domain/usecase/merchandise_price_lists_get.dart';
import 'domain/usecase/merchandise_put.dart';
import 'presentation/bloc/merchandise_bloc.dart';
import 'presentation/page/merchandise_page.dart';

/// Módulo da interface 'merchandise' — Cadastro de Produtos (mercadoria),
/// 1 interface = 1 módulo (ARQUITETURA_MODULOS.md). prompt_modulo_products.md
/// D-PR3 (nome da tabela; rótulo "Produtos"), §10.1 (ficha de 3 abas no
/// molde do services) e §16.4; PROD.E2.P2. Gêmeo do /api/merchandise da
/// setes-api. A sub-rota "Unidades e GTIN" (PROD.E2.P3) e o painel de
/// vínculos (PROD.E2.P4) entram nos passos seguintes.
class MerchandiseModule extends Module {
  @override
  List<Bind> get binds => [
        Bind.lazySingleton<MerchandiseDatasource>(
            (i) => MerchandiseDatasourceImpl(client: i.get<ApiClient>())),
        Bind.lazySingleton<MerchandiseLookupDatasource>((i) =>
            MerchandiseLookupDatasourceImpl(client: i.get<ApiClient>())),
        Bind.lazySingleton<MerchandiseRepository>((i) =>
            MerchandiseRepositoryImpl(
                datasource: i.get<MerchandiseDatasource>())),
        Bind.factory<MerchandiseGetlist>((i) =>
            MerchandiseGetlist(repository: i.get<MerchandiseRepository>())),
        Bind.factory<MerchandiseGet>(
            (i) => MerchandiseGet(repository: i.get<MerchandiseRepository>())),
        Bind.factory<MerchandisePriceListsGet>((i) =>
            MerchandisePriceListsGet(
                repository: i.get<MerchandiseRepository>())),
        Bind.factory<MerchandisePost>(
            (i) => MerchandisePost(repository: i.get<MerchandiseRepository>())),
        Bind.factory<MerchandisePut>(
            (i) => MerchandisePut(repository: i.get<MerchandiseRepository>())),
        Bind.factory<MerchandiseDelete>((i) =>
            MerchandiseDelete(repository: i.get<MerchandiseRepository>())),
        Bind.singleton<MerchandiseBloc>((i) => MerchandiseBloc(
              getlist:       i.get<MerchandiseGetlist>(),
              get:           i.get<MerchandiseGet>(),
              getPriceLists: i.get<MerchandisePriceListsGet>(),
              post:          i.get<MerchandisePost>(),
              put:           i.get<MerchandisePut>(),
              delete:        i.get<MerchandiseDelete>(),
            )),
        // Pesquisa avançada (D-BA2) — amarrada ao /api do PRÓPRIO módulo
        Bind.lazySingleton<SearchCriteriaDatasource>((i) =>
            SearchCriteriaDatasourceImpl(
                client: i.get<ApiClient>(), basePath: '/api/merchandise')),
      ];

  @override
  List<ModularRoute> get routes => [
        ChildRoute('/', child: (_, args) => MerchandisePage(
              title: args.data as String? ??
                  trCatalog('merchandise', 'Products',
                      prefix: 'menu.interfaces'),
            )),
      ];
}
