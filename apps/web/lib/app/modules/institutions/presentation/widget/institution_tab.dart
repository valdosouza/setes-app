import 'package:core/core.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:setes_validators/setes_validators.dart';
import 'package:setes_widgets/setes_widgets.dart';

import '../../../../shared/feedback/feedback.dart';
import '../../data/datasource/institution_datasource.dart';
import '../../domain/entity/object_institution.dart';
import '../../domain/entity/sync_api_key.dart';

/// Aba "Estabelecimento" — a ÚNICA aba não compartilhada do form
/// (skill cadastro-entidade-fiscal.md): campos específicos de tb_institution.
///
/// - schemaName: editável SÓ na inclusão (imutável na edição), padrão
///   `setes_<nome>`;
/// - active: readOnly na inclusão — quem ativa é a migração do schema no
///   backend (POST → commit → runMigrationsForSchema → active='S');
/// - Origem dos cadastros (D-PR66): "Web" ou "ERP Desktop", obrigatória na
///   inclusão; na edição só troca de ERP Desktop para Web, pelo salvar
///   (D-PR73/D-PR76) — o que trava é a origem GRAVADA, nunca a do rascunho;
/// - Chave de Sincronização (tb_sync_api_key): seção AUTÔNOMA via datasource
///   (precedente da aba Interfaces) — só na edição; exibir/copiar/gerar e
///   bloquear/desbloquear (D-PR43/D-PR48: condição da troca D → W).
class InstitutionTab extends StatefulWidget {
  const InstitutionTab({
    required this.value,
    required this.creating,
    required this.onChanged,
    this.institutionId,
    this.datasource,
    this.schemaNameFocus,
    this.schemaNameKey,
    this.sourceKindFocus,
    this.sourceKindKey,
    super.key,
  });

  final ObjectInstitution value;
  final bool creating;
  final ValueChanged<ObjectInstitution> onChanged;

  /// null = inclusão (a chave só existe depois do salvar).
  final int? institutionId;
  final InstitutionDatasource? datasource;

  /// Ganchos da mecânica uma-pendência do form composto (R3) — opcionais:
  /// foco/marca dirigidos ao campo após o dialog da ponte.
  final FocusNode? schemaNameFocus;
  final GlobalKey<FormFieldState<String>>? schemaNameKey;
  final FocusNode? sourceKindFocus;
  final GlobalKey<FormFieldState<String>>? sourceKindKey;

  @override
  State<InstitutionTab> createState() => _InstitutionTabState();
}

class _InstitutionTabState extends State<InstitutionTab> {
  late final TextEditingController _schemaName;
  late final TextEditingController _adminName;
  late final TextEditingController _adminNick;
  late final TextEditingController _adminEmail;
  late final TextEditingController _adminPassword;

  @override
  void initState() {
    super.initState();
    _schemaName = TextEditingController(text: widget.value.schemaName);
    final admin = widget.value.admin;
    _adminName     = TextEditingController(text: admin.nameCompany);
    _adminNick     = TextEditingController(text: admin.nickTrade);
    _adminEmail    = TextEditingController(text: admin.email);
    _adminPassword = TextEditingController(text: admin.password);
  }

  @override
  void dispose() {
    _schemaName.dispose();
    _adminName.dispose();
    _adminNick.dispose();
    _adminEmail.dispose();
    _adminPassword.dispose();
    super.dispose();
  }

  /// Mesmas regras do institutions.dto (bloco admin) — a marca inline nunca
  /// mente para a pendência (R3). Só valem na inclusão.
  String? _requiredAdmin(String? value) =>
      (value?.trim().isEmpty ?? true) ? 'register.required'.tr() : null;

  String? _validateAdminEmail(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'register.required'.tr();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(text)) {
      return 'forms.institution.adminEmailInvalid'.tr();
    }
    return null;
  }

  String? _validateAdminPassword(String? value) {
    final text = value ?? '';
    if (text.isEmpty) return 'register.required'.tr();
    // D-EA5/D-EA16: a política única (espelho da API), com o e-mail do administrador digitado ao lado
    final problem = PasswordPolicy.validate(text, loginEmail: _adminEmail.text);
    if (problem != null) return problem.tr();
    return null;
  }

  /// Mesmo julgamento do salvar (required + padrão `setes_<nome>`) — a
  /// marca inline nunca mente para a pendência (R3). Só vale na inclusão.
  String? _validateSchemaName(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'register.required'.tr();
    if (!RegExp(r'^setes_[a-z0-9_]+$').hasMatch(text)) {
      return 'forms.institution.schemaNameInvalid'.tr();
    }
    return null;
  }

  String _sourceKindLabel(String kind) =>
      (kind == ObjectInstitution.sourceKindWeb
              ? 'forms.institution.sourceKindWeb'
              : 'forms.institution.sourceKindDesktop')
          .tr();

  /// "Trocada para Web em {data} por {nome}" — a data vem ISO da API e é
  /// mostrada na hora local; ilegível, mostra o texto como veio.
  String _switchedLine() {
    final raw = widget.value.transitionEndedAt!;
    final parsed = DateTime.tryParse(raw);
    final when = parsed == null
        ? raw
        : DateFormat('dd/MM/yyyy HH:mm').format(parsed.toLocal());
    return 'forms.institution.sourceKindSwitched'
        .tr(args: [when, widget.value.transitionEndedByName ?? '-']);
  }

  @override
  Widget build(BuildContext context) => FocusTraversalGroup(
        policy: OrderedTraversalPolicy(),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            FocusTraversalOrder(
              order: const NumericFocusOrder(0),
              child: SetesTextField(
                label: 'forms.institution.schemaName'.tr(),
                hint: 'forms.institution.schemaNameHint'.tr(),
                controller: _schemaName,
                focusNode: widget.schemaNameFocus,
                fieldKey: widget.schemaNameKey,
                readOnly: !widget.creating,
                autofocus: widget.creating,
                textInputAction: TextInputAction.done,
                validator: widget.creating ? _validateSchemaName : null,
                onChanged: (t) =>
                    widget.onChanged(widget.value.copyWith(schemaName: t)),
              ),
            ),
            const SizedBox(height: 12),
            // Origem dos cadastros (D-PR66): fato DECLARADO na inclusão (sem
            // valor inicial); na edição só abre quando o gravado é ERP
            // Desktop — a troca D → W vai no salvar (D-PR73/D-PR76).
            FocusTraversalOrder(
              order: const NumericFocusOrder(0.5),
              child: SetesDropdown<String>(
                label: 'forms.institution.sourceKind'.tr(),
                value: widget.value.sourceKind,
                items: const [
                  ObjectInstitution.sourceKindWeb,
                  ObjectInstitution.sourceKindDesktop,
                ],
                itemLabel: _sourceKindLabel,
                enabled: widget.creating || widget.value.canSwitchToWeb,
                focusNode: widget.sourceKindFocus,
                fieldKey: widget.sourceKindKey,
                validator: widget.creating
                    ? (v) => v == null ? 'register.required'.tr() : null
                    : null,
                onChanged: (v) {
                  if (v != null) {
                    widget.onChanged(widget.value.copyWith(sourceKind: v));
                  }
                },
              ),
            ),
            if (!widget.creating && widget.value.canSwitchToWeb) ...[
              const SizedBox(height: 4),
              SetesText('forms.institution.sourceKindHint'.tr(),
                  style: Theme.of(context).textTheme.bodySmall),
            ],
            if (!widget.creating &&
                widget.value.transitionEndedAt != null) ...[
              const SizedBox(height: 4),
              SetesText(_switchedLine(),
                  style: Theme.of(context).textTheme.bodySmall),
            ],
            const SizedBox(height: 8),
            // Na inclusão o checkbox é somente leitura (ativação = migração).
            ExcludeFocusTraversal(
              child: AbsorbPointer(
                absorbing: widget.creating,
                child: Opacity(
                  opacity: widget.creating ? 0.6 : 1,
                  child: SetesCheckbox(
                    label: 'forms.institution.active'.tr(),
                    value: widget.value.active,
                    onChanged: (v) => widget.onChanged(
                        widget.value.copyWith(active: v ?? false)),
                  ),
                ),
              ),
            ),
            // Administrador inicial: SÓ na inclusão (A2 — o cliente nasce
            // com dono; depois a manutenção é da aba Usuários).
            if (widget.creating) ...[
              const SizedBox(height: 16),
              const SetesDivider(),
              const SizedBox(height: 8),
              SetesText('forms.institution.adminSection'.tr(),
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 4),
              SetesText('forms.institution.adminHint'.tr(),
                  style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 8),
              FocusTraversalOrder(
                order: const NumericFocusOrder(1),
                child: SetesTextField(
                  label: 'forms.institution.adminName'.tr(),
                  controller: _adminName,
                  validator: _requiredAdmin,
                  onChanged: (t) => widget.onChanged(widget.value.copyWith(
                      admin: widget.value.admin.copyWith(nameCompany: t))),
                ),
              ),
              const SizedBox(height: 8),
              FocusTraversalOrder(
                order: const NumericFocusOrder(2),
                child: SetesTextField(
                  label: 'forms.institution.adminNick'.tr(),
                  controller: _adminNick,
                  validator: _requiredAdmin,
                  onChanged: (t) => widget.onChanged(widget.value.copyWith(
                      admin: widget.value.admin.copyWith(nickTrade: t))),
                ),
              ),
              const SizedBox(height: 8),
              FocusTraversalOrder(
                order: const NumericFocusOrder(3),
                child: SetesTextField(
                  label: 'forms.institution.adminEmail'.tr(),
                  hint: 'forms.institution.adminEmailHint'.tr(),
                  controller: _adminEmail,
                  keyboardType: TextInputType.emailAddress,
                  validator: _validateAdminEmail,
                  onChanged: (t) => widget.onChanged(widget.value.copyWith(
                      admin: widget.value.admin.copyWith(email: t))),
                ),
              ),
              const SizedBox(height: 8),
              FocusTraversalOrder(
                order: const NumericFocusOrder(4),
                child: SetesTextField(
                  label: 'forms.institution.adminPassword'.tr(),
                  hint: PasswordPolicy.hintKey.tr(),   // D-EA5: a regra no campo
                  controller: _adminPassword,
                  obscureText: true,
                  validator: _validateAdminPassword,
                  onChanged: (t) => widget.onChanged(widget.value.copyWith(
                      admin: widget.value.admin.copyWith(password: t))),
                ),
              ),
            ],
            if (widget.institutionId != null && widget.datasource != null) ...[
              const SizedBox(height: 16),
              const SetesDivider(),
              const SizedBox(height: 8),
              _SyncApiKeySection(
                institutionId: widget.institutionId!,
                datasource: widget.datasource!,
                webOwned: widget.value.recordedSourceKind ==
                    ObjectInstitution.sourceKindWeb,
              ),
            ],
          ],
        ),
      );
}

/// Seção da Chave de Sincronização (X-Api-Key do Sincronizador) — AUTÔNOMA
/// via datasource, fora do draft do bloc (precedente da aba Interfaces):
/// carrega no init; sem chave → botão Gerar (a API só cria quando não
/// existe; trocar chave de instalação em produção é intervenção manual).
/// Falhas/sucessos SEMPRE pela ponte de feedback (R1/R7).
///
/// Bloquear/desbloquear (D-PR43/D-PR48) age NA HORA, fora do salvar: com a
/// chave bloqueada o ERP Desktop para de enviar — condição da troca D → W
/// (D-PR73). Em estabelecimento gravado como Web ([webOwned]) não há
/// sincronizador: nem "Gerar chave" nem "Desbloquear chave" (a API recusa).
class _SyncApiKeySection extends StatefulWidget {
  const _SyncApiKeySection({
    required this.institutionId,
    required this.datasource,
    required this.webOwned,
  });

  final int institutionId;
  final InstitutionDatasource datasource;
  final bool webOwned;

  @override
  State<_SyncApiKeySection> createState() => _SyncApiKeySectionState();
}

class _SyncApiKeySectionState extends State<_SyncApiKeySection> {
  final _apiKey = TextEditingController();
  SyncApiKey? _key;
  bool _loading = false;
  bool _generating = false;
  bool _switching = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _apiKey.dispose();
    super.dispose();
  }

  void _fail(Failure failure) {
    if (!mounted) return;
    showFailureFeedback(context, failure);
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final key = await widget.datasource.getSyncApiKey(widget.institutionId);
      if (mounted) {
        setState(() {
          _key = key;
          _apiKey.text = key?.apiKey ?? '';
        });
      }
    } on Failure catch (failure) {
      _fail(failure);
    } catch (_) {
      _fail(const Failure(message: 'register.error'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _generate() async {
    setState(() => _generating = true);
    try {
      final key =
          await widget.datasource.generateSyncApiKey(widget.institutionId);
      if (mounted) {
        setState(() {
          _key = key;
          _apiKey.text = key.apiKey;
        });
        await showSuccessFeedback(
            context, 'forms.institution.syncApiKeyGenerated');
      }
    } on Failure catch (failure) {
      _fail(failure);
    } catch (_) {
      _fail(const Failure(message: 'register.error'));
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  /// Bloquear pede confirmação (o ERP Desktop para de enviar); desbloquear
  /// retoma a MESMA chave. A tela mostra o estado que a API devolveu.
  Future<void> _setActive(bool active) async {
    if (!active) {
      final decision = await askDecision(
        context,
        message: 'forms.institution.syncApiKeyBlockConfirm'.tr(),
        yesLabel: 'forms.institution.syncApiKeyBlock'.tr(),
      );
      if (decision != SetesDecision.yes || !mounted) return;
    }
    setState(() => _switching = true);
    try {
      final key = await widget.datasource
          .setSyncApiKeyActive(widget.institutionId, active);
      if (mounted) {
        setState(() => _key = key);
        await showSuccessFeedback(
            context,
            key.active
                ? 'forms.institution.syncApiKeyUnblockedDone'
                : 'forms.institution.syncApiKeyBlockedDone');
      }
    } on Failure catch (failure) {
      _fail(failure);
    } catch (_) {
      _fail(const Failure(message: 'register.error'));
    } finally {
      if (mounted) setState(() => _switching = false);
    }
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _key!.apiKey));
    if (mounted) {
      await showSuccessFeedback(context, 'forms.institution.syncApiKeyCopied');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: SetesCircularProgressIndicator(),
      );
    }
    // Web sem chave: não há sincronizador — a seção não aparece.
    if (_key == null && widget.webOwned) return const SizedBox.shrink();
    final key = _key;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SetesText('forms.institution.syncApiKeySection'.tr()),
        const SizedBox(height: 8),
        if (key == null) ...[
          SetesText('forms.institution.syncApiKeyEmpty'.tr()),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: SetesButton(
              label: 'forms.institution.syncApiKeyGenerate'.tr(),
              icon: Icons.key,
              loading: _generating,
              onPressed: _generate,
            ),
          ),
        ] else ...[
          Row(
            children: [
              Expanded(
                child: SetesTextField(
                  label: 'forms.institution.syncApiKey'.tr(),
                  controller: _apiKey,
                  readOnly: true,
                ),
              ),
              const SizedBox(width: 8),
              SetesIconButton(
                icon: Icons.copy,
                tooltip: 'forms.institution.syncApiKeyCopy'.tr(),
                onPressed: _copy,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              SetesText((key.active
                      ? 'forms.institution.syncApiKeyActive'
                      : 'forms.institution.syncApiKeyBlocked')
                  .tr()),
              const SizedBox(width: 16),
              if (key.active)
                SetesButton(
                  label: 'forms.institution.syncApiKeyBlock'.tr(),
                  icon: Icons.lock_outline,
                  loading: _switching,
                  onPressed: () => _setActive(false),
                )
              else if (!widget.webOwned)
                SetesButton(
                  label: 'forms.institution.syncApiKeyUnblock'.tr(),
                  icon: Icons.lock_open,
                  loading: _switching,
                  onPressed: () => _setActive(true),
                ),
            ],
          ),
        ],
      ],
    );
  }
}
