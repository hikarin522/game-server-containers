# Minecraft Java Edition

ローカルの専用サーバーを Docker Compose で起動します。Docker と Docker Compose が必要です。共通の起動要件、ログ表示、停止・保存先は[リポジトリの README](../../README.md)を参照してください。

## 初回設定

1. Minecraft EULA（[aka.ms/MinecraftEULA](https://aka.ms/MinecraftEULA)）を確認し、同意する場合は `.env.example` を `.env` にコピーして `MINECRAFT_EULA=true` にします。
2. 必要に応じて `.env` の `JAVA_VARIANT` (`paper` または `vanilla`)、`JAVA_IMAGE_ID` (`java25` が既定。Minecraft 1.21.11 のワールドを維持する場合は `java21`)、`JAVA_PLATFORM` (`linux/amd64` または `linux/arm64`)、`BIND_ADDRESS` を設定します。

Java 25 が既定です。Paper が公開されている最新の正式版を取得し、Paper と Vanilla は同じ Minecraft 版になります。既定の variant は Paper です。

`.env` を用意したら、共通手順の[起動](../../README.md#起動)に従います。

サーバー起動後、Minecraft Java クライアントから `127.0.0.1:25565` に接続します。LAN の別端末から接続する場合は `BIND_ADDRESS` を Docker ホストの LAN IPv4 に設定し、そのアドレスを使います。

## 起動後の設定と更新

サーバーを停止してから `server.properties` を編集し、再起動します。ファイルは Docker volume の `/data/server.properties` にあります。volume 内のファイルを安全に取り出して戻す共通例は[ルート README](../../README.md#minecraft-の設定ファイルを編集する)を参照してください。

Paper と Vanilla の切り替えは `.env` の `JAVA_VARIANT` を変更します。ゲーム本体を更新する場合は、サーバーを停止しワールドをバックアップしてから次を実行します。

```sh
docker compose build --no-cache server
docker compose up -d
```

Minecraft 1.21.11 のワールドを同じ版で続ける場合は、再ビルド前に `.env` に `JAVA_IMAGE_ID=java21` を設定します。

## Windows の既存ワールドを移す

Java Edition の Windows 保存先は `%APPDATA%\.minecraft\saves` です（[Minecraft Help: 別の端末へのワールド移行](https://help.minecraft.net/en-us/articles/360053272471-Transfer-a-Minecraft-Java-Edition-World-to-a-New-Device-)）。移行元とサーバーを停止してから、次の手順で別名 `ImportedWorld` として追加します。

1. `%APPDATA%\.minecraft\saves\<ワールド名>` を別の場所へコピーし、バックアップします。移行するフォルダー直下に `level.dat` があることを確認します。
2. [移行前の準備](../../README.md#ローカルセーブを移行する前に)を済ませ、サーバーを停止します。次の例の `./ImportedWorld` は、手順 1 でコピーした手元のワールドフォルダーのパスに置き換えます。
3. コピー先は `/data/ImportedWorld` です。すでに同名のフォルダーがある場合は未使用の名前を選び、以下のコピー先・所有者を変更するパス・`level-name` にその名前を使います。

   ```sh
   docker compose cp "./ImportedWorld" server:/data/ImportedWorld
   docker compose run --rm --no-deps --entrypoint chown configure -R 1000:1000 /data/ImportedWorld
   ```

4. 停止中に `/data/server.properties` の `level-name=ImportedWorld` を設定し、編集済みのファイルを戻してから `docker compose up -d` で起動します。[設定ファイルの編集手順](../../README.md#minecraft-の設定ファイルを編集する)
