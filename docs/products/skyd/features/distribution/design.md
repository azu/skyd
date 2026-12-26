# 確認版の配布の設計

## このドキュメントについて

[Skyd](../../product.md) の[確認版の配布](requirements.md)を、ビルドとリリース作成に権限を分けた GitHub Actions で実現する。

### 対象読者

Skyd のリリース担当者と CI の保守担当者。

### 前提知識

GitHub Actions は同じ実行内で[成果物をジョブ間で共有](https://docs.github.com/en/actions/tutorials/store-and-share-data)できる。

### このドキュメントで扱わないこと

正式な配布証明書の管理と公開後の更新配信。

## 実装方針

[macos-26 の arm64 ランナー](https://docs.github.com/en/actions/reference/runners/github-hosted-runners)でテストと仕様検査を行う。既存ビルドの ci モードで出力を dist/ci に分離し、通常のアプリと同じ識別子で一時署名する。ditto で ZIP を作り、展開後のアプリ名、識別子、実行権限、アーキテクチャと署名を検査する。

署名用ジョブは main の手動実行のみで動く。検査済み ZIP を照合して展開し、固定証明書で再署名する。再圧縮後に署名、識別子、バージョンを確認する。リリース用ジョブは、署名側が返した成果物 ID で ZIP、SHA-256 ファイル、署名済みの更新情報を取得する。チェックサムを再確認してから [GitHub CLI](https://cli.github.com/manual/gh_release_create) でリリースを作る。既定の draft では --draft と --prerelease を指定し、publish の場合だけ通常リリースを公開する。未知の値は拒否する。

配布用の署名ジョブで、検証済みのアプリに更新設定を追加する。再ビルドは行わず、内部の補助アプリから順に署名する。署名後の ZIP と更新情報の検証に成功した場合に限り、ZIP、チェックサム、appcast.xml の3点を公開ジョブに渡す。

## アーキテクチャ・シーケンス図

```mermaid
sequenceDiagram
    participant CI as ビルド
    participant A as 成果物
    participant D as リリース作成
    participant R as GitHub Releases
    CI->>A: 検査済み ZIP と SHA-256
    opt main から手動実行した場合
        CI->>A: 署名後の ZIP、SHA-256、appcast.xml を別の成果物として保存
        D->>A: 署名後の成果物 ID を指定して取得
        D->>D: SHA-256 を再確認
        D->>R: 同じ ZIP、SHA-256、appcast.xml を添付して下書き作成または公開
    end
```

## データモデル・ER 図

通常リリースのタグはアプリのバージョンを使った vX.Y.Z とする。下書きのタグ候補は実行番号を加えた vX.Y.Z-preview.N とする。対象に実行時のコミット SHA を指定する。独立したデータベースを持たないため ER 図は省略する。

## API・インターフェース

プルリクエスト、main への push、[手動実行](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/manually-run-a-workflow)を入口とする。リリース作成は main からの手動実行に限り、配布処理が並行しないようにする。対象タグや同名のリリースがあれば上書きせず停止する。

## 外部サービスとの連携方式

GitHub Actions の成果物保存と GitHub Releases のみを使う。通常の検査では一時署名を使う。配布では release-signing 環境を main ブランチだけに制限し、署名ステップだけに P12、パスワード、更新署名鍵を渡す。証明書の SHA-256 を config/release-signing.json と照合し、一時キーチェーンでコード署名だけを信頼する。処理後は信頼設定とキーチェーンを削除する。

## データの取り扱い設計

署名ジョブの出力から配布用の3ファイルだけを保存する。リリースの説明にはコミットと自己署名の制約を記載する。

## 認証認可に関する特記事項

通常ジョブは contents の読み取りに限定する。リリース用ジョブだけに contents の書き込みを許し、GitHub が実行時に提供するトークンを使う。

## セキュリティ上の留意事項

外部アクションはコミット SHA に固定する。リリース用ジョブはソースをチェックアウトせず、成果物の中身も実行しない。

## デプロイに関する特記事項

ワークフローを既定ブランチに置くと手動実行できる。ローカルの常用アプリを更新しない。

## 検討した代替手段

### 公開時の再ビルド

配布物と検証対象に差が出るため、ビルド結果をそのまま転送する。

## 未決事項

なし。
