import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../error/failure.dart';
import '../../domain/usecase/change_my_password_usecase.dart';
import '../../domain/usecase/request_my_password_code_usecase.dart';

/// As etapas da "Minha senha" (CONV.E1.P2; D-UC8): a senha atual, depois o código e a senha nova; por fim, trocada.
enum MyPasswordStep { currentPassword, code, changed }

/// O estado da tela. Nenhuma senha mora aqui: os campos ficam nos controladores da página (o estado não guarda segredo).
class MyPasswordState extends Equatable {
  const MyPasswordState({this.step = MyPasswordStep.currentPassword, this.sending = false, this.failure});

  final MyPasswordStep step;

  /// Uma chamada em andamento (o botão gira e não aceita o segundo toque — UX-EST-03).
  final bool sending;

  /// A última recusa (da API ou técnica), na etapa em que a pessoa estava; nula depois de um novo envio.
  final Failure? failure;

  @override
  List<Object?> get props => [step, sending, failure];
}

/// "Minha senha" do titular logado. Fora do `AuthBloc`, que é do login (singleton do `AuthModule`). O [onPasswordChanged] limpa a
/// sessão depois da troca (a auth-api já a derrubou, D-EA7); recebido pelo construtor para o teste usar dublês.
class MyPasswordCubit extends Cubit<MyPasswordState> {
  MyPasswordCubit({required this.requestCode, required this.changePassword, required this.onPasswordChanged})
      : super(const MyPasswordState());

  final RequestMyPasswordCodeUsecase requestCode;
  final ChangeMyPasswordUsecase changePassword;
  final Future<void> Function() onPasswordChanged;

  /// Etapa 1: a senha atual → o código vai ao e-mail de login. Recusa (senha errada — D-UC18 —, teto de códigos) fica na etapa 1.
  Future<void> sendCode(String currentPassword) async {
    if (state.sending) return;
    emit(MyPasswordState(step: state.step, sending: true));
    final result = await requestCode(currentPassword);
    if (isClosed) return;
    result.fold(
      (failure) => emit(MyPasswordState(step: MyPasswordStep.currentPassword, failure: failure)),
      (_) => emit(const MyPasswordState(step: MyPasswordStep.code)),
    );
  }

  /// Etapa 2: o código e a senha nova. Trocada → limpa a sessão e passa a [MyPasswordStep.changed]; recusa fica na etapa 2.
  Future<void> change(String code, String newPassword) async {
    if (state.sending) return;
    emit(MyPasswordState(step: state.step, sending: true));
    final result = await changePassword(code, newPassword);
    if (isClosed) return;
    await result.fold(
      (failure) async => emit(MyPasswordState(step: MyPasswordStep.code, failure: failure)),
      (_) async {
        await onPasswordChanged();
        if (!isClosed) emit(const MyPasswordState(step: MyPasswordStep.changed));
      },
    );
  }

  /// "Pedir outro código": volta à etapa 1 (a senha atual de novo — exceção de segurança do WCAG 3.3.7).
  void restart() {
    if (state.sending) return;
    emit(const MyPasswordState());
  }
}
