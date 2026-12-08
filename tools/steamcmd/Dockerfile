FROM docker.io/steamcmd/steamcmd@sha256:e7f95fe54ba300d6495f3dcadbe2f5f47f420afb878422d4dd965194c44aed92
ARG STEAM_APP_ID
ARG GAME_PLATFORM
ARG REQUIRED_FILE
COPY install.sh /tmp/install.sh

# Compose の各ゲームから、公開ブランチの本体だけを /server 経由で取り込む。
RUN set -eu; \
    [[ "$STEAM_APP_ID" =~ ^[0-9]+$ ]]; \
    [[ "$GAME_PLATFORM" = linux || "$GAME_PLATFORM" = windows ]]; \
    test -n "$REQUIRED_FILE"; \
    /bin/bash /tmp/install.sh /usr/bin/steamcmd /server "$GAME_PLATFORM" "$STEAM_APP_ID" "$REQUIRED_FILE"
