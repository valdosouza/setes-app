import 'package:core/core.dart';
import 'package:flutter_modular/flutter_modular.dart';

import 'modules/home/home_module.dart';
import 'shared/field_config/datasource/field_config_datasource.dart';
import 'shared/fiscal/fiscal_number_datasource.dart';
import 'shared/fiscal/invoice_cancel_datasource.dart';
import 'shared/fiscal/nfe_datasource.dart';
import 'shared/fiscal/nfse_datasource.dart';
import 'shared/interface_config/datasource/interface_config_datasource.dart';
import 'shared/routing/route_fallback.dart';
import 'shared/session/session_context.dart';
import 'shared/users/datasource/user_datasource.dart';
import 'shared/users/datasource/user_person_datasource.dart';
import 'shared/users/user_admission.dart';

/// Módulo raiz (decisão 12: flutter_modular v5 para rotas e DI).
/// Auth vem PRONTO do packages/core (decisão 25 — modelo GestaoERPApps):
/// o app só fornece ApiClient/LocalPrefs e a rota /home.
class AppModule extends Module {
  @override
  List<Bind> get binds => [
        // D-F138 (F2b): UM token do produto (ProductToken) para as N APIs —
        // cada API tem o seu cliente (base de URL própria), todos leem o
        // token daqui a cada requisição. 401 com token do EMISSOR (a auth-api,
        // AUTH.E3.P1) = sessão morta (o AppWidget volta ao login — uma vez,
        // para todas as APIs); 401 de quem NÃO emitiu (setes-api, nfse-api,
        // nfe-api) só depois de o emissor confirmar (D-F148 —
        // ProductToken.confirm, ligado no AppWidget)
        Bind.singleton<ProductToken>((_) => ProductToken()),
        Bind.singleton<ApiClient>((i) => ApiClient(session: i.get<ProductToken>())),
        // AUTH.E3.P1 (D-AU7): a auth-api — login, seleção, senha e acesso
        Bind.singleton<AuthApiClient>(
            (i) => AuthApiClient(session: i.get<ProductToken>())),
        // D-F4: a nfse-api (NFS-e) é falada DIRETO pelo app — datasource
        // da nfse-api pede NfseApiClient, nunca o ApiClient do setes-api
        Bind.singleton<NfseApiClient>(
            (i) => NfseApiClient(session: i.get<ProductToken>())),
        // NFE.E1.P1: a nfe-api (NF-e) — irmão do da NFS-e, mesma sessão
        Bind.singleton<NfeApiClient>(
            (i) => NfeApiClient(session: i.get<ProductToken>())),
        // o "No fisco" da NF-e (pedido e devolução) é peça comum — bind global
        Bind.lazySingleton<NfeDatasource>(
            (i) => NfeDatasourceImpl(client: i.get<NfeApiClient>())),
        // a NFS-e do pedido com serviço (mudança 4b) — a OS segue com a dela
        Bind.lazySingleton<NfseDatasource>(
            (i) => NfseDatasourceImpl(client: i.get<NfseApiClient>())),
        // NFE.E1.P2: o plano e o cancelamento da nota no ERP (setes-api) —
        // peça comum da saga do cancelamento (o fisco é dos dois de cima)
        Bind.lazySingleton<InvoiceCancelDatasource>(
            (i) => InvoiceCancelDatasourceImpl(client: i.get<ApiClient>())),
        // NFE.E1.P7 (D-NE302): o aviso ao ERP depois de cada ação da NF-e no
        // fisco (setes-api) — o cubit do "No fisco" e a saga do cancelamento
        Bind.lazySingleton<FiscalNumberDatasource>(
            (i) => FiscalNumberDatasourceImpl(client: i.get<ApiClient>())),
        Bind.singleton<LocalPrefs>((_) => LocalPrefs()),
        // Engine de campos configuráveis (Fase 2, decisão 7): toda tela de
        // cadastro consulta a config resolvida na montagem — bind global.
        Bind.lazySingleton<FieldConfigDatasource>(
            (i) => FieldConfigDatasourceImpl(client: i.get<ApiClient>())),
        // Engine de CONFIGURAÇÕES do sistema (Framework de Configurações,
        // decisão 4): config resolvida usuário → institution → default.
        Bind.lazySingleton<InterfaceConfigDatasource>(
            (i) => InterfaceConfigDatasourceImpl(client: i.get<ApiClient>())),
        // SessionContext único (decisão 17 — fim das GB_* do Delphi):
        // preenchido na entrada da Home, somente leitura para as telas.
        Bind.singleton<SessionContext>((_) => SessionContext()),
        // Usuários (workflow 2026-07-12): compartilhado entre o módulo users
        // e a aba Usuários do Estabelecimento — bind global. A lista, a
        // leitura, a credencial e o vínculo são da auth-api; a pessoa, do
        // setes-api (AUTH.E3.P1; D-F4: um datasource por API). Criar e editar
        // compõem os dois na ordem da D-AU25 pela UserAdmission (AUTH.E3.P3).
        Bind.lazySingleton<UserDatasource>(
            (i) => UserDatasourceImpl(client: i.get<AuthApiClient>())),
        Bind.lazySingleton<UserPersonDatasource>(
            (i) => UserPersonDatasourceImpl(client: i.get<ApiClient>())),
        Bind.lazySingleton<UserAdmission>((i) => UserAdmission(
            access: i.get<UserDatasource>(), person: i.get<UserPersonDatasource>())),
        // UserBadge (home): identificação do usuário logado via /api/core/me
        // (setes-api — SessionMeDatasource; o resto do repositório é da
        // auth-api, AUTH.E3.P1); o perfil do selo é o da /v1/access (bind
        // abaixo, AUTH.E3.P2). Binds próprios no root — os do AuthModule são
        // descartados ao sair de '/'.
        Bind.factory<GetMeUsecase>((i) => GetMeUsecase(
              repository: AuthRepositoryImpl(
                datasource: AuthRemoteDatasource(client: i.get<AuthApiClient>()),
                meDatasource: SessionMeDatasource(client: i.get<ApiClient>()),
              ),
            )),
        // CONV.E1.P2 (D-UC8): a "Minha senha" do titular logado — página da casa (/home/my-password), então os usecases moram no
        // root (os do AuthModule somem ao sair de '/'); o mesmo repositório da auth-api do selo, com o token único.
        Bind.factory<RequestMyPasswordCodeUsecase>((i) => RequestMyPasswordCodeUsecase(
              repository: AuthRepositoryImpl(
                datasource: AuthRemoteDatasource(client: i.get<AuthApiClient>()),
                meDatasource: SessionMeDatasource(client: i.get<ApiClient>()),
              ),
            )),
        Bind.factory<ChangeMyPasswordUsecase>((i) => ChangeMyPasswordUsecase(
              repository: AuthRepositoryImpl(
                datasource: AuthRemoteDatasource(client: i.get<AuthApiClient>()),
                meDatasource: SessionMeDatasource(client: i.get<ApiClient>()),
              ),
            )),
        // AUTH.E3.P2 (D-AU3 (3)): o veredito da sessão — perfil, "sou admin ou super" e os verbos por tela — vem
        // da GET /v1/access da auth-api, lida viva (D-AU8). Bind global: o menu (home), o selo do usuário e a tela
        // de usuários o leem (D-F4: datasource dedicado da auth-api).
        Bind.lazySingleton<AccessRemoteDatasource>(
            (i) => AccessRemoteDatasource(client: i.get<AuthApiClient>())),
        Bind.lazySingleton<AccessRepository>(
            (i) => AccessRepositoryImpl(datasource: i.get<AccessRemoteDatasource>())),
        Bind.factory<GetAccessUsecase>(
            (i) => GetAccessUsecase(repository: i.get<AccessRepository>())),
        // Preferências do usuário (decisão 14) — usadas em qualquer módulo pós-login
        Bind.lazySingleton<PreferenceRemoteDatasource>(
            (i) => PreferenceRemoteDatasource(client: i.get<ApiClient>())),
        // PAG.E2.P1: lidas uma vez por sessão, na cópia amarrada ao token único
        Bind.lazySingleton<PreferenceRepository>((i) => SessionPreferenceRepository(
              inner: PreferenceRepositoryImpl(datasource: i.get<PreferenceRemoteDatasource>()),
              session: i.get<ProductToken>(),
            )),
        Bind.factory<GetPreferencesUsecase>(
            (i) => GetPreferencesUsecase(repository: i.get<PreferenceRepository>())),
        Bind.factory<SavePreferenceUsecase>(
            (i) => SavePreferenceUsecase(repository: i.get<PreferenceRepository>())),
        // PAG.E2.P1 (SETES-APP#53): a ordem que o usuário usa em cada lista
        Bind.factory<ListSortPreference>((i) => ListSortPreference(
              getPreferences: i.get<GetPreferencesUsecase>(),
              savePreference: i.get<SavePreferenceUsecase>(),
            )),
        // Tema por institution (decisões 16 e 27) — aplicado no MaterialApp
        Bind.lazySingleton<ThemeRemoteDatasource>(
            (i) => ThemeRemoteDatasource(client: i.get<ApiClient>())),
        Bind.lazySingleton<ThemeRepository>(
            (i) => ThemeRepositoryImpl(datasource: i.get<ThemeRemoteDatasource>())),
        Bind.factory<GetThemeUsecase>(
            (i) => GetThemeUsecase(repository: i.get<ThemeRepository>())),
        Bind.factory<SaveThemeUsecase>(
            (i) => SaveThemeUsecase(repository: i.get<ThemeRepository>())),
        Bind.singleton<ThemeCubit>((i) => ThemeCubit(
              getUsecase: i.get<GetThemeUsecase>(),
              saveUsecase: i.get<SaveThemeUsecase>(),
            )),
      ];

  @override
  List<ModularRoute> get routes => [
        ModuleRoute('/', module: AuthModule()),
        // Guard: restaura a sessão persistida no refresh; sem sessão → /login
        ModuleRoute('/home', module: HomeModule(), guards: [SetesAuthGuard()]),
        // Escape: endereço desconhecido NÃO deixa a tela em branco (RouteNotFound do flutter_modular) — vai a /home/
        WildcardRoute(child: (_, __) => const RouteFallback()),
      ];
}
