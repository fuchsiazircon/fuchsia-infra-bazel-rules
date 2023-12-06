#!/bin/bash
# Exit this script if any command fails.
set -e -o pipefail

# --name <name> --got <got> --want <want> --message <message>
function report_result(){
  # Check to make sure all expected parameters are passed in

  # Report failures.
  echo "Developer workflow test '$NAME' failed."
    if [ "$WANT" != "$GOT" ]; then
        echo "Developer workflow test '$NAME' failed."
        echo "ffx did not return the expected result."
        echo "want: ${WANT}, got: ${GOT}"
        return 1
    fi
}
