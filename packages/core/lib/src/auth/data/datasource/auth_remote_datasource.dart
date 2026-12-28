import '../../../shared/http/api_client.dart';
import '../model/login_result_model.dart';

/// data implementa o que domain define (decisão 12).
///
/// Fala SÓ com a auth-api (AUTH.E3.P1, D-AU1/D-AU7; D-F4 — datasource dedicado
/// por API): login, seleção de estabelecimento, recuperação e troca de senha em
/// `/v1/…`. A identificação do usuário logado (`/api/core/me`, com o
/// `session-context`) é do setes-api: [SessionMeDatasource].
class AuthRemoteDatasource {
  const AuthRemoteDatasource({required this.client});

  final AuthApiClient client;

  Future<LoginResultModel> login(String email, String password) async {
    final json = envelopeOk(await client.post('/v1/login', {
      'email': email,
      'password': password,
    }), service: 'auth-api');
    final result = LoginResultModel.fromJson(json);
    // LD-ADV-01 (gate adversarial do último delta, MEDIUM — a regra da D-F210): um 200 sem token E sem token de seleção (página de proxy,
    // `{ok:true}`) não é login — antes passava como sucesso com token nulo e o AuthBloc girava para sempre (`session.token!`)
    // LE-ADV-01/LE-ADV-03 (gate do delta 60df1df..5f6d3be — a mesma regra): token VAZIO conta como ausente (o ProductToken grava "" como
    // nulo e a guarda voltava ao login mudo), e a seleção sem NENHUM estabelecimento não é seleção (a tela abria vazia, sem saída)
    final hasToken = (result.token ?? '').isNotEmpty;
    final hasSelection = (result.selectionToken ?? '').isNotEmpty;
    if (!hasToken && !hasSelection) {
      throw invalidResponseFailure('login sem token nem selectionToken', service: 'auth-api');
    }
    if (!hasToken && result.institutions.isEmpty) {
      throw invalidResponseFailure('seleção de estabelecimento sem estabelecimentos', service: 'auth-api');
    }
    return result;
  }

  Future<String> selectInstitution(String selectionToken, int institutionId) async {
    final json = envelopeOk(await client.post(
      '/v1/select-institution',
      {'institutionId': institutionId},
      overrideToken: selectionToken,
    ), service: 'auth-api');
    return json['token'] as String;
  }

  /// Fluxo weberpsetes: gera código de recuperação (enviado por e-mail).
  Future<void> recoveryPassword(String email) async {
    envelopeOk(await client.post('/v1/recovery-password', {'email': email}), service: 'auth-api');
  }

  /// Troca a senha com o código recebido. Senha em texto puro por HTTPS —
  /// o hash é aplicado NO BACKEND (decisão 2 da Fase 2).
  ///
  /// CONHECIMENTO NEGATIVO (D-F218 = Q-LE1 (a), Valdo 2026-10-14): a troca NÃO é idempotente — o servidor consome o código
  /// (`activation_key = NULL`). Se a senha foi trocada e a resposta chegou ilegível (ou a rede caiu na volta), a nova tentativa dá
  /// "Código inválido" com a senha JÁ trocada; a saída do operador é entrar com a senha nova ou pedir outro código. Idem a recuperação
  /// (um 2º pedido gera código novo e invalida o do 1º e-mail).
  Future<void> changePassword(String email, String code, String newPassword) async {
    envelopeOk(await client.post('/v1/change-password', {
      'email': email,
      'code': code,
      'newPassword': newPassword,
    }), service: 'auth-api');
  }

  /// "Minha senha" do titular LOGADO, passo 1 (CONV.E1.P2; D-UC8/D-UC7): confere a senha atual e manda o código ao e-mail de login
  /// (202). Leva o Bearer da sessão (a rota não está na lista das públicas — `api_client.dart`). A senha atual errada é 422
  /// `MY_PASSWORD_REFUSED` e conta como falha de login (D-UC18) — nunca 401: a sessão segue.
  Future<void> requestMyPasswordCode(String currentPassword) async {
    envelopeOk(await client.post('/v1/my-password/code', {'currentPassword': currentPassword}), service: 'auth-api');
  }

  /// "Minha senha", passo 2: o código e a senha nova (200 `{ ok, reauth: true }`). A auth-api derruba as sessões abertas antes da
  /// troca, ESTA inclusive (D-EA7): quem chama limpa a sessão e volta ao login. Mesmo conhecimento negativo da troca por código
  /// (D-F218): o código é consumido — resposta perdida na volta = a senha já mudou.
  Future<void> changeMyPassword(String code, String newPassword) async {
    envelopeOk(await client.post('/v1/my-password', {'code': code, 'newPassword': newPassword}), service: 'auth-api');
  }
}
