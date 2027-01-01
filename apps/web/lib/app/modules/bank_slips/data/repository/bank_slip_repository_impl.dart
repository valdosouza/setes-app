import 'package:core/core.dart';
import 'package:dartz/dartz.dart';

import '../../domain/entity/bank_slip_entity.dart';
import '../../domain/repository/bank_slip_repository.dart';
import '../datasource/bank_slip_datasource.dart';

class BankSlipRepositoryImpl implements BankSlipRepository {
  const BankSlipRepositoryImpl({required this.datasource});

  final BankSlipDatasource datasource;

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
  Future<Either<Failure, PagedResult<BankSlipListRow>>> getList(
          String status, ListRequest request,
      {bool pendingOnly = false}) =>
      _guard(() => datasource.getList(status, request, pendingOnly: pendingOnly));

  @override
  Future<Either<Failure, BankSlipFull>> getOne(int id) =>
      _guard(() => datasource.getOne(id));

  @override
  Future<Either<Failure, BankSlipIssueResult>> issue(
          BankSlipIssueInput input) =>
      _guard(() => datasource.issue(input));

  @override
  Future<Either<Failure, BankSlipSettleResult>> settle(
          int id, double paidValue, String dtPayment) =>
      _guard(() => datasource.settle(id, paidValue, dtPayment));

  @override
  Future<Either<Failure, int>> cancel(int id, String? note) =>
      _guard(() => datasource.cancel(id, note));

  @override
  Future<Either<Failure, BankSlipReverseResult>> reverse(
          int id, String reason) =>
      _guard(() => datasource.reverse(id, reason));

  @override
  Future<Either<Failure, BankSlipRegisterResult>> register(int id) =>
      _guard(() => datasource.register(id));

  @override
  Future<Either<Failure, BankSlipRefreshResult>> refresh(int id) =>
      _guard(() => datasource.refresh(id));

  @override
  Future<Either<Failure, BankSlipReapplyResult>> reapply(
          int id, int attempt, int event) =>
      _guard(() => datasource.reapply(id, attempt, event));

  @override
  Future<Either<Failure, String>> pdf(int id) => _guard(() => datasource.pdf(id));

  @override
  Future<Either<Failure, BankSlipBankSyncReport>> bankSync() =>
      _guard(() => datasource.bankSync());
}
