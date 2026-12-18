# Minecraft Java Edition

ローカルの専用サーバーを Docker Compose で起動します。Docker と Docker Compose が必要です。共通の起動要件、ログ表示、停止・保存先は[リポジトリの README](../../README.md)を参照してください。

## 初回設定

1. Minecraft EULA（[aka.ms/MinecraftEULA](https://aka.ms/MinecraftEULA)）を確認し、同意する場合は `.env.example` を `.env` にコピーして `MINECRAFT_EULA=true` にします。
2. 必要に応じて `.env` の `JAVA_VARIANT` (`paper` または `vanilla`)、`JAVA_IMAGE_ID` (`java25` が既定。Minecraft 1.21.11 のワールドを維持する場合は `java21`)、`JAVA_PLATFORM` (`linux/amd64` または `linux/arm64`)、`BIND_ADDRESS` を設定します。

Java 25 が既定です。Paper が公開されている最新の正式版を取得し、Paper と Vanilla は同じ Minecraft 版になります。既定の variant は Paper です。

`.env` を用意したら、共通手順の[起動](../../README.md#起動)に従います。

サーバー起動後、Minecraft Java クライアントから `127.0.0.1:25565` に接続します。LAN の別端末から接続する場合は `BIND_ADDRESS` を Docker ホストの LAN IPv4 に設定し、そのアドレスを使います。

## 起動後の設定と更新

サーバーを停止してからホストの `data/config/server.properties` を編集し、再起動します。参加者の権限や許可リスト、Paper の設定も `data/config/` にあります。Paper の `paper-global.yml` と `paper-world-defaults.yml` は `data/config/paper/` にあります。ワールドは `data/worlds/`、ログやキャッシュは Docker ボリューム `runtime` に保存します。ホスト側の `data/` の場所は `DATA_DIRECTORY` で変更できます。

Paper と Vanilla の切り替えは `.env` の `JAVA_VARIANT` を変更します。ゲーム本体を更新する場合は、サーバーを停止しワールドをバックアップしてから次を実行します。

```sh
docker compose build --no-cache server
docker compose up -d
```

Minecraft 1.21.11 のワールドを同じ版で続ける場合は、再ビルド前に `.env` に `JAVA_IMAGE_ID=java21` を設定します。

## RCON で管理する

サーバーの起動完了後、このディレクトリで次を実行します。1 回ごとにクライアントが起動し、応答を表示して終了します。`--no-deps` を付けると、サーバーが停止している場合に自動で起動することを防げます。

```sh
docker compose run --rm --no-deps rcon list
docker compose run --rm --no-deps rcon whitelist add Steve
```

初期化時に `data/config/server.properties` に `enable-rcon` がなければ有効にします。既存の `enable-rcon=false` を変更するには、サーバーを停止し、`enable-rcon=true` にして `docker compose up -d` を実行します。RCON が有効で `rcon.password` が空ならランダムなパスワードを生成し、既存のパスワードと `rcon.port` は維持します。この設定ファイルとバックアップには管理用パスワードが含まれます。クライアントはサーバーと同じネットワーク名前空間を使い、管理用 TCP ポートはホストに公開しません。[共通の RCON 案内](../../README.md#rcon-を使う)

## Paper にプラグインを追加する

`JAVA_VARIANT=paper` を使用します。サーバーを停止し、サーバーのバージョンに対応する Paper または Bukkit プラグインの `.jar` をホストの `data/plugins/` に置いて再起動します。プラグインが生成する設定もこのフォルダーから編集できます。Paper が変換した JAR のキャッシュは Docker ボリューム `plugin-cache` に保存します。[Paper のプラグイン導入手順](https://docs.papermc.io/paper/adding-plugins/)

## Windows の既存ワールドを移す

Java Edition の Windows 保存先は `%APPDATA%\.minecraft\saves` です（[Minecraft Help: 別の端末へのワールド移行](https://help.minecraft.net/en-us/articles/360053272471-Transfer-a-Minecraft-Java-Edition-World-to-a-New-Device-)）。移行元とサーバーを停止してから、次の手順で別名 `ImportedWorld` として追加します。

1. `%APPDATA%\.minecraft\saves\<ワールド名>` を別の場所へコピーし、バックアップします。移行するフォルダー直下に `level.dat` があることを確認します。
2. [移行前の準備](../../README.md#ローカルセーブを移行する前に)を済ませ、サーバーを停止します。
3. ホストの `data/worlds/ImportedWorld/` を用意し、その直下に `level.dat` が来るようワールドをコピーします。同名のフォルダーがある場合は、未使用の名前を選びます。
4. ホストの `data/config/server.properties` にある `level-name` をコピー先のフォルダー名に設定し、`docker compose up -d` で起動します。
