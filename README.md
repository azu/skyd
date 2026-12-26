# Skyd

日本語 · [English](README.en.md)

Skydive に声で検索を頼んで、そのまま席を離れたい。Skyd は、次の指示を待つ時間が **120秒** 続くと、音声だけを自動で止めます。検索などのタスクは続きます。

Skyd は ChatGPT の Skydive を操作する非公式の Mac 用メニューバーアプリです。キーボードや合言葉で音声を開始でき、離れた場所からでも画面の色で話しかけるタイミングが分かります。

**[最新版をダウンロード](https://github.com/azu/skyd/releases/latest)** · Apple Silicon 搭載 Mac · macOS 26 以降

![Skyd の表示例。上段は受付開始と残り48秒、下段は操作再開と合言葉待ち](docs/images/skyd-states.png)

**緑の「受付中」** が話しかける目印です。明るい外枠が時計回りに短くなり、残り時間を示します。**青の「処理中」** はカウントダウンが止まります。作業が終わって「受付中」に戻ると、設定した秒数から数え直します。

Skyd の表示は macOS の優先言語に合わせて日本語と英語に切り替わります。表示言語を変更しても、合言葉やショートカットの設定は変わりません。

## インストール

1. マイクを接続し、[Skydive の初期設定](https://help.openai.com/en/articles/20001745-using-skydive-on-mac-and-windows)を済ませます。
2. [最新リリース](https://github.com/azu/skyd/releases/latest)の **Skyd.zip** を展開し、`Skyd.app` をホームフォルダの「アプリケーション」（`~/Applications`）に移動して開きます。更新時は先に Skyd を終了し、古いアプリを退避してください。
3. メニューバーの **Skyd → アクセシビリティを許可…** から、Skyd に Skydive の操作を許可します。毎回使う場合は「ログイン時に起動」もオンにします。

**v0.2.0 以前からは一度だけ手動で更新します**。Skyd を終了してから、これまでと同じ場所に新しいアプリを入れてください。v0.2.0 から配布版は毎回同じ自己署名証明書を使います。利用する Mac で証明書の登録や再署名は不要です。v0.1.2 以前やローカルビルドから切り替えたときは、アクセシビリティ、マイク、音声認識の許可を確認してください。以降も権限を引き継ぐかは macOS が決めます。

配布版は未公証です。[macOS が起動を制限した場合の対処](https://support.apple.com/ja-jp/102445)を確認してください。

<details>
<summary>ターミナルで ZIP を検証してインストールする場合</summary>

手順2の代わりに、同じリリースの `Skyd.zip` と `Skyd.zip.sha256` を `~/Downloads` に保存し、以下を実行します。配布元を信頼できる場合に限って使ってください。チェックサムを照合し、展開した Skyd.app とその中身から初回起動時の保護に使われる `com.apple.quarantine` だけを削除します。既存のアプリは上書きしません。起動したら手順3に進みます。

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

</details>

## アップデート

v0.3.0 以降の配布版は [Sparkle](https://sparkle-project.org/documentation/customization/) で1日ごとに更新を確認します。署名を検証した更新をバックグラウンドで取得し、通常は Skyd を終了するときに適用します。**音声をミュートするだけでは Skyd は終了しません**。両方の Mac に入れた場合、更新はそれぞれの Mac で行います。

メニューバーの「アップデートを確認…」で、今すぐ確認できます。「アップデートを自動で確認」と「アップデートを自動でインストール」は初期状態でオンです。自動確認を切っても手動確認は使えます。通信や署名の検証に失敗した場合は現在の版を使い続けられます。開発版と SkydPreview には更新メニューがありません。

## まずはキーボードで試す

1. **⌃⌥S**（Control + Option + S）で音声を開始します。「起動中」から緑の「受付中」に変わったら、Skydive に話しかけます。
2. 作業を続けたまま話すのをやめたいときは **⌃⌥D** を押します。「音声 OFF」と「タスク継続」が表示されれば、音声だけが止まっています。

そのまま待っても、受付時間が過ぎると同じ「音声を停止」が実行されます。Skydive から直接始めた音声も対象です。Skyd を終了すると監視も止まります。

自動停止をすぐに試すには、メニューバーの「受付時間」を10秒にして、緑の「受付中」のまま待ちます。

## 設定一覧

メニューバーの **Skyd → 設定…** で変更できます。メニューと共通の項目は、どちらで変更しても反映されます。

- **アイコンだけで状態を確認する**には「画面の隅の表示」を「アイコンのみ」にします。緑のマイクは受付中、青の波形は処理中、紫の耳は合言葉待ちです。文字や秒数は表示しません。外枠も不要なら「外枠で残り時間を表示」をオフにします。
- **合言葉待ちの間だけ外枠を消す**には「合言葉待ちに紫の外枠を表示」をオフにします。受付中の緑の枠はそのままです。
- **外枠だけ残す**には「画面の隅の表示」を「非表示」にし、「外枠で残り時間を表示」をオンにします。
- **画面に何も重ねたくない**場合は「非表示」を選び、外枠もオフにします。自動停止は動き続け、状態や警告はメニューバーから確認できます。

| 設定 | 初期値 | 変更するとどうなるか |
| --- | --- | --- |
| 画面の隅の表示 | カード | カード、アイコンのみ、非表示から選べます。 |
| 受付中の残り秒数を表示 | オン | 受付中のカードの数字だけを切り替えます。 |
| 外枠で残り時間を表示 | オン | 画面全体の外枠を切り替えます。オフにすると紫の枠も消えます。 |
| 合言葉待ちに紫の外枠を表示 | オン | 合言葉待ちの間、紫の枠を一周表示します。カウントダウンはしません。 |
| 大きく表示 | オフ | カードやアイコンを拡大し、外枠も太くします。 |
| 表示位置 | 右上 | メイン画面の左上・右上・左下・右下から選べます。 |
| 音声を開始 | ⌃⌥S | 音声を開始するキーを変更できます。 |
| 音声だけ停止 | ⌃⌥D | タスクを続けたまま音声だけを止めるキーを変更できます。 |
| 受付時間 | 120秒 | 音声を自動停止するまでの待ち時間を1〜3,600秒で指定します。 |
| 合言葉で起動・音声停止 | オフ | 音声 OFF の間もマイクを使って呼びかけを待ちます。 |
| 起動の合言葉 | hey sky | 英語か日本語で50文字以内の言葉に変更できます。|
| 音声停止の合言葉 | goodbye sky | 英語か日本語で50文字以内。音声だけを止め、タスクは続けます。 |
| リモート操作・この Mac の役割 | オフ | 手元は「送信」、操作される側は「受信」を選びます。 |
| 接続先 | 空欄 | 送信先のホスト名または IP アドレスを指定します。 |
| 復帰用 MAC アドレス | 空欄 | 指定すると開始時だけ同じ LAN に復帰パケットを送ります。 |
| 接続キー | 未設定 | 受信側の「接続情報をコピー」で取得し、送信側に貼り付けます。保存先はキーチェーンです。 |
| 送信先の起動語・停止語 | hey mini・goodbye mini | 手元の合言葉と区別できる言葉に変更できます。 |
| ポート | 49573 | 両方の Mac で同じ TCP ポートを指定します。 |
| ログイン時に起動 | オフ | Mac にログインしたときに Skyd を起動します。 |

### ショートカットを変更する

「設定…」→「キーボードショートカット」で変えたいキーの表示をクリックし、⌃・⌥・⌘ のいずれかと英数字、スペース、F1〜F12 のいずれかを一緒に押します。⇧ も追加できます。Esc でキャンセルします。登録できない場合は元の設定が残ります。各行の「…」から無効化したり初期値に戻したりできます。

## 声で開始・停止する

メニューの「合言葉で起動・音声停止」をオンにし、マイクと音声認識を許可します。合言葉は初期設定ではオフです。両方を許可するとチェックが付きます。拒否した場合はメニューか設定画面の「マイクのアクセスを許可…」または「音声認識を許可…」からシステム設定を開き、許可してからもう一度オンにしてください。

| 操作 | 合言葉 | 初期キー | リモートコマンド |
| --- | --- | --- | --- |
| 音声を開始 | hey sky | ⌃⌥S | `on` |
| 音声だけ停止 | goodbye sky | ⌃⌥D | `off` |
| 状態を確認 | なし | メニューで確認 | `status` |

「合言葉待ち」では Skyd がマイクを使っています。「hey sky」と呼びかけ、緑の「受付中」になってから指示を話します。「設定…」→「合言葉」で起動語と停止語を個別に変更できます。たとえば停止語を「音声ストップ」にすると、音声 ON の間はその言葉でミュートできます。英語には en-US、日本語には ja-JP の[端末内認識](https://developer.apple.com/documentation/speech/sfspeechrecognitionrequest/requiresondevicerecognition)が必要です。

合言葉を有効にすると、Skydive の音声が OFF でもマイクを使います。動画の音で反応することがあります。Mac のスリープ中は呼びかけに反応しません。

## 困ったとき

### 音声が自動で止まらない

「停止保留」は音声 ON のまま待機を判定できない状態、「確認不能」は音声の状態を読み取れない状態です。Skydive 本体で音声を確認してください。Skyd は Session メニューと「Listening」などの表示を読み取るため、バージョンや言語、パネルの表示状態によっては判定できません。直近の操作の検出にはローカル履歴の種類・時刻・行番号も使います。録音や依頼本文の収集は行いません。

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

## 2台の Mac を声で使い分ける

手元の Mac（送信側）で **hey sky** と話せば手元の音声が、**hey mini** と話せばもう1台の Mac（受信側）の音声が始まります。たとえば MacBook から Mac mini を操作できます。SSH は不要です。両方の Mac に v0.3.2 以降の Skyd を入れ、ログインして起動します。

1. **受信側**で「設定…」→「リモート操作」→「受信」を選び、「リモート設定を保存」を押します。「受信待ち」になったら「接続情報をコピー」を押します。二重に反応しないよう、こちらの合言葉はオフにします。
2. **送信側**で「送信」を選び、「接続情報をペースト」を押すか、接続キー欄で ⌘V を押します。ホスト名、ポート、接続キーと、取得できた場合は復帰用 MAC アドレスが入ります。接続情報には秘密のキーが含まれます。2台でクリップボードを共有していない場合は、安全な方法で渡してください。
3. **送信側**で内容を確認し、「リモート設定を保存」→「接続を確認」を押します。保存済みのキーは `••••••••` と表示され、入力し直す必要はありません。接続確認だけでは音声は始まりません。macOS に求められたらローカルネットワークへのアクセスと受信接続を許可します。
4. **送信側**で「合言葉で起動・音声停止」をオンにします。**hey mini** と呼び、受信側が緑の「受付中」になったら**受信側のマイク**に向かって話します。音声は転送されません。**goodbye mini** で受信側、**goodbye sky** で手元の音声だけを止めます。各 Mac のタスクは続きます。

メニューからも送信先の開始・停止・状態確認ができます。表示は前回の操作結果です。接続できない場合はポートとキーを確認してください。送信先の合言葉には手元と同じ音声認識を使うため、まず英語の初期値で試してください。

**スリープから起こす場合**は、受信側でネットワークによるスリープ解除を有効にします。使用中の Ethernet を1つに特定できない場合、復帰用 MAC アドレスは空欄になります。必要なら受信側の「システム設定」→「ネットワーク」→「Ethernet」→「詳細」→「ハードウェア」で確認し、送信側の「復帰用 MAC アドレス」に入力します。起きている Mac への接続には不要です。復帰には同じ LAN と対応環境が必要です。画面ロックは解除しません。[Tailscale](https://tailscale.com/blog/wake-on-lan-tailscale-upsnap) の IP や MagicDNS 名でも起きている Mac に接続できます。別のネットワークから使うときは復帰用の欄を空にします。

受信時は指定ポートで接続を待ちます。Tailscale 専用の待受ではありません。接続キーを知っている人は音声を操作できるので、公開せず安全に渡してください。「キーを再生成」で以前のキーを無効にできます。受信を止めるには「オフ」を選んで保存します。

## ショートカットから SSH で別の Mac を操作する

必要に応じて受信側で[ネットワークアクセスによるスリープ解除](https://support.apple.com/ja-jp/guide/mac-help/mh27905/mac)を有効にします。「一般」→「共有」→[リモートログイン](https://support.apple.com/ja-jp/guide/mac-help/mchlp1066/mac)は必要なユーザーだけに許可します。受信側の Mac にログインした状態で Skyd を起動しておきます。

送信側から同じユーザーに SSH 鍵で接続できることを確認し、接続先を SSH 設定で `mini` とした場合の例です。シェルスクリプトは 送信側に [bin/skyd-remote](bin/skyd-remote) だけを置いて使えます。ショートカットの「シェルスクリプトを実行」にはスクリプトの絶対パスを指定します。

```sh
./bin/skyd-remote mini on
./bin/skyd-remote mini status
./bin/skyd-remote mini off
```

有線 LAN での復帰に対応する環境では、on の末尾に 受信側の Ethernet MAC アドレスを渡すと、SSH 接続前に同一ネットワークへ復帰パケットを送れます。指定形式は `aa:bb:cc:dd:ee:ff` です。SSH の接続失敗時は on のみ最大5回試行します。接続後の `caffeinate -u -t 10` はディスプレイを起こすためのものです。画面ロックを解除する機能はありません。

既存の SSH ショートカットからは次のコマンドも直接呼べます。正常時は終了コード 0、通信・操作失敗時は非ゼロです。状態は `ok state=listening voice=on task=active remaining=24` の形式で返ります。

```sh
ssh mini '~/Applications/Skyd.app/Contents/MacOS/Skyd on'
```

## ビルドと開発

<details>
<summary>ソースからのインストール、署名、テスト、リリース手順</summary>

### ソースからインストールする

Xcode または Swift 6 と macOS 26 以降の SDK を用意します。リポジトリのルートで署名 ID を確認してからビルドすると、`~/Applications/Skyd.app` が起動します。初回はメニューバーからアクセシビリティを許可してください。

```sh
security find-identity -v -p codesigning
./bin/build install
```

Apple Development または Developer ID Application の同じ証明書を使います。複数ある場合は毎回 `SKYD_SIGN_IDENTITY="証明書のハッシュ" ./bin/build install` と指定してください。ローカル用に[キーチェーンアクセスで自己署名証明書を作成](https://support.apple.com/ja-jp/guide/keychain-access/kyca8916/mac)する場合は、用途をコード署名、名前を `Skyd Local` とし、有効な署名 ID として一覧に出ることを確認します。証明書や秘密鍵はリポジトリに入れません。

**配布版からローカルビルドへの移行**　Skyd を終了し、配布版を退避してから `./bin/build install` を実行します。署名が変わるため、アクセシビリティ、マイク、音声認識の許可を確認します。

更新前にはメニューから Skyd を終了します。更新時は同じ配置先と Bundle ID を使い、既存アプリと[署名要件](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements)が違う場合は上書きしません。権限の最終判断は macOS が行います。

`./bin/build` は `dist/Skyd.app`、`./bin/build install` は `~/Applications/Skyd.app` だけを更新します。署名 ID が見つからない場合は、どちらも既存のアプリを変更せずに中止します。

証明書なしでの確認には `./bin/build preview` を使います。別の Bundle ID を持つ `dist/SkydPreview.app` が作成されます。確認版の権限は更新のたびに失われる場合があります。同じ Skydive を二重に操作しないよう、常用版と確認版を同時に起動しないでください。

### CI で確認版を配布する

[Skyd CI](.github/workflows/ci.yml) は macOS 26 以降の Apple Silicon 向けに **Skyd.app** を作成します。ローカルの SkydPreview.app とは別です。通常の Skyd と同じ設定と SSH 手順を使えます。

PR と push の検査用 ZIP は一時署名です。常用する場合は GitHub Releases の固定署名版を使ってください。

| 実行方法 | 結果 |
| --- | --- |
| プルリクエスト、main への push | テストとビルドを実行し、Skyd.zip と Skyd.zip.sha256 を Actions の成果物として保存 |
| main で `draft`（既定）を選んで手動実行 | 固定署名版の ZIP、チェックサム、署名済みの `appcast.xml` を添付した未公開のプレリリース下書きを作成 |
| main で `publish` を選んで手動実行 | 検査成功後、固定署名版の ZIP、チェックサム、署名済みの `appcast.xml` を通常の GitHub Release として公開 |
| main 以外から手動実行 | テスト、ビルド、成果物の保存のみ |

1. GitHub Actions の `release-signing` 環境でデプロイ先をブランチ `main` のみに限定します。初回だけ OpenSSL 3 で `bash scripts/setup-release-signing.sh` を実行します。続けて `bash scripts/setup-update-signing.sh` で更新鍵を一度だけ生成します。公開する署名設定は `config/release-signing.json` と `config/update-signing.json` です。`.release-signing/` は安全にバックアップし、更新時に鍵を作り直さないでください。P12 の Base64 とパスワードを環境 Secrets の `CODE_SIGN_P12_BASE64` と `CODE_SIGN_P12_PASSWORD` に登録します。同じ環境に `.release-signing/sparkle-private-key` の内容を `SPARKLE_PRIVATE_KEY` として登録します。PR では署名ジョブを実行しません。
2. 公開するバージョンを Resources/Info.plist の CFBundleShortVersionString に設定し、`CFBundleVersion` の整数を増やして main に反映します。
3. Actions → Skyd CI → Run workflow で main を選びます。`publish` を選ぶと、CI が実行対象のコミットに `v0.1.0` のようなタグを付け、通常リリースを公開します。事前に内容を確認したい場合は `draft` を選ぶと `v0.1.0-preview.42` のように実行番号を付けた下書きで止まります。
4. 既存のタグやリリースは上書きしません。添付途中で失敗した場合は、残った下書きを確認してください。配布ファイルを同じ場所に保存すると `shasum -a 256 -c Skyd.zip.sha256` で ZIP を検証できます。

ローカルでは `./bin/package-ci` で一時署名版を `dist/ci/` に作成できます。配布担当者が固定署名版も確認する場合だけ、初回に `bash scripts/trust-release-certificate.sh` でコード署名に限定して証明書を信頼し、`bash scripts/package-release.sh` で `dist/release/` に出力します。GitHub には送信しません。

### 動作確認

初回は受付時間を短く設定して、次の順で確認します。

1. on で「起動中」から緑の「受付中」に変わり、無言のまま指定時間を過ぎると status が `voice=off` になる。タスクが続いていれば `task=active` と表示される。
2. 待機中に別の指示を出すと外枠が戻り、次の待機から指定秒数を数え直す。
3. 作業の途中で off または goodbye sky を使うと `voice=off` になり、進行中のタスクには終了指示が送られない。
4. 署名したアプリを更新し、操作権限と受付時間の設定が維持されているかを確認する。

開発時の検査は `swift test`、`bash Tests/remote.sh`、`bash Tests/signing.sh`、`./bin/sdev lint` で実行します。自動テストは実際に Skydive の音声を開始しません。

[Product](docs/products/skyd/product.md) · [Requirements](docs/products/skyd/features/voice/requirements.md) · [Design](docs/products/skyd/features/voice/design.md)

確認版の配布については[配布要件](docs/products/skyd/features/distribution/requirements.md)と[配布設計](docs/products/skyd/features/distribution/design.md)を参照してください。

</details>
