#!/bin/sh
set -eu

mkdir -p /tmp/chiseled-layout/data /tmp/chiseled-layout/rcon

# 既存のイメージビルドが検証した 2 種類の本体を展開する。
for variant in vanilla paper; do
    source="/opt/game-engine/payload/$variant"
    target="/tmp/chiseled-engine/$variant"
    (cd "$source" && sha256sum -c body.sha256)
    mkdir -p "$target"
    tar -xzf "$source/body.tar.gz" -C "$target" --no-same-owner
    engine=$(jq -er .requiredFile "$source/manifest.json")
    case "$engine" in
        */*|.*) exit 1 ;;
        *.jar) ;;
        *) exit 1 ;;
    esac
    test -f "$target/$engine"
    if [ "$engine" != server.jar ]; then mv "$target/$engine" "$target/server.jar"; fi
    jq -er '.requestedVersion, .gameVersion' "$source/manifest.json" > "$target/versions"
    # 実行に必要な jar とバージョンだけを残す。
    find "$target" -maxdepth 1 -type f ! -name server.jar ! -name versions -delete
done

# Paperclip が要求する Mojang jar を検証済みの Vanilla 本体から用意し、ビルド中に展開する。
paper=/tmp/chiseled-engine/paper
vanilla=/tmp/chiseled-engine/vanilla/server.jar
metadata=$(unzip -p "$paper/server.jar" META-INF/download-context)
IFS="$(printf '\t')" read -r hash download_url filename <<EOF
$metadata
EOF
test -n "$download_url"
case "$filename" in
    */*) exit 1 ;;
    mojang_*.jar) ;;
    *) exit 1 ;;
esac
printf '%s  %s\n' "$hash" "$vanilla" | sha256sum -c -
mkdir -p "$paper/bundle/cache"
ln -s "../../../vanilla/server.jar" "$paper/bundle/cache/$filename"
/opt/java/openjdk/bin/java -DbundlerRepoDir="$paper/bundle" -Dpaperclip.patchonly=true -jar "$paper/server.jar"

# 同梱プラグインは動作対象の Minecraft 版にだけ入れる。
crossplay=/tmp/chiseled-crossplay
mkdir "$crossplay"
paper_version=$(sed -n '2p' "$paper/versions")
case "$paper_version" in
    1.21.11) install -m 0644 /tmp/crossplay-jars/ViaVersion.jar "$crossplay/" ;;
    26.3) ;;
    *) printf 'Minecraft %s では同梱クロスプレイプラグインを省きます。\n' "$paper_version"; exit 0 ;;
esac
install -m 0644 /tmp/crossplay-jars/Geyser-Spigot.jar /tmp/crossplay-jars/floodgate-spigot.jar "$crossplay/"

# Geyser の JNI ライブラリをイメージから直接読み込む。
case "$TARGETARCH" in
    arm64) native_arch=aarch64 ;;
    amd64) native_arch=x86_64 ;;
    *) echo 'クロスプレイの JNI ライブラリは対象外のアーキテクチャです' >&2; exit 1 ;;
esac
mkdir "$paper/native"
native_library="$paper/native/libdatachannel-java.so"
unzip -p /tmp/crossplay-jars/Geyser-Spigot.jar "linux-glibc-$native_arch/native/libdatachannel-java.so" > "$native_library"
test -s "$native_library"
chmod 0444 "$native_library"
