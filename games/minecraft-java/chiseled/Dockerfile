ARG JAVA_IMAGE_ID=java25
ARG JAVA_PAYLOAD_SOURCE=game-source

FROM java-tools AS source-java21
ARG JAVA21_VERSION
ENV MINECRAFT_BUILD_VERSION=${JAVA21_VERSION}

FROM java-tools AS source-java25
ARG JAVA25_VERSION
ENV MINECRAFT_BUILD_VERSION=${JAVA25_VERSION}

FROM source-${JAVA_IMAGE_ID} AS download
ARG JAVA_VANILLA_COMMAND
ARG JAVA_PAPER_COMMAND
ARG JAVA_MOJANG_METADATA_URL
ARG JAVA_PAPER_PROJECT_URL
ARG JAVA_PAPER_METADATA_URL
ARG JAVA_PAPER_CHANNEL
USER 0
COPY games/minecraft-java/chiseled/acquire.sh games/minecraft-java/chiseled/resolve-version.sh games/minecraft-java/chiseled/download.sh /tmp/
RUN ["/bin/bash", "/tmp/download.sh"]

FROM scratch AS crossplay
ADD --checksum=sha256:92205fd804d566c5c1165197fc4fd586abc04b4e35b0270315ef7a57f693f33b https://download.geysermc.org/v2/projects/geyser/versions/2.12.1/builds/1304/downloads/spigot /Geyser-Spigot.jar
ADD --checksum=sha256:21570aff9ce17d6983928e8552777760e1ede5050026b04c686b0ae112e6fd7e https://download.geysermc.org/v2/projects/floodgate/versions/2.2.5/builds/141/downloads/spigot /floodgate-spigot.jar
ADD --checksum=sha256:24e4876fefe73e08a4c87cd6c457ee0916e62dd69656631caf41e26f909d504b https://github.com/ViaVersion/ViaVersion/releases/download/5.12.2/ViaVersion-5.12.2.jar /ViaVersion.jar

FROM ${JAVA_PAYLOAD_SOURCE} AS engine
ARG TARGETARCH
USER 0
COPY games/minecraft-java/chiseled/prepare-engine.sh /tmp/prepare-engine.sh
RUN --network=none --mount=from=crossplay,source=/,target=/tmp/crossplay-jars,readonly ["/bin/sh", "/tmp/prepare-engine.sh"]

FROM engine AS vanilla-bundle
COPY games/minecraft-java/chiseled/prepare-vanilla.sh /tmp/prepare-vanilla.sh
RUN --network=none ["/bin/sh", "/tmp/prepare-vanilla.sh"]

FROM scratch AS base
COPY --from=chiseled-root / /
COPY --from=engine --chown=1000:1000 /tmp/chiseled-layout/data/ /data/
COPY --from=engine --chown=1000:1000 /tmp/chiseled-layout/rcon/ /run/minecraft/
ENV HOME=/run/minecraft LANG=C.UTF-8
WORKDIR /data
USER 1000:1000

FROM base AS game
COPY --from=engine /tmp/chiseled-crossplay/ /opt/game-engine/paper/crossplay/
COPY --from=engine /opt/java/openjdk/ /opt/java/openjdk/
COPY --from=engine /tmp/chiseled-engine/ /opt/game-engine/
COPY --from=engine /usr/local/bin/rcon-cli /usr/local/bin/mc-server-runner /usr/local/bin/
COPY --from=engine /usr/share/doc/mc-server-runner/ /usr/share/doc/mc-server-runner/
COPY --from=engine /usr/share/doc/rcon-cli/ /usr/share/doc/rcon-cli/
COPY --from=vanilla-bundle /tmp/chiseled-engine/vanilla/bundle/ /opt/game-engine/vanilla/bundle/
ENV PATH=/opt/java/openjdk/bin:/usr/local/bin JAVA_HOME=/opt/java/openjdk
EXPOSE 25565/tcp 19132/tcp 19132/udp
STOPSIGNAL SIGTERM
LABEL io.github.hikarin522.game-server-containers.direct-entrypoint="1"
ENTRYPOINT ["/usr/local/bin/mc-server-runner"]
CMD ["--stop-duration=150s", "/opt/java/openjdk/bin/java", "-Xms2G", "-Xmx2G", "-Duser.home=/data", "-DbundlerRepoDir=/opt/game-engine/paper/bundle", "-Dlibdatachannel.native.datachannel-java.path=/opt/game-engine/paper/native/libdatachannel-java.so", "-jar", "/opt/game-engine/paper/server.jar", "nogui"]
