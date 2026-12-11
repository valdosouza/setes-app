import 'package:bloc/bloc.dart';
import 'package:core/core.dart';
import 'package:equatable/equatable.dart';

import '../../domain/entity/invoice_sequence_entity.dart';
import '../../domain/entity/number_void_entity.dart';
import '../../domain/usecase/invoice_sequence_usecases.dart';
import 'void_notice.dart';

part 'invoice_sequence_event.dart';
part 'invoice_sequence_state.dart';

/// Bloc da tela de controle de sequência (setes-app:NFE.E1.P3): consulta a
/// sequência no setes-api, lê o emitente e inutiliza uma faixa na nfe-api.
/// A situação de cada número é a da consulta (RF-NFE-60); a tela não decide.
class InvoiceSequenceBloc extends Bloc<InvoiceSequenceEvent, InvoiceSequenceState> {
  InvoiceSequenceBloc({
    required InvoiceSequenceGetlist getlist,
    required InvoiceSequenceEmitterGet emitter,
    required InvoiceSequenceVoid voidRange,
  })  : _getlist = getlist,
        _emitter = emitter,
        _void = voidRange,
        super(const InvoiceSequenceState()) {
    on<InvoiceSequenceStarted>(_onStarted);
    on<InvoiceSequenceQueried>(_onQueried);
    on<InvoiceSequenceVoidRequested>(_onVoid);
  }

  final InvoiceSequenceGetlist _getlist;
  final InvoiceSequenceEmitterGet _emitter;
  final InvoiceSequenceVoid _void;

  Future<void> _onStarted(InvoiceSequenceStarted event, Emitter<InvoiceSequenceState> emit) async {
    final result = await _emitter();
    emit(state.copyWith(
      emitter: result.fold((_) => const NfeEmitterAccess.unavailable(), (access) => access),
    ));
  }

  Future<void> _onQueried(InvoiceSequenceQueried event, Emitter<InvoiceSequenceState> emit) async {
    final invalid = event.query.invalidKey;
    if (invalid != null) {
      emit(state.copyWith(invalidKey: () => invalid, loadFailure: () => null));
      return;
    }
    await _load(event.query, emit);
  }

  Future<void> _load(InvoiceSequenceQuery query, Emitter<InvoiceSequenceState> emit) async {
    emit(state.copyWith(query: () => query, loading: true, invalidKey: () => null, loadFailure: () => null));
    final result = await _getlist(query);
    result.fold(
      (failure) => emit(state.copyWith(loading: false, items: const [], loadFailure: () => failure)),
      (items) => emit(state.copyWith(loading: false, items: items)),
    );
  }

  Future<void> _onVoid(InvoiceSequenceVoidRequested event, Emitter<InvoiceSequenceState> emit) async {
    if (state.voiding) return; // um ato por vez
    emit(state.copyWith(voiding: true));
    final result = await _void(event.request);
    final notice = result.fold(
      (failure) => voidNoticeOf(failure, event.request),
      (done) => VoidNotice(VoidNoticeKind.done, args: ['${done.serie}', '${done.from}', '${done.to}']),
    );
    emit(state.copyWith(voiding: false, notice: () => notice, noticeSeq: state.noticeSeq + 1));
    // D-NE309: a inutilizada ganha linha na tabela de controle ao abrir a consulta
    final query = state.query;
    if (notice.kind == VoidNoticeKind.done && query != null) await _load(query, emit);
  }
}
