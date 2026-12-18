# Alchemy Factory

そのまま起動できます。参加パスワードを設ける場合は、初回起動前にこのディレクトリの `.env` で `SERVER_PASSWORD` を指定します。使用できる文字は半角英数字、`_`、`-` で、最大 32 文字です。[共通の起動手順](../../README.md#起動)

## サーバーに参加する

Steam 版のメインメニューで「マルチプレイロビー」を開き、同じ PC からは IPv4 アドレス `127.0.0.1` とポート `9877` で直接接続します。求められたら参加パスワードを入力します。サーバーは amd64 用で、ゲーム通信に UDP 9877、サーバー検索に UDP 9878 を使用します。[開発元の専用サーバーガイド](https://steamcommunity.com/sharedfiles/filedetails/?id=3797831446)

## 設定を変更する

`docker compose stop server` で停止し、`data/settings/ServerConfig.ini` を編集してから `docker compose up -d` で起動します。サーバー名は `server_name`、参加パスワードは `server_password`、最大人数は `max_clients` です。`.env` のパスワードは INI を初めて作成するときに使います。

## Windows のワールドを移行する

ホストに保存するのはワールドの `data/saved/SaveGames/` と専用サーバー設定の `data/settings/` です。コンテナ内のワールド保存先は `/opt/alchemy-server/AlchemyFactory/Saved/SaveGames/` です。`DATA_DIRECTORY` を変更した場合は `data/` をそのパスに読み替えます。ログなど `Saved` の残りと Proton・Steam の実行環境は、Compose の名前付きボリューム `saved`、`proton`、`steam` に保存します。[Compose のマウント設定](compose.yaml)・[イメージ内の保存先](Dockerfile)

1. [移行前の準備](../../README.md#ローカルセーブを移行する前に)を済ませ、Windows のエクスプローラーで `%LOCALAPPDATA%\AlchemyFactory\Saved\SaveGames` を開きます。協力プレイのワールドは、ホストとして遊んでいた PC から取得します。[Windows の保存先](https://steamcommunity.com/app/3669570/discussions/0/750542279460069987/)
2. 移したいワールドのフォルダを、名前と中のセーブファイルの構成を保ったまま、サーバーの `data/saved/SaveGames/` 直下にコピーします。[専用サーバーのワールド構成](https://zap-hosting.com/en/help/articles/alchemy-factory-common-issues)・[セーブの持ち込み手順](https://respawnhost.com/en/wiki/games/alchemy-factory/alchemy-factory-savegame/)
3. `docker compose up -d` で起動して参加し、元の工場や進行状況が読み込まれたことを確認します。この Compose では Windows のローカルセーブからの復元は実機未検証です。複数のワールドがある場合にどれが選ばれるかも未確認です。
