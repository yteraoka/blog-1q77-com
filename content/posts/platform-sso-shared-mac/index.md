---
title: "Platform SSO で Mac を安全に共有する。Entra ID と Jamf Pro は必須なのか"
date: 2026-12-26T17:00:00+09:00
draft: false
tags: ["macOS", "Platform SSO", "Keycloak", "Entra ID", "Jamf Pro", "MDM"]
image: cover.png
author: "@yteraoka"
categories:
  - IT
description: |
  Platform SSO の「認証済ゲストモード」を使うと、IdP のアカウントでログインし、ログアウトするとデータが消える共用 Mac を作れる。
  Platform SSO の仕組みと、Entra ID を Keycloak に、Jamf Pro をほかの MDM に置き換えられるのか、ほかに便利な機能はあるのかを調べた。
---

Magic Hat さんの [共用 Mac 管理の新しい形 - Platform SSO 認証済ゲストモードについて](https://blog.magichat.jp/n/nee40829e7282) という記事を読みました。
Jamf Pro と Microsoft Entra ID を組み合わせて、次のような共用 Mac を実現しています。

- 利用者は、ログイン画面に自分の Entra ID のアカウントを入力する
- 一時的なアカウントが作られ、普通の Mac として使える。Entra ID のサービスにはそのままサインインできる
- ログアウトすると、アカウントもデータも消える

よさそうな仕組みですが、Entra ID も Jamf Pro も使っていない環境では、同じことができるのでしょうか。
Platform SSO がどういうものかも含めて調べました。

先に結論を書いておきます。

- Platform SSO は macOS の機能で、**特定の IdP や MDM の専用機能ではない**
- **Entra ID は必須ではない**。Keycloak も、オスロ大学が公開している拡張を入れれば Platform SSO に対応できる。ただし Keycloak で認証済ゲストモードを構築する手順は見つからず、自分で検証する必要がある
- **Jamf Pro も必須ではないが、MDM は必須**。必要な機能は Fleet などにもある。ただし、認証済ゲストモードが動いたという報告は見つからなかった
- 手間をかけずに始めるなら、動作が確認されている元記事の構成が無難

> 2026-12-26 時点の公式ドキュメント、Apple のスキーマ定義、公開されているソースコードを調べた結果です。
> **実機では検証していません。**

2026-12-26 追記: Platform SSO とは直接関係ありませんが、組織で Mac を管理するときに便利な設定を[付録](#device-management-settings)にまとめました。

## Platform SSO とは

[Platform SSO](https://support.apple.com/guide/deployment/platform-sso-for-mac-dep7bbb05313/web) は、会社や学校の IdP (Identity Provider) のアカウントを、macOS のログインやアプリの認証で使えるようにする仕組みです。
macOS 13 で登場し、毎年機能が増えています。

以前からある SSO 拡張 (Extensible SSO) は、Mac にログインした **後** の、アプリや Web サイトへのサインインを楽にするものでした。
Platform SSO はそれを広げて、**Mac へのログインそのもの** も IdP とつなぎます。

### 3 つの部品

{{< figure src="components.svg" alt="Platform SSO の構成図。MDM が Mac にプロファイルとアプリを配布する。Mac の中では、macOS がログイン画面、アカウントの作成と削除、FileVault を担当し、SSO 拡張が IdP とやり取りする。IdP は端末の登録と人の認証を担当する。元記事では MDM が Jamf Pro、SSO 拡張が Company Portal、IdP が Entra ID。代替として、MDM は Fleet、Intune、NanoMDM など、SSO 拡張は Weblogin SSO、IdP はオスロ大学の拡張を入れた Keycloak がある。" >}}

macOS のほかに、次の 3 つが必要です。

- **IdP**: 端末の登録を受け付け、利用者を認証する。普通の OIDC や SAML に対応しているだけでは足りず、Platform SSO 用の処理が必要
- **SSO 拡張**: IdP とやり取りするアプリ。IdP ごとに専用のものを使う。Entra ID なら Company Portal に入っている
- **MDM**: SSO 拡張と、設定を書いたプロファイルを Mac に配る

一時アカウントを作ったり消したりするのは macOS です。
MDM は設定を届けるだけなので、置き換えやすい部品です。
一方、IdP と SSO 拡張はセットで選ぶことになります。

### 認証方式によって使える機能が違う

Platform SSO には 5 つの認証方式があります。
共用 Mac に関係する機能の対応を、[Apple の表](https://support.apple.com/guide/deployment/platform-sso-for-mac-dep7bbb05313/web)から抜き出しました。

| 認証方式 | 認証済ゲストモード | ログイン時のアカウント作成 |
|---|---|---|
| パスワード | ○ | ○ |
| Web ログイン (macOS 27 以降) | ○ | ○ |
| スマートカード | ○ | ○ |
| Secure Enclave の鍵 | **×** | **×** |
| アクセスキー (Apple Wallet) | ○ | × |

個人用の Mac では、フィッシングに強い Secure Enclave の鍵がよく勧められます。
鍵は Mac の中に作られ、取り出せないからです。
しかし、初めて使う人の鍵はその Mac にはないので、共用 Mac のログインには使えません。

元記事では、Mac に残る管理者アカウントは Secure Enclave の鍵、一時アカウントはパスワード、と使い分けています。

## 認証済ゲストモードに必要な設定

元記事の Jamf Pro の設定項目を、[Apple のスキーマ定義](https://github.com/apple/device-management/blob/release/mdm/profiles/com.apple.extensiblesso.yaml)のキーに対応させると、次のようになります。
Jamf Pro 専用の項目はなく、どれも Apple が決めたキーです。

| Jamf Pro の項目 | プロファイルのキー | 値 |
|---|---|---|
| 共有デバイスキーを使用 | `UseSharedDeviceKeys` | `true` |
| ログイン時に新しいユーザを作成 | `EnableCreateUserAtLogin` | `true` |
| 新規ユーザ作成認証方式 | `NewUserAuthenticationMethods` | `Password` |
| 新しいユーザアカウントタイプ | `NewUserAuthorizationMode` | `Temporary` |
| 一時的セッションのクイックログイン | `TemporarySessionQuickLogin` | `false` |
| ユーザマッピング | `TokenToUserMapping` | `preferred_username` と `name` |

XML では、`com.apple.extensiblesso` ペイロードの中に次のように書きます。

```xml
<key>PlatformSSO</key>
<dict>
  <key>AuthenticationMethod</key>
  <string>Password</string>
  <key>UseSharedDeviceKeys</key>
  <true/>
  <key>EnableCreateUserAtLogin</key>
  <true/>
  <key>NewUserAuthenticationMethods</key>
  <array>
    <string>Password</string>
  </array>
  <!-- ここが認証済ゲストモードの指定 -->
  <key>NewUserAuthorizationMode</key>
  <string>Temporary</string>
  <key>TokenToUserMapping</key>
  <dict>
    <key>AccountName</key>
    <string>preferred_username</string>
    <key>FullName</key>
    <string>name</string>
  </dict>
</dict>
```

これは抜粋です。実際には、SSO 拡張の識別子や IdP の URL なども必要です。
また、`AuthenticationMethod` は、元記事では管理者用に `UserSecureEnclaveKey` を指定しています。

利用者がアカウント名を入力できるように、ログイン画面を「名前とパスワード」の表示にする設定も別に必要です。
`com.apple.loginwindow` ペイロードの `SHOWFULLNAME` を `true` にします。

`TemporarySessionQuickLogin` を `true` にすると、利用者の交代が速くなります。
その代わり、ログアウトのたびに消えるのは「書類」「デスクトップ」「ダウンロード」などの一部だけで、残りは 8 時間ごとの削除まで残ります。
データを残さないことが目的なら、無効のままがよいでしょう。

## Entra ID は必要か

必須ではありません。
Platform SSO に対応した IdP と SSO 拡張の組み合わせがあれば、ほかの IdP でも構いません。

### Keycloak で代替できるか

Keycloak 本体は Platform SSO に対応していません。
[対応を求める Issue](https://github.com/keycloak/keycloak/issues/52216) は開いたままで、2026 年 12 月の時点のラベルは `status/triage` (内容の確認待ち) です。
Issue の提案では、macOS のアカウント作成は対象外とされています。

代わりに使えるのが、オスロ大学が公開している 2 つのオープンソースです。

- [keycloak-psso-extension](https://github.com/unioslo/keycloak-psso-extension): Keycloak に入れる拡張
- [Weblogin SSO](https://github.com/unioslo/weblogin-mac-sso-extension): Mac 側の SSO 拡張

MDM の Fleet が、これを使った[構築ガイド](https://fleetdm.com/guides/set-up-platform-sso-with-keycloak)を 2026 年 12 月に公開しました。
個人用の Mac で Keycloak にパスワードなしでサインインするところまでは、このとおりに進められます。

では、共用 Mac の機能はどうでしょうか。

| 機能 | Keycloak + オスロ大学の拡張 |
|---|---|
| Mac と利用者の登録、アプリへの SSO | ○ 手順が公開されている |
| 初期設定中の登録 (Simplified Setup) | ○ 手順が公開されている |
| 認証済ゲストモード | △ 必要な認証方式には対応。手順は見つからない |
| IdP のグループによる権限の割り当て | ○ README に設定方法がある |

**認証済ゲストモードは、使える見込みはあるものの、確認が必要** という評価です。
根拠は 2 つあります。

- Weblogin SSO のソースコードには、認証済ゲストモードで使えるパスワード方式と、macOS 27 の Web ログイン方式の処理がある
- 同じ大学の [psso-ad-kerberos](https://github.com/unioslo/psso-ad-kerberos) の README に、「一時アカウントにパスワード以外の方式でログインすると、再起動後の初回だけ Kerberos のチケットを取得できない」という制限が載っている。一時アカウントでも試していることがうかがえる

一方で、Fleet のガイドは Secure Enclave の鍵を使う構成です。
先ほどの表のとおり、**この方式のままでは認証済ゲストモードは使えません**。
パスワードか Web ログインに変えて、自分で検証する必要があります。

### Keycloak を選ぶときの手間

Entra ID なら Microsoft が用意しているものを、自分で用意することになります。

- **SSO 拡張のビルドと署名**: Weblogin SSO を自分の Bundle ID でビルドし、Apple Developer ID で署名して公証を受ける。Apple Developer Program への登録が必要
- **ドメインとアプリの関連付け**: `apple-app-site-association` ファイルを Keycloak と同じホスト名で公開する。Keycloak はこのパスを配信しないので、前段のリバースプロキシなどに置く
- **Keycloak の条件**: 26.5 以降で、データベースは PostgreSQL か MariaDB。`declarative-ui` 機能を有効にする
- **Keycloak の設定**: クライアント ID は `psso` で固定。「Revoke Refresh Token」はオフにする
- **公開範囲**: FileVault の解除時にも IdP に接続するので、VPN なしで Keycloak に届く必要がある。管理コンソールは外に出さない

拡張はまだ 0.x 版で、12 月 18 日に [0.59b](https://github.com/unioslo/keycloak-psso-extension/releases/tag/0.59b) が出たところです。
Keycloak を更新するときは、拡張が動くかどうかも毎回確認することになります。
ログインできなくなると Mac 自体が使えないので、Web アプリの SSO より慎重に扱いたいところです。

### ほかの IdP

- **Okta**: Platform SSO に対応している。認証済ゲストモードへの対応は、調べた範囲では確認できなかった
- **[authentik](https://docs.goauthentik.io/endpoint-devices/authentik-agent/device-authentication/local-device-login/macos)**: 2026.11 で Web ログインに対応した。ただし有償の Enterprise 版の機能で、まだプレビュー。パスワード方式には対応していない
- **Google Workspace**: 元記事によると対応していない

### Entra ID でも気をつけること

Entra ID を使う場合も、Microsoft のドキュメントに気になる記述があります。

- [Intune のドキュメント](https://learn.microsoft.com/en-us/intune/device-configuration/settings-catalog/configure-platform-sso-scenarios-macos)では、New User Authorization Mode で対応している値は **Standard と Admin だけ** とされている。`Temporary` は載っておらず、「記載のない設定はサポートしない」とも書かれている
- [共有 Mac のドキュメント](https://learn.microsoft.com/en-us/entra/identity/devices/device-join-macos-platform-single-sign-on-multi-user-device)では、**複数人で共有する Mac は条件付きアクセスの対象外** とされている

元記事のとおり動作はしますが、認証済ゲストモードについて Microsoft のサポートを受けられるかは、導入前に確認した方がよさそうです。

## Jamf Pro は必要か

Jamf Pro である必要はありませんが、**MDM は必要** です。
Apple のスキーマ定義で、このプロファイルは手動でインストールできないことになっています。

MDM に求められるのは、次の機能です。

- `com.apple.extensiblesso` のプロファイルを、必要なキーをすべて含めて配れる
- **Bootstrap Token** に対応している (認証済ゲストモードの要件)
- SSO 拡張のアプリを配れる
- 初期設定中に登録まで済ませるなら、Automated Device Enrollment (ADE) に対応している

管理画面に `Temporary` の選択肢がなくても、自分で書いたプロファイルをそのまま配れる MDM なら設定できます。

| MDM | 特徴 | 注意すること |
|---|---|---|
| [Fleet](https://fleetdm.com/) | Entra ID、Okta、Keycloak の Platform SSO の構築ガイドがそろっている。プロファイルの配布は無料版でも使える | 初期設定の自動化は有償の Premium が必要 |
| Intune | Entra ID とまとめて管理できる | 上で書いたとおり、`Temporary` はドキュメントにない |
| [Apple Business](https://support.apple.com/guide/business/manage-the-built-in-device-management-service-axmc7864dd73/web) の内蔵 MDM | [無料](https://www.apple.com/newsroom/2026/03/introducing-apple-business-a-new-all-in-one-platform-for-businesses-of-all-sizes/)。自作のプロファイルをアップロードできる | Platform SSO のプロファイルを受け付けるか、Bootstrap Token に対応しているかは確認できなかった |
| [NanoMDM](https://github.com/micromdm/nanomdm) | オープンソース。Bootstrap Token を保存できる。Weblogin SSO のテスト環境でも使われている | 管理画面はなく、証明書の発行なども自分で用意する |

どれも、認証済ゲストモードが動いたという報告までは見つかりませんでした。

Keycloak と組み合わせるなら、構築ガイドのある **Fleet が第一候補** です。
すでに別の MDM を使っているなら、乗り換える前に、自作のプロファイルを配れるかどうかと Bootstrap Token への対応を確認するとよいでしょう。

## ほかに便利な機能

### 共用 Mac で役立つもの

- **ログイン時のアカウント作成** (macOS 14 以降): `NewUserAuthorizationMode` を `Standard` などにすると、作られたアカウントがログアウト後も残る。[Apple の使い分けの例](https://support.apple.com/guide/deployment/shared-device-overview-depa60247ff8/web)では、同じ人が繰り返し使う教室や交代勤務にはこちら、入れ替わりで一時的に使う病院や図書館には認証済ゲストモードが挙げられている。
- **Web ログイン** (macOS 27 以降): ログイン画面に IdP の Web ページを表示する。**多要素認証や QR コードでのログインを、Mac のログイン画面で使える**。パスキーも使えるが、FileVault の解除画面では使えない。
- **[Tap to Login](https://support.apple.com/guide/deployment/platform-sso-with-authenticated-guest-mode-wew33n9w5u12/web)** (macOS 26 以降): iPhone や Apple Watch を NFC リーダーにかざしてログインする。認証済ゲストモードと組み合わせて使う。Apple Wallet のプログラムへの参加や、IdP の対応も必要なので、導入のハードルは高い。
- **ログイン前のネットワーク接続** (macOS 27 以降): FileVault の解除画面やログイン画面で、別の Wi-Fi を選んだり、認証ページのある Wi-Fi に接続したりできる。

パスワードだけで誰でもログインできることが気になるなら、注目は Web ログインです。
Weblogin SSO にも処理が入っているので、Keycloak の認証フローを Mac のログイン画面で使える可能性があります。

### 個人用の Mac で役立つもの

- **[初期設定中の登録](https://support.apple.com/guide/deployment/platform-sso-with-automated-device-enrollment-k9m3yknk3c06/web)** (macOS 26 以降): 箱から出した Mac の初期設定で IdP にサインインすると、アカウントの作成と Platform SSO の登録まで終わる。
- **パスワードの同期**: Mac のパスワードを IdP のパスワードとそろえる。
- **ログインポリシー** (macOS 15 以降): パスワード方式で、FileVault の解除、ログイン、ロック解除のときに IdP での認証を必須にする。オフラインで使える期間も決められる。退職者のアカウントを止めたいときに役立つ。
- **Touch ID の必須化** (macOS 27 以降): パスワードに加えて Touch ID を求める。
- **グループによる権限の管理** (macOS 14 以降): IdP のグループに応じて、管理者権限を付けたり外したりする。`sudo` の権限や、プリンタの追加といった操作ごとの権限も割り当てられる。
- **IdP アカウントでの認可** (macOS 14 以降): 管理者のパスワードを求めるダイアログで、その Mac にアカウントのない IT 担当者が、自分の IdP アカウントを使える。共通の管理者パスワードを配らずに済む。

どの機能も、SSO 拡張と IdP の対応が必要です。
Apple のドキュメントに載っていても、使っている IdP で動くとは限りません。

## 導入する前に知っておきたいこと

- **FileVault と認証済ゲストモードの併用は macOS 27 以降**。macOS 26 では、どちらかを諦めることになる
- **ネットワークがないとログインできない**。FileVault の解除時は、VPN や 802.1X 認証を使わずに IdP に届く必要がある。社内の Wi-Fi が 802.1X なら、別のネットワークを用意する
- **IdP が止まると、一時アカウントでは誰もログインできない**。ローカルの管理者アカウントを残し、`NonPlatformSSOAccounts` に指定して Platform SSO の対象から外しておく。FileVault の復旧キーも保管しておく
- **一時アカウントで個人の Apple Account にサインインできてしまう**。元記事では、プロファイルで変更を禁止することを勧めている

## どう選ぶか

| 状況 | おすすめ |
|---|---|
| Entra ID を使っていて、早く確実に始めたい | 元記事と同じ Entra ID + Jamf Pro |
| Entra ID はあるが、Jamf Pro はない | Entra ID のまま、今の MDM で自作のプロファイルを配れるか試す |
| Keycloak を使っていて、Mac を個人に割り当てている | Keycloak + Fleet (Premium)。公開されているガイドのとおりに進められる |
| Keycloak を使っていて、Mac を共用したい | まず 1 台で認証済ゲストモードを検証する。台数が少なければ、手間に見合うかも考える |

## まとめ

- Platform SSO は、IdP のアカウントを Mac のログインから使えるようにする macOS の機能。IdP、SSO 拡張、MDM の 3 つを組み合わせて使う
- 認証済ゲストモードの設定は Apple が決めたキーで書かれていて、Entra ID や Jamf Pro に固有のものではない
- Keycloak は、オスロ大学の拡張で Platform SSO に対応できる。認証済ゲストモードは見込みはあるが、公開された手順はなく、検証が必要
- MDM は必須。Jamf Pro 以外なら、Keycloak の構築ガイドもある Fleet が有力
- macOS 27 の Web ログインに IdP が対応すれば、共用 Mac のログイン画面でも多要素認証を使える

## 付録: Mac の管理で設定しておくと便利な項目 {#device-management-settings}

MDM を導入すると、Platform SSO のほかにもいろいろな設定を配れます。
数が多いので、効果が大きいと思うものを選びました。
バージョンやキーは、[Apple のスキーマ定義](https://github.com/apple/device-management)と公式ドキュメントで確認しています。

表に出てくる「宣言」は、宣言型デバイス管理 (DDM) の設定です。
従来のプロファイルやコマンドの代わりに Apple が移行を進めている方式で、新しい設定の多くは DDM だけで提供されます。
使えるかどうかは MDM の対応によります。
表では、名前の先頭の `com.apple.configuration.` を省略しています。

### 最初に設定したいもの

| 設定 | キー | 効果 |
|---|---|---|
| [FileVault の強制と復旧キーの預かり](https://support.apple.com/guide/deployment/manage-filevault-with-device-management-dep0a2cb7686/web) | `com.apple.MCX.FileVault2` の `ForceEnableInSetupAssistant` (macOS 14 以降、ADE が必要)、`com.apple.security.FDERecoveryKeyEscrow` | 初期設定の時点でディスクを暗号化する。復旧キーを MDM に預けておけば、パスワードを忘れても復旧できる |
| [OS 更新の期限](https://support.apple.com/guide/deployment/software-update-declarative-configuration-depca14ecd4d/web) | 宣言 `softwareupdate.enforcement.specific` (macOS 14 以降) | 指定した日時までに利用者が更新しなければ、強制的にインストールする |
| [OS 更新の動作](https://support.apple.com/guide/deployment/software-update-settings-declarative-dep0578d8b8a/web) | 宣言 `softwareupdate.settings` (macOS 15 以降) | 自動更新を常に有効にする、メジャーアップデートの表示を遅らせる、などを決める |
| [パスワードと画面ロック](https://support.apple.com/guide/deployment/passcode-declarative-configuration-depf72b010a8/web) | 宣言 `passcode.settings` (macOS 13 以降) | パスワードの長さや、自動でロックするまでの時間を決める |
| 管理者アカウントの作成とパスワードの変更 | `AccountConfiguration` コマンドと `SetAutoAdminPassword` コマンド (ADE が必要) | 管理用のアカウントを自動で作り、パスワードを後から変更できる。端末ごとに別のパスワードにして定期的に変える機能を備えた MDM もある |
| [復旧モードのロック](https://support.apple.com/guide/deployment/startup-security-dep5810e849c/web) | [`SetRecoveryLock` コマンド](https://developer.apple.com/documentation/devicemanagement/set-recovery-lock-command) (Apple シリコン、macOS 11.5 以降) | 復旧モードに入るときにパスワードを求める |

**OS 更新の設定は、macOS 27 に上げる前に見直しが必要です。**
[macOS 27 では、従来の更新コマンドや、制限のプロファイルによる更新の延期が動かなくなりました](https://support.apple.com/en-us/148830)。
`forceDelayedSoftwareUpdates` などで更新を遅らせている場合は、上の表の宣言に移行しておきます。

パスワードの同期を使う場合は、`passcode.settings` でパスワードの有効期限を設定しない方がよいでしょう。
Apple は、変更のルールは Mac ではなく IdP で決めるように勧めています。

### 利用者の手間と問い合わせを減らすもの

セキュリティソフトや Web 会議のアプリを配ると、許可を求めるダイアログがたくさん出ます。
先に許可しておけば、利用者が迷わずに済みます。

| 設定 | キー | 効果 |
|---|---|---|
| [プライバシーの許可 (PPPC)](https://support.apple.com/guide/deployment/privacy-preferences-policy-control-payload-dep38df53c2a/web) | `com.apple.TCC.configuration-profile-policy` | セキュリティソフトに「フルディスクアクセス」を許可する、など |
| [アプリの許可をまとめて確認](https://support.apple.com/guide/deployment/manage-privacy-consent-dep1b0132508/web) | 宣言 `app.settings` の `Privacy` (macOS 27 以降、ADE が必要) | カメラやマイクなどの許可を、組織からの説明を付けた 1 つのダイアログにまとめる |
| [システム拡張の許可](https://support.apple.com/guide/deployment/system-extensions-in-macos-depa5fb8376f/web) | `com.apple.system-extension-policy` | VPN やセキュリティソフトの拡張を、利用者の操作なしで有効にする。利用者が削除できないようにもできる (macOS 15 以降) |
| [ログイン項目の許可](https://support.apple.com/guide/deployment/manage-login-items-background-tasks-mac-depdca572563/web) | `com.apple.servicemanagement` (macOS 13 以降) | 業務に必要な常駐ソフトを自動で許可する |

PPPC には、許可できないものがあります。
**カメラ、マイク、画面収録は、PPPC では拒否しかできません**。
画面収録は、`AllowStandardUserToSetSystemService` を指定すると、管理者でない利用者が自分で許可できるようになります。
Web 会議で画面を共有できない、という問い合わせを減らせます。

また、PPPC の「アクセシビリティ」は macOS 27 で非推奨になり、代わりに `app.settings` を使うように案内されています。

### 情報の持ち出しを防ぐもの

| 設定 | キー | 効果 |
|---|---|---|
| [外部ストレージの制限](https://support.apple.com/guide/deployment/storage-management-declarative-configuration-dep2b9f009ed/web) | 宣言 `diskmanagement.settings` (macOS 15 以降) | USB メモリなどの接続を禁止する |
| [アプリの実行の制限](https://support.apple.com/guide/deployment/app-settings-configuration-depd65c456fa/web) | 宣言 `app.settings` の `AllowedBinaries` と `DeniedBinaries` (macOS 27 以降、ADE が必要) | 署名した開発者 (Team ID) などを条件に、実行を許可または禁止する |
| [外部の AI との連携の制限](https://support.apple.com/guide/deployment/external-intelligence-declarative-depedd7d23ef/web) | 宣言 `external-intelligence.settings` (macOS 26.4 以降) | Siri などから外部の AI サービスを使えないようにする。会社で契約したワークスペースだけを許可することもできる |
| [Apple の機能の制限](https://support.apple.com/guide/deployment/restrictions-for-mac-depba790e53/web) | `com.apple.applicationaccess` の `allowAirDrop`、`allowCloudDocumentSync`、`allowiPhoneMirroring` など | AirDrop、iCloud への同期、iPhone ミラーリングを個別に禁止する |

外部ストレージの `ReadOnly` は名前から誤解しやすいので注意してください。
USB メモリを読み取り専用で使えるようになるのではなく、DVD のように **もともと書き込めないものだけ** を使える設定です。

これまで Santa などの専用ツールが必要だったアプリの実行制限は、macOS 27 で標準の機能になりました。
ただし、`AllowedBinaries` に漏れがあると業務のアプリも止まります。
まずは `DeniedBinaries` で特定のアプリだけを禁止する方が安全です。

### 共用 Mac で追加したいもの

この記事のような共用 Mac では、`com.apple.applicationaccess` の次の制限も役立ちます。

- `allowAccountModification` を `false`: Apple Account などの追加や変更を禁止する。元記事が勧めていた対策
- `allowEraseContentAndSettings` を `false`: 「すべてのコンテンツと設定を消去」を使えないようにする
- `allowLocalUserCreation` を `false`: システム設定からユーザを追加できないようにする

### どこから決めればよいか

自分で一から選ぶのは大変なので、[macOS Security Compliance Project (mSCP)](https://github.com/usnistgov/macos_security) を出発点にすると楽です。
NIST などが公開しているオープンソースで、NIST SP 800-53 などの基準に沿ったプロファイル、DDM の宣言、確認用のスクリプトを生成できます。

ただし、基準の項目をすべて有効にすると、業務に支障が出ることがあります。
次の順に進めるのがおすすめです。

1. 「最初に設定したいもの」を、少数の Mac で試してから全体に広げる
2. 使っているアプリに合わせて、許可の設定を配る
3. 持ち出しの制限は、代わりの手段 (共有ストレージなど) を用意してから有効にする
