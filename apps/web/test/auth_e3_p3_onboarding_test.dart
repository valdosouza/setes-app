// setes-app:AUTH.E3.P3.T1 (Vault: projetos/setes-app/SUBJECT/AUTH/ficha-auth-e3-p3-usuario-e-onboarding-nas-duas-apis.md §6,
// mudança 5): o onboarding do estabelecimento nas DUAS APIs, na ordem da D-AU25 — o estabelecimento e o schema (setes-api, nasce
// inativo) → o administrador (convite, ou a pessoa no setes-api + o acesso na auth-api) → as interfaces estruturais (auth-api) → a
// ativação (setes-api, que confere o vínculo do admin). A falha DEPOIS do POST abre a edição do estabelecimento criado; a ativação
// pela edição concede antes as estruturais. O rig das duas APIs grava UMA sequência, com o corpo. Nada fala com servidor.

import 'dart:convert';
import 'dart:io';

import 'package:core/core.dart';
import 'package:dartz/dartz.dart' hide Bind;
// ignore: implementation_imports
import 'package:easy_localization/src/localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/translations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:setes_web/app/modules/institutions/data/datasource/institution_datasource.dart';
import 'package:setes_web/app/modules/institutions/data/datasource/institution_license_datasource.dart';
import 'package:setes_web/app/modules/institutions/data/repository/institution_repository_impl.dart';
import 'package:setes_web/app/modules/institutions/domain/entity/object_institution.dart';
import 'package:setes_web/app/modules/institutions/domain/entity/onboarding_failure.dart';
import 'package:setes_web/app/modules/institutions/domain/usecase/institution_delete.dart';
import 'package:setes_web/app/modules/institutions/domain/usecase/institution_get.dart';
import 'package:setes_web/app/modules/institutions/domain/usecase/institution_getlist.dart';
import 'package:setes_web/app/modules/institutions/domain/usecase/institution_post.dart';
import 'package:setes_web/app/modules/institutions/domain/usecase/institution_put.dart';
import 'package:setes_web/app/modules/institutions/presentation/bloc/institution_bloc.dart';
import 'package:setes_web/app/shared/entity/domain/object_entity_fiscal.dart';
import 'package:setes_web/app/shared/users/datasource/user_datasource.dart';
import 'package:setes_web/app/shared/users/datasource/user_person_datasource.dart';
import 'package:setes_web/app/shared/users/user_admission.dart';

import 'support/memory_preferences.dart';
import 'support/two_api_rig.dart';

const _erpInstitutions = 'POST http://erp/api/institutions';
const _authUsers = 'POST http://auth/v1/users';
const _erpUsers = 'POST http://erp/api/users';
const _structural = 'POST http://auth/v1/institutions/7/structural-interfaces';
const _get7 = 'GET http://erp/api/institutions/7';
const _put7 = 'PUT http://erp/api/institutions/7';

/// O rascunho da inclusão, com o administrador informado na tela.
const _draft = ObjectInstitution(
  schemaName: 'setes_cliente_novo',
  nameCompany: 'CLIENTE NOVO LTDA',
  nickTrade: 'Cliente Novo',
  personType: 'J',
  company: CompanyData(cnpj: '11222333000181'),
  admin: InstitutionAdmin(nameCompany: 'Dono', nickTrade: 'Dono', email: 'dono@cliente.com.br', password: 'Gestao#2027Forte'),
  sourceKind: 'W',
);

/// O estabelecimento 7 como o `GET /api/institutions/7` responde, recém-criado: inativo (cópia própria do molde de
/// `institution_source_kind_test.dart`, com `active: 'N'`).
const _apiJson7 = <String, dynamic>{
  'id': 7,
  'schemaName': 'setes_cliente_novo',
  'active': 'N',
  'sourceKind': 'W',
  'transitionEndedAt': null,
  'transitionEndedBy': null,
  'transitionEndedByName': null,
  'entity': {'nameCompany': 'CLIENTE NOVO LTDA', 'nickTrade': 'Cliente Novo'},
  'personType': 'J',
  'company': {'cnpj': '11222333000181'},
  'addresses': [],
  'phones': [],
  'socialMedia': [],
};

Map<String, Object> _ok(Object data) => {'ok': true, 'data': data};

const _actorRequired = {
  'ok': false,
  'error': 'Sem credencial com este e-mail',
  'code': 'ACTOR_REQUIRED',
  'fields': [
    {'field': 'email', 'message': 'Sem credencial com este e-mail'},
  ],
};

const _firstBody = {'email': 'dono@cliente.com.br', 'institutionId': 7, 'kind': 'admin', 'onboarding': true};
const _secondBody = {
  'userId': 41,
  'email': 'dono@cliente.com.br',
  'password': 'Gestao#2027Forte',
  'institutionId': 7,
  'kind': 'admin',
};

InstitutionRepositoryImpl _repository(TwoApiRig rig) => InstitutionRepositoryImpl(
      datasource: InstitutionDatasourceImpl(client: rig.erp),
      license: InstitutionLicenseDatasource(client: rig.auth),
      admission:
          UserAdmission(access: UserDatasourceImpl(client: rig.auth), person: UserPersonDatasourceImpl(client: rig.erp)),
    );

/// O POST do estabelecimento respondido (201, o 7 inativo).
TwoApiRig _created() => TwoApiRig()..on(_erpInstitutions, 201, _ok({'id': 7, 'schemaName': 'setes_cliente_novo', 'active': 'N'}));

/// O e-mail novo: 409 ACTOR_REQUIRED, a pessoa 41 no setes-api e a 2ª chamada com [second] (status, corpo).
void _newAdmin(TwoApiRig rig, (int, Object) second) => rig
  ..on(_authUsers, 409, _actorRequired)
  ..on(_erpUsers, 201, _ok({'id': 41}))
  ..on(_authUsers, second.$1, second.$2);

/// As estruturais, o GET do 7 e o PUT da ativação respondidos.
void _rest(TwoApiRig rig) => rig
  ..on(_structural, 200, _ok({'catalog': 4, 'created': 4, 'missingKeys': <String>[]}))
  ..on(_get7, 200, _ok(_apiJson7))
  ..on(_put7, 200, {'ok': true});

Map<String, dynamic> _translations(String lang) =>
    jsonDecode(File('assets/translations/$lang.json').readAsStringSync()) as Map<String, dynamic>;

Future<void> _settle() async {
  for (var i = 0; i < 10; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

Matcher _onboarding({required int? actorId, String? code}) => isA<OnboardingFailure>()
    .having((f) => f.institutionId, 'institutionId', 7)
    .having((f) => f.actorId, 'actorId', actorId)
    .having((f) => f.code, 'code', code);

void main() {
  setUpAll(() => Localization.load(const Locale('pt'), translations: Translations(_translations('pt'))));

  group('o onboarding (T1): o estabelecimento, o administrador, as estruturais e a ativação', () {
    test('a ordem inteira, com o e-mail novo: setes-api → auth-api → setes-api → auth-api → auth-api → setes-api → setes-api', () async {
      final rig = _created();
      _newAdmin(rig, (201, _ok({'outcome': 'admitted', 'userId': 41})));
      _rest(rig);
      expect(await _repository(rig).post(_draft), const Right<Failure, int>(7));
      expect(rig.lines, [_erpInstitutions, _authUsers, _erpUsers, _authUsers, _structural, _get7, _put7]);
      final institutionBody = rig.calls[0].body as Map<String, dynamic>;
      expect(institutionBody.containsKey('admin'), isFalse, reason: 'o setes-api não tem mais o admin no POST');
      expect(rig.calls[1].body, _firstBody);
      expect(rig.calls[2].body, {'nameCompany': 'Dono', 'nickTrade': 'Dono', 'email': 'dono@cliente.com.br'});
      expect(rig.calls[3].body, _secondBody, reason: 'a 2ª chamada sem o onboarding (o corpo dela é estrito)');
      expect((rig.calls[6].body as Map<String, dynamic>)['active'], 'S');
    });

    test('o e-mail do admin já é login: convite — sem a pessoa nem a 2ª chamada; o resto igual', () async {
      final rig = _created()..on(_authUsers, 200, _ok({'outcome': 'invited', 'userId': 5, 'invite': 'pending'}));
      _rest(rig);
      expect(await _repository(rig).post(_draft), const Right<Failure, int>(7));
      expect(rig.lines, [_erpInstitutions, _authUsers, _structural, _get7, _put7]);
      expect(rig.calls[1].body, _firstBody);
    });

    test('a 1ª chamada recusa (ex.: a conta de super, D-UC22): nem estruturais nem ativação; OnboardingFailure do 7', () async {
      final rig = _created()
        ..on(_authUsers, 409, {
          'ok': false,
          'error': 'Conta de super não vira administrador pelo onboarding',
          'fields': [
            {'field': 'admin.email', 'message': 'Conta de super'},
          ],
        });
      final result = await _repository(rig).post(_draft);
      expect(result.fold((f) => f, (_) => null), _onboarding(actorId: null));
      expect(rig.lines, [_erpInstitutions, _authUsers]);
    });

    test('a 2ª chamada falha: OnboardingFailure com o 7 e a pessoa 41; nem estruturais nem ativação', () async {
      final rig = _created();
      _newAdmin(rig, (503, {'ok': false, 'error': 'Indisponível'}));
      final result = await _repository(rig).post(_draft);
      expect(result.fold((f) => f, (_) => null), _onboarding(actorId: 41));
      expect(rig.lines, [_erpInstitutions, _authUsers, _erpUsers, _authUsers]);
    });

    test('as estruturais falham: sem GET nem PUT; OnboardingFailure do 7', () async {
      final rig = _created()..on(_authUsers, 200, _ok({'outcome': 'invited', 'userId': 5, 'invite': 'pending'}));
      rig.on(_structural, 503, {'ok': false, 'error': 'Indisponível'});
      final result = await _repository(rig).post(_draft);
      expect(result.fold((f) => f, (_) => null), _onboarding(actorId: null));
      expect(rig.lines, [_erpInstitutions, _authUsers, _structural]);
    });

    test('a ativação recusa (422 INSTITUTION_WITHOUT_ADMIN): OnboardingFailure do 7 com o código da recusa', () async {
      final rig = _created()..on(_authUsers, 200, _ok({'outcome': 'invited', 'userId': 5, 'invite': 'pending'}));
      rig
        ..on(_structural, 200, _ok({'catalog': 4, 'created': 0, 'missingKeys': <String>[]}))
        ..on(_get7, 200, _ok(_apiJson7))
        ..on(_put7, 422, {'ok': false, 'error': 'Sem administrador', 'code': 'INSTITUTION_WITHOUT_ADMIN'});
      final result = await _repository(rig).post(_draft);
      expect(result.fold((f) => f, (_) => null), _onboarding(actorId: null, code: 'INSTITUTION_WITHOUT_ADMIN'));
      expect(rig.lines, [_erpInstitutions, _authUsers, _structural, _get7, _put7]);
    });

    test('o GET do criado falha: OnboardingFailure do 7, sem PUT', () async {
      final rig = _created()..on(_authUsers, 200, _ok({'outcome': 'invited', 'userId': 5, 'invite': 'pending'}));
      rig
        ..on(_structural, 200, _ok({'catalog': 4, 'created': 4, 'missingKeys': <String>[]}))
        ..on(_get7, 500, {'ok': false, 'error': 'Falha', 'ref': 'ab12'});
      final result = await _repository(rig).post(_draft);
      expect(result.fold((f) => f, (_) => null), _onboarding(actorId: null));
      expect(rig.lines, [_erpInstitutions, _authUsers, _structural, _get7]);
    });

    test('o POST do estabelecimento falha: a falha sobe como está (não é de onboarding — nada foi criado)', () async {
      final rig = TwoApiRig()..on(_erpInstitutions, 409, {'ok': false, 'error': 'Schema em uso'});
      final result = await _repository(rig).post(_draft);
      expect(result.fold((f) => f, (_) => null),
          isA<Failure>().having((f) => f is OnboardingFailure, 'OnboardingFailure', isFalse).having((f) => f.statusCode, 'status', 409));
      expect(rig.lines, [_erpInstitutions]);
    });
  });

  group('a ativação pela edição (derivação do §3 da ficha): as estruturais antes do PUT', () {
    test('gravado inativo e ativo no rascunho: as estruturais e depois o PUT', () async {
      final rig = TwoApiRig();
      final activated = ObjectInstitution.fromJson(_apiJson7).copyWith(active: true);
      expect(await _repository(rig).put(activated), const Right<Failure, Unit>(unit));
      expect(rig.lines, [_structural, _put7]);
    });

    test('gravado ativo, ou inativo que continua inativo: só o PUT', () async {
      final rig = TwoApiRig();
      await _repository(rig).put(ObjectInstitution.fromJson({..._apiJson7, 'active': 'S'}));
      await _repository(rig).put(ObjectInstitution.fromJson(_apiJson7));
      expect(rig.lines, [_put7, _put7]);
    });
  });

  group('o bloc: a falha do onboarding abre a EDIÇÃO do criado, nunca refaz o POST', () {
    InstitutionBloc bloc(InstitutionRepositoryImpl repository) => InstitutionBloc(
          getlist: InstitutionGetlist(repository: repository),
          get: InstitutionGet(repository: repository),
          post: InstitutionPost(repository: repository),
          put: InstitutionPut(repository: repository),
          delete: InstitutionDelete(repository: repository),
          sortPreference: MemoryPreferences().listSort(),
        );

    test('com OnboardingFailure: a falha e o formulário de edição do 7, lido pelo GET', () async {
      final rig = _created();
      _newAdmin(rig, (503, {'ok': false, 'error': 'Indisponível'}));
      rig.on(_get7, 200, _ok(_apiJson7));
      final subject = bloc(_repository(rig));
      final states = <InstitutionBlocState>[];
      final sub = subject.stream.listen(states.add);
      subject.add(const InstitutionSaveRequested(draft: _draft, creating: true));
      await _settle();
      expect(states, hasLength(3));
      expect(states[0], const InstitutionFormState(draft: _draft, creating: true, saving: true));
      expect((states[1] as InstitutionActionFailure).failure, _onboarding(actorId: 41));
      expect(states[2], InstitutionFormState(draft: ObjectInstitution.fromJson(_apiJson7), creating: false));
      expect(rig.lines.where((line) => line == _erpInstitutions), hasLength(1));
      await sub.cancel();
      await subject.close();
    });

    test('se o GET do criado falhar: a falha do onboarding e a volta à lista (o 7 aparece nela, inativo)', () async {
      final rig = _created()
        ..on(_authUsers, 409, {'ok': false, 'error': 'Conflito'})
        ..on(_get7, 500, {'ok': false, 'error': 'Falha', 'ref': 'ab12'})
        ..on('GET http://erp/api/institutions', 200, {'ok': true, 'data': <Object>[], 'page': 1, 'pageSize': 20, 'total': 0});
      final subject = bloc(_repository(rig));
      final states = <InstitutionBlocState>[];
      final sub = subject.stream.listen(states.add);
      subject.add(const InstitutionSaveRequested(draft: _draft, creating: true));
      await _settle();
      expect((states[1] as InstitutionActionFailure).failure, _onboarding(actorId: null));
      expect(states.whereType<InstitutionFormState>().where((s) => !s.saving), isEmpty, reason: 'sem formulário para refazer o POST');
      expect(states.last, isA<InstitutionListState>().having((s) => s.loading, 'loading', isFalse));
      expect(rig.lines.where((line) => line == _erpInstitutions), hasLength(1));
      await sub.cancel();
      await subject.close();
    });
  });

  group('a mensagem: os códigos à frente da falha', () {
    test('onboardingNotice traz o estabelecimento e, com a pessoa pendente, o código dela; outra falha não tem prefixo', () {
      final plain = onboardingNotice(OnboardingFailure(institutionId: 7, cause: const Failure(message: 'x')));
      expect(plain, contains('7'));
      expect(plain, isNot(contains('forms.institution')), reason: 'traduzido, não a chave');
      final withActor = onboardingNotice(OnboardingFailure(institutionId: 7, actorId: 41, cause: const Failure(message: 'x')));
      expect(withActor, allOf(contains('7'), contains('41')));
      expect(onboardingNotice(const Failure(message: 'x')), isNull);
    });

    test('as chaves novas existem nas duas línguas, não vazias, com um {} para o código', () {
      for (final lang in ['pt', 'en']) {
        final institution = (_translations(lang)['forms'] as Map)['institution'] as Map;
        for (final key in ['onboardingIncomplete', 'onboardingActorPending']) {
          final text = institution[key] as String?;
          expect(text?.trim(), isNotEmpty, reason: '$lang.$key');
          expect(RegExp(r'\{\}').allMatches(text!).length, 1, reason: '$lang.$key');
        }
      }
    });
  });
}
