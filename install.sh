#!/bin/zsh
# Installs Nog and starts it at login. It is restarted if force-killed.
set -e
cd "${0:A:h}"
./build.sh
plist=~/Library/LaunchAgents/local.nog.plist
launchctl bootout gui/$UID/local.nog 2>/dev/null && sleep 1 || true
mkdir -p ~/Applications ~/Library/LaunchAgents
rm -rf ~/Applications/Nog.app
cp -R Nog.app ~/Applications/
cat > $plist <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>Label</key><string>local.nog</string>
<key>ProgramArguments</key><array><string>$HOME/Applications/Nog.app/Contents/MacOS/Nog</string></array>
<key>RunAtLoad</key><true/>
<key>KeepAlive</key><dict><key>SuccessfulExit</key><false/></dict>
<key>LimitLoadToSessionType</key><string>Aqua</string>
</dict></plist>
P
launchctl bootstrap gui/$UID $plist
echo "Nog is running. Look for the moon in the menu bar."
