/// Esito dell'esportazione di un file.
enum SaveOutcome {
  /// Il foglio di condivisione è stato mostrato: l'esito lo vede già l'utente.
  shared,
  saved,
  cancelled,

  /// Il browser chiede un nuovo tocco prima di aprire la condivisione.
  needsTap,
}

/// Stato della web app sul dispositivo (non usato su Android).
class WebAppStatus {
  const WebAppStatus({this.persistent = false, this.offlineReady = false, this.updateReady = false});

  /// Il browser si è impegnato a non cancellare i dati da solo.
  final bool persistent;

  /// Tutti i file dell'app sono salvati: si apre anche senza rete.
  final bool offlineReady;

  /// C'è una versione nuova già scaricata.
  final bool updateReady;
}
