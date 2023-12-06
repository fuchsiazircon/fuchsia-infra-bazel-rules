#!/bin/bash
# Exit this script if any command fails.
set -e -o pipefail

pwd
ls
ls external
ls external/bazel_tools
ls external/bazel_tools/tools
ls external/bazel_tools/tools/bash
ls external/bazel_tools/tools/bash/runfiles
ls external/bazel_tools/tools/bash/runfiles/runfiles.bash

# --- begin runfiles.bash initialization v3 ---
# Copy-pasted from the Bazel Bash runfiles library v3.
set -uo pipefail; set +e; f=external/bazel_tools/tools/bash/runfiles/runfiles.bash
ls $f
ls $f
ls $f
#source "${RUNFILES_DIR:-/dev/null}/$f" 2>/dev/null || \
source "$f" 2>/dev/null || \
  source "$(grep -sm1 "^$f " "${RUNFILES_MANIFEST_FILE:-/dev/null}" | cut -f2- -d' ')" 2>/dev/null || \
  source "$0.runfiles/$f" 2>/dev/null || \
  source "$(grep -sm1 "^$f " "$0.runfiles_manifest" | cut -f2- -d' ')" 2>/dev/null || \
  source "$(grep -sm1 "^$f " "$0.exe.runfiles_manifest" | cut -f2- -d' ')" 2>/dev/null || \
  { echo>&2 "ERROR: cannot find $f"; exit 1; }; f=; set -e
# --- end runfiles.bash initialization v3 ---

RUN_ALL_TESTS=true
RUN_FAILED=false

# --name <name> --got <got> --want <want> --message <message>
function report_result(){
  # Check to make sure all expected parameters are passed in

  # Report failures.
    if [ "$WANT" != "$GOT" ]; then
        RUN_FAILED=true
        echo "Test '$NAME': FAILED"
        echo " -> ffx did not return the expected result."
        echo " -> want: ${WANT}, got: ${GOT}"
        if [ $RUN_ALL_TESTS != true ]; then
            return 1
        fi
    else
        echo "Test '$NAME': PASSED"
    fi
}
