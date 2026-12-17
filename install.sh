#!/usr/bin/env bash
# Körün one-line installer for Linux x86_64.
# Usage: curl -L https://raw.githubusercontent.com/davidharputoglu/korun/main/install.sh | bash
# Optional environment variables (skip the matching question):
#   KORUN_LANG=fr|en|tr                     installer language
#   KORUN_VERSION=0.8.1                     install a specific release
#   KORUN_INSTALL_METHOD=deb|rpm|pacman|appimage|source
#   KORUN_INSTALL_DIR=/custom/path          AppImage / source install folder
#   KORUN_DESKTOP_SHORTCUT=yes|no           create a desktop shortcut
set -euo pipefail

REPO="davidharputoglu/korun"
REPO_URL="https://github.com/${REPO}"
PAGES_URL="https://raw.githubusercontent.com/${REPO}/gh-pages"
VERSION="${KORUN_VERSION:-latest}"
METHOD="${KORUN_INSTALL_METHOD:-}"
LANG_CODE="${KORUN_LANG:-fr}"
INSTALL_DIR_INPUT="${KORUN_INSTALL_DIR:-}"
SHORTCUT="${KORUN_DESKTOP_SHORTCUT:-}"
APPIMAGE_DIR=""
APP_DIR="/opt/korun"

say() { printf '%s\n' "$*"; }
fail() { printf '%s : %s\n' "$(t Erreur Error Hata)" "$*" >&2; exit 1; }

# t <français> <english> <türkçe>
t() {
  case "$LANG_CODE" in
    en) printf '%s' "$2" ;;
    tr) printf '%s' "$3" ;;
    *) printf '%s' "$1" ;;
  esac
}

choose_language() {
  case "$LANG_CODE" in
    fr|en|tr) ;;
    *) LANG_CODE="fr" ;;
  esac
  if [ -n "${KORUN_LANG:-}" ]; then
    return
  fi
  if [ -r /dev/tty ] && [ -w /dev/tty ]; then
    local choice=""
    printf '\nLanguage / Langue / Dil :\n  1) Français\n  2) English\n  3) Türkçe\n' > /dev/tty
    while true; do
      printf 'Choice / Choix / Seçim [1-3] : ' > /dev/tty
      if ! IFS= read -r choice < /dev/tty; then
        LANG_CODE="fr"
        break
      fi
      case "$choice" in
        1|fr) LANG_CODE="fr"; break ;;
        2|en) LANG_CODE="en"; break ;;
        3|tr) LANG_CODE="tr"; break ;;
        *) printf 'Invalid / Invalide / Geçersiz\n' > /dev/tty ;;
      esac
    done
  else
    LANG_CODE="fr"
  fi
}

read_choice() {
  local env_value="$1"
  local prompt="$2"
  shift 2
  local count=$#
  local choice=""
  local i=1
  local option
  if [ -n "${env_value}" ]; then
    printf '%s' "${env_value}"
    return
  fi
  if [ -r /dev/tty ] && [ -w /dev/tty ]; then
    printf '\n%s\n' "$prompt" > /dev/tty
    for option in "$@"; do
      printf '  %d) %s\n' "$i" "$option" > /dev/tty
      i=$((i + 1))
    done
    while true; do
      printf '%s [1-%d] : ' "$(t Choix Choice Seçim)" "$count" > /dev/tty
      if ! IFS= read -r choice < /dev/tty; then
        choice="1"
        break
      fi
      case "$choice" in
        ''|*[!0-9]*)
          printf '%s\n' "$(t "Entrée invalide." "Invalid choice." "Geçersiz seçim.")" > /dev/tty
          ;;
        *)
          if [ "$choice" -ge 1 ] && [ "$choice" -le "$count" ]; then
            break
          fi
          printf '%s\n' "$(t "Entrée invalide." "Invalid choice." "Geçersiz seçim.")" > /dev/tty
          ;;
      esac
    done
  else
    choice="1"
  fi
  printf '%s' "$choice"
}

read_input() {
  local env_value="$1"
  local prompt="$2"
  local default_value="$3"
  local value=""
  if [ -n "${env_value}" ]; then
    printf '%s' "${env_value}"
    return
  fi
  if [ -r /dev/tty ] && [ -w /dev/tty ]; then
    printf '%s [%s] : ' "$prompt" "$default_value" > /dev/tty
    if ! IFS= read -r value < /dev/tty; then
      value=""
    fi
  fi
  printf '%s' "${value:-$default_value}"
}

expand_path() {
  local raw
  raw="$(printf '%s' "$1" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
  [ -n "$raw" ] || raw="$2"
  case "$raw" in
    "~") raw="$TARGET_HOME" ;;
    "~/"*) raw="${TARGET_HOME}/${raw#\~/}" ;;
    /*) ;;
    *) raw="${PWD}/${raw}" ;;
  esac
  while [ "$raw" != "/" ] && [ "${raw%/}" != "$raw" ]; do
    raw="${raw%/}"
  done
  printf '%s' "$raw"
}

ensure_dir() {
  local dir="$1"
  if ! mkdir -p "$dir" 2>/dev/null; then
    $SUDO mkdir -p "$dir"
  fi
}

choose_language

[ "$(uname -s)" = "Linux" ] || fail "$(t "Ce script installe Körün sous Linux." "This script installs Körün on Linux." "Bu betik Körün'u Linux'a kurar.")"
case "$(uname -m)" in
  x86_64|amd64) ARCH="amd64" ;;
  *) fail "$(t "Seule l'architecture x86_64 est prise en charge." "Only x86_64 architecture is supported." "Yalnızca x86_64 mimarisi desteklenir.")" ;;
esac

if [ "$(id -u)" -eq 0 ]; then
  SUDO=""
else
  command -v sudo >/dev/null 2>&1 || fail "$(t "Lancez le script en root ou installez sudo." "Run the script as root or install sudo." "Betiği root olarak çalıştırın veya sudo kurun.")"
  SUDO="sudo"
fi

command -v curl >/dev/null 2>&1 || fail "$(t "curl est requis." "curl is required." "curl gerekir.")"

TARGET_HOME="$HOME"
if [ -n "${SUDO_USER:-}" ]; then
  TARGET_HOME="$(getent passwd "$SUDO_USER" | cut -d: -f6 || true)"
  TARGET_HOME="${TARGET_HOME:-$HOME}"
fi

TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TMPDIR"' EXIT

fetch_release() {
  curl -fsSL -H "Accept: application/vnd.github+json" "$1"
}

resolve_release() {
  if [ "$VERSION" = "latest" ]; then
    RELEASE_JSON="$(fetch_release "https://api.github.com/repos/${REPO}/releases/latest")" ||
      fail "$(t "Impossible de joindre GitHub Releases." "Unable to reach GitHub Releases." "GitHub Releases'a ulaşılamıyor.")"
    TAG="$(printf '%s' "$RELEASE_JSON" | grep -m1 '"tag_name"' | sed 's/.*"tag_name"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/' || true)"
    [ -n "$TAG" ] || fail "$(t "Aucune release trouvée." "No release found." "Sürüm bulunamadı.")"
  else
    TAG="v${VERSION#v}"
    RELEASE_JSON="$(fetch_release "https://api.github.com/repos/${REPO}/releases/tags/${TAG}")" ||
      fail "$(t "Version introuvable :" "Version not found:" "Sürüm bulunamadı:") ${TAG}"
  fi
  PKG_VERSION="${TAG#v}"
}

asset_url() {
  printf '%s' "$RELEASE_JSON" |
    grep -o '"browser_download_url"[[:space:]]*:[[:space:]]*"[^"]*"' |
    sed 's/.*"\(https[^"]*\)"/\1/' |
    { grep -E "$1" || true; } | head -n 1 || true
}

download() {
  local url="$1" out="$2"
  say "$(t "Téléchargement de" "Downloading" "İndiriliyor:") $out…"
  curl -fsSL "$url" -o "$out" || fail "$(t "Échec du téléchargement de" "Download failed:" "İndirme başarısız:") $out."
}

repo_ready() {
  curl -fsSL --max-time 15 "$1" -o /dev/null 2>/dev/null
}

create_desktop_shortcut() {
  local exec_path="$1" icon_path="$2"
  local desktop_dir="${TARGET_HOME}/Desktop"
  if command -v xdg-user-dir >/dev/null 2>&1; then
    desktop_dir="$(xdg-user-dir DESKTOP 2>/dev/null || true)"
    [ -n "$desktop_dir" ] || desktop_dir="${TARGET_HOME}/Desktop"
  fi
  [ -d "$desktop_dir" ] || desktop_dir="${TARGET_HOME}/Desktop"
  if ! mkdir -p "$desktop_dir" 2>/dev/null; then
    $SUDO mkdir -p "$desktop_dir"
  fi
  local shortcut="${desktop_dir}/korun.desktop"
  $SUDO tee "$shortcut" >/dev/null <<EOF
[Desktop Entry]
Type=Application
Name=Körün
Comment=$(t "Gestionnaire de fichiers à double panneau" "Dual-pane file manager" "İki panelli dosya yöneticisi")
Exec="${exec_path}"
Icon=${icon_path}
Terminal=false
Categories=Utility;FileManager;
EOF
  $SUDO chmod 0755 "$shortcut"
  if [ -n "${SUDO_USER:-}" ]; then
    chown "$SUDO_USER:" "$shortcut" 2>/dev/null || true
  fi
}

install_launcher_files() {
  local install_dir="$1" icon_source="$2"
  $SUDO tee /usr/bin/korun >/dev/null <<EOF
#!/bin/sh
exec "${install_dir}/korun" "\$@"
EOF
  $SUDO chmod 0755 /usr/bin/korun
  $SUDO mkdir -p /usr/share/applications /usr/share/icons/hicolor/256x256/apps
  $SUDO tee /usr/share/applications/korun.desktop >/dev/null <<EOF
[Desktop Entry]
Type=Application
Name=Körün
Comment=$(t "Gestionnaire de fichiers à double panneau" "Dual-pane file manager" "İki panelli dosya yöneticisi")
Exec=korun
Icon=korun
Terminal=false
Categories=Utility;FileManager;
EOF
  if [ -f "$icon_source" ]; then
    $SUDO cp "$icon_source" /usr/share/icons/hicolor/256x256/apps/korun.png
  else
    curl -fsSL "https://raw.githubusercontent.com/${REPO}/main/assets/icon.png" -o "$TMPDIR/icon.png" &&
      $SUDO cp "$TMPDIR/icon.png" /usr/share/icons/hicolor/256x256/apps/korun.png || true
  fi
  if [ "$SHORTCUT" = "yes" ]; then
    create_desktop_shortcut "/usr/bin/korun" "/usr/share/icons/hicolor/256x256/apps/korun.png"
  fi
}

install_apt_repo() {
  say "$(t "Ajout du dépôt Korün signé pour APT…" "Adding the signed Körün APT repository…" "İmzalı Körün APT deposu ekleniyor…")"
  $SUDO install -d -m 0755 /etc/apt/keyrings
  curl -fsSL "${PAGES_URL}/korun-apt.gpg" | $SUDO tee /etc/apt/keyrings/korun.gpg >/dev/null
  echo "deb [arch=amd64 signed-by=/etc/apt/keyrings/korun.gpg] ${PAGES_URL}/debian stable main" |
    $SUDO tee /etc/apt/sources.list.d/korun.list >/dev/null
  $SUDO apt-get update || true
  $SUDO env DEBIAN_FRONTEND=noninteractive apt-get install -y korun
}

install_deb() {
  if repo_ready "${PAGES_URL}/debian/InRelease" && repo_ready "${PAGES_URL}/korun-apt.gpg"; then
    install_apt_repo
    say "$(t "Körün installé depuis le dépôt. Mises à jour : sudo apt update && sudo apt upgrade korun" "Körün installed from the repository. Updates: sudo apt update && sudo apt upgrade korun" "Körün depodan kuruldu. Güncellemeler: sudo apt update && sudo apt upgrade korun")"
  else
    local url
    url="$(asset_url '_amd64\.deb$')"
    [ -n "$url" ] || fail "$(t "Paquet .deb introuvable pour cette version." ".deb package not found for this version." "Bu sürüm için .deb paketi bulunamadı.")"
    download "$url" "$TMPDIR/korun.deb"
    say "$(t "Installation du paquet .deb…" "Installing the .deb package…" ".deb paketi kuruluyor…")"
    $SUDO env DEBIAN_FRONTEND=noninteractive apt-get install -y "$TMPDIR/korun.deb"
    say "$(t "Körün installé." "Körün installed." "Körün kuruldu.")"
  fi
  if [ "$SHORTCUT" = "yes" ]; then
    create_desktop_shortcut "/usr/bin/korun" "/usr/share/icons/hicolor/256x256/apps/korun.png"
  fi
}

install_dnf_repo() {
  say "$(t "Ajout du dépôt Korün signé pour DNF…" "Adding the signed Körün DNF repository…" "İmzalı Körün DNF deposu ekleniyor…")"
  $SUDO tee /etc/yum.repos.d/korun.repo >/dev/null <<EOF
[korun]
name=Körün
baseurl=${PAGES_URL}/rpm/\$basearch
enabled=1
gpgcheck=1
gpgkey=${PAGES_URL}/korun.gpg
EOF
  $SUDO dnf install -y korun
}

install_zypper_repo() {
  say "$(t "Ajout du dépôt Körün signé pour Zypper…" "Adding the signed Körün Zypper repository…" "İmzalı Körün Zypper deposu ekleniyor…")"
  $SUDO tee /etc/zypp/repos.d/korun.repo >/dev/null <<EOF
[korun]
name=Körün
type=rpm-md
baseurl=${PAGES_URL}/rpm/\$basearch
enabled=1
autorefresh=1
gpgcheck=1
gpgkey=${PAGES_URL}/korun.gpg
EOF
  $SUDO zypper --non-interactive --gpg-auto-import-keys refresh || true
  $SUDO zypper --non-interactive install korun
}

install_rpm() {
  if repo_ready "${PAGES_URL}/rpm/x86_64/repodata/repomd.xml" && repo_ready "${PAGES_URL}/korun.gpg"; then
    if command -v dnf >/dev/null 2>&1; then
      install_dnf_repo
      say "$(t "Körün installé depuis le dépôt. Mises à jour : sudo dnf upgrade korun" "Körün installed from the repository. Updates: sudo dnf upgrade korun" "Körün depodan kuruldu. Güncellemeler: sudo dnf upgrade korun")"
    else
      install_zypper_repo
      say "$(t "Körün installé depuis le dépôt. Mises à jour : sudo zypper update korun" "Körün installed from the repository. Updates: sudo zypper update korun" "Körün depodan kuruldu. Güncellemeler: sudo zypper update korun")"
    fi
  else
    local url
    url="$(asset_url 'x86_64\.rpm$')"
    [ -n "$url" ] || fail "$(t "Paquet .rpm introuvable pour cette version." ".rpm package not found for this version." "Bu sürüm için .rpm paketi bulunamadı.")"
    download "$url" "$TMPDIR/korun.rpm"
    say "$(t "Installation du paquet .rpm…" "Installing the .rpm package…" ".rpm paketi kuruluyor…")"
    if command -v dnf >/dev/null 2>&1; then
      $SUDO dnf install -y "$TMPDIR/korun.rpm"
    else
      $SUDO zypper --non-interactive --allow-unsigned-rpm install "$TMPDIR/korun.rpm"
    fi
    say "$(t "Körün installé." "Körün installed." "Körün kuruldu.")"
  fi
  if [ "$SHORTCUT" = "yes" ]; then
    create_desktop_shortcut "/usr/bin/korun" "/usr/share/icons/hicolor/256x256/apps/korun.png"
  fi
}

install_pacman_repo() {
  say "$(t "Ajout du dépôt Körün signé pour Pacman…" "Adding the signed Körün Pacman repository…" "İmzalı Körün Pacman deposu ekleniyor…")"
  curl -fsSL "${PAGES_URL}/korun.gpg" -o "$TMPDIR/korun.gpg"
  $SUDO pacman-key --add "$TMPDIR/korun.gpg"
  local fpr
  fpr="$(gpg --show-keys --with-colons "$TMPDIR/korun.gpg" 2>/dev/null | awk -F: '$1=="fpr"{print $10; exit}' || true)"
  if [ -n "$fpr" ]; then
    $SUDO pacman-key --lsign-key "$fpr"
  fi
  if ! grep -q '^\[korun\]' /etc/pacman.conf 2>/dev/null; then
    $SUDO tee -a /etc/pacman.conf >/dev/null <<EOF

[korun]
SigLevel = Required DatabaseOptional
Server = ${PAGES_URL}/arch/\$arch
EOF
  fi
  $SUDO pacman -Sy --noconfirm korun
}

install_pacman() {
  if repo_ready "${PAGES_URL}/arch/x86_64/korun.db" && repo_ready "${PAGES_URL}/korun.gpg"; then
    install_pacman_repo
    say "$(t "Körün installé depuis le dépôt. Mises à jour : sudo pacman -Syu korun" "Körün installed from the repository. Updates: sudo pacman -Syu korun" "Körün depodan kuruldu. Güncellemeler: sudo pacman -Syu korun")"
  else
    local url
    url="$(asset_url 'x86_64\.pkg\.tar\.zst$')"
    [ -n "$url" ] || fail "$(t "Paquet Arch Linux introuvable pour cette version." "Arch Linux package not found for this version." "Bu sürüm için Arch Linux paketi bulunamadı.")"
    download "$url" "$TMPDIR/korun.pkg.tar.zst"
    say "$(t "Installation du paquet Arch Linux…" "Installing the Arch Linux package…" "Arch Linux paketi kuruluyor…")"
    $SUDO pacman -U --noconfirm "$TMPDIR/korun.pkg.tar.zst"
    say "$(t "Körün installé." "Körün installed." "Körün kuruldu.")"
  fi
  if [ "$SHORTCUT" = "yes" ]; then
    create_desktop_shortcut "/usr/bin/korun" "/usr/share/icons/hicolor/256x256/apps/korun.png"
  fi
}

install_appimage() {
  local url
  url="$(asset_url 'x86_64\.AppImage$')"
  [ -n "$url" ] || fail "$(t "AppImage introuvable pour cette version." "AppImage not found for this version." "Bu sürüm için AppImage bulunamadı.")"
  local app_dir="$APPIMAGE_DIR"
  ensure_dir "$app_dir"
  local target="${app_dir}/korun.AppImage"
  local link="${app_dir}/korun"
  if [ -w "$app_dir" ]; then
    download "$url" "$target"
    chmod 0755 "$target"
    ln -sf korun.AppImage "$link"
  else
    download "$url" "$TMPDIR/korun.AppImage"
    $SUDO install -m 0755 "$TMPDIR/korun.AppImage" "$target"
    $SUDO ln -sf korun.AppImage "$link"
  fi
  local apps_dir="${TARGET_HOME}/.local/share/applications"
  local icons_dir="${TARGET_HOME}/.local/share/icons/hicolor/256x256/apps"
  mkdir -p "$apps_dir" "$icons_dir"
  curl -fsSL "https://raw.githubusercontent.com/${REPO}/main/assets/icon.png" -o "$icons_dir/korun.png" || true
  cat > "$apps_dir/korun.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Körün
Comment=$(t "Gestionnaire de fichiers à double panneau" "Dual-pane file manager" "İki panelli dosya yöneticisi")
Exec="${target}"
Icon=${icons_dir}/korun.png
Terminal=false
Categories=Utility;FileManager;
EOF
  if [ -n "${SUDO_USER:-}" ]; then
    chown "$SUDO_USER:" "$apps_dir/korun.desktop" 2>/dev/null || true
    [ -f "$icons_dir/korun.png" ] && chown "$SUDO_USER:" "$icons_dir/korun.png" 2>/dev/null || true
    if [ -e "$target" ]; then chown "$SUDO_USER:" "$target" 2>/dev/null || true; fi
  fi
  if [ "$SHORTCUT" = "yes" ]; then
    create_desktop_shortcut "$target" "$icons_dir/korun.png"
  fi
  say "$(t "Körün installé :" "Körün installed:" "Körün kuruldu:") ${target}"
  say "$(t "Mise à jour automatique intégrée à l'AppImage." "Automatic updates are built into the AppImage." "AppImage içinde otomatik güncelleme vardır.")"
  case ":${PATH}:" in
    *":${app_dir}:"*) ;;
    *) say "$(t "Ajoutez ce dossier à votre PATH pour lancer « korun » depuis le terminal :" "Add this folder to your PATH to run “korun” from a terminal:" "Terminalden “korun” çalıştırmak için bu klasörü PATH'e ekleyin:") ${app_dir}" ;;
  esac
}

install_tree_to() {
  local source_dir="$1" dest_dir="$2"
  ensure_dir "$(dirname "$dest_dir")"
  if { [ -d "$dest_dir" ] && [ -w "$dest_dir" ]; } || { [ ! -e "$dest_dir" ] && [ -w "$(dirname "$dest_dir")" ]; }; then
    rm -rf "$dest_dir" 2>/dev/null || $SUDO rm -rf "$dest_dir"
    mkdir -p "$dest_dir" 2>/dev/null || $SUDO mkdir -p "$dest_dir"
    cp -a "${source_dir}/." "${dest_dir}/" 2>/dev/null || $SUDO cp -a "${source_dir}/." "${dest_dir}/"
  else
    $SUDO rm -rf "$dest_dir"
    $SUDO mkdir -p "$dest_dir"
    $SUDO cp -a "${source_dir}/." "${dest_dir}/"
  fi
}

install_tarball() {
  local url
  url="$(asset_url 'korun-linux-x64\.tar\.gz$')"
  [ -n "$url" ] || fail "$(t "Archive introuvable pour cette version." "Archive not found for this version." "Bu sürüm için arşiv bulunamadı.")"
  download "$url" "$TMPDIR/korun.tar.gz"
  say "$(t "Installation dans" "Installing in" "Kurulum klasörü:") ${APP_DIR}…"
  mkdir -p "$TMPDIR/bundle"
  tar -xzf "$TMPDIR/korun.tar.gz" -C "$TMPDIR/bundle"
  install_tree_to "$TMPDIR/bundle" "$APP_DIR"
  install_launcher_files "$APP_DIR" ""
  say "$(t "Körün installé dans" "Körün installed in" "Körün şuraya kuruldu:") ${APP_DIR}."
}

install_source() {
  command -v git >/dev/null 2>&1 || fail "$(t "git est requis pour compiler depuis le code source." "git is required to build from source." "Kaynaktan derlemek için git gerekir.")"
  command -v flutter >/dev/null 2>&1 ||
    fail "$(t "Flutter 3.47.5 est requis pour compiler. Installez Flutter (https://docs.flutter.dev/get-started/install/linux) puis relancez ce script." "Flutter 3.47.5 is required to build. Install Flutter (https://docs.flutter.dev/get-started/install/linux) and run this script again." "Derlemek için Flutter 3.47.5 gerekir. Flutter'ı (https://docs.flutter.dev/get-started/install/linux) kurup bu betiği yeniden çalıştırın.")"
  say "$(t "Installation des dépendances de compilation…" "Installing build dependencies…" "Derleme bağımlılıkları kuruluyor…")"
  if command -v apt-get >/dev/null 2>&1; then
    $SUDO apt-get update
    $SUDO env DEBIAN_FRONTEND=noninteractive apt-get install -y \
      git curl clang cmake ninja-build pkg-config libgtk-3-dev imagemagick \
      libgstreamer1.0-dev libgstreamer-plugins-base1.0-dev \
      libgstreamer-plugins-good1.0-dev gstreamer1.0-plugins-good
  elif command -v dnf >/dev/null 2>&1; then
    $SUDO dnf install -y \
      git curl clang cmake ninja-build pkgconf-pkg-config gtk3-devel \
      ImageMagick gstreamer1-devel gstreamer1-plugins-base-devel \
      gstreamer1-plugins-good
  fi
  say "$(t "Téléchargement du code source" "Downloading source code" "Kaynak kod indiriliyor:") ${TAG}…"
  git clone --depth 1 --branch "${TAG}" "${REPO_URL}.git" "$TMPDIR/korun-src" ||
    fail "$(t "Impossible de récupérer le code source de cette version." "Unable to fetch the source code for this version." "Bu sürümün kaynak kodu alınamadı.")"
  say "$(t "Compilation de Körün (cela peut prendre plusieurs minutes)…" "Building Körün (this may take several minutes)…" "Körün derleniyor (birkaç dakika sürebilir)…")"
  (cd "$TMPDIR/korun-src" && flutter pub get && flutter build linux --release) ||
    fail "$(t "La compilation a échoué." "The build failed." "Derleme başarısız.")"
  say "$(t "Installation dans" "Installing in" "Kurulum klasörü:") ${APP_DIR}…"
  install_tree_to "$TMPDIR/korun-src/build/linux/x64/release/bundle" "$APP_DIR"
  install_launcher_files "$APP_DIR" "$TMPDIR/korun-src/assets/icon.png"
  say "$(t "Körün compilé et installé dans" "Körün built and installed in" "Körün derlendi ve şuraya kuruldu:") ${APP_DIR}."
}

if [ -z "$METHOD" ]; then
  opt_appimage="$(t "AppImage (portable, mise à jour automatique)" "AppImage (portable, automatic updates)" "AppImage (taşınabilir, otomatik güncelleme)")"
  opt_source="$(t "Code source (compilation avec Flutter)" "Source code (build with Flutter)" "Kaynak kod (Flutter ile derleme)")"
  if command -v apt-get >/dev/null 2>&1; then
    prompt="$(t "Quel format voulez-vous installer pour Debian/Ubuntu et dérivés ?" "Which format do you want to install for Debian/Ubuntu and derivatives?" "Debian/Ubuntu ve türevleri için hangi biçimi kurmak istiyorsunuz?")"
    opt_deb="$(t "Paquet .deb (dépôt signé si disponible)" ".deb package (signed repository if available)" ".deb paketi (varsa imzalı depo)")"
    choice="$(read_choice "" "$prompt" "$opt_deb" "$opt_appimage" "$opt_source")"
    case "$choice" in
      1|deb) METHOD="deb" ;;
      2|appimage) METHOD="appimage" ;;
      3|source) METHOD="source" ;;
      *) fail "$(t "Choix invalide :" "Invalid choice:" "Geçersiz seçim:") ${choice}" ;;
    esac
  elif command -v dnf >/dev/null 2>&1 || command -v zypper >/dev/null 2>&1; then
    prompt="$(t "Quel format voulez-vous installer pour Fedora/RHEL/openSUSE et dérivés ?" "Which format do you want to install for Fedora/RHEL/openSUSE and derivatives?" "Fedora/RHEL/openSUSE ve türevleri için hangi biçimi kurmak istiyorsunuz?")"
    opt_rpm="$(t "Paquet .rpm (dépôt signé si disponible)" ".rpm package (signed repository if available)" ".rpm paketi (varsa imzalı depo)")"
    choice="$(read_choice "" "$prompt" "$opt_rpm" "$opt_appimage" "$opt_source")"
    case "$choice" in
      1|rpm) METHOD="rpm" ;;
      2|appimage) METHOD="appimage" ;;
      3|source) METHOD="source" ;;
      *) fail "$(t "Choix invalide :" "Invalid choice:" "Geçersiz seçim:") ${choice}" ;;
    esac
  elif command -v pacman >/dev/null 2>&1; then
    prompt="$(t "Quel format voulez-vous installer pour Arch Linux ?" "Which format do you want to install for Arch Linux?" "Arch Linux için hangi biçimi kurmak istiyorsunuz?")"
    opt_pacman="$(t "Paquet Arch Linux .pkg.tar.zst (dépôt signé si disponible)" "Arch Linux package .pkg.tar.zst (signed repository if available)" "Arch Linux paketi .pkg.tar.zst (varsa imzalı depo)")"
    choice="$(read_choice "" "$prompt" "$opt_pacman" "$opt_appimage" "$opt_source")"
    case "$choice" in
      1|pacman) METHOD="pacman" ;;
      2|appimage) METHOD="appimage" ;;
      3|source) METHOD="source" ;;
      *) fail "$(t "Choix invalide :" "Invalid choice:" "Geçersiz seçim:") ${choice}" ;;
    esac
  else
    prompt="$(t "Quel format voulez-vous installer ?" "Which format do you want to install?" "Hangi biçimi kurmak istiyorsunuz?")"
    choice="$(read_choice "" "$prompt" "$opt_appimage" "$opt_source")"
    case "$choice" in
      1|appimage) METHOD="appimage" ;;
      2|source) METHOD="source" ;;
      *) fail "$(t "Choix invalide :" "Invalid choice:" "Geçersiz seçim:") ${choice}" ;;
    esac
  fi
fi

case "$METHOD" in
  deb)
    command -v apt-get >/dev/null 2>&1 || fail "$(t "Le paquet .deb nécessite apt (Debian/Ubuntu)." "The .deb package requires apt (Debian/Ubuntu)." ".deb paketi apt (Debian/Ubuntu) gerektirir.")"
    ;;
  rpm)
    command -v dnf >/dev/null 2>&1 || command -v zypper >/dev/null 2>&1 || fail "$(t "Le paquet .rpm nécessite dnf ou zypper (Fedora/RHEL/openSUSE)." "The .rpm package requires dnf or zypper (Fedora/RHEL/openSUSE)." ".rpm paketi dnf veya zypper (Fedora/RHEL/openSUSE) gerektirir.")"
    ;;
  pacman)
    command -v pacman >/dev/null 2>&1 || fail "$(t "Le paquet Arch Linux nécessite pacman." "The Arch Linux package requires pacman." "Arch Linux paketi pacman gerektirir.")"
    ;;
  appimage|source) ;;
  *) fail "$(t "Méthode d'installation inconnue :" "Unknown installation method:" "Bilinmeyen kurulum yöntemi:") ${METHOD}" ;;
esac

if [ -z "$SHORTCUT" ]; then
  prompt="$(t "Créer un raccourci sur le Bureau ?" "Create a desktop shortcut?" "Masaüstü kısayolu oluşturulsun mu?")"
  opt_yes="$(t Oui Yes Evet)"
  opt_no="$(t Non No Hayır)"
  choice="$(read_choice "" "$prompt" "$opt_yes" "$opt_no")"
  case "$choice" in
    1|yes|oui|o|evet) SHORTCUT="yes" ;;
    2|no|non|n|hayır|hayir) SHORTCUT="no" ;;
    *) fail "$(t "Choix invalide :" "Invalid choice:" "Geçersiz seçim:") ${choice}" ;;
  esac
fi
case "$SHORTCUT" in
  yes|no) ;;
  *) fail "$(t "Valeur du raccourci Bureau invalide :" "Invalid desktop shortcut value:" "Geçersiz masaüstü kısayolu değeri:") ${SHORTCUT}" ;;
esac

if [ "$METHOD" = "appimage" ]; then
  if [ -z "$INSTALL_DIR_INPUT" ]; then
    prompt="$(t "Dossier d'installation de l'AppImage" "AppImage installation folder" "AppImage kurulum klasörü")"
    INSTALL_DIR_INPUT="$(read_input "" "$prompt" "${TARGET_HOME}/.local/bin")"
  fi
  APPIMAGE_DIR="$(expand_path "$INSTALL_DIR_INPUT" "${TARGET_HOME}/.local/bin")"
elif [ "$METHOD" = "source" ] || [ "$METHOD" = "tarball" ]; then
  if [ -z "$INSTALL_DIR_INPUT" ]; then
    prompt="$(t "Dossier d'installation" "Installation folder" "Kurulum klasörü")"
    INSTALL_DIR_INPUT="$(read_input "" "$prompt" "/opt/korun")"
  fi
  APP_DIR="$(expand_path "$INSTALL_DIR_INPUT" "/opt/korun")"
else
  say "$(t "Le paquet système s'installe dans /opt/korun (emplacement fixe)." "The system package installs in /opt/korun (fixed location)." "Sistem paketi /opt/korun konumuna kurulur (sabit konum).")"
fi

resolve_release

case "$METHOD" in
  deb) install_deb ;;
  rpm) install_rpm ;;
  pacman) install_pacman ;;
  appimage) install_appimage ;;
  source) install_source ;;
esac

say "$(t "Lancez Körün avec la commande :" "Run Körün with the command:" "Körün'u şu komutla başlatın:") korun"
