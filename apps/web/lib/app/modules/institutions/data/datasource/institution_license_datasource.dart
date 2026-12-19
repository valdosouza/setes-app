import 'package:core/core.dart';

import '../../../../shared/institution_interfaces/institution_interface_grant.dart';
import '../../../../shared/institution_interfaces/institution_interfaces_source.dart';

/// A LICENÇA do estabelecimento (aba Interfaces do cadastro, contrato
/// comercial — decisão 23: o Super informa o institutionId ALVO): na auth-api,
/// dona da licença (AUTH.E3.P1, D-AU1) — `GET /v1/institutions/:id/interfaces`
/// e `PUT /v1/institutions/:id/interfaces/:interfaceId` (atrás do `superGuard`).
/// O resto do estabelecimento (cadastro, onboarding, chave do sincronizador)
/// segue no setes-api, pelo [InstitutionDatasource] (D-F4 — um datasource por API).
class InstitutionLicenseDatasource implements InstitutionInterfacesSource {
  const InstitutionLicenseDatasource({required this.client});

  final AuthApiClient client;

  @override
  Future<List<InstitutionInterfaceGrant>> getInterfaces(int institutionId) async {
    final json = await client.get('/v1/institutions/$institutionId/interfaces');
    final data = json['data'] as List<dynamic>? ?? [];
    return data.map((e) => InstitutionInterfaceGrant.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// D-PV34: UMA marca por vez.
  @override
  Future<InstitutionInterfaceLink> setInterface(int institutionId, int interfaceId, bool linked) async {
    final json = await client.put('/v1/institutions/$institutionId/interfaces/$interfaceId', {'linked': linked});
    return InstitutionInterfaceLink.fromJson(json['data'] as Map<String, dynamic>);
  }

  /// AUTH.E3.P3 (D-AU25, D-TM29): concede as interfaces estruturais ao estabelecimento — no onboarding, depois do admin e antes da
  /// ativação. Idempotente na auth-api; o boot dela só as concede a estabelecimento ATIVO.
  Future<void> grantStructural(int institutionId) async {
    await client.post('/v1/institutions/$institutionId/structural-interfaces', const {});
  }
}
