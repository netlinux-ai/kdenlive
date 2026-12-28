#!/bin/bash
# The whole automated test set: unit tests first, then the GUI. Succeeds only if both do.
cd "$(dirname "$0")" || exit 1
rc=0
./test.sh || rc=1
./ui.sh || rc=1
[ $rc = 0 ] && echo "== ALL OK for $(cat build/prefix/BUILD)" || echo "== FAILURES for $(cat build/prefix/BUILD)"
exit $rc
