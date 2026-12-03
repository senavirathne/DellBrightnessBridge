#!/bin/bash
# Installs dellbrightnessd as a LaunchAgent. launchd starts it at login and restarts it if
# it stops, the way it keeps corebrightnessd running (KeepAlive, ProcessType Interactive).
# Between brightness and display events it sleeps.
#
#   ./install.sh [--curve mac:dell,...]
#
# Running it again replaces the installed copy, for example to change the curve.
set -eo pipefail

label=com.local.dellbrightnessd
here="$(cd "$(dirname "$0")" && pwd)"
binary="$HOME/.local/bin/dellbrightnessd"
plist="$HOME/Library/LaunchAgents/$label.plist"
domain="gui/$(id -u)"

xattr -c "$here/dellbrightnessd"
"$here/dellbrightnessd" "$@" --check  # stops here if the options are wrong

if launchctl print "$domain/$label" >/dev/null 2>&1; then
    launchctl bootout "$domain/$label"
    sleep 1
fi

mkdir -p "$(dirname "$binary")" "$(dirname "$plist")"
cp "$here/dellbrightnessd" "$binary"
cp "$here/$label.plist" "$plist"
plutil -replace ProgramArguments.0 -string "$binary" "$plist"
index=1
for option in "$@"; do
    plutil -insert "ProgramArguments.$index" -string "$option" "$plist"
    index=$((index + 1))
done

launchctl bootstrap "$domain" "$plist"
echo "Installed. dellbrightnessd is running now and will start at every login."
