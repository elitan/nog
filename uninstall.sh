#!/bin/zsh
launchctl bootout gui/$UID/local.nog 2>/dev/null
rm -rf ~/Applications/Nog.app ~/Library/LaunchAgents/local.nog.plist
defaults delete local.nog 2>/dev/null
echo "Nog removed."
