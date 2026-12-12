---
title: "セキュリティ週間まとめ (2026-12-07〜12-13)"
date: 2026-12-14T06:00:00+09:00
draft: false
tags: ["セキュリティ", "Microsoft", "Exchange", "サプライチェーン"]
image: cover.png
author: "@yteraoka"
categories:
  - IT
description: |
  2026-12-07〜12-13 の IT セキュリティ情報のうち、一次情報で確認できたものをまとめました（作成中）。
---

対象期間: 2026-12-07（月）〜 2026-12-13（日）（日本時間）

掲載の基準は次のとおりです。

- ベンダーや公的機関（JPCERT/CC、IPA、CISA、NIST など）の一次情報、被害を受けた組織自身の公表を基本にしています。
- 報道記事は、一次情報で裏付けが取れるものか、信頼できる媒体が独自に確認したものだけを使っています。噂や未確認の主張は載せません（触れる場合は未確認と明記します）。
- 日付は日本時間に換算した公表日です。米国時間の発表は、日本では翌日扱いになることが多いです。

## 今週のポイント

（週の終わりにまとめます）

## 日別の記録

### 12/7（月）

- **⚠️ Exchange Server の OWA にゼロデイ（CVE-2026-145693）、修正プログラムはまだ無し**: Microsoft が米国時間の 12/6（日）に臨時で警告を出しました。オンプレミス Exchange の Outlook Web Access にあるクロスサイトスクリプティングで、CVSS は 9.3 です。認証不要で細工したメールを送るだけで攻撃でき、受信者が条件を満たす状態で OWA で開くと、ブラウザー内で JavaScript が動いてメールの閲覧や送信をされるおそれがあります。すでに悪用されています。影響を受けるのは Exchange Server Subscription Edition (SE) の全更新レベルで、サポートが終わった 2016 / 2019 は修正されません。Exchange Online は対象外です。当面の対策は 5 月の CVE-2026-42897 と同じ緩和策です。2026 年 6 月以降の更新を当てていて Emergency Mitigation (EM) サービスが有効なら自動で適用されます。それ以外は EOMT を手動で実行し、Health Checker で確認します。6〜7 月に緩和策 M2.1.0 をブロックしたサーバーには自動では入らないので、`MitigationsBlocked` の設定を確認しましょう。IE や Edge の IE モードで開いたセッションは守れない、OWA の予定表印刷が使えなくなる、といった制約もあります。CISA は米国時間 12/7 に KEV へ追加しました。（[MSRC](https://msrc.microsoft.com/update-guide/vulnerability/CVE-2026-145693) / [Help Net Security](https://www.helpnetsecurity.com/2026/12/07/exchange-server-zero-day-cve-2026-145693-exploited/) / [BleepingComputer](https://bleepingcomputer.com/news/security/cisa-orders-feds-to-mitigate-exploited-exchange-flaw-by-thursday)）
- **⚠️ Mixpanel が全利用者の認証情報をリセット**: Web アプリのメディアアップロード用エンドポイントが 11/26 から悪用されていました。原因はサードパーティの OSS の脆弱性で、11/30 に検知し 12/1 に修正しています。影響は一部の顧客としていますが、件数は公表していません。全ユーザーをサインアウトさせ、API シークレット、サービスアカウント、OAuth 連携を失効させました。利用者は新しい API 認証情報を発行して、連携先の設定を更新する必要があります。（[SecurityWeek](https://securityweek.com/mixpanel-resets-credentials-in-response-to-cyberattack)）
- **韓国 NHN Cloud の光州リージョンでハイパーバイザーまで侵害**: 12/5 に検知し、不正アクセスとマルウェアの設置を認めました。侵害されたハイパーバイザー上の一部の顧客インスタンスから、不審な外部通信もあったとしています。侵入経路として NVIDIA の GPU ドライバーの脆弱性が疑われていますが、CVE は特定されていません。顧客には、11/29 以降の送信ログで同社が示した IP アドレスへの通信が無いか確認するよう求めています。（[BleepingComputer](https://bleepingcomputer.com/news/security/hackers-exploit-nvidia-driver-flaws-in-nhn-cloud-hypervisor-breach)）
- **LG Energy Solution がサイバー攻撃で世界の生産を一時停止**: 12/6 未明（韓国時間）に攻撃を検知し、15 の生産拠点のシステムを予防的に止めました。12/7 夜の時点で 10 拠点が再開しています。グループの IT 企業 LG CNS も、一部のグループ会社が使うクラウド系のシステムへの侵入の疑いを検知し、そのシステムを停止しました。ランサムウェアかどうかは明らかにしていません。（[BleepingComputer](https://www.bleepingcomputer.com/news/security/lg-energy-solution-cyberattack-disrupts-global-production/) / [SecurityWeek](https://securityweek.com/south-korean-battery-maker-lg-energy-solution-resumes-production-following-cyberattack)）
- **DoorDash の侵害データ約 2 億 7,300 万件が Have I Been Pwned に登録**: 前週公表された侵害で盗まれた、氏名・メールアドレス・電話番号・配送先住所のコピーです。DoorDash は通知した人数を明らかにしていません。（[TechCrunch](https://techcrunch.com/2026/12/07/doordash-data-breach-leaks-over-273m-users-addresses/)）
- 国内の公表
  - 西武ホールディングス: 「SEIBU PRINCE CLUB」の会員情報照会機能に、アプリを経由せず直接アクセスされました（11/19〜12/1）。約 286 万人分の氏名・住所・生年月日・電話番号・メールアドレスなどが漏えいしています。パスワードとカード番号は含まれません（[発表](https://www.seibuholdings.co.jp/file/20261207_spcweb_jp.pdf)）。
  - ⚠️ オロ: SaaS 管理サービス「applog」が 12/4 から不正アクセスを受け、12/6 に検知して停止しました。利用組織が外部連携用に登録した ID・パスワード、API キー、クライアントシークレットなどが盗まれています。前週のジョーシスと同じく、SaaS 管理ツールが狙われた形です。利用組織は連携先の認証情報を無効化・再発行する必要があります（[発表](https://www.oro.com/ja/pressrelease/2026/20261207.html)）。
  - ネオス（第 2 報）: 生成 AI チャットボット SaaS「OfficeAI 社員」「OfficeBot」の運用管理 API を悪用され、19 社の管理者パスワードが再設定されました。100 社・149 BOT のチャット画面に不正アクセスがあり、回答内容や登録ファイルが取得されています（[発表](https://news.neoscorp.jp/information-261207/)）。
  - NHN テコラス（第 1 報）: データセンター内の管理サーバーへの不正アクセスです。同社のサービスを使う一部のオンラインゲームが緊急メンテナンスに入りました（[発表](https://nhn-techorus.com/support/detail/QsLiJWT9)）。
  - ハンコヤドットコム（第 3 報）: 通販サイトへの不正アクセスで、2008 年以降の顧客情報最大約 291 万件が漏えいした可能性があります（[発表](https://www.hankoya.org/contents/press/20261207.html)）。
  - そのほか、PWM 日本証券（ODK ソリューションズのシステムの認証不備）、厚生労働省（認定臨床研究審査委員会の申請システム）、ユナイテッドアローズ、大塚商会（アルファメール 2）、北國銀行（第 2 報）、エレコム（チャットプラス経由）、ジャックス（i-entry 経由）なども公表しました。
- 海外
  - Munich Re: グループの複数社が攻撃を受け、対外向けのシステムを停止したのち 12/7 から段階的に再開しました（[The Record](https://therecord.media/munich-re-cyber-insurance-offline)）。
  - 南アフリカ Transnet: マルウェアでダーバンの 5 つのコンテナターミナルが止まり、不可抗力を宣言しました（[SAnews](https://www.sanews.gov.za/node/86177)）。
  - ギリシャ: 政府の IT への攻撃で税務ポータル myAADE が一時停止しました（[The Record](https://therecord.media/greece-tax-portal-myaade-disruption)）。
  - ドイツ BKA などが、Conti などのランサムウェアグループが使っていたとされる暗号資産洗浄サービス「SEVA」を摘発しました（[Help Net Security](https://www.helpnetsecurity.com/2026/12/07/seva-crypto-laundering-service-shut-down/)）。
