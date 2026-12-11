import 'package:core/core.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:setes_widgets/setes_widgets.dart';

import '../../../../shared/feedback/feedback.dart';
import '../../../../shared/fiscal/fiscal.dart';
import '../../domain/entity/invoice_sequence_entity.dart';
import '../../domain/entity/number_void_entity.dart';
import '../bloc/invoice_sequence_bloc.dart';
import '../bloc/void_notice.dart';

/// Tela de controle de sequência de notas — interface
/// 'invoice-sequence-control' (setes-app:NFE.E1.P3; D-NE250: molde do
/// `Un_Pesq_Ctrl_NF` do ERP Desktop). O usuário pede um intervalo de números e
/// vê, número a número, o que o fisco registrou (a consulta do setes-api); o
/// admin inutiliza uma faixa pela nfe-api, só no ambiente da habilitação do 55
/// (Q-NFE-P3-1). A tela não mostra prazo (Q-NFE-P3-3) nem diz que um número
/// faltando "deve" ser inutilizado (RF-NFE-60).
///
/// A linha abre o "No fisco" da nota pela mesma peça do pedido (D-NE281), sem
/// ação: só a voz, o XML e o DANFE.
class InvoiceSequencePage extends StatefulWidget {
  const InvoiceSequencePage({required this.title, this.bloc, this.nfe, super.key});

  /// Nome da interface no menu (trCatalog) — título da tela.
  final String title;

  /// O bloc (os testes passam o seu; a rota usa o do módulo).
  final InvoiceSequenceBloc? bloc;

  /// O datasource da NF-e — lê a voz da nota e vai ao painel. null = o
  /// registrado no app (`app_module.dart`); os testes passam um falso.
  final NfeDatasource? nfe;

  @override
  State<InvoiceSequencePage> createState() => _InvoiceSequencePageState();
}

/// O nome do ambiente ('H' → Homologação).
String environmentLabel(String env) =>
    env == 'P' ? 'forms.invoiceSequence.environmentP'.tr() : 'forms.invoiceSequence.environmentH'.tr();

/// O texto da situação (suposição confirmada no "sim" da ficha, §5).
String situationLabel(InvoiceSequenceItem item) => switch (item.situation) {
      InvoiceSequenceSituation.authorized => 'forms.invoiceSequence.situations.authorized'.tr(),
      InvoiceSequenceSituation.cancelled => 'forms.invoiceSequence.situations.cancelled'.tr(),
      InvoiceSequenceSituation.denied => 'forms.invoiceSequence.situations.denied'.tr(),
      InvoiceSequenceSituation.voided => 'forms.invoiceSequence.situations.voided'.tr(),
      InvoiceSequenceSituation.missing => item.inUse
          ? 'forms.invoiceSequence.situations.inUse'.tr()
          : 'forms.invoiceSequence.situations.missing'.tr(),
    };

class _InvoiceSequencePageState extends State<InvoiceSequencePage> {
  late final InvoiceSequenceBloc _bloc;
  final _serie = TextEditingController(text: '1');
  final _from = TextEditingController();
  final _to = TextEditingController();
  String? _environment;

  @override
  void initState() {
    super.initState();
    _bloc = (widget.bloc ?? Modular.get<InvoiceSequenceBloc>())..add(const InvoiceSequenceStarted());
  }

  @override
  void dispose() {
    _serie.dispose();
    _from.dispose();
    _to.dispose();
    super.dispose();
  }

  int _int(TextEditingController c) => int.tryParse(c.text.trim()) ?? -1;

  void _query() => _bloc.add(InvoiceSequenceQueried(InvoiceSequenceQuery(
        serie: _int(_serie),
        environment: _environment ?? '',
        from: _int(_from),
        to: _int(_to),
      )));

  NfeDatasource get _nfe => widget.nfe ?? Modular.get<NfeDatasource>();

  /// A linha → o "No fisco" (D-NE281). O número em uso abre o pedido ao lado
  /// (Q-NFE-P3-6). O número de nota abre só se a chave da linha for a da
  /// tentativa vigente: o painel e o DANFE da nfe-api são sempre da vida
  /// vigente da nota, e o número de uma vida anterior abriria outro documento
  /// (Q-NFE-P3-5).
  Future<void> _openRow(InvoiceSequenceItem item) async {
    final invoiceId = item.panelInvoiceId;
    if (invoiceId == null) return;
    if (!item.inUse) {
      final NfeFiscalView view;
      try {
        view = await _nfe.getView(invoiceId);
      } on Failure catch (failure) {
        if (mounted) await showFailureFeedback(context, failure);
        return;
      } catch (e) {
        if (mounted) await showFailureFeedback(context, Failure(message: 'core.errors.generic', supportRef: '$e'));
        return;
      }
      final currentKey = view.current?.accessKey;
      if (currentKey == null || currentKey != item.accessKey) {
        if (mounted) await showValidationFeedback(context, 'forms.invoiceSequence.previousLife'.tr());
        return;
      }
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => SetesAlertDialog(
        title: SetesText('forms.invoiceSequence.panelTitle'.tr(args: ['${item.number}'])),
        content: SizedBox(
          width: 560,
          child: SingleChildScrollView(
            // sem canTransmit/canConsult/cancelar: só a voz, o XML e o DANFE
            child: NfeFiscalPanel(key: ValueKey('invoiceSequence.panel.$invoiceId'), invoiceId: invoiceId, datasource: _nfe),
          ),
        ),
        actions: [
          SetesButton(
            label: 'register.close'.tr(),
            kind: SetesButtonKind.text,
            onPressed: () => Navigator.of(dialogContext).pop(),
          ),
        ],
      ),
    );
  }

  Future<void> _openVoidDialog(String environment) async {
    final request = await showDialog<NumberVoidRequest>(
      context: context,
      builder: (_) => _VoidDialog(
        environment: environment,
        serie: _serie.text.trim(),
        from: _from.text.trim(),
        to: _to.text.trim(),
      ),
    );
    if (request != null) _bloc.add(InvoiceSequenceVoidRequested(request));
  }

  /// A régua (§5): mensagem e, quando há, o reenvio.
  Future<void> _showNotice(VoidNotice notice) async {
    final message = notice.key.tr(args: notice.args);
    final resend = notice.resend;
    if (notice.kind == VoidNoticeKind.done) {
      await showSuccessFeedback(context, notice.key, args: notice.args);
      return;
    }
    if (resend != null) {
      final decision = await askDecision(
        context,
        message: message,
        yesLabel: resend.year == null
            ? 'forms.invoiceSequence.void.resendNow'.tr()
            : 'forms.invoiceSequence.void.resend'.tr(args: ['${resend.year}']),
      );
      if (decision == SetesDecision.yes) _bloc.add(InvoiceSequenceVoidRequested(resend));
      return;
    }
    final failure = notice.failure;
    switch (notice.kind) {
      case VoidNoticeKind.invalid:
      case VoidNoticeKind.refused:
      case VoidNoticeKind.rejected:
        // a frase da nfe-api (e a de cada campo, quando há)
        final detail = [
          failure?.message.tr() ?? '',
          ...?failure?.fields.map((f) => f.message),
        ].where((s) => s.isNotEmpty).join('\n');
        await showValidationFeedback(context, detail.isEmpty ? message : '$message\n$detail');
      case VoidNoticeKind.failed:
        if (failure != null) {
          await showFailureFeedback(context, failure, about: '$message: ');
        } else {
          await showValidationFeedback(context, message);
        }
      default:
        await showValidationFeedback(context, message);
    }
  }

  Widget _filter(InvoiceSequenceState state) {
    final availability = voidAvailabilityOf(state.emitter, _environment);
    final habilitation = state.emitter.environment;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SetesText('forms.invoiceSequence.model'.tr()),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 110,
                child: SetesTextField(
                  key: const ValueKey('invoiceSequence.serie'),
                  label: 'forms.invoiceSequence.serie'.tr(),
                  controller: _serie,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)],
                ),
              ),
              SizedBox(
                width: 190,
                child: SetesDropdown<String>(
                  key: const ValueKey('invoiceSequence.environment'),
                  label: 'forms.invoiceSequence.environment'.tr(),
                  items: const ['H', 'P'],
                  value: _environment,
                  itemLabel: environmentLabel,
                  onChanged: (v) => setState(() => _environment = v),
                ),
              ),
              SizedBox(
                width: 160,
                child: SetesTextField(
                  key: const ValueKey('invoiceSequence.from'),
                  label: 'forms.invoiceSequence.from'.tr(),
                  controller: _from,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(9)],
                ),
              ),
              SizedBox(
                width: 160,
                child: SetesTextField(
                  key: const ValueKey('invoiceSequence.to'),
                  label: 'forms.invoiceSequence.to'.tr(),
                  controller: _to,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(9)],
                  onSubmitted: (_) => _query(),
                ),
              ),
              SetesButton(
                key: const ValueKey('invoiceSequence.query'),
                label: 'forms.invoiceSequence.query'.tr(),
                icon: Icons.search,
                loading: state.loading,
                onPressed: state.loading ? null : _query,
              ),
              if (availability == VoidAvailability.available)
                SetesButton(
                  key: const ValueKey('invoiceSequence.void'),
                  label: 'forms.invoiceSequence.voidRange'.tr(),
                  icon: Icons.block,
                  kind: SetesButtonKind.secondary,
                  loading: state.voiding,
                  onPressed: state.voiding ? null : () => _openVoidDialog(_environment!),
                ),
            ],
          ),
          if (_availabilityMessage(availability, habilitation) case final String text) ...[
            const SizedBox(height: 8),
            SetesText(text, key: const ValueKey('invoiceSequence.availability')),
          ],
        ],
      ),
    );
  }

  String? _availabilityMessage(VoidAvailability availability, String? habilitation) => switch (availability) {
        VoidAvailability.notEnabled => 'forms.invoiceSequence.availability.notEnabled'.tr(),
        VoidAvailability.emitterUnavailable => 'forms.invoiceSequence.availability.emitterUnavailable'.tr(),
        VoidAvailability.otherEnvironment =>
          'forms.invoiceSequence.availability.otherEnvironment'.tr(args: [environmentLabel(habilitation ?? 'H')]),
        _ => null,
      };

  /// A linha: o número na frente (`SetesRowCode`, SETES-APP#2 e #3) e a situação.
  Widget _row(InvoiceSequenceItem item, String widest) {
    final details = [
      if (item.dtRecord != null) 'forms.invoiceSequence.recordedAt'.tr(args: [item.dtRecord!]),
      if (item.note != null && item.note!.isNotEmpty) item.note!,
      if (item.accessKey != null) item.accessKey!,
    ];
    return SetesListTile(
      key: ValueKey('invoiceSequence.row.${item.number}'),
      leading: SetesRowCode('${item.number}', widest: widest),
      title: SetesText(situationLabel(item)),
      subtitle: details.isEmpty ? null : SetesText(details.join(' · ')),
      onTap: item.panelInvoiceId == null ? null : () => _openRow(item),
    );
  }

  Widget _body(InvoiceSequenceState state) {
    if (state.loading) return const Center(child: SetesCircularProgressIndicator());
    final invalid = state.invalidKey;
    if (invalid != null) return Center(child: SetesText(invalid.tr(), key: const ValueKey('invoiceSequence.invalid')));
    final failure = state.loadFailure;
    if (failure != null) {
      return Center(
        child: SetesText(
          [failure.message.tr(), if (failure.supportRef != null) 'feedback.supportRef'.tr(args: [failure.supportRef!])]
              .join('\n'),
          key: const ValueKey('invoiceSequence.failure'),
        ),
      );
    }
    if (state.query == null) return Center(child: SetesText('forms.invoiceSequence.prompt'.tr()));
    if (state.items.isEmpty) return Center(child: SetesText('forms.invoiceSequence.empty'.tr()));
    final widest = SetesRowCode.widestOf(state.items.map((e) => '${e.number}'));
    return ListView.separated(
      itemCount: state.items.length,
      separatorBuilder: (_, __) => const SetesDivider(height: 1),
      itemBuilder: (_, i) => _row(state.items[i], widest),
    );
  }

  @override
  Widget build(BuildContext context) => BlocConsumer<InvoiceSequenceBloc, InvoiceSequenceState>(
        bloc: _bloc,
        listenWhen: (previous, current) =>
            previous.noticeSeq != current.noticeSeq || previous.emitter != current.emitter,
        listener: (context, state) {
          // o ambiente padrão do admin é o da habilitação do 55 (suposição do §5)
          if (_environment == null && state.emitter.kind == NfeEmitterAccessKind.enabled) {
            setState(() => _environment = state.emitter.environment);
          }
          final notice = state.notice;
          if (notice != null && state.noticeSeq > 0) _showNotice(notice);
        },
        builder: (context, state) => SetesScaffold(
          appBar: SetesAppBar(automaticallyImplyLeading: false, title: SetesText(widget.title)),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _filter(state),
              const SetesDivider(height: 1),
              Expanded(child: _body(state)),
            ],
          ),
        ),
      );
}

/// Diálogo "Inutilizar faixa": série, de, até e motivo. Confere só o tamanho
/// do motivo, 15 a 255 (o DTO da nfe-api); acento e caractere ficam com a
/// nfe-api (Q-NFE-P2-4). O 1º envio vai sem ano.
class _VoidDialog extends StatefulWidget {
  const _VoidDialog({required this.environment, required this.serie, required this.from, required this.to});

  final String environment;
  final String serie;
  final String from;
  final String to;

  @override
  State<_VoidDialog> createState() => _VoidDialogState();
}

class _VoidDialogState extends State<_VoidDialog> {
  late final _serie = TextEditingController(text: widget.serie);
  late final _from = TextEditingController(text: widget.from);
  late final _to = TextEditingController(text: widget.to);
  final _reason = TextEditingController();

  @override
  void dispose() {
    _serie.dispose();
    _from.dispose();
    _to.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    final serie = int.tryParse(_serie.text.trim());
    final from = int.tryParse(_from.text.trim());
    final to = int.tryParse(_to.text.trim());
    if (serie == null || from == null || to == null) {
      await showValidationFeedback(context, 'forms.invoiceSequence.errors.number'.tr());
      return;
    }
    final reason = _reason.text;
    if (reason.length < NumberVoidRequest.reasonMin || reason.length > NumberVoidRequest.reasonMax) {
      await showValidationFeedback(context, 'forms.invoiceSequence.void.reasonLength'.tr());
      return;
    }
    if (!mounted) return;
    Navigator.of(context).pop(NumberVoidRequest(serie: serie, from: from, to: to, reason: reason));
  }

  Widget _number(String key, String label, TextEditingController c, int max) => SetesTextField(
        key: ValueKey('invoiceSequence.void.$key'),
        label: label,
        controller: c,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(max)],
      );

  @override
  Widget build(BuildContext context) => SetesAlertDialog(
        title: SetesText('forms.invoiceSequence.void.title'.tr()),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SetesText('forms.invoiceSequence.void.environmentNote'.tr(args: [environmentLabel(widget.environment)])),
                const SizedBox(height: 12),
                _number('serie', 'forms.invoiceSequence.serie'.tr(), _serie, 3),
                const SizedBox(height: 12),
                _number('from', 'forms.invoiceSequence.from'.tr(), _from, 9),
                const SizedBox(height: 12),
                _number('to', 'forms.invoiceSequence.to'.tr(), _to, 9),
                const SizedBox(height: 12),
                SetesTextField(
                  key: const ValueKey('invoiceSequence.void.reason'),
                  label: 'forms.invoiceSequence.void.reason'.tr(),
                  controller: _reason,
                  maxLines: 3,
                  inputFormatters: [LengthLimitingTextInputFormatter(NumberVoidRequest.reasonMax)],
                ),
              ],
            ),
          ),
        ),
        actions: [
          SetesButton(
            label: 'register.cancel'.tr(),
            kind: SetesButtonKind.text,
            onPressed: () => Navigator.of(context).pop(),
          ),
          SetesButton(
            key: const ValueKey('invoiceSequence.void.confirm'),
            label: 'forms.invoiceSequence.void.confirm'.tr(),
            onPressed: _confirm,
          ),
        ],
      );
}
