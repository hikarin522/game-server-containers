# Satisfactory

初回の設定は起動後にゲーム内で行います。amd64 用のサーバーで、TCP/UDP 7777 と TCP 8888 を使用します。[共通の起動手順](../../README.md#起動)

## サーバーに参加する

1. ゲームのメインメニューで「サーバーマネージャー」から「サーバーを追加」を選びます。
2. 同じ PC からはアドレスに `127.0.0.1`、ポートに `7777` を入力します。
3. 初回は登録したサーバーを選び、サーバー名と管理者パスワードを設定します。必要に応じて参加パスワードも設定します。

## 設定を変更する

稼働中にサーバーマネージャーから名前やパスワードを変更できます。設定は `data/home/.config/Epic/FactoryGame/Saved/SaveGames/ServerSettings.7777.sav` に保存されます。ホストと共有する設定フォルダーは `data/configs/` とこの `SaveGames/` ディレクトリです。[専用サーバーガイド](https://satisfactory.wiki.gg/wiki/Dedicated_servers#Configuration)

Mods はホストの `data/mods/` とコンテナの `/opt/satisfactory/FactoryGame/Mods/` で共有します。Satisfactory Mod Manager に `data/mods/` だけを登録しても、サーバー本体を検出できないため管理できません。Mod Manager の専用サーバー手順に従ってサーバー本体を登録し、Mod の配置先がこの Mods ディレクトリになるよう設定してください（[Mod Manager の専用サーバー手順](https://docs.ficsit.app/satisfactory-modding/latest/ForUsers/DedicatedServerSetup.html)）。`Saved` 内のログなどは Docker の名前付きボリュームに保存され、ホストとは共有しません。

## Windows のローカルセーブを使う

[移行前の準備](../../README.md#ローカルセーブを移行する前に)でバックアップを用意し、アップロードは専用サーバーを起動した状態で行います。

1. Windows のセーブは `%LOCALAPPDATA%\FactoryGame\Saved\SaveGames\<プレイヤーID>\` にあります。ゲーム内で移したい工場を保存し、セッション名とセーブ名を控えます。
2. サーバーを起動し、ゲーム内のサーバーマネージャーに管理者としてログインします。「セーブの管理（Manage Saves）」でアップロードを選び、控えたローカルセーブを送ります。
3. アップロードしたセーブを読み込み、参加して工場の状態を確認します。この Compose でサーバー側のワールドが保存される場所は `data/saved/SaveGames/server/` です。Linux 専用サーバー設定は `data/saved/Config/LinuxServer/` に保存されます。ログなど、その他の `Saved` データと `/home/steam` は Docker の名前付きボリューム内に置き、ホストとは共有しません。

[公式 Wiki のセーブの場所](https://satisfactory.wiki.gg/wiki/Save_game) · [サーバーへのアップロード](https://satisfactory.wiki.gg/wiki/Dedicated_servers#Loading_a_save_file)
