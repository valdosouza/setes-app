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
import 'fiscal_number_datasource.dart';
import 'fiscal_state.dart';
import 'nfe_datasource.dart';
import 'nfe_fiscal_cubit.dart';
import 'nfe_fiscal_entity.dart';

/// Seção "No fisco" da NF-e (NFE.E1.P1, mudanças 4 e 5) — a VOZ do fisco
/// (nfe-api) sobre a nota do pedido ou da devolução: selo (D-NE280), tentativa
/// vigente pelo servidor, linha do tempo e os botões pelo `state` do servidor.
///
/// O PRIVILÉGIO não é lido aqui: a página do módulo passa [canTransmit],
/// [canConsult] e [onCancelAtAuthority] (null = sem o botão) a partir do
/// `CurrentInterface.can` do ramo dela (cerca D-PV51). Sem callback, sem botão.
class NfeFiscalSection extends StatelessWidget {
  const NfeFiscalSection({
    required this.state,
    required this.today,
    this.titleKey = 'forms.serviceOrder.fiscalSection',
    this.dtEmission,
    this.documentCancelled = false,
    this.parentBusy = false,
    this.canTransmit = false,
    this.canConsult = false,
    this.onTransmit,
    this.onRefresh,
    this.onReconfirm,
    this.onXml,
    this.onDanfe,
    this.onCancelAtAuthority,
    this.onApplyLocalCancel,
    super.key,
  });

  final NfeFiscalState state;

  /// Título da seção — "No fisco"; no pedido com serviço, "No fisco — NF-e"
  /// (a NFS-e vem ao lado, mudança 4b).
  final String titleKey;

  /// Data local de hoje (aviso dos 7 dias — o teste fixa).
  final DateTime today;

  /// Data do faturamento (`invoiceDtEmission`, AAAA-MM-DD) — D-NE279.
  final String? dtEmission;

  /// Documento com a nota já cancelada no sistema: nenhum ato que muda a nota.
  final bool documentCancelled;

  /// A página está gravando outra coisa (trava também os botões daqui).
  final bool parentBusy;
  final bool canTransmit;
  final bool canConsult;
  final VoidCallback? onTransmit;
  final VoidCallback? onRefresh;

  /// "Reconferir no fisco" (TRANSMITIR — D-NE235): só depois de uma consulta
  /// que voltou "o fisco não tem esta NF-e".
  final VoidCallback? onReconfirm;
  final VoidCallback? onXml;
  final VoidCallback? onDanfe;

  /// "Cancelar NF-e no fisco" (CANCELAR do ramo); null = sem o botão. O
  /// clique vai à PÁGINA do documento, que lê o plano antes do fisco
  /// (NFE.E1.P2; D-F29) — a seção nunca vai ao fisco para cancelar.
  final VoidCallback? onCancelAtAuthority;

  /// "Aplicar o cancelamento na nota" — o fluxo de cancelar nota que o
  /// documento já tem; null = sem o botão.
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final error = TextStyle(color: theme.colorScheme.error, fontWeight: FontWeight.w600);
    final view = state.view;
    final failure = state.failure;
    final tx = view?.current;
    final transmittable = view != null && view.canTransmitState && !documentCancelled;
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
                // selo (D-NE280): Denegada na cor de erro
                _row(nfeSealLabel(view.state, number: view.number, environment: tx?.environment),
                    style: view.state == FiscalState.denied
                        ? error
                        : theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                if (tx != null) ...[
                  _row('forms.serviceOrder.fiscalAttemptRow'
                      .tr(args: ['${tx.attempt}', fiscalEnvironmentLabel(tx.environment)])),
                  if (tx.lastCode != null && tx.lastCode!.isNotEmpty)
                    _row('forms.fiscal.nfeCodeRow'.tr(args: [tx.lastCode!])),
                  if (tx.protocol != null && tx.protocol!.isNotEmpty)
                    _row('forms.fiscal.nfeProtocolRow'.tr(args: [tx.protocol!])),
                  if (tx.dhAuthorization != null && tx.dhAuthorization!.isNotEmpty)
                    _row('forms.fiscal.nfeAuthorizedAtRow'.tr(args: [fiscalDateTimeToDisplay(tx.dhAuthorization)])),
                  if (view.state == FiscalState.authorized && view.cancelDeadline != null)
                    _row('forms.fiscal.nfeCancelDeadlineRow'.tr(args: [fiscalDateTimeToDisplay(view.cancelDeadline)])),
                  if (tx.accessKey != null && tx.accessKey!.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    SetesTextField(
                      label: 'forms.fiscal.nfeAccessKey'.tr(),
                      controller: TextEditingController(text: tx.accessKey),
                      readOnly: true,
                      suffixIcon: Icons.copy,
                      onSuffixPressed: () => _copy(context, tx.accessKey!),
                    ),
                  ],
                ],
                // D-NE279: faturada há mais de 7 dias e ainda por transmitir
                if (transmittable && nfeLateTransmit(dtEmission, today))
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: SetesText('forms.fiscal.nfeLateWarning'.tr(), style: error),
                  ),
                // o fisco cancelou e a nota não (DERIVADO pela nfe-api — D-F28)
                if (view.localCancelPending && !documentCancelled)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: SetesText(
                        (onApplyLocalCancel != null
                                ? 'forms.fiscal.nfeLocalCancelPending'
                                : 'forms.fiscal.nfeLocalCancelPendingNoAction')
                            .tr(),
                        style: error),
                  ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (transmittable && canTransmit && onTransmit != null)
                      _button('forms.serviceOrder.fiscalTransmit', Icons.cloud_upload_outlined, onTransmit,
                          primary: true),
                    if (view.currentAttempt != null && canConsult && onRefresh != null)
                      _button('forms.serviceOrder.fiscalRefresh', Icons.sync, onRefresh),
                    if (state.reconfirmOffered && canTransmit && onReconfirm != null)
                      _button('forms.serviceOrder.fiscalReconfirm', Icons.fact_check_outlined, onReconfirm),
                    if (view.xmlAvailable && onXml != null) _button('forms.serviceOrder.fiscalXml', Icons.code, onXml),
                    if (view.danfeAvailable && onDanfe != null)
                      _button('forms.fiscal.nfeDanfe', Icons.picture_as_pdf_outlined, onDanfe),
                    if (view.state == FiscalState.authorized && !documentCancelled && onCancelAtAuthority != null)
                      _button('forms.fiscal.nfeCancel', Icons.cancel_outlined, onCancelAtAuthority),
                    if (view.localCancelPending && !documentCancelled && onApplyLocalCancel != null)
                      _button('forms.serviceOrder.fiscalApplyLocalCancel', Icons.playlist_add_check, onApplyLocalCancel,
                          primary: true),
                  ],
                ),
              ],
            ],
          ),
        ),
        if (view != null && view.voices.isNotEmpty) ...[
          const SizedBox(height: 16),
          SetesText.title('forms.serviceOrder.fiscalEvents'.tr()),
          const SizedBox(height: 8),
          for (final v in view.voices) ...[
            _voiceTile(v, SetesRowCode.widestOf(view.voices.map((o) => '${o.event}'))),
            const SetesDivider(height: 1),
          ],
        ],
      ],
    );
  }

  /// Linha do tempo: nº, kind (RÓTULO), tentativa, instante, origem P/Q,
  /// código e mensagem do fisco.
  Widget _voiceTile(NfeVoice v, String widest) {
    final cells = [
      'forms.serviceOrder.fiscalAttemptShort'.tr(args: ['${v.attempt}']),
      if (v.dh != null) fiscalDateTimeToDisplay(v.dh),
      fiscalSourceLabel(v.source),
      if (v.authorityCode != null && v.authorityCode!.isNotEmpty) v.authorityCode!,
      if (v.message != null && v.message!.isNotEmpty) v.message!,
    ].where((c) => c.isNotEmpty);
    return SetesListTile(
      leading: SetesRowCode('${v.event}', widest: widest),
      title: SetesText(fiscalKindLabel(v.kind)),
      subtitle: SetesText(cells.join(' · ')),
    );
  }
}

/// O "No fisco" da NF-e montado: dono do [NfeFiscalCubit] da nota, lê a voz ao
/// abrir, entrega os desfechos à ponte de feedback e abre XML e DANFE em nova
/// aba. Os privilégios chegam da página do módulo (ver [NfeFiscalSection]).
///
/// NFE.E1.P2 (Q-NFE-P2-2): o painel NÃO vai ao fisco para cancelar — entrega
/// o clique à página por [onCancelAtAuthority] e [onApplyLocalCancel]; quem lê
/// o plano e roda a saga do cancelamento é o bloc do documento.
class NfeFiscalPanel extends StatefulWidget {
  const NfeFiscalPanel({
    required this.invoiceId,
    this.titleKey = 'forms.serviceOrder.fiscalSection',
    this.dtEmission,
    this.documentCancelled = false,
    this.parentBusy = false,
    this.canTransmit = false,
    this.canConsult = false,
    this.onCancelAtAuthority,
    this.onApplyLocalCancel,
    this.reloadToken = 0,
    this.datasource,
    this.fiscalNumber,
    this.today,
    super.key,
  });

  /// Id do pedido (ou da devolução) — o `invoiceId` da nfe-api.
  final int invoiceId;

  final String titleKey;
  final String? dtEmission;
  final bool documentCancelled;
  final bool parentBusy;
  final bool canTransmit;
  final bool canConsult;

  /// "Cancelar NF-e no fisco": a página passa o callback só com o CANCELAR do
  /// ramo (a devolução não tem até o setes-api:NFE.E1.P11); null = sem botão.
  final VoidCallback? onCancelAtAuthority;

  /// "Aplicar o cancelamento na nota" — o "Cancelar nota" do documento.
  final VoidCallback? onApplyLocalCancel;

  /// Sinal de recarga (NFE.E1.P2): quando MUDA, o painel relê a voz do fisco
  /// — a página troca o valor depois de um ato feito fora do painel (a saga do
  /// cancelamento da nota).
  final int reloadToken;

  /// null = o [NfeDatasource] registrado no app (o teste injeta um falso).
  final NfeDatasource? datasource;

  /// O aviso ao ERP depois de transmitir e de consultar (NFE.E1.P7). Com o
  /// [datasource] injetado (teste; o diálogo do Controle de sequência, que não
  /// tem ato), vale o que vier aqui — null = sem aviso; sem ele, o
  /// [FiscalNumberDatasource] registrado no app.
  final FiscalNumberDatasource? fiscalNumber;
  final DateTime? today;

  @override
  State<NfeFiscalPanel> createState() => _NfeFiscalPanelState();
}

class _NfeFiscalPanelState extends State<NfeFiscalPanel> {
  late final NfeFiscalCubit _cubit;
  late final StreamSubscription<NfeFiscalOutcome> _sub;

  @override
  void initState() {
    super.initState();
    _cubit = NfeFiscalCubit(
      datasource: widget.datasource ?? Modular.get<NfeDatasource>(),
      invoiceId: widget.invoiceId,
      fiscalNumber:
          widget.datasource != null ? widget.fiscalNumber : Modular.get<FiscalNumberDatasource>(),
    );
    _sub = _cubit.outcomes.listen(_onOutcome);
    _cubit.load();
  }

  @override
  void didUpdateWidget(NfeFiscalPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reloadToken != widget.reloadToken) _cubit.load();
  }

  @override
  void dispose() {
    _sub.cancel();
    _cubit.close();
    super.dispose();
  }

  Future<void> _onOutcome(NfeFiscalOutcome outcome) async {
    if (!mounted) return;
    switch (outcome) {
      case NfeFiscalSucceeded(:final messageKey, :final args):
        await showSuccessFeedback(context, messageKey, args: args.isEmpty ? null : args);
      case NfeFiscalNotice(:final messageKey, :final args, :final detail):
        final text = messageKey.tr(args: args.isEmpty ? null : args);
        await showInfoFeedback(context, detail == null || detail.isEmpty ? text : '$text\n$detail');
      case NfeFiscalFailed(:final failure):
        await showFailureFeedback(context, failure);
      case NfeFiscalXmlReady(:final xml):
        final content = xml.cancelEvent == null ? xml.procNfe : '${xml.procNfe}\n${xml.cancelEvent}';
        _docOutcome(content.isNotEmpty &&
            await openBase64InNewTab(base64Encode(utf8.encode(content)), mimeType: 'application/xml'));
      case NfeFiscalDanfeReady(:final pdfBase64):
        _docOutcome(pdfBase64.isNotEmpty && await openBase64InNewTab(pdfBase64));
    }
  }

  void _docOutcome(bool ok) {
    if (!ok && mounted) showValidationFeedback(context, 'forms.serviceOrder.fiscalDocUnavailable'.tr());
  }

  @override
  Widget build(BuildContext context) => BlocBuilder<NfeFiscalCubit, NfeFiscalState>(
        bloc: _cubit,
        builder: (context, state) => NfeFiscalSection(
          state: state,
          today: widget.today ?? DateTime.now(),
          titleKey: widget.titleKey,
          dtEmission: widget.dtEmission,
          documentCancelled: widget.documentCancelled,
          parentBusy: widget.parentBusy,
          canTransmit: widget.canTransmit,
          canConsult: widget.canConsult,
          onTransmit: _cubit.transmit,
          onRefresh: _cubit.refresh,
          onReconfirm: _cubit.reconfirm,
          onXml: _cubit.xml,
          onDanfe: _cubit.danfe,
          onCancelAtAuthority: widget.onCancelAtAuthority,
          onApplyLocalCancel: widget.onApplyLocalCancel,
        ),
      );
}
