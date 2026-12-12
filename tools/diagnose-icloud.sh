#!/bin/zsh
# Read-only: extract server explanations, excluding record IDs and record contents.
set -euo pipefail
sw_vers -productVersion
/usr/bin/log show --last 30m --style compact --predicate 'process == "GlanceDict"' 2>/dev/null | /usr/bin/python3 -c '
import re, sys
messages = set()
for line in sys.stdin:
    for message in re.findall(r"server message = \x22([^\x22]+)\x22", line):
        message = re.sub(r"[A-Fa-f0-9]{8}(?:-[A-Fa-f0-9]{4}){3}-[A-Fa-f0-9]{12}", "[id]", message)
        messages.add(message)
if messages:
    print("CloudKit server explanations:")
    print("\n".join(sorted(messages)))
else:
    print("No CloudKit server explanation found in the last 30 minutes; this does not prove sync succeeded.")
'
