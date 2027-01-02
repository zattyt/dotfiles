#!/bin/bash
# Ubuntu Desktop 26.04. Run as the account that will use the medallion.
set -euo pipefail
cd "$(dirname "$0")"
umask 022
base=/usr/local/share/ares
boot=/usr/share/plymouth/themes/ares
backup=/var/lib/ares-startup
uid=$(id -u)
user=/org/freedesktop/Accounts/User$uid
accounts=org.freedesktop.Accounts
ua=update-alternatives
boot_key=default.plymouth
gdm_key=gdm-theme.gresource
boot_target=$boot/ares.plymouth
gdm_target=$base/gdm.gresource
die() { echo "$*" >&2; exit 1; }
get_field() { "$ua" --query "$1" | sed -n "s/^$2: //p"; }
set_avatar() {
    sudo busctl --system call "$accounts" "$user" "$accounts.User" SetIconFile s "$1"
}
restore_theme() {
    local key=$1 target=$2 mode path
    mode=$(cat "$backup/$key.mode") || return 1
    path=$(cat "$backup/$key.path") || return 1
    if [[ $(get_field "$key" Value) == "$target" ]]; then
        sudo "$ua" --set "$key" "$path" || return 1
    fi
    sudo "$ua" --remove "$key" "$target" || return 1
    if [[ "$mode" == auto && $(get_field "$key" Value) == "$path" ]]; then
        sudo "$ua" --auto "$key" || return 1
    fi
}
restore() {
    restore_theme "$gdm_key" "$gdm_target" || return 1
    restore_theme "$boot_key" "$boot_target" || return 1
    sudo update-initramfs -u -k all || return 1
    if sudo test -s "$backup/avatar"; then
        local previous
        previous=$(mktemp) || return 1
        sudo cat "$backup/avatar" >"$previous" || { rm -f "$previous"; return 1; }
        set_avatar "$previous" || { rm -f "$previous"; return 1; }
        rm -f "$previous"
    else
        set_avatar "" || return 1
    fi
    sudo rm -f "$backup/active" || return 1
    echo 'Previous boot, login and account picture restored. Reboot to see the change.'
}
[[ $uid != 0 ]] || die 'Run as the desktop user.'
[[ ! -e $backup/active || $(cat "$backup/active") == "$uid" ]] || die 'Another user owns the startup backup.'
case ${1:-apply} in
    undo)
        [[ -e $backup/active ]] || { echo 'No active Ares startup backup.'; exit 0; }
        restore
        exit ;;
    apply) ;;
    *) die 'Expected apply or undo.' ;;
esac
. /etc/os-release
[[ $ID == ubuntu && $VERSION_ID == 26.04 ]] || die 'Startup styling requires Ubuntu 26.04.'
[[ $(gnome-shell --version) == *" 50."* ]] || die 'Expected GNOME Shell 50.'
sudo apt-get install -y imagemagick fonts-dejavu-core libglib2.0-bin libglib2.0-dev-bin plymouth plymouth-label
test -f /usr/lib/*/plymouth/script.so || die 'Missing Plymouth script plugin.'
test -f /usr/lib/*/plymouth/label-pango.so || die 'Missing Plymouth prompt renderer.'
command -v update-initramfs >/dev/null || die 'Missing Ubuntu update-initramfs command.'
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
for key in "$boot_key" "$gdm_key"; do
    if [[ -e $backup/active ]]; then
        cp "$backup/$key."{mode,path} "$tmp/"
    else
        get_field "$key" Value >"$tmp/$key.path"
        get_field "$key" Status >"$tmp/$key.mode"
    fi
    [[ -f $(cat "$tmp/$key.path") ]] || die "Missing original $key"
done
[[ $(cat "$tmp/$boot_key.path") != "$boot_target" && $(cat "$tmp/$gdm_key.path") != "$gdm_target" ]] || die 'Original alternatives unavailable.'
bash build.sh "$(cat "$tmp/$gdm_key.path")" "$tmp"
if [[ ! -e $backup/active ]]; then
    sudo install -d -m 755 "$backup"
    sudo install -m 644 "$tmp"/*.path "$tmp"/*.mode "$backup/"
    icon=$(busctl --system --json=short get-property "$accounts" "$user" "$accounts.User" IconFile |
        /usr/bin/python3 -c 'import sys,json; print(json.load(sys.stdin)["data"])')
    if [[ -n $icon && -f $icon ]]; then
        cat -- "$icon" >"$tmp/previous"
    else
        touch "$tmp/previous"
    fi
    sudo install -m 600 "$tmp/previous" "$backup/avatar"
    echo "$uid" >"$tmp/active"
    sudo install -m 644 "$tmp/active" "$backup/active"
fi
rollback() {
    trap - ERR
    echo 'Startup installation failed. Restoring the saved settings.' >&2
    restore || echo 'Recovery incomplete. Run startup/setup.sh undo before rebooting.' >&2
    exit 1
}
trap rollback ERR
sudo install -d -m 755 "$boot" "$base"
sudo install -m 644 "$tmp"/ares/* "$boot/"
sudo install -m 644 "$tmp/login.png" "$tmp/medallion.png" "$tmp/gdm.gresource" "$base/"
sudo "$ua" --install "/usr/share/plymouth/themes/$boot_key" "$boot_key" "$boot_target" 1
sudo "$ua" --set "$boot_key" "$boot_target"
sudo update-initramfs -u -k all
sudo "$ua" --install "/usr/share/gnome-shell/$gdm_key" "$gdm_key" "$gdm_target" 1
sudo "$ua" --set "$gdm_key" "$gdm_target"
set_avatar "$base/medallion.png"
trap - ERR
echo 'Ares startup theme selected. Reboot when ready.'
