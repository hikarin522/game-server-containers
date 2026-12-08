FROM ubuntu:24.04@sha256:2198e4c65076e9cb0b3d695219df667c0e3b0072da64ca3c2648aca17dcecaf5 AS builder
ARG TARGETARCH
ARG CHISEL_SLICES

# Canonical の配布物と Noble のスライス定義を固定する。
ADD --checksum=sha256:caa1f84ef144c3311d95ee464c1b72dd237e99055a8c58b791a5591abd42d9a1 https://github.com/canonical/chisel/releases/download/v1.5.1/chisel_v1.5.1_linux_amd64.tar.gz /tmp/chisel-amd64.tar.gz
ADD --checksum=sha256:081cd2fb438f735cc79a0e6310ffe43f3a06abb312027a7e4b59afa7a2399769 https://github.com/canonical/chisel/releases/download/v1.5.1/chisel_v1.5.1_linux_arm64.tar.gz /tmp/chisel-arm64.tar.gz
ADD --checksum=sha256:ed343b5bdbbd27e8f68a3ce9bf77a3e35aa01f9cff738833c27cfebb59acd5c8 https://codeload.github.com/canonical/chisel-releases/tar.gz/23bf48f85a7f92a5ce58308cea0ca2aebc092eb1 /tmp/chisel-release.tar.gz
COPY slices/ /tmp/chisel-slices/

RUN mkdir -p /tmp/chisel /tmp/release /rootfs \
    && tar -xzf "/tmp/chisel-${TARGETARCH}.tar.gz" -C /tmp/chisel \
    && tar -xzf /tmp/chisel-release.tar.gz --strip-components=1 -C /tmp/release \
    && cp /tmp/chisel-slices/*.yaml /tmp/release/slices/ \
    && /tmp/chisel/chisel cut --release /tmp/release --arch "$TARGETARCH" --root /rootfs \
        base-files_base base-files_release-info base-files_chisel $CHISEL_SLICES \
    && chmod 1777 /rootfs/tmp \
    && test -s /rootfs/var/lib/chisel/manifest.wall \
    && test ! -e /rootfs/bin/sh

FROM scratch
COPY --from=builder /rootfs/ /
LABEL io.github.hikarin522.game-server-containers.chisel.version="v1.5.1" \
      io.github.hikarin522.game-server-containers.chisel.release="23bf48f85a7f92a5ce58308cea0ca2aebc092eb1"
