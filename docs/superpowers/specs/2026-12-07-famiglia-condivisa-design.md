# Famiglia condivisa: progetto

Stato: approvato e costruito il 2026-12-07.

## Perché

Richiesta: «se tu inviti un utente nella tua famiglia, quell'utente vede i contenitori e il loro stato».
Oggi l'invito passa solo il nome del gruppo e i nomi dei membri; ogni telefono ha il suo inventario.

## Obiettivi

- Chi scansiona l'invito vede i contenitori della famiglia con alimento, scadenza, quantità, foto e stato.
- Con l'app aperta e la rete attiva, le modifiche di uno arrivano agli altri in pochi secondi.
- Android e iPhone (web app) insieme, nella stessa famiglia.
- Costo zero, nessun account e nessuna password per i familiari.

## Cosa non fa

- Niente notifiche push quando un familiare modifica qualcosa.
- Niente ruoli o permessi diversi, niente più famiglie insieme, niente cronologia.
- Email, foto profilo, lingua, notifiche e articoli recenti non vengono condivisi.

## Cosa la farebbe fallire

- Perdere contenitori entrando, uscendo o restando senza rete.
- Rendere l'app inutilizzabile senza rete o senza famiglia.
- Dati leggibili da chi non ha l'invito.

## Vincoli

- Flutter 3.47.9, stesso codice per Android e web; `applicationId` e formato dei backup invariati; nessun APK.
- Web: nessuna libreria scaricata da altri siti. L'SDK web di Firebase la scaricherebbe, quindi si usa
  l'interfaccia HTTP del database.
- Repository pubblico: l'indirizzo del database è visibile, quindi non può essere un segreto.

## Strade considerate

| | Pro | Contro |
| --- | --- | --- |
| **A. Firebase Realtime Database, dati cifrati (scelta dall'utente)** | nessun account, quasi in tempo reale, gratuito senza carta | chi ha il QR può entrare; per escludere qualcuno serve un nuovo codice |
| B. Supabase con account | esclusione più semplice | registrazione per tutti, pausa dopo 7 giorni di poco uso |
| C. Scambio di file | nessuna configurazione | lo stato non si aggiorna: non soddisfa la richiesta |

## Come funziona

**Creare e invitare.** «Crea la famiglia» genera un segreto casuale di 256 bit e carica i contenitori.
L'invito (QR o testo) contiene il segreto e il nome del gruppo. Si scansiona dallo scanner di Sealed;
il testo si incolla in «Scrivi il codice». Non è un link: su iPhone si aprirebbe in Safari, che ha un
archivio separato dall'app sulla schermata Home.

**Entrare.** Una conferma dice quanti contenitori propri verranno aggiunti. Gli inventari si uniscono; se lo
stesso codice è in entrambi, vale la versione della famiglia. Se si è già in una famiglia bisogna prima uscirne.
I vecchi inviti, senza segreto, mostrano un messaggio che chiede un invito nuovo.

**Usare.** Tutti possono aggiungere, modificare, segnare come finito ed eliminare *(proposta esposta
all'utente, non contestata)*. Si condividono anche le durate personalizzate degli alimenti, altrimenti la
stessa confezione avrebbe scadenze diverse sui due telefoni.

**Senza rete.** I dati restano sempre anche sul telefono. Le modifiche aspettano e partono al ritorno della rete.
Se due persone cambiano lo stesso contenitore, vale la modifica più recente.

**Uscire.** «Esci» lascia sul telefono una copia dei contenitori e non tocca quelli degli altri.

**Escludere qualcuno.** «Nuovo codice» crea un gruppo nuovo con gli stessi dati e cancella quello vecchio dal
server. Gli altri scansionano il nuovo QR. L'app spiega che chi è escluso conserva ciò che aveva già scaricato.

**«Svuota l'inventario»** in famiglia vale per tutti e la conferma lo dice. **«Elimina tutto»** prima fa uscire
dalla famiglia e poi cancella solo il telefono.

**Backup.** Formato invariato; il segreto non entra nel file. Importare un backup in famiglia aggiorna tutti.

## Schermata

```
 Famiglia Rossi             [cambia nome]
 ● Aggiornata adesso    (o: Senza rete, 2 modifiche in attesa)

 [ QR di invito ]
 Chi lo scansiona vede e modifica i contenitori.
 [ Condividi invito ]

 Membri:  Tu (Anna) · Marco
 [ Nuovo codice ]   [ Esci dalla famiglia ]
```

Senza famiglia: breve spiegazione, «Crea la famiglia» e «Ho un invito» (apre lo scanner).
I membri sono i dispositivi entrati, con il nome del profilo; l'aggiunta a mano dei nomi sparisce.

## Dati e sicurezza

- Dal segreto si derivano (HKDF) l'indirizzo del gruppo e la chiave AES-256-GCM. Il segreto non va mai al server.
- Percorso `groups/<indirizzo>/{info,members,items,overrides,photos}`. Anche le chiavi degli elementi sono
  derivate (HMAC), così il server non vede i codici dei contenitori. Google vede comunque indirizzi IP, orari e
  dimensioni.
- Ogni elemento ha l'ora della modifica e, se eliminato, un segnaposto che ne impedisce il ritorno.
- Le foto restano alla misura dell'app (al massimo 1600 px), cifrate e salvate a parte; si scaricano solo se
  cambiate. La riduzione a 1024 px prevista all'inizio non serve per restare nei limiti gratuiti.
- Regole del database: niente elenco dei gruppi, accesso solo con l'indirizzo esatto, dimensione massima per voce.
- Rischio accettato: chi trova l'indirizzo del database può consumarne la quota gratuita. La condivisione si
  fermerebbe, senza costi e senza perdere i dati sui telefoni.
- Privacy, README e guida vanno aggiornati: la frase «non ci sono server» varrà solo senza famiglia.
- Android: serve il permesso `INTERNET` anche nella versione finale.

## Verifica

- Test con un server finto: unione, conflitti, eliminazioni, uso senza rete, uscita, nuovo codice, dati corrotti
  o cifrati con un'altra chiave.
- Due browser insieme (Chrome e WebKit) sul database vero, controllando che sul server non ci sia testo leggibile.
- Da provare dall'utente: iPhone e Android veri.

## Serve dall'utente

Un progetto Firebase gratuito con Realtime Database in Europa, le regole incollate e l'indirizzo del database.
Si può costruire e provare tutto il resto prima.

## Lasciato a chi costruisce

Struttura dei file, libreria di crittografia, aggiornamento continuo o controllo periodico (entro 15 secondi),
tentativi dopo un errore, testi esatti nelle due lingue.
