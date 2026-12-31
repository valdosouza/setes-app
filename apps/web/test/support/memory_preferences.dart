// As preferências do usuário em memória, no lugar da API (PAG.E2.P1).
import 'dart:async';

import 'package:core/core.dart';
import 'package:dartz/dartz.dart';

class MemoryPreferences implements PreferenceRepository {
  MemoryPreferences([Map<String, String>? values]) : values = {...?values};

  final Map<String, String> values;

  /// A API fora do ar: ler e gravar falham.
  bool fail = false;

  /// Quando presente, a leitura só volta depois dele.
  Completer<void>? readGate;

  ListSortPreference listSort() => ListSortPreference(
        getPreferences: GetPreferencesUsecase(repository: this),
        savePreference: SavePreferenceUsecase(repository: this),
      );

  @override
  Future<Either<Failure, Map<String, String>>> getAll() async {
    await readGate?.future;
    return fail ? const Left(NetworkFailure()) : Right(Map.of(values));
  }

  @override
  Future<Either<Failure, Unit>> save(String key, String value) async {
    if (fail) return const Left(NetworkFailure());
    values[key] = value;
    return const Right(unit);
  }
}
