#!/usr/bin/env python3
# Copyright 2024 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

"""Negates the test result of the `orchestrate` tool, used for testing against false-negatives."""

import argparse
import subprocess
import sys
import os


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", nargs=argparse.REMAINDER)
    args = parser.parse_args()
    os.environ["TEST_UNDECLARED_OUTPUTS_DIR"] = os.getenv(
        "TEST_UNDECLARED_OUTPUTS_DIR", "test_orchestration_outputs"
    )
    result = subprocess.run(args.command).returncode
    print("CWD: ", os.getcwd())
    subprocess.run("find /", shell=True)
    return result


if __name__ == "__main__":
    sys.exit(main())
