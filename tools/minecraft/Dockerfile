ARG SOURCE_IMAGE=docker.io/library/ubuntu:24.04@sha256:2198e4c65076e9cb0b3d695219df667c0e3b0072da64ca3c2648aca17dcecaf5
ARG JAVA21_SOURCE=scratch
ARG JAVA25_SOURCE=scratch
ARG RUNTIME=base

FROM --platform=$BUILDPLATFORM ${SOURCE_IMAGE} AS compiler
ARG TARGETARCH
RUN apt-get update && apt-get install -y --no-install-recommends golang-go && rm -rf /var/lib/apt/lists/*
COPY tools/minecraft/console/main.go /src/console.go
COPY tools/minecraft/rcon/main.go /src/rcon.go
RUN --network=none export CGO_ENABLED=0 GOOS=linux GOARCH="$TARGETARCH" \
    && go build -trimpath -ldflags="-s -w" -o /out/minecraft-console /src/console.go \
    && go build -trimpath -ldflags="-s -w" -o /out/rcon-cli /src/rcon.go

FROM ${JAVA21_SOURCE} AS java21
FROM ${JAVA25_SOURCE} AS java25
FROM ${SOURCE_IMAGE} AS base

FROM ${RUNTIME}
USER 0
RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates curl jq unzip \
    && rm -rf /var/lib/apt/lists/*
COPY --from=compiler /out/ /usr/local/bin/
COPY --chmod=0755 tools/steamcmd/pack-game-body.sh /usr/local/bin/pack-game-body
