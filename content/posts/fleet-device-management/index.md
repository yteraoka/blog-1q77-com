---
title: "Fleet で PC もスマートフォンもまとめて管理する。無料版と有償版の違い"
date: 2026-12-26T21:00:00+09:00
draft: false
tags: ["Fleet", "MDM", "osquery", "macOS", "Windows", "Linux"]
image: cover.png
author: "@yteraoka"
categories:
  - IT
description: |
  Fleet は、macOS、Windows、Linux、iOS、Android などの端末をまとめて管理できるオープンソースのデバイス管理ツール。
  何ができるのか、どう使い始めるのか、無料版と有償版 (Premium) で何が違うのかを、Docker Compose で動かして確かめながら整理した。
---

[Platform SSO の記事](/2026/12/platform-sso-shared-mac/)で、Jamf Pro 以外の MDM の候補として [Fleet](https://fleetdm.com/) を挙げました。
今回は Fleet について、できること、使い始める方法、無料版と有償版の違いを調べました。

先に結論です。

- Fleet は、**1 つの画面で macOS、Windows、Linux、ChromeOS、iOS / iPadOS、Android を管理できる** オープンソースのツール
- **無料版は台数の制限がなく、端末の状況を把握する用途なら十分に使える**。構成プロファイルの配布とスクリプトの実行もできる
- **会社の MDM として本格的に使うなら、有償の Premium がほぼ必要**。端末のグループ分け、アプリの配布、ディスク暗号化、OS 更新の強制、リモートロックは Premium の機能
- Premium は 1 台あたり月 7 ドル (年払い)。自分のサーバーで動かす場合も同じライセンスを使う

> 2026-12-26 時点の情報です。
> Fleet 5.0.1 の無料版を Docker Compose で起動し、Linux のコンテナ 2 台を登録して確認しました。
> **専用エージェントの fleetd、MDM の機能、Premium の機能は試していません。** これらは公式ドキュメントに基づいて書いています。

## Fleet とは

Fleet は、端末の情報を集めて、設定を配り、状態を確認するための管理サーバーです。
[osquery](https://osquery.io/) と [NanoMDM](https://github.com/micromdm/nanomdm) などのオープンソースを土台にしています。

- **osquery**: OS の情報を SQL で調べられるエージェント。インストール済みのソフト、起動中のプロセス、設定などを表として読める
- **NanoMDM**: Apple の MDM のプロトコルを扱うサーバー

macOS、Windows、Linux の端末には、osquery を含む **fleetd** という専用のエージェントを入れます。
iOS と iPadOS はエージェントを入れず、OS が備える MDM の仕組みで管理します。
Android は、Google の Android Enterprise につないで管理します。

[対応している OS](https://fleetdm.com/docs/get-started/faq#what-host-operating-systems-does-fleet-support) は次のとおりです。

| OS | バージョン |
|---|---|
| macOS | 15 以降 |
| iOS / iPadOS | 17 以降 |
| Windows | 10 21H2 以降の Pro と Enterprise、Server 2012 以降 |
| Linux | Ubuntu 20.04 以降、Debian 11 以降、RHEL 7 以降、Amazon Linux 2 以降など |
| ChromeOS | 112 以降 |
| Android | 14 以降 |

Linux をノート PC もサーバーも含めて管理できるのは、Apple 製品に特化した MDM にはない特徴です。

## できること

### 端末の一覧と、SQL での調査

登録した端末の OS、ディスクの空き、インストール済みのソフトなどを自動で集めます。

{{< figure src="hosts.png" alt="Fleet の Hosts 画面。dev-linux-01 と dev-linux-02 の 2 台について、OS のバージョン、ディスクの空き容量、オンライン状態が並んでいる" caption="登録した端末の一覧" >}}

一覧にない情報は、SQL で調べられます。
Fleet ではこれを **レポート** と呼びます。
その場で全端末に問い合わせることも、定期的に実行して結果をためることもできます。

たとえば、次の SQL で各端末の OS のバージョンがわかります。

```sql
SELECT name, version, codename FROM os_version;
```

「この脆弱性の影響を受けるファイルがある端末はどれか」のような急ぎの調査で役に立ちます。

### 状態のチェック (ポリシー)

**ポリシー** は、「はい」か「いいえ」で答えられるチェック項目です。
SQL の結果が 1 行以上あれば合格、なければ不合格になります。

```sql
SELECT 1 FROM os_version WHERE platform = 'ubuntu' AND major >= 24;
```

これを「Ubuntu 24.04 以降を使っている」という名前で登録すると、24.04 の端末が合格、22.04 の端末が不合格になりました。

{{< figure src="policies.png" alt="Fleet の Policies 画面。「Ubuntu 24.04 以降を使っている」というポリシーに、Pass が 1 台、Fail が 1 台と表示されている" caption="ポリシーの結果。合格と不合格の台数がわかる" >}}

SQL を自分で書かなくても、[用意されたテンプレート](https://fleetdm.com/queries)から選べます。
macOS と Windows 向けには、[CIS Benchmarks](https://fleetdm.com/guides/cis-benchmarks) に沿ったポリシーもあります。

不合格の端末が出たときは、Webhook などで通知できます。

### 脆弱性のあるソフトの検出

集めたソフトの一覧を公開されている脆弱性の情報と照らし合わせて、[CVE のあるソフトを検出します](https://fleetdm.com/guides/vulnerability-processing)。
アプリのほかに、ブラウザの拡張機能、VS Code の拡張機能、npm や Python のパッケージも対象です。

ただし、Linux は対応の度合いがディストリビューションによって違います。
Debian は、カーネル以外の deb パッケージが対象外です。

### 設定の配布 (MDM)

[構成プロファイルで OS の設定を強制できます](https://fleetdm.com/guides/custom-os-settings)。
macOS、iOS、iPadOS、Windows、Android に対応していて、Apple の宣言型デバイス管理 (DDM) も使えます。
Linux にはプロファイルの仕組みがないので、スクリプトで設定します。

### スクリプトの実行

macOS と Linux ではシェルスクリプトと Python、Windows では PowerShell を[リモートで実行できます](https://fleetdm.com/guides/scripts)。
安全のため、初期状態では無効です。
使うには、エージェントを作るときに `--enable-scripts` を付けます。
macOS の MDM を有効にした端末では、自動で有効になります。

### 設定を Git で管理する (GitOps)

ポリシーやプロファイルを [YAML ファイルに書いて Git で管理できます](https://fleetdm.com/docs/configuration/yaml-files)。
変更をプルリクエストでレビューし、CI から `fleetctl gitops` で反映します。
画面での操作だけに頼らないので、誰がいつ何を変えたかを追いやすくなります。

**YAML に書いていない設定は、初期値に戻る** ので注意してください。
特に Fleet 5 では、SMTP などの設定も対象になりました。
運用中の Fleet に後から GitOps を導入するときは、今の設定をすべて YAML に書き出してから始めます。

## 無料版と有償版の違い

[公式の比較表](https://fleetdm.com/pricing)から、選ぶときに影響の大きいものを抜き出しました。

| | Free | Premium |
|---|---|---|
| **料金** | 無料 | 1 台あたり月 7 ドル (年払い) |
| **台数の制限** | なし | 契約した台数 |
| **サーバー** | 自分で用意 | 自分で用意。[700 台を超える場合はクラウド版も選べる](https://fleetdm.com/docs/get-started/faq#can-you-host-fleet-for-me) |
| **サポート** | コミュニティ (Slack、GitHub) | メール、電話、ビデオ通話 |
| 端末の一覧、レポート、ポリシー | ○ | ○ |
| 脆弱性の検出 | ○ | ○ CVSS / EPSS のスコアや、悪用が確認された脆弱性 (CISA KEV) の情報も付く |
| 構成プロファイルの配布 | ○ 全端末に同じものを配る | ○ 端末のグループやラベルで配布先を選べる |
| スクリプトの実行 | ○ | ○ ポリシーに不合格の端末で自動実行もできる |
| GitOps、REST API、Webhook | ○ | ○ |
| 管理画面への SSO | ○ | ○ ユーザの自動作成もできる |
| 端末のグループ分け (fleets) | × | ○ |
| 自動登録 (Apple Business、Windows のゼロタッチ) | × | ○ |
| アプリの配布、利用者によるセルフインストール | × | ○ |
| ディスク暗号化の強制と復旧キーの預かり | × | ○ |
| OS 更新の強制 | × | ○ |
| リモートロック、ワイプ | × | ○ |
| Okta や Entra ID の条件付きアクセスとの連携 | × | ○ |
| 証明書の配布 (Wi-Fi、VPN 用) | × | ○ |

無料版で Premium の機能の画面を開くと、次のように表示されます。

{{< figure src="premium-required.png" alt="Fleet の Controls 画面の OS updates タブ。This feature is included in Fleet Premium と表示されている" caption="無料版で OS 更新の画面を開いたところ" >}}

API でも確かめました。
グループの作成、アプリの登録、ディスク暗号化、ロック、ワイプは、どれも `Requires Fleet Premium license` というエラーになりました。

### 無料版で特に困りそうなこと

**設定の配布先を選べません。**
無料版では、プロファイルは対応する OS の全端末に配られます。
「まず情報システム部門の 3 台で試してから全社に広げる」という進め方ができません。
検証用に Fleet のサーバーをもう 1 つ立てれば避けられますが、手間が増えます。

**自動登録ができません。**
Apple Business につなげないので、新しい Mac を開封して電源を入れるだけで管理下に置く、という運用ができません。
手動で登録した Mac では、利用者が自分で管理を外すこともできます。

**紛失した端末をロックも消去もできません。**
ノート PC を持ち出す会社では、これだけでも Premium を選ぶ理由になります。

**OS 更新の期限をプロファイルで代用することもできません。**
[自作の OS 更新用プロファイルも Premium の機能](https://fleetdm.com/guides/enforce-os-updates)です。

### ライセンスについて

ソースコードは無料版も Premium も公開されていますが、[ライセンスは分かれています](https://github.com/fleetdm/fleet/blob/main/LICENSE)。
大部分は MIT ライセンスで、`ee/` ディレクトリの中は商用ライセンスです。
「オープンソースだから Premium の機能も無料で使える」というわけではありません。

一方で、Fleet は[無料の機能を有償に移さないこと、台数や性能に人為的な制限を付けないことを約束しています](https://fleetdm.com/docs/get-started/faq#what-is-your-commitment-to-open-source-stewardship)。

## 使い始める

目的に合わせて、2 つの方法があります。

| | 手元で試す | サーバーに構築する |
|---|---|---|
| 方法 | `fleetctl preview` | Docker Compose など |
| 向いている用途 | 画面や機能を見る | 実際の端末を登録して使う |
| Premium の機能 | 30 日間の試用ライセンスで試せる | ライセンスキーを設定すると使える |

### 手元で試す

Docker を起動した状態で、コマンドラインツールの `fleetctl` を入れて実行します。
次は Node.js を使う場合です。

```bash
npm install -g fleetctl
```

```bash
fleetctl preview
```

<http://localhost:1337> で画面が開きます。
ログイン情報と、Premium の試用ライセンスの取得方法は [Try Fleet](https://fleetdm.com/try-fleet) のページにあります。

### Docker Compose で構築する

Fleet のサーバーには、MySQL、Redis、TLS 証明書が必要です。
[公式の Docker Compose の手順](https://fleetdm.com/guides/deploy-fleet-on-docker-compose)を使うと、まとめて用意できます。

まず、設定ファイルをダウンロードします。

```bash
mkdir fleet-deployment
cd fleet-deployment
curl -O https://raw.githubusercontent.com/fleetdm/fleet/refs/heads/main/docs/solutions/docker-compose/docker-compose.yml
curl -O https://raw.githubusercontent.com/fleetdm/fleet/refs/heads/main/docs/solutions/docker-compose/env.example
cp env.example .env
```

`.env` を開いて、次の 3 つを書き換えます。

- `MYSQL_ROOT_PASSWORD`: MySQL の root のパスワード
- `MYSQL_PASSWORD`: Fleet が使うパスワード
- `FLEET_SERVER_PRIVATE_KEY`: `openssl rand -base64 32` で作った値

`FLEET_SERVER_PRIVATE_KEY` は、MDM の機能を使うときに必要な鍵です。
後からなくさないように、安全な場所に控えておきます。

次に、試用のための自己署名証明書を作ります。

```bash
mkdir certs
openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
  -keyout certs/fleet.key \
  -out certs/fleet.crt \
  -subj "/CN=localhost" \
  -addext "subjectAltName=DNS:localhost"
```

**ここで、秘密鍵の所有者を変えておきます。**
公式の手順にはありませんが、私の環境ではこれをしないと Fleet が起動しませんでした。

```bash
sudo chown 100 certs/fleet.key
```

`openssl` は、秘密鍵を作った本人しか読めない権限で作ります。
一方、コンテナの中の Fleet は UID 100 のユーザで動くので、鍵を読めません。
そのまま起動すると、次のエラーを出して再起動を繰り返します。

```text
"msg":"terminated","err":"open /fleet/fleet.key: permission denied"
```

最後に起動します。

```bash
docker compose up -d
```

`docker compose ps` で `fleet` が `healthy` になったら、<https://localhost:1337> を開きます。
自己署名証明書なのでブラウザが警告を出しますが、試用なら進めて構いません。
画面に従って、管理者のアカウント、組織名、Fleet の URL を設定すれば完了です。

本番で使う場合は、次の点も変えておきます。

- **証明書**: 正式な証明書を使う。前段のリバースプロキシで TLS を終端するなら、`.env` で `FLEET_SERVER_TLS=false` にする
- **イメージのバージョン**: 配布されている設定は、常に最新版を取得する。`fleetdm/fleet:v5.0.1` のように固定し、リリースノートを読んでから上げる
- **バックアップ**: 端末やポリシーの情報は MySQL に入っている。定期的に保存する

公式には、[AWS、Google Cloud、Kubernetes、Render での構築手順](https://fleetdm.com/docs/deploy/deploy-fleet)もあります。

### 端末を登録する

**Hosts** の画面で **Add hosts** を選ぶと、OS ごとのエージェントを作るコマンドが表示されます。
macOS なら次のような内容です。

```bash
fleetctl package --type=pkg --enable-scripts --fleet-desktop \
  --fleet-url=https://fleet.example.com \
  --enroll-secret=<画面に表示された値>
```

できた pkg を端末にインストールすると、Fleet に登録されます。
Windows は `msi`、Linux は `deb` や `rpm` を作ります。
自己署名証明書を使っている場合は、`--fleet-certificate` で証明書を指定します。

`--fleet-desktop` を付けると、利用者のメニューバーに Fleet のアイコンが出ます。
自分の端末がどのポリシーに不合格なのかを、利用者が確認できます。

iOS、iPadOS、Android は、同じ画面に出る登録用のリンクを利用者に開いてもらいます。

### Apple 製品の MDM を有効にする

プロファイルを配るには、[Apple のプッシュ通知用の証明書](https://fleetdm.com/guides/apple-mdm-setup)が必要です。

1. **Settings > Integrations > MDM** で Apple の MDM の **Turn on** を選び、CSR をダウンロードする
2. [Apple Push Certificates Portal](https://identity.apple.com/pushcert/) に CSR をアップロードし、証明書をダウンロードする
3. 証明書を Fleet にアップロードする

**この証明書は、毎年、同じ Apple Account で更新する必要があります。**
期限が切れたり、別のアカウントで作り直したりすると、全端末で MDM を有効にし直すことになります。
個人のアカウントではなく、会社で管理するアカウントを使ってください。

[Windows](https://fleetdm.com/guides/windows-mdm-setup) と [Android](https://fleetdm.com/guides/android-mdm-setup) は、それぞれ別の設定が必要です。

## 知っておきたいこと

**古い記事とは用語が違います。**
以前の「チーム (teams)」は **fleets** に、「クエリ (queries)」は **レポート (reports)** に名前が変わりました。
2026 年 12 月に出た [Fleet 5](https://fleetdm.com/guides/upgrade-to-fleet-5) では、API やコマンドでも古い名前が使えなくなりました。
4.x の頃の記事の手順はそのままでは動かないことがあります。

**社外の端末を管理するには、サーバーをインターネットから届くようにする必要があります。**
すべてを公開する必要はありません。
[公開が必要なパス](https://fleetdm.com/guides/what-api-endpoints-to-expose-to-the-public-internet)だけを通し、管理画面は社内や VPN に限る方が安全です。

**管理者の権限は強力です。**
スクリプトを有効にすると、Fleet の管理者は全端末で管理者権限のコマンドを実行できます。
管理画面には SSO を設定し、管理者は最小限にします。

## どちらを選ぶか

| 状況 | おすすめ |
|---|---|
| まず端末の状況を把握したい | 無料版。既存の MDM と並べて使うこともできる |
| Linux の端末やサーバーの状態を確認したい | 無料版 |
| 少ない台数に、同じ設定だけを配りたい | 無料版で足りるか試す |
| 会社の PC を MDM で管理したい | Premium。自動登録、暗号化、OS 更新、ロックがそろう |
| サーバーを運用できる人がいない | ほかのクラウド型の MDM も検討する。Fleet のクラウド版は 700 台を超える場合だけ |

Premium の費用は、100 台なら年に 8,400 ドルです。
サーバーの費用と運用の手間も合わせて、ほかの MDM と比べるとよいでしょう。

## まとめ

- Fleet は、osquery と NanoMDM などを土台にしたオープンソースのデバイス管理ツール。主要な OS を 1 つの画面で管理できる
- 無料版は台数の制限がなく、端末の一覧、SQL での調査、ポリシー、脆弱性の検出、プロファイルの配布、スクリプトの実行が使える
- グループ分け、自動登録、アプリの配布、暗号化、OS 更新、ロックとワイプは Premium が必要
- 試すだけなら `fleetctl preview`、実際の端末を登録するなら Docker Compose が手軽。自己署名証明書を使うときは秘密鍵の権限に注意する
