// setes-app:PROD.E3.P1.T2 — o app lê `sourceKind` e `catalogOwner` do bloco
// `context` da sessão (login e GET /api/core/me). D-PR77: a guarda saiu —
// o SessionContext só INFORMA a tela; nada trava por causa da origem.
// O dono sai de `catalogOwner` (derivado pela API — D-PR70), nunca da letra.

import 'package:flutter_test/flutter_test.dart';
import 'package:setes_web/app/shared/session/session_context.dart';

void main() {
  test('origem D / dono desktop: o catálogo é do ERP Desktop', () {
    final session = SessionContext()
      ..applyJson({'isSalesman': false, 'sourceKind': 'D', 'catalogOwner': 'desktop'});
    expect(session.sourceKind, 'D');
    expect(session.catalogOwner, 'desktop');
    expect(session.isCatalogDesktopOwned, isTrue);
    expect(session.isSalesman, isFalse);
  });

  test('origem W / dono web: o catálogo não é do ERP Desktop', () {
    final session = SessionContext()
      ..applyJson({'isSalesman': true, 'sourceKind': 'W', 'catalogOwner': 'web'});
    expect(session.sourceKind, 'W');
    expect(session.catalogOwner, 'web');
    expect(session.isCatalogDesktopOwned, isFalse);
    expect(session.isSalesman, isTrue);
  });

  test('o dono sai de catalogOwner, nunca da letra: D sem dono informado não vira desktop', () {
    final session = SessionContext()..applyJson({'sourceKind': 'D'});
    expect(session.sourceKind, 'D');
    expect(session.catalogOwner, isNull);
    expect(session.isCatalogDesktopOwned, isFalse);
  });

  test('bloco sem os campos, com null ou com tipo errado: nulos e falso (API antiga não quebra)', () {
    final session = SessionContext()..applyJson({'isSalesman': true});
    expect([session.sourceKind, session.catalogOwner, session.isCatalogDesktopOwned], [null, null, false]);

    session.applyJson({'sourceKind': null, 'catalogOwner': null});
    expect([session.sourceKind, session.catalogOwner, session.isCatalogDesktopOwned], [null, null, false]);

    session.applyJson({'sourceKind': 1, 'catalogOwner': true});
    expect([session.sourceKind, session.catalogOwner, session.isCatalogDesktopOwned], [null, null, false]);

    session.applyJson(null);
    expect([session.sourceKind, session.catalogOwner, session.isCatalogDesktopOwned], [null, null, false]);
  });

  test('nova sessão sobrescreve a anterior e clear() zera', () {
    final session = SessionContext()
      ..applyJson({'sourceKind': 'D', 'catalogOwner': 'desktop'})
      ..applyJson({'sourceKind': 'W', 'catalogOwner': 'web'});
    expect(session.isCatalogDesktopOwned, isFalse);

    session
      ..applyJson({'sourceKind': 'D', 'catalogOwner': 'desktop'})
      ..clear();
    expect([session.sourceKind, session.catalogOwner, session.isCatalogDesktopOwned], [null, null, false]);
  });

  test('applyJson e clear avisam os ouvintes', () {
    final session = SessionContext();
    var calls = 0;
    session.addListener(() => calls++);
    session.applyJson({'sourceKind': 'D', 'catalogOwner': 'desktop'});
    session.clear();
    expect(calls, 2);
  });
}
