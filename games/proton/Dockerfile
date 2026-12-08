# syntax=docker/dockerfile:1
FROM ubuntu:24.04@sha256:2198e4c65076e9cb0b3d695219df667c0e3b0072da64ca3c2648aca17dcecaf5 AS unpack
RUN apt-get update && apt-get install -y --no-install-recommends unzip tini \
    && rm -rf /var/lib/apt/lists/*
ADD --checksum=sha256:659f8d71f2f78659340120b20c1c5a1464aa138939332a1376dea22f6d2dc2e4 https://github.com/GloriousEggroll/proton-ge-custom/releases/download/GE-Proton11-6/GE-Proton11-6-x86_64.tar.gz /tmp/proton.tar.gz
# Valve の steam_cmd_linux マニフェストの steamcmd_bins_linux から 64 bit クライアントだけを取り出す。
ADD --checksum=sha256:6cb6060f62f814a5563660801929a09dea3cf7226a14d37bb5f0b0db5c0fcde6 https://client-update.akamai.steamstatic.com/steamcmd_bins_linux.zip.ed9c2655f954d655401f7a7ed3f31189bee922f1 /tmp/steamcmd-bins.zip
RUN --network=none mkdir -p /opt/proton /opt/steam-client \
    && tar -xzf /tmp/proton.tar.gz -C /opt/proton --strip-components=1 \
    && grep -Eq ' GE-Proton11-6$' /opt/proton/version \
    && unzip -p /tmp/steamcmd-bins.zip linux64/steamclient.so > /opt/steam-client/steamclient.so \
    && printf '%s  %s\n' ee248ff5c2ee56461cb7b40344fcbb184c0f2bc6e2a458b6bea2571d29840f8e /opt/steam-client/steamclient.so | sha256sum --check -

FROM scratch
COPY --from=unpack /opt/proton/ /opt/proton/
COPY --from=unpack /opt/steam-client/ /opt/steam-client/
COPY --from=unpack /usr/bin/tini-static /usr/bin/tini-static
COPY --from=unpack /usr/share/doc/tini/ /usr/share/doc/tini/
