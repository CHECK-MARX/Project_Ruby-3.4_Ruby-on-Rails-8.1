# サンプルと検証

- `analyzer/tests/fixtures` は9言語の構文サンプルです。`analyzer/tests/golden_symbols.json` に抽出するシンボルと行番号を固定しています。
- `test/fixtures/files/sample-multilang.zip` は8言語をまとめたアップロード用 ZIP です。
- `test/fixtures/files/sample.sarif` は Java のメソッドに対応する合成 SARIF です。文字列を HTML として評価していないことも検証します。
- `bash bin/sample-history repos/sample-history` は既存のパスが存在しない場合にだけ、2コミットの合成 Git 履歴を作成します。
- `test/integration` および `test/services` は Rails API、権限、ZIP、Git、SARIF、容量制限と失敗時の片付けを検証します。
- `test/system/universe.spec.js` は Playwright の実ブラウザー検証です。`APP_URL` と検証用アカウントを設定した環境で実行します。
- [受入検証と性能計測の実測値](verification.md)
