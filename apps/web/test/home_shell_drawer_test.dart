// Shell da casa no celular — bug visto no passeio de 2026-10-17 (na produção também; onda D da densidade, `prompt_densidade_layout_web.md`
// §5): a 375 px o ☰ do menu não aparecia — logo + nome do usuário + idioma + tema somavam ~360 px, a barra alinhava as ações à
// direita POR CIMA do ☰ e o menu ficava sem acesso. D-DL6: a barra estreita leva só ☰ + logomarca + o botão do usuário com o ícone
// (nome, idioma, tema e Sair dentro do menu dele). O teste usa o `UserBadge` REAL com um nome longo e uma logomarca LARGA (o pior
// caso de cliente) e prova: o ☰ está na tela, nada o cobre e o toque nele abre a gaveta. Com as ações antigas (~360 px) o toque no
// ☰ cai nas ações e a gaveta não abre (conferido).
import 'package:core/core.dart';
import 'package:dartz/dartz.dart' show Left, Right;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:setes_widgets/setes_widgets.dart';

import 'support/home_shell_harness.dart';

class _AuthRepo extends Mock implements AuthRepository {}

class _AccessRepo extends Mock implements AccessRepository {}

/// O veredito da auth-api com o [profile] dado (AUTH.E3.P2: o perfil do selo vem da `/v1/access`).
GetAccessUsecase _access(String profile) {
  final repo = _AccessRepo();
  when(repo.getAccess).thenAnswer((_) async => Right(SessionAccess(
        profile: profile,
        vendor: false,
        isSuper: profile == 'super',
        isAdmin: profile != 'user',
        interfaces: const [],
      )));
  return GetAccessUsecase(repository: repo);
}

GetMeUsecase _me() {
  final auth = _AuthRepo();
  when(auth.getMe).thenAnswer((_) async => const Right(SessionUser(
        userId: 1,
        name: 'GESTAO COMPUTACIONAL LTDA ADMINISTRADOR DO SISTEMA',
        institutionId: 1,
        institutionName: 'Setes',
      )));
  return GetMeUsecase(repository: auth);
}

void main() {
  setUpAll(loadPtTranslations);

  testWidgets('a 375 px o ☰ aparece, nada o cobre e o toque abre a gaveta com os módulos', (tester) async {
    final bloc = buildMenuBloc();
    await bootShell(
      tester,
      size: const Size(375, 812),
      shell: () => testShell(
        bloc,
        logo: testLogo(160), // logomarca larga (4:1)
        barAccount: UserBadge(compact: true, usecase: _me(), accessUsecase: _access('admin')),
      ),
    );

    final menu = find.byIcon(Icons.menu);
    expect(menu, findsOneWidget, reason: 'o ☰ está na barra');
    final menuRect = tester.getRect(menu);

    // O toque no CENTRO do ☰ chega nele (nada da barra o cobre) e abre a gaveta.
    await tester.tapAt(menuRect.center);
    await settleShell(tester);
    expect(find.byType(Drawer), findsOneWidget, reason: 'o toque no ☰ abre a gaveta — nada da barra o cobre');
    expect(find.text('Cadastros'), findsOneWidget, reason: 'com os módulos');
    expect(formBuilds, 1, reason: 'abrir a gaveta não recria a tela aberta');

    // Barra enxuta (D-DL6): o botão do usuário fica longe do ☰ e o nome mora dentro do menu dele.
    expect(tester.getRect(find.byType(UserBadge)).overlaps(menuRect), isFalse);
    expect(find.text('GESTAO COMPUTACIONAL LTDA ADMINISTRADOR DO SISTEMA'), findsNothing,
        reason: 'no celular o nome mora dentro do menu do usuário, não na barra');

    await tearDownShell(tester, bloc);
  });

  // AUTH.E3.P2: o subtítulo do menu do selo é a institution do `/api/core/me` e o perfil da `/v1/access` (não mais o `role` do `/me`).
  // Com o veredito indisponível, o selo aparece sem o perfil.
  for (final (label, access, subtitle) in [
    ('admin', _access('admin'), 'Setes · Administrador'),
    ('veredito indisponível', null, 'Setes'),
  ]) {
    testWidgets('o menu do selo mostra a institution e o perfil da /v1/access ($label)', (tester) async {
      final failing = _AccessRepo();
      when(failing.getAccess).thenAnswer((_) async => const Left(Failure(message: 'indisponível', statusCode: 503, code: 'SESSION_UNAVAILABLE')));
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: UserBadge(
            compact: true,
            usecase: _me(),
            accessUsecase: access ?? GetAccessUsecase(repository: failing),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(UserBadge));
      await tester.pumpAndSettle();
      expect(find.text(subtitle), findsOneWidget);
      expect(find.textContaining('Administrador'), label == 'admin' ? findsOneWidget : findsNothing,
          reason: 'o perfil aparece só quando o veredito chega');
    });
  }
  // CONV.E1.P2 (D-UC8): o menu do selo tem "Minha senha" logo antes do "Sair", nos DOIS modos (barra do celular e pé do menu lateral),
  // separado da identificação por um divisor, e o toque abre a página; sem o nome, o botão se chama "Menu do usuário", não "Sair".
  for (final compact in [true, false]) {
    testWidgets('o menu do selo tem "Minha senha" antes do "Sair" e o toque a abre (compact: $compact)', (tester) async {
      var opened = 0;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: UserBadge(compact: compact, usecase: _me(), accessUsecase: _access('admin'), onMyPassword: () => opened++),
        ),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(UserBadge));
      await tester.pumpAndSettle();
      final mine = find.text('Minha senha');
      final logout = find.text('Sair');
      expect([mine, logout], [findsOneWidget, findsOneWidget]);
      expect(tester.getTopLeft(mine).dy, lessThan(tester.getTopLeft(logout).dy), reason: '"Minha senha" vem antes do "Sair"');
      final divider = find.byType(SetesPopupMenuDivider);
      expect(divider, findsWidgets);
      expect(tester.getTopLeft(divider.last).dy, lessThan(tester.getTopLeft(mine).dy), reason: 'o divisor antes das ações da conta');
      await tester.tap(mine);
      await tester.pumpAndSettle();
      expect(opened, 1);
    });
  }

  testWidgets('sem o nome do usuário, o botão do selo se chama "Menu do usuário" (nunca "Sair")', (tester) async {
    final auth = _AuthRepo();
    when(auth.getMe).thenAnswer((_) async => const Left(Failure(message: 'indisponível', statusCode: 503)));
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: UserBadge(compact: true, usecase: GetMeUsecase(repository: auth), accessUsecase: _access('admin'))),
    ));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Menu do usuário'), findsOneWidget);
    expect(find.byTooltip('Sair'), findsNothing);
  });
}
