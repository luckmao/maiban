#!/bin/bash
set -euo pipefail
if [ "$EUID" -ne 0 ]; then echo 'Run with sudo in Terminal.' >&2; exit 1; fi
support='/Library/Application Support/Charge80'
if /bin/launchctl print system/local.charge80.daemon >/dev/null 2>&1; then
 /bin/launchctl bootout system/local.charge80.daemon
fi
"$support/charge80-hardware" restore
# Limit termination to the installed application, not similarly named previews.
/usr/bin/pkill -f '^/Applications/Charge80\.app/Contents/MacOS/Charge80([[:space:]]|$)' || true
/bin/rm -f /Library/LaunchDaemons/local.charge80.daemon.plist /var/run/charge80.sock
/bin/rm -rf /Applications/Charge80.app "$support"
/usr/sbin/pkgutil --forget local.charge80.package || true
/usr/sbin/pkgutil --forget local.charge80.ui || true
echo 'Charge80 removed; normal charging restored. Logs are retained in /Library/Logs/Charge80.'
