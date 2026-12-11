# v1.0 検証記録

実施日 2026-12-03  
環境 Windows の Chrome・Edge・Playwright Firefox、Ubuntu 24.04 の WSL 2、Docker Engine 29.10.1、Compose 5.8.1。コンテナは Ruby 3.4.13、Rails 8.1.4.1、Python 3.12.16、PostgreSQL 16.15。3D の性能計測は Chrome と Intel Iris Xe のハードウェア描画で実施。

## テスト結果

| 検証 | 結果 |
| --- | --- |
| Rails モデル・リクエスト・ジョブ・サービス | 19件、150アサーション成功 |
| Rails システムテスト | 1件、5アサーション成功 |
| Python の文法ロード・期待値・再現性・除外設定 | 29件成功、Ruff 成功 |
| JavaScript 単体・ビルド | 2件成功、ESLint・esbuild 成功 |
| Playwright Chrome | 7件成功 |
| Playwright Edge | WebGL と2Dフォールバックの2件成功 |
| Playwright Firefox | WebGL 無効での2Dフォールバック・ソース表示1件成功 |
| Ruby の静的検査と依存監査 | RuboCop、Zeitwerk 成功。Brakeman と bundler-audit の指摘0件 |
| npm および Python 本番依存の監査 | Yarn audit と pip-audit の指摘0件 |

## 受入要件

| ケース | 確認した動作 |
| --- | --- |
| TC-001〜006 | 8言語と TSX の抽出・行番号、部分成功、安定キーと入力ダイジェスト、曖昧な参照の保留 |
| TC-007〜012 | ZIP パス・symlink・CRC・容量の拒否、権限分離、別 Snapshot のソース拒否、集約、エッジの参照整合性 |
| TC-013〜018 | SARIF の行・メソッド対応、診断未取込の区別、文字列のエスケープ、冪等性、タイムアウトの片付け、Git 差分 |
| TC-019〜020 | 2D からのソース閲覧、解析対象 Ruby の副作用が発生しないこと |

Compose で初期管理者を作成し、8言語 ZIP、Git 2コミット、SARIF を実際に投入しました。ワーカーは UID 10001 で起動しました。一時 Docker デーモンの組み込み DNS 制約により、検証時のみ `db` のアドレスを `extra_hosts` で指定しました。

PostgreSQL とソース領域を同時点で取得し、別の空の Compose ボリュームに復元しました。管理者、8言語のソース SHA-256、ノードに対応する SARIF 検出を照合しました。

## 性能

| 条件 | 実測 | 仕様目標 |
| --- | ---: | ---: |
| ZIP 500ファイル、49,500行、解析と永続化 | 7.96秒 | 90秒以内 |
| 1,000ノード、2,000エッジ、初回描画のウォーム中央値 | 16ms | 3秒以内 |
| 同じグラフの回転操作 | 120.0fps | 30fps |
| ウォーム状態のシンボル検索の中央値 | 235ms | 500ms以内 |
| Graph API、1,000ノード、10並列のウォーム p95 | 299ms | 1秒以内 |
| 10,000ノードの表示要求 | 1,000ノードに集約、`truncated=true` | 表示上限内 |

解析と API の性能用データを再現するには、専用の使い捨て DB で `BENCHMARK_DATABASE=isolated bundle exec rails runner test/performance/prepare_benchmark.rb` を実行します。その出力の `graph_snapshot_id` を `BENCHMARK_SNAPSHOT_ID` に設定し、`node test/performance/api_benchmark.cjs` を実行します。ブラウザー性能テストは `RUN_PERFORMANCE=1` と `PLAYWRIGHT_NATIVE_GPU=1` を設定すると有効です。Git E2E には `TEST_MOUNT_PATH` にマウント内のサンプル相対パスを指定します。

[Chrome の探索画面](../output/playwright/universe-chrome.png)
