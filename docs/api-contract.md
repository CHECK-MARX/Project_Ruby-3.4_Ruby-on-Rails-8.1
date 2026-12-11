# REST API v1

ベースパスは `/api/v1` です。ブラウザーの Rails セッションで認証します。変更リクエストでは `X-CSRF-Token` に画面の CSRF トークンを設定します。レスポンスの日付は UTC の ISO 8601 です。ページング対象は `page` と `per_page` で指定でき、既定25件、最大100件です。

| メソッド | パス | 権限と結果 |
| --- | --- | --- |
| GET | /projects | 閲覧者、プロジェクト一覧 |
| POST | /projects | 管理者、201 |
| GET | /projects/:id | 閲覧者、詳細 |
| DELETE | /projects/:id | 管理者、204 |
| POST | /projects/:id/snapshots | 管理者、202 |
| GET | /projects/:id/snapshots | 閲覧者、Snapshot 一覧 |
| GET | /snapshots/:id | 閲覧者、進捗と診断 |
| DELETE | /snapshots/:id | 管理者、204 |
| GET | /snapshots/:id/graph | 閲覧者、グラフ |
| GET | /snapshots/:id/nodes | 閲覧者、検索 |
| GET | /snapshots/:id/nodes/:node_id | 閲覧者、ノード詳細 |
| GET | /snapshots/:id/files/:file_id/content | 閲覧者、ソース範囲 |
| POST | /snapshots/:id/sarif_imports | 管理者、202 |
| GET | /snapshots/:id/findings | 閲覧者、SARIF 結果 |
| GET | /projects/:id/history | 閲覧者、最大200コミット |
| GET | /projects/:id/compare | 閲覧者、`from` と `to` の差分 |
| GET | /snapshots/:id/export | 閲覧者、JSON または `.csv` |

## 登録と解析

プロジェクト作成は `project[name]`、`project[source_kind]` を送ります。`archive` では multipart の `archive_file` に ZIP、`mounted` では `project[source_id]` に管理画面で登録済みのIDを指定します。`project[language_overrides][.h]=cpp` で C++ ヘッダーを指定できます。

```json
{
  "source": { "kind": "current" },
  "request_key": "70b84570-c443-41f3-a703-2234caafbb23",
  "force": false
}
```

履歴の解析では `source.kind` に `commit`、`source.revision` に完全なコミット SHA を指定します。同じ `request_key` の再送は既存の要求を参照します。同一入力を再解析する場合は新しいキーと `force: true` を指定します。

状態は `queued`、`preparing`、`analyzing`、`importing`、`completed`、`partial`、`failed` です。

## 探索

Graph の `level` は `file`、`directory`、`symbol` です。ディレクトリやファイルのノードIDを `focus` に指定できます。`languages`、`node_kinds`、`edge_kinds` はカンマ区切りです。Node 一覧の `q` はパス・完全修飾名の部分一致です。

Graph の既定上限は1,000ノードで、`limit` は最大3,000です。上限を超えるグラフは集約し、`data.truncated` で通知します。`links` の両端は常に同じレスポンスの `nodes` に含まれます。関係は `contains`、`imports`、`inherits` で `confidence` は `exact` です。

`mode=warnings` では警告を重ね、`severity` で最高重大度を絞り込めます。`mode=diff&from=...` では変更を表示します。削除ノードは `change: "deleted"` の表示用ノードとして返ります。

ソース API は `start_line` と `end_line` が1始まりで、最大200行と各8 KiBに制限します。レスポンスの各行は `number` と `text` です。認証付きの `private, no-store` で返します。

## SARIF

multipart の `sarif_file` に SARIF 2.1.0 JSON を指定します。結果 API の `meta.scan_status` は `not_imported`、`imported_empty`、`imported` のいずれかです。ファイルまたは行との対応が確定した結果は `mapped`、`source_file_id`、`node_id` を参照できます。

## エラー

```json
{ "error": { "code": "FORBIDDEN", "message": "管理者権限が必要です。", "details": {} } }
```

未認証は401、権限不足は403、対象なしは404、処理中の削除は409、容量超過は413、入力不正は422、操作回数の超過は429です。
