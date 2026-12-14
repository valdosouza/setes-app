// AUTH.E3.P2 (D-AU3 (3), D-F4): os binds do veredito da sessão. O módulo raiz entrega o `GetAccessUsecase` sobre o datasource
// DEDICADO da auth-api (o `AuthApiClient`, nunca o do setes-api), e o mesmo `ProductToken` das outras APIs. O `MenuRepository` da
// casa é o `AccessMenuRepository`, montado sem pedir `MenuRepository` a si mesmo (o ciclo).

import 'package:core/core.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:modular_interfaces/modular_interfaces.dart' show Injector;
import 'package:setes_web/app/app_module.dart';
import 'package:setes_web/app/modules/home/home_module.dart';

/// Injector que só entrega o que o bind do menu PODE pedir: o datasource do arranjo (setes-api) e o repositório do veredito
/// (auth-api). Qualquer outro pedido (o `MenuRepository`, que seria o ciclo) falha.
class _OnlyInjector implements Injector {
  _OnlyInjector(this.binds);
  final Map<Type, Object> binds;
  final asked = <Type>[];

  @override
  B get<B extends Object>() {
    asked.add(B);
    final found = binds[B];
    if (found == null) throw StateError('o bind pediu $B');
    return found as B;
  }

  @override
  B call<B extends Object>() => get<B>();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('AppModule real: GetAccessUsecase resolve, sobre o AccessRemoteDatasource da auth-api, com o token único', () {
    Modular.init(AppModule());
    try {
      expect(Modular.get<GetAccessUsecase>().repository, isA<AccessRepositoryImpl>());
      final datasource = Modular.get<AccessRemoteDatasource>();
      expect(datasource.client, isA<AuthApiClient>());
      expect(datasource.client.baseUrl, AppConfig.authApiUrl);
      expect(identical(datasource.client.session, Modular.get<ApiClient>().session), isTrue);
    } finally {
      Modular.destroy();
    }
  });

  test('HomeModule: o MenuRepository é o AccessMenuRepository (arranjo do setes-api + veredito da auth-api), sem ciclo', () {
    final session = ProductToken();
    final menuDatasource = MenuRemoteDatasource(client: ApiClient(baseUrl: 'http://erp', session: session));
    final access = AccessRepositoryImpl(
        datasource: AccessRemoteDatasource(client: AuthApiClient(baseUrl: 'http://auth', session: session)));
    final injector = _OnlyInjector({MenuRemoteDatasource: menuDatasource, AccessRepository: access});

    final bind = HomeModule().binds.whereType<Bind<MenuRepository>>().single;
    final repository = bind.factoryFunction(injector);

    expect(repository, isA<AccessMenuRepository>());
    final composed = repository as AccessMenuRepository;
    expect(composed.arrangement, isA<MenuRepositoryImpl>());
    expect((composed.arrangement as MenuRepositoryImpl).datasource, same(menuDatasource));
    expect(composed.access, same(access));
    expect(injector.asked, isNot(contains(MenuRepository)));
  });
}
