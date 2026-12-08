# ゲームサーバーを Docker Compose で起動する

遊びたいゲームのディレクトリで、専用サーバーをビルドして起動できます。ホストに PowerShell や .NET SDK をインストールする必要はありません。必要なのは Linux コンテナを実行できる Docker、BuildKit と Docker Compose です。初回ビルドでは配布元からゲーム本体と依存ファイルをダウンロードします。2回目以降はビルド済みのローカルイメージを再利用できます。

| ゲーム | Linux コンテナの CPU | ホストに公開するポート |
| --- | --- | --- |
| [Minecraft Java Edition](games/minecraft-java/compose.yaml) | amd64 / arm64 | TCP 25565 |
| [Minecraft Bedrock Edition](games/minecraft-bedrock/compose.yaml) | amd64 | TCP 19132、UDP 19140–19147 |
| [Satisfactory](games/satisfactory/compose.yaml) | amd64 | TCP/UDP 7777、TCP 8888 |
| [Alchemy Factory](games/alchemy-factory/compose.yaml) | amd64 | UDP 9877、9878 |
| [Palworld](games/palworld/compose.yaml) | amd64 | UDP 8211 |
| [Valheim](games/valheim/compose.yaml) | amd64 | UDP 2456、2457 |
| [ICARUS](games/icarus/compose.yaml) | amd64 | UDP 17777、27015 |

## 最初の起動

例えば Satisfactory は、次の手順で起動できます。ビルドにはリポジトリ内の共通ファイルも使うので、リポジトリ全体を取得してください。

```sh
git clone https://github.com/hikarin522/game-server-containers.git
cd game-server-containers/games/satisfactory
docker compose up --build -d
docker compose logs -f
```

同じ PC で Satisfactory のサーバーマネージャーを開き、アドレス `127.0.0.1`、ポート `7777` で追加して初期設定します。ログ表示は Ctrl+C で終了できます。サーバーはバックグラウンドで動き続けます。

## ゲーム別の設定

設定は各ゲームの `compose.yaml` と同じディレクトリに `.env` を作り、1 行に 1 つずつ `名前=値` を書きます。

- **Minecraft Java** は [Minecraft EULA](https://aka.ms/MinecraftEULA) を確認し、同意した場合に `MINECRAFT_EULA=true` を設定します。CPU は既定で Docker ホストに合わせます。明示する場合は `JAVA_PLATFORM=linux/amd64` または `JAVA_PLATFORM=linux/arm64` を指定します。既定は Java 21・Minecraft 1.21.11 の Paper です。`JAVA_VARIANT=vanilla` で Vanilla を、`JAVA_IMAGE_ID=java25` で Java 25 と最新の Minecraft を選べます。Java 25 版をビルドするには対応する安定版 Paper が必要です。ホストと異なる CPU でビルド・実行するには、その CPU のエミュレーションに対応した Docker 環境が必要です。
- **Minecraft Bedrock** は EULA への同意に加えて、参加する Xbox ゲーマータグを指定します。例えば2人を許可する場合は `BEDROCK_ALLOWLIST=Player One,Player Two` と書きます。ログに `Server started.` と表示されたらサーバー追加画面でホストのアドレスとポート `19132` を指定します。
- **Valheim** は `SERVER_PASSWORD` に5文字以上の参加パスワードを設定してから起動します。
- **Alchemy Factory・Palworld・ICARUS** は必要に応じて `SERVER_PASSWORD` を設定できます。Palworld と ICARUS は管理者用の `ADMIN_PASSWORD` も指定できます。参加パスワードは最大32文字、管理者パスワードは16〜64文字で、半角英数字・`_`・`-` が使えます。

既定の公開先は `127.0.0.1` です。LAN 内の別端末から参加するには、例えば `BIND_ADDRESS=192.168.1.20` のように Docker ホストの LAN 側 IPv4 を指定し、ゲームからそのアドレスに接続します。

Minecraft の2タイトルには `.env.example` があります。これを `.env` としてコピーし、同意と設定を記入してから起動してください。Bedrock の許可リストは初回に `allowlist.json` に保存されます。起動後の参加者の変更は保存済みの許可リストに反映してください。

## ビルドとデータの保存

ゲームを起動せずにイメージだけ用意するには、ゲームのディレクトリで次を実行します。

```sh
docker compose build server
```

Minecraft の設定とワールドはゲーム別の Docker ボリューム `data` に保存します。`docker compose down` でコンテナを作り直してもワールドは残ります。`down -v` はボリュームとワールドも削除します。

ほかの5タイトルは、既定で各ゲームの `data/` に設定とセーブを保存します。保存場所を変更する場合は初回起動前に `DATA_DIRECTORY` を指定してください。既存の設定ファイルは次の起動でも使われます。初期設定の変更はゲームを停止してから保存先のファイルを編集します。

## 停止と再開

起動したゲームのディレクトリで実行します。

```sh
docker compose stop
docker compose start
```

## 版を照合してビルドする開発用ツール

配布元で観測した版とゲーム本体を照合し、ビルド記録 `release-build.json` を出力する場合は、リポジトリのルートで既存の PowerShell ツールを実行します。この経路には PowerShell 7.5 以降、.NET SDK 11.0.100 以降、Docker API 1.49 以降（Linux コンテナ、containerd image store）が必要です。出力先には未作成のディレクトリを指定します。

```powershell
./tools/build-image.ps1 -GameId satisfactory -OutputDirectory ./artifacts/satisfactory-build
```

## Proton ランチャーの設定

ICARUS と Alchemy Factory はイメージ内の `/opt/proton-launcher/launcher.json` から実行ファイル、作業ディレクトリ、既定の引数を読みます。Steam の保存先は `HOME`、`STEAM_COMPAT_CLIENT_INSTALL_PATH`、`STEAM_COMPAT_DATA_PATH` から読みます。Docker の環境変数で項目を上書きできます。例えば `GAME_SERVER_LAUNCHER__Arguments__0` は既定の先頭引数、`GAME_SERVER_LAUNCHER__Steam__Home` は Steam のホームを変更します。パスにはコンテナ内の絶対パスを指定してください。

`docker run IMAGE ARG...` として引数を渡すと、その引数列をそのままゲームに渡します。コンテナの停止時には Wine にセッションの終了を要求し、ゲームと Wine の両方が終了するまで待ちます。

## 更新の確認

GitHub Actions は15分ごとに配布元の版とビルド入力を照合します。発行を有効にした環境では、変更したゲームのイメージを事前に用意した非公開パッケージに保存します。手元での起動は各ゲームの Compose を使います。

## ライセンス

自作コードとレシピは MPL-2.0 です。ゲーム本体と第三者コンポーネントには各配布元の利用条件が適用されます。[LICENSE](LICENSE) · [第三者の著作権表示](THIRD-PARTY-NOTICES.txt)
