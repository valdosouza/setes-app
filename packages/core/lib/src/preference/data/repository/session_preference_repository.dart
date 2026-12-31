import 'dart:async';

import 'package:dartz/dartz.dart';

import '../../../error/failure.dart';
import '../../../shared/http/product_token.dart';
import '../../domain/repository/preference_repository.dart';

/// As preferências lidas UMA vez por sessão (PAG.E2, `SETES-APP#53`): embrulha
/// o repositório da API e guarda a cópia AMARRADA ao token vigente. Token
/// diferente = cópia que não vale — sair, expirar, trocar a senha e entrar
/// outro usuário não pedem limpeza em cada saída.
class SessionPreferenceRepository implements PreferenceRepository {
  SessionPreferenceRepository({
    required this.inner,
    required this.session,
    this.timeout = const Duration(seconds: 15),
  });

  final PreferenceRepository inner;
  final ProductToken session;

  /// Chamada que não volta vira falha: não prende a leitura nem a fila.
  final Duration timeout;

  /// O dono do que está guardado abaixo.
  String? _token;
  Map<String, String>? _copy;
  Future<Either<Failure, Map<String, String>>>? _reading;

  /// Gravado com a leitura ainda no ar: a resposta dela pode ser anterior.
  final Map<String, String> _savedWhileReading = {};

  Future<void> _saving = Future.value();

  /// Descarta o que é de outra sessão.
  void _bind() {
    if (_token == session.value) return;
    _token = session.value;
    _copy = null;
    _reading = null;
    _savedWhileReading.clear();
  }

  @override
  Future<Either<Failure, Map<String, String>>> getAll() {
    _bind();
    final copy = _copy;
    if (copy != null) return Future.value(Right(Map.of(copy)));
    return _reading ??= _read(_token);
  }

  Future<Either<Failure, Map<String, String>>> _read(String? token) async {
    final result = await _guard(inner.getAll);
    // a sessão mudou no meio: o que chegou é do anterior — não serve a ninguém
    if (session.value != token) return const Left(UnauthorizedFailure());
    _bind();
    _reading = null;
    return result.map((read) {
      final merged = {...read, ..._savedWhileReading};
      _savedWhileReading.clear();
      if (token != null) _copy = merged;
      return Map.of(merged);
    });
  }

  /// Em fila: com duas trocas rápidas, a última é a que fica gravada.
  @override
  Future<Either<Failure, Unit>> save(String key, String value) {
    final token = session.value;
    final done = _saving.then((_) => _save(token, key, value));
    _saving = done.then((_) {});
    return done;
  }

  Future<Either<Failure, Unit>> _save(
      String? token, String key, String value) async {
    // esperou na fila e a sessão mudou: gravaria a escolha de um no outro
    if (session.value != token) return const Left(UnauthorizedFailure());
    final result = await _guard(() => inner.save(key, value));
    if (result.isRight() && session.value == token) {
      _bind();
      final copy = _copy;
      if (copy != null) {
        copy[key] = value;
      } else if (_reading != null) {
        _savedWhileReading[key] = value;
      }
    }
    return result;
  }

  Future<Either<Failure, T>> _guard<T>(
      Future<Either<Failure, T>> Function() run) async {
    try {
      return await run().timeout(timeout);
    } on Failure catch (failure) {
      return Left(failure);
    } catch (_) {
      return const Left(NetworkFailure());
    }
  }
}
