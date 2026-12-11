import 'package:core/core.dart';
import 'package:flutter_modular/flutter_modular.dart';

import 'data/datasource/invoice_number_void_datasource.dart';
import 'data/datasource/invoice_sequence_datasource.dart';
import 'data/repository/invoice_sequence_repository_impl.dart';
import 'domain/repository/invoice_sequence_repository.dart';
import 'domain/usecase/invoice_sequence_usecases.dart';
import 'presentation/bloc/invoice_sequence_bloc.dart';
import 'presentation/page/invoice_sequence_page.dart';

/// Módulo da interface 'invoice-sequence-control' — Controle de sequência de
/// notas (1 interface = 1 módulo; setes-app:NFE.E1.P3). Fala com o setes-api
/// (a consulta da sequência, guarda VISUALIZAR) e com a nfe-api (o emitente e
/// a inutilização, ato do admin — D-E14), cada um pelo seu cliente (D-F4).
class InvoiceSequenceControlModule extends Module {
  @override
  List<Bind> get binds => [
        Bind.lazySingleton<InvoiceSequenceDatasource>(
            (i) => InvoiceSequenceDatasourceImpl(client: i.get<ApiClient>())),
        Bind.lazySingleton<InvoiceNumberVoidDatasource>(
            (i) => InvoiceNumberVoidDatasourceImpl(client: i.get<NfeApiClient>())),
        Bind.lazySingleton<InvoiceSequenceRepository>((i) => InvoiceSequenceRepositoryImpl(
              sequence: i.get<InvoiceSequenceDatasource>(),
              voids: i.get<InvoiceNumberVoidDatasource>(),
            )),
        Bind.factory<InvoiceSequenceGetlist>(
            (i) => InvoiceSequenceGetlist(repository: i.get<InvoiceSequenceRepository>())),
        Bind.factory<InvoiceSequenceEmitterGet>(
            (i) => InvoiceSequenceEmitterGet(repository: i.get<InvoiceSequenceRepository>())),
        Bind.factory<InvoiceSequenceVoid>(
            (i) => InvoiceSequenceVoid(repository: i.get<InvoiceSequenceRepository>())),
        Bind.singleton<InvoiceSequenceBloc>((i) => InvoiceSequenceBloc(
              getlist: i.get<InvoiceSequenceGetlist>(),
              emitter: i.get<InvoiceSequenceEmitterGet>(),
              voidRange: i.get<InvoiceSequenceVoid>(),
            )),
      ];

  @override
  List<ModularRoute> get routes => [
        ChildRoute('/', child: (_, args) => InvoiceSequencePage(
              title: args.data as String? ??
                  trCatalog('invoice-sequence-control', 'Invoice Sequence Control', prefix: 'menu.interfaces'),
            )),
      ];
}
