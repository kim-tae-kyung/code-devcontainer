#!/bin/bash
# Language toolchains shared by the node installer and the runtime image, in system paths that any
# user can run: Node.js with Yarn Classic (/opt/node), Go (/usr/local/go), uv, CPython
# (/opt/python) and watchfiles (/usr/local/bin), and the OS packages they build with. Run as root
# on Rocky Linux 9/10 or Ubuntu 24.04/26.04; rerun to update.
set -euo pipefail

if [ "$(id -u)" != 0 ]; then echo "run as root" >&2; exit 1; fi

NODE_MAJOR=26
PYTHON_VERSION=3.14

. /etc/os-release
case "$ID $VERSION_ID" in
  "rocky 9."* | "rocky 10."*) OS=rocky ;;
  "ubuntu 24.04" | "ubuntu 26.04") OS=ubuntu ;;
  *) echo "unsupported OS: $PRETTY_NAME" >&2; exit 1 ;;
esac
case "$(uname -m)" in
  x86_64) NODE_ARCH=x64 GO_ARCH=amd64 ;;
  aarch64) NODE_ARCH=arm64 GO_ARCH=arm64 ;;
  *) echo "unsupported architecture: $(uname -m)" >&2; exit 1 ;;
esac

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export PATH="/opt/node/bin:/usr/local/go/bin:/usr/local/bin:$PATH" UV_PYTHON_INSTALL_DIR=/opt/python \
  UV_NO_CACHE=1 npm_config_cache="$tmp/npm"

# Rocky keeps curl-minimal, which conflicts with the curl package.
if [ "$OS" = rocky ]; then
  dnf install -y ca-certificates git jq tar xz make gcc gcc-c++ python3 libatomic
else
  apt-get update
  DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
    ca-certificates curl git jq tar xz-utils build-essential python3 libatomic1
fi

# Node.js: the latest release of NODE_MAJOR, checked against the release's SHASUMS256.txt.
node_url="https://nodejs.org/dist/latest-v${NODE_MAJOR}.x"
node_sum="$(curl -fsSL "$node_url/SHASUMS256.txt" | grep -E " node-v[0-9.]+-linux-${NODE_ARCH}\.tar\.xz$")"
node_file="${node_sum##* }"
node_version="${node_file#node-}"
node_version="${node_version%%-linux-*}"
if [ "$(/opt/node/bin/node --version 2>/dev/null)" != "$node_version" ]; then
  curl -fsSL "$node_url/$node_file" -o "$tmp/$node_file"
  (cd "$tmp" && sha256sum --check --quiet <<<"$node_sum")
  rm -rf /opt/node
  install -d /opt/node
  tar --no-same-owner -xJf "$tmp/$node_file" -C /opt/node --strip-components=1
fi
npm install -g --prefix /opt/node yarn@1

# Go: the latest stable release, checked against go.dev's published digest.
go_file="$(curl -fsSL 'https://go.dev/dl/?mode=json' | jq -ce --arg arch "$GO_ARCH" \
  '.[0] as $r | $r.files[] | select(.os == "linux" and .arch == $arch and .kind == "archive")
    | {version: $r.version, filename, sha256}')"
go_version="$(jq -r .version <<<"$go_file")"
# GOTOOLCHAIN=local reports the installed release, not one a go.mod in the working directory selects.
if [ "$(GOTOOLCHAIN=local /usr/local/go/bin/go env GOVERSION 2>/dev/null)" != "$go_version" ]; then
  curl -fsSL "https://go.dev/dl/$(jq -r .filename <<<"$go_file")" -o "$tmp/go.tar.gz"
  echo "$(jq -r .sha256 <<<"$go_file")  $tmp/go.tar.gz" | sha256sum --check --quiet
  rm -rf /usr/local/go
  tar --no-same-owner -xzf "$tmp/go.tar.gz" -C /usr/local
fi

curl -fsSL https://astral.sh/uv/install.sh | env UV_UNMANAGED_INSTALL=/usr/local/bin sh
# --upgrade moves to the latest patch release. Environments made from /usr/local/bin/python3.14 follow
# it through the minor-version link (/opt/python/cpython-3.14-*), so older patch releases go.
UV_PYTHON_BIN_DIR=/usr/local/bin uv python install --upgrade "$PYTHON_VERSION"
uv python list --only-installed --managed-python --output-format json "$PYTHON_VERSION" |
  jq -r 'unique_by(.key) | sort_by(.version_parts | [.major, .minor, .patch]) | .[:-1][].key' |
  xargs -r uv python uninstall
UV_TOOL_DIR=/opt/uv-tools UV_TOOL_BIN_DIR=/usr/local/bin uv tool install --upgrade watchfiles
