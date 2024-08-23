#!/usr/bin/env python3
# Copyright 2024 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

"""Release artifacts to local CIPD directory, based on cipd_manifest.json"""

import argparse
import os
import shutil
import sys
import json

from typing import Tuple, List

_CIPD_LOCAL_BASE = "/tmp/CIPD_LOCAL"

_USAGE_MESSAGE = """
Note:
    Artifacts are published to local CIPD instance:
        %s
    If you want to use this in other repository, use `--repo_env` to point to this local CIPD instance.

    Example usage:
        bazel build --repo_env=<your_repo_name>=%s <your_build_target>

"""


def parse_args() -> Tuple[argparse.Namespace, List[str]]:
    """Parses arguments."""
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--manifest",
        help="path to manifest file"
    )
    parser.add_argument(
        "--execroot",
        help="path to execroot"
    )
    parser.add_argument(
        "--paths-mapping",
        help="paths mapping which helps us locate files inside runfiles"
    )
    return parser.parse_args()



def main() -> int:
    args = parse_args()
    with open(args.manifest) as f:
        release_info = json.load(f)

    paths_mapping = json.loads(args.paths_mapping)

    dest_base = os.path.join(_CIPD_LOCAL_BASE, release_info["pkg_name"])
    print(_USAGE_MESSAGE % (dest_base, dest_base))
    for file in release_info["files"]:
        src = file["source"].removeprefix(args.execroot).removeprefix("/")
        short_path = paths_mapping[src]

        dest = os.path.join(dest_base, file["dest"])
        os.makedirs(os.path.dirname(dest), exist_ok=True)
        shutil.copyfile(short_path, dest)

    return 0


if __name__ == "__main__":
    sys.exit(main())
