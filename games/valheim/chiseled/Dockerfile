FROM scratch AS official-body
FROM game-source AS game
ARG VALHEIM_BODY_SOURCE=wrapper
ARG VALHEIM_BODY_SHA256
ARG VALHEIM_STEAM_BUILD_ID=26266951
USER 0
RUN --network=none --mount=from=official-body,target=/official-body,readonly set -eu; \
    files='UnityPlayer.so libdecor-0.so.0 libdecor-cairo.so libsteamwebrtc.so linux64 steam_appid.txt steamclient.so valheim_server.x86_64 valheim_server_Data'; \
    metadata=steamapps/appmanifest_896660.acf; \
    mkdir -p /out/game; \
    case "$VALHEIM_BODY_SOURCE" in \
        steam) cd /official-body/server; cp -a $files /out/game/ ;; \
        wrapper) \
            cd /opt/valheim/dl/server; \
            test "$(awk -F '"' '$2=="buildid" {print $4}' "$metadata")" = "$VALHEIM_STEAM_BUILD_ID"; \
            cp -a $files /out/game/ ;; \
        archive) \
            body=/official-body/startup-cache.tar.gz; \
            printf '%s  %s\n' "$VALHEIM_BODY_SHA256" "$body" | sha256sum -c -; \
            set -- "./dl/server/$metadata"; \
            for file in $files; do set -- "$@" "./dl/server/$file"; done; \
            tar -xzf "$body" --no-same-owner --strip-components=3 -C /out/game "$@"; \
            test "$(awk -F '"' '$2=="buildid" {print $4}' "/out/game/$metadata")" = "$VALHEIM_STEAM_BUILD_ID"; \
            rm "/out/game/$metadata"; \
            rmdir /out/game/steamapps; \
            chown -R 1000:1000 /out/game ;; \
        *) exit 1 ;; \
    esac

RUN mkdir /out/config \
    && printf 'root:x:0:0:root:/root:/nonexistent\nvalheim:x:1000:1000:Valheim:/tmp:/nonexistent\n' > /out/passwd \
    && printf 'root:x:0:\nvalheim:x:1000:\n' > /out/group

FROM scratch
ARG VALHEIM_STEAM_BUILD_ID=26266951
COPY --from=chiseled-root / /
COPY --from=game /out/game/ /opt/valheim/
COPY --from=game /out/passwd /out/group /etc/
COPY --from=game --chown=1000:1000 /out/config/ /config/
ENV HOME=/tmp LANG=C.UTF-8 LD_LIBRARY_PATH=/opt/valheim/linux64 SteamAppId=892970 SSL_CERT_FILE=/etc/ssl/certs/ca-certificates.crt
LABEL io.github.hikarin522.game-server-containers.valheim.chiseled-steam-build=$VALHEIM_STEAM_BUILD_ID io.github.hikarin522.game-server-containers.direct-entrypoint="1"
WORKDIR /opt/valheim
USER 1000:1000
# PlayFab が読み込む共有ライブラリを最終 rootfs で解決できることを確かめる。
RUN ["/lib64/ld-linux-x86-64.so.2", "--list", "/opt/valheim/valheim_server_Data/Plugins/libparty.so"]
EXPOSE 2456-2458/udp
STOPSIGNAL SIGINT
ENTRYPOINT ["/opt/valheim/valheim_server.x86_64"]
