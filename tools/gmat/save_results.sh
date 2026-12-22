#!/bin/sh
# Wrap GMAT's reports, without the padding, in tools/gmat_results.rhai for the tests.
# usage: tools/gmat/save_results.sh GMAT_OUTPUT_FOLDER
{
    echo "// Written by tools/gmat/save_results.sh from the reports of GMAT R2026a. Do not edit."
    for name in two_body j2 full shadow pass_Svalbard pass_Troll pass_Inuvik; do
        printf 'fn %s() { `\n' "$name"
        tr -s ' ' < "$1/cubesat_$name.txt" | sed 's/ *\r*$//' | grep -v '^$'
        printf '` }\n'
    done
} > "$(dirname "$0")/../gmat_results.rhai"
