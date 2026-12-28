import 'package:core/core.dart';
import 'package:flutter_modular/flutter_modular.dart';

import '../../shared/search/search_criteria_datasource.dart';
import '../../shared/users/datasource/user_datasource.dart';
import '../../shared/users/user_admission.dart';
import 'data/repository/user_repository_impl.dart';
import 'domain/repository/user_repository.dart';
import 'domain/usecase/user_get.dart';
import 'domain/usecase/user_getlist.dart';
import 'domain/usecase/user_post.dart';
import 'domain/usecase/user_probe.dart';
import 'domain/usecase/user_put.dart';
import 'presentation/bloc/user_bloc.dart';
import 'presentation/page/user_page.dart';

/// Módulo da interface 'users' (1 interface = 1 módulo —
/// ARQUITETURA_MODULOS.md). Cadastro de Usuário: cadeia do login
/// (tb_entity + tb_user + tb_mailing grupo 2) + vínculos com institutions.
class UsersModule extends Module {
  @override
  List<Bind> get binds => [
        // UserDatasource e UserAdmission são binds GLOBAIS do AppModule
        // (shared/users — também usados pela aba Usuários do Estabelecimento).
        Bind.lazySingleton<UserRepository>(
            (i) => UserRepositoryImpl(
                datasource: i.get<UserDatasource>(),
                admission: i.get<UserAdmission>())),
        Bind.factory<UserGetlist>(
            (i) => UserGetlist(repository: i.get<UserRepository>())),
        Bind.factory<UserGet>(
            (i) => UserGet(repository: i.get<UserRepository>())),
        Bind.factory<UserPost>(
            (i) => UserPost(repository: i.get<UserRepository>())),
        Bind.factory<UserPut>(
            (i) => UserPut(repository: i.get<UserRepository>())),
        Bind.factory<UserProbe>(
            (i) => UserProbe(repository: i.get<UserRepository>())),
        Bind.singleton<UserBloc>((i) => UserBloc(
              getlist: i.get<UserGetlist>(),
              get:     i.get<UserGet>(),
              post:    i.get<UserPost>(),
              put:     i.get<UserPut>(),
              probe:   i.get<UserProbe>(),
            )),
        // Pesquisa avançada (D-BA2) — a lista é da auth-api (AUTH.E3.P1)
        Bind.lazySingleton<SearchCriteriaDatasource>((i) =>
            AuthSearchCriteriaDatasourceImpl(
                client: i.get<AuthApiClient>(), basePath: '/v1/users')),
      ];

  @override
  List<ModularRoute> get routes => [
        ChildRoute('/', child: (_, args) => UserPage(
              title: args.data as String? ??
                  trCatalog('users', 'Users', prefix: 'menu.interfaces'),
            )),
      ];
}
