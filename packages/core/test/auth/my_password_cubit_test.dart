// CONV.E1.P2 (mudança 2; D-UC8, D-EA7): o cubit da "Minha senha" — a senha atual leva à etapa do código; a recusa fica na etapa em que
// a pessoa estava; a troca certa limpa a sessão UMA vez e passa a "trocada"; "pedir outro código" volta à senha atual. E a limpeza da
// sessão no molde do ouvinte de expiração: o token desta aba cai, a sessão salva só some se for a desta aba, o tema volta ao padrão e
// o "Manter conectado" fica como estava. Dublês à mão (o core não tem mocktail).

import 'package:core/core.dart';
import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

void main() {
  late _Repo repo;
  late int resets;
  late MyPasswordCubit cubit;

  setUp(() {
    repo = _Repo();
    resets = 0;
    cubit = MyPasswordCubit(
      requestCode: RequestMyPasswordCodeUsecase(repository: repo),
      changePassword: ChangeMyPasswordUsecase(repository: repo),
      onPasswordChanged: () async => resets++,
    );
  });

  tearDown(() => cubit.close());

  test('a senha atual certa leva à etapa do código; a troca certa limpa a sessão uma vez e passa a "trocada"', () async {
    expect(cubit.state.step, MyPasswordStep.currentPassword);
    await cubit.sendCode('Atual#Senha1');
    expect([cubit.state.step, cubit.state.sending, cubit.state.failure], [MyPasswordStep.code, false, null]);
    await cubit.change('123456', 'Nova#Senha9');
    expect([cubit.state.step, resets], [MyPasswordStep.changed, 1]);
    expect(repo.calls, ['code Atual#Senha1', 'change 123456 Nova#Senha9']);
  });

  test('a senha atual recusada fica na etapa 1 com o erro, e nada é limpo', () async {
    repo.codeAnswer = const Left(Failure(message: 'Senha atual incorreta.', statusCode: 422, code: 'MY_PASSWORD_REFUSED'));
    await cubit.sendCode('errada');
    expect([cubit.state.step, cubit.state.failure?.code, resets], [MyPasswordStep.currentPassword, 'MY_PASSWORD_REFUSED', 0]);
  });

  test('o código inválido fica na etapa 2 com o erro, e a sessão NÃO é limpa', () async {
    await cubit.sendCode('Atual#Senha1');
    repo.changeAnswer = const Left(Failure(message: 'Código inválido ou expirado', statusCode: 422, code: 'MY_PASSWORD_CODE_INVALID'));
    await cubit.change('000000', 'Nova#Senha9');
    expect([cubit.state.step, cubit.state.failure?.code, resets], [MyPasswordStep.code, 'MY_PASSWORD_CODE_INVALID', 0]);
  });

  test('"pedir outro código" volta à etapa 1 sem erro; o segundo toque durante o envio é ignorado', () async {
    await cubit.sendCode('Atual#Senha1');
    cubit.restart();
    expect([cubit.state.step, cubit.state.failure], [MyPasswordStep.currentPassword, null]);
    final first = cubit.sendCode('Atual#Senha1');
    expect(cubit.state.sending, isTrue);
    await cubit.sendCode('outra');
    await first;
    expect(repo.calls, ['code Atual#Senha1', 'code Atual#Senha1']);
  });

  group('resetSessionAfterPasswordChange', () {
    test('o token desta aba cai, a sessão salva desta aba some, o tema volta e o "Manter conectado" fica', () async {
      SharedPreferences.setMockInitialValues({'session_token': 'ESTA', 'keep_connected': true});
      final session = ProductToken()..value = 'ESTA';
      var themeResets = 0;
      await resetSessionAfterPasswordChange(session: session, prefs: LocalPrefs(), resetTheme: () => themeResets++);
      expect([session.value, await LocalPrefs().getSessionToken(), themeResets, await LocalPrefs().getKeepConnected()],
          [null, null, 1, true]);
    });

    test('a sessão salva de OUTRA aba (que entrou depois) não é apagada', () async {
      SharedPreferences.setMockInitialValues({'session_token': 'OUTRA'});
      final session = ProductToken()..value = 'ESTA';
      await resetSessionAfterPasswordChange(session: session, prefs: LocalPrefs(), resetTheme: () {});
      expect([session.value, await LocalPrefs().getSessionToken()], [null, 'OUTRA']);
    });
  });
}
