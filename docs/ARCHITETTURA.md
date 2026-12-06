# Architettura di RMG

Note tecniche per chi sviluppa RMG. Per l'uso dell'app vedi il [README](../README.md) e la pagina Guida dentro l'app (`Resources/<lingua>.lproj/Guida.md`).

## Principi

1. **Wine non si compila**: RMG riusa i motori già compilati di Sikarugir.
2. **Semplicità**: pochi file, `@Observable`, persistenza in JSON.
3. **Nessuna configurazione manuale** per l'utente.
4. **Testi scritti in italiano** e tradotti (vedi «Lingue»). Nei testi per l'utente non si nominano il motore, Sikarugir o Wine. Le bottiglie si chiamano «container» e le opzioni tecniche stanno sotto «Avanzate».
5. **Mai cancellare file dell'utente** (container, giochi, motori) senza una conferma esplicita nell'interfaccia. Quello che si elimina finisce nel Cestino.
6. **Niente preset per singoli giochi**: solo regole generiche, più i consigli nella Guida. Fanno eccezione i **launcher** (Steam, Epic…), che hanno un profilo in `Launchers.swift`: sono pochi, stabili e non dipendono dai giochi.

## Compilare

Bastano i Command Line Tools (Swift 6.2, SDK macOS 27):

```bash
swift build                 # debug
./make-app.sh               # Release + rmg-controller + bundle firmato ad-hoc in ~/Applications/RMG.app
./make-dmg.sh 0.1           # build/RMG-0.1.dmg per le Release (non installa niente)
```

Il package imposta `.defaultIsolation(MainActor.self)`. Le costanti statiche usate fuori dal main actor vanno marcate `nonisolated`.

Con i soli Command Line Tools la macro `@State` di macOS 27 non è disponibile. Per questo nel codice si usa `@ViewState`, un alias del property wrapper `SwiftUI.State` definito in `RMGApp.swift`.

## File sorgente

| File | Contenuto |
|---|---|
| `RMGApp.swift` | `@main`, barra laterale, `AppNavigation` (sezione visibile, presentazione), menu Aiuto, controllo di Rosetta |
| `Launchers.swift` / `ExeIcon.swift` | Configurazione guidata dei launcher: catalogo, download del setup ufficiale, installazione, riconoscimento nel C:, icone originali lette dagli .exe |
| `Onboarding.swift` | Presentazione del primo avvio: benvenuto, preparazione del Mac, container, primo container, primi passi |
| `Theme.swift` | Viola indaco, sfondo con bagliori, pulsante `.soft`, schede (`rmgCard`, `CardRow`, `ActionTile`, `InfoPill`), `SectionHeader`, `GlyphTile`, `SidebarRow` |
| `Engines.swift` / `EnginesView.swift` | Import dei motori da Sikarugir, renderer, aggiornamento di D3DMetal |
| `Bottles.swift` / `BottlesView.swift` / `BottleSettingsForm.swift` | Container: creazione, impostazioni, programmi recenti |
| `Library.swift` / `LibraryView.swift` / `GameDetailView.swift` / `AddGameWizard.swift` | Libreria dei giochi |
| `InstalledGames.swift` | Giochi installati dai launcher (Steam, Epic, GOG, Rockstar), aggiunti da soli alla libreria; lettura del registro di Windows |
| `Controllers.swift` / `Helpers/rmg-controller.c` | Controller: elenco dei pad collegati, procedura guidata di configurazione, mappature salvate |
| `PadNavigation.swift` | Navigazione di RMG col controller: comandi, selezione, legenda dei tasti |
| `BigPicture.swift` | Big Picture: RMG a tutto schermo per TV e controller |
| `Wine.swift` | `WineRunner` e `WineEnvironment`: avvio dei processi, variabili d'ambiente, log |
| `Compatibility.swift` / `Diagnostics.swift` | Regole automatiche: installer, anti-cheat, diagnosi dei crash |
| `Covers.swift` | Copertine locali e SteamGridDB (facoltativo) |
| `CopyJob.swift` / `SettingsView.swift` | Impostazioni e spostamento della libreria su un altro disco |
| `GuideView.swift` / `LogView.swift` | Guida e log |
| `Paths.swift` / `Shell.swift` | Percorsi e utility per lanciare processi |

## Primo avvio

`OnboardingView` si apre quando `settings.json` non ha `onboardingDone` e non ci sono container. Chi usava già RMG non la vede: il flag viene impostato in silenzio. Si riapre da Aiuto → Benvenuto in RMG. Per svilupparla senza toccare i dati: `RMG_ONBOARDING=1` la mostra a ogni avvio, per esempio `open -n --env RMG_ONBOARDING=1 build/RMG.app`.

La pagina «Prepariamo il Mac» installa Rosetta, mostra l'import dei componenti e permette di scegliere la cartella della libreria, ma solo finché è vuota. Per spostarne una piena c'è Impostazioni → Archiviazione. Il primo container usa `BottleStore.create`, la stessa funzione di «Nuovo container».

## Dove stanno i dati

| Cosa | Dove |
|---|---|
| Motori (Wine + Frameworks + renderer) | `~/Library/Application Support/RMG/Engines/<nome>/` con `engine.json` |
| Impostazioni | `~/Library/Application Support/RMG/settings.json` |
| Controller configurati | `~/Library/Application Support/RMG/controllers.json` (GUID, nome, riga di mappatura) |
| Setup salvati (per «Reinstalla») | `~/Library/Application Support/RMG/Installers/<id container>/` |
| Log | `~/Library/Logs/RMG/<container>/<programma>-<data>.log` |
| Libreria RMG (anche su SSD esterno APFS) | Si sceglie in Impostazioni → Archiviazione. Predefinita: `~/Library/Application Support/RMG/Library/` |
| Container (nel codice: `Bottle`) | `<Libreria>/Bottles/<nome>/`, con `bottle.json` (impostazioni e `recent`, gli ultimi programmi eseguiti) e `prefix/` |
| Container su altri dischi | `<posto>/Bottles/<nome>/`. I posti aggiunti stanno in `settings.json` → `extraLocations` (percorso + UUID del volume). «Usa anche questo Mac» usa `~/Library/Application Support/RMG/Container/` |

### Più posti per i container

`AppSettings.containerPlaces` elenca la Libreria RMG (`isMain`) e i dischi aggiunti. Ogni posto si ritrova anche se il disco viene montato con un altro nome, come la libreria. `BottleStore.reload` legge tutti i posti collegati e, per quelli scollegati, tiene l'ultimo elenco noto (salvato anche in `Cache/bottles.json`, così vale già all'avvio). Se lo stesso container (stesso ID) compare in due posti vale il primo.

Con il disco della Libreria RMG scollegato si gioca lo stesso con i container rimasti collegati: `LibraryStore` lavora sulla copia `Cache/library.json` e la marca `pendingSync`. Quando il disco torna, la copia del Mac viene riportata su `library.json` (più i giochi che c'erano solo sul disco) insieme alle copertine nuove. Se si scollega un disco con un gioco aperto, si chiudono solo i container di quel disco.

«Sposta su…» (`MoveContainerSheet`) usa `CopyJob`: copia, verifica e poi chiede se mettere l'originale nel Cestino. Se l'utente lo tiene, l'originale riceve un nuovo ID e il nome «… (copia)», così i giochi puntano solo al container spostato. I percorsi dei giochi sono relativi al C:, quindi non cambiano. `library.json` e le copertine restano nella Libreria RMG.

## Motori

Un motore importato da Sikarugir contiene:

- `wine/`, estratto dall'archivio in `~/Library/Application Support/Sikarugir/Engines`;
- `Frameworks/`, `renderer/` e `Resources/vulkan/`, copiati dal template di Sikarugir.

I JSON dei driver Vulkan puntano a `../../../Frameworks`, quindi la struttura deve restare identica a quella di Sikarugir. RMG copia il motore e non lo collega: continua a funzionare anche dopo aver disinstallato Sikarugir.

Al primo avvio `EngineStore.importIfNeeded` importa da solo il primo motore che trova.

> D3DMetal ha una licenza Apple restrittiva. Per questo RMG non lo include: lo copia dall'installazione di Sikarugir dell'utente, oppure lo prende dal DMG di Game Porting Toolkit scelto dall'utente.

## Renderer

Il renderer si sceglie solo con variabili d'ambiente (`WINEDLLPATH_PREPEND` e simili, le stesse di Sikarugir), senza modificare il prefix. Vedi `WineEnvironment` in `Wine.swift`.

- **D3DMetal**: `WINEDLLPATH_D3DMETAL` viene impostata solo con questo renderer. D3DMetal non esporta `D3D11CoreCreateDevice`, quindi i launcher basati su Chromium vanno avviati con DXVK.
- **DXVK**: DirectX 9–11 via MoltenVK. È il renderer usato per gli installer.
- **DXMT**: DirectX 10–11 su Metal.
- **WineD3D**: nessun override.

`wineboot` (creazione del container) gira con un ambiente neutro.

## Regole automatiche

Sono uguali per tutti i giochi e stanno in `Compatibility.swift` e `Diagnostics.swift`:

- **Installer**: i file `.msi` e quelli con «setup» o «install» nel nome girano con DXVK, perché molti usano Direct3D 10. Il container non viene modificato. RMG conserva una copia dei setup fino a 2 GB, per «Reinstalla».
- **Diagnosi**: se un programma si chiude entro 20 secondi, RMG legge il log. Quando l'errore indica chiaramente il renderer sbagliato (Direct3D 10 con D3DMetal, DirectX 12 con DXVK/DXMT), propone di cambiarlo.
- **Aggiunta automatica** (`InstalledGames`, `LibraryStore.importInstalled`): per ogni container raggiungibile con Steam legge `libraryfolders.vdf` (solo librerie sul C:) e gli `appmanifest_*.acf` con `StateFlags & 4` (installato). Salta i componenti di Steam (appid 228980). L'eseguibile è il più grande della cartella del gioco fino a 5 livelli, escluse cartelle (redist, installer, anti-cheat, `Engine`) e programmi accessori (unins…, crash…): basta che sia nella cartella giusta, perché lo avvia comunque Steam, e per Unreal è quello in `Binaries/Win64`. Copertina e sfondo: CDN di Steam (`library_600x900_2x.jpg`, `library_hero.jpg`, si invia solo l'appid), poi SteamGridDB se c'è la chiave, poi la cache `appcache/librarycache`. La chiave di un gioco è container + `steamapps/common/<cartella>` (`InstalledGames.importKey`), ricavabile dal solo `Game.exe`: evita doppioni con i giochi aggiunti a mano e, in `ignoredImports` di `library.json`, ricorda i giochi tolti dall'utente. Gli altri launcher, con le stesse regole generiche:
  - **Epic**: i file `.item` in `ProgramData/Epic/EpicGamesLauncher/Data/Manifests` (`DisplayName`, `InstallLocation`, `LaunchExecutable`; si saltano installazioni incomplete e voci che non sono `games`). Il gioco parte tramite il launcher con `com.epicgames.launcher://apps/<namespace>%3A<item>%3A<AppName>?action=launch&silent=true` e la sessione segue la cartella del gioco, come per Steam.
  - **GOG**: registro `HKLM\Software\Wow6432Node\GOG.com\Games\<id>` (`gameName`, `path`, `exe`); parte direttamente.
  - **Rockstar**: registro `HKLM\Software\Wow6432Node\Rockstar Games\<voce>` (`InstallFolder`, escluso il launcher); il nome viene dall'elenco dei programmi installati (`Uninstall\…\DisplayName`); l'eseguibile è il programma `Play*.exe` nella cartella, se c'è, altrimenti il più grande.
  - Il registro si legge da `prefix/system.reg` (classe `Registry`, solo valori di testo). Per questi giochi la chiave (container + cartella del gioco) si salva in `Game.importKey`; un gioco con l'eseguibile nella stessa cartella dello stesso container conta come già presente. Le immagini arrivano da SteamGridDB, cercando il nome.

  Gira all'avvio, quando RMG torna in primo piano, a fine gioco, al montaggio dei dischi e ogni 60 s; si spegne con `autoImport` in `settings.json`. I giochi aggiunti vengono annunciati da `ImportedBanner` nella libreria.
- **Giochi di Steam** (`SteamGames`): un eseguibile in `steamapps/common/<cartella>` di un container con Steam parte con `steam.exe -applaunch <appid>` (appid dall'`appmanifest_*.acf` con quella `installdir`). Avviati direttamente si chiuderebbero subito chiedendo a Steam di riavviarli. La sessione segue la cartella del gioco e aspetta fino a 2 minuti che compaia. Eccezione, Easy Anti-Cheat: se nella cartella del gioco c'è `EasyAntiCheat/Settings.json`, Steam avvierebbe il bootstrapper dell'anti-cheat (che su Mac fallisce); RMG apre Steam con `-silent` se serve (pronto quando compare `steamwebhelper.exe`), poi avvia direttamente l'«executable» indicato lì, offline. Vale se l'utente ha scelto quell'eseguibile o uno nella cartella principale del gioco; la scheda del gioco lo dice.
- **Anti-cheat**: riconosciuti dai loro file nella cartella del gioco (BattlEye, Easy Anti-Cheat, Vanguard, Ricochet, EA Javelin…), non dal nome del gioco.

## Configurazione guidata dei launcher

`Launchers.all` descrive ogni launcher: setup ufficiale, server da cui può arrivare, dove finisce l'eseguibile nel C:, argomenti e grafica con cui gira il launcher. Il flusso (`LauncherInstall`):

1. crea il container (Windows 10, grafica D3DMetal per i giochi) e salva `launcher` in `bottle.json`;
2. scarica il setup in `Installers/<id container>/`, così compare anche in «Setup conservati». Il download accetta solo HTTPS, solo i server del launcher dopo i redirect, al massimo 1,5 GB, e solo file che iniziano come un `.exe` («MZ») o un `.msi`;
3. avvia il setup (con DXVK, come tutti gli installer) e aspetta che si chiuda;
4. cerca l'eseguibile nei percorsi noti. Se non c'è, l'utente può ricontrollare o sceglierlo a mano.

Il riconoscimento (`Launchers.installed`) controlla solo l'esistenza di pochi file, quindi gira a ogni lettura dei container: anche i container creati a mano riconoscono il launcher installato. «Avvia» apre il launcher con la sua grafica (`renderer` del profilo: DXVK per i launcher con interfaccia web, che spesso usano Direct3D 10; Steam usa quella del container). I giochi aggiunti alla libreria usano la grafica del container o la propria.

Icone: `LauncherArt` legge l'icona originale dal `.exe` del launcher installato (`ExeIcon`: risorse PE → RT_GROUP_ICON → `.ico`) e la salva in `Cache/Launchers/<id>.png`. I loghi non stanno nel repository perché sono marchi dei rispettivi proprietari; finché un launcher non è installato si vede un riquadro con i suoi colori e la sigla.

## Controller

Wine legge i controller con la libreria SDL del motore (`Frameworks/libSDL2-2.0.0.dylib`): se SDL riconosce il pad come «game controller», Wine lo presenta ai giochi come un controller Xbox (XInput). Xbox, PlayStation e Switch Pro sono riconosciuti da soli; i pad generici no, e i giochi solo-XInput li ignorano.

- `rmg-controller` (`Helpers/rmg-controller.c`) carica la **stessa** libreria SDL del motore, con le stesse variabili (`SDL_JOYSTICK_MFI=0`, `SDL_GAMECONTROLLERCONFIG`), e scrive su stdout righe JSON: l'elenco dei pad (GUID, «riconosciuto», posizione degli assi) e i singoli tasti, assi e croci direzionali. È compilato per x86_64 da `make-app.sh` perché la libreria del motore è solo Intel: gira con Rosetta, come i giochi. Si chiude quando RMG non c'è più.
- `ControllersSection` (Impostazioni → Controller) lo tiene aperto solo mentre la sezione è visibile. La procedura guidata (`ControllerSetupSheet`) chiede un comando alla volta e costruisce la riga di mappatura standard (`GUID,nome,a:b2,dpup:h0.1,leftx:a0,lefttrigger:+a2,…`); i grilletti a riposo in fondo diventano `aN`, le croci direzionali fatte con assi `+aN`/`-aN`. Ogni comando fisico si usa una volta sola.
- Le mappature stanno in `controllers.json`. `WineEnvironment` le passa a ogni avvio in `SDL_GAMECONTROLLERCONFIG` (una per riga), che Wine legge quando il container si accende (winebus parte con il wineserver): un container già acceso va chiuso e riaperto. Dopo il salvataggio RMG riavvia `rmg-controller` e controlla che il pad risulti riconosciuto.
- **Navigazione col controller** (`PadNavigation.swift`): `PadNavigator` avvia `rmg-controller --nav` solo mentre RMG è in primo piano (lo chiude quando un gioco va davanti, così il controller è tutto del gioco). In questa modalità l'helper usa l'API «game controller» di SDL con le mappature salvate: tasti standard A/B/X/Y/LB/RB/Menu, croce direzionale e levetta sinistra ridotta a quattro direzioni. Le direzioni tenute premute si ripetono. Le pagine si registrano con `.padControls(hints:handle:)`: l'ultima visibile riceve i comandi e la sua legenda (`PadLegend`) appare in basso; i simboli seguono il tipo di controller (PlayStation o Xbox). Il primo tasto mostra solo la selezione; il mouse la nasconde; niente comandi con un foglio o un avviso aperto. Sopra le pagine c'è un gestore globale (`setGlobal(always:idle:handle:)` in `RootView`): LB/RB cambiano sezione, Menu (Start/Options) apre la Big Picture, B torna alla Libreria quando nessuna pagina lo usa. Le pagine calcolano le righe della selezione con le stesse colonne delle loro griglie adattive (larghezza misurata con `onGeometryChange`) e scorrono con `ScrollViewReader`: Libreria (`LibraryFocus`: hero, «Continua a giocare», griglia; X scorre i container, B toglie il filtro), scheda del gioco, Container (`ContainerFocus`: container e launcher della configurazione guidata), pagina del container (`DetailFocus`: Avvia, Chiudi tutto, strumenti), Guida (sezione per sezione) e Impostazioni (solo scorrimento per sezioni: i controlli restano al mouse). Per provarla senza controller: avviare RMG con `RMG_PAD_DEBUG=1` e inviare la notifica distribuita `local.rmg.pad` con oggetto `up`, `down`, `left`, `right`, `a`, `b`, `x`, `y`, `lb`, `rb` o `menu`. A fine gioco, se si usava il controller, RMG torna in primo piano.
- **Big Picture** (`BigPicture.swift`): `AppNavigation.bigPicture` mostra `BigPictureView` sopra tutta la finestra (barra degli strumenti nascosta) e `BigPictureMode` mette lo schermo intero, togliendolo alla chiusura solo se l'aveva messo lei. Si apre con Menu (Start/Options) tramite il gestore globale, dal pulsante della libreria o con ⇧⌘B (menu Vista). Select/View (`PadButton.view`, SDL 4) e il tasto centrale (`.guide`, SDL 5) RMG non li usa: macOS li intercetta per Apple Games e il menu della modalità gioco, e il lettore SDL non può impedirlo. In alto a destra la carica della batteria (`Battery`): del Mac da IOKit (`IOPSCopyPowerSourcesInfo`, solo batteria interna) e del controller da `GCController.battery`, se la comunica; aggiornata con la `TimelineView` dell'orologio. La vista si registra con `.padControls(…, exclusive: true)`: niente comandi né legenda globali sotto di lei. Righe: «Continua a giocare» (ultimi 10), «Tutti i giochi», «Launcher» (container con un launcher installato). Sfondo: l'immagine grande del gioco selezionato con dissolvenza e un lento zoom; tutte le misure scalano con l'altezza dello schermo (`unit`). A apre la scheda (A di nuovo gioca), X gioca subito; anche frecce, Invio, Spazio ed Esc. Nel debug si possono inviare anche `view` e `guide`, per controllare che restino ignorati. **TV e altri schermi**: non esiste un'API pubblica per avviare AirPlay o elencare i ricevitori (`AVRoutePickerView` su macOS instrada solo l'audio/video di un `AVPlayer`), quindi la TV si collega dal Centro di Controllo. In duplicazione non serve altro; come schermo esteso compare in `NSScreen.screens`: la vista osserva `didChangeScreenParametersNotification` e mostra un avviso col nome dello schermo nuovo, e Y chiama `BigPictureMode.move(to:)`, che toglie lo schermo intero, sposta la finestra sullo schermo scelto e lo rimette (una finestra a tutto schermo non si sposta direttamente). Alla chiusura la finestra torna alla posizione di prima (`homeFrame`). Con un solo schermo Y mostra i passaggi e apre Impostazioni → Schermi. Con `RMG_PAD_DEBUG=1` l'apertura non mette lo schermo intero, per le prove senza cambiare Space.
- I giochi di Steam lasciano Steam aperto a fine partita (`keepsLauncher`): chiuderlo subito interromperebbe la sincronizzazione dei salvataggi nel cloud.
- Il riquadro «Controller» del container apre `control joy.cpl` per provare tasti e levette dentro Windows.

## Lingue

RMG segue la lingua del sistema: inglese, italiano, spagnolo e francese; per le altre lingue usa l'inglese (`CFBundleDevelopmentRegion` = `en`, `CFBundleLocalizations` in `make-app.sh`).

- Nel codice i testi sono in italiano e fanno da chiave: le stringhe di SwiftUI (`Text("…")`, `Button("…")`) sono già localizzabili, le altre si scrivono `String(localized: "…")`. I messaggi di log (`[RMG] …`), i nomi dei launcher e i percorsi non si traducono.
- Le traduzioni sono in `Resources/<lingua>.lproj/Localizable.strings`; `it.lproj` è vuoto perché la chiave è già il testo.
- `Tools/strings.sh` estrae i testi col compilatore (`-emit-localized-strings`, senza Xcode) e per ogni lingua elenca le chiavi mancanti (`+`) e quelle non più usate (`-`). Va lanciato dopo aver cambiato un testo.
- Per provare una lingua: `open ~/Applications/RMG.app --args -AppleLanguages "(es)"`.

## Guida

Il testo è in `Resources/<lingua>.lproj/Guida.md` (l'originale è quello italiano):

- ogni `## Titolo` è una sezione;
- le righe che iniziano con `- ` sono elenchi puntati;
- il markdown in linea (grassetto, `codice`) funziona.

Dopo una modifica basta rifare `./make-app.sh`.

## Aggiornare D3DMetal

In Impostazioni → Avanzate → «Aggiorna da Game Porting Toolkit…» si sceglie il DMG di Apple. RMG:

1. monta il DMG, compreso quello annidato «Evaluation environment…»;
2. al primo aggiornamento salva la versione attuale in `renderer/d3dmetal-originale`;
3. copia `redist/lib` in `renderer/d3dmetal`.

«Ripristina» rimette la copia salvata e sposta nel Cestino la versione aggiornata.

## Icona e stile

L'icona nasce da `icon_controller.png` (4096 px, sfondo trasparente). Per rigenerarla:

```bash
./Tools/make-icon.sh
```

Lo script compila `Tools/make-icon.swift`, che mette il controller su un riquadro viola a superellisse da 1024 px con riflessi «vetro». Poi crea l'iconset con `sips`, `Resources/AppIcon.icns` con `iconutil` e l'anteprima `docs/icon.png`.

Un'icona Liquid Glass vera (`.icon`) richiede Icon Composer di Xcode.

Il viola è un indaco (`Color.rmgPurple`: #6B54ED in chiaro, #9480FF in scuro), usato con parsimonia: azione principale (`.glassProminent`), selezioni, icone. Tutti gli altri pulsanti usano `.buttonStyle(.soft)` (vetro neutro, rosso solo con `role: .destructive`): il `.tint` dell'app colorerebbe di viola anche i pulsanti `.glass`. La selezione nella barra laterale la disegna `SidebarRow`, perché la selezione standard delle `List` su macOS usa solo l'accento di sistema.

Navigazione: barra laterale con la finestra larga (≥ 1200 pt), `FloatingTabBar` (capsula in vetro nella barra degli strumenti, come Apple Games) a tutto schermo o sotto i 1080 pt. Il cambio è animato e avviene solo quando si supera una soglia, così il pulsante della barra laterale funziona anche a mano: barra laterale nascosta = barra mobile. La barra degli strumenti è trasparente e senza titolo (`toolbar(removing: .title)`); per questo i pulsanti delle pagine hanno davanti un `ToolbarSpacer(.flexible)`, altrimenti finirebbero a sinistra.

La barra mobile si aggiunge con `.floatingTabBar()`, che legge `AppNavigation.showsTabs`. Va messa anche sulle pagine aperte dentro un `NavigationStack` (gioco, container): gli elementi `.principal` della pagina radice lì non si vedono.

Le pagine di dettaglio (container, gioco) sono fatte di sezioni: `SectionLabel` + una scheda `.rmgCard()` con righe `CardRow` o riquadri `ActionTile`. Le impostazioni (`RunSettingsSections(cards: true)`) non usano `Form`, che aggiungerebbe un rientro diverso dalle altre schede.

## Sicurezza e prestazioni

Sicurezza:
- `settings.json` ha permessi 0600, perché contiene la API key di SteamGridDB. Non uso il Portachiavi: con la firma ad-hoc chiederebbe il permesso a ogni nuova compilazione.
- SteamGridDB usa una sessione `ephemeral` con tempi massimi. Il nome del gioco va nell'indirizzo come segmento codificato, così un «/» o un «?» non cambiano la chiamata. Le immagini si scaricano solo via HTTPS (la API key non ci viene mai inviata), fino a 25 MB e solo se sono immagini vere.
- I nomi di copertine e sfondi letti da `library.json` passano da `Paths.isPlainFileName`, quindi niente `../`. Le immagini trascinate vengono controllate per estensione e dimensione.

Prestazioni:
- I log si leggono solo in coda (`LogFile.tail`, ultimi 4 MB). `Diagnosis.cached` ricorda il risultato per percorso, dimensione e impostazioni, così il corpo delle viste non rilegge il file.
- `ArtCache` tiene le immagini in un `NSCache` con limite di costo (circa 200 MB di pixel), che si svuota da solo quando la memoria serve al gioco. Il colore d'accento è calcolato una volta per immagine con un `CIContext` condiviso.
- I posti dei container (`AppSettings.containerPlaces`) sono ricalcolati solo con `refresh()` e quando si aggiunge o toglie un posto, non a ogni disegno.
- Copie (`CopyJob`): l'avanzamento si misura dallo spazio libero del disco di destinazione, una volta al secondo, invece di lanciare `du`. La barra è `CopyProgressView`, condivisa da tutte le copie.
- Le copie dei setup (`KeptSetups.keep`) girano fuori dal thread principale. Log e setup della pagina del container si caricano in `.task`, non nel corpo della vista.
- La cronologia delle sessioni tiene le ultime 40 concluse.

## Release

Per pubblicare una versione:

```bash
./make-dmg.sh 0.1
gh release create v0.1 build/RMG-0.1.dmg build/RMG-0.1.dmg.sha256 --title "RMG 0.1" --notes-file note.md
```

`make-dmg.sh` lancia `make-app.sh` con `NO_INSTALL=1` e `VERSION=<versione>`, così crea solo `build/RMG.app` senza toccare la copia installata. Poi crea con `hdiutil` una DMG APFS compressa (ULFO) che contiene `RMG.app` e il collegamento «Applicazioni», più il suo SHA-256.

La firma è **ad-hoc**: l'app è installabile, ma al primo avvio macOS chiede «Apri comunque» in Impostazioni di Sistema → Privacy e sicurezza. Il README spiega come fare. Per toglierlo servono un certificato Developer ID (Apple Developer Program), `codesign --options runtime` con le entitlement necessarie a Wine e la notarizzazione con `xcrun notarytool` + `stapler`.
