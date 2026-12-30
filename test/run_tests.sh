#!/bin/sh
# Runs all test groups at the same time, each in its own temporary folder.  sh run_tests.sh
# Ends with an error when a test failed or a group did not finish.
cd "$(dirname "$0")" || exit 1; o=$(mktemp -d); groups='limits runs amounts sizes daily problems clips stuck reader many wifi timer config app'; bad=0
for g in $groups; do ( dash test.sh "$(mktemp -d)" $g > "$o/$g" 2>&1 ) & done; wait
for g in $groups; do echo "### $g"; grep -v '^ok ' "$o/$g"; grep -q '^passed [1-9][0-9]*, failed 0$' "$o/$g" || bad=1; done
[ -z "$GITHUB_ACTIONS" ] || for g in $groups; do grep -hv "^ok " "$o/$g" | grep -v -e "^==" -e "failed 0$" -e "^$" | head -4 | sed "s/^/::error title=$g::/"; done
[ $bad = 0 ] && echo "ALL PASSED" || { echo "SOME TESTS FAILED"; exit 1; }
