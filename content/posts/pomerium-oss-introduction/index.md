---
title: "Pomerium (OSS 版) でできること - OAuth2 Proxy との比較"
date: 2026-12-11T00:00:00+09:00
draft: false
tags: ['Pomerium', 'OAuth2 Proxy', 'Zero Trust', 'Kubernetes', 'Advent Calendar 2026']
image: cover.png
author: "@yteraoka"
categories:
  - IT
description: |
  Identity-Aware Proxy である Pomerium の self-hosted (OSS / Core) 版で使える機能を調べて紹介する。
  OAuth2 Proxy との機能比較も。
---

<!-- TODO: Advent Calendar の URL と何日目かを書く -->
この記事は [3-shake Advent Calendar 2026](https://qiita.com/advent-calendar/2026/3-shake) の 11 日目の記事です。

以前 [Nginx Ingress Controller と oauth2-proxy で SSO](/2020/12/sso-using-nginx-ingress-controller-and-oauth2-proxy/) という記事を書きましたが、
今回は同じ「アプリの前段に置いて認証・認可を肩代わりさせる」系のプロダクトである [Pomerium](https://www.pomerium.com/) を調べてみました。

Pomerium には有償の Enterprise 版や SaaS の Pomerium Zero もありますが、この記事では **自前でホストする OSS 版 (Pomerium Core)** で何ができるのかに焦点を当てます。
Enterprise 版の機能は最後に軽く触れます。

調査時点のバージョンは Pomerium **v0.34.2**、OAuth2 Proxy **v7.15.6** です。

## Pomerium とは

Pomerium は Go で書かれた Identity-Aware Proxy (IAP) です。
Google の BeyondCorp のような「VPN を使わず、リクエストごとにユーザーとコンテキストを検証してアクセスを許可する」ゼロトラストモデルを実現するためのリバースプロキシです。

データプレーンには Envoy が使われていて、Pomerium 自身は Envoy の設定を生成しつつ、認証 (authenticate)・認可 (authorize)・セッション等のデータ保持 (databroker) を担当します。
これらのサービスは 1 プロセスで全部動かす **all-in-one モード** (推奨) と、サービスごとに分けて動かす split service モードがあります。

{{< figure src="architecture.svg" alt="Pomerium の構成: Browser / CLI からのリクエストを Envoy が受け、authorize でポリシーを確認して upstream に署名付き JWT 付きで転送する。ログイン時は authenticate が IdP と OIDC でやり取りし、セッションは databroker に保存される" >}}

公式ドキュメントの [Architecture ページ](https://www.pomerium.com/docs/internals/architecture)も図があってわかりやすいです。

## ⚠ v0.34 からのライセンス変更に注意

v0.34.0 (2026年11月) から、**公式のビルド済みバイナリ・コンテナイメージ** は Apache 2.0 ではなく
**Pomerium Community Edition License** というものになりました。ソースコード自体は引き続き Apache 2.0 です。

ライセンス本文 ([licenses/POMERIUM-COMMUNITY-LICENSE-1.0.txt](https://github.com/pomerium/pomerium/blob/main/licenses/POMERIUM-COMMUNITY-LICENSE-1.0.txt)) の冒頭の要約によると:

- 2026年11月1日以降にリリースされた公式ビルドが対象
- 公式ビルドを無償で使えるのは、関連会社を含めて **直近の会計年度の総収入が 1,000 万ドル未満かつ平均従業員数が 100 人未満** の個人・組織のみ
- それを超える組織は **商用ライセンスを購入するか、ソースから自分でビルドする**

また、v0.34 からは公式ビルドに匿名の利用状況レポート (usage data) の送信機能が入り、デフォルトで有効になっています。
`licensing.pomerium.app` に 12 時間ごとに送られます。ユーザー名やホスト名、ポリシーの値などは含まないとされていますが、無効にしたい場合は以下のように設定します。
(ソースから自分でビルドした場合は送信されないとのこと)

```yaml
runtime_flags:
  product_analytics: false
```

詳細は [Upgrading ドキュメント](https://www.pomerium.com/docs/deploy/upgrading) とそこからリンクされている公式ブログの記事を確認してください。


## とりあえず動かしてみる

Pomerium には **Hosted Authenticate Service** という仕組みがあり、`authenticate_service_url` を設定しなければ Pomerium 社がホストしている認証サービスが使われます。
IdP にクライアントを登録しなくても Google / GitHub アカウントやメールアドレス + パスワードでログインできるので、お試しにはこれが手軽です。

`*.localhost.pomerium.io` は `127.0.0.1` に解決されるドメインとして用意されているので、ローカルでの動作確認に使えます。

まずはこのドメイン用の証明書と秘密鍵を作成します。
[mkcert](https://github.com/FiloSottile/mkcert) を使うとローカル CA をシステムとブラウザの信頼ストアに登録してくれるので、ブラウザで証明書の警告が出ません。

```bash
mkcert -install
mkcert -cert-file cert.pem -key-file key.pem '*.localhost.pomerium.io'
```

Linux では `~/.local/share/mkcert/rootCA.pem` に CA 証明書が作成されます (`mkcert -CAROOT` で場所を確認できます)。
WSL 内で `mkcert -install` を実行しても登録されるのは WSL 側の信頼ストアだけなので、Windows のブラウザで使う場合は Windows 側でもこの CA 証明書を取り込む必要があります。
WSL から `certutil.exe` を呼び出して、現在のユーザーの「信頼されたルート証明機関」に登録できます (管理者権限は不要で、確認ダイアログが表示されます)。

```bash
certutil.exe -addstore -user Root "$(wslpath -w "$(mkcert -CAROOT)/rootCA.pem")"
```

同じディレクトリにある `rootCA-key.pem` は CA の秘密鍵なので、Windows 側にコピーしたりしないよう注意してください。
Firefox は独自の証明書ストアを使うため、警告が出る場合は `about:config` で `security.enterprise_roots.enabled` を `true` にすると Windows の証明書ストアを参照するようになります。

mkcert を使わない場合は openssl で自己署名証明書を作成します。
この場合はブラウザで証明書の警告が出るので、例外として許可して進めます。

```bash
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -days 365 \
  -keyout key.pem -out cert.pem \
  -subj "/CN=*.localhost.pomerium.io" \
  -addext "subjectAltName=DNS:*.localhost.pomerium.io"
```

作成した証明書と秘密鍵を `certificate_file` / `certificate_key_file` で指定します。

```yaml {name="config.yaml"}
# openssl rand -base64 32 で生成
shared_secret: REPLACE_ME
cookie_secret: REPLACE_ME

address: :443
certificate_file: /pomerium/cert.pem
certificate_key_file: /pomerium/key.pem

routes:
  - from: https://verify.localhost.pomerium.io
    to: https://verify.pomerium.com
    pass_identity_headers: true
    policy:
      - allow:
          or:
            - email:
                is: you@example.com
```

```bash
docker run --rm -it \
  -p 443:443 \
  -v $(pwd)/config.yaml:/pomerium/config.yaml \
  -v $(pwd)/cert.pem:/pomerium/cert.pem \
  -v $(pwd)/key.pem:/pomerium/key.pem \
  pomerium/pomerium:v0.34.2
```

`https://verify.localhost.pomerium.io` にアクセスするとログイン画面にリダイレクトされ、ログイン後に upstream に渡された JWT や header を確認できます。
インターネットから到達可能なサーバーで公開する場合は、`autocert: true` で Let's Encrypt から証明書を自動取得することもできます。


{{< figure src="login-form.png" alt="ログイン画面" caption="Hosted Authenticate Service のログイン画面" >}}

このログイン画面は自分で起動した Pomerium ではなく、Pomerium 社の Hosted Authenticate Service (`authenticate.pomerium.app`) が提供しているもので、email / password、Google アカウント、GitHub アカウントでログインできます。
ログイン方法の選択肢やロゴなどの見た目を Pomerium の設定で変更することはできません。
自前の IdP を使う場合はその IdP のログイン画面が表示されるので、ログイン方法や見た目は IdP 側で設定することになります。

<!-- TODO: 実際に動かしたスクリーンショットを貼る -->

### Identity verification failed と表示される理由

上の構成でログインすると、verify の画面に次のようなエラーが表示されます。

```
Identity verification failed
We tried to verify the incoming user, but failed with the following error: failed to retrieve signature key for Pomerium JWT assertion: Get "https://verify.localhost.pomerium.io/.well-known/pomerium/jwks.json": dial tcp 127.0.0.1:443: connect: connection refused
```

verify は upstream に渡された JWT (`X-Pomerium-Jwt-Assertion` header) の署名を検証するために、JWT の `iss` claim に入っているホスト (ここでは `verify.localhost.pomerium.io`) の `/.well-known/pomerium/jwks.json` から公開鍵を取得します。
ところが upstream の `https://verify.pomerium.com` はインターネット上で動いているので、そこで `verify.localhost.pomerium.io` を名前解決すると `127.0.0.1`、つまり verify.pomerium.com のサーバー自身になり、Pomerium に到達できずに公開鍵の取得に失敗します。
JWT や header の内容自体は表示されるので、Pomerium の動作確認としてはこれでも十分ですが、署名の検証まで確認したい場合は upstream が Pomerium の JWKS エンドポイントに到達できる必要があります。

### 補足: docker compose で verify もローカルで動かす

verify は [pomerium/verify](https://github.com/pomerium/verify) イメージとして公開されているので、Pomerium と同じ Docker ネットワークで動かせば署名の検証まで確認できます。
Pomerium コンテナにネットワークエイリアスとして `verify.localhost.pomerium.io` を付けておくと、verify コンテナからはこの名前が Pomerium コンテナの IP アドレスに解決されるようになります。

```yaml {name="compose.yaml"}
services:
  pomerium:
    image: pomerium/pomerium:v0.34.2
    ports:
      - 443:443
    volumes:
      - ./config.yaml:/pomerium/config.yaml:ro
      - ./cert.pem:/pomerium/cert.pem:ro
      - ./key.pem:/pomerium/key.pem:ro
    networks:
      default:
        aliases:
          - verify.localhost.pomerium.io
  verify:
    image: pomerium/verify:latest
    environment:
      EXTRA_CA_CERTS: /certs/ca.pem
    volumes:
      - ./cert.pem:/certs/ca.pem:ro
```

config.yaml の route の `to` はローカルの verify コンテナに向けます。

```yaml
routes:
  - from: https://verify.localhost.pomerium.io
    to: http://verify:8000
```

`docker compose up` で起動して `https://verify.localhost.pomerium.io` にアクセスすると、今度は署名の検証に成功します。

`EXTRA_CA_CERTS` は verify が追加で信頼する CA 証明書の指定です。
openssl で作った自己署名証明書の場合は上記のように `cert.pem` を、mkcert の場合は `$(mkcert -CAROOT)/rootCA.pem` をマウントします。
指定しなくても署名の検証自体は成功しますが、verify の画面に証明書が信頼できない旨の警告が表示されます。

### 自前の IdP を使う場合

本番では自前の IdP を使うことになると思います。`idp_provider` には `oidc` のほか、`google`, `github`, `gitlab`, `okta`, `azure` (Entra ID), `auth0`, `cognito`, `onelogin`, `ping`, `apple` が指定できます。
Keycloak などは `oidc` で設定します。

```yaml
authenticate_service_url: https://authenticate.example.com

idp_provider: oidc
idp_provider_url: https://keycloak.example.com/realms/example
idp_client_id: pomerium
idp_client_secret: REPLACE_ME
```

IdP 側にはコールバック URL として `https://authenticate.example.com/oauth2/callback` を登録します。

これらはトップレベルの設定なので、すべての route で共通に使われます。
認証が必要な route にアクセスすると `authenticate_service_url` の `/.pomerium/sign_in` を経由してすぐに IdP の認可エンドポイントにリダイレクトされ、Pomerium 自身のログイン画面などは表示されません。

route ごとに IdP 側のクライアントを分けたい場合 (アプリごとに IdP 側でアクセスできるユーザーを制限したい場合など) は、route に `idp_client_id` / `idp_client_secret` を指定するとその route だけクライアントを上書きできます。

```yaml
routes:
  - from: https://app1.example.com
    to: http://app1:8080
    idp_client_id: app1
    idp_client_secret: REPLACE_ME
    policy:
      - allow:
          or:
            - domain:
                is: example.com
```

上書きできるのはクライアント ID とシークレットだけで、`idp_provider` / `idp_provider_url` / `idp_scopes` や `authenticate_service_url` はトップレベルの設定が使われます。
つまり同じ IdP の別クライアントを使い分けることはできますが、route ごとに別の IdP を使うことはできません。
コールバック URL も共通なので、各クライアントに同じ `https://authenticate.example.com/oauth2/callback` を登録します。

## OSS 版で使える主な機能

### Pomerium Policy Language (PPL) によるルート単位の認可

Pomerium の一番の特徴はルートごとに YAML で宣言的に認可ポリシーを書けることだと思います。
`allow` / `deny` のアクションに `and` / `or` / `not` / `nor` の論理演算子を組み合わせ、その下に条件 (criteria) を並べます。
`deny` は常に `allow` より優先されます。

```yaml
routes:
  - from: https://grafana.example.com
    to: http://grafana.internal:3000
    policy:
      - allow:
          or:
            - domain:
                is: example.com
            - claim/groups: sre
        deny:
          or:
            - email:
                in: ['retired@example.com']
            - http_path:
                starts_with: /admin
```

OSS 版で使える criteria は以下です。

| criteria | 内容 |
| --- | --- |
| `accept` / `reject` | 常に許可 / 常に拒否 |
| `authenticated_user` | ログインしていれば誰でも |
| `email` / `domain` / `user` | メールアドレス、メールのドメイン、ユーザー ID |
| `claim/<name>` | ID Token の任意の claim (例: `claim/groups`) |
| `http_method` / `http_path` | HTTP メソッド、パス |
| `source_ip` | 送信元 IP / CIDR |
| `client_certificate` / `invalid_client_certificate` | mTLS のクライアント証明書 (beta) |
| `device` | WebAuthn で登録したデバイス |
| `cors_preflight` | CORS の preflight リクエスト |
| `mcp_tool` | MCP の tool 名 |
| `ssh_publickey` / `ssh_username` など | SSH ルート用 |

文字列のマッチには `is`, `in`, `not_in`, `starts_with`, `ends_with`, `contains` が使えます。

一方で `groups` (ディレクトリ同期したグループ)、`record` (外部データソース)、`date` / `day_of_week` / `time_of_day` (時間帯制限) は Enterprise (または Zero) が必要です。
OSS 版でグループによる制御をしたい場合は、IdP 側で ID Token に groups claim を入れてもらって `claim/groups` で判定することになります。
また、Rego (OPA) で直接ポリシーを書く機能も Enterprise です。

### upstream へのユーザー情報の受け渡し (JWT)

Pomerium は upstream へのリクエストに `X-Pomerium-Jwt-Assertion` ヘッダーで署名付き JWT を付与します。
公開鍵は `https://<route>/.well-known/pomerium/jwks.json` で取得できるので、upstream 側で JWT を検証すれば「Pomerium を経由していないリクエスト」を弾くことができます。

Grafana など JWT 認証に対応しているアプリなら設定だけで SSO にできますし、アプリを改修できない場合は Envoy サイドカーの JWT Authn filter で検証するという方法もドキュメントで紹介されています。

`pass_identity_headers: true` を設定すると `X-Pomerium-Claim-Email` のような個別ヘッダーも付与されます。
どの claim をヘッダーにするかは `jwt_claims_headers` で指定できます。

#### IdP のトークンとの関係

この JWT は IdP が発行した ID Token をそのまま転送しているわけではなく、Pomerium が `signing_key` (未設定の場合は `shared_secret` から導出される鍵) で署名して新たに発行したものです。
`iss` / `aud` にはルートのホスト名が入り、`sub`, `email`, `groups`, `name` などの claim を含みますが、OIDC の ID Token ではなくドキュメントでも "attestation JWT" と呼ばれている別物です。

ブラウザでのログインでは、Pomerium は IdP に対する OAuth2 / OIDC のクライアント (Relying Party) として振る舞います。

1. ブラウザを IdP の認可エンドポイントにリダイレクト
2. IdP がユーザーを認証し、認可コードを返す
3. Pomerium が認可コードを IdP のトークンエンドポイントで交換し、IdP が発行した ID Token / Access Token / Refresh Token を受け取る
4. ID Token の署名、`iss`, `aud` (client ID), `exp` を検証し、claim をセッションに取り込む

Access Token / Refresh Token を発行するのはあくまで IdP で、Pomerium が発行するのはブラウザとのセッション Cookie と、upstream に渡すこの JWT です。
ただし Pomerium は IdP のトークンを使わないわけではなく、セッションに保存して次のように利用しています。

- Access Token で IdP の UserInfo エンドポイントからユーザー情報を取得する
- Refresh Token で定期的にセッションをリフレッシュする (失敗するとセッションが削除されるので、IdP 側でユーザーを無効化すると反映される)
- `set_request_headers` で `${pomerium.access_token}` / `${pomerium.id_token}` を指定すると、IdP のトークンそのものを upstream に渡せる

これらのセッション (IdP のトークンを含む) やユーザー情報を保持しているのが databroker です。
ログイン時に authenticate がセッションを作成して databroker に保存し、authorize はリクエストごとに databroker のセッションを参照してポリシーを評価します。
Refresh Token によるセッションのリフレッシュや UserInfo の再取得も、databroker サービス内で動く identity manager が定期的に行っています。

なお、前述の Hosted Authenticate Service を使う場合は Pomerium 社の認証サービスが IdP とやり取りするので、IdP の ID Token / Access Token は利用できず、IdP の Refresh Token によるセッションのリフレッシュも行われません。

例外は後述の MCP Gateway で、この場合は Pomerium が MCP クライアント向けの OAuth 2.1 認可サーバーとなり、Pomerium 自身が Access Token / Refresh Token を発行します。
裏側の IdP の Refresh Token は Pomerium が発行した Refresh Token に紐づけて保存されます。

### 柔軟なルーティング

ルートには `from` / `to` に加えて、Envoy ベースらしく色々な設定があります。

- `prefix` / `path` / `regex` によるパスマッチ
- `prefix_rewrite`, `regex_rewrite_pattern` などのパス書き換え
- `set_request_headers`, `remove_request_headers`, `set_response_headers` などのヘッダー操作
- `preserve_host_header`, `host_rewrite`
- `to` に複数の upstream を書いてロードバランス (`load_balancing_policy`)、ヘルスチェック、outlier detection、circuit breaker
- `timeout`, `idle_timeout`, `allow_websockets`, `allow_spdy`
- upstream への mTLS (`tls_client_cert` など)、downstream の mTLS (`downstream_mtls`)

ホスト名ごとにルートを分けられるので、1 つの Pomerium で多数のアプリを、それぞれ異なるポリシーで保護できます。

### TCP / UDP のトンネリング

HTTP 以外のプロトコルも扱えます。TCP は HTTP の `CONNECT`、UDP は `CONNECT-UDP` (RFC 9298) で HTTP 上にトンネリングする方式です。

```yaml
routes:
  - from: tcp+https://redis.corp.example.com:6379
    to: tcp://redis.internal.example.com:6379
    policy:
      - allow:
          or:
            - email:
                is: contractor@example.com
```

クライアントは [pomerium-cli](https://github.com/pomerium/cli) か Pomerium Desktop を使います。
初回はブラウザが開いてログインし、その後はローカルポートが upstream に転送されます。

```bash
pomerium-cli tcp redis.corp.example.com:6379 --listen :6379
redis-cli -p 6379
```

注意点として、Pomerium の前に HTTP のロードバランサーを置くと `CONNECT` が通らないことがあるため、前段は L4 (TCP) の LB にすることが推奨されています。

### Native SSH

v0.30 から入った機能で、v0.34 時点でも OSS で使えます。
TCP トンネルとは違い、**クライアント側に pomerium-cli 不要で普通の `ssh` コマンドが使えます**。

Pomerium が SSH サーバーとして待ち受け、ユーザーを OAuth で認証し、ポリシーを評価した上で、Pomerium の User CA で署名した短命の SSH 証明書を使って upstream の sshd に接続します。

```yaml
ssh_address: 0.0.0.0:2222
ssh_user_ca_key_file: /etc/pomerium/pomerium_user_ca_key
ssh_host_key_files:
  - /etc/pomerium/pomerium_ssh_host_ed25519_key

routes:
  - from: ssh://web1
    to: ssh://web1.internal:22
    policy:
      - allow:
          and:
            - domain:
                is: example.com
            - ssh_username_matches_email: true
```

upstream の sshd には User CA の公開鍵を信頼させるだけです。

```
# /etc/ssh/sshd_config.d/50-pomerium.conf
TrustedUserCAKeys /etc/ssh/pomerium_user_ca_key.pub
```

接続は `ssh <linux user>@<route名>@<pomerium のホスト>` という形式です。

```bash
ssh -p 2222 ubuntu@web1@pomerium.example.com
```

初回はブラウザでの認証を求められ、以降は SSH 鍵とユーザーが紐付けられる (client binding) ので、セッションが有効な間はそのまま接続できます。
`ssh_username_matches_email` (メールアドレスの `@` より前と Linux ユーザー名が一致すること) や `ssh_username_matches_claim` などの SSH 用 criteria があるのが便利です。

他にも runtime flag で有効化できる機能として、ルート一覧から接続先を選べる SSH routes portal、ProxyJump (jump host モード)、reverse tunneling などがあります。

なお、**SSH セッションの録画は Enterprise 機能** です。

### Kubernetes API へのアクセス

kubectl のリクエストを Pomerium 経由で API Server に送ることもできます。方式は 2 つあります。

- Pomerium がユーザーを認証した上で、`kubernetes_service_account_token` で指定した ServiceAccount のトークンと Impersonate ヘッダーを付けて API Server に転送する
- API Server の Structured Authentication Configuration (`--authentication-config`) で Pomerium を JWT の issuer として信頼させ、`Authorization: Bearer ${pomerium.jwt}` で Pomerium の JWT をそのまま渡す

どちらの場合も、クラウドの IAM と IdP を連携しなくても IdP のユーザー (や claim) で Kubernetes の RBAC を適用できます。

<!-- TODO: 実際の route 設定と kubeconfig の設定例を書く -->

### Bearer Token によるマシンアクセス

ブラウザを持たない CI やバッチなどのために、`Authorization: Bearer <token>` で Pomerium のルートにアクセスすることもできます。
`bearer_token_format` で IdP の access token / ID token を受け付けるほか、v0.34 からは `identity_providers` に信頼する JWT の発行者を登録して、
**Kubernetes の ServiceAccount token や GitHub Actions の OIDC token などを直接受け付ける** ことができるようになりました。

```yaml
identity_providers:
  kubernetes:
    issuer: https://kubernetes.default.svc.cluster.local
    jwks_url: https://kubernetes.default.svc.cluster.local/openid/v1/jwks
    supported_algs: [RS256]
    audiences: [pomerium.example.com]

routes:
  - from: https://api.example.com
    to: http://api-backend
    bearer_token_format: jwt
    identity_providers: [kubernetes]
    policy:
      - allow:
          and:
            - claim/sub: system:serviceaccount:default:batch
```

人間はブラウザで SSO、Pod や CI は Workload Identity 的な JWT で、と同じルートで両方扱えるのは便利そうです。

### MCP (Model Context Protocol) Gateway

最近力を入れているのが MCP サポートです。ルートに `mcp.server: {}` を書くと、その upstream を MCP サーバーとして扱い、
Pomerium が MCP の OAuth 2.1 認可フローを肩代わりしてくれます。MCP サーバー側には認証の実装が不要です。

```yaml
routes:
  - from: https://my-mcp.example.com
    to: http://my-mcp-server.internal:8080/mcp
    name: My MCP Server
    mcp:
      server: {}
    policy:
      allow:
        and:
          - domain:
              is: example.com
      deny:
        and:
          - mcp_tool:
              starts_with: 'admin_'
```

`mcp_tool` criteria で「この tool はこのユーザーには呼ばせない」といった tool 単位の制御ができ、tool の呼び出しはログにも残ります。
GitHub や Notion など upstream 側で OAuth が必要な MCP サーバーに対して、Pomerium がユーザーごとに upstream のトークンを取得・更新して注入してくれる MCP Bridging 機能もあります。

<!-- TODO: Claude Code などから実際に繋いでみた結果を書く -->

### WebAuthn によるデバイス識別

WebAuthn (TPM, Secure Enclave, YubiKey など) でデバイスを登録させ、`device` criteria で「登録済みデバイスからのみアクセスを許可」といったポリシーが書けます。

```yaml
policy:
  - allow:
      and:
        - domain:
            is: example.com
        - device:
            type: enclave_only
```

OSS 版ではユーザーが自分で登録すれば即アクセスできる (承認フローなし) という動作です。
管理者による事前登録・承認・一覧管理は Enterprise 機能です。
(Enterprise 比較表では Device Identity は Enterprise 側に ✓ が付いていますが、ドキュメント本文では Core でもユーザー登録型は使えると書かれています)

### Routes Portal

`https://<任意のルート>/.pomerium/routes` で、そのユーザーがアクセス可能なルートの一覧ページが表示されます。
TCP ルートなら `pomerium-cli` の接続コマンドも表示されるので、社内ポータル的に使えます。JSON API (`/.pomerium/api/v1/routes`) もあります。

### Kubernetes Ingress Controller / Gateway API

Kubernetes では [Pomerium Ingress Controller](https://github.com/pomerium/ingress-controller) が OSS で提供されています。
グローバル設定は `Pomerium` CRD で、ルートは通常の Ingress リソースにアノテーションでポリシーを書きます。

```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: grafana
  annotations:
    ingress.pomerium.io/pass_identity_headers: "true"
    ingress.pomerium.io/policy: |
      - allow:
          or:
            - domain:
                is: example.com
spec:
  ingressClassName: pomerium
  rules:
    - host: grafana.example.com
      http:
        paths:
          - path: /
            pathType: Prefix
            backend:
              service:
                name: grafana
                port:
                  number: 3000
```

oauth2-proxy + ingress-nginx の組み合わせだと「ingress-nginx の auth_request で oauth2-proxy に問い合わせる」構成でしたが、
Pomerium は Ingress Controller 自体が認証・認可をするのでコンポーネントが 1 つ減ります。
ingress-nginx の後継を考えている人には選択肢の一つになるかもしれません。

Gateway API (HTTPRoute) も experimental でサポートされていて、ポリシーは `PolicyFilter` CRD で指定します。

### データストア

セッションなどのデータを保持する databroker のストレージは `memory` (デフォルト)、`file`、`postgres` から選べます。
レプリカを複数にする場合は PostgreSQL が必要です。(以前あった Redis バックエンドは削除済み)

### その他

- Prometheus 形式のメトリクス、OpenTelemetry トレーシング
- 認可ログ (誰がどのルートにアクセスして許可/拒否されたか)
- `autocert` による Let's Encrypt 証明書の自動取得
- 設定ファイルのホットリロード

## Enterprise / Zero でしか使えないもの (軽く)

[Enterprise のドキュメント](https://www.pomerium.com/docs/deploy/enterprise) の比較表から主なものを挙げておきます。

- Enterprise Console (GUI での管理)、Enterprise API
- Namespace によるルート・ポリシー管理の委譲
- IdP のディレクトリ同期 (`groups` criteria)、外部データソース (`record` criteria)
- 時間帯・日付による制御 (`date`, `day_of_week`, `time_of_day`)
- Rego でのカスタムポリシー
- セッション管理 (一覧・失効)、ユーザー impersonation、サービスアカウント
- SSH セッション録画、デプロイ履歴
- デバイスの事前登録・承認、カスタムブランディング、拒否ページでのセルフリメディエーション表示

設定を GitOps 的にファイルで管理するなら OSS 版で困ることは少ないですが、「グループ同期」と「時間帯制限」が Enterprise なのはちょっと残念なところです。

## OAuth2 Proxy との比較

[OAuth2 Proxy](https://github.com/oauth2-proxy/oauth2-proxy) は CNCF Sandbox プロジェクトで、ライセンスは MIT です。
こちらは「OAuth2/OIDC で認証してリバースプロキシする」ことに特化したシンプルなツールで、単体で upstream にプロキシするモードと、
nginx の `auth_request` や Traefik の ForwardAuth から `/oauth2/auth` を呼ばれる外部認証サーバーとしてのモードがあります。

| 項目 | Pomerium (Core) | OAuth2 Proxy |
| --- | --- | --- |
| ライセンス | ソース: Apache 2.0 / 公式ビルド: Community Edition License (v0.34〜、規模制限あり) | MIT |
| ガバナンス | Pomerium 社 | CNCF Sandbox |
| プロキシ実装 | Envoy | Go の net/http |
| 構成 | all-in-one or 分割 (authenticate / authorize / databroker / proxy) | 単一バイナリ |
| 動作モード | リバースプロキシ (forward auth は v0.21 で削除) | リバースプロキシ / auth_request・ForwardAuth 用の外部認証 |
| IdP | OIDC + Google, GitHub, GitLab, Okta, Entra ID, Auth0, Cognito, OneLogin, Ping, Apple、Hosted Authenticate | OIDC + Google, GitHub, GitLab, Entra ID, Keycloak, Bitbucket, Gitea, ADFS, login.gov など多数 |
| 複数 IdP | 認証用は 1 つ (ルート単位で client ID/secret を変更可)、JWT 検証用の `identity_providers` は複数 | 実質 1 つ (multiple providers は未完成) |
| 認可の粒度 | **ルート (ホスト + パス) ごと** に PPL で記述 | 基本はインスタンス全体 (`--email-domain`, `--allowed-group`, `--github-org` など)。`/oauth2/auth?allowed_groups=...` でリクエストごとの指定は可 |
| 条件の種類 | email, domain, claim, HTTP method/path, source IP, client 証明書, デバイス, MCP tool, SSH ユーザー名など | email, domain, group, role, GitHub org/team/repo など |
| 複数ドメイン・複数アプリ | 1 インスタンスで多数のホストを別ポリシーで | `--upstream` のパスで振り分け可。ドメインごとにポリシーを変えるならインスタンスを分けるか auth_request 側で工夫 |
| upstream へのユーザー情報 | 署名付き JWT (`X-Pomerium-Jwt-Assertion`) + JWKS 公開、claim ヘッダー | `X-Forwarded-User`, `X-Auth-Request-*`, `Authorization` (ID Token), access token |
| セッションストア | databroker (memory / file / PostgreSQL) | Cookie (ステートレス) / Redis |
| WebSocket | ✓ (`allow_websockets`) | ✓ |
| TCP / UDP | ✓ (pomerium-cli / Desktop 経由) | ✗ |
| SSH | ✓ Native SSH (普通の ssh コマンド) | ✗ |
| Kubernetes API (kubectl) | ✓ | ✗ |
| MCP Gateway | ✓ | ✗ |
| mTLS (downstream) | ✓ (ポリシーでも利用可) | ✗ (TLS 終端は可) |
| デバイス識別 | ✓ WebAuthn | ✗ |
| Bearer token / JWT でのアクセス | ✓ (IdP token、任意の JWT 発行者) | ✓ (`--skip-jwt-bearer-tokens`, `--extra-jwt-issuers`) |
| Kubernetes 統合 | 専用 Ingress Controller、Gateway API (experimental) | ingress-nginx / Traefik などと組み合わせ |
| 管理 UI | ✗ (Enterprise) | ✗ |
| 利用状況レポート送信 | 公式ビルドはデフォルト有効 (無効化可) | なし |

<!-- TODO: 表の内容は動かして確認できたものから順にチェックする -->

### どちらを選ぶか

個人的な感想としては:

- **OAuth2 Proxy が向いているケース**
  - 既に ingress-nginx や Traefik を使っていて、そこに認証だけ足したい
  - 保護対象が少なく、「社員なら誰でも OK」くらいの粗い認可で十分
  - 単一バイナリ・ステートレスでシンプルに運用したい
  - ライセンス条件を気にしたくない
- **Pomerium が向いているケース**
  - アプリごと・パスごとに異なる認可ポリシーを設定ファイルで管理したい
  - HTTP だけでなく SSH や DB、kubectl へのアクセスも同じ仕組みで統一したい (VPN や踏み台の代替)
  - upstream でユーザーを検証するための署名付き JWT が欲しい
  - MCP サーバーを社内向けに安全に公開したい

ただし Pomerium は v0.34 のライセンス変更があるので、一定規模以上の組織では「ソースから自前ビルドする」運用まで含めて検討が必要です。
Envoy を含むビルドではありますが、Dockerfile や Makefile はリポジトリにあるので自前ビルド自体はそれほど難しくはなさそうです。

<!-- TODO: 実際に自前ビルドを試して所要時間などを書く -->

## まとめ

- Pomerium は Envoy ベースの Identity-Aware Proxy で、OSS 版でも PPL によるルート単位の認可、署名付き JWT、TCP/UDP トンネル、Native SSH、kubectl、MCP Gateway、WebAuthn デバイス識別など、かなり多くの機能が使える
- グループ同期、時間帯制限、GUI、セッション管理、SSH 録画などは Enterprise
- v0.34 から公式バイナリ・イメージのライセンスが変わり、規模の大きい組織は商用ライセンスか自前ビルドが必要。利用状況レポートもデフォルトで送信される
- OAuth2 Proxy はシンプルな「認証の追加」には今でも十分。用途に応じて使い分けると良さそう

## 参考

- [Pomerium Documentation](https://www.pomerium.com/docs)
- [pomerium/pomerium (GitHub)](https://github.com/pomerium/pomerium)
- [pomerium/documentation (GitHub)](https://github.com/pomerium/documentation)
- [Pomerium Policy Language](https://www.pomerium.com/docs/internals/ppl)
- [Native SSH Access](https://www.pomerium.com/docs/capabilities/native-ssh-access)
- [Model Context Protocol (MCP) Support](https://www.pomerium.com/docs/capabilities/mcp)
- [Usage data](https://www.pomerium.com/docs/reference/usage-data)
- [OAuth2 Proxy Documentation](https://oauth2-proxy.github.io/oauth2-proxy/)
- [oauth2-proxy/oauth2-proxy (GitHub)](https://github.com/oauth2-proxy/oauth2-proxy)
