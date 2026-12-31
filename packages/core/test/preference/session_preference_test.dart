// setes-app:PAG.E2.P1 (SETES-APP#53): a ordem gravada por usuário e por lista,
// lida uma vez por sessão, e que nunca passa de um usuário para o outro.
import 'dart:async';

import 'package:core/core.dart';
import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';

const _name = ListSort(key: 'nickTrade', direction: SortDirection.asc);

/// A API: um mapa de preferências por TOKEN, como o usuário do JWT.
class _Api implements PreferenceRepository {
  _Api(this.session);

  final ProductToken session;
  final byToken = <String?, Map<String, String>>{};
  final saves = <String>[];
  int reads = 0;
  bool fail = false;

  /// Quando presente, a chamada só volta depois dele.
  Completer<void>? readGate;
  Completer<void>? saveGate;

  @override
  Future<Either<Failure, Map<String, String>>> getAll() async {
    reads++;
    final mine = Map.of(byToken[session.value] ?? <String, String>{});
    await readGate?.future;
    return fail ? const Left(NetworkFailure()) : Right(mine);
  }

  @override
  Future<Either<Failure, Unit>> save(String key, String value) async {
    final token = session.value;
    final gate = saveGate;
    saveGate = null;
    await gate?.future;
    if (fail) return const Left(NetworkFailure());
    saves.add('$token $key=$value');
    (byToken[token] ??= {})[key] = value;
    return const Right(unit);
  }
}

void main() {
  late ProductToken session;
  late _Api api;
  late SessionPreferenceRepository repo;
  late ListSortPreference pref;

  setUp(() {
    session = ProductToken()..value = 'ana';
    api = _Api(session);
    repo = SessionPreferenceRepository(
        inner: api, session: session, timeout: const Duration(milliseconds: 200));
    pref = ListSortPreference(
      getPreferences: GetPreferencesUsecase(repository: repo),
      savePreference: SavePreferenceUsecase(repository: repo),
      patience: const Duration(milliseconds: 40),
    );
  });

  test('grava por lista, com a chave da lista, e a visita seguinte acha', () async {
    await pref.saveSort('customers', _name);
    expect(api.saves, ['ana list_sort.customers=nickTrade:asc']);
    expect(await pref.sortOf('customers'), _name);
    expect(await pref.sortOf('orders'), isNull);
  });

  test('a troca aparece na cópia já lida, e voltar à padrão grava vazio', () async {
    api.byToken['ana'] = {'list_sort.customers': 'code:asc'};
    expect((await pref.sortOf('customers'))!.key, 'code');
    await pref.saveSort('customers', _name);
    expect(await pref.sortOf('customers'), _name);
    await pref.saveSort('customers', null);
    expect(api.saves.last, 'ana list_sort.customers=');
    expect(await pref.sortOf('customers'), isNull);
    expect(api.reads, 1);
  });

  test('duas leituras juntas dividem uma chamada, e a sessão lê uma vez', () async {
    await Future.wait([repo.getAll(), pref.sortOf('customers'), pref.sortOf('orders')]);
    await pref.sortOf('customers');
    expect(api.reads, 1);
  });

  test('falha ao ler = ordem padrão, sem virar cópia: a próxima tenta de novo', () async {
    api
      ..byToken['ana'] = {'list_sort.customers': 'nickTrade:asc'}
      ..fail = true;
    expect(await pref.sortOf('customers'), isNull);
    api.fail = false;
    expect(await pref.sortOf('customers'), _name);
  });

  test('falha ao gravar não lança e não mente na cópia', () async {
    await pref.sortOf('customers');
    api.fail = true;
    await pref.saveSort('customers', _name);
    expect(await pref.sortOf('customers'), isNull);
  });

  test('leitura demorada não segura a tela, e serve à próxima', () async {
    api
      ..byToken['ana'] = {'list_sort.customers': 'nickTrade:asc'}
      ..readGate = Completer<void>();
    expect(await pref.sortOf('customers'), isNull);
    api.readGate!.complete();
    await Future<void>.delayed(Duration.zero);
    expect(await pref.sortOf('customers'), _name);
    expect(api.reads, 1);
  });

  test('leitura que não volta vira falha e libera a próxima', () async {
    api.readGate = Completer<void>();
    expect((await repo.getAll()).isLeft(), isTrue);
    api.readGate = null;
    expect((await repo.getAll()).isRight(), isTrue);
  });

  test('gravar com a leitura no ar: a resposta velha não desfaz a escolha', () async {
    api.readGate = Completer<void>();
    final reading = repo.getAll();
    await pref.saveSort('customers', _name);
    api.readGate!.complete();
    await reading;
    expect(await pref.sortOf('customers'), _name);
  });

  test('gravar sem cópia lida não cria cópia parcial', () async {
    api.byToken['ana'] = {'locale': 'en'};
    await pref.saveSort('customers', _name);
    expect((await repo.getAll()).getOrElse(() => {}),
        {'locale': 'en', 'list_sort.customers': 'nickTrade:asc'});
  });

  test('duas trocas rápidas: a última é a que fica, e a presa não trava a fila', () async {
    final gate = api.saveGate = Completer<void>();
    final first = pref.saveSort('customers', _name);
    final last = pref.saveSort('customers', _name.reversed);
    await Future<void>.delayed(Duration.zero);
    expect(api.saves, isEmpty, reason: 'a segunda espera a primeira');
    gate.complete();
    await Future.wait([first, last]);
    expect(api.saves, [
      'ana list_sort.customers=nickTrade:asc',
      'ana list_sort.customers=nickTrade:desc',
    ]);

    api
      ..saves.clear()
      ..saveGate = Completer<void>();
    await Future.wait([pref.saveSort('orders', _name), pref.saveSort('orders', _name.reversed)]);
    expect(api.saves, ['ana list_sort.orders=nickTrade:desc']);
  });

  group('outro usuário (T4)', () {
    test('sai um, entra outro: a ordem do anterior não aparece', () async {
      api.byToken['ana'] = {'list_sort.customers': 'nickTrade:asc'};
      expect(await pref.sortOf('customers'), _name);
      session.value = null;
      session.value = 'bia';
      expect(await pref.sortOf('customers'), isNull);
      session.value = 'ana';
      expect(await pref.sortOf('customers'), _name);
    });

    test('a leitura do anterior que chega depois não serve ao novo', () async {
      api
        ..byToken['ana'] = {'list_sort.customers': 'nickTrade:asc'}
        ..readGate = Completer<void>();
      final old = repo.getAll();
      session.value = 'bia';
      api.readGate!.complete();
      expect((await old).isLeft(), isTrue);
      expect(await pref.sortOf('customers'), isNull);
    });

    test('a gravação que esperava na fila não vai para o novo', () async {
      final gate = api.saveGate = Completer<void>();
      final first = pref.saveSort('customers', _name);
      final queued = pref.saveSort('orders', _name);
      await Future<void>.delayed(Duration.zero);
      session.value = 'bia';
      gate.complete();
      await Future.wait([first, queued]);
      expect(api.byToken['bia'], isNull);
    });
  });

  test('as chaves das listas são únicas e cabem na API', () {
    expect(ListSortKeys.values.toSet(), hasLength(ListSortKeys.values.length));
    for (final key in ListSortKeys.values) {
      expect('list_sort.$key', matches(RegExp(r'^[a-z0-9_.-]{1,50}$', caseSensitive: false)));
    }
  });
}
