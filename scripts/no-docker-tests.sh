#!/usr/bin/env bash
set -euo pipefail

root_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
codex="$root_dir/codex-container"
export CODEX_CONFIG="/tmp/codex-config-nodocker"

if ! "$codex" --help >/dev/null; then
    echo "--help failed" >&2
    exit 1
fi

help_output="$($codex --help)"
grep -F -q "prune-images" <<<"$help_output"
grep -F -q -- "--allow-docker" <<<"$help_output"
grep -F -q -- "--dry-run" <<<"$help_output"

if ! "$codex" --version >/dev/null; then
    echo "--version failed" >&2
    exit 1
fi

if [ ! -s "$root_dir/completions/codex-container.bash" ]; then
    echo "Missing or empty bash completion" >&2
    exit 1
fi
if [ ! -s "$root_dir/completions/_codex-container" ]; then
    echo "Missing or empty zsh completion" >&2
    exit 1
fi

for target in install-user uninstall-user install uninstall install-symlink prune-images ci-local; do
    if ! grep -q "^${target}:" "$root_dir/Makefile"; then
        echo "Missing Makefile target: $target" >&2
        exit 1
    fi
done
if ! grep -q "^install-user-copy:" "$root_dir/Makefile"; then
    echo "Missing Makefile target: install-user-copy" >&2
    exit 1
fi

workspace="$(mktemp -d /tmp/codex-nodocker.XXXXXX)"
temp_home="$(mktemp -d /tmp/codex-home.XXXXXX)"
temp_bin="$temp_home/.local/bin"
repo_version="$(cat "$root_dir/VERSION")"
trap 'rm -rf "$workspace" "$temp_home"' EXIT

dry_output="$($codex --dry-run -w "$workspace" start)"
grep -q "DRY RUN: docker run" <<<"$dry_output"
grep -q "$workspace:/workspace" <<<"$dry_output"

dry_exec="$($codex --dry-run --name nodocker exec -- ls)"
grep -q "DRY RUN: docker exec" <<<"$dry_exec"

HOME="$temp_home" PATH="$temp_bin:$PATH" make -s install-user
version_output="$(HOME="$temp_home" PATH="$temp_bin:$PATH" codex-container --version)"
grep -F -q "$repo_version" <<<"$version_output"
HOME="$temp_home" PATH="$temp_bin:$PATH" make -s uninstall-user
if HOME="$temp_home" PATH="$temp_bin" command -v codex-container >/dev/null 2>&1; then
    echo "install-user uninstall failed" >&2
    exit 1
fi

HOME="$temp_home" PATH="$temp_bin:$PATH" make -s install-user-copy
version_output="$(HOME="$temp_home" PATH="$temp_bin:$PATH" codex-container --version)"
grep -F -q "$repo_version" <<<"$version_output"
HOME="$temp_home" PATH="$temp_bin:$PATH" make -s uninstall-user

echo "No-docker tests passed"
