import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:setes_validators/setes_validators.dart';
import 'package:setes_widgets/setes_widgets.dart';

import '../../../error/failure.dart';
import '../../../theme/setes_theme.dart';
import '../../domain/usecase/change_my_password_usecase.dart';
import '../../domain/usecase/request_my_password_code_usecase.dart';
import '../content/auth_feedback.dart';
import '../content/session_reset.dart';
import '../cubit/my_password_cubit.dart';

/// "Minha senha" do titular LOGADO (CONV.E1.P2; D-UC8/D-UC7), na casa (`/home/my-password`), no molde da página do tema: a senha
/// atual → o código que a auth-api manda ao e-mail de login → a senha nova. A troca derruba as sessões abertas, esta inclusive
/// (D-EA7): a página limpa a sessão, diz que a senha foi alterada e volta ao login.
///
/// Mensagens (Framework de Mensagens, R1/R3): pendência local e recusa da API = diálogo e, depois, o foco no campo dele com a marca
/// SÓ nele (o `validator` devolve a mensagem guardada até o campo mudar — molde da fábrica de formulário; o `SetesTextField` não tem
/// `errorText`). Falha técnica = diálogo com o código de suporte.
class MyPasswordPage extends StatefulWidget {
  const MyPasswordPage({super.key, this.cubit, this.onChanged});

  /// Para teste; nulo = montado com os usecases do módulo raiz e a limpeza da sessão.
  final MyPasswordCubit? cubit;

  /// Depois da senha alterada (e da mensagem). Nulo = vai ao login.
  final VoidCallback? onChanged;

  @override
  State<MyPasswordPage> createState() => _MyPasswordPageState();
}

class _MyPasswordPageState extends State<MyPasswordPage> {
  late final MyPasswordCubit _cubit;
  late final bool _ownsCubit;

  final _current = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  final _currentFocus = FocusNode();
  final _codeFocus = FocusNode();
  final _passwordFocus = FocusNode();
  final _confirmFocus = FocusNode();

  final _currentKey = GlobalKey<FormFieldState<String>>();
  final _codeKey = GlobalKey<FormFieldState<String>>();
  final _passwordKey = GlobalKey<FormFieldState<String>>();
  final _confirmKey = GlobalKey<FormFieldState<String>>();

  /// A marca de cada campo: a mensagem e o texto que o campo tinha quando ela nasceu (mudou o texto, a marca some).
  final _marks = <String, (String message, String text)>{};

  @override
  void initState() {
    super.initState();
    _ownsCubit = widget.cubit == null;
    _cubit = widget.cubit ??
        MyPasswordCubit(
          requestCode: Modular.get<RequestMyPasswordCodeUsecase>(),
          changePassword: Modular.get<ChangeMyPasswordUsecase>(),
          onPasswordChanged: resetSessionAfterPasswordChange,
        );
  }

  @override
  void dispose() {
    if (_ownsCubit) _cubit.close();
    for (final c in [_current, _code, _password, _confirm]) {
      c.dispose();
    }
    for (final f in [_currentFocus, _codeFocus, _passwordFocus, _confirmFocus]) {
      f.dispose();
    }
    super.dispose();
  }

  TextEditingController _controllerOf(String field) => switch (field) {
        'currentPassword' => _current,
        'code' => _code,
        'newPassword' => _password,
        _ => _confirm,
      };

  String? _markOf(String field, String? value) {
    final mark = _marks[field];
    return mark != null && mark.$2 == (value ?? '') ? mark.$1 : null;
  }

  /// Diálogo, depois o foco no campo e a marca só nele (R3).
  Future<void> _pend(String field, String message, {required FocusNode focus, required GlobalKey<FormFieldState<String>> key}) async {
    await showSetesMessage(
      context,
      kind: SetesMessageKind.validation,
      title: 'feedback.validationTitle'.tr(),
      message: message,
      okLabel: 'register.ok'.tr(),
    );
    if (!mounted) return;
    _marks[field] = (message, _controllerOf(field).text);
    key.currentState?.validate();
    focus.requestFocus();
  }

  Future<void> _sendCode() async {
    if (_current.text.isEmpty) {
      await _pend('currentPassword', 'forms.validation.required'.tr(), focus: _currentFocus, key: _currentKey);
      return;
    }
    await _cubit.sendCode(_current.text);
  }

  Future<void> _change() async {
    if (_code.text.trim().isEmpty) {
      await _pend('code', 'forms.validation.required'.tr(), focus: _codeFocus, key: _codeKey);
      return;
    }
    // D-EA5/D-EA16: a política única, sem o e-mail de login (o app não o tem na sessão): o trecho do e-mail e a "igual à atual" só a
    // API julga, e voltam no campo newPassword
    final problems = PasswordPolicy.problems(_password.text);
    if (problems.isNotEmpty) {
      await _pend('newPassword', PasswordPolicy.messageKey(problems.first).tr(), focus: _passwordFocus, key: _passwordKey);
      return;
    }
    if (_password.text != _confirm.text) {
      await _pend('confirmPassword', 'auth.passwordsDontMatch'.tr(), focus: _confirmFocus, key: _confirmKey);
      return;
    }
    await _cubit.change(_code.text.trim(), _password.text);
  }

  void _resend() {
    _current.clear();
    _code.clear();
    _marks.clear();
    _cubit.restart();
  }

  Future<void> _onState(BuildContext context, MyPasswordState state) async {
    if (state.step == MyPasswordStep.changed) {
      await showAuthSuccessFeedback(context, 'auth.myPassword.changed');
      (widget.onChanged ?? () => Modular.to.navigate('/login'))();
      return;
    }
    final failure = state.failure;
    if (failure == null) {
      // etapa nova sem erro: o foco no primeiro campo dela (UX-TEC-02/03)
      if (!state.sending) (state.step == MyPasswordStep.code ? _codeFocus : _currentFocus).requestFocus();
      return;
    }
    await _onFailure(failure, state.step);
  }

  /// Depois de um diálogo sem campo, o foco volta ao primeiro campo da etapa (o botão que o teclado acionou ficou desligado
  /// durante o envio e perdeu o foco — UX-TEC-02/04).
  Future<void> _dialogThenFocus(Failure failure, MyPasswordStep step) async {
    await showAuthFailureDialog(context, failure);
    if (mounted) (step == MyPasswordStep.code ? _codeFocus : _currentFocus).requestFocus();
  }

  Future<void> _onFailure(Failure failure, MyPasswordStep step) async {
    if (isTechnicalFailure(failure)) {
      await _dialogThenFocus(failure, step);
      return;
    }
    // o campo que a API apontou; sem campo, o da etapa (a recusa da senha atual é dela; o teto de códigos e o 400 de campo ausente
    // ficam no diálogo)
    for (final (field, focus, key) in [
      ('currentPassword', _currentFocus, _currentKey),
      ('code', _codeFocus, _codeKey),
      ('newPassword', _passwordFocus, _passwordKey),
    ]) {
      final message = failure.fieldMessage(field);
      if (message != null) {
        // o diálogo com o texto inteiro da API; a marca no campo, o texto do campo (mais curto)
        await showAuthFailureDialog(context, failure);
        if (!mounted) return;
        _marks[field] = (message.tr(), _controllerOf(field).text);
        key.currentState?.validate();
        focus.requestFocus();
        return;
      }
    }
    await _dialogThenFocus(failure, step);
  }

  Widget _field({
    required String field,
    required String label,
    required TextEditingController controller,
    required FocusNode focus,
    required GlobalKey<FormFieldState<String>> key,
    bool obscure = false,
    TextInputType? keyboard,
    TextInputAction action = TextInputAction.next,
    ValueChanged<String>? onSubmitted,
    bool autofocus = false,
    List<TextInputFormatter>? formatters,
  }) =>
      SetesTextField(
        fieldKey: key,
        label: label,
        controller: controller,
        focusNode: focus,
        obscureText: obscure,
        keyboardType: keyboard,
        textInputAction: action,
        autofocus: autofocus,
        inputFormatters: formatters,
        validator: (value) => _markOf(field, value),
        onChanged: (_) {
          if (_marks.remove(field) != null) key.currentState?.validate();
        },
        onSubmitted: onSubmitted,
      );

  List<Widget> _currentStep(MyPasswordState state) => [
        SetesText('auth.myPassword.codeInfo'.tr()),
        const SizedBox(height: 16),
        _field(
          field: 'currentPassword',
          label: 'auth.myPassword.currentPassword'.tr(),
          controller: _current,
          focus: _currentFocus,
          key: _currentKey,
          obscure: true,
          action: TextInputAction.done,
          onSubmitted: (_) => _sendCode(),
          autofocus: true,
        ),
        const SizedBox(height: 24),
        SetesButton(label: 'auth.sendCode'.tr(), loading: state.sending, onPressed: _sendCode),
      ];

  List<Widget> _codeStep(MyPasswordState state) => [
        SetesText('auth.myPassword.codeSent'.tr()),
        const SizedBox(height: 16),
        _field(
          field: 'code',
          label: 'auth.myPassword.code'.tr(),
          controller: _code,
          focus: _codeFocus,
          key: _codeKey,
          keyboard: TextInputType.number,
          // a auth-api gera sempre 6 dígitos (`auth.service.ts:976`) — UX-FRM-02
          formatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
        ),
        const SizedBox(height: 16),
        _field(
          field: 'newPassword',
          label: 'auth.newPassword'.tr(),
          controller: _password,
          focus: _passwordFocus,
          key: _passwordKey,
          obscure: true,
        ),
        const SizedBox(height: 4),
        // a regra fica à vista enquanto se digita (UX-NOM-02): o `hint` do campo some na primeira tecla
        SetesText(PasswordPolicy.hintKey.tr(), style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 16),
        _field(
          field: 'confirmPassword',
          label: 'auth.confirmPassword'.tr(),
          controller: _confirm,
          focus: _confirmFocus,
          key: _confirmKey,
          obscure: true,
          action: TextInputAction.done,
          onSubmitted: (_) => _change(),
        ),
        const SizedBox(height: 24),
        SetesButton(label: 'auth.changePassword'.tr(), loading: state.sending, onPressed: _change),
        const SizedBox(height: 8),
        SetesButton(
          label: 'auth.myPassword.resend'.tr(),
          kind: SetesButtonKind.text,
          onPressed: state.sending ? null : _resend,
        ),
      ];

  @override
  Widget build(BuildContext context) => BlocConsumer<MyPasswordCubit, MyPasswordState>(
        bloc: _cubit,
        listenWhen: (before, now) => before != now,
        listener: _onState,
        builder: (context, state) => SetesScaffold(
          appBarTitle: 'auth.myPassword.title'.tr(),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: ListView(
                padding: const EdgeInsets.all(SetesMetrics.padding),
                children: state.step == MyPasswordStep.currentPassword ? _currentStep(state) : _codeStep(state),
              ),
            ),
          ),
        ),
      );
}
