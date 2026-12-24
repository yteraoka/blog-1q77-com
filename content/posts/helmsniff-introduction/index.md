---
title: "helmsniff で Helm チャートの危険な設定を洗い出す"
date: 2026-12-24T21:00:00+09:00
draft: false
tags: ["Kubernetes", "Helm", "Security", "helmsniff"]
image: cover.png
author: "@yteraoka"
categories:
  - IT
description: |
  Helm チャートから生成したマニフェストを調べて、危険な設定を CSV や JSON の表にする helmsniff を試した。
  使い方と結果の読み方、CI に組み込む方法と、実際に動かして分かった見落としなどの注意点をまとめる。
---

[helmsniff](https://github.com/VahidR/helmsniff) という、Helm チャートのセキュリティを調べるツールがあると知りました。
何ができるのかを、[作者のチュートリアル](https://vahid-r.com/posts/helmsniff-tutorial/)とソースコードを読み、実際に動かして調べました。

先に結論を書いておきます。

- `helm template` で生成したマニフェストを読み、危険な設定の有無を **0 と 1 の表 (CSV か JSON)** にするツール
- 向いているのは、**たくさんのチャートを同じ基準で調べて集計する** こと。kube-prometheus-stack の 127 ファイルも 0.1 秒かからずに終わる
- 重大度や直し方は表示されない。問題が見つかっても **終了コードは 0** なので、CI で止めるには判定を自分で書く
- リリース版の **v1.0.0 は、特権コンテナを検出できず、CronJob の中身も調べない**。使うなら main ブランチからビルドする
- 1 つのチャートの問題を見つけて直すのが目的なら、Trivy などのほうが向いている

> 2026-12-24 時点の情報です。リリース版の v1.0.0 と、main ブランチのコミット `30559bf` (11 月 5 日) を Linux で動かして確認しました。
> 特に断りがなければ、実行例は main ブランチのものです。

## どんなツールなのか

作者の Vahid Rafiei さんが、Kubernetes と Helm の設定ミスを大規模に調べた修士論文の研究から生まれたツールです。
1 万個のチャートを人が目で確かめることはできないので、集計しやすい表に変換する、という発想で作られています。

Go で書かれた、1 つのバイナリで動くコマンドです。
クラスターには接続せず、マニフェストのファイルだけを調べます。

Helm のテンプレートを直接は読めないので、先に `helm template` でマニフェストを生成しておきます。
逆に言えば、読むのはただの YAML なので、Kustomize の出力や手書きのマニフェストも調べられます。

結果は、マニフェストに含まれるリソース 1 つにつき 1 行です。
列がチェック項目で、該当すれば `1`、しなければ `0` が入ります。

### チェック項目

| 分類 | 列の名前 | `1` になる条件 |
|---|---|---|
| ホストへのアクセス | `SEC_CONT_OVER_PRIVIL` | 特権コンテナ (`privileged: true`) がある |
| | `TRUE_HOST_PID` / `TRUE_HOST_IPC` / `TRUE_HOST_NET` | `hostPID` / `hostIPC` / `hostNetwork` が `true` |
| | `DOCKERSOCK_PATH` | `/var/run/docker.sock` を `hostPath` でマウントしている |
| コンテナの権限 | `CAP_SYS_ADMIN` / `CAP_SYS_MODULE` | ケーパビリティ `SYS_ADMIN` / `SYS_MODULE` を追加している |
| | `ALLOW_PRIVI` | `allowPrivilegeEscalation: true` と書いてある |
| | `SECCOMP_UNCONFINED` | コンテナの seccomp プロファイルが `Unconfined` |
| | `NO_SECU_CONTEXT` | Pod にも、どのコンテナにも `securityContext` がない |
| 秘密情報と通信 | `WITHIN_MANIFEST_SECRET` | 中身のある Secret が含まれている |
| | `INSECURE_HTTP` | どこかに `http://` という文字列がある |
| | `NO_NETWORK_POLICY` | 調べた範囲に NetworkPolicy が 1 つもない |
| | `HOST_ALIAS` | `hostAliases` を使っている |
| 運用 | `NO_RESO` | `requests` も `limits` もないコンテナがある |
| | `NO_ROLLING_UPDATE` | Deployment に `rollingUpdate` の設定がない、または `Recreate` を使っている |
| | `NO_DEFAULT_NSPACE` | `metadata.namespace` が書かれていない |

ほかに `VALID_TAINT_SECRET` という列もありますが、未実装で常に `0` です。
`K8S_STATUS` と `HELM_STATUS` は問題の有無ではなく、Kubernetes のリソースの形をしているか、Helm のラベルが付いているかを `true` / `false` で示します。

## インストール

[Releases](https://github.com/VahidR/helmsniff/releases) に、Linux (amd64)、macOS (arm64)、Windows (amd64) 用のバイナリがあります。
ただし、後で説明するとおり v1.0.0 には大きな見落としがあるので、新しいリリースが出るまでは main ブランチからビルドすることをお勧めします。
Go 1.22 以降と make が必要です。

```bash
git clone https://github.com/VahidR/helmsniff.git
cd helmsniff
git checkout 30559bf
make build
sudo install bin/helmsniff /usr/local/bin/
```

`git checkout` は、この記事で確認したコミットに合わせるためのものです。
`--version` オプションはないので、どの版を入れたのかは自分で控えておきます。

## 使い方

オプションは 3 つだけです。

| オプション | 意味 |
|---|---|
| `--root` | 調べるディレクトリ。`-` なら標準入力から読む |
| `--out` | 結果を書き出すファイル。`-` なら標準出力に書く |
| `--format` | `csv` (デフォルト) か `json` |

### パイプで渡して手軽に調べる

`helm create mychart` で作った、初期状態のチャートを調べます。

```bash
helm template demo ./mychart | helmsniff --root - --out -
```

```text
DIR,YAML_FULL_PATH,WITHIN_MANIFEST_SECRET,VALID_TAINT_SECRET,SEC_CONT_OVER_PRIVIL,INSECURE_HTTP,NO_SECU_CONTEXT,NO_DEFAULT_NSPACE,NO_RESO,NO_ROLLING_UPDATE,NO_NETWORK_POLICY,TRUE_HOST_PID,TRUE_HOST_IPC,DOCKERSOCK_PATH,TRUE_HOST_NET,CAP_SYS_ADMIN,HOST_ALIAS,ALLOW_PRIVI,SECCOMP_UNCONFINED,CAP_SYS_MODULE,K8S_STATUS,HELM_STATUS
stdin,stdin,0,0,0,0,0,1,0,0,1,0,0,0,0,0,0,0,0,0,true,true
stdin,stdin,0,0,0,0,0,1,0,0,1,0,0,0,0,0,0,0,0,0,true,true
stdin,stdin,0,0,0,0,1,1,1,1,1,0,0,0,0,0,0,0,0,0,true,true
stdin,stdin,0,0,0,0,1,1,1,0,1,0,0,0,0,0,0,0,0,0,true,true
```

3 行目は Deployment で、`securityContext` とリソースの指定がありません。

とはいえ、この表だけを見ても、どの行が Deployment なのかは分かりません。
**リソースの種類と名前は出力されない** ためです。
どこに問題があるのかを知りたいときは、次のようにファイルに書き出してから調べます。

### ディレクトリを調べる

`helm template` に `--output-dir` を付けると、テンプレートごとに別のファイルになります。
すると、結果の `YAML_FULL_PATH` からテンプレートの場所が分かります。

実際のチャートとして、kube-prometheus-stack 96.9.5 を調べてみます。

```bash
helm template kps kube-prometheus-stack.tgz \
  --namespace monitoring --kube-version 1.34.0 --output-dir rendered

helmsniff --root rendered/kube-prometheus-stack --out reports/kps.json --format json
```

出力先のディレクトリがなければ作ってくれます。

なお、`helm template` をやり直すときは、先に `rendered` を消しておきます。
Helm は古いファイルを消さないので、もう生成されないはずのリソースまで調べてしまいます。
フックのファイルには同じ内容が追記され、行が重複することもありました。

### jq で集計する

項目ごとに件数を数えます。

```bash
jq -r '[.[] | to_entries[] | select(.value == 1) | .key]
  | group_by(.) | map("\(length)\t\(.[0])") | .[]' reports/kps.json | sort -rn
```

```text
127	no_network_policy
12	no_default_nspace
7	no_reso
6	insecure_http
3	no_rolling_update
2	within_manifest_secret
1	true_host_pid
1	true_host_net
```

気になる項目があれば、ファイルを絞り込みます。

```bash
jq -r '.[] | select(.true_host_pid == 1 or .true_host_net == 1) | .yaml_full_path' reports/kps.json
```

```text
rendered/kube-prometheus-stack/charts/prometheus-node-exporter/templates/daemonset.yaml
```

node-exporter でした。
ホストのメトリクスを集めるためのものなので、ホストの PID やネットワークを使うのは意図した設定です。
このように、**`1` は「間違い」ではなく「確認する場所」** と考えるのがよさそうです。

### たくさんのチャートを調べる

チャートごとにディレクトリを分けておき、1 つずつ実行します。

```bash
for dir in rendered/*/; do
  helmsniff --root "$dir" --out "reports/all/$(basename "$dir").csv"
done

# ヘッダーを 1 行だけ残して結合する
awk 'FNR > 1 || NR == 1' reports/all/*.csv > all.csv
```

`DIR` の列にチャートのディレクトリが入るので、結合した後でもチャート別に集計できます。
たとえば pandas なら、項目ごとの該当チャート数と、`1` が多いリソースをすぐに出せます。

```python
import pandas as pd

df = pd.read_csv("all.csv")
# パスの 2 列と、最後の K8S_STATUS、HELM_STATUS を除く
checks = df.columns[2:-2]

# 項目ごとに、1 件でも該当したチャートの数
print(df.groupby("DIR")[checks].max().sum().sort_values(ascending=False))

# 1 が多いリソースの上位 10 件
df["score"] = df[checks].sum(axis=1)
print(df.nlargest(10, "score")[["YAML_FULL_PATH", "score"]])
```

結果が 0 と 1 なので、足すだけで件数になります。
これがこのツールの一番の強みです。
ただし、`score` は深刻さを考えずに数えただけなので、どこから見るかの目安にとどめます。

`--root rendered` のように親のディレクトリをまとめて渡すのは避けます。
NetworkPolicy の有無は `--root` 全体で判断されるので、**どれか 1 つのチャートに NetworkPolicy があるだけで、全チャートが「あり」になります**。

## CI で使う

helmsniff は、問題を見つけても終了コード 0 で終わります。
CI で止めたい場合は、JSON の結果を jq で判定します。

次のスクリプトは、ホストに影響する設定が 1 つでもあれば失敗します。

```bash
#!/bin/bash
set -euo pipefail

report=$1
jq -e '
  type == "array" and length > 0 and
  all(.[];
    .sec_cont_over_privil == 0 and
    .true_host_pid == 0 and
    .true_host_ipc == 0 and
    .true_host_net == 0 and
    .dockersock_path == 0 and
    .cap_sys_admin == 0 and
    .cap_sys_module == 0)
' "$report"
```

初期状態の mychart は成功し、kube-prometheus-stack は node-exporter があるので失敗しました。

最初の `type == "array" and length > 0` は省略できません。
helmsniff は、何も調べられなかったときにも成功として終わるためです (詳しくは次の章で説明します)。

## 使う前に知っておきたいこと

### v1.0.0 は特権コンテナを検出できない

一番気を付けたいのがこれです。
特権コンテナを含む DaemonSet と CronJob を用意して、両方の版で調べました。

| 調べたもの | v1.0.0 | main (`30559bf`) |
|---|---|---|
| DaemonSet の `privileged: true` | **見落とす** | 検出 |
| DaemonSet の `hostPID: true` | 検出 | 検出 |
| CronJob の `privileged: true` | **見落とす** | 検出 |
| CronJob の `hostPID: true` | **見落とす** | 検出 |

v1.0.0 にも `SEC_CONT_OVER_PRIVIL` の列はありますが、値を入れる処理がなく、常に `0` です。
作者もチュートリアルで、これを **最も重要な注意点** として挙げています。

CronJob のほうは、チュートリアルでは対応しているように書かれています。
しかし、CronJob の Pod の定義はほかのワークロードより 1 段深いところにあり、v1.0.0 はそこまで読みません。

どちらも 11 月 5 日のコミットで直っていますが、まだリリースされていません。
README のダウンロード手順どおりに入れると v1.0.0 になるので、注意が必要です。

### 失敗しても気付きにくい

ディレクトリを調べるときは、次のどちらの場合もエラーにならず、終了コード 0 で終わります。

- YAML の文法が間違っているファイルは、**何も表示せずに読み飛ばす**
- 存在しないディレクトリを指定すると、空の結果 (CSV はヘッダーだけ、JSON は `null`) を出力する

大量のチャートを止まらずに処理するための仕様ですが、CI では「問題なし」と見分けがつきません。
標準入力から読んだ場合は、文法の間違いはエラーになり、終了コードは 1 です。

### main でも見落とす書き方がある

main ブランチの版でも、次のような見落としがあります。

- ケーパビリティに `ALL` を追加しても、`CAP_SYS_ADMIN` と `CAP_SYS_MODULE` は `0` のまま
- Pod 全体の `securityContext` で seccomp を `Unconfined` にしても検出しない (コンテナ側しか見ない)
- 危険な内容でも `securityContext` があれば、`NO_SECU_CONTEXT` は `0` になる
- Docker のソケットを `/run/docker.sock` と書いてマウントすると検出しない
- `kind: List` でまとめられたリソースの中身は調べない

また、`allowPrivilegeEscalation` は、`true` と書いてあるときだけ `1` になります。
Kubernetes では省略したときも権限昇格は禁止されませんが、`0` のままです。
**`0` は「安全」ではなく「この書き方は見つからなかった」** という意味です。

### 気にしなくてよい `1` も多い

- `NO_DEFAULT_NSPACE`: ClusterRole など、もともと名前空間を持たないリソースも `1` になる。kube-prometheus-stack の 12 件はすべてこれだった。`helm template` に `--namespace` を付けても、テンプレートが `metadata.namespace` を書かないチャートなら `1` のまま
- `NO_ROLLING_UPDATE`: 省略しても Kubernetes のデフォルトはローリングアップデートなので、実害はない
- `INSECURE_HTTP`: `http://localhost` のような、外に出ない URL も数える
- `NO_NETWORK_POLICY`: チャートの外で NetworkPolicy を管理していても `1` になる

## Trivy とどう使い分けるか

[Trivy](https://github.com/aquasecurity/trivy) の `trivy config` でも、マニフェストの設定を調べられます。
同じファイルを Trivy 0.77.0 (内蔵のチェック項目を使用) で調べて比べました。

| | helmsniff | Trivy |
|---|---|---|
| 結果の形 | リソースごとの 0 と 1 の表 | 問題ごとの一覧 |
| 重大度と説明 | なし | あり |
| 問題があるときに失敗させる | 自分で判定を書く | `--exit-code 1` を付ける |
| 初期状態の mychart での指摘 | 5 項目 | 18 種類 (計 36 件) |

Trivy は、root での実行やルートファイルシステムへの書き込みなど、helmsniff にはない項目も調べます。

作者自身も、CI で止めたり開発者に直し方を示したりするなら Trivy や kube-linter などを使い、helmsniff は **計測と調査** に使うように勧めています。
試してみて、私も同じ考えになりました。

- **チャートを直したい、CI で止めたい**: Trivy を使う。何が危ないのかの説明があり、判定を自分で書かなくてよい
- **社内のチャートや公開されているチャートの傾向を調べたい**: helmsniff が便利。行と列が決まっているので、集計やグラフ化にすぐ進める

## まとめ

- helmsniff は、マニフェストの危険な設定を 0 と 1 の表にするツール。オプションは 3 つだけで、すぐに使える
- 問題の場所を知るには、`--output-dir` で書き出してからディレクトリを調べる
- v1.0.0 は特権コンテナと CronJob を見落とす。次のリリースまでは main ブランチからビルドする
- 終了コードは当てにせず、結果が空でないことも確かめる

ソースコードはテストを除けば 1,000 行もないので、何を検査しているのかを自分で確かめやすいのもよいところです。
手元のチャートの棚卸しに使ってみるとよさそうです。

## 参考

- [VahidR/helmsniff](https://github.com/VahidR/helmsniff)
- [Scanning Helm Charts at Scale with helmsniff](https://vahid-r.com/posts/helmsniff-tutorial/) (作者によるチュートリアル、2026 年 6 月 24 日)
