// AUTH.E3.P2 (mudança 2; D-AU3 (3) + D-PV17): os BOTÕES da tela aberta saem do item do menu dela, e o item agora traz os verbos do
// veredito da auth-api (`GET /v1/access`), não os do arranjo do setes-api. O `MenuBloc` de verdade, com o `AccessMenuRepository` sobre
// dois MockClient (o setes-api manda os quatro verbos em toda tela; a auth-api responde o caso "user" do contrato,
// `contract/access-vector.json`: `AUTH_API_DIR` ou a pasta irmã `../../../auth-api`), liga o `CurrentInterface`.

import 'dart:convert';
import 'dart:io';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
// ignore: depend_on_referenced_packages
import 'package:http/testing.dart';
import 'package:setes_web/app/modules/home/presentation/bloc/menu_bloc.dart';
import 'package:setes_web/app/shared/session/current_interface.dart';

http.Response _json(int status, Object body) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

Map<String, dynamic> _userCase() {
  final dir = Platform.environment['AUTH_API_DIR'] ?? '../../../auth-api';
  final file = File('$dir/contract/access-vector.json');
  if (!file.existsSync()) throw StateError('vetor da auth-api não encontrado em ${file.path} (defina AUTH_API_DIR)');
  final json = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  return (json['cases'] as List).cast<Map<String, dynamic>>().firstWhere((c) => c['name'] == 'user')['response']
      as Map<String, dynamic>;
}

const _allVerbs = ['INSERIR', 'ALTERAR', 'VISUALIZAR', 'EXCLUIR'];

void main() {
  final user = _userCase();

  setUp(CurrentInterface.reset);
  tearDown(CurrentInterface.reset);

  test('caso "user": na tela de clientes só INSERIR e VISUALIZAR ligam, mesmo com o setes-api mandando os quatro verbos', () async {
    final session = ProductToken()..value = 'T';
    final erp = ApiClient(
      client: MockClient((_) async => _json(200, {
            'ok': true,
            'data': [
              {
                'module': {'id': 1, 'description': 'Cadastros', 'icon': null},
                'interfaces': [
                  {'id': 10, 'description': 'Clientes', 'i18nKey': 'customers', 'privileges': _allVerbs},
                  {'id': 11, 'description': 'Vendas', 'i18nKey': 'sales', 'privileges': _allVerbs},
                ],
              },
            ],
          })),
      baseUrl: 'http://erp',
      session: session,
    );
    final auth = AuthApiClient(client: MockClient((_) async => _json(200, user)), baseUrl: 'http://auth', session: session);
    final bloc = MenuBloc(
      usecase: GetMenusUsecase(
        repository: AccessMenuRepository(
          arrangement: MenuRepositoryImpl(datasource: MenuRemoteDatasource(client: erp)),
          access: AccessRepositoryImpl(datasource: AccessRemoteDatasource(client: auth)),
        ),
      ),
    );
    try {
      bloc.add(const MenuLoadRequested());
      final loaded = await bloc.stream.firstWhere((s) => s is MenuLoaded || s is MenuError);
      expect(loaded, isA<MenuLoaded>());

      CurrentInterface.bindRoute('/home/customers/');
      expect(CurrentInterface.can('INSERIR'), isTrue);
      expect(CurrentInterface.can('VISUALIZAR'), isTrue);
      expect(CurrentInterface.can('ALTERAR'), isFalse, reason: 'o setes-api mandou ALTERAR, a auth-api não');
      expect(CurrentInterface.can('EXCLUIR'), isFalse, reason: 'o setes-api mandou EXCLUIR, a auth-api não');
      expect(CurrentInterface.byKey('sales'), isNull, reason: 'sales só tem CONFIGURAR no veredito: sem VISUALIZAR, fora do menu');

      CurrentInterface.bindRoute('/home/sales/');
      expect(CurrentInterface.can('CONFIGURAR'), isFalse, reason: 'tela fora do menu carregado = nenhum botão (D-PV17)');
    } finally {
      await bloc.close();
    }
  });

  test('a /v1/access falhando deixa o menu em erro (o diálogo da tela), nunca um menu vazio', () async {
    final session = ProductToken()..value = 'T';
    final bloc = MenuBloc(
      usecase: GetMenusUsecase(
        repository: AccessMenuRepository(
          arrangement: MenuRepositoryImpl(
              datasource: MenuRemoteDatasource(
                  client: ApiClient(
                      client: MockClient((_) async => _json(200, {'ok': true, 'data': <Object>[]})),
                      baseUrl: 'http://erp',
                      session: session))),
          access: AccessRepositoryImpl(
              datasource: AccessRemoteDatasource(
                  client: AuthApiClient(
                      client: MockClient(
                          (_) async => _json(503, {'error': 'Serviço indisponível', 'code': 'SESSION_UNAVAILABLE'})),
                      baseUrl: 'http://auth',
                      session: session))),
        ),
      ),
    );
    try {
      bloc.add(const MenuLoadRequested());
      final state = await bloc.stream.firstWhere((s) => s is MenuLoaded || s is MenuError);
      expect(state, isA<MenuError>().having((e) => e.failure.code, 'code', 'SESSION_UNAVAILABLE'));
      expect(CurrentInterface.menuLoaded, isFalse);
    } finally {
      await bloc.close();
    }
  });
}
