import 'dart:convert';
import 'dart:io';

import 'package:core/core.dart';
// Carga direta das traduções no teste (sem o widget EasyLocalization) —
// mesmo recurso do invoice_sequence_page_test e do adversarial_lf_gate_test.
// ignore: implementation_imports
import 'package:easy_localization/src/localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/translations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'support/auth_repo_over.dart';

/// setes-app:CONV.E1.P3 mudança 2 (T1): a tela "Escolha o estabelecimento"
/// mostra o perfil de cada empresa traduzido (W1 da frente do usuário
/// convidado: saía `super`/`admin`/`user` cru) e não mostra perfil fora do
/// contrato. O estado de seleção vem de um login simulado, no molde do
/// `_AuthRig` do adversarial_lf_gate_test (copiado: lá ele é privado).
const _base = 'https://api.setes.example';
const _jsonHeaders = {'content-type': 'application/json; charset=utf-8'};

http.Response _r(String body, [int status = 200]) => http.Response(body, status, headers: _jsonHeaders);

const _institutions = '['
    '{"institutionId":1,"schemaName":"setes_a","name":"Empresa A","profile":"admin"},'
    '{"institutionId":2,"schemaName":"setes_b","name":"Empresa B","profile":"user"},'
    '{"institutionId":3,"schemaName":"setes","name":"Setes","profile":"super"},'
    '{"institutionId":4,"schemaName":"setes_d","name":"Empresa D","profile":"regular"}'
    ']';

class _Prefs extends LocalPrefs {
  @override
  Future<bool> getKeepConnected() async => false;
  @override
  Future<void> setKeepConnected(bool value) async {}
  @override
  Future<String?> getSessionToken() async => null;
  @override
  Future<void> setSessionToken(String? token) async {}
  @override
  Future<String?> getRememberedEmail() async => null;
  @override
  Future<void> setRememberedEmail(String? email) async {}
  @override
  Future<int?> getDefaultInstitutionId() async => null;
  @override
  Future<void> setDefaultInstitutionId(int? institutionId) async {}
}

AuthBloc _blocInSelection() {
  final api = ApiClient(
    client: MockClient((req) async => req.url.path == '/v1/login'
        ? _r('{"ok":true,"select":true,"selectionToken":"sel","institutions":$_institutions}')
        : _r('{"error":"rota inexistente no teste"}', 404)),
    baseUrl: _base,
    session: ProductToken(),
  );
  final repo = authRepoOver(api);
  return AuthBloc(
    loginUsecase: LoginUsecase(repository: repo),
    selectUsecase: SelectInstitutionUsecase(repository: repo),
    recoveryUsecase: RecoveryPasswordUsecase(repository: repo),
    changePasswordUsecase: ChangePasswordUsecase(repository: repo),
    apiClient: api,
    localPrefs: _Prefs(),
  );
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

void main() {
  setUpAll(() {
    final pt = jsonDecode(File('assets/translations/pt.json').readAsStringSync()) as Map<String, dynamic>;
    Localization.load(const Locale('pt'), translations: Translations(pt));
  });

  testWidgets('cada empresa mostra o perfil traduzido; o perfil fora do contrato não aparece', (tester) async {
    final bloc = _blocInSelection();
    bloc.add(const AuthLoginRequested(email: 'a@b.c', password: 'x'));
    await tester.runAsync(() => pumpEventQueue(times: 60));
    expect(bloc.state, isA<AuthNeedsSelection>());

    await tester.pumpWidget(MaterialApp(home: SelectInstitutionPage(bloc: bloc)));
    await _settle(tester);

    for (final name in ['Empresa A', 'Empresa B', 'Setes', 'Empresa D']) {
      expect(find.text(name), findsOneWidget);
    }
    expect(find.text('Administrador'), findsOneWidget);
    expect(find.text('Usuário'), findsOneWidget);
    expect(find.text('Super'), findsOneWidget);
    for (final raw in ['admin', 'user', 'super', 'regular']) {
      expect(find.text(raw), findsNothing, reason: 'o perfil "$raw" não sai cru');
    }

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(bloc.close);
  });
}
