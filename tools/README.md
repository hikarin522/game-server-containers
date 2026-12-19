# 開発用ツール

Docker Compose で起動する手順はリポジトリの README を参照してください。 [起動手順](../README.md)

## 配布元の版を照合するビルド

版の照合と発行に固有の設定は `tools/release/<ゲームID>.json` にあります。ゲームの `Dockerfile` と `compose.yaml` は `games/<ゲームID>/` にあります。公開ビルドもイメージの定義と共通のビルド引数を同じ Compose のサービス定義から読みます。

配布元で観測した版と取得した本体を照合し、`release-build.json` を出力します。PowerShell 7.5 以降、.NET SDK 11.0.100 以降、Docker API 1.49 以降（Linux コンテナ、containerd image store）と Docker Compose が必要です。リポジトリのルートで、未作成のディレクトリを出力先に指定します。

```powershell
./tools/build-image.ps1 -GameId satisfactory -OutputDirectory ./artifacts/satisfactory-build
```

このコマンドは `probe-versions.ps1` で配布元の版を調べ、`build-fixed-game-image-candidate.ps1` で取得した本体を照合してイメージを作ります。ビルド用のベースイメージは OS やランタイムの版と variant を示すタグで指定し、WineLauncher の Native AOT ビルドには .NET SDK の標準タグ 11.0-aot を使います。Minecraft の本体取得時はベースのタグを digest に解決し、実際にビルドに使った digest を取得証跡に記録します。レシピ、候補イメージのビルド、発行はこのリポジトリで管理します。Takibi は発行済みのイメージを digest と取得証跡で照合し、サービス用にビルドして配備します。

Steam 配布の Satisfactory、Palworld、Valheim、Alchemy Factory、ICARUS は、版の照合・公開用の本体取得・Compose ビルドで [共通の SteamCMD](steamcmd/Dockerfile) を使います。各タイトルの `steam-body` が Steam App ID、対象 OS、必須ファイルを指定します。公開ビルドではダウンロード後に Steam のマニフェストの App ID と build ID を照合し、本体アーカイブの SHA-256 を確認します。Alchemy Factory と ICARUS の WineHQ Wine 11.0 と Xvfb は、公開用ビルドでも各ゲームの `compose.yaml` が参照するサービスをビルドします。互換性のため、公開イメージ ID `ge-proton` と既存の Wine prefix の保存先は維持します。構築元やビルド引数の変更は、その Compose サービスに反映してください。

Minecraft Java は Mojang と PaperMC の配布 API から対象版の JAR を取得し、配布元のハッシュを確認します。Bedrock は Minecraft 公式の Linux サーバー ZIP を使います。[Minecraft 用のビルド定義](minecraft/Dockerfile) は、このリポジトリの Go ソースから対象 CPU 用の起動・管理コマンドをビルドします。起動コマンドは SIGTERM を受けるとゲームの標準入力に `stop` を送り、Bedrock では FIFO からのコンソール入力も転送します。Java 用の `rcon-cli` はコンテナ内の RCON に接続し、設定コンテナが生成するパスワードか `RCON_PASSWORD` を使用します。

Java、Bedrock、Steam の本体は同じ [梱包スクリプト](steamcmd/pack-game-body.sh) で tar.gz にし、ファイルとディレクトリの件数、展開時のバイト数を記録します。公開前には保存したアーカイブを読み直し、その記録と内容が一致することを検証します。さらに完成イメージからゲーム本体の実行ファイルを取り出し、取得アーカイブの対応するファイルと SHA-256 が一致することを確認します。Minecraft Java は Java 25・21 のそれぞれで Vanilla と Paper の両方の `server.jar` を照合します。照合対象は[各ゲームの公開設定](release/) の `verifyFile` に記載しています。

Minecraft Java の同梱クロスプレイプラグインは、対応を確認したゲーム版だけに含めます。新しい正式版に安定版 Paper が出た場合、プラグインの対応確認に先行して Java クライアント用のサーバーをビルドできます。

## WineLauncher の設定

ICARUS と Alchemy Factory のランチャーは、イメージ内の `/opt/wine-launcher/launcher.json` から実行ファイル、作業ディレクトリ、既定の引数を読み、WineHQ の `/opt/wine-stable/bin/wine` にゲームの実行ファイルを渡して起動します。Steam の保存先は `HOME`、`STEAM_COMPAT_CLIENT_INSTALL_PATH`、`STEAM_COMPAT_DATA_PATH` から読みます。

Docker の環境変数で設定を上書きできます。`GAME_SERVER_LAUNCHER__Arguments__0` は既定の先頭引数、`GAME_SERVER_LAUNCHER__Steam__Home` は Steam のホームを変更します。パスにはコンテナ内の絶対パスを指定してください。

`docker run IMAGE ARG...` の引数はゲームにそのまま渡されます。コンテナを停止するとランチャーは Wine にセッションの終了を要求し、ゲームと Wine の両方が終了するまで待ちます。

準備済みの INI が必須のホストは、読み取り専用で配置した INI の絶対パスを `GAME_SERVER_LAUNCHER__PreparedSettings__Path` に指定します。ランチャーは INI が存在して中身があることを確認し、イメージに同梱したゲームの起動定義に従います。このモードではゲームに渡すコマンドライン引数を指定できません。ICARUS ではさらに INI の先頭セクションと `SessionName` を検証し、`/run/icarus/Saved/Config/WindowsServer/ServerSettings.ini` へ権限 `0600` で原子的に配置し、起動引数に同じサーバー名を渡します。Alchemy Factory は `/opt/alchemy-settings/ServerConfig.ini` に配置された INI をそのまま使います。

イメージ内の `/opt/wine-launcher/prepared-settings-sigterm-v1` は、この起動設定と SIGTERM による停止に対応することを示す空ファイルです。正常停止時のランチャーは、Wine への終了要求、ゲームの終了コード 0、wineserver の終了を確認してから `Wine の通常終了を確認しました` を一行で出力します。
