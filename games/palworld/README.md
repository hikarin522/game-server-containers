# Palworld

そのまま起動できます。参加パスワードを設ける場合は、初回起動前にこのディレクトリの `.env` で `SERVER_PASSWORD` を指定します（最大 32 文字）。管理者パスワードは `ADMIN_PASSWORD` で指定できます（16〜64 文字）。どちらも半角英数字、`_`、`-` が使えます。管理者パスワードを省略すると初回に自動生成されます。[共通の起動手順](../../README.md#起動)

## サーバーに参加する

「マルチプレイに参加する（専用サーバー）」を開きます。同じ PC からはサーバー一覧の下の欄に `127.0.0.1:8211` を入力して接続します。求められたら参加パスワードを入力します。サーバーは amd64 用で、UDP 8211 を使用します。

## 設定を変更する

`docker compose stop server` で停止し、`data/saved/Config/LinuxServer/PalWorldSettings.ini` の `OptionSettings` を編集してから `docker compose up -d` で起動します。サーバー名は `ServerName`、参加パスワードは `ServerPassword`、管理者パスワードは `AdminPassword` です。`.env` のパスワードは INI を初めて作成するときに使います。

## RCON で接続中のプレイヤーを確認する

サーバーを起動してから、このディレクトリで次を実行します。

```sh
docker compose run --rm --no-deps rcon ShowPlayers
```

初回に作る `PalWorldSettings.ini` では RCON が有効です。既存の設定を使う場合は、停止中に `OptionSettings` の `AdminPassword` に管理者パスワードを設定し、`RCONEnabled=True` にしてサーバーを再起動してください。クライアントはこの INI からパスワードと `RCONPort`（省略時は `25575`）を読み取り、サーバーコンテナのループバックへ接続します。ホストへのポート公開やコマンドラインでのパスワード指定は不要です。

Pocketpair は RCON を非推奨とし、将来の廃止を予告しています。[公式 RCON ガイド](https://docs.palworldgame.com/ja/api/rcon/)・[コマンド一覧](https://docs.palworldgame.com/settings-and-operation/commands/) · [共通の RCON 案内](../../README.md#rcon-を使う)

## Windows Steam 版のワールドを移す

ホストの `data/saved/SaveGames/` にワールドとプレイヤーデータ、`data/saved/Config/LinuxServer/` にサーバー設定を保存します。`DATA_DIRECTORY` を指定した場合は `data/` をそのパスに読み替えてください。ログなど `Pal/Saved` 内の他のファイルは Compose の名前付きボリューム `saved` に保存します。

ワールドをコピーする前に、[移行前の準備](../../README.md#ローカルセーブを移行する前に)を確認してください。

シングルプレイや招待コードで遊んだワールドを専用サーバーに移せます。元のホストは専用サーバーで別のプレイヤー ID を使うため、コピーだけでは元のキャラクターを引き継げず、参加時に新しく作成します。[専用サーバーの公式ガイド](https://docs.palworldgame.com/getting-started/about-server/) · [ホストのキャラクターとセーブ移行の解説](https://winternode.com/help/games/palworld/setup/import-your-palworld-world)

1. エクスプローラーで `%LOCALAPPDATA%\Pal\Saved\SaveGames\<Steam ID>\` を開き、対象ワールドの英数字のフォルダーを探します。中に `Level.sav` とプレイヤーデータの `Players/` があることを確認します。
2. 専用サーバーを一度起動して初期設定を生成し、停止します。ワールドのフォルダーを名前を保ったまま `data/saved/SaveGames/0/` にコピーします。`PalWorldSettings.ini` の設定を使う場合は、コピー対象から `WorldOption.sav` を外します。
3. `data/saved/Config/LinuxServer/GameUserSettings.ini` の `DedicatedServerName` に、コピーしたフォルダー名を大文字・小文字も含めて正確に指定します。`docker compose up -d` で起動し、参加して拠点が引き継がれたことを確認します。
