import 'dart:convert';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// NFE.E1.P1 mudança 1: a nfe-api é um cliente irmão do da nfse-api — o MESMO
/// token do produto, base própria (`NFE_API_URL`) e configuração obrigatória.
void main() {
  http.Response json(int status, Map<String, dynamic> body) =>
      http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

  group('NfeApiClient', () {
    test('lê o MESMO token do produto que os outros clientes e chama a base dele', () async {
      final seen = <Uri, String?>{};
      final mock = MockClient((req) async {
        seen[req.url] = req.headers['Authorization'];
        return json(200, {'ok': true, 'data': {}});
      });
      final session = ProductToken()..value = 'T1';
      final nfe = NfeApiClient(client: mock, baseUrl: 'http://nfe.local', session: session);
      await nfe.get('/v1/nfe/invoices/7');
      expect(seen, {Uri.parse('http://nfe.local/v1/nfe/invoices/7'): 'Bearer T1'});
    });

    test('é irmão e não subtipo do ApiClient nem do NfseApiClient', () {
      final nfe = NfeApiClient(baseUrl: 'http://nfe.local');
      expect(nfe is ApiClient, isFalse);
      expect(nfe is NfseApiClient, isFalse);
    });

    test('envelope ESTRITO: resposta sem { ok } não vira "vazio"', () async {
      final mock = MockClient((req) async => json(200, {'qualquer': 1}));
      final nfe = NfeApiClient(client: mock, baseUrl: 'http://nfe.local');
      await expectLater(nfe.get('/v1/nfe/invoices/7'), throwsA(isA<Failure>()));
    });
  });

  group('NFE_API_URL na configuração', () {
    test('build sem a URL FALHA ALTO: entra em missingConfiguration', () {
      expect(AppConfig.missingConfiguration().any((p) => p.startsWith('NFE_API_URL')), isTrue);
    });

    test('a mesma regra de forma da NFSE_API_URL', () {
      expect(AppConfig.urlProblems('NFE_API_URL', ''), isNotEmpty);
      expect(AppConfig.urlProblems('NFE_API_URL', 'http://nfe.exemplo.com.br'), isNotEmpty);
      expect(AppConfig.urlProblems('NFE_API_URL', 'https://u:p@nfe.exemplo.com.br'), isNotEmpty);
      expect(AppConfig.urlProblems('NFE_API_URL', 'http://localhost:3003'), isEmpty);
      expect(AppConfig.urlProblems('NFE_API_URL', 'https://nfe.exemplo.com.br'), isEmpty);
    });
  });
}
