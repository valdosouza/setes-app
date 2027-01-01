import 'package:core/core.dart';
import 'package:flutter_modular/flutter_modular.dart';

import '../../shared/linked/linked_escape.dart';
import '../../shared/linked/linked_route.dart';
import '../../shared/routing/route_fallback.dart';
import '../../shared/search/search_criteria_datasource.dart';
import 'data/datasource/merchandise_datasource.dart';
import 'data/datasource/merchandise_lookup_datasource.dart';
import 'data/repository/merchandise_repository_impl.dart';
import 'domain/repository/merchandise_repository.dart';
import 'domain/usecase/merchandise_delete.dart';
import 'domain/usecase/merchandise_get.dart';
import 'domain/usecase/merchandise_getlist.dart';
import 'domain/usecase/merchandise_links_get.dart';
import 'domain/usecase/merchandise_post.dart';
import 'domain/usecase/merchandise_price_lists_get.dart';
import 'domain/usecase/merchandise_put.dart';
import 'domain/usecase/merchandise_trade_units_get.dart';
import 'domain/usecase/merchandise_trade_units_put.dart';
import 'presentation/bloc/merchandise_bloc.dart';
import 'presentation/bloc/trade_units_bloc.dart';
import 'presentation/page/merchandise_page.dart';
import 'presentation/page/trade_units_page.dart';

/// Rota da lista do módulo — destino do escape e da volta da sub-rota.
const merchandiseListRoute = '/home/merchandise/';

/// Módulo da interface 'merchandise' — Cadastro de Produtos (mercadoria),
/// 1 interface = 1 módulo (ARQUITETURA_MODULOS.md). prompt_modulo_products.md
/// D-PR3 (nome da tabela; rótulo "Produtos"), §10.1 (ficha de 3 abas no
/// molde do services), §12.1 (sub-rota "Unidades e GTIN", vinculada B) e
/// §16.4; PROD.E2.P2 e PROD.E2.P3. Gêmeo do /api/merchandise da setes-api.
/// Módulo COM sub-rota: declara o próprio escape por último (telas
/// vinculadas — D-PR25 §10.5). O painel de vínculos é o PROD.E2.P4.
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
        Bind.factory<MerchandiseTradeUnitsGet>((i) =>
            MerchandiseTradeUnitsGet(
                repository: i.get<MerchandiseRepository>())),
        Bind.factory<MerchandiseTradeUnitsPut>((i) =>
            MerchandiseTradeUnitsPut(
                repository: i.get<MerchandiseRepository>())),
        Bind.factory<MerchandiseLinksGet>((i) =>
            MerchandiseLinksGet(repository: i.get<MerchandiseRepository>())),
        Bind.singleton<MerchandiseBloc>((i) => MerchandiseBloc(
              getlist:       i.get<MerchandiseGetlist>(),
              get:           i.get<MerchandiseGet>(),
              getLinks:      i.get<MerchandiseLinksGet>(),
              getPriceLists: i.get<MerchandisePriceListsGet>(),
              post:          i.get<MerchandisePost>(),
              put:           i.get<MerchandisePut>(),
              delete:        i.get<MerchandiseDelete>(),
              sortPreference: i.get<ListSortPreference>(),
            )),
        // Sub-rota: um bloc por abertura (a página o fecha ao sair)
        Bind.factory<TradeUnitsBloc>((i) => TradeUnitsBloc(
              getMerchandise: i.get<MerchandiseGet>(),
              getTradeUnits:  i.get<MerchandiseTradeUnitsGet>(),
              putTradeUnits:  i.get<MerchandiseTradeUnitsPut>(),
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
              // deep link `?id=N` (a volta da sub-rota e o F5 da ficha)
              initialId: deepLinkId(args.queryParams),
            )),
        ChildRoute('/:id/trade-units', child: (_, args) {
          final id = deepLinkId({'id': '${args.params['id']}'});
          return id == null
              ? const RouteFallback(to: merchandiseListRoute)
              : TradeUnitsPage(merchandiseId: id);
        }),
        linkedModuleEscape(merchandiseListRoute),
      ];
}
