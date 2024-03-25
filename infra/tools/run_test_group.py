#!/usr/bin/env python3
# Copyright 2022 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

import argparse
import json
import os
import subprocess
import urllib.request
from pathlib import Path
from sys import stderr

# This environment variable will be set when running in infra. Its value will be
# a path to a file that contains information such as the local address of a
# result sink socket.
LUCI_CONTEXT_ENV_VAR = "LUCI_CONTEXT"


# `bazel test` incorrectly handles stdout, so printing to stderr will keep our
# log statements in order w.r.t test/subprocess output.
# See https://github.com/bazelbuild/bazel/issues/7388.
def log(*kwargs):
    print(*kwargs, file=stderr)


def parse_args():
    """Parses arguments."""
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--manifest",
        help="Path to test group manifest.",
        required=True,
    )
    return parser.parse_args()


def dump_logs(ffx):
    # Dump target log files.
    log(f"Dumping ffx target logs:")
    subprocess.run([ffx, "log", "--no-symbolize", "dump"])

    # Dump host log files.
    for log_file in (Path(os.environ["FFX_ISOLATE_DIR"]) / "cache" / "logs").glob(
        "**/*"
    ):
        if log_file.is_file():
            print(f"Dumping host ffx log {log_file}:")
            print(log_file.read_text())


def run_test_group(
    environment_setup,
    tests,
    *,
    execroot=Path(os.getcwd()),
    ffx=None,
    EXPERIMENTS=[],
):
    log(f"Enabled experiments: {EXPERIMENTS}")

    # LUCI_CONTEXT is not defined when running locally.
    luci_context_path = os.environ.get(LUCI_CONTEXT_ENV_VAR)

    # result_sink is not defined when emulating swarming locally.
    test_result_sink = luci_context_path and json.loads(
        Path(luci_context_path).read_text()
    ).get("result_sink")

    if test_result_sink:
        url = f'http://{test_result_sink["address"]}/prpc/luci.resultsink.v1.Sink/ReportTestResults'

        def upload(test_result):
            payload = json.dumps({"test_results": [test_result]}).encode()

            req = urllib.request.Request(url)
            req.add_header("Content-Type", "application/json")
            req.add_header("Accept", "application/json")
            req.add_header(
                "Authorization", f'ResultSink {test_result_sink["auth_token"]}'
            )
            req.add_header("Content-Length", len(payload))

            with urllib.request.urlopen(req, payload) as resp:
                pass

    else:
        log(
            "{LUCI_CONTEXT_ENV_VAR!r} is not defined, or local swarming emulation is enabled."
        )
        log("Skipping test result uploads.")

        def upload(_):
            pass

    ffx = ffx and execroot / ffx

    failed_tests = []

    subprocess.check_call(["cat", "/etc/botanist/config.json"])

    try:
        # Change working directory to the test group's execroot.
        os.chdir(execroot)

        # Check that a device has already been provisioned and set as the default target.
        if ffx:
            subprocess.check_call([ffx, "target", "wait", "-t", "60"])

        for setup_step in environment_setup:
            log("Running environment setup step %s..." % setup_step["name"])

            # Change working directory to the setup step's execroot.
            # This is nested within the test group's execroot, since this is how
            # Bazel's symlink farm is structured.
            os.chdir(execroot / setup_step["execroot"])

            # Run the setup step.
            subprocess.check_call(setup_step["executable"])

        for test in tests:
            log("Testing %s..." % test["name"])

            # Change working directory to the test's execroot.
            # This is nested within the test group's execroot, since this is how
            # Bazel's symlink farm is structured.
            os.chdir(execroot / test["execroot"])

            # Run the test.
            proc = subprocess.run(test["executable"])
            status = "PASS"
            if proc.returncode:
                status = "FAIL"
                failed_tests.append(test)

            log("%s: %s" % (test["name"], status))

            upload(
                {
                    "testId": test["name"],
                    "expected": not proc.returncode,
                    "status": status,
                }
            )
    finally:
        if ffx:
            dump_logs(ffx)

    if failed_tests:
        raise Exception("%d test(s) failed" % len(failed_tests))


def main():
    # Parse arguments.
    args = parse_args()

    # Run the test group.
    manifest = json.loads(Path(args.manifest).read_text())
    run_test_group(
        manifest["environment_setup"],
        manifest["tests"],
        EXPERIMENTS=manifest["experiments"],
        ffx=manifest.get("ffx", None),
    )


if __name__ == "__main__":
    main()
