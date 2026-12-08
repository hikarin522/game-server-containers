# syntax=docker/dockerfile:1
FROM scratch AS official-body

FROM ubuntu:24.04@sha256:2198e4c65076e9cb0b3d695219df667c0e3b0072da64ca3c2648aca17dcecaf5 AS engine-layout
ARG PALWORLD_BODY_SOURCE=archive
ARG PALWORLD_BODY_SHA256
USER 0
# Steam の Linux 起動スクリプトが行う steamclient の配置をビルド時に行う。
# Saved の所有者はマウント元で 1000:1000 にそろえる。
RUN --mount=from=official-body,target=/official-body,readonly set -eu; \
    case "$PALWORLD_BODY_SOURCE" in \
        steam) mkdir -p /palworld; cp -a /official-body/server/Engine /official-body/server/Pal /official-body/server/linux64 /palworld/ ;; \
        archive) \
            body=/official-body/startup-cache.tar.gz; \
            printf '%s  %s\n' "$PALWORLD_BODY_SHA256" "$body" | sha256sum -c -; \
            test ! -e /palworld/Pal; test ! -e /palworld/Engine; test ! -e /palworld/linux64; \
            mkdir -p /palworld; \
            tar -xzf "$body" --no-same-owner -C /palworld ./Engine ./Pal ./linux64 ;; \
        *) exit 1 ;; \
    esac; \
    test -x /palworld/Pal/Binaries/Linux/PalServer-Linux-Shipping \
    && test -f /palworld/linux64/steamclient.so \
    && test ! -e /palworld/Pal/Saved \
    && install -d -o 1000 -g 1000 /palworld/Pal/Saved /palworld/Pal/Saved/Config /palworld/Pal/Saved/Config/LinuxServer /palworld-home/.steam/sdk64 \
    && install -o 1000 -g 1000 -m 0660 /dev/null /palworld/Pal/Saved/Config/LinuxServer/PalWorldSettings.ini \
    && ln -sf ../../../linux64/steamclient.so /palworld/Pal/Binaries/Linux/steamclient.so \
    && ln -s /palworld/linux64/steamclient.so /palworld-home/.steam/sdk64/steamclient.so

FROM scratch AS base
COPY --from=chiseled-root / /
USER 1000:1000

FROM base AS game
COPY --from=engine-layout /palworld/Engine/ /palworld/Engine/
COPY --from=engine-layout /palworld/Pal/ /palworld/Pal/
COPY --from=engine-layout /palworld/linux64/ /palworld/linux64/
COPY --from=engine-layout --chown=1000:1000 /palworld-home/ /home/steam/
LABEL io.github.hikarin522.game-server-containers.direct-entrypoint="1"
ENV HOME=/home/steam
WORKDIR /palworld
EXPOSE 8211/udp
ENTRYPOINT ["/palworld/Pal/Binaries/Linux/PalServer-Linux-Shipping"]
