## Fonctionnement
RMG exécute les programmes Windows directement sur le Mac, sans machine virtuelle. Deux notions à connaître :
- **Conteneur** : un petit "PC Windows" avec son propre disque C:. Vous y installez un launcher et ses jeux.
- **Jeu** : une fiche de la bibliothèque qui pointe vers l’exécutable du jeu dans un conteneur.

Pour revoir la présentation du premier lancement : menu **Aide → Bienvenue dans RMG**.

## Un conteneur par launcher
Créez un conteneur pour chaque launcher (un pour Steam, un pour Epic) et installez-y tous les jeux de ce launcher. Le launcher est ainsi installé et mis à jour une seule fois, et les problèmes d’un conteneur n’affectent pas les autres.
- Un jeu sans launcher peut avoir son propre conteneur.
- Avant d’expérimenter, vous pouvez dupliquer un conteneur (Conteneurs → Dupliquer).

## Choisir les graphismes
Les graphismes traduisent DirectX en Metal. Ils se choisissent dans « Graphismes » des réglages du conteneur, et un jeu peut en utiliser d’autres avec « Réglages personnalisés ».
- **D3DMetal** (par défaut) : DirectX 11 et 12. Le meilleur pour les jeux récents.
- **DXVK** : DirectX 9, 10 et 11 via Vulkan. Pour les anciens jeux, les installateurs et de nombreux launchers à interface web (ils utilisent Direct3D 10, absent de D3DMetal).
- **DXMT** : DirectX 10 et 11 directement sur Metal. Alternative expérimentale.
- **WineD3D** : lent mais compatible, dernier recours.

Une combinaison qui fonctionne souvent : **conteneur en DXVK** (pour que le launcher démarre) et **jeu en D3DMetal** avec des réglages personnalisés. Le jeu lancé depuis sa fiche utilise ses graphismes même s’il passe par le launcher.

## Installer un launcher ou un jeu
Le plus simple : **Conteneurs → Configuration guidée**. Choisissez le launcher (Steam, Epic Games, GOG Galaxy, EA app, Ubisoft Connect, Battle.net, Rockstar Games, Amazon Games) et RMG crée le conteneur, télécharge le setup depuis le site officiel et le lance. Suivez l’installation ; à la fin, « Démarrer » ouvre directement le launcher. Vous pouvez aussi utiliser le bouton +, ou dans un conteneur existant la flèche à côté de « Démarrer » → « Installer un launcher ». Origin n’existe plus : l’EA app le remplace.

Pour les autres programmes, utilisez « Ajouter un jeu » → « Installer depuis un setup », ou Conteneurs → « Exécuter un programme… ».
- Les installateurs utilisent toujours DXVK, même si le conteneur est en D3DMetal. Ensuite, le conteneur reste tel quel.
- RMG conserve une copie des setups (jusqu’à 2 Go) pour les relancer avec « Réinstaller ».
- La première fenêtre de certains launchers reste noire quelques secondes : patientez avant de la fermer.

## Jeux ajoutés automatiquement
Les jeux installés avec **Steam, Epic Games, GOG Galaxy et Rockstar Games** apparaissent automatiquement dans la bibliothèque, avec jaquette et arrière-plan (hors Steam, les images viennent de SteamGridDB si vous avez une clé API). RMG vérifie les conteneurs au lancement, quand vous revenez sur RMG et chaque minute, donc aussi à la fin d’un téléchargement. Un jeu retiré de la bibliothèque n’est pas rajouté (vous pouvez toujours l’ajouter à la main). Désactivez-le dans **Réglages → Général**.

Les jeux Epic démarrent via le launcher Epic, comme ceux de Steam. Les jeux GOG démarrent directement ; ceux de Rockstar via leur programme « Play… », qui ouvre le launcher.

Les jeux Steam ne démarrent que via Steam : avec « Jouer », RMG les fait lancer par Steam, en l’ouvrant si besoin. Les arguments du jeu sont transmis à Steam.

Si le jeu utilise Easy Anti-Cheat (dossier `EasyAntiCheat` à côté du jeu), Steam lancerait l’anti-triche, qui ne fonctionne pas sur Mac. RMG ouvre Steam et essaie de lancer le jeu directement sans lui : si cela fonctionne, vous jouez hors ligne. Certains jeux vérifient qu’ils ont été lancés avec l’anti-triche et demandent à Steam de les relancer : l’erreur de l’anti-triche apparaît alors et le jeu ne peut pas être joué sur Mac.

## Jeux lancés depuis un launcher
En ajoutant le jeu, choisissez l’exécutable du **dossier du jeu** qui le lance (souvent « Play… » ou « Launcher »). Il ouvre généralement un petit launcher puis le jeu.
- RMG considère le jeu ouvert tant qu’un programme de son dossier tourne : le temps de jeu est juste même si le premier exécutable se ferme aussitôt.
- Si le jeu ne démarre pas tout seul, lancez d’abord le launcher (ajoutez-le aussi à la bibliothèque) et démarrez le jeu depuis celui-ci.

## Le jeu se ferme aussitôt
Si un jeu se ferme en quelques secondes, sa fiche affiche les erreurs du journal et les causes probables.
- Si « Utiliser DXVK » ou « Utiliser D3DMetal » apparaît, appuyez dessus et réessayez : RMG a reconnu les bons graphismes dans le journal.
- Activez « Mode diagnostic » (réglages → Avancé) pour un journal plus détaillé, puis réessayez et ouvrez le journal.
- MetalFX est expérimental : s’il est activé et que le jeu se ferme aussitôt, désactivez-le (réglages → Avancé).

## Le launcher reste blanc ou noir
Quelques secondes, c’est normal. Si cela persiste :
- passez le conteneur en DXVK (beaucoup de launchers utilisent Direct3D 10) ;
- de nombreux launchers basés sur Chromium acceptent des arguments pour désactiver l’accélération de l’interface (par exemple `-cef-disable-gpu -cef-disable-gpu-compositing`). Ajoutez le launcher à la bibliothèque et saisissez-les dans « Arguments de lancement ».

## Relancer un programme
Dans le conteneur, « Démarrer … » relance le dernier programme exécuté. La flèche à côté affiche les autres programmes récents et « Choisir un programme… » pour en ouvrir un nouveau.

## Un launcher ne démarre plus après une mise à jour
Ouvrez le conteneur et, dans « Setups conservés », appuyez sur « Réinstaller » sur le setup du launcher : il se réinstalle par-dessus la version cassée sans toucher aux jeux. Si le setup n’est pas dans la liste, exécutez-le une fois avec « Exécuter un programme… » et RMG le conservera.

## Anti-triche
RMG reconnaît les anti-triche à leurs fichiers et vous l’indique sur la fiche du jeu.
- **Au niveau du noyau** (Vanguard, Ricochet, EA Javelin, FACEIT…) : le jeu ne peut pas fonctionner sur Mac.
- **BattlEye et Easy Anti-Cheat** : le jeu en ligne est presque toujours bloqué. Le solo fonctionne si l’anti-triche peut être désactivé, généralement dans les réglages du launcher ou avec un argument de lancement indiqué par le développeur. Pour les jeux Steam avec Easy Anti-Cheat, RMG essaie automatiquement (voir « Jeux ajoutés automatiquement »).

## Réglages graphiques dans le jeu
Si le jeu permet de choisir entre **DirectX 12** et **Vulkan**, choisissez DirectX 12 : avec D3DMetal il passe directement par Metal, tandis que Vulkan passe par MoltenVK et est plus lent.
- Si le jeu démarre déjà en Vulkan et plante avant le menu, modifiez l’option dans son fichier de réglages. Il se trouve généralement dans Documents sur le disque C: (Conteneurs → Disque C: → users → votre nom → Documents).

## Manettes
Les manettes Xbox, PlayStation (DualShock 4, DualSense) et Switch Pro fonctionnent directement : les jeux les voient comme une manette Xbox, avec les bons boutons à l’écran.

Les autres manettes (par exemple une manette PS2 avec adaptateur USB ou une manette générique) se configurent une fois dans **Réglages → Manettes** : appuyez sur « Configurer… » puis sur les boutons demandés par RMG. Si la manette a un bouton « Analog », activez-le avant de commencer. La configuration vaut pour tous les conteneurs. Si un conteneur est déjà ouvert (par exemple Steam), fermez-le et rouvrez-le.

Pour tester boutons et sticks dans Windows : page du conteneur → **Controller**.

### Big Picture
Big Picture, c’est RMG en plein écran pour la TV et le canapé : grand arrière-plan du jeu sélectionné, rangées de jaquettes (« Reprendre », « Tous les jeux », « Launchers ») et textes lisibles de loin.
- Elle s’ouvre avec **Start** (Menu sur Xbox, Options sur PlayStation), avec le bouton TV de la bibliothèque ou avec **⇧⌘B**. Select et le bouton central restent à macOS, qui les utilise pour Apple Games et le menu du mode Jeu.
- En haut à droite s’affiche la batterie du Mac et, si la manette l’indique, celle de la manette.
- **Croix / stick** : passez d’une jaquette et d’une rangée à l’autre (aussi **LB / RB**). **A / ✕** ouvre la fiche du jeu, puis **A / ✕** encore pour jouer ; **X / □** lance directement le jeu. Sur les launchers, **A / ✕** ouvre le launcher.
- **B / ○** (ou de nouveau **Start**) revient en arrière et quitte Big Picture. Le clavier fonctionne aussi : flèches, Entrée, Espace et Échap.
- Quand vous quittez le jeu, RMG revient dans Big Picture.

**Jouer sur la TV.** macOS ne permet pas aux apps de lancer AirPlay elles-mêmes : la TV se connecte depuis le Mac, centre de contrôle → **Recopie de l’écran** → choisissez la TV ou l’appareil AirPlay. En recopie, Big Picture apparaît aussitôt sur la TV. Si vous utilisez la TV comme écran séparé (ou un câble HDMI), RMG vous le signale et **Y / △** déplace Big Picture sur l’autre écran ; quand vous quittez, la fenêtre revient à sa place. Sans autre écran, **Y / △** affiche ces étapes et ouvre Réglages → Moniteurs. AirPlay ajoute un peu de latence : pour les jeux rapides, un câble est préférable.

### Utiliser RMG avec une manette
Avec RMG au premier plan, appuyez sur n’importe quel bouton : la sélection apparaît et, en bas, la légende des boutons (avec les symboles Xbox ou PlayStation de votre manette).
- **LB / RB** (L1 / R1) : passer entre Bibliothèque, Conteneurs, Guide et Réglages. **Start / Options** : Big Picture.
- **Bibliothèque** : avec la croix ou le stick gauche, déplacez-vous entre le jeu à la une, « Reprendre » et la grille. **A / ✕** lance le jeu, **Y / △** ouvre sa fiche, **X / □** affiche un conteneur à la fois, **B / ○** revient à tous.
- **Conteneurs** : **A / ✕** démarre le launcher du conteneur (ou ouvre sa page), **Y / △** ouvre la page. Sur la page, choisissez « Démarrer », « Tout fermer » ou les outils Windows ; **B / ○** revient en arrière. Sur les launchers de la configuration guidée, **A / ✕** lance l’installation.
- **Guide** : haut et bas pour parcourir les sections. **Réglages** : haut et bas pour défiler ; les options se modifient à la souris.
- Quand vous quittez le jeu, RMG revient au premier plan. Toucher la souris masque la sélection.

## Performances
- Gardez la Bibliothèque RMG sur un disque APFS rapide (interne, Thunderbolt ou USB 3.1 à 10 Gb/s).
- « Advertise AVX » (dans Avancé) est requis par de nombreux jeux récents : laissez-le activé.
- « Afficher les FPS » affiche les FPS et l’utilisation du GPU : utile pour savoir si les graphismes sont le goulot d’étranglement.
- « Mode Retina » est plus net mais beaucoup plus exigeant : laissez-le désactivé pour les jeux gourmands.

## Conteneurs sur plusieurs disques
Vous pouvez garder certains conteneurs sur le Mac et d’autres sur un SSD externe.
- Dans Réglages → « Autres disques pour les conteneurs », ajoutez l’autre disque (APFS), ou « Utiliser aussi ce Mac ».
- Ouvrez un conteneur et choisissez **Déplacer vers…**. RMG copie le conteneur, vérifie la copie et seulement ensuite vous demande s’il faut placer l’original dans la corbeille. Les jeux restent dans la bibliothèque.
- Quand un disque est déconnecté, ses conteneurs et ses jeux restent visibles comme « Disque non connecté » et redeviennent disponibles dès que vous le reconnectez.
- Les jeux des conteneurs du Mac fonctionnent sans le SSD, même si la Bibliothèque RMG s’y trouve : le temps de jeu et les jeux ajoutés restent sur le Mac et reviennent sur le SSD dès que vous le reconnectez.

## Mettre à jour D3DMetal
Quand Apple publie un nouveau Game Porting Toolkit, téléchargez le DMG et choisissez Réglages → Avancé → « Mettre à jour depuis Game Porting Toolkit… ». RMG conserve la version actuelle et « Restaurer » permet de revenir en arrière.
