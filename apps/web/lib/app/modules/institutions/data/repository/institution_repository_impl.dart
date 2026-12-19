import 'package:core/core.dart';
import 'package:dartz/dartz.dart';

import '../../../../shared/search/search_criterion.dart';
import '../../../../shared/users/entity/user_entity.dart';
import '../../../../shared/users/user_admission.dart';
import '../../domain/entity/object_institution.dart';
import '../../domain/entity/onboarding_failure.dart';
import '../../domain/repository/institution_repository.dart';
import '../datasource/institution_datasource.dart';
import '../datasource/institution_license_datasource.dart';

class InstitutionRepositoryImpl implements InstitutionRepository {
  const InstitutionRepositoryImpl({required this.datasource, required this.license, required this.admission});

  /// setes-api: o cadastro, o schema e a ativação.
  final InstitutionDatasource datasource;

  /// auth-api: as interfaces estruturais (D-TM29) no onboarding e na ativação pela edição (AUTH.E3.P3).
  final InstitutionLicenseDatasource license;

  /// O administrador do estabelecimento novo, nas duas APIs (D-AU25, AUTH.E3.P3).
  final UserAdmission admission;

  Future<Either<Failure, T>> _guard<T>(Future<T> Function() run) async {
    try {
      return Right(await run());
    } on Failure catch (failure) {
      return Left(failure);
    } catch (err) {
      return Left(Failure(message: err.toString()));
    }
  }

  @override
  Future<Either<Failure, PagedResult<InstitutionListItem>>> getList(
          String filter,
          {int page = 1,
          int? pageSize,
          SearchCriteriaValues criteria = SearchCriteriaValues.empty}) =>
      _guard(() => datasource.getList(filter,
          page: page, pageSize: pageSize, criteria: criteria));

  @override
  Future<Either<Failure, ObjectInstitution>> get(int id) =>
      _guard(() => datasource.get(id));

  /// O onboarding, na ordem da D-AU25 (AUTH.E3.P3): o estabelecimento e o schema (setes-api, nasce inativo) → o administrador
  /// (UserAdmission: convite, ou pessoa no setes-api + acesso na auth-api) → as interfaces estruturais (auth-api) → a ativação
  /// (setes-api, que confere o vínculo do admin). A falha DEPOIS do POST sai como [OnboardingFailure]: o estabelecimento já existe.
  @override
  Future<Either<Failure, int>> post(ObjectInstitution institution) => _guard(() async {
        final id = await datasource.post(institution);
        try {
          final admin = institution.admin;
          await admission.admit(
              UserEntity(
                nameCompany: admin.nameCompany.trim(),
                nickTrade: admin.nickTrade.trim(),
                email: admin.email.trim(),
                password: admin.password,
              ),
              institutionId: id,
              kind: 'admin',
              onboarding: true);
          await license.grantStructural(id);
          final created = await datasource.get(id);
          await datasource.put(created.copyWith(active: true));
        } on AdmissionFailure catch (failure) {
          throw OnboardingFailure(institutionId: id, actorId: failure.actorId, cause: failure);
        } on Failure catch (failure) {
          throw OnboardingFailure(institutionId: id, cause: failure);
        } catch (err) {
          throw OnboardingFailure(institutionId: id, cause: Failure(message: err.toString()));
        }
        return id;
      });

  /// A ativação pela edição (gravado inativo → ativo) concede antes as estruturais, a mesma ordem do onboarding: o boot da
  /// auth-api só as concede a estabelecimento ATIVO (D-TM29). Idempotente — vale também para o onboarding interrompido.
  @override
  Future<Either<Failure, Unit>> put(ObjectInstitution institution) =>
      _guard(() async {
        if (institution.active && !institution.recordedActive && institution.id != null) {
          await license.grantStructural(institution.id!);
        }
        await datasource.put(institution);
        return unit;
      });

  @override
  Future<Either<Failure, Unit>> delete(int id) => _guard(() async {
        await datasource.delete(id);
        return unit;
      });
}
