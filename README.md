# Code Universe

Code Universe は Ruby、Java、C、C++、C#、Python、JavaScript、TypeScript、Rust のソース構造を探索するセルフホスト型のアプリです。ZIP または登録済みの読み取り専用ディレクトリから Snapshot を作り、3D と一覧でファイル・シンボル・静的な関係を確認できます。ローカル Git の版間比較、SARIF 2.1.0 の検出表示、概要の JSON／CSV 出力に対応します。

## Windows の起動用 EXE

`CodeUniverse.exe` は既定の WSL 2 ディストリビューションにある Docker Engine を優先して使います。Docker Desktop の契約やインストールは不要です。

1. 既定の WSL 2 ディストリビューションが Ubuntu 24.04 の場合は、Ubuntu のターミナルで次の初回セットアップを実行します。Docker Engine と Compose を設定済みであれば、次に進みます。

   ```bash
   sudo apt-get update
   sudo apt-get install docker.io docker-compose-v2 docker-buildx
   sudo systemctl enable --now docker
   ```

   `docker info` でソケットの権限エラーが出る場合は、Ubuntu の管理者に現在の WSL ユーザーへの Docker 利用権限の付与を依頼してください。

2. `compose.yaml` と同じフォルダーにある `CodeUniverse.exe` をダブルクリックします。初回は `.env` を作成し、Docker イメージを取得・ビルドします。
3. 管理者の入力が求められたら、メールアドレスと12文字以上のパスワードを指定します。起動が完了すると既定のブラウザーでログイン画面が開きます。既存の `.env` と管理者アカウントは再起動時にも使われます。

既定のアドレスは `http://127.0.0.1:3000` です。WSL で起動した場合は、利用中にランチャーのウィンドウを開いたままにしてください。コンテナーを停止するには、プロジェクトフォルダーで `wsl.exe --exec docker compose stop` を実行します。

ランチャーを再ビルドしてテストするには、PowerShell から `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\launcher\build.ps1 -Test` を実行します。

## Docker Compose で起動

Linux x86_64 の Docker Engine と Compose を使います。WSL 2 上の Linux 環境でも実行できます。

1. `.env.example` を `.env` にコピーし、`POSTGRES_PASSWORD` と `SECRET_KEY_BASE` を設定します。ローカル確認の例です。

   ```bash
   mkdir -p repos
   cp .env.example .env
   openssl rand -hex 24
   openssl rand -hex 64
   ```

2. イメージを作成し、データベースを初期化します。

   ```bash
   docker compose build web
   docker compose up -d --wait db
   docker compose run --rm web bundle exec rails db:prepare
   ```

3. 管理者を作成し、パスワード入力欄に12文字以上の値を入力します。

   ```bash
   docker compose run --rm -e CODE_UNIVERSE_ADMIN_EMAIL=admin@example.com \
     web bundle exec rails code_universe:create_admin
   docker compose up -d --wait --no-build web jobs
   ```

4. [http://127.0.0.1:3000](http://127.0.0.1:3000) でログインします。`WEB_PORT` を設定した場合はそのポートを使います。

## 試す

- 「プロジェクトを作成」で「Windows のフォルダーを選択」を押し、Windows のダイアログで対象を選びます。既定のブラウザーにフォルダーが選択済みの作成画面が開きます。解析時は元フォルダーを読み取り専用で参照し、解析結果とスナップショットを保存します。ZIP を使う場合は「入力元」を「ZIP ファイル」に切り替え、作成済みの ZIP を選びます。
- ブラウザーのボタンが開かない場合は、`CodeUniverseFolder.exe` をダブルクリックしてフォルダーを選べます。ブラウザーから開くには、初回に PowerShell で `.\CodeUniverseFolder.exe --register-browser` を実行します。
- 管理者で新規プロジェクトを作成し、`test/fixtures/files/sample-multilang.zip` を登録して「解析を開始」を押します。完了したら「宇宙ビュー」を開きます。
- 「SARIF 検出結果」から `test/fixtures/files/sample.sarif` を取り込みます。検出位置をクリックするとコードの6行目に移動します。
- Git の例は `bash bin/sample-history repos/sample-history` で作成できます。「管理」の「登録済みソース」で「許可済みフォルダーを選ぶ」を開き、`sample-history` を選んで登録します。登録済みディレクトリのプロジェクトを作り、Git 履歴から2コミットを解析して比較を開きます。
- 「管理」で閲覧者を作成できます。閲覧者はプロジェクト、グラフ、コード、履歴、SARIF 結果を参照できます。

## 開発

Ruby 3.4.13、Node.js 22、Python 3.12、uv、PostgreSQL 16 以降を使います。ローカル PostgreSQL への接続は `PGHOST`、`PGPORT`、`PGUSER`、`PGPASSWORD` を設定し、接続ユーザーには開発用・テスト用 DB の作成権限を付与します。

```bash
bash bin/setup
CODE_UNIVERSE_ADMIN_EMAIL=admin@example.com bundle exec rails code_universe:create_admin
bundle exec rails server
```

別シェルで `bundle exec ruby bin/jobs start` を起動します。Playwright の実行には `corepack yarn playwright install chromium` と、検証用アプリへの `APP_URL` および `TEST_ADMIN_EMAIL`、`TEST_ADMIN_PASSWORD` を指定します。全チェックは `bash bin/ci` です。

- [運用手順](OPERATIONS.md)
- [REST API 契約](docs/api-contract.md)
- [Tree-sitter 採用記録](docs/adr/001-parser-stack.md)
- [サンプル](docs/fixtures.md)
- [受入検証と性能計測の結果](docs/verification.md)
