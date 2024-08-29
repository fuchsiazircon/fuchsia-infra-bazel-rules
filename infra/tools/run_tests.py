#!/usr/bin/env python3
# Copyright 2022 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
from sys import stderr
from tempfile import mkdtemp
from typing import Iterable, List, Set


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
        help="Path to test manifest file to run.",
        required=True,
    )
    parser.add_argument(
        "--sandbox",
        help="Defines the sandbox strategy.",
        choices=["copy", "symlink", "disable"],
        default="copy",
    )
    return parser.parse_args()


def _is_valid_symlink(file: Path) -> bool:
    # Used to protect against danging symlinks.
    # This allows us to ignore these, replicating CAS's behavior when
    # TreeSymlinkOpts.FollowsTarget is true. See:
    # https://github.com/bazelbuild/remote-apis-sdks/blob/bcc51f0/go/pkg/client/tree.go#L315-L317
    return file.is_symlink() and file.exists()


def _expand_symlinks(files: Iterable[Path]) -> List[Path]:
    return (
        _expand_symlinks([file.readlink() for file in files if _is_valid_symlink(file)])
        + list(files)
        if files
        else []
    )


def _expand(files: Iterable[Path]) -> Set[Path]:
    return set(
        [
            nested
            for file in files
            for nested in _expand_symlinks(
                _expand(file.glob("*")) if file.is_dir() else [file]
            )
        ]
    )


def expand_paths(base: Path, files: Iterable[str]) -> List[Path]:
    # Expand effective fileset for `files`.
    return set(
        [
            expanded.relative_to(base)
            for expanded in _expand(base / file for file in files)
            if expanded.is_relative_to(base)
        ]
    )


def get_test_out_dir(test_group):
    test_out_base_dir = Path(
        # A workaround since pigweed infrastructure environments don't have
        # `zip` available in PATH. See https://pwbug.dev/362990622.
        os.environ.get("TEST_UNDECLARED_OUTPUTS_DIR_OVERRIDE")
        or os.environ.get("TEST_UNDECLARED_OUTPUTS_DIR")
        or "."
    )
    # Turn a string like "@//tests/foo/bar:tests_foo,@//tests/baz:bar"
    # to "tests.foo.bar:test_foo,tests.baz:bar".
    subdir = test_group["name"].replace("@//", "").replace("/", ".")
    return test_out_base_dir / subdir


def make_sandbox(base_dir, paths, strategy):
    if strategy == "disable":
        return base_dir

    # Dedupe paths (remove paths that are children of already specified directories).
    # Also recurse symlinks.
    paths = expand_paths(base_dir, paths)

    sandbox_dir = Path(mkdtemp())
    log(f"Constructing sandbox from {base_dir} to {sandbox_dir}")
    for path in paths:
        src = base_dir / path
        dest = sandbox_dir / path
        dest.parent.mkdir(parents=True, exist_ok=True)
        if strategy == "copy":
            if src.is_symlink():
                if not _is_valid_symlink(src):
                    continue

                src_link = src.readlink()
                if src_link.is_absolute():
                    src = src_link
                else:
                    src = src.parent / src_link

                # Preserve symlinks if their target will also be copied into the
                # sandbox, even for the copy sandbox strategy. This is because
                # python tools dependencies need to follow symlinks to locate
                # its correct runfiles.
                relsrc = src.is_relative_to(base_dir) and src.relative_to(base_dir)
                if relsrc and relsrc in paths:
                    dest.symlink_to(sandbox_dir / relsrc)
                    continue
            shutil.copy2(src, dest)
        else:
            dest.symlink_to(src)
    return sandbox_dir


def run_test_group(test_group, root_dir, sandbox):
    root_dir = make_sandbox(root_dir, test_group["runfiles"], sandbox)

    execroot = root_dir / test_group["exec_dir"]
    log(
        f'Running test group {test_group["name"]} under {execroot}:'
        f' {test_group["command"]}'
    )
    os.chdir(execroot)
    prepend_args = []
    # For emulating test group execution within a swarming environment.
    if "luci_auth_tool" in test_group:
        prepend_args += [
            execroot / test_group["luci_auth_tool"],
            "context",
            "-expose-system-account",
            "--",
        ]
    subprocess.run(
        prepend_args + test_group["command"],
        env=dict(
            os.environ,
            TEST_UNDECLARED_OUTPUTS_DIR=get_test_out_dir(test_group),
        ),
        check=True,
    )

    if sandbox != "disable":
        shutil.rmtree(root_dir)


def run_test_groups(test_groups, root_dir=Path(os.getcwd()), sandbox="disable"):
    log(f"Project outputBase: {root_dir}")
    for i, test_group in enumerate(test_groups):
        log(f'Testing {test_group["name"]} ({i + 1}/{len(test_groups)})...')
        run_test_group(test_group, root_dir, sandbox)


def main():
    # Parse arguments.
    args = parse_args()

    # Run the test groups.
    manifest = json.loads(Path(args.manifest).read_text())
    run_test_groups(
        manifest["test_groups"],
        root_dir=Path(manifest["root_dir"]),
        sandbox=args.sandbox,
    )


if __name__ == "__main__":
    main()
