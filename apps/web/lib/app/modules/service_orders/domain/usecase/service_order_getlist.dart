import 'package:core/core.dart';
import 'package:dartz/dartz.dart';

import '../entity/service_order_entity.dart';
import '../repository/service_order_repository.dart';

/// Página das OS da institution por [status] 'A'|'F' (a aba, recorte desta
/// tela) e pelo pedido da lista.
class ServiceOrderGetlist {
  const ServiceOrderGetlist({required this.repository});

  final ServiceOrderRepository repository;

  Future<Either<Failure, PagedResult<ServiceOrderListItem>>> call(
          String status, ListRequest request) =>
      repository.getList(status, request);
}
