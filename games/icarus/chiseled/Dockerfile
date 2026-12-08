FROM mcr.microsoft.com/dotnet/sdk:11.0.100-azurelinux3.0-aot@sha256:0bee7a94ec94a7c7114d1e549aba5f59b80610a7abfa4bbd92252c12b36850ab AS sdk
WORKDIR /src
COPY global.json nuget.config Directory.Build.props Directory.Packages.props ./

FROM sdk AS launcher
COPY tools/ProtonLauncher/ProtonLauncher.csproj tools/ProtonLauncher/
RUN dotnet restore tools/ProtonLauncher/ProtonLauncher.csproj --runtime linux-x64 -p:PublishAot=true
COPY tools/ProtonLauncher/*.cs tools/ProtonLauncher/
RUN dotnet publish tools/ProtonLauncher/ProtonLauncher.csproj --configuration Release \
    --runtime linux-x64 -p:PublishAot=true --no-restore --output /out

FROM ubuntu:24.04@sha256:2198e4c65076e9cb0b3d695219df667c0e3b0072da64ca3c2648aca17dcecaf5 AS payload
USER 0
ARG BODY_SHA256
ARG BODY_SOURCE=archive
ARG STEAM_BUILD_ID
# 起動時の再取得を避けるため、取得・照合済みの Steam 本体だけを固定イメージに収める。
RUN --network=none --mount=from=game-body,target=/official-body,readonly set -eu; \
    mkdir -p /game-runtime /empty-data /runtime-identity /icarus-data/Saved/Config/WindowsServer /icarus-data/Saved/PlayerData/DedicatedServer/Prospects; \
    case "$BODY_SOURCE" in \
        steam) cp -a /official-body/server/. /game-runtime/ ;; \
        archive) \
            printf '%s  %s\n' "$BODY_SHA256" /official-body/startup-cache.tar.gz | sha256sum --check -; \
            tar -xzf /official-body/startup-cache.tar.gz -C /game-runtime; \
            test -n "$STEAM_BUILD_ID"; \
            test "$(awk -F '"' '$2 == "buildid" { print $4 }' /game-runtime/steamapps/appmanifest_2089300.acf)" = "$STEAM_BUILD_ID" ;; \
        *) exit 1 ;; \
    esac; \
    test -f /game-runtime/Icarus/Binaries/Win64/IcarusServer-Win64-Shipping.exe \
    && test ! -e /game-runtime/Icarus/Saved \
    && rm -rf /game-runtime/steamapps \
    && printf 'steam:x:1000:1000:Steam:/data/steam/home:/usr/sbin/nologin\n' > /runtime-identity/passwd \
    && printf 'steam:x:1000:\n' > /runtime-identity/group \
    && ln -s /tmp/icarus-machine-id /runtime-identity/machine-id

FROM scratch AS game
ARG STEAM_BUILD_ID
ARG SOURCE_VERSION=steam:public:${STEAM_BUILD_ID}
COPY --from=chiseled-root / /
COPY --from=xvfb-source /out/ /
COPY --link --from=proton-source /opt/wine-stable/ /opt/wine-stable/
COPY --from=proton-source /usr/share/doc/wine-stable/ /usr/share/doc/wine-stable/
COPY --from=proton-source /usr/share/doc/wine-stable-amd64/ /usr/share/doc/wine-stable-amd64/
COPY --link --from=payload /game-runtime/ /opt/icarus-server/
COPY --link --from=proton-source /opt/steam-client/steamclient.so /opt/steam-client/steamclient.so
COPY --from=payload --chown=1000:1000 /empty-data/ /data/
COPY --from=payload /runtime-identity/ /etc/
COPY --from=payload --chown=1000:1000 /icarus-data/ /run/icarus/
COPY --from=proton-source /usr/bin/tini-static /usr/bin/tini
COPY --from=proton-source /usr/share/doc/tini/ /usr/share/doc/tini/
COPY THIRD-PARTY-NOTICES.txt /usr/share/doc/proton-launcher/THIRD-PARTY-NOTICES.txt
COPY --from=launcher /out/ProtonLauncher /usr/local/bin/icarus-launch
COPY games/icarus/chiseled/launcher.json /opt/proton-launcher/launcher.json
WORKDIR /opt/icarus-server
# SteamCMD の配布 App ID は 2089300。Steam Game Server API の実行 App ID は 1149460。
# 専用サーバーはネイティブの Windows 実行ファイル。初回の Mono / Gecko インストール画面を開かない。
ENV WINEDLLOVERRIDES="mscoree,mshtml=" \
    HOME=/data/steam/home \
    USER=steam \
    STEAM_COMPAT_CLIENT_INSTALL_PATH=/data/steam \
    STEAM_COMPAT_DATA_PATH=/data/proton \
    SteamAppId=1149460 \
    SteamGameId=1149460 \
    SSL_CERT_FILE=/etc/ssl/certs/ca-certificates.crt
LABEL io.github.hikarin522.game-server-containers.direct-entrypoint="1" \
      io.github.hikarin522.game-server-containers.source-version="$SOURCE_VERSION"
USER 1000:1000
STOPSIGNAL SIGTERM
ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/bin/icarus-launch"]
