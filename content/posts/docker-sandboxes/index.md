---
title: "Docker Sandboxes はこれまでの Docker と何が違うのか"
date: 2026-12-23T09:00:00+09:00
draft: false
tags: ["Docker", "Sandbox", "microVM", "AI Agent"]
image: cover.png
author: "@yteraoka"
categories:
  - IT
description: |
  AI コーディングエージェントを microVM の中で動かす Docker Sandboxes (sbx) について、公式ドキュメントを読んで調べた。
  これまでのコンテナや Docker Desktop と何が違うのか、何が守られて何が守られないのか、Mac と Windows でどう使い始めるのかを整理する。
---

この記事は [3-shake Advent Calendar 2026](https://qiita.com/advent-calendar/2026/3-shake) シリーズ 3 の 17 日目の記事です。

[Docker Sandboxes](https://docs.docker.com/sandboxes/) は、Claude Code や Codex などの AI コーディングエージェントを、専用の microVM の中で動かすためのツールです。
`sbx` というコマンドで操作します。

名前に Docker と付いていますが、`docker run` の延長にあるものではありません。
特徴と、これまでの Docker との違い、Mac と Windows での使い方を調べました。

先に結論を書いておきます。

- エージェントごとに **専用のカーネルと Docker Engine を持つ microVM** を用意する。コンテナはカーネルを共有するので、ここが一番の違い
- `sbx` は独立した CLI で、**Docker Desktop や Docker Engine は不要**。ローカルで使う分には商用でも無料 (Docker アカウントでのサインインは必要)
- 外部への通信はホスト側のプロキシを通り、許可した宛先だけに届く。API キーもプロキシが付けるので、エージェントには見えない
- ただし、**作業ディレクトリは標準で読み書き可能なまま共有される**。`.env` も読めるし、Git の hook も書き換えられる
- アプリケーションを build して配布し、動かすという Docker の役割を置き換えるものではない

> この記事は、`sbx` v0.57.0 (2026-12-16) の時点の公式ドキュメントを読んでまとめたものです。
> 実際にインストールして動作を確認したものではありません。
> `sbx` は短い間隔でリリースされ、仕様も変わっているので、試すときは[リリースノート](https://docs.docker.com/sandboxes-cli/release-notes/)も確認してください。

## なぜコンテナではだめなのか

エージェントに仕事を任せるとき、コマンドを実行するたびに承認を求められると、なかなか進みません。
かといって、承認を省略して自分の PC で直接動かすと、ホームディレクトリにある SSH 鍵やクラウドの認証情報を読めてしまいます。

そこでコンテナに閉じ込めたくなりますが、開発の作業では `docker build` や `docker compose up` も使います。
コンテナの中のエージェントに Docker を使わせる方法は、これまで主に 2 つでした。

- **ホストの `/var/run/docker.sock` をマウントする**: エージェントがホスト側の Docker を操作できるので、ホストのディレクトリをマウントしたコンテナも起動できる。隔離した意味がなくなる
- **Docker-in-Docker**: 特権コンテナが必要になり、隔離が弱くなる

Docker は[設計を説明したブログ](https://www.docker.com/blog/why-microvms-the-architecture-behind-docker-sandboxes/)で、コンテナのほかに一般的な VM と WASM も検討したと書いています。
一般的な VM は起動が遅くてリソースの消費も大きく、WASM ではパッケージのインストールや任意のシェルコマンドの実行ができません。
その結果選ばれたのが、軽量な VM である microVM の中に Docker Engine ごと入れる方法です。

## これまでの Docker との違い

{{< figure src="docker-sandboxes-overview.svg" alt="Docker Desktop と Docker Sandboxes の構成の比較図。左の Docker Desktop では 1 つの Linux VM の中で、すべてのコンテナがカーネルと Docker Engine を共有する。右の Docker Sandboxes では、サンドボックスごとに microVM があり、それぞれが専用のカーネルと Docker Engine とエージェントを持つ。サンドボックスからの通信はホスト側のプロキシを通り、宛先の確認と API キーの付与を受けて外部に出る。" >}}

### Mac と Windows では、もともと VM の中で動いていた

「VM で動く」こと自体は、Mac や Windows で Docker を使っている人には新しい話ではありません。
Linux コンテナには Linux カーネルが必要なので、Docker Desktop は裏で Linux の VM を動かしています。

違うのは **VM の単位** です。
Docker Desktop では、1 つの VM の中ですべてのコンテナがカーネルと Docker Engine を共有します。
Docker Sandboxes では、サンドボックスごとに VM があり、カーネル、Docker Engine、イメージのキャッシュはそれぞれ別です。

VM を動かす仕組み (VMM) には、OS ごとに標準のハイパーバイザーを直接使います。

| OS | ハイパーバイザー |
|---|---|
| macOS | Hypervisor.framework |
| Windows | Windows Hypervisor Platform |
| Linux | KVM |

microVM の実装としては AWS の Firecracker が有名ですが、macOS と Windows に対応していないため、Docker は独自の VMM を作ったそうです。
Windows でも、`sbx.exe` を使うのに WSL は必要ありません。

### 比較表

| | コンテナ (`docker run`) | Docker Sandboxes (`sbx run`) |
|---|---|---|
| 主な用途 | アプリケーションの build、配布、実行 | AI エージェントの作業環境 |
| 隔離の境界 | namespace と cgroup。カーネルは共有 | ハイパーバイザー。カーネルは専用 |
| 中で Docker を使う | ソケットのマウントか Docker-in-Docker | 専用の Docker Engine が最初から入っている |
| 外部への通信 | 標準で自由 | **標準で拒否**。許可した宛先だけ |
| API キーの渡し方 | 環境変数やファイル。中から読める | ホスト側のプロキシが付ける。中からは読めない |
| ホストのファイル | 指定したものだけマウント | `sbx run` では、指定しなければカレントディレクトリを読み書き可能でマウント |
| 終了した後 | 書き込んだ内容はコンテナを消すまで残る | インストールしたものも含め、`sbx rm` するまで残る |
| 起動とメモリ | 軽い | カーネルを起動する分だけ重い |
| 必要なもの | Docker Engine や Docker Desktop など | `sbx` と Docker アカウント |

Docker 自身も[比較ページ](https://www.docker.com/products/docker-sandboxes/vs-containers/)で、両方をそれぞれの用途で使うものだと説明しています。
コンテナはチームが書いたソフトウェアを動かすもの、サンドボックスはそれを書くエージェントを自分のファイルや認証情報から遠ざけるもの、という整理です。

### 以前の `docker sandbox` コマンドとも違う

少しややこしいのですが、`docker sandbox` というよく似たコマンドがありました。
Docker Desktop に入っていた実験的なプラグインです。

- 2026-01-26: Docker Desktop 4.58.0 に、microVM を使う新しい版が入る
- 2026-06-29: Docker Desktop 4.80.0 で **プラグインが削除され**、`sbx` への移行が案内される

検索すると `docker sandbox run claude` と書かれた記事がまだ見つかりますが、今は使えません。
`sbx` に読み替える必要があります。

## 特徴

### エージェントに sudo も Docker も使わせられる

サンドボックスの中のエージェントは sudo を使えます。
`apt` でのパッケージの追加や、Docker Compose でのデータベースの起動を自由に行えます。
中で起動したコンテナは、ホストの `docker ps` には出てきません。

この前提があるので、Claude Code は標準で `--dangerously-skip-permissions` を付けて起動されます。
**エージェントに 1 つずつ承認を求めさせるのではなく、VM の境界で止める** という考え方です。

対応しているエージェントは Claude Code、Codex、Copilot、Cursor、Devin、Docker Agent、Droid、Kiro、OpenCode です。
エージェントなしの `shell` もあります。

### 外部への通信は許可制

サンドボックスから出る TCP の通信は、すべてホスト側のプロキシを通ります。
初回の起動時に、次の 3 つからポリシーを選びます。

| 名前 | CLI での値 | 内容 |
|---|---|---|
| Open | `allow-all` | TCP ならどこへでも接続できる |
| Balanced | `balanced` | 標準は拒否。AI の API、パッケージのリポジトリ、GitHub などのコードホスティング、コンテナレジストリ、クラウドサービスなどは許可済み |
| Locked Down | `deny-all` | 自分か kit (後述) が許可した宛先だけ |

普段の開発なら Balanced が無難です。
足りない宛先は後から追加できます。

```bash
# 許可されているルールを見る
sbx policy ls

# 宛先を追加する
sbx policy allow network api.example.com

# 許可した通信と拒否した通信を見る
sbx policy log my-sandbox
```

Balanced と Locked Down では、ルールにない宛先への接続は拒否されたうえで承認待ちになります。
`sbx policy approval ls` で一覧を見て、許可するかどうかを後から決められます。

UDP は標準で無効、ICMP は常に拒否です。
サンドボックス同士も直接は通信できません。

### API キーをエージェントに見せない

`sbx secret set` で登録した API キーは、macOS ならキーチェーン、Windows なら資格情報マネージャーに保存されます。
サンドボックスの中のエージェントが持つのはダミーの値だけです。
該当する API への HTTPS リクエストがプロキシを通るときに、本物のキーに置き換えられます。

```bash
sbx secret set anthropic
sbx secret set github
```

2 つ目の GitHub のトークンも同じ仕組みです。
仮にエージェントが乗っ取られても、キーの値を直接読み取ることはできません。
サンドボックスの外で認証情報を付けるという考え方は、[AWS Credential Daemon の記事]({{< ref "aws-credential-daemon" >}})で触れた Strands Box との連携と同じです。

ただし、`-e` で渡した環境変数は中から普通に読めます。
API キーを環境変数で渡すと、この仕組みを使えません。

### 作業ディレクトリの渡し方を選べる

| 方法 | 指定 | エージェントの変更 |
|---|---|---|
| 直接マウント | `sbx run claude` (標準) | すぐにホストのファイルに反映される |
| clone モード | `sbx run --clone claude .` | サンドボックスの中の clone だけが変わる。ホスト側から `git fetch` で取り込む |
| マウントなし | `sbx create --name scratch claude` | サンドボックスの中だけ。`git push` や `sbx cp` で取り出す |

clone モードでは、ホスト側のリポジトリに `sandbox-<サンドボックス名>` という remote が追加されます。
複数のエージェントを同じリポジトリで同時に動かすなら、こちらが向いています。

### kit で環境を共有する

ツールやネットワークのルールをまとめた kit という仕組みがあり、`--kit` で追加できます。
チームで同じ環境を使うためのもので、サンドボックスの設定を書く `sbxenv.yaml` (実験的機能) と組み合わせられます。

### クラウドでも動かせる

`--cloud` を付けると、手元の PC ではなく Docker のクラウドでサンドボックスを動かせます。
PC を閉じてもエージェントが作業を続けられますが、こちらは有料です。

[料金ページ](https://www.docker.com/pricing/)によると、2026 年 12 月時点では次のとおりです。

- sbx flex: 月額 0 ドル + 従量課金 (1 vCPU 1 時間あたり 0.07 ドル)
- sbx+: 月額 20 ドル。クラウドのサンドボックス 1 つと、毎月 30 ドル分の推論を含む。期間限定の提供と書かれている

ローカルのサンドボックスは無料です。
以降はローカルで使う場合の説明です。

## Mac での使い方

### 必要なもの

- macOS Sonoma 14 以降
- **Apple シリコンの Mac** (Intel Mac には対応していない)
- Homebrew

### インストール

```bash
brew trust docker/tap
brew install docker/tap/sbx
```

続けてサインインします。
ブラウザが開くので、Docker アカウントで認証します。

```bash
sbx login
```

### エージェントを起動する

Claude Code の場合の例です。
API キーを使うなら、先に登録しておきます。

```bash
sbx secret set anthropic
```

Claude のサブスクリプションを使うなら、この手順は不要です。
起動してから、Claude Code の中で `/login` を実行します。

プロジェクトのディレクトリに移動して起動します。

```bash
cd ~/my-project
sbx run --name my-sandbox claude
```

初回はネットワークのポリシーを聞かれるので、Balanced を選びます。
エージェントのイメージもダウンロードするので、少し時間がかかります。

プロジェクトのディレクトリは、サンドボックスの中でもホストと同じ絶対パスに見えます。
エラーメッセージに出てくるパスを、そのままホスト側のエディターで開けます。

## Windows での使い方

### 必要なもの

- **Windows 11** (Windows 10 には対応していない)
- 64 bit の Intel または AMD の CPU (Arm 版 Windows は対象外)
- Windows Hypervisor Platform

まず、管理者として開いた PowerShell で Windows Hypervisor Platform を有効にします。
再起動を求められたら、再起動してください。

```powershell
Enable-WindowsOptionalFeature -Online -FeatureName HypervisorPlatform -All
```

### インストール

こちらは管理者権限なしで実行できます。

```powershell
winget install -h Docker.sbx
```

`PATH` を反映するため、ターミナルを開き直してからサインインします。

```powershell
sbx login
```

会社の PC にまとめて配布する場合は、全ユーザー向けの `DockerSandboxesMachine.msi` が[リリースページ](https://github.com/docker/sbx-releases/releases)にあります。

### エージェントを起動する

コマンドは Mac と同じです。

```powershell
sbx secret set anthropic
cd C:\projects\my-app
sbx run --name my-sandbox claude
```

### WSL を使っている場合

Windows で気を付けたいのは、**プロジェクトを置いている場所に合わせて `sbx` を選ぶ** ことです。

| プロジェクトの場所 | 使う `sbx` |
|---|---|
| Windows のドライブ (`C:\projects\my-app` など) | PowerShell から Windows 版の `sbx.exe` |
| WSL のファイルシステム (`~/projects/my-app` など) | WSL の中に入れた Linux 版の `sbx` |

`sbx.exe` で `\\wsl.localhost\` のパスを開いたり、WSL の `sbx` で `/mnt/c` を開いたりすると、ファイルアクセスが遅くなります。
シンボリックリンクの作成やパーミッションの変更に失敗することもあります。
v0.56.0 からは、このような使い方をすると警告と確認が出るようになりました。

WSL の中で Linux 版を使う場合は、Linux 版の条件が適用されます。
Ubuntu 24.04 以降で KVM が必要なので、WSL の側で nested virtualization が使えなければなりません。
KVM が見えているかどうかは `lsmod | grep kvm` で確認できます。

## 共通の使い方

ここからは Mac でも Windows でも同じです。

### 止める、再開する、消す

```bash
sbx ls                       # 一覧
sbx run --name my-sandbox    # 再開
sbx stop my-sandbox          # 停止。中身は残る
sbx rm my-sandbox            # 削除。中身も消える
```

コンテナの感覚で使い捨てになると思っていると、少し違います。
エージェントを終了してもサンドボックスは残り、インストールしたパッケージや Docker のイメージもそのままです。
使い捨てにしたいときは `sbx run --rm claude` を使います。

引数なしで `sbx` を実行すると、ダッシュボードが開きます。
サンドボックスの状態を見たり、通信の許可や拒否を変更したりできます。

### 中で動くサーバーにブラウザからアクセスする

```bash
sbx port publish my-sandbox 8080:3000
```

`docker run -p` と同じ並びで、ホストの 8080 番がサンドボックスの 3000 番につながります。
開発サーバーは `127.0.0.1` ではなく `0.0.0.0` で待ち受ける必要があります。

逆に、サンドボックスからホストのサービスに接続するときは `host.docker.internal` を使います。
ポリシーでは `localhost` として許可するところに注意が必要です。

```bash
sbx policy allow network localhost:11434
```

### 割り当てるリソースを決める

標準では、CPU はホストのすべて、メモリはホストの半分 (最大 32 GiB) が割り当てられます。
複数のサンドボックスを同時に動かすなら、指定しておいたほうがよさそうです。

```bash
sbx run --cpus 4 --memory 8g --name my-sandbox claude
```

ディスクは、ルートが 20 GB、Docker のデータ用が 10 GB です。
大きなイメージを使う場合は、作成するときに環境変数で広げます。

```bash
DOCKER_SANDBOXES_DOCKER_SIZE=40g sbx run --name my-sandbox claude
```

PowerShell では、先に `$env:DOCKER_SANDBOXES_DOCKER_SIZE = "40g"` を実行しておきます。

### うまく動かないとき

```bash
sbx diagnose
sbx daemon logs
```

通信に失敗しているようなら、`sbx policy log` で拒否されていないかを確認します。

## 何が守られ、何が守られないのか

microVM と聞くと何でも安全になりそうですが、守られるのは **共有していないもの** だけです。

| 対象 | 標準の状態 |
|---|---|
| マウントしていないホストのファイル | 守られる |
| ホストの Docker、ほかのサンドボックス | 守られる |
| `sbx secret` で登録した API キー | 値は読まれない。ただし、**そのキーを使ったリクエストは送れる** |
| 作業ディレクトリ | **読み書きも削除もできる**。`.env` などの隠しファイルも含む |
| SSH agent の鍵 | 秘密鍵は読まれないが、**認証や署名には使える** |
| 許可済みの宛先へのデータ送信 | 止まらない |

特に注意したいのは、次の 3 点です。

**作業ディレクトリ経由で、ホスト側のコード実行につながる。**
エージェントは `.git/hooks/` や `package.json`、`.vscode/tasks.json` なども書き換えられます。
後で自分がコミットしたり build したりすると、それがホスト側で実行されます。
`.git/hooks/` の変更は `git diff` に出ないので、別に確認が必要です。
ドキュメントでは、信頼できない人から届いた Pull Request と同じように扱うよう勧めています。

**clone モードでも `.env` は読める。**
clone モードが防ぐのは書き換えだけです。
元のリポジトリは読み取り専用でマウントされていて、`.gitignore` の対象のファイルも読めます。
秘密情報は、作業ディレクトリの外に置く必要があります。

**SSH agent の転送が標準で有効になっている。**
使わないなら無効にしておくと安心です。

```bash
sbx settings set ssh.agentForwardingEnabled false
sbx daemon restart
```

このほか、コマンドで起動するタイプ (stdio) の MCP サーバーを `sbx mcp add` で登録した場合、そのサーバーは **サンドボックスの中ではなくホストで動きます**。

## 知っておきたい制約

- ホストの `~/.claude` などの個人設定は引き継がれない。使えるのはプロジェクトの中の設定だけ (skills には共有する仕組みがある)
- GPU のパススルーは実験的機能で、x86_64 の Linux と NVIDIA の組み合わせだけ。Mac と Windows では使えない
- NFS や SMB、クラウドと同期しているディレクトリを作業ディレクトリにすると遅くなるので、避けるよう書かれている
- 利用状況のテレメトリが標準で有効。`sbx settings set telemetry.disabled true` の後に `sbx daemon restart` で止められる

## どういうときに使うのか

向いていそうなのは次のような場合です。

- エージェントに承認なしで作業を任せたい
- 作業の中で `docker build` や Docker Compose を使う
- 知らないリポジトリや依存パッケージを、エージェントに触らせる
- 複数のエージェントを、互いに影響しないように同時に動かしたい

反対に、次のような場合は今までどおりで十分です。

- アプリケーションの開発環境や本番環境としてコンテナを動かす: 用途が違う
- エージェントの操作を 1 つずつ確認しながら進めている: 急いで導入する必要はない
- Intel Mac や Windows 10 を使っている: ローカルのサンドボックスは動かせない

## まとめ

- Docker Sandboxes は、エージェントごとに専用のカーネルと Docker Engine を持つ microVM を用意する
- コンテナの置き換えではなく、エージェントを閉じ込めるための別の道具。Docker Desktop がなくても使える
- Mac は `brew`、Windows は `winget` で入り、`sbx login` と `sbx run claude` で始められる
- 通信の制限と API キーの隠蔽が標準で組み込まれているのは、コンテナを自分で工夫して使うのに比べて大きな利点
- 作業ディレクトリは標準で共有されるので、エージェントの変更は実行する前に確認する

試すなら、秘密情報を置いていないリポジトリで `sbx run --clone claude .` から始めるのがよさそうです。

## 続き

サンドボックスの中で `docker build` と Docker Compose を使う方法は、[次の記事]({{< ref "docker-sandboxes-build-compose" >}})に書きました。

## 参考

- [Docker Sandboxes](https://docs.docker.com/sandboxes/) ([Architecture](https://docs.docker.com/sandboxes/architecture/) / [Security model](https://docs.docker.com/sandboxes/security/) / [Isolation layers](https://docs.docker.com/sandboxes/security/isolation/))
- [Sandboxes CLI](https://docs.docker.com/sandboxes-cli/) ([Install](https://docs.docker.com/sandboxes-cli/install/) / [Usage](https://docs.docker.com/sandboxes-cli/usage/) / [Troubleshooting](https://docs.docker.com/sandboxes-cli/troubleshooting/) / [Release notes](https://docs.docker.com/sandboxes-cli/release-notes/))
- [Local policy](https://docs.docker.com/ai-governance/local/)
- [Why MicroVMs: The Architecture Behind Docker Sandboxes](https://www.docker.com/blog/why-microvms-the-architecture-behind-docker-sandboxes/)
- [Docker Sandboxes vs. Docker containers](https://www.docker.com/products/docker-sandboxes/vs-containers/)
- [Docker Desktop release notes](https://docs.docker.com/desktop/release-notes/)
