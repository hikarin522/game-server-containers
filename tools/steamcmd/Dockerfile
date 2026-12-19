# syntax=docker/dockerfile:1
FROM ubuntu:24.04@sha256:2198e4c65076e9cb0b3d695219df667c0e3b0072da64ca3c2648aca17dcecaf5 AS steamcmd
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates lib32gcc-s1 \
    && rm -rf /var/lib/apt/lists/*
ADD --checksum=sha256:cebf0046bfd08cf45da6bc094ae47aa39ebf4155e5ede41373b579b8f1071e7c https://steamcdn-a.akamaihd.net/client/installer/steamcmd_linux.tar.gz /tmp/steamcmd.tar.gz
RUN mkdir /opt/steamcmd && tar -xzf /tmp/steamcmd.tar.gz -C /opt/steamcmd \
    && rm /tmp/steamcmd.tar.gz \
    && printf '%s\n' '#!/bin/sh' 'exec /opt/steamcmd/steamcmd.sh "$@"' > /usr/local/bin/steamcmd \
    && chmod +x /usr/local/bin/steamcmd
# 初回のクライアント更新を共通段で済ませ、各ゲームの取得・版検知で再利用する。
RUN steamcmd +quit && test -s /opt/steamcmd/linux64/steamclient.so
COPY --chmod=0755 install.sh /usr/local/bin/install-game
COPY --chmod=0755 pack-game-body.sh /usr/local/bin/pack-game-body

FROM steamcmd AS server
ARG STEAM_APP_ID
ARG GAME_PLATFORM
ARG REQUIRED_FILE
RUN install-game /usr/local/bin/steamcmd /server "$GAME_PLATFORM" "$STEAM_APP_ID" "$REQUIRED_FILE"
