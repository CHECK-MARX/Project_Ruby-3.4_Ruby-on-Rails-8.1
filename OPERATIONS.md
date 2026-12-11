# Code Universe 運用手順

## 起動と更新

起動は [README](README.md) を参照してください。初回作成した管理者でログインし、管理画面から閲覧者と許可済みソースを登録できます。主な運用イベントは管理画面の操作履歴、個別解析結果はプロジェクト画面の診断、ジョブの相関情報は `docker compose logs jobs` の `snapshot_id` で確認します。

本番では HTTPS を終端するリバースプロキシを用意し、`APP_HOST` を公開ホスト名に、`ASSUME_SSL=true` と `FORCE_SSL=true` を設定します。プロキシにも ZIP 上限に multipart の余裕を加えたリクエスト上限を設定します。`POSTGRES_PASSWORD` と `SECRET_KEY_BASE` は環境のシークレットとして保存します。

更新時はリリースノートとロックファイルを確認し、`bundle exec bundler-audit check --update`、`corepack yarn audit`、`uv export --locked` の依存一覧を利用する SCA を実行します。その後にバックアップを作成し、候補イメージでマイグレーションと受入テストを行います。

## ソースと容量

`REPOS_PATH` は管理者が管理するディレクトリです。Compose は内部の `/repos` に読み取り専用でマウントします。登録にはルートからの相対パスを使います。Git 履歴の対象は自身の `.git` とオブジェクトを持つローカルリポジトリです。

Windows のフォルダー選択では、選んだフォルダーだけを `compose.override.yaml` で Web とワーカーに読み取り専用でマウントします。このファイルは端末固有の設定です。フォルダー指定のプロジェクトは、解析のたびに元フォルダーを読みます。プロジェクト作成時の ZIP は生成せず、解析時には従来どおりスナップショットを保存します。

| 設定 | 既定値 |
| --- | --- |
| `CODE_UNIVERSE_ARCHIVE_LIMIT` | ZIP 100 MiB |
| `CODE_UNIVERSE_TOTAL_SOURCE_LIMIT` | 500 MiB |
| `CODE_UNIVERSE_FILE_LIMIT` | 20,000 ファイル |
| `CODE_UNIVERSE_SINGLE_FILE_LIMIT` | 2 MiB |
| `CODE_UNIVERSE_ANALYZER_TIMEOUT` | 120 秒 |
| `CODE_UNIVERSE_GRAPH_NODE_LIMIT` | 最大 3,000 ノード |
| Snapshot 保存期間 | 30 日、管理画面で 1〜365 日 |

SARIF のアップロード上限は25 MiBです。最後の Snapshot を削除すると、そのプロジェクトの元 ZIP も削除されます。再解析する場合はプロジェクト画面から ZIP を再登録します。失敗した解析は「再試行」で新しい要求として実行します。停止で中断された処理は定期ジョブが失敗状態へ移行します。

## バックアップと復元

更新を止めた同じ時点の PostgreSQL と Snapshot ストレージを保存します。マウント元のリポジトリは、その管理側で別途保全します。

```bash
docker compose stop web jobs
docker compose exec -T db pg_dump -Fc -U code_universe code_universe > database.dump
docker compose run --no-deps --rm -T web tar -C /var/lib/code-universe -cf - . > snapshots.tar
docker compose up -d --no-build web jobs
```

復元の確認には別の Compose プロジェクト名、ポート、空のボリュームを使用します。DB を起動してダンプを `pg_restore` で復元し、ストレージアーカイブを `tar -xf -` で同じ場所に展開します。アプリ起動後に管理者ログイン、既存 Snapshot、コード行、SARIF を確認し、復元確認日を記録します。

## 隔離とアクセス

Web と jobs は非rootで起動し、内部の DB ネットワークを共有します。jobs は内部ネットワークだけに接続し、読み取り専用ルート、capability の削除、CPU・メモリ・PID の上限を設定しています。取り込んだコードは AST として読み取り、元の Git 設定、フックやプロジェクトのコマンドは実行しません。Web がソースを返すのは認証付きのファイルID指定 API の行範囲だけです。パーサー実行環境の分離境界はジョブコンテナです。
