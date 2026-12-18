# ゲームサーバーを Docker Compose で起動する

Linux コンテナを実行できる Docker と Docker Compose で、専用サーバーを自分の PC にビルドして起動できます。ホストに PowerShell や .NET SDK は不要です。初回はゲーム本体と依存ファイルを配布元から取得します。

## 起動

リポジトリ全体を取得し、遊ぶゲームのディレクトリを開きます。以下は Satisfactory の例です。[初回起動前の設定](#初回起動前の設定)が必要なゲームは、先に同じディレクトリに `.env` を作成します。

```sh
cd games/satisfactory
docker compose up -d
docker compose logs -f server
```

ログで起動を確認したら、下表からゲームごとの接続手順と設定を確認してください。Ctrl+C でログ表示を閉じても、サーバーは動き続けます。

| ゲーム | CPU | 公開ポート | 起動前に必要な設定 |
| --- | --- | --- | --- |
| [Minecraft Java Edition](games/minecraft-java/README.md) | amd64 / arm64 | TCP 25565 | EULA への同意 |
| [Minecraft Bedrock Edition](games/minecraft-bedrock/README.md) | amd64 | TCP 19132、UDP 19140–19147 | EULA への同意、Xbox ゲーマータグ |
| [Satisfactory](games/satisfactory/README.md) | amd64 | TCP/UDP 7777、TCP 8888 | なし |
| [Alchemy Factory](games/alchemy-factory/README.md) | amd64 | UDP 9877、9878 | なし |
| [Palworld](games/palworld/README.md) | amd64 | UDP 8211 | なし |
| [Valheim](games/valheim/README.md) | amd64 | UDP 2456、2457 | 参加パスワード |
| [ICARUS](games/icarus/README.md) | amd64 | UDP 17777、27015 | なし |

Docker ホストと異なる CPU のイメージをビルド・実行するには、その CPU のエミュレーションに対応した Docker 環境が必要です。

イメージだけを作る場合は `docker compose build server` を実行します。配布元の版を照合するビルドや Proton の設定は、開発者向けの手順を参照してください。 [開発用ツール](tools/README.md)

## 初回起動前の設定

上表で必要な設定を確認し、各ゲームの手順に従って `compose.yaml` と同じディレクトリの `.env` に、1 行ずつ `名前=値` を書きます。既定では、サーバーを起動した PC から `127.0.0.1` で接続できます。

LAN 内の別端末から接続する場合は、起動前に `BIND_ADDRESS=192.168.1.20` のように Docker ホストの LAN 側 IPv4 を指定し、接続する端末でもその IPv4 を使います。

Alchemy Factory、Palworld、Valheim、Satisfactory、ICARUS は、起動時に公式 PowerShell コンテナでデータ保存先のディレクトリを準備します。

## 起動後に設定を変更する

設定ファイルを編集する場合は、ゲームのディレクトリで `docker compose stop server` を実行し、編集後に `docker compose up -d` で起動します。設定ファイルの場所やゲーム内で変更できる項目は、上表の各ゲームの手順に記載しています。

### Minecraft の設定ファイルを編集する

Minecraft の Docker ボリューム内にあるファイルは、停止中でも `docker compose cp` で取り出して編集できます。以下は `server.properties` の例です。編集時は元のファイル形式と改行を維持します。

```sh
docker compose stop server
docker compose cp server:/data/server.properties ./server.properties
# 手元の server.properties を編集する
docker compose cp ./server.properties server:/data/server.properties
docker compose run --rm --no-deps --entrypoint chown configure 1000:1000 /data/server.properties
docker compose up -d
```

## 停止と保存先

```sh
docker compose stop
docker compose start
```

Minecraft の設定とワールドはゲーム別の Docker ボリューム `data` に保存します。ICARUS は設定とプロスペクトをホストの `data/` に、それ以外を Docker ボリュームに保存します。他のゲームは各ゲームディレクトリの `data/` に保存します。ホスト側の保存先は初回起動前に `DATA_DIRECTORY` で変更できます。

`docker compose down` でもデータは残ります。`docker compose down -v` は Compose が管理するボリュームも削除します。Minecraft ではワールドと設定、ICARUS ではボリューム内の進行データなどが削除されます。[ICARUS の保存先とバックアップ](games/icarus/README.md#保存先とバックアップ)

### ローカルセーブを移行する前に

1. 元のゲームでセーブして終了し、Windows 側のセーブを別の場所にバックアップします。コピー元には元のデータを残してください。
2. 新しいサーバーでは各ゲームの初期設定を済ませ、一度起動して保存先を用意します。稼働中のサーバーではプレイヤーが退出し、保存が完了してから停止します。コピー先に既存のワールドがある場合は、その保存先も別にバックアップします。
3. 停止中に各ゲームの手順でファイルをコピーします。ゲーム内のインポート機能を使う場合は、その手順に従ってください。Linux のホストでは、コピー先の権限を同じ場所の既存ファイルに合わせ、コンテナの実行ユーザーが読み書きできることを確認します。
4. 起動後、移したワールドを開いて進行状況を確認します。別のワールドが開いた場合はプレイを中断し、選択したセーブと配置先を確認してください。

## ライセンス

自作コードとレシピは MPL-2.0 です。ゲーム本体と第三者コンポーネントには各配布元の利用条件が適用されます。 [LICENSE](LICENSE) · [第三者の著作権表示](THIRD-PARTY-NOTICES.txt)
