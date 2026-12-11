# ADR-001 — Tree-sitter 文法の配布と実行環境

日付 2026-12-03  
状態 採用

## 背景

設計書 v1.0 は Python 3.12 で8言語を解析し、解析実行時に外部通信を行わないことを求めている。

## 決定

Tree-sitter の Python バインディングと、各文法が配布するコンパイル済み wheel を使用する。パッケージ版と配布ファイルのハッシュは `analyzer/uv.lock` に固定する。本番イメージのビルドでインストールし、解析時はローカルにある文法をロードする。

| 言語 | モジュール | 文法エントリポイント |
| --- | --- | --- |
| Ruby | `tree_sitter_ruby` | `language()` |
| Java | `tree_sitter_java` | `language()` |
| C | `tree_sitter_c` | `language()` |
| C++ | `tree_sitter_cpp` | `language()` |
| C# | `tree_sitter_c_sharp` | `language()` |
| Python | `tree_sitter_python` | `language()` |
| JavaScript／JSX | `tree_sitter_javascript` | `language()` |
| TypeScript／TSX | `tree_sitter_typescript` | `language_typescript()`／`language_tsx()` |
| Rust | `tree_sitter_rust` | `language()` |

各エントリポイントの戻り値を `Language(...)` に渡し、`Parser(language).parse(source_bytes)` で構文木を取得する。

## 選択肢と影響

`tree-sitter-language-pack` の現行 API は、既定設定でローカルに文法がない場合にネットワークへアクセスする。個別 wheel の利用で実行時のダウンロード経路を省き、対象の文法と版を明示できる。依存更新時には対応言語の構文と Linux の wheel を再検証する。

Rust は `.rs` を構文解析し、関数、メソッド、型、トレイト、モジュールを表示する。ファイルモジュール参照は標準の `lib.rs`／`main.rs`／`mod.rs` 配置、トレイト実装は同一ファイル内で型とトレイトの両方を特定できる場合に確定する。外部クレート、マクロ展開、構成属性に依存する参照は確定しない。

## 検証

- Ubuntu 24.04／Python 3.12.3 で `uv sync --locked` を実行し、`uv run --offline --locked pytest -q` が8言語の9ケースで成功。Ruff も成功。
- Node.js 22.23.5／Windows Chrome で `yarn test:compatibility` を実行し、esbuild でバンドルした 3d-force-graph が WebGL フレームを描画した。
- Ubuntu 上で `bundle exec ruby test/compatibility/rails_postgres.rb` が成功。Ruby 3.4.13、Rails 8.1.4.1 から PostgreSQL 16.15 に接続して JSONB を読み取った。

## 参照資料

- [Tree-sitter Python bindings](https://github.com/tree-sitter/py-tree-sitter#usage)
- [Tree-sitter Language Pack Python API](https://docs.tree-sitter-language-pack.xberg.io/reference/api-python/)
- [3d-force-graph API](https://vasturiano.github.io/3d-force-graph/)
