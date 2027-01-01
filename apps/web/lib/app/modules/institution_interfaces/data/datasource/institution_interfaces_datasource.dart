import 'package:core/core.dart';

import '../../../../shared/institution_interfaces/institution_interface_grant.dart';
import '../../../../shared/institution_interfaces/institution_interfaces_source.dart';
import '../../domain/entity/client_institution_entity.dart';

/// Datasource da tela "Interfaces dos clientes": `/v1/institution-interfaces`
/// na auth-api, dona da licença (AUTH.E3.P1, D-AU1)
/// (D-PV11 — tela do grupo Super delegável pelo Super a usuário da Setes).
/// Também é a [InstitutionInterfacesSource] da aba compartilhada.
abstract class InstitutionInterfacesDatasource implements InstitutionInterfacesSource {
  /// Página da lista de estabelecimentos: filtro, página, tamanho e ordem
  /// vão no [ListRequest] (`SETES-APP#55`).
  Future<PagedResult<ClientInstitutionEntity>> list(ListRequest request);
}

class InstitutionInterfacesDatasourceImpl implements InstitutionInterfacesDatasource {
  const InstitutionInterfacesDatasourceImpl({required this.client});

  final AuthApiClient client;

  @override
  Future<PagedResult<ClientInstitutionEntity>> list(ListRequest request) async {
    final json = await client.get('/v1/institution-interfaces?${request.toQueryParams().join('&')}');
    return PagedResult.fromJson(json, ClientInstitutionEntity.fromJson);
  }

  @override
  Future<List<InstitutionInterfaceGrant>> getInterfaces(int institutionId) async {
    final json = await client.get('/v1/institution-interfaces/$institutionId');
    final data = json['data'] as List<dynamic>? ?? [];
    return data.map((e) => InstitutionInterfaceGrant.fromJson(e as Map<String, dynamic>)).toList();
  }

  @override
  Future<InstitutionInterfaceLink> setInterface(int institutionId, int interfaceId, bool linked) async {
    final json = await client.put('/v1/institution-interfaces/$institutionId/interfaces/$interfaceId', {'linked': linked});
    return InstitutionInterfaceLink.fromJson(json['data'] as Map<String, dynamic>);
  }
}
