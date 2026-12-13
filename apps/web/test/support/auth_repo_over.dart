// AUTH.E3.P1: o repositório do login sobre o MESMO transporte de um ApiClient
// de teste — login, seleção e senha pelo AuthApiClient (a auth-api), e o
// `/api/core/me` pelo SessionMeDatasource (o setes-api). Mesma base e mesma
// sessão: os gates antigos do login seguem roteando por caminho.
import 'package:core/core.dart';

AuthRepositoryImpl authRepoOver(ApiClient api) => AuthRepositoryImpl(
      datasource: AuthRemoteDatasource(client: authClientOver(api)),
      meDatasource: SessionMeDatasource(client: api),
    );

// ignore: invalid_use_of_visible_for_testing_member
AuthApiClient authClientOver(ApiClient api) => AuthApiClient(client: api.httpClient, baseUrl: api.baseUrl, session: api.session);
