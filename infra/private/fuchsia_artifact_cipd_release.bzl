# Copyright 2022 The Fuchsia Authors. All rights reserved.
# Use of this source code is governed by a BSD-style license that can be
# found in the LICENSE file.

"""Rule to create a cipd_upload_manifest.json file which can be used by infra to upload to CIPD.

Sample usage:
```
fuchsia_artifact_cipd_release(
    name = "artifact_cipd_release",
    deps = [
        "//src/fortune_teller:pkg",
    ],
)
```

"""

load("@bazel_skylib//lib:paths.bzl", "paths")

#TODO: make this provider public
load("@fuchsia_sdk//fuchsia/private:providers.bzl", "FuchsiaPackageInfo")
load(
    ":providers.bzl",
    "FuchsiaCIPDManifestInfo",
)
load(":utils.bzl", "get_project_execroot")

def _fuchsia_artifact_cipd_release_impl(ctx):
    outfiles = []
    file_configs = []

    cpu = ""
    for dep in ctx.attr.deps:
        package = dep[FuchsiaPackageInfo]
        far_file = package.far_file
        outfiles.append(far_file)
        file_configs.append({
            "source": paths.join(
                get_project_execroot(ctx),
                far_file.path,
            ),
            "dest": package.package_name,
        })
        if cpu != "" and cpu != package.fuchsia_cpu:
            fail("fuchsia_cpu in packages need to be the same.")
        cpu = package.fuchsia_cpu

    for src, dest in ctx.attr.extra_content.items():
        if DefaultInfo in src:
            files_list = src[DefaultInfo].files.to_list()
            if not dest.endswith("/") and len(files_list) > 1:
                fail("To map multiple files in %s, the content mapping %s should end with a slash to indicate a directory." % (ctx.label.name, dest))

            if dest.startswith("/"):
                dest = dest[1:]

            for f in files_list:
                d = dest
                if dest.endswith("/"):
                    d = d + f.basename

                outfiles.append(f)
                file_configs.append({
                    "source": paths.join(get_project_execroot(ctx), f.path),
                    "dest": "%s" % d,
                })

    cipd_manifest = ctx.actions.declare_file("cipd_upload_manifest.json")
    ctx.actions.write(
        output = cipd_manifest,
        content = json.encode_indent({"pkg_name": ctx.attr.pkg_name.replace("{cpu}", cpu), "files": file_configs}),
        is_executable = False,
    )
    outfiles.append(cipd_manifest)

    return [
        DefaultInfo(files = depset(direct = outfiles)),
        FuchsiaCIPDManifestInfo(
            manifest = cipd_manifest,
        ),
    ]

fuchsia_artifact_cipd_release = rule(
    doc = "Create a cipd_upload_manifest.json which will be used for CIPD uploading.",
    implementation = _fuchsia_artifact_cipd_release_impl,
    attrs = {
        "pkg_name": attr.string(
            mandatory = True,
            doc = "The package where the artifacts will be published to in CIPD. Example: fuchsia/drivers/backlight/x64",
        ),
        "deps": attr.label_list(
            mandatory = True,
            doc = "Fuchsia package archives to upload.",
            providers = [
                FuchsiaPackageInfo,
            ],
        ),
        "extra_content": attr.label_keyed_string_dict(
            doc = """A map of dependencies and their destination in the CIPD package.
                     If a destination ends with a slash, it is assumed to be a directory""",
            mandatory = False,
            allow_files = True,
        ),
    },
)
