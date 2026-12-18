# Minecraft Bedrock Edition

ローカルの専用サーバーを Docker Compose で起動します。Docker と Docker Compose が必要です。共通の起動要件、ログ表示、停止・保存先は[リポジトリの README](../../README.md)を参照してください。

## 初回設定

1. Minecraft EULA（[aka.ms/MinecraftEULA](https://aka.ms/MinecraftEULA)）を確認し、同意する場合は `.env.example` を `.env` にコピーして `MINECRAFT_EULA=true` にします。
2. `.env` の `BEDROCK_ALLOWLIST` に参加する Xbox ゲーマータグをコンマ区切りで指定します。
3. 接続先をローカルホスト以外にする場合は `.env` の `BIND_ADDRESS` を Docker ホストの LAN IPv4 に設定します。`BEDROCK_ADVERTISED_ADDRESS` は、参加者が接続する IPv4 が bind アドレスと異なる場合に指定します（[LAN 接続の共通説明](../../README.md#初回起動前の設定)）。

`.env` を用意したら、共通手順の[起動](../../README.md#起動)に従います。

起動後、Minecraft Bedrock クライアントの接続先には `BIND_ADDRESS` の IPv4 とポート `19132` を入力します。Compose は TCP `19132` と UDP `19140–19147` を公開し、ゲーム通信に UDP 範囲を使います。LAN 内の別端末から参加する場合は `BIND_ADDRESS` を Docker ホストの LAN IPv4 に設定します（[LAN 接続の共通説明](../../README.md#初回起動前の設定)）。

## 起動後の設定

サーバーを停止してから編集し、再起動します。設定は Docker volume 内の `/data/server.properties`、参加者一覧は `/data/allowlist.json`、権限は `/data/permissions.json` にあります。volume 内のファイルを安全に取り出して戻す共通例は[ルート README](../../README.md#minecraft-の設定ファイルを編集する)を参照してください。

接続先 IPv4 を変える場合は `.env` の `BIND_ADDRESS` または `BEDROCK_ADVERTISED_ADDRESS` と、保存済み `server.properties` の `server-udp-ports` に記載された IPv4 を合わせて更新します。LAN への bind アドレスと参加者へ通知するアドレスを分ける場合は、`server-udp-ports` に通知用 IPv4 を指定します。`.env` の `BEDROCK_ALLOWLIST` は初回の allowlist 作成時に使われます。起動後も空でないゲーマータグ一覧が必要です。

## Windows の既存ワールドを移す

Bedrock Edition のワールドは Java Edition と互換性がありません（[Minecraft Help: Bedrock サーバー](https://help.minecraft.net/hc/en-us/articles/49914677714957)）。Bedrock Dedicated Server は `/data/worlds/` のワールドフォルダーから `server.properties` の `level-name` に一致するものを読み込みます（[Microsoft Learn: サーバー設定とワールド選択](https://learn.microsoft.com/en-us/minecraft/creator/documents/bedrockserver/getting-started)）。

1. Windows Bedrock で対象ワールドをエクスポートし、元データを別の場所へバックアップします。`.mcworld` は ZIP 形式なので展開し、ワールド内に `level.dat` と `db/` があることを確認します。
2. [移行前の準備](../../README.md#ローカルセーブを移行する前に)を済ませ、サーバーを停止します。次の例の `./ImportedWorld` は、手順 1 でエクスポートしたコピーを展開した手元のワールドフォルダーのパスに置き換えます。
3. コピー先は `/data/worlds/ImportedWorld` です。すでに同名のフォルダーがある場合は未使用の名前を選び、以下のコピー先・所有者を変更するパス・`level-name` にその名前を使います。

   ```sh
   docker compose cp "./ImportedWorld" server:/data/worlds/ImportedWorld
   docker compose run --rm --no-deps --entrypoint chown configure -R 1000:1000 /data/worlds/ImportedWorld
   ```

4. `/data/server.properties` の `level-name` を `ImportedWorld` に変更してから `docker compose up -d` で起動します。既定の `Bedrock level` は残るため、コピーしたワールドと混ざりません。Docker ボリューム内のファイル編集は[共通の `docker compose cp` 手順](../../README.md#minecraft-の設定ファイルを編集する)を参照してください。
