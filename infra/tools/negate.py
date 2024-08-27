#!/usr/bin/env python3
# Copyright 2024 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

"""Negates the test result of the `orchestrate` tool, used for testing against false-negatives."""

import argparse
import subprocess
import sys


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", nargs=argparse.REMAINDER)
    args = parser.parse_args()
    subcommand_returncode = subprocess.run(args.command).returncode
    final_returncode = int(not subcommand_returncode)
    print(
        f"Negate: Flipping return code {subcommand_returncode} to"
        f" {final_returncode}."
    )
    return final_returncode


if __name__ == "__main__":
    sys.exit(main())
