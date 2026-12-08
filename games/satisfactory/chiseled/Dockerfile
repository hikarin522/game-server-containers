# syntax=docker/dockerfile:1
FROM scratch AS official-body
FROM game-source AS game
ARG SATISFACTORY_BODY_SOURCE=wrapper
ARG SATISFACTORY_BODY_SHA256=b12f976792974ce113924c25f7e1a22dddcaf56f44da91bf58cb8a323a8e7622
USER 0
RUN --mount=from=official-body,target=/official-body,readonly set -eu; \
    mkdir /out; \
    case "$SATISFACTORY_BODY_SOURCE" in \
        steam) cp -a /official-body/server/. /out/; rm -rf /out/steamapps ;; \
        wrapper|archive) \
            body=/opt/game-engine/payload/default/body.tar.gz; \
            if [ "$SATISFACTORY_BODY_SOURCE" = archive ]; then body=/official-body/startup-cache.tar.gz; fi; \
            printf '%s  %s\n' "$SATISFACTORY_BODY_SHA256" "$body" | sha256sum -c -; \
            tar -xzf "$body" --no-same-owner -C /out ;; \
        *) exit 1 ;; \
    esac; \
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
