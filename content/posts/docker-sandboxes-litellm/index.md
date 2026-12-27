---
title: "Docker Sandboxes の Claude Code を LiteLLM Proxy 経由で使う"
date: 2026-12-27T13:00:00+09:00
draft: false
tags: ["Docker", "Sandbox", "Claude Code", "LiteLLM", "AI Agent"]
image: cover.png
author: "@yteraoka"
categories:
  - IT
description: |
  組織で LiteLLM Proxy を運用している場合に、Docker Sandboxes (sbx) の中の Claude Code をそこにつなぐ方法を調べた。
  仮想キーをサンドボックスに入れずに渡す方法と、組織独自のモデル名、社内の証明書、予算の確認など、つまずきやすい点をまとめる。
---

これまで、AI エージェントを microVM の中で動かす Docker Sandboxes (`sbx`) について、[特徴と始め方]({{< ref "docker-sandboxes" >}})と[中で Docker を使う方法]({{< ref "docker-sandboxes-build-compose" >}})を書きました。
今回は、サンドボックスの中の Claude Code を [LiteLLM Proxy](https://docs.litellm.ai/) 経由で使う方法です。

**LiteLLM Proxy は組織が管理していて、HTTPS でアクセスできる** ことを前提にします。
利用者は、管理者から URL と自分用の仮想キーを受け取って使う立場です。
LiteLLM 自体の構築は扱いません。

`sbx` はエージェントを閉じ込めてキーを隠してくれますが、いくら使ったか、どのモデルを使ってよいかは管理しません。
そこは LiteLLM の担当なので、組み合わせると役割がきれいに分かれます。

先に結論を書いておきます。以降、LiteLLM の URL は `https://litellm.example.com` とします。

```bash
# 仮想キーを登録する (値は対話で入力)
sbx secret set-custom --sandbox my-app \
  --host litellm.example.com --env ANTHROPIC_AUTH_TOKEN

# 通信を許可する
sbx policy allow network litellm.example.com

# 起動する
cd ~/my-app
sbx run --name my-app \
  -e ANTHROPIC_BASE_URL=https://litellm.example.com \
  claude
```

- 仮想キーは `-e` で渡さず、**`sbx secret set-custom` で登録する**。サンドボックスの中にはプレースホルダーだけが入る
- LiteLLM のモデル名が組織独自のものなら、**`modelOverrides` で対応付ける**
- `api.anthropic.com` への通信は、これだけでは止まらない。必ず LiteLLM を通したいなら、拒否のルールも追加する

> `sbx` については、v0.57.0 (2026-12-16) の時点の公式ドキュメントを読んでまとめたもので、実際に動かして確認したものではありません。
> Claude Code (2.1.358) と、HTTPS で待ち受ける LiteLLM (1.115.1) の組み合わせは、普通の Linux で動かして確認しました。
> `sbx` のプロキシの代わりに、TLS を終端してヘッダーを書き換える簡単なプロキシを自作して間に置いています。
> 予算の超過や `x-api-key` の扱いなど、通信の暗号化と関係のない一部の確認は HTTP で行いました。
> LiteLLM の先の API はモックなので、本物のモデルの応答は確認していません。

## 全体の構成

{{< figure src="sbx-litellm-overview.svg" alt="自分の PC の中に、サンドボックスの中の Claude Code と sbx のプロキシがあり、HTTPS で組織が管理する LiteLLM Proxy につながる構成図。Claude Code はプレースホルダーだけを持ち、sbx のプロキシがそれを自分の仮想キーに置き換え、LiteLLM が本物の API キーを付けて Anthropic API や Bedrock などに送る。" >}}

キーが 2 段階で置き換わります。

| 区間 | 使われるキー |
|---|---|
| Claude Code → `sbx` のプロキシ | プレースホルダー。外に漏れても使えない |
| `sbx` のプロキシ → LiteLLM | 自分の仮想キー |
| LiteLLM → Anthropic など | 組織の API キー。利用者には見えない |

仮想キーは組織の API キーより権限が小さいとはいえ、漏れれば自分の予算を他人に使われます。
エージェントから読めないようにしておく意味はあります。

## 管理者に確認しておくこと

| 確認すること | 理由 |
|---|---|
| URL | `ANTHROPIC_BASE_URL` に設定する。`/v1` は付けない |
| 自分用の仮想キー | 共用のキーだと、誰がいくら使ったか分からない |
| 使えるモデルの名前 | Claude Code の標準のモデル名と違うなら、対応付けが必要 |
| 予算と有効期限 | 急に使えなくなったときに原因が分かる |
| `sbx` の通信のポリシーを組織で管理しているか | 管理しているなら、自分では宛先を許可できない |

仮想キーがあれば、使えるモデルはサンドボックスを作る前にホストで確認できます。

```bash
read -rs LITELLM_KEY
curl -s https://litellm.example.com/v1/models \
  -H "Authorization: Bearer $LITELLM_KEY" | jq -r '.data[].id'
```

ここで失敗するなら、`sbx` ではなく、ネットワークかキーの問題です。

## 設定する

コマンドはすべてホストで実行します。

### 1. 仮想キーを登録する

```bash
sbx secret set-custom --sandbox my-app \
  --host litellm.example.com \
  --env ANTHROPIC_AUTH_TOKEN
```

値を聞かれるので、仮想キーを入力します。
`set-custom` は実験的機能です。

`--env` は値の取得元のように見えますが、そうではありません。
ホストの環境変数 `ANTHROPIC_AUTH_TOKEN` は読まれず、**サンドボックスの中でプレースホルダーを入れておく変数の名前** を指定しています。

| 指定 | 意味 |
|---|---|
| `--sandbox my-app` | このキーを使えるサンドボックスを `my-app` に限定する |
| `--host litellm.example.com` | 本物のキーに置き換えてよい宛先 |
| `--env ANTHROPIC_AUTH_TOKEN` | プレースホルダーを入れておく、サンドボックスの中の環境変数 |
| 対話で入力する値 | 本物の仮想キー。ホスト側に保存され、サンドボックスには入らない |

登録したキーは、次のように使われます。

1. サンドボックスを作ると、中の `ANTHROPIC_AUTH_TOKEN` に `sbx-cs-...` のようなプレースホルダーが入る
2. Claude Code がその変数を読み、`Authorization: Bearer sbx-cs-...` を付けてリクエストを送る
3. ホスト側のプロキシが、宛先が `litellm.example.com` のときだけ、ヘッダーの中のプレースホルダーを本物の仮想キーに置き換える

ヘッダーを付けるのは Claude Code で、プロキシは置き換えるだけです。
変数名を `ANTHROPIC_AUTH_TOKEN` にしているのは、Claude Code がこの変数の値を `Authorization: Bearer` で送るからです。
ほかの宛先に送られたリクエストでは置き換えられないので、本物のキーは漏れません。

**サンドボックスを作る前に登録します**。
環境変数にプレースホルダーが入るのは、サンドボックスを作るときだからです。

`--sandbox` を付けないと、すべてのサンドボックスに `ANTHROPIC_AUTH_TOKEN` が設定されます。
いつも LiteLLM を使うならそれでも構いませんが、Anthropic に直接つなぐサンドボックスもあるなら付けておきます。

なお、`sbx secret set anthropic` で仮想キーを登録しても使えません。
そちらのキーが付くのは、`api.anthropic.com` など決まった宛先だけです。

#### キーをパスワードマネージャーなどから取り出す

仮想キーがあまり変わらないなら、**値を直接登録するほうが簡単です**。
macOS ならキーチェーンに保存され、サンドボックスには入りません。

キーが定期的に変わる場合などは、値の代わりに 1Password の参照やコマンドを指定できます。

```bash
# 1Password から
sbx secret set-custom --sandbox my-app \
  --host litellm.example.com --env ANTHROPIC_AUTH_TOKEN \
  --ref 'op://Work/LiteLLM/credential' --refresh 55m

# 任意のコマンドの標準出力から
sbx secret set-custom --sandbox my-app \
  --host litellm.example.com --env ANTHROPIC_AUTH_TOKEN \
  --command 'my-litellm-token' --refresh 10m
```

コマンドはサンドボックスの中ではなく、ホストで実行されます。
有効期限の短いトークンを発行している組織なら、この方法が向いています。

`--refresh 55m` は、取り出した値をホスト側で 55 分間キャッシュする指定です。
期限が切れると、次にキーが必要になったときに取り出し直します。
`--refresh` を付けないと、必要になるたびに取り出します。

`--command` に指定するスクリプトは、**サンドボックスから書き換えられる場所に置いてはいけません**。
エージェントが書き換えると、ホストで実行されてしまいます。

#### 1Password を使う場合は承認に注意する

`sbx` は、ホストで `op read` を実行して 1Password から値を取り出します。
`op` を 1Password アプリと連携させている場合、[承認は次の条件で切れます](https://www.1password.dev/cli/app-integration-security)。

- 10 分間使わなかったとき
- 承認から 12 時間たったとき
- 1Password アプリがロックされたとき

`--refresh 55m` の間隔は 10 分より長いので、ほかに `op` を使っていなければ、**更新のたびに Touch ID などの承認を求められる** と考えられます。
離席中だと承認できず、キーを取り出せないので、Claude Code のリクエストも失敗しそうです。
`sbx` のドキュメントには更新時の承認についての説明がなく、実機でも確認していないので、使う前に試してみてください。

| 方法 | 承認 | 向いている場合 |
|---|---|---|
| 値を直接登録する | 不要 | キーがあまり変わらない。エージェントを放置して動かす |
| `--ref` で `--refresh` を長くする | 減るが、なくならない | PC の前で作業する |
| 1Password のサービスアカウントを使う | 不要 | キーが変わり、無人でも動かす |

サービスアカウントは、環境変数 `OP_SERVICE_ACCOUNT_TOKEN` で認証します。
ただし、`op` を実行する `sbx` のデーモンにこの変数を渡す方法は、ドキュメントでは見つかりませんでした。

### 2. 通信を許可する

```bash
sbx policy allow network litellm.example.com
```

組織が Docker の AI Governance で通信のポリシーを管理している場合、許可できるのは組織のルールだけです。
手元で追加しても効かないので、管理者に許可してもらいます。
`sbx policy ls` の最初の行に `Governance: Managed by ...` と出ていれば、これに該当します。

### 3. 起動する

```bash
cd ~/my-app
sbx run --name my-app \
  -e ANTHROPIC_BASE_URL=https://litellm.example.com \
  -e CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1 \
  claude
```

URL は秘密情報ではないので、`-e` で渡して構いません。
**末尾に `/v1` は付けません**。
Claude Code が `/v1/messages` を付け足すので、`/v1/v1/messages` になって失敗します。

`CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC` は必須ではありません。
モデルへのリクエスト以外にも、Claude Code はテレメトリなどで `api.anthropic.com` に接続します。
手元の検証では、これを付けると `claude -p` の実行中の接続先は LiteLLM だけになりました。

`-e` の値は、作成時にサンドボックスに保存されます。
次からは `sbx run --name my-app` だけで再開できます。

### 4. 確認する

まず 1 回だけ実行してみます。

```bash
sbx exec my-app claude -p "say hello"
```

対話モードでは `/status` を見ます。
`Anthropic base URL` に LiteLLM の URL、`Auth token` に `ANTHROPIC_AUTH_TOKEN` が出ていれば、設定は届いています。

プロキシの側は、ホストで確認します。

```bash
sbx policy log my-app
```

`litellm.example.com` の `PROXY` の列が `forward` になっている必要があります。
`transparent` や `forward-bypass` では TLS をほどかないので、キーは置き換えられません。

## 組織独自のモデル名を使っている場合

Claude Code は、選んだモデルの ID をそのまま LiteLLM に送ります。
組織の LiteLLM が `corp-claude-opus` のような名前でモデルを公開していると、標準の設定では見つかりません。
試したところ、次のエラーになりました。

```text
API Error: 403 The requested model 'claude-opus-5' is not available for this API key, or the model name is invalid.
```

このとき Claude Code は `claude-opus-5-6`、`claude-opus-5-5`、`claude-opus-5` の順に試していました。
エラーに出るのは最後に試したモデルなので、**自分が選んだモデルとは限りません**。

対処には、`modelOverrides` が向いています。
プロジェクトの `.claude/settings.json` に、Anthropic のモデル ID と LiteLLM での名前の対応を書きます。

```json
{
  "modelOverrides": {
    "claude-opus-5-6": "corp-claude-opus",
    "claude-haiku-5-5": "corp-claude-haiku"
  }
}
```

ホストの `~/.claude` はサンドボックスに引き継がれないので、プロジェクトの側に書く必要があります。
秘密情報は含まれないので、コミットしてチームで共有できます。

`-e ANTHROPIC_MODEL=corp-claude-opus` と指定する方法でも動きます。
ただし、Claude Code にとっては知らないモデルなので、次の警告が出ました。

```text
Claude Code doesn't recognize the model "corp-claude-opus", so it assumes a context window of 1m tokens.
```

実際のコンテキストの長さが違うと、会話を圧縮するタイミングがずれます。
`modelOverrides` なら、どのモデルなのかを Claude Code が分かっているので、この警告は出ませんでした。

裏側の処理には Haiku も使われます。
メインのモデルだけでなく、**Haiku に当たるモデルも忘れずに対応付けておきます**。

LiteLLM 側の名前が Anthropic のモデル ID と同じなら、この設定は要りません。

## 社内のネットワークの場合

### VPN や社内プロキシ

サンドボックスからの通信は、ホスト側のプロキシを通って出ていきます。
VPN の中にある LiteLLM でも、ホストからつながるなら、サンドボックスのために VPN を設定する必要はないはずです。
会社の HTTP プロキシも、標準では OS の設定がそのまま使われます。

LiteLLM には直接つなぎ、それ以外は会社のプロキシを通したい場合は、除外の設定をします。

```bash
sbx settings set no_proxy.sandbox "litellm.example.com"
sbx daemon restart
```

すでに `no_proxy` を設定しているなら、その内容も一緒に書きます。
`no_proxy.sandbox` は追加ではなく、置き換えになるためです。

### 証明書が社内の認証局のもの

`forward` の通信では、TLS の接続が 2 つに分かれます。

| 区間 | サーバー証明書 | 検証する側 |
|---|---|---|
| サンドボックス → `sbx` のプロキシ | プロキシの CA が署名したもの | サンドボックス。設定済み |
| `sbx` のプロキシ → LiteLLM | LiteLLM の本来の証明書 | ホスト側のプロキシ |

ドキュメントにも、`forward` のリクエストではサンドボックスに社内の CA を入れる必要はないと書かれています。
社内の CA を信頼する必要があるのはホストの側です。
会社が配布している PC なら、OS に登録済みのことが多いでしょう。
ただし、`sbx` のプロキシが OS の証明書ストアを使うのかどうかは、ドキュメントからは確認できませんでした。

うまくいかないからといって、サンドボックスの中で `SSL_CERT_FILE` などを社内の CA だけに向けてはいけません。
プロキシの CA を信頼しなくなり、`forward` の通信がすべて失敗します。

## 予算と使用量を確認する

自分の仮想キーの状態は、そのキー自身で確認できます。
管理者の権限は要りません。

```bash
curl -s https://litellm.example.com/key/info \
  -H "Authorization: Bearer $LITELLM_KEY" \
  | jq '.info | {spend, max_budget, budget_reset_at, expires, models}'
```

使い始めたら、**`spend` が増えていることを一度確認しておく** ことをお勧めします。
LiteLLM は使った金額を価格表から計算していて、価格表にないモデルは 0 ドルとして記録します。
その場合、`max_budget` を設定していても止まりません。

上限を 0.000001 ドルにしたキーで試すと、次のようになりました。

| LiteLLM の価格表 | `claude-opus-5-6` の記録 | 2 回目のリクエスト |
|---|---|---|
| 1.115.1 に同梱されているもの | 0 ドル | 通ってしまう |
| 起動時に取得した最新のもの (標準) | 0.00014 ドル | 拒否される |

外部への通信を制限した環境で運用していると、同梱の価格表が使われます。
新しいモデルを使っているのに `spend` が 0 のままなら、管理者に伝えたほうがよさそうです。

金額の反映には少し時間がかかります。

## LiteLLM を必ず通るようにする

ここまでの設定は、Claude Code の接続先を変えただけです。
Balanced のポリシーでは `api.anthropic.com` への通信も許可されているので、LiteLLM を通らない経路が残っています。

組織の方針で LiteLLM の利用が決まっているなら、作成するときに拒否のルールを追加しておくと確実です。

```bash
sbx run --name my-app \
  --deny-network api.anthropic.com \
  -e ANTHROPIC_BASE_URL=https://litellm.example.com \
  -e CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1 \
  claude
```

作成済みのサンドボックスには、`sbx policy deny network --sandbox my-app api.anthropic.com` で追加できます。

この場合、Claude Code の WebFetch が失敗するようになります。
アクセスする前に、宛先の安全性を `api.anthropic.com` に問い合わせるためです。
この確認は、Claude Code の設定で `skipWebFetchPreflight` を `true` にすると省略できます。

## チームに配るなら kit にする

全員に同じコマンドを実行してもらう代わりに、設定をまとめた kit を配る方法もあります。

`litellm-gateway/litellm-gateway.yaml`:

```yaml
# syntax=docker/sandbox-kit:3
schemaVersion: "3"
kind: mixin
displayName: LiteLLM gateway

args:
  baseUrl:
    default: https://litellm.example.com
    env: ANTHROPIC_BASE_URL

capabilities:
  - type: com.docker.sandbox/network-policy@1
    config:
      runtime:
        allow:
          - litellm.example.com:443
  - type: com.docker.sandbox/credential@1
    config:
      service: litellm
      phase: runtime
      apiKey:
        name: ANTHROPIC_AUTH_TOKEN
        proxyManaged: true
        inject:
          - domain: litellm.example.com
            header: Authorization
            format: "Bearer %s"
```

URL、通信の許可、キーの渡し方がすべて入っています。
使う人は、自分の仮想キーを登録して kit を指定するだけです。

```bash
sbx secret set litellm
sbx run --name my-app --kit ./litellm-gateway claude
```

初回は、kit がどのキーをどの宛先に送るのかを確認され、承認すると使えます。
キーそのものは kit に含まれないので、リポジトリに置いて共有できます。

この kit は、仕様 (v3) の JSON Schema に合っていることだけを確認しました。

## 知っておくとよいこと

### 登録済みの Anthropic のキーがあっても動く

すでに `sbx secret set anthropic` を実行していると、二重に設定することになって心配になります。
Docker が公開している Claude Code の kit の例では、このとき `apiKeyHelper` に `echo proxy-managed` が設定されます。

Claude Code は `apiKeyHelper` より `ANTHROPIC_AUTH_TOKEN` を優先します。
両方を設定して試したところ、`Authorization` にはプレースホルダー、`x-api-key` には `proxy-managed` という値が送られました。
LiteLLM は `Authorization` のほうを見るので、問題なく認証されました。

### `ANTHROPIC_API_KEY` ではなく `ANTHROPIC_AUTH_TOKEN` を使う

LiteLLM は `x-api-key` も受け付けるので、`ANTHROPIC_API_KEY` でも動きます。
ただし、対話モードでは初回にこのキーを使ってよいか確認されます。
`ANTHROPIC_AUTH_TOKEN` なら確認はありません。

### `--model` と `--provider` を使う方法もある

`sbx` には、モデルの接続先を選ぶ `--model` と `--provider` もあり、独自のエンドポイントも登録できます。
この方法では、ホストで動く `llmman` というサービスが間に入って転送します。

機能全体が実験的で、LiteLLM の手前にもう 1 段増えることになります。
すでに LiteLLM があるなら、環境変数で直接つなぐほうが単純です。

### 手元の LiteLLM に HTTP でつなぐ場合

動作を試すために、自分の PC で LiteLLM を動かすこともあると思います。
v0.55.0 から、キーが置き換わるのは **標準では HTTPS のリクエストだけ** です。
ホストの LiteLLM に HTTP でつなぐときは、`sbx settings set secret.allowPlaintextHTTP localhost` が必要になります (v0.56.0 以降)。

## うまくいかないとき

LiteLLM が返すエラーに、受け取ったキーの一部が出てくるので手がかりになります。

| 症状 | 確認すること |
|---|---|
| 401 `Received=` の後がプレースホルダー (`sbx-` など) | 置き換えられていない。`set-custom` の `--host` と URL のホスト名が同じか、`sbx policy log` の `PROXY` が `forward` か |
| 401 `Received=prox****aged` | `ANTHROPIC_AUTH_TOKEN` が届いていない。サンドボックスを作った後で登録していないか |
| 接続が拒否される | `sbx policy log` で確認して許可する。組織が管理しているなら管理者に依頼する |
| 403 `not available for this API key` | `/v1/models` で使えるモデルを確認し、`modelOverrides` で対応付ける |
| 422 `Budget has been exceeded!` | `/key/info` で予算とリセットの日時を確認する |
| `There's an issue with the selected model` | `ANTHROPIC_BASE_URL` の末尾に `/v1` を付けていないか |
| しばらく使っていると急に失敗する (`--ref` を使っている場合) | 1Password の承認待ちになっていないか、アプリがロックされていないか |
| 証明書のエラー | ホストで `curl` が成功するか、`PROXY` が `forward` か |
| ログイン画面が出る | `ANTHROPIC_AUTH_TOKEN` が設定されているか |

`There's an issue with the selected model` は、メッセージに惑わされやすいところです。
モデルを変えても直らないときは、URL の間違いで LiteLLM が 404 を返しているのかもしれません。

サンドボックスを作った後でキーを登録した場合は、作り直すのが簡単です。
残したいなら、`sbx secret ls` でプレースホルダーを調べて、`sbx run --name my-app -e ANTHROPIC_AUTH_TOKEN=<プレースホルダー>` で渡します。

## 制約

- キーの値は隠せるが、**そのキーを使ったリクエストはエージェントから送れる**。予算とモデルの制限は LiteLLM の側でかけておく必要がある
- Remote Control と音声入力は使えない。どちらも claude.ai へのログインが必要なため
- プロンプトと、エージェントが読んだコードの内容は LiteLLM を通る。ログに何が残るのかを管理者に確認しておくとよい
- LiteLLM は Claude 以外のモデルも Claude Code から呼べるようにしてくれるが、Anthropic はその使い方をサポートしていない

## まとめ

- URL は `-e ANTHROPIC_BASE_URL` で、仮想キーは `sbx secret set-custom` で渡す。HTTPS なので、特別な設定は要らない
- 組織独自のモデル名は `modelOverrides` で対応付ける。Haiku も忘れない
- 使い始めたら `/key/info` で `spend` が増えていることを確認する
- 必ず LiteLLM を通すなら `api.anthropic.com` を拒否する
- チームで使うなら kit にまとめる

`sbx` はエージェントができることの範囲を、LiteLLM は使う量と相手を制限します。
承認なしでエージェントを動かすなら、金額の上限があるだけでも安心感が違います。

## 参考

- [Configure custom secrets](https://docs.docker.com/sandboxes-cli/configuration/credentials/custom-secrets/)
- [Use a dynamic secret source](https://docs.docker.com/sandboxes-cli/configuration/credentials/secret-sources/#use-a-dynamic-secret-source)
- [1Password app integration security](https://www.1password.dev/cli/app-integration-security)
- [How credential injection works](https://docs.docker.com/sandboxes/credentials/injection/)
- [Settings](https://docs.docker.com/sandboxes-cli/configuration/settings/)
- [Configure an upstream proxy](https://docs.docker.com/sandboxes-cli/configuration/upstream-proxy/)
- [Troubleshoot the Docker Sandboxes CLI](https://docs.docker.com/sandboxes-cli/troubleshooting/) (API calls fail with a certificate error)
- [Use local and hosted models](https://docs.docker.com/sandboxes-cli/configuration/models/)
- [Docker Sandboxes release notes](https://docs.docker.com/sandboxes-cli/release-notes/)
- [docker/sandbox-kit-spec](https://github.com/docker/sandbox-kit-spec)
- [Connect Claude Code to an LLM gateway](https://code.claude.com/docs/en/llm-gateway-connect)
- [Model configuration](https://code.claude.com/docs/en/model-config) (`modelOverrides`)
- [Connect Claude Code to LiteLLM](https://docs.litellm.ai/docs/proxy/client_setup/claude_code)
- [LiteLLM Virtual Keys](https://docs.litellm.ai/docs/proxy/virtual_keys)
