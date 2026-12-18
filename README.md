# ゲームサーバーを Docker Compose で起動する

Linux コンテナを実行できる Docker と Docker Compose で、専用サーバーを自分の PC にビルドして起動できます。ホストに PowerShell や .NET SDK は不要です。初回はゲーム本体と依存ファイルを配布元から取得します。

## 起動

リポジトリ全体を取得し、遊ぶゲームのディレクトリを開きます。以下は Satisfactory の例です。[初回起動前の設定](#初回起動前の設定)が必要なゲームは、先に同じディレクトリに `.env` を作成します。

```sh
cd games/satisfactory
docker compose up -d
docker compose logs -f server
```

ログで起動を確認したら、ゲームから `127.0.0.1` と下表のポートで接続します。Satisfactory はサーバーマネージャーでポート `7777` を指定します。Ctrl+C でログ表示を閉じても、サーバーは動き続けます。

| ゲーム | CPU | 公開ポート | 起動前に必要な設定 |
| --- | --- | --- | --- |
| [Minecraft Java Edition](games/minecraft-java) | amd64 / arm64 | TCP 25565 | EULA への同意 |
| [Minecraft Bedrock Edition](games/minecraft-bedrock) | amd64 | TCP 19132、UDP 19140–19147 | EULA への同意、Xbox ゲーマータグ |
| [Satisfactory](games/satisfactory) | amd64 | TCP/UDP 7777、TCP 8888 | なし |
| [Alchemy Factory](games/alchemy-factory) | amd64 | UDP 9877、9878 | なし |
| [Palworld](games/palworld) | amd64 | UDP 8211 | なし |
| [Valheim](games/valheim) | amd64 | UDP 2456、2457 | 参加パスワード |
| [ICARUS](games/icarus) | amd64 | UDP 17777、27015 | なし |

Docker ホストと異なる CPU のイメージをビルド・実行するには、その CPU のエミュレーションに対応した Docker 環境が必要です。

## 初回起動前の設定

`compose.yaml` と同じディレクトリの `.env` に、設定を 1 行ずつ `名前=値` で書きます。Minecraft には [Java 用](games/minecraft-java/.env.example)と [Bedrock 用](games/minecraft-bedrock/.env.example)のひな形があります。

- **Minecraft の両エディション**では、EULA を確認し、同意する場合に `MINECRAFT_EULA=true` を指定します。 [Minecraft EULA](https://aka.ms/MinecraftEULA)
- **Minecraft Java** は既定で Java 25 を使い、安定版 Paper が公開されている最新の Minecraft 正式版をビルドします。Paper と Vanilla は同じバージョンです。既定は Paper で、`JAVA_VARIANT=vanilla` にすると Vanilla を起動します。CPU を指定する場合は `JAVA_PLATFORM=linux/amd64` または `JAVA_PLATFORM=linux/arm64` を設定します。
- **Minecraft Bedrock** は `BEDROCK_ALLOWLIST=Player One,Player Two` のように、参加する Xbox ゲーマータグをコンマ区切りで指定します。
- **Satisfactory** は、起動後にゲーム内のサーバーマネージャーでサーバー名と管理者パスワードを設定して登録します。必要に応じて参加パスワードも設定できます。 [Satisfactory の専用サーバーガイド](https://satisfactory.wiki.gg/wiki/Dedicated_servers#Configuration)
- **Valheim** は `SERVER_PASSWORD` に 5〜32 文字の参加パスワードを指定します。**Alchemy Factory、Palworld、ICARUS** は必要に応じて同じ変数に最大 32 文字の参加パスワードを指定できます。**Palworld と ICARUS** は `ADMIN_PASSWORD` に 16〜64 文字の管理者パスワードを指定できます。未指定の場合は初回に自動生成され、下表の INI に書き込まれます。これらの変数に指定できる文字は半角英数字、`_`、`-` です。

LAN 内の別端末から接続する場合は、`BIND_ADDRESS=192.168.1.20` のように Docker ホストの LAN 側 IPv4 を指定します。Bedrock で参加者に通知する IPv4 が `BIND_ADDRESS` と異なる場合は、`BEDROCK_ADVERTISED_ADDRESS` に参加者が接続する IPv4 を指定します。

Alchemy Factory、Palworld、Valheim、Satisfactory、ICARUS は起動時に公式 PowerShell コンテナ内の初期化処理でデータ保存先のディレクトリを準備します。Alchemy Factory、Palworld、ICARUS では設定ファイルがまだない場合にだけ初期設定を作成し、Valheim では参加パスワードを検証します。既存の設定ファイルはそのまま使われます。

## 起動後に設定を変更する

ゲームのディレクトリで `docker compose stop server` を実行してからファイルを編集し、`docker compose up -d` で起動します。Satisfactory のサーバー名やパスワードは、稼働中にゲーム内のサーバーマネージャーで変更できます。

| ゲーム | 起動後の設定先 |
| --- | --- |
| Minecraft Java | Docker ボリューム内の `/data/server.properties`。Paper と Vanilla の切り替えは `.env` の `JAVA_VARIANT`。 |
| Minecraft Bedrock | Docker ボリューム内の `/data/server.properties`、参加者は `/data/allowlist.json`、権限は `/data/permissions.json`。 |
| Satisfactory | ゲーム内のサーバーマネージャー。名前やパスワードの設定は `data/home/.config/Epic/FactoryGame/Saved/SaveGames/ServerSettings.7777.sav` に保存されます。 |
| Alchemy Factory | `data/settings/ServerConfig.ini`。サーバー名は `server_name`、参加パスワードは `server_password`、最大人数は `max_clients`。 |
| Palworld | `data/saved/Config/LinuxServer/PalWorldSettings.ini` の `OptionSettings`。サーバー名は `ServerName`、参加パスワードは `ServerPassword`、管理者パスワードは `AdminPassword`。 |
| Valheim | 参加パスワードは `.env` の `SERVER_PASSWORD`。サーバー名は `compose.yaml` の `command` にある `-name` の値。権限と参加者のリストは `data/config/` の `adminlist.txt`、`bannedlist.txt`、`permittedlist.txt`。 [Valheim の専用サーバーガイド](https://www.valheimgame.com/support/a-guide-to-dedicated-servers/) |
| ICARUS | `data/runtime/Saved/Config/WindowsServer/ServerSettings.ini`。サーバー名は `SessionName`、参加パスワードは `JoinPassword`、管理者パスワードは `AdminPassword`、最大人数は `MaxPlayers`。 |

`DATA_DIRECTORY` を指定している場合は、表の `data/` をそのパスに読み替えます。Alchemy Factory、Palworld、ICARUS のパスワード変数と Bedrock の `BEDROCK_ALLOWLIST` は、設定ファイルがないときの初期値に使います。Bedrock の起動時には引き続き `.env` に空でないゲーマータグ一覧が必要です。

Bedrock の接続先 IPv4 を変える場合は、`.env` の `BIND_ADDRESS` または `BEDROCK_ADVERTISED_ADDRESS` と、保存済み `server.properties` の `server-udp-ports` の IPv4 を合わせて更新します。LAN 側に公開する IPv4 と参加者に通知する IPv4 を分ける場合は、`server-udp-ports` に通知用 IPv4 を指定します。

Minecraft の Docker ボリューム内にあるファイルは、停止中でも `docker compose cp` で取り出して編集できます。以下は `server.properties` の例です。編集時は元のファイル形式と改行を維持します。

```sh
docker compose stop server
docker compose cp server:/data/server.properties ./server.properties
# 手元の server.properties を編集する
docker compose cp ./server.properties server:/data/server.properties
docker compose run --rm --no-deps --entrypoint chown configure 1000:1000 /data/server.properties
docker compose up -d
```

Minecraft Java のゲーム本体を更新するには、サーバーを停止してワールドをバックアップし、ゲームのディレクトリで `docker compose build --no-cache server` に続いて `docker compose up -d` を実行します。Minecraft 1.21.11 のワールドを同じ版で続ける場合は、再ビルド前に `.env` に `JAVA_IMAGE_ID=java21` を指定してください。

## 停止と保存先

```sh
docker compose stop
docker compose start
```

Minecraft の設定とワールドはゲーム別の Docker ボリューム `data` に保存します。ほかのゲームは各ゲームディレクトリの `data/` に保存します。後者は初回起動前に `DATA_DIRECTORY` で変更できます。

`docker compose down` でもデータは残ります。Minecraft で `docker compose down -v` を実行すると、ボリュームとワールドも削除されます。

イメージだけを作る場合は `docker compose build server` を実行します。配布元の版を照合するビルドや Proton の設定は、開発者向けの手順を参照してください。 [開発用ツール](tools/README.md)

## ライセンス

自作コードとレシピは MPL-2.0 です。ゲーム本体と第三者コンポーネントには各配布元の利用条件が適用されます。 [LICENSE](LICENSE) · [第三者の著作権表示](THIRD-PARTY-NOTICES.txt)
