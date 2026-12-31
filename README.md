# Vault Access Desktop

Cloudflare Access のサービストークンに対応した非公式の Windows / Linux x64 用クライアントです。Bitwarden のデスクトップ版を OSS 構成でビルドします。ブラウザ拡張や Web Vault の配布は含みません。

[ダウンロード](https://github.com/rinaalice2/bitwarden-desktop-access/releases) · [デスクトップの変更](https://github.com/rinaalice2/bitwarden-desktop-access/compare/07abacdd9dd21011647c7b679b7ce9a6a7b725a7...access-patches) · [ビルドと公開](https://github.com/rinaalice2/bitwarden-desktop-access/actions/workflows/desktop-access.yml) · [Electron 結合テスト](https://github.com/rinaalice2/bitwarden-desktop-access/actions/workflows/access-test.yml)

## ダウンロードと更新

Releases の Assets から対応するファイルと `SHA256SUMS` を取得します。コード署名はありません。ハッシュはダウンロード中の破損の確認に使えます。配布元の本人確認には使えません。ソースとビルド記録もリリースから確認できます。

| 環境 | ファイル | 導入方法 |
| --- | --- | --- |
| Windows x64 | `…-Setup-x64.exe` | PowerShell で `Get-FileHash .\実際のファイル名.exe -Algorithm SHA256` を確認してセットアップを実行 |
| Linux x64 | `…-x64.AppImage` | `sha256sum ファイル名` を確認し、`chmod +x ファイル名` の後に起動 |
| Debian / Ubuntu amd64 | `…-x64.deb` | ハッシュを確認して `sudo apt install ./ファイル名.deb` を実行 |

Linux ではロック解除済みの GNOME Keyring（libsecret）などが必要です。AppImage がサンドボックス関連のエラーで起動しない場合は、対応する環境で deb 版を試してください。Windows では署名がないため SmartScreen の警告が出る場合があります。

更新は新しいリリースから手動で行います。公式版の自動更新は停止しています。アプリの識別子と標準プロファイル名を変更していますが、ブラウザ連携、SSH Agent、グローバルショートカットなどは公式版と競合する可能性があります。初回は公式アプリを終了し、テスト用アカウントで確認してください。公式版と同じデータフォルダーを手動で指定しないでください。

## Cloudflare Access の設定

1. Cloudflare Zero Trust で PC ごとに [Service Token](https://developers.cloudflare.com/cloudflare-one/access-controls/service-credentials/service-tokens/) を発行します。既存の Vaultwarden 用 Access アプリで、対象トークンを **Service Auth** の **Include → Service Token** に加えます。メール認証用の Allow ポリシーはそのまま利用できます。API の Bypass は不要です。
2. Vault Access のログイン画面でセルフホストを選択します。サーバー URL は `https://vault.example.org` のような専用 HTTPS ホストにします。ポート指定と末尾のスラッシュは使えます。パス、ユーザー情報、クエリ、フラグメントは指定できません。
3. **Cloudflare Access** の `CF-Access-Client-Id` と `CF-Access-Client-Secret` を入力して保存します。Tunnel Token は使いません。入力中にサーバー URL を変更するとトークン欄がリセットされます。
4. Vaultwarden のアカウントでログインし、同期、項目の変更、別端末での同期、アプリの再起動後の接続を確認します。403 や HTML の応答が返る場合はホスト、ポート、Service Auth の対象とトークンの期限を確認してください。

### 保存・削除の仕様

- トークンは端末の Electron safeStorage で暗号化します。Linux の basic_text や不明なバックエンドでは保存を拒否します。GitHub Actions やソースにトークンを入力する必要はありません。
- 認証情報はプロファイル内の同じ HTTPS ホストとポートを使う全アカウントで共有します。ログイン前にも必要なのでログアウト後も保持します。保存済みの値は画面に戻しません。
- 空欄のまま保存すると設定を維持します。更新は両方を再入力します。削除するには同じサーバー URL の画面で「保存時に削除」を選び、保存します。端末の紛失時は Cloudflare 側でも失効させてください。
- 対象はデスクトップのメイン画面から同一宛先へ送る HTTPS と WSS の通信です。別ポートやサブドメインへの転送時には専用ヘッダーを取り除きます。外部ブラウザや CLI の通信は対象外です。

## 保守と検証

- `main` は自動化用です。アプリの機能は [access-patches](https://github.com/rinaalice2/bitwarden-desktop-access/tree/access-patches) にあります。リリースごとのソースは各リリースのタグから取得できます。
- 毎日 10:43（日本時間、混雑により遅延あり）に直近100件の公開リリースから安定版 `desktop-v年.月.修正版` を探します。Web、CLI、拡張機能、プレリリース、下書きは除外します。長期間活動がなく定期処理が停止したときは Actions で再度有効にしてください。
- 基点は `desktop-v2026.11.2` です。機能変更は `access-patches` の直線的な履歴に追加し、すぐに配布したい場合は **Vault Access Desktop → Run workflow → main** を実行します。
- 一時作業ツリーで機能コミットを新しい公式タグへ rebase します。競合時は元のブランチを保持し、処理を停止します。競合を修正してから再実行してください。
- Windows と Linux の読取専用ジョブでテストし、ネイティブ部品とアプリをビルドします。別の公開ジョブでソースを再構築し、ツリーの一致と成果物の形式を確認して `access-builds/…` に記録し、GitHub Releases に公開します。同一の公式版・パッチ・ビルド定義で全ファイルが公開済みなら定期実行をスキップします。
- `bash tests/test-rebase.sh` でリベース、失敗後の再試行、競合時の動作を確認できます。別の **Desktop Access integration** はテスト用のローカル HTTPS サーバーと実際の Electron を使い、暗号化保存、ヘッダーの送信、別ポートへの転送、削除をテストします。実サーバーの認証情報は使いません。

---

## Upstream project

<p align="center">
  <img src="https://raw.githubusercontent.com/bitwarden/brand/main/screenshots/apps-combo-logo.png" alt="Bitwarden" />
</p>
<p align="center">
  <a href="https://github.com/bitwarden/clients/actions/workflows/build-browser.yml?query=branch:main" target="_blank"><img src="https://github.com/bitwarden/clients/actions/workflows/build-browser.yml/badge.svg?branch=main" alt="GitHub Workflow browser build on main" /></a>
  <a href="https://github.com/bitwarden/clients/actions/workflows/build-cli.yml?query=branch:main" target="_blank"><img src="https://github.com/bitwarden/clients/actions/workflows/build-cli.yml/badge.svg?branch=main" alt="GitHub Workflow CLI build on main" /></a>
  <a href="https://github.com/bitwarden/clients/actions/workflows/build-desktop.yml?query=branch:main" target="_blank"><img src="https://github.com/bitwarden/clients/actions/workflows/build-desktop.yml/badge.svg?branch=main" alt="GitHub Workflow desktop build on main" /></a>
  <a href="https://github.com/bitwarden/clients/actions/workflows/build-web.yml?query=branch:main" target="_blank"><img src="https://github.com/bitwarden/clients/actions/workflows/build-web.yml/badge.svg?branch=main" alt="GitHub Workflow web build on main" /></a>
</p>

---

# Bitwarden Client Applications

This repository houses all Bitwarden client applications except the mobile applications ([iOS](https://github.com/bitwarden/ios) | [android](https://github.com/bitwarden/android)).

Please refer to the [Clients section](https://contributing.bitwarden.com/getting-started/clients/) of the [Contributing Documentation](https://contributing.bitwarden.com/) for build instructions, recommended tooling, code style tips, and lots of other great information to get you started.

## Related projects:

- [bitwarden/server](https://github.com/bitwarden/server): The core infrastructure backend (API, database, Docker, etc).
- [bitwarden/ios](https://github.com/bitwarden/ios): Bitwarden iOS Password Manager & Authenticator apps.
- [bitwarden/android](https://github.com/bitwarden/android): Bitwarden Android Password Manager & Authenticator apps.
- [bitwarden/directory-connector](https://github.com/bitwarden/directory-connector): A tool for syncing a directory (AD, LDAP, Azure, G Suite, Okta) to an organization.

# We're Hiring!

Interested in contributing in a big way? Consider joining our team! We're hiring for many positions. Please take a look at our [Careers page](https://bitwarden.com/careers/) to see what opportunities are [currently open](https://bitwarden.com/careers/#open-positions) as well as what it's like to work at Bitwarden.

# Contribute

Code contributions are welcome! Please commit any pull requests against the `main` branch. Learn more about how to contribute by reading the [Contributing Guidelines](https://contributing.bitwarden.com/contributing/). Check out the [Contributing Documentation](https://contributing.bitwarden.com/) for how to get started with your first contribution.

Security audits and feedback are welcome. Please open an issue or email us privately if the report is sensitive in nature. You can read our security policy in the [`SECURITY.md`](SECURITY.md) file.
