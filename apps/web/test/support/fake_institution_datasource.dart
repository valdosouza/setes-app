import 'package:core/core.dart';
import 'package:setes_web/app/modules/institutions/data/datasource/institution_datasource.dart';
import 'package:setes_web/app/modules/institutions/domain/entity/object_institution.dart';
import 'package:setes_web/app/modules/institutions/domain/entity/sync_api_key.dart';
import 'package:setes_web/app/shared/institution_interfaces/institution_interface_grant.dart';
import 'package:setes_web/app/shared/search/search_criterion.dart';

/// Datasource falso do cadastro de estabelecimento — só a parte da chave do
/// sincronizador tem comportamento; o resto falha alto se a tela chamar.
class FakeInstitutionDatasource implements InstitutionDatasource {
  FakeInstitutionDatasource({this.syncKey, this.switchFailure});

  /// A chave que a "API" guarda (null = nunca gerada).
  SyncApiKey? syncKey;

  /// Quando presente, bloquear/desbloquear falha com ela.
  Failure? switchFailure;

  /// Cada chamada de bloquear (false) / desbloquear (true), na ordem.
  final switches = <(int institutionId, bool active)>[];
  int generated = 0;

  @override
  Future<SyncApiKey?> getSyncApiKey(int institutionId) async => syncKey;

  @override
  Future<SyncApiKey> generateSyncApiKey(int institutionId) async {
    generated++;
    return syncKey = const SyncApiKey(apiKey: 'chave-gerada', establishmentCode: '001', active: true);
  }

  @override
  Future<SyncApiKey> setSyncApiKeyActive(int institutionId, bool active) async {
    switches.add((institutionId, active));
    if (switchFailure != null) throw switchFailure!;
    final current = syncKey!;
    return syncKey =
        SyncApiKey(apiKey: current.apiKey, establishmentCode: current.establishmentCode, active: active);
  }

  @override
  Future<PagedResult<InstitutionListItem>> getList(String filter,
          {int page = 1, int? pageSize, SearchCriteriaValues criteria = SearchCriteriaValues.empty}) =>
      throw UnimplementedError();

  @override
  Future<ObjectInstitution> get(int id) => throw UnimplementedError();

  @override
  Future<int> post(ObjectInstitution institution) => throw UnimplementedError();

  @override
  Future<void> put(ObjectInstitution institution) => throw UnimplementedError();

  @override
  Future<void> delete(int id) => throw UnimplementedError();

  @override
  Future<List<InstitutionInterfaceGrant>> getInterfaces(int institutionId) => throw UnimplementedError();

  @override
  Future<InstitutionInterfaceLink> setInterface(int institutionId, int interfaceId, bool linked) =>
      throw UnimplementedError();
}
