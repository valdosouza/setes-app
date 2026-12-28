// CONV.E1.P2 (mudança 2): o módulo raiz entrega os dois usecases da "Minha senha" sobre o repositório da auth-api (o `AuthApiClient`,
// com o token único do produto) — a página mora na casa (`/home/my-password`) e os binds do `AuthModule` somem ao sair de `/`.

import 'package:core/core.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:setes_web/app/app_module.dart';

void main() {
  test('AppModule real: RequestMyPasswordCodeUsecase e ChangeMyPasswordUsecase resolvem sobre o AuthRepositoryImpl da auth-api', () {
    Modular.init(AppModule());
    try {
      for (final repository in [
        Modular.get<RequestMyPasswordCodeUsecase>().repository,
        Modular.get<ChangeMyPasswordUsecase>().repository,
      ]) {
        expect(repository, isA<AuthRepositoryImpl>());
        final client = (repository as AuthRepositoryImpl).datasource.client;
        expect(client, isA<AuthApiClient>());
        expect(identical(client.session, Modular.get<ApiClient>().session), isTrue);
      }
    } finally {
      Modular.destroy();
    }
  });
}
