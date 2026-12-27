#!/bin/sh
# Runs all test groups at the same time, each in its own temporary folder.  sh run_tests.sh
cd "$(dirname "$0")" || exit 1; o=$(mktemp -d)
for g in limits runs amounts problems timer config; do ( dash test.sh "$(mktemp -d)" $g > $o/$g 2>&1 ) & done; wait
for g in limits runs amounts problems timer config; do echo "### $g"; grep -v '^ok ' $o/$g; done
