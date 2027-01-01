import 'package:core/core.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:setes_validators/setes_validators.dart';
import 'package:setes_widgets/setes_widgets.dart';

import '../../../../shared/feedback/feedback.dart';
import '../../../../shared/feedback/form_pendency.dart';
import '../../../../shared/users/datasource/user_datasource.dart';
import '../../../../shared/users/entity/user_entity.dart';
import '../../../../shared/users/user_admission.dart';

/// Perfis oferecidos na criação pelo Super via aba (workflow 2026-07-12:
/// o objetivo é liberar o PRIMEIRO admin do cliente). 'super' fica fora —
/// é exclusivo da institution 1 e gerenciado pela tela de Usuários.
const _kinds = ['admin', 'user'];

/// Aba "Usuários" do cadastro de Estabelecimento (workflow do Valdo
/// 2026-07-12): com muitos institutions, selecionar o certo pela tela de
/// Usuários é difícil — aqui o sistema JÁ SABE o institution: a lista vem
/// filtrada e o botão + chama o cadastro de usuário com o vínculo
/// implícito (institutionId+kind). Desde o AUTH.E3.P3 criar e editar vão às
/// duas APIs na ordem da D-AU25, pela [UserAdmission]; é por aqui que o
/// Super cria usuário (P-AUTH-10, D-AU34).
///
/// Aba AUTÔNOMA (padrão da aba Interfaces): shared/users datasource, fora
/// do draft do bloc. Só na edição (o institution precisa existir).
class InstitutionUsersTab extends StatefulWidget {
  const InstitutionUsersTab({
    required this.institutionId,
    required this.datasource,
    required this.admission,
    super.key,
  });

  /// null = inclusão (aba orienta salvar o estabelecimento primeiro).
  final int? institutionId;
  /// Lista, leitura e vínculos: auth-api (AUTH.E3.P1).
  final UserDatasource datasource;
  /// Criar e editar nas duas APIs, na ordem da D-AU25 (AUTH.E3.P3).
  final UserAdmission admission;

  @override
  State<InstitutionUsersTab> createState() => _InstitutionUsersTabState();
}

class _InstitutionUsersTabState extends State<InstitutionUsersTab> {
  List<UserListItem> _users = [];
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    if (widget.institutionId != null) _load();
  }

  /// Falhas SEMPRE via ponte (Framework de Mensagens, R1/R7) — a aba nunca
  /// chama ScaffoldMessenger/AlertDialog direto.
  void _fail(Failure failure) {
    if (!mounted) return;
    showFailureFeedback(context, failure);
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      // Lista de apoio NÃO pagina (D6), mas o envelope agora traz pageSize
      // default 25 — pageSize=100 mantém o alcance da aba.
      final paged = await widget.datasource
          .getList(const ListRequest(pageSize: 100),
              institutionId: widget.institutionId);
      if (mounted) setState(() => _users = paged.items);
    } on Failure catch (failure) {
      _fail(failure);
    } catch (_) {
      _fail(const Failure(message: 'register.error'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Botão + : cadastro de usuário com o institution IMPLÍCITO.
  Future<void> _addUser() async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _UserDialog(
        institutionId: widget.institutionId!,
        datasource: widget.datasource,
        admission: widget.admission,
      ),
    );
    if (saved == true && mounted) {
      await showSuccessFeedback(context, 'register.saved');
      await _load();
    }
  }

  /// Clique na linha: edição básica (nome/apelido/email/senha/ativo/perfil).
  Future<void> _editUser(UserListItem item) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _UserDialog(
        institutionId: widget.institutionId!,
        datasource: widget.datasource,
        admission: widget.admission,
        editingId: item.id,
        initialKind: item.kind,
      ),
    );
    if (saved == true && mounted) {
      await showSuccessFeedback(context, 'register.saved');
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.institutionId == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: SetesText('forms.institution.usersSaveFirst'.tr()),
        ),
      );
    }
    if (_loading) return const SetesCircularProgressIndicator();

    return SetesScaffold(
      floatingActionButton: SetesFloatingActionButton(
        heroTag: 'institution_user_add',
        onPressed: _addUser,
        icon: Icons.add,
      ),
      body: _users.isEmpty
          ? Center(child: SetesText('register.emptyList'.tr()))
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: _users.length,
              separatorBuilder: (_, __) => const SetesDivider(height: 1),
              itemBuilder: (context, index) {
                final user = _users[index];
                return SetesListTile(
                  leading: SetesRowCode('${user.id}',
                      widest: SetesRowCode.widestOf(
                          _users.map((other) => '${other.id}'))),
                  title: SetesText(user.name ?? ''),
                  subtitle: SetesText([
                    user.email ?? '',
                    // Perfil do vínculo com ESTE institution (kind)
                    '${'forms.user.kind'.tr()}: ${user.kind ?? '-'}',
                    user.active
                        ? 'forms.institution.active'.tr()
                        : 'forms.institution.inactive'.tr(),
                  ].join(' · ')),
                  onTap: () => _editUser(user),
                );
              },
            ),
    );
  }
}

/// Dialog do cadastro de usuário chamado pela aba — o institution já é
/// conhecido: a inclusão admite nas duas APIs com institutionId+kind (D-AU25;
/// se parar depois de criada a pessoa, o dialog fica com o ator e salvar de
/// novo conclui — P-AUTH-11); a edição carrega o completo, grava a pessoa e o
/// acesso (senha vazia mantém) e, se o PERFIL mudou, sincroniza o vínculo
/// deste institution (a aba é do Super — setInstitutions preserva os demais
/// vínculos do usuário).
/// Perfil 'super' não é editável aqui (exclusivo da tela de Usuários).
class _UserDialog extends StatefulWidget {
  const _UserDialog({
    required this.institutionId,
    required this.datasource,
    required this.admission,
    this.editingId,
    this.initialKind,
  });

  final int institutionId;
  final UserDatasource datasource;
  final UserAdmission admission;
  final int? editingId;

  /// Perfil atual do vínculo (edição) — null na inclusão.
  final String? initialKind;

  @override
  State<_UserDialog> createState() => _UserDialogState();
}

class _UserDialogState extends State<_UserDialog> {
  final _name  = TextEditingController();
  final _nick  = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _nameFocus = FocusNode();
  final _nickFocus = FocusNode();
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();
  final _nameKey = GlobalKey<FormFieldState<String>>();
  final _nickKey = GlobalKey<FormFieldState<String>>();
  final _emailKey = GlobalKey<FormFieldState<String>>();
  final _passwordKey = GlobalKey<FormFieldState<String>>();
  late String _kind;
  bool _active = true;
  bool _loading = false;
  bool _saving = false;
  bool _hasCredential = false;

  /// P-AUTH-11 (AUTH.E3.P3): a pessoa já criada no setes-api sem o acesso — o próximo salvar faz só a 2ª chamada da auth-api, e
  /// nome, apelido e e-mail travam (a pessoa já está gravada).
  int? _pendingActorId;

  bool get _creating => widget.editingId == null;
  bool get _pending => _pendingActorId != null;

  /// D-PV48 (2026-10-27): a senha se define UMA vez — na criação da credencial (inclusão, ou a 1ª senha de conta vinda do
  /// sincronizador sem senha — A-PV23). Depois, só o titular troca, pelo "Esqueci minha senha": o campo some.
  bool get _passwordEditable => _creating || !_hasCredential;

  /// 'super' não se edita pela aba — dropdown escondido nesse caso.
  bool get _kindEditable => _creating || _kinds.contains(widget.initialKind);

  @override
  void initState() {
    super.initState();
    // Inclusão: objetivo da aba é liberar o primeiro admin do cliente.
    _kind = _creating ? 'admin' : (widget.initialKind ?? 'user');
    if (!_creating) _loadUser();
  }

  Future<void> _loadUser() async {
    setState(() => _loading = true);
    try {
      final user = await widget.datasource.get(widget.editingId!, institutionId: widget.institutionId);
      if (mounted) {
        setState(() {
          _name.text  = user.nameCompany;
          _nick.text  = user.nickTrade;
          _email.text = user.email;
          _active     = user.active ?? true;
          _hasCredential = user.hasCredential;
        });
      }
    } on Failure catch (failure) {
      if (mounted) {
        await showFailureFeedback(context, failure);
        if (mounted) Navigator.of(context).pop(false);
      }
    } catch (_) {
      if (mounted) Navigator.of(context).pop(false);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _nick.dispose();
    _email.dispose();
    _password.dispose();
    for (final node in [_nameFocus, _nickFocus, _emailFocus, _passwordFocus]) {
      node.dispose();
    }
    super.dispose();
  }

  /// Campos NA ORDEM da tela (R3) — uma pendência por vez via ponte:
  /// dialog → foco/marca SÓ no campo apontado; nunca o dialog inteiro
  /// vermelho.
  List<PendencyField> get _pendencyFields => [
        PendencyField(
          name: 'name',
          focusNode: _nameFocus,
          fieldKey: _nameKey,
          validate: () => _tr(SetesValidators.required())(_name.text),
        ),
        PendencyField(
          name: 'nick',
          focusNode: _nickFocus,
          fieldKey: _nickKey,
          validate: () => _tr(SetesValidators.required())(_nick.text),
        ),
        PendencyField(
          name: 'email',
          focusNode: _emailFocus,
          fieldKey: _emailKey,
          validate: () => _tr(SetesValidators.compose([
            SetesValidators.required(),
            SetesValidators.email(),
          ]))(_email.text),
        ),
        if (_passwordEditable)
          PendencyField(
            name: 'password',
            focusNode: _passwordFocus,
            fieldKey: _passwordKey,
            // a 1ª senha da conta sem credencial é OPCIONAL na edição (gate adversarial da costura A1) — obrigatória só na inclusão
            validate: () => _tr(SetesValidators.compose([
              if (_creating) SetesValidators.required(),
              SetesValidators.password(loginEmail: () => _email.text),   // D-EA5/D-EA16
            ]))(_password.text),
          ),
      ];

  Future<void> _save() async {
    if (!await ensureNoPendency(context, _pendencyFields)) return;
    if (!mounted) return;
    setState(() => _saving = true);
    try {
      final user = UserEntity(
        id:          widget.editingId,
        nameCompany: _name.text.trim(),
        nickTrade:   _nick.text.trim(),
        email:       _email.text.trim(),
        // campo só de espaços = sem senha (como a fábrica de formulários faz com trim — gate adversarial do delta, L6)
        password:    _passwordEditable && _password.text.trim().isNotEmpty ? _password.text : null,
        // P-AUTH-12: na inclusão não há "ativo" — o usuário nasce ativo
        active:      _creating ? null : _active,
      );
      if (_creating) {
        // D-AU25: a auth-api, a pessoa no setes-api e o acesso na auth-api — ou só o acesso, com o ator pendente (P-AUTH-11)
        await widget.admission.admit(user,
            institutionId: widget.institutionId, kind: _kind, actorId: _pendingActorId);
      } else {
        // D-UC2: o "ativo" vai ao VÍNCULO com ESTE estabelecimento (o super informa o alvo); a pessoa antes, no setes-api
        await widget.admission.edit(user, institutionId: widget.institutionId);
        // Perfil mudou → sincroniza SÓ o vínculo deste institution,
        // preservando os demais (a aba é do Super — endpoint de vínculos).
        if (_kindEditable && _kind != widget.initialKind) {
          final grants =
              await widget.datasource.getInstitutions(widget.editingId!);
          await widget.datasource.setInstitutions(widget.editingId!, [
            for (final g in grants)
              if (g.granted)
                (
                  institutionId: g.institutionId,
                  kind: g.institutionId == widget.institutionId
                      ? _kind
                      : (g.kind ?? 'user'),
                ),
          ]);
        }
      }
      if (mounted) Navigator.of(context).pop(true);
    } on Failure catch (failure) {
      if (mounted) {
        setState(() {
          _saving = false;
          if (failure is AdmissionFailure) _pendingActorId = failure.actorId;
        });
        // P-AUTH-11: parou depois de criada a pessoa — o código dela vai à frente da mensagem (antes do ramo do fields)
        final notice = admissionNotice(failure);
        if (notice != null) {
          await showFailureFeedback(context, failure, about: notice);
        } else {
          // Falha via ponte, ancorando o fields[] do servidor no campo do
          // dialog quando a API apontar (ex.: e-mail já cadastrado).
          await showServerFieldFeedback(context, failure, _pendencyFields);
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        await showFailureFeedback(
            context, const Failure(message: 'register.error'));
      }
    }
  }

  String? Function(String?) _tr(String? Function(String?) validator) =>
      (value) => validator(value)?.tr();

  @override
  Widget build(BuildContext context) => SetesAlertDialog(
        title: SetesText('forms.institution.userDialogTitle'.tr()),
        content: SizedBox(
          width: 460,
          child: _loading
              ? const SetesCircularProgressIndicator()
              : Form(
                  // Scroll: garante o campo Perfil visível em janela baixa.
                  child: SingleChildScrollView(
                      child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SetesTextField(
                        label: 'forms.user.name'.tr(),
                        controller: _name,
                        focusNode: _nameFocus,
                        fieldKey: _nameKey,
                        autofocus: true,
                        readOnly: _pending,
                        validator: _tr(SetesValidators.required()),
                      ),
                      const SizedBox(height: 16),
                      SetesTextField(
                        label: 'forms.user.nick'.tr(),
                        controller: _nick,
                        focusNode: _nickFocus,
                        fieldKey: _nickKey,
                        readOnly: _pending,
                        validator: _tr(SetesValidators.required()),
                      ),
                      const SizedBox(height: 16),
                      // D-PV19/D-UC1: o e-mail de login é imutável — só na inclusão
                      SetesTextField(
                        label: 'forms.user.email'.tr(),
                        controller: _email,
                        focusNode: _emailFocus,
                        fieldKey: _emailKey,
                        readOnly: !_creating || _pending,
                        keyboardType: TextInputType.emailAddress,
                        validator: _tr(SetesValidators.compose([
                          SetesValidators.required(),
                          SetesValidators.email(),
                        ])),
                      ),
                      const SizedBox(height: 16),
                      if (_passwordEditable)
                        SetesTextField(
                          label: 'forms.user.password'.tr(),
                          hint: PasswordPolicy.hintKey.tr(),   // D-EA5: a regra no campo
                          controller: _password,
                          focusNode: _passwordFocus,
                          fieldKey: _passwordKey,
                          obscureText: true,
                          validator: _tr(SetesValidators.compose([
                            SetesValidators.required(),
                            SetesValidators.password(loginEmail: () => _email.text),   // D-EA5/D-EA16
                          ])),
                        )
                      else
                        SetesText('forms.user.passwordOwnerOnly'.tr()),
                      const SizedBox(height: 8),
                      // Perfil do vínculo com ESTE institution: editável na
                      // inclusão E na edição; 'super' fica de fora da aba
                      // (exclusivo da tela de Usuários do módulo Super).
                      if (_kindEditable)
                        SetesDropdown<String>(
                          label: 'forms.user.kind'.tr(),
                          value: _kinds.contains(_kind) ? _kind : 'user',
                          items: _kinds,
                          onChanged: (kind) =>
                              setState(() => _kind = kind ?? 'admin'),
                        )
                      else
                        Padding(
                          padding: const EdgeInsets.all(8),
                          child: SetesText(
                              '${'forms.user.kind'.tr()}: ${widget.initialKind ?? '-'}'),
                        ),
                      // P-AUTH-12 (AUTH.E3.P3): o "ativo" só na edição — o usuário nasce ativo
                      if (!_creating)
                        SetesCheckbox(
                          label: 'forms.user.active'.tr(),
                          value: _active,
                          onChanged: (checked) =>
                              setState(() => _active = checked ?? true),
                        ),
                    ],
                  ),
                ),
              ),
        ),
        actions: [
          SetesButton(
            label: 'register.cancel'.tr(),
            kind: SetesButtonKind.text,
            onPressed: _saving ? () {} : () => Navigator.of(context).pop(false),
          ),
          SetesButton(
            label: 'register.save'.tr(),
            kind: SetesButtonKind.text,
            onPressed: _saving ? () {} : _save,
          ),
        ],
      );
}
