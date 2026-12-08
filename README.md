# ゲームサーバーを Docker Compose で起動する

Linux コンテナを実行できる Docker と Docker Compose で、専用サーバーを自分の PC にビルドして起動できます。初回はゲーム本体と依存ファイルを配布元から取得します。

## 起動

リポジトリ全体を取得し、遊ぶゲームのディレクトリを開きます。以下は Satisfactory の例です。[起動前の設定](#起動前の設定)が必要なゲームは、先に同じディレクトリに `.env` を作成します。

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

## 起動前の設定

`compose.yaml` と同じディレクトリの `.env` に、設定を 1 行ずつ `名前=値` で書きます。Minecraft には [Java 用](games/minecraft-java/.env.example)と [Bedrock 用](games/minecraft-bedrock/.env.example)のひな形があります。

- **Minecraft の両エディション**では、EULA を確認し、同意する場合に `MINECRAFT_EULA=true` を指定します。 [Minecraft EULA](https://aka.ms/MinecraftEULA)
- **Minecraft Java** は既定で Java 25 を使い、安定版 Paper が公開されている最新の Minecraft 正式版をビルドします。Paper と Vanilla は同じバージョンです。既定は Paper で、`JAVA_VARIANT=vanilla` にすると Vanilla を起動します。CPU はホストに合わせて自動選択され、`JAVA_PLATFORM=linux/amd64` または `JAVA_PLATFORM=linux/arm64` でも指定できます。
- **Minecraft Bedrock** は `BEDROCK_ALLOWLIST=Player One,Player Two` のように、参加する Xbox ゲーマータグをコンマ区切りで指定します。起動後に参加者を変えるときは保存済みの `allowlist.json` を編集します。
- **Valheim** は `SERVER_PASSWORD` に5文字以上の参加パスワードを指定します。**Alchemy Factory、Palworld、ICARUS** も、必要に応じて `SERVER_PASSWORD` を指定できます。**Palworld と ICARUS** は `ADMIN_PASSWORD` も指定できます。参加パスワードは最大32文字、管理者パスワードは16〜64文字で、半角英数字と `_`、`-` が使えます。

LAN 内の別端末から接続する場合は、`BIND_ADDRESS=192.168.1.20` のように Docker ホストの LAN 側 IPv4 を指定します。Bedrock で参加者に通知する接続先が公開先と異なる場合は、`BEDROCK_ADVERTISED_ADDRESS` に接続先の IPv4 を指定します。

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
