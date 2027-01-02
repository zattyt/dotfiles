#!/usr/bin/env bash
# Build native Ubuntu 26.04 packages in an isolated, unprivileged build container.
# Only --install installs the resulting local packages on the Ares host.
set -euo pipefail

usage() {
  printf '%s\n' "Usage: $0 {asleap|hostapd-wpe} [--install]"
}
if [[ "${1:-}" == --help || "${1:-}" == -h ]]; then usage; exit 0; fi
pkg="${1:-}"
case "$pkg" in asleap|hostapd-wpe) shift ;; *) usage >&2; exit 2 ;; esac
install=false
for arg in "$@"; do
  case "$arg" in
    --install) install=true ;;
    --help|-h) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
  esac
done
if (( EUID == 0 )); then
  echo 'Run as your regular user; this script requests sudo if necessary.' >&2
  exit 1
fi
source /etc/os-release
arch="$(dpkg --print-architecture)"
if [[ "$ID" != ubuntu || "${VERSION_CODENAME:-}" != resolute || ! "$arch" =~ ^(amd64|arm64)$ ]]; then
  echo 'This native package builder targets Ubuntu 26.04 (amd64 or arm64).' >&2
  exit 1
fi
command -v docker >/dev/null || { echo 'Docker is required; run the workstation setup first.' >&2; exit 1; }
docker_cmd=(docker)
if ! docker info >/dev/null 2>&1; then docker_cmd=(sudo docker); fi

state_root="${XDG_STATE_HOME:-$HOME/.local/state}/ares/wireless-builds"
mkdir -p -- "$state_root"
out="$(mktemp -d "$state_root/$pkg-$arch.XXXXXX")"
printf 'Building %s for %s. Artifacts and log: %s\n' "$pkg" "$arch" "$out"

# The container uses only Ubuntu APT sources; the Kali Git tags supply source,
# not binaries or package repositories. Build dependencies stay in the container.
"${docker_cmd[@]}" run --rm -i --platform "linux/$arch" \
  --mount "type=bind,source=$out,target=/out" \
  ubuntu:26.04 bash -s -- "$pkg" "$(id -u)" "$(id -g)" <<'BUILD' | tee "$out/build.log"
set -euo pipefail
pkg="$1"; host_uid="$2"; host_gid="$3"
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y --no-install-recommends \
  ca-certificates git build-essential dpkg-dev debhelper fakeroot quilt
useradd --create-home builder
install -d -o builder -g builder /build

build_source() {
  local name="$1" tag="$2" work="/build/$1"
  install -d -o builder -g builder "$work"
  runuser -u builder -- git clone --depth 1 --branch "$tag" \
    "https://gitlab.com/kalilinux/packages/$name.git" "$work/src"
  runuser -u builder -- bash -c 'cd "$1" && dpkg-checkbuilddeps && dpkg-buildpackage -b -us -uc' bash "$work/src"
}

copy_package() {
  local work="$1" expected="$2" file name found=0
  for file in "$work"/*.deb; do
    [[ -f "$file" ]] || continue
    name="$(dpkg-deb -f "$file" Package)"
    [[ "$name" == "$expected" ]] || continue
    [[ "$(dpkg-deb -f "$file" Architecture)" == "$(dpkg --print-architecture)" ]] || exit 1
    install -m 0644 -o "$host_uid" -g "$host_gid" "$file" /out/
    found=1
  done
  if (( ! found )); then
    echo "Expected package was not built: $expected" >&2
    exit 1
  fi
}

case "$pkg" in
  asleap)
    apt-get install -y --no-install-recommends libpcap-dev libssl-dev
    build_source asleap kali/2.5-1
    copy_package /build/asleap asleap
    ;;
  hostapd-wpe)
    # The pinned package links to its separately named legacy SSL library.
    # Build and install the library inside the container first; do not replace
    # Ubuntu's system SSL. Export only the runtime package needed by hostapd-wpe.
    apt-get install -y --no-install-recommends bc zlib1g-dev m4 libnl-3-dev libnl-genl-3-dev libsqlite3-dev pkgconf
    build_source unsafeopenssl kali/1.0.2u-0kali2
    shopt -s nullglob
    runtime=(/build/unsafeopenssl/libunsafessl1.0.2_*.deb)
    devel=(/build/unsafeopenssl/libunsafessl-dev_*.deb)
    if (( ${#runtime[@]} != 1 || ${#devel[@]} != 1 )); then
      echo 'Expected legacy SSL build dependencies are missing.' >&2
      exit 1
    fi
    apt-get install -y --no-install-recommends "${runtime[0]}" "${devel[0]}"
    build_source hostapd-wpe kali/2.10+git20220310-0kali3
    copy_package /build/unsafeopenssl libunsafessl1.0.2
    copy_package /build/hostapd-wpe hostapd-wpe
    ;;
esac
BUILD

if $install; then
  shopt -s nullglob
  packages=("$out"/*.deb)
  if (( ${#packages[@]} == 0 )); then echo 'No built packages found.' >&2; exit 1; fi
  sudo apt-get install -y "${packages[@]}"
fi
printf 'Completed. Packages and build log: %s\n' "$out"
if ! $install; then echo 'No packages installed on the host. Pass --install to build and install.'; fi
