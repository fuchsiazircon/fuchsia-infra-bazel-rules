#!/bin/bash -eu

source $(rlocation "__main__/tests/sdk_validation/setup.sh")
ffx=$(rlocation "__main__/external/fuchsia_sdk/tools/x64/ffx")

# Assume CWD == root of the repository.
function get_sdk_version_test() {
  NAME=${FUNCNAME[0]}

  # Use ffx to retrieve the SDK version.
  GOT=$($ffx sdk version)

  # Retrieve the expected SDK version from the manifests/bazel_sdk.* file.
  _prefix="	version:"
  _version_line=$(cat manifests/bazel_sdk.resolved | grep version -m 1)
  WANT=${_version_line#"$_prefix"}

  # On failure, this message will be printed.
  MESSAGE="Incorrect SDK version detected."

  report_result --name $NAME --got $GOT --want $WANT --message $MESSAGE
}

get_sdk_version_test
