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
  Docker Sandboxes (sbx) の中で動かす Claude Code を、Anthropic の API ではなく LiteLLM Proxy につなぐ方法を調べた。
  設定する環境変数は 2 つだけだが、キーをサンドボックスに入れずに済ませるには、HTTP での置き換えの許可など sbx 側の設定も必要になる。
---

これまで、AI エージェントを microVM の中で動かす Docker Sandboxes (`sbx`) について、[特徴と始め方]({{< ref "docker-sandboxes" >}})と[中で Docker を使う方法]({{< ref "docker-sandboxes-build-compose" >}})を書きました。
今回は、サンドボックスの中の Claude Code を [LiteLLM Proxy](https://docs.litellm.ai/) 経由で使う方法です。

`sbx` はエージェントを閉じ込めて API キーを隠してくれますが、いくら使ったか、どのモデルを使ってよいかは管理しません。
LiteLLM を間に置くと、キーごとの予算やモデルの制限、利用の記録をそちらに任せられます。
Amazon Bedrock などへの切り替えも、サンドボックス側の設定を変えずに行えます。

先に結論を書いておきます。

- Claude Code に渡すのは `ANTHROPIC_BASE_URL` と `ANTHROPIC_AUTH_TOKEN` の 2 つ
- `ANTHROPIC_AUTH_TOKEN` には本物のキーを入れない。**`sbx secret set-custom` で登録** すると、中にはプレースホルダーだけが入る
- ホストで動かす LiteLLM に HTTP でつなぐなら、**`secret.allowPlaintextHTTP` を `localhost` にする**。標準ではキーの置き換えが HTTPS に限られ、401 になる
- 渡すのはマスターキーではなく、**予算とモデルを絞った仮想キー**
- 予算は、LiteLLM の価格表にそのモデルが載っていないと効かない

> `sbx` については、v0.57.0 (2026-12-16) の時点の公式ドキュメントを読んでまとめたもので、実際に動かして確認したものではありません。
> Claude Code (2.1.358) と LiteLLM (1.115.1) の組み合わせは、普通の Linux で動かして確認しました。
> `sbx` のプロキシの代わりに、宛先とヘッダーを書き換える簡単なプロキシを自作して間に置いています。
> API もモックなので、本物のモデルの応答は確認していません。

## 全体の構成

{{< figure src="sbx-litellm-overview.svg" alt="ホストの上で、サンドボックスの中の Claude Code、sbx のプロキシ、LiteLLM が順に並ぶ構成図。Claude Code はプレースホルダーだけを持ち、sbx のプロキシがそれを仮想キーに置き換え、LiteLLM が本物の API キーを付けて Anthropic API などに送る。LiteLLM は PostgreSQL を使う。サンドボックスから見た宛先は host.docker.internal の 4000 番で、プロキシが localhost の 4000 番に読み替える。" >}}

キーが 2 段階で置き換わります。

| 区間 | 使われるキー |
|---|---|
| Claude Code → `sbx` のプロキシ | プレースホルダー。外に漏れても使えない |
| `sbx` のプロキシ → LiteLLM | LiteLLM の仮想キー |
| LiteLLM → Anthropic など | 本物の API キー |

LiteLLM はサンドボックスの中ではなく、ホストか社内のサーバーで動かします。
中で動かすと、本物の API キーをサンドボックスに入れることになり、エージェントから読めてしまいます。

## LiteLLM を用意する

すでに社内などで動いている LiteLLM があるなら、[仮想キーを作るところ](#仮想キーを作る)まで飛ばしてください。

ここではホストの Docker で動かします。
`sbx` 自体は Docker Desktop や Docker Engine を必要としませんが、この手順では使います。

**置き場所は、エージェントに作業させるプロジェクトの外** にします。
本物の API キーを書いた `.env` が作業ディレクトリにあると、エージェントから読めてしまうからです。

```bash
mkdir ~/litellm && cd ~/litellm
```

`config.yaml`:

```yaml
model_list:
  - model_name: "claude-*"
    litellm_params:
      model: "anthropic/claude-*"
      api_key: os.environ/ANTHROPIC_API_KEY

general_settings:
  master_key: os.environ/LITELLM_MASTER_KEY
  database_url: os.environ/DATABASE_URL
```

Claude Code は、選んだモデルの ID をそのまま送ってきます。
`model_name` を 1 つずつ書くと、Claude Code の更新で標準のモデルが変わったときに見つからなくなるので、ワイルドカードにしました。
使えるモデルの制限は、後で仮想キーの側で行います。

`compose.yaml`:

```yaml
services:
  litellm:
    image: ghcr.io/berriai/litellm:v1.115.1
    command: ["--config", "/app/config.yaml", "--port", "4000"]
    ports:
      - "127.0.0.1:4000:4000"
    volumes:
      - ./config.yaml:/app/config.yaml:ro
    environment:
      ANTHROPIC_API_KEY: ${ANTHROPIC_API_KEY:?}
      LITELLM_MASTER_KEY: ${LITELLM_MASTER_KEY:?}
      LITELLM_SALT_KEY: ${LITELLM_SALT_KEY:?}
      DATABASE_URL: postgresql://litellm:${POSTGRES_PASSWORD:?}@db:5432/litellm
    depends_on:
      db:
        condition: service_healthy

  db:
    image: postgres:18-alpine
    environment:
      POSTGRES_USER: litellm
      POSTGRES_PASSWORD: ${POSTGRES_PASSWORD:?}
      POSTGRES_DB: litellm
    volumes:
      - db-data:/var/lib/postgresql
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U litellm"]
      interval: 2s
      timeout: 3s
      retries: 20

volumes:
  db-data:
```

- `ports` を `127.0.0.1` に限定しているのは、LAN に公開しないため。サンドボックスからの通信はホストの `localhost` に届くので、これでも接続できる
- データベースは **仮想キーを使うために必要**。なくてもマスターキーだけで動くが、予算もモデルの制限もかけられない

`.env` を作って起動します。

```bash
cat > .env <<EOF
ANTHROPIC_API_KEY=sk-ant-...
LITELLM_MASTER_KEY=sk-$(openssl rand -hex 32)
LITELLM_SALT_KEY=sk-$(openssl rand -hex 32)
POSTGRES_PASSWORD=$(openssl rand -hex 16)
EOF
chmod 600 .env

docker compose up -d
curl http://localhost:4000/health/liveliness
```

> 検証した環境では公式のイメージを取得できなかったため、LiteLLM は同じバージョンを pip でインストールして、上の `config.yaml` で動かしました。
> `compose.yaml` で確認したのは、構文と `db` の起動までです。

### 仮想キーを作る

エージェントに使わせるキーを、マスターキーとは別に作ります。

```bash
source .env
curl -s http://localhost:4000/key/generate \
  -H "Authorization: Bearer $LITELLM_MASTER_KEY" \
  -H "Content-Type: application/json" \
  -d '{
    "key_alias": "sbx-my-app",
    "models": ["claude-*"],
    "max_budget": 20,
    "budget_duration": "30d"
  }'
```

返ってきた JSON の `key` が仮想キーです。

キーの値を隠せても、**そのキーを使ったリクエストはエージェントから送れます**。
マスターキーを渡すと、エージェントが LiteLLM の管理 API を呼んで新しいキーを作ることもできてしまいます。

## サンドボックスから LiteLLM につなぐ

ここからはホストで `sbx` を操作します。

### 1. HTTP でのキーの置き換えを許可する

```bash
sbx settings set secret.allowPlaintextHTTP localhost
```

一番つまずきやすいのはここだと思います。
v0.55.0 から、プロキシがキーを置き換えるのは **標準では HTTPS のリクエストだけ** になりました。
何もしないと、プレースホルダーがそのまま LiteLLM に届いて 401 になります。

`localhost` にすると、`localhost` と `host.docker.internal` 宛ての HTTP に限って置き換えられます。
この設定は v0.56.0 で追加されたので、それより古い場合は更新が必要です。

`all` にすると、すべての宛先の HTTP が対象になります。
キーが平文でネットワークを流れるので、ほかのサーバーにある LiteLLM につなぐなら、`all` にするのではなく LiteLLM の側を HTTPS にします。

### 2. 仮想キーを登録する

```bash
sbx secret set-custom --sandbox my-app \
  --host host.docker.internal \
  --env ANTHROPIC_AUTH_TOKEN
```

値を聞かれるので、仮想キーを入力します。
これで、サンドボックスの中の `ANTHROPIC_AUTH_TOKEN` にはプレースホルダーが入り、`host.docker.internal` 宛てのリクエストを送るときに仮想キーに置き換わります。
`set-custom` は実験的機能です。

ポリシーと違って、`--host` には Claude Code が接続する名前の `host.docker.internal` を書いています。
ただし、読み替えの前後どちらの名前と比べるのかは、ドキュメントでははっきりしませんでした。
置き換えられない場合は、`--host localhost` も追加してみてください。`--host` は複数指定できます。

`--sandbox` を付けないと、すべてのサンドボックスに `ANTHROPIC_AUTH_TOKEN` が設定されます。
Anthropic に直接つなぎたいサンドボックスにも影響するので、付けておくのが安全です。

`sbx secret set anthropic` で登録しても、LiteLLM では使えません。
そちらのキーが付くのは、`api.anthropic.com` など決まった宛先だけです。

### 3. 通信を許可する

```bash
sbx policy allow network localhost:4000
```

サンドボックスの中からは `host.docker.internal` で接続しますが、**ポリシーには `localhost` と書きます**。
プロキシが `localhost` に読み替えてから接続するためです。

### 4. 起動する

```bash
cd ~/my-app
sbx run --name my-app \
  -e ANTHROPIC_BASE_URL=http://host.docker.internal:4000 \
  -e CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1 \
  claude
```

`ANTHROPIC_BASE_URL` は秘密情報ではないので、`-e` で渡して構いません。
**末尾に `/v1` は付けません**。
Claude Code が `/v1/messages` を付け足すので、`/v1/v1/messages` になって失敗します。

`CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC` は必須ではありません。
モデルへのリクエスト以外にも、Claude Code はテレメトリなどで `api.anthropic.com` に接続します。
手元の検証では、これを付けると `claude -p` の実行中の接続先は LiteLLM だけになりました。

`-e` の値は、作成時にサンドボックスに保存されます。
次からは `sbx run --name my-app` だけで再開できます。

### 5. 確認する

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

`PROXY` の列が `forward` になっている必要があります。
`transparent` や `forward-bypass` では、キーは置き換えられません。

確認に `curl` を使うときは注意が必要です。
`curl` は、`http://` の宛先には大文字の `HTTP_PROXY` を使わず、小文字の `http_proxy` だけを見ます。
環境によっては、Claude Code では成功するのに `curl` では 401 になる可能性があります。

## 別のサーバーの LiteLLM につなぐ

社内で HTTPS の LiteLLM が動いているなら、もっと簡単です。
`secret.allowPlaintextHTTP` の変更は要りません。

```bash
sbx secret set-custom --sandbox my-app \
  --host litellm.example.com \
  --env ANTHROPIC_AUTH_TOKEN
sbx policy allow network litellm.example.com

sbx run --name my-app \
  -e ANTHROPIC_BASE_URL=https://litellm.example.com \
  claude
```

| | ホストの LiteLLM | 別のサーバーの LiteLLM |
|---|---|---|
| `ANTHROPIC_BASE_URL` | `http://host.docker.internal:4000` | `https://litellm.example.com` |
| `set-custom` の `--host` | `host.docker.internal` | `litellm.example.com` |
| ポリシーで許可する宛先 | `localhost:4000` | `litellm.example.com` |
| `secret.allowPlaintextHTTP` | `localhost` | 変更不要 |

### チームで使うなら kit にする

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

使う人は、自分の仮想キーを登録して kit を指定するだけです。

```bash
sbx secret set litellm
sbx run --name my-app --kit ./litellm-gateway claude
```

初回は、kit がどのキーをどの宛先に送るのかを確認され、承認すると使えます。
こちらは kit の仕様 (v3) の JSON Schema に合っていることだけを確認しました。

## Claude Code の側で知っておくこと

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

### モデルを絞ったキーを使う場合

仮想キーの `models` を `["claude-sonnet-5-6"]` だけにして、モデルを指定せずに起動すると、次のエラーになりました。

```text
API Error: 403 The requested model 'claude-opus-5' is not available for this API key, or the model name is invalid.
```

このとき Claude Code は `claude-opus-5-6`、`claude-opus-5-5`、`claude-opus-5` の順に試していました。
エラーに出るのは最後に試したモデルなので、**自分が選んだモデルとは限りません**。
使うモデルを `-e ANTHROPIC_MODEL=claude-sonnet-5-6` で指定すれば動きます。

実際の作業では、裏側の処理に Haiku なども使われます。
絞る場合は、使うモデルを一通り許可するか、`ANTHROPIC_DEFAULT_HAIKU_MODEL` などで許可したモデルに向けておきます。

### Claude 以外のモデルも使えるが

LiteLLM は形式を変換してくれるので、GPT や Gemini も Claude Code から呼べます。
ただし、Anthropic は Claude 以外のモデルにつなぐ使い方をサポートしていません。

## 予算が効いているか確認しておく

LiteLLM の `max_budget` は、使った金額を価格表から計算して判定します。
**価格表にないモデルは 0 ドルとして記録され、いくら使っても止まりません**。

上限を 0.000001 ドルにしたキーで試した結果です。

| 価格表 | `claude-opus-5-6` の記録 | 2 回目のリクエスト |
|---|---|---|
| LiteLLM 1.115.1 に同梱されているもの | 0 ドル | 通ってしまう |
| 起動時に GitHub から取得した最新のもの (標準) | 0.00014 ドル | 拒否される |

標準では起動時に最新の価格表を取得するので、普段は問題になりません。
外部への通信を制限したサーバーで動かしている場合や、`LITELLM_LOCAL_MODEL_COST_MAP=True` を設定している場合は、同梱の価格表が使われます。
新しいモデルが出た直後も注意が必要です。

何回か使った後で、金額が増えていることを確認しておくと安心です。

```bash
curl -s "http://localhost:4000/key/info?key=<仮想キー>" \
  -H "Authorization: Bearer $LITELLM_MASTER_KEY"
```

金額の反映には少し時間がかかるので、上限をわずかに超えることもあります。

## LiteLLM を必ず通るようにする

ここまでの設定は、Claude Code の接続先を変えただけです。
Balanced のポリシーでは `api.anthropic.com` への通信も許可されているので、エージェントが環境変数を外せば直接接続できます。

LiteLLM だけを使わせたい場合は、作成するときに拒否のルールを追加します。

```bash
sbx run --name my-app \
  --deny-network api.anthropic.com \
  -e ANTHROPIC_BASE_URL=http://host.docker.internal:4000 \
  -e CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1 \
  claude
```

作成済みのサンドボックスには、`sbx policy deny network --sandbox my-app api.anthropic.com` で追加できます。

この場合、Claude Code の WebFetch が使えなくなります。
アクセスする前に、宛先の安全性を `api.anthropic.com` に問い合わせるためです。
必要なら、Claude Code の設定で `skipWebFetchPreflight` を `true` にします。

LiteLLM に登録したキー以外を持たせないことも大事です。
`sbx secret set anthropic` を登録していなければ、直接接続できても認証は通りません。

## もう 1 つの方法: `--model` を使う

`sbx` には、モデルの接続先を選ぶ `--model` と `--provider` もあります。
自分で用意したエンドポイントも登録できるので、LiteLLM にもつなげるはずです。

```bash
sbx settings set platform.allowExperimentalFeatures true
sbx settings set feature.model true
sbx settings set model.providers \
  '{"litellm":{"url":"http://localhost:4000/v1","wire":"anthropic"}}'

sbx secret set litellm
sbx run --name my-app --provider litellm --model claude-opus-5-6 claude
```

ホストで動く `llmman` というサービスが間に入り、LiteLLM に転送します。
こちらの `url` には `/v1` を付けます。

環境変数を自分で設定しなくてよいのは利点ですが、今回は次の理由で選びませんでした。

- 機能全体が実験的
- Claude Code と LiteLLM の間に、`llmman` がもう 1 段入る
- モデルを変えると、サンドボックスのコンテナが作り直される
- キーは宛先のホスト名ではなく `llmman` に渡される。ドキュメントには、`--provider` で選んだ接続先だけに制限されるわけではないという警告がある

`model.providers` の設定は全体を上書きします。
ほかの接続先を登録しているなら、`sbx settings get model.providers` で確認してから、まとめて書きます。

## うまくいかないとき

LiteLLM が返すエラーに、受け取ったキーの一部が出てくるので手がかりになります。

| 症状 | 確認すること |
|---|---|
| 401 `Received=` の後がプレースホルダー (`sbx-` など) | 置き換えられていない。`secret.allowPlaintextHTTP`、`set-custom` の `--host`、`sbx policy log` の `PROXY` の列 |
| 401 `Received=prox****aged` | `ANTHROPIC_AUTH_TOKEN` が届いていない。サンドボックスを作った後で登録していないか |
| 403 (プロキシが返す) | ポリシーで `localhost:4000` を許可したか |
| 403 `not available for this API key` | 仮想キーの `models` と、使っているモデル |
| 422 `Budget has been exceeded!` | 仮想キーの予算を使い切っている |
| モデルが存在しないと言われる | `ANTHROPIC_BASE_URL` の末尾に `/v1` を付けていないか |
| ログイン画面が出る | `ANTHROPIC_AUTH_TOKEN` が設定されているか |

最後から 2 番目は、メッセージに惑わされやすいところです。
実際の原因は URL の間違いで LiteLLM が 404 を返していることなのですが、Claude Code には `There's an issue with the selected model` と表示されます。

`set-custom` の値が環境変数に入るのは、サンドボックスを作るときです。
後から登録した場合は、`sbx secret ls` でプレースホルダーを調べて `sbx run --name my-app -e ANTHROPIC_AUTH_TOKEN=<プレースホルダー>` で渡すか、サンドボックスを作り直します。

## 制約

- **Claude のサブスクリプションとは組み合わせにくい**。LiteLLM には `/login` のトークンを Anthropic に転送する使い方もある。しかし、サンドボックスの中のトークンはプレースホルダーで、本物に置き換わるのは Anthropic 宛てのときだけなので、LiteLLM を通すと動かないと思われる (未確認)
- Remote Control と音声入力は使えない。どちらも claude.ai へのログインが必要なため
- LiteLLM には、プロンプトと、エージェントが読んだコードの内容が流れる。共用のサーバーなら、ログに何を残す設定なのかを確認しておく

## まとめ

- `ANTHROPIC_BASE_URL` は `-e` で、`ANTHROPIC_AUTH_TOKEN` は `sbx secret set-custom` で渡す
- ホストの LiteLLM に HTTP でつなぐなら `secret.allowPlaintextHTTP` を `localhost` に、ポリシーは `localhost:4000` を許可する
- エージェントに渡すのは仮想キーにして、予算が実際に記録されていることを確認する
- 必ず LiteLLM を通したいなら、`api.anthropic.com` を拒否する

`sbx` がキーを隠し、LiteLLM が使い方を制限するので、役割がきれいに分かれます。
承認なしでエージェントを動かすなら、金額の上限があるだけでも安心感が違います。

## 参考

- [Configure custom secrets](https://docs.docker.com/sandboxes-cli/configuration/credentials/custom-secrets/)
- [How credential injection works](https://docs.docker.com/sandboxes/credentials/injection/)
- [Settings](https://docs.docker.com/sandboxes-cli/configuration/settings/) (`secret.allowPlaintextHTTP`)
- [Develop and test locally](https://docs.docker.com/sandboxes-cli/workflows/development/) (Accessing host services from a sandbox)
- [Use local and hosted models](https://docs.docker.com/sandboxes-cli/configuration/models/)
- [Docker Sandboxes release notes](https://docs.docker.com/sandboxes-cli/release-notes/)
- [docker/sandbox-kit-spec](https://github.com/docker/sandbox-kit-spec)
- [Connect Claude Code to an LLM gateway](https://code.claude.com/docs/en/llm-gateway-connect)
- [Connect Claude Code to LiteLLM](https://docs.litellm.ai/docs/proxy/client_setup/claude_code)
- [LiteLLM Docker quick start](https://docs.litellm.ai/docs/proxy/docker_quick_start)
