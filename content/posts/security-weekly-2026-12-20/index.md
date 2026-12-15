---
title: "セキュリティ週間まとめ (2026-12-14〜12-20)"
date: 2026-12-15T19:59:00+09:00
draft: false
tags: ["セキュリティ", "不正アクセス", "ランサムウェア"]
image: cover.png
author: "@yteraoka"
categories:
  - IT
description: |
  2026-12-14〜12-20 の IT セキュリティ情報のうち、一次情報で確認できたものをまとめました。
  （作成中）週の初めは、レンタルサーバーや Web サービスへの不正アクセスによる停止と、Akira ランサムウェアの摘発が目立ちました。
---

対象期間: 2026-12-14（月）〜 2026-12-20（日）（日本時間）

> この記事は週の間、毎日追記しています。12/21（月）に 1 週間分をまとめ直して完成版にします。

掲載の基準は次のとおりです。

- ベンダーや公的機関（JPCERT/CC、IPA、CISA、NIST など）の一次情報、被害を受けた組織自身の公表を基本にしています。
- 報道記事は、一次情報で裏付けが取れるものか、信頼できる媒体が独自に確認したものだけを使っています。噂や未確認の主張は載せません（触れる場合は未確認と明記します）。
- 日付は日本時間に換算した公表日です。米国時間の発表は、日本では翌日扱いになることが多いです。

## 今週のポイント

（作成中。日々の追記をもとに、週の終わりにまとめ直します）

- **国内の Web サービスで停止が相次ぐ。** 週の初めから、GMO インターネットのレンタルサーバー（お名前.com レンタルサーバー、ConoHa WING）と Wantedly が不正アクセスで全面停止し、ANA の会員サービス停止も続いています。ヨドバシカメラはメールアドレス約 1,043 万件の流出を公表しました。
- **Akira ランサムウェアのインフラを国際共同で摘発。** Europol や FBI などが 12/9 に実施した作戦の結果が 12/14 に公表されました。日本の警察庁も参加しています。
- **前週の NemesIIS・Vite の悪用が続く。** Etherscan が NemesIIS などの悪用によるサーバーの侵害を公表し、Vite の開発サーバーからは AI コーディングツールの認証情報を盗むバックドアが見つかっています。

## ⚠️ 対応を確認したいもの

（作成中）

- **⚠️ SECOM が発行した TLS / S/MIME 証明書（JPRS、SECOM Passport for Web、NII UPKI など）**: 前週から続く件です。JPRS は、2026-11-05 23:00 より前に発行した有効な証明書を **12/19（土）0:00 までに** 再発行して入れ替えるよう求めています（実質的には 12/18 中が期限です）。ACME で ARI に対応したクライアントを使っている場合は自動で更新されるとしていますが、新しい証明書が実際に入っているかは確認しましょう。
- **⚠️ Mailbird Next（Windows 64 ビット版）**: 4.38.2 の公式インストーラーと自動更新にマルウェアが混入していました。4.39.1 以上へ更新し、ウイルス対策ソフトで全体をスキャンします。感染が見つかった場合は、別の端末からパスワードを変更し、セッションとアプリパスワードを無効にします。
- **⚠️ Vite の開発サーバーをネットワークに公開していた場合**: `/_sw_rpc` などの侵害の痕跡を調べ、見つかれば開発サーバーを止めて、`authorized_keys` の不審な鍵の削除、AI コーディングツールのセッションの無効化、環境変数や設定ファイルにあるシークレットのローテーションを行います。
- **お名前.com レンタルサーバー、ConoHa WING の利用者**: 12/13 から全サーバーが止まっています。復旧の時期と影響範囲は公式の案内で確認します。
- **ヨドバシカメラ、Wantedly の利用者**: ヨドバシカメラや Wantedly を名乗るフィッシングメールに注意します。

## 悪用が確認された脆弱性

（作成中）12/14 時点で、今週 KEV に新たに追加された脆弱性はありません。前週に KEV に追加された .NET Framework の NemesIIS（CVE-2026-142748）と Vite（CVE-2026-140097）は、引き続き悪用の報告があります。

## 日別の記録

### 12/14（月）

- **⚠️ お名前.com レンタルサーバーと ConoHa WING が不正アクセスで全サーバーを停止**: GMO インターネットが運営する 2 つのレンタルサーバーサービスです。12/12 19:50 ごろ一部の Web サーバーへの不審なアクセスを検知し、12/13 13:20 ごろから両サービスの全サーバーを止めました。12/14 の案内では、第三者による不正アクセスを確認したとしています。メールの送受信は 12/13 19:00 ごろから順次再開しましたが、12/14 の時点で Web サイトの表示、SSH / FTP、Web メール、phpMyAdmin、コントロールパネルは使えず、再開の見込みは出ていません。侵入経路と、サーバー上の顧客データが見られたかどうかは調査中です。管理している会員情報の漏えいは確認していないとしています。前週にも GMO グローバルサイン・HD のレンタルサーバー WADAX への不正アクセスが公表されています。（[お名前.com](https://www.onamae.com/news/article/11706/) / [ConoHa WING](https://www.conoha.jp/wing/news/?ap=2015055098) / [INTERNET Watch](https://internet.watch.impress.co.jp/docs/news/2164487.html)）
- **Wantedly が不正アクセスで全サービスを停止、GitHub にも侵入される**: 12/13 10:06 からの約 36 分間に、サーバーの一部機能の脆弱性を突かれてシステムの認証情報を盗まれ、クラウド上のデータにアクセスされました。同じ日の 15:00 ごろには、盗まれた認証情報で GitHub にもアクセスされています。14:08 に Wantedly、Wantedly People、Wantedly Hire、Engagement Suite、Mendy の全サービスと本番データベースを止めました。12/14 の第 3 報では、Wantedly People の勤務先・役職約 6,100 件、氏名とメールアドレス約 5,500 件、Wantedly Hire の担当者の氏名 3,540 件などが流出したとしています。クレジットカード番号は含まれません。Wantedly Hire は 12/18〜21 ごろ、Wantedly の Web 版は 12/20〜22 ごろの再開を見込んでいます。（[Wantedly 第 3 報](https://wantedlyinc.com/notice/3.html) / [INTERNET Watch](https://internet.watch.impress.co.jp/docs/news/2164410.html)）
- **ヨドバシカメラがメールアドレス約 1,043 万件の流出を公表**: 外部サービスと連携するためのシステムに 11/18〜12/6 の間、不正アクセスを受け、10,432,119 件のメールアドレスが流出しました。12/10 に検知してシステムを止め、連携を無効にしています。氏名、住所、電話番号、パスワード、クレジットカード情報は含まれないとしています。メールマガジンの配信を止め、送信元を確認しやすくする BIMI の導入を進めるそうです。同社を名乗るフィッシングメールに注意しましょう。（[ヨドバシカメラ](https://global.yodobashi/announcement/2382/) / [Impress Watch](https://www.watch.impress.co.jp/docs/news/2164608.html)）
- **ANA の会員サービスの停止が続き、物流にも影響が拡大**: 12/12 から止めている ANA マイレージクラブの会員向けサービスは、12/14 の時点でも再開の見込みが出ていません。特典航空券の予約や変更、マイルの自動積算、ANA Pay のログインやチャージなどが使えず、通常の予約やオンラインチェックインはログアウトした状態で行うよう案内しています。会員情報の漏えいは確認されていません。ANA Cargo の国内貨物の予約・受付も全空港で止まっており、ヤマト運輸、佐川急便、日本郵便、日本通運が、航空便を使う地域で配達の遅れが出ると相次いで告知しました。（[ANA](https://www.ana.co.jp/ja/jp/special-notice/001661.html) / [週刊アスキー](https://weekly.ascii.jp/elem/000/004/460/4460659/) / [LNEWS](https://www.lnews.jp/2026/12/s1214702.html)）
- **Akira ランサムウェアのインフラを国際共同で摘発、日本の警察庁も参加**: 「Operation Dystopia」として 12/9 に実施され、12/14 に公表されました。300 以上のサーバーとドメインを差し押さえ・無害化し、300 万ドル以上の暗号資産などを押収しています。ルーマニアでは、Akira に防弾ホスティングを提供していたとされるウクライナ国籍の人物が拘束されました。当局によると、Akira の被害を受けた組織は 1 万 2,000 以上にのぼります。警察庁も捜査に加わっており、報道によると国内でも 49 社が被害に遭っていました。ただし、BleepingComputer によるとリークサイトはまだ動いており、活動が止まったわけではありません。（[Europol](https://www.europol.europa.eu/media-press/newsroom/news/ransomware-group-akira-targeted-in-global-operation) / [The Record](https://therecord.media/akira-ransomware-takedown) / [BleepingComputer](https://www.bleepingcomputer.com/news/security/akira-ransomware-disrupted-in-global-takedown-of-300-servers-domains/) / [産経新聞](https://www.sankei.com/article/20261214-IW2VAUWIVFMPRJ2O44FVE47N4E/)）
- **⚠️ Mailbird Next の公式インストーラーにマルウェアが混入**: Windows 64 ビット版の 4.38.2（11/19 リリース）の公式インストーラーと自動更新の一部が改ざんされ、PC に外部から入り込めるようにするマルウェアが含まれていました。正規版と改ざん版でバージョン番号が同じなので、番号だけでは見分けられません。Mailbird は週末に告知を出し、4.39.1 以上への更新、ウイルス対策ソフトでのスキャン、感染していた場合のパスワード変更と OS の再インストールを勧めています。攻撃者が実際にアクセスしたかどうかは分からないとしています。Mac 版とモバイル版は影響を受けません。（[Mailbird](https://nextsupport.getmailbird.com/hc/en-us/articles/45749954894359-Security-notice-Mailbird-Next-for-Windows-4-38-2) / [The Hacker News](https://thehackernews.com/2026/12/malware-found-in-official-mailbird.html) / [CyberInsider](https://cyberinsider.com/mailbird-windows-installer-supply-chain-attack/)）
- **NemesIIS の被害が続く、Etherscan もサーバーの侵害を公表**: イーサリアムのブロックチェーンエクスプローラー Etherscan が、前週に公開された NemesIIS（CVE-2026-142748）と IIS2Bleed（CVE-2026-145705）の悪用で一部のサーバーが侵害されていたと公表しました。パッチを当て、鍵と認証情報を入れ替えています。影響範囲は調査中です。NemesIIS については、Sophos などがランサムウェア（Weaxor、.sorry）につながった例を、Infrawatch が米国の政府機関 65 組織のサーバーに Web シェルが置かれた例を報告しています（いずれも米国時間 12/11〜12 の報告）。月例更新と 12/11 の定例外の更新を当てて再起動し、侵害を否定できない場合は machineKey を入れ替えるという対応は前週と変わりません。（[Etherscan](https://status.etherscan.io/incidents/q6ybsk24b2rw) / [The Hacker News](https://thehackernews.com/2026/12/etherscan-says-attackers-exploited.html) / [SecurityWeek](https://www.securityweek.com/us-government-servers-hacked-via-nemesiis-flaw-in-ai-driven-attacks/) / [Help Net Security](https://www.helpnetsecurity.com/2026/12/14/nemesiis-attacks-escalate-to-ransomware/)）
- **⚠️ Vite の脆弱性を悪用し、AI コーディングツールの認証情報を盗むバックドア**: 前週 KEV に追加された Vite の開発サーバーの脆弱性（CVE-2026-140097）について、Lupovis が新たな攻撃を報告しました。公開された開発サーバーに `/_sw_rpc` という隠しエンドポイントを仕込み、Claude Code、Codex、Gemini CLI などの認証情報や `~/.aws`、`~/.kube/config`、`.env` ファイルを狙います。パスワードなしの sudo や Docker ソケット経由で権限を上げ、SSH 鍵も置いていきます。開発サーバーを `--host` などでネットワークに公開していた場合は、痕跡の確認とシークレットのローテーションが必要です。（[Lupovis](https://www.lupovis.io/blog/vite-sw-rpc-backdoor-claude-codex-antigravity) / [The Hacker News](https://thehackernews.com/2026/12/attackers-exploit-critical-vite-bug-to.html)）
- **英国が FSB の部隊による国内エネルギー組織への攻撃を公表し、制裁**: 英国政府は、6 月に国内のエネルギー関連組織が受けたサイバー攻撃について、ロシア連邦保安庁（FSB）の通信傍受部門「Center 16」による可能性が極めて高いと発表し、同部門を制裁対象に加えました。影響は限定的で、エネルギーの供給には響かなかったとしています。2025 年 12 月のポーランドの電力網への攻撃も同じ部隊によるものとしています。（[The Record](https://therecord.media/uk-blames-fsb-for-energy-cyberattack) / [英国の制裁リスト](https://search-uk-sanctions-list.service.gov.uk/designations/CYB0130/Entity)）
- 海外
  - Deloitte: 米国の従業員の給与関連データに第三者がアクセスしました。氏名、社会保障番号、銀行口座番号、報酬などが含まれる可能性があり、12/11 付で通知を始めています。人数は公表していません（[Help Net Security](https://www.helpnetsecurity.com/2026/12/14/deloitte-breach-exposes-employees-bank-account-numbers-compensation-details/) / [通知の文面](https://oag.ca.gov/system/files/Sample%20Consumer%20Notice%201_Redacted.pdf)）。
