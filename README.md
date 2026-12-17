<a id="top"></a>

<p align="center">
  <img src="assets/icon.png" alt="Logo Körün" width="160" />
</p>

<h1 align="center">Körün</h1>

<p align="center">
  <strong>Dual-pane file manager for Linux and Windows — with built-in previews.</strong><br>
  <em>Gestionnaire de fichiers double panneau pour Linux et Windows — avec aperçus intégrés.</em><br>
  <em>Linux ve Windows için yerleşik önizlemelerle çift panelli dosya yöneticisi.</em>
</p>

<p align="center">
  <a href="https://flutter.dev"><img src="https://img.shields.io/badge/Flutter-3.47.5-02569B?logo=flutter" alt="Flutter" /></a>
  <img src="https://img.shields.io/badge/platform-Linux%20%7C%20Windows-2F6F8F" alt="Linux et Windows" />
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-2DD4BF" alt="Licence MIT" /></a>
</p>

<p align="center">
  <strong>Langues du README :</strong>
  <a href="#english">🇬🇧 English</a> ·
  <a href="#francais">🇫🇷 Français</a> ·
  <a href="#turkce">🇹🇷 Türkçe</a>
</p>

---

<a id="english"></a>
## 🇬🇧 English

Körün is a dual-pane file manager for Linux and Windows. Each pane has its own
tabs, history, search, sorting, sorting options, and a real file preview. The
interface is available in 12 languages.

### Highlights

#### Panes, tabs, and layout
- **Two independent panes** with their own navigation history.
- **Tabs in each pane**: open several folders at the same time. Each tab keeps
  its folder, history, and selection. Use `+` in the tab bar to add a tab and
  the cross to close it. `Ctrl+T` opens a tab and `Ctrl+W` closes it.
- **Show or hide a pane** from Settings. Körün always keeps at least one pane
  visible.
- **Swap panes** with the exchange button in the top bar.
- **Previews**: one preview per pane or one shared preview for the active pane.
  Each preview can be placed left, right, or hidden. By default the previews
  sit between the two file panes.
- **Default view and sort** in Settings: list or grid, name/size/date, and
  ascending order. The choice is saved.
- **Quick folders**: Desktop, Downloads, Documents, Videos, Pictures, Music.

#### Previews
- Images, SVG, and PDF.
- Text and source code, with line numbers.
- Video thumbnails and audio covers (requires `ffmpeg`).
- Office documents converted to PDF (requires LibreOffice `soffice`).
- Archive contents: entry list and contained images for ZIP/CBZ and TAR
  variants. 7z/RAR preview is not built in.
- Comic books **CBZ** (built in) and **CBR** (uses `unrar` or 7-Zip when
  installed), with previous/next page navigation.
- **Hex editor** for binary files and unknown formats: shows hexadecimal and
  ASCII columns, moves by 4 KiB blocks, and can edit and save in place with a
  confirmation dialog. A read-only banner appears when the file cannot be
  opened for writing (for example, a system file).

#### Files and folders
- Open, **Open with…** (Linux and Windows), copy, cut, paste, send to,
  share, rename, batch rename, properties, new folder.
- **Share**: right-click one or more files or folders and choose **Share**.
  Körün shows a temporary read-only link for this computer and the local network.
  The link works in any browser on Windows and Linux, with no extra software.
  Sharing stops when the share window closes.
- **Network**: open the folder menu in the path bar and choose **Network** or
  **Connect to server…**. **Connect to server…** accepts an address and optional
  user name and password. On Linux, if `gvfs-smb` is missing, the window offers
  a button to install the Samba tools with the system package manager.
  Enter a server or share address (for example `\\server\share` or
  `smb://server/share`). On Linux, SMB shares use `gio` and GVFS (`gvfs-smb`);
  on Windows, Körün uses UNC paths and shows workgroup computers and shares.
- **Samba sharing (Linux)**: right-click a folder and choose **Share with
  Samba…**, or use **Share this folder with Samba…** in the folder menu. Körün
  can install Samba, adds a guest share in `/etc/samba/korun-shares.conf`,
  restarts the service, opens the firewall when possible and shows the
  `\\address\share` link for other computers. A polkit password prompt is
  required.
- **Favorites**: click the star in the path bar to add or remove the current
  folder. Favorites appear in the folder menu next to quick folders and are
  saved between sessions.
- **Trash**: deleting moves items to the trash instead of erasing them. The
  trash button in the top bar lists deleted items and lets you restore, delete
  permanently, or empty the trash. Linux uses the standard freedesktop trash
  (`~/.local/share/Trash`); Windows uses `%LOCALAPPDATA%\Korun\Trash`.
- **Drag and drop inside Körün**: drag one or several selected items onto a
  folder or onto the empty area of a pane to move them. The target folder is
  highlighted. Dropping from the desktop or another file manager is not
  supported.
- **Archives**: create ZIP, TAR, TAR.GZ, TAR.BZ2, TAR.XZ, and standalone
  GZIP/BZIP2/XZ files. If 7-Zip or WinRAR/RAR is installed, Körün can also
  create 7z and RAR archives. Körün offers the built-in encoder or each
  detected external tool, with a compression-level control when supported.
  Safe extraction of ZIP/CBZ and TAR variants, standalone decompression, and
  extraction of 7z/RAR with compatible installed tools.
- **Hidden files** toggle (`Ctrl+H`), date editor, and folder refresh.
- **Search** (`Ctrl+F`) uses a local index of accessible drives and network
  shares. Filters can be combined: name, path, extension, category, size, and
  modified date. `content:` searches text files up to 1 MiB.
- **Ötken**: snapshot history for Btrfs or Timeshift snapshots.

#### Appearance and language
- Light, dark, and OLED-black themes.
- Preset accent colors and custom themes.
- 12 interface languages: 🇫🇷 Français, 🇬🇧 English, 🇵🇹 Português,
  🇪🇸 Español, 🇸🇦 العربية, 🇹🇷 Türkçe, 🇦🇿 Azərbaycanca, 🇺🇿 Oʻzbekcha,
  🇰🇿 Qazaqşa, 🇹🇲 Türkmençe, 🇰🇬 Qırğızça, and Tatarça.

### Keyboard shortcuts

| Shortcut | Action |
| --- | --- |
| `Tab` | Switch the active pane |
| `Ctrl+H` | Show or hide hidden files |
| `F2` | Rename the selected item |
| `F5` | Copy the selection to the other pane |
| `F6` | Move the selection to the other pane |
| `Ctrl+A` | Select all items in the active pane |
| `Ctrl+M` | Batch rename |
| `Delete` | Move the selection to the trash |
| `Ctrl+F` | Search files |
| `Ctrl+T` | New tab in the active pane |
| `Ctrl+W` | Close the active tab |

### Optional dependencies

| Tool | Used for |
| --- | --- |
| `ffmpeg` | Video thumbnails and audio covers |
| LibreOffice (`soffice`) | Office document preview |
| 7-Zip or WinRAR/RAR | Creating 7z/RAR archives and extracting them |
| `unrar` or 7-Zip | CBR comic preview |

Without these tools, Körün shows the file-type icon and a clear message
instead of binary data. The tools are not bundled with the release packages.

### Installation

#### One-line install (Linux x86_64)

```sh
curl -L https://raw.githubusercontent.com/davidharputoglu/korun/main/install.sh | bash
```

The script first asks for the **installer language**: Français, English, or
Türkçe. Then it asks for the installation format:

- **Debian, Ubuntu and derivatives:** `.deb` package, AppImage, or source code.
- **Fedora, RHEL, openSUSE and derivatives:** `.rpm` package, AppImage, or source code.
- **Arch Linux:** `.pkg.tar.zst` package, AppImage, or source code.
- **Other distributions:** AppImage or source code.

The script also asks whether to create a **desktop shortcut**. For AppImage and
source code, it asks for the **installation folder**:

- **AppImage** default: `~/.local/bin/korun.AppImage`, with a desktop launcher
and automatic updates. You can choose another folder.
- **Source code** default: `/opt/korun`, compiled with Git and Flutter 3.47.5,
with the `/usr/bin/korun` launcher. You can choose another folder.
- **`.deb` and `.rpm`** use the fixed system location `/opt/korun`. Choose
AppImage or source code if you want a custom folder.

The `.deb`, `.rpm` and Arch choices use the signed repository when it is
available, so updates run through `apt`, `dnf`, `zypper` or `pacman`. Otherwise
they install the package from the latest GitHub release.

Environment variables can skip questions: `KORUN_LANG=fr|en|tr`,
`KORUN_INSTALL_DIR=/custom/path`, `KORUN_DESKTOP_SHORTCUT=yes|no`, and
`KORUN_INSTALL_METHOD=deb|rpm|pacman|appimage|source`.

To install a specific version:

```sh
KORUN_VERSION=0.8.1 curl -L https://raw.githubusercontent.com/davidharputoglu/korun/main/install.sh | bash
```

#### Signed APT, DNF, Zypper and Pacman repositories

Once the signed repository is published, the install script adds it
automatically. Manual setup:

```sh
# Debian / Ubuntu
sudo install -d -m 0755 /etc/apt/keyrings
curl -fsSL https://raw.githubusercontent.com/davidharputoglu/korun/gh-pages/korun-apt.gpg | sudo tee /etc/apt/keyrings/korun.gpg >/dev/null
echo "deb [arch=amd64 signed-by=/etc/apt/keyrings/korun.gpg] https://raw.githubusercontent.com/davidharputoglu/korun/gh-pages/debian stable main" | sudo tee /etc/apt/sources.list.d/korun.list
sudo apt update && sudo apt install korun

# Fedora
sudo tee /etc/yum.repos.d/korun.repo >/dev/null <<'EOF'
[korun]
name=Körün
baseurl=https://raw.githubusercontent.com/davidharputoglu/korun/gh-pages/rpm/$basearch
enabled=1
gpgcheck=1
gpgkey=https://raw.githubusercontent.com/davidharputoglu/korun/gh-pages/korun.gpg
EOF
sudo dnf install korun

# openSUSE
sudo tee /etc/zypp/repos.d/korun.repo >/dev/null <<'EOF'
[korun]
name=Körün
type=rpm-md
baseurl=https://raw.githubusercontent.com/davidharputoglu/korun/gh-pages/rpm/$basearch
enabled=1
autorefresh=1
gpgcheck=1
gpgkey=https://raw.githubusercontent.com/davidharputoglu/korun/gh-pages/korun.gpg
EOF
sudo zypper --gpg-auto-import-keys refresh
sudo zypper install korun

# Arch Linux
curl -fsSL https://raw.githubusercontent.com/davidharputoglu/korun/gh-pages/korun.gpg -o /tmp/korun.gpg
sudo pacman-key --add /tmp/korun.gpg
KEY="$(gpg --show-keys --with-colons /tmp/korun.gpg | awk -F: '$1=="fpr"{print $10; exit}')"
sudo pacman-key --lsign-key "$KEY"
sudo tee -a /etc/pacman.conf >/dev/null <<'EOF'

[korun]
SigLevel = Required DatabaseOptional
Server = https://raw.githubusercontent.com/davidharputoglu/korun/gh-pages/arch/$arch
EOF
sudo pacman -Sy korun
```

Updates:

```sh
sudo apt update && sudo apt upgrade korun   # Debian / Ubuntu
sudo dnf upgrade korun                      # Fedora
sudo zypper update korun                    # openSUSE
sudo pacman -Syu korun                      # Arch Linux
```

#### Releases and Windows

The [GitHub Releases page](https://github.com/davidharputoglu/korun/releases)
provides Linux x64 packages and Windows x64 packages. GitHub Actions builds and
publishes them when a `v*` tag is pushed, and adds `SHA256SUMS` and `install.sh`.

- **Debian / Ubuntu and derivatives:** `korun_<version>_amd64.deb`.
- **Fedora / RHEL / openSUSE and derivatives:** `korun-<version>-1.x86_64.rpm` (for
example `korun-0.8.1-1.x86_64.rpm` in release v0.8.1).
- **Arch Linux:** `korun-<version>-1-x86_64.pkg.tar.zst`.
- **Other Linux distributions:** portable `korun-<version>-x86_64.AppImage` or
`korun-linux-x64.tar.gz`, or compile from source.
- **Windows:** `korun-windows-x64-setup.exe` or `korun-windows-x64-portable.zip`.

#### Automatic updates in the app

- When **About → Silent auto-update** is enabled, Körün checks for a new
  version at startup, at most once every 24 hours.
- **AppImage** and the **Windows installer** download the new version, verify
  its SHA256 checksum, and install it. Restart Körün after the confirmation
  message.
- **About → Check for updates** runs the same check manually and shows a
  progress bar while downloading.
- `.deb` and `.rpm` installations show the `apt` or `dnf` command to run.
  They are updated by the signed repository. Arch Linux packages are updated
  with `sudo pacman -Syu korun`.

#### Signing key (repository maintainers)

The `Publish Signed Linux Repository` workflow signs the APT, DNF and Pacman
repositories with a GPG key stored in the GitHub Actions secret
`GPG_PRIVATE_KEY`. Generate a key without passphrase for CI:

```sh
gpg --batch --passphrase '' --quick-generate-key "Körün packages" rsa4096 sign never
gpg --armor --export-secret-keys "Körün packages" > korun-private.asc
```

Copy the contents of `korun-private.asc` into the `GPG_PRIVATE_KEY` secret,
then delete the local file. Publish a release or run the workflow; it publishes
`korun.gpg`, the APT repository, the DNF/Zypper repository, and the Pacman
repository to the `gh-pages` branch.

### Build from source

Requirements: Flutter 3.47.5 and the build tools for your platform.

On Debian / Ubuntu and derivatives:

```sh
sudo apt-get install -y clang cmake ninja-build pkg-config libgtk-3-dev \
  imagemagick libgstreamer1.0-dev libgstreamer-plugins-base1.0-dev \
  libgstreamer-plugins-good1.0-dev gstreamer1.0-plugins-good
```

On Fedora / RHEL and derivatives:

```sh
sudo dnf install -y clang cmake ninja-build pkgconf-pkg-config gtk3-devel \
  ImageMagick gstreamer1-devel gstreamer1-plugins-base-devel \
  gstreamer1-plugins-good
```

On other Linux distributions, install the equivalent packages: Clang, CMake,
Ninja, pkg-config, GTK 3 development files, ImageMagick, and the GStreamer
development files (base and good plugins). The AppImage does not need a build
and works on any x86_64 Linux distribution.

Then:

```sh
flutter pub get
flutter run          # development
flutter test         # tests
flutter build linux --release
flutter build windows --release
```

### Project layout

| Path | Contents |
| --- | --- |
| `lib/core/` | Settings, themes, i18n, platform helpers, update service |
| `lib/features/files/` | File panes, navigation, search, trash, dialogs |
| `lib/features/preview/` | Preview panel, thumbnails, comic and hex previews |
| `lib/features/settings/` | Settings, themes, guide and about dialogs |
| `lib/features/otken/` | Ötken snapshot daemon and history |
| `packaging/` | Linux `nfpm` and desktop files, Windows Inno Setup script |
| `install.sh` | One-line Linux installer |
| `.github/workflows/` | Build/release and signed repository publishing |
| `test/` | Unit and widget tests |

### Limitations and legal information

- Linux has no supported kernel API to change creation time. Körün shows it
  when available and can change it on Windows. Modified and accessed times can
  be changed on both platforms.
- Ötken needs configured Btrfs or Timeshift snapshots.
- The first search index build can take time on large drives or network
  shares. Reindex after adding a drive or share.
- Drag and drop works inside Körün only.
- Körün is distributed under the **MIT License**; see [`LICENSE`](LICENSE).
  Third-party licenses are listed in the app under **Settings → Licenses and
  legal information**. The software is provided as is, without warranty.

<p align="center"><a href="#top">⬆ Back to top</a></p>

---

<a id="francais"></a>
## 🇫🇷 Français

Körün est un gestionnaire de fichiers à deux panneaux pour Linux et Windows.
Chaque panneau a ses propres onglets, son historique, sa recherche, son tri et
un véritable aperçu de fichier. L’interface est traduite en 12 langues.

### Points clés

#### Panneaux, onglets et disposition
- **Deux panneaux indépendants**, chacun avec son propre historique.
- **Onglets dans chaque panneau** : ouvrez plusieurs dossiers en même temps.
  Chaque onglet garde son dossier, son historique et sa sélection. Le bouton
  `+` ajoute un onglet et la croix le ferme. `Ctrl+T` ouvre un onglet et
  `Ctrl+W` ferme l’onglet actif.
- **Afficher ou masquer un panneau** dans Paramètres. Körün garde toujours au
  moins un panneau visible.
- **Échanger les panneaux** avec le bouton d’échange dans la barre du haut.
- **Aperçus** : un aperçu par panneau ou un seul aperçu partagé pour le
  panneau actif. Chaque aperçu peut être placé à gauche, à droite ou masqué.
  Par défaut, les aperçus sont entre les deux panneaux.
- **Affichage et tri par défaut** dans Paramètres : liste ou grille,
  nom/taille/date et tri croissant. Le choix est enregistré.
- **Dossiers rapides** : Bureau, Téléchargements, Documents, Vidéos, Images,
  Musique.

#### Aperçus
- Images, SVG et PDF.
- Texte et code source, avec numéros de lignes.
- Miniatures vidéo et pochettes audio (nécessite `ffmpeg`).
- Documents Office convertis en PDF (nécessite LibreOffice `soffice`).
- Contenu des archives : liste des entrées et images contenues pour les
  variantes ZIP/CBZ et TAR. L’aperçu 7z/RAR n’est pas intégré.
- Bandes dessinées **CBZ** (intégré) et **CBR** (utilise `unrar` ou 7-Zip
  s’il est installé), avec navigation page précédente/suivante.
- **Éditeur hexadécimal** pour les fichiers binaires et les formats inconnus :
  colonnes hexadécimales et ASCII, déplacement par blocs de 4 Kio, modification
  et enregistrement sur place avec confirmation. Un bandeau « lecture seule »
  apparaît si le fichier ne peut pas être ouvert en écriture (par exemple un
  fichier système).

#### Fichiers et dossiers
- Ouvrir, **Ouvrir avec…** (Linux et Windows), copier, couper, coller, envoyer
  vers, partager, renommer, renommage groupé, propriétés, nouveau dossier.
- **Partager** : cliquez droit sur un ou plusieurs fichiers ou dossiers et
  choisissez **Partager**. Körün affiche un lien temporaire en lecture seule pour
  cet ordinateur et le réseau local. Le lien fonctionne dans n’importe quel
  navigateur sous Windows et Linux, sans logiciel supplémentaire. Le partage
  s’arrête quand la fenêtre de partage se ferme.
- **Réseau** : ouvrez le menu des dossiers dans la barre de chemin et
  choisissez **Réseau** ou **Se connecter au serveur…**. **Se connecter au
  serveur…** accepte une adresse et un nom d’utilisateur et un mot de passe
  facultatifs. Sous Linux, si `gvfs-smb` manque, la fenêtre propose un bouton
  pour installer les outils Samba avec le gestionnaire de paquets du système. Saisissez un serveur ou un partage (par exemple
  `\\serveur\partage` ou `smb://serveur/partage`). Sous Linux, les partages SMB
  utilisent `gio` et GVFS (`gvfs-smb`) ; sous Windows, Körün utilise les chemins
  UNC et affiche les ordinateurs du groupe de travail et leurs partages.
- **Partage Samba (Linux)** : cliquez droit sur un dossier et choisissez
  **Partager avec Samba…**, ou utilisez **Partager ce dossier avec Samba…**
  dans le menu des dossiers. Körün peut installer Samba, ajoute un partage
  invité dans `/etc/samba/korun-shares.conf`, redémarre le service, ouvre le
  pare-feu quand c’est possible et affiche le lien `\\adresse\partage` pour
  les autres ordinateurs. Une demande de mot de passe polkit est nécessaire.
- **Favoris** : cliquez sur l’étoile dans la barre de chemin pour ajouter ou
  retirer le dossier courant. Les favoris apparaissent dans le menu des
  dossiers avec les dossiers rapides et sont conservés entre les sessions.
- **Corbeille** : la suppression déplace les éléments dans la corbeille au lieu
  de les effacer. Le bouton corbeille de la barre du haut liste les éléments et
  permet de restaurer, supprimer définitivement ou vider la corbeille. Sous
  Linux, Körün utilise la corbeille standard freedesktop
  (`~/.local/share/Trash`) ; sous Windows, `%LOCALAPPDATA%\Korun\Trash`.
- **Glisser-déposer dans Körün** : glissez un ou plusieurs éléments sélectionnés
  sur un dossier ou sur le fond d’un panneau pour les déplacer. Le dossier cible
  est surligné. Le glisser depuis le bureau ou un autre gestionnaire de fichiers
  n’est pas pris en charge.
- **Archives** : créer ZIP, TAR, TAR.GZ, TAR.BZ2, TAR.XZ et fichiers
  GZIP/BZIP2/XZ autonomes. Si 7-Zip ou WinRAR/RAR est installé, Körün peut
  aussi créer des archives 7z et RAR. Körün propose son encodeur intégré ou
  chaque outil externe détecté, avec un niveau de compression réglable quand
  c’est possible. Extraction sûre des ZIP/CBZ et variantes TAR, décompression
  autonome et extraction 7z/RAR avec les outils compatibles installés.
- **Fichiers cachés** (`Ctrl+H`), modification des dates et rafraîchissement.
- **Recherche** (`Ctrl+F`) avec index local des lecteurs et partages réseau
  accessibles. Filtres combinables : nom, chemin, extension, catégorie, taille
  et date de modification. `content:` cherche dans les fichiers texte jusqu’à
  1 Mio.
- **Ötken** : historique des snapshots Btrfs ou Timeshift.

#### Apparence et langues
- Thèmes clair, sombre et noir OLED.
- Couleurs d’accent prédéfinies et thèmes personnalisés.
- 12 langues d’interface : 🇫🇷 Français, 🇬🇧 English, 🇵🇹 Português,
  🇪🇸 Español, 🇸🇦 العربية, 🇹🇷 Türkçe, 🇦🇿 Azərbaycanca, 🇺🇿 Oʻzbekcha,
  🇰🇿 Qazaqşa, 🇹🇲 Türkmençe, 🇰🇬 Qırğızça et Tatarça.

### Raccourcis clavier

| Raccourci | Action |
| --- | --- |
| `Tab` | Changer de panneau actif |
| `Ctrl+H` | Afficher ou masquer les fichiers cachés |
| `F2` | Renommer l’élément sélectionné |
| `F5` | Copier la sélection dans l’autre panneau |
| `F6` | Déplacer la sélection dans l’autre panneau |
| `Ctrl+A` | Tout sélectionner dans le panneau actif |
| `Ctrl+M` | Renommage groupé |
| `Suppr` | Mettre la sélection à la corbeille |
| `Ctrl+F` | Rechercher des fichiers |
| `Ctrl+T` | Nouvel onglet dans le panneau actif |
| `Ctrl+W` | Fermer l’onglet actif |

### Dépendances facultatives

| Outil | Utilisation |
| --- | --- |
| `ffmpeg` | Miniatures vidéo et pochettes audio |
| LibreOffice (`soffice`) | Aperçu des documents Office |
| 7-Zip ou WinRAR/RAR | Créer et extraire les archives 7z/RAR |
| `unrar` ou 7-Zip | Aperçu des bandes dessinées CBR |

Sans ces outils, Körün affiche l’icône du type de fichier et un message clair
au lieu de données binaires. Ils ne sont pas inclus dans les paquets.

### Installation

#### Installation en une ligne (Linux x86_64)

```sh
curl -L https://raw.githubusercontent.com/davidharputoglu/korun/main/install.sh | bash
```

Le script demande d’abord la **langue de l’installation** : Français, English
ou Türkçe. Puis il demande le format à installer :

- **Debian, Ubuntu et dérivés :** paquet `.deb`, AppImage ou code source.
- **Fedora, RHEL, openSUSE et dérivés :** paquet `.rpm`, AppImage ou code source.
- **Arch Linux :** paquet `.pkg.tar.zst`, AppImage ou code source.
- **Autres distributions :** AppImage ou code source.

Le script demande aussi s’il faut créer un **raccourci sur le Bureau**. Pour
l’AppImage et le code source, il demande le **dossier d’installation** :

- **AppImage** par défaut : `~/.local/bin/korun.AppImage`, avec un lanceur de
bureau et la mise à jour automatique. Vous pouvez choisir un autre dossier.
- **Code source** par défaut : `/opt/korun`, compilé avec Git et Flutter 3.47.5,
avec le lanceur `/usr/bin/korun`. Vous pouvez choisir un autre dossier.
- **`.deb` et `.rpm`** utilisent l’emplacement système fixe `/opt/korun`.
Choisissez l’AppImage ou le code source pour un dossier personnalisé.

Les choix `.deb`, `.rpm` et Arch utilisent le dépôt signé s’il est disponible :
les mises à jour passent alors par `apt`, `dnf`, `zypper` ou `pacman`. Sinon, ils
installent le paquet de la dernière release GitHub.

Des variables d’environnement permettent de passer les questions :
`KORUN_LANG=fr|en|tr`, `KORUN_INSTALL_DIR=/chemin/personnalise`,
`KORUN_DESKTOP_SHORTCUT=yes|no` et
`KORUN_INSTALL_METHOD=deb|rpm|pacman|appimage|source`.

Pour installer une version précise :

```sh
KORUN_VERSION=0.8.1 curl -L https://raw.githubusercontent.com/davidharputoglu/korun/main/install.sh | bash
```

#### Dépôts APT, DNF, Zypper et Pacman signés

Une fois le dépôt signé publié, le script d’installation l’ajoute
automatiquement. Installation manuelle :

```sh
# Debian / Ubuntu
sudo install -d -m 0755 /etc/apt/keyrings
curl -fsSL https://raw.githubusercontent.com/davidharputoglu/korun/gh-pages/korun-apt.gpg | sudo tee /etc/apt/keyrings/korun.gpg >/dev/null
echo "deb [arch=amd64 signed-by=/etc/apt/keyrings/korun.gpg] https://raw.githubusercontent.com/davidharputoglu/korun/gh-pages/debian stable main" | sudo tee /etc/apt/sources.list.d/korun.list
sudo apt update && sudo apt install korun

# Fedora
sudo tee /etc/yum.repos.d/korun.repo >/dev/null <<'EOF'
[korun]
name=Körün
baseurl=https://raw.githubusercontent.com/davidharputoglu/korun/gh-pages/rpm/$basearch
enabled=1
gpgcheck=1
gpgkey=https://raw.githubusercontent.com/davidharputoglu/korun/gh-pages/korun.gpg
EOF
sudo dnf install korun

# openSUSE
sudo tee /etc/zypp/repos.d/korun.repo >/dev/null <<'EOF'
[korun]
name=Körün
type=rpm-md
baseurl=https://raw.githubusercontent.com/davidharputoglu/korun/gh-pages/rpm/$basearch
enabled=1
autorefresh=1
gpgcheck=1
gpgkey=https://raw.githubusercontent.com/davidharputoglu/korun/gh-pages/korun.gpg
EOF
sudo zypper --gpg-auto-import-keys refresh
sudo zypper install korun

# Arch Linux
curl -fsSL https://raw.githubusercontent.com/davidharputoglu/korun/gh-pages/korun.gpg -o /tmp/korun.gpg
sudo pacman-key --add /tmp/korun.gpg
KEY="$(gpg --show-keys --with-colons /tmp/korun.gpg | awk -F: '$1=="fpr"{print $10; exit}')"
sudo pacman-key --lsign-key "$KEY"
sudo tee -a /etc/pacman.conf >/dev/null <<'EOF'

[korun]
SigLevel = Required DatabaseOptional
Server = https://raw.githubusercontent.com/davidharputoglu/korun/gh-pages/arch/$arch
EOF
sudo pacman -Sy korun
```

Mises à jour :

```sh
sudo apt update && sudo apt upgrade korun   # Debian / Ubuntu
sudo dnf upgrade korun                      # Fedora
sudo zypper update korun                    # openSUSE
sudo pacman -Syu korun                      # Arch Linux
```

#### Releases et Windows

La [page des releases GitHub](https://github.com/davidharputoglu/korun/releases)
contient les paquets Linux x64 et Windows x64. GitHub Actions construit et
publie les paquets lorsqu’un tag `v*` est poussé, avec `SHA256SUMS` et
`install.sh`.

- **Debian / Ubuntu et dérivés :** `korun_<version>_amd64.deb`.
- **Fedora / RHEL / openSUSE et dérivés :** `korun-<version>-1.x86_64.rpm` (par exemple
`korun-0.8.1-1.x86_64.rpm` dans la release v0.8.1).
- **Arch Linux :** `korun-<version>-1-x86_64.pkg.tar.zst`.
- **Autres distributions Linux :** `korun-<version>-x86_64.AppImage` ou
`korun-linux-x64.tar.gz`, ou compilation depuis les sources.
- **Windows :** `korun-windows-x64-setup.exe` ou `korun-windows-x64-portable.zip`.

#### Mise à jour automatique dans l’application

- Si **À propos → Mise à jour automatique et silencieuse** est activé, Körün
  cherche une nouvelle version au démarrage, au plus une fois toutes les 24 h.
- L’**AppImage** et l’**installateur Windows** téléchargent la nouvelle
  version, vérifient son empreinte SHA256 et l’installent. Redémarrez Körün
  après le message de confirmation.
- **À propos → Vérifier les mises à jour** lance la même vérification à la main
  et affiche une barre de progression pendant le téléchargement.
- Les installations `.deb` et `.rpm` affichent la commande `apt` ou `dnf` à
  lancer. Elles sont mises à jour par le dépôt signé. Le paquet Arch Linux se
  met à jour avec `sudo pacman -Syu korun`.

#### Clé de signature (maintenance du dépôt)

Le workflow `Publish Signed Linux Repository` signe les dépôts APT, DNF et
Pacman avec une clé GPG stockée dans le secret GitHub Actions
`GPG_PRIVATE_KEY`. Générez
une clé sans phrase secrète pour le CI :

```sh
gpg --batch --passphrase '' --quick-generate-key "Körün packages" rsa4096 sign never
gpg --armor --export-secret-keys "Körün packages" > korun-private.asc
```

Copiez le contenu de `korun-private.asc` dans le secret `GPG_PRIVATE_KEY`, puis
supprimez le fichier local. Publiez une release ou lancez le workflow : il
publie `korun.gpg`, le dépôt APT, le dépôt DNF/Zypper et le dépôt Pacman dans
la branche `gh-pages`.

### Compilation depuis les sources

Prérequis : Flutter 3.47.5 et les outils de compilation de votre plateforme.

Sous Debian / Ubuntu et dérivés :

```sh
sudo apt-get install -y clang cmake ninja-build pkg-config libgtk-3-dev \
  imagemagick libgstreamer1.0-dev libgstreamer-plugins-base1.0-dev \
  libgstreamer-plugins-good1.0-dev gstreamer1.0-plugins-good
```

Sous Fedora / RHEL et dérivés :

```sh
sudo dnf install -y clang cmake ninja-build pkgconf-pkg-config gtk3-devel \
  ImageMagick gstreamer1-devel gstreamer1-plugins-base-devel \
  gstreamer1-plugins-good
```

Sur les autres distributions Linux, installez les paquets équivalents : Clang,
CMake, Ninja, pkg-config, les fichiers de développement GTK 3, ImageMagick et
les fichiers de développement GStreamer (plugins de base et good). L’AppImage
ne demande aucune compilation et fonctionne sur toute distribution Linux x86_64.

Puis :

```sh
flutter pub get
flutter run          # développement
flutter test         # tests
flutter build linux --release
flutter build windows --release
```

### Organisation du projet

| Chemin | Contenu |
| --- | --- |
| `lib/core/` | Réglages, thèmes, i18n, services de plateforme, mises à jour |
| `lib/features/files/` | Panneaux, navigation, recherche, corbeille, dialogues |
| `lib/features/preview/` | Aperçus, vignettes, bandes dessinées et hexadécimal |
| `lib/features/settings/` | Paramètres, thèmes, guide et à propos |
| `lib/features/otken/` | Démon et historique des snapshots Ötken |
| `packaging/` | Fichiers Linux `nfpm`/desktop et script Windows Inno Setup |
| `install.sh` | Installateur Linux en une ligne |
| `.github/workflows/` | Build/release et publication du dépôt signé |
| `test/` | Tests unitaires et de widgets |

### Limites et informations légales

- Linux n’a pas d’API noyau prise en charge pour modifier la date de création.
  Körün l’affiche si le système la fournit et peut la modifier sous Windows.
  Les dates de modification et d’accès sont modifiables sur les deux systèmes.
- Ötken nécessite des snapshots Btrfs ou Timeshift configurés.
- La première indexation de la recherche peut prendre du temps sur les gros
  disques ou les partages réseau. Réindexez après l’ajout d’un disque ou d’un
  partage.
- Le glisser-déposer fonctionne uniquement à l’intérieur de Körün.
- Körün est distribué sous **licence MIT** ; voir [`LICENSE`](LICENSE). Les
  licences des composants tiers sont listées dans l’application sous
  **Paramètres → Licences et informations légales**. Le logiciel est fourni
  tel quel, sans garantie.

<p align="center"><a href="#top">⬆ Retour en haut</a></p>

---

<a id="turkce"></a>
## 🇹🇷 Türkçe

Körün, Linux ve Windows için iki panelli bir dosya yöneticisidir. Her panelin
kendi sekmeleri, geçmişi, araması, sıralaması ve gerçek dosya önizlemesi vardır.
Arayüz 12 dilde kullanılabilir.

### Öne çıkanlar

#### Paneller, sekmeler ve düzen
- **İki bağımsız panel** ve her biri için ayrı gezinme geçmişi.
- **Her panelde sekmeler**: birden fazla klasörü aynı anda açın. Her sekme
  kendi klasörünü, geçmişini ve seçimini korur. Sekme çubuğundaki `+` yeni
  sekme açar, çarpı kapatır. `Ctrl+T` yeni sekme, `Ctrl+W` aktif sekmeyi kapatır.
- **Panelleri göster veya gizle**: Ayarlar bölümünden yapılır. Körün her zaman
  en az bir paneli görünür tutar.
- Üst çubuktaki değiştirme düğmesiyle **panelleri yer değiştirin**.
- **Önizlemeler**: her panel için bir önizleme ya da etkin panel için tek ortak
  önizleme. Her önizleme sola, sağa veya gizli konuma yerleştirilebilir.
  Varsayılan olarak önizlemeler iki panelin arasındadır.
- Ayarlar bölümünde **varsayılan görünüm ve sıralama**: liste veya ızgara,
  ad/boyut/tarih ve artan sıralama. Seçim kaydedilir.
- **Hızlı klasörler**: Masaüstü, İndirilenler, Belgeler, Videolar, Resimler,
  Müzik.

#### Önizlemeler
- Resimler, SVG ve PDF.
- Satır numaralı metin ve kaynak kodu.
- Video küçük resimleri ve ses kapakları (`ffmpeg` gerekir).
- PDF’ye dönüştürülen Office belgeleri (LibreOffice `soffice` gerekir).
- Arşiv içeriği: ZIP/CBZ ve TAR türlerinde giriş listesi ve sınırlı sayıda
  görsel. 7z/RAR önizlemesi yerleşik değildir.
- Çizgi romanlar: **CBZ** yerleşik, **CBR** için `unrar` veya 7-Zip gerekir.
  Önceki/sonraki sayfa gezinmesi vardır.
- **Onaltılık düzenleyici**: ikili dosyalar ve bilinmeyen biçimler için
  onaltılık ve ASCII sütunları gösterir, 4 KiB bloklarla ilerler, onay
  penceresiyle dosyayı yerinde düzenleyip kaydeder. Dosya yazmaya açılamıyorsa
  (örneğin sistem dosyası) salt okunur uyarısı görünür.

#### Dosyalar ve klasörler
- Aç, **Birlikte aç…** (Linux ve Windows), kopyala, kes, yapıştır, gönder,
  paylaş, yeniden adlandır, toplu yeniden adlandır, özellikler, yeni klasör.
- **Paylaş**: bir veya daha fazla dosya ya da klasöre sağ tıklayın ve
  **Paylaş**’ı seçin. Körün bu bilgisayar ve yerel ağ için geçici, salt okunur
  bir bağlantı gösterir. Bağlantı Windows ve Linux’ta her tarayıcıda ek yazılım
  olmadan çalışır. Paylaşım penceresi kapanınca paylaşım durur.
- **Ağ**: yol çubuğundaki klasör menüsünü açın ve **Ağ** veya **Sunucuya
  bağlan…** seçeneğini seçin. **Sunucuya bağlan…** adres ile isteğe bağlı
  kullanıcı adı ve parola kabul eder. Linux’ta `gvfs-smb` yoksa pencere, sistem
  paket yöneticisiyle Samba araçlarını kurmak için bir düğme gösterir. Bir sunucu
  veya paylaşım adresi girin (örneğin `\\sunucu\paylaşım` veya
  `smb://sunucu/paylaşım`). Linux’ta SMB paylaşımları `gio` ve GVFS
  (`gvfs-smb`) kullanır; Windows’ta Körün UNC yollarını kullanır ve çalışma
  grubu bilgisayarlarını ve paylaşımlarını gösterir.
- **Samba paylaşımı (Linux)**: bir klasöre sağ tıklayın ve **Samba ile
  paylaş…** seçeneğini seçin ya da klasör menüsündeki **Bu klasörü Samba ile
  paylaş…** seçeneğini kullanın. Körün Samba’yı kurabilir,
  `/etc/samba/korun-shares.conf` dosyasına konuk paylaşımı ekler, hizmeti
  yeniden başlatır, mümkünse güvenlik duvarını açar ve diğer bilgisayarlar
  için `\\adres\paylaşım` bağlantısını gösterir. Polkit parola isteği gerekir.
- **Favoriler**: geçerli klasörü eklemek veya kaldırmak için yol çubuğundaki
  yıldıza tıklayın. Favoriler klasör menüsünde hızlı klasörlerle birlikte
  görünür ve oturumlar arasında korunur.
- **Çöp kutusu**: silme işlemi öğeleri silmek yerine çöp kutusuna taşır. Üst
  çubuktaki çöp kutusu düğmesi öğeleri listeler; geri yükleme, kalıcı silme ve
  çöp kutusunu boşaltma sunar. Linux’ta standart freedesktop çöp kutusu
  (`~/.local/share/Trash`), Windows’ta `%LOCALAPPDATA%\Korun\Trash` kullanılır.
- **Körün içinde sürükle-bırak**: bir veya birden fazla seçili öğeyi bir
  klasöre ya da panelin boş alanına sürükleyerek taşıyın. Hedef klasör
  vurgulanır. Masaüstünden veya başka bir dosya yöneticisinden sürükleme
  desteklenmez.
- **Arşivler**: ZIP, TAR, TAR.GZ, TAR.BZ2, TAR.XZ ve bağımsız GZIP/BZIP2/XZ
  dosyaları oluşturun. 7-Zip veya WinRAR/RAR kuruluysa 7z ve RAR arşivleri de
  oluşturulabilir. Körün yerleşik kodlayıcıyı veya algılanan dış araçları sunar;
  desteklendiğinde sıkıştırma düzeyi ayarlanabilir. ZIP/CBZ ve TAR türlerini
  güvenle çıkarma, bağımsız sıkıştırılmış dosyaları açma ve uyumlu araçlarla
  7z/RAR çıkarma.
- **Gizli dosyalar** (`Ctrl+H`), tarih düzenleme ve yenileme.
- **Arama** (`Ctrl+F`): erişilebilir sürücüler ve ağ paylaşımları için yerel
  dizin kullanır. Ad, yol, uzantı, kategori, boyut ve değiştirilme tarihi
  filtreleri birleştirilebilir. `content:` en fazla 1 MiB metin dosyasında arar.
- **Ötken**: Btrfs veya Timeshift snapshot geçmişi.

#### Görünüm ve dil
- Açık, koyu ve OLED siyah temalar.
- Hazır vurgu renkleri ve özel temalar.
- 12 arayüz dili: 🇫🇷 Français, 🇬🇧 English, 🇵🇹 Português, 🇪🇸 Español,
  🇸🇦 العربية, 🇹🇷 Türkçe, 🇦🇿 Azərbaycanca, 🇺🇿 Oʻzbekcha, 🇰🇿 Qazaqşa,
  🇹🇲 Türkmençe, 🇰🇬 Qırğızça ve Tatarça.

### Klavye kısayolları

| Kısayol | İşlem |
| --- | --- |
| `Tab` | Etkin paneli değiştir |
| `Ctrl+H` | Gizli dosyaları göster veya gizle |
| `F2` | Seçili öğeyi yeniden adlandır |
| `F5` | Seçimi diğer panele kopyala |
| `F6` | Seçimi diğer panele taşı |
| `Ctrl+A` | Etkin paneldeki tüm öğeleri seç |
| `Ctrl+M` | Toplu yeniden adlandır |
| `Delete` | Seçimi çöp kutusuna taşı |
| `Ctrl+F` | Dosya ara |
| `Ctrl+T` | Etkin panelde yeni sekme |
| `Ctrl+W` | Etkin sekmeyi kapat |

### İsteğe bağlı bağımlılıklar

| Araç | Kullanım |
| --- | --- |
| `ffmpeg` | Video küçük resimleri ve ses kapakları |
| LibreOffice (`soffice`) | Office belgesi önizlemesi |
| 7-Zip veya WinRAR/RAR | 7z/RAR oluşturma ve çıkarma |
| `unrar` veya 7-Zip | CBR çizgi roman önizlemesi |

Bu araçlar yoksa Körün ikili veriyi göstermek yerine dosya türü simgesini ve
açık bir mesaj gösterir. Araçlar yayımlanan paketlere dâhil değildir.

### Kurulum

#### Tek satırla kurulum (Linux x86_64)

```sh
curl -L https://raw.githubusercontent.com/davidharputoglu/korun/main/install.sh | bash
```

Betik önce **kurulum dilini** sorar: Français, English veya Türkçe. Ardından
kurulum biçimini sorar:

- **Debian, Ubuntu ve türevleri:** `.deb` paketi, AppImage veya kaynak kod.
- **Fedora, RHEL, openSUSE ve türevleri:** `.rpm` paketi, AppImage veya kaynak kod.
- **Arch Linux:** `.pkg.tar.zst` paketi, AppImage veya kaynak kod.
- **Diğer dağıtımlar:** AppImage veya kaynak kod.

Betik ayrıca **masaüstü kısayolu** oluşturulup oluşturulmayacağını sorar.
AppImage ve kaynak kod için **kurulum klasörünü** sorar:

- **AppImage** varsayılanı: `~/.local/bin/korun.AppImage`; masaüstü başlatıcısı
ve otomatik güncelleme ile gelir. Başka bir klasör seçebilirsiniz.
- **Kaynak kod** varsayılanı: `/opt/korun`; Git ve Flutter 3.47.5 ile derlenir,
başlatıcı `/usr/bin/korun` olur. Başka bir klasör seçebilirsiniz.
- **`.deb` ve `.rpm`** sabit sistem konumu `/opt/korun` kullanır. Özel klasör
için AppImage veya kaynak kodu seçin.

`.deb`, `.rpm` ve Arch seçenekleri imzalı depo varsa onu kullanır; güncellemeler
`apt`, `dnf`, `zypper` veya `pacman` ile yapılır. Aksi hâlde son GitHub
sürümündeki paketi kurar.

Soruları atlamak için ortam değişkenleri:
`KORUN_LANG=fr|en|tr`, `KORUN_INSTALL_DIR=/ozel/yol`,
`KORUN_DESKTOP_SHORTCUT=yes|no` ve
`KORUN_INSTALL_METHOD=deb|rpm|pacman|appimage|source`.

Belirli bir sürüm için:

```sh
KORUN_VERSION=0.8.1 curl -L https://raw.githubusercontent.com/davidharputoglu/korun/main/install.sh | bash
```

#### İmzalı APT, DNF, Zypper ve Pacman depoları

İmzalı depo yayımlandıktan sonra kurulum betiği onu otomatik ekler. Elle
kurulum:

```sh
# Debian / Ubuntu
sudo install -d -m 0755 /etc/apt/keyrings
curl -fsSL https://raw.githubusercontent.com/davidharputoglu/korun/gh-pages/korun-apt.gpg | sudo tee /etc/apt/keyrings/korun.gpg >/dev/null
echo "deb [arch=amd64 signed-by=/etc/apt/keyrings/korun.gpg] https://raw.githubusercontent.com/davidharputoglu/korun/gh-pages/debian stable main" | sudo tee /etc/apt/sources.list.d/korun.list
sudo apt update && sudo apt install korun

# Fedora
sudo tee /etc/yum.repos.d/korun.repo >/dev/null <<'EOF'
[korun]
name=Körün
baseurl=https://raw.githubusercontent.com/davidharputoglu/korun/gh-pages/rpm/$basearch
enabled=1
gpgcheck=1
gpgkey=https://raw.githubusercontent.com/davidharputoglu/korun/gh-pages/korun.gpg
EOF
sudo dnf install korun

# openSUSE
sudo tee /etc/zypp/repos.d/korun.repo >/dev/null <<'EOF'
[korun]
name=Körün
type=rpm-md
baseurl=https://raw.githubusercontent.com/davidharputoglu/korun/gh-pages/rpm/$basearch
enabled=1
autorefresh=1
gpgcheck=1
gpgkey=https://raw.githubusercontent.com/davidharputoglu/korun/gh-pages/korun.gpg
EOF
sudo zypper --gpg-auto-import-keys refresh
sudo zypper install korun

# Arch Linux
curl -fsSL https://raw.githubusercontent.com/davidharputoglu/korun/gh-pages/korun.gpg -o /tmp/korun.gpg
sudo pacman-key --add /tmp/korun.gpg
KEY="$(gpg --show-keys --with-colons /tmp/korun.gpg | awk -F: '$1=="fpr"{print $10; exit}')"
sudo pacman-key --lsign-key "$KEY"
sudo tee -a /etc/pacman.conf >/dev/null <<'EOF'

[korun]
SigLevel = Required DatabaseOptional
Server = https://raw.githubusercontent.com/davidharputoglu/korun/gh-pages/arch/$arch
EOF
sudo pacman -Sy korun
```

Güncellemeler:

```sh
sudo apt update && sudo apt upgrade korun   # Debian / Ubuntu
sudo dnf upgrade korun                      # Fedora
sudo zypper update korun                    # openSUSE
sudo pacman -Syu korun                      # Arch Linux
```

#### Sürümler ve Windows

[GitHub Releases sayfası](https://github.com/davidharputoglu/korun/releases)
Linux x64 ve Windows x64 paketlerini içerir. Bir `v*` etiketi gönderildiğinde
GitHub Actions paketleri oluşturur, yayımlar ve `SHA256SUMS` ile `install.sh`
dosyalarını ekler.

- **Debian / Ubuntu ve türevleri:** `korun_<version>_amd64.deb`.
- **Fedora / RHEL / openSUSE ve türevleri:** `korun-<version>-1.x86_64.rpm` (örneğin
v0.8.1 sürümünde `korun-0.8.1-1.x86_64.rpm`).
- **Arch Linux:** `korun-<version>-1-x86_64.pkg.tar.zst`.
- **Diğer Linux dağıtımları:** taşınabilir `korun-<version>-x86_64.AppImage`
veya `korun-linux-x64.tar.gz` ya da kaynaktan derleme.
- **Windows:** `korun-windows-x64-setup.exe` veya `korun-windows-x64-portable.zip`.

#### Uygulamada otomatik güncelleme

- **Hakkında → Sessiz otomatik güncelleme** açıksa Körün başlangıçta en çok
  24 saatte bir yeni sürüm arar.
- **AppImage** ve **Windows kurulum dosyası** yeni sürümü indirir, SHA256
  sağlamasını doğrular ve kurar. Onay mesajından sonra Körün’u yeniden başlatın.
- **Hakkında → Güncellemeleri denetle** aynı denetimi elle çalıştırır ve indirme
  sırasında ilerleme çubuğu gösterir.
- `.deb` ve `.rpm` kurulumları çalıştırılacak `apt` veya `dnf` komutunu
  gösterir. İmzalı depo ile güncellenirler. Arch Linux paketi
  `sudo pacman -Syu korun` ile güncellenir.

#### İmza anahtarı (depo bakımı)

`Publish Signed Linux Repository` iş akışı APT, DNF ve Pacman depolarını
GitHub Actions `GPG_PRIVATE_KEY` gizli anahtarıyla imzalar. CI için parolasız
anahtar oluşturun:

```sh
gpg --batch --passphrase '' --quick-generate-key "Körün packages" rsa4096 sign never
gpg --armor --export-secret-keys "Körün packages" > korun-private.asc
```

`korun-private.asc` içeriğini `GPG_PRIVATE_KEY` gizli anahtarına kopyalayın ve
yerel dosyayı silin. Bir sürüm yayımlayın veya iş akışını başlatın; `korun.gpg`,
APT deposu, DNF/Zypper deposu ve Pacman deposu `gh-pages` dalına yayımlanır.

### Kaynaktan derleme

Gereksinimler: Flutter 3.47.5 ve platformunuzun derleme araçları.

Debian / Ubuntu ve türevlerinde:

```sh
sudo apt-get install -y clang cmake ninja-build pkg-config libgtk-3-dev \
  imagemagick libgstreamer1.0-dev libgstreamer-plugins-base1.0-dev \
  libgstreamer-plugins-good1.0-dev gstreamer1.0-plugins-good
```

Fedora / RHEL ve türevlerinde:

```sh
sudo dnf install -y clang cmake ninja-build pkgconf-pkg-config gtk3-devel \
  ImageMagick gstreamer1-devel gstreamer1-plugins-base-devel \
  gstreamer1-plugins-good
```

Diğer Linux dağıtımlarında eşdeğer paketleri kurun: Clang, CMake, Ninja,
pkg-config, GTK 3 geliştirme dosyaları, ImageMagick ve GStreamer geliştirme
dosyaları (base ve good eklentileri). AppImage derleme gerektirmez ve tüm x86_64
Linux dağıtımlarında çalışır.

Ardından:

```sh
flutter pub get
flutter run          # geliştirme
flutter test         # testler
flutter build linux --release
flutter build windows --release
```

### Proje düzeni

| Yol | İçerik |
| --- | --- |
| `lib/core/` | Ayarlar, temalar, i18n, platform servisleri, güncelleme |
| `lib/features/files/` | Paneller, gezinme, arama, çöp kutusu, pencereler |
| `lib/features/preview/` | Önizlemeler, küçük resimler, çizgi roman ve onaltılık |
| `lib/features/settings/` | Ayarlar, temalar, kılavuz ve hakkında |
| `lib/features/otken/` | Ötken servisi ve snapshot geçmişi |
| `packaging/` | Linux `nfpm`/masaüstü dosyaları ve Windows Inno Setup betiği |
| `install.sh` | Tek satırlık Linux kurulum betiği |
| `.github/workflows/` | Derleme/sürüm ve imzalı depo yayımlama |
| `test/` | Birim ve widget testleri |

### Sınırlamalar ve yasal bilgiler

- Linux’ta oluşturma zamanını değiştirmek için desteklenen bir çekirdek API’si
  yoktur. Körün bunu sistem sağlıyorsa gösterir; Windows’ta değiştirilebilir.
  Değiştirilme ve erişim zamanları iki platformda da değiştirilebilir.
- Ötken için yapılandırılmış Btrfs veya Timeshift snapshot’ları gerekir.
- Büyük sürücülerde veya ağ paylaşımlarında ilk arama dizini oluşturma zaman
  alabilir. Sürücü veya paylaşım ekledikten sonra dizini yenileyin.
- Sürükle-bırak yalnızca Körün içinde çalışır.
- Körün **MIT Lisansı** ile dağıtılır; bkz. [`LICENSE`](LICENSE). Üçüncü taraf
  lisansları uygulamada **Ayarlar → Lisanslar ve yasal bilgiler** bölümündedir.
  Yazılım olduğu gibi sunulur ve herhangi bir garanti verilmez.

<p align="center"><a href="#top">⬆ Başa dön</a></p>
