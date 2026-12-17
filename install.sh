#!/usr/bin/env bash
# Körün one-line installer for Linux x86_64.
# Usage: curl -L https://raw.githubusercontent.com/davidharputoglu/korun/main/install.sh | bash
# Optional environment variables:
#   KORUN_VERSION=0.6.10          install a specific release
#   KORUN_INSTALL_METHOD=deb|rpm|appimage|source   skip the menu
set -euo pipefail

REPO="davidharputoglu/korun"
REPO_URL="https://github.com/${REPO}"
PAGES_URL="https://raw.githubusercontent.com/${REPO}/gh-pages"
VERSION="${KORUN_VERSION:-latest}"
METHOD="${KORUN_INSTALL_METHOD:-}"

say() { printf '%s\n' "$*"; }
fail() { printf 'Erreur : %s\n' "$*" >&2; exit 1; }

[ "$(uname -s)" = "Linux" ] || fail "Ce script installe Körün sous Linux."
case "$(uname -m)" in
  x86_64|amd64) ARCH="amd64" ;;
  *) fail "Seule l'architecture x86_64 est prise en charge." ;;
esac

if [ "$(id -u)" -eq 0 ]; then
  SUDO=""
else
  command -v sudo >/dev/null 2>&1 || fail "Lancez le script en root ou installez sudo."
  SUDO="sudo"
fi

command -v curl >/dev/null 2>&1 || fail "curl est requis."

TARGET_HOME="$HOME"
if [ -n "${SUDO_USER:-}" ]; then
  TARGET_HOME="$(getent passwd "$SUDO_USER" | cut -d: -f6 || true)"
  TARGET_HOME="${TARGET_HOME:-$HOME}"
fi

TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TMPDIR"' EXIT

# Reads the answer from the terminal so the menu still works with `curl | bash`.
read_choice() {
  local prompt="$1"
  shift
  local count=$#
  local choice=""
  local i=1
  if [ -n "${METHOD}" ]; then
    printf '%s' "${METHOD}"
    return
  fi
  if [ -r /dev/tty ] && [ -w /dev/tty ]; then
    printf '\n%s\n' "$prompt" > /dev/tty
    for option in "$@"; do
      printf '  %d) %s\n' "$i" "$option" > /dev/tty
      i=$((i + 1))
    done
    while true; do
      printf 'Choix [1-%d] : ' "$count" > /dev/tty
      if ! read -r choice < /dev/tty; then
        choice="1"
        break
      fi
      case "$choice" in
        ''|*[!0-9]*)
          printf 'Entrée invalide.\n' > /dev/tty
          ;;
        *)
          if [ "$choice" -ge 1 ] && [ "$choice" -le "$count" ]; then
            break
          fi
          printf 'Entrée invalide.\n' > /dev/tty
          ;;
      esac
    done
  else
    choice="1"
  fi
  printf '%s' "$choice"
}

fetch_release() {
  curl -fsSL -H "Accept: application/vnd.github+json" "$1"
}

resolve_release() {
  if [ "$VERSION" = "latest" ]; then
    RELEASE_JSON="$(fetch_release "https://api.github.com/repos/${REPO}/releases/latest")" ||
      fail "Impossible de joindre GitHub Releases."
    TAG="$(printf '%s' "$RELEASE_JSON" | grep -m1 '"tag_name"' | sed 's/.*"tag_name"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/' || true)"
    [ -n "$TAG" ] || fail "Aucune release trouvée."
  else
    TAG="v${VERSION#v}"
    RELEASE_JSON="$(fetch_release "https://api.github.com/repos/${REPO}/releases/tags/${TAG}")" ||
      fail "Version introuvable : ${TAG}"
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
  say "Téléchargement de $out…"
  curl -fsSL "$url" -o "$out" || fail "Échec du téléchargement de $out."
}

repo_ready() {
  curl -fsSL --max-time 15 "$1" -o /dev/null 2>/dev/null
}

install_launcher_files() {
  local icon_source="$1"
  $SUDO tee /usr/bin/korun >/dev/null <<'EOF'
#!/bin/sh
exec /opt/korun/korun "$@"
EOF
  $SUDO chmod 0755 /usr/bin/korun
  $SUDO mkdir -p /usr/share/applications /usr/share/icons/hicolor/256x256/apps
  $SUDO tee /usr/share/applications/korun.desktop >/dev/null <<'EOF'
[Desktop Entry]
Type=Application
Name=Körün
Comment=Gestionnaire de fichiers à double panneau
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
}

install_apt_repo() {
  say "Ajout du dépôt Korün signé pour APT…"
  $SUDO install -d -m 0755 /etc/apt/keyrings
  curl -fsSL "${PAGES_URL}/korun.gpg" | $SUDO tee /etc/apt/keyrings/korun.gpg >/dev/null
  echo "deb [signed-by=/etc/apt/keyrings/korun.gpg] ${PAGES_URL}/debian stable main" |
    $SUDO tee /etc/apt/sources.list.d/korun.list >/dev/null
  $SUDO apt-get update || true
  $SUDO env DEBIAN_FRONTEND=noninteractive apt-get install -y korun
}

install_deb() {
  if repo_ready "${PAGES_URL}/debian/InRelease" && repo_ready "${PAGES_URL}/korun.gpg"; then
    install_apt_repo
    say "Körün ${PKG_VERSION} installé depuis le dépôt. Mises à jour : sudo apt update && sudo apt upgrade korun"
    return
  fi
  local url
  url="$(asset_url '_amd64\.deb$')"
  [ -n "$url" ] || fail "Paquet .deb introuvable pour ${TAG}."
  download "$url" "$TMPDIR/korun.deb"
  say "Installation du paquet .deb…"
  $SUDO env DEBIAN_FRONTEND=noninteractive apt-get install -y "$TMPDIR/korun.deb"
  say "Körün ${PKG_VERSION} installé."
}

install_dnf_repo() {
  say "Ajout du dépôt Korün signé pour DNF…"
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

install_rpm() {
  if repo_ready "${PAGES_URL}/rpm/x86_64/repodata/repomd.xml" && repo_ready "${PAGES_URL}/korun.gpg"; then
    install_dnf_repo
    say "Körün ${PKG_VERSION} installé depuis le dépôt. Mises à jour : sudo dnf upgrade korun"
    return
  fi
  local url
  url="$(asset_url 'x86_64\.rpm$')"
  [ -n "$url" ] || fail "Paquet .rpm introuvable pour ${TAG}."
  download "$url" "$TMPDIR/korun.rpm"
  say "Installation du paquet .rpm…"
  $SUDO dnf install -y "$TMPDIR/korun.rpm"
  say "Körün ${PKG_VERSION} installé."
}

install_appimage() {
  local url
  url="$(asset_url 'x86_64\.AppImage$')"
  [ -n "$url" ] || fail "AppImage introuvable pour ${TAG}."
  local app_dir="${TARGET_HOME}/.local/bin"
  local apps_dir="${TARGET_HOME}/.local/share/applications"
  local icons_dir="${TARGET_HOME}/.local/share/icons/hicolor/256x256/apps"
  local created_app_dir=0
  [ -d "$app_dir" ] || created_app_dir=1
  mkdir -p "$app_dir" "$apps_dir" "$icons_dir"
  download "$url" "$app_dir/korun.AppImage"
  chmod 0755 "$app_dir/korun.AppImage"
  ln -sf korun.AppImage "$app_dir/korun"
  curl -fsSL "https://raw.githubusercontent.com/${REPO}/main/assets/icon.png" -o "$icons_dir/korun.png" || true
  cat > "$apps_dir/korun.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Körün
Comment=Gestionnaire de fichiers à double panneau
Exec=${app_dir}/korun.AppImage
Icon=${icons_dir}/korun.png
Terminal=false
Categories=Utility;FileManager;
EOF
  if [ -n "${SUDO_USER:-}" ]; then
    if [ "$created_app_dir" -eq 1 ]; then chown "$SUDO_USER:" "$app_dir"; fi
    chown "$SUDO_USER:" "$app_dir/korun.AppImage" "$apps_dir/korun.desktop" 2>/dev/null || true
    [ -f "$icons_dir/korun.png" ] && chown "$SUDO_USER:" "$icons_dir/korun.png" || true
  fi
  say "Körün ${PKG_VERSION} installé : ${app_dir}/korun.AppImage"
  say "Mise à jour automatique intégrée à l'AppImage."
  case ":${PATH}:" in
    *":${app_dir}:"*) ;;
    *) say "Ajoutez ${app_dir} à votre PATH pour lancer « korun » depuis le terminal." ;;
  esac
}

install_tarball() {
  local url
  url="$(asset_url 'korun-linux-x64\.tar\.gz$')"
  [ -n "$url" ] || fail "Archive introuvable pour cette version."
  download "$url" "$TMPDIR/korun.tar.gz"
  say "Installation dans /opt/korun…"
  $SUDO rm -rf /opt/korun
  $SUDO mkdir -p /opt/korun
  $SUDO tar -xzf "$TMPDIR/korun.tar.gz" -C /opt/korun
  install_launcher_files ""
  say "Körün ${PKG_VERSION} installé dans /opt/korun."
}

install_source() {
  command -v git >/dev/null 2>&1 || fail "git est requis pour compiler depuis le code source."
  command -v flutter >/dev/null 2>&1 ||
    fail "Flutter 3.47.5 est requis pour compiler. Installez Flutter (https://docs.flutter.dev/get-started/install/linux) puis relancez ce script."
  say "Installation des dépendances de compilation…"
  if command -v apt-get >/dev/null 2>&1; then
    $SUDO apt-get update
    $SUDO env DEBIAN_FRONTEND=noninteractive apt-get install -y \
      git curl clang cmake ninja-build pkg-config libgtk-3-dev imagemagick \
      libgstreamer1.0-dev libgstreamer-plugins-base1.0-dev \
      libgstreamer-plugins-good1.0-dev gstreamer1.0-plugins-good
  elif command -v dnf >/dev/null 2>&1; then
    $SUDO dnf install -y \
      git curl clang cmake ninja-build pkgconf-pkg-config gtk3-devel \
      gstreamer1-devel gstreamer1-plugins-base-devel \
      gstreamer1-plugins-good ImageMagick
  fi
  say "Téléchargement du code source ${TAG}…"
  git clone --depth 1 --branch "${TAG}" "${REPO_URL}.git" "$TMPDIR/korun-src" ||
    fail "Impossible de récupérer le code source de ${TAG}."
  say "Compilation de Körün (cela peut prendre plusieurs minutes)…"
  (cd "$TMPDIR/korun-src" && flutter pub get && flutter build linux --release) ||
    fail "La compilation a échoué."
  say "Installation dans /opt/korun…"
  $SUDO rm -rf /opt/korun
  $SUDO mkdir -p /opt/korun
  $SUDO cp -a "$TMPDIR/korun-src/build/linux/x64/release/bundle/." /opt/korun/
  install_launcher_files "$TMPDIR/korun-src/assets/icon.png"
  say "Körün ${PKG_VERSION} compilé et installé dans /opt/korun."
}

if [ -z "${METHOD}" ]; then
  if command -v apt-get >/dev/null 2>&1; then
    choice="$(read_choice "Quel format voulez-vous installer pour Debian/Ubuntu et dérivés ?" \
      "Paquet .deb (dépôt signé si disponible)" \
      "AppImage (portable, mise à jour automatique)" \
      "Code source (compilation avec Flutter)")"
    case "$choice" in
      1|deb) METHOD="deb" ;;
      2|appimage) METHOD="appimage" ;;
      3|source) METHOD="source" ;;
      *) fail "Choix invalide : ${choice}" ;;
    esac
  elif command -v dnf >/dev/null 2>&1; then
    choice="$(read_choice "Quel format voulez-vous installer pour Fedora/RHEL et dérivés ?" \
      "Paquet .rpm (dépôt signé si disponible)" \
      "AppImage (portable, mise à jour automatique)" \
      "Code source (compilation avec Flutter)")"
    case "$choice" in
      1|rpm) METHOD="rpm" ;;
      2|appimage) METHOD="appimage" ;;
      3|source) METHOD="source" ;;
      *) fail "Choix invalide : ${choice}" ;;
    esac
  else
    choice="$(read_choice "Quel format voulez-vous installer ?" \
      "AppImage (portable, mise à jour automatique)" \
      "Code source (compilation avec Flutter)")"
    case "$choice" in
      1|appimage) METHOD="appimage" ;;
      2|source) METHOD="source" ;;
      *) fail "Choix invalide : ${choice}" ;;
    esac
  fi
fi

case "$METHOD" in
  deb)
    command -v apt-get >/dev/null 2>&1 || fail "Le paquet .deb nécessite apt (Debian/Ubuntu)."
    ;;
  rpm)
    command -v dnf >/dev/null 2>&1 || fail "Le paquet .rpm nécessite dnf (Fedora/RHEL)."
    ;;
  appimage) ;;
  source) ;;
  *) fail "Méthode d'installation inconnue : ${METHOD}" ;;
esac

resolve_release

case "$METHOD" in
  deb) install_deb ;;
  rpm) install_rpm ;;
  appimage) install_appimage ;;
  source) install_source ;;
esac

say "Lancez Körün avec la commande : korun"
