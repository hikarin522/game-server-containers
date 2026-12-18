ARG SOURCE_IMAGE=docker.io/library/ubuntu:24.04@sha256:2198e4c65076e9cb0b3d695219df667c0e3b0072da64ca3c2648aca17dcecaf5
ARG JAVA21_SOURCE=scratch
ARG JAVA25_SOURCE=scratch
ARG RUNTIME=base

FROM --platform=$BUILDPLATFORM ${SOURCE_IMAGE} AS compiler
ARG TARGETARCH
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates golang-go && rm -rf /var/lib/apt/lists/*
COPY tools/minecraft/console/main.go /src/console.go
COPY tools/minecraft/rcon/go.mod tools/minecraft/rcon/go.sum /src/rcon/
RUN cd /src/rcon && go mod download
COPY tools/minecraft/rcon/*.go /src/rcon/
RUN --network=none export CGO_ENABLED=0 GOOS=linux GOARCH="$TARGETARCH" \
    && go build -trimpath -ldflags="-s -w" -o /out/minecraft-console /src/console.go \
    && cd /src/rcon && go build -trimpath -ldflags="-s -w" -o /out/rcon-cli .

FROM scratch AS rcon
COPY --from=compiler /out/rcon-cli /usr/local/bin/rcon-cli
COPY tools/minecraft/rcon/THIRD-PARTY-NOTICES.txt /usr/share/doc/rcon-cli/THIRD-PARTY-NOTICES.txt
USER 1000:1000
ENTRYPOINT ["/usr/local/bin/rcon-cli"]

FROM docker.io/library/busybox@sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec AS rcon-configure
COPY --from=rcon /usr/local/bin/rcon-cli /usr/local/bin/rcon-cli
COPY --from=rcon /usr/share/doc/rcon-cli/ /usr/share/doc/rcon-cli/

FROM ${JAVA21_SOURCE} AS java21
FROM ${JAVA25_SOURCE} AS java25
FROM ${SOURCE_IMAGE} AS base

FROM ${RUNTIME}
USER 0
RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates curl jq unzip \
    && rm -rf /var/lib/apt/lists/*
COPY --from=compiler /out/ /usr/local/bin/
COPY --from=rcon /usr/share/doc/rcon-cli/ /usr/share/doc/rcon-cli/
COPY --chmod=0755 tools/steamcmd/pack-game-body.sh /usr/local/bin/pack-game-body
