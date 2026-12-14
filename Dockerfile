# Runtime image: the node's toolchains (toolchains.sh) at the node's paths, without agents or
# configuration, for running project processes in Pods on the node as any uid with a writable HOME.
FROM docker.io/library/ubuntu:26.04@sha256:a8417def3fc37c2d8cf513fe69ef871d415a45a27847779fae461c5047710edd

SHELL ["/bin/bash", "-o", "pipefail", "-c"]

LABEL org.opencontainers.image.source="https://github.com/kim-tae-kyung/code-devcontainer"
LABEL org.opencontainers.image.description="Toolchains of the code-devcontainer node installer"

ENV PATH=/opt/node/bin:/usr/local/go/bin:${PATH}

COPY --chmod=0755 toolchains.sh /tmp/toolchains.sh
# Smoke test as an arbitrary uid: the toolchains, and an environment from the installed interpreter.
RUN /tmp/toolchains.sh && \
  python="$(sed -n 's/^PYTHON_VERSION=//p' /tmp/toolchains.sh)" && \
  rm /tmp/toolchains.sh && \
  apt-get clean && \
  rm -rf /var/lib/apt/lists/* && \
  install -d -o 4321 -g 4321 /tmp/smoke && \
  setpriv --reuid=4321 --regid=4321 --clear-groups env HOME=/tmp/smoke bash -euo pipefail -c ' \
    node --version && yarn --version && go version && uv --version && watchfiles --version && \
    "python$1" --version && \
    uv venv --no-managed-python --no-python-downloads --python "$1" "$HOME/venv" && \
    readlink "$HOME/venv/bin/python" | grep -q "^/opt/python/cpython-$1-" && \
    "$HOME/venv/bin/python" -c "import ssl, sqlite3"' _ "${python}" && \
  rm -rf /tmp/smoke

CMD ["bash"]
