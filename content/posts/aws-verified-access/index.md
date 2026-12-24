---
title: "AWS Verified Access でできること、まだできないこと"
date: 2026-12-12T09:00:00+09:00
draft: false
tags: ["AWS", "Verified Access", "Zero Trust", "VPN", "Security"]
image: cover.png
author: "@yteraoka"
categories:
  - IT
description: |
  VPN なしで社内アプリや DB に接続できる AWS Verified Access について、できること、できないこと、東京リージョンでの料金、
  AWS Client VPN との使い分けを、2026 年 12 月時点の公式ドキュメントと料金データをもとにまとめた。
---

VPN なしで社内のアプリケーションに接続できるという [AWS Verified Access](https://aws.amazon.com/verified-access/) について、何ができて、何がまだできないのかを調べました。

先に結論を書いておきます。

- VPC の中の Web アプリを、VPN なしで **ブラウザだけで** 使えるようにできる。誰が、どんな状態の端末から使えるかをアプリごとに決められる
- SSH、RDP、データベースなどの **TCP にも対応している**。ただし専用のクライアントが必要で、これは **Windows と macOS にしかない**
- UDP、IPv6 のアプリ、HTTP エンドポイントでの WebSocket には対応していない
- 料金は **アプリの数に比例する**。東京では Web アプリ 1 つにつき月に約 256 ドルで、小さなアプリをたくさん載せると高い
- 端末の状態によるアクセス制御は、2026 年 10 月に **AWS Client VPN でもできるようになった**。それだけが目的なら Verified Access を選ぶ必要はない

> 2026-12-24 時点の公式ドキュメント、API の定義、料金データを調べた結果です。実際の AWS 環境では動かしていません。

## Verified Access とは

利用者とアプリの間に入り、アクセスのたびに「この人が、この端末から使ってよいか」を判定する、マネージドの認証・認可の仕組みです。
Google Cloud の IAP や、別の記事で紹介した [Pomerium](/2026/12/pomerium-oss-introduction/) と同じ系統のサービスです。

新しいサービスという印象がありますが、一般提供の開始は 2023 年 4 月です。
当初は HTTP と HTTPS だけで、2025 年 2 月に TCP にも対応しました。
ユーザーガイドの[更新履歴](https://docs.aws.amazon.com/verified-access/latest/ug/doc-history.html)を見る限り、その後に大きな機能追加はありません。

{{< figure src="architecture.svg" alt="Verified Access の構成図。Web アプリの利用者はブラウザから HTTPS で、SSH や DB の利用者は Connectivity Client を通して、Verified Access に接続する。Verified Access は、IdP から受け取った利用者の情報と、CrowdStrike、Jamf、JumpCloud から受け取った端末の情報を、Cedar で書いたポリシーと照合する。許可した通信だけを、VPC の中の内部 ALB や NLB、ネットワークインターフェイス、RDS、CIDR で指定した範囲に送る。結果は S3、CloudWatch Logs、Firehose に記録する。" >}}

登場する部品は次のとおりです。

| 部品 | 役割 |
|---|---|
| Trust provider | 利用者や端末の情報の提供元。IdP や端末管理サービス |
| Instance | 全体をまとめる単位。Trust provider、ログ、AWS WAF を結び付ける |
| Group | 同じ条件で守るアプリのまとまり。共通のポリシーを設定する |
| Endpoint | 接続先のアプリ。個別のポリシーも設定できる |

## できること

### Web アプリを VPN なしで公開する

利用者は、ブラウザでアプリの URL を開いて IdP にログインするだけです。
端末の状態を条件にしなければ、端末には何も入れる必要がありません。
アプリの前にあるロードバランサーは内部向けのままでよく、インターネットに直接公開せずに済みます。

AWS WAF も結び付けられます。
また、ログインした人の情報を、署名付きの JWT で `x-amzn-ava-user-context` ヘッダーに入れてアプリに渡します。
アプリ側で署名を検証すれば、ログイン処理を作らずに利用者を識別できます。

### SSH や DB に踏み台なしで接続する

接続先は 4 種類あり、Web アプリに使えるのは上の 2 つだけです。

| 接続先 | HTTP / HTTPS | TCP | 用途の例 |
|---|---|---|---|
| ロードバランサー | ○ | ○ | Web アプリ、NLB の後ろの TCP サービス |
| ネットワークインターフェイス | ○ | ○ | 1 台の EC2 インスタンス |
| RDS | × | ○ | RDS、Aurora、RDS Proxy |
| CIDR | × | ○ | サブネット内の EC2 インスタンスへの SSH |

TCP の場合は、端末に Connectivity Client を入れ、管理者が配った設定ファイルを置きます。
クライアントでログインすると、あとは `ssh` や `psql`、DBeaver など、いつものツールで接続できます。
このクライアントは暗号化されたトンネルを張るもので、更新履歴や API の定義を見ると OpenVPN を利用しています。
**「VPN 不要」といっても、TCP の場合は端末にクライアントを入れる点で VPN と変わりません。**

### 利用者と端末の状態で許可する

利用者の認証には、IAM Identity Center か OpenID Connect (OIDC) 対応の IdP を使えます。
端末の情報は CrowdStrike、Jamf、JumpCloud から受け取れます。

条件は [Cedar](https://docs.cedarpolicy.com/) という言語で書きます。
たとえば「特定のグループに所属し、メールアドレスが確認済みで、Jamf がリスクが低いと判定した端末」に限るなら、次のようになります。
`idc` と `jamf` は、Trust provider に自分で付ける名前です。

```
permit(principal, action, resource)
when {
  context.idc.groups has "c242c5b0-6081-1845-6fa8-6e0d9513c107" &&
  context.idc.user.email.verified == true &&
  context has "jamf" &&
  ["LOW", "SECURE"].contains(context.jamf.risk)
};
```

このポリシーは、手元の Cedar の評価エンジン ([cedarpy](https://pypi.org/project/cedarpy/)) で、条件を満たすときだけ許可されることを確かめました。

HTTP の場合は、メソッドやパスも条件にできます。
判定はログイン時の 1 回だけではありません。HTTP ではリクエストごとに判定し、TCP では接続中も監視して、条件を満たさなくなると切断します。

ポリシーについて、知っておきたい動きが 2 つあります。

- **ポリシーがなければすべて拒否される**: コンソールでは省略できるが、Group にも Endpoint にも設定しないと誰も接続できない
- **両方に設定すると、両方で許可が必要**: Endpoint のポリシーで Group の制限を緩めることはできない

### 複数の AWS アカウントで使う

Group は AWS RAM でほかのアカウントに共有できます。
セキュリティ担当のアカウントで IdP とポリシーを管理し、各チームは自分のアカウントでアプリを登録する、という分担ができます。

### アクセスを記録する

許可も拒否も、S3、CloudWatch Logs、Firehose に記録できます。
形式は OCSF という標準的なスキーマなので、SIEM にも取り込みやすくなっています。
判定に使った利用者や端末の情報もログに含められます。

## まだできないこと

### 通信の種類

| やりたいこと | 状況 |
|---|---|
| UDP を通す | できない。選べるのは HTTP、HTTPS、TCP だけ |
| IPv6 のアプリにつなぐ | ロードバランサーとネットワークインターフェイスは IPv4 だけ |
| WebSocket を使う | HTTP エンドポイントではできない。長く続く HTTPS 接続は TCP でのみ対応 |
| 応答に 60 秒を超える HTTP リクエスト | 504 エラーになる |

見落としやすいのは WebSocket です。
ターミナルやノートブックをブラウザで使うツールなど、画面をリアルタイムに更新する Web アプリは WebSocket を使っていることがよくあります。
TCP エンドポイントにすれば通せますが、利用者全員に Connectivity Client が必要になり、「ブラウザだけ」という利点がなくなります。

60 秒の制限も、重い集計や大きなレポートを作る社内ツールでは問題になりそうです。
引き上げる方法は見つかりませんでした。

### 端末

| やりたいこと | 状況 |
|---|---|
| Linux から SSH や DB に接続する | できない。Connectivity Client は Windows (x64) と macOS だけ |
| スマートフォンから TCP で接続する | できない。クライアントがない |
| Safari で端末の状態を確認する | できない。Web アプリで確認するにはブラウザの拡張機能が必要で、対応は Chrome と Firefox だけ |
| Microsoft Intune の情報を使う | 標準では対応していない。端末の情報源は CrowdStrike、Jamf、JumpCloud の 3 つ |
| ほかの VPN と同時に使う | Connectivity Client の利用時は、ほかの VPN を切断するよう案内されている |

開発者が Linux のデスクトップを使っている組織では、TCP の機能は全員には行き渡りません。

### 認証

- **SAML の IdP には直接つなげない**: OIDC でつなぐか、IAM Identity Center を間に挟む
- **1 つの Instance に IdP は 1 つだけ**: 社員と取引先で IdP を分けるなら、Instance も分ける
- **IAM Identity Center は組織インスタンスに限る**: アカウント単位のインスタンスは使えない。Verified Access の Trust provider と同じリージョンで有効になっている必要もある
- **スクリプトや CI からの利用には向かない**: HTTP エンドポイントはログイン後の Cookie で利用者を確認し、なければ 302 を返す。サービスアカウントのような仕組みは、ドキュメントでは見つからなかった

### 接続先と地域

- **インターネットへの出口にはならない**: 守れるのは VPC の中にある接続先だけ。社員の Web 閲覧や SaaS の利用は制御できない
- **オンプレミスを直接は指定できない**: 接続先の種類にない。オンプレミスへの接続が主な用途なら、公式に対応している Client VPN が素直
- **大阪リージョンでは使えない**: 2026 年 12 月の料金データに項目がない。東京では HTTP も TCP も使える
- **Aurora の書き込み用と読み取り用は別の Endpoint になる**: 両方に接続するなら料金も 2 つ分

### アプリの中の権限までは守れない

Verified Access が判断するのは、接続を許すかどうかまでです。
SSH の鍵や DB のユーザーとパスワードは、これまでどおり必要です。
ログに残るのもアクセスの可否なので、「どんな SQL やコマンドを実行したか」は、DB やサーバーの側で記録する必要があります。

## 料金

東京リージョンの料金は次のとおりです。月額は 730 時間で計算しました。

| 項目 | 単価 | 1 つあたりの月額 |
|---|---|---|
| HTTP / HTTPS のアプリ | 0.35 ドル/時間 | 約 256 ドル |
| HTTP / HTTPS のデータ処理 | 0.02 ドル/GB | |
| TCP の Endpoint | 0.26 ドル/時間 | 約 190 ドル |
| TCP の接続 | 0.001 ドル/時間 | Endpoint 1 つにつき、同じ時間帯の 100 接続までは無料 |

HTTP のアプリは、合計が月 148,800 時間 (約 200 アプリ分) を超えると、超えた分が 0.26 ドル/時間に下がります。
このほかに通常のデータ転送料金がかかります。

使っていない時間も、Endpoint がある限り課金されます。
開発環境、ステージング環境、本番環境でそれぞれ用意すると、1 つのアプリでも月に約 770 ドルです。

### Client VPN と比べる

AWS Client VPN の東京での料金は、関連付けたサブネット 1 つにつき 0.15 ドル/時間と、接続 1 つにつき 0.05 ドル/時間です。
**Verified Access はアプリの数で、Client VPN は使う人と時間で** 料金が決まります。

20 人が 1 日 8 時間、月に 20 日使う場合を比べてみます。データ処理、データ転送、パブリック IPv4 アドレスの料金は除いています。

| 構成 | 月額 |
|---|---|
| Verified Access: TCP の CIDR Endpoint 1 つ | 約 190 ドル |
| Client VPN: サブネット 1 つ | 約 270 ドル |
| Client VPN: サブネット 2 つ | 約 379 ドル |
| Verified Access: Web アプリ 3 つ | 約 767 ドル |
| Verified Access: Web アプリ 10 個 | 約 2,555 ドル |

Web アプリを 1 つずつ載せていくと、Client VPN よりもかなり高くなります。
一方、TCP で接続先を 1 つの CIDR Endpoint にまとめられるなら、Verified Access のほうが安くなることもあります。
この場合も、接続先の IP アドレスとポート番号がポリシーの判定に渡されるので、範囲内をすべて同じ条件にする必要はありません。

## Client VPN との使い分け

以前は「端末の状態を見て許可を決められる」ことが、Client VPN にはない大きな利点でした。
ところが 2026 年 10 月に、[Client VPN も端末の状態の確認に対応しました](https://aws.amazon.com/about-aws/whats-new/2026/10/aws-client-vpn-device-posture/)。
使える情報源は同じ CrowdStrike、Jamf、JumpCloud で、ポリシーを Cedar で書く点も同じです。追加料金はかかりません。

| | Verified Access | Client VPN |
|---|---|---|
| 許可の単位 | アプリ | ネットワーク |
| Web アプリの利用 | ブラウザだけ | クライアントが必要 |
| 端末の状態の確認 | できる | できる (接続時と 5 分ごと) |
| Linux の端末 | Web アプリのみ | AWS のクライアントは Ubuntu に対応 |
| UDP | × | ○ |
| IPv6 | × (上記の制限) | ○ |
| オンプレミスへの接続 | 直接は指定できない | ○ |
| SAML の IdP | IAM Identity Center 経由 | ○ |
| 料金が増える要因 | アプリの数 | 人数と時間、サブネットの数 |

Client VPN は接続先をネットワークの範囲で許可するので、アプリ単位で細かく絞るなら Verified Access のほうが向いています。

## どんなときに選ぶか

| 状況 | 選ぶもの |
|---|---|
| 取引先など、クライアントを入れてもらえない相手に少数の Web アプリを使わせたい | Verified Access |
| 利用者が多く、守りたい Web アプリは数個 | Verified Access |
| Windows と macOS だけの環境で、多くの人が日常的に DB や EC2 に接続する | Verified Access の TCP。CIDR Endpoint にまとめられるかを確認する |
| 小さな社内ツールがたくさんある | Client VPN か、Pomerium などを自分で運用する |
| Linux の端末、UDP、オンプレミスへの接続がある | Client VPN |
| 少人数がときどき EC2 に SSH するだけ | [Session Manager](/2020/04/ssh-connection-through-session-manager/) |

VPN をすべて置き換えるものというより、**重要な Web アプリを、アプリごとの条件で守るもの** と考えるのがよさそうです。

## まとめ

- Verified Access は、利用者と端末の状態をもとに、アプリごとに接続の可否を決めるサービス。Web アプリならブラウザだけで使える
- TCP にも対応したが、Linux 用のクライアントがなく、UDP も通せないので、VPN を完全には置き換えられない
- 導入前に確かめたいのは、**アプリが WebSocket を使っていないか、利用者の OS、アプリの数** の 3 つ
- 端末の状態を確認したいだけなら、今は Client VPN でもできる

## 参考

- [AWS Verified Access User Guide](https://docs.aws.amazon.com/verified-access/latest/ug/what-is-verified-access.html)
- [Load balancer endpoint の要件 (IPv4、WebSocket)](https://docs.aws.amazon.com/verified-access/latest/ug/create-load-balancer-endpoint.html)
- [Quotas (タイムアウトなど)](https://docs.aws.amazon.com/verified-access/latest/ug/verified-access-quotas.html)
- [Connectivity Client (対応 OS、更新履歴)](https://docs.aws.amazon.com/verified-access/latest/ug/connectivity-client.html)
- [利用者の Trust provider](https://docs.aws.amazon.com/verified-access/latest/ug/user-trust.html)
- [端末の Trust provider とブラウザの拡張機能](https://docs.aws.amazon.com/verified-access/latest/ug/trust-data-third-party-trust.html)
- [AWS Verified Access の料金](https://aws.amazon.com/verified-access/pricing/)
- [TCP 対応の一般提供開始の解説](https://aws.amazon.com/blogs/networking-and-content-delivery/aws-verified-access-support-for-non-http-resources-is-now-generally-available/)
- [What is AWS Client VPN?](https://docs.aws.amazon.com/vpn/latest/clientvpn-admin/what-is.html)
- [AWS Client VPN の料金](https://aws.amazon.com/vpn/pricing/)
