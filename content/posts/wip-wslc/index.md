---
title: "WSL コンテナを dip のように使う wip は誰に向いているのか"
date: 2026-12-15T09:00:00+09:00
draft: false
tags: ["WSL", "wslc", "Docker Compose", "Windows"]
image: cover.png
author: "@yteraoka"
categories:
  - Windows
description: |
  Docker Desktop を使わずに WSL の標準機能だけで Linux コンテナを動かせるようになったが、wslc コマンドはまだ Compose に対応していない。
  その隙間を埋める wip という CLI について、ドキュメントとソースコードを読んで、何ができて、どんな人のどんな作業に向いているのかを調べた。
---

この記事は [3-shake Advent Calendar 2026](https://qiita.com/advent-calendar/2026/3-shake) シリーズ 3 の 15 日目の記事です。

[wip](https://github.com/slidict/wip) は、Windows の WSL コンテナ (WSLC) を使った開発を楽にする CLI です。
どのようなツールで、どんな人のどんな作業に向いているのかを調べました。

先に結論を書いておきます。

- `wip.yml` に書いた設定から `wslc` のコマンドを組み立てて実行する **ラッパー**。コンテナを動かすのは WSL で、`wip` 自体はコンテナエンジンではない
- 主な機能は 2 つ。既存の `compose.yml` を読んで複数のコンテナを起動することと、`wip test` のような **プロジェクト専用の短いコマンド** を定義すること
- 向いているのは、**Windows で Web アプリケーションなどを開発していて、Docker Desktop から WSLC に移りたい人**
- Mac や Linux の人、Docker の API を使うツールに頼っている人、本番環境の運用には向かない
- コンテナ名にプロジェクト名が付かないので、**複数のプロジェクトを切り替えて使う人は注意が必要**

> この記事は、`wip` v2.17.0 (2026-12-18) と WSL 3.0.5 の時点のドキュメントとソースコードを読んでまとめたものです。
> Windows の実機では試していません。
> `wip` が実行する `wslc` のコマンドは、Linux でビルドした `wip` に、引数を記録するだけの偽の `wslc` を呼び出させて確認しました。

## 前提となる WSLC

WSLC は、WSL に組み込まれたコンテナ機能です。
[WSL 3.0.1](https://github.com/microsoft/WSL/releases/tag/3.0.1) (2026-09-29) で正式版になりました。
WSL を更新すると `wslc.exe` が使えるようになり、[別のエンジンをインストールする必要はありません](https://learn.microsoft.com/en-us/windows/wsl/tutorials/wsl-containers)。

```powershell
wsl --update
wslc run -d --rm -p 8080:80 --name web nginx
```

見てのとおり `docker` コマンドとほぼ同じ感覚で使えます。
ただし、**Compose にはまだ対応していません**。

Microsoft は `wslc compose` を開発中ですが、2026-12-03 の時点で担当者は[プレビューの時期について](https://github.com/microsoft/WSL/issues/40948)「日付は言えないが、おそらく数か月先」と書いています。
12 月 11 日に出たプレリリースの 3.1.0 のソースコードにも、`compose` のコマンドは入っていませんでした。

アプリケーションにデータベースと Redis を組み合わせるような開発では、これは困ります。
その隙間を埋めるツールの 1 つが `wip` です。

## wip とは

{{< figure src="wip-overview.svg" alt="wip の位置づけの図。開発者が wip up や wip test を実行すると、wip が wip.yml と compose.yml を読み、wslc のコマンドを組み立てて実行する。実際にコンテナを動かすのは WSL の VM で、その中に app と db のコンテナがある。" >}}

[dip](https://github.com/bibendi/dip) という、Docker Compose での開発を楽にするツールがあります。
`docker compose run --rm app bundle exec rspec` のような長いコマンドに名前を付け、`dip rspec` で実行できるようにするものです。
詳しくは [13 日目の dip の記事]({{< ref "dip-introduction" >}})で紹介しました。
`wip` は、その WSLC 版を目指して作られています。

`wip` は `wslc` のコマンドを組み立てて呼び出すだけで、常駐するプロセスはありません。
MIT ライセンスのオープンソースで、`wip.exe` 1 つで動きます。

設定ファイル `wip.yml` には 3 つのモードがあります。

| モード | 使う場面 |
|---|---|
| `container` (標準) | `compose.yml` がない。コンテナの定義も `wip.yml` に書く |
| `compose-native` | `compose.yml` がある。`wip` がそれを読んで `wslc` を直接実行する |
| `compose` | `compose.yml` があり、WSLC 用の別の Compose ツールを使う。`wip` はそのツールを呼び出す |

すでに `compose.yml` があるなら、まず `compose-native` を試すことになります。

## 使い方の例

### インストール

[WinGet](https://learn.microsoft.com/ja-jp/windows/package-manager/winget/) か [Scoop](https://scoop.sh/) でインストールできます。

```powershell
winget install Slidict.Wip
```

### 設定

Node.js のアプリケーションと PostgreSQL の `compose.yml` があるとします。

```yaml
services:
  app:
    build: .
    working_dir: /app
    command: ["npm", "run", "dev"]
    environment:
      DATABASE_URL: postgres://postgres:password@db:5432/postgres
    ports:
      - "3000:3000"
    volumes:
      - .:/app
    depends_on:
      db:
        condition: service_healthy
  db:
    image: postgres:16
    environment:
      POSTGRES_PASSWORD: password
    healthcheck:
      test: ["CMD", "pg_isready", "-U", "postgres"]
      interval: 2s
      retries: 10
```

同じディレクトリに `wip.yml` を置きます。
`wip init` でひな形も作れますが、最小限なら次の内容で動きます。

```yaml
version: 1
mode: compose-native
compose:
  service: app # wip exec などの対象になるサービス

interaction:
  npm:
    command: npm
  test:
    command: npm test
  psql:
    command: psql -U postgres
    container: db
    interactive: true
```

### 実行

```powershell
wip doctor        # WSL、wslc、設定ファイルを確認する
wip up -d         # build して、db の準備ができるのを待ち、app を起動する
wip test          # app コンテナで npm test
wip npm install express
wip psql          # db コンテナで psql
wip down          # コンテナを削除する。ボリュームとネットワークは残る
```

`wip up -d` で実行された `wslc` のコマンドのうち、主なものは次のとおりです。

```text
wslc build -t wip-compose-app:latest .
wslc network create demo
wslc run --name db --network demo -d -e POSTGRES_PASSWORD=password postgres:16
wslc exec db pg_isready -U postgres
wslc run --name app --network demo -d -w /app -e DATABASE_URL=postgres://postgres:password@db:5432/postgres -p 3000:3000 -v .:/app wip-compose-app:latest npm run dev
```

これを毎回手で打つか、自作のスクリプトで管理する代わりに `wip` を使う、というわけです。

## そのほかの機能

- **ソースコードの同期 (`sync`)**: WSLC のコンテナは VM の中で動くので、Windows のディレクトリをマウントすると、小さなファイルを大量に読む処理が遅くなる。`sync` を使うと、rsync でボリュームにコピーして、アプリケーションにはそちらを読ませる。Rails や Node.js のようにファイルの多いプロジェクト向け
- **サンドボックス (`wip sandbox`)**: 開発用のコンテナとは別に、ツールを隔離して動かすコンテナを定義できる。外部と通信できないネットワークや、CPU、メモリ、ユーザー、capability の制限を指定できる
- **脆弱性診断 (`wip security scan`)**: 外部と通信できないネットワークの中で、ZAP などを自分のアプリケーションに対して実行する
- **`wip init --ai`**: Ollama や LM Studio で動かしているローカルの LLM に、文章から `wip.yml` を作らせる

サンドボックスは、[Docker Sandboxes]({{< ref "docker-sandboxes" >}}) とは別物です。
Docker Sandboxes はサンドボックスごとに専用の VM を用意しますが、`wip` のサンドボックスは普通のコンテナです。
[wip のドキュメント](https://github.com/slidict/wip/blob/main/docs/sandbox-security.md)にも、これらの制限だけで乗っ取られたプログラムを封じ込められるわけではないと書かれています。
AI エージェントを自由に動かす場所が欲しいなら、Docker Sandboxes の方が目的に合っています。

## 向いている人と作業

**Docker Desktop から離れたい Windows の開発者。**
Docker Desktop は、従業員 250 人以上または年間売上 1,000 万ドル以上の組織で使うなら[有料契約が必要](https://docs.docker.com/subscription/desktop-license/)です。
WSLC に移りたいけれど `compose.yml` を捨てたくない、という場合は `wip` が候補になります。

**アプリケーションとデータベースなどを組み合わせて開発している人。**
`depends_on` の順に起動し、`healthcheck` が通るまで待ってくれます。
公式のサンプルも Rails、Node.js、ASP.NET Core と、Web アプリケーションが中心です。

**同じコマンドを繰り返し実行する人、手順をチームで共有したい人。**
テスト、マイグレーション、コンソールの起動などを書いた `wip.yml` をリポジトリに入れておけば、clone した人がすぐ同じコマンドを使えます。
`compose.yml` は変更しなくて済むので、Mac の人は `docker compose`、Windows の人は `wip` という分担もできます。

**dip に慣れている人。**
`interaction` の書き方がほぼ同じです。

## 向いていない人と作業

| 状況 | 代わりの選択肢 |
|---|---|
| Mac や Linux で開発している | `docker compose` と `dip` |
| Dev Containers や Testcontainers など、Docker の API が前提のツールを使う | Docker Desktop など Docker Engine のある環境 |
| コンテナを 1 つ動かすだけ | `wslc` をそのまま使う |
| `compose.yml` で高度な機能を使っている | Docker Compose |
| 本番環境で動かす | Kubernetes など |
| 仕様が安定してから使いたい | `wslc compose` のリリースを待つ |

`wip` は Docker のデーモンや API を提供しません。
今のプロジェクトで使っているツールが Docker の API を必要としていないかは、最初に確認した方がよいところです。

## つまずきやすい点

### 複数のプロジェクトでコンテナが混ざる

調べた中で一番気になったのがこれです。

Docker Compose は、コンテナに `<プロジェクト名>-<サービス名>-1` のような名前を付けます。
`wip` は **サービス名をそのままコンテナ名に使います**。

そのため、`app` と `db` というサービスを持つプロジェクトが 2 つあると、名前が重なります。
偽の `wslc` を使い、1 つ目を起動した状態で 2 つ目のディレクトリから `wip up -d` を実行すると、次のようになりました。

```text
wip: dependency 'db' is already running
wip: container 'app' is already running
wip: up complete (2 container(s) running)
```

成功したように見えますが、動いているのは **1 つ目のプロジェクトのコンテナ** です。
この状態で `wip down` を実行すると、`wslc remove -f app` と `wslc remove -f db` が実行され、1 つ目のコンテナが消えます。

build したイメージの名前 (`wip-compose-app:latest`) や、`sync` 用のボリュームの名前 (`app-src`) にも、プロジェクト名は付きません。

安全なのは、プロジェクトを切り替える前に `wip down` を実行することです。
`shop-app` や `shop-db` のように、プロジェクトごとに違うサービス名を付ける方法もあります。
この場合は、`DATABASE_URL` などに書いた接続先のホスト名も変わります。

### 対応している Compose の機能は一部だけ

`compose-native` で使えるサービスのキーは次のとおりです。

- `image`、`build`、`entrypoint`、`command`、`environment`、`ports`、`volumes`、`working_dir`、`user`、`restart`、`depends_on`、`profiles`、`healthcheck`

`env_file`、`labels`、`deploy`、`container_name`、`extra_hosts`、`platform` などがあると、エラーで止まります。
`ports` と `volumes` は `"3000:3000"` のような短い書き方だけです。

気を付けたいのは、**エラーにならず無視されるもの** です。
`cap_add`、`dns`、`networks`、`tty`、`stdin_open` は、書いてあっても効きません。
`profiles` を指定したサービスは起動されません。

詳しくは [Compose File Support](https://github.com/slidict/wip/wiki/Compose-File-Support) にまとまっています。

### プロジェクトは Windows 側のドライブに置く

WSL を使う開発では、ソースコードを WSL のファイルシステム (`~/` の下) に置くのが定番です。
`wip` ではこれが逆になります。

[Wiki の説明](https://github.com/slidict/wip/wiki/Running-from-a-WSL2-Shell)では、WSL のファイルシステムにあるディレクトリをマウントしようとしてもエラーは出ず、**空のディレクトリがマウントされる** とされています。
`C:\src\myproject` のような場所に置く必要があります。
WSL のシェルから使う場合は、`/mnt/c/src/myproject` に移動して `wip.exe` を実行します。

### `wip init` のひな形では `sync` が有効

`wip init` で作った `wip.yml` では、`sync` が最初から有効です。
この同期はアプリケーションのイメージの中で rsync を実行するので、**イメージに rsync が入っていないと失敗します**。

Dockerfile で rsync を入れるか、まずは `sync` を消して試すとよさそうです。
`sync` を使う場合、同期は Windows からコンテナへの一方向です。
コンテナの中で生成したファイルは、`exclude` に書いておかないと次の同期で消されます。

### `restart` は `--watch` を付けたときだけ効く

`compose.yml` に `restart: unless-stopped` と書いても、それだけでは再起動されません。
`wip up --watch` を実行している間だけ、5 秒ごとに状態を確認して再起動します。

### Wiki の比較表は少し古い

`wip` の Wiki には、`wslc` 自体は再起動ポリシー、ヘルスチェック、`.env`、`.dockerignore` に対応していないと書かれています。
WSL 3.0.5 のソースコードを見ると、今は状況が変わっています。

| 機能 | WSL 3.0.5 の `wslc` |
|---|---|
| 再起動ポリシー | `--restart` がある。使えるのは `no` と `always` だけ (`on-failure` と `unless-stopped` は 3.1.0 で追加) |
| ヘルスチェック | `--health-cmd` などがある |
| 環境変数のファイル | `--env-file` がある。`.env` を自動で読むわけではない |
| `.dockerignore` | 内部で `docker buildx build` を実行しているので、効きそう (未確認) |

`wslc` 単体でできることは増え続けています。
`wip` が必要かどうかは、手元の `wslc run --help` を見てから判断するのがよさそうです。

## 性能

[wip のリポジトリにあるベンチマーク](https://github.com/slidict/wip/blob/main/benchmark/results/20260915-2252/report.md)では、Docker Desktop と比べて次の結果でした。

| 項目 (中央値) | Docker Desktop | wip / WSLC |
|---|---:|---:|
| HTTP のスループット | 19,257 リクエスト/秒 | 27,021 リクエスト/秒 |
| エンジンの起動 | 3.62 秒 | 1.72 秒 |
| アプリケーションの起動 | 0.65 秒 | 2.27 秒 |

開発元が 1 台の PC で 3 回ずつ測ったもので、2026 年 9 月の古いバージョンの結果です。
また、これは主に Docker Desktop と WSLC の差であって、`wip` を使うと速くなるという意味ではありません。
アプリケーションの起動は Docker Desktop の方が速い、という点も含めて参考程度に見ておくのがよさそうです。

## これからどうなるのか

`wslc compose` が出たら `wip` は不要になるのでしょうか。

開発元の[方針](https://github.com/slidict/wip/issues/120)は、公式の Compose が十分に安定したら、重なる機能はそちらに任せるというものです。
その後の `wip` は、`wip test` のような開発用のコマンドをまとめる役割が中心になります。
Docker Compose があっても dip を使う人がいるのと同じ関係です。

ただし、`wip` は 2026 年 7 月末に最初のバージョンが出たばかりです。
8 月には Ruby から C# に書き直され、今も頻繁にリリースされています。
コミット履歴を見る限り、開発の中心は 1 人のようです。

チームで採用するなら、設定の大部分を `compose.yml` に残し、`wip.yml` は薄くしておくのがよさそうです。
そうしておけば、公式の `wslc compose` が出たときも、Docker に戻るときも、移行は難しくありません。

## まとめ

`wip` は、WSLC に Compose がない今の時期に、Windows での開発を成り立たせるためのツールです。

- Windows で、Docker Desktop を使わずに、複数のコンテナを組み合わせて開発したい人には試す価値がある
- それ以外の人は、今の環境のままか、`wslc` をそのまま使うのがよい
- 試すときは、プロジェクトを `C:` ドライブに置き、`wip doctor` で `compose.yml` が読めるかを確認するところから始める

## 参考

- [slidict/wip](https://github.com/slidict/wip)
- [wip Wiki](https://github.com/slidict/wip/wiki)
- [WSL container (Microsoft Learn)](https://learn.microsoft.com/en-us/windows/wsl/wsl-container)
- [Compose support in WSLc (microsoft/WSL#40948)](https://github.com/microsoft/WSL/issues/40948)
- [bibendi/dip](https://github.com/bibendi/dip)
- [Docker Compose での開発コマンドを短くする dip の紹介]({{< ref "dip-introduction" >}})
