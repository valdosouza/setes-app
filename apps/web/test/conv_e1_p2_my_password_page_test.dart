// CONV.E1.P2 (mudança 3; D-UC8, D-EA5/D-EA16, D-EA7): a página "Minha senha" do titular logado. A etapa 1 pede só a senha atual,
// com o foco nela; campo vazio e senha fraca barram com diálogo e o foco de volta no campo (R3); senhas diferentes barram; a recusa
// da API vai ao campo que ela aponta (diálogo, depois o foco e a marca só nele); o teto de códigos abre diálogo; a etapa 2 recebe o
// foco no código; o sucesso mostra "Senha alterada…" e segue (o login); a 320 px nada transborda. E as chaves novas existem em pt e en.
// ⚠️ Campo focado = cursor piscando: nunca `pumpAndSettle` depois do foco (o teste trava); só `pump` com prazo.
import 'dart:convert';
import 'dart:io';

import 'package:core/core.dart';
import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:setes_widgets/setes_widgets.dart';

import 'support/home_shell_harness.dart' show loadPtTranslations;

class _Repo implements AuthRepository {
  Either<Failure, Unit> codeAnswer = const Right(unit);
  Either<Failure, Unit> changeAnswer = const Right(unit);
  final calls = <String>[];

  @override
  Future<Either<Failure, Unit>> requestMyPasswordCode(String currentPassword) async {
    calls.add('code $currentPassword');
    return codeAnswer;
  }

  @override
  Future<Either<Failure, Unit>> changeMyPassword(String code, String newPassword) async {
    calls.add('change $code $newPassword');
    return changeAnswer;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

late _Repo repo;
late int resets;
late int done;

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<MyPasswordCubit> _open(WidgetTester tester, {Size size = const Size(800, 900)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final cubit = MyPasswordCubit(
    requestCode: RequestMyPasswordCodeUsecase(repository: repo),
    changePassword: ChangeMyPasswordUsecase(repository: repo),
    onPasswordChanged: () async => resets++,
  );
  addTearDown(cubit.close);
  await tester.pumpWidget(MaterialApp(home: MyPasswordPage(cubit: cubit, onChanged: () => done++)));
  await _settle(tester);
  return cubit;
}

Finder _field(String label) => find.widgetWithText(TextFormField, label);

bool _focused(WidgetTester tester, String label) =>
    tester.widget<EditableText>(find.descendant(of: _field(label), matching: find.byType(EditableText))).focusNode.hasFocus;

/// Fecha o diálogo de pendência (o "OK" do apresentador).
Future<void> _ok(WidgetTester tester) async {
  await tester.tap(find.text('OK'));
  await _settle(tester);
}

Future<void> _toCodeStep(WidgetTester tester) async {
  await tester.enterText(_field('Senha atual'), 'Atual#Senha1');
  await tester.tap(find.text('Enviar código'));
  await _settle(tester);
}

void main() {
  setUpAll(loadPtTranslations);

  setUp(() {
    repo = _Repo();
    resets = 0;
    done = 0;
  });

  testWidgets('a etapa 1 mostra só a senha atual, com o foco nela; o envio leva à etapa 2 com o foco no código', (tester) async {
    await _open(tester);
    expect(find.text('Minha senha'), findsOneWidget, reason: 'o título da barra');
    expect(find.byType(TextFormField), findsOneWidget);
    expect(_focused(tester, 'Senha atual'), isTrue);
    expect(find.text('Vamos enviar um código para o seu e-mail de login.'), findsOneWidget);

    await _toCodeStep(tester);
    expect(repo.calls, ['code Atual#Senha1']);
    expect(find.text('Enviamos o código para o seu e-mail de login. Ele vale 15 minutos.'), findsOneWidget);
    expect(_field('Código recebido por e-mail'), findsOneWidget);
    expect(_focused(tester, 'Código recebido por e-mail'), isTrue);
    expect(find.text('Pedir outro código'), findsOneWidget);
  });

  testWidgets('senha atual vazia barra com diálogo e o foco de volta nela; nada vai à API', (tester) async {
    await _open(tester);
    await tester.tap(find.text('Enviar código'));
    await _settle(tester);
    expect(find.text('Campo obrigatório'), findsWidgets);
    await _ok(tester);
    expect(_focused(tester, 'Senha atual'), isTrue);
    expect(repo.calls, isEmpty);
  });

  testWidgets('a senha atual recusada pela API (422 no campo) vai ao campo: diálogo, foco e a marca só nele', (tester) async {
    repo.codeAnswer = const Left(Failure(
      message: 'Senha atual incorreta. Depois de várias tentativas a conta fica bloqueada por alguns minutos.',
      statusCode: 422,
      code: 'MY_PASSWORD_REFUSED',
      fields: [FailureField(field: 'currentPassword', message: 'Senha atual incorreta.')],
    ));
    await _open(tester);
    await tester.enterText(_field('Senha atual'), 'errada');
    await tester.tap(find.text('Enviar código'));
    await _settle(tester);
    expect(find.textContaining('Depois de várias tentativas'), findsOneWidget, reason: 'o diálogo com o texto inteiro da API');
    await _ok(tester);
    expect(_focused(tester, 'Senha atual'), isTrue);
    expect(find.text('Senha atual incorreta.'), findsOneWidget, reason: 'a marca no campo, com o texto do campo');
    expect(find.textContaining('Depois de várias tentativas'), findsNothing);
    expect(find.byType(TextFormField), findsOneWidget, reason: 'segue na etapa 1');
  });

  testWidgets('o teto de códigos (429 sem campo) abre diálogo com o texto da API e fica na etapa 1', (tester) async {
    repo.codeAnswer = const Left(Failure(
        message: 'Muitos códigos pedidos para esta conta — peça de novo mais tarde', statusCode: 429, code: 'MY_PASSWORD_CODE_CAPPED'));
    await _open(tester);
    await _toCodeStep(tester);
    expect(find.text('Muitos códigos pedidos para esta conta — peça de novo mais tarde'), findsOneWidget);
    await _ok(tester);
    expect(_field('Senha atual'), findsOneWidget);
    expect(_focused(tester, 'Senha atual'), isTrue, reason: 'o foco volta ao campo da etapa depois do diálogo sem campo');
  });

  testWidgets('o campo do código aceita só dígitos, até 6', (tester) async {
    await _open(tester);
    await _toCodeStep(tester);
    await tester.enterText(_field('Código recebido por e-mail'), '12a3b45678');
    expect(tester.widget<TextFormField>(_field('Código recebido por e-mail')).controller!.text, '123456');
  });

  testWidgets('na etapa 2: senha fraca e senhas diferentes barram com o foco no campo; nada vai à API', (tester) async {
    await _open(tester);
    await _toCodeStep(tester);
    await tester.enterText(_field('Código recebido por e-mail'), '123456');
    await tester.enterText(_field('Nova senha'), '123');
    await tester.tap(find.text('Alterar senha'));
    await _settle(tester);
    await _ok(tester);
    expect(_focused(tester, 'Nova senha'), isTrue);

    await tester.enterText(_field('Nova senha'), 'Nova#Senha9');
    await tester.enterText(_field('Confirmar nova senha'), 'Outra#Senha9');
    await tester.tap(find.text('Alterar senha'));
    await _settle(tester);
    expect(find.text('As senhas não conferem'), findsWidgets);
    await _ok(tester);
    expect(_focused(tester, 'Confirmar nova senha'), isTrue);
    expect(repo.calls, ['code Atual#Senha1']);
  });

  testWidgets('o código inválido (422 no campo code) vai ao campo código com o foco nele; a sessão não é limpa', (tester) async {
    repo.changeAnswer = const Left(Failure(
      message: 'Código inválido ou expirado',
      statusCode: 422,
      code: 'MY_PASSWORD_CODE_INVALID',
      fields: [FailureField(field: 'code', message: 'Código inválido ou expirado')],
    ));
    await _open(tester);
    await _toCodeStep(tester);
    await tester.enterText(_field('Código recebido por e-mail'), '000000');
    await tester.enterText(_field('Nova senha'), 'Nova#Senha9');
    await tester.enterText(_field('Confirmar nova senha'), 'Nova#Senha9');
    await tester.tap(find.text('Alterar senha'));
    await _settle(tester);
    await _ok(tester);
    expect(_focused(tester, 'Código recebido por e-mail'), isTrue);
    expect(find.text('Código inválido ou expirado'), findsOneWidget, reason: 'a marca no campo código');
    expect([resets, done], [0, 0]);
  });

  testWidgets('"Pedir outro código" volta à senha atual em branco e guarda a nova senha digitada', (tester) async {
    await _open(tester);
    await _toCodeStep(tester);
    await tester.enterText(_field('Nova senha'), 'Nova#Senha9');
    await tester.tap(find.text('Pedir outro código'));
    await _settle(tester);
    expect(tester.widget<TextFormField>(_field('Senha atual')).controller!.text, isEmpty);
    expect(_focused(tester, 'Senha atual'), isTrue);
    await _toCodeStep(tester);
    expect(tester.widget<TextFormField>(_field('Nova senha')).controller!.text, 'Nova#Senha9');
  });

  testWidgets('a troca certa limpa a sessão uma vez, mostra "Senha alterada…" e segue para o login', (tester) async {
    await _open(tester);
    await _toCodeStep(tester);
    await tester.enterText(_field('Código recebido por e-mail'), '123456');
    await tester.enterText(_field('Nova senha'), 'Nova#Senha9');
    await tester.enterText(_field('Confirmar nova senha'), 'Nova#Senha9');
    await tester.tap(find.text('Alterar senha'));
    await _settle(tester);
    expect(repo.calls.last, 'change 123456 Nova#Senha9');
    expect(find.text('Senha alterada. Entre de novo com a nova senha.'), findsOneWidget);
    expect([resets, done], [1, 1]);
  });

  testWidgets('a 320 px as duas etapas cabem sem transbordar', (tester) async {
    await _open(tester, size: const Size(320, 640));
    expect(tester.takeException(), isNull);
    await _toCodeStep(tester);
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(SetesButton).first).width, lessThanOrEqualTo(320));
  });

  test('as chaves novas da "Minha senha" e o nome do menu existem em pt e en', () {
    for (final lang in ['pt', 'en']) {
      final json = jsonDecode(File('assets/translations/$lang.json').readAsStringSync()) as Map<String, dynamic>;
      final mine = (json['auth'] as Map<String, dynamic>)['myPassword'] as Map<String, dynamic>;
      expect(mine.keys.toSet(), {'title', 'currentPassword', 'codeInfo', 'codeSent', 'code', 'resend', 'changed'}, reason: lang);
      expect(mine.values.every((v) => v is String && v.isNotEmpty), isTrue, reason: lang);
      expect((json['home'] as Map<String, dynamic>)['userMenu'], isA<String>(), reason: lang);
    }
  });
}
