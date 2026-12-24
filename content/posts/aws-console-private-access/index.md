---
title: "AWS Management Console Private Access でできることと導入手順"
date: 2026-12-24T19:00:00+09:00
draft: false
tags: ["AWS", "PrivateLink", "VPC", "IAM Identity Center", "Security"]
image: cover.png
author: "@yteraoka"
categories:
  - IT
description: |
  AWS マネジメントコンソールを VPC エンドポイント経由で使う AWS Management Console Private Access について、
  できること、前提条件、セットアップの手順、東京リージョンでの料金を、2026 年 12 月時点の公式ドキュメントをもとにまとめた。
---

AWS マネジメントコンソールを VPC エンドポイント経由で使えるようにする [AWS Management Console Private Access](https://docs.aws.amazon.com/awsconsolehelpdocs/latest/gsg/console-private-access.html) について、何ができて、どうセットアップするのかを調べました。

先に結論を書いておきます。

- 社内ネットワークや VPC から **会社の AWS アカウントのコンソールだけを使えるようにし、個人のアカウントなどは使えなくする** ための機能
- 2026 年 6 月からは、対応しているサービスのコンソールなら **インターネットに出られないネットワークでも使える**
- 2026 年 11 月に IAM Identity Center も VPC エンドポイントに対応し、**SSO でのサインインも閉域でできるようになった**
- 必須の VPC エンドポイントは 3 つ。ただし **使うサービスの分も必要** で、料金はエンドポイントの数に比例する
- 「社外からサインインさせない」だけが目的なら、Private Access は必須ではない。**[サインインのポリシーで IP アドレスを制限すれば済む](#restrict-signin)** (IAM Identity Center の場合は、[別の設定](#identity-center-network)を使う)

> 2026-12-24 時点の公式ドキュメント、AWS CLI の API 定義、料金データを調べた結果です。Terraform のコードは `terraform plan` まで確認しましたが、実際の AWS 環境では動かしていません。

## どんなサービスか

「Private Access」という名前のリソースを作るわけではありません。
コンソール用とサインイン用の VPC エンドポイントを作り、DNS とポリシーを設定した状態をこう呼んでいます。

{{< figure src="architecture.svg" alt="構成図。社内の PC は Direct Connect や VPN を通り、VPC の中の EC2 や WorkSpaces は直接、VPC エンドポイントに接続する。VPC エンドポイントには signin、console、console-static と、ec2 や kms などサービスごとのものがあり、それぞれ AWS のサインイン、コンソール、画面の部品、各サービスの API につながる。社内の PC の名前解決は、VPC の中の Route 53 Resolver のインバウンドエンドポイントに転送する。" >}}

2023 年の提供開始からしばらくは、使いどころが限られていました。次の 2 つの更新で事情が変わっています。

| 時期 | 変化 |
|---|---|
| 2023 年 5 月 | [一般提供を開始](https://aws.amazon.com/about-aws/whats-new/2023/05/aws-management-console-private-access/)。画面の部品 (JavaScript、CSS、画像) などの取得には、インターネット接続が必要だった |
| 2026 年 6 月 | `console-static` エンドポイントにより、[インターネット接続なしで使えるようになった](https://aws.amazon.com/about-aws/whats-new/2026/06/aws-management-console-private/)。全商用リージョンに対応 |
| 2026 年 11 月 | [IAM Identity Center が VPC エンドポイントに対応](https://aws.amazon.com/about-aws/whats-new/2026/11/iam-identity-center-vpc-endpoints/)。アクセスポータルも閉域で使えるようになった |

「インターネット接続が必要」「IAM Identity Center では使えない」と書かれた記事は、これより前の情報です。
AWS 公式ブログの 2026 年 8 月の記事にも、IAM Identity Center は未対応とあります。

## 何ができるか

### 会社のネットワークから、個人のアカウントを使わせない

データの持ち出し対策です。
社内の PC から個人の AWS アカウントにサインインできると、そのアカウントの S3 バケットに社内のファイルを置けてしまいます。

コンソールのドメインは基本的にどのアカウントでも共通なので、ドメイン単位のフィルタリングでは区別が困難です。
Private Access では、エンドポイントのポリシーに「自社の Organization だけ」と書けば、ほかのアカウントのサインインを拒否できます。

### インターネットに出られない環境でコンソールを使う

NAT Gateway もインターネットゲートウェイもない VPC の EC2 や WorkSpaces から、コンソールを操作できます。
Direct Connect や Site-to-Site VPN でつながった社内ネットワークからも使えます。
金融や官公庁など、閉域が求められる環境を想定した機能です。

### 決めたネットワーク以外からコンソールを使わせない

認証情報が漏れても、社外からは使えないようにします。
上の 2 つとは守る向きが逆で、これは VPC エンドポイントのポリシーではできません。
社外からのアクセスは、そもそも自社のエンドポイントを通らないからです。

| 防ぎたいこと | 使うもの |
|---|---|
| 社内から、他社や個人のアカウントを使う | VPC エンドポイントのポリシー |
| 社外から、自社のアカウントにサインインする | AWS Sign-In のリソースベースポリシー (アカウント単位) か、RCP (組織全体) |
| 社外から、自社のリソースを操作する | IAM ポリシーや SCP の `aws:SourceVpc` 条件 |

2 行目のポリシーは、送信元のグローバル IP アドレスでも制限できます。その場合、Private Access は要りません ([手順 5](#restrict-signin))。

## 前提条件と制限

### 用意するもの

- **エンドポイントを置く VPC**: DNS サポートと DNS ホスト名を有効にする
- **VPC までの経路**: 社内から使うなら、Direct Connect や Site-to-Site VPN などが要る
- **社内の DNS の設定変更**: AWS のドメインの問い合わせを VPC に転送する。VPC の中だけで使うなら不要
- **AWS Organizations**: 組織単位で制限する場合に必要。アカウント ID を並べる方法なら、なくてもよい
- **SCP の確認**: 許可するサービスを列挙する方式の SCP を使っているなら、`signin:*` も許可しておく

### バージニア北部リージョンもほぼ必要になる

東京リージョンだけに作ると、**IAM と Route 53 のコンソールが開けません**。
この 2 つや CloudFront のコンソールは、バージニア北部 (us-east-1) だけで提供されているためです。

使うには、us-east-1 の VPC にも `console`、`signin` と、IAM (`com.amazonaws.iam`) などのサービスのエンドポイントを作り、VPC ピアリングか Transit Gateway でつなぎます。
IAM を触らない運用は考えにくいので、最初から 2 リージョンで見積もっておくのがよさそうです。

### 対応しているコンソールは一部

[対応表](https://docs.aws.amazon.com/awsconsolehelpdocs/latest/gsg/supported-regions-consoles.html)にあるのは 46 項目です。

| 状況 | 例 |
|---|---|
| 対応表にある | EC2、VPC、S3、RDS、DynamoDB、Lambda、ECS、EKS、CloudWatch、CloudTrail、IAM、KMS、Systems Manager、Route 53 |
| 対応表にない | Bedrock、CloudFront、SNS、EventBridge、Secrets Manager、Cognito、ElastiCache、Redshift |
| インターネットに出られても使えない | Billing |

対応表にないコンソールも、インターネットに出られるネットワークなら開けます。
完全な閉域で使うなら、**必要なコンソールが対応表にあるかを最初に確かめる** のがよいです。

このほか、CloudShell やデフォルトリージョンの設定は使えないことがあります。
`docs.aws.amazon.com`、`health.aws.amazon.com`、`status.aws.amazon.com` も対象外です。
コンソールからドキュメントを開けないのは、地味に困りそうです。

## セットアップの手順

東京リージョンの検証用アカウントで試す場合の流れです。
[AWS のブログ記事](https://aws.amazon.com/blogs/security/extend-your-data-perimeter-to-the-aws-management-console-with-private-access/)と同じく、**まず制限なしで通信できることを確かめ、そのあとでポリシーを絞ります**。

### 1. VPC エンドポイントを作る

必須なのは次の 3 つです。

| サービス名 | 用途 |
|---|---|
| `com.amazonaws.<region>.console` | コンソール本体 |
| `com.amazonaws.<region>.signin` | サインイン |
| `com.amazonaws.<region>.console-static` | 画面の部品とコンソール専用の API。インターネットに出られるなら省略できる |

複数のリージョンで使う場合、`console` と `signin` は各リージョンに必要ですが、`console-static` はどこか 1 つのリージョンにあれば足ります。

これに加えて、使うサービスのエンドポイントも作ります。
コンソールは、サービスの API を AWS 側のサーバーから呼ぶこともあれば、ブラウザから直接呼ぶこともあります。
たとえば CloudWatch のグラフのデータは、ブラウザが直接取りに行きます。閉域でエンドポイントがなければ、グラフは表示されません。
どちらの方式かは予告なく変わるので、AWS は使うサービスすべてに作ることを勧めています。

Terraform で書くと、次のようになります。

```hcl
variable "vpc_id" {
  type = string
}

variable "subnet_ids" {
  type = list(string)
}

variable "client_cidrs" {
  description = "ブラウザを使う端末がいるネットワーク (VPC や社内)"
  type        = list(string)
}

locals {
  region = "ap-northeast-1"

  endpoints = toset([
    # Private Access に必須の 3 つ
    "console",
    "signin",
    "console-static",
    # 使うサービスの分を足していく
    "ec2",
    "monitoring", # CloudWatch
    "logs",       # CloudWatch Logs
    "kms",
  ])
}

provider "aws" {
  region = local.region
}

resource "aws_security_group" "endpoints" {
  name        = "console-private-access"
  description = "HTTPS to VPC endpoints"
  vpc_id      = var.vpc_id

  ingress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = var.client_cidrs
  }
}

resource "aws_vpc_endpoint" "this" {
  for_each = local.endpoints

  vpc_id              = var.vpc_id
  service_name        = "com.amazonaws.${local.region}.${each.key}"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = var.subnet_ids
  security_group_ids  = [aws_security_group.endpoints.id]
  private_dns_enabled = true

  tags = {
    Name = "console-private-access-${each.key}"
  }
}
```

1 つのサービスのコンソールが、別のサービスの API を呼ぶこともよくあります。
画面の一部だけが空だったりエラーになったりしたら、エンドポイントの不足を疑います。

### 2. DNS を設定する

**VPC の中から使うだけなら、設定は不要です。**
プライベート DNS を有効にしておけば、`console.aws.amazon.com` などがエンドポイントのプライベート IP アドレスに解決されます。

**社内から使う場合** は、VPC に Route 53 Resolver のインバウンドエンドポイントを作り、社内の DNS サーバーから次のドメインの問い合わせを転送します。

| ドメイン | 用途 |
|---|---|
| `console.aws.amazon.com` | コンソール |
| `signin.aws.amazon.com` | サインイン |
| `console.api.aws`、`console.awsstatic.com` | 画面の部品とコンソール専用の API |
| `amazonaws.com`、`api.aws` | 各サービスの API |

複数のリージョンで使う場合は、`us-east-1.console.aws.amazon.com` のようなリージョン付きのドメインを、それぞれのリージョンのエンドポイントに向けます。

ブラウザの DNS over HTTPS にも注意が必要です。
有効だと社内の DNS を通らないので、公式の手順でも Firefox では無効にするよう案内しています。

### 3. つながったことを確かめる

まず、名前解決の結果がプライベート IP アドレスになることを確認します。

```bash
nslookup console.aws.amazon.com
nslookup signin.aws.amazon.com
```

次にブラウザでサインインします。
Private Access で接続していれば、**ナビゲーションバーに鍵のアイコンが表示され**、クリックすると VPC とエンドポイントの ID が分かります。
鍵が出ないのにコンソールが開けたら、インターネット経由でつながっています。

CloudTrail の `ConsoleLogin` イベントでも、`vpcEndpointId` の値で確認できます。

### 4. エンドポイントのポリシーで、使えるアカウントを絞る

ポリシーを設定できるのは `console` と `signin` で、`console-static` は対応していません。

`console` には、自社の Organization の利用者だけを許可するポリシーを付けます。

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": "*",
      "Action": "*",
      "Resource": "*",
      "Condition": {
        "StringEquals": {
          "aws:PrincipalOrgID": "o-xxxxxxxxxxx"
        }
      }
    }
  ]
}
```

操作の対象も自社のリソースに限るなら、条件に `aws:ResourceOrgID` を加えます。

`signin` は書き方が違います。
認証の前は利用者が誰か分からないので、**認証前は `aws:ResourceOrgID`、認証後は `aws:PrincipalOrgID`** で判定します。

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "PreAuth",
      "Effect": "Allow",
      "Principal": "*",
      "Action": "signin:Authenticate",
      "Resource": "*",
      "Condition": {
        "StringEquals": {
          "aws:ResourceOrgID": "o-xxxxxxxxxxx"
        }
      }
    },
    {
      "Sid": "PostAuth",
      "Effect": "Allow",
      "Principal": "*",
      "Action": [
        "signin:AuthorizeOAuth2Access",
        "signin:CreateOAuth2Token"
      ],
      "Resource": "*",
      "Condition": {
        "StringEquals": {
          "aws:PrincipalOrgID": "o-xxxxxxxxxxx"
        }
      }
    }
  ]
}
```

このポリシーでは、新しい AWS アカウントを作る `signin:CreateAccount` も許可していないので、社内からのアカウント作成も止まります。

なお、効果があるのはエンドポイントを通る通信だけです。
端末がインターネットにも出られるなら、DNS を迂回されると公開されているコンソールに届きます。
**個人アカウントの利用を確実に止めたいなら、インターネット側でコンソールとサインインのドメインを塞ぐ** ことも必要です。

### 5. 社外からのサインインを止める (任意) {#restrict-signin}

AWS Sign-In のリソースベースポリシーで、サインインできるネットワークを限定します。
条件には、グローバル IP アドレスか VPC を指定できます。
**設定を間違えると root ユーザーも含めて締め出される** ので、本番ではないアカウントで試します。

#### IP アドレスで制限する (Private Access は不要)

会社のグローバル IP アドレスからのサインインだけを許可する例です。
手順 1 から 4 までの設定をしていなくても使えます。

```bash
# 緊急用のロールは制限の対象外にする
aws signin put-resource-permission-statement \
  --source-ip "203.0.113.0/24" \
  --excluded-principal "arn:aws:iam::111122223333:role/BreakGlassRole" \
  --region us-east-1
```

#### VPC で制限する (Private Access が必要)

手順 1 から 3 までを済ませ、サインインの通信が `signin` の VPC エンドポイントを通っている場合の方法です。
通信の経路によって AWS に伝わる送信元の情報が変わるので、使う条件も変わります。

| サインインの通信経路 | AWS に伝わる送信元 | 使う条件 |
|---|---|---|
| インターネット経由 | グローバル IP アドレス | `--source-ip` |
| `signin` の VPC エンドポイント経由 | エンドポイントを置いた VPC の ID | `--source-vpc` |

指定するのは、端末がある場所ではなく、**エンドポイントを置いた VPC** です。社内の PC から使う場合も同じです。

エンドポイントを作っただけで DNS の設定が漏れていると、通信はインターネット経由のままです。
その状態で有効にすると、除外したロール以外はサインインできなくなります。
**先に手順 3 の方法で、エンドポイントを通っていることを確かめておきます。**

```bash
aws signin put-resource-permission-statement \
  --source-vpc vpc-0abc123def456789 \
  --requested-region ap-northeast-1 \
  --excluded-principal "arn:aws:iam::111122223333:role/BreakGlassRole" \
  --region us-east-1
```

`--requested-region` を付けると、そのリージョンのサインインに限られます。
VPC の ID はリージョンが違うと重複しうるので、組み合わせて使うことが勧められています。

#### 有効にする

どちらの場合も、次のコマンドを実行するまで制限は効きません。
先に `get-resource-policy` で、できあがったポリシーを確認しておきます。

```bash
aws signin get-resource-policy --region us-east-1

aws signin put-console-authorization-configuration \
  --target-id 111122223333 \
  --region us-east-1
```

- 書き込みの操作は us-east-1 でだけ受け付ける
- 止まるのはコンソールへのサインインだけで、アクセスキーなどを使う CLI や SDK には影響しない
- 締め出されたときは、`signin:DeleteConsoleAuthorizationConfiguration` の権限を持つ認証情報で、CLI から無効化できる
- **IAM Identity Center でサインインしている場合は、この方法を使えない**。代わりに [IAM Identity Center のネットワーク制御](#identity-center-network)を使う

IAM ポリシーや SCP でネットワークを条件にする場合は、`aws:SourceVpce` ではなく `aws:SourceVpc` を使います。
コンソールのサーバーを経由した通信では、`aws:SourceVpce` の値がサービスのエンドポイントではなく、`console` エンドポイントの ID になるためです。

### 6. 使えないサービスやリージョンを隠す (任意)

インターネットに出られないネットワークでは、次のサービスのコンソールは正しく動きません。

| 種類 | 例 | 使えるようにするには |
|---|---|---|
| 対応しているが、エンドポイントをまだ作っていない | 手順 1 の Terraform の構成なら、RDS、Lambda、DynamoDB など | そのサービスのエンドポイントを作る |
| API のエンドポイントは作れるが、コンソールが[対応表](https://docs.aws.amazon.com/awsconsolehelpdocs/latest/gsg/supported-regions-consoles.html)にない | Secrets Manager、SNS、EventBridge、Bedrock など | インターネット接続が必要 |
| [PrivateLink の対応サービス一覧](https://docs.aws.amazon.com/vpc/latest/privatelink/aws-services-privatelink-support.html)にない | Global Accelerator、Shield、Amplify など | インターネット接続が必要 |

症状は、画面の一部が空になる、エラーが出る、読み込みが終わらないなど、さまざまです。
`console` と `signin` のエンドポイントを作っていないリージョンのコンソールも使えません。

[表示するリージョンとサービスの設定](https://docs.aws.amazon.com/awsconsolehelpdocs/latest/gsg/visible-regions-services.html)を使うと、これらをアカウント単位で隠せます。
リージョンは選択肢から消え、サービスはメニューや検索結果で使えないものとして表示されます。
見た目を変えるだけで、アクセスを禁止するものではありません。
また、アカウントの全員に適用されるので、インターネット経由でも同じアカウントを使う人がいるなら注意が必要です。

## IAM Identity Center でサインインする場合 {#identity-center}

アクセスポータルも閉域で使うには、次のエンドポイントを追加します。

| サービス名 | 用途 |
|---|---|
| `com.amazonaws.<region>.signin-v2` | サインイン。`signin` と両方必要 |
| `com.amazonaws.<region>.sso-oauth` | CLI や連携アプリのトークン発行 |
| `com.amazonaws.<region>.sso.portal.app` | アクセスポータルの画面 |
| `com.amazonaws.<region>.sso.portal` | アクセスポータルの API |

`signin` のエンドポイントは共用なので、手順 4 のポリシーのままでは IAM Identity Center のサインインが拒否されます。
次の Statement を追加し、`signin-v2` にも同じポリシーを付けます。

```json
{
  "Sid": "IdentityCenter",
  "Effect": "Allow",
  "Principal": "*",
  "Action": "sso:*",
  "Resource": "*",
  "Condition": {
    "StringEquals": {
      "aws:ResourceOrgID": "o-xxxxxxxxxxx"
    }
  }
}
```

注意点は 4 つあります。

- **手順 5 とは併用できない**: ネットワークを条件にしたサインインのポリシーを有効にすると、IAM Identity Center の利用者もコンソールに入れなくなる。代わりに、次に説明する[ネットワーク制御](#identity-center-network)を使う
- **Active Directory を ID ソースにしていると使えない**: 外部 IdP か、IAM Identity Center 内蔵のディレクトリにする必要がある
- **エンドポイントを別のアカウントに集約するなら確認が必要**: ドキュメントには「クロスアカウントのアクセスには対応していない」とある一方、ネットワーク制御は同じ Organization のエンドポイントを許可するとも書かれていて、どこまで使えるかは読み取れなかった
- **外部 IdP への経路は別に必要**: Entra ID や Okta などを使うなら、ブラウザがその IdP に接続できなければならない

### アクセス元を制限する {#identity-center-network}

IAM Identity Center には、アクセス元を制限する[ネットワーク制御](https://docs.aws.amazon.com/singlesignon/latest/userguide/vpc-interface-endpoints.html)があります。
2026 年 11 月に、VPC エンドポイントへの対応と同時に追加されました。
IP アドレスでも指定できるので、**Private Access を使わない場合でも、IdP 側だけに頼らずに制限できます**。

インターネット経由のアクセスを、会社のグローバル IP アドレスからに限る例です。

```bash
aws sso-admin update-instance \
  --instance-arn arn:aws:sso:::instance/ssoins-1234567890abcdef \
  --network-configuration '{
    "VpceAccessRequired": true,
    "AllowSourceIps": ["203.0.113.0/24"]
  }'
```

`VpceAccessRequired` は VPC エンドポイント経由を必須にする設定で、`AllowSourceIps` はその例外です。
`false` のままでは IP アドレスの制限も効かないので、IP アドレスだけで制限する場合も `true` にします。

この例では、書いた IP アドレスに加えて、**自社の Organization の VPC エンドポイントを通るアクセスも許可されます**。
使える VPC も限定するなら、`RestrictSourceVpcs` に VPC の ARN を書きます。

- 許可するネットワークから、プライマリリージョンに対して実行する。自分を締め出す設定はエラーになる
- 設定は丸ごと置き換わるので、変更しない項目も毎回すべて書く
- `AllowSourceIps` に書ける CIDR は、IPv4 と IPv6 を合わせて 50 件まで。ほかの項目と合わせた全体のサイズにも上限がある
- Prefix List は指定できない。`aws ec2 get-managed-prefix-list-entries` で CIDR を取り出して書き、Prefix List を変えたら設定し直す
- 新しい AWS CLI が必要。v1 の 1.46.3 には `--network-configuration` がなかった
- `aws sso login` などのトークン発行も制限される。必要なら `ExcludeApplicationArns` で除外する
- ネットワーク制御に未対応の AWS マネージドアプリケーションは使えなくなる

制限できる場所はほかにもあり、守れる範囲が違います。

| 制限する場所 | 制限されるもの |
|---|---|
| IAM Identity Center のネットワーク制御 | サインイン、アクセスポータル、トークンの発行 |
| IdP の条件付きアクセスなど | IdP での認証。IAM Identity Center のセッションが残っている間は、IdP の判定を通らないことがある |
| 許可セットのポリシーや SCP (`aws:SourceIp`、`aws:SourceVpc`) | サインインしたあとの AWS の操作。発行済みの認証情報を使う CLI にも効く |

まずネットワーク制御を設定し、認証情報の漏えいにも備えるなら、許可セットのポリシーや SCP を組み合わせるのがよさそうです。

## 料金

Private Access 自体は無料で、VPC エンドポイント (PrivateLink) の料金がかかります。
東京では、エンドポイント 1 つにつき、アベイラビリティーゾーン (AZ) ごとに 0.014 ドル/時間です。データ処理は 0.01 ドル/GB です。

2 つの AZ に置き、月 730 時間で計算すると次のようになります。

| 項目 | 数 | 月額 |
|---|---|---|
| 必須のエンドポイント | 3 | 約 61 ドル |
| 使うサービスのエンドポイント | 10 (仮定) | 約 204 ドル |
| IAM Identity Center の追加分 | 4 | 約 82 ドル |
| us-east-1 の `console` と `signin` | 2 | 約 29 ドル |
| Route 53 Resolver のインバウンドエンドポイント | IP アドレス 2 つ | 約 183 ドル |

すべて足すと月に約 559 ドルです。ほかに、us-east-1 側のサービスのエンドポイント、データ処理、リージョン間の通信、Direct Connect や VPN の料金がかかります。
必須の 3 つよりも、**サービスごとのエンドポイントと DNS のほうが高くつきます**。
すでに閉域で運用していて、これらがそろっているなら、追加の費用は小さく済みます。

## どんなときに使うか

| 状況 | 選ぶもの |
|---|---|
| 閉域の環境でコンソールを使いたい | Private Access。必要なコンソールが対応表にあることが条件 |
| 社内から個人の AWS アカウントを使わせたくない | Private Access と、インターネット側の遮断 |
| 社外からコンソールにサインインさせたくない | サインインのポリシーで IP アドレスを制限する。IAM Identity Center なら、その[ネットワーク制御](#identity-center-network)を使う |
| VPC の中の社内アプリを使わせたい | 別の話。[Verified Access](/2026/12/aws-verified-access/) や VPN を検討する |

## まとめ

- Private Access は、コンソールの通信を VPC エンドポイントに通し、ポリシーで使えるアカウントを絞る仕組み
- 2026 年の更新で、インターネット接続なしでの利用と、IAM Identity Center との組み合わせができるようになった
- 導入前に確かめたいのは、**使うコンソールが対応しているか、IAM のために us-east-1 も用意できるか、IAM Identity Center の ID ソースが何か** の 3 つ
- ポリシーは、制限なしで接続を確認してから絞る。サインインのポリシーには、緊急用の除外を必ず入れておく

手軽に試すなら、公式の [CloudFormation テンプレート](https://docs.aws.amazon.com/awsconsolehelpdocs/latest/gsg/test-console-private-access-EC2.html)があります。
インターネットに出られない VPC に Windows の EC2 を立て、Fleet Manager でつないでブラウザからコンソールを開く構成です。

## 参考

- [AWS Management Console Private Access](https://docs.aws.amazon.com/awsconsolehelpdocs/latest/gsg/console-private-access.html)
- [VPC エンドポイントの設定](https://docs.aws.amazon.com/awsconsolehelpdocs/latest/gsg/required-endpoints-dns-configuration.html)
- [DNS の設定](https://docs.aws.amazon.com/awsconsolehelpdocs/latest/gsg/dns-configuration-console-signin.html)
- [エンドポイントのポリシー (Trusted identities)](https://docs.aws.amazon.com/awsconsolehelpdocs/latest/gsg/trusted-identities.html)
- [ネットワークの制限 (Expected networks)](https://docs.aws.amazon.com/awsconsolehelpdocs/latest/gsg/expected-networks.html)
- [AWS Sign-In のリソースベースポリシーと RCP](https://docs.aws.amazon.com/signin/latest/userguide/console-access-control.html)
- [AWS PrivateLink for IAM Identity Center](https://docs.aws.amazon.com/singlesignon/latest/userguide/vpc-interface-endpoints.html)
- [Extend your data perimeter to the AWS Management Console with Private Access (2026 年 8 月)](https://aws.amazon.com/blogs/security/extend-your-data-perimeter-to-the-aws-management-console-with-private-access/)
- [UpdateInstance (IAM Identity Center API Reference)](https://docs.aws.amazon.com/singlesignon/latest/APIReference/API_UpdateInstance.html)
- [AWS PrivateLink の料金](https://aws.amazon.com/privatelink/pricing/)
