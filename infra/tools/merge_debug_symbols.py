#!/usr/bin/env python3
# Copyright 2024 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

"""Merges multiple .build-id directories into a single .build-id directory."""

import argparse
import filecmp
import os
from pathlib import Path
import shutil
import sys
from typing import Iterable, List, Tuple


def parse_args() -> Tuple[argparse.Namespace, List[str]]:
    """Parses arguments."""
    parser = argparse.ArgumentParser()

    def path_arg(type=None):
        def arg(path):
            path = Path(path)
            assert (
                not type
                or (type == "file" and path.is_file())
                or (type == "directory" and path.is_dir())
            ), f'Path "{path}" is not a {type}!'
            return path

        return arg

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--out",
        type=path_arg(),
        help="The directory to write the merged debug symbols.",
    )
    parser.add_argument(
        "build_id_dirs",
        type=path_arg("directory"),
        help="The .build-id directories to merge.",
        nargs="+",
    )
    return parser.parse_args()


def merge_build_id_dirs(input: Iterable[Path], output: Path) -> None:
    build_ids = [
        (build_id_dir, build_id.relative_to(build_id_dir))
        for build_id_dir in input
        for build_id in build_id_dir.rglob("*")
        if build_id.is_file()
    ]
    for build_id_dir, build_id in build_ids:
        dest = output / build_id
        src = build_id_dir / build_id

        if dest.is_file():
            # Sanity check.
            # Validate that each .build-id's content is consistent.
            if not filecmp.cmp(dest, src):
                print(
                    f"Warning: {dest} already exists but differes in content"
                    f" from {src}."
                )

            continue

        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(src, dest)


def main() -> int:
    args = parse_args()
    merge_build_id_dirs(args.build_id_dirs, args.out)
    return 0


if __name__ == "__main__":
    sys.exit(main())
