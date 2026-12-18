# ICARUS の専用サーバー

## 初回の設定と起動

そのまま起動できます。パスワードを指定する場合は、起動前にこのディレクトリの `.env` に設定します。使える文字は半角英数字、`_`、`-` です。

- `SERVER_PASSWORD` は参加用です。最大 32 文字で、未指定の場合は参加パスワードなしです。
- `ADMIN_PASSWORD` は管理者用です。16〜64 文字で指定します。未指定の場合は初回に自動生成され、下記の設定ファイルに保存されます。

このディレクトリで [共通の起動手順](../../README.md#起動) を実行します。初回の起動処理でデータ保存先と設定ファイルを作成します。

## Steam のお気に入りから参加する

ゲーム内の「直接接続」で見つからない場合は、Steam の「お気に入り」から探せます。

1. Steam の「表示」→「ゲームサーバー」→「お気に入り」を開き、「＋」で `127.0.0.1:27015` を追加します。LAN 内の別の PC からは、[初回起動前の設定](../../README.md#初回起動前の設定)で公開した Docker ホストの LAN 側 IPv4 に `127.0.0.1` を置き換えます。
2. ICARUS でキャラクターを選び、「セッションに参加」→「専用サーバー」→「お気に入り」を開きます。サーバー名の検索欄を空にして一覧を更新します。
3. 一覧に表示された `ICARUS Server`（サーバー名を変更した場合はその名前）を選び、参加の確認画面で「はい」を選びます。パスワードを求められたら、参加用のパスワードを入力します。

## 起動後の設定

初期設定後は [サーバーを停止](../../README.md#起動後に設定を変更する)して `data/runtime/Saved/Config/WindowsServer/ServerSettings.ini` を編集し、再起動します。`DATA_DIRECTORY` を指定している場合は `data/` をそのパスに読み替えます。

| 設定 | 項目 |
| --- | --- |
| サーバー名 | `SessionName` |
| 参加パスワード | `JoinPassword` |
| 管理者パスワード | `AdminPassword` |
| 最大人数 | `MaxPlayers` |

## Windows のプロスペクトを移行する

ワールドの保存先はホストの `data/runtime/Saved/PlayerData/DedicatedServer/Prospects/` です。コンテナからは `/run/icarus/Saved/PlayerData/DedicatedServer/Prospects/` に見えます。[Compose のマウント設定](compose.yaml)・[ランチャーの保存先](launcher.json)

1. [移行前の準備](../../README.md#ローカルセーブを移行する前に)を済ませます。Windows のエクスプローラーで `%LOCALAPPDATA%\Icarus\Saved\PlayerData` を開き、自分の Steam ID のフォルダにある `Prospects` から移したいプロスペクトの `.json` を選びます。
2. **ファイル名と JSON の内容を一切変更せず**、元のファイルをサーバーの `Prospects/` 直下にコピーします。RocketWerkz は改名や編集で復旧不能になる場合があると案内しています。[公式の移行手順](https://github.com/RocketWerkz/IcarusDedicatedServer/wiki/Migrating-prospect-from-local-Icarus)
3. `docker compose up -d` で起動し、ロビーで移行したプロスペクトを選びます。起動時に自動で開く場合は、起動前に `ServerSettings.ini` の `[/Script/Icarus.DedicatedServerSettings]` に `LoadProspect=セーブ名` を指定します。セーブ名は元のファイル名から末尾の `.json` を除いたものです。[公式のロード設定](https://github.com/RocketWerkz/IcarusDedicatedServer/wiki/Server-Config-%26-Launch-Parameters#loadprospect)

## 保存先とバックアップ

ホストから直接扱うのは次の2か所です。`DATA_DIRECTORY` を指定した場合は `data/` をそのディレクトリに読み替えます。

| 内容 | ホスト側の保存先 |
| --- | --- |
| サーバー設定 | `data/runtime/Saved/Config/` |
| プロスペクト（ワールド） | `data/runtime/Saved/PlayerData/DedicatedServer/Prospects/` |

残りは Compose プロジェクトの名前付きボリュームに保存します。`runtime` には `Saved/PlayerData/DedicatedServer/Accolades.json` などの進行データとログ、`proton` と `steam` には各実行環境のデータが入ります。Windows の Docker Desktop で同じワールドへの再参加を各構成で1回測ったところ、サーバーログの最終 Talent から次の P2P までの間隔は、`PlayerData` 全体を Windows と共有すると約56秒、共有を上表の2か所に絞ると約1.2秒でした。

完全にバックアップするには、プレイヤー退出後に `docker compose stop server` で停止し、上表の2ディレクトリと3ボリュームを同じ時点で保存します。ボリュームは Linux の所有者・権限とシンボリックリンクを保持して保存してください。`docker compose down -v` は3ボリュームを削除するため、通常の停止には `docker compose stop` を使います。

### 旧 Compose のホスト保存から移行する

以前の構成で `data/runtime`、`data/proton`、`data/steam` をすべてホストに保存していた場合は、プレイヤー退出後に**旧構成のまま**サーバーを停止し、3ディレクトリをバックアップします。新しい Compose も同じ `DATA_DIRECTORY` を使えば、設定とプロスペクトは元の場所を引き続き参照します。

新構成で最初にゲームを起動する前に、次のコマンドで旧データを**新規の**ボリュームへコピーします。`games/icarus` で実行し、保存先を変更していた場合は `./data` を旧保存先に置き換えてください。引き続きホストに置く2ディレクトリはコピー対象から除いています。

```sh
docker compose run --rm --no-deps --volume "./data:/old:ro" --entrypoint bash init-data -euo pipefail -c '
tar -C /old/runtime --exclude=./Saved/Config --exclude=./Saved/PlayerData/DedicatedServer/Prospects -cf - . | tar -C /data/runtime -xpf -
cp -a /old/proton/. /data/proton/
cp -a /old/steam/. /data/steam/
'
```

正常終了したら `docker compose up -d` で起動し、以前のプロスペクトと進行状況を確認します。既に新構成で遊んでいる場合は、停止後に両側のデータを照合し、残したい進行を確認してから移行してください。
