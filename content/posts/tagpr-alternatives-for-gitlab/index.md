---
title: "GitLab で tagpr の代わりに使えるツールを比較する"
date: 2026-12-28T10:00:00+09:00
draft: false
tags: ["GitLab", "GitLab CI", "tagpr", "release-please", "GoReleaser", "JReleaser"]
image: cover.png
author: "@yteraoka"
categories:
  - IT
description: |
  GitHub で便利に使っている tagpr は GitLab では使えない。
  GoReleaser、JReleaser、release-please を無償版の self-hosted GitLab で動かし、どれが最も良い代替になるかを調べた。
---

GitHub では [tagpr](https://github.com/Songmu/tagpr) を便利に使っています ([以前の記事](/2024/03/tagpr/))。
リリース用の Pull Request を自動で作り、マージするとタグを打ってくれるツールです。

しかし、tagpr は GitHub 専用で、GitLab では使えません。
そこで、GoReleaser、JReleaser、release-please の 3 つを比べて、self-hosted の GitLab (無償版) で代わりになるものを探しました。

先に結論を書いておきます。

- 3 つの中で最も良い代替は **release-please**。「リリース MR を作り、マージしたらタグを打つ」という tagpr の中心の機能を持つのは、これだけ
- ただし release-please も **GitLab には正式対応していない**。ライブラリとして読み込み、約 200 行のアダプターを書いて動かした
- tagpr と違い、**コミットメッセージを Conventional Commits 形式にする必要がある**
- GoReleaser と JReleaser は GitLab に対応しているが、**タグを打った後の工程を受け持つツール** なので、tagpr の代わりにはならない。release-please と組み合わせて使うもの

結局、ちょうどいいものがなかったので、生成 AI にいちから作ってもらいました ([追記](#追記))。

> 2026 年 12 月 28 日の時点で、GitLab CE 19.7.0 と GitLab Runner 19.7.0 (Docker executor) を使って動作を確認しました。
> 各ツールのバージョンは release-please 17.13.1、GoReleaser 2.20.7、JReleaser 1.27.0 です。
> tagpr は v1.22.1 のドキュメントを基にしています。

## tagpr の便利なところ

代わりを探す前に、tagpr の何が便利なのかを整理します。

1. `main` に変更が入ると、**リリース PR を自動で作り、更新し続ける**
2. バージョンファイルと `CHANGELOG.md` の更新が PR に含まれ、**リリースの内容を事前にレビューできる**
3. PR をマージすると、**タグと GitHub Release が作られる**
4. 次のバージョンは **ラベルで決まる**。何も付けなければパッチが上がるので、コミットメッセージの書き方に決まりがない
5. リリース PR を直接編集して、バージョンを変えたり、ファイルを足したりできる

ビルドや成果物の配布は tagpr の担当ではありません。
打たれたタグをきっかけに、別のジョブで行います。

### GitLab で使えない理由

tagpr は PR や Release の操作だけでなく、CHANGELOG の生成にも GitHub の「リリースノート自動生成 API」を使っています。
接続先として変えられるのは GitHub Enterprise だけで、GitLab に向ける設定はありません。

## 3 つのツールの比較

tagpr の機能を基準に並べると、次のようになります。

| | tagpr | release-please | GoReleaser | JReleaser |
|---|---|---|---|---|
| リリース PR / MR を作る | ○ | ○ | × | × |
| 次のバージョンを決める | ○ (ラベル) | ○ (コミットメッセージ) | × (タグから読む) | × (設定で渡す) |
| バージョンファイルの更新 | ○ | ○ | × | × |
| `CHANGELOG.md` の更新を MR でレビュー | ○ | ○ | × | × |
| タグを打つ | ○ | ○ | × | △ (指定したバージョンで) |
| Release の作成 | ○ | ○ | ○ | ○ |
| ビルド | × | × | ○ | × (ビルド済みのファイルを渡す) |
| 成果物の添付や配布 | × | × | ○ | ○ |
| GitLab 対応 | × | × (アダプターが必要) | ○ | ○ |

名前は似ていますが、受け持つ工程が違うことが分かります。

- **tagpr、release-please**: 何をどのバージョンで出すかを決め、タグを打つまで
- **GoReleaser、JReleaser**: 決まったバージョンの成果物を用意し、配布する

### GoReleaser

[GoReleaser](https://goreleaser.com/) は、ビルド、アーカイブの作成、Release への添付、Homebrew などへの配布をまとめて行うツールです。
Go のほか、Rust、Zig、Python などにも対応しています。

GitLab での使いやすさは 3 つの中で一番でした。
正式に対応していて、アクセストークンを作らなくても、ジョブに自動で渡される `CI_JOB_TOKEN` だけで動きます。

しかし、**タグがすでにあることが前提** です。
次のバージョンの決定もタグ付けも行わず、ドキュメントでは [svu や semantic-release などとの組み合わせ](https://goreleaser.com/resources/cookbooks/semantic-release) が案内されています。
tagpr を GoReleaser に置き換えると、タグを手で打つことになります。

### JReleaser

[JReleaser](https://jreleaser.org/) は、ビルド済みのファイルを使って Release を作り、各種パッケージマネージャーへの配布や告知を行うツールです。
言語は問いませんが、Maven Central への公開など、Java 向けの機能が充実しています。

これも GitLab に正式対応していますが、**バージョンは自分で渡す** 必要があり、リリース MR も作りません。
GitLab での設定は、GoReleaser より少し手間がかかりました。

- グループ配下のプロジェクトでは、`projectIdentifier` にプロジェクト ID を指定しないと 404 になった
- `host` と `apiEndpoint` の両方に、自分の GitLab を指定する必要がある
- アクセストークンを用意した (`CI_JOB_TOKEN` では試していない)

### release-please

[release-please](https://github.com/googleapis/release-please) は Google が公開しているツールで、流れは tagpr とほぼ同じです。
リリース MR を作って更新し続け、マージされるとタグと Release を作ります。
Node.js、Python、Rust、Helm など、多くの種類のバージョンファイルに対応しています。

問題は GitLab に対応していないことです。
対応を求める [Issue #1021](https://github.com/googleapis/release-please/issues/1021) は 2021 年からあり、2025 年 12 月には [PR #2631](https://github.com/googleapis/release-please/pull/2631) も出されましたが、取り込まれないまま閉じられています。

ただ、2026 年 4 月の [#2729](https://github.com/googleapis/release-please/pull/2729) で、リポジトリの操作を切り離す `Scm` というインターフェースが追加されました。
API を呼ぶ部分だけを自分で書けば、残りは本体の処理をそのまま使えます。
この方法で、GitLab でもリリース MR の作成からタグと Release の作成まで動かせました。

## 最も良い代替は release-please

「GitLab に対応しているか」だけを見れば GoReleaser や JReleaser が有利です。
しかし、この 2 つに置き換えても、tagpr で自動化できていた部分は手作業に戻ってしまいます。
アダプターを用意する手間をかけても、release-please を選ぶのがよいと判断しました。

### tagpr との違い

流れは同じでも、使い勝手には違いがあります。

| | tagpr | release-please + アダプター |
|---|---|---|
| バージョンの上げ方 | PR のラベル。なければパッチ | `fix:` はパッチ、`feat:` はマイナー、`feat!:` などはメジャー |
| 形式に合わない変更 | リリース対象になる | **無視される** |
| バージョンの指定 | リリース PR でバージョンファイルを編集 | コミットの本文に `Release-As: 2.0.0` と書く |
| リリース PR / MR への手作業の変更 | 更新時にできる限り引き継がれる | `main` が進むと **上書きされて消える** |
| リリース前に任意のコマンドを実行 | `tagpr.command` | なし |
| 設定ファイル | 初回に自動で作られる | 自分で用意する |

最も影響が大きいのは、コミットメッセージの形式です。
`Add search` のような普通のメッセージだけをマージしても、リリース MR は作られませんでした。
`chore:` だけの場合も同じです。

`Release-As` を使うときも、1 行目は `chore: release 2.0.0` のように形式に合わせる必要があります。
合っていないと、`Release-As` ごと無視されました。

### MR のタイトルを CI で確認する

対策として、マージ時に Squash する設定にし、MR のタイトルを Conventional Commits 形式にそろえるのがおすすめです。
Squash したコミットのメッセージは、標準では MR のタイトルになります。

コミットメッセージの形式を強制する GitLab の Push rules は有償版の機能なので、無償版では CI で確認します。

```yaml
mr-title:
  stage: test
  image: alpine:3
  rules:
    - if: $CI_PIPELINE_SOURCE == "merge_request_event"
  script:
    - |
      echo "$CI_MERGE_REQUEST_TITLE" |
        grep -Eq '^(Draft: )?(feat|fix|deps|perf|revert|docs|style|chore|refactor|test|build|ci)(\([^)]+\))?!?: .+'
```

タイトルだけを直してもパイプラインは動かないので、その場合は MR のパイプラインを手動で実行し直します。

## release-please を GitLab CI で動かす

ここからは実際の手順です。
`main` への push のたびに、GitLab CI のジョブが次の 2 つを順に行います。

1. マージ済みのリリース MR があれば、タグと GitLab の Release を作る
2. 前回のリリースより後に `feat:` や `fix:` のコミットがあれば、リリース MR を作る。すでにあれば更新する

作られるリリース MR はこのようになります。

{{< figure src="release-mr.png" alt="GitLab の Merge Request の画面。タイトルは chore(main): release 1.2.0 で、説明欄に Features と Bug Fixes の一覧が、コミットへのリンク付きで書かれている。" >}}

どのリリース MR が処理済みかは、ラベルで管理されます。
作成時に `autorelease: pending` が付き、リリースが終わると `autorelease: tagged` に変わります。
ラベルは自動で作られるので、事前の準備は不要です。

### 準備: アクセストークン

ジョブに自動で渡される `CI_JOB_TOKEN` では、MR を作れません。
試したところ、MR の作成は 401、API でのコミットは 404 になりました。

そこで、[プロジェクトアクセストークン](https://docs.gitlab.com/user/project/settings/project_access_tokens/) を使います。
GitLab.com では有償プランが必要ですが、**self-hosted なら無償版でも使えます**。

プロジェクトの Settings → Access tokens で、次の内容で作成します。

- ロール: Developer
- スコープ: `api`

次に、Settings → CI/CD → Variables に `RELEASE_PLEASE_TOKEN` という名前で登録します。
Masked と Protected を有効にしておきます。
Protected にすると保護ブランチのパイプラインにしか渡されませんが、`main` は初期状態で保護されているので問題ありません。

トークンに関する注意点は 2 つあります。

- 有効期限は、標準では最長 365 日。切れるとジョブが失敗するので、更新の予定を入れておく
- `v*` などを保護タグにしている場合は、このトークンのロールにタグの作成を許可しておく

### 設定ファイル

`release-please-config.json` と `.release-please-manifest.json` をリポジトリ直下に置きます。
中身は GitHub で使う場合と同じです。

```json
{
  "$schema": "https://raw.githubusercontent.com/googleapis/release-please/main/schemas/config.json",
  "changelog-host": "https://gitlab.example.com",
  "pull-request-footer": "この MR は release-please が作成しました。",
  "packages": {
    ".": {
      "release-type": "node",
      "include-component-in-tag": false
    }
  }
}
```

`changelog-host` には GitLab の URL を指定します。
省略すると CHANGELOG のリンクが github.com を指してしまいます。

なお、生成されるリンクは `/compare/v0.1.0...v0.2.0` のような GitHub の形式で、GitLab の `/-/compare/...` とは少し違います。
GitLab が正しい URL に転送してくれるので、そのままで問題ありませんでした。

`.release-please-manifest.json` には現在のバージョンを書きます。

```json
{ ".": "0.1.0" }
```

すでに `v0.1.0` のようなタグがあれば、そのタグより後のコミットが対象になります。

### アダプター

`ci/release-please-gitlab.mjs` として次のファイルを置きます。
追加の npm パッケージは不要です。

```javascript
// release-please を GitLab で動かすためのアダプター
import {Errors, Manifest} from 'release-please';
import {LocalGitHub} from 'release-please/build/src/local-github.js';

const {
  CI_API_V4_URL,
  CI_DEFAULT_BRANCH,
  CI_PROJECT_DIR,
  CI_PROJECT_ID,
  CI_PROJECT_NAME,
  CI_PROJECT_NAMESPACE,
  CI_PROJECT_URL,
  RELEASE_PLEASE_TOKEN,
} = process.env;

async function api(method, path, body) {
  const res = await fetch(`${CI_API_V4_URL}/projects/${CI_PROJECT_ID}${path}`, {
    method,
    headers: {
      'PRIVATE-TOKEN': RELEASE_PLEASE_TOKEN,
      'Content-Type': 'application/json',
    },
    body: body && JSON.stringify(body),
  });
  if (!res.ok) {
    const error = new Error(`${method} ${path}: ${res.status} ${await res.text()}`);
    error.status = res.status;
    throw error;
  }
  return res.json();
}

async function* paginate(path, params, maxResults = Infinity) {
  let count = 0;
  for (let page = 1; ; page++) {
    const query = new URLSearchParams({...params, per_page: '100', page: String(page)});
    const items = await api('GET', `${path}?${query}`);
    for (const item of items) {
      if (count++ >= maxResults) return;
      yield item;
    }
    if (items.length < 100) return;
  }
}

const toPullRequest = mr => ({
  number: mr.iid,
  title: mr.title,
  body: mr.description ?? '',
  labels: mr.labels,
  headBranchName: mr.source_branch,
  baseBranchName: mr.target_branch,
  // マージ方法によって、マージ後のコミットが入る項目が違う
  sha: mr.merge_commit_sha ?? mr.squash_commit_sha ?? mr.sha,
  mergeCommitOid: mr.merge_commit_sha ?? mr.squash_commit_sha ?? mr.sha,
  files: [],
});

const toRelease = release => ({
  id: 0, // GitLab の Release には数値の ID がない
  name: release.name,
  tagName: release.tag_name,
  sha: release.commit.id,
  notes: release.description ?? '',
  url: release._links.self,
});

// ファイルやコミットの読み取りは、ローカルの clone を使う LocalGitHub のものを流用し、
// GitHub API を呼ぶメソッドだけを GitLab API に置き換える
class GitLab extends LocalGitHub {
  // GitLab のマージコミットは本文に MR のタイトルが入るため、そのままだと
  // マージ元のコミットと二重に数えられる。1 行目だけ残して対象から外す
  async *mergeCommitIterator(...args) {
    for await (const commit of super.mergeCommitIterator(...args)) {
      const [subject] = commit.message.split('\n');
      yield subject.startsWith('Merge branch ') ? {...commit, message: subject} : commit;
    }
  }

  async *pullRequestIterator(targetBranch, status = 'MERGED', maxResults) {
    const state = {OPEN: 'opened', CLOSED: 'closed', MERGED: 'merged'}[status];
    const params = {state, target_branch: targetBranch, order_by: 'updated_at'};
    for await (const mr of paginate('/merge_requests', params, maxResults)) {
      yield toPullRequest(mr);
    }
  }

  async *releaseIterator({maxResults} = {}) {
    for await (const release of paginate('/releases', {}, maxResults)) {
      if (release.commit) yield toRelease(release);
    }
  }

  async getPullRequest(number) {
    return toPullRequest(await api('GET', `/merge_requests/${number}`));
  }

  // targetBranch の先頭から作り直した 1 コミットで、リリース用ブランチを上書きする
  async pushChanges(branch, targetBranch, message, updates) {
    const changes = await this.buildChangeSet(updates, targetBranch);
    const actions = [...changes].map(([path, {content, originalContent}]) => ({
      action: originalContent === null ? 'create' : 'update',
      file_path: path,
      content,
    }));
    if (actions.length === 0) return false;
    await api('POST', '/repository/commits', {
      branch,
      start_branch: targetBranch,
      force: true,
      commit_message: message,
      actions,
    });
    return true;
  }

  async createPullRequest(pullRequest, targetBranch, message, updates, options) {
    const branch = pullRequest.headBranchName;
    if (!(await this.pushChanges(branch, targetBranch, message, updates))) {
      return {...pullRequest, number: 0};
    }
    const mr = await api('POST', '/merge_requests', {
      source_branch: branch,
      target_branch: targetBranch,
      title: `${options?.draft ? 'Draft: ' : ''}${pullRequest.title}`,
      description: pullRequest.body,
      labels: pullRequest.labels.join(','),
      remove_source_branch: true,
    });
    return toPullRequest(mr);
  }

  async updatePullRequest(number, pullRequest, targetBranch, options) {
    const title = pullRequest.title.toString();
    const body = options?.pullRequestOverflowHandler
      ? await options.pullRequestOverflowHandler.handleOverflow(pullRequest)
      : pullRequest.body.toString();
    await this.pushChanges(pullRequest.headRefName, targetBranch, title, pullRequest.updates);
    const mr = await api('PUT', `/merge_requests/${number}`, {
      title: `${pullRequest.draft ? 'Draft: ' : ''}${title}`,
      description: body,
    });
    return toPullRequest(mr);
  }

  // リリースノートが長すぎて MR の説明に入らないときに使われる
  async createFileOnNewBranch(filename, contents, branch, baseBranch) {
    await api('POST', '/repository/commits', {
      branch,
      start_branch: baseBranch,
      force: true,
      commit_message: 'chore: store release notes',
      actions: [{action: 'create', file_path: filename, content: contents}],
    });
    return `${CI_PROJECT_URL}/-/blob/${branch}/${filename}`;
  }

  async createRelease(release) {
    const tagName = release.tag.toString();
    try {
      return toRelease(
        await api('POST', '/releases', {
          tag_name: tagName,
          ref: release.sha,
          name: release.name ?? tagName,
          description: release.notes,
        })
      );
    } catch (error) {
      if (error.status === 409) throw new Errors.DuplicateReleaseError(error, tagName);
      throw error;
    }
  }

  async commentOnIssue(comment, number) {
    const note = await api('POST', `/merge_requests/${number}/notes`, {body: comment});
    return `${CI_PROJECT_URL}/-/merge_requests/${number}#note_${note.id}`;
  }

  async addIssueLabels(labels, number) {
    await api('PUT', `/merge_requests/${number}`, {add_labels: labels.join(',')});
  }

  async removeIssueLabels(labels, number) {
    await api('PUT', `/merge_requests/${number}`, {remove_labels: labels.join(',')});
  }
}

const gitlab = new GitLab(
  {owner: CI_PROJECT_NAMESPACE, repo: CI_PROJECT_NAME, defaultBranch: CI_DEFAULT_BRANCH},
  null, // GitHub API のクライアントは使わない
  CI_PROJECT_DIR
);

// 1. マージ済みのリリース MR があれば、タグと Release を作る
let manifest = await Manifest.fromManifest(gitlab, CI_DEFAULT_BRANCH);
for (const release of await manifest.createReleases()) {
  if (release) console.log(`release: ${release.tagName} ${release.url}`);
}

// 2. リリース MR を作る、または更新する
manifest = await Manifest.fromManifest(gitlab, CI_DEFAULT_BRANCH);
for (const mr of await manifest.createPullRequests()) {
  if (mr) console.log(`merge request: ${CI_PROJECT_URL}/-/merge_requests/${mr.number}`);
}
```

ポイントをいくつか補足します。

- リリース用ブランチの更新には、[Commits API](https://docs.gitlab.com/api/commits/) を使う。`start_branch` と `force` を指定すると、`main` の先頭から作り直した 1 コミットで上書きできる。`git push` をしないので、スコープは `api` だけで足りる
- `LocalGitHub` に渡す GitHub API のクライアントは `null` にしている。置き換え漏れがあれば、github.com にアクセスせずエラーになる
- タグは Release の作成と同時に作られる。同じタグの Release がすでにあると GitLab は 409 を返すので、release-please の `DuplicateReleaseError` に変換している

### .gitlab-ci.yml

```yaml
stages:
  - test
  - release
  - publish

release-please:
  stage: release
  image: node:24-bookworm
  rules:
    - if: $CI_PIPELINE_SOURCE == "push" && $CI_COMMIT_BRANCH == $CI_DEFAULT_BRANCH
  resource_group: release-please
  variables:
    GIT_DEPTH: "0"
  script:
    - git checkout -B "$CI_DEFAULT_BRANCH" "origin/$CI_DEFAULT_BRANCH"
    - npm install --prefix ci --no-save release-please@17.13.1
    - node ci/release-please-gitlab.mjs

publish:
  stage: publish
  image: node:24-bookworm
  rules:
    - if: $CI_COMMIT_TAG =~ /^v\d+\.\d+\.\d+$/
  script:
    - echo "publish $CI_COMMIT_TAG"
```

- **`GIT_DEPTH: "0"`**: コミット履歴とタグをローカルから読むので、全履歴を取得する
- **`git checkout -B`**: GitLab CI はブランチではなくコミットを直接 checkout するので、`main` ブランチを作り、最新の状態に合わせる
- **`resource_group`**: 続けてマージしたときに、ジョブが同時に動かないようにする
- **バージョンの固定**: `release-please/build/src/local-github.js` は公開 API ではなく、内部のファイル。更新で壊れる可能性があるので、バージョンを固定し、上げるときは動作を確認する

毎回 `npm install` するのが気になる場合は、release-please を入れたコンテナイメージを GitLab の Container Registry に置いておくとよいでしょう。

`publish` ジョブは、タグが作られたときに動く例です。
プロジェクトアクセストークンで作ったタグなので、通常どおりパイプラインが起動します。
実際のビルドや公開の処理は、ここに書きます。

### マージ方法による違い

GitLab ではプロジェクトごとにマージ方法を選べます。
次の組み合わせで、リリース MR の作成からリリースまで動くことを確認しました。

| マージ方法 | Squash | 結果 |
|---|---|---|
| Merge commit | なし | 動く。アダプターでの対処が必要 (後述) |
| Merge commit | あり | 同上 |
| Fast-forward merge | あり | 動く |

Merge commit で困ったのは、**CHANGELOG の項目が重複する** ことでした。

```markdown
### Bug Fixes

* merge commit fix (4ba712d)
* merge commit fix (fdd78cc)
```

GitLab のマージコミットは、1 行目が `Merge branch 'fix-a' into 'main'` で、本文に MR のタイトルが入ります。
release-please は本文に書かれた `fix: ...` も変更点として数えるので、元のコミットと合わせて 2 件になります。
アダプターの `mergeCommitIterator` で、マージコミットの本文を取り除いているのはこのためです。
マージコミットのメッセージのテンプレートを変更している場合は、`Merge branch ` の判定も合わせて直してください。

release-please は、もともと Squash して履歴を一直線にする運用を推奨しています。
これから始めるなら、**Fast-forward merge と Squash の組み合わせ** がおすすめです。
前述の MR のタイトルの確認とも相性のよい設定です。

### 制限

このアダプターでは、次の機能は使えません。

- GitLab の Release に対応するものがない設定 (`draft`、`prerelease`、`make-latest` など) は無視される
- `changelog-type` の `github` は、GitHub の API でリリースノートを生成するものなので使えない
- マージ済みの MR の説明に `BEGIN_COMMIT_OVERRIDE` を書いて、後からリリースノートを直す機能は使えない

また、リリースノートが長くて MR の説明に入らないとき (65,536 文字超) は、`...--release-notes` という名前のブランチに全文が保存されます。
Release には全文が入りますが、このブランチは自動では消えません。

確認したのは `release-type: node` の単一パッケージだけです。
モノレポや、ほかの言語では試していません。

## GoReleaser や JReleaser と組み合わせる

tagpr のときと同じように、タグをきっかけに成果物を配布するなら、ここで GoReleaser や JReleaser が役に立ちます。

先ほどの `.gitlab-ci.yml` の `publish` ジョブを、次のように置き換えます。

```yaml
goreleaser:
  stage: publish
  image:
    name: goreleaser/goreleaser:v2.20.7
    entrypoint: [""]
  rules:
    - if: $CI_COMMIT_TAG =~ /^v\d+\.\d+\.\d+$/
  variables:
    GIT_DEPTH: "0"
    GITLAB_TOKEN: $CI_JOB_TOKEN
  script:
    - goreleaser release --clean
```

`.goreleaser.yaml` には、self-hosted の GitLab の URL を書きます。

```yaml
version: 2
gitlab_urls:
  api: https://gitlab.example.com/api/v4/
  download: https://gitlab.example.com
  use_package_registry: true
  use_job_token: true
```

成果物はプロジェクトの Package Registry に置かれ、Release からリンクされます。
権限の事前確認が 404 になったという警告は出ますが、処理は成功しました。

このとき、Release は release-please がすでに作っています。
Release を先に作っておいた状態で試すと、次のようになりました。

- **GoReleaser**: 標準の設定 (`release.mode: keep-existing`) で、リリースノートを残して成果物だけが追加された
- **JReleaser**: 標準では既存の Release があるとエラーになる作り。`release.gitlab.update.enabled` を `true` にすると、リリースノートを残して成果物だけが追加された

## 3 つ以外の候補

調べている途中で、GitLab に最初から対応している [releaser-pleaser](https://github.com/apricote/releaser-pleaser) というツールも見つけました。
release-please の考え方を基にした別のツールで、リリース MR を作り、マージするとタグと Release を作ります。

**アダプターを自分で保守したくない場合は、先にこちらを試す価値があります**。
ただし、今回は動かしていません。
ドキュメントによると、次の条件があります。

- マージ方法を Fast-forward merge、Squash を必須にする
- トークンには Maintainer ロールが必要
- 標準で更新するのは CHANGELOG と、目印のコメントを付けた行。`package.json` には専用の更新機能がある
- self-hosted では、CI/CD コンポーネントを自分の GitLab にミラーする

## まとめ

- tagpr の代替として GoReleaser、JReleaser、release-please を比べると、最も近いのは release-please
- GitLab には未対応だが、約 200 行のアダプターを書けば、無償版の self-hosted GitLab でもリリース MR からタグと Release の作成まで自動化できる
- tagpr から移るときは、Conventional Commits 形式への統一が必要。MR のタイトルを CI で確認するとよい
- GoReleaser と JReleaser は代替ではなく、タグの後の工程を任せる相手。GitLab では GoReleaser が手軽
- アダプターの保守を避けたいなら、releaser-pleaser も候補になる

tagpr の「何も決めなくてもとりあえず動く」手軽さまでは再現できませんが、リリース MR をマージするだけという運用は GitLab でも実現できます。

## 追記

ここまで比較してきましたが、GitLab で使えるちょうどいいものが見つからなかったので、結局、生成 AI にいちから作成してもらいました。
この記事で紹介したアダプターとは別のツールです。

release-please を使うと、どうしても release-please の仕様に引っ張られてしまうので、使うのをやめました。

## 参考

- [Songmu/tagpr](https://github.com/Songmu/tagpr) / [ドキュメント](https://junkyard.song.mu/tagpr/)
- [googleapis/release-please](https://github.com/googleapis/release-please) / [Manifest Driven](https://github.com/googleapis/release-please/blob/main/docs/manifest-releaser.md) (設定ファイルの説明)
- [GoReleaser: GitLab](https://goreleaser.com/customization/publish/scm/gitlab/) / [GitLab CI](https://goreleaser.com/customization/ci/gitlab/)
- [JReleaser: GitLab](https://jreleaser.org/guide/latest/reference/release/gitlab.html) / [GitLab CI](https://jreleaser.org/guide/latest/continuous-integration/gitlab-ci.html)
- [releaser-pleaser: Getting started on GitLab](https://apricote.github.io/releaser-pleaser/tutorials/gitlab.html)
- [GitLab: Project access tokens](https://docs.gitlab.com/user/project/settings/project_access_tokens/) / [Commits API](https://docs.gitlab.com/api/commits/)
