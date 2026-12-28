// AUTH.E3.P2 (mudança 3; D-AU3 (3)): o modo super da tela de Usuários sai do veredito da auth-api (`GET /v1/access`, `isSuper`), não
// do token nem do `/api/core/me`. Com o veredito do super, o "ativo" do vínculo some (D-UC2: a tela global do super não tem foco);
// com o do admin, aparece; com o veredito indisponível, a tela fica no modo restrito (admin) e o "ativo" aparece. As respostas são as
// do CONTRATO da auth-api (`contract/access-vector.json`: `AUTH_API_DIR` ou a pasta irmã `../../../auth-api`; sem o arquivo, falha
// alto). O `GetMeUsecase` não é ligado: se a tela o pedisse, o `Modular.get` falharia. Montagem no molde do `merchandise_page_test`.

import 'dart:convert';
import 'dart:io';

import 'package:core/core.dart';
import 'package:dartz/dartz.dart' hide Bind;
import 'package:easy_localization/easy_localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/translations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:setes_widgets/setes_widgets.dart';
import 'package:setes_web/app/modules/users/domain/repository/user_repository.dart';
import 'package:setes_web/app/modules/users/domain/usecase/user_get.dart';
import 'package:setes_web/app/modules/users/domain/usecase/user_getlist.dart';
import 'package:setes_web/app/modules/users/domain/usecase/user_post.dart';
import 'package:setes_web/app/modules/users/domain/usecase/user_probe.dart';
import 'package:setes_web/app/modules/users/domain/usecase/user_put.dart';
import 'package:setes_web/app/modules/users/presentation/bloc/user_bloc.dart';
import 'package:setes_web/app/modules/users/presentation/page/user_page.dart';
import 'package:setes_web/app/shared/field_config/datasource/field_config_datasource.dart';
import 'package:setes_web/app/shared/search/search_criteria_datasource.dart';
import 'package:setes_web/app/shared/search/search_criterion.dart';
import 'package:setes_web/app/shared/users/datasource/user_datasource.dart';
import 'package:setes_web/app/shared/users/entity/user_entity.dart';
import 'package:setes_web/app/shared/users/user_admission.dart';

class _UserRepoMock extends Mock implements UserRepository {}

class _UsersMock extends Mock implements UserDatasource {}

class _SearchMock extends Mock implements SearchCriteriaDatasource {}

class _FieldsMock extends Mock implements FieldConfigDatasource {}

/// O veredito da auth-api, falso: devolve [result] e conta as leituras.
class _AccessRepo implements AccessRepository {
  _AccessRepo(this.result);
  final Either<Failure, SessionAccess> result;
  int calls = 0;

  @override
  Future<Either<Failure, SessionAccess>> getAccess() async {
    calls++;
    return result;
  }
}

class _PageModule extends Module {
  _PageModule(this.bloc, this.access);
  final UserBloc bloc;
  final GetAccessUsecase access;

  @override
  List<Bind> get binds => [
        Bind.instance<UserBloc>(bloc),
        Bind.instance<UserDatasource>(_UsersMock()),
        Bind.instance<SearchCriteriaDatasource>(_search),
        Bind.instance<FieldConfigDatasource>(_fields),
        Bind.instance<GetAccessUsecase>(access),
      ];
}

/// A resposta do caso [name] do vetor do contrato da auth-api, lida como o datasource a lê.
SessionAccess _vector(String name) {
  final dir = Platform.environment['AUTH_API_DIR'] ?? '../../../auth-api';
  final file = File('$dir/contract/access-vector.json');
  if (!file.existsSync()) throw StateError('vetor da auth-api não encontrado em ${file.path} (defina AUTH_API_DIR)');
  final json = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  final response = (json['cases'] as List).cast<Map<String, dynamic>>().firstWhere((c) => c['name'] == name)['response'];
  return AccessRemoteDatasource.parse(response as Map<String, dynamic>);
}

late _SearchMock _search;
late _FieldsMock _fields;

/// AUTH.E3.P3: abre a tela na LISTA, com o veredito [access]; devolve o bloc e o repositório de usuários (mock).
Future<(UserBloc, _UserRepoMock)> _pumpList(WidgetTester tester, Either<Failure, SessionAccess> access) async {
  tester.view.physicalSize = const Size(1600, 1200);
  tester.view.devicePixelRatio = 1;
  final repo = _UserRepoMock();
  when(() => repo.getList(any(), page: any(named: 'page'), pageSize: any(named: 'pageSize'), criteria: any(named: 'criteria')))
      .thenAnswer((_) async => const Right(PagedResult<UserListItem>(items: [], page: 1, pageSize: 20, total: 0)));
  final bloc = UserBloc(
    getlist: UserGetlist(repository: repo),
    get: UserGet(repository: repo),
    post: UserPost(repository: repo),
    put: UserPut(repository: repo),
    probe: UserProbe(repository: repo),
  );
  Modular.init(_PageModule(bloc, GetAccessUsecase(repository: _AccessRepo(access))));
  addTearDown(() {
    try {
      Modular.destroy();
    } catch (_) {}
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  await tester.pumpWidget(const MaterialApp(home: UserPage(title: 'Usuários')));
  await _settle(tester);
  return (bloc, repo);
}

/// Abre a tela no formulário de um usuário que já existe, com o veredito [access]; devolve o repositório do veredito.
Future<(_AccessRepo, UserBloc)> _pumpForm(WidgetTester tester, Either<Failure, SessionAccess> access) async {
  tester.view.physicalSize = const Size(1600, 1200);
  tester.view.devicePixelRatio = 1;
  final repo = _UserRepoMock();
  when(() => repo.getList(any(), page: any(named: 'page'), pageSize: any(named: 'pageSize'), criteria: any(named: 'criteria')))
      .thenAnswer((_) async => const Right(PagedResult<UserListItem>(items: [], page: 1, pageSize: 20, total: 0)));
  when(() => repo.get(5)).thenAnswer((_) async =>
      const Right(UserEntity(id: 5, nameCompany: 'Ana Souza', nickTrade: 'Ana', email: 'ana@x.com', active: true, hasCredential: true)));
  final bloc = UserBloc(
    getlist: UserGetlist(repository: repo),
    get: UserGet(repository: repo),
    post: UserPost(repository: repo),
    put: UserPut(repository: repo),
    probe: UserProbe(repository: repo),
  );
  final accessRepo = _AccessRepo(access);
  Modular.init(_PageModule(bloc, GetAccessUsecase(repository: accessRepo)));
  addTearDown(() {
    try {
      Modular.destroy();
    } catch (_) {}
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  await tester.pumpWidget(const MaterialApp(home: UserPage(title: 'Usuários')));
  await _settle(tester);
  bloc.add(const UserEditPressed(5));
  await _settle(tester);
  expect(find.text('Ana Souza'), findsWidgets, reason: 'o formulário do usuário 5 está aberto');
  return (accessRepo, bloc);
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 15; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

Future<void> _close(WidgetTester tester, UserBloc bloc) async {
  await tester.pumpWidget(const SizedBox());
  await tester.runAsync(bloc.close);
}

void main() {
  setUpAll(() {
    registerFallbackValue(SearchCriteriaValues.empty);
    registerFallbackValue(const UserEntity(nameCompany: '', nickTrade: '', email: ''));
    final json = jsonDecode(File('assets/translations/pt.json').readAsStringSync()) as Map<String, dynamic>;
    Localization.load(const Locale('pt'), translations: Translations(json));
  });

  setUp(() {
    _search = _SearchMock();
    _fields = _FieldsMock();
    when(() => _search.criteria()).thenAnswer((_) async => const []);
    when(() => _fields.byModule('users')).thenAnswer((_) async => const []);
  });

  final superAccess = _vector('super');
  final adminAccess = _vector('admin');

  test('os casos do vetor são os do contrato: super é super; admin não', () {
    expect([superAccess.profile, superAccess.isSuper], ['super', true]);
    expect([adminAccess.profile, adminAccess.isSuper], ['admin', false]);
  });

  for (final (label, access, activeShown) in [
    ('veredito super do vetor: modo super, sem o "ativo" do vínculo', Right<Failure, SessionAccess>(superAccess), false),
    ('veredito admin do vetor: modo restrito, com o "ativo"', Right<Failure, SessionAccess>(adminAccess), true),
    (
      'veredito indisponível (503): modo restrito, com o "ativo"',
      const Left<Failure, SessionAccess>(Failure(message: 'indisponível', statusCode: 503, code: 'SESSION_UNAVAILABLE')),
      true,
    ),
  ]) {
    testWidgets(label, (tester) async {
      final (accessRepo, bloc) = await _pumpForm(tester, access);
      expect(accessRepo.calls, 1, reason: 'a tela lê o veredito da auth-api uma vez');
      expect(find.text('forms.user.active'.tr()), activeShown ? findsOneWidget : findsNothing);
      expect(() => Modular.get<GetMeUsecase>(), throwsA(anything), reason: 'o /api/core/me não decide o modo super');
      await _close(tester, bloc);
    });
  }

  // AUTH.E3.P3 (P-AUTH-10, D-AU34): o Super cria pela aba Usuários do Estabelecimento — na tela global, sem "Novo". O botão só vem
  // depois do veredito "não é Super"; sem veredito, ninguém o vê (criar precisa da auth-api de todo modo).
  for (final (label, access, newShown) in [
    ('o "Novo": o Super não vê', Right<Failure, SessionAccess>(superAccess), false),
    ('o "Novo": o admin vê', Right<Failure, SessionAccess>(adminAccess), true),
    (
      'o "Novo": com o veredito indisponível (503), ninguém vê',
      const Left<Failure, SessionAccess>(Failure(message: 'indisponível', statusCode: 503, code: 'SESSION_UNAVAILABLE')),
      false,
    ),
  ]) {
    testWidgets(label, (tester) async {
      final (bloc, _) = await _pumpList(tester, access);
      expect(find.byType(SetesFloatingActionButton), newShown ? findsOneWidget : findsNothing);
      await _close(tester, bloc);
    });
  }

  testWidgets('admin, inclusão: sem a caixa "Ativo" (P-AUTH-12); a 2ª chamada falha → a mensagem traz o código e nome, apelido e '
      'e-mail travam (P-AUTH-11)', (tester) async {
    final (bloc, repo) = await _pumpList(tester, Right<Failure, SessionAccess>(adminAccess));
    bloc.add(const UserNewPressed());
    await _settle(tester);
    expect(find.text('forms.user.active'.tr()), findsNothing);

    when(() => repo.post(any(), actorId: any(named: 'actorId'))).thenAnswer(
        (_) async => Left(AdmissionFailure(actorId: 41, cause: const Failure(message: 'Indisponível', statusCode: 503))));
    bloc.add(const UserSaveRequested(
        user: UserEntity(nameCompany: 'Ana Souza', nickTrade: 'Ana', email: 'ana@x.com', password: 'Senha#2026x'),
        creating: true));
    await _settle(tester);
    expect(find.textContaining('código 41'), findsOneWidget, reason: 'o código da pessoa vai à frente da falha');
    final readOnly = {
      for (final field in tester.widgetList<SetesTextField>(find.byType(SetesTextField))) field.label: field.readOnly,
    };
    expect([
      readOnly['forms.user.name'.tr()],
      readOnly['forms.user.nick'.tr()],
      readOnly['forms.user.email'.tr()],
      readOnly['forms.user.password'.tr()],
    ], [true, true, true, false]);
    await _close(tester, bloc);
  });
}
