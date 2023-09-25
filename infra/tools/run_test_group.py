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
import urllib.request
import uuid
from pathlib import Path
from sys import stderr

# This environment variable will be set when running in infra. Its value will be
# a path to a file that contains information such as the local address of a
# result sink socket.
LUCI_CONTEXT_ENV_VAR = 'LUCI_CONTEXT'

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

def get_sdk_version(ffx):
    return subprocess.check_output([ffx, 'sdk', 'version']).decode('utf-8').strip()

def run_test_group(tests, execroot=Path(os.getcwd()), cipd=None, ffx=None, product_bundle=None, device_type='qemu'):
    if luci_context_path := os.environ.get(LUCI_CONTEXT_ENV_VAR):
        with open(luci_context_path) as f:
            sink = json.load(f)['result_sink']
        url = f'http://{sink["address"]}/prpc/luci.resultsink.v1.Sink/ReportTestResults'
        def upload(test_result):
            payload = json.dumps({'test_results': [test_result]}).encode()

            req = urllib.request.Request(url)
            req.add_header('Content-Type', 'application/json')
            req.add_header('Accept', 'application/json')
            req.add_header('Authorization', f'ResultSink {sink["auth_token"]}')
            req.add_header('Content-Length', len(payload))

            with urllib.request.urlopen(req, payload) as resp:
                pass
    else:
        log('{LUCI_CONTEXT_ENV_VAR!r} is not defined, skipping uploading results')
        def upload(_):
            pass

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
    is_host = device_type == 'host'
    is_emu = 'emu' in device_type
    is_hardware = not is_host and not is_emu
    ffx_target = None
    temp_openssh_dir = Path(tempfile.gettempdir())
    test_args = []

    failed_tests = []

    try:
        # Change working directory to the test group's execroot.
        os.chdir(execroot)

        # Download the product bundle and launch the emulator.
        if product_bundle:
            # Fetch product bundle.
            sdk_version = get_sdk_version(ffx)
            product_url = subprocess.check_output(
                [
                    ffx,
                    'product',
                    'lookup',
                    product_bundle,
                    sdk_version,
                    "--base-url",
                    f"gs://fuchsia/development/{sdk_version}"
                ],
            ).decode('utf-8').strip()
            local_pb_path = Path(os.environ['FFX_ISOLATE_DIR']).resolve() / 'local_pb'
            log(f'Fetching {product_url} into {local_pb_path}...')
            subprocess.check_call(
                [
                    ffx,
                    'product',
                    'download',
                    product_url,
                    local_pb_path,
                ],
            )

            # Launch emulator, or flash device.
            if is_emu:
                ffx_target = random_emulator_name()
                test_args = ['--target', ffx_target]
                log(f'Launching emulator {ffx_target} with {product_bundle}...')
                subprocess.check_call(
                    [
                        ffx,
                        'emu',
                        'start',
                        '--name',
                        ffx_target,
                        '--net',
                        'user',
                        '--headless',
                        local_pb_path,
                    ],
                )
            elif is_hardware:
                # Fetch openssh and add to PATH since ffx needs it to communicate with the hardware device.
                subprocess.check_call([execroot / cipd, 'install', '-root', temp_openssh_dir, 'fuchsia/third_party/openssh-portable/linux-amd64'])
                os.environ['PATH'] += f':{temp_openssh_dir}/bin'

                botanist_config = json.loads(Path('/etc/botanist/config.json').read_text())
                log(botanist_config)
                device = botanist_config[0]
                subprocess.check_call([ffx, 'config', 'get'])
                # add ssh.pub
                subprocess.check_call([ffx, 'target', 'default', 'set', device['network']['nodename']])
                serialnum = device['fastboot_sernum']
                log(list(Path('/etc/botanist/keys').glob('**/*')))
                log(f'Flashing {serialnum} with {product_bundle}...')
                subprocess.check_call(
                    [
                        ffx,
                        '--config',
                        'fastboot.inline_target=true',
                        '--target',
                        serialnum,
                        'target',
                        'flash',
                        '--product-bundle',
                        local_pb_path,
                    ],
                )
                log('CHANDARREN1')
                subprocess.run([ffx, 'target', 'add', device['network']['ipv4'], '--nowait'])
                log('CHANDARREN2')
                subprocess.run(
                    [
                        ffx,
                        # device['network']['nodename'],
                        'target',
                        'wait',
                    ],
                )
                log('CHANDARREN2.1')
                subprocess.check_call(
                    [
                        ffx,
                        'target',
                        'list',
                    ],
                )
                log('CHANDARREN2.5')
                subprocess.run(
                    [
                        ffx,
                        '--target',
                        device['network']['nodename'],
                        'log',
                        'dump',
                    ]
                )
                log('CHANDARREN2.6')
                for log_file in (Path(os.environ['FFX_ISOLATE_DIR']) / 'cache' / 'logs').glob('**/*'):
                    if log_file.is_file():
                        print(log_file)
                        print(log_file.read_text())
                log('CHANDARREN3')
                subprocess.check_call(
                    [
                        ffx,
                        '--target',
                        device['network']['nodename'],
                        'target',
                        'show',
                    ],
                )
                log('CHANDARREN4')
                # subprocess.check_call(
                #     [
                #         ffx,
                #         'target',
                #         'list',
                #     ],
                # )

            # Start the ffx repository server.
            log('Starting ffx repository server...')
            subprocess.check_call([ffx, 'repository', 'server', 'start'])

        for test in tests:
            log('Testing %s...' % test['name'])

            # Change working directory to the test's execroot.
            os.chdir(execroot / test['execroot'])

            # Run the test.
            proc = subprocess.run([test['executable'], *test_args])
            status = 'PASS'
            if proc.returncode:
                status = 'FAIL'
                failed_tests.append(test)

            log('%s: %s' % (test['name'], status))

            upload({
                'testId': test['name'],
                'expected': not proc.returncode,
                'status': status,
            })
    finally:
        if product_bundle:
            if is_emu:
                subprocess.run([ffx, 'emu', 'stop', ffx_target])
            if temp_openssh_dir.is_dir():
                shutil.rmtree(temp_openssh_dir)
            subprocess.run([ffx, 'repository', 'server', 'stop'])
            subprocess.run([ffx, 'daemon', 'stop'])

    if failed_tests:
        raise Exception('%d test(s) failed' % len(failed_tests))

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
        cipd=manifest.get('cipd', None),
        ffx=manifest.get('ffx', None),
        product_bundle=manifest.get('product_bundle', None),
        device_type=manifest.get('device_type', 'qemu'),
    )
    # Only clean up in case of success; if something failed, it might be useful
    # to inspect the logs left around by ffx.
    shutil.rmtree(tempdir)

if __name__ == '__main__':
    main()
