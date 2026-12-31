import 'package:core/core.dart';
import 'package:dartz/dartz.dart';

import '../entity/order_entity.dart';
import '../repository/order_repository.dart';

/// Página dos pedidos da institution por [status] 'A'|'F' (a aba — recorte
/// desta tela, fora do [ListRequest]) e pelo pedido da lista.
class OrderGetlist {
  const OrderGetlist({required this.repository});

  final OrderRepository repository;

  Future<Either<Failure, PagedResult<OrderListItem>>> call(
          String status, ListRequest request) =>
      repository.getList(status, request);
}
