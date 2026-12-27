---
title: "Docker Sandboxes の中で docker build と Docker Compose を使う"
date: 2026-12-23T13:00:00+09:00
draft: false
tags: ["Docker", "Sandbox", "Docker Compose", "AI Agent"]
image: cover.png
author: "@yteraoka"
categories:
  - IT
description: |
  Docker Sandboxes (sbx) のサンドボックスの中で、docker build と Docker Compose を使う方法を調べた。
  コマンドは普段と同じだが、サンドボックスの停止、二段階のポート公開、build 中の証明書エラー、ディスクの容量など、つまずきやすい点がある。
---

この記事は [3-shake Advent Calendar 2026](https://qiita.com/advent-calendar/2026/3-shake) シリーズ 3 の 18 日目の記事です。

[前回の記事]({{< ref "docker-sandboxes" >}})では、AI エージェントを microVM の中で動かす Docker Sandboxes (`sbx`) の特徴と始め方を書きました。
今回は、サンドボックスの中で `docker build` を行う方法と、Docker Compose を利用する方法です。

先に結論を書いておきます。

- サンドボックスには **専用の Docker Engine が入っている** ので、`docker build` や `docker compose up` は普段と同じコマンドで動く。ホスト側に Docker は要らない
- ブラウザから見るには、Compose の `ports` に加えて **`sbx port publish` が必要**
- 自分で `docker` コマンドを使うだけなら、エージェントなしの **`sbx run shell`** でよい。エージェントに任せるなら `claude` などを指定する
- シェルやエージェントを終了すると **サンドボックスごとコンテナも止まる**。動かし続けるなら `sbx run -d` で起動する
- build の中の HTTPS 通信が証明書エラーになったら、**プロキシの CA を build に渡す**
- イメージ用のディスクは標準で 10 GB。後から広げられないので、**作成する前に決めておく**

> `sbx` については、v0.57.0 (2026-12-16) の時点の公式ドキュメントを読んでまとめたもので、実際に動かして確認したものではありません。
> 記事に載せた Dockerfile と Compose ファイルは、サンドボックスではない普通の Linux の Docker Engine 29.10.1 と Compose v5.8.1 で動作を確認しました。
> 証明書の対処は、TLS を終端するプロキシ (mitmproxy) を間に置いて、似た状況を作って試しています。

## 全体の構成

{{< figure src="sbx-compose-overview.svg" alt="サンドボックスの中で Docker Compose を動かしたときの構成図。ホストのブラウザは localhost の 8080 番に接続し、sbx port publish でサンドボックスの 8000 番に、さらに Compose の ports で web コンテナの 8000 番につながる。web コンテナは redis コンテナに接続する。コンテナから外部への通信は、ホスト側のプロキシを通る。" >}}

エージェント、Docker Engine、コンテナはすべて同じ VM の中にあります。
ここで動かしたコンテナは、ホストの `docker ps` には出てきません。

`docker.sock` のマウントも、特権を付けた Docker-in-Docker の準備も不要です。
組み込みのエージェントも、エージェントなしの `shell` も、標準で Docker Engine、Compose、Buildx 入りのイメージを使います。

`--template` でイメージを指定する場合だけは注意が必要です。
`docker/sandbox-templates` では、`claude-code-docker` のように **`-docker` が付いたもの** に Docker Engine が入っています。

## 準備

### ディスクの容量を決めてから作る

イメージ、コンテナ、ボリュームは `/var/lib/docker` に保存され、標準の容量は 10 GB です。
この大きさは **サンドボックスを作るときに決まり、後から変更できません**。
言語のイメージをいくつか使うだけで埋まるので、先に標準値を変えておくのがよさそうです。

```bash
sbx settings set sandbox.disk.dockerVolume 30g
```

イメージのキャッシュはサンドボックスごとに別です。
複数のサンドボックスを作ると、同じベースイメージをそれぞれでダウンロードします。

### 起動する

`sbx run` に何を指定するかは、`docker` コマンドを誰が実行するかで選びます。

| 指定 | 向いている場合 |
|---|---|
| `shell` | 自分で `docker` コマンドを実行する。エージェントは入っていない |
| `claude` など | エージェントに build や起動、動作確認まで任せる |

自分で `docker build` や `docker compose` を実行するだけなら、`shell` で十分です。
Claude Code へのログインも、API キーの登録も要りません (`sbx login` は必要です)。

```bash
cd ~/my-app
sbx run --name my-app shell
```

サンドボックスの中の bash が開くので、そのまま `docker` コマンドを実行できます。

エージェントに任せる場合は、`shell` を `claude` に変えます。

```bash
sbx run --name my-app claude
```

後は「build して」「Compose で起動して」と頼めば、サンドボックスの中で実行されます。

この記事の以降の例では `shell` を使います。
エージェントを使う場合は `claude` などに読み替えてください。ほかの手順は同じです。

どちらの場合も、別のターミナルからコマンドを実行するには `sbx exec` を使います。
作業ディレクトリは、マウントしたプロジェクトのディレクトリです。

```bash
# コマンドを 1 つ実行する
sbx exec my-app docker version

# シェルに入る
sbx exec -it my-app bash
```

以降、`sbx` で始まるコマンドはホストで、`docker` で始まるコマンドはサンドボックスの中で実行します。
ホストで `docker` をそのまま実行すると、ホスト側の Docker に対する操作になるので注意してください。

## 例に使うアプリケーション

Redis でアクセス回数を数えるだけの Flask アプリケーションです。

`app.py`:

```python
import os

import redis
from flask import Flask

app = Flask(__name__)
db = redis.Redis(host=os.environ.get("REDIS_HOST", "localhost"))


@app.get("/")
def index():
    return f"{db.incr('count')} 回目のアクセスです\n"
```

`requirements.txt`:

```text
flask
gunicorn
redis
```

`Dockerfile`:

```dockerfile
FROM python:3.13-slim
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY app.py .
CMD ["gunicorn", "--bind", "0.0.0.0:8000", "app:app"]
```

サンドボックス用に特別なことは何も書いていません。

## docker build を使う

### まずは普通に build する

```bash
docker build -t my-app:dev .
```

ネットワークのポリシーが Balanced なら、コンテナレジストリや主なパッケージのリポジトリへの通信は許可済みです。
それ以外の場所からダウンロードしている場合は、拒否されて build が失敗します。
ホスト側で確認して、必要な宛先を追加します。

```bash
sbx policy log my-app
sbx policy allow network --sandbox my-app downloads.example.com
```

レジストリやダウンロード用のサイトは、実際のファイルを別のホスト名から配っていることがあります。
許可したのに失敗するときは、`sbx policy log` で **本当に接続しようとしたホスト名** を見るのが確実です。

### 証明書エラーになる場合

`RUN` の中の HTTPS 通信だけが、次のようなエラーで失敗することがあります。

```text
[SSL: CERTIFICATE_VERIFY_FAILED] certificate verify failed: unable to get local issuer certificate
self signed certificate in certificate chain
```

サンドボックスからの通信は、ホスト側のプロキシを通ります。
プロキシは API キーを付け加えるために TLS を一度ほどき、独自の CA で署名した証明書を返すことがあります。
サンドボックス本体はこの CA を信頼していますが、**build に使うベースイメージは信頼していません**。

プロキシの通り方は、`sbx policy log` の `PROXY` の列で分かります。

| 値 | TLS | サンドボックスの CA |
|---|---|---|
| `forward` | プロキシが一度ほどく | 必要 |
| `forward-bypass` | そのまま通す | 不要 |
| `transparent` | そのまま通す | 不要 |

ドキュメントを読む限り、build に `HTTP_PROXY` などを渡していなければ `transparent` になり、このエラーは起きないはずです。
そのため、最初から対策を入れるのではなく、**普通に build してみて、失敗したら対処する** 順番で十分です。

なお、会社のネットワークが TLS の中身を検査している場合は、`forward-bypass` や `transparent` で会社の CA の証明書が見えます。
その場合は、会社の CA も同じように渡す必要があります。

#### ドキュメントの方法: CA をイメージに入れる

プロキシの CA は、サンドボックスの中の環境変数 `PROXY_CA_CERT_B64` に入っています。
これをファイルに書き出します。

```bash
printf '%s' "$PROXY_CA_CERT_B64" | base64 -d > sbx-proxy-ca.crt
```

Dockerfile では、HTTPS を使うコマンドより前で登録します。

```dockerfile
FROM python:3.13-slim
COPY sbx-proxy-ca.crt /usr/local/share/ca-certificates/sbx-proxy-ca.crt
RUN update-ca-certificates
```

build するときに、プロキシの設定も渡します。

```bash
docker build \
  --build-arg HTTP_PROXY --build-arg HTTPS_PROXY --build-arg NO_PROXY \
  -t my-app:dev .
```

簡単ですが、気になる点が 2 つあります。

- `sbx-proxy-ca.crt` がないと build できない Dockerfile になり、CI やほかの人の環境で困る
- できあがったイメージが、サンドボックスのプロキシの CA を信頼したままになる

#### 別の方法: build のときだけ CA を渡す

そこで、BuildKit の secret を使う方法を試しました。
`RUN --mount=type=secret` で渡したファイルは、イメージに残りません。

```dockerfile
FROM python:3.13-slim
WORKDIR /app
COPY requirements.txt .
RUN --mount=type=secret,id=proxy-ca \
    if [ -f /run/secrets/proxy-ca ]; then \
      cat /etc/ssl/certs/ca-certificates.crt /run/secrets/proxy-ca > /tmp/ca.crt; \
      export PIP_CERT=/tmp/ca.crt; \
    fi; \
    pip install --no-cache-dir -r requirements.txt && rm -f /tmp/ca.crt
COPY app.py .
CMD ["gunicorn", "--bind", "0.0.0.0:8000", "app:app"]
```

サンドボックスの中では、CA を書き出してから secret として渡します。

```bash
printf '%s' "$PROXY_CA_CERT_B64" | base64 -d > /tmp/proxy-ca.crt

docker build \
  --secret id=proxy-ca,src=/tmp/proxy-ca.crt \
  --build-arg HTTP_PROXY --build-arg HTTPS_PROXY --build-arg NO_PROXY \
  -t my-app:dev .
```

secret を渡さなければ `if` の中は実行されないので、CI では今までどおり `docker build .` で動きます。
手元の検証では、次の結果になりました。

| Dockerfile | TLS を終端するプロキシの後ろ | できたイメージの CA |
|---|---|---|
| 対策なし | 証明書エラーで失敗 | - |
| `COPY` で CA を入れる | 成功 | 1 つ増えている |
| secret で CA を渡す | 成功 | 元のまま |

CA の指定方法はツールによって違います。

| ツール | 環境変数 | 渡すファイル |
|---|---|---|
| pip | `PIP_CERT` | 元の CA と連結したもの |
| curl | `CURL_CA_BUNDLE` | 元の CA と連結したもの |
| npm (Node.js) | `NODE_EXTRA_CA_CERTS` | 追加する CA だけでよい |

npm の場合は連結しなくてよいので、もっと短く書けます。

```dockerfile
RUN --mount=type=secret,id=proxy-ca \
    if [ -f /run/secrets/proxy-ca ]; then export NODE_EXTRA_CA_CERTS=/run/secrets/proxy-ca; fi; \
    npm ci
```

Node.js は標準では OS の CA を見ないので、`update-ca-certificates` を使う方法でも、npm にはこの環境変数が必要です。

### プライベートレジストリを使う

Docker Hub は、`sbx login` のセッションが使われます。
GitHub Container Registry などから pull したり push したりする場合は、**ホスト側で** 認証情報を登録します。

```bash
gh auth token | sbx secret set --sandbox my-app --registry ghcr.io --password-stdin
```

認証はホスト側のプロキシが行うので、サンドボックスの中にトークンは書き込まれません。

`--sandbox` を付け忘れると、サンドボックスを作るときのイメージの取得にだけ使われ、**中の `docker pull` では使われません**。
すべてのサンドボックスで使うなら `--all-sandboxes` を指定しますが、反映されるのは登録した後に作ったサンドボックスだけです。

push できるトークンを渡すと、エージェントも push できるようになります。
pull しか使わないなら、読み取り専用のトークンを用意したほうが安全です。

### できたイメージをホストで使う

build したイメージは、サンドボックスの中にしかありません。
ホストの Docker で使うには、ファイルに書き出して読み込みます。

```bash
# サンドボックスの中で
docker image save my-app:dev -o my-app.tar

# ホストで
docker image load -i my-app.tar
```

プロジェクトのディレクトリを直接マウントしていれば、`my-app.tar` はそのままホストから見えます。
clone モードなどの場合は、`sbx cp` で取り出します。
どちらの場合も、間違えてコミットしないように `.gitignore` に入れておくとよいでしょう。

Apple シリコンの Mac では、サンドボックスの中も arm64 の Linux です。
何も指定せずに build すると arm64 のイメージになるので、amd64 のサーバーで動かすイメージは CI で build するほうが確実です。

## Docker Compose を使う

### 起動する

`compose.yaml` も普段どおりです。

```yaml
services:
  web:
    build: .
    ports:
      - "8000:8000"
    environment:
      REDIS_HOST: redis
    depends_on:
      redis:
        condition: service_healthy

  redis:
    image: redis:8-alpine
    volumes:
      - redis-data:/data
    healthcheck:
      test: ["CMD", "redis-cli", "ping"]
      interval: 2s
      timeout: 3s
      retries: 10

volumes:
  redis-data:
```

```bash
docker compose up --build -d
docker compose ps
curl http://localhost:8000/
```

`curl` までサンドボックスの中で完結するので、エージェントが自分で起動して動作を確認できます。
データベースを使うテストを任せるときに便利です。

### ホストのブラウザから見る

Compose の `ports` で公開されるのは、**サンドボックスの中の 8000 番** です。
ホストから見るには、もう一段公開する必要があります。

```bash
sbx port publish my-app 8080:8000
```

これで `http://localhost:8080/` から見えます。

| 区間 | 設定する場所 |
|---|---|
| ホスト 8080 → サンドボックス 8000 | `sbx port publish my-app 8080:8000` |
| サンドボックス 8000 → コンテナ 8000 | `compose.yaml` の `ports: "8000:8000"` |

最初から分かっているなら、作るときに `sbx run --publish 8080:8000 --name my-app shell` と指定できます。

つながらないときに確認する点は 2 つです。

- アプリケーションが、コンテナの中で `0.0.0.0` で待ち受けているか
- `ports` を `"127.0.0.1:8000:8000"` と書いていないか。サンドボックスの中のループバックだけで待ち受けるので、ホストから届かない

2 つ目は、外部に公開しないための習慣として書いていることがあります。
`sbx port publish` は標準でホストの `127.0.0.1` だけに公開するので、サンドボックスの中では `"8000:8000"` のままで問題ありません。

データベースのポートは、ホストのツールから接続しないなら `sbx port publish` しなくて済みます。
複数のサンドボックスで同じ `compose.yaml` を使っても、VM が別なのでポート番号は衝突しません。
変える必要があるのは、`sbx port publish` で指定するホスト側の番号だけです。

### コンテナを動かし続ける

ここが一番戸惑いそうなところです。
ローカルのサンドボックスは、**最後のセッションが終わると自動で止まります**。
シェルやエージェントを終了すると、`docker compose up -d` で起動したコンテナも一緒に止まります。

`sbx exec my-app docker compose up -d` をホストから実行した場合も同じです。
ほかにセッションがなければ、起動してもすぐにサンドボックスごと止まってしまいます。

動かし続けたい場合は、`-d` を付けてサンドボックスを起動します。

```bash
sbx run -d --name my-app shell .
sbx exec my-app docker compose up --build -d
sbx port publish my-app 8080:8000
```

この場合は `sbx stop my-app` を実行するまで動き続けます。
中のシェル (`claude` で作った場合はエージェント) を使うときは、`sbx run --name my-app` で接続します。

サンドボックスを再開したときに自動でコンテナも起動したいなら、`compose.yaml` に `restart: unless-stopped` を書いておきます。
Docker Engine が起動するときに、コンテナも起動します。
書いていなければ、もう一度 `docker compose up -d` を実行します。

### データが残る範囲

| 操作 | イメージ、キャッシュ | 名前付きボリューム |
|---|---|---|
| `docker compose down` | 残る | 残る |
| `docker compose down -v` | 残る | 消える |
| `sbx stop` | 残る | 残る |
| `sbx rm` | **消える** | **消える** |

`sbx template save` で環境を保存しても、`/var/lib/docker` は含まれません。
残しておきたいデータは、`sbx rm` の前にダンプしておく必要があります。

### ホストのディレクトリをマウントする

`./src:/app/src` のような bind mount も使えます。
Docker Engine から見えるのは、サンドボックスにマウントされているファイルだけです。

そのため、プロジェクトの外を参照する `~/.aws:/root/.aws` のような書き方では、ホストのファイルは見えません。
サンドボックスの目的からすると、むしろ見えないほうが正しい動作です。
どうしても必要なディレクトリは、サンドボックスを作るときに読み取り専用で追加できます。

```bash
sbx run --name my-app shell . ~/shared-config:ro
```

### Compose で証明書エラーになる場合

`docker build` と同じことを Compose でも設定できます。
普段の `compose.yaml` は変更せず、サンドボックス用のファイルを追加します。

`compose.sbx.yaml`:

```yaml
services:
  web:
    build:
      args:
        - HTTP_PROXY
        - HTTPS_PROXY
        - NO_PROXY
      secrets:
        - proxy-ca

secrets:
  proxy-ca:
    file: /tmp/proxy-ca.crt
```

`Dockerfile` は、先ほどの secret を使うものにしておきます。

```bash
printf '%s' "$PROXY_CA_CERT_B64" | base64 -d > /tmp/proxy-ca.crt
docker compose -f compose.yaml -f compose.sbx.yaml up --build -d
```

### コンテナの中から AI の API を呼ぶ場合

`sbx secret set` で登録した API キーは、ホスト側のプロキシがリクエストに付けてくれます。
しかし、これが働くのは `forward` のプロキシを通ったときだけです。

Compose で起動したコンテナは、何も設定しなければ `transparent` を通ります。
**エージェントからは API を呼べるのに、コンテナの中のアプリケーションからは認証エラーになる**、ということが起こります。

プロキシの設定と CA をコンテナにも渡せば解決できそうですが、開発用のコンテナとしては少し大がかりです。
テストでは API をモックにするほうが簡単で、費用もかかりません。

`.env` に API キーを書いて `env_file` で渡せば動きますが、その `.env` は **エージェントからも読めます**。
キーを隠す仕組みが意味をなくすので、使うなら権限と利用額を絞った開発専用のキーにします。

## エージェントに手順を伝えておく

`shell` ではなく `claude` などを使い、エージェントに任せる場合の話です。
エージェントは、サンドボックスの中で何が違うのかを知っているとは限りません。
`CLAUDE.md` や `AGENTS.md` に書いておくと、余計な試行錯誤を減らせます。

```markdown
## Docker

- このプロジェクトは Docker Sandboxes の中で作業する。docker コマンドはそのまま使える
- 起動は `docker compose up --build -d`、確認は `curl http://localhost:8000/`
- サーバーは `0.0.0.0` で待ち受ける
- build が証明書エラーになったら `compose.sbx.yaml` を追加して実行する
- 通信が拒否されたら回避策を探さず、必要なホスト名を報告する
```

最後の 1 行は意外と大事です。
通信を拒否されたエージェントは、別のミラーを使うなど、望んでいない方法で解決しようとすることがあります。

## ディスクが足りなくなったら

サンドボックスの中で、使っていないものを消します。

```bash
docker system df
docker builder prune
docker image prune -a
```

ホスト側では、`sbx df` でサンドボックス全体の使用量を確認できます。
それでも足りなければ、`sandbox.disk.dockerVolume` を大きくしてサンドボックスを作り直します。
ボリュームのデータは消えるので、必要なものは先に取り出しておきます。

## うまくいかないとき

| 症状 | 確認すること |
|---|---|
| `docker` コマンドがない、Engine につながらない | `--template` で `-docker` の付かないイメージを指定していないか |
| build 中のダウンロードが拒否される | `sbx policy log` で宛先を確認して許可する |
| build 中に証明書エラーになる | プロキシの CA を build に渡す |
| `no space left on device` | `docker system df`。足りなければ容量を増やして作り直す |
| ホストのブラウザからつながらない | `sbx port ls`、`0.0.0.0` での待ち受け、`ports` の `127.0.0.1` |
| 起動したコンテナがいつの間にか止まる | サンドボックスが止まっていないか。`sbx run -d` を使う |
| プライベートなイメージを pull できない | `sbx secret set --registry` に `--sandbox` を付けたか |

## まとめ

- Docker Engine は最初から入っているので、`docker build` や `docker compose up` をそのまま使える
- 普段と違うのは周辺の部分で、ポートの公開、サンドボックスの寿命、プロキシの証明書、ディスクの容量に気を付ける
- 証明書の対策は必要になってから入れる。BuildKit の secret を使えば、CI と同じ Dockerfile のままで、イメージに CA も残らない
- `docker.sock` を渡さずに、エージェントへ Docker を自由に使わせられるのが、この構成の一番の利点

## 参考

- [Develop and test locally](https://docs.docker.com/sandboxes-cli/workflows/development/)
- [Troubleshoot the Docker Sandboxes CLI](https://docs.docker.com/sandboxes-cli/troubleshooting/) (Certificate errors during Docker builds)
- [Shell](https://docs.docker.com/sandboxes-cli/agents/shell/) / [Supported agents](https://docs.docker.com/sandboxes-cli/agents/)
- [Usage](https://docs.docker.com/sandboxes-cli/usage/) / [Settings](https://docs.docker.com/sandboxes-cli/configuration/settings/)
- [Authenticate to a private registry for local sandboxes](https://docs.docker.com/sandboxes-cli/configuration/credentials/registry-access/)
- [Test and monitor network policy](https://docs.docker.com/ai-governance/local/test-monitor/)
- [Isolation layers](https://docs.docker.com/sandboxes/security/isolation/)
- [dockersamples/sbx-quickstart](https://github.com/dockersamples/sbx-quickstart) (Compose を使う公式のサンプル)
