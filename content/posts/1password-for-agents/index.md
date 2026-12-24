---
title: "1Password for Agents の使い方と、任せる前に知っておきたいこと"
date: 2026-12-24T19:30:00+09:00
draft: false
tags: ["1Password", "AI Agent", "security", "Claude", "ChatGPT"]
image: cover.png
author: "@yteraoka"
categories:
  - IT
description: |
  AI エージェントにパスワードを見せずに Web サイトへログインさせる 1Password for Agents について、使える条件、接続から解除までの手順、
  守れることと守れないことを、2026 年 12 月時点の公式ドキュメントをもとにまとめた。
---

[1Password for Agents](https://1password.com/personal-ai-agent-integrations) は、AI エージェントに **パスワードを見せずに** Web サイトへログインさせるための仕組みです。
2026 年 10 月 22 日に[発表されました](https://1password.com/blog/1password-for-ai-agents)。

ChatGPT や Claude Duet などのエージェントに旅行の予約や買い物を頼むと、途中でログインが必要になります。
そこでチャットにパスワードを貼り付ける代わりに、1Password のアプリで承認すると、1Password がログインフォームに直接入力してくれます。

使い方と、任せる前に知っておきたいことを調べました。
先に結論を書いておきます。

- 使えるのは **1Password.com の個人向けアカウント** (Individual と Families)。追加料金はかからない
- 接続は数分で終わる。接続しただけでは、エージェントは保管庫の中を見られない
- 承認は **最長 30 日間** 有効で、その間は同じログイン情報を **確認なしで使える**。毎回聞かれるわけではない
- **パスキー、Google などでのログイン、共有保管庫には対応していない**
- 守られるのはパスワードまで。**ログインした後にエージェントが何をするかは、1Password では制御できない**

> 2026-12-24 時点の公式ドキュメントを読んでまとめたものです。実際に接続して動作を確認したものではありません。
> 画面の表示は英語版の公式ヘルプに合わせています。

## 似た名前の機能を整理する

1Password には、AI エージェント向けの機能がいくつもあります。
まず、どれを使えばよいのかを整理します。

| やりたいこと | 使うもの |
|---|---|
| クラウドで動く個人向けエージェントに、Web サイトへログインさせる | **1Password for Agents** (この記事の主題) |
| Mac の Claude デスクトップアプリに、手元の Chrome でログインさせる | [1Password for Claude](https://support.1password.com/1password-claude/) |
| Claude Code などの開発用エージェントに、API キーなどを安全に扱わせる | [1Password Environments](https://www.1password.dev/environments) と MCP サーバー |
| GitHub Actions などで動くエージェントに、秘密情報を渡す | [Credential Broker](https://www.1password.dev/brokered-access) (パブリックプレビュー)、サービスアカウント |

1Password for Agents と 1Password for Claude は特に紛らわしいのですが、対応するアカウントも承認の有効期間も違います。
この記事の後半で比較します。

## 使うための条件

[公式ヘルプ](https://support.1password.com/1password-for-agents/)に書かれている条件は次のとおりです。

- **1Password.com** の Individual か Families のアカウント。Teams、Business と、1Password.ca、1Password.eu のアカウントは使えない
- 1Password のアプリ **8.12.42 以降**。エージェントのアプリと同じパソコンやスマートフォンに入れておく
- 対応しているエージェントのアカウント

エージェントに使わせるログイン情報にも条件があります。

| 項目 | 対応 |
|---|---|
| ログインアイテムのユーザー名とパスワード | 使える |
| 1Password に保存したワンタイムパスワード | 使える |
| パスキー | 使えない |
| 「Google でログイン」などを使うアイテム | 使えない |
| クレジットカードなど、ほかの種類のアイテム | 使えない |
| Personal / Private 以外の保管庫 (家族との共有保管庫など) | 使えない |

Personal は個人アカウントの、Private は家族アカウントの、自分だけが見られる保管庫です。
共有保管庫にあるものを使うには、Personal か Private に[移動かコピー](https://support.1password.com/move-copy-items/)をします。
移動すると家族からは見えなくなり、コピーすると別々のアイテムになるので、パスワードを変えたときに両方の更新が必要です。

### 対応しているエージェント

[製品ページ](https://1password.com/personal-ai-agent-integrations)に「利用可能」と書かれているのは次のとおりです。

| エージェント | 接続を始める場所 |
|---|---|
| [ChatGPT Work](https://support.1password.com/1password-chatgpt-work/) | Settings > Passwords |
| [ChatGPT dots](https://support.1password.com/1password-dots/) | Settings > Passwords (使うワークスペースに切り替えてから) |
| [Claude Duet](https://support.1password.com/1password-claude-duet/) | アプリは Settings > Connections、Web は Settings > Credentials |
| [Grok Bot](https://support.1password.com/1password-grok-bot/) | Connect apps |
| [Muse](https://support.1password.com/1password-muse/) (Meta) | Settings > Connectors |
| [Instinct](https://support.1password.com/1password-instinct/) | メッセージで接続を頼み、届いたリンクを開く |
| [Town](https://www.town.com/docs/integrations/1password)、Perplexity、Vayo | 各サービスの説明を参照 |

対応している OS はエージェントごとに違います。
ChatGPT については、製品ページには Android も載っていますが、ヘルプの手順には Web と iOS しか書かれていません。
Android で使う場合は、アプリに 1Password の項目が表示されるかを確認してください。

## 使い方

ここでは ChatGPT Work を例にします。
ほかのエージェントも、最初の画面が違うだけで流れはほぼ同じです。

### 1. ログイン情報を準備する

エージェントに使わせるアイテムを 1Password で開き、次の点を確認します。

- Personal か Private の保管庫に入っている
- ユーザー名とパスワードが保存されている
- **Web サイトの欄が、実際のログインページの URL と一致している**

最後の点は忘れがちです。
1Password は一致するページにしか入力しないので、URL が空だったり違っていたりすると候補に出てきません。

### 2. エージェントに 1Password を接続する

1. ChatGPT で **Settings > Passwords** を開く
2. 1Password の横の **Connect** を選ぶ
3. 1Password.com で、使いたいアカウントにログインする
4. **Allow** を選んで接続を承認する

1Password の横に **Connected** と表示されれば完了です。

この時点では、エージェントは 1Password にログインを依頼できるようになっただけです。
保管庫の中身を見たり、検索したりはできません。

なお、1 つの 1Password アカウントに接続できる ChatGPT のアカウントは 1 つです。
仕事用と個人用の両方で使うなら、1Password のアカウントも分ける必要があります。
Muse にも同じ制限があり、2 つ目を接続すると 1 つ目が切断されます。

### 3. ログインが必要な作業を頼む

新しいチャットで **Work** に切り替え、クラウドブラウザを使うように頼みます。

```text
クラウドブラウザを使って〇〇の通販サイトにログインし、
直近の注文の配送状況を調べて。終わったらログアウトして。
```

「クラウドブラウザを使って」と書くのは、**1Password が入力できるのは ChatGPT のクラウドブラウザの中だけ** だからです。

### 4. 1Password で承認する

ログインが必要になると、次のように進みます。

1. チャットに表示された **Fill with 1Password** を選ぶ
2. 1Password がロックされていれば解除する
3. 承認画面で、**どのエージェントからの依頼か** と **どのログイン情報を使うか** を確認する
4. 必要なら別のアイテムを選び、承認する

承認すると、エージェント側のブラウザに入っている 1Password の拡張機能が入力し、フォームを送信します。
あとはエージェントが作業を続けます。

エージェントが自分の依頼を自分で承認することは、仕組み上できません。
身に覚えのない依頼が来たら、承認せずに拒否します。

サイトが追加の認証を求めた場合は、それが済むまで先に進めません。
自動操作によるアクセスを拒否するサイトもあります。

### 5. 終わったらログアウトさせる

1Password が担当するのは、フォームに入力して送信するところまでです。
その後のログイン状態がいつまで続くかは、サイト側の設定で決まります。

残したくなければ、先ほどの例のように、作業が終わったらログアウトするように頼んでおきます。

### 6. 使わなくなったら接続を解除する

解除は、エージェントのアプリと 1Password のどちらからでもできます。

- **エージェント側**: ChatGPT なら **Settings > Passwords** で **Disconnect** を選ぶ
- **1Password 側**: [1Password.com](https://1password.com/) にログインし、**Integrations** の「Autofill for AI」でエージェントを選んで切断する

解除すると、接続用の鍵とそれまでの承認がすべて削除されます。
パスワードを変更する必要はありません。

ただし、**解除しても、ログイン中のサイトからはログアウトされません**。
先にエージェントを使ってログアウトするか、サイト側の設定でセッションを無効にします。

## うまくいかないとき

| 症状 | 確認すること |
|---|---|
| 承認画面に候補が出ない | アイテムが Personal / Private にあるか、Web サイトの URL が合っているか、パスキーや「Google でログイン」のアイテムではないか |
| ChatGPT に Fill with 1Password が出ない | Work モードか、クラウドブラウザを使うように頼んだか、接続済みか |
| dots で出ない | 接続したワークスペースと同じか。すでにログイン済みなら、一度ログアウトさせる |
| ログイン情報が使えなくなったと言われる | 承認から 30 日が過ぎている。もう一度ログインを頼み、承認し直す |
| 接続先の一覧に 1Password がない | エージェントのアプリが最新か |

## どういう仕組みなのか

{{< figure src="flow.svg" alt="1Password for Agents でログインするまでの流れ。1. エージェントが、利用者の端末の 1Password アプリにログイン情報を要求する。2. 利用者が使うアイテムを選んで承認する。3. エージェントの事業者が、承認されたアイテム用の鍵を 1Password のエンクレーブに送る。4. エンクレーブがアイテムを復号し、エージェント側のブラウザにある 1Password の拡張機能に暗号化した通信路で送る。5. 拡張機能が Web サイトのフォームに入力して送信する。エージェントにはパスワードを渡さない。" >}}

気になるのは、自分の端末ではなく **エージェント側のクラウドにあるブラウザ** に、どうやってパスワードを届けるのかです。
[セキュリティの説明](https://support.1password.com/1password-for-agents-security/)によると、復号に必要なものをエージェントの事業者と 1Password で分けて持っています。

1. 接続すると、専用の鍵の組が作られる。それを暗号化する鍵 (integration key) は、エージェントの事業者だけが受け取る
2. アイテムを承認すると、そのアイテムを復号するための鍵 (client key) が利用者の端末で作られ、暗号化された状態で事業者に渡る
3. ログインするとき、事業者は client key を 1Password の **エンクレーブ** に送る
4. エンクレーブの中でアイテムを復号し、エンドツーエンドで暗号化して、エージェント側のブラウザの拡張機能に送る

エンクレーブは、AWS Nitro Enclaves を使った隔離環境です。
[1Password の説明](https://support.1password.com/confidential-computing-security/)では、1Password や AWS の運用担当者も、中のメモリを読めません。
1Password のアカウントのパスワードと Secret Key は、どちらにも渡りません。

## 任せる前に知っておきたいこと

### 承認は 30 日間使い回される

1Password のブログには、サインインのたびに承認するかのように読める箇所があります。
しかし、ヘルプには **承認したアイテムは最長 30 日間、確認なしで使い続けられる** と書かれています。

一度だけのつもりで承認しても、同じエージェントは 30 日以内なら再びログインできます。
一度きりの作業なら、終わった後に接続を解除しておくのが確実です。
その場合は、同じエージェントに与えたほかの承認も消えます。

### ログインした後は 1Password の守備範囲の外

1Password が保証するのは、保管、承認、受け渡し、入力までです。
ログインした後にエージェントが何を見て、何を操作するかは、エージェント側の安全対策しだいです。
たとえば Muse は、購入やメールの送信の前に確認を求めるとされています。

Web ページに仕込まれた指示でエージェントが操られる、プロンプトインジェクションの危険もなくなりません。
**パスワードは盗まれなくても、アカウントを勝手に操作されるおそれは残ります**。

### エージェントの事業者も信頼する必要がある

接続用のトークンと integration key を持ち、入力先のブラウザを動かしているのは、エージェントの事業者です。
1Password は、モデルからパスワードが見えないかどうかは **事業者の作り方による** と説明しています。

提携する事業者は共通のセキュリティ原則に合意し、1Password の審査も受けています。
それでも、他社のシステムの中で起きることまでは 1Password にも強制できません。

### どのアカウントから試すか

ここからは、調べたうえでの私の考えです。

- **まず試すなら**: 予約の確認や配送状況の確認など、見るだけで終わり、間違っても取り返しがつくもの
- **避けたいもの**: 銀行や証券、メール、Apple や Google のアカウント。特にメールは、ほかのサービスのパスワードの再設定に使われる

銀行については、1Password も[利用規約の確認を勧めています](https://1password.com/blog/control-ai-agent-access)。
ログイン情報を AI エージェントに使わせることが、規約に反する場合があるためです。

[YubiKey の記事]({{< ref "yubikey-account-protection" >}})のようにパスキーやセキュリティキーを必須にしているアカウントは、1Password for Agents だけではログインを完了できません。
大事なアカウントを任せないという意味では、むしろ都合のよい制限です。
任せるために認証を弱くするのは避けましょう。

### 11 月の不正アクセスの影響

[セキュリティ週間まとめ]({{< ref "security-weekly-2026-12-20" >}})でも取り上げたとおり、1Password は 2026 年 11 月に不正アクセスを受けました。
影響を受けたのは米国の環境、つまり 1Password for Agents が使える唯一の環境である 1Password.com です。

[1Password の報告](https://1password.com/blog/security-incident-root-cause-remediation-nov-2026)によると、一部の利用者の氏名やメールアドレスなどが持ち出されました。
保管庫のデータへのアクセスは確認されておらず、アプリと拡張機能も改ざんされていません。
対象の利用者には通知済みとのことなので、届いていないかを確認しておくとよさそうです。

## 1Password for Claude との違い

1Password for Claude は、Claude のデスクトップアプリが手元の Chrome を操作するときに使います。

| | 1Password for Agents | 1Password for Claude |
|---|---|---|
| ブラウザの場所 | エージェントの事業者のクラウド | 自分の Mac |
| 対応 OS | エージェントごとに違う | Mac だけ |
| 1Password のアカウント | Individual、Families (1Password.com のみ) | Business でも使える (管理者の許可が必要) |
| 承認の有効期間 | 最長 30 日 | **そのセッションだけ** (長くても 9 時間) |
| 「Google でログイン」など | 使えない | 使える |
| パスキー | 使えない | 使えない |
| パスワードの通り道 | 1Password のエンクレーブから、事業者のクラウドのブラウザへ | **Mac の外に出ない** (ログイン先のサイトへの送信を除く) |

承認の範囲が狭く、パスワードが他社のクラウドを通ることもないので、慎重に始めたいなら 1Password for Claude のほうが安心です。
一方で、Mac を開いていないと使えないので、出先のスマートフォンから頼むような使い方には 1Password for Agents が向いています。

設定は次のとおりです。

1. 1Password のデスクトップアプリとブラウザの拡張機能 (どちらも 8.12.28 以降)、Claude のデスクトップアプリ、Claude in Chrome を用意する。Claude は有料プランが必要
2. Claude のデスクトップアプリで **Customize > Connectors** を開き、1Password の **Connect** を選ぶ
3. 1Password の確認画面で、Touch ID かパスワードを使って承認する
4. Cowork で、ログインが必要な作業を頼む

Claude の Team と Enterprise プランでは標準で無効になっていて、Owner が有効にする必要があります。

Claude がブラウザを操作している間は、1Password の拡張機能が Agentic Mode に切り替わり、承認したもの以外は使えなくなります。
自分で拡張機能を使いたいときは、Claude のタブグループを閉じます。

## Claude Code などの開発用エージェントの場合

開発用のエージェントが必要とするのは、Web サイトのパスワードよりも API キーやトークンです。
そのため、1Password for Agents ではなく 1Password Environments を使います。

Environments は、プロジェクトごとの環境変数を 1Password に保存する機能です。
保存した値は `.env` ファイルとして読めますが、実体は名前付きパイプなので、ディスクに平文では残りません。
MCP サーバーとマウントした `.env` が使えるのは、Mac と Linux です。

Claude Code では、まず 1Password のデスクトップアプリで **Settings > Developer** を開き、**Integrate with MCP clients** を有効にします。
次に、Claude Code でプラグインを入れます。

```text
/plugin marketplace add 1Password/1password-claude-plugin
/plugin install 1password@1password
```

Claude Code を再起動し、`/mcp` で 1Password に接続できていることを確認したら、次のように頼みます。

```text
.env を 1Password に取り込んで、同じ場所にマウントして
```

ここにも注意点が 2 つあります。

- **マウントした `.env` はエージェントも読める**。MCP サーバーは値を返さないが、ファイルを読めば中身は見える。さらに、一度承認すると、1Password をロックするまで **どのプロセスからも読める**
- **取り込んだ秘密情報は作り直す**。取り込むときに Claude Code が元の `.env` を読むうえ、Git の履歴などに残っている可能性もある

つまり、これは平文のファイルをなくすための対策で、エージェントに秘密情報を見せないための対策ではありません。
見せたくない場合は、サンドボックスの外で本物の値に置き換える [NVIDIA OpenShell との連携](https://www.1password.dev/environments/nvidia-openshell) (ベータ) のような方法が必要です。

同じ考え方は、[AWS Credential Daemon の記事]({{< ref "aws-credential-daemon" >}})でも紹介しています。

## まとめ

- 1Password for Agents を使うと、チャットにパスワードを貼り付けずに、エージェントにログインを任せられる
- 使えるのは 1Password.com の個人向けアカウントと、Personal / Private 保管庫にあるユーザー名、パスワード、ワンタイムパスワード
- 承認は最長 30 日間有効。一度きりの作業なら、ログアウトさせてから接続を解除する
- パスワードは守れても、ログイン後の操作は守れない。任せるアカウントは慎重に選ぶ

エージェントにパスワードを直接教えるのに比べれば、ずっとよい方法です。
まずは、失敗しても困らないアカウント 1 つから試すのがよさそうです。

## 参考

- [Introducing 1Password for Agents](https://1password.com/blog/1password-for-ai-agents)
- [Use 1Password to sign in to sites with supported agents](https://support.1password.com/1password-for-agents/)
- [About the security of 1Password for Agents](https://support.1password.com/1password-for-agents-security/)
- [How 1Password for Agents preserves security and privacy](https://1password.com/blog/1password-for-agents-security-privacy)
- [About the security of 1Password for Claude](https://support.1password.com/1password-claude-security/)
- [Use 1Password with AI agents](https://www.1password.dev/security-for-ai)
- [Use the 1Password Developer Tools plugin for Claude Code](https://www.1password.dev/environments/claude-plugin)
- [Access secrets through local .env files](https://www.1password.dev/environments/local-env-file)
