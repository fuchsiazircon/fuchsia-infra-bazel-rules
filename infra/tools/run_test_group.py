#!/usr/bin/env python3
# Copyright 2022 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

import argparse
import json
import os
import shutil
import subprocess
import tempfile
import uuid
from pathlib import Path
from sys import stderr

# `bazel test` incorrectly handles stdout, so printing to stderr will keep our
# log statements in order w.r.t test/subprocess output.
# See https://github.com/bazelbuild/bazel/issues/7388.
def log(*kwargs):
    print(*kwargs, file=stderr)

def parse_args():
    '''Parses arguments.'''
    parser = argparse.ArgumentParser()
    parser.add_argument(
        '--manifest',
        help='Path to test group manifest.',
        required=True,
    )
    return parser.parse_args()

def random_emulator_name():
    # Launching the emulator might fail if this string is too long.
    return str(uuid.uuid4()).replace('-', '')[:16]

def sdk_version(ffx):
    return subprocess.check_output([ffx, 'sdk', 'version']).decode('utf-8').strip()

def run_test_group(tests, execroot=Path(os.getcwd()), ffx=None, product_bundle=None):
    if ffx:
        ffx = execroot / ffx
        # TODO: disable analytics
        subprocess.check_call([ffx, 'config', 'set', 'emu.start.timeout', '300'])
        subprocess.check_call(
            # Choose a random available port instead of using the default, since
            # the default port might already be in use by another ffx repository
            # instance.
            [ffx, 'config', 'set', 'repository.server.listen', '[::]:0']
        )
    emulator_name = None
    test_args = []

    try:
        # Change working directory to the test group's execroot.
        os.chdir(execroot)

        # Download the product bundle and launch the emulator.
        if product_bundle:
            # Fetch product bundle.
            product_bundle = f'gs://fuchsia/development/{sdk_version(ffx)}/sdk/product_bundles.json#{product_bundle}'
            log('Fetching %s...' % product_bundle)
            subprocess.check_call(
                [ffx, 'product-bundle', 'get', product_bundle],
            )

            # Launch emulator.
            emulator_name = random_emulator_name()
            test_args = ['--target', emulator_name]
            log('Launching emulator %s with %s...' % (emulator_name, product_bundle))
            subprocess.check_call(
                [
                    ffx,
                    'emu',
                    'start',
                    '--name',
                    emulator_name,
                    '--net',
                    'user',
                    '--headless',
                    product_bundle,
                ],
            )

            # Start the ffx repository server.
            log('Starting ffx repository server...')
            subprocess.check_call([ffx, 'repository', 'server', 'start'])

        for test in tests:
            log('Testing %s...' % test['name'])

            # Change working directory to the test's execroot.
            os.chdir(execroot / test['execroot'])

            # Run the test.
            subprocess.check_call([test['executable'], *test_args])
    finally:
        if product_bundle:
            subprocess.run([ffx, 'emu', 'stop', emulator_name])
            subprocess.check_call([ffx, 'repository', 'server', 'stop'])
            subprocess.run([ffx, 'daemon', 'stop'])

def xdg_env_vars():
    return [
        "HOME",
        "XDG_CACHE_HOME",
        "XDG_CONFIG_HOME",
        "XDG_DATA_HOME",
        "XDG_HOME",
        "XDG_STATE_HOME"
    ]

def update_xdg_env_vars(tempdir):
    for env in xdg_env_vars():
        os.environ[env] = tempdir

def main():
    # Parse arguments.
    args = parse_args()

    # Run the test group.
    manifest = json.loads(Path(args.manifest).read_text())
    tempdir = tempfile.mkdtemp()
    os.environ['FFX_ISOLATE_DIR'] = tempdir
    update_xdg_env_vars(tempdir)
    run_test_group(
        manifest['tests'],
        ffx=manifest.get('ffx', None),
        product_bundle=manifest.get('product_bundle', None),
    )
    # Only clean up in case of success; if something failed, it might be useful
    # to inspect the logs left around by ffx.
    shutil.rmtree(tempdir)

if __name__ == '__main__':
    main()
