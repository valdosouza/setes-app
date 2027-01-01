// setes-app:CONV.E1.P1 (Vault: projetos/setes-app/SUBJECT/AUTH/ficha-conv-e1-p1-cadastro-existente.md §6, mudança 2; D-UC24): as
// etapas da inclusão no bloc. "Novo" abre a etapa do e-mail; o "Continuar" faz só a 1ª chamada da admissão — o login existente vira
// convite e o formulário abre no ramo convidado (o usuário lido da auth-api, nome nulo, convite pendente — A-UC4); o e-mail novo abre a
// etapa de nome, apelido e senha, nada gravado. O rig das duas APIs registra as chamadas; nada fala com servidor.

import 'package:flutter_test/flutter_test.dart';
import 'package:setes_web/app/modules/users/data/repository/user_repository_impl.dart';
import 'package:setes_web/app/modules/users/domain/usecase/user_get.dart';
import 'package:setes_web/app/modules/users/domain/usecase/user_getlist.dart';
import 'package:setes_web/app/modules/users/domain/usecase/user_post.dart';
import 'package:setes_web/app/modules/users/domain/usecase/user_probe.dart';
import 'package:setes_web/app/modules/users/domain/usecase/user_put.dart';
import 'package:setes_web/app/modules/users/presentation/bloc/user_bloc.dart';
import 'package:setes_web/app/shared/users/datasource/user_datasource.dart';
import 'package:setes_web/app/shared/users/datasource/user_person_datasource.dart';
import 'package:setes_web/app/shared/users/entity/user_entity.dart';
import 'package:setes_web/app/shared/users/user_admission.dart';

import 'support/two_api_rig.dart';
import 'support/memory_preferences.dart';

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

UserBloc _bloc(TwoApiRig rig) {
  final repository = UserRepositoryImpl(datasource: UserDatasourceImpl(client: rig.auth), admission: _admission(rig));
  return UserBloc(
    getlist: UserGetlist(repository: repository),
    get: UserGet(repository: repository),
    post: UserPost(repository: repository),
    put: UserPut(repository: repository),
    probe: UserProbe(repository: repository),
    sortPreference: MemoryPreferences().listSort(),
  );
}

/// Deixa o bloc e as respostas do MockClient andarem (teste sem widget: tempo real, curto).
Future<void> _settle() async {
  for (var i = 0; i < 10; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

/// Roda [act] no bloc e devolve os estados emitidos.
Future<List<UserState>> _run(UserBloc bloc, void Function(UserBloc) act) async {
  final states = <UserState>[];
  final sub = bloc.stream.listen(states.add);
  act(bloc);
  await _settle();
  await sub.cancel();
  return states;
}

void main() {
  group('o bloc (D-UC24): as etapas da inclusão', () {
    test('"Novo" abre a etapa do e-mail', () async {
      final bloc = _bloc(TwoApiRig());
      expect(await _run(bloc, (b) => b.add(const UserNewPressed())), [const UserFormState(step: UserFormStep.email)]);
      await bloc.close();
    });

    test('continuar com login existente: o convite, o aviso e o formulário no ramo convidado (nome nulo, convite pendente)', () async {
      final rig = TwoApiRig()
        ..on(_authUsers, 200, _ok({'outcome': 'invited', 'userId': 5, 'invite': 'pending'}))
        ..on('GET http://auth/v1/users/5', 200,
            _ok({'id': 5, 'nameCompany': null, 'nickTrade': null, 'email': 'ana@x.com', 'invite': 'pending', 'active': 'N'}));
      final bloc = _bloc(rig);
      final states = await _run(bloc, (b) => b.add(const UserEmailContinued('ana@x.com')));
      expect(states, hasLength(3));
      expect(states[0], const UserFormState(step: UserFormStep.email, email: 'ana@x.com', saving: true));
      expect(states[1], const UserActionSuccess('forms.user.inviteSaved'));
      final owner = (states[2] as UserFormState).editing!;
      expect([owner.id, owner.invitePending, owner.nameCompany, owner.nickTrade], [5, true, '', '']);
      expect(rig.lines, [_authUsers, 'GET http://auth/v1/users/5'], reason: 'nada no setes-api');
      await bloc.close();
    });

    test('continuar com e-mail novo: a etapa de nome, apelido e senha com o e-mail digitado, nada gravado', () async {
      final rig = TwoApiRig()..on(_authUsers, 409, _actorRequired);
      final bloc = _bloc(rig);
      final states = await _run(bloc, (b) => b.add(const UserEmailContinued('nova@x.com')));
      expect(states, [
        const UserFormState(step: UserFormStep.email, email: 'nova@x.com', saving: true),
        const UserFormState(step: UserFormStep.newCredential, email: 'nova@x.com'),
      ]);
      expect(rig.lines, [_authUsers]);
      await bloc.close();
    });

    test('a sonda falha: a falha vai à ponte e a etapa do e-mail volta com o que foi digitado', () async {
      final rig = TwoApiRig()..on(_authUsers, 409, {'ok': false, 'error': 'E-mail já usado como login de outro usuário'});
      final bloc = _bloc(rig);
      final states = await _run(bloc, (b) => b.add(const UserEmailContinued('super@setes.com.br')));
      expect(states, hasLength(3));
      expect(states[1], isA<UserActionFailure>());
      expect(states[2], const UserFormState(step: UserFormStep.email, email: 'super@setes.com.br'));
      await bloc.close();
    });

    test('a 2ª chamada que falha (P-AUTH-11) fica na etapa de nome, apelido e senha, com o ator', () async {
      final rig = TwoApiRig()
        ..on(_authUsers, 409, _actorRequired)
        ..on('POST http://erp/api/users', 201, _ok({'id': 41}))
        ..on(_authUsers, 503, {'ok': false, 'error': 'Indisponível'});
      final bloc = _bloc(rig);
      const ana = UserEntity(nameCompany: 'Ana Souza', nickTrade: 'Ana', email: 'ana@x.com', password: 'Senha#2026x');
      final states = await _run(bloc, (b) => b.add(const UserSaveRequested(user: ana, creating: true)));
      final last = states.last as UserFormState;
      expect([last.step, last.pendingActorId], [UserFormStep.newCredential, 41]);
      await bloc.close();
    });
  });
}
