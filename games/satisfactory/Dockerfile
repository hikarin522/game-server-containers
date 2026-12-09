# syntax=docker/dockerfile:1
FROM scratch AS official-body
FROM ubuntu:24.04@sha256:2198e4c65076e9cb0b3d695219df667c0e3b0072da64ca3c2648aca17dcecaf5 AS game
ARG SATISFACTORY_BODY_SOURCE=archive
ARG SATISFACTORY_BODY_SHA256
USER 0
RUN --network=none --mount=from=official-body,target=/official-body,readonly set -eu; \
    mkdir /out; \
    case "$SATISFACTORY_BODY_SOURCE" in \
        steam) cp -a /official-body/server/. /out/ ;; \
        archive) \
            body=/official-body/startup-cache.tar.gz; \
            printf '%s  %s\n' "$SATISFACTORY_BODY_SHA256" "$body" | sha256sum -c -; \
            tar -xzf "$body" --no-same-owner -C /out ;; \
        *) exit 1 ;; \
    esac; \
    rm -rf /out/steamapps; \
    chmod +x /out/Engine/Binaries/Linux/FactoryServer-Linux-Shipping; \
    if [ -f /out/Engine/Binaries/Linux/crashpad_handler ]; then chmod +x /out/Engine/Binaries/Linux/crashpad_handler; fi; \
    rm /out/FactoryServer.sh; \
    mkdir -p /out/FactoryGame/Saved /out/FactoryGame/Mods /out/FactoryGame/Configs /home-dir; \
    chown 1000:1000 /out/FactoryGame/Saved /out/FactoryGame/Mods /out/FactoryGame/Configs

FROM scratch
COPY --from=chiseled-root / /
COPY --from=game /out/ /opt/satisfactory/
COPY --from=game --chown=1000:1000 /home-dir/ /home/steam/
LABEL io.github.hikarin522.game-server-containers.direct-entrypoint="1"
ENV HOME=/home/steam LANG=C.UTF-8 PATH=/usr/local/bin
WORKDIR /opt/satisfactory
USER 1000:1000
EXPOSE 7777/tcp 7777/udp 8888/tcp
STOPSIGNAL SIGINT
ENTRYPOINT ["/opt/satisfactory/Engine/Binaries/Linux/FactoryServer-Linux-Shipping"]
CMD ["FactoryGame", "-Port=7777", "-ReliablePort=8888", "-ExternalReliablePort=8888", "-multihome=::"]
