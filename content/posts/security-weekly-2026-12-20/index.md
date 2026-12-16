---
title: "セキュリティ週間まとめ (2026-12-14〜12-20)"
date: 2026-12-15T19:59:00+09:00
lastmod: 2026-12-17T04:48:00+09:00
draft: false
tags: ["セキュリティ", "不正アクセス", "ランサムウェア", "サプライチェーン"]
image: cover.png
author: "@yteraoka"
categories:
  - IT
description: |
  2026-12-14〜12-20 の IT セキュリティ情報のうち、一次情報で確認できたものをまとめました。
  （作成中）週の初めは、レンタルサーバーや Web サービスへの不正アクセスによる停止と、Akira ランサムウェアの摘発が目立ちました。12/15 には Microsoft 365 を悪用したなりすましメールの手口と、Apple の 27.3 系の更新が公表されています。12/16 は、vCenter の脆弱性の KEV 追加、SAP NetWeaver の SAML 認証回避の悪用、GitLab の緊急パッチ、Redis の GitHub アカウント乗っ取りと、企業の基盤や開発環境に関わる話題が続きました。
---

対象期間: 2026-12-14（月）〜 2026-12-20（日）（日本時間）

> この記事は週の間、毎日追記しています。12/21（月）に 1 週間分をまとめ直して完成版にします。

掲載の基準は次のとおりです。

- ベンダーや公的機関（JPCERT/CC、IPA、CISA、NIST など）の一次情報、被害を受けた組織自身の公表を基本にしています。
- 報道記事は、一次情報で裏付けが取れるものか、信頼できる媒体が独自に確認したものだけを使っています。噂や未確認の主張は載せません（触れる場合は未確認と明記します）。
- 日付は日本時間に換算した公表日です。米国時間の発表は、日本では翌日扱いになることが多いです。

## 今週のポイント

（作成中。日々の追記をもとに、週の終わりにまとめ直します）

- **国内の Web サービスで停止が相次ぐ。** 週の初めから、GMO インターネットのレンタルサーバー（お名前.com レンタルサーバー、ConoHa WING）と Wantedly が不正アクセスで全面停止しました。GMO は 12/15 夕方から新しいサーバーにバックアップを戻して順次再開し、ANA の会員サービスも 12/14 夜から再開しています。ヨドバシカメラはメールアドレス約 1,043 万件の流出を公表しました。
- **委託先や管理者の認証情報を足がかりにした侵入。** バロー HD は委託先から盗まれた管理者の認証情報でクラウドに入られ、従業員らの給与振込先などのべ約 14 万件が漏えいしました。コーセーも認証制御の不備で、肌解析の顔画像を含む情報が漏えいしています。
- **メール認証をすり抜けるなりすまし（SoftSeal）。** Microsoft 365 の機能を組み合わせて、SPF・DMARC・ARC の検査を通る偽メールが 100 以上のブランド名で送られていました。Microsoft は修正済みで、利用者の対応は不要としていますが、自社ドメインの DKIM・DMARC の設定を見直すきっかけになります。
- **Akira ランサムウェアのインフラを国際共同で摘発。** Europol や FBI などが 12/9 に実施した作戦の結果が 12/14 に公表されました。日本の警察庁も参加しています。
- **企業の基盤・開発環境を狙う動き。** CISA が 12/15（米国時間）に VMware vCenter Server と ONLYOFFICE Workspace の脆弱性を KEV に追加し、SAP NetWeaver の SAML 認証回避（CVSS 10.0、11 月に修正済み）の悪用も報告されました。開発側では、Redis のエンジニア 2 人の GitHub アカウントが乗っ取られて CI のシークレットを狙うワークフローが push され、GitLab は同梱の ExifTool の脆弱性で緊急パッチを出しています。
- **前週の NemesIIS・Vite の悪用が続く。** Etherscan が NemesIIS などの悪用によるサーバーの侵害を公表し、国内でもトレンドマイクロのパートナー向けサイトや千葉県立保健医療大学で被害が公表されました。Vite の開発サーバーからは AI コーディングツールの認証情報を盗むバックドアが見つかっています。

## ⚠️ 対応を確認したいもの

（作成中）

- **⚠️ SECOM が発行した TLS / S/MIME 証明書（JPRS、SECOM Passport for Web、NII UPKI など）**: 前週から続く件です。JPRS は、2026-11-05 23:00 より前に発行した有効な証明書を **12/19（土）0:00 までに** 再発行して入れ替えるよう求めています（実質的には 12/18 中が期限です）。ACME で ARI に対応したクライアントを使っている場合は自動で更新されるとしていますが、新しい証明書が実際に入っているかは確認しましょう。
- **⚠️ VMware vCenter Server（CVE-2026-123903）**: KEV に追加され、米連邦機関の期限は 12/18 と報じられています。Broadcom の VMSA-2026-0011 の修正版（9.1.2、9.0.2.0300、8.0 U3m、5.2.5）に更新します。回避策はありません。未修正のまま外部から届く状態だった場合は、見覚えのない SSO 管理者アカウントが作られていないかも確認します。
- **⚠️ ONLYOFFICE Workspace（Community Server、Mono 上で動かしている場合）**: 12.9.0 以降（Docker イメージは `onlyoffice/communityserver:12.9.0.1980` 以降）に更新し、Web シェルなどの痕跡を確認します。
- **⚠️ SAP NetWeaver AS ABAP で SAML 2.0 のログオンを使っている場合（CVE-2026-120017）**: SAP Note 3849308 を適用します。使っていなければ `/sap/saml2/` をインターネットから遮断します。11/10 以降も未適用で外部から届く状態だった場合は、DDIC や SAP* でのログオン、新しいユーザーや権限の変更が無いかを確認します。
- **⚠️ GitLab（Self-managed、18.7.0 以降）**: 19.6.4 / 19.5.11 / 19.4.13 に更新します。ソースからビルドしている場合は ExifTool も 13.68 以上にします。GitLab.com と GitLab Dedicated は対応済みです。
- **⚠️ Redis の APT リポジトリ、Docker イメージ、Terraform プロバイダーなどを使っている場合**: Redis からの公式な説明はまだありません。12/14 より前のバージョンに固定し、パッケージの署名鍵の変更に注意します。
- **⚠️ Mailbird Next（Windows 64 ビット版）**: 4.38.2 の公式インストーラーと自動更新にマルウェアが混入していました。4.39.1 以上へ更新し、ウイルス対策ソフトで全体をスキャンします。感染が見つかった場合は、別の端末からパスワードを変更し、セッションとアプリパスワードを無効にします。
- **⚠️ Vite の開発サーバーをネットワークに公開していた場合**: `/_sw_rpc` などの侵害の痕跡を調べ、見つかれば開発サーバーを止めて、`authorized_keys` の不審な鍵の削除、AI コーディングツールのセッションの無効化、環境変数や設定ファイルにあるシークレットのローテーションを行います。
- **⚠️ iPhone / iPad / Mac**: 12/14（米国時間）に iOS 27.3 などが公開され、100 件以上の脆弱性が修正されました。悪用は報告されていませんが、早めに更新します。旧系統の iOS 26.7.4 も出ています。
- **⚠️ MinIO などの S3 互換ストレージを自前で運用している場合（PickBucket）**: 署名付きアップロード URL を悪用して、バケット内の非公開ファイルを複製される問題です。修正版のある製品は更新し、修正の無い製品（アーカイブ済みのオープンソース版 MinIO など）は、URL に署名するキーの権限をアップロード先のフォルダーだけに絞ります。
- **お名前.com レンタルサーバー、ConoHa WING の利用者**: 12/15 夕方から順次再開しています。再開後のサーバーには 12/12 19:50 より前のバックアップが戻されるので、それ以降に更新した内容は反映し直します。顧客データへのアクセスの有無は調査中です。
- **自社ドメインのメール認証**: SoftSeal は Microsoft 側で修正済みですが、Microsoft はすべての送信ドメインでの DKIM 署名と、DMARC を quarantine / reject まで進めることを勧めています。
- **ヨドバシカメラ、Wantedly、ANA、コーセーなどの利用者**: 各社を名乗るフィッシングメールに注意します。

## 悪用が確認された脆弱性

（作成中）12/16 時点のまとめです。

| 日付（JST） | 製品 | CVE | 概要 |
| --- | --- | --- | --- |
| 12/16 | VMware vCenter Server | CVE-2026-123903 | vmdir の認証回避（CVSS 9.8）。KEV 追加 |
| 12/16 | ONLYOFFICE Workspace | CVE-2026-142119 | Mono 上で認証なしにコード実行。KEV 追加 |
| 12/16 | SAP NetWeaver AS ABAP | CVE-2026-120017 | SAML 2.0 の署名検証の欠如による認証回避（CVSS 10.0）。Onapsis が悪用を観測（KEV 未登録） |

- vCenter と ONLYOFFICE の KEV 追加日は 2026-12-15（米国時間）です。
- 前週に KEV に追加された .NET Framework の NemesIIS（CVE-2026-142748）と Vite（CVE-2026-140097）は、引き続き悪用の報告があります。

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
  - 米 RadNet: 医療画像の大手です。この 3 か月に 3 件の侵害があったと SEC に届け出ました。10 月は eRAD ソフトウェアの古い版の脆弱性を突かれ、12 月には子会社 DeepHealth のクラウド環境の侵害で一部の画像診断施設の業務が乱れています（[SEC への届出](https://www.sec.gov/Archives/edgar/data/790526/000168316826009451/radnet_8k.htm) / [SecurityWeek](https://www.securityweek.com/medical-imaging-giant-radnet-discloses-multiple-cybersecurity-incidents/)）。
  - Kazu ランサムウェア: ニュージーランドの患者ポータル Manage My Health への攻撃を捜査していたニュージーランド警察などが、運営者とみられるモロッコ国籍の人物を逮捕し、ドメインとサーバーを押収しました（[ニュージーランド警察](https://www.police.govt.nz/news/release/international-arrest-made-managemyheath-cyber-attack) / [SecurityWeek](https://www.securityweek.com/suspected-kazu-ransomware-operator-arrested-in-morocco/)）。
  - 米社会保障局（SSA）: 12/4 から州の失業保険システムへの攻撃が続いていることを受けて、州のシステムとの接続の一部を切りました。新たに失業給付を申請する人の手続きに影響するおそれがあります（[SecurityWeek（AP）](https://www.securityweek.com/social-security-administration-cuts-off-some-computer-connections-from-states-amid-cyberattacks/)）。
- 国内の公表（12/15 の更新で追加）
  - ラコステ ジャパン: 公式オンラインストアへの不正アクセスで、2011 年 5 月〜2026 年 11 月の購入者 26,701 人分の氏名・住所などが流出しました。うち 19,612 人分はカード番号の下 4 桁などのカード情報の一部を含み、8 件はセキュリティコードも流出しています。約 99% は 2011〜2013 年の注文で、古い購買データが残っていたことを不備として挙げています（[発表](https://www.lacoste.jp/important-annoucement)）。
  - 日本テレビ: 12/9 に一部の業務システムへの不正アクセスを確認し、システムを隔離しました。利用者 52 人のユーザー名や ID などが漏えいしましたが、視聴者のデータは含まれないとしています（[発表](https://info.ntv.co.jp/pressrelease/20261214.html)）。

### 12/15（火）

- **⚠️ Microsoft 365 を悪用し、メール認証を通る偽メールで 100 以上のブランドになりすまし（SoftSeal）**: Guardio Labs が報告した手口です。攻撃者は自分で用意した Microsoft 365 のテナントで、オンプレミス向けの受信コネクターと「コネクタの拡張フィルター」の仕組みを悪用し、偽の Received ヘッダーから SPF が通ったと判定させていました。その結果に Microsoft の ARC 署名が付くため、Gmail 側の検査も通ってしまいます。SPF レコードに `spf.protection.outlook.com` を含むドメインなら、どこでもなりすませた可能性があります。約 2 か月にわたって GitHub、Cisco、UBS などの名前で送られていました。Microsoft は 12/5 に問題を確認して修正し、12/10 にアドバイザリ ADV260002 を出しています。利用者側の対応は不要で、顧客のテナントやメールボックスへの不正アクセスは確認していないとしています。そのうえで、すべての送信ドメインで DKIM 署名を有効にし、DMARC を quarantine / reject まで進めるよう勧めています。（[Guardio](https://guard.io/labs/softseal---microsoft-365-flaw-let-attackers-forge-emails-from-major-brands) / [Microsoft ADV260002](https://msrc.microsoft.com/update-guide/vulnerability/ADV260002) / [The Hacker News](https://thehackernews.com/2026/12/microsoft-365-flaw-let-attackers-spoof.html) / [Help Net Security](https://www.helpnetsecurity.com/2026/12/15/microsoft-365-softseal-spoofing-phishing/)）
- **⚠️ Apple が iOS 27.3 などを公開、100 件以上の脆弱性を修正**: 米国時間 12/14 に、iOS / iPadOS 27.3、macOS Golden Gate 27.3 などと、旧系統の iOS / iPadOS 26.7.4 が公開されました。カーネルの脆弱性（CVE-2026-132409、CVE-2026-132463）のほか、アプリがプライバシー設定を回避できる問題やサンドボックスの外に出られる問題などを直しています。Apple のアドバイザリには、悪用されたものがあるとの記載はありません。（[Apple（macOS Golden Gate 27.3）](https://support.apple.com/en-us/150143) / [Apple（iOS 26.7.4）](https://support.apple.com/en-us/150141) / [Help Net Security](https://www.helpnetsecurity.com/2026/12/15/apple-27-3-software-updates/) / [Cyber Security News](https://cybersecuritynews.com/apple-ios-27-3-fixes-100-security-flaws/)）
- **⚠️ S3 互換ストレージ 30 製品以上で、署名付きアップロード URL から非公開ファイルを複製できる（PickBucket）**: Act Security の報告です。アプリが発行した正規のアップロード用の署名付き URL に `x-amz-copy-source` ヘッダーを足すと、サーバーが CopyObject として処理し、署名したキーの権限で、攻撃者が指定した非公開ファイルを自分のアップロード先に複製できてしまいます。AWS の S3 はこのリクエストを拒否しますが、MinIO、Supabase Storage、CoreWeave、Gcore などが影響を受け、Ceph と OpenStack Swift も似た仕組み（`X-Copy-From`）で影響を受けました。Supabase（v1.89.10）、Ceph、OpenStack などは修正済みですが、アーカイブ済みのオープンソース版 MinIO や NooBaa（Red Hat OpenShift Data Foundation）、JuiceFS の S3 ゲートウェイなどにはまだ修正がありません。URL に署名するキーの権限をアップロード先のフォルダーだけに絞ると防げたとしています。（[Help Net Security](https://www.helpnetsecurity.com/2026/12/15/act-security-pickbucket-flaw/)）
- **お名前.com レンタルサーバーと ConoHa WING が順次再開、新しいサーバーにバックアップから復元**: GMO インターネットは 12/15 夕方から、利用者ごとにメールで知らせながら再開を始めました。侵害された可能性のある環境は使わず、新しく作ったサーバーに、不正アクセスを受けた 12/12 19:50 より前のバックアップを戻します。メールサーバーへの不正アクセスの痕跡と、個人情報の漏えいは確認されていません。侵入経路と、利用者の Web・DB サーバー上のデータが見られたかどうかは調査中です。再開後はサイトを確認し、必要ならファイルをアップロードし直すよう求めています。（[GMO インターネット](https://internet.gmo/info/news/4/) / [ITmedia NEWS](https://www.itmedia.co.jp/news/article/2612/15/2000004026/)）
- **ANA の会員向けサービスが再開**: 12/14 21 時ごろから、マイページ、ANA Pay、特典航空券の予約・変更などを順次再開しました。12/13 に不正アクセスの試みを確認して止めていたもので、個人情報の漏えいは無かったとしています。ログインでエラーが出る場合はキャッシュの削除や再ログインを、12/12〜14 の搭乗で積算されなかったマイルは 12/16〜17 ごろからの事後登録を案内しています。国内貨物の新規予約は 12/15 の時点でまだ止まっています。（[ANA](https://www.ana.co.jp/ja/jp/special-notice/001661.html) / [Impress Watch](https://www.watch.impress.co.jp/docs/news/2165053.html)）
- 国内の公表
  - バロー HD: システムを管理する委託先から盗まれた管理者の認証情報で、12/8 にクラウド環境に入られました。従業員と退職者などののべ 140,536 件が漏えいし、一部には家族の氏名、給与の振込口座、雇用保険・健康保険・年金の番号も含まれます。12/9 に委託先からの連絡で侵入経路を断ち、岐阜県警と個人情報保護委員会に届け出ています。発表資料の日付は 12/14 です（[発表](https://valorholdings.co.jp/wp-content/uploads/2026/12/news20261214hd.pdf) / [NHK](https://news.web.nhk/newsweb/na/nd-20261215de91926)）。
  - コーセー: 「コスメデコルテ」などのオンラインカウンセリングのシステムが 12/8 夜から不正アクセスを受け、管理者だけができる操作を外部から実行されました。認証制御の不備が原因で、KOSE ID のメールアドレス 5,752 件、氏名・住所などの登録情報 5,727 件、2,958 人分の肌解析の顔画像 3,644 件などが漏えいしています。パスワードとカード情報は含まれません。12/10〜11 には、本人が頼んでいないパスワード再設定メールも送られていました（[発表](https://koseholdings.co.jp/ja/kose/urgent/10373/) / [NHK](https://news.web.nhk/newsweb/na/nd-20261215de92078)）。
  - クロスプラス: オンラインストアが 12/8〜9 に脆弱性を突かれ、顧客宛てのメールを読まれてパスワードの再発行に悪用されました。89,040 人分の情報（多くはメールアドレスのみ）が漏えいした可能性があります（[発表](https://www.crossplus.co.jp/wp/wp-content/uploads/2026/12/%E5%BD%93%E7%A4%BEEC%E3%82%B5%E3%82%A4%E3%83%88%E3%81%B8%E3%81%AE%E4%B8%8D%E6%AD%A3%E3%82%A2%E3%82%AF%E3%82%BB%E3%82%B9%E3%81%AB%E3%82%88%E3%82%8B%E5%80%8B%E4%BA%BA%E6%83%85%E5%A0%B1%E6%BC%8F%E3%81%88%E3%81%84%E3%81%AB%E9%96%A2%E3%81%99%E3%82%8B%E3%81%8A%E8%A9%AB%E3%81%B3%E3%81%A8%E3%81%8A%E7%9F%A5%E3%82%89%E3%81%9B.pdf)）。
- 海外
  - Mitel: 悪用が続いている MiCollab と MiVoice Business SVI の脆弱性（CVE-2026-133275 など 5 件。KEV 登録済み）について、修正版はまだ無く、12/10 に改訂した設定強化スクリプトの適用を求めています（[Mitel](https://www.mitel.com/support/security-advisories/mitel-product-security-advisory-misa-2026-0015) / [The Hacker News](https://thehackernews.com/2026/12/mitel-issues-revised-micollab-hardening.html)）。
- 国内の公表（12/17 の更新で追加）
  - トレンドマイクロ: パートナー企業向けのサイト（パートナーポータル）を動かす IIS サーバー 1 台が NemesIIS（CVE-2026-142748）を悪用した攻撃を受け、利用者の氏名、会社名、メールアドレス、ユーザー名、ログイン用のパスワードが漏えいしました。パスワードはすべてリセット済みで、同じパスワードを他のサービスで使っている場合は変更するよう求めています（[発表](https://www.trendmicro.com/ja_jp/about/announce/announces-20261215-01.html) / [ITmedia NEWS](https://www.itmedia.co.jp/news/article/2612/16/2000004061/)）。
  - 千葉県立保健医療大学: 12/14 に教務システムのサーバーでマルウェアが見つかり、システムを止めました。IIS への攻撃による不正アクセスとしており、2001 年度以降に入学した卒業生と保護者の個人情報が漏えいした可能性があります。NemesIIS との関係は公表されていません（[発表](https://www.pref.chiba.lg.jp/hoidai/sotsugyose/system-sotsugyose-information.html)）。
  - コロプラ: SaaS 管理サービス「ジョーシス」への不正アクセス（12/4 公表）で盗まれた認証情報が悪用され、一部の業務端末で不正なプログラムが動きました。社員名を含む社内ファイルの名前 146 件が漏れましたが、ファイルの中身やゲームの顧客情報は含まれないとしています（[発表](https://colopl.co.jp/news/other/2026121502.php) / [ITmedia NEWS](https://www.itmedia.co.jp/news/article/2612/16/2000004065/)）。
- 海外（12/17 の更新で追加）
  - iOS のサンドボックス回避「hotd0g」: 研究者が、iOS 15.0〜27.3 RC でアプリが他のアプリのデータを読み書きできるようになる未修正の脆弱性の PoC を GitHub で公開しました。7 月に Apple に報告したものの修正されないままだったとしています。端末上でアプリを動かす必要があり、遠隔から悪用できるものではありません。悪用の報告は無く、Apple からの修正も 12/16 時点で出ていません。信頼できないアプリを入れないことが当面の対策です（[CyberInsider](https://cyberinsider.com/hotd0g-ios-sandbox-escape-zero-day-exploit/)）。

### 12/16（水）

- **⚠️ CISA が VMware vCenter Server と ONLYOFFICE Workspace の脆弱性を KEV に追加**: 米国時間 12/15 の追加です。vCenter の CVE-2026-123903（CVSS 9.8）は、SSO の土台になっている VMware Directory Service（vmdir）の認証回避で、ネットワークから vCenter に届けば悪用できます。Broadcom は 11/24 に VMSA-2026-0011 で修正版（9.1.2、9.0.2.0300、8.0 U3m、VCF 5.x 向けの 5.2.5）を出しており、回避策はありません。BleepingComputer によると、11 月末に不正な SSO 管理者アカウントを作り、SAML や Kerberos の鍵などを盗んだ攻撃が報告されています。ONLYOFFICE Workspace（Community Server）の CVE-2026-142119 は、Mono 上で動く 12.9.0 より前の版で、認証なしにコードを実行される問題です。10 月には悪用が始まっていたとされます。12.9.0 以降に更新します。米連邦機関の対応期限は 12/18 と報じられています。（[CISA](https://www.cisa.gov/news-events/alerts/2026/12/15/cisa-adds-two-known-exploited-vulnerabilities-catalog) / [BleepingComputer](https://bleepingcomputer.com/news/security/cisa-warns-of-critical-vmware-vcenter-server-flaw-exploited-in-attacks)）
- **⚠️ SAP NetWeaver の SAML 認証回避（CVE-2026-120017、CVSS 10.0）の悪用を Onapsis が確認**: SAP NetWeaver AS ABAP / ABAP Platform の SAML 2.0 サービスプロバイダーが、受け取った SAML 応答の署名を確かめない問題です。存在するユーザー名さえ分かれば、そのユーザーとしてログオンできます。SAP は 11/10 の Patch Day に SAP Note 3849308 で修正していますが、Onapsis は 12 月の第 2 週から、署名の無い偽の SAML 応答で DDIC や SAP* になりすまそうとする自動化された攻撃を観測しました。公開されたエクスプロイトは無く、攻撃者は専用のツールを用意しているとみられます。回避策は無いので Note を適用し、SAML を使っていないシステムでは `/sap/saml2/` を外部から遮断します。未適用のまま外部から届く状態だった場合は、特権アカウントでのログオンや、ユーザー・権限の変更を調べます。（[Onapsis](https://onapsis.com/blog/cve-2026-120017-sap-netweaver-saml-auth-bypass/) / [The Hacker News](https://thehackernews.com/2026/12/hackers-exploit-cvss-100-sap-netweaver.html)）
- **⚠️ GitLab が緊急パッチ 19.6.4 / 19.5.11 / 19.4.13 を公開（同梱の ExifTool の脆弱性）**: 米国時間 12/15 の公開です。GitLab に同梱されている ExifTool 13.20〜13.67 に、細工した画像のメタデータに含まれる Perl コードを実行してしまう脆弱性（CVE-2026-151084、GitLab の評価は Critical）があり、条件によっては GitLab 上でコードを実行されるおそれがあります。影響を受けるのは 18.7.0 以降の CE / EE です。公式のパッケージとコンテナイメージには修正版の ExifTool が入っています。ソースからビルドしている場合は ExifTool も 13.68 以上にします。GitLab.com と GitLab Dedicated は対応済みで、悪用は報告されていません。GitLab は攻撃の試みを見つけるための検知ルールも公開しています。（[GitLab](https://docs.gitlab.com/releases/patches/patch-release-gitlab-19-6-4-released/) / [窓の杜](https://forest.watch.impress.co.jp/docs/news/2165126.html)）
- **⚠️ Redis のエンジニア 2 人の GitHub アカウントが乗っ取られ、シークレットを抜き出すワークフローが push される**: 12/14 18:45〜19:00（UTC）に、RediSearch、RedisJSON、memtier_benchmark など 9 つのリポジトリに、動作確認用の 1 件に続いて、CI のシークレットをログやブランチに書き出すワークフロー 26 件が push されました。12/16 に Aikido が公表し、StepSecurity が経緯を整理しています。memtier_benchmark のビルド環境には、packages.redis.io の APT リポジトリに署名する鍵が読み込まれていました。ほかにも AWS のアップロード用の鍵、GitHub App の秘密鍵、PyPI や crates.io、Docker Hub の認証情報などが読める状態だったとされます。改ざんされたパッケージやイメージは見つかっていませんが、Redis からの公式な説明はまだありません。アカウントが乗っ取られた経路も分かっていません。両社は、Redis のパッケージやイメージ、Terraform プロバイダーを 12/14 より前の版に固定し、署名鍵の変更に注意するよう勧めています。自分のリポジトリでも、公開用の環境にブランチの制限やレビューを設定し、公開用の認証情報を environment か OIDC に移すと、同じような被害を防げます。（[Aikido](https://www.aikido.dev/blog/redis-github-accounts-compromised) / [StepSecurity](https://www.stepsecurity.io/blog/redis-ci-account-compromise-timeline) / [The Hacker News](https://thehackernews.com/2026/12/two-redis-engineers-github-accounts.html)）
- 国内の公表
  - 伊藤忠テクノソリューションズ（CTC）: クラウドサービス「StageCrew」の環境に 12/12 早朝、不審な IP アドレスから不正アクセスがあり、サービス内に保存していた認証情報の一部が漏えいしました。同じ IP アドレスから顧客の別のシステムへのアクセスもありました。サービスは全面停止しており、顧客に認証情報の変更を求めています。侵入経路は調査中です（[発表](https://www.ctc-g.co.jp/news/release/20261216-02206.html)）。
  - 東洋大学: 委託先が運営する「高校教員マイページ」のサーバーに不正アクセスがあり、約 1,700 校の高校教員約 4,500 人のメールアドレス、パスワード、氏名などと、高校ごとの入試結果の情報が漏えいした可能性があります。受験生や生徒の個人情報は含まれないとしています。同じパスワードを他のサービスで使っている場合は変更するよう求めています（[発表](https://www.toyo.ac.jp/news/20261216-20828.html)）。
- 海外
  - 米 Allstate: 11 月から続いたシステム障害の原因を「AI を使ったサイバー攻撃」と判断したと SEC に届け出ました（12/15 付）。顧客対応や新規契約に影響が出ましたが、保険金の請求とロードサービスは続けられたとしています。データが盗まれたかどうかは明らかにしていません（[SEC への届出](https://www.sec.gov/Archives/edgar/data/0000899051/000089905126000166/all-20261215.htm)）。
