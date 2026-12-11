import 'package:core/core.dart';
import 'package:flutter_modular/flutter_modular.dart';


import '../../shared/session/current_interface.dart';
/// Registro central i18nKey → rota do módulo da interface
/// (ARQUITETURA_MODULOS.md: 1 interface = 1 módulo, montado como
/// ModuleRoute filho do Home e renderizado no RouterOutlet).
///
/// Ao criar um módulo novo: adicionar a entrada aqui E a ModuleRoute
/// correspondente no HomeModule.
const Map<String, String> interfaceRoutes = {
  'countries':  '/home/countries/',
  'states':     '/home/states/',
  'cities':     '/home/cities/',
  'interfaces': '/home/interfaces/',
  'privileges': '/home/privileges/',
  'cfop':       '/home/cfop/',
  // Lista de Serviços da LC 116 (catálogo central, módulo Super — D10)
  'service-list': '/home/service-list/',
  // Catálogo FEBRABAN central (módulo Super — decisão 2026-08-04, fecho da
  // decisão 8 da Fase 3; consumo dos clientes segue no lookup bank-accounts)
  'banks':      '/home/banks/',
  'institutions': '/home/institutions/',
  // Interfaces dos clientes (D-PV11, 2026-10-18 — tela do Super delegável pelo Super a usuário da Setes)
  'institution-interfaces': '/home/institution-interfaces/',
  // Meu Estabelecimento (menu Sistema) — CRUD sem lista, institutionId
  // implícito no token (cardinalidade 1 garantida pela API)
  'establishment': '/home/establishment/',
  // Primeiro papel da Fase 3 Entidade Única (cadastro do CLIENTE)
  'customers':  '/home/customers/',
  // Onda 2 — papel Colaborador (hierarquia de papéis, decisão 16)
  'collaborators': '/home/collaborators/',
  // Onda 2 — Vendedor (promoção de colaborador, D1) e Transportadora (D2)
  'salesmen': '/home/salesmen/',
  'carriers': '/home/carriers/',
  // Onda 3 — Fornecedor (espelho do carrier, D1 da Onda 3)
  'providers': '/home/providers/',
  // Categorias de produtos e serviços (cadastro do cliente)
  'categories': '/home/categories/',
  // Formas de pagamento (grupo Financeiro)
  'payment-types': '/home/payment-types/',
  // Plano de Contas (2o cadastro em arvore)
  'financial-plans': '/home/financial-plans/',
  // Regras de Tributação (fase Faturamento Fiscal e Financeiro)
  'tax-rules': '/home/tax-rules/',
  // Contratos de serviço (Módulo Software House)
  'contracts': '/home/contracts/',
  // Contas Bancárias (Módulo Software House, grupo Financeiro)
  'bank-accounts': '/home/bank-accounts/',
  // Carteiras de Cobrança (grupo Financeiro — contratação de cobrança com o
  // banco; o Boleto congela estas taxas/instruções na emissão)
  'bank-charge-agreements': '/home/bank-charge-agreements/',
  // Regras de Recebimento (baixa automática por forma — grupo Financeiro)
  'settlement-rules': '/home/settlement-rules/',
  // Ordens de Serviço (Módulo Software House, grupo Serviços — 1ª tela de processo)
  'service-orders': '/home/service-orders/',
  // Baixa de Títulos (Módulo Software House, grupo Financeiro — 2ª tela de processo)
  'settlements': '/home/settlements/',
  // Boletos (grupo Financeiro — tela de processo: emitir, baixar, cancelar,
  // estornar; prompt_boleto_emitido.md D1–D11)
  'bank-slips': '/home/bank-slips/',
  // Cheques (grupo Financeiro — tela de processo: depositar, descontar,
  // retornar, usar em pagamento, devolver, estornar;
  // prompt_cheque_rastreabilidade.md D1–D10 + D7a–c)
  'checks': '/home/checks/',
  // Abertura/Fechamento de Caixa (grupo Financeiro — tela de SESSÃO/STATUS, W3.2)
  'cashier': '/home/cashier/',
  // Pedido de Venda / Conjugado (grupo Vendas — 3ª tela de processo)
  'orders': '/home/orders/',
  // Devolução de Mercadoria (grupo Vendas — nasce no pedido faturado)
  'order-returns': '/home/order-returns/',
  // Controle de sequência de notas (setes-app:NFE.E1.P3 — D-NE250, D-NE258:
  // a situação de cada número; inutilizar faixa pela nfe-api, só o admin)
  'invoice-sequence-control': '/home/invoice-sequence-control/',
  // Tabelas de Preço e Serviços (prompt_modulo_services.md, D1–D7 2026-09-01 —
  // grupo Cadastros; serviço = tb_product kind='S' + grade de preços)
  'price-lists': '/home/price-lists/',
  'services': '/home/services/',
  // Produtos — mercadoria (prompt_modulo_products.md D-PR3: nome da tabela;
  // ficha de 3 abas Principal/Fiscal/Preços — §10.1, PROD.E2.P2)
  'merchandise': '/home/merchandise/',
  // Regras de Tributação de Serviço (ISS — prompt_regra_tributacao_servico.md,
  // D1–D14: cidade de incidência × item LC 116 → alíquota + código municipal)
  'service-tax-rules': '/home/service-tax-rules/',
  // Módulos de Menu do cliente (camada 2 do menu — D1–D4, 2026-08-04)
  'modules': '/home/modules/',
  // Painel Sistema/Admin de campos configuráveis (Fase 2, decisão 6)
  'interface-fields': '/home/interface-fields/',
  // Painel de configurações do sistema (Framework de Configurações, dec. 9)
  'interface-configs': '/home/interface-configs/',
  'users':      '/home/users/',
};

/// Navega para o módulo da interface clicada no menu, levando o NOME DA
/// INTERFACE como argumento (título das telas — decisão do Valdo 2026-07-11).
/// Interface sem módulo ainda → placeholder '/home/pending/'.
void navigateToInterface(MenuInterface item) {
  // Privilégios da interface escolhida ficam à disposição das telas
  // (decisão 21 — 1º consumidor: "Cancelar nota", D12 do cancelamento).
  CurrentInterface.value = item;
  final title =
      trCatalog(item.i18nKey, item.description, prefix: 'menu.interfaces');

  // "Configurações Gerais" (decisão 3 do Framework de Configurações) é a
  // interface DONA das configs sem tela própria — não tem módulo: o clique
  // abre o painel de configurações já filtrado nela (mesmo caminho da
  // engrenagem das listas).
  if (item.i18nKey == 'general-configs') {
    Modular.to.navigate('/home/interface-configs/', arguments: {
      'title': title,
      'moduleKey': 'general-configs',
    });
    return;
  }

  final route = interfaceRoutes[item.i18nKey];
  if (route != null) {
    Modular.to.navigate(route, arguments: title);
  } else {
    Modular.to.navigate('/home/pending/',
        arguments: item.i18nKey ?? item.description);
  }
}
