ARG SOURCE_IMAGE=docker.io/library/ubuntu:24.04@sha256:2198e4c65076e9cb0b3d695219df667c0e3b0072da64ca3c2648aca17dcecaf5
ARG JAVA21_SOURCE=scratch
ARG JAVA25_SOURCE=scratch
ARG RUNTIME=base
ARG TARGETARCH

FROM ${JAVA21_SOURCE} AS java21
FROM ${JAVA25_SOURCE} AS java25
FROM ${SOURCE_IMAGE} AS base

FROM scratch AS binaries-amd64
ADD --checksum=sha256:715a9fa3dcc3df598f8331ef4325005e90bc3bee606f38ba4a6f6697818c30ca https://github.com/itzg/rcon-cli/releases/download/1.10.0/rcon-cli_1.10.0_linux_amd64.tar.gz /rcon-cli.tar.gz
ADD --checksum=sha256:828c8b9cda05923a8fef276767a2b899c572283458e0010b59853ecc496a0846 https://github.com/itzg/mc-server-runner/releases/download/1.18.0/mc-server-runner_1.18.0_linux_amd64.tar.gz /mc-server-runner.tar.gz

FROM scratch AS binaries-arm64
ADD --checksum=sha256:7005f21fc2a0ca05247ec7851fdaa17ad1442d5188e5d5b8cd5aaf7e545b9591 https://github.com/itzg/rcon-cli/releases/download/1.10.0/rcon-cli_1.10.0_linux_arm64.tar.gz /rcon-cli.tar.gz
ADD --checksum=sha256:0f3f3261cb918fb038cba50654d8f71048dfc20b25da9b2733dd638a00306a14 https://github.com/itzg/mc-server-runner/releases/download/1.18.0/mc-server-runner_1.18.0_linux_arm64.tar.gz /mc-server-runner.tar.gz

FROM binaries-${TARGETARCH} AS binaries

FROM ${RUNTIME}
USER 0
RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates curl jq unzip \
    && rm -rf /var/lib/apt/lists/*
RUN --network=none --mount=from=binaries,target=/archives,readonly \
    set -eu; for tool in rcon-cli mc-server-runner; do \
        mkdir -p "/usr/share/doc/$tool"; \
        tar -xzf "/archives/$tool.tar.gz" -C /usr/local/bin "$tool"; \
        tar -xzf "/archives/$tool.tar.gz" -C "/usr/share/doc/$tool" LICENSE; \
    done
COPY --chmod=0755 tools/steamcmd/pack-game-body.sh /usr/local/bin/pack-game-body
