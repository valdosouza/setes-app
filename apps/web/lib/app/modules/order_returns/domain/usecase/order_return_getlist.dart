import 'package:core/core.dart';
import 'package:dartz/dartz.dart';

import '../entity/order_return_entity.dart';
import '../repository/order_return_repository.dart';

/// Página das devoluções da institution por [status] 'A'|'F' (a aba, recorte
/// desta tela) e pelo pedido da lista.
class OrderReturnGetlist {
  const OrderReturnGetlist({required this.repository});

  final OrderReturnRepository repository;

  Future<Either<Failure, PagedResult<OrderReturnListItem>>> call(
          String status, ListRequest request) =>
      repository.getList(status, request);
}
