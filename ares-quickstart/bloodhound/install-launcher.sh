#!/usr/bin/env bash
# Register the on-demand BloodHound CE desktop launcher; never start Docker here.
set -euo pipefail
if (( EUID == 0 )); then
  echo "Run as your normal desktop user, not sudo." >&2
  exit 1
fi
bin_dir="$HOME/.local/bin"
app_dir="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
mkdir -p "$bin_dir" "$app_dir"

cat > "$bin_dir/ares-bloodhound" <<'LAUNCH'
#!/usr/bin/env bash
set -euo pipefail
url=http://127.0.0.1:8080
state="${XDG_STATE_HOME:-$HOME/.local/state}/ares"
mkdir -p "$state"
log="$state/bloodhound-launch.log"
notify() {
  if command -v notify-send >/dev/null 2>&1; then
    notify-send "BloodHound CE" "$1" || true
  fi
}
fail() {
  printf '%s\n' "$1" >> "$log"
  notify "$1 See $log"
  exit 1
}
# Keep repeated clicks from starting multiple copies of the same Compose project.
exec 9>"$state/bloodhound-launch.lock"
if ! flock -n 9; then
  notify "BloodHound CE is already starting."
  exit 0
fi
printf '\n--- %s ---\n' "$(date -Is)" >> "$log"
[[ -x "$HOME/.local/bin/bhce" ]] || fail "BloodHound CE is not installed."
notify "Starting the local service..."
if ! "$HOME/.local/bin/bhce" up >> "$log" 2>&1; then
  fail "Could not start BloodHound CE. Check Docker access."
fi
for ((attempt=0; attempt<45; attempt++)); do
  if curl --noproxy '*' -fsS --connect-timeout 2 --max-time 3 -o /dev/null "$url/" 2>>"$log"; then
    notify "Opening the local web interface."
    flock -u 9
    exec 9>&-
    if ! firefox "$url" >> "$log" 2>&1; then
      fail "Could not open Firefox."
    fi
    exit 0
  fi
  sleep 2
done
fail "BloodHound CE did not become ready. You can check its status in the terminal."
LAUNCH
chmod 0755 "$bin_dir/ares-bloodhound"

# Use an absolute Exec path so GNOME does not depend on interactive shell PATH.
python3 - "$bin_dir/ares-bloodhound" "$app_dir/io.github.zattyt.Ares.BloodHound.desktop" <<'PY'
import sys
from pathlib import Path

launcher = sys.argv[1]
# Desktop Entry Exec quoting: preserve literal percent signs and reserved characters.
exec_arg = '"' + launcher.replace('\\', '\\\\').replace('"', '\\"').replace('$', '\\$').replace('`', '\\`').replace('%', '%%') + '"'
Path(sys.argv[2]).write_text(
    "[Desktop Entry]\n"
    "Type=Application\n"
    "Name=BloodHound CE\n"
    "Comment=Start the local BloodHound Community Edition service and open Firefox\n"
    "Exec=" + exec_arg + "\n"
    "Icon=network-workgroup\n"
    "Terminal=false\n"
    "Categories=System;Security;\n"
    "Keywords=BloodHound;Active Directory;Security;\n"
    "StartupNotify=false\n",
    encoding="utf-8",
)
PY
printf '%s\n' "BloodHound CE launcher installed (Ares menu > System)."
