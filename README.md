# Quaderno

App di note per **iPhone e Mac** che unisce tre cose:

1. **Note in Markdown come semplici file** in una cartella che scegli tu, per esempio su iCloud Drive ("file over app": le note restano tue anche senza l'app).
2. **Un editor che sembra testo formattato**: titoli, grassetto ed elenchi si vedono già formattati mentre scrivi.
3. **Calendario e Promemoria di Apple** in un pannello accanto alla nota, sincronizzati davvero: se spunti un promemoria su iPhone, si spunta anche qui.

> "Quaderno" è un nome provvisorio.

---

## Come provarla (sul tuo Mac)

Ti serve **Xcode**, gratuito dal Mac App Store.

1. Apri `Quaderno.xcodeproj` con Xcode.
2. Nella colonna a sinistra clicca sul progetto **Quaderno**, poi sul target **Quaderno**, poi sulla scheda **Signing & Capabilities**.
3. In **Team** scegli il tuo Apple ID (*Personal Team*). Se non c'è: *Add an Account…* e accedi.
4. Se Xcode segnala che il **Bundle Identifier** è già in uso, cambialo in qualcosa di unico, per esempio `com.tuonome.quaderno`.
5. In alto, accanto al tasto ▶, scegli dove avviarla:
   - **My Mac** per la versione desktop;
   - il tuo **iPhone** collegato via cavo, per la versione mobile.
6. Premi **▶ (Run)**.

### Solo la prima volta su iPhone
- Attiva la **Modalità sviluppatore**: *Impostazioni › Privacy e sicurezza › Modalità sviluppatore*.
- Autorizza lo sviluppatore: *Impostazioni › Generali › VPN e gestione dispositivo › il tuo Apple ID › Autorizza*.
- Con l'account gratuito l'app **scade dopo 7 giorni**: per rinnovarla basta ricollegare l'iPhone e premere di nuovo ▶.

### Scegliere la cartella delle note
- **Mac:** scegli (o crea) una cartella dentro *iCloud Drive*, per esempio `iCloud Drive/Quaderno`.
- **iPhone:** scegli **la stessa cartella** da *File › iCloud Drive*.

Da quel momento iCloud sincronizza i file e l'app li legge.

---

## Cosa c'è nella v0.2

- **Vista Oggi** (si apre all'avvio), una pagina di diario divisa in tre: in alto a sinistra gli **appuntamenti** del giorno, in alto a destra le **cose da fare** (oggi, poi in ritardo, poi fatte), sotto la **nota giornaliera** (`Diario/AAAA-MM-GG.md`, stesso formato di Obsidian). Frecce per spostarsi tra i giorni.
- **Pagina intera** (⇧⌘D): nasconde le colonne a sinistra e lascia solo il foglio del giorno.
- Dalla vista Oggi puoi **aggiungere eventi** (in Calendario) e **promemoria** (in Promemoria).
- **Titolo non obbligatorio**: il titolo mostrato è il primo heading o la prima riga. Il file si chiama `Nota AAAA-MM-GG HH.mm.md`. Se la nota inizia con `# Titolo`, quando la chiudi il file prende quel nome.
- Il pannello Agenda mostra solo il giorno, niente promemoria senza scadenza.

## Cosa c'era nella v0.1

- Scelta della cartella; l'app se la ricorda.
- Cartelle e sottocartelle nella barra laterale, più "Tutte le note".
- Nuova nota (⌘N), nuova cartella (⇧⌘N), elimina (finisce in `.trash` dentro la cartella, non viene cancellata davvero).
- Ricerca nel titolo e nel testo di tutte le note.
- Editor Markdown con evidenziazione: titoli, **grassetto**, *corsivo*, ~~barrato~~, `codice`, elenchi, checklist, citazioni, link e `[[link a note]]`. I simboli restano visibili ma attenuati.
- Su iPhone, una barra sopra la tastiera con titolo, elenco, checklist, grassetto, corsivo e link a nota.
- Salvataggio automatico.
- **Pannello Agenda**: eventi del giorno, promemoria in scadenza o in ritardo, promemoria senza scadenza, completati di oggi. Puoi spuntare, aggiungere un promemoria e passare da un giorno all'altro. Si aggiorna da solo quando cambi qualcosa su un altro dispositivo.
- Tema chiaro e scuro automatico.

## Roadmap

| Versione | Contenuto |
|---|---|
| **v0.1** ✅ | Base: cartella, note, editor con evidenziazione, ricerca, agenda |
| **v0.2** ✅ | Vista Oggi con nota giornaliera, eventi e to do del giorno; titolo facoltativo |
| **v0.3** | Riconoscimento date nel testo ("lunedì 10 buttare la spazzatura" → propone promemoria/evento) |
| **v0.4** | Anteprima "live": il Markdown si nasconde fuori dalla riga in cui scrivi; immagini mostrate dentro il testo |
| **v0.5** | `[[Link tra note]]` cliccabili, con autocompletamento e note collegate |
| **v0.6** | Allegati (in `_allegati/`), checkbox cliccabili nel testo |
| **v0.7** | Quick capture: widget, Condividi, Comandi Rapidi |
| Da valutare | Schermata **Pianifica**: tutto ciò che non ha data (to do e note) da sistemare nel calendario; Checkbox nel Markdown collegate ai promemoria Apple; tag; import da Apple Notes (solo Mac) |

## Decisioni prese (e perché)

- **I file sono la fonte di verità.** Niente database nascosto: se domani l'app sparisce, le note restano leggibili con qualsiasi editor.
- **Compatibile con Obsidian.** Link `[[Nome nota]]` e cestino `.trash`, come Obsidian: puoi aprire la stessa cartella con tutte e due le app.
- **Promemoria e Calendario restano in Apple.** L'app li mostra e li modifica, non li copia, per cui la sincronizzazione la fa Apple.
- **Apple Notes non si sincronizza**: Apple non offre un modo per farlo, su iPhone in nessun modo.
- **Costo zero:** niente servizi iCloud "interni", che richiedono l'account sviluppatore a pagamento. Usiamo una normale cartella di iCloud Drive.

## Struttura del codice

```
Quaderno/
  App/          avvio dell'app e menu
  Model/        cartella, note, lettura e scrittura dei file
  Editor/       editor Markdown (tema, evidenziazione, campo di testo)
  Agenda/       Calendario e Promemoria (EventKit)
  Views/        schermate: benvenuto, barra laterale, elenco note, editor
Config/         Info.plist (testi dei permessi) ed entitlements per Mac
```
