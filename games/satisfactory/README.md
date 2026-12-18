# Satisfactory

初回の設定は起動後にゲーム内で行います。amd64 用のサーバーで、TCP/UDP 7777 と TCP 8888 を使用します。[共通の起動手順](../../README.md#起動)

## サーバーに参加する

1. ゲームのメインメニューで「サーバーマネージャー」から「サーバーを追加」を選びます。
2. 同じ PC からはアドレスに `127.0.0.1`、ポートに `7777` を入力します。
3. 初回は登録したサーバーを選び、サーバー名と管理者パスワードを設定します。必要に応じて参加パスワードも設定します。

## 設定を変更する

稼働中にサーバーマネージャーから名前やパスワードを変更できます。設定は `data/home/.config/Epic/FactoryGame/Saved/SaveGames/ServerSettings.7777.sav` に保存されます。[専用サーバーガイド](https://satisfactory.wiki.gg/wiki/Dedicated_servers#Configuration)

## Windows のローカルセーブを使う

[移行前の準備](../../README.md#ローカルセーブを移行する前に)でバックアップを用意し、アップロードは専用サーバーを起動した状態で行います。

1. Windows のセーブは `%LOCALAPPDATA%\FactoryGame\Saved\SaveGames\<プレイヤーID>\` にあります。ゲーム内で移したい工場を保存し、セッション名とセーブ名を控えます。
2. サーバーを起動し、ゲーム内のサーバーマネージャーに管理者としてログインします。「セーブの管理（Manage Saves）」でアップロードを選び、控えたローカルセーブを送ります。
3. アップロードしたセーブを読み込み、参加して工場の状態を確認します。この Compose でサーバー側のワールドが保存される場所は `data/home/.config/Epic/FactoryGame/Saved/SaveGames/server/` です。

[公式 Wiki のセーブの場所](https://satisfactory.wiki.gg/wiki/Save_game) · [サーバーへのアップロード](https://satisfactory.wiki.gg/wiki/Dedicated_servers#Loading_a_save_file)
