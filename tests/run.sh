#!/bin/sh
# Runs programs that programs.sh compiled; needs nothing but a shell.
set -eu
for program in features_c features_cpp features_pie features_cpp23; do
  "$1/$program" || { echo "FAIL $program: exit $?"; exit 1; }
done
echo "all programs ok"
