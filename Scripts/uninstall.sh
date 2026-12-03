#!/bin/bash
# Stops dellbrightnessd and removes what install.sh added. The Dell keeps its current brightness.
set -eo pipefail

label=com.local.dellbrightnessd
launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
rm -f "$HOME/Library/LaunchAgents/$label.plist" "$HOME/.local/bin/dellbrightnessd"
echo "Uninstalled."
