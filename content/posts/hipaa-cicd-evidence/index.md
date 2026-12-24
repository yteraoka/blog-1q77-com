---
title: "HIPAA 対応 CI/CD の事例に学ぶ、署名の強制と監査証跡の残し方"
date: 2026-12-24T21:00:00+09:00
draft: false
tags: ["CI/CD", "Security", "サプライチェーン", "Kubernetes", "GitHub Actions"]
image: cover.png
author: "@yteraoka"
categories:
  - IT
description: |
  HIPAA の対象となる環境の CI/CD を作り直した事例の記事を紹介する。イメージに署名し、Kubernetes の入口で検証し、判定の記録を 7 年間残す構成。
  元の記事では触れられていない、Gatekeeper のデフォルト設定などの注意点も公式ドキュメントで確認した。
---

医療情報を扱う環境の CI/CD を作り直した事例の記事を読みました。

[Rebuilding a HIPAA CI/CD pipeline: signed promotion, OPA admission, and audit-grade evidence](https://dev.to/stonebridgetechsolutions/rebuilding-a-hipaa-cicd-pipeline-signed-promotion-opa-admission-and-audit-grade-evidence-39p3)

2026 年 6 月に、構築を担当した Stonebridge Tech Solutions が公開したものです。
HIPAA は、米国で医療情報の保護を定めた法律です。
とはいえ、紹介されている考え方は、監査を受けるシステムなら業種を問わず参考になります。

先に要点をまとめておきます。

- 署名は、付けるだけでは意味がない。**デプロイ先のクラスターで検証し、通らないものを拒否** して初めて効く
- スキャンの結果や拒否の記録は、**後から書き換えられない場所に、監査で必要な期間より長く** 残す
- パイプラインを再利用可能なワークフローにして、**ルールを守ることを人の注意力に頼らない**
- ただし、同じ構成をまねるなら注意が必要。**Gatekeeper は単体では Cosign の署名を検証できず、デフォルトでは障害時に検証なしで通してしまう**

最後の点は元の記事には書かれておらず、私が公式ドキュメントで確認した内容です。

> 2026-12-24 時点で、元の記事と各製品の公式ドキュメントを読んでまとめたものです。この構成を実際に動かしてはいません。
> 元の記事は支援会社による自社の事例紹介で、顧客名は伏せられています。設定ファイルやコードも載っていません。

## 何が問題だったのか

舞台は、AI の SaaS を提供する会社です。
本番環境は Amazon EKS に移行済みで、ネットワークや権限の境界も整備されていました。
ところが、そこにデプロイする CI/CD は古いままでした。

| 状況 | 困ること |
|---|---|
| イメージに署名していない | 本番のイメージが、正規のパイプラインで作られたと証明できない |
| EKS 側でポリシーを強制していない | 何でもデプロイできてしまう |
| スキャンの結果は Slack に流すだけ | エンジニアがチャンネルをミュートしていて、誰も見ていない |
| 監査の証跡は GitHub Actions のログだけ | 90 日で消える。監査の対象期間より短い |

3 つ目と 4 つ目は、心当たりのある人も多いのではないでしょうか。
スキャンもログの出力も「やっている」けれど、役に立つ状態ではなかったわけです。

ちなみに、GitHub Actions のログの保持期間は、[プライベートリポジトリなら最長 400 日まで延ばせます](https://docs.github.com/en/organizations/managing-organization-settings/configuring-the-retention-period-for-github-actions-artifacts-and-logs-in-your-organization)。
それでも、数年分の証跡を残す場所にはなりません。

## どう作り直したのか

方針は 3 つです。

1. 本番に届くすべてのイメージに、ソースのコミットまでたどれる **来歴** を付ける
2. ポリシーに合わないものは、**クラスター自身が拒否** する
3. すべての判定とスキャンの結果を、**書き換えられない場所** に送る

全体の流れは次のようになっています。

| 段階 | 使っているもの | 内容 |
|---|---|---|
| ビルド | GitHub Actions、Syft | イメージと SBOM (含まれるソフトウェアの一覧) を作る |
| スキャン | Trivy、Semgrep | しきい値を超えたらビルドを失敗させる |
| 署名 | Cosign、AWS KMS | イメージに署名し、SLSA Level 3 の来歴を付ける |
| デプロイ時の検証 | OPA Gatekeeper | 有効な署名がないイメージの Pod を拒否する |
| 証跡の保存 | S3 Object Lock | 各段階の結果を JSON で送り、7 年間保持する |
| 監査 | Athena | 監査人がクエリで証跡を調べる |

[SLSA](https://slsa.dev/) は、ソフトウェアがどう作られたかをどれだけ信頼できるか、段階で示す枠組みです。

## 参考になったところ

### 署名は、検証するところまでで 1 つの対策

元の記事が特に強調しているのがここです。
署名の強さは、使う側での検証の強さで決まります。

CI の中でどれだけ厳しくチェックしても、別の経路で作ったイメージを直接デプロイできるなら、すり抜けられます。
クラスターの入口で検証すれば、どこから来たイメージでも同じ基準で判定できます。

拒否した記録も証跡として残しています。
「署名のないイメージは動かせません」と説明するだけでなく、**実際に拒否した記録** を見せられるのは、監査では強い材料になりそうです。

### 証跡は、使う場面から逆算する

証跡は、ただ溜めるだけではありません。
監査でよく聞かれる質問に答えるクエリを、あらかじめ Athena に用意しています。

- この期間に、有効な署名付きで本番に出たイメージはどれか
- 新しい依存を追加したデプロイはどれか
- 拒否されたデプロイはどれか
- 特定の脆弱なコンポーネントを含む SBOM はどれか

最後のものは、監査だけでなく、脆弱性が公表されたときの調査にも使えます。

### 通知を減らして、見るものを絞る

ミュートされていた Slack チャンネルの扱いも変わりました。
しきい値を超えたものはビルドを止め、それ以外は重複を除いて証跡に記録します。

**止めるか、記録するか** のどちらかにして、「誰かが見てくれるはずの通知」をなくしたわけです。
監査を受けないチームでも、すぐに取り入れられる考え方です。

### パイプラインの定義を、ルールそのものにする

この一連の処理は、GitHub Actions の [再利用可能なワークフロー](https://docs.github.com/en/actions/how-tos/reuse-automations/reuse-workflows) として公開され、各リポジトリはそれを呼び出すだけです。
新しいサービスも、呼び出せば同じ対策が付いてきます。
ルールを変えるには、このワークフローを変更してレビューを通す必要があります。

## 結果

元の記事が挙げている成果は次の 3 つです。

- 本番のイメージの 100% に署名が付き、来歴を検証できる
- 証跡を 7 年間保持する
- HITRUST i1 の準備状況の確認で、パイプライン関連の指摘が 0 件

[HITRUST i1](https://hitrustalliance.net/assessment-and-certifications/i1) は、医療業界でよく使われるセキュリティ認証の 1 つです。
指摘が 0 件だったのは **本審査の前に行う準備段階の確認** で、認証の審査結果ではありません。
顧客の CTO による「デプロイの時間が大幅に短くなった」という声も載っていますが、具体的な数字はありません。

## まねする前に確認したいこと

ここからは元の記事の紹介ではなく、同じ構成を作るならどこでつまずきそうかを、私が調べたものです。

### Gatekeeper だけでは Cosign の署名を検証できない

元の記事の図では、Gatekeeper が Cosign の署名を検証しています。
しかし、Gatekeeper 自体に署名を検証する機能はなく、[External Data](https://open-policy-agent.github.io/gatekeeper/website/docs/externaldata) という仕組みで外部のプログラムに問い合わせる必要があります。
元の記事には、何を組み合わせたのかは書かれていません。

| 選択肢 | 状況 |
|---|---|
| [Ratify](https://ratify.dev/) + Gatekeeper | [Cosign の検証に対応](https://ratify.dev/docs/plugins/verifier/cosign)。main ブランチは v2 の開発中で、v1 は別のブランチ |
| [cosign-gatekeeper-provider](https://github.com/sigstore/cosign-gatekeeper-provider) | アーカイブ済み。もともと本番での利用は想定されていない |
| [Sigstore policy-controller](https://github.com/sigstore/policy-controller) | Gatekeeper を使わず、Cosign の署名と来歴を検証する専用のコントローラー |
| [Kyverno](https://kyverno.io/) | Gatekeeper とは別のポリシーエンジン。署名の検証機能がある |

2 番目は名前だけ見るとぴったりですが、今から使うものではありません。
すでに Gatekeeper を使っているのでなければ、下の 2 つのほうが構成は単純になりそうです。

### Gatekeeper は、デフォルトでは障害時に素通しになる

Gatekeeper の Webhook は、[デフォルトで `failurePolicy: Ignore`](https://open-policy-agent.github.io/gatekeeper/website/docs/failing-closed) です。
Gatekeeper の停止や応答の遅れがあると、**検証されないままデプロイが通ります**。

「署名のないイメージは絶対に動かない」と言うには、`Fail` に変える必要があります。
Helm chart なら `validatingWebhookFailurePolicy` です。
ただし、今度は Gatekeeper の障害で、デプロイやクラスターの復旧まで止めてしまうおそれがあります。
冗長化と、緊急時に Webhook を外す手順の用意もセットで考えることになります。

拒否の記録も、デフォルトでは詳細なログが出ません。
証跡にするなら、[`--log-denies`](https://open-policy-agent.github.io/gatekeeper/website/docs/violations) (Helm chart では `logDenies`) を有効にして、S3 まで送る仕組みが必要です。

### 署名の鍵を使えるのは誰か

クラスターが確認するのは「この鍵で署名されているか」です。
別のワークフローからも同じ KMS の鍵を使えるなら、スキャンを飛ばしたイメージにも正しい署名を付けられてしまいます。

AWS では、GitHub Actions の OIDC で引き受ける IAM ロールの条件に、[`job_workflow_ref`](https://docs.aws.amazon.com/IAM/latest/UserGuide/reference_policies_iam-condition-keys.html) を指定できます。
これで **決めた再利用可能なワークフローからしか署名できない** ようにすれば、「ワークフローがルールそのもの」という考え方に実効性が出ます。

### 「消せない」にも種類がある

S3 Object Lock には [2 つのモード](https://docs.aws.amazon.com/AmazonS3/latest/userguide/object-lock.html) があります。

| モード | 保持期間中の削除 |
|---|---|
| ガバナンス | 特別な権限があればできる |
| コンプライアンス | root ユーザーでもできない。期間の短縮もできない |

元の記事には、どちらを使ったのかは書かれていません。
証跡としてはコンプライアンスモードのほうが強いのですが、消せないのは自分たちも同じです。
ログに患者の情報や秘密情報が混ざると、7 年間消せなくなります。
**何を書き込むかを先に決め、短い保持期間で試してから** 本番の設定にするのが安全です。

### HIPAA が署名や 7 年を求めているわけではない

元の記事を読んで、HIPAA への対応にはここまで必要なのか、と驚いた人もいるはずです。

現在の規則が求めているのは、医療情報を扱うシステムの [活動を記録し、調べられること](https://www.ecfr.gov/current/title-45/subtitle-A/subchapter-C/part-164/subpart-C/section-164.312) などで、Cosign や SLSA といった手段の指定はありません。
保持期間も、規則にあるのは [文書を 6 年間保管すること](https://www.ecfr.gov/current/title-45/subtitle-A/subchapter-C/part-164/subpart-C/section-164.316) です。
システムのログも 6 年の対象とする解説がある一方で、[規則にははっきり書かれていないという指摘もあります](https://www.schellman.com/blog/hipaa-audit-log-retention-requirements-do-i-really-need-to-retain-all-my-audit-logs-for-6-years)。

7 年という数字をそのまま使うのではなく、自分たちに適用される要件を確認して決めてください。

## 小さく始めるなら

全部を一度に作るのは大変です。
手間と効果を考えて、私なら次の順番で進めます。

1. **ログを消えない場所に移す**。スキャンの結果とデプロイの記録を S3 に送るだけでも、90 日で消える問題は解決する
2. **スキャンの結果を「止める」か「記録する」に分ける**。見られていない通知をやめる
3. **ビルドを再利用可能なワークフローにまとめる**。この後の署名を 1 か所で済ませるため
4. **署名を付ける**。使える人とワークフローも絞る
5. **クラスターでの検証を、記録だけのモードで始める**。Gatekeeper なら `enforcementAction: dryrun` が使える。問題がなくなったら拒否に切り替える

1 と 2 は Kubernetes を使っていなくてもできます。

## まとめ

元の記事で一番よかったのは、「署名しています」「スキャンしています」で終わらせず、**破れないようにすることと、後から証明できること** までを 1 つの仕組みにしている点です。

一方で、設計の紹介が中心なので、実際に作るには補う部分が多くあります。
特に Gatekeeper のデフォルト設定は、知らずに使うと「強制しているつもり」になりやすいところです。
導入したら、署名のないイメージが拒否されることに加えて、**Gatekeeper を止めたときにどうなるか** も試しておくことをおすすめします。

GitHub Actions 側の守り方は、[Cilium に学ぶ GitHub Actions のサプライチェーン対策](/2026/12/cilium-cicd-security-lessons/)で詳しく紹介しています。
あわせて読むと、ビルドからデプロイまでの全体が見えてきます。

## 参考

- [Rebuilding a HIPAA CI/CD pipeline: signed promotion, OPA admission, and audit-grade evidence](https://dev.to/stonebridgetechsolutions/rebuilding-a-hipaa-cicd-pipeline-signed-promotion-opa-admission-and-audit-grade-evidence-39p3)
- [Failing Closed (Gatekeeper)](https://open-policy-agent.github.io/gatekeeper/website/docs/failing-closed)
- [External Data (Gatekeeper)](https://open-policy-agent.github.io/gatekeeper/website/docs/externaldata)
- [Using artifact attestations and reusable workflows to achieve SLSA v1 Build Level 3 (GitHub Docs)](https://docs.github.com/en/actions/how-tos/secure-your-work/use-artifact-attestations/increase-security-rating)
- [Locking objects with Object Lock (Amazon S3)](https://docs.aws.amazon.com/AmazonS3/latest/userguide/object-lock.html)
