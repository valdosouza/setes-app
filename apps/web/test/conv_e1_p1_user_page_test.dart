// setes-app:CONV.E1.P1 (Vault: projetos/setes-app/SUBJECT/AUTH/ficha-conv-e1-p1-cadastro-existente.md §6, mudanças 4 e 5; D-UC12,
// D-UC24, A-UC3, A-UC4, A-UC7): a tela de Usuários do admin.
//   - T1: a inclusão pede só o e-mail, com o "Continuar" (sem o ✓ da barra). O login existente vira convite e a tela diz "utilizando
//     cadastro já existente", sem nome nem onde; o e-mail novo abre nome, apelido e senha, com o e-mail travado.
//   - T2: o ramo convidado segue com o perfil Usuário e os privilégios, sem código, nome, senha nem "ativo", e avisa que o acesso
//     segue o e-mail; o foco vai à frase do ramo.
//   - T3: a lista mostra "Aguardando aceite" (só o e-mail e o estado, sem nome nem código), diferente de "Inativo".
// Montagem no molde do `user_page_super_mode_test.dart` (o repositório de usuários é mock; o veredito é o do admin, do contrato da
// auth-api: `AUTH_API_DIR`).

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
import 'package:setes_web/app/modules/users/presentation/widget/user_institutions_section.dart';
import 'package:setes_web/app/modules/users/presentation/widget/user_privileges_section.dart';
import 'package:setes_web/app/shared/field_config/datasource/field_config_datasource.dart';
import 'package:setes_web/app/shared/search/search_criteria_datasource.dart';
import 'package:setes_web/app/shared/search/search_criterion.dart';
import 'package:setes_web/app/shared/users/datasource/user_datasource.dart';
import 'package:setes_web/app/shared/users/entity/user_entity.dart';

import 'support/memory_preferences.dart';

class _UserRepoMock extends Mock implements UserRepository {}

class _UsersMock extends Mock implements UserDatasource {}

class _SearchMock extends Mock implements SearchCriteriaDatasource {}

class _FieldsMock extends Mock implements FieldConfigDatasource {}

class _AccessRepo implements AccessRepository {
  _AccessRepo(this.result);
  final Either<Failure, SessionAccess> result;

  @override
  Future<Either<Failure, SessionAccess>> getAccess() async => result;
}

class _PageModule extends Module {
  _PageModule(this.bloc, this.access, this.users);
  final UserBloc bloc;
  final GetAccessUsecase access;
  final UserDatasource users;

  @override
  List<Bind> get binds => [
        Bind.instance<UserBloc>(bloc),
        Bind.instance<UserDatasource>(users),
        Bind.instance<SearchCriteriaDatasource>(_search),
        Bind.instance<FieldConfigDatasource>(_fields),
        Bind.instance<GetAccessUsecase>(access),
      ];
}

/// O veredito do admin, do vetor do contrato da auth-api (como no `user_page_super_mode_test.dart`).
SessionAccess _adminAccess() {
  final dir = Platform.environment['AUTH_API_DIR'] ?? '../../../auth-api';
  final file = File('$dir/contract/access-vector.json');
  if (!file.existsSync()) throw StateError('vetor da auth-api não encontrado em ${file.path} (defina AUTH_API_DIR)');
  final json = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  final response = (json['cases'] as List).cast<Map<String, dynamic>>().firstWhere((c) => c['name'] == 'admin')['response'];
  return AccessRemoteDatasource.parse(response as Map<String, dynamic>);
}

late _SearchMock _search;
late _FieldsMock _fields;

/// O convidado como a auth-api o devolve: nome nulo (A-UC4), convite pendente.
const _invited = UserEntity(id: 5, nameCompany: '', nickTrade: '', email: 'ana@x.com', active: false, invite: 'pending');

/// Abre a tela na LISTA, com o veredito do admin e as linhas [items]; devolve o bloc e o repositório (mock).
Future<(UserBloc, _UserRepoMock)> _pumpList(WidgetTester tester, {List<UserListItem> items = const []}) async {
  tester.view.physicalSize = const Size(1600, 1200);
  tester.view.devicePixelRatio = 1;
  final repo = _UserRepoMock();
  when(() => repo.getList(any()))
      .thenAnswer((_) async => Right(PagedResult<UserListItem>(items: items, page: 1, pageSize: 20, total: items.length)));
  when(() => repo.get(5)).thenAnswer((_) async => const Right(_invited));
  final users = _UsersMock();
  when(() => users.getPrivileges(any(), institutionId: any(named: 'institutionId'))).thenAnswer((_) async => const []);
  final bloc = UserBloc(
    getlist: UserGetlist(repository: repo),
    get: UserGet(repository: repo),
    post: UserPost(repository: repo),
    put: UserPut(repository: repo),
    probe: UserProbe(repository: repo),
    sortPreference: MemoryPreferences().listSort(),
  );
  Modular.init(_PageModule(bloc, GetAccessUsecase(repository: _AccessRepo(Right(_adminAccess()))), users));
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

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 15; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

Future<void> _close(WidgetTester tester, UserBloc bloc) async {
  await tester.pumpWidget(const SizedBox());
  await tester.runAsync(bloc.close);
}

/// Os rótulos dos campos de texto na tela, com o "somente leitura" de cada um.
Map<String, bool> _fieldsShown(WidgetTester tester) => {
      for (final field in tester.widgetList<SetesTextField>(find.byType(SetesTextField))) field.label: field.readOnly,
    };

/// Digita o e-mail na 1ª etapa e toca no "Continuar".
Future<void> _continueWith(WidgetTester tester, UserBloc bloc, String email) async {
  bloc.add(const UserNewPressed());
  await _settle(tester);
  await tester.enterText(find.byType(TextFormField), email);
  await tester.tap(find.widgetWithText(SetesButton, 'forms.user.continue'.tr()));
  await _settle(tester);
}

void main() {
  setUpAll(() {
    registerFallbackValue(const ListRequest());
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

  testWidgets('T1: o "Novo" mostra só o e-mail, a frase da etapa e o botão "Continuar", sem o ✓ da barra', (tester) async {
    final (bloc, _) = await _pumpList(tester);
    bloc.add(const UserNewPressed());
    await _settle(tester);
    expect(_fieldsShown(tester), {'forms.user.email'.tr(): false});
    expect(find.text('forms.user.emailStepInfo'.tr()), findsOneWidget);
    expect(find.widgetWithText(SetesButton, 'forms.user.continue'.tr()), findsOneWidget);
    expect(find.byIcon(Icons.check), findsNothing, reason: 'o ✓ salvaria sem o "Continuar"');
    await _close(tester, bloc);
  });

  testWidgets('T1/T2: continuar com login existente abre o ramo convidado — sem nome nem onde, perfil Usuário, privilégios', (tester) async {
    final (bloc, repo) = await _pumpList(tester);
    when(() => repo.probe('ana@x.com')).thenAnswer((_) async => const Right(5));
    await _continueWith(tester, bloc, 'ana@x.com');

    verify(() => repo.probe('ana@x.com')).called(1);
    verifyNever(() => repo.post(any(), actorId: any(named: 'actorId')));
    final existing = find.text('forms.user.existingLogin'.tr());
    expect(existing, findsOneWidget);
    expect(
        tester.widgetList<Focus>(find.ancestor(of: existing, matching: find.byType(Focus))).any((f) => f.focusNode?.hasFocus ?? false),
        isTrue,
        reason: 'o foco vai à frase do ramo (WCAG 2.4.3)');
    expect(find.text('${'forms.user.kind'.tr()}: ${'auth.profile.user'.tr()}'), findsOneWidget);
    expect(find.text('forms.user.accessFollowsEmail'.tr()), findsOneWidget);
    expect(_fieldsShown(tester), {'forms.user.email'.tr(): true}, reason: 'sem código, nome, apelido nem senha');
    expect(find.text('ana@x.com'), findsOneWidget);
    expect(find.text('forms.user.active'.tr()), findsNothing);
    expect(find.byType(UserInstitutionsSection), findsNothing, reason: 'nada diz onde a pessoa tem vínculo');
    expect(find.byIcon(Icons.check), findsNothing, reason: 'nada se salva no ramo convidado');

    await tester.tap(find.text('forms.user.tabPermissions'.tr()));
    await _settle(tester);
    expect(find.byType(UserPrivilegesSection), findsOneWidget);
    expect(find.text('forms.user.permissionsSaveFirst'.tr()), findsNothing);

    // voltar à lista e abrir o MESMO convite de novo: o foco volta à frase (achado do setes-ux)
    bloc.add(const UserBackToListPressed());
    await _settle(tester);
    bloc.add(const UserEditPressed(5));
    await _settle(tester);
    final again = find.text('forms.user.existingLogin'.tr());
    expect(
        tester.widgetList<Focus>(find.ancestor(of: again, matching: find.byType(Focus))).any((f) => f.focusNode?.hasFocus ?? false),
        isTrue,
        reason: 'reaberto, o foco vai de novo à frase');
    expect(
        tester.widgetList<Focus>(find.ancestor(of: again, matching: find.byType(Focus))).any((f) => f.skipTraversal),
        isTrue,
        reason: 'a frase não é parada do Tab (WCAG 2.4.7)');
    await _close(tester, bloc);
  });

  testWidgets('T1: a sonda recusa (409 com o campo e-mail) — a etapa do e-mail volta com o que foi digitado', (tester) async {
    final (bloc, repo) = await _pumpList(tester);
    when(() => repo.probe('ana@x.com')).thenAnswer((_) async => const Left(Failure(
        message: 'Este e-mail já é usuário deste estabelecimento',
        statusCode: 409,
        code: 'USER_ALREADY_LINKED',
        fields: [FailureField(field: 'email', message: 'Este e-mail já é usuário deste estabelecimento')])));
    await _continueWith(tester, bloc, 'ana@x.com');
    expect(find.textContaining('Este e-mail já é usuário deste estabelecimento'), findsWidgets, reason: 'a recusa vai à ponte');
    expect(_fieldsShown(tester), {'forms.user.email'.tr(): false}, reason: 'segue na etapa do e-mail');
    expect(find.text('ana@x.com'), findsOneWidget);
    await _close(tester, bloc);
  });

  testWidgets('T1: continuar com e-mail novo abre nome, apelido e senha, com o foco no nome e o e-mail travado', (tester) async {
    final (bloc, repo) = await _pumpList(tester);
    when(() => repo.probe('nova@x.com')).thenAnswer((_) async => const Right(null));
    await _continueWith(tester, bloc, 'nova@x.com');

    expect(_fieldsShown(tester), {
      'forms.user.code'.tr(): true,
      'forms.user.name'.tr(): false,
      'forms.user.nick'.tr(): false,
      'forms.user.email'.tr(): true,
      'forms.user.password'.tr(): false,
    });
    expect(find.text('nova@x.com'), findsOneWidget);
    expect(find.text('forms.user.existingLogin'.tr()), findsNothing);
    final name = find.widgetWithText(SetesTextField, 'forms.user.name'.tr());
    expect(
        tester.widgetList<EditableText>(find.descendant(of: name, matching: find.byType(EditableText))).single.focusNode.hasFocus,
        isTrue,
        reason: 'o foco vai ao nome');
    await _close(tester, bloc);
  });

  testWidgets('T3: a lista mostra "Aguardando aceite" só no convite pendente, com o e-mail, sem nome nem código', (tester) async {
    final (bloc, _) = await _pumpList(tester, items: const [
      UserListItem(id: 5, email: 'ana@x.com', active: false, invite: 'pending'),
      UserListItem(id: 8, name: 'Bia', email: 'bia@x.com', active: false),
      UserListItem(id: 9, name: 'Caio', email: 'caio@x.com'),
    ]);
    expect(find.text('ana@x.com'), findsOneWidget, reason: 'o e-mail é o título da linha pendente');
    expect(find.text('forms.user.invitePending'.tr()), findsOneWidget);
    expect(find.text('5'), findsNothing, reason: 'o código da pessoa não aparece enquanto o convite está pendente');
    expect(find.text('bia@x.com · ${'forms.institution.inactive'.tr()}'), findsOneWidget);
    expect(find.text('caio@x.com · ${'forms.institution.active'.tr()}'), findsOneWidget);

    await tester.tap(find.text('ana@x.com'));
    await _settle(tester);
    expect(find.text('forms.user.existingLogin'.tr()), findsOneWidget, reason: 'abrir a pendente abre o ramo convidado');
    await _close(tester, bloc);
  });

  testWidgets('gate S1: o ramo convidado aberto da lista mostra o perfil do vínculo (o Super convida com admin, D-UC21)', (tester) async {
    final (bloc, _) = await _pumpList(tester, items: const [
      UserListItem(id: 5, email: 'ana@x.com', active: false, kind: 'admin', invite: 'pending'),
    ]);
    await tester.tap(find.text('ana@x.com'));
    await _settle(tester);
    expect(find.text('forms.user.existingLogin'.tr()), findsOneWidget);
    expect(find.text('${'forms.user.kind'.tr()}: ${'auth.profile.admin'.tr()}'), findsOneWidget);
    expect(find.text('${'forms.user.kind'.tr()}: ${'auth.profile.user'.tr()}'), findsNothing,
        reason: 'o perfil fixo "Usuário" mentia quando o convite era de admin');
    await _close(tester, bloc);
  });

  testWidgets('gate S1: sem o perfil na linha da lista, o ramo convidado não afirma perfil nenhum', (tester) async {
    final (bloc, _) = await _pumpList(tester, items: const [
      UserListItem(id: 5, email: 'ana@x.com', active: false, invite: 'pending'),
    ]);
    await tester.tap(find.text('ana@x.com'));
    await _settle(tester);
    expect(find.text('forms.user.existingLogin'.tr()), findsOneWidget);
    expect(find.textContaining('${'forms.user.kind'.tr()}:'), findsNothing);
    await _close(tester, bloc);
  });

  test('as chaves novas de forms.user existem em pt e en, não vazias', () {
    const keys = ['continue', 'emailStepInfo', 'existingLogin', 'accessFollowsEmail', 'inviteSaved', 'invitePending'];
    for (final lang in ['pt', 'en']) {
      final json = jsonDecode(File('assets/translations/$lang.json').readAsStringSync()) as Map<String, dynamic>;
      final user = (json['forms'] as Map<String, dynamic>)['user'] as Map<String, dynamic>;
      for (final key in keys) {
        expect(user[key], isA<String>().having((s) => s.trim(), 'texto', isNotEmpty), reason: '$lang: forms.user.$key');
      }
    }
  });
}
