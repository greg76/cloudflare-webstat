#!/usr/bin/env python3
"""Build a local WidgetKit app using Swift and the macOS SDK, without Xcode."""

import argparse
import json
import platform
import plistlib
import shutil
import subprocess
from pathlib import Path

NATIVE_DIR = Path(__file__).resolve().parent.parent
SOURCE_DIR = NATIVE_DIR / "WebStats"
MINIMUM_MACOS = "14.0"
BUNDLE_ID = "com.greg.webstat"
BASE_BUILD_VERSION = (1, 0, 0)
VERSION_COMPONENT_LIMIT = 99
ICON_RESOURCE_NAME = "WebStatsIcon"
ICON_RESOURCE_FILE = f"{ICON_RESOURCE_NAME}.icns"
ICON_RESOURCE = SOURCE_DIR / "Assets" / ICON_RESOURCE_FILE
CONFIGURATION_DIRECTORY = Path.home() / "Library" / "Application Support" / "WebStats"
CACHE_DIRECTORY = Path.home() / "Library" / "Caches" / BUNDLE_ID


def run(*arguments):
    subprocess.run([str(argument) for argument in arguments], check=True)


def version_parts(value: str) -> tuple[int, int, int]:
    parts = tuple(int(part) for part in value.split(".")) + (0, 0, 0)
    return parts[0], parts[1], parts[2]


def next_build_version(version_file, app_info):
    candidates: list[tuple[int, int, int]] = [BASE_BUILD_VERSION]
    if version_file.is_file():
        candidates.append(version_parts(version_file.read_text().strip()))
    if app_info.is_file():
        previous_info = plistlib.loads(app_info.read_bytes())
        candidates.append(version_parts(previous_info.get("CFBundleVersion", "1")))

    major, minor, patch = max(candidates)
    patch += 1
    if patch > VERSION_COMPONENT_LIMIT:
        patch = 0
        minor += 1
    if minor > VERSION_COMPONENT_LIMIT:
        minor = 0
        major += 1
    version = f"{major}.{minor}.{patch}"
    version_file.write_text(version)
    return version


def main():
    parser = argparse.ArgumentParser(description=__doc__)

    parser.add_argument(
        "--sign",
        default="-",
        help="Code-signing identity (default: ad hoc local signing)",
    )
    args = parser.parse_args()

    sdk = subprocess.check_output(
        ["xcrun", "--sdk", "macosx", "--show-sdk-path"], text=True
    ).strip()
    build_dir = NATIVE_DIR / "build"
    # Build bookkeeping stays in the project; runtime data lives in Library.
    version_dir = NATIVE_DIR / ".cache"
    version_dir.mkdir(mode=0o700, parents=True, exist_ok=True)
    module_cache = build_dir / "ModuleCache"
    module_cache.mkdir(parents=True, exist_ok=True)
    installed_app = build_dir / "WebStats.app"
    staging_dir = build_dir / "staging"
    shutil.rmtree(staging_dir, ignore_errors=True)
    app = staging_dir / "WebStats.app"
    app_resources = app / "Contents" / "Resources"
    extension = app / "Contents" / "PlugIns" / "WebStatsWidget.appex"
    build_version = next_build_version(
        version_dir / "build-version", installed_app / "Contents" / "Info.plist"
    )
    if not ICON_RESOURCE.is_file():
        parser.error(f"Application icon is missing: {ICON_RESOURCE}")
    app_resources.mkdir(parents=True, exist_ok=True)
    shutil.copy2(ICON_RESOURCE, app_resources / ICON_RESOURCE_FILE)

    shared = sorted((SOURCE_DIR / "Shared").glob("*.swift"))
    compiler_options = [
        "-sdk",
        sdk,
        "-target",
        f"{platform.machine()}-apple-macos{MINIMUM_MACOS}",
        "-module-cache-path",
        module_cache,
    ]
    compilation_commands = {}
    for folder, name, bundle, identifier in [
        ("Widget", "WebStatsWidget", extension, BUNDLE_ID + ".widget"),
        ("App", "WebStats", app, BUNDLE_ID),
    ]:
        contents = bundle / "Contents"
        executable_dir = contents / "MacOS"
        executable_dir.mkdir(parents=True, exist_ok=True)
        info = plistlib.loads((SOURCE_DIR / folder / "Info.plist").read_bytes())
        info.update(
            CFBundleExecutable=name,
            CFBundleIdentifier=identifier,
            CFBundleName=name,
            CFBundleShortVersionString="1.0",
            CFBundleVersion=build_version,
            LSMinimumSystemVersion=MINIMUM_MACOS,
            CFBundleSupportedPlatforms=["MacOSX"],
            WebStatsConfigurationDirectory=str(CONFIGURATION_DIRECTORY),
            WebStatsCacheDirectory=str(CACHE_DIRECTORY),
        )

        (contents / "Info.plist").write_bytes(plistlib.dumps(info))
        if folder == "Widget":
            resources = contents / "Resources"
            resources.mkdir(parents=True, exist_ok=True)
            shutil.copy2(
                app_resources / ICON_RESOURCE_FILE, resources / ICON_RESOURCE_FILE
            )
        sources = shared + sorted((SOURCE_DIR / folder).glob("*.swift"))
        # WidgetKit extensions start through Foundation's XPC entry point, not Swift main.
        extension_options = (
            ["-application-extension", "-Xlinker", "-e", "-Xlinker", "_NSExtensionMain"]
            if folder == "Widget"
            else []
        )
        command = [
            str(argument)
            for argument in [
                "swiftc",
                *compiler_options,
                *extension_options,
                *sources,
                "-o",
                executable_dir / name,
            ]
        ]
        # Shared files use the app context; widget-only files retain extension flags.
        for source in sources:
            compilation_commands[str(source)] = {
                "directory": str(NATIVE_DIR),
                "file": str(source),
                "arguments": command,
            }
        print(f"Compiling {name}…", flush=True)
        run(*command)
        run(
            "codesign",
            "--force",
            "--sign",
            args.sign,
            "--entitlements",
            SOURCE_DIR / folder / f"{name}.entitlements",
            bundle,
        )
    run("codesign", "--verify", "--deep", "--strict", app)
    (NATIVE_DIR / "compile_commands.json").write_text(
        json.dumps(list(compilation_commands.values()), indent=2) + "\n"
    )
    # Replacing the bundle gives macOS a new directory identity and modification
    # time. Overwriting its contents left IconServices returning a cached placeholder.
    previous_app = build_dir / "WebStats.previous"
    shutil.rmtree(previous_app, ignore_errors=True)
    if installed_app.exists():
        installed_app.rename(previous_app)
    try:
        app.rename(installed_app)
    except OSError:
        if previous_app.exists():
            previous_app.rename(installed_app)
        raise
    staging_dir.rmdir()
    print(f"Built and locally signed: {installed_app}")
    print(f"Settings: {CONFIGURATION_DIRECTORY / 'settings.plist'}")
    print("Open the app, then add Web Stats from the desktop's Edit Widgets menu.")
    if args.sign == "-":
        print("The app is ad hoc signed.")


if __name__ == "__main__":
    main()
