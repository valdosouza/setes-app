// AUTH.E3.P2 (D-AU3 (3), D-F4): os binds do veredito da sessão. O módulo raiz entrega o `GetAccessUsecase` sobre o datasource
// DEDICADO da auth-api (o `AuthApiClient`, nunca o do setes-api), e o mesmo `ProductToken` das outras APIs.

import 'package:core/core.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:setes_web/app/app_module.dart';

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
}
