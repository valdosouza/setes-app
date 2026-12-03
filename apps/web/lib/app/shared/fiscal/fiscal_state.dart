// Estado e kinds da VOZ do fisco — peça comum de NFS-e (nfse-api) e NF-e
// (nfe-api), NFE.E1.P1 (D-F235: "uma peça, duas telas"). O app NUNCA decide
// fato fiscal (D-F142): o estado vem do servidor (`state`); o kind é só
// RÓTULO na linha do tempo.

/// Kinds da voz do fisco — só para RÓTULO (D-F142). N = o cancelamento NÃO
/// aconteceu e o documento segue autorizado (D-N17). P (em processamento, recibo
/// em mãos) e D (denegada) são da NF-e.
abstract final class FiscalTransmissionKind {
  static const sent = 'S';
  static const processing = 'P';
  static const authorized = 'A';
  static const rejected = 'R';
  static const denied = 'D';
  static const cancelled = 'C';
  static const cancelInFlight = 'K';
  static const failed = 'F';
  static const notCancelled = 'N';
}

/// Estado do documento fiscal (o `state` DERIVADO pelo núcleo — `fiscalStateOf`).
/// Valor fora desta lista (API mais nova que o build) = desconhecido: neutro,
/// sem ação.
abstract final class FiscalState {
  static const none = 'none';
  static const inFlight = 'in_flight';
  static const processing = 'processing';
  static const authorized = 'authorized';
  static const denied = 'denied';
  static const rejected = 'rejected';
  static const failed = 'failed';
  static const cancelled = 'cancelled';
  static const cancelInFlight = 'cancel_in_flight';

  /// D-F130 (selo da LISTA de OS): a voz do fisco ilegível agora no ERP.
  static const unavailable = 'unavailable';

  /// Só do APP: a resposta não trouxe o `state` (F2B-SOC-06 — ausência nunca
  /// é "nunca transmitida"): neutro, sem ação.
  static const unknown = 'unknown';

  /// Estados em que cabe transmitir (de novo): nunca transmitida, ou a última
  /// tentativa fechou sem documento (R/F). O servidor reconfere (409).
  static const transmittable = {none, rejected, failed};
}

/// O mesmo conjunto com o nome da NFS-e (a OS o usa assim desde a F2b).
abstract final class NfseState {
  static const none = FiscalState.none;
  static const inFlight = FiscalState.inFlight;
  static const processing = FiscalState.processing;
  static const authorized = FiscalState.authorized;
  static const denied = FiscalState.denied;
  static const rejected = FiscalState.rejected;
  static const failed = FiscalState.failed;
  static const cancelled = FiscalState.cancelled;
  static const cancelInFlight = FiscalState.cancelInFlight;
  static const unavailable = FiscalState.unavailable;
  static const unknown = FiscalState.unknown;
  static const transmittable = FiscalState.transmittable;
}
