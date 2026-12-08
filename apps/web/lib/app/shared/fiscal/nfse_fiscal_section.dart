import 'dart:async';
import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:setes_widgets/setes_widgets.dart';

import '../feedback/feedback.dart';
import '../web/open_data_url.dart';
import 'fiscal_format.dart';
import 'fiscal_state.dart';
import 'nfse_datasource.dart';
import 'nfse_fiscal_cubit.dart';
import 'nfse_fiscal_entity.dart';

/// Seção "No fisco" da NFS-e do PEDIDO com serviço (NFE.E1.P1, mudança 4b;
/// D-F235, Q-NFE-P1-5) — a VOZ do fisco (nfse-api) com as linhas da OS:
/// tentativa vigente pelo servidor, situação, DPS, processamento, consulta,
/// número e chave da NFS-e e a linha do tempo. Botões: Transmitir, Consultar,
/// XML e DANFSe; e, com o callback da página (NFE.E1.P2, Q-NFE-P2-1),
/// "Cancelar NFS-e no fisco" na autorizada e "Aplicar o cancelamento na
/// nota" quando o fisco cancelou e a nota não. Sem "Manter a nota" (a decisão
/// da substituição é da OS, pelo efeito do ERP): a substituição é DITA.
///
/// O PRIVILÉGIO não é lido aqui: a página do módulo passa [canTransmit],
/// [canConsult] e os callbacks do cancelar (null = sem o botão — cerca
/// D-PV51). A seção nunca vai ao fisco para cancelar: o clique vai à página,
/// que lê o plano antes (D-F29).
class NfseFiscalSection extends StatelessWidget {
  const NfseFiscalSection({
    required this.state,
    this.titleKey = 'forms.fiscal.sectionNfse',
    this.documentCancelled = false,
    this.parentBusy = false,
    this.canTransmit = false,
    this.canConsult = false,
    this.onTransmit,
    this.onRefresh,
    this.onXml,
    this.onDanfse,
    this.onCancelAtAuthority,
    this.onApplyLocalCancel,
    super.key,
  });

  final NfseFiscalState state;
  final String titleKey;

  /// Pedido com a nota já cancelada no sistema: nada que mude a nota.
  final bool documentCancelled;
  final bool parentBusy;
  final bool canTransmit;
  final bool canConsult;
  final VoidCallback? onTransmit;
  final VoidCallback? onRefresh;
  final VoidCallback? onXml;
  final VoidCallback? onDanfse;

  /// "Cancelar NFS-e no fisco" (CANCELAR do ramo); null = sem o botão.
  final VoidCallback? onCancelAtAuthority;

  /// "Aplicar o cancelamento na nota" — o "Cancelar nota" do documento; null
  /// = sem o botão (a pendência é só dita).
  final VoidCallback? onApplyLocalCancel;

  bool get _busy => state.busy || parentBusy;

  Widget _row(String text, {TextStyle? style}) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: SetesText(text, style: style),
      );

  Future<void> _copy(BuildContext context, String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (context.mounted) await showSuccessFeedback(context, 'forms.serviceOrder.fiscalCopied');
  }

  Widget _button(String labelKey, IconData icon, VoidCallback? onPressed, {bool primary = false}) => SetesButton(
        label: labelKey.tr(),
        icon: icon,
        kind: primary ? SetesButtonKind.primary : SetesButtonKind.secondary,
        loading: state.busy,
        onPressed: _busy ? null : onPressed,
      );

  Widget _copyField(BuildContext context, String labelKey, String value) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: SetesTextField(
          label: labelKey.tr(),
          controller: TextEditingController(text: value),
          readOnly: true,
          suffixIcon: Icons.copy,
          onSuffixPressed: () => _copy(context, value),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final error = TextStyle(color: theme.colorScheme.error, fontWeight: FontWeight.w600);
    final view = state.view;
    final failure = state.failure;
    final tx = view?.current;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 24),
        SetesText.title(titleKey.tr()),
        const SizedBox(height: 8),
        SetesCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (failure != null)
                _row('forms.serviceOrder.fiscalUnavailable'.tr(args: [failure.message.tr()]),
                    style: TextStyle(color: theme.colorScheme.error))
              else if (view == null)
                const SetesCircularProgressIndicator()
              else ...[
                if (tx == null)
                  _row(view.state == NfseState.none
                      ? 'forms.serviceOrder.fiscalNotTransmitted'.tr()
                      : fiscalSealLabel(view.state))
                else ...[
                  _row('forms.serviceOrder.fiscalAttemptRow'
                      .tr(args: ['${tx.attempt}', fiscalEnvironmentLabel(tx.environment)])),
                  _row('forms.serviceOrder.fiscalStatusRow'.tr(args: [
                    fiscalSealLabel(view.state),
                    [tx.lastCode, tx.lastMessage].whereType<String>().where((s) => s.isNotEmpty).join(' — '),
                  ])),
                  if (tx.dpsId != null) _row('forms.serviceOrder.fiscalDpsRow'.tr(args: [tx.dpsId!])),
                  if (tx.dhProc != null)
                    _row('forms.serviceOrder.fiscalDhProcRow'.tr(args: [fiscalDateTimeToDisplay(tx.dhProc)])),
                  if (tx.lastQueriedAt != null)
                    _row('forms.serviceOrder.fiscalQueriedRow'.tr(args: [fiscalDateTimeToDisplay(tx.lastQueriedAt)])),
                  if (tx.nfseNumber != null) _copyField(context, 'forms.serviceOrder.fiscalNfseNumber', tx.nfseNumber!),
                  if (tx.accessKey != null) _copyField(context, 'forms.serviceOrder.fiscalAccessKey', tx.accessKey!),
                ],
                // D-F67: substituída no fisco — dito, sem decisão aqui (é da OS)
                if (view.substitution != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: SetesText('forms.serviceOrder.fiscalSubstitutedNeutralRow'.tr(), style: error),
                  ),
                // o fisco cancelou e a nota não (DERIVADO pela nfse-api — D-F28)
                if (view.localCancelPending && !documentCancelled)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: SetesText(
                        (onApplyLocalCancel != null
                                ? 'forms.fiscal.nfseLocalCancelPending'
                                : 'forms.fiscal.nfseLocalCancelPendingNoAction')
                            .tr(),
                        style: error),
                  ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (view.canTransmitState && !documentCancelled && canTransmit && onTransmit != null)
                      _button('forms.serviceOrder.fiscalTransmit', Icons.cloud_upload_outlined, onTransmit,
                          primary: true),
                    if (view.currentAttempt != null && canConsult && onRefresh != null)
                      _button('forms.serviceOrder.fiscalRefresh', Icons.sync, onRefresh),
                    if (view.xmlAvailable && onXml != null) _button('forms.serviceOrder.fiscalXml', Icons.code, onXml),
                    if (view.danfseAvailable && onDanfse != null)
                      _button('forms.serviceOrder.fiscalDanfse', Icons.picture_as_pdf_outlined, onDanfse),
                    if (view.state == NfseState.authorized && !documentCancelled && onCancelAtAuthority != null)
                      _button('forms.fiscal.nfseCancel', Icons.cancel_outlined, onCancelAtAuthority),
                    if (view.localCancelPending && !documentCancelled && onApplyLocalCancel != null)
                      _button('forms.serviceOrder.fiscalApplyLocalCancel', Icons.playlist_add_check, onApplyLocalCancel,
                          primary: true),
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
            _eventTile(e, SetesRowCode.widestOf(view.events.map((o) => '${o.event}'))),
            const SetesDivider(height: 1),
          ],
        ],
      ],
    );
  }

  /// Linha do tempo: nº, kind (RÓTULO), tentativa, instante, origem P/Q,
  /// código e mensagem do fisco.
  Widget _eventTile(NfseEvent e, String widest) {
    final cells = [
      'forms.serviceOrder.fiscalAttemptShort'.tr(args: ['${e.attempt}']),
      if (e.dh != null) fiscalDateTimeToDisplay(e.dh),
      fiscalSourceLabel(e.source),
      if (e.authorityCode != null && e.authorityCode!.isNotEmpty) e.authorityCode!,
      if (e.message != null && e.message!.isNotEmpty) e.message!,
    ].where((c) => c.isNotEmpty);
    return SetesListTile(
      leading: SetesRowCode('${e.event}', widest: widest),
      title: SetesText(fiscalKindLabel(e.kind)),
      subtitle: SetesText(cells.join(' · ')),
    );
  }
}

/// O "No fisco" da NFS-e montado: dono do [NfseFiscalCubit] da nota, lê a voz
/// ao abrir, entrega os desfechos à ponte de feedback e abre XML e DANFSe em
/// nova aba. Os privilégios chegam da página do módulo. O painel NÃO vai ao
/// fisco para cancelar (NFE.E1.P2): entrega o clique à página por
/// [onCancelAtAuthority] e [onApplyLocalCancel].
class NfseFiscalPanel extends StatefulWidget {
  const NfseFiscalPanel({
    required this.invoiceId,
    this.titleKey = 'forms.fiscal.sectionNfse',
    this.documentCancelled = false,
    this.parentBusy = false,
    this.canTransmit = false,
    this.canConsult = false,
    this.onCancelAtAuthority,
    this.onApplyLocalCancel,
    this.reloadToken = 0,
    this.datasource,
    super.key,
  });

  /// Id do pedido — o `invoiceId` da nfse-api.
  final int invoiceId;
  final String titleKey;
  final bool documentCancelled;
  final bool parentBusy;
  final bool canTransmit;
  final bool canConsult;

  /// "Cancelar NFS-e no fisco": a página passa o callback só com o CANCELAR
  /// do ramo; null = sem o botão.
  final VoidCallback? onCancelAtAuthority;

  /// "Aplicar o cancelamento na nota" — o "Cancelar nota" do documento.
  final VoidCallback? onApplyLocalCancel;

  /// Sinal de recarga (NFE.E1.P2): quando MUDA, o painel relê a voz do fisco
  /// — a página troca o valor depois de um ato feito fora do painel (a saga do
  /// cancelamento da nota).
  final int reloadToken;

  /// null = o [NfseDatasource] registrado no app (o teste injeta um falso).
  final NfseDatasource? datasource;

  @override
  State<NfseFiscalPanel> createState() => _NfseFiscalPanelState();
}

class _NfseFiscalPanelState extends State<NfseFiscalPanel> {
  late final NfseFiscalCubit _cubit;
  late final StreamSubscription<NfseFiscalOutcome> _sub;

  @override
  void initState() {
    super.initState();
    _cubit = NfseFiscalCubit(
      datasource: widget.datasource ?? Modular.get<NfseDatasource>(),
      invoiceId: widget.invoiceId,
    );
    _sub = _cubit.outcomes.listen(_onOutcome);
    _cubit.load();
  }

  @override
  void didUpdateWidget(NfseFiscalPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reloadToken != widget.reloadToken) _cubit.load();
  }

  @override
  void dispose() {
    _sub.cancel();
    _cubit.close();
    super.dispose();
  }

  Future<void> _onOutcome(NfseFiscalOutcome outcome) async {
    if (!mounted) return;
    switch (outcome) {
      case NfseFiscalSucceeded(:final messageKey, :final args):
        await showSuccessFeedback(context, messageKey, args: args.isEmpty ? null : args);
      case NfseFiscalNotice(:final messageKey, :final detail):
        final text = messageKey.tr();
        await showInfoFeedback(context, detail == null || detail.isEmpty ? text : '$text\n$detail');
      case NfseFiscalFailed(:final failure):
        await showFailureFeedback(context, failure);
      case NfseFiscalXmlReady(:final xml):
        _docOutcome(xml.isNotEmpty &&
            await openBase64InNewTab(base64Encode(utf8.encode(xml)), mimeType: 'application/xml'));
      case NfseFiscalDanfseReady(:final pdfBase64):
        _docOutcome(pdfBase64.isNotEmpty && await openBase64InNewTab(pdfBase64));
    }
  }

  void _docOutcome(bool ok) {
    if (!ok && mounted) showValidationFeedback(context, 'forms.serviceOrder.fiscalDocUnavailable'.tr());
  }

  @override
  Widget build(BuildContext context) => BlocBuilder<NfseFiscalCubit, NfseFiscalState>(
        bloc: _cubit,
        builder: (context, state) => NfseFiscalSection(
          state: state,
          titleKey: widget.titleKey,
          documentCancelled: widget.documentCancelled,
          parentBusy: widget.parentBusy,
          canTransmit: widget.canTransmit,
          canConsult: widget.canConsult,
          onTransmit: _cubit.transmit,
          onRefresh: _cubit.refresh,
          onXml: _cubit.xml,
          onDanfse: _cubit.danfse,
          onCancelAtAuthority: widget.onCancelAtAuthority,
          onApplyLocalCancel: widget.onApplyLocalCancel,
        ),
      );
}
