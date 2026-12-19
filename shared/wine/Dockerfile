# syntax=docker/dockerfile:1
FROM ubuntu:24.04@sha256:2198e4c65076e9cb0b3d695219df667c0e3b0072da64ca3c2648aca17dcecaf5 AS unpack
RUN apt-get update && apt-get install -y --no-install-recommends unzip tini \
    && rm -rf /var/lib/apt/lists/*
# WineHQ が Ubuntu 24.04 向けに配布する 64 bit Wine を両タイトルで共有する。
ADD --checksum=sha256:04e7b4b995262c734019099d93277d8f219f7d180ebb65b5ccb3df7f97be1078 https://dl.winehq.org/wine-builds/ubuntu/pool/main/w/wine/wine-stable_11.0.0.0~noble-1_amd64.deb /tmp/wine.deb
ADD --checksum=sha256:6cb835e2171b5572b17f1c06729735c2c7e40178239d7fa6c29ef14bd9b40d16 https://dl.winehq.org/wine-builds/ubuntu/pool/main/w/wine/wine-stable-amd64_11.0.0.0~noble-1_amd64.deb /tmp/wine-amd64.deb
# Valve の steam_cmd_linux マニフェストの steamcmd_bins_linux から 64 bit クライアントだけを取り出す。
ADD --checksum=sha256:6cb6060f62f814a5563660801929a09dea3cf7226a14d37bb5f0b0db5c0fcde6 https://client-update.akamai.steamstatic.com/steamcmd_bins_linux.zip.ed9c2655f954d655401f7a7ed3f31189bee922f1 /tmp/steamcmd-bins.zip
RUN --network=none mkdir -p /opt/steam-client \
    && dpkg-deb -x /tmp/wine.deb / \
    && dpkg-deb -x /tmp/wine-amd64.deb / \
    && unzip -p /tmp/steamcmd-bins.zip linux64/steamclient.so > /opt/steam-client/steamclient.so \
    && printf '%s  %s\n' ee248ff5c2ee56461cb7b40344fcbb184c0f2bc6e2a458b6bea2571d29840f8e /opt/steam-client/steamclient.so | sha256sum --check -

FROM scratch
COPY --from=unpack /opt/wine-stable/ /opt/wine-stable/
COPY --from=unpack /usr/share/doc/wine-stable/ /usr/share/doc/wine-stable/
COPY --from=unpack /usr/share/doc/wine-stable-amd64/ /usr/share/doc/wine-stable-amd64/
COPY --from=unpack /opt/steam-client/ /opt/steam-client/
COPY --from=unpack /usr/bin/tini-static /usr/bin/tini-static
COPY --from=unpack /usr/share/doc/tini/ /usr/share/doc/tini/
