---
title: "Docker Compose での開発コマンドを短くする dip の紹介"
date: 2026-12-13T09:00:00+09:00
draft: false
tags: ["Docker", "Docker Compose", "Ruby"]
image: cover.png
author: "@yteraoka"
categories:
  - IT
description: |
  docker compose run --rm app ... のような長いコマンドに名前を付けて、短く実行できるようにする dip という CLI を紹介する。
  Node.js と PostgreSQL の例で実際に動かし、使い方、向いている人、使ってみて分かった注意点をまとめた。
---

この記事は [3-shake Advent Calendar 2026](https://qiita.com/advent-calendar/2026/3-shake) シリーズ 3 の 13 日目の記事です。

[wip](https://github.com/slidict/wip) という WSL コンテナ用のツールを調べていたら、「[dip](https://github.com/bibendi/dip) のようなワークフロー」と説明されていました。
その dip を知らなかったので、どんなツールなのか調べて、実際に動かしてみました。
`wip` については、[15 日目の記事]({{< ref "wip-wslc" >}})で紹介します。

先に結論を書いておきます。

- dip は、Docker Compose を使った開発で **よく使うコマンドに名前を付ける** CLI。`docker compose run --rm app npm test` を `dip test` で実行できる
- `dip provision` で、clone した直後の **初期設定をまとめて実行** できる
- `compose.yml` を置き換えるものではない。`dip.yml` を 1 つ追加するだけで、やめるのも簡単
- 向いているのは、**言語の実行環境もコンテナの中に置いて、チームで開発している人**
- インストールには Ruby が必要。`dip down --all` は **ほかのプロジェクトのコンテナも消す** ので注意
- 正直なところ、代わりになるツールはほかにいくらでもありそうなので、**わざわざ使おうという気にはならなかった**

> dip 8.4.0 (2026-09-13)、Docker Engine 29.10.1、Docker Compose v5.8.1 を使い、Linux で確認しました。

## どんな問題を解決するのか

開発環境をコンテナにすると、手元の PC に Node.js や Ruby、PostgreSQL をインストールしなくて済みます。
その代わり、コマンドが長くなります。

```bash
docker compose run --rm app npm test
docker compose run --rm --service-ports app npm run dev
docker compose exec db psql -U postgres
```

`run` と `exec` のどちらを使うのか、`--rm` や `--service-ports` は要るのか、サービス名は何か、を覚えておく必要もあります。

dip を使うと、これが次のようになります。

```bash
dip test
dip dev
dip psql
```

DIP は Docker Interaction Process の略です。
2016 年から開発が続いていて、ライセンスは MIT です。
Ruby で書かれていて、README の例も Rails のものが中心ですが、コンテナの中で動かす言語は問いません。

## 使い方

### インストール

Ruby 2.7 以降が必要です。

```bash
gem install dip
```

### dip.yml を書く

Node.js のアプリケーションと PostgreSQL の、よくある `compose.yml` を用意しました。

```yaml
services:
  app:
    image: node:22-slim
    working_dir: /app
    command: npm run dev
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
    image: postgres:16-alpine
    environment:
      POSTGRES_PASSWORD: password
    volumes:
      - ./db:/sql:ro
      - db-data:/var/lib/postgresql/data
    healthcheck:
      test: ["CMD", "pg_isready", "-U", "postgres"]
      interval: 2s
      retries: 10

volumes:
  db-data:
```

同じディレクトリに `dip.yml` を置きます。

```yaml
version: "8.4"

compose:
  files:
    - compose.yml
  project_name: demo

interaction:
  sh:
    description: app コンテナでシェルを開く
    service: app
    command: bash

  npm:
    description: npm を実行する
    service: app
    command: npm

  test:
    description: テストを実行する
    service: app
    command: npm test --

  dev:
    description: 開発サーバーを http://localhost:3000 で起動する
    service: app
    command: npm run dev
    compose:
      run_options: [service-ports]

  psql:
    description: 起動中の db コンテナで psql を実行する
    service: db
    command: psql -U postgres
    compose:
      method: exec

provision:
  - dip compose down --volumes
  - dip npm ci
  - dip compose up -d --wait db
  - dip psql -f /sql/schema.sql
```

`interaction` に書いたものが `dip` のサブコマンドになります。
`command` の後ろには、実行時に渡した引数が追加されます。

| 実行するコマンド | 実際に実行されるコマンド (`--file` と `--project-name` は省略) |
|---|---|
| `dip npm install express` | `docker compose run --rm app npm install express` |
| `dip test test/a.test.js` | `docker compose run --rm app npm test -- test/a.test.js` |
| `dip dev` | `docker compose run --service-ports --rm app npm run dev` |
| `dip psql` | `docker compose exec db psql -U postgres` |

標準では `docker compose run --rm` なので、**毎回新しいコンテナを作り、終わったら消します**。
起動中のコンテナで実行したいときは、`psql` の例のように `method: exec` を指定します。

`dip ls` で一覧を表示できます。
`description` を書いておけば、そのまま簡単な説明書になります。

```console
$ dip ls
sh    # app コンテナでシェルを開く
npm   # npm を実行する
test  # テストを実行する
dev   # 開発サーバーを http://localhost:3000 で起動する
psql  # 起動中の db コンテナで psql を実行する
```

### 初期設定を 1 つのコマンドにする

`provision` には、開発環境を作る手順を並べます。
今回の例では、依存パッケージのインストール、データベースの起動、テーブルの作成です。

```bash
git clone ...
cd demo
dip provision
dip dev
```

新しく参加した人への説明が、ほぼこれだけになります。
途中のコマンドが失敗すると、そこで止まります。

最初に `dip compose down --volumes` を入れてあるので、環境が壊れたときのやり直しにも使えます。
その場合、**開発用のデータベースの中身も消える** ことは、チームに伝えておいた方がよいです。

### Compose のコマンドも実行できる

`dip up`、`dip build`、`dip stop`、`dip down` は、`docker compose` の同名のコマンドを呼び出します。
それ以外は `dip compose logs -f` のように `dip compose` を付けます。

`dip.yml` は親ディレクトリも探してくれるので、サブディレクトリからでも実行できます。

### `dip` も省略する

シェルの設定に次の 1 行を入れると、`dip.yml` のあるディレクトリでは `dip` を付けなくても実行できます。

```bash
# ~/.bashrc や ~/.zshrc
eval "$(dip console)"
```

プロジェクトのディレクトリでは `npm` がコンテナの中の npm になり、外に出ると元の npm に戻ります。
Bash、Zsh、Fish に対応しています。

便利ですが、`npm` がどちらを指すのか分かりにくくなります。
後で書く問題もあるので、まずは `dip` を付けて使うのがおすすめです。

## そのほかの機能

- **サブコマンド**: `dip rails s` のときだけポートを公開する、といった設定ができる
- **`dip.override.yml`**: 個人用の設定を、共有の `dip.yml` に重ねられる
- **`modules`**: 複数のプロジェクトで共通のコマンドを、`.dip` ディレクトリの別ファイルに分けられる
- **`preflight`**: `.env` があるかなど、コマンドを実行する前の確認を書ける
- **`dip infra`**: 複数のプロジェクトで共有する Kafka や PostgreSQL などを、別に管理できる
- **kubectl**: `service` の代わりに `pod` を書くと、Kubernetes の Pod の中でコマンドを実行できる
- **`dip validate`**: `dip.yml` の書き間違いを見つける。ほかのコマンドの実行時にも自動で確認される

## 向いている人と作業

**実行環境もコンテナの中に置いている人。**
テスト、パッケージの追加、マイグレーション、コンソールなど、1 日に何度も `docker compose run` を実行するなら効果があります。

**チームで開発していて、環境構築の手順を減らしたい人。**
README に並べた手順を `provision` に移せば、手順書が古くなっていることにも気付きやすくなります。

**複数のプロジェクトを行き来する人。**
どのプロジェクトでも `dip provision` と `dip test` で済むようにしておけば、サービス名の違いなどを思い出す必要がありません。

## 向いていない人と作業

| 状況 | 代わりの選択肢 |
|---|---|
| DB だけコンテナで、アプリケーションは手元で直接動かす | `docker compose up -d` で十分 |
| Ruby を入れたくない | Make や [just](https://github.com/casey/just)、シェルスクリプト |
| エディタの補完やデバッガもコンテナの中で動かしたい | [Dev Containers](https://containers.dev/) |
| Docker ではなく WSL コンテナを使う | [wip]({{< ref "wip-wslc" >}}) |
| 本番環境で動かす | dip は開発用なので対象外 |

正直なところ、短い名前を付けるだけなら Makefile でもできます。
dip が便利なのは、`dip npm install express` のように **引数をそのまま渡せる** ところです。
Make では、`make npm ARGS="install express"` のような工夫が必要になります。

逆に、引数を渡すことがほとんどなく、すでに Makefile があるなら、乗り換える理由はあまりありません。

## 注意点

### `dip down --all` はほかのプロジェクトも消す

`dip down` は、今のプロジェクトのコンテナだけを削除します。
`--all` を付けると、**その PC で動いている Docker Compose のコンテナをすべて停止して削除します**。

実際に、dip を使っていない別のプロジェクトのコンテナを起動した状態で試すと、そちらも消えました。
「このプロジェクトのサービスを全部」という意味ではありません。

名前の付いたボリュームは残りましたが、匿名ボリュームは削除されます。

### 変数はコンテナの外で展開される

dip は、引数の中の `$変数名` を自分で置き換えてからコンテナに渡します。
シングルクォートで囲んでも同じです。

```console
$ export MYV=host
$ dip sh -c 'MYV=container; echo $MYV'
host
```

普通なら `container` と表示されるところです。
手元で定義されていない変数は、そのままコンテナに渡されます。
手元とコンテナの両方にある `$HOME` や `$PATH` などを使うときは気を付けてください。

コンテナに環境変数を渡したいときは、`dip FOO=bar sh` のように書けます。

### Bash のシェル連携では、空白を含む引数が分かれる

8.4.0 のシェル連携を Bash で使うと、`npm` は `dip npm $@` という関数になります。
`$@` が引用符で囲まれていないので、空白を含む引数が分割されます。

```bash
npm pkg set description="hello world"      # シェル連携: 失敗する
dip npm pkg set description="hello world"  # 成功する
```

また、`test` のようにシェルの組み込みコマンドと同じ名前は、シェル連携では使えません。
警告が表示され、`dip test` と書く必要があります。

### 実行するたびに少し待つ

手元で `npm -v` を実行した結果は、`dip` が 1.2 秒、`docker compose run` を直接実行すると 0.7 秒でした。
1 回ずつ測っただけなので目安ですが、dip 自体の処理に 0.5 秒ほど、残りはコンテナの作成などにかかっています。

テストやマイグレーションでは気になりませんが、一瞬で終わるコマンドを何度も実行するなら、`method: exec` にして起動中のコンテナを使うと、作成の時間を省けます。

## まとめ

dip は、Docker Compose での開発の「長いコマンドを覚えられない」「環境構築の手順が多い」を解決する小さなツールです。

- コンテナの中で開発しているチームなら、`dip.yml` を 1 つ書くだけで試せる
- まずは `test`、`sh`、`psql` のようによく使うものを 3 つほど登録して、`provision` を足していくのがよさそう
- 合わなければ `dip.yml` を消すだけで、`compose.yml` はそのまま使い続けられる

## 参考

- [bibendi/dip](https://github.com/bibendi/dip)
- [dip (RubyGems)](https://rubygems.org/gems/dip)
- [Ruby on Whales: Dockerizing Ruby and Rails development](https://evilmartians.com/chronicles/ruby-on-whales-docker-for-ruby-rails-development): README で紹介されている、Rails の開発環境を作る記事
