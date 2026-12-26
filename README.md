# Skyd

Mac mini で ChatGPT の Skydive を呼び出し、音声待機が続いたら自動で音声だけを止める非公式の常駐 Mac アプリです。初期設定では、最後の操作を終えてから120秒で停止します。

![Skyd の表示例。上段は受付開始と残り48秒、下段は操作再開と合言葉待ち](docs/images/skyd-states.png)

緑の「受付中」が話しかける目印です。明るい外枠が時計回りに減り、次の操作で一周分に戻ります。処理中は青で設定秒数を表示し、再び受付中になるとカウントダウンが始まります。画像は表示部品を縮小した画面例です。

## Mac mini でセットアップ

1. macOS 26 以降で ChatGPT の [Skydive の初期設定](https://help.openai.com/en/articles/20001745-using-skydive-on-mac-and-windows)を済ませます。音声入力できるマイクを Mac mini に接続します。
2. Xcode または Swift 6 と macOS 26 以降の SDK を用意し、下の手順で署名 ID を確認します。
3. このリポジトリで `./bin/build install` を実行します。`~/Applications/Skyd.app` に配置して起動します。
4. メニューバーの Skyd から「アクセシビリティを許可…」を開き、Skyd に許可を与えます。必要に応じて「ログイン時に起動」を有効にします。
5. 「受付時間」で1〜3,600秒を指定します。「受付中の残り秒数を表示」をオフにすると、数字だけを隠せます。外枠の表示と自動停止の時刻は変わりません。「大きく表示」「右下に表示」「外枠で残り時間を表示」も変更できます。表示はメインディスプレイの右上が初期位置です。

### GitHub Releases からインストールする

Apple Silicon 搭載の Mac では、手順2〜3の代わりに[最新リリース](https://github.com/azu/skyd/releases/latest)の `Skyd.zip` と `Skyd.zip.sha256` を `~/Downloads` に保存し、次のコマンドを実行できます。起動後は手順4に進みます。

配布版は一時署名・未公証です。次のコマンドは [macOS の初回起動時の保護](https://support.apple.com/ja-jp/102445)に使われる拡張属性 `com.apple.quarantine` だけを Skyd.app とその中身から削除します。配布元を信頼できる場合に限り実行してください。既存の Skyd.app は上書きしません。

```sh
(
  set -e
  cd "$HOME/Downloads"
  shasum -a 256 -c Skyd.zip.sha256
  app="$HOME/Applications/Skyd.app"
  if [ -e "$app" ] || [ -L "$app" ]; then
    echo "$app が既にあります。Skyd を終了し、既存のアプリを退避してください。" >&2
    exit 1
  fi
  tmp=$(mktemp -d)
  ditto -x -k Skyd.zip "$tmp"
  xattr -rd com.apple.quarantine "$tmp/Skyd.app"
  mkdir -p "$HOME/Applications"
  mv "$tmp/Skyd.app" "$app"
  open "$app"
)
```

### 署名と更新

```sh
security find-identity -v -p codesigning
./bin/build install
```

Apple Development または Developer ID Application の同じ証明書を使います。複数ある場合は毎回 `SKYD_SIGN_IDENTITY="証明書のハッシュ" ./bin/build install` と指定してください。ローカル用に[キーチェーンアクセスで自己署名証明書を作成](https://support.apple.com/ja-jp/guide/keychain-access/kyca8916/mac)する場合は、用途をコード署名、名前を `Skyd Local` とし、有効な署名 ID として一覧に出ることを確認します。証明書や秘密鍵はリポジトリに入れません。

**一時署名版からの移行**　Skyd を終了し、固定の署名 ID を用意してから `./bin/build install` を実行します。インストール先に一時署名版があると更新を中止するので、その場合だけ古いアプリを別の場所に退避します。以後は `~/Applications/Skyd.app` を使います。移行時は新しいアプリに対して[アクセシビリティを許可](https://support.apple.com/ja-jp/guide/mac-help/mh43185/mac)し、合言葉を使う場合はマイクと音声認識も確認してください。

更新前にはメニューから Skyd を終了します。更新時は同じ配置先と Bundle ID を使い、既存アプリと[署名要件](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements)が違う場合は上書きしません。権限の最終判断は macOS が行います。

`./bin/build` は `dist/Skyd.app`、`./bin/build install` は `~/Applications/Skyd.app` だけを更新します。署名 ID が見つからない場合は、どちらも既存のアプリを変更せずに中止します。

証明書なしでの確認には `./bin/build preview` を使います。別の Bundle ID を持つ `dist/SkydPreview.app` が作成されます。確認版の権限は更新のたびに失われる場合があります。同じ Skydive を二重に操作しないよう、常用版と確認版を同時に起動しないでください。

## CI で確認版を配布する

[Skyd CI](.github/workflows/ci.yml) は macOS 26 以降の Apple Silicon 向けに **Skyd.app** を作成します。ローカルの SkydPreview.app とは別です。通常の Skyd と同じ設定と SSH 手順を使えます。

この配布物は証明書を使わず一時署名した未公証版です。ダウンロード後に [macOS が起動を制限する](https://support.apple.com/ja-jp/102445)場合や、更新のたびにアクセシビリティなどの再許可が必要になる場合があります。利用中の常用版を意図せず置き換えないようにしてください。

| 実行方法 | 結果 |
| --- | --- |
| プルリクエスト、main への push | テストとビルドを実行し、Skyd.zip と Skyd.zip.sha256 を Actions の成果物として保存 |
| main で `draft`（既定）を選んで手動実行 | 同じ2ファイルを添付した未公開のプレリリース下書きを作成 |
| main で `publish` を選んで手動実行 | 検査成功後、同じ2ファイルを通常の GitHub Release として公開 |
| main 以外から手動実行 | テスト、ビルド、成果物の保存のみ |

1. ワークフローを GitHub の既定ブランチに置きます。リポジトリの Actions で実行が許可されている必要があります。証明書や独自の Secrets の登録は不要です。
2. 公開するバージョンを Resources/Info.plist の CFBundleShortVersionString に設定して main に反映します。
3. Actions → Skyd CI → Run workflow で main を選びます。`publish` を選ぶと、CI が実行対象のコミットに `v0.1.0` のようなタグを付け、通常リリースを公開します。事前に内容を確認したい場合は `draft` を選ぶと `v0.1.0-preview.42` のように実行番号を付けた下書きで止まります。
4. 既存のタグやリリースは上書きしません。添付途中で失敗した場合は、残った下書きを確認してください。配布ファイルを同じ場所に保存すると `shasum -a 256 -c Skyd.zip.sha256` で ZIP を検証できます。

ローカルでのパッケージ確認は `./bin/package-ci` で行えます。`dist/ci/` にだけアプリと配布ファイルを出力し、GitHub には送信しません。

## 操作

| 目的 | Mac mini でのキー | 合言葉 | コマンド |
| --- | --- | --- | --- |
| 音声を開始 | ⌃⌥S | hey sky | on |
| 音声だけ停止 | ⌃⌥D | goodbye sky | off |
| 状態を確認 | メニュー | なし | status |

- **手動停止**では実行中の検索などは続きます。音声 OFF になれば、自動停止のカウントは破棄します。
- **自動停止**では、音声 ON のまま待機が続いたときに手動と同じ「音声を停止」（Stop Voice）を実行します。進行中のタスクはそのまま続きます。Skydive 本体から始めた音声も対象です。Skydive アプリは終了しません。
- **合言葉**は初期無効です。「合言葉で起動・音声停止」を有効にすると、マイクと音声認識の許可を求めます。起動語は英語か日本語で変更できます。終了語は英語の goodbye sky です。英語は en-US、日本語は ja-JP の[端末内認識](https://developer.apple.com/documentation/speech/sfspeechrecognitionrequest/requiresondevicerecognition)が必要です。
- 合言葉を有効にすると、音声 OFF でも Skyd がマイクを使います。「合言葉待ち」は Skydive が指示を聞いている状態とは異なります。動画の音声でも合言葉や指示が認識されることがあります。Mac mini のスリープ中には聞き取れません。
- **停止保留**は音声 ON で待機を判定できない状態です。**確認不能**は音声状態も読み取れない状態です。放置せず Skydive 本体を確認してください。アプリを終了すると監視も終了します。

### 合言葉の認識エラーを調べる

**「音声入力とSiriの設定を確認」と表示されたら**、マイクと音声認識の許可に加えて、次の設定を確認してください。

1. 「システム設定」→「キーボード」→「[音声入力](https://support.apple.com/ja-jp/guide/mac-help/mh40584/27/mac/27)」をオンにします。標準の合言葉を使う場合は、英語（米国）で音声入力できるか確認します。
2. すでにオンの場合は「システム設定」で Siri が有効か確認します。
3. Skyd は約30秒後に再試行します。音声 OFF なら「合言葉待ち」に戻ることを確認します。

設定を変えても直らない場合や「合言葉の認識を再試行します」と表示された場合は、Skyd を動かしている Mac で直近10分のログを確認します。

```sh
/usr/bin/log show --last 10m --style compact --predicate 'subsystem == "com.github.azu.skyd" AND category == "Wake"'
```

`recognition` は音声認識、`microphone` はマイク起動の失敗です。`domain` と `code` を [Apple のエラー一覧](https://developer.apple.com/documentation/speech/sfspeechrecognitiontask/error)と照合できます。`kLSRErrorDomain` の `201` は Siri または音声入力が無効な場合、`kAFAssistantErrorDomain` の `1110` は音声を認識できなかったことを示します。Skyd は音声や認識した文、合言葉をログに残しません。

## MacBook のショートカットから実行

Mac mini で「システム設定」→「エネルギー」→[ネットワークアクセスによるスリープ解除](https://support.apple.com/ja-jp/guide/mac-help/mh27905/mac)を有効にします。「一般」→「共有」→[リモートログイン](https://support.apple.com/ja-jp/guide/mac-help/mchlp1066/mac)は必要なユーザーだけに許可します。Mac mini にログインした状態で Skyd を起動しておきます。

MacBook から同じユーザーに SSH 鍵で接続できることを確認し、接続先を SSH 設定で `mini` とした場合の例です。シェルスクリプトは MacBook 側に `bin/skyd-remote` だけを置いて使えます。ショートカットの「シェルスクリプトを実行」にはスクリプトの絶対パスを指定します。

```sh
./bin/skyd-remote mini on
./bin/skyd-remote mini status
./bin/skyd-remote mini off
```

有線 LAN での復帰に対応する環境では、on の末尾に Mac mini の Ethernet MAC アドレスを渡すと、SSH 接続前に同一ネットワークへ復帰パケットを送れます。指定形式は `aa:bb:cc:dd:ee:ff` です。SSH の接続失敗時は on のみ最大5回試行します。接続後の `caffeinate -u -t 10` はディスプレイを起こすためのものです。画面ロックを解除する機能はありません。

既存の SSH ショートカットからは次のコマンドも直接呼べます。正常時は終了コード 0、通信・操作失敗時は非ゼロです。状態は `ok state=listening voice=on task=active remaining=24` の形式で返ります。

```sh
ssh mini '~/Applications/Skyd.app/Contents/MacOS/Skyd on'
```

## 確認方法と制約

Skydive の Session メニューとランチャーの待機表示に依存しています。待機判定は英語の Listening など既知の表示に限定され、バージョン、言語、パネルの表示状態によって取得できないことがあります。直近の操作の検出にはローカル履歴の種類・時刻・行番号も使います。録音や依頼本文の収集は行いません。

初回は受付時間を短く設定して、次の順で確認します。

1. on で「起動中」から緑の「受付中」に変わり、無言のまま指定時間を過ぎると status が `voice=off` になる。タスクが続いていれば `task=active` と表示される。
2. 待機中に別の指示を出すと外枠が戻り、次の待機から指定秒数を数え直す。
3. 作業の途中で off または goodbye sky を使うと `voice=off` になり、進行中のタスクには終了指示が送られない。
4. 署名したアプリを更新し、操作権限と受付時間の設定が維持されているかを確認する。

開発時の検査は `swift test`、`bash Tests/remote.sh`、`bash Tests/signing.sh`、`./bin/sdev lint` で実行します。自動テストは実際に Skydive の音声を開始しません。

[Product](docs/products/skyd/product.md) · [Requirements](docs/products/skyd/features/voice/requirements.md) · [Design](docs/products/skyd/features/voice/design.md)

確認版の配布については[配布要件](docs/products/skyd/features/distribution/requirements.md)と[配布設計](docs/products/skyd/features/distribution/design.md)を参照してください。
