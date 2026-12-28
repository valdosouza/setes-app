import 'package:core/core.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:setes_validators/setes_validators.dart';
import 'package:setes_widgets/setes_widgets.dart';

import '../../../../shared/feedback/feedback.dart';
import '../../../../shared/field_config/field_config_loader.dart';
import '../../../../shared/register/field_config_merge.dart';
import '../../../../shared/register/register_form_page.dart';
import '../../../../shared/register/register_search_page.dart';
import '../../../../shared/search/search_criteria_datasource.dart';
import '../../../../shared/search/search_criterion.dart';
import '../../../../shared/users/datasource/user_datasource.dart';
import '../../../../shared/users/entity/user_entity.dart';
import '../../../../shared/users/user_admission.dart';
import '../bloc/user_bloc.dart';
import '../widget/user_institutions_section.dart';
import '../widget/user_privileges_section.dart';

/// Tela de Usuários — interface 'users' (1 interface = 1 módulo,
/// ARQUITETURA_MODULOS.md). Grava a cadeia do LOGIN (análise do módulo
/// auth 2026-07-12): tb_entity + tb_user (senha MD5 no backend) +
/// tb_mailing grupo 2 (email de login).
///
/// INDEPENDENTE de contexto (workflow do Valdo 2026-07-12): serve o SUPER
/// (módulo Super — seção Estabelecimentos gerencia vínculos de qualquer
/// institution) e o ADMIN do cliente (módulo Sistema — o institution é
/// implícito: a API força o vínculo/escopo pela institution do JWT, então
/// a seção de Estabelecimentos nem aparece).
///
/// Código gerado pelo backend (MAX+1 da tb_entity — herança por PK):
/// readOnly sempre. Senha: obrigatória na inclusão; na edição vazia =
/// mantém a atual.
class UserPage extends StatefulWidget {
  const UserPage({required this.title, super.key});

  /// Nome da interface no menu (trCatalog) — título das duas telas.
  final String title;

  @override
  State<UserPage> createState() => _UserPageState();
}

class _UserPageState extends State<UserPage> with FieldConfigLoader {
  late final UserBloc _bloc;
  late final UserDatasource _datasource;
  late final SearchCriteriaDatasource _searchDatasource;

  /// Critérios da pesquisa avançada servidos pela API (D-BA2). Falha ao
  /// carregar = lista sem o botão (a tela nunca quebra por isso).
  List<SearchCriterion> _searchCriteria = const [];

  /// Acesso ao estado da fábrica: ancora o fields[] do servidor no campo
  /// (showServerFieldError — Framework de Mensagens, Onda B).
  final _formPageKey = GlobalKey<RegisterFormPageState>();

  /// CONV.E1.P1 (D-UC24): a 1ª etapa da inclusão (só o e-mail) é OUTRA fábrica — os controladores da fábrica nascem só no initState,
  /// então cada etapa monta a sua. O "Continuar" chama o `submit()` desta chave. Só uma das duas fábricas está montada por vez.
  final _emailStepKey = GlobalKey<RegisterFormPageState>();

  /// CONV.E1.P1: no ramo convidado não sobra campo editável — o foco vai à frase do ramo (WCAG 2.4.3), uma vez por usuário aberto.
  final _inviteFocus = FocusNode();
  int? _focusedInviteId;

  /// Ativo do VÍNCULO com o estabelecimento do admin (D-PV19/D-UC2) — estado
  /// da página, fora dos values da fábrica. O super (tela global, sem foco)
  /// não mexe nele aqui — o vínculo é da aba Usuários do Estabelecimento.
  bool _active = true;
  int? _editingId;

  /// Super enxerga a seção Estabelecimentos; admin do cliente NÃO (o
  /// institution é implícito — API força o escopo do JWT).
  bool _isSuper = false;

  /// AUTH.E3.P3 (P-AUTH-10, D-AU34): o "Novo" só depois que o veredito da auth-api disser que NÃO é Super — o Super cria pela aba
  /// Usuários do Estabelecimento. Enquanto o veredito carrega, ou se ele falhar, sem "Novo" (criar precisa da auth-api de todo modo).
  bool _canCreate = false;

  @override
  void initState() {
    super.initState();
    _bloc = Modular.get<UserBloc>()..add(const UserListRequested(''));
    _datasource = Modular.get<UserDatasource>();
    _searchDatasource = Modular.get<SearchCriteriaDatasource>();
    _loadSearchCriteria();
    loadFieldConfig('users'); // engine de campos configuráveis (decisão 7)
    _loadRole();
  }

  @override
  void dispose() {
    _inviteFocus.dispose();
    super.dispose();
  }

  Future<void> _loadSearchCriteria() async {
    try {
      final criteria = await _searchDatasource.criteria();
      if (mounted) setState(() => _searchCriteria = criteria);
    } catch (_) {
      // sem critérios = sem botão; o filtro rápido segue funcionando
    }
  }

  /// O modo super sai do veredito da auth-api (`GET /v1/access`, AUTH.E3.P2):
  /// `isSuper` já é "perfil super na institution 1" lá. Nada do token.
  Future<void> _loadRole() async {
    final result = await Modular.get<GetAccessUsecase>()();
    result.fold(
      (_) {}, // veredito indisponível → mantém o modo restrito (admin), sem "Novo"
      (access) {
        if (!mounted) return;
        setState(() {
          _isSuper = access.isSuper;
          _canCreate = !access.isSuper;
        });
      },
    );
  }

  /// CONV.E1.P1 (D-UC24, T1): a 1ª etapa da inclusão — só o e-mail e o "Continuar" (o ✓ da barra fica fora). O "Continuar" faz só a
  /// 1ª chamada da admissão: o login existente vira convite; o e-mail novo abre nome, apelido e senha, sem gravar nada.
  Widget _buildEmailStep(UserFormState state) => RegisterFormPage(
        key: _emailStepKey,
        title: widget.title,
        saving: state.saving,
        initialValues: {'email': state.email ?? ''},
        fields: applyFieldConfig([
          RegisterField(
            name:         'email',
            size:         SetesFieldSize.medium,
            label:        'forms.user.email'.tr(),
            keyboardType: TextInputType.emailAddress,
            validator: SetesValidators.compose([
              SetesValidators.required(),
              SetesValidators.email(),
            ]),
          ),
        ], fieldConfig),
        extraChildren: [
          SetesText('forms.user.emailStepInfo'.tr()),
          SetesButton(
            label: 'forms.user.continue'.tr(),
            loading: state.saving,
            onPressed: state.saving ? null : () => _emailStepKey.currentState?.submit(),
          ),
        ],
        onSave: (values) => _bloc.add(UserEmailContinued(values['email'] ?? '')),
        onCancel: () => _bloc.add(const UserBackToListPressed()),
        onDelete: null,
        canDelete: false,
        canSave: false,
        creating: true,
      );

  /// CONV.E1.P1 (D-UC12, D-UC24, T2): o ramo convidado — o vínculo deste estabelecimento é convite ainda não aceito. Só o e-mail
  /// (travado), a frase do ramo, o perfil Usuário (A-UC3) e o aviso de que o acesso segue o e-mail (§6 item 9 da frente); sem código,
  /// nome, apelido, senha nem "ativo" (A-UC4, A-UC7: o setes-api recusaria com INVITE_PENDING). Nada se salva aqui: a aba Permissões
  /// grava sozinha (a auth-api aceita privilégio em convite pendente).
  Widget _buildInvited(UserFormState state, UserEntity editing) {
    if (_focusedInviteId != editing.id) {
      _focusedInviteId = editing.id;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _inviteFocus.requestFocus();
      });
    }
    return RegisterFormPage(
      key: _formPageKey,
      title: widget.title,
      saving: state.saving,
      initialValues: {'email': editing.email},
      fields: applyFieldConfig([
        RegisterField(
          name:     'email',
          size:     SetesFieldSize.medium,
          label:    'forms.user.email'.tr(),
          readOnly: true,
        ),
      ], fieldConfig),
      extraChildren: [
        Semantics(
          liveRegion: true,
          // fora do Tab (sem realce numa frase — WCAG 2.4.7); o foco por programa continua
          child: Focus(
            focusNode: _inviteFocus,
            skipTraversal: true,
            child: SetesText('forms.user.existingLogin'.tr()),
          ),
        ),
        SetesText('${'forms.user.kind'.tr()}: ${profileLabel('user')}'),
        SetesText('forms.user.accessFollowsEmail'.tr()),
      ],
      mainTabLabel: 'forms.user.tabData'.tr(),
      extraTabs: [
        RegisterTab(
          label: 'forms.user.tabPermissions'.tr(),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              UserPrivilegesSection(
                userId: editing.id!,
                datasource: _datasource,
                isSuper: _isSuper,
              ),
            ],
          ),
        ),
      ],
      onSave: (_) {},
      onCancel: () => _bloc.add(const UserBackToListPressed()),
      onDelete: null,
      canDelete: false,
      canSave: false,
      creating: false,
    );
  }

  Widget _buildForm(UserFormState state) {
    final editing = state.editing;
    final creating = editing == null;
    if (creating && state.step == UserFormStep.email) return _buildEmailStep(state);
    if (editing != null && editing.invitePending) return _buildInvited(state, editing);
    // P-AUTH-11: a pessoa já está gravada — nome, apelido e e-mail travam até o acesso ser concluído
    final pending = state.pendingActorId != null;
    // Sincroniza o estado local ao trocar de registro.
    if (_editingId != editing?.id) {
      _editingId = editing?.id;
      _active = editing?.active ?? true;
    }
    return RegisterFormPage(
      key: _formPageKey,
      title: widget.title,
      saving: state.saving,
      // CONV.E1.P1: na inclusão, o e-mail digitado no "Continuar" (travado abaixo)
      initialValues: creating
          ? {'email': state.email ?? ''}
          : {
              'id':          '${editing.id}',
              'nameCompany': editing.nameCompany,
              'nickTrade':   editing.nickTrade,
              'email':       editing.email,
            },
      fields: applyFieldConfig([
        // Código gerado pelo backend (MAX+1 da tb_entity): sempre readOnly.
        RegisterField(
          name:     'id',
          size:     SetesFieldSize.small,
          label:    'forms.user.code'.tr(),
          readOnly: true,
        ),
        RegisterField(
          name:      'nameCompany',
          label:     'forms.user.name'.tr(),
          readOnly:  pending,
          validator: SetesValidators.required(),
        ),
        RegisterField(
          name:      'nickTrade',
          size:      SetesFieldSize.medium,
          label:     'forms.user.nick'.tr(),
          readOnly:  pending,
          validator: SetesValidators.required(),
        ),
        // D-PV19/D-UC1: o e-mail de LOGIN é imutável (a API recusa a troca). CONV.E1.P1 (D-UC24): na inclusão ele foi digitado na 1ª
        // etapa e conferido pelo "Continuar" — aqui fica travado
        RegisterField(
          name:         'email',
          size:         SetesFieldSize.medium,
          label:        'forms.user.email'.tr(),
          keyboardType: TextInputType.emailAddress,
          readOnly:     true,
          validator: SetesValidators.compose([
            SetesValidators.required(),
            SetesValidators.email(),
          ]),
        ),
        // D-PV48 (2026-10-27): a senha se define UMA vez — na criação da credencial (inclusão, ou a 1ª senha de uma conta que veio do
        // sincronizador sem senha — A-PV23). Depois, só o titular troca, pelo "Esqueci minha senha"; o campo nem aparece.
        // Na conta sem senha a 1ª é OPCIONAL (gate adversarial da costura A1): o admin edita nome/ativo sem dar acesso ao sistema.
        if (creating || !editing.hasCredential)
          RegisterField(
            name:    'password',
            size:    SetesFieldSize.medium,
            label:   'forms.user.password'.tr(),
            hint:    PasswordPolicy.hintKey.tr(),   // D-EA5: a regra no campo
            obscure: true,
            validator: SetesValidators.compose([
              if (creating) SetesValidators.required(),
            ]),
            // D-EA5/D-EA16: a política única, olhando o e-mail de login digitado na MESMA tela
            formValidator: (value, valueOf) =>
                SetesValidators.password(loginEmail: () => valueOf('email'))(value),
          ),
      ], fieldConfig),
      extraChildren: [
        if (!creating && editing.hasCredential)
          SetesText('forms.user.passwordOwnerOnly'.tr()),
        // D-UC2: o "ativo" é do vínculo com o estabelecimento — na tela global do super não há foco (fica na aba do Estabelecimento).
        // P-AUTH-12: só na edição — o usuário nasce ativo
        if (!_isSuper && !creating)
          SetesCheckbox(
            label: 'forms.user.active'.tr(),
            value: _active,
            onChanged: (checked) => setState(() => _active = checked ?? true),
          ),
      ],
      // Duas abas (pedido do Valdo 2026-07-12): Dados do Usuário ×
      // Permissões (vínculos com estabelecimentos + privilégios de acesso).
      mainTabLabel: 'forms.user.tabData'.tr(),
      extraTabs: [
        RegisterTab(
          label: 'forms.user.tabPermissions'.tr(),
          child: creating
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child:
                        SetesText('forms.user.permissionsSaveFirst'.tr()),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    // Vínculos multi-institution: exclusivos do SUPER —
                    // para o admin o institution é implícito (o POST já
                    // vincula à institution logada).
                    if (_isSuper)
                      UserInstitutionsSection(
                        userId: editing.id!,
                        datasource: _datasource,
                      ),
                    // ACL (workflow 2026-07-12): vale p/ usuário REGULAR.
                    UserPrivilegesSection(
                      userId: editing.id!,
                      datasource: _datasource,
                      isSuper: _isSuper,
                    ),
                  ],
                ),
        ),
      ],
      onSave: (values) => _bloc.add(UserSaveRequested(
        user: UserEntity(
          id:          creating ? null : editing.id,
          nameCompany: values['nameCompany'] ?? '',
          nickTrade:   values['nickTrade'] ?? '',
          email:       values['email'] ?? '',
          password: (values['password'] ?? '').isEmpty
              ? null
              : values['password'],
          active: _isSuper || creating ? null : _active,
        ),
        creating: creating,
        actorId: state.pendingActorId,
      )),
      onCancel: () => _bloc.add(const UserBackToListPressed()),
      // D-PV19/D-UC1: a credencial nunca é excluída — sem lixeira; inativa-se o vínculo
      onDelete: null,
      canDelete: false,
        creating: creating,
    );
  }

  /// CONV.E1.P1: de volta à lista, o próximo convite aberto — o mesmo de antes, inclusive — recebe o foco de novo.
  Widget _buildList(UserListState state) {
    _focusedInviteId = null;
    return _buildSearch(state);
  }

  Widget _buildSearch(UserListState state) => RegisterSearchPage<UserListItem>(
        title: 'register.listTitle'.tr(args: [widget.title]),
        // Engrenagem padrão da lista (Framework de Configurações, decisão 11)
        configModuleKey: 'users',
        items: state.items,
        loading: state.loading,
        // CONV.E1.P1 (A-UC4, T3): o convite pendente mostra só o e-mail e o estado — sem nome e sem o código (o id global da pessoa)
        avatarBuilder: (u) => u.invitePending ? '' : '${u.id}',
        rowBuilder: (u) => u.invitePending
            ? [u.email ?? '', 'forms.user.invitePending'.tr()]
            : [
                u.name ?? '',
                u.email ?? '',
                u.active
                    ? 'forms.institution.active'.tr()
                    : 'forms.institution.inactive'.tr(),
              ],
        // Paginação (D1/D3): metadados do estado montam a barra da fábrica;
        // filtro novo volta à página 1; troca de tamanho recarrega na 1
        // (a persistência da escolha é da fábrica — D4).
        page: state.page,
        pageSize: state.pageSize,
        total: state.total,
        onPageChanged: (page) =>
            _bloc.add(UserListRequested(state.filter, page: page)),
        onPageSizeChanged: (size) =>
            _bloc.add(UserListRequested(state.filter, pageSize: size)),
        filter: state.filter,
        onFilterChanged: (filter) => _bloc.add(UserListRequested(filter)),
        // Pesquisa avançada (D-BA9): critérios novos voltam à página 1 e
        // somam em E com o filtro rápido corrente (D-BA6).
        searchCriteria: _searchCriteria,
        searchDatasource: _searchDatasource,
        criteriaValues: state.criteria,
        onCriteriaChanged: (criteria) =>
            _bloc.add(UserListRequested(state.filter, criteria: criteria)),
        onNew: _canCreate ? () => _bloc.add(const UserNewPressed()) : null,
        onView: (u) => _bloc.add(UserEditPressed(u.id)),
      );

  @override
  Widget build(BuildContext context) => BlocConsumer<UserBloc, UserState>(
        bloc: _bloc,
        listenWhen: (_, current) =>
            current is UserActionSuccess || current is UserActionFailure,
        // PONTE de feedback (Framework de Mensagens): a tela nunca chama
        // ScaffoldMessenger/AlertDialog — sucesso = SnackBar via ponte (R1);
        // falha = dialog, com fields[] do servidor ancorado no campo do
        // formulário quando ele está montado.
        listener: (context, state) {
          if (state is UserActionSuccess) {
            showSuccessFeedback(context, state.messageKey);
            return;
          }
          final failure = (state as UserActionFailure).failure;
          // P-AUTH-11: a admissão parou depois de criada a pessoa — o código dela vai à frente da mensagem (antes do ramo do fields)
          final notice = admissionNotice(failure);
          // CONV.E1.P1: a fábrica montada é a da etapa ativa (só uma por vez)
          final form = _emailStepKey.currentState ?? _formPageKey.currentState;
          if (notice != null) {
            showFailureFeedback(context, failure, about: notice);
          } else if (failure.fields.isNotEmpty && form != null) {
            form.showServerFieldError(failure);
          } else {
            showFailureFeedback(context, failure);
          }
        },
        buildWhen: (_, current) =>
            current is UserListState || current is UserFormState,
        builder: (context, state) => switch (state) {
          UserFormState() => _buildForm(state),
          UserListState() => _buildList(state),
          _ => _buildSearch(const UserListState(loading: true)),
        },
      );
}
