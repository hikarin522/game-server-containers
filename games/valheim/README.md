# Valheim

初回起動前に、このディレクトリの `.env` に `SERVER_PASSWORD=参加パスワード` を記入します。値には半角英数字、`_`、`-` からなる 5〜32 文字を使います。[共通の起動手順](../../README.md#起動)

## サーバーに参加する

Steam 版で「ゲームに参加」からサーバーを追加します。同じ PC からは `127.0.0.1:2456` を入力し、`.env` に設定した参加パスワードで参加します。既定のサーバー名は `Valheim Server` です。サーバーは amd64 用で、UDP 2456・2457 を使用します。

## 設定を変更する

`docker compose stop server` で停止し、設定を編集してから `docker compose up -d` で起動します。

- 参加パスワードは `.env` の `SERVER_PASSWORD`、サーバー名は [compose.yaml](compose.yaml) の `command` にある `-name` の値で変更します。
- 管理者、参加禁止、参加許可のリストは、それぞれ `data/config/adminlist.txt`、`data/config/bannedlist.txt`、`data/config/permittedlist.txt` です。[専用サーバーガイド](https://www.valheimgame.com/support/a-guide-to-dedicated-servers/)

ワールドと設定の永続データは `data/config/` に保存されます。サーバーは `-savedir /config` を使用し、このディレクトリだけをホストと共有します。

## Windows Steam 版のワールドを移す

[移行前の準備](../../README.md#ローカルセーブを移行する前に)を済ませ、`docker compose stop server` で専用サーバーを停止してからワールドをコピーします。

1. ゲームのワールド選択で「セーブを管理」を開き、対象がクラウドにある場合は「ローカルに移動」を選びます。エクスプローラーで `%USERPROFILE%\AppData\LocalLow\IronGate\Valheim\worlds_local\` を開きます。
2. 対象ワールドのフォルダーを中身ごと `data/config/worlds_local/` にコピーします。旧形式で同名の `.db` と `.fwl` が並んでいる場合は、その 2 ファイルをセットでコピーします。
3. [compose.yaml](compose.yaml) の `command` にある `-world` の次の値を、コピーしたフォルダー名（旧形式では拡張子を除いたファイル名）に合わせます。既定値は `LocalWorld` です。`docker compose up -d` で起動し、参加して建物などを確認します。

[公式の専用サーバー設定](https://www.valheimgame.com/support/a-guide-to-dedicated-servers/) · [現行形式と旧形式のワールド移行手順](https://winternode.com/help/games/valheim/setup/import-your-valheim-world)
