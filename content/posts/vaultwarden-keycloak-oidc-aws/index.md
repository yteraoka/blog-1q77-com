---
title: "Vaultwarden を Keycloak の SSO でログインできるようにして AWS で動かす"
date: 2026-12-24T21:00:00+09:00
draft: false
tags: ["Vaultwarden", "Bitwarden", "Keycloak", "AWS", "1Password"]
image: cover.png
author: "@yteraoka"
categories:
  - IT
description: |
  Bitwarden 互換サーバーの Vaultwarden を AWS で Self-host し、Keycloak の OIDC でシングルサインオンする方法をまとめた。
  Windows、Mac、iPhone、Android、ブラウザでの使い方、運用で気をつけること、1Password との比較も。
---

[Vaultwarden](https://github.com/dani-garcia/vaultwarden) は、パスワードマネージャー [Bitwarden](https://bitwarden.com/) と互換性のある、非公式のサーバーです。
公式のアプリやブラウザ拡張機能を、そのまま接続して使えます。

2025 年 12 月の 1.35.0 で、OpenID Connect (OIDC) によるシングルサインオン (SSO) に対応しました。
本家の Bitwarden では Enterprise プランの機能です。
そこで、Keycloak と組み合わせて AWS で動かす方法を調べました。

先に結論を書いておきます。

- Keycloak でのログインは **問題なく動く**。設定する項目も多くない
- マスターパスワードは、生体認証か PIN を設定すれば普段は入力しなくてよい。デフォルトでは、パソコンはアプリやブラウザの再起動、スマートフォンは 15 分の放置でロックされる
- Keycloak で利用者を無効にすると、次のトークン更新が拒否され、**10 分以内に** Vaultwarden も使えなくなる。ただし設定を 1 つ間違えると止まらない
- AWS の費用は月に約 84 ドル。10 人くらいから 1Password Business より安くなるが、**更新と復旧を自分で担う手間は含まれていない**

> 2026-12-24 時点の Vaultwarden 1.38.0 と Keycloak 26.8.4 を使いました。
> 手元の Docker で、ALB の代わりに Caddy を置いて AWS と似た構成を作り、Web 版と CLI でログインから保存まで確認しています。
> **実際の AWS 環境には構築していません** (Terraform は `plan` まで)。デスクトップ、スマートフォン、ブラウザ拡張機能も実機では試しておらず、公式の資料とアプリのソースコードに基づいています。

## SSO で変わること、変わらないこと

Bitwarden の保管庫は、端末側で暗号化してからサーバーに送られます。
暗号化の鍵はマスターパスワードで守られていて、サーバーは中身を読めません。

SSO は、このうち「サーバーにログインする」部分だけを置き換えます。

| | SSO なし | SSO あり |
|---|---|---|
| ログイン | メールアドレスとマスターパスワード | Keycloak で認証 |
| 保管庫の復号 | マスターパスワード | マスターパスワード (登録済みの端末では省略可) |
| 2 要素認証 | Vaultwarden で設定 | Keycloak でまとめて設定できる |
| 退職者の停止 | Vaultwarden で個別に停止 | Keycloak で無効にすれば止まる |

得をするのは主に管理者です。
Keycloak の管理者や乗っ取った人でも、マスターパスワードがなければ保管庫は読めません。

マスターパスワードは、1Password でいえば **「アカウントのパスワード」** に当たります。自分で決めて覚え、保管庫を開くときに入力するものです。
1Password の Secret Key に相当するものは、Bitwarden にはありません。違いは[後で説明します](#secret-key)。

### マスターパスワードを入力する頻度 {#unlock}

入力するのは、ログインしたときと、ロックされた保管庫を開くときです。
ロックされるまでの時間は、アプリごとに決まっています。ソースコードで確認したデフォルトは次のとおりです。

| アプリ | ロックされるとき |
|---|---|
| ブラウザの拡張機能 | ブラウザを再起動したとき |
| デスクトップアプリ | アプリを再起動したとき |
| Web 版 | 15 分使わなかったとき |
| iPhone、Android | 15 分使わなかったとき |

ロックを開くだけなら、Keycloak のログインは要りません。
そして **生体認証か PIN を設定すれば、マスターパスワードの代わりに使えます** (Web 版を除く)。
設定した後も入力が必要になるのは、主に次のときです。

- ログアウトした後や、新しい端末でログインしたとき
- Windows で、デスクトップアプリを再起動したとき。Windows Hello を有効にしても、デフォルトではマスターパスワードか PIN を求められる。「アプリの再起動時にマスターパスワードを必要とする」をオフにすると省ける
- PIN の設定時に、再起動したらマスターパスワードを求めるようにしたとき

ロックされるまでの時間は、設定の「セッションタイムアウト」で変えられます。
ただし、本家にある「タイムアウトの上限を組織で決めるポリシー」に、Vaultwarden は対応していません。
「ロックしない」を選ぶ人がいても、管理者は止められないので、利用のルールとして伝えておきます。

### 登録済みの端末では、ログイン時の入力も省ける

1.38.0 で、本家の「信頼できるデバイスでの SSO」に相当する機能が入りました。
`SSO_TRUSTED_DEVICE_ENCRYPTION=true` で有効になります (デフォルトは無効)。

有効にすると、新しい端末でログインしたときに次の画面が出ます。

{{< figure src="trusted-device.png" width="350" alt="「デバイスの承認が必要です」という画面。「このデバイスを記憶する」のチェックボックスと、「他のデバイスから承認する」「マスターパスワードを使用」のボタンがある" >}}

ここで一度承認すると、その端末では次から Keycloak のログインだけで保管庫が開きました。
省けるのはログインのときだけです。ロックを開くときは、今までどおり生体認証、PIN、マスターパスワードのどれかを使います。

ただし、本家と違って次の制限があります。

- **最初のマスターパスワードの設定は必要**
- 管理者が端末を承認する機能には対応していない。すべての端末をなくしたら、マスターパスワードが必要になる

12 月 20 日に出たばかりの機能なので、まずは無効のまま始めるのがよさそうです。

## AWS での構成

{{< figure src="architecture.svg" alt="構成図。Bitwarden のクライアントは HTTPS で ALB に接続する。ALB はホスト名とパスを見て、vault.example.com 宛てを Vaultwarden に、sso.example.com 宛てを Keycloak に送る。どちらも ECS on Fargate で動く。Vaultwarden は EFS と RDS を、Keycloak は RDS を使う。Vaultwarden は OIDC のトークンを取得するため、ALB を経由して Keycloak にも接続する。" >}}

| 部品 | 使うもの | 理由 |
|---|---|---|
| 実行環境 | ECS on Fargate | OS の更新をしなくて済む |
| データベース | RDS for PostgreSQL | 自動バックアップと、任意の時点への復元が使える |
| ファイル | EFS | 添付ファイルと、トークンの署名鍵を置く |
| 秘密情報 | Secrets Manager | DB のパスワードと OIDC のクライアントシークレット |

すでに Keycloak があるなら、Vaultwarden の部分だけで足ります。

構成を決めるときに引っかかりやすい点が 3 つあります。

- **Vaultwarden は 1 台だけで動かす**: 端末への通知に使う WebSocket の接続先を、メモリで管理している。2 台にすると、一部の端末に通知できなくなる
- **公式イメージはデータの保存先に S3 を使えない**: ソースコードにはあるが、公式イメージのビルドでは有効になっていない
- **Vaultwarden からも `sso.example.com` に接続できる必要がある**: ALB の接続元を社内の IP アドレスなどに絞る場合は、Vaultwarden から出ていく通信の IP アドレスも許可する

### 費用

東京リージョンの料金データ (2026 年 12 月発行) から計算した月額です。730 時間で計算しました。

| 項目 | 月額 |
|---|---|
| Fargate: Vaultwarden (ARM、0.25 vCPU、0.5 GB) | 9.0 ドル |
| Fargate: Keycloak (ARM、0.5 vCPU、2 GB) | 21.2 ドル |
| ALB | 17.7 ドル |
| RDS (db.t4g.micro、シングル AZ、20 GB) | 21.0 ドル |
| パブリック IPv4 アドレス 4 つ | 14.6 ドル |
| Secrets Manager 2 つ | 0.8 ドル |
| **合計** | **約 84 ドル** |

このほかに、ALB の処理量に応じた料金 (1 LCU を使い続けても月に 6 ドル弱)、バックアップ、ログ、データ転送の料金が少しかかります。
RDS をマルチ AZ にすると約 21 ドル増えます。

NAT Gateway を使わずに済むように、タスクはパブリックサブネットに置き、セキュリティグループで ALB からの通信だけを許可しています。

## 構築する

Terraform のコードは長いので、全体は [main.tf](main.tf) に置きました。
既存の VPC とサブネット、`vault` と `sso` の両方のホスト名を含む ACM の証明書を変数で渡します。
ここでは、間違えると困るところだけを説明します。

### 1. 秘密情報を state に残さない

DB のパスワードなどは、`ephemeral` と `secret_string_wo` を使って生成します。
こうすると、Terraform の state や plan に値が残りません。

```hcl
ephemeral "random_password" "this" {
  for_each = toset(["vaultwarden", "keycloak", "client", "bootstrap"])
  length   = 40
  special  = false
}
```

これを Secrets Manager に保存し、ECS のタスク定義の `secrets` でコンテナに渡します。

### 2. Keycloak の管理画面を公開しない

Keycloak の[公式ドキュメント](https://www.keycloak.org/server/reverseproxy)は、`/admin/` や `/realms/master/` を外部に公開しないように勧めています。
そこで、誰でも使えるのはログインに必要なパスだけにします。

```hcl
# 誰でも使えるのは、ログインに必要なパスだけ
resource "aws_lb_listener_rule" "keycloak_public" {
  listener_arn = aws_lb_listener.https.arn
  priority     = 20
  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.keycloak.arn
  }
  condition {
    host_header { values = [local.sso_host] }
  }
  condition {
    path_pattern { values = ["/realms/${local.realm}/*", "/resources/*"] }
  }
}
```

この 2 つのパスだけで、Vaultwarden へのログインが動くことを確認しました。
管理画面を含むほかのパスは、次の優先順位のルールで、管理者の IP アドレスからだけ許可しています。

### 3. Vaultwarden の設定

ECS のタスク定義に書く環境変数です。

```hcl
environment = [for k, v in {
  DOMAIN                  = "https://${local.vault_host}"
  IP_HEADER               = "X-Forwarded-For"
  SIGNUPS_ALLOWED         = "false"
  PASSWORD_HINTS_ALLOWED  = "false"
  ORG_CREATION_USERS      = "admin@example.com"
  ORG_EVENTS_ENABLED      = "true"
  SSO_ENABLED             = "true"
  SSO_ONLY                = "true"
  SSO_SIGNUPS_MATCH_EMAIL = "false"
  SSO_AUTHORITY           = "https://${local.sso_host}/realms/${local.realm}"
  SSO_SCOPES              = "profile email offline_access"
  SSO_CLIENT_ID           = "vaultwarden"
} : { name = k, value = v }]
```

`DATABASE_URL` と `SSO_CLIENT_SECRET` は Secrets Manager から渡します。
特に大事なのは次の項目です。

| 設定 | 意味 |
|---|---|
| `DOMAIN` | OIDC のコールバック URL はこの値から作られる |
| `IP_HEADER` | ALB は `X-Real-IP` を付けない。デフォルトのままだと、全員が ALB の IP アドレスとして扱われ、ログイン回数の制限も共有してしまう |
| `SSO_ONLY` | マスターパスワードによるログインを禁止する |
| `SSO_SIGNUPS_MATCH_EMAIL` | `true` (デフォルト) だと、同じメールアドレスの既存アカウントと自動で結び付く。新規に構築するなら不要 |
| `SSO_AUTHORITY` | Keycloak の realm の URL。末尾に `/` を付けない |
| `SSO_SCOPES` | `offline_access` を付けないと、30 分使わないだけで再ログインになる |

管理画面 (`/admin`) は、`ADMIN_TOKEN` を設定しなければ無効のままです。
必要なときだけ有効にするのが安全です。

### 4. デプロイして DB を用意する

`terraform apply` の後、Vaultwarden と Keycloak のための DB とユーザーを作ります。
RDS は外から接続できないので、そのための ECS タスクを 1 回だけ実行します。
セキュリティグループには `vaultwarden-sso-app` を指定します。

```bash
aws ecs run-task --cluster vaultwarden-sso --launch-type FARGATE \
  --task-definition vaultwarden-sso-db-init \
  --network-configuration 'awsvpcConfiguration={subnets=[subnet-xxxx],securityGroups=[sg-xxxx],assignPublicIp=ENABLED}'
```

DB ができるまで、2 つのサービスは起動に失敗し続けます。
終わったら起動し直します。

```bash
for s in keycloak vaultwarden; do
  aws ecs update-service --cluster vaultwarden-sso --service $s --force-new-deployment
done
```

最後に、`vault.example.com` と `sso.example.com` を DNS で ALB に向けます。

### 5. Keycloak を設定する

ECS Exec で Keycloak のコンテナに入ります。
手元に [Session Manager プラグイン](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-working-with-install-plugin.html)が必要です。

```bash
aws ecs execute-command --cluster vaultwarden-sso --task <タスク ID> \
  --container keycloak --interactive --command /bin/bash
```

コンテナの中で、realm、クライアント、利用者を作ります。

```bash
cd /opt/keycloak/bin
./kcadm.sh config credentials --server http://localhost:8080 --realm master \
  --user tmpadmin --password "$KC_BOOTSTRAP_ADMIN_PASSWORD"

# realm: ブルートフォース対策を有効にし、アクセストークンの有効期間を 10 分にする
./kcadm.sh create realms -s realm=example -s enabled=true \
  -s bruteForceProtected=true -s accessTokenLifespan=600

# 初回ログイン時に、全員にワンタイムパスワードの設定を求める
./kcadm.sh update authentication/required-actions/CONFIGURE_TOTP -r example \
  -s defaultAction=true

# Vaultwarden 用のクライアント
./kcadm.sh create clients -r example \
  -s clientId=vaultwarden -s secret="$VAULTWARDEN_CLIENT_SECRET" \
  -s publicClient=false -s standardFlowEnabled=true \
  -s directAccessGrantsEnabled=false \
  -s 'redirectUris=["https://vault.example.com/identity/connect/oidc-signin"]' \
  -s 'attributes={"pkce.code.challenge.method":"S256"}'

# 利用者
./kcadm.sh create users -r example -s username=alice -s email=alice@example.com \
  -s firstName=Alice -s lastName=Example -s emailVerified=true -s enabled=true

# 初回ログイン時に変更させる仮のパスワード (入力を求められる)
./kcadm.sh set-password -r example --username alice --temporary
```

気をつけるのは次の 3 点です。

- **アクセストークンの有効期間は 10 分以上にする**: デフォルトの 5 分だと、Bitwarden のクライアントが「もうすぐ切れる」と判断する時間と重なって問題になると、[Vaultwarden の Wiki](https://github.com/dani-garcia/vaultwarden/wiki/Enabling-SSO-support-using-OpenId-Connect#keycloak)に書かれている
- **メールアドレスを確認済みにする**: `emailVerified` が `false` の利用者は、Vaultwarden に登録できない
- **`tmpadmin` を残さない**: 初期設定用の一時的なアカウントなので、管理画面で自分用の管理者を作り、ワンタイムパスワードも設定してから削除する

### 6. ログインしてみる

`https://vault.example.com` を開き、メールアドレスを入れて「シングルサインオンを使用する」を選びます。

{{< figure src="login.png" width="350" alt="Vaultwarden のログイン画面。メールアドレスの入力欄の下に「シングルサインオンを使用する」のボタンだけがある" >}}

Keycloak でログインすると、初回だけマスターパスワードの設定画面になります。
見出しが「組織に参加」と表示されますが、これは本家の画面を流用しているためで、実際に組織に入るわけではありません。

**デフォルトでは、realm にいる人は誰でもアカウントを作れます。**
招待した人だけに限るなら、`SSO_SIGNUPS_ALLOWED=false` にします。

チームでパスワードを共有するには、Web 版で「組織」を作ってメンバーを招待します。
本人が参加した後に、管理者の承認も必要です ([理由](#sharing))。招待メールを送るには、Amazon SES などの SMTP の設定をします。

### うまくいかないとき

| 症状 | 原因 |
|---|---|
| `You need to verify your email with your provider` | Keycloak の利用者のメールアドレスが未確認 |
| `Existing SSO user with same email` | Keycloak の利用者を作り直した。[後で説明します](#recreate-user) |
| `Existing non SSO user with same email` | SSO を使う前に作ったアカウントがある。移行する間だけ `SSO_SIGNUPS_MATCH_EMAIL=true` にする |
| Keycloak で `Invalid parameter: redirect_uri` | `DOMAIN` と、Keycloak に登録したリダイレクト URI が合っていない |
| `Failed to discover OpenID provider` | コンテナから `SSO_AUTHORITY` に接続できない。URL の間違いやセキュリティグループを確認する |

## 各端末で使う

使うのは Bitwarden の公式アプリです。どの端末でも流れは同じです。

1. ログイン画面で、接続先を **「自己ホスト型」** (Self-hosted) に切り替える
2. **「サーバー URL」** に `https://vault.example.com` を入れて保存する
3. メールアドレスを入れて、シングルサインオンを選ぶ
4. ブラウザで Keycloak にログインする
5. マスターパスワードを入れる
6. 設定で生体認証か PIN を有効にする ([理由](#unlock))

最初に接続先を切り替えないと、本家の bitwarden.com にログインしようとします。
配布の案内では、ここを特に目立たせておくのがよさそうです。

本家で必要になる「SSO 識別子」は、Vaultwarden では実質的に使われていません。
Web 版と、iPhone、Android のアプリでは自動で入力されます。
聞かれた場合は何を入れても構いません。CLI では入力を求められ、適当な文字列で先に進めました。

### Web ブラウザ

Web 版はそのまま `https://vault.example.com` を開くだけです。
ただし、普段の自動入力には [拡張機能](https://bitwarden.com/download/)を使います。Chrome、Edge、Firefox、Safari などに対応しています。

1. 拡張機能を入れて開き、「アクセス中」の横から「自己ホスト型」を選んで、サーバー URL を設定する
2. 「シングルサインオンを使用する」を選ぶと新しいタブが開くので、Keycloak にログインする
3. 拡張機能に戻って、マスターパスワードを入れる

入れたら、ブラウザに元から付いているパスワードの保存機能は無効にしておきます。両方が有効だと、どちらに保存したのか分からなくなります。

会社の端末に配るなら、Chrome のポリシーなどで拡張機能にサーバー URL を配布できます。
拡張機能の設定項目は `environment.base` です。

### Windows

ブラウザでの自動入力だけなら、拡張機能だけで足ります。
次のことをしたいときに、デスクトップアプリも入れます。

- **Windows Hello で開く**: 拡張機能の生体認証は、デスクトップアプリと連携して動く
- ブラウザ以外のアプリで使うパスワードを、すぐに取り出す
- SSH 鍵を保管して、SSH エージェントとして使う

ログインするとブラウザが開き、終わると `bitwarden://` のリンクでアプリに戻ります。
戻るときに確認が出たら許可します。
Firefox では、ログイン後に保管庫が空に見える不具合が Wiki で報告されています。うまくいかなければ、ほかのブラウザで試してください。

### Mac

使い方は Windows と同じで、Touch ID で開けます。
ブラウザの拡張機能と生体認証で連携するなら、**Mac App Store 版** を入れます。
Bitwarden の[開発者向けの資料](https://contributing.bitwarden.com/getting-started/clients/browser/biometric/)では、App Store 以外で入れたものは対応外とされています。

Safari の拡張機能は、デスクトップアプリに含まれています。

### iPhone

1. App Store で「Bitwarden Password Manager」を入れる
2. 「ログイン先」を「自己ホスト型」にして、サーバー URL を設定する
3. メールアドレスを入れ、シングルサインオンを選んで Keycloak にログインする
4. マスターパスワードを入れる
5. Bitwarden の設定で Face ID を有効にする

続いて、iPhone の「設定」>「一般」>「自動入力とパスワード」で Bitwarden をオンにします。
これで Safari やアプリのログイン画面に候補が出ます。
Apple の「パスワード」アプリも候補に出て紛らわしければ、オフにします。

### Android

1. Google Play で「Bitwarden Password Manager」を入れる
2. iPhone と同じ手順でサーバー URL を設定し、ログインする
3. Bitwarden の「設定」>「自動入力」で **「自動入力サービス」** をオンにし、Android の設定画面で Bitwarden を選ぶ
4. Chrome で使うなら、同じ画面の **「Chrome 自動入力の結合を使用」** もオンにする
5. パスキーも使うなら「パスキー管理」から Bitwarden を選ぶ (Android 14 以降)

### スマートフォンへの即時同期

ほかの端末での変更をスマートフォンにすぐ反映するには、プッシュ通知の設定が必要です。
[bitwarden.com/host](https://bitwarden.com/host/) で ID とキーを発行し、`PUSH_ENABLED=true`、`PUSH_INSTALLATION_ID`、`PUSH_INSTALLATION_KEY` を設定します。
通知は Bitwarden 社のサーバーを経由します。

F-Droid 版のアプリでは通知が届きません。App Store か Google Play のものを使います。

## 暗号化したまま共有できる仕組み {#sharing}

保管庫は各自のマスターパスワードで守られているのに、組織ではパスワードを共有できます。
共有するパスワードは、マスターパスワードではなく **「組織の鍵」** で暗号化されているからです。その鍵を、公開鍵暗号を使ってメンバーに渡します。

| 鍵 | 使い道 | 守り方 |
|---|---|---|
| ユーザーの鍵 | 個人の保管庫を暗号化する | マスターパスワードから作った鍵で暗号化 |
| 公開鍵 | その人に渡す鍵を暗号化する | 秘密ではないので、そのままサーバーに置く |
| 秘密鍵 | 自分宛ての鍵を開ける | ユーザーの鍵で暗号化 |
| 組織の鍵 | 共有するパスワードを暗号化する | メンバーごとに、本人の公開鍵で暗号化 |

A さんが B さんと共有するときの流れです。

1. A さんが組織を作ると、A さんの端末で組織の鍵が作られる
2. A さんが B さんを招待し、B さんが参加する
3. A さんが B さんを承認する。このとき A さんの端末が、組織の鍵を B さんの公開鍵で暗号化してサーバーに送る
4. B さんの端末が、マスターパスワード、ユーザーの鍵、秘密鍵、組織の鍵の順にたどって、共有されたパスワードを開く

公開鍵のほかは、どの鍵も暗号化した状態でサーバーに置かれます。
承認が必要なのは、手順 3 を、組織の鍵を持っている人の端末で行うためです。

この仕組みから、次のことに注意が必要だとわかります。

- **メンバーを外しても、組織の鍵は変わらない**: 外した人が、鍵や中身を手元に残している可能性がある。退職時に共有パスワードを変えるのはこのため
- **コレクションを分けても、鍵は分かれない**: 見られる範囲を制限しているのはサーバー。[次の節](#split-organizations)で説明する
- **承認のときは「パスフレーズ」を照合する**: サーバーが乗っ取られていると、偽の公開鍵を渡されて組織の鍵を盗まれるおそれがある。承認の画面に出る単語の並びが、相手の設定画面にある「アカウントのパスフレーズ」と同じか、電話などで確かめる。マスターパスワードのパスフレーズとは別のもので、相手に伝えても問題ない

### 組織を分けるか、コレクションを分けるか {#split-organizations}

組織の鍵は、**組織ごとに 1 つ** 作られます。
1 つの Vaultwarden に複数の組織を作れて、利用者は 1 つのアカウントで複数の組織に参加できます。
どの組織に入れるかは、Keycloak ではなく、Vaultwarden での招待と承認で決まります。

組織の中は「コレクション」で区切れますが、鍵は共通です。

| 分け方 | 鍵 | 見られる範囲を分ける仕組み |
|---|---|---|
| 組織 | 組織ごとに別 | 暗号 |
| コレクション | 組織の中で共通 | サーバーのアクセス制御 |

許可のないコレクションは、サーバーがデータを渡さないので、普段は見えません。
しかし暗号化されたデータが手に入れば、組織の鍵を持つ人は復号できます。次のような場合です。

- DB やバックアップを読めるサーバーの管理者が、その組織のメンバーでもある
- DB が漏れ、メンバーの誰か 1 人のマスターパスワードが破られる
- Vaultwarden のアクセス制御に脆弱性がある

そこで、次のように使い分けます。

- **部署やチームで見せる人を分けたいだけなら、コレクションで足りる**
- **サーバーの管理者や漏えいからも守りたいものは、別の組織にする**: AWS や Keycloak の管理者のパスワードなど。メンバーは最小限にする。[止まったときに備えた控え](#keycloak-down)も別に用意する

組織を増やすほど、招待、承認、退職時の削除の手間も増えます。分けるのは、特に重要なものだけにします。
また、所有者が 1 人だけだと、その人がいなくなったときに困ります。所有者は、どの組織でも 2 人以上にしておきます。

1Password の「保管庫」は、使い方ではコレクションに近いものです。
同じ感覚でコレクションを分けても、鍵までは分かれません。

## 運用で気をつけること

### 退職者を止められる設定になっているか {#offboarding}

SSO にする一番の目的なので、設定ごとに確かめました。
ログインした状態で、Keycloak の利用者を無効にした結果です。

| 設定 | 無効にした後 | 使わないと切れるまで |
|---|---|---|
| `offline_access` あり (この記事の設定) | 次のトークン更新で拒否される | 30 日 |
| `offline_access` なし | 次のトークン更新で拒否される | 30 分 |
| `SSO_AUTH_ONLY_NOT_SESSION=true` | **使い続けられる** | 30 日 (スマートフォンは 90 日) |

最初の 2 つでも、発行済みのアクセストークンは有効期間の 10 分が過ぎるまで使えます。

`SSO_AUTH_ONLY_NOT_SESSION` は、ログインがすぐ切れる問題の対処法としてよく紹介されています。
しかし、**Keycloak で止めても Vaultwarden を使い続けられる** ようになるので、この目的では使えません。
どうしても使うなら、Vaultwarden 側でも無効にする手順が必要です。

そして、どの設定でも **端末に保存済みのデータは消えません**。
退職時には次のことまで行います。

1. Keycloak で利用者を無効にする
2. Vaultwarden の組織からメンバーを外す
3. **その人が見られた共有パスワードを変更する** ([理由](#sharing))

### 更新を止めない

Vaultwarden のセキュリティ情報は、2026 年だけで 35 件公開されています。
SSO に関係するものもありました。

| 脆弱性 | 内容 | 修正 |
|---|---|---|
| [CVE-2026-47158](https://github.com/dani-garcia/vaultwarden/security/advisories/GHSA-pfp2-jhgq-6hg5) | SSO のログインを横取りし、2 要素認証のない利用者を乗っ取れる | 1.36.0 |
| [CVE-2026-47164](https://github.com/dani-garcia/vaultwarden/security/advisories/GHSA-6x5c-84vm-5j56) | メールアドレスの確認をせずに、既存のアカウントと結び付く | 1.36.0 |

**SSO を使うなら 1.36.0 以降が必須** です。

更新が必要な理由は、もう 1 つあります。
スマートフォンやブラウザ拡張機能は自動で更新されるので、サーバーが古いままだと、ある日突然ログインできなくなります。
実際に、[2026.12.0 以降のクライアントには 1.38.0 が必要](https://github.com/dani-garcia/vaultwarden/releases/tag/1.38.0)です。

逆に、1.38.0 で作ったアカウントは新しい暗号化方式になり、2026.10.1 より古いクライアントでは使えません。
アプリの更新を止めている端末がないかも確認しておきます。

私なら、次のようにします。

- GitHub のリリースを Watch し、セキュリティ修正は数日以内に入れる
- イメージは `latest` ではなくバージョンを固定する
- 更新の前に RDS のスナップショットを取る。DB の形式が変わると、イメージを戻すだけでは元に戻せない

Keycloak も同じように更新が必要です。運用するものが 2 つに増えることは、最初に考えておくべき点です。

### Keycloak が止まると新しくログインできない {#keycloak-down}

Keycloak を止めて試すと、次のようになりました。

- ログイン済みの端末: トークンの更新は 503 になるが、ログアウトはされない
- 新しいログイン: できない

1.38.0 より前は、停止中にトークンを更新しようとした端末が[ログアウトされてしまう問題](https://github.com/dani-garcia/vaultwarden/issues/7775)がありました。

復旧が長引くときは、`SSO_ONLY=false` にしてデプロイし直すと、**メールアドレスとマスターパスワードでログインできます**。
この場合は Keycloak での 2 要素認証を通らないので、直ったら必ず戻します。

また、Keycloak や AWS の管理者のパスワードを Vaultwarden だけに保存していると、復旧に必要なパスワードを取り出せません。
**緊急用の認証情報は、別の場所にも保管しておきます。**

### Keycloak の利用者を削除して作り直さない {#recreate-user}

Vaultwarden は、Keycloak の realm の URL と利用者の ID の組で本人を見分けます。メールアドレスではありません。

同じメールアドレスで利用者を作り直すと ID が変わるので、`Existing SSO user with same email` というエラーでログインできなくなりました。
**休職などで一時的に止めるなら、削除ではなく無効化にします。**

Keycloak のホスト名や realm の名前を変えたときも、同じ理由で **全員がログインできなくなります**。
直すには、DB の `sso_users` テーブルから古い結び付きを消し、`SSO_SIGNUPS_MATCH_EMAIL=true` にして結び付け直します。
ホスト名は、長く使えるものを最初に決めておきます。

### マスターパスワードの決め方 {#master-password}

サーバーのデータが漏れたとき、保管庫を守るのはマスターパスワードの強さだけです。
とはいえ、覚えられないほど複雑にする必要はありません。**ランダムに選んだ 6 つの単語** を並べれば足ります。

Bitwarden の「パス生成」には、7,776 語からランダムに選ぶ「パスフレーズ」があります。
毎秒 10 億回試されると仮定して、破られるまでの平均を計算しました。実際には 1 回試すごとに重い計算が必要なので、もっと長くかかります。

| 単語数 | 強さ | 破られるまで |
|---|---|---|
| 4 語 | 約 52 ビット | 約 3 週間 |
| 5 語 | 約 65 ビット | 約 450 年 |
| 6 語 | 約 78 ビット | 約 350 万年 |

この計算が成り立つのは、機械に選ばせた場合だけです。自分で考えた単語の並びは、ずっと推測されやすくなります。
Keycloak のパスワードとは別のものにします。

覚えられない文字列を作り、iCloud キーチェーンだけに保存する方法は勧めません。

- 端末をすべて失ってキーチェーンも復元できないと、保管庫を開けなくなる
- 端末のパスコードを知られると、キーチェーンからマスターパスワードを読まれるおそれがある
- Windows や Android では使いにくく、新しい端末で長い文字列を手で入力することになる

普段の入力は、[生体認証か PIN](#unlock) で減らせます。
控えは紙に書いて、金庫などに保管します。

### マスターパスワードを忘れたときに備える {#recovery}

何も準備していないと、忘れた人の保管庫は管理者でも開けません。
会社では、最初から **「アカウント回復」** を有効にしておきます。管理者が、メンバーのマスターパスワードを再設定できる機能です。

1. 組織の管理者が、Web 版の組織のポリシーで「アカウント回復の管理」を有効にする
2. メンバーが自分で「アカウント回復に登録する」を選ぶ。新しい人を自動で登録する設定もある
3. メンバーが忘れたら、管理者が仮のマスターパスワードを設定し、本人へ伝える。本人はログインした後、忘れずに自分で変更する (Vaultwarden は変更を強制しない)

登録とは、保管庫の鍵を[組織の公開鍵で暗号化して](#sharing)預けることです。注意点は次の 3 つです。

- **忘れた後では登録できない**: 利用を始めるときの手順に入れておく
- **管理者が、個人の保管庫を開くこともできてしまう**: Keycloak も管理している人なら、本人になりすましてログインできる。再設定すると本人に通知メールが届くが、権限は少人数に絞り、メンバーにも説明しておく
- **メールの設定が必要**: SMTP を設定していないと使えない

個人や家族で使うなら、「緊急アクセス」もあります。
指定した人が、一定の待ち時間の後に保管庫を開けるようにする機能です。こちらも、事前の登録が必要です。

### バックアップと復元の練習

必要なのは次の 2 つです。

| 場所 | 中身 | 方法 |
|---|---|---|
| RDS | 保管庫、組織、利用者、Keycloak の設定 | 自動バックアップ (14 日間) |
| EFS | 添付ファイル、Send のファイル、署名鍵 | AWS Backup |

署名鍵 (`rsa_key.pem`) をなくしても保管庫は無事ですが、全員がログインし直しになります。

同じ AWS アカウントの中だけでは、アカウントごと失ったときに困ります。別のアカウントにもコピーしておくと安心です。
年に 1 回は、別の環境に復元してログインできるところまで確かめます。

### サーバーを守る

保管庫は暗号化されていますが、サーバーに侵入されると困ることは残ります。

- **Web 版の画面を改ざんされると、入力したマスターパスワードを盗まれる**: 普段はアプリと拡張機能を使い、Web 版は管理作業だけにする
- **DB を盗まれると、マスターパスワードを総当たりで試される**: [ランダムな 6 語](#master-password)にする。`SSO_MASTER_PASSWORD_POLICY` で最低限の長さなどを求められる
- **暗号化されない情報もある**: メールアドレス、組織の名前、更新日時などは、サーバーの管理者が読める
- **ALB のアクセスログにトークンが残る**: 通知用の WebSocket は URL にアクセストークンを含む。ログを保存するなら、S3 バケットを読める人を絞る

利用者が社内や VPN からしか使わないなら、ALB の接続元を絞るのが一番効きます。

### クライアント証明書 (mTLS) で端末を絞る {#mtls}

接続元の IP アドレスで絞れないときは、証明書を入れた端末だけに接続を許す方法もあります。
ただし、対応はアプリによって違います。

| クライアント | 対応 |
|---|---|
| iPhone、Android | あり。サーバー URL の設定画面にある「クライアント証明書 (mTLS)」で、証明書のファイルを取り込む |
| Web 版、拡張機能 | 専用の設定はない。OS やブラウザに入れた証明書を、ブラウザが使う |
| デスクトップアプリ | 専用の設定はない。Linux の Flatpak 版に取り込み機能を加える [PR](https://github.com/bitwarden/clients/pull/23638) は、まだ下書き |
| CLI | 設定が見当たらない |

iPhone と Android はソースコードで確認しましたが、**実際の接続はどれも試していません**。
Web 版、拡張機能、デスクトップアプリは、使う端末で確かめてから必須にしてください。
拡張機能は裏で通信するので、証明書を選ぶ画面が出ずに失敗することも考えられます。Chrome なら、`AutoSelectCertificateForUrls` のポリシーで自動的に選ばせられます。

この記事の構成に入れるときは、次の点に気をつけます。

- **Vaultwarden と Keycloak でリスナーを分ける**: ALB の [mTLS](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/mutual-authentication.html) は、ホスト名ごとではなくリスナーごとの設定になる。Vaultwarden のコンテナも ALB を通って Keycloak に接続するが、証明書を出す設定がない。同じリスナーのまま必須にすると、SSO が動かなくなる。分けるには、ALB をもう 1 台用意するか、ポートを変える
- **スマートフォンでは、OS にも証明書を入れる**: SSO のログインでは、`vault.example.com` のページをアプリの外のブラウザ画面で開く。アプリに取り込んだ証明書は、そこでは使われない
- **中間 CA の証明書も、ALB のトラストストアに入れる**: iPhone のアプリは、端末の証明書だけを送り、中間 CA の証明書を送らない

デスクトップアプリや拡張機能も使うなら、VPN で絞るほうが手間は少なく済みます。

## 1Password と比べる

会社での利用を想定し、SSO を使える [1Password Business](https://1password.com/pricing/business) と比べました。

| | Vaultwarden + Keycloak | 1Password Business |
|---|---|---|
| 料金 | AWS に月 84 ドルほど。人数では増えない | 1 人あたり月 8.99 ドル (年払い) |
| SSO | OIDC | OIDC。Keycloak は公式の手順に名前がなく、[汎用の設定](https://support.1password.com/sso-configure-generic/)を使う |
| 覚えるパスワード | マスターパスワード | SSO を使う人は**なし**。使わない人はアカウントのパスワード |
| Secret Key に当たるもの | **なし** | あり (SSO を使う人は、代わりに端末ごとの鍵) |
| SSO を使えない人 | いない | Owners グループの人 |
| 新しい端末の追加 | マスターパスワードか、別の端末での承認 | 登録済みの端末に出るコード |
| サーバーのデータを盗まれたとき | **マスターパスワードの強さ次第** | パスワードに加えて、128 ビットの Secret Key が必要 |
| 利用者の自動登録 | 初回ログイン時に作成。組織への追加は招待と承認 | Entra ID、Google Workspace、Okta などと連携 |
| 操作の記録 | 組織のイベントログ (設定が必要) | 監査ログ |
| データの場所 | 自分で選べる (東京も可) | 米国、カナダ、EU |
| 障害や脆弱性への対応 | **自分** | 1Password |
| サポート | コミュニティ | あり |

補足が必要なのは、次の 3 点です。

**SSO の使いやすさは 1Password が上です。**
SSO を使う人には覚えるパスワードがないので、忘れる心配もありません。
ただし、1Password をオフラインで使うには、管理者が生体認証を許可しておく必要があります。

**サーバーから漏れたときの強さも、1Password が上です。**
[Secret Key の有無](#secret-key)が効いてきます。

**どちらにも事故や脆弱性はあります。**
1Password は 2026 年 11 月に[不正アクセスを受け](https://1password.com/blog/security-incident-root-cause-remediation-nov-2026)、米国の環境で一部の利用者の氏名やメールアドレスなどが持ち出されました。保管庫のデータは持ち出されていないと発表しています ([セキュリティ週間まとめ]({{< ref "security-weekly-2026-12-20" >}})でも取り上げました)。
Self-host なら大きなサービスへの攻撃には巻き込まれませんが、自分のサーバーが狙われたときに気づいて対処するのは自分です。

### マスターパスワードと Secret Key {#secret-key}

SSO を使わない 1Password では、保管庫を 2 つの秘密で守っています。Bitwarden と並べると次のようになります。

| | Bitwarden、Vaultwarden | 1Password (SSO なし) |
|---|---|---|
| 覚えて入力するもの | マスターパスワード | アカウントのパスワード |
| 端末が保存するもの | なし | Secret Key (自動で作られる 34 文字) |
| 普段のロック解除 | 生体認証、PIN、マスターパスワード | 生体認証、アカウントのパスワードなど |
| 新しい端末で入れるもの | マスターパスワード (加えて Keycloak のログイン) | アカウントのパスワードと Secret Key |

[Secret Key](https://support.1password.com/secret-key-security/) は 1Password のサーバーには送られません。そのため、サーバーのデータが漏れて、弱いパスワードを使っている人がいても、総当たりでは解けません。
Vaultwarden では、一番弱いマスターパスワードの人から破られます。

**Keycloak のログインは、Secret Key の代わりにはなりません。**
他人が勝手にログインするのは防げますが、暗号化には使われないので、DB そのものを盗まれたときは役に立ちません。
Secret Key がない分、[マスターパスワードの決め方](#master-password)が大事になります。

### 料金の分かれ目

| 人数 | Vaultwarden + Keycloak (AWS の費用のみ) | 1Password Business | Bitwarden Enterprise |
|---|---|---|---|
| 5 人 | 84 ドル | 45 ドル | 30 ドル |
| 10 人 | 84 ドル | 90 ドル | 60 ドル |
| 20 人 | 84 ドル | 180 ドル | 120 ドル |
| 50 人 | 84 ドル | 450 ドル | 300 ドル |

Bitwarden Enterprise は 1 人あたり月 6 ドルで計算しました。

20 人の場合、1Password との差は月に約 96 ドルです。
更新の確認、バックアップ、障害対応に毎月数時間かかるなら、**この差は人件費で消えます**。
安さだけを理由に選ぶなら、50 人くらいはいないと割に合わない、というのが私の感覚です。

### どれを選ぶか

| 状況 | 選ぶもの |
|---|---|
| 運用に人を割けない、10 人以下 | 1Password か、本家の Bitwarden |
| 保管庫のデータを国内や自社の管理下に置く必要がある | Vaultwarden か、本家の Self-host 版 |
| Self-host したいが、サポートも必要 | 本家の Bitwarden Enterprise (Self-host できる) |
| すでに Keycloak と AWS を運用していて、人数が多い | Vaultwarden |
| 自宅や趣味で使う | Vaultwarden。SSO はなくてよい |

Vaultwarden は互換サーバーなので、本家の Bitwarden とは同じアプリを使えます。
まず Vaultwarden で始めて、運用が負担になったら本家へ移る、という選び方もできます。
データはエクスポートして移しますが、添付ファイルやアカウントの設定まで自動では移らないので、事前に試しておきます。

## まとめ

- Vaultwarden は 1.35.0 から OIDC の SSO に対応し、Keycloak とも問題なく連携できた。使うなら脆弱性が修正された 1.36.0 以降、できれば最新の 1.38.0 にする
- SSO の主な利点は、入退社の管理と 2 要素認証を Keycloak にまとめられること。マスターパスワードの入力は、生体認証か PIN で減らす
- `offline_access` を付け、`SSO_AUTH_ONLY_NOT_SESSION` は使わない。これで、Keycloak で無効にした人を 10 分以内に止められる
- 更新、バックアップ、Keycloak の停止への備えは自分の仕事になる。**それを引き受けられないなら 1Password や本家の Bitwarden を選ぶ**

パスワードマネージャーは、止まると社内のほぼすべての作業が止まります。
料金より先に、「夜中に止まったら誰が直すのか」を決めておくべきです。

## 参考

- [Vaultwarden Wiki: Enabling SSO support using OpenID Connect](https://github.com/dani-garcia/vaultwarden/wiki/Enabling-SSO-support-using-OpenId-Connect)
- [Vaultwarden Wiki: Hardening Guide](https://github.com/dani-garcia/vaultwarden/wiki/Hardening-Guide)
- [Vaultwarden Wiki: Backing up your vault](https://github.com/dani-garcia/vaultwarden/wiki/Backing-up-your-vault)
- [Vaultwarden の脅威モデル](https://github.com/dani-garcia/vaultwarden/blob/main/THREAT_MODEL.md)
- [Vaultwarden 1.38.0 のリリースノート](https://github.com/dani-garcia/vaultwarden/releases/tag/1.38.0)
- [Keycloak: Configuring a reverse proxy](https://www.keycloak.org/server/reverseproxy)
- [Keycloak: Running Keycloak in a container](https://www.keycloak.org/server/containers)
- [Bitwarden: Connect Individual Clients](https://bitwarden.com/help/change-client-environment/)
- [Bitwarden: Log in with SSO](https://bitwarden.com/help/using-sso/)
- [Bitwarden: Autofill From iOS App](https://bitwarden.com/help/auto-fill-ios/)
- [Bitwarden: Autofill From Android App](https://bitwarden.com/help/auto-fill-android/)
- [Bitwarden の料金](https://bitwarden.com/pricing/business/)
- [1Password: Unlock with SSO](https://support.1password.com/sso/)
- [1Password: Unlock with SSO security](https://support.1password.com/sso-security/)
- [1Password: データの保管場所](https://support.1password.com/regions/)
