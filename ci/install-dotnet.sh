#!/bin/bash
# Installs a pinned .NET SDK and workload set into $HOME/.dotnet without sudo.
# Usage: ci/install-dotnet.sh <sdk-version> <workload-set-version> [workload-id]
set -euo pipefail

sdk_version="${1:?missing .NET SDK version, e.g. 11.0.101}"
workload_version="${2:?missing workload set version, e.g. 11.0.101.1}"
workload_id="${3:-maui}"
install_dir="${DOTNET_INSTALL_DIR:-$HOME/.dotnet}"

script_file="$(mktemp /tmp/dotnet-install.XXXXXX.sh)"
trap 'rm -f "$script_file"' EXIT

curl -sSL https://dot.net/v1/dotnet-install.sh -o "$script_file"
bash "$script_file" --version "$sdk_version" --install-dir "$install_dir"

export DOTNET_ROOT="$install_dir"
export PATH="$install_dir:$install_dir/tools:$PATH"

dotnet --version
dotnet workload install "$workload_id" --version "$workload_version"
dotnet workload --info

if [ -n "${GITHUB_ENV:-}" ]; then
  printf 'DOTNET_ROOT=%s\n' "$install_dir" >> "$GITHUB_ENV"
fi
if [ -n "${GITHUB_PATH:-}" ]; then
  printf '%s\n%s/tools\n' "$install_dir" "$install_dir" >> "$GITHUB_PATH"
fi
