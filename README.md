<p align="center">
  <img src="docs/icon.png" width="160" alt="Icona di RMG">
</p>

<h1 align="center">RMG – Roberto Mac Gaming</h1>

<p align="center">
  <b>I tuoi giochi Windows su Mac, in una libreria che sembra Apple Games.</b><br>
  App nativa per macOS 27 · Swift 6 + SwiftUI · Apple Silicon
</p>

<p align="center">
  <img alt="macOS 27+" src="https://img.shields.io/badge/macOS-27%2B-8e44ad">
  <img alt="Apple Silicon" src="https://img.shields.io/badge/Apple%20Silicon-M1%20o%20successivi-8e44ad">
  <img alt="Swift 6" src="https://img.shields.io/badge/Swift-6.2-f05138">
  <img alt="Licenza MIT" src="https://img.shields.io/badge/licenza-MIT-blue">
  <img alt="Stato" src="https://img.shields.io/badge/stato-in%20sviluppo%20(verso%20la%200.1)-lightgrey">
</p>

---

RMG raccoglie i giochi Windows in una libreria con copertine e li avvia con un clic. Sotto usa **Wine** e la traduzione grafica di Apple **D3DMetal** (Game Porting Toolkit). L'utente però non vede niente di tutto questo: niente prefix, niente variabili d'ambiente, niente terminale.

Funziona con i giochi installati dai launcher più diffusi (Epic Games Store, Rockstar Games Launcher, Steam…) e con i giochi a sé. Le regole sono uguali per tutti: RMG non contiene impostazioni scritte a mano per singoli titoli.

> [!NOTE]
> RMG è in sviluppo. La prima versione installabile (**0.1**) arriverà nelle [Release](../../releases) come DMG pronta da installare. Nel frattempo si può compilare dai sorgenti (vedi sotto).

## Schermate

<p align="center">
  <img src="docs/screenshots/libreria.png" width="860" alt="La libreria: gioco in primo piano e griglia di copertine">
</p>

<table>
  <tr>
    <td width="50%"><img src="docs/screenshots/container.png" alt="I container e la configurazione guidata dei launcher"></td>
    <td width="50%"><img src="docs/screenshots/nuovo-container.png" alt="Nuovo container: scelta del tipo"></td>
  </tr>
  <tr>
    <td align="center"><sub>I container e la configurazione guidata</sub></td>
    <td align="center"><sub>Nuovo container: si sceglie il launcher e RMG pensa al resto</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/screenshots/container-dettaglio.png" alt="Dettaglio di un container"></td>
    <td width="50%"><img src="docs/screenshots/onboarding-launcher.png" alt="Primo avvio: scelta del launcher"></td>
  </tr>
  <tr>
    <td align="center"><sub>Il dettaglio di un container: «Avvia» apre il launcher</sub></td>
    <td align="center"><sub>Primo avvio: quale launcher usi?</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/screenshots/benvenuto.png" alt="Primo avvio: benvenuto"></td>
    <td width="50%"><img src="docs/screenshots/onboarding-container.png" alt="Primo avvio: cos'è un container"></td>
  </tr>
  <tr>
    <td align="center"><sub>Benvenuto</sub></td>
    <td align="center"><sub>Cos'è un container</sub></td>
  </tr>
</table>

<sub>Nomi, loghi e copertine appartengono ai rispettivi proprietari. RMG non li include: le icone dei launcher vengono lette dai programmi installati e le copertine arrivano da SteamGridDB.</sub>

## Cosa fa

- **Libreria in stile Apple Games**: grande immagine del gioco in primo piano, riga «Continua a giocare» e griglia di copertine. Copertine e sfondi arrivano da SteamGridDB, con una API key gratuita facoltativa.
- **Container**: ogni container è un piccolo «PC Windows» isolato, in cui installare un launcher (Rockstar, Epic, Steam…) e i suoi giochi. Si creano con un nome e un clic.
- **Configurazione guidata dei launcher**: Steam, Epic Games, GOG Galaxy, EA app, Ubisoft Connect, Battle.net, Rockstar e Amazon Games. RMG crea il container, scarica il setup dal sito ufficiale, lo installa e da lì in poi «Avvia» apre direttamente il launcher.
- **Aggiungi un gioco**: si sceglie l'eseguibile e RMG lo mette in libreria con le impostazioni giuste per il container.
- **Esegui**: rilancia l'ultimo programma usato nel container e tiene a portata di mano i 6 più recenti.
- **Grafica a scelta, senza configurare nulla**:

  | Grafica | Per cosa |
  |---|---|
  | **D3DMetal** | DirectX 11 e 12 tradotti da Apple: la scelta migliore per i giochi recenti |
  | **DXVK** | DirectX 9–11 via Vulkan: giochi vecchi, launcher e installer |
  | **DXMT** | DirectX 10–11 direttamente su Metal (sperimentale) |
  | **WineD3D** | Lento ma compatibile con quasi tutto |

- **Diagnosi automatica**: se un gioco si chiude entro 20 secondi, RMG legge il log. Quando la causa è chiara (per esempio un gioco DirectX 10 con D3DMetal) propone il pulsante per correggerla.
- **Anti-cheat riconosciuto**: BattlEye, Easy Anti-Cheat, Vanguard, Ricochet, EA Javelin… li riconosce dai file del gioco e spiega subito perché il multiplayer potrebbe non funzionare.
- **Controller**: Xbox, PlayStation e Switch funzionano da soli. Gli altri (per esempio un pad PS2 con adattatore USB) si configurano una volta con una procedura guidata e i giochi li vedono come un controller Xbox.
- **Mostra FPS** con l'HUD di Metal e **Modalità Retina** per usare la risoluzione piena dello schermo.
- **Libreria anche su SSD esterno** (APFS), con spostamento guidato. Puoi anche dividere i container: alcuni sul Mac, altri sull'SSD.
- **Guida integrata** in italiano: quale grafica scegliere, launcher che restano neri, prestazioni, anti-cheat.
- **Aggiornamento di D3DMetal**: quando Apple pubblica un nuovo Game Porting Toolkit, basta scegliere il DMG. La versione precedente resta salvata e si può tornare indietro.
- **Niente cancellazioni a sorpresa**: container, giochi e componenti vengono eliminati solo dopo una conferma esplicita, e finiscono nel Cestino.

## Requisiti

- Mac con **Apple Silicon** (sviluppata e provata su MacBook Pro M1 Pro).
- **macOS 27** o successivo.
- **Rosetta 2**: i giochi Windows sono programmi Intel. Se manca, RMG chiede di installarla.
- Per ora, **[Sikarugir](https://github.com/Sikarugir-App/Sikarugir) installato una volta**. Al primo avvio RMG copia da lì i componenti Windows già compilati (Wine, D3DMetal, DXVK, DXMT). Dopo la copia, Sikarugir si può anche disinstallare. Si installa con `brew install --cask Sikarugir-App/sikarugir/sikarugir`.

## Installazione

### Dalla release (presto)

1. Scarica `RMG-0.1.dmg` dalle [Release](../../releases).
2. Aprila e trascina **RMG** sulla cartella **Applicazioni**.
3. Aprila. Al primo avvio prepara i componenti Windows da sola (ci vuole circa un minuto).

> [!IMPORTANT]
> **Primo avvio di un'app non notarizzata.** Per ora RMG non è firmata con un certificato Apple Developer ID, quindi la prima volta macOS la blocca con il messaggio «Apple non può verificare che "RMG" sia priva di malware». Per aprirla:
>
> 1. Premi **Fine** sul messaggio.
> 2. Apri **Impostazioni di Sistema → Privacy e sicurezza** e scorri in fondo.
> 3. Accanto a «RMG è stata bloccata…» premi **Apri comunque** e conferma con la password o il Touch ID.
>
> Va fatto una volta sola. In alternativa, dal Terminale:
>
> ```bash
> xattr -dr com.apple.quarantine /Applications/RMG.app
> ```
>
> Ogni release ha accanto il file `.sha256`, per controllare che la DMG scaricata sia integra: `shasum -a 256 RMG-0.1.dmg`.

### Dai sorgenti

Bastano i **Command Line Tools** di Apple: Xcode non serve.

```bash
xcode-select --install          # se non ci sono già
git clone https://github.com/rberto4/RMG.git
cd RMG
./make-app.sh                   # compila in Release, firma ad-hoc e installa ~/Applications/RMG.app
```

Per lo sviluppo basta `swift build && swift run`.

## Primi passi

Al primo avvio una breve presentazione controlla Rosetta, prepara i componenti Windows, spiega cosa sono i container e ti fa creare il primo. Si può rivedere da **Aiuto → Benvenuto in RMG**. Se preferisci fare a mano:

1. **Container → Nuovo container**: dagli un nome, per esempio «Epic».
2. Nel container, **Esegui un programma…**: scegli il setup del launcher (per esempio `EpicInstaller.msi`). Gli installer usano già la grafica giusta da soli.
3. Accedi al launcher e scarica il gioco.
4. **Libreria → Aggiungi gioco**: scegli il container e l'eseguibile del gioco (o del launcher).
5. Premi **Gioca**.

Se qualcosa non parte, la pagina **Guida** dell'app spiega i casi più comuni passo per passo.

## Come funziona

```mermaid
flowchart LR
    UI["RMG (SwiftUI)"] -->|avvia| W["Wine x86_64<br/>(sotto Rosetta 2)"]
    W --> C["Container<br/>(prefix Windows)"]
    W -->|DirectX 11/12| D["D3DMetal"]
    W -->|DirectX 9–11| V["DXVK → MoltenVK"]
    W -->|DirectX 10/11| X["DXMT"]
    D & V & X --> M["Metal"]
```

- **Niente Wine da compilare**: RMG riusa i motori già pronti di Sikarugir e li copia nella sua cartella, così restano indipendenti.
- **La grafica si sceglie con variabili d'ambiente** (le stesse di Sikarugir), senza toccare i file di Windows del container. Cambiare grafica è istantaneo e reversibile.
- **Regole generiche, mai preset per gioco**: gli installer usano DXVK, gli anti-cheat si riconoscono dai file e la diagnosi legge i log. Quello che riguarda un gioco specifico sta nella Guida, non nel codice.
- **Tutto in JSON leggibile**: impostazioni, container e libreria sono semplici file `.json`.

I dettagli tecnici (struttura dei file, dove stanno i dati, come rigenerare l'icona) sono in **[docs/ARCHITETTURA.md](docs/ARCHITETTURA.md)**.

## Limiti noti

- **Anti-cheat a livello kernel** (Vanguard, Ricochet, alcune versioni di BattlEye/EAC): i giochi che li usano in multiplayer non funzionano con Wine. RMG lo segnala, ma non può risolverlo.
- **MetalFX al posto di DLSS**: su macOS 27 può far chiudere subito il gioco. È un'opzione sperimentale, spenta di default.
- **Launcher basati su Chromium** (Rockstar, Epic) a volte restano bianchi o neri al primo avvio: la Guida spiega come risolvere.

## Roadmap

- [x] Container, libreria, avvio dei giochi, scelta della grafica
- [x] Diagnosi dei crash, riconoscimento degli anti-cheat, Guida
- [x] Libreria su SSD esterno, aggiornamento di D3DMetal
- [x] Interfaccia in stile Apple Games, accento viola
- [x] Primo avvio guidato (presentazione, preparazione del Mac, primo container)
- [ ] Comandi nella barra dei menu e scorciatoie da tastiera
- [ ] Log in una finestra separata
- [ ] **0.1**: prima DMG nelle Release
- [ ] Firma Developer ID e notarizzazione (niente più «Apri comunque»)

## Ringraziamenti

RMG esiste grazie al lavoro di altri progetti:

- [Wine](https://www.winehq.org) – lo strato di compatibilità Windows.
- [Sikarugir](https://github.com/Sikarugir-App/Sikarugir) – i motori Wine già compilati per macOS che RMG riusa.
- [Game Porting Toolkit / D3DMetal](https://developer.apple.com/games/game-porting-toolkit/) di Apple.
- [DXVK](https://github.com/doitsujin/dxvk), [MoltenVK](https://github.com/KhronosGroup/MoltenVK) e [DXMT](https://github.com/3Shain/dxmt).
- [SteamGridDB](https://www.steamgriddb.com) – copertine e sfondi.

RMG non è affiliata ad Apple, Rockstar Games, Epic Games né ai progetti qui sopra. I giochi vanno acquistati regolarmente: RMG non distribuisce né modifica giochi.

## Licenza

Il codice di RMG è distribuito con [licenza MIT](LICENSE). Wine, D3DMetal, DXVK, MoltenVK e DXMT hanno ciascuno la propria licenza e non fanno parte di questo repository.
