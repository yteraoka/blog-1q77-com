---
title: "AWS Credential Daemon は何を守り、どう使うのか"
date: 2026-12-22T12:00:00+09:00
draft: false
tags: ["AWS", "security", "credsd", "AI Agent"]
image: cover.png
author: "@yteraoka"
categories:
  - IT
description: |
  AWS が 2026 年 12 月にプレビューとして発表した AWS Credential Daemon (credsd) について、リポジトリのドキュメントとソースコード、AWS CLI のプレビュー版のソースコードを読んで調べた。
  どのようなソフトウェアで、どのような使い方が想定されているのか、何を守り、何を守らないのかを整理する。
---

この記事は [3-shake Advent Calendar 2026](https://qiita.com/advent-calendar/2026/3-shake) シリーズ 3 の 23 日目の記事です。

[AWS Credential Daemon](https://github.com/aws/credential-daemon) (credsd) は、開発者のマシンで動き、AWS などの認証情報を預かる常駐プロセスです。
2026 年 12 月に[プレビューとして発表されました](https://aws.amazon.com/about-aws/whats-new/2026/12/aws-credential-daemon/)。

どのようなソフトウェアで、どう使うことが想定されているのかを調べました。

先に結論を書いておきます。

- `~/.aws/` に平文で置かれていた長期の秘密情報 (アクセスキー、SSO や `aws login` のセッション) を、**ハードウェアなどに守られた鍵で暗号化して daemon だけが読める場所に移す**
- プロセスに渡すのは **期限付きの認証情報だけ**。更新は daemon が裏で行う
- 主な想定は **開発者の PC** と、そこで動く **AI コーディングエージェント**
- ただし、**同じユーザーで動くプロセスは daemon に頼めば認証情報をもらえる**。エージェントに何をさせないかは、別に対策が必要

> この記事は credsd v0.4.0 (2026-12-14) と AWS CLI の 2.44.0-credsd-preview のドキュメントとソースコードを読んでまとめたものです。
> 実際にインストールして動作を確認したものではありません。
> credsd はプレリリースのプレビューで、コマンド、設定、API、ディスク上の形式はリリース間で変わる可能性があります。

## 何が問題だったのか

AWS CLI や SDK は、アクセスキーやサインインのセッションを `~/.aws/` 以下に平文のファイルとして保存してきました。
ファイルのパーミッションで防げるのは **ほかのユーザー** から読まれることだけです。
自分のユーザーで動くスクリプト、npm などの依存パッケージ、AI コーディングエージェントは、すべて同じファイルを読めます。

credsd のドキュメントは、この状態を許容できなくなった理由を 2 つ挙げています。

- **ローカルで動く AI エージェント**: 何を実行するかは実行時に決まる。Issue や Web ページに仕込まれた指示に従って、`~/.aws/` の中身を読み、外部へ送ってしまうおそれがある
- **サインインセッションの長期化**: 最長 90 日のセッションが使われるようになり、ファイルを 1 つコピーされるだけで、何か月も別のマシンから使われうる

[DPoP の記事]({{< ref "oauth-dpop" >}})で、`aws login` は DPoP でリフレッシュトークンを守っているものの、その秘密鍵を `~/.aws/login/cache/` にトークンと一緒に保存している、と書きました。
ファイルを丸ごと盗まれると守れない、という弱点です。
credsd では、この DPoP の鍵とリフレッシュトークンを暗号化して保存し、daemon の外には出しません。

## どういう仕組みなのか

{{< figure src="credsd-overview.svg" alt="credsd の構成図。左側に開発者のユーザーで動く AWS CLI、SDK、スクリプト、AI エージェントがあり、Unix domain socket 経由で credsd に認証情報を要求する。credsd は Secure Enclave や TPM などにあるマスターキーで暗号化した長期の秘密情報を復号し、IAM Identity Center、AWS Sign-In、STS などと期限付きの認証情報に交換して返す。長期の秘密情報は credsd の外に出ない。" >}}

バイナリは 2 つです。

| バイナリ | 役割 |
|---|---|
| `credsd` | daemon 本体。秘密情報の暗号化、認証情報の取得と更新、監査ログの記録を行う |
| `creds` | クライアント。daemon に Unix domain socket で話しかけるだけで、鍵には触らない |

どちらも Rust で書かれていて、ライセンスは Apache-2.0 です。

### 長期の秘密情報を預かり、短期の認証情報に交換する

credsd は秘密情報をそのまま返す金庫ではなく、**交換して返す** のが基本です。

| 種類 | 預かるもの | 渡すもの |
|---|---|---|
| `aws-idc-sso` | IAM Identity Center のセッション | ロールの一時的な認証情報 |
| `aws-login` | `aws login` のセッション | 一時的な認証情報 |
| `aws-iam-user` | IAM ユーザーのアクセスキー | `sts:GetSessionToken` で得たセッション (MFA にも対応) |
| `aws-roles-anywhere` | X.509 証明書の秘密鍵 | IAM Roles Anywhere のセッション |
| `aws-web-identity` | OAuth 2.0 のサインイン | `AssumeRoleWithWebIdentity` で得た認証情報 |
| `oauth` | クライアントシークレットまたは署名鍵 | OAuth 2.0 のアクセストークン |
| `jwt`, `static-secret` | JWT、API キーなど | **預かったものをそのまま** |

最後の行だけは例外で、交換せずにそのまま渡します。
GitHub の Personal Access Token などを預けることはできますが、受け取ったプロセスには元のトークンが渡ります。

### マスターキーはハードウェアなどに置く

預かった情報は AES-256-GCM で暗号化されます。
その鍵 (マスターキー) をどこに置くかは、インストールの方法で決まります。

| 環境 | daemon の実行ユーザー | マスターキーの保護 |
|---|---|---|
| macOS (公式の署名済み pkg、Apple シリコンのみ) | 自分 | Data Protection Keychain。署名された daemon だけが読める |
| macOS (ソースからビルド) | 専用の `credsd` ユーザー | Secure Enclave |
| Linux (`-tpm` 付きの配布物) | 専用の `credsd` ユーザー | TPM 2.0 |
| Linux (TPM なし) | 専用の `credsd` ユーザー | ただのファイル (`file` を明示的に指定) |

ハードウェアが使えないときに、黙って `file` に切り替わることはありません。
`file` は鍵が平文のファイルなので、ディスクの暗号化 (LUKS など) と組み合わせる前提です。
TPM のない VM などで試す場合は、保護のレベルが下がることを意識しておく必要があります。

マスターキーをエクスポートやバックアップするコマンドはありません。
マシンを失ったら、サインインし直すか、秘密情報を登録し直すことになります。

Windows 対応は 2027 年上半期のロードマップに載っています。

### 変更には Touch ID か sudo が必要

同じユーザーで動くプロセスが、登録済みの認証情報を攻撃者のものにこっそり差し替えると困ります。
そのため、既存の認証情報の設定変更や削除などには、**Touch ID か `sudo` による承認** が必要です。

一方で、**認証情報の取得 (`creds get`) や一覧 (`creds list`) に承認は要りません**。
この違いは後で重要になります。

### 誰が要求したかを記録する

daemon は、接続してきたプロセスの uid と pid をカーネルから取得し、親プロセスをたどって実行ファイルのパスとともにログに残します。
祖先に `claude` や `codex`、`cursor` といった既知のエージェントの名前があれば、その旨も記録します。

ただし、これは **記録するだけで、拒否はしません**。
判定も実行ファイル名によるベストエフォートです。
ソースコードのコメントにも、シェルや Node.js、Python のスクリプトとして配布されるエージェントは `bash` や `node` に見えるので検出できない、と書かれています。

## 想定されている使い方

### 1. 開発者の PC から平文の認証情報をなくす

もっとも基本的な使い方です。
`creds` を直接使う方法と、AWS CLI のプレビュー版を使う方法があります。

#### `creds` と `credential_process` を使う

既存の AWS CLI と SDK のままで使える方法です。

macOS なら [Releases](https://github.com/aws/credential-daemon/releases) の pkg を、Linux なら tar.gz を取得し、[Getting started](https://github.com/aws/credential-daemon/blob/main/docs/getting-started.md) の手順で署名を確認してからインストールします。
Linux の場合、バイナリを配置した後は次のように systemd のサービスとして登録します。

```bash
sudo credsd install
credsd status
```

TPM を使えるのは `-tpm` 付きの tar.gz だけで、tpm2-tss のライブラリも必要です。
TPM を使わない場合は、`--storage-backend file` を明示しないとインストールに失敗します。

次に認証情報を登録します。
IAM Identity Center の場合は次のとおりです。

```bash
creds bootstrap --credential work aws-idc-sso \
  --start-url https://myorg.awsapps.com/start \
  --sso-region us-east-1
```

表示された URL をブラウザで開いてサインインし、アカウントとロールを選びます。
SSH 先などブラウザが手元にない環境では、`aws-idc-sso` の後に `--remote` を付けるとデバイスコードを使えます。

あとは `~/.aws/config` の `credential_process` で `creds get` を呼ぶようにします。

```ini
[profile work]
region = ap-northeast-1
credential_process = creds get --credential work --format credential-process
```

`credential_process` に対応した AWS CLI や SDK なら、アプリケーションを変更する必要はありません。

```bash
aws sts get-caller-identity --profile work
```

環境変数で渡したい場合は次のようにします。

```bash
eval "$(creds get --credential work --format shell)"
```

セッションを自動で更新できなくなったら、`creds login --credential work` でサインインし直します。

すでに `~/.aws/credentials` にアクセスキーがある場合は、まとめて取り込めます。

```bash
creds import aws-profiles --dry-run
creds import aws-profiles
```

注意点が 2 つあります。

- **取り込んでも元のファイルは消えない**。`credential_process` を設定して動作を確認したら、平文のキーを自分で削除する。すでに漏れている可能性も考えると、キーのローテーションもしておきたい
- **古い設定が優先される**。SDK は環境変数や `~/.aws/credentials` のキーを `credential_process` より先に見る。平文のキーが残っていると、credsd を設定したつもりでも使われない

#### AWS CLI のプレビュー版を使う

AWS CLI にも credsd 対応が開発者プレビューとして入っています。
通常のリリースではなく、`2.44.0-credsd-preview` のような別のビルドです。
AWS CLI 自身も、本番環境では使わないよう警告を表示します。

こちらは daemon のインストールから AWS CLI で行えます。

```bash
# macOS。Linux ではプレビュー版の aws を sudo で実行する
aws configure credential-daemon install
```

その後に `aws login` を実行すると、セッションを credsd に保存するかどうかを聞かれます。
保存すると、プロファイルには次のような設定が入ります。

```ini
[profile dev]
credential_daemon = login.dev
credential_storage = daemon
```

2.43.0 のプレビューに続いて、2.44.0 のプレビューでは `aws configure` で入力するアクセスキーや、`aws sso login` のセッションも保存できるようになりました。

ただし、`credential_daemon` という設定は新しいものなので、**対応していない SDK で作られたツールからは、このプロファイルを使えません**。
Terraform など AWS CLI 以外のツールでも使うなら、今のところは `credential_process` のほうが確実です。

アクセスキーを預けた場合に変わる点もあります。
プログラムが受け取るのは `GetSessionToken` の一時的な認証情報なので、MFA なしでの IAM API の呼び出しや、長期間有効な署名付き URL の発行はできなくなります。

### 2. AI エージェントに専用の、権限を絞った認証情報を渡す

エージェントに開発者と同じ権限を渡さないための使い方です。
エージェント用に別の認証情報を登録し、IAM ポリシーで上限 (boundary) を付けられます。

```bash
creds bootstrap --credential agent-ro \
  --boundary-policy file://agent-ro.json \
  aws-idc-sso \
  --start-url https://myorg.awsapps.com/start \
  --sso-region us-east-1 \
  --account-id 123456789012 \
  --role-name Developer \
  --identity-type agent
```

`agent-ro.json` は普通の IAM ポリシーです。

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": ["s3:GetObject", "s3:ListBucket"],
      "Resource": [
        "arn:aws:s3:::build-artifacts",
        "arn:aws:s3:::build-artifacts/*"
      ]
    }
  ]
}
```

これで `agent-ro` として渡される認証情報の権限は、**ロールの権限と boundary の共通部分** になります。
さらに `creds get --policy` を使うと、1 回の取得ごとにもう一段絞れます。
この場合は、boundary で `sts:GetScopedCredentials` も許可しておく必要があります。

絞り込みを行うのは daemon ではなく AWS です。
daemon が `sts:GetScopedCredentials` を呼び、権限を絞った認証情報を発行してもらいます。
そのため、受け取った側で権限を広げることはできません。
元のロールにも `sts:GetScopedCredentials` の許可が必要で、絞り込みに失敗した場合はエラーになり、絞る前の認証情報が返ることはありません。

boundary の追加に承認は不要ですが、差し替えや削除には Touch ID か `sudo` が必要です。

なお、v0.4.0 の [overview](https://github.com/aws/credential-daemon/blob/v0.4.0/docs/overview.md) には、権限の上限を設定する機能は開発中でまだリリースに含まれない、と書かれています。
実際には v0.3.0 で `creds boundary` として実装されていて、[コマンドリファレンス](https://github.com/aws/credential-daemon/blob/v0.4.0/docs/reference/commands.md#creds-boundary)にも載っています。
overview の更新が追いついていないようです。

また、開発者用とエージェント用でロールも分けておくと、CloudTrail でどちらの操作かを区別しやすくなります。

### 3. サンドボックスと組み合わせ、エージェントに認証情報を渡さない

credsd の README には、[Strands Box](https://github.com/strands-agents/box) と連携して提供するプレビューだと書かれています。
Strands Box は、Claude Code や Codex などのエージェントをサンドボックスの中で動かすツールです。

プロファイルに `credsd://` で認証情報の名前を書いておくと、Box が **サンドボックスの外で** リクエストに署名します。
Amazon Bedrock 用のルートでは、認証情報の指定は次のようになります。

```toml
[egress.bedrock.secret]
ref = "credsd://work"
type = "aws"
```

エージェントが送ったリクエストに、Box が credsd から取得した認証情報で SigV4 の署名を付け直します。
**エージェントは期限付きの認証情報すら持ちません**。
認証情報を読み取って外部に送るタイプの攻撃には、この構成がもっとも強い対策になります。

とはいえ、許可した宛先への API 呼び出しそのものは実行できるので、ポリシーやロールの権限を絞ることは引き続き必要です。

### 4. AWS 以外のトークンもまとめて預ける

OAuth 2.0 のクライアントシークレットや API キーも預けられます。

```bash
creds bootstrap --credential github static-secret --expires-at 2027-03-31T00:00:00Z
eval "$(creds get --credential github --format shell)"
```

秘密情報は引数ではなく、端末の入力か標準入力、ファイルから渡します。
この例では、環境変数 `GITHUB` にトークンが入ります。
`--env-var` というオプションもありますが、`creds get` は参照しません。

先ほど書いたように `static-secret` は預けた値がそのまま渡るので、AWS の認証情報ほどの効果はありません。
利点は、平文のファイルをなくせることと、取得のログを残せることです。

## 何を守り、何を守らないのか

ハードウェアの鍵を使う構成で、攻撃者ができることを整理すると次のようになります。

| 攻撃者の状況 | `~/.aws/` に平文 | credsd |
|---|---|---|
| ディスクやバックアップのコピーを手に入れた | 盗まれる | 守れる |
| 同じユーザーの権限で **ファイルを読める** | 盗まれる | 守れる |
| 同じユーザーの権限で **コードを実行できる** | 長期の秘密情報まで盗まれる | **期限付きの認証情報は取得される**。長期の秘密情報は守れる |
| root を取られた | 盗まれる | 守れない |

重要なのは 3 行目です。
socket はサーバー側で uid を確認しますが、同じユーザーのプロセス同士は区別しません。
つまり、**自分のユーザーで動くマルウェアやエージェントは、`creds get` を実行すれば認証情報を受け取れます**。
期限が切れるまでは、別のマシンからも使えます。
マシンに居座られている間は、何度でも取得されます。

これはドキュメントでも隠されておらず、セキュリティ担当者に「言ってはいけないこと」の表に「開発者として動くコードは認証情報を取得できない」という主張が挙げられています。

エージェント用の boundary にも、同じ理由で限界があります。
`agent-ro` をどれだけ絞っても、同じユーザーのプロセスは **`creds get --credential work` で開発者用の認証情報も要求できます**。
v0.4.0 のソースコードを見る限り、`identity_type` を `agent` にしても、ほかの認証情報の取得は制限されません。
祖先プロセスにエージェントが見つかった場合も、ログに残るだけです。

エージェントに確実に制限をかけたいなら、次のどちらかが必要です。

- サンドボックスの中で動かし、credsd の socket へのアクセスを防ぐ (Strands Box の使い方)
- エージェントを別の OS ユーザーで動かす。認証情報は uid ごとに分かれているので、ほかのユーザーのものは見えない

それでも、`~/.aws/` に平文で置くのに比べれば大きな改善です。
ファイルを集めて送るだけの情報窃取型マルウェアには盗むものがなくなり、盗まれた場合も使える期間は短くなります。

## ほかのツールとの違い

### aws-vault と Granted

もっとも近いのは [aws-vault](https://github.com/ByteNess/aws-vault) と [Granted](https://granted.dev/) です。
どちらも認証情報を OS のキーストアなどに保存し、`~/.aws/` に平文で置かないようにするツールです。

- **aws-vault**: IAM ユーザーのアクセスキーを保管し、`aws-vault exec` で起動したコマンドに一時的な認証情報を渡す。元の 99designs 版は開発が終了していて、現在は ByteNess 版のフォークに引き継がれている
- **Granted**: `assume` コマンドで、多数のアカウントやロールを素早く切り替える。複数のアカウントのマネジメントコンソールを、同じブラウザで同時に開けるのが特徴

aws-vault v7.19.7 と Granted v0.40.0 のドキュメントとソースコードを読んで、credsd と比べました。

| | credsd | aws-vault | Granted |
|---|---|---|---|
| 主な目的 | 秘密情報を開発者のプロセスから隔離する | アクセスキーを安全に保管し、一時的な認証情報で使う | ロールの切り替えとコンソールへのアクセスを楽にする |
| 動き方 | 常駐する daemon | コマンドを実行したときに動く (`--server` を付けるとローカルにサーバーを立てる) | コマンドを実行したときに動く |
| 秘密情報を読めるプログラム | daemon だけ | 自分のユーザーで動く `aws-vault` | 自分のユーザーで動く `granted` / `assume` |
| 保存先 | 暗号化したファイル。鍵は Keychain、Secure Enclave、TPM 2.0 など | Keychain、Windows 資格情報マネージャー、Secret Service、1Password、暗号化ファイルなど | Keychain、Windows 資格情報マネージャー、Secret Service、暗号化ファイルなど |
| IAM ユーザーのアクセスキー | 常に `GetSessionToken` で一時的な認証情報に交換する | 通常は交換する。`--no-session` を付けると元のキーを渡す | MFA を設定していれば交換する。**なければ元のキーをそのまま渡す** |
| IAM Identity Center | 対応 | 対応 | 対応。アカウントとロールの一覧からプロファイルを生成できる |
| `credential_process` | `creds get` | `aws-vault export --format=json` | `granted credential-process` |
| 変更や削除の承認 | Touch ID か `sudo` | なし | なし |
| 要求元プロセスの記録 | あり | なし | なし |
| IAM ポリシーによる絞り込み | あり (boundary と `--policy`) | なし | なし |
| AWS 以外の認証情報 | OAuth、JWT、API キーなど | なし | なし |
| コンソールへのログイン | なし | `aws-vault login` | `assume -c` |
| Windows | 未対応 | 対応 | 対応 |
| 成熟度 | プレビュー | 2015 年に公開され、長く使われている | 0.x 系だが、リリースが続いている |

#### 違いが出るのは、同じユーザーでコードを実行されたとき

ディスクのコピーや、`~/.aws/` のファイルを集めるだけのマルウェアに対しては、3 つとも平文よりずっと安全です。

差が出るのは、**自分のユーザーでコードを実行された** 場合です。
aws-vault と Granted は、自分のユーザーの権限でキーストアを開きます。
そのため、攻撃者も同じコマンドを実行できます。

```bash
# aws-vault: 長期のアクセスキーがそのまま出力される
aws-vault export --no-session --format=json jonsmith

# Granted: 長期のアクセスキーが ~/.aws/credentials に平文で書き出される
granted credentials export-plaintext jonsmith
```

キーストアがロックされていれば、解除を求められます。
aws-vault では macOS の Keychain を自動でロックする時間を短くしたり、`--biometrics` を付けて Touch ID で解除したりできます。
ただし、ロックが解除されている間は、確認なしで読み出せます。
例外は Windows Hello のバックエンドで、読み出しに PIN か生体認証が必要です。

credsd には、**長期の秘密情報を取り出すコマンドがありません**。
同じ状況でも、`creds get` で取得できるのは期限付きの認証情報だけです (`static-secret` などを除く)。

一方で、期限付きの認証情報を取られてしまう点は 3 つとも同じです。
また、アクセスキーを使わず IAM Identity Center だけを使っている場合、守る対象は SSO のセッションになります。
こちらも盗まれれば期限まで使われますが、期限のないアクセスキーほどの差はありません。

#### どれを選ぶか

- **多数のアカウントを切り替え、コンソールもよく使う**: Granted。credsd にはこの機能がない
- **IAM ユーザーのアクセスキーを、今すぐ安定したツールで守りたい**: aws-vault。Windows でも使える。`--no-session` はなるべく避ける
- **AI エージェントや依存パッケージなど、自分のユーザーで動くコードを警戒したい**: credsd。ただしプレビューであることを受け入れられる場合
- **AWS 以外の API キーもまとめたい、Strands Box と連携したい**: credsd

すでに aws-vault や Granted を使っていて困っていないなら、急いで乗り換える必要はなさそうです。
Granted を使っていて MFA なしのアクセスキーを保存している場合は、IAM Identity Center への移行か、`mfa_serial` の設定を先に検討してください。
`mfa_serial` を設定すると、コマンドに渡るのは一時的な認証情報になります (保存した元のキーを書き出せる点は変わりません)。

なお、aws-vault と Granted は、`credential_process` を設定したプロファイルを読み込めます。
保管は credsd、切り替えやコンソールへのログインは Granted、という併用もできそうですが、試してはいません。

### そのほかのツール

| ツール | 違い |
|---|---|
| HashiCorp Vault, OpenBao | ネットワーク越しにチームで共有するサーバー。credsd は 1 台のマシンの中だけで使う |
| AWS Secrets Manager | クラウドで動くアプリケーション用の秘密情報を置く場所。credsd は、それを呼ぶための認証情報を開発者に渡す側 |
| 1Password など | 人のパスワードをデバイス間で同期し、共有する。credsd は同期も共有もしない |

## 向いている場面と、待ったほうがよい場面

試してみる価値がありそうなのは次のような場合です。

- IAM ユーザーのアクセスキーがまだ `~/.aws/credentials` に残っている
- 長いセッションで `aws login` や SSO を使っていて、キャッシュファイルを盗まれるのが心配
- AI エージェントに AWS を操作させていて、Strands Box のようなサンドボックスも使える

次のような場合は、まだ待つか別の方法を選んだほうがよさそうです。

- **チーム全体に標準として展開したい**: まだプレビューで、移行手段のないまま互換性が失われる可能性もある
- **Windows で使いたい**: まだ daemon が動かない
- **CI や EC2、コンテナで使いたい**: GitHub Actions の OIDC や IAM ロールのように、そもそも長期の秘密情報を置かない方法がある。credsd が想定しているのは、主に開発者のマシン

## まとめ

- credsd は、長期の秘密情報を預かり、期限付きの認証情報に交換して渡すローカルの daemon
- 既存の AWS CLI や SDK からは `credential_process` で使える。AWS CLI 本体の対応は別ビルドのプレビュー
- 守れるのは **長期の秘密情報の持ち出し**。同じユーザーで動くプロセスによる **期限付きの認証情報の取得** は防げない
- aws-vault や Granted との一番の違いは、別の daemon に隔離し、預けたアクセスキーを取り出すコマンドを用意していないこと
- エージェントには専用のロールと boundary を用意し、できればサンドボックスと組み合わせる

まずは手元の `~/.aws/credentials` にアクセスキーが残っていないかを確認するところから始めるのがよさそうです。

## 参考

- [aws/credential-daemon](https://github.com/aws/credential-daemon) ([Overview](https://github.com/aws/credential-daemon/blob/v0.4.0/docs/overview.md) / [Key security](https://github.com/aws/credential-daemon/blob/v0.4.0/docs/key-security.md) / [Presence and sudo approval](https://github.com/aws/credential-daemon/blob/v0.4.0/docs/presence.md) / [Command reference](https://github.com/aws/credential-daemon/blob/v0.4.0/docs/reference/commands.md))
- [AWS CLI 2.44.0-credsd-preview のソースコード](https://github.com/aws/aws-cli/tree/2.44.0-credsd-preview) ([設定の説明](https://github.com/aws/aws-cli/blob/2.44.0-credsd-preview/awscli/topics/config-vars.rst))
- [Strands Box: Credentials](https://github.com/strands-agents/box/blob/main/docs/cli/credentials.md)
- [ByteNess/aws-vault](https://github.com/ByteNess/aws-vault) ([Backends](https://github.com/ByteNess/aws-vault/blob/v7.19.7/docs/content/docs/backends/index.md) / [Managing Sessions](https://github.com/ByteNess/aws-vault/blob/v7.19.7/docs/content/docs/managing-sessions.md))
- [fwdcloudsec/granted](https://github.com/fwdcloudsec/granted) ([アクセスキーの扱い](https://github.com/fwdcloudsec/granted/blob/v0.40.0/pkg/cfaws/assumer_aws_iam.go) / [credential-process](https://github.com/fwdcloudsec/granted/blob/v0.40.0/pkg/granted/credential_process.go))

公式の発表は次のページにあります。

- [Introducing AWS Credential Daemon (AWS Security Blog)](https://aws.amazon.com/blogs/security/introducing-aws-credential-daemon/)
