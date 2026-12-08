# ゲームサーバーを Docker で起動する

PowerShell 7.5 以降、.NET SDK 11.0.100 以降、Docker API 1.49 以降（Linux コンテナ、containerd image store）を使用します。初回はゲーム配布元と公開コンテナレジストリへ接続して、専用サーバーをビルドします。

## 起動と停止

このディレクトリで、[Minecraft EULA](https://aka.ms/MinecraftEULA) を確認してから実行します。ゲーマータグには参加する Xbox アカウント名を指定します。

```powershell
./tools/start-local-game.ps1 -GameId minecraft-bedrock -AcceptMinecraftEula -AllowListUsers 'YourGamertag' -DataDirectory ./data/bedrock
docker logs -f game-server-minecraft-bedrock
```

ログに `Server started.` と出たら Bedrock のサーバー追加画面で `127.0.0.1`、ポート `19132` を指定します。LAN 上の別端末から接続するときは初回に `-BindAddress` でホストの LAN 側 IPv4 を指定します。

```powershell
docker stop game-server-minecraft-bedrock
docker start game-server-minecraft-bedrock
```

`-DataDirectory` はゲーム標準の設定とワールドを置くホストディレクトリです。省略時は `artifacts/local-games/<コンテナ名>` を使います。Linux では UID 1000 のユーザーがこのディレクトリを読み書きできるようにしてください。生成された設定ファイルはゲームを停止して編集できます。起動引数やマウント先を変更する場合は停止後に `docker rm <コンテナ名>` を実行してから、同じデータディレクトリで作り直します。

## ゲーム別の起動引数

| `-GameId` | CPU | 公開ポート | 起動時の指定 |
| --- | --- | --- | --- |
| minecraft-bedrock | amd64 | TCP 19132、UDP 19140–19147 | `-AcceptMinecraftEula -AllowListUsers 'Player One','Player Two'` |
| minecraft-java | arm64 | TCP 25565 | `-AcceptMinecraftEula`。既定は Java 21・Minecraft 1.21.11 の Paper。Vanilla は `-JavaVariant vanilla` |
| satisfactory | amd64 | TCP/UDP 7777、TCP 8888 | ゲーム内のサーバーマネージャーから初期設定 |
| alchemy-factory | amd64 | UDP 9877、9878 | 必要に応じて `-Password` |
| palworld | amd64 | UDP 8211 | 必要に応じて `-Password`、`-AdminPassword` |
| valheim | amd64 | UDP 2456、2457 | `-Password` で5文字以上を指定 |
| icarus | amd64 | UDP 17777、27015 | 必要に応じて `-Password`、`-AdminPassword` |

Docker が対象 CPU の Linux イメージを実行できる環境を用意してください。起動時に作成したイメージはローカルに再利用されます。`-ReleasePath` には `tools/build-image.ps1` が生成した `release-build.json` を指定できます。

Java Edition は次のコマンドで起動できます。

```powershell
./tools/start-local-game.ps1 -GameId minecraft-java -ImageId java21 -AcceptMinecraftEula -DataDirectory ./data/java
```

Java 25 で最新の Minecraft を使うには `-ImageId java25` を指定します。Java 25 版のビルドには対象 Minecraft バージョンの安定版 Paper が必要です。

## ビルドだけ実行する

```powershell
./tools/build-image.ps1 -GameId satisfactory -OutputDirectory ./artifacts/satisfactory-build
```

出力先には未作成のディレクトリを指定します。配布元の版を確認し、取得した本体の内容と照合してからイメージを作成します。

## Proton ランチャーの設定

ICARUS と Alchemy Factory はイメージ内の `/opt/proton-launcher/launcher.json` から実行ファイル、作業ディレクトリ、既定の引数を読みます。Steam の保存先は `HOME`、`STEAM_COMPAT_CLIENT_INSTALL_PATH`、`STEAM_COMPAT_DATA_PATH` から読みます。Docker の環境変数で項目を上書きできます。例えば `GAME_SERVER_LAUNCHER__Arguments__0` は既定の先頭引数、`GAME_SERVER_LAUNCHER__Steam__Home` は Steam のホームを変更します。パスにはコンテナ内の絶対パスを指定してください。

`docker run IMAGE ARG...` として引数を渡すと、その引数列をそのままゲームに渡します。コンテナの停止時には Wine にセッションの終了を要求し、ゲームと Wine の両方が終了するまで待ちます。

## ライセンス

自作コードとレシピは MPL-2.0 です。ゲーム本体と第三者コンポーネントには各配布元の利用条件が適用されます。[LICENSE](LICENSE) · [第三者の著作権表示](THIRD-PARTY-NOTICES.txt)
