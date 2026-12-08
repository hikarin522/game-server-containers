FROM docker.io/steamcmd/steamcmd@sha256:e7f95fe54ba300d6495f3dcadbe2f5f47f420afb878422d4dd965194c44aed92
ARG STEAM_APP_ID
ARG GAME_PLATFORM
ARG REQUIRED_FILE

# Compose の各ゲームから、公開ブランチの本体だけを /server 経由で取り込む。
RUN set -eu; \
    [[ "$STEAM_APP_ID" =~ ^[0-9]+$ ]]; \
    [[ "$GAME_PLATFORM" = linux || "$GAME_PLATFORM" = windows ]]; \
    test -n "$REQUIRED_FILE"; \
    mkdir -p /server; \
    /usr/bin/steamcmd +@sSteamCmdForcePlatformType "$GAME_PLATFORM" \
        +force_install_dir /server +login anonymous +app_info_update 1 +app_info_print "$STEAM_APP_ID" \
        +app_update "$STEAM_APP_ID" validate +quit; \
    test -s "/server/$REQUIRED_FILE"; \
    manifest="/server/steamapps/appmanifest_${STEAM_APP_ID}.acf"; \
    test "$(awk -F '"' '$2 == "appid" { print $4 }' "$manifest")" = "$STEAM_APP_ID"; \
    [[ "$(awk -F '"' '$2 == "buildid" { print $4 }' "$manifest")" =~ ^[0-9]+$ ]]
