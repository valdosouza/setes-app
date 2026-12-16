import 'package:core/core.dart';

import '../../domain/entity/interface_config_catalog_entity.dart';

/// Catálogo de CONFIGURAÇÕES da interface (Framework de Configurações,
/// decisões 6 e 7 — seção "Configurações" da tela Interfaces, CRUD autônomo na
/// edição): `/api/interfaces/:id/configs` no setes-api, dono de campos e
/// configs (D-AU2). Separado do [InterfaceDatasource] (o registro, na
/// auth-api) — AUTH.E3.P1; D-F4: um datasource por API.
abstract class InterfaceConfigCatalogDatasource {
  Future<List<InterfaceConfigCatalogEntity>> getConfigs(int interfaceId);
  Future<void> saveConfig(int interfaceId, InterfaceConfigCatalogEntity config);
  /// D-PV65: true quando a API retirou junto o CONFIGURAR da interface (era a última config).
  Future<bool> deleteConfig(int interfaceId, String name);
}

class InterfaceConfigCatalogDatasourceImpl implements InterfaceConfigCatalogDatasource {
  const InterfaceConfigCatalogDatasourceImpl({required this.client});

  final ApiClient client;

  @override
  Future<List<InterfaceConfigCatalogEntity>> getConfigs(int interfaceId) async {
    final json = await client.get('/api/interfaces/$interfaceId/configs');
    final data = json['data'] as List<dynamic>? ?? [];
    return data
        .map((e) =>
            InterfaceConfigCatalogEntity.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<void> saveConfig(
      int interfaceId, InterfaceConfigCatalogEntity config) async {
    await client.put(
        '/api/interfaces/$interfaceId/configs/${config.name}', config.toJson());
  }

  @override
  Future<bool> deleteConfig(int interfaceId, String name) async {
    final data = await client.delete('/api/interfaces/$interfaceId/configs/$name');
    return data['retiredConfigure'] == true;
  }
}
