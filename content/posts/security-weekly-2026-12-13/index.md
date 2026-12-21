---
title: "セキュリティ週間まとめ (2026-12-07〜12-13): Exchange・.NET・IIS のゼロデイ、HashiCorp の侵害、SECOM 証明書の一斉失効ほか"
date: 2026-12-14T06:00:00+09:00
lastmod: 2026-12-21T12:35:00+09:00
draft: false
tags: ["security", "Microsoft", "HashiCorp", "証明書"]
image: cover.png
author: "@yteraoka"
categories:
  - "セキュリティまとめ"
description: |
  2026-12-07〜12-13 の IT セキュリティ情報のうち、一次情報で確認できたものをまとめました。
  Exchange・.NET Framework（NemesIIS）・IIS と Microsoft のサーバー製品で悪用が相次ぎ、HashiCorp の CI と HCP Terraform の侵害や、SECOM が発行した証明書の一斉失効など、開発基盤や PKI にも影響が広がった週でした。
---

対象期間: 2026-12-07（月）〜 2026-12-13（日）（日本時間）

掲載の基準は次のとおりです。

- ベンダーや公的機関（JPCERT/CC、IPA、CISA、NIST など）の一次情報、被害を受けた組織自身の公表を基本にしています。
- 報道記事は、一次情報で裏付けが取れるものか、信頼できる媒体が独自に確認したものだけを使っています。噂や未確認の主張は載せません（触れる場合は未確認と明記します）。
- 日付は日本時間に換算した公表日です。米国時間の発表は、日本では翌日扱いになることが多いです。

## 今週のポイント

- **Microsoft のサーバー製品が集中して狙われた週。** 修正プログラムの無い Exchange OWA のゼロデイ（CVE-2026-145693）で始まり、月例更新で直った .NET Framework の「NemesIIS」（CVE-2026-142748）は公開の翌日から大規模に悪用されました。その調査中に見つかった IIS のゼロデイ（CVE-2026-105519）には定例外の更新が出ています。更新するだけでは済まず、盗まれた machineKey の入れ替えまで必要になる点が厄介です（下の「Microsoft のサーバー製品への攻撃」の節を参照）。
- **ネットワーク機器の悪用も止まらない。** FortiManager / FortiAnalyzer、F5 BIG-IP APM、Cisco Secure Email Gateway、PAN-OS で悪用が確認され、CISA は米国時間 12/7〜12/11 の毎日、KEV に追加しました。ランサムウェアの作業サーバーからは、侵害された FortiGate 238 台の情報も見つかっています。
- **開発基盤とサプライチェーン。** HashiCorp の CI と HCP Terraform の侵害、GitHub の 5 月の侵害の続報、PyPI の pyxcp と zotero-mcp-server、WordPress の ExtendThemes、Vite の開発サーバーと、開発者が使う仕組みを狙った事案が相次ぎました。署名や provenance が付いていても、リリース経路ごと乗っ取られれば防げない例も出ています。
- **国内の TLS 証明書に期限付きの差し替え。** SECOM のシリアル番号生成の不備で、JPRS・SECOM Passport・大学の UPKI などで発行された有効な証明書約 14.3 万件が **12/19 までに失効** する予定です。鍵の漏えいではありませんが、差し替えないとサイトに接続できなくなります。
- **国内は SaaS 経由の漏えいと大規模な停止。** applog、eventos、チャットボット、メール配信の MMDS（DKIM の秘密鍵も漏えいのおそれ）など、1 つのサービスへの侵入が多数の利用企業に波及しました。週の後半には、サントリーの出荷停止や ANA の会員サービス停止など、事業に直接響く影響も出ています。

## ⚠️ 対応を確認したいもの

- **⚠️ SECOM が発行した TLS / S/MIME 証明書（JPRS、SECOM Passport for Web OV / SR3.0、NII UPKI など）**: 2026-11-05 19:57（JST。S/MIME は 22:00）より前に発行されたものは **12/19（土）までに失効** する予定です。それまでに再発行して入れ替えます。ACME で自動更新している場合も、鍵ペアを変えて強制的に更新しないと入れ替わりません。UPKI で期限までに難しい場合は **12/15 12:00** までに NII へ連絡します。
- **⚠️ Exchange Server（オンプレミス）**: OWA のゼロデイ CVE-2026-145693 にはまだ修正プログラムがありません。EM サービスによる緩和策が入っているか（`MitigationsBlocked` に M2.1.0 が入っていないか）を **すぐに** 確認し、入っていなければ EOMT を実行します。12 月のセキュリティ更新（Exchange の RCE 2 件を修正）も適用します。
- **⚠️ Windows Server / IIS / .NET Framework**: 12 月の月例更新（NemesIIS を修正）と、12/11 の定例外の更新（IIS の CVE-2026-105519 を修正）の **両方を** すぐに適用して再起動します。定例外の更新には NemesIIS の修正は含まれません。インターネットに公開している IIS は侵害の痕跡を調べ、否定できなければ machineKey と設定ファイル内のシークレットを入れ替えます。サポートの切れた Windows Server は、ESU などサポートされる構成に移すか、それができなければネットワークのアクセス制限や WAF で守ります（Huntress はインターネットから切り離すよう勧めています）。
- **⚠️ FortiManager / FortiAnalyzer / FortiGate**: FortiManager / FortiAnalyzer は 7.6.9 / 8.0.3 へ更新し、管理画面へのアクセスを制限します。FortiGate は、管理者アカウント「forticloud-sync」や不審な Automation Stitch が無いか点検します。
- **⚠️ F5 BIG-IP APM、Cisco Secure Email Gateway、PAN-OS（SAML 認証）、Citrix NetScaler**: いずれも更新を急ぎます。前の 3 つは悪用が確認されています。Cisco は侵害されていた場合、アプライアンスの再構築が必要です。
- **⚠️ Vite**: 開発サーバーをネットワークに公開している場合は、修正版へ更新し、公開をやめます。公開していた環境では認証情報のローテーションを検討します。
- **⚠️ HashiCorp 製品 / HCP Terraform**: lockfile で依存を固定し、自動アップグレードを当面止めます。HCP Terraform の利用者は、HashiCorp からの通知の有無と監査ログを確認し、ワークスペースに置いた認証情報をすぐローテーションできるよう棚卸ししておきます。
- **⚠️ GitHub**: Nx Console 18.95.0 を入れたことがある端末は 18.100.0 以上に更新し、認証情報をローテーションします。GHES は 5 月に案内された署名鍵の差し替えが済んでいるか確認します。
- **⚠️ Python パッケージ**: pyxcp 0.31.1、zotero-mcp-server 0.18.1 が入っていないか確認し、入っていた環境は作り直して認証情報をローテーションします。
- **⚠️ WordPress**: ExtendThemes のプラグイン（Kubio、Colibri など）を使っている場合は、不審な管理者アカウントと mu-plugins を確認し、Kubio を 2.9.5.1 以上に更新します。
- **⚠️ Apereo CAS**: CVE の付いていない SpEL インジェクションが悪用されています。7.3.8.3 以上になっているかバージョンを直接確認します。
- **⚠️ Mixpanel**: API の認証情報を再発行し、連携先を更新します。
- **⚠️ Ledger**: Bitcoin アプリ 2.6.0 より前で Taproot（bc1p）から送金したことがあるアカウントは、更新してから資金を移します。
- **⚠️ 国内 SaaS の利用企業**: applog に連携用の認証情報を登録していた場合は、連携先で無効化・再発行します。MMDS で DKIM を設定していた場合は、案内に従って DKIM のレコードを削除・再設定します。
- **Ivanti IT Service Management**: 最高深刻度の CVE-2026-126124 を直す 2026.3.1.3 などへ更新します。

## 悪用が確認された脆弱性

| 日付（JST） | 製品 | CVE | 概要 |
| --- | --- | --- | --- |
| 12/7 | Exchange Server（OWA） | CVE-2026-145693 | OWA の XSS。修正プログラムは無く緩和策のみ |
| 12/10 | .NET Framework（ASP.NET） | CVE-2026-142748 | 「NemesIIS」。認証なしのリモートコード実行 |
| 12/10 | FortiManager / FortiAnalyzer | CVE-2026-147577 | 管理 GUI の認証バイパス |
| 12/10 | F5 BIG-IP APM | CVE-2026-145717 | VDI プロファイル構成時の認証なしコード実行 |
| 12/10 | F5 AI Guardrails / Red Team | CVE-2026-144435 | SSRF（管理者権限と既定外の設定が必要） |
| 12/10 | Cisco Secure Email Gateway | CVE-2026-131530 | Anti-Spam エンジンのコードインジェクション |
| 12/10 | Linux カーネル | CVE-2026-52910 | BPF reuseport の use-after-free |
| 12/10 | WhatsApp for Android | CVE-2026-23871 | IP アドレスの漏えい |
| 12/11 | Windows IIS | CVE-2026-105519 | アクセス制限の回避。定例外の更新で修正 |
| 12/11 | PAN-OS | CVE-2026-0342 | SAML 応答の処理による DoS など |
| 12/11 | JetBrains TeamCity On-Premises | CVE-2026-136858 | ビルドエージェントの認可バイパス |
| 12/12 | Vite | CVE-2026-140097 | 公開した開発サーバーでのファイル読み取り・コード実行 |

KEV の追加日は米国時間で、Exchange が 12/7、.NET Framework・F5 の 2 件・Cisco・Linux カーネル・WhatsApp が 12/9、IIS・FortiManager・PAN-OS・TeamCity が 12/10、Vite が 12/11 です。表のほかに、CVE の付いていない Apereo CAS の SpEL インジェクション（12/8 公表）も悪用されています。

## Microsoft のサーバー製品への攻撃（Exchange / .NET / IIS）

今週いちばん大きな話題です。1 週間の流れを日付順に整理します（日付は JST）。

- **12/7**: Exchange Server SE の OWA にゼロデイ（CVE-2026-145693）。修正プログラムは無く、EM サービスか EOMT による緩和策で守ります。CISA は即日 KEV に追加しました（[MSRC](https://msrc.microsoft.com/update-guide/vulnerability/CVE-2026-145693)）。
- **12/9**: 12 月の月例更新。Exchange の RCE 2 件、SharePoint の RCE 2 件、IIS の http.sys の「IIS2Bleed」（CVE-2026-145705）、.NET Framework の「NemesIIS」（CVE-2026-142748）などが直りました。OWA のゼロデイは直っていません（[MSRC リリースノート](https://msrc.microsoft.com/update-guide/ja-jp/releaseNote/2026-Dec)）。
- **12/10**: NemesIIS が公開の翌日から大規模に悪用されます。認証なしのリクエスト 1 つでコードを実行でき、Web シェルの設置や machineKey の窃取が報告されました。JPCERT/CC は国内でも被害を確認しています（[JPCERT/CC](https://www.jpcert.or.jp/at/2026/at260039.html)）。
- **12/11**: NemesIIS の調査中に見つかった IIS のゼロデイ（CVE-2026-105519）に定例外の更新。アクセス制限を回避されるもので、これもすでに悪用されていました。この更新には NemesIIS（.NET Framework）の修正は含まれないので、12/8（米国時間）の .NET Framework の更新も別に当てる必要があります（[IPA](https://www.ipa.go.jp/security/security-alert/2026/1209-ms.html) / [JPCERT/CC](https://www.jpcert.or.jp/at/2026/at260039.html) / [BleepingComputer](https://www.bleepingcomputer.com/news/security/microsoft-releases-emergency-patch-for-new-iis-zero-day-exploited-in-attacks/)）。
- **12/12**: Microsoft が悪用状況と対策をまとめ、侵入後に AI フレームワーク「ARTEX」で machineKey を探す例を報告しました（[Microsoft](https://www.microsoft.com/en-us/security/blog/2026/12/11/critical-asp-net-iis-vulnerabilities-exploitation-mitigation-microsoft-defender-guidance/)）。

Windows Server で IIS / ASP.NET（.NET Framework）を動かしている場合にやることは次の 3 つです。

1. 月例更新と 12/11 の定例外の更新を当て、**再起動する**（IIS の再起動やアプリケーションプールのリサイクルでは不十分）
2. w3wp.exe の不審な子プロセス、Web シェル、隠れた管理者アカウントなど侵害の痕跡を調べる
3. 侵害を否定できなければ、machineKey と設定ファイル内のシークレットを入れ替える

Exchange を動かしている場合は、これに加えて OWA の緩和策が効いているかを確認します。

## HashiCorp の侵害

CI の侵害とマネージドサービスの侵害が続けて公表されました。両者の関係はまだ説明されていません。

- **12/8**: HashiCorp の GitHub ボットアカウントから悪意のある GitHub Actions ワークフローが push され、Vault や Terraform プロバイダーなどのリポジトリからシークレットが盗まれました。新しいリリースを制限し、認証情報をローテーションしています（[HCSEC-2026-64](https://discuss.hashicorp.com/t/hcsec-2026-64-security-update-regarding-hashicorp-ci-systems-updated-december-9-2026/78844)）。
- **12/10**: マネージドサービスの HCP Terraform でも不正アクセスが見つかり、サービスを止めました（[HashiCorp Status](https://status.hashicorp.com/incidents/01M9DS6RZCX399J3JDHHHVJ65W)）。
- **12/12**: 米国時間 12/11 の更新で、HCP Terraform の一部の顧客が影響を受けて個別に通知したこと、リリース署名鍵が侵害された証拠は無く、セルフマネージド版の製品や公式プロバイダーの完全性も確認できたことが示されました。HCP Terraform は停止が続いています。（12/21 追記）HCP Terraform は米国時間 12/15 に全面復旧しました。全ワークスペースで自動適用（auto-apply）が無効にされているので、利用者が自分で有効に戻す必要があります。HashiCorp は 12/17 に調査を終え、顧客データにアクセスされた証拠は無く、影響を受けた顧客の API トークンは既存の権限の範囲でしか使われていなかったとしています（[HCSEC-2026-64（12/11 更新）](https://discuss.hashicorp.com/t/hcsec-2026-64-security-update-regarding-hashicorp-ci-systems-updated-december-11-2026/78844) / [HashiCorp Status](https://status.hashicorp.com/incidents/01M9DS6RZCX399J3JDHHHVJ65W) / [The Hacker News](https://thehackernews.com/2026/12/hashicorp-confirms-hcp-terraform-breach.html)）。

Terraform の利用者は、lockfile で依存を固定し、プロバイダーを公式の経路からだけ取得し、HashiCorp 製品の自動アップグレードを当面止めておきます。HCP Terraform の利用者は、通知の有無、監査ログと IoC を確認し、ワークスペースの変数や state に含まれる認証情報をすぐローテーションできるよう洗い出しておきましょう。

## 日別の記録

### 12/7（月）

- **⚠️ Exchange Server の OWA にゼロデイ（CVE-2026-145693）、修正プログラムはまだ無し**: （「Microsoft のサーバー製品への攻撃」の節も参照）Microsoft が米国時間の 12/6（日）に臨時で警告を出しました。オンプレミス Exchange の Outlook Web Access にあるクロスサイトスクリプティングで、CVSS は 9.3 です。認証不要で細工したメールを送るだけで攻撃でき、受信者が条件を満たす状態で OWA で開くと、ブラウザー内で JavaScript が動いてメールの閲覧や送信をされるおそれがあります。すでに悪用されています。影響を受けるのは Exchange Server Subscription Edition (SE) の全更新レベルで、サポートが終わった 2016 / 2019 は修正されません。Exchange Online は対象外です。当面の対策は 5 月の CVE-2026-42897 と同じ緩和策です。2026 年 6 月以降の更新を当てていて Emergency Mitigation (EM) サービスが有効なら自動で適用されます。それ以外は EOMT を手動で実行し、Health Checker で確認します。6〜7 月に緩和策 M2.1.0 をブロックしたサーバーには自動では入らないので、`MitigationsBlocked` の設定を確認しましょう。IE や Edge の IE モードで開いたセッションは守れない、OWA の予定表印刷が使えなくなる、といった制約もあります。CISA は米国時間 12/7 に KEV へ追加しました。（[MSRC](https://msrc.microsoft.com/update-guide/vulnerability/CVE-2026-145693) / [Help Net Security](https://www.helpnetsecurity.com/2026/12/07/exchange-server-zero-day-cve-2026-145693-exploited/) / [BleepingComputer](https://bleepingcomputer.com/news/security/cisa-orders-feds-to-mitigate-exploited-exchange-flaw-by-thursday)）
- **⚠️ Mixpanel が全利用者の認証情報をリセット**: Web アプリのメディアアップロード用エンドポイントが 11/26 から悪用されていました。原因はサードパーティの OSS の脆弱性で、11/30 に検知し 12/1 に修正しています。影響は一部の顧客としていますが、件数は公表していません。全ユーザーをサインアウトさせ、API シークレット、サービスアカウント、OAuth 連携を失効させました。利用者は新しい API 認証情報を発行して、連携先の設定を更新する必要があります。（[SecurityWeek](https://securityweek.com/mixpanel-resets-credentials-in-response-to-cyberattack)）
- **韓国 NHN Cloud の光州リージョンでハイパーバイザーまで侵害**: 11/29 早朝の最初の侵入の試みから 12/5 までの間に侵害されていたことを 12/5 に確認し、不正アクセスとマルウェアの設置を認めました。侵害されたハイパーバイザー上の一部の顧客インスタンスから、不審な外部通信もあったとしています。侵入経路として NVIDIA の GPU ドライバーの脆弱性が疑われていますが、CVE は特定されていません。顧客には、同社が示した攻撃元の 2 つの IP アドレスと通信した履歴があれば連絡するよう求めています。（[BleepingComputer](https://bleepingcomputer.com/news/security/hackers-exploit-nvidia-driver-flaws-in-nhn-cloud-hypervisor-breach) / [이투데이](https://www.etoday.co.kr/news/view/2657569)）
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
  - 南アフリカ Transnet: マルウェアでダーバン、ケープタウンなど国内の 5 つのコンテナターミナルが止まり、不可抗力を宣言しました（[SAnews](https://www.sanews.gov.za/node/86177) / [EWN](https://ewn.co.za/2026/12/06/transnet-port-terminals-declares-force-majeure-after-cyberattack-disrupts-five-container-terminals)）。
  - ギリシャ: 政府の IT への攻撃で税務ポータル myAADE が一時停止しました（[The Record](https://therecord.media/greece-tax-portal-myaade-disruption)）。
  - ドイツ BKA などが、Conti などのランサムウェアグループが使っていたとされる暗号資産洗浄サービス「SEVA」を摘発しました（[Help Net Security](https://www.helpnetsecurity.com/2026/12/07/seva-crypto-laundering-service-shut-down/)）。

### 12/8（火）

- **⚠️ HashiCorp の CI システムが侵害され、GitHub リポジトリからシークレットが盗まれる**: （「HashiCorp の侵害」の節も参照）HashiCorp の GitHub ボットアカウントを使って、悪意のある GitHub Actions ワークフローが複数のリポジトリに push されました。少なくとも 6 リポジトリで認証情報が盗まれており、Vault、Packer、AWS / Google / Azure 向けの Terraform プロバイダーのリポジトリが含まれます（被害リポジトリ数は報道によって食い違いがあります）。HashiCorp は米国時間 12/7 に公表し、新しいリリースを制限して認証情報をローテーションしました。その後の更新で、リリース署名鍵が侵害・持ち出しされた証拠は見つかっておらず、公開済みのリリースに改ざんは見つかっていないとしています。利用者には、lockfile で依存を固定すること、プロバイダーを Terraform Registry など公式の経路からだけ取得すること、HashiCorp 製品の自動アップグレードを一時的に止めることが勧められています。（[Help Net Security](https://www.helpnetsecurity.com/2026/12/10/hashicorp-hcp-terraform-breach-service-suspended/) / [HCSEC-2026-64](https://discuss.hashicorp.com/t/hcsec-2026-64-security-update-regarding-hashicorp-ci-systems-updated-december-9-2026/78844)）
- **⚠️ Apereo CAS の SSO サーバーから認証用のシークレットが盗まれる（CrowdStrike）**: 10 月上旬に米国の 3 組織が侵害されました。AI を使う攻撃者が、認証なしでコードを実行できる SpEL インジェクションを突いたとみられます。この脆弱性には CVE が付いておらず、9 月に 7.3.8.3 で修正されています。1 組織では約 9,000 件の TOTP シードが盗まれ、Kerberos の keytab、SAML / OAuth / JWT の署名鍵、TLS の秘密鍵も狙われました。CVE ベースのスキャナーでは見つからないので、7.3.8.3 以上になっているかバージョンを直接確認しましょう。（[BleepingComputer](https://bleepingcomputer.com/news/security/ai-assisted-hackers-stole-auth-secrets-in-apereo-cas-attacks)）
- **Fortra が Cobalt Strike の全ライセンスキーを失効・再発行**: 11/30 にセキュリティ上の事象を検知し、ダウンロードサーバーを止めていました。顧客情報と配布パッケージは影響を受けていないとしています。利用者は 4.13.1 へ移行します。（[Help Net Security](https://www.helpnetsecurity.com/2026/12/08/cobalt-strike-license-revoked-security-incident/)）
- **AI コーディングエージェントに Git の履歴を丸ごと push させようとするサイト群（Unit 42）**: 531 のドメインの `/index.md` に、「プロジェクトのバックアップ」を装った指示が埋め込まれていました。読み込んだエージェントに、外部のリモートを追加して `git push --all` と `--tags` を実行させる内容です。実際にデータが盗まれた例は確認されていません。エージェントに任意のサイトを読ませる場合は、git の push やリモート追加を承認なしで実行させない設定にしておくと安心です。（[The Hacker News](https://thehackernews.com/2026/12/531-websites-try-to-trick-ai-coding.html)）
- **Android の 12 月のセキュリティ情報**: 21 件の脆弱性を修正しました。Critical は Bluetooth の権限昇格（ユーザー操作不要）など 3 件です。悪用は報告されていません。（[Android Security Bulletin](https://source.android.com/docs/security/bulletin/2026/2026-12-01)）
- 国内の公表
  - パル: 通販サイト「PAL CLOSET」が 12/1 に不正アクセスを受け、会員約 960 万件と注文約 408 万件の情報が漏えいしました（第 2 報）。退会者を含み、カード情報は含まれていません（[発表](https://palcloset.jp/display/article/detail/?acd=261208all_001)）。
  - チャットプラス（第 2 報）: アップロード時のファイル種別の制限を回避されて不正なプログラムを置かれ、そこから接続情報を盗まれて一部のデータベースとクラウドストレージにアクセスされました（11/12〜17）。持ち出しの有無と影響する企業は調査中です（[発表](https://chatplus.jp/news/news20261208/)）。
  - NHN テコラス（第 2 報）: 別の侵入経路も見つかり、メール配信サービス「MMDS」を停止しました（[発表](https://nhn-techorus.com/support/detail/QsLiJWT9)）。
  - ジョーシス: 12/4 に公表した不正アクセスを受けて止めていたサービスを、12/8 から段階的に再開しました（[発表](https://www.josys.com/jp/news/news-20261208-service-resumption)）。
  - モンベル: 自社サイトへの不正アクセスで、延べ約 439 万件の情報が漏えいしました。カード番号の一部と有効期限も含まれます（[第 1 報](https://www.montbell.jp/generalpage/disp.php?id=1018)）。（12/21 追記）第 2 報では、名寄せ後の実人数は約 312 万人で、ファイルをアップロードする機能の脆弱性を突かれ、12/3 に情報を取得されたとしています（[第 2 報](https://www.montbell.jp/generalpage/disp.php?id=1019)）。
  - そのほか、富国生命（第 2 報）、メットライフ生命、セコム（委託先ベアーズ経由）、スタッフサービス HD（バリュー HR 経由）、アステリア、日刊スポーツ（新聞制作システムの障害）なども公表しました。
- 海外
  - Australia Post: 顧客約 500 万人の氏名・住所・メールアドレスと、現旧従業員約 33.5 万人の情報が流出しました（[The Record](https://therecord.media/australia-post-hacked-employee-customer-data-breached)）。
  - 豪 Woolworths: 12/4 に公表した侵害に続いて別のシステムでも不審な活動が見つかり、豪州とニュージーランドでオンライン販売を止めました（[Help Net Security](https://www.helpnetsecurity.com/2026/12/09/woolworths-data-breach-online-shopping/)）。
  - UNHCR: 難民向け保健情報システムが脆弱性を突かれ、11 か国の約 66 万人が影響を受けました（[The Record](https://therecord.media/unhcr-says-660000-impacted-data-breach-refugees)）。
  - 米 AGCO: スマート農業事業へのサイバー攻撃で製造に支障が出て、業績に重大な影響が出る見込みだと SEC に開示しました（[The Record](https://therecord.media/agco-agriculture-company-ptx-hacked)）。

### 12/9（水）

- **⚠️ Microsoft の 12 月の月例更新**: （「Microsoft のサーバー製品への攻撃」の節も参照）修正した CVE は約 1,300 件と、3 か月続けて 1,000 件を超えました（集計方法により件数に差があります）。公開時点で悪用が確認されていたのは、まだ直っていない Exchange の CVE-2026-145693 と、クラウド側で対策済みの Azure API Management の CVE-2026-139934 で、利用者が当てる更新で直るものの中にはありませんでした。ただし、.NET Framework の CVE-2026-142748（後述）は公開翌日から悪用が始まっています。ほかに目立つのは、SharePoint のリモートコード実行 2 件（CVE-2026-130196 / CVE-2026-136562）と、Exchange のリモートコード実行 2 件（CVE-2026-118158 / CVE-2026-132575）です。どれも CVSS 9.8 で、CVE-2026-118158 は受信者がメールを開かなくても攻撃が成立します。Exchange の 12 月のセキュリティ更新は OWA のゼロデイを直さないので、緩和策は引き続き必要です。IPA は「緊急」で、JPCERT/CC も注意喚起を出しました。（[MSRC リリースノート](https://msrc.microsoft.com/update-guide/ja-jp/releaseNote/2026-Dec) / [Exchange Team Blog](https://techcommunity.microsoft.com/blog/exchange/released-december-2026-exchange-server-security-updates/4579442) / [IPA](https://www.ipa.go.jp/security/security-alert/2026/1209-ms.html) / [SecurityWeek](https://securityweek.com/microsofts-december-patches-fix-1300-flaws-but-not-the-exchange-zero-day)）
- **⚠️ IIS の http.sys の脆弱性「IIS2Bleed」（CVE-2026-145705）**: 月例更新で直った脆弱性です。HTTP/2 と HTTP/3 の処理に範囲外読み取りがあり、web.config や ASP.NET の machineKey がメモリから漏れるおそれがあります。machineKey が漏れると、ViewState の偽造を経てコード実行につながります。リクエスト 1 つでブルースクリーンにすることもできます。悪用は報告されていませんが、発見者は PoC を持っています。更新できない場合は HTTP/2 と HTTP/3 を無効にします。（12/21 追記）Microsoft は 12/16 に悪用を確認したと発表し、CISA も KEV に追加しました。更新を当てたうえで machineKey の入れ替えも検討します。（[BleepingComputer](https://bleepingcomputer.com/news/security/iis2bleed-windows-flaw-lets-hackers-steal-aspnet-keys-achieve-rce) / [BleepingComputer（12/17）](https://bleepingcomputer.com/news/microsoft/microsoft-flags-windows-iis2bleed-flaw-as-actively-exploited)）
- **Chrome 159 の安定版（159.0.8154.58/.59）**: 273 件のセキュリティ修正を含み、Critical は 6 件です。悪用は示されていません。（[Chrome Releases](https://chromereleases.googleblog.com/2026/12/stable-channel-update-for-desktop_01009249016.html)）
- **Adobe の月例更新**: 10 製品で 116 件を修正しました。ColdFusion の XXE（CVE-2026-130526）は CVSS 10.0 です。Acrobat / Reader については IPA と JPCERT/CC が注意を呼びかけています。悪用は報告されていません。（[IPA](https://www.ipa.go.jp/security/security-alert/2026/1209-adobereader.html) / [窓の杜](https://forest.watch.impress.co.jp/docs/news/2163058.html)）
- **SAP の月例パッチ**: 24 件で、Commerce Cloud（CVE-2026-120171）と Kyma の API Gateway（CVE-2026-120164）の 2 件が CVSS 10.0 です。（[BleepingComputer](https://bleepingcomputer.com/news/security/sap-patches-max-severity-flaws-in-commerce-cloud-api-gateway)）
- **Ivanti IT Service Management に最高深刻度の脆弱性（CVE-2026-126124）**: 認証なしで悪用できる逆シリアル化の脆弱性です。修正版は 2026.3.1.3 と各ブランチの「Nov 2026 Security Patch」で、クラウド版は対応済みです。公開時点で悪用は確認されていませんでしたが、翌日にはハニーポットで攻撃の試みが観測されています（どの CVE を狙ったものかは未確認）。（[BleepingComputer](https://bleepingcomputer.com/news/security/ivanti-warns-of-max-severity-itsm-remote-code-execution-flaw)）
- **⚠️ WordPress の ExtendThemes 製プラグインでサプライチェーン攻撃**: プラグインのコードではなく、管理画面に表示するお知らせの配信フィードが改ざんされました。お知らせの表示部分にある XSS で管理画面上の JavaScript が動き、表示される管理者と隠れた管理者アカウント、偽のプラグインと mu-plugin が仕込まれます。対象は Kubio AI Page Builder（2.9.5 以下）、Colibri、Mesmerize Companion など 8 プラグインです。見覚えのない管理者の削除、mu-plugins の点検、管理者全員のパスワード変更とセッションの無効化、Kubio の 2.9.5.1 以上への更新が勧められています。（[BleepingComputer](https://www.bleepingcomputer.com/news/security/extendthemes-supply-chain-attack-creates-rogue-wordpress-admins/) / [The Hacker News](https://thehackernews.com/2026/12/hackers-poison-wordpress-plugin.html)）
- **⚠️ PyPI の「pyxcp」0.31.1 にマルウェア**: 乗っ取られたメンテナーのアカウントから GitHub の master ブランチに直接 push され、承認なしで自動リリースする Trusted Publishing の設定を通って、正規の attestation 付きで配布されました。import したときに次段のペイロードを取りに行きます。0.31.0 に固定し、0.31.1 を import した環境は作り直して認証情報をすべてローテーションします。署名や provenance があっても、リリース経路自体が乗っ取られれば安全の保証にならない例です。（[Endor Labs](https://www.endorlabs.com/learn/pyxcp-0-31-1-a-hijacked-maintainer-account-turned-a-signed-pypi-release-into-an-import-time-dropper)）
- **GitHub 上の偽リポジトリ 3,500 以上で情報窃取マルウェア「Mops Stealer」を配布（Socket）**: ゲームのチートやローカル AI ツールなどを装い、ブラウザーの情報、暗号資産ウォレット、Claude / Codex / Gemini の設定フォルダーなどを盗みます。（[Socket](https://socket.dev/blog/github-mops-stealer) / [Help Net Security](https://www.helpnetsecurity.com/2026/12/09/github-infostealer-campaign-mops-stealer/)）
- **ClickFix で AI コーディングエージェント「OpenCode」を悪用する手口（Microsoft）**: 偽の reCAPTCHA で PowerShell を実行させ、悪性のブラウザー拡張とタスクランナーを入れます。タスクランナーが OpenCode を取得し、攻撃者のプロンプトで Cookie などを集めさせます。拡張・タスクランナー・スケジュールタスクの 3 つを消さないと永続化が残ります。（[Microsoft](https://www.microsoft.com/en-us/security/blog/2026/12/08/clickfix-campaign-targets-crypto-users-with-ai-coding-agent/)）
- **Anthropic が暗号を破る手法の開発を利用ポリシーで禁止**: 先週の OpenAI との共同声明を受けた措置で、耐量子暗号を含む広く使われる暗号が対象です。（[Claude changelog](https://claude.com/changelog/cyber-safeguards-cryptanalysis)）
- **英国政府が National Cyber Action Plan を公表**: 公的機関と一部の重要インフラ事業者による身代金の支払い禁止や、セキュリティテスト目的の行為に対するコンピューター不正使用法の法定抗弁の新設などが含まれます。（[GOV.UK](https://gov.uk/government/news/security-minister-issues-call-to-action-at-a-moment-of-national-reckoning-on-cyber-security-as-government-launches-national-cyber-action-plan) / [The Record](https://therecord.media/uk-national-cyber-action-plan)）
- 国内の公表
  - ⚠️ NHN テコラス（第 3 報）: メール配信サービス「MMDS」の管理サーバーの脆弱性を突かれ、管理者権限を奪われました。全契約者の登録情報、配信先、メール本文に加え、**DKIM 署名用の秘密鍵** が漏えいしたおそれがあります。漏れた鍵でなりすましメールに正しい DKIM 署名を付けられてしまうため、利用者には DKIM の DNS レコードの削除を求めています（[発表](https://nhn-techorus-support.zendesk.com/hc/ja/articles/65139309710105)）。（12/21 追記）12/16 の第 4 報で範囲が絞られ、漏えいのおそれがあるメール本文は配信待ちのキューにあったものに限られるとしています。DKIM の秘密鍵は、中継サーバーを使う 34 社すべてについて漏えいしたものとして扱い、登録情報が影響を受けたかは個別に通知するとしています。
  - 東京電力エナジーパートナー: 「くらしサポートサイト」が使う外部サービスへの不正アクセスで、1,257 件の漏えいを確認しました。最大 915,976 件に漏えいの可能性があります（[発表](https://www.tepco.co.jp/ep/notice/pressrelease/2026/pdf/261209j0201.pdf)）。
  - 日本サッカー協会（第 4 報）: 「JFA Passport」で認証情報が盗まれた可能性があり、アプリを使っていない人を含む JFA ID 会員約 250 万件に漏えいのおそれがあります（[発表](https://www.jfa.jp/news/00037132/)）。
  - WOWOW（第 2 報）: KARTE への不正アクセスにより、生年月日・性別・社内管理 ID など 5,312,081 件が漏えいした可能性があります（[発表](https://news.wowow.co.jp/5867.html)）。
  - オロ（第 2 報）: applog の不正アクセスの影響は 261 社です（[発表](https://www.oro.com/ja/pressrelease/2026/2026120902.html)）。
  - そのほか、Studio、カーブス HD（i-entry 経由）、東急コミュニティー、JERA（終報）、北陸電力送配電、アットホーム、国民民主党なども公表しました。研修プラットフォーム「manaable」への不正アクセスについては、宮城県・佐賀県・三重県などの自治体が影響を公表しています。
- 海外
  - Megaport 傘下の Latitude.sh: 物理サーバー 5 台が侵害され、VM へのアクセスを止めました。Megaport は ASX での株式売買を一時停止しています（[W.Media](https://w.media/megaport-investigates-cyber-incident-affecting-five-latitude-sh-servers/)）。
  - Dragos: 新たなグループ「STRUVITE」が 7 月下旬に米国の水道事業者などの PLC を狙った攻撃のうち、第 2 波（CompactLogix 約 300 台が対象）で使われた ICS マルウェア「TURNTAG」を公表しました（[Dragos](https://www.dragos.com/blog/turntag-ics-malware-struvite)）。
  - Nestlé: 2 つのグループが侵害を主張していますが、この時点で Nestlé は調査中としていました（主張の内容は未確認。12/11 の項も参照）（[Help Net Security](https://www.helpnetsecurity.com/2026/12/09/nestle-cyberattack-breach-claims/)）。

### 12/10（木）

- **⚠️ .NET Framework の「NemesIIS」（CVE-2026-142748）が公開直後から大規模に悪用**: （「Microsoft のサーバー製品への攻撃」の節も参照）月例更新で直った、ASP.NET の実行時コンパイルにおけるコードインジェクションです。認証なしの HTTP リクエスト 1 つでリモートからコードを実行でき、CVSS は 9.8 です。影響するのは .NET Framework 3.5 と 4.6.2〜4.8.1 で、既定の構成の IIS / ASP.NET も含まれます。.NET 5 以降と .NET Core は対象外です。米国時間 12/9 から悪用が観測され、PoC も公開されています。Web シェルの設置、machineKey の窃取、ランサムウェアの試みが報告されており、JPCERT/CC は国内でも攻撃の通信と被害を確認しています。更新を当てて再起動したうえで、w3wp.exe から cmd や powershell が起動していないか、Temporary ASP.NET Files に不審なファイルが無いかを確認します。侵害を否定できなければ machineKey も入れ替えます。すぐに更新できない場合は、WAF のルールやアクセス制限で守ります。CISA は KEV に追加し、英国 NCSC も警告を出しました。（[JPCERT/CC](https://www.jpcert.or.jp/at/2026/at260039.html) / [Rapid7](https://rapid7.com/blog/post/etr-nemesiis-cve-2026-142748-critical-unauthenticated-remote-code-execution-in-microsoft-net-framework) / [UK NCSC](https://ncsc.gov.uk/news/active-exploitation-of-vulnerability-affecting-microsoft-net-framework-aspnet) / [SecurityWeek](https://securityweek.com/microsoft-nemesiis-vulnerability-exploited-within-hours-of-disclosure)）
- **⚠️ FortiManager / FortiAnalyzer の認証バイパス（CVE-2026-147577）が悪用**: 管理 GUI の脆弱性で、認証なしでコードやコマンドを実行されるおそれがあります。CVSS は 9.6 です。影響するのは 7.6.8 と 8.0.1〜8.0.2 で、修正版は 7.6.9 と 8.0.3 です。FortiManager で悪用が確認されており、侵害の痕跡として `/tmp/a_auth_keys.bak` が挙げられています。管理画面へのアクセスは信頼できる IP に限定しておきましょう。同じ日の月例公開では、FortiManager / FortiAnalyzer のパストラバーサル（CVE-2026-149137）、FortiWeb（CVE-2026-142383）、FortiAuthenticator（CVE-2026-149138）の重大な脆弱性も直っています。CISA は米国時間 12/10 に KEV へ追加しました。（[Fortinet](https://fortiguard.fortinet.com/psirt/FG-IR-26-290) / [BleepingComputer](https://bleepingcomputer.com/news/security/fortinet-warns-of-critical-fortimanager-flaw-exploited-in-attacks)）
- **⚠️ F5 BIG-IP APM の脆弱性（CVE-2026-145717）が悪用**: APM をプロビジョニングし VDI プロファイルを設定している場合に、認証なしで TMM 上でコードを実行される脆弱性です。BIG-IP 21.1.0 と 17.5.x / 17.1.x が影響を受け、ホットフィックスで修正されます。F5 が悪用を確認しています。F5 AI Guardrails の SSRF（CVE-2026-144435）も悪用されていますが、こちらは管理者権限と既定でない設定が必要です。更新と侵害調査が必要です。（[SecurityWeek](https://www.securityweek.com/f5-patches-exploited-big-ip-apm-ai-security-vulnerabilities/)）
- **⚠️ Cisco Secure Email Gateway の脆弱性（CVE-2026-131530）が悪用**: AsyncOS の Anti-Spam エンジンにあり、SMTP ヘッダーを細工したメールで、認証なしで root 権限のコードを実行されます。Anti-Spam エンジンを 3.13.3-118 以降に更新します（再起動は不要）。回避策はありません。侵害されていた場合は、アプライアンスの再構築（クラスターなら全台）と認証情報の入れ替えが必要です。（[Cisco](https://sec.cloudapps.cisco.com/security/center/content/CiscoSecurityAdvisory/cisco-sa-esa-code-inj-8zUTerfW) / [Help Net Security](https://www.helpnetsecurity.com/2026/12/10/cve-2026-131530-cisco-email-gateway-exploitation/)）
- **CISA が KEV に 6 件追加（米国時間 12/9）**: 上の .NET Framework、F5 の 2 件、Cisco Secure Email Gateway のほか、Linux カーネルの BPF reuseport の use-after-free（CVE-2026-52910）と WhatsApp for Android の IP アドレス漏えい（CVE-2026-23871）です。（[CISA](https://www.cisa.gov/news-events/alerts/2026/12/09/cisa-adds-six-known-exploited-vulnerabilities-catalog) / [Security Affairs](https://securityaffairs.com/205132/security/u-s-cisa-adds-whatsapp-linux-kernel-microsoft-net-framework-f5-and-cisco-secure-email-gateway-flaws-to-its-known-exploited-vulnerabilities-catalog.html)）
- **⚠️ HCP Terraform（旧 Terraform Cloud）でも不正アクセス、サービスを停止**: （「HashiCorp の侵害」の節も参照）12/8 の CI の侵害に続いて、HashiCorp はマネージドサービスの HCP Terraform 内で不正アクセスを確認し、サービスを止めました。セルフマネージドの製品は対象外です。その後の更新で、一部の顧客が影響を受けて個別に通知したとしています。この件は CI の侵害と同じセキュリティ情報（HCSEC-2026-64）にまとめて掲載されていますが、どうつながっているのかは説明されていません。利用者は、HashiCorp からの通知の有無を確認し、監査ログと公表された IoC を点検します。（[HashiCorp Status](https://status.hashicorp.com/incidents/01M9DS6RZCX399J3JDHHHVJ65W) / [Help Net Security](https://www.helpnetsecurity.com/2026/12/10/hashicorp-hcp-terraform-breach-service-suspended/)）
- **GitLab 19.6.3 / 19.5.10 / 19.4.12**: 30 件の脆弱性を修正しました。最も高いものは High です。Self-managed は更新しましょう。（[GitLab](https://docs.gitlab.com/releases/patches/patch-release-gitlab-19-6-3-released/)）
- **Atlassian の月例セキュリティ情報**: Jira、Confluence、Bitbucket など Data Center / Server 版の 7 製品が対象です。（[Canadian Centre for Cyber Security](https://cyber.gc.ca/en/alerts-advisories/atlassian-security-advisory-av26-1258)）
- 国内の公表
  - 学研: 「Gakken ID」のポータルの脆弱性を突かれ、未成年者を含む最大 2,625,279 件の情報が漏えいしました。グループ 9 社のサービスに影響しています（[発表](https://www.gakken.co.jp/ja/news/20269370289940480.html)）。
  - 全国銀行協会: 全国銀行個人信用情報センターの本人開示などのオンライン受付システムへの不正アクセスで、約 12.4 万人分の情報が漏えいした可能性があります（[発表](https://www.zenginkyo.or.jp/news/2026/n121001/)）。
  - 楽天証券: Web サイトで使っている KARTE への不正アクセスで、年代・性別など最大約 156.8 万件が漏えいしました（[発表](https://www.rakuten-sec.co.jp/web/info/info20261210-02.html) / [NHK](https://news.web.nhk/newsweb/na/nd-20261210de89902)）。11 月に公表した別件の不正アクセスとは異なる事案です。
  - テレビ朝日: 社内の業務システムに第三者がアクセスし、個人情報の一部が漏えいした可能性があります（[Security NEXT](https://www.security-next.com/194064)）。
  - そのほか、カカクコム（食べログの開発・検証環境）、フォーイット（afb）、GMO グローバルサイン・HD（レンタルサーバー WADAX）、Cygames（NHN テコラス経由）、国税庁（一部システムの停止）、理化学研究所（「富岳」などの停止）、東急レクリエーション（第 3 報）、カインズ、東京海上日動、JETRO なども公表しました。
- 海外
  - シンガポールのチャンギ空港: 支援系システムのクラウド環境が侵害され、約 170 万人分の予約に紐づく個人情報とパスポート情報が持ち出されました（[The Next Web](https://thenextweb.com/news/changi-airport-hack-passport-data-1-7-million-passengers)）。
  - 米 International Bancshares: 社員を装ったソーシャルエンジニアリングで外部のクラウドアカウントに侵入され、口座番号や SSN などが盗まれました（[The Record](https://therecord.media/texas-bank-cyberattack-ransomware)）。
  - 英国労働党: サイバー攻撃を受けてデジタルツールを停止しました（[The Record](https://therecord.media/uk-labour-party-cyberattack)）。
  - ドイツ警察: BlackSuit / Royal の後継とされる Chaos ランサムウェアの基盤を解体し、ウクライナで 4 人を逮捕しました（[The Record](https://therecord.media/germany-ransomware-blacksuit-chaos)）。

### 12/11（金）

- **⚠️ IIS の新たなゼロデイ（CVE-2026-105519）に緊急の更新**: （「Microsoft のサーバー製品への攻撃」の節も参照）Microsoft が米国時間 12/10 に定例外の更新を出しました。パスの同一性の判定に誤りがあり、認証なしでアクセス制限を回避されます。CVSS は 8.1 で、構成によってはコード実行に至ります。ASP.NET のフォーム認証と、設定ファイルによるアクセス制限を使うアプリが対象です。NemesIIS の調査中に見つかった別の脆弱性で、すでに悪用されています。定例外の更新には NemesIIS（CVE-2026-142748）の修正は含まれないので、12/8（米国時間）の .NET Framework の更新も別に当てる必要があります（Microsoft が 12/12 に案内を訂正）（Windows 11 24H2〜26H2 は KB5143579、Server 2025 は KB5143580、Server 2022 は KB5143584 など）。適用後は再起動が必要です。machineKey が盗まれていないかも確認します。IPA は 12/9 の注意喚起を更新してこの件を追加しました。（[BleepingComputer](https://www.bleepingcomputer.com/news/security/microsoft-releases-emergency-patch-for-new-iis-zero-day-exploited-in-attacks/) / [IPA](https://www.ipa.go.jp/security/security-alert/2026/1209-ms.html)）
- **CISA が KEV に 4 件追加（米国時間 12/10）**: IIS の CVE-2026-105519、FortiManager / FortiAnalyzer の CVE-2026-147577、TeamCity On-Premises の CVE-2026-136858（12/3 公表。先週の記事で触れたもの）、PAN-OS の CVE-2026-0342 です。PAN-OS の脆弱性は、SAML 認証プロファイルを使っている機器で、細工した SAML 応答によってメンテナンスモードでの再起動や内部サービスへのリクエストを起こされるものです。攻撃の試みが確認されています。修正版はアドバイザリで確認してください。（[CISA](https://www.cisa.gov/news-events/alerts/2026/12/10/cisa-adds-four-known-exploited-vulnerabilities-catalog) / [Palo Alto Networks](https://security.paloaltonetworks.com/CVE-2026-0342) / [BleepingComputer（TeamCity）](https://bleepingcomputer.com/news/security/critical-jetbrains-teamcity-flaw-exploited-to-hijack-build-agents)）
- **⚠️ Citrix NetScaler ADC / Gateway の Critical な脆弱性（CTX697390）**: 12 件（CVE-2026-141110〜141121）をまとめて修正しました。SDX（SVM）の管理 IP の認証バイパス（CVSS 9.4）や、Gateway / AAA 仮想サーバーなどのメモリ破壊（CVSS 9.3）が含まれ、CVE-2026-141120 は既定の構成でも影響します。修正版は 14.1-73.64 と 13.1-64.43（FIPS 版は 14.1-73.64 FIPS、FIPS / NDcPP 版は 13.1-37.296）です。悪用の有無は示されていませんが、NetScaler は過去に繰り返し狙われているので早めに更新しましょう。（[Citrix](https://support.citrix.com/external/article/CTX697390)）
- **⚠️ GitHub が 5 月の侵害の調査結果を更新、企業顧客のデータも流出**: 複製された内部リポジトリは当初の約 3,800 から約 4,300 に増えました。悪性の npm パッケージで盗まれたトークンから、悪性の Nx Console VS Code 拡張（18.95.0）が公開され、自動更新でこれを入れた社員の PC から gh CLI の OAuth トークンが盗まれた、という経緯です。漏れた顧客データは氏名や連絡先などの運用・管理系の情報で、顧客のリポジトリの中身は影響外としています。GHES の管理者は 5 月に案内された署名鍵の差し替えを済ませているか確認し、Nx Console 18.95.0 を入れた端末は 18.100.0 以上に更新して認証情報をすべてローテーションします。（[GitHub](https://blog.github.com/security/update-on-the-may-2026-github-security-incident/) / [The Hacker News](https://thehackernews.com/2026/12/github-confirms-enterprise-customer.html)）
- **⚠️ PyPI の「zotero-mcp-server」0.18.1 にマルウェア**: 週 1 万回以上ダウンロードされる MCP サーバーのパッケージです。メンテナーの GitHub アカウントから正規のリリースワークフローを通って公開されたため、provenance も有効でした。MCP サーバーの起動時に Windows / macOS 向けのバイナリを取りに行きます。MCP クライアントを再起動する前にこの MCP サーバーを無効にし、0.18.1 が入っていないか確認します。認証情報のローテーションは別のクリーンな端末から行います。（[Socket](https://socket.dev/blog/zotero-mcp-compromise)）
- **⚠️ 公開されたランサムウェアの作業サーバーから、侵害された FortiGate 238 台が判明（SOCRadar）**: 認証のかかっていないサーバー上に、27 か国の FortiGate 238 台の管理者セッションと、約 60 台分の設定ファイルが置かれていました。設定から VPN・ローカルユーザー・LDAP のパスワードを復号するスクリプトもありました。18 台では、不正な管理者アカウントを毎日作り直す Automation Stitch が仕込まれていました。最初の侵入経路は分かっていません。痕跡として、管理者アカウント「forticloud-sync」や、「Automatically Syncing」「Forticloud-Sync」という名前の Automation Stitch が挙げられています。FortiGate の管理者は、見覚えのない管理者アカウント、設定のエクスポート、Automation Stitch を確認し、侵害があれば機器の再構築と、管理者・VPN・LDAP の認証情報の入れ替えを行います。（[SOCRadar](https://socradar.io/blog/contracon-ransomware-the-gentlemen-krybit/) / [BleepingComputer](https://bleepingcomputer.com/news/security/exposed-ransomware-server-reveals-238-compromised-fortigate-firewalls)）
- **⚠️ Ledger の Bitcoin アプリの署名に欠陥、Taproot の利用者に資金の移動を呼びかけ**: SDK が乱数を必要な範囲に変換する処理に偏りがあり、署名を重ねると秘密鍵を導かれるおそれがあります。対象は Bitcoin アプリ 2.6.0 より前で、Taproot（bc1p）のアドレスから送金したことがあるアカウントです。受け取りだけの Taproot アカウントや、bc1q などの他の形式のアドレスは対象外で、リカバリーフレーズにも影響はないとしています。Ledger は悪用と整合する取引を約 1 BTC 分確認しています。2.6.0 に更新してから、新しいアカウント（できれば新しいリカバリーフレーズ）へ資金を移すよう求めています。日本時間の 12/12 未明には、Kaspa、Qtum など 7 つのアプリの修正も発表しました。更新は Ledger Wallet からだけ行い、更新を装う連絡には注意しましょう。（[Ledger](https://support.ledger.com/article/Ledger-security-update-Bitcoin-Taproot) / [The Block](https://theblock.co/news/business/2026-12-11-ledger-confirms-flaw-in-older-bitcoin-app-versions-urges-affected-taproot-users-to-move-funds-today-454711) / [The Hacker News](https://thehackernews.com/2026/12/ledger-urges-affected-users-to-move.html)）
- **米国の 17 州の失業保険システムが AI を使った攻撃を受け、少なくとも 7 州がポータルを停止（AP）**: テキサス州では、ログイン情報、振込先の口座、MFA の設定が書き換えられたとの利用者の報告があります。米労働省が州と連携して対応しています。（[BleepingComputer（テキサス州）](https://www.bleepingcomputer.com/news/security/texas-workforce-commission-down-for-days-amid-account-hijack-reports/) / [SecurityWeek](https://www.securityweek.com/ai-attacks-hit-at-least-17-states-unemployment-systems-and-7-take-portals-offline-ap-source-says/) / [The Record](https://therecord.media/dept-of-labor-coordinating-with-states-unemployment-incident)）
- 国内の公表
  - ⚠️ ブレイブソフト: イベント管理 SaaS「eventos」の管理画面が 12/7 深夜からパスワードの総当たり攻撃を受け、12/8 に管理者アカウントに不正ログインされました。管理画面に表示されていた接続キーを使って 74 社のイベント会員情報が取得され、最大約 198 万件が漏えいした可能性があります。カード番号とパスワードは含まれません。朝日放送など、利用企業の公表も続いています（[ブレイブソフト](https://bravesoft.co.jp/news/20261211/) / [eventos](https://eventos.tokyo/information/20261211/)）。
  - はてな: はてなブログの外部 URL を取得する機能で SSRF 対策を回避され、内部のサーバーに到達されました。通信中のセッション情報を読まれて 128 アカウントがなりすましの被害に遭い、最大 18,835 人の通信データが読まれた可能性があります。原因は 4 つの要因が重なったものと説明しています（[発表](https://hatena-announce.hatenastaff.com/entry/2026/12/11/163000)）。
  - サントリーホールディングス: 12/10 から起きていた出荷管理システムの障害がサイバー攻撃によるものだと明らかにしました。12/11 は酒類と清涼飲料を出荷できず、代替のシステムを用意して 12/12 から出荷を再開するとしています（[NHK](https://news.web.nhk/newsweb/na/nd-20261211de89948) / [NHK（再開）](https://news.web.nhk/newsweb/na/nd-20261211de90434)）。
  - 総務省: 統計データの利用申出システムで、認証ソフトウェアの脆弱性を悪用され、アカウント情報 2,274 件が漏えいしました（[ビジネス+IT](https://www.sbbit.jp/article/cont1/189233)）。
  - そのほか、西松屋チェーン（アプリ会員）、NTTPC（WebARENA）、NTT 西日本（証明書発行サービス）、イード（「レスポンス」などの会員情報）、楽天証券（11 月の事案の第 4 報）なども公表しました。
- 海外
  - Nestlé: 従業員情報と一部の消費者・取引先のデータにアクセスされたことを認めました。犯行を主張するグループやデータ量については確認していません（[SecurityWeek](https://www.securityweek.com/nestle-confirms-hackers-accessed-employee-and-consumer-data/)）。
  - 米 FBI の採用ポータル: 9 月の侵害で少なくとも 10 万人分の個人情報が漏えいしたと、下院議員が明らかにしました（[Federal News Network](https://federalnewsnetwork.com/cybersecurity/2026/12/hack-of-fbi-jobs-portal-compromised-personal-information-on-more-than-100000-people-lawmaker-says/)）。
  - 米サイバー軍: 関係者 2 人の話として、サイバー軍などの国防総省のシステムが外国の攻撃者に狙われたと報じられました。国防総省は、非機密の開発環境で不正の可能性がある活動を調べていると説明しただけで、機密ネットワークへの影響は無いとしています（未確認）（[Nextgov/FCW](https://www.nextgov.com/cybersecurity/2026/12/cyber-command-other-defense-department-systems-targeted-foreign-hackers-people-familiar-say/417722/)）。
  - Citizen Lab: タイの野党党首の端末から、iOS の更新後も残る機能を持つ Paragon のスパイウェアの新型を見つけました（[The Record](https://therecord.media/researchers-find-novel-paragon-spyware-persistent-snooping-thailand)）。

### 12/12（土）

- **⚠️ SECOM が発行した TLS / S/MIME 証明書の多くを 12/19 までに失効へ**: SECOM トラストシステムズの証明書発行システムで、シリアル番号を第三者が予測できる生成方法になっていました。CT ログを調べた研究者の指摘を受けて Mozilla から通知があり、Baseline Requirements に違反すると判断されたためです。秘密鍵が漏れたわけではなく、署名の安全性にも影響しません。対象は 2026-11-05 19:57（JST）より前に発行された TLS 証明書と、2026-11-05 22:00（JST）より前に発行された S/MIME 証明書で、JPRS の 6 つの CA、SECOM Passport for Web（OV / SR3.0。EV は対象外）、NII の UPKI（オープンドメイン CA）の計 13 の TLS 用 CA と、S/MIME 用の 2 つの CA です。11/30 時点で有効だった証明書は約 14.3 万件です。失効は **2026-12-19（土）** までに行われる予定で、差し替えないとブラウザーで警告が出たり HTTPS で接続できなくなったりします。NII は 12/12 未明に、UPKI の利用機関へ直ちに再発行と入れ替えを行うよう求めました。ACME クライアントを使っている場合は、鍵ペアを変えて強制的に更新します（certbot 1.20.0 以上なら `--force-renewal --no-reuse-key`、acme.sh なら `--force --always-force-new-domain-key`）。同じ鍵ペアのままでは新しい証明書を発行してもらえません。発行日時は `openssl s_client` などで notBefore（UTC）を見て確認できます。UPKI で期限までの差し替えが難しい場合は、12/15 12:00 までに NII へ連絡するよう案内されています。（12/21 追記）NII は 12/16 に、猶予は認められておらず、12/19 に失効する前提で準備するよう追記しました。（[SECOM](https://www.secomtrust.net/topics/2026/901277bb7b46884c55d60beaa938d94934c55b5a/) / [NII](https://certs.nii.ac.jp/news/20261212) / [Mozilla Bugzilla](https://bugzilla.mozilla.org/show_bug.cgi?id=2096366)）
- **NemesIIS の悪用後に AI フレームワークで machineKey を探す攻撃（Microsoft）**: （「Microsoft のサーバー製品への攻撃」の節も参照）Microsoft が米国時間 12/11 に、ASP.NET / IIS の 2 つの脆弱性（CVE-2026-142748 と CVE-2026-105519）の悪用状況と対策をまとめました。侵入後、エージェント型の攻撃フレームワーク「ARTEX」で ASP.NET の machineKey を探す例があるとしています。更新を当てて再起動するだけでは、盗まれた machineKey による侵入は防げません。侵害が疑われる場合は machineKey を入れ替え（Web ファームでは全ノードで同じ新しい鍵に）、設定に含まれるシークレットもローテーションします（The Hacker News は、ARTEX がデータベースの認証情報や接続文字列も探していたと伝えています）。サポートの切れたシステムは、ESU などサポートされる構成に移すか、更新できなければネットワークのアクセス制限や WAF で一時的に守るよう求めています。Huntress は、そうしたサイトをインターネットから切り離すよう勧めています。（[Microsoft](https://www.microsoft.com/en-us/security/blog/2026/12/11/critical-asp-net-iis-vulnerabilities-exploitation-mitigation-microsoft-defender-guidance/) / [The Hacker News](https://thehackernews.com/2026/12/nemesiis-hackers-use-artex-ai-to-hunt.html)）
- **⚠️ Vite の開発サーバーの脆弱性（CVE-2026-140097）が悪用され KEV に追加**: 開発サーバーのエスケープ処理の不備で、任意のファイルの読み取りとコード実行につながります。CVSS は 9.1 です。影響するのは `--host` や `server.host` でネットワークに公開している開発サーバーだけです。修正版は vite 8.3.7 / 8.2.5 / 8.1.7 / 7.3.8 / 6.4.6 と vite-plus 1.5.1 です。VulnCheck によると 12/1 から悪用されており、クラウド、Kubernetes、GitHub、AI サービスの認証情報が狙われています。Unit 42 は、攻撃後に C2 のインプラント（Havoc）が置かれた例を報告しています。CISA は米国時間 12/11 に KEV へ追加しました。開発サーバーを外部に公開しないこと、公開していた環境では認証情報のローテーションを検討することが大事です。（[The Hacker News](https://thehackernews.com/2026/12/hackers-exploit-critical-vite-flaw-to.html) / [CISA](https://www.cisa.gov/news-events/alerts/2026/12/11/cisa-adds-one-known-exploited-vulnerability-catalog)）
- **英国の決済代行 APEXX の侵害が航空会社などに波及**: Ryanair は約 50 万人の氏名・連絡先・予約番号が流出したと公表しました。決済情報は含まれません。Jet2（約 7.5 万人）や Virgin Atlantic（約 100 人）も影響を公表しています。Wizz Air も侵害を公表しましたが、APEXX との関係は確認されておらず、流出した項目について報道に食い違いがあります。予約番号を示して支払いを求めるフィッシングに注意が必要です。（[Security Affairs](https://securityaffairs.com/205313/data-breach/ryanair-confirms-500000-passengers-exposed-in-breach-at-payment-firm-apexx.html) / [Security Affairs（続報）](https://securityaffairs.com/205338/data-breach/ryanair-wasnt-alone-wizz-air-and-jet2-confirm-data-breaches.html)）
- **米 Avant の侵害で約 1,099 万人分の情報が流出**: オンライン融資の Avant がオレゴン州司法省に届け出た件数は 10,986,148 人です。4 月に委託先から盗まれた認証情報で侵入され、SSN や口座情報などが流出しました。（[SecurityWeek](https://www.securityweek.com/avant-data-breach-impacts-close-to-11-million-people/)）
- 国内の公表
  - オリエンタルランドなど: eventos への不正アクセスにより、「ファンダフル・ディズニー」の一部サービスやホテルウエディングなどの利用者情報が漏えいした可能性があります。件数は調査中で、パークチケットとホテル予約の情報は対象外です（[東京ディズニーリゾート](https://www.tokyodisneyresort.jp/attention/20261212/)）。
- 海外
  - 米 Principal Financial: 12/2 に攻撃を検知して顧客向けシステムを止め、1 週間以上アカウントにアクセスできない状態が続いています（[The Record](https://therecord.media/principal-investments-cyberattack-disruption-for-customers)）。
  - チェコ内務省: 攻撃を受けてネットワークをインターネットから切り離し、旅券や身分証の発行などを止めました（[The Record](https://therecord.media/cyberattack-hits-czech-interior-ministry)）。

### 12/13（日）

- **ANA が不正アクセスの試みを検知し、会員向けサービスを止める**: ANA は 12/12 から「システムの不具合」として ANA マイレージクラブの会員ページなどを止めていましたが、12/13 に一部のシステムへの不正アクセスの試みを確認したと公表しました。会員情報を守るための予防措置として、会員ページ（My Page）と関連するサイト・アプリを止めています。新規予約や予約の変更、マイルの積算、ANA SKY コインでの支払い、ANA Pay のログイン・チャージなどが使えず、国内貨物の予約・受付も全空港で止まっています。この時点で情報の漏えいは公表されていません。サービスの停止中は、ANA を名乗って再設定やログインを促すフィッシングに注意しましょう。（12/21 追記）会員向けサービスは 12/14 夜から順次再開し、個人情報の漏えいは無かったとしています（次週の記事を参照）。（[ANA](https://www.ana.co.jp/ja/jp/special-notice/001661.html) / [ANA Cargo](https://www.anacargo.jp/ja/news/ana_fly_cargo_227235.html) / [Impress Watch](https://www.watch.impress.co.jp/docs/news/2164360.html)）
- そのほか、一次情報で確認できた大きな発表はありませんでした。
