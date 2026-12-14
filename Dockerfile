# Runtime image: the node's toolchains (toolchains.sh) without agents or configuration, for running
# project processes in containers on the node.
FROM docker.io/library/ubuntu:26.04@sha256:a8417def3fc37c2d8cf513fe69ef871d415a45a27847779fae461c5047710edd

SHELL ["/bin/bash", "-o", "pipefail", "-c"]

LABEL org.opencontainers.image.source="https://github.com/kim-tae-kyung/code-devcontainer"
LABEL org.opencontainers.image.description="Toolchains of the code-devcontainer node installer"

# The base image's uid 1000 user runs the toolchains; rootless Podman maps the host user onto it
# with --userns keep-id:uid=1000,gid=1000.
RUN apt-get update && \
  apt-get install -y --no-install-recommends sudo && \
  echo 'ubuntu ALL=(ALL) NOPASSWD:ALL' > /etc/sudoers.d/ubuntu && \
  chmod 0440 /etc/sudoers.d/ubuntu && \
  rm -rf /var/lib/apt/lists/*

USER ubuntu
ENV HOME=/home/ubuntu
ENV PATH=/opt/node/bin:/usr/local/go/bin:${HOME}/go/bin:${HOME}/.cargo/bin:${HOME}/.local/bin:${PATH}
WORKDIR ${HOME}

COPY --chmod=0755 toolchains.sh /tmp/toolchains.sh
# Smoke test: the toolchains, and project environments from the installed interpreter alone.
RUN /tmp/toolchains.sh && \
  python="$(sed -n 's/^PYTHON_VERSION=//p' /tmp/toolchains.sh)" && \
  node --version && yarn --version && test "$(npm prefix -g)" = "${HOME}/.local" && \
  go version && rustup show active-toolchain && cargo --version && uv --version && \
  "python${python}" --version && \
  uv venv --python "${python}" --no-python-downloads /tmp/venv && rm -rf /tmp/venv && \
  sudo rm /tmp/toolchains.sh && \
  sudo apt-get clean && \
  sudo rm -rf /var/lib/apt/lists/* && \
  rm -rf "${HOME}/.npm" "${HOME}/.cache"

CMD ["bash"]
