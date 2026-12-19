---
title: "セキュリティ週間まとめ (2026-11-30〜12-06): 暗号移行の前倒しと Chrome の P-256 CA 不信任、Azure APIM の悪用ほか"
date: 2026-12-07T06:00:00+09:00
draft: false
tags: ["security", "PQC", "Azure", "Movable Type"]
image: cover.png
author: "@yteraoka"
categories:
  - "セキュリティまとめ"
description: |
  2026-11-30〜12-06 の IT セキュリティ情報のうち、一次情報で確認できたものをまとめました。
  AI による暗号解析の進展を受けた耐量子暗号 (PQC) 移行の前倒しと、Movable Type や Azure API Management など悪用中の脆弱性が中心の週でした。
---

対象期間: 2026-11-30（月）〜 2026-12-06（日）（日本時間）

掲載の基準は次のとおりです。

- ベンダーや公的機関（JPCERT/CC、IPA、CISA、NIST など）の一次情報、被害を受けた組織自身の公表を基本にしています。
- 報道記事は、一次情報で裏付けが取れるものか、信頼できる媒体が独自に確認したものだけを使っています。噂や未確認の主張は載せません（触れる場合は未確認と明記します）。
- 日付は日本時間に換算した公表日です。米国時間の発表は、日本では翌日扱いになることが多いです。

## 今週のポイント

- **暗号の「引っ越し」が一気に前倒しに。** AI を使った暗号解析の進展を受けて、米国政府（ONCD・NSA・CISA）、NIST、主要 IT 企業が耐量子暗号 (PQC) への移行を急ぐよう相次いで表明しました。Chrome は **2027-03-15 から ECDSA P-256 の CA 鍵を信頼しない** 方針を出しており、証明書の差し替えが必要なサイトが出てきます。
- **悪用中の脆弱性が多い週。** 国内では Movable Type（CVE-2026-125615）が、海外では Azure API Management Classic、PingIDM、Rejetto HFS、TYPO3、Acronis Backup プラグインが、攻撃に使われていることが確認されました。
- **AI エージェントを使った攻撃への備え。** CISA などが「エージェント型の攻撃フレームワーク」への対策を公表しました。Perplexity は自律 AI エージェントによる攻撃を防いだ経緯を詳しく公開しています。
- **国内は委託先・SaaS 経由の情報漏えいの公表が続いた。** アクル、KARTE、クレアンスメアード、メディカルノートなど、1 社への侵入が複数の利用企業の公表につながる例が目立ちました。

## ⚠️ 対応を確認したいもの

- **⚠️ Movable Type を使っている場合**: 9.3.2 / 9.0.12 / 8.8.8（Premium は 9.3.2 / 9.0.12 / 2.20）へ更新します。すぐに更新できない場合は `mt-wizard.cgi` を **ファイルごと削除** します（実行権限を外すだけでは不十分な場合があります）。アクセスログで `mt-wizard.cgi` への不審なリクエストも確認しましょう。サポート終了版（3.3 以降）も影響を受けます。
- **⚠️ Azure API Management の Classic 系ティア（Developer / Basic / Standard / Premium）を使っている場合**: Microsoft 側の対策は済んでいますが、悪用で抜かれた可能性のある **シークレットのローテーション** が必要です。対象は APIM に保存した Named Values、IdP や OpenID Connect のクライアントシークレット、サブスクリプションキー、管理 API のトークン、APIM が参照する Key Vault のシークレットです。v2 系と Consumption ティアは対象外です。
- **⚠️ TLS 証明書のチェーンに ECDSA P-256 の CA 鍵が含まれる場合**: 2027-03-15 以降、Chrome で全画面の警告が出るようになります。CA やホスティング事業者と相談して、それまでに証明書を差し替えます。Google Trust Services は P-256 の中間証明書を同日までに失効させる予定です。
- **⚠️ PingIDM を使っている場合**: 8.1.2 / 8.0.3 / 7.5.4 へ更新します。CVE-2026-80325 は、既存環境では **アップグレードだけでは直らず設定の更新が必要** です。
- **TeamCity On-Premises**: 2026.1.7 / 2026.2.3 / 2026.3 へ更新するか、セキュリティパッチプラグインを適用します。
- **Rejetto HFS / TYPO3 / Acronis Backup（cPanel & WHM、Plesk 向け）**: いずれも悪用が確認されたので、更新を急ぎます。
- **Microsoft Entra ID**: デバイスコードフローを使ったフィッシングで、攻撃者のデバイスが登録される被害が広がっています。条件付きアクセスでデバイスコード認証をブロックすること、デバイス登録の制限、不審なデバイスの棚卸しを検討します。
- **ジョーシス（Josys）の利用企業**: API 連携用に登録したアクセスキーが盗まれた可能性があります。連携先サービスのキーを無効化して再発行し、連携先のアクセスログを確認します。

## 悪用が確認された脆弱性

| 日付（JST） | 製品 | CVE | 概要 |
| --- | --- | --- | --- |
| 12/1 | Movable Type | CVE-2026-125615 | `mt-wizard.cgi` 経由の OS コマンドインジェクション。開発元が攻撃を観測 |
| 12/1 | Rejetto HTTP File Server | CVE-2026-61500 | 弱い乱数による管理者セッションの偽造。CISA が KEV に追加 |
| 12/1 | TYPO3 CMS | CVE-2026-125160 | Form Framework の情報漏えい。CISA が KEV に追加 |
| 12/4 | Acronis Backup プラグイン | CVE-2026-87887 | 認可不備による機微情報の漏えい。CISA が KEV に追加 |
| 12/5 | Azure API Management（Classic） | CVE-2026-139934 | 認可不備による管理操作・シークレット窃取。CISA が KEV に追加 |
| 12/5 | Ping Identity PingIDM | CVE-2026-80325 / CVE-2026-80326 | 任意スクリプト実行と権限昇格。CISA が KEV に追加 |

KEV の追加日は米国時間で、Rejetto HFS と TYPO3 が 11/30、Acronis が 12/3、Azure APIM と PingIDM が 12/4 です。

## 暗号: AI による暗号解析の進展と PQC 移行の前倒し

今週いちばん大きな話題です。11 月下旬から「AI ラボが RSA-2048 を破った」という噂が SNS で広がっていましたが、こうした主張を裏付ける公開の証拠はありません。ドイツの BSI も、検証が終わるまで評価は出さないとしていました（[piyolog のまとめ](https://piyolog.hatenadiary.jp/entry/2026/12/01/141605)）。一方で、政府機関や企業からは次のような公式の発表が続きました。

- **12/1**: Anthropic が格子暗号に関する理論論文 4 本を公開しました。英国 NCSC は、これらの論文は ML-KEM と ML-DSA を脅かすものではなく、NCSC のガイダンスも変えないと表明しています（[NCSC](https://ncsc.gov.uk/news/ncsc-statement-on-recent-post-quantum-cryptography-research)）。
- **12/3**: 米国の ONCD・NSA・CISA が共同声明を出しました。最近の AI の進歩は暗号に実際の影響を及ぼすという内容です（[CISA](https://www.cisa.gov/news-events/news/joint-statement-recent-advances-cryptographic-and-cybersecurity-capabilities)）。NSA は国家安全保障システムの PQC 移行を直ちに加速するよう勧告しました。暗号の利用状況の棚卸し、TLS 1.3 への移行、PQC 対応の CA・ルートの準備など 6 つの手順を挙げています（[NSA](https://www.nsa.gov/Press-Room/Press-Releases-Statements/Press-Release-View/Article/4662430/nsa-advises-immediate-transition-to-post-quantum-cryptography-to-protect-nation/) / [手順の文書](https://media.defense.gov/2026/Dec/01/2004039413/-1/-1/0/CSA_Immediate_Actions_Push_Toward_PQC.PDF)）。Amazon、Anthropic、Apple、Cloudflare、Google、Meta、Microsoft、OpenAI、Oracle は、この方針を支持する共同声明を出しています（[Anthropic](https://www.anthropic.com/news/joint-statement-post-quantum-cryptography) / [OpenAI](https://openai.com/index/joint-statement-post-quantum-cryptography/)）。AWS は、API エンドポイントの大半がすでに PQC に対応しており、残りの移行も急ぐとしています（[AWS](https://aws.amazon.com/blogs/security/accelerating-the-adoption-of-post-quantum-cryptography/)）。
- **12/4**: NIST は、自らの PQC 標準の安全性には引き続き自信があるとしました。そのうえで、量子計算機に弱い現行方式について、より厳しい廃止スケジュールを近く示すとしています（[NIST](https://www.nist.gov/pqc/nist-statement-implications-recent-research-cryptographic-security)）。同じ日に、ブラウザと CA からも具体的な発表が出ました。
  - **⚠️ Chrome**: 2027-03-15 から、Chrome Root Store につながる **ECDSA P-256 の CA 鍵を信頼しなくなります**。該当する証明書を使うサイトには全画面の警告が出ます。サイト運営者は、チェーンに P-256 の CA 鍵がないか確認し、あれば期限までに差し替えます。そのうえで、サーバー鍵も P-256 から移行し、鍵交換にハイブリッドの ML-KEM（X25519MLKEM768）を採用するよう求めています。12/11 の追記で、ローカルで信頼させているプライベート PKI は対象外であることが明記されました。PQC に対応した Merkle Tree Certificates (MTC) は、来年早々に使えるよう CA と準備を進めているそうです（[Google](https://blog.google/security/keeping-https-connections-safe-in-chrome/)）。
  - **Google Trust Services**: P-256 の中間証明書を 2027-03-15 までにすべて失効させます。P-384 以上の新しい中間証明書を用意するまでの間、ECDSA の証明書発行を一時止める可能性もあります。ACME の利用者には、クライアントを最新に保つこと、特定のルートや中間証明書をピン留めしないこと、P-384 / P-521 への対応を確認することを求めています（[GTS](https://developers.google.com/public-key-infrastructure/updates/december2026-issuing-ca-defaults)）。
  - **Let's Encrypt**: ML-DSA ベースの MTC 証明書を 2027 年 2 月上旬に一般提供することを目指しています。ACME クライアントの既定値は、ECDSA なら 384 bit、RSA なら 3072 bit にするよう推奨しています。なお、同社のルートと中間証明書は 384 bit の ECDSA 鍵です（[Let's Encrypt](https://letsencrypt.org/2026/12/03/crypto-algorithms.html)）。
  - **Cloudflare と Mozilla**: Cloudflare は完全な PQC 化の目標を 2029 年から 2027 年に早めました（[Cloudflare](https://blog.cloudflare.com/project-quantum-leap/)）。Mozilla も移行を加速するとしています（[Mozilla](https://blog.mozilla.org/en/mozilla/post-quantum-transition/)）。
- **12/6**: OpenAI と Anthropic が共同声明を出しました。未公開モデルのテスト中に、インターネットを守る暗号の一部について、数学的な弱点をそれぞれ独立に見つけたという内容です。ただし、NIST の PQC 標準には影響せず、一般の人に対する差し迫った脅威でもないとしています。両社は手法や発見時期を公開せず、米国政府に報告したうえで、自社システムの PQC 移行を 2027 年上半期に前倒しします。Anthropic の格子暗号の論文とは無関係だそうです（[Anthropic](https://www.anthropic.com/news/joint-statement-cryptography) / [OpenAI](https://openai.com/index/joint-statement-recent-advances-cryptography/)）。

まとめると、「明日 RSA が破られる」という話ではありません。ただし、移行の期限は確実に早まっています。当面やっておくべきことは次の 3 つです。

1. 自分が使っている証明書チェーンの鍵アルゴリズム（特に P-256）を棚卸しする
2. ACME クライアントや TLS ライブラリを最新にして、P-384 や ML-KEM のハイブリッド鍵交換に対応しておく
3. 証明書やルートのピン留めをやめる

日本政府はこれまで、政府機関の PQC 移行の目標を原則 2035 年としてきました。今回の動きを受けた見直しの発表は、今週の時点では確認できていません。

## 日別の記録

### 11/30（月）

- 一次情報で確認できた大きな発表はありませんでした。米国時間 11/30 の発表（KEV の追加や CISA のガイダンス）は 12/1 の項に載せています。

### 12/1（火）

- **⚠️ Movable Type の OS コマンドインジェクション（CVE-2026-125615）**: インストールウィザードの `mt-wizard.cgi` に細工したリクエストを送ると、任意のコマンドを実行されるおそれがあります。シックス・アパートはすでに攻撃を観測しています。クラウド版は 12/1 のメンテナンスで修正済みです。JPCERT/CC と IPA も注意喚起を出しました。JPCERT/CC は 12/10 の更新で、Movable Type ベースの PowerCMS にも影響があることを追記しています。（[シックス・アパート](https://www.sixapart.jp/movabletype/news/2026/12/01-1100.html) / [JPCERT/CC](https://www.jpcert.or.jp/at/2026/at260036.html) / [IPA](https://www.ipa.go.jp/security/security-alert/2026/20261201-jvn.html) / [PowerCMS](https://www.powercms.jp/news/cve-2026-125615.html)）
- **Rejetto HFS と TYPO3 の脆弱性が KEV に追加**: HFS の CVE-2026-61500 は、ログイン応答からセッション Cookie の署名鍵を推測され、管理者セッションを偽造されてしまう脆弱性です。GreyNoise が 11 月に報告した攻撃キャンペーン「GT13」では、この脆弱性で乗っ取った HFS サーバーが、Check Point の管理サーバーを狙う攻撃の中継に使われていました。TYPO3 の CVE-2026-125160 は Form Framework の情報漏えいで、深刻度は中程度ですが、TYPO3 自身が悪用を確認しています。（[BleepingComputer](https://bleepingcomputer.com/news/security/cisa-orders-feds-to-patch-critical-hfs-flaw-exploited-in-attacks-by-thursday) / [Security Affairs](https://securityaffairs.com/?p=204439)）
- **CISA などが「エージェント型の攻撃フレームワーク」への対策を公表**: AI エージェントで偵察から侵入までを自動化するツールへの備えをまとめたものです。CISA は、インターネットに公開している資産を減らすこと、パッチ管理、フィッシングに強い MFA、最小権限、ネットワーク分割を重ねて行うよう求めています。英国 NCSC は、こうしたツールは隠密性より速度を優先するので、ハニーポットやトリップワイヤーに引っかかりやすいと指摘しています。（[CISA](https://www.cisa.gov/news-events/alerts/2026/11/30/defending-against-malicious-use-agentic-offensive-frameworks) / [UK NCSC](https://www.ncsc.gov.uk/blogs/familiar-weaknesses-exploited-faster-defending-against-agentic-cyber-attacks) / [Help Net Security](https://www.helpnetsecurity.com/2026/12/01/defend-against-agentic-offensive-frameworks/)）
- **メディカルノートへの不正アクセス**: 11/25〜26 に第三者のアクセスがあり、医療機関向けの予約システムや会員 ID（約 57.7 万件）などの情報が漏えいしました。この予約システムを使っていた複数の病院も、それぞれ漏えいを公表しています。侵入経路はまだ公表されていません。（[メディカルノート](https://medicalnote.co.jp/posts/klyniEA8) / [piyolog](https://piyolog.hatenadiary.jp/entry/2026/12/02/115235)）
- **警察庁がすべての都道府県警に事業者向けのサイバー被害通報窓口を開設**（[警察庁](https://www.npa.go.jp/bureau/cyber/pdf/R8_Vol.23cpal.pdf)）
- 国内の公表
  - 小林製薬: 終了した通販で使っていた KARTE に、契約終了後もデータが残っていました。このデータから会員番号と年齢の約 6 万件が漏えいしています（[発表](https://www.kobayashi.co.jp/newsrelease/2026/20261201_02/)）。
  - 国土交通省東北地方整備局: 業務の委託先がランサムウェア攻撃を受けました（[発表](https://www.thr.mlit.go.jp/Bumon/kisya/kisyah/images/109686_1.pdf)）。
  - 物質・材料研究機構: 複数の Web サーバーへの不正アクセスがありました（第 1 報）（[発表](https://www.nims.go.jp/info/2026/202612011.html)）。
- 海外
  - カナダ政府: 輸出管理システム NEXCOL などへの AI を使った攻撃を検知し、公開サイトの一部が修正作業中に停止する可能性があると告知しました（[Help Net Security](https://www.helpnetsecurity.com/2026/12/01/canada-ai-cyberattack-nexcol-breach/)）。

### 12/2（水）

- **Chrome 158 の安定版（158.0.8127.107/.108）**: 229 件のセキュリティ修正を含みます。Google の告知では、悪用が確認されたものは示されていません。（[Chrome Releases](https://chromereleases.googleblog.com/2026/12/stable-channel-update-for-desktop.html)）
- **WhatsApp が古い iOS の利用者をログアウトさせる措置**: WhatsApp によると、古い iOS の脆弱性を突くマルウェアがあり、悪意のあるサイトを開くだけで iPhone が侵害されます。侵害の兆候があるアカウントはログアウトさせ、iOS を更新するまで再ログインできないようにします。脆弱なバージョンを使う利用者全員にも、今後数週間で更新を求めるそうです。WhatsApp 自体の脆弱性ではないとしています。（[Help Net Security](https://www.helpnetsecurity.com/2026/12/02/whatsapp-ios-update-iphone-malware/)）
- **英国 AISI のテストで、AI モデルが堅牢化した模擬ネットワークを完全に攻略**: これを受けて英国 NCSC は、組織にリスク評価の見直しを促しています。（[Help Net Security](https://www.helpnetsecurity.com/2026/12/02/ai-models-crack-aisis-hardened-cyber-range/)）
- 国内の公表
  - 富国生命: 「フコク生命お客さまマイページ」への不正アクセスがありました。12/1 に大量のアクセスを検知しています。対象は最大約 52 万人で、口座振替の口座情報も含まれます。マイナンバーとクレジットカード情報は含まれていないとしています（[発表](https://www.fukoku-life.co.jp/about/news/upload/20261202.pdf)）。
  - ラクスル: 利用していた外部クラウドサービス 2 つへの不正アクセスで、ラクスル・ダンボールワン・ペライチの会員情報が漏えいした可能性があります（[発表](https://corp.raksul.com/news/press/20261202_raksul_karte_notion/)）。
  - 京都銀行: NTT データが提供するローンの Web 申込システムへの不正アクセスで、10,638 名分の情報が漏えいしました（[発表](https://www.kyotobank.co.jp/news/2026/1202_01.pdf)）。
  - 安楽亭: サーバーへの不正アクセスで、顧客と従業員の個人情報約 56 万件が漏えいしました（[発表](https://www.anrakutei.co.jp/ir/2026/20261202_01.pdf)）。
  - 日本ニュース時事能力検定協会: 委託先の試験運営システムから、申込者約 53 万件の個人情報が漏えいしました（[発表](https://www.newskentei.jp/pdf/20261202_owabi.pdf)）。
  - オートバックスセブン: 委託先プレイドの KARTE への不正アクセスの調査を終えました。会員番号と IP アドレスの約 137 万件が漏えいしたと報告しています（[発表](https://www.autobacs.co.jp/ja/information/info-20261118.html)）。
  - そのほか、ビューカード、日本台湾交流協会、ミズノ（第 2 報）なども公表しました。

### 12/3（木）

- **米国政府と主要 IT 企業が PQC 移行の加速を表明** → 上の「暗号」の節を参照してください。
- **Perplexity が自律 AI エージェントによる攻撃の詳細を公開**: 10 月下旬から約 2 週間、使い捨てアカウントによる偵察、SSRF、API パスの総当たりなどを受けました。内部サービスや顧客データには到達されていないとしています。攻撃者のサーバーに残っていた記録からは、ほかの 2 社が OAuth 認証情報や管理 API を奪われたとみられることも分かりました（記録を読み違えている可能性もあると Perplexity は注記しています）。攻撃者はオープンソースのエージェントフレームワーク Cairn を使っていたそうです。（[Perplexity](https://www.perplexity.ai/hub/blog/how-perplexity-defended-against-an-autonomous-ai-attacker) / [piyolog](https://piyolog.hatenadiary.jp/entry/2026/12/05/032943)）
- **TeamCity On-Premises の認証バイパス（CVE-2026-136858）**: 認証なしでビルドエージェントになりすませる脆弱性で、ビルドのシークレットが漏れるおそれがあります。修正版は 2026.1.7 / 2026.2.3 / 2026.3 で、再起動できない環境向けのパッチプラグインもあります。公開時点では悪用は確認されていませんでしたが、翌日、watchTowr が悪用の試みを観測しました（12/10 には CISA が KEV に追加しています）。（[JetBrains](https://blog.jetbrains.com/teamcity/2026/12/cve-2026-136858/) / [Help Net Security](https://www.helpnetsecurity.com/2026/12/03/teamcity-vulnerability-cve-2026-136858-fixed/)）
- **英国が公的機関と重要インフラ事業者のランサムウェア身代金支払いを禁止へ**（[Help Net Security](https://www.helpnetsecurity.com/2026/12/03/uk-ransomware-payments-ban/)）
- 国内の公表
  - アクル: 不正ログイン対策などのサービスで使っているデータ分析システムに不正アクセスがあり、メールアドレスや氏名などが漏えいした可能性があります。11/19 に把握していました。同社のサービスを使う赤ちゃん本舗、AOKI、アップルワールド、ヤマダデンキ（TSUKUMO）なども、相次いで影響を公表しています（[アクル](https://akuru-inc.com/news/2026-12-3/) / [赤ちゃん本舗](https://www.akachan.jp/news/article/261203/)）。
  - 北國銀行: 来店予約システムへの不正アクセスで、延べ 10,368 名分の情報が漏えいしました（[発表](https://www.hokkokubank.co.jp/other/news/2026/pdf/20261203.pdf)）。
  - ビジネスエンジニアリング: 提供するクラウドサービスがランサムウェア攻撃を受け、顧客 4 社向けのサービスを提供できなくなっています（[発表](https://www.b-en-g.co.jp/jp/news/2026-12-03-news2.html)）。
  - 厚生労働省: 委託事業「共育プロジェクト」のサイトなどで、6,508 名分の情報が漏えいしたおそれがあります（[発表](https://www.mhlw.go.jp/stf/newpage_77767.html)）。
  - イード: EC 向けの ASP「marble」の脆弱性を突かれ、利用企業 2 社の購入画面が改ざんされました。カード情報が流出した可能性があります（[発表](https://contents.xj-storage.jp/xcontents/AS80446/857917bf/ec2b/4666/9449/d2d47d080f50/140120261202590768.pdf)）。

### 12/4（金）

- **Chrome の P-256 CA 不信任、Let's Encrypt と Google Trust Services の方針、NIST の声明** → 上の「暗号」の節を参照してください。
- **Azure API Management の脆弱性（CVE-2026-139934）を Microsoft が公表**: 米国太平洋時間の 12/3 に公表されました。Classic 系ティアの管理プレーンの認可不備で、認証なしで管理操作ができ、シークレットを盗まれるおそれがあります。Microsoft は 11 月下旬にプラットフォーム側で対策済みと顧客に通知していました。ノルウェーの国家安全保障局 (NSM) は、Equinor などエネルギー企業を狙った悪用があったと発表しています。ダウンロードする更新プログラムはありませんが、前述のシークレットのローテーションとログの確認が必要です。Azure Service Health の通知（Tracking ID MZK9-GH0）を受けた後にローテーション済みなら、やり直しは不要です。（[MSRC](https://msrc.microsoft.com/update-guide/vulnerability/CVE-2026-139934) / [BleepingComputer](https://www.bleepingcomputer.com/news/security/cisa-warns-of-actively-exploited-microsoft-azure-vulnerability/amp/)）
- **Acronis Backup プラグインの脆弱性（CVE-2026-87887）が悪用され KEV に追加**: cPanel & WHM 向けと Plesk 向けのプラグインにある認可不備で、認証なしで機微情報を取得されるおそれがあります。修正前にゼロデイとして悪用されていました。この製品の脆弱性が KEV に入るのは、9 月の CVE-2026-87886 に続いて 2 件目です。（[BleepingComputer](https://bleepingcomputer.com/news/security/acronis-warns-of-new-backup-plugin-flaw-exploited-in-attacks) / [Help Net Security](https://www.helpnetsecurity.com/2026/12/04/acronis-backup-plugin-vulnerability-exploited-cve-2026-87887/)）
- **⚠️ Entra ID にデバイスコードフィッシングで不正なデバイスが登録される被害**: Huntress の報告です。偽の NDA で誘導されたユーザーが正規の Microsoft のページでデバイスコードを入力すると、攻撃者がトークンを取得します。攻撃者はそのトークンで自分のデバイスを被害者のテナントに登録していました。305 組織で 468 台が見つかっています。登録したデバイスで得た Primary Refresh Token は、パスワードをリセットしても有効なままです。デバイス登録を条件にした条件付きアクセスも通過してしまいます。対処として、不正なデバイスの削除、セッションの失効、資格情報のリセットを挙げています。予防策は、デバイスコード認証のブロックとデバイス登録の制限です。（[Huntress](https://www.huntress.com/blog/device-code-phishing-m365-registrations) / [Help Net Security](https://www.helpnetsecurity.com/2026/12/04/microsoft-entra-id-device-code-phishing/)）
- **DoorDash が AI を使った攻撃者による侵害を公表**: 主に氏名、メールアドレス、電話番号、配送先などの連絡先情報が閲覧されました。（[Help Net Security](https://www.helpnetsecurity.com/2026/12/04/doordash-data-breach-ai-tools/)）
- 国内の公表
  - ⚠️ ジョーシス: SaaS 管理サービス「Josys」への不正アクセスで、利用企業が外部連携用に登録したアクセスキーが盗まれた可能性があります。不正アクセスは 11/30 早朝に始まり、12/3 に経路を遮断しました。OAuth による連携（Google Workspace、Microsoft 365 など）は影響を受けていないそうです。利用企業には、連携先でのキーの無効化・再発行とログの確認を求めています（[発表](https://www.josys.com/jp/news/notice-unauthorized-access-20261204)）。
  - 楽天証券（第 3 報）: 原因が公表されました。検証環境の一部で、WAF を経由しない通信を遮断する設定が漏れていました。さらに、外部ベンダーが提供する API が SQL インジェクションで悪用されています。この検証環境には、マスキングしていない本番の顧客データがコピーされていました。ログインパスワードと取引暗証番号は漏えいしていないとしています。再発防止策の一つとして、パスキーによるログインの必須化を進めています（[発表](https://www.rakuten-sec.co.jp/web/info/info20261204-02.html)）。
  - 大創産業: 別注受付システムの管理者権限を奪われ、約 26.6 万件の氏名・電話番号・注文内容を閲覧・取得されました（[発表](https://www.daiso-sangyo.co.jp/wp-content/uploads/2026/12/cebb524ac5ae51e506d5a38c002c45b7.pdf)）。
  - ZOZO（第 2 報）: 開発環境への不正アクセスで、取引先 3,324 社の情報などが漏えいしたおそれがあります（[発表](https://corp.zozo.com/information/20261204-742162/)）。
  - エムスリー、日本ガス住設: 共通の委託先であるクレアンスメアードが不正アクセスを受けました（[エムスリー](https://corporate.m3.com/assets.ctfassets.net/1pwj74siywcy/MP9AVF0r6RWUpIe8cFvL0/ef9f78459a8984429065ed4b186d072f/20261204_Public_J.pdf)）。
  - 産業技術総合研究所: 情報システムへの不正アクセスで、役職員など最大 10,875 人分の情報が漏えいした可能性があります（[発表](https://www.aist.go.jp/aist_j/news/announce/au20261204.html)）。
  - 大阪ガス: 不正アクセスを受け、「マイ大阪ガス」など一部のサービスを停止しました（[発表](https://www.osakagas.co.jp/company/press/pr2026/1828579_60967.html)）。
  - そのほか、ベアーズ、バリュー HR（第 2 報）、熊本市（ふるさと納税の受託事業者へのフィッシング）、東京大学、サイバーセキュリティクラウド（第 2 報）なども公表しました。

### 12/5（土）

- **PingIDM の 2 件と Azure APIM が KEV に追加**: いずれも米国時間 12/4 の追加で、連邦機関に与えられた対応期限は 3 日間です。PingIDM（旧 ForgeRock IDM）の CVE-2026-80325 は、ログイン済みのユーザーがポリシーオブジェクトの検証を悪用して、サーバー上で任意のスクリプトを実行できる脆弱性です。CVE-2026-80326 は、オブジェクトのコピーを悪用してフィールド単位のアクセス制御をすり抜けられる脆弱性です。修正版は 8.1.2 / 8.0.3 / 7.5.4 です。ただし既存環境では、アドバイザリ PingIDM-SECADV202607 に従って設定も更新する必要があります。（[SecurityWeek](https://securityweek.com/critical-pingidm-vulnerabilities-exploited-in-attacks) / [Ping Identity](https://support.pingidentity.com/s/article/PingIDM-SECADV202607) / [CISA（12/4 の追加）](https://www.cisa.gov/news-events/alerts/2026/12/04/cisa-adds-three-known-exploited-vulnerabilities-catalog)）
- 国内の公表
  - 東急レクリエーション（第 2 報）: 109 シネマズのシネマポイント会員情報、約 170 万件が漏えいした可能性があります（[発表](https://www.tokyu-rec.co.jp/news/6102/)）。
  - 日本テニス協会: 登録システムを不正に操作され、登録者約 6,000 名の個人情報の一部が漏えいしました（[発表](https://jta-membership.jp/news/51)）。

### 12/6（日）

- **OpenAI と Anthropic が暗号の弱点の発見について共同声明** → 上の「暗号」の節を参照してください。
- 国内の公表
  - シグマ: 「i-entry」への不正アクセスで、氏名・住所・パスワードなど 79,798 件が漏えいした疑いがあります（[発表](https://www.sigma-global.com/jp/news/2026/12/06/012483/)）。

---

対象期間後の 12/7 以降に公表された Exchange Server の OWA ゼロデイ（CVE-2026-145693）、12 月の Microsoft 月例更新、.NET Framework の脆弱性（CVE-2026-142748）などは、次週分で扱います。
