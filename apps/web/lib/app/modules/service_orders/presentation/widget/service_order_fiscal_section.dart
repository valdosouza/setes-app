import 'package:core/core.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:setes_widgets/setes_widgets.dart';

import '../../../../shared/feedback/feedback.dart';
import '../../../../shared/session/current_interface.dart';
import '../../domain/entity/service_order_entity.dart';
import '../../domain/entity/service_order_fiscal_entity.dart';
import '../bloc/service_order_bloc.dart';
import '../page/service_order_fiscal_format.dart';

/// Seção "No fisco" do detalhe da OS FATURADA — F2b (D-F139/D-F142),
/// extraída da página para ser testada sozinha. DUAS fontes, DUAS falhas: a
/// VOZ do fisco (nfse-api — estado, tentativa VIGENTE pelo servidor, linha do
/// tempo) e o EFEITO na nota (ERP). Botões pelo `state` do servidor, pelo
/// `effect` e pelo privilégio — nunca por coluna crua; o kind é só rótulo.
/// Todo cancelamento passa pelo PLANO (D-F140) — os callbacks só pedem.
class ServiceOrderFiscalSection extends StatelessWidget {
  const ServiceOrderFiscalSection({
    required this.state,
    required this.onTransmit,
    required this.onFiscalRefresh,
    required this.onFiscalXml,
    required this.onFiscalDanfse,
    required this.onCancelInvoice,
    required this.onKeepInvoice,
    super.key,
  });

  final ServiceOrderDetailState state;
  final VoidCallback onTransmit;
  final VoidCallback onFiscalRefresh;
  final VoidCallback onFiscalXml;
  final VoidCallback onFiscalDanfse;

  /// Cancelar NFS-e / Aplicar o cancelamento / Cancelar nota — o MESMO fluxo
  /// pelo plano (D-F140).
  final VoidCallback onCancelInvoice;

  /// D-F67 — "Manter a nota" com NFS-e substituída no fisco.
  final VoidCallback onKeepInvoice;

  ServiceOrderFull get order => state.order;
  bool get busy => state.saving;
  ServiceOrderFiscalView? get fiscal => state.fiscal;
  ServiceOrderFiscalEffect? get effect => state.effect;

  /// O texto da falha + o código de suporte do alarme (F2B-SOC-10 — o `ref` do
  /// 503 da D-F130 chega à tela para o usuário informar ao suporte).
  String _withRef(String text, Failure failure) {
    final ref = failure.supportRef;
    return ref == null || ref.isEmpty ? text : '$text — ${'feedback.supportRef'.tr(args: [ref])}';
  }

  Widget _row(String text, {TextStyle? style}) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: SetesText(text, style: style),
      );

  Future<void> _copy(BuildContext context, String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (context.mounted) {
      await showSuccessFeedback(context, 'forms.serviceOrder.fiscalCopied');
    }
  }

  /// D-F67: substituída no fisco e ainda sem decisão — o ERP diz (`effect`
  /// = decide; D-F142: nunca derivado no app); nota cancelada = o humano já
  /// decidiu cancelar.
  bool get _substitutionUndecided =>
      effect?.effect == FiscalEffect.decide && !order.isCancelled;

  /// D-F67: aviso em destaque (cor de erro) + chave da NFS-e SUBSTITUTA,
  /// somente leitura com copiar. Sem a chave (XML do evento indisponível) o
  /// campo diz "indisponível" e não oferece cópia. O texto "até você decidir"
  /// só aparece enquanto a decisão está aberta.
  List<Widget> _buildSubstitution(
      BuildContext context, ServiceOrderFiscalSubstitution substitution) {
    final theme = Theme.of(context);
    final key = substitution.substituteAccessKey;
    return [
      Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 8),
        // gate socrático da Rodada 6 (R6-SOC-01): "a decisão já foi registrada"
        // SÓ quando o ERP diz (dispensa gravada ou nota cancelada) — com o efeito
        // indisponível ou `cancel` (homologação — D-F80/D-F83: em H não há
        // "manter") a frase é a neutra; a linha do efeito diz o que falta
        child: SetesText(
          _substitutionUndecided
              ? 'forms.serviceOrder.fiscalSubstitutedRow'.tr()
              : (effect?.cancelWaiver != null || order.isCancelled)
                  ? 'forms.serviceOrder.fiscalSubstitutedDecidedRow'.tr()
                  : 'forms.serviceOrder.fiscalSubstitutedNeutralRow'.tr(),
          style: TextStyle(
              color: theme.colorScheme.error, fontWeight: FontWeight.w600),
        ),
      ),
      // Grade responsiva (densidade, 2026-10-20): a chave da substituta em
      // meia linha (no celular, linha inteira), como a chave da NFS-e acima.
      SetesFormGrid(items: [
        SetesFormGridItem(
          child: SetesTextField(
            label: 'forms.serviceOrder.fiscalSubstituteAccessKey'.tr(),
            controller: TextEditingController(
                text: substitution.hasSubstituteKey
                    ? key
                    : 'forms.serviceOrder.fiscalSubstituteUnavailable'.tr()),
            readOnly: true,
            suffixIcon: substitution.hasSubstituteKey ? Icons.copy : null,
            onSuffixPressed: substitution.hasSubstituteKey
                ? () => _copy(context, key!)
                : null,
          ),
        ),
      ]),
    ];
  }

  /// O EFEITO da voz do fisco na nota (ERP — D-F114): `apply` e `cancel`
  /// pedem ação humana (cor de erro); `decide` é o bloco da substituição
  /// (a frase vem da VOZ); `none`/desconhecido = nada a dizer. D-F159 (=
  /// Q-F167 (b), Valdo 2026-10-13): sem o bloco da voz (fora do ar), o `decide`
  /// ganha a linha do ERP — "Manter a nota" nunca aparece sem dizer por quê;
  /// cada fonte mostra as próprias ações (F2B-SOC-11) e o ERP reconfere no POST.
  Widget? _effectRow(BuildContext context, ServiceOrderFiscalEffect fx,
      {required bool substitutionShown}) {
    final key = switch (fx.effect) {
      FiscalEffect.apply => 'forms.serviceOrder.fiscalEffectApplyRow',
      FiscalEffect.cancel => 'forms.serviceOrder.fiscalEffectCancelRow',
      FiscalEffect.decide when !substitutionShown =>
        'forms.serviceOrder.fiscalEffectDecideRow',
      _ => null,
    };
    if (key == null || order.isCancelled) return null;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: SetesText(key.tr(),
          style: TextStyle(color: Theme.of(context).colorScheme.error, fontWeight: FontWeight.w600)),
    );
  }

  /// Seção "No fisco" — F2b (D-F139/D-F142): DUAS fontes, DUAS falhas. A VOZ
  /// do fisco vem da nfse-api (estado, tentativa VIGENTE pelo servidor, linha
  /// do tempo); o EFEITO na nota vem do ERP. Botões pelo `state` do servidor,
  /// pelo `effect` e pelo privilégio — nunca por coluna crua; o kind é só
  /// rótulo. Todo cancelamento passa pelo PLANO (D-F140).
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final view = fiscal;
    final tx = view?.current;
    final failure = state.fiscalFailure;
    final fx = effect;
    final canCancel = CurrentInterface.can('CANCELAR');
    final effectRow = fx == null
        ? null
        : _effectRow(context, fx, substitutionShown: view?.substitution != null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 16),
        SetesText.title('forms.serviceOrder.fiscalSection'.tr()),
        const SizedBox(height: 8),
        SetesCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (failure != null)
                _row(
                  _withRef('forms.serviceOrder.fiscalUnavailable'.tr(args: [failure.message.tr()]), failure),
                  style: TextStyle(color: theme.colorScheme.error),
                )
              else if (tx == null)
                _row(view == null || view.state == NfseState.none
                    ? 'forms.serviceOrder.fiscalNotTransmitted'.tr()
                    : fiscalSealLabel(view.state))
              else ...[
                _row('forms.serviceOrder.fiscalAttemptRow'.tr(args: [
                  '${tx.attempt}',
                  fiscalEnvironmentLabel(tx.environment),
                ])),
                _row('forms.serviceOrder.fiscalStatusRow'.tr(args: [
                  fiscalSealLabel(view!.state),
                  [tx.lastCode, tx.lastMessage]
                      .whereType<String>()
                      .where((s) => s.isNotEmpty)
                      .join(' — '),
                ])),
                if (tx.dpsId != null)
                  _row('forms.serviceOrder.fiscalDpsRow'.tr(args: [tx.dpsId!])),
                if (tx.dhProc != null)
                  _row('forms.serviceOrder.fiscalDhProcRow'
                      .tr(args: [fiscalDateTimeToDisplay(tx.dhProc)])),
                if (tx.lastQueriedAt != null)
                  _row('forms.serviceOrder.fiscalQueriedRow'
                      .tr(args: [fiscalDateTimeToDisplay(tx.lastQueriedAt)])),
                // Grade responsiva (densidade, 2026-10-20): número da NFS-e
                // em um quarto e chave de acesso (50 dígitos) em meia linha,
                // lado a lado; espaço vertical de 8 como era no cartão.
                if (tx.nfseNumber != null || tx.accessKey != null)
                  SetesFormGrid(runSpacing: 8, items: [
                    if (tx.nfseNumber != null)
                      SetesFormGridItem(
                        size: SetesFieldSize.small,
                        child: SetesTextField(
                          label: 'forms.serviceOrder.fiscalNfseNumber'.tr(),
                          controller:
                              TextEditingController(text: tx.nfseNumber),
                          readOnly: true,
                          suffixIcon: Icons.copy,
                          onSuffixPressed: () =>
                              _copy(context, tx.nfseNumber!),
                        ),
                      ),
                    if (tx.accessKey != null)
                      SetesFormGridItem(
                        child: SetesTextField(
                          label: 'forms.serviceOrder.fiscalAccessKey'.tr(),
                          controller: TextEditingController(text: tx.accessKey),
                          readOnly: true,
                          suffixIcon: Icons.copy,
                          onSuffixPressed: () => _copy(context, tx.accessKey!),
                        ),
                      ),
                  ]),
              ],
              // D-F139: a 2ª fonte — o EFEITO na nota (ERP). Indisponível é
              // dito como tal, nunca "nada pendente" (D-F79)
              if (state.effectFailure != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: SetesText(
                    _withRef('forms.serviceOrder.fiscalEffectUnavailable'.tr(args: [state.effectFailure!.message.tr()]),
                        state.effectFailure!),
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                )
              else if (effectRow != null)
                effectRow,
              // D-F67: NFS-e SUBSTITUÍDA no fisco (e105102, feito no portal)
              if (view != null && view.substitution != null)
                ..._buildSubstitution(context, view.substitution!),
              if (fx != null && fx.cancelWaiver != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: SetesText('forms.serviceOrder.fiscalKeptRow'.tr(args: [
                    fiscalDateTimeToDisplay(fx.cancelWaiver!.createdAt),
                    fx.cancelWaiver!.reason,
                  ])),
                ),
              // as ações de cada FONTE aparecem pelo que ELA diz (F2B-SOC-11: a voz
              // indisponível escondia "Aplicar o cancelamento na nota", que só
              // depende do efeito do ERP)
              if (view != null || fx != null) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (view != null) ...[
                      // Transmitir: pelo ESTADO do servidor (nunca transmitida ou
                      // última tentativa R/F); nota cancelada é documento encerrado
                      if (view.canTransmitState &&
                          !order.isCancelled &&
                          CurrentInterface.can('TRANSMITIR'))
                        SetesButton(
                          label: 'forms.serviceOrder.fiscalTransmit'.tr(),
                          icon: Icons.cloud_upload_outlined,
                          loading: busy,
                          onPressed: busy ? null : onTransmit,
                        ),
                      // Consultar: a nfse-api exige TRANSMITIR (a consulta ativa
                      // pode fechar a tentativa — F2B-SOC-11)
                      if (view.currentAttempt != null && CurrentInterface.can('TRANSMITIR'))
                        SetesButton(
                          label: 'forms.serviceOrder.fiscalRefresh'.tr(),
                          icon: Icons.sync,
                          kind: SetesButtonKind.secondary,
                          loading: busy,
                          onPressed: busy ? null : onFiscalRefresh,
                        ),
                      if (view.xmlAvailable)
                        SetesButton(
                          label: 'forms.serviceOrder.fiscalXml'.tr(),
                          icon: Icons.code,
                          kind: SetesButtonKind.secondary,
                          loading: busy,
                          onPressed: busy ? null : onFiscalXml,
                        ),
                      if (view.danfseAvailable)
                        SetesButton(
                          label: 'forms.serviceOrder.fiscalDanfse'.tr(),
                          icon: Icons.picture_as_pdf_outlined,
                          kind: SetesButtonKind.secondary,
                          loading: busy,
                          onPressed: busy ? null : onFiscalDanfse,
                        ),
                      // NFS-e autorizada: "Cancelar nota" — o MESMO fluxo pelo
                      // plano (D-F140). D-F150 (= Q-F162 (a)): rótulo NEUTRO; o
                      // que acontece no fisco a frase do PLANO diz (com barreira
                      // `authorized`: cancelar a NFS-e no fisco e a nota; sem — em
                      // homologação —: só a nota)
                      if (view.state == NfseState.authorized && !order.isCancelled && canCancel)
                        SetesButton(
                          label: 'forms.serviceOrder.cancelInvoice'.tr(),
                          icon: Icons.cancel_outlined,
                          kind: SetesButtonKind.secondary,
                          loading: busy,
                          onPressed: busy ? null : onCancelInvoice,
                        ),
                    ],
                    // D-F140: o fisco cancelou e a nota não — o humano APLICA
                    // (pelo plano; nunca automático)
                    if (fx?.effect == FiscalEffect.apply && !order.isCancelled && canCancel)
                      SetesButton(
                        label: 'forms.serviceOrder.fiscalApplyLocalCancel'.tr(),
                        icon: Icons.playlist_add_check,
                        loading: busy,
                        onPressed: busy ? null : onCancelInvoice,
                      ),
                    // D-F82/D-F80: de ofício (ou substituição em homologação) —
                    // o caminho é cancelar a nota
                    if (fx?.effect == FiscalEffect.cancel && !order.isCancelled && canCancel)
                      SetesButton(
                        label: 'forms.serviceOrder.cancelInvoice'.tr(),
                        icon: Icons.cancel_outlined,
                        loading: busy,
                        onPressed: busy ? null : onCancelInvoice,
                      ),
                    // D-F67: decisão humana de MANTER a nota substituída — a
                    // outra decisão é o "Cancelar nota" (AppBar)
                    if (_substitutionUndecided && canCancel)
                      SetesButton(
                        label: 'forms.serviceOrder.fiscalKeep'.tr(),
                        icon: Icons.task_alt,
                        kind: SetesButtonKind.secondary,
                        loading: busy,
                        onPressed: busy ? null : onKeepInvoice,
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
        if (view != null && view.events.isNotEmpty) ...[
          const SizedBox(height: 16),
          SetesText.title('forms.serviceOrder.fiscalEvents'.tr()),
          const SizedBox(height: 8),
          for (final e in view.events) ...[
            _buildFiscalEventTile(e),
            const Divider(height: 1),
          ],
        ],
      ],
    );
  }

  /// Linha do tempo "Voz do fisco": nº, kind (RÓTULO), tentativa, origem P/Q,
  /// código do fisco e mensagem.
  Widget _buildFiscalEventTile(ServiceOrderFiscalEvent e) {
    final cells = [
      'forms.serviceOrder.fiscalAttemptShort'.tr(args: ['${e.attempt}']),
      if (e.dh != null) fiscalDateTimeToDisplay(e.dh),
      fiscalSourceLabel(e.source),
      if (e.authorityCode != null && e.authorityCode!.isNotEmpty)
        e.authorityCode!,
      if (e.message != null && e.message!.isNotEmpty) e.message!,
    ].where((c) => c.isNotEmpty);
    return SetesListTile(
      leading: CircleAvatar(child: SetesText('${e.event}')),
      title: SetesText(fiscalKindLabel(e.kind)),
      subtitle: SetesText(cells.join(' · ')),
    );
  }
}
