---
title: "EKS の VPC CNI を Cilium に置き換えるメリットとデメリット"
date: 2026-12-24T21:00:00+09:00
draft: false
tags: ["AWS", "EKS", "Kubernetes", "Cilium", "WireGuard"]
image: cover.png
author: "@yteraoka"
categories:
  - Cloud
description: |
  EKS の CNI を AWS VPC CNI から Cilium に移行した事例の記事を紹介する。
  得られたもの、暗号化で増えた遅延と CPU、移行の手順に加えて、今なら検討したい AWS 側の機能も調べた。
---

EKS の CNI を、標準の AWS VPC CNI から Cilium に移行した記事を読みました。
kube-proxy も Cilium に置き換えています。

[Migrating from AWS VPC CNI & Kube-Proxy to Cilium on EKS](https://medium.com/@pavankumarn6997/migrating-from-aws-vpc-cni-kube-proxy-to-cilium-on-eks-f81bdcae8f89) (Pavan Kumar さん、2026 年 5 月 22 日)

移行の手順だけでなく、移行前後のベンチマークと、公開後に受けた指摘まで書かれています。
何が良くなり、何が悪くなったのかを中心に紹介します。

- **得られたもの**: Pod 間通信の暗号化、Hubble による通信の可視化、サイドカーなしの構成
- **暗号化しない場合**: VPC CNI より遅延が約 25% 短い。帯域は同じで、CPU は多く使う
- **暗号化した場合**: VPC CNI より遅延が約 1.7 倍になり、帯域は約 18% 減る。受信側の CPU は約 8 倍
- **移行方法**: Cilium 用のノードを新しく作り、Pod を少しずつ移す。サービスへの影響はなかったとのこと
- **暗号化だけが目的なら**、先に AWS 側の機能を確認したほうがよい。Nitro のインスタンス間の暗号化と、それを確認できる VPC Encryption Controls がある

> 自分の環境で移行や計測をしたわけではありません。
> 「補足」と書いた部分は元の記事にはない内容で、2026-12-24 時点の AWS と Cilium の公式ドキュメントで調べました。

## 移行した理由

対象は、Bottlerocket OS で動く EKS 1.35 のクラスタです。
理由は 3 つ挙げられています。

1. **SOC 2 への対応**: Pod 間の通信を、アプリに手を入れずに暗号化したい
2. **可視化**: どの Pod がどこと通信しているかを Hubble で見たい
3. **サイドカーを使わない**: Istio のようなプロキシを、すべての Pod に入れたくない

## メリット

### Pod 間の通信を、設定 2 行で暗号化できる

Helm の values に次の設定を入れると、ノードをまたぐ Pod 間の通信が WireGuard で暗号化されます。

```yaml
encryption:
  enabled: true
  type: wireguard
```

IPsec も選べますが、性能と設計の新しさから WireGuard を選んだそうです。

暗号化されていることを **自分で確かめて、証拠として示せる** のも利点です。
記事では `tcpdump` を使い、次の 2 か所を見比べています。

- `eth0`: UDP 51871 番のパケットだけが見え、中身は読めない
- `cilium_wg0`: 暗号化する前と復号した後の、実際の Pod 間通信が見える

Pod 間の通信を調査するときも、`eth0` ではなく `cilium_wg0` を見る必要があります。

### 通信の流れが見える

Hubble の UI と Relay、Prometheus 用のメトリクスを有効にしています。
取得しているのは、DNS、パケットの破棄、TCP、フロー、ICMP、HTTP です。

### サイドカーがいらない

Cilium は、カーネル内で動く eBPF で通信を処理します。
Pod ごとにプロキシを入れないので、計算リソースと遅延を減らせて、Pod の起動や停止の管理も単純になる、と説明されています。

### 暗号化しなければ遅延が短くなる

後で紹介するベンチマークでは、暗号化なしの Cilium の遅延が最も短くなりました。

## デメリット

元の記事に「デメリット」という見出しはありません。
ベンチマークの表と本文から読み取れるものをまとめます。

### 暗号化すると遅くなり、CPU を大量に使う

同じ AZ の別々のノードに Pod を置き、qperf で計測した結果です。

| | VPC CNI | Cilium (暗号化なし) | Cilium + WireGuard |
|---|---:|---:|---:|
| TCP の遅延 | 40.4 µs | **30.1 µs** | 70.3 µs |
| UDP の遅延 | 39.1 µs | **29.6 µs** | 68.7 µs |
| TCP の帯域 | **1.19 GB/秒** | **1.19 GB/秒** | 981 MB/秒 |
| CPU (送信側) | **36.1%** | 62.7% | 242% |
| CPU (受信側) | **48.6%** | 56.7% | 380% |

一番の目的だった暗号化を有効にすると、**遅延、帯域、CPU のすべてで VPC CNI より悪くなります**。
特に CPU の増え方が大きく、ノードの台数や大きさに影響しそうです。

暗号化しない場合も、CPU は VPC CNI のほうが少なく済んでいます。
元の記事は「暗号化しなくても Cilium のほうが性能が良い」と結んでいますが、この表で勝っているのは遅延だけです。

表には UDP のパケット破棄の項目もありますが、WireGuard では送信側が先に限界に達したため破棄が起きなかった、という注記があり、優劣の比較には使えません。
インスタンスタイプや MTU、計測した回数も書かれていないので、数値は傾向として見るのがよさそうです。

### すべての通信が暗号化されるわけではない

この構成で暗号化されるのは、**ノードをまたぐ Pod 間の通信だけ** です。
ノード自身の通信は対象外で、記事の `tcpdump` でも、kubelet (10250 番) と Cilium のヘルスチェック (4240 番) の通信が WireGuard を通っていませんでした。

補足すると、[Cilium のドキュメント](https://docs.cilium.io/en/stable/security/network/encryption-wireguard/) には次のようにあります。

- ノードの通信も暗号化する設定 (`encryption.nodeEncryption`) はあるが、ベータ版
- 同じノードの中の通信は暗号化しない。ノード上では元の通信が見えるので、暗号化しても意味がないため

同じドキュメントには既知の問題として、Pod やノードの増減で WireGuard の設定が変わるときに、パケットが破棄されることがあるとも書かれています ([#33159](https://github.com/cilium/cilium/issues/33159))。

監査で「すべての通信を暗号化している」と説明するつもりなら、範囲を先に確認しておく必要があります。

### 移行そのものに手間がかかる

設定を 1 つ変えれば終わる作業ではなく、ノードの入れ替えが必要です。
次の節で紹介するような落とし穴もあります。

### 補足: AWS のサポート範囲から外れる

元の記事では触れられていませんが、導入を決める前に知っておきたい点です。
[EKS のドキュメント](https://docs.aws.amazon.com/eks/latest/userguide/alternate-cni-plugins.html) によると、次の制限があります。

- EC2 のノードで EKS がサポートする CNI は、**VPC CNI だけ**。Cilium も動かせるが、サポートの対象ではない
- **EKS Auto Mode** では、ほかの CNI を使えない
- **Fargate** のノードでは、VPC CNI しか使えない

CNI の障害はクラスタ全体に影響します。
自分たちで調査するのか、Cilium の商用サポートを契約するのかを決めておきたいところです。

## 移行の流れ

動いているクラスタの CNI を一気に切り替えるのではなく、Cilium 用のノードを横に並べて、Pod を移していきます。

{{< figure src="migration.svg" alt="1 つの EKS クラスタの中に、古いノードと新しいノードを並べた図。古いノードには cni=aws-vpc のラベルがあり、aws-node と kube-proxy が動く。新しいノードには cni=cilium のラベルがあり、Cilium が両方の役割を担う。アプリの Pod を cordon と drain で古いノードから新しいノードへ 1 台ずつ移す。" >}}

1. 既存のノードに `cni=aws-vpc` のラベルを付ける
2. `aws-node` (VPC CNI) と `kube-proxy` の DaemonSet に nodeAffinity を設定し、`cni=aws-vpc` のノードだけで動くようにする
3. `cni=cilium` のラベルと `node.cilium.io/agent-not-ready` の taint を付けた、新しいノードグループを作る。CNI がないので、ノードは `NotReady` のまま待つ
4. Cilium を Helm でインストールする。`cni=cilium` のノードだけで動くようにしておく
5. Cilium が起動すると taint が外れ、ノードが `Ready` になる
6. 古いノードを cordon、drain して、Pod を新しいノードに移す

Pod の IP アドレスには、VPC CNI と同じように VPC のアドレスを使います (ENI モード)。
新旧のノードが混在していても、Pod 同士は VPC のネットワークで直接通信できます。

使った values.yaml は [GitHub で公開されています](https://github.com/pavankumar-go/home/tree/main/cilium-helm)。
Cilium のバージョンは 1.19.4 です。

### 気を付けるところ

**CoreDNS が再起動を繰り返す**

Cilium の operator は、Cilium が管理していない CoreDNS の Pod を見つけると再起動します。
新旧のノードが混在している間は、まだ Cilium が動いていないノードの CoreDNS まで再起動され続けたそうです。
次の設定で止められます。

```yaml
operator:
  unmanagedPodWatcher:
    restart: false
```

**API サーバーの場所を直接指定する**

kube-proxy がないので、Cilium が起動するまで `kubernetes.default.svc` の ClusterIP には接続できません。
その Cilium が API サーバーに接続できないと起動できないため、EKS のエンドポイントを直接書いておきます。

```yaml
kubeProxyReplacement: true
k8sServiceHost: "xxxxxxxx.gr7.ap-northeast-1.eks.amazonaws.com"
k8sServicePort: 443
```

**ネットワークインターフェースの名前を合わせる**

Bottlerocket では `eth` で始まるので、`devices` に `eth+` を指定しています。
ほかの OS では名前が違うことがあります。

**ノード間で UDP 51871 番を許可する** (補足)

WireGuard はこのポートで通信します。
セキュリティグループでノード間の通信を絞っている場合は、許可が必要です。

## 暗号化のためだけに移行する必要はあるか

元の記事には、公開後の追記があります。
「AWS の Nitro インスタンスは、もともと通信を暗号化しているのでは」という指摘を受けたそうです。

筆者は、性能を落とさずに暗号化できることは認めたうえで、**自分たちで確認する簡単な方法がなく、SOC 2 の証拠として監査の担当者に示せない** と答えています。
AWS のドキュメントを示すだけでは足りない場合は、AWS に追加の資料を求めることを勧めています。

### 補足: 今は確認する方法がある

この点を調べたところ、[VPC Encryption Controls](https://docs.aws.amazon.com/vpc/latest/userguide/vpc-encryption-controls.html) という機能が使えそうです。

- **monitor モード**: VPC フローログに `encryption-status` というフィールドを出せる。値が `1` なら Nitro による暗号化、`0` なら暗号化なし
- **enforce モード**: 暗号化できないリソースを VPC 内に作れなくする

既存の VPC でも、monitor モードから始められます。
`encryption-status` は既存のフローログには追加されないので、新しいフローログを作る必要があります。

東京リージョンの料金は、VPC 1 つにつき 1 時間 0.21 ドルです。
1 か月 (730 時間) で約 153 ドルになり、フローログの料金は別にかかります。

Nitro による暗号化には、主に次の [条件](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/data-protection.html#encryption-transit) があります。

- 対応したインスタンスタイプを使う。M6i、M7g、C7i など、比較的新しい世代が対象で、M5 や T3 は一覧にない
- 同じリージョンにあり、同じ VPC か、ピアリングした VPC の間で通信する
- 途中でロードバランサーや Transit Gateway を通らない

なお、元の記事は Nitro の暗号化を「TLS」と書いていますが、TLS ではありません。
ハードウェアが、インスタンス間のパケットを 256 ビットの AEAD 方式で暗号化する仕組みです。

これで監査に通るかどうかは、監査人の判断によります。
それでも、CNI を入れ替えて CPU を何倍も使う前に、確認する価値はあります。

## どちらを選ぶか

| 状況 | 選択肢 |
|---|---|
| Pod 間の暗号化だけが必要 | 対応インスタンス + VPC Encryption Controls を先に検討 |
| 暗号化の鍵や経路を自分たちで管理し、パケットで確かめたい | Cilium + WireGuard。遅延と CPU の増加を見込む |
| 通信の可視化や、Cilium のネットワークポリシーが欲しい | Cilium。暗号化は必要になってから考える |
| EKS Auto Mode や Fargate を使っている | VPC CNI のまま |
| CNI の障害を自分たちで調査する余裕がない | VPC CNI のまま |

可視化については、EKS にも [Container Network Observability](https://docs.aws.amazon.com/eks/latest/userguide/network-observability.html) があります。
Pod 間の通信量や再送を、サービスマップで見られる機能です。
Hubble でなければ見られない情報が必要かどうかを、先に比べてみるとよさそうです。

## まとめ

- Cilium に移行すると、サイドカーなしで、暗号化と可視化の両方が手に入る
- 暗号化しなければ遅延は短くなるが、**WireGuard を有効にすると VPC CNI より遅くなり、CPU も大幅に増える**
- ノードを新しく作って移す方法なら、サービスを止めずに移行できる。CoreDNS の再起動には注意
- 暗号化が目的なら、Nitro の暗号化と VPC Encryption Controls で足りないかを先に確認する

都合の良い結果だけでなく、暗号化で悪くなった数値や、公開後の指摘まで載せているのが参考になりました。
移行を検討するなら、自分たちのインスタンスタイプと通信量で、同じ計測をしてから決めるのがよさそうです。

## 参考

- [Migrating from AWS VPC CNI & Kube-Proxy to Cilium on EKS](https://medium.com/@pavankumarn6997/migrating-from-aws-vpc-cni-kube-proxy-to-cilium-on-eks-f81bdcae8f89)
- [記事で使われた Cilium の values.yaml](https://github.com/pavankumar-go/home/tree/main/cilium-helm)
- [WireGuard Transparent Encryption (Cilium)](https://docs.cilium.io/en/stable/security/network/encryption-wireguard/)
- [Alternate CNI plugins for Amazon EKS clusters](https://docs.aws.amazon.com/eks/latest/userguide/alternate-cni-plugins.html)
- [Data protection in Amazon EC2](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/data-protection.html)
- [Enforce VPC encryption in transit](https://docs.aws.amazon.com/vpc/latest/userguide/vpc-encryption-controls.html)
- [Amazon VPC の料金](https://aws.amazon.com/vpc/pricing/)
- [Monitor Kubernetes workload traffic with Container Network Observability](https://docs.aws.amazon.com/eks/latest/userguide/network-observability.html)
