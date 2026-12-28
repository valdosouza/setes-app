// setes-app:CONV.E1.P1 (Vault: projetos/setes-app/SUBJECT/AUTH/ficha-conv-e1-p1-cadastro-existente.md §6, mudanças 1 e 2; D-UC24):
// a inclusão pede primeiro só o e-mail. O "Continuar" faz SÓ a 1ª chamada da admissão (auth-api `src/users/users.service.ts:106-139`):
// o e-mail que já é login vira convite ali; o e-mail novo responde 409 ACTOR_REQUIRED e nada é gravado (nada no setes-api). As
// entidades leem o estado do convite do vínculo em foco (`invite`). O rig das duas APIs registra as chamadas; nada fala com servidor.

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:setes_web/app/shared/users/datasource/user_datasource.dart';
import 'package:setes_web/app/shared/users/datasource/user_person_datasource.dart';
import 'package:setes_web/app/shared/users/entity/user_entity.dart';
import 'package:setes_web/app/shared/users/user_admission.dart';

import 'support/two_api_rig.dart';

const _authUsers = 'POST http://auth/v1/users';

Map<String, Object> _ok(Object data) => {'ok': true, 'data': data};

UserAdmission _admission(TwoApiRig rig) =>
    UserAdmission(access: UserDatasourceImpl(client: rig.auth), person: UserPersonDatasourceImpl(client: rig.erp));

const _actorRequired = {
  'ok': false,
  'error': 'Sem credencial com este e-mail',
  'code': 'ACTOR_REQUIRED',
  'fields': [
    {'field': 'email', 'message': 'Sem credencial com este e-mail'},
  ],
};

void main() {
  group('a sonda do "Continuar" (D-UC24): só a 1ª chamada', () {
    test('e-mail que já é login: devolve o dono, uma chamada só, nada no setes-api', () async {
      final rig = TwoApiRig()..on(_authUsers, 200, _ok({'outcome': 'invited', 'userId': 5, 'invite': 'pending'}));
      expect(await _admission(rig).probe('ana@x.com'), 5);
      expect(rig.pairs, [
        [_authUsers, {'email': 'ana@x.com'}],
      ]);
    });

    test('e-mail novo: 409 ACTOR_REQUIRED → nulo, nada gravado, nada no setes-api', () async {
      final rig = TwoApiRig()..on(_authUsers, 409, _actorRequired);
      expect(await _admission(rig).probe('nova@x.com'), isNull);
      expect(rig.lines, [_authUsers], reason: 'o setes-api não é chamado: a pessoa só nasce no 2º momento');
    });

    test('409 sem código (a conta de super, D-UC17): sobe como está, nada no setes-api', () async {
      final rig = TwoApiRig()..on(_authUsers, 409, {'ok': false, 'error': 'E-mail já usado como login de outro usuário'});
      await expectLater(_admission(rig).probe('super@setes.com.br'),
          throwsA(isA<Failure>().having((f) => f.statusCode, 'statusCode', 409)));
      expect(rig.lines, [_authUsers]);
    });

    test('409 USER_ALREADY_LINKED (já é usuário deste estabelecimento): sobe com o campo e-mail, nada no setes-api', () async {
      const msg = 'Este e-mail já é usuário deste estabelecimento';
      final rig = TwoApiRig()
        ..on(_authUsers, 409, {
          'ok': false,
          'error': msg,
          'code': 'USER_ALREADY_LINKED',
          'fields': [
            {'field': 'email', 'message': msg},
          ],
        });
      await expectLater(
          _admission(rig).probe('ana@x.com'),
          throwsA(isA<Failure>()
              .having((f) => f.code, 'code', 'USER_ALREADY_LINKED')
              .having((f) => f.fields.map((e) => e.field), 'fields', ['email'])));
      expect(rig.lines, [_authUsers]);
    });
  });

  test('as entidades leem o estado do convite (pending, withdrawn, accepted, nulo)', () {
    for (final (raw, pending) in [('pending', true), ('withdrawn', false), ('accepted', false), (null, false)]) {
      final item = UserListItem.fromJson({'id': 7, 'name': null, 'email': 'ana@x.com', 'active': 'N', 'invite': raw});
      final user = UserEntity.fromJson({'id': 7, 'email': 'ana@x.com', 'active': 'N', 'invite': raw});
      expect([item.invite, item.invitePending, user.invite, user.invitePending], [raw, pending, raw, pending], reason: '$raw');
    }
  });
}
