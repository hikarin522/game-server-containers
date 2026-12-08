FROM docker.io/itzg/minecraft-bedrock-server@sha256:8563b123e985fe664f2c3f2310105aac9ba8fb22882902c9051b8914114a0749 AS upstream
ARG BEDROCK_VERSION
ARG BEDROCK_ARTIFACT_SHA256
RUN --mount=from=engine,target=/artifact,readonly \
    printf '%s\n' "$BEDROCK_VERSION" | grep -Eq '^[0-9]+(\.[0-9]+){2,3}$' \
    && printf '%s\n' "$BEDROCK_ARTIFACT_SHA256" | grep -Eq '^[0-9a-f]{64}$' \
    && printf '%s  %s\n' "$BEDROCK_ARTIFACT_SHA256" /artifact/startup-cache.tar.gz | sha256sum --check - \
    && mkdir -p /opt/bedrock/worlds \
    && tar -xzf /artifact/startup-cache.tar.gz -C /opt/bedrock \
    && printf '%s\n' 'server-name=Bedrock Server' 'level-name=Bedrock level' 'online-mode=true' 'server-port=19132' > /opt/bedrock/server.properties \
    && printf '[]\n' > /opt/bedrock/allowlist.json \
    && printf '[]\n' > /opt/bedrock/permissions.json \
    && test -x "/opt/bedrock/bedrock_server-$BEDROCK_VERSION" \
    && ln -s "bedrock_server-$BEDROCK_VERSION" /opt/bedrock/bedrock_server \
    && printf '%s\n' "$BEDROCK_VERSION" > /opt/bedrock/.server-version

FROM scratch AS base
COPY --from=chiseled-root / /
COPY --from=upstream --chown=1000:1000 /opt/bedrock/ /opt/bedrock/

WORKDIR /opt/bedrock
ENV HOME=/opt/bedrock \
    LD_LIBRARY_PATH=. \
    SSL_CERT_FILE=/etc/ssl/certs/ca-certificates.crt
USER 1000:1000

FROM base AS game
COPY --from=upstream /usr/local/bin/mc-server-runner /usr/local/bin/mc-server-runner
EXPOSE 19132/tcp 19140-19147/udp
STOPSIGNAL SIGTERM
LABEL io.github.hikarin522.game-server-containers.bedrock.chiseled="true" \
      io.github.hikarin522.game-server-containers.direct-entrypoint="1"
ENTRYPOINT ["/usr/local/bin/mc-server-runner"]
CMD ["--detach-stdin", "--named-pipe", "/tmp/bedrock-console", "--stop-duration", "120s", "/opt/bedrock/bedrock_server"]
