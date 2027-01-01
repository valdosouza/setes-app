import '../../shared/list/list_sort.dart';
import 'usecase/get_preferences_usecase.dart';
import 'usecase/save_preference_usecase.dart';

/// A chave de cada LISTA na preferência — da lista, não do módulo (uma tela
/// pode ter duas). Contrato permanente: mudar uma chave perde a escolha já
/// gravada de todos os usuários.
abstract final class ListSortKeys {
  static const customers = 'customers';

  /// As abas Abertos e Faturados são a mesma lista.
  static const orders = 'orders';

  static const carriers = 'carriers';
  static const collaborators = 'collaborators';
  static const providers = 'providers';
  static const salesmen = 'salesmen';
  static const banks = 'banks';
  static const bankAccounts = 'bank-accounts';
  static const bankChargeAgreements = 'bank-charge-agreements';
  static const settlementRules = 'settlement-rules';
  static const paymentTypes = 'payment-types';
  static const priceLists = 'price-lists';
  static const contracts = 'contracts';
  static const merchandise = 'merchandise';
  static const taxRules = 'tax-rules';
  static const serviceTaxRules = 'service-tax-rules';

  /// Telas de processo: as abas da mesma lista têm uma ordem só.
  static const serviceOrders = 'service-orders';
  static const orderReturns = 'order-returns';
  static const bankSlips = 'bank-slips';
  static const checks = 'checks';

  /// A Baixa de Títulos tem duas listas, cada uma com a sua ordem.
  static const settlementsBills = 'settlements-bills';
  static const settlementsSettled = 'settlements-settled';

  /// Cadastros e painéis do sistema, com Serviços e Estabelecimentos.
  static const services = 'services';
  static const institutions = 'institutions';
  static const cfop = 'cfop';
  static const cities = 'cities';
  static const countries = 'countries';
  static const states = 'states';
  static const serviceList = 'service-list';
  static const modules = 'modules';
  static const interfaceConfigs = 'interface-configs';
  static const interfaceFields = 'interface-fields';

  /// As listas que a auth-api atende.
  static const users = 'users';
  static const privileges = 'privileges';
  static const interfaces = 'interfaces';
  static const institutionInterfaces = 'institution-interfaces';

  static const values = [
    customers,
    orders,
    carriers,
    collaborators,
    providers,
    salesmen,
    banks,
    bankAccounts,
    bankChargeAgreements,
    settlementRules,
    paymentTypes,
    priceLists,
    contracts,
    merchandise,
    taxRules,
    serviceTaxRules,
    serviceOrders,
    orderReturns,
    bankSlips,
    checks,
    settlementsBills,
    settlementsSettled,
    services,
    institutions,
    cfop,
    cities,
    countries,
    states,
    serviceList,
    modules,
    interfaceConfigs,
    interfaceFields,
    users,
    privileges,
    interfaces,
    institutionInterfaces,
  ];
}

/// A ordem que ESTE usuário costuma usar em cada lista (`SETES-APP#53`):
/// preferência `list_sort.<lista>` com o texto do [ListSort]; vazio = a ordem
/// padrão. Nunca devolve erro: sem a preferência, a lista abre na padrão.
class ListSortPreference {
  const ListSortPreference({
    required this.getPreferences,
    required this.savePreference,
    this.patience = const Duration(seconds: 3),
  });

  static const _prefix = 'list_sort.';

  final GetPreferencesUsecase getPreferences;
  final SavePreferenceUsecase savePreference;

  /// Quanto a primeira carga da tela espera a leitura.
  final Duration patience;

  /// A ordem gravada para [list]; null = padrão (ou não deu para ler).
  Future<ListSort?> sortOf(String list) async {
    try {
      final result = await getPreferences().timeout(patience);
      return result.fold(
          (_) => null, (all) => ListSort.tryParse(all['$_prefix$list']));
    } catch (_) {
      return null;
    }
  }

  /// Grava a escolha ([sort] null = voltou à padrão). Falha é silenciosa: a
  /// ordem segue valendo nesta visita, como o tamanho da página.
  Future<void> saveSort(String list, ListSort? sort) async {
    try {
      await savePreference('$_prefix$list', sort?.toText() ?? '');
    } catch (_) {
      // a lista já está na ordem pedida
    }
  }
}
