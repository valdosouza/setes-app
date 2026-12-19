// setes-app:AUTH.E3.P3.T1 e T2 (Vault: projetos/setes-app/SUBJECT/AUTH/ficha-auth-e3-p3-usuario-e-onboarding-nas-duas-apis.md §6,
// mudanças 2 e 3): criar e editar usuário nas DUAS APIs, na ordem da D-AU25 — o app compõe; cada API grava na própria transação.
// Criar: a auth-api diz se o e-mail já é login (convite) → o setes-api cria a pessoa e o ator → a auth-api grava a credencial e o
// vínculo. Editar: a pessoa no setes-api → o "ativo" e a 1ª senha na auth-api (`PUT /v1/users/:id`). O rig das duas APIs grava UMA
// sequência de chamadas, com o corpo; as respostas são as do contrato (auth-api `src/users/users.routes.ts`, setes-api
// `src/modules/users/users.dto.ts`). Nada fala com servidor.

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:setes_web/app/shared/users/datasource/user_datasource.dart';
import 'package:setes_web/app/shared/users/datasource/user_person_datasource.dart';
import 'package:setes_web/app/shared/users/entity/user_entity.dart';
import 'package:setes_web/app/shared/users/user_admission.dart';

import 'support/two_api_rig.dart';

const _authUsers = 'POST http://auth/v1/users';
const _erpUsers = 'POST http://erp/api/users';
const _erpUser9 = 'PUT http://erp/api/users/9';
const _authUser9 = 'PUT http://auth/v1/users/9';

const _ana = UserEntity(nameCompany: 'Ana Souza', nickTrade: 'Ana', email: 'ana@x.com', password: 'Senha#2026x');
const _person = {'nameCompany': 'Ana Souza', 'nickTrade': 'Ana', 'email': 'ana@x.com'};

Map<String, Object> _ok(Object data) => {'ok': true, 'data': data};

/// O 409 da 1ª chamada para o e-mail que ainda não é login (auth-api `src/users/users.service.ts:113-116`).
const _actorRequired = {
  'ok': false,
  'error': 'Sem credencial com este e-mail',
  'code': 'ACTOR_REQUIRED',
  'fields': [
    {'field': 'email', 'message': 'Sem credencial com este e-mail'},
  ],
};

UserAdmission _admission(TwoApiRig rig) =>
    UserAdmission(access: UserDatasourceImpl(client: rig.auth), person: UserPersonDatasourceImpl(client: rig.erp));

void main() {
  group('criar (T1): a auth-api, o setes-api e a auth-api de novo', () {
    test('e-mail que já é login: só a 1ª chamada — vira convite, nada no setes-api', () async {
      final rig = TwoApiRig()..on(_authUsers, 200, _ok({'outcome': 'invited', 'userId': 5, 'invite': 'pending'}));
      expect(await _admission(rig).admit(_ana, institutionId: 3, kind: 'user'), (invited: true, userId: 5));
      expect(rig.pairs, [
        [_authUsers, {'email': 'ana@x.com', 'institutionId': 3, 'kind': 'user'}],
      ]);
    });

    test('e-mail novo: 409 ACTOR_REQUIRED → a pessoa no setes-api → a credencial e o vínculo na auth-api', () async {
      final rig = TwoApiRig()
        ..on(_authUsers, 409, _actorRequired)
        ..on(_erpUsers, 201, _ok({'id': 41}))
        ..on(_authUsers, 201, _ok({'outcome': 'admitted', 'userId': 41}));
      expect(await _admission(rig).admit(_ana, institutionId: 3, kind: 'user'), (invited: false, userId: 41));
      expect(rig.pairs, [
        [_authUsers, {'email': 'ana@x.com', 'institutionId': 3, 'kind': 'user'}],
        [_erpUsers, _person],
        [
          _authUsers,
          {'userId': 41, 'email': 'ana@x.com', 'password': 'Senha#2026x', 'institutionId': 3, 'kind': 'user'},
        ],
      ]);
    });

    test('a 1ª recusa com outro 4xx para nela: 409 sem código e 400 REQUIRED_FIELDS sobem como estão, nada no setes-api', () async {
      final conflict = TwoApiRig()..on(_authUsers, 409, {'ok': false, 'error': 'Conflito'});
      await expectLater(
          _admission(conflict).admit(_ana, institutionId: 3, kind: 'user'),
          throwsA(isA<Failure>()
              .having((f) => f is AdmissionFailure, 'AdmissionFailure', isFalse)
              .having((f) => f.statusCode, 'statusCode', 409)
              .having((f) => f.code, 'code', isNull)));
      expect(conflict.lines, [_authUsers]);

      final required = TwoApiRig()
        ..on(_authUsers, 400, {
          'ok': false,
          'error': 'Campos obrigatórios',
          'code': 'REQUIRED_FIELDS',
          'fields': [
            {'field': 'email', 'message': 'Obrigatório'},
          ],
        });
      await expectLater(
          _admission(required).admit(_ana),
          throwsA(isA<Failure>()
              .having((f) => f.code, 'code', 'REQUIRED_FIELDS')
              .having((f) => f.fields, 'fields', const [FailureField(field: 'email', message: 'Obrigatório')])));
      expect(required.lines, [_authUsers]);
    });

    test('o setes-api recusa a pessoa (409): não há 2ª chamada, e a falha não é de admissão', () async {
      final rig = TwoApiRig()
        ..on(_authUsers, 409, _actorRequired)
        ..on(_erpUsers, 409, {
          'ok': false,
          'error': 'E-mail já usado como login de outro usuário',
          'fields': [
            {'field': 'email', 'message': 'E-mail já usado'},
          ],
        });
      await expectLater(
          _admission(rig).admit(_ana, institutionId: 3, kind: 'user'),
          throwsA(isA<Failure>()
              .having((f) => f is AdmissionFailure, 'AdmissionFailure', isFalse)
              .having((f) => f.statusCode, 'statusCode', 409)));
      expect(rig.lines, [_authUsers, _erpUsers]);
    });

    test('a 2ª chamada falha: AdmissionFailure com o ator; salvar de novo com ele faz SÓ a 2ª (P-AUTH-11)', () async {
      final rig = TwoApiRig()
        ..on(_authUsers, 409, _actorRequired)
        ..on(_erpUsers, 201, _ok({'id': 41}))
        ..on(_authUsers, 503, {'ok': false, 'error': 'Indisponível', 'ref': 'ab12'});
      await expectLater(
          _admission(rig).admit(_ana, institutionId: 3, kind: 'user'),
          throwsA(isA<AdmissionFailure>()
              .having((f) => f.actorId, 'actorId', 41)
              .having((f) => f.statusCode, 'statusCode', 503)
              .having((f) => f.supportRef, 'supportRef', 'ab12')
              .having((f) => f.message, 'message', 'Indisponível')));
      expect(rig.lines, [_authUsers, _erpUsers, _authUsers]);

      rig
        ..calls.clear()
        ..on(_authUsers, 201, _ok({'outcome': 'admitted', 'userId': 41}));
      expect(await _admission(rig).admit(_ana, institutionId: 3, kind: 'user', actorId: 41), (invited: false, userId: 41));
      expect(rig.pairs, [
        [
          _authUsers,
          {'userId': 41, 'email': 'ana@x.com', 'password': 'Senha#2026x', 'institutionId': 3, 'kind': 'user'},
        ],
      ]);
    });

    test('onboarding: a marca vai só na 1ª chamada (o corpo da 2ª é estrito)', () async {
      final rig = TwoApiRig()
        ..on(_authUsers, 409, _actorRequired)
        ..on(_erpUsers, 201, _ok({'id': 41}))
        ..on(_authUsers, 201, _ok({'outcome': 'admitted', 'userId': 41}));
      await _admission(rig).admit(_ana, institutionId: 7, kind: 'admin', onboarding: true);
      expect(rig.pairs, [
        [_authUsers, {'email': 'ana@x.com', 'institutionId': 7, 'kind': 'admin', 'onboarding': true}],
        [_erpUsers, _person],
        [
          _authUsers,
          {'userId': 41, 'email': 'ana@x.com', 'password': 'Senha#2026x', 'institutionId': 7, 'kind': 'admin'},
        ],
      ]);
    });
  });

  group('editar (T2): a pessoa no setes-api, o "ativo" e a 1ª senha na auth-api', () {
    test('"ativo": o PUT da pessoa e depois o PUT do vínculo, com o estabelecimento alvo', () async {
      final rig = TwoApiRig();
      await _admission(rig).edit(
          const UserEntity(id: 9, nameCompany: 'Ana Souza', nickTrade: 'Ana', email: 'ana@x.com', active: false),
          institutionId: 3);
      expect(rig.pairs, [
        [_erpUser9, _person],
        [_authUser9, {'active': 'N', 'institutionId': 3}],
      ]);
    });

    test('a 1ª senha vai com o e-mail de login; com o "ativo", no mesmo PUT', () async {
      final rig = TwoApiRig();
      await _admission(rig).edit(
          const UserEntity(id: 9, nameCompany: 'Ana Souza', nickTrade: 'Ana', email: 'ana@x.com', password: 'Senha#2026x'));
      await _admission(rig).edit(
          const UserEntity(
              id: 9, nameCompany: 'Ana Souza', nickTrade: 'Ana', email: 'ana@x.com', password: 'Senha#2026x', active: true),
          institutionId: 3);
      expect(rig.pairs, [
        [_erpUser9, _person],
        [_authUser9, {'password': 'Senha#2026x', 'email': 'ana@x.com'}],
        [_erpUser9, _person],
        [_authUser9, {'active': 'S', 'institutionId': 3, 'password': 'Senha#2026x', 'email': 'ana@x.com'}],
      ]);
    });

    test('sem "ativo" nem senha (o super na tela global, a senha em branco): só o setes-api', () async {
      final rig = TwoApiRig();
      await _admission(rig).edit(
          const UserEntity(id: 9, nameCompany: 'Ana Souza', nickTrade: 'Ana', email: 'ana@x.com', password: ''),
          institutionId: 3);
      expect(rig.pairs, [
        [_erpUser9, _person],
      ]);
    });

    test('o setes-api recusa: nada na auth-api', () async {
      final rig = TwoApiRig()..on(_erpUser9, 422, {'ok': false, 'error': 'Nome obrigatório'});
      await expectLater(
          _admission(rig).edit(
              const UserEntity(id: 9, nameCompany: '', nickTrade: 'Ana', email: 'ana@x.com', active: false),
              institutionId: 3),
          throwsA(isA<Failure>().having((f) => f.statusCode, 'statusCode', 422)));
      expect(rig.lines, [_erpUser9]);
    });

    test('a auth-api recusa: a falha dela volta como está', () async {
      final rig = TwoApiRig()
        ..on(_authUser9, 409, {
          'ok': false,
          'error': 'Depois de criada a credencial, só o próprio usuário troca a senha',
          'code': 'PASSWORD_OWNER_ONLY',
        });
      await expectLater(
          _admission(rig).edit(
              const UserEntity(id: 9, nameCompany: 'Ana Souza', nickTrade: 'Ana', email: 'ana@x.com', password: 'Senha#2026x')),
          throwsA(isA<Failure>().having((f) => f.code, 'code', 'PASSWORD_OWNER_ONLY')));
      expect(rig.lines, [_erpUser9, _authUser9]);
    });
  });
}
