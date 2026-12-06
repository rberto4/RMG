## Come funziona
RMG fa girare i programmi Windows direttamente sul Mac, senza macchine virtuali. Ci sono due cose da conoscere:
- **Container**: un piccolo "PC Windows", con il suo disco C:. Dentro installi un launcher e i suoi giochi.
- **Gioco**: una scheda della libreria che punta all'eseguibile del gioco dentro un container.

Per rivedere la presentazione del primo avvio: menu **Aiuto → Benvenuto in RMG**.

## Un container per launcher
Crea un container per ogni launcher (per esempio una per Steam, una per Epic) e installa lì dentro tutti i giochi di quel launcher. Così il launcher si installa e si aggiorna una volta sola, e i problemi di un container non toccano gli altri.
- Un gioco senza launcher può stare in un container tutto suo.
- Prima di fare esperimenti puoi duplicare un container (Container → Duplica).

## Quale grafica scegliere
La grafica traduce DirectX in Metal. Si sceglie in «Grafica» nelle impostazioni del container, e un gioco può averne uno diverso con «Impostazioni personalizzate».
- **D3DMetal** (predefinito): DirectX 11 e 12. È il migliore per i giochi recenti.
- **DXVK**: DirectX 9, 10 e 11 tramite Vulkan. Serve per i giochi vecchi, per gli installer e per molti launcher con l'interfaccia web (usano Direct3D 10, che D3DMetal non ha).
- **DXMT**: DirectX 10 e 11 direttamente su Metal. Alternativa sperimentale.
- **WineD3D**: lento ma compatibile, ultima spiaggia.

Una combinazione che funziona spesso: **container su DXVK** (così il launcher parte) e **gioco su D3DMetal** con le impostazioni personalizzate. Il gioco avviato dalla sua scheda usa la sua grafica anche se passa dal launcher.

## Installare un launcher o un gioco
Il modo più semplice è **Container → Configurazione guidata**: scegli il launcher (Steam, Epic Games, GOG Galaxy, EA app, Ubisoft Connect, Battle.net, Rockstar Games, Amazon Games) e RMG crea il container, scarica il setup dal sito ufficiale e lo avvia. Tu segui l'installazione; alla fine «Avvia» apre direttamente il launcher. Si può fare anche dal pulsante + scegliendo il tipo di container, o in un container esistente dalla freccia accanto ad «Avvia» → «Installa un launcher». Origin non esiste più: al suo posto c'è l'EA app.

Per gli altri programmi usa «Aggiungi gioco» → «Installa da un setup», oppure Container → «Esegui un programma…».
- Gli installer partono sempre con DXVK, anche se il container è su D3DMetal. Finita l'installazione il container resta com'era.
- RMG conserva una copia dei setup (fino a 2 GB) per poterli rilanciare con «Reinstalla».
- La prima finestra di alcuni launcher resta nera per qualche secondo: aspetta prima di chiuderla.

## Giochi aggiunti da soli
I giochi che installi con **Steam, Epic Games, GOG Galaxy e Rockstar Games** compaiono da soli nella libreria, con copertina e sfondo (fuori da Steam le immagini arrivano da SteamGridDB, se hai la API key). RMG controlla i container all'avvio, quando torni su RMG e ogni minuto, quindi anche quando un download finisce. Se togli un gioco dalla libreria non viene riaggiunto (puoi sempre aggiungerlo a mano). L'aggiunta automatica si spegne in **Impostazioni → Generale**.

I giochi di Epic partono tramite il launcher di Epic, come quelli di Steam. Quelli di GOG partono direttamente; quelli di Rockstar dal loro programma «Play…», che apre il launcher.

I giochi di Steam partono solo tramite Steam: con «Gioca» RMG li fa avviare a Steam, aprendolo se è chiuso. Gli argomenti del gioco vengono passati a Steam.

Se il gioco usa Easy Anti-Cheat (cartella `EasyAntiCheat` accanto al gioco), Steam avvierebbe l'anti-cheat, che su Mac non funziona e blocca tutto («anti-cheat mancante» o simili). In questo caso RMG apre Steam e prova ad avviare direttamente il gioco senza anti-cheat: se funziona si gioca offline. Alcuni giochi però controllano di essere partiti con l'anti-cheat e si fanno riavviare da Steam: allora compare l'errore dell'anti-cheat e su Mac non c'è modo di giocarli. Aggiungi alla libreria l'eseguibile del gioco o quello nella cartella principale: RMG trova da solo quello giusto.

## Giochi che partono da un launcher
Quando aggiungi il gioco scegli l'eseguibile che si trova nella **cartella del gioco** e che lo avvia (spesso si chiama «Play…» o «Launcher»). Di solito apre il launcher in versione ridotta e poi il gioco.
- RMG considera il gioco aperto finché gira un programma della sua cartella: il tempo di gioco è giusto anche se il primo eseguibile si chiude subito.
- Se il gioco non parte da solo, avvia prima il launcher (aggiungilo anche lui alla libreria) e lancia il gioco da lì.

## Il gioco si chiude subito
Se un gioco si chiude entro pochi secondi, la sua scheda mostra gli errori del log e le cause probabili.
- Se compare «Usa DXVK» o «Usa D3DMetal», premilo e riprova: RMG ha riconosciuto la grafica giusta dal log.
- Attiva «Modalità diagnostica» (impostazioni → Avanzate) per avere un log più dettagliato, poi riprova e apri il log.
- MetalFX è sperimentale: se è acceso e il gioco si chiude subito, spegnilo (impostazioni → Avanzate).

## Il launcher resta bianco o nero
Per qualche secondo è normale. Se resta così:
- metti il container su DXVK (molti launcher usano Direct3D 10);
- molti launcher basati su Chromium accettano argomenti per spegnere l'accelerazione grafica dell'interfaccia (per esempio `-cef-disable-gpu -cef-disable-gpu-compositing`). Aggiungi il launcher alla libreria e scrivili in «Argomenti di avvio».

## Rilanciare un programma
Nel container, «Avvia …» rilancia l'ultimo programma eseguito. La freccia accanto mostra gli altri recenti e «Scegli un programma…» per aprirne uno nuovo.

## Un launcher non parte più dopo un aggiornamento
Apri il container e, in «Setup conservati», premi «Reinstalla» sul setup del launcher: si reinstalla sopra la versione rotta senza toccare i giochi. Se il setup non è nell'elenco, rieseguilo una volta con «Esegui un programma…» e RMG lo conserva.

## Anti-cheat
RMG riconosce gli anti-cheat dai loro file e te lo dice nella scheda del gioco.
- **A livello kernel** (Vanguard, Ricochet, EA Javelin, FACEIT…): il gioco non può funzionare su Mac.
- **BattlEye ed Easy Anti-Cheat**: l'online è quasi sempre bloccato. Il single player funziona se l'anti-cheat si può disattivare, di solito nelle impostazioni del launcher o con un argomento di avvio indicato dallo sviluppatore. Per i giochi di Steam con Easy Anti-Cheat RMG lo salta da solo (vedi «Giochi aggiunti da soli»).

## Impostazioni grafiche dentro il gioco
Se il gioco permette di scegliere fra **DirectX 12** e **Vulkan**, scegli DirectX 12: con D3DMetal va su Metal direttamente, mentre Vulkan passa da MoltenVK ed è più lento.
- Se il gioco parte già in Vulkan e crasha prima del menu, cambia l'opzione nel suo file delle impostazioni. Di solito sta in Documenti del disco C: (Container → Apri C: → users → il tuo nome → Documents).

## Controller
I controller Xbox, PlayStation (DualShock 4, DualSense) e Switch Pro funzionano da soli: i giochi li vedono come un controller Xbox, con i tasti giusti a schermo.

Gli altri controller (per esempio un pad PS2 con adattatore USB o un pad generico) si configurano una volta in **Impostazioni → Controller**: premi «Configura…» e poi i tasti che RMG chiede. Se il pad ha un tasto «Analog», accendilo prima di iniziare. La configurazione vale per tutti i container. Se un container è già acceso (per esempio Steam), chiudilo e riaprilo.

Per provare tasti e levette dentro Windows: pagina del container → **Controller**.

### Big Picture
La Big Picture è RMG a tutto schermo, pensato per la TV e il divano: sfondo grande del gioco selezionato, righe di copertine («Continua a giocare», «Tutti i giochi», «Launcher») e testi leggibili da lontano.
- Si apre con **Start** (Menu su Xbox, Options su PlayStation), dal pulsante con la TV nella libreria oppure con **⇧⌘B**. Select e il tasto centrale restano a macOS, che li usa per Apple Games e il menu della modalità gioco.
- In alto a destra c'è la carica della batteria del Mac e, se il controller la comunica, anche quella del controller.
- **Croce / levetta**: ti sposti tra copertine e righe (anche **LB / RB**). **A / ✕** apre la scheda del gioco, poi **A / ✕** di nuovo per giocare; **X / □** gioca subito. Sui launcher **A / ✕** apre il launcher.
- **B / ○** (o di nuovo **Start**) torna indietro ed esce dalla Big Picture. Funziona anche con la tastiera: frecce, Invio, Spazio ed Esc.
- Quando chiudi il gioco, RMG torna nella Big Picture.

**Giocare sulla TV.** macOS non permette alle app di avviare AirPlay da sole, quindi la TV si collega dal Mac: Centro di Controllo → **Duplica schermo** → scegli la TV o il dispositivo AirPlay. Duplicando lo schermo la Big Picture compare subito sulla TV. Se usi la TV come schermo separato (o un cavo HDMI), RMG lo avvisa e **Y / △** sposta la Big Picture sull'altro schermo; quando esci, la finestra torna dov'era. Senza altri schermi, **Y / △** mostra questi passaggi e apre Impostazioni → Schermi. AirPlay aggiunge un po' di ritardo: per i giochi più veloci è meglio il cavo.

### Usare RMG con il controller
Con RMG in primo piano premi un tasto qualsiasi: compare la selezione e, in basso, la legenda dei tasti (con i simboli Xbox o PlayStation del tuo controller).
- **LB / RB** (L1 / R1): passa tra Libreria, Container, Guida e Impostazioni. **Start / Options**: Big Picture.
- **Libreria**: con la croce o la levetta sinistra ti sposti tra gioco in primo piano, «Continua a giocare» e la griglia. **A / ✕** gioca, **Y / △** apre la scheda del gioco, **X / □** mostra un container alla volta, **B / ○** torna a tutti.
- **Container**: **A / ✕** avvia il launcher del container (o apre la sua pagina), **Y / △** apre la pagina. Nella pagina scegli «Avvia», «Chiudi tutto» o gli strumenti di Windows; **B / ○** torna indietro. Sui launcher della configurazione guidata **A / ✕** avvia l'installazione.
- **Guida**: su e giù per le sezioni. **Impostazioni**: su e giù per scorrere; le opzioni si cambiano col mouse.
- Quando chiudi il gioco, RMG torna in primo piano da solo. Se tocchi il mouse la selezione sparisce.

## Prestazioni
- Tieni la Libreria RMG su un disco APFS veloce (interno, Thunderbolt o USB 3.1 da 10 Gb/s).
- «Advertise AVX» (in Avanzate) serve a molti giochi recenti: lascialo acceso.
- «Mostra FPS» mostra FPS e uso della GPU: utile per capire se il collo di bottiglia è la grafica.
- «Modalità Retina» dà più nitidezza ma pesa molto: lasciala spenta per i giochi pesanti.

## Container su dischi diversi
Puoi tenere alcuni container sul Mac e altri su un SSD esterno.
- In Impostazioni → «Altri dischi per i container» aggiungi l'altro disco (APFS), oppure «Usa anche questo Mac».
- Apri un container e scegli **Sposta su…**. RMG copia il container, controlla la copia e solo dopo ti chiede se mettere l'originale nel Cestino. I giochi restano in libreria.
- Con un disco scollegato, i suoi container e i suoi giochi restano visibili come «Disco non collegato» e tornano disponibili appena lo ricolleghi.
- I giochi dei container sul Mac funzionano anche senza l'SSD, anche se la Libreria RMG è lì: tempo di gioco e giochi aggiunti restano sul Mac e tornano sull'SSD appena lo ricolleghi.

## Aggiornare D3DMetal
Quando Apple pubblica un nuovo Game Porting Toolkit, scarica il DMG e scegli Impostazioni → Avanzate → «Aggiorna da Game Porting Toolkit…». RMG salva la versione attuale e con «Ripristina» puoi tornare indietro.
