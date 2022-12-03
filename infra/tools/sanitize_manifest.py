#!/usr/bin/env python3
# Copyright 2022 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

import argparse
import json

from pathlib import Path
from typing import Iterable, List, Set

def parse_args() -> None:
    '''Parses arguments.'''
    parser = argparse.ArgumentParser()

    def path_arg(type='file'):
        def arg(path):
            path = Path(path)
            if type == 'file' and not path.is_file() or type == 'directory' and not path.is_dir():
                print(f'Path "{path}" is not a {type}!')
            return path
        return arg


    parser.add_argument(
        '--input',
        type=path_arg(),
        help='The input test manifest location.',
        required=True,
    )
    parser.add_argument(
        '--output',
        type=path_arg(None),
        help='The output test manifest location.',
        required=True,
    )

    return parser.parse_args()

def _expand(files: Iterable[Path]) -> Set[Path]:
    return set([
        nested
        for file in files
        for nested in (
            _expand(file.glob('*'))
            if file.is_dir()
            else [file]
        )
    ])

def expand(base: Path, files: Iterable[str]) -> List[Path]:
    # Expand effective fileset for `files`.
    return [
        expanded.relative_to(base)
        for expanded in _expand(base / file for file in files)
    ]

def prune(files: Iterable[Path]) -> List[str]:
    # Prune MANIFEST files with no siblings.
    dirs = set(file.parent for file in files if file.name != 'MANIFEST')
    return list(sorted([
        str(file)
        for file in files
        if file.name != 'MANIFEST' or file.parent in dirs
    ]))

def main():
    # Parse arguments.
    args = parse_args()
    (lambda manifest: args.output.write_text(json.dumps({
        **manifest,
        'test_groups': [
            {
                **test_group,
                'runfiles': prune(
                    expand(Path(manifest['root_dir']), test_group['runfiles']),
                )
            } for test_group in manifest['test_groups']
        ],
    }, indent=4)))(json.loads(args.input.read_text()))

if __name__ == '__main__':
    main()
