---
title: "release-please を self-hosted GitLab の GitLab CI で使う"
date: 2026-12-28T10:00:00+09:00
draft: false
tags: ["GitLab", "GitLab CI", "release-please", "GoReleaser", "JReleaser"]
image: cover.png
author: "@yteraoka"
categories:
  - IT
description: |
  release-please は GitHub 専用で、GitLab には対応していない。
  それでも本体のライブラリに 200 行ほどのアダプターを足すと、無償版の self-hosted GitLab でもリリース MR の作成からタグと Release の作成まで自動化できたので、その方法を紹介する。
  GoReleaser や JReleaser との違いと、GitLab ではどれが使いやすいかも比較する。
---

[release-please](https://github.com/googleapis/release-please) は、[Conventional Commits](https://www.conventionalcommits.org/ja/v1.0.0/) 形式のコミットメッセージから次のバージョンを決め、CHANGELOG の更新を含む「リリース用の Pull Request」を作ってくれるツールです。
その PR をマージすると、タグと Release が作られます。

これを self-hosted の GitLab (無償版) と GitLab CI で使えないか調べました。

先に結論を書いておきます。

- release-please 本体は **GitLab に対応していない**。CLI をそのまま GitLab CI で動かしても使えない
- ただし、2026 年 4 月に Git ホスティングサービスとのやり取りを切り離すインターフェースが入った。**ライブラリとして読み込み、GitLab API を呼ぶ部分だけを自分で書けば動く**
- 必要な GitLab の機能は、すべて無償版で使える
- 自分でコードを持ちたくなければ、最初から GitLab に対応している別のツールを選ぶほうがよい。成果物の配布なら **GoReleaser**、リリース MR が欲しいなら **releaser-pleaser** が第一候補
- GoReleaser や JReleaser は、release-please の代わりではなく **その後の工程を受け持つツール**。組み合わせて使える

> release-please 17.13.1、GitLab CE 19.7.0、GitLab Runner 19.7.0 (Docker executor) で、実際に動かして確認しました。
> 比較のため、GoReleaser 2.20.7 と JReleaser 1.27.0 も同じ環境で動かしています。

## release-please の GitLab 対応状況

GitHub 以外への対応を求める [Issue #1021](https://github.com/googleapis/release-please/issues/1021) は 2021 年からありますが、まだ対応されていません。
2025 年 12 月には GitLab 対応の [PR #2631](https://github.com/googleapis/release-please/pull/2631) も出されましたが、取り込まれないまま閉じられています。

一方で、2026 年 4 月の [#2729](https://github.com/googleapis/release-please/pull/2729) で `Scm` というインターフェースが追加されました。
バージョンの計算や CHANGELOG の生成などの処理は、この `Scm` を通してリポジトリを操作します。
さらに、ファイルやコミットをローカルの clone から読む `LocalGitHub` という実装もあります (CLI の `--local` オプションで使われるもの)。

つまり、`LocalGitHub` を継承し、GitHub API を呼んでいるメソッドだけを GitLab API に置き換えれば、残りは本体の処理をそのまま使えます。

### リリース MR を作れるほかのツール

GitLab に対応していて、release-please と近い役割を持つツールもあります。

| 方法 | 特徴 |
|---|---|
| release-please + 自作アダプター (この記事) | 設定ファイルや対応言語 (`release-type`) は本家のまま。アダプターの保守は自分で行う |
| [releaser-pleaser](https://github.com/apricote/releaser-pleaser) | release-please の考え方を基にした別のツール。GitLab に対応し、CI/CD コンポーネントがある。self-hosted ではコンポーネントのミラーが必要 |
| [another-release-please](https://github.com/ZeroWiggliness/another-release-please) | PR #2631 の作者が作った別のツール。GitLab に対応し、コンテナイメージもある。設定ファイルの形式は release-please と異なる |
| [semantic-release](https://docs.gitlab.com/ci/examples/semantic-release/) | GitLab のドキュメントにも例がある定番。リリース MR は作らず、マージするとすぐにリリースする流れ |

下の 3 つは、ドキュメントを読んだだけで動かしてはいません。

「GitHub のリポジトリでも release-please を使っていて、設定や運用をそろえたい」という場合に、この記事の方法が向いています。
GoReleaser や JReleaser も含めてどれを選ぶかは、[後半](#gitlab-で使うならどれか) にまとめました。

## 全体の流れ

`main` への push のたびに、GitLab CI のジョブが次の 2 つを順に行います。

1. マージ済みのリリース MR があれば、タグと GitLab の Release を作る
2. 前回のリリースより後に `feat:` や `fix:` のコミットがあれば、リリース MR を作る。すでにあれば更新する

人が行うのは、リリースしたいときにリリース MR をマージすることだけです。
マージすると `main` への push でジョブが動き、1 の処理でリリースされます。

作られるリリース MR はこのようになります。

{{< figure src="release-mr.png" alt="GitLab の Merge Request の画面。タイトルは chore(main): release 1.2.0 で、説明欄に Features と Bug Fixes の一覧が、コミットへのリンク付きで書かれている。" >}}

どのリリース MR が処理済みかは、ラベルで管理されます。
作成時に `autorelease: pending` が付き、リリースが終わると `autorelease: tagged` に変わります。
ラベルは自動で作られるので、事前の準備は不要です。

## 準備: アクセストークン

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

## 設定ファイル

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
省略すると、CHANGELOG のリンクが github.com を指してしまいます。

なお、生成されるリンクは `/compare/v0.1.0...v0.2.0` のような GitHub の形式で、GitLab の `/-/compare/...` とは少し違います。
GitLab が正しい URL に転送してくれるので、そのままで問題ありませんでした。

`.release-please-manifest.json` には現在のバージョンを書きます。

```json
{ ".": "0.1.0" }
```

すでに `v0.1.0` のようなタグがあれば、そのタグより後のコミットが対象になります。

## アダプター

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

## .gitlab-ci.yml

```yaml
stages:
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

## マージ方法による違い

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
Squash したときのコミットメッセージは標準では MR のタイトルになるので、MR のタイトルを Conventional Commits 形式にしておけば済みます。

## 制限

このアダプターでは、次の機能は使えません。

- GitLab の Release に対応するものがない設定 (`draft`、`prerelease`、`make-latest` など) は無視される
- `changelog-type` の `github` は、GitHub の API でリリースノートを生成するものなので使えない
- マージ済みの MR の説明に `BEGIN_COMMIT_OVERRIDE` を書いて、後からリリースノートを直す機能は使えない

また、リリースノートが長くて MR の説明に入らないとき (65,536 文字超) は、`...--release-notes` という名前のブランチに全文が保存されます。
Release には全文が入りますが、このブランチは自動では消えません。

確認したのは `release-type: node` の単一パッケージだけです。
モノレポや、ほかの言語では試していません。

## GoReleaser や JReleaser との違い

名前は似ていますが、[GoReleaser](https://goreleaser.com/) と [JReleaser](https://jreleaser.org/) は受け持つ工程が違います。

- **release-please**: 次のバージョンと CHANGELOG を決め、タグと Release を作る。ビルドや成果物の配布はしない
- **GoReleaser / JReleaser**: 決まったバージョンについて、成果物を用意して配布する。次のバージョンは決めず、リリース MR も作らない

| | release-please | GoReleaser | JReleaser |
|---|---|---|---|
| 次のバージョンを決める | ○ | × (タグから読む) | × (設定で渡す) |
| リリース MR、CHANGELOG の更新 | ○ | × | × |
| Release の作成とリリースノート | ○ | ○ | ○ |
| ビルド | × | ○ | × (ビルド済みのファイルを渡す) |
| 成果物の添付 | × | ○ | ○ |
| Homebrew などへの配布 | × | ○ | ○ |
| 主な対象 | 多くの言語 | Go。Rust、Zig、Python などにも対応 | 言語を問わない。Java は特に手厚い |
| GitLab 対応 | × (この記事のアダプターが必要) | ○ | ○ |

表の「×」は、ツール自身の機能としてはないという意味です。
GoReleaser のドキュメントでも、タグの作成には [svu や semantic-release などを組み合わせる](https://goreleaser.com/resources/cookbooks/semantic-release) ように案内されています。

### GoReleaser を GitLab で動かす

self-hosted の場合は、`.goreleaser.yaml` に GitLab の URL を書きます。

```yaml
version: 2
gitlab_urls:
  api: https://gitlab.example.com/api/v4/
  download: https://gitlab.example.com
  use_package_registry: true
  use_job_token: true
```

`.gitlab-ci.yml` は、タグのパイプラインで実行するだけです。

```yaml
goreleaser:
  image:
    name: goreleaser/goreleaser:v2.20.7
    entrypoint: [""]
  rules:
    - if: $CI_COMMIT_TAG
  variables:
    GIT_DEPTH: "0"
    GITLAB_TOKEN: $CI_JOB_TOKEN
  script:
    - goreleaser release --clean
```

`use_job_token` を有効にすると、**アクセストークンを作らず `CI_JOB_TOKEN` だけで動きました**。
期限切れの心配がないのは大きな利点です。
権限の事前確認が 404 になったという警告は出ますが、リリースは成功します。

成果物は、`use_package_registry` によりプロジェクトの Package Registry に置かれ、Release からリンクされます。

### JReleaser を GitLab で動かす

JReleaser でも、ビルド済みのファイルを添付した Release を作れました。
`jreleaser.yml` の GitLab に関する部分は次のとおりです。

```yaml
release:
  gitlab:
    owner: team
    name: javaapp
    username: release-user
    host: gitlab.example.com
    apiEndpoint: https://gitlab.example.com
    projectIdentifier: "2" # プロジェクト ID
```

GoReleaser より手間がかかったのは次の点です。

- グループ配下のプロジェクトでは、`projectIdentifier` を指定しないとプロジェクトが見つからず、404 になった
- 試した範囲では、`CI_JOB_TOKEN` ではなくアクセストークンを `JRELEASER_GITLAB_TOKEN` に渡した
- バージョンは `JRELEASER_PROJECT_VERSION` などで渡す。タグが `v1.2.0` なら、`v` を取り除いておく

### release-please と組み合わせる

バージョンの決定とリリース MR は release-please に、成果物の配布は GoReleaser に任せる、という分担ができます。
先ほどの `.gitlab-ci.yml` の `publish` ジョブを、`goreleaser` ジョブに置き換えるだけです。

このとき、タグと Release は release-please がすでに作っています。
Release を先に作った状態でそれぞれ動かすと、次のようになりました。

- **GoReleaser**: 標準の設定 (`release.mode: keep-existing`) のままで、リリースノートを残して成果物だけが追加された
- **JReleaser**: 標準では既存の Release があるとエラーになる作り。次の設定を加えると、リリースノートを残して成果物だけが追加された

```yaml
release:
  gitlab:
    update:
      enabled: true
      sections: [ASSETS]
```

## GitLab で使うならどれか

「GitLab での導入のしやすさ」だけで選ぶなら、**GoReleaser** が最も手軽でした。
GitLab に正式に対応していて、トークンの準備も要りません。
ただし受け持つ工程が違うので、何を自動化したいかで選ぶのがよいと思います。

| やりたいこと | おすすめ |
|---|---|
| タグは自分で打つ。バイナリのビルドと配布を自動化したい | GoReleaser |
| 同じことを Java のプロジェクトで行いたい。Maven Central などにも公開したい | JReleaser |
| バージョンの決定とリリース MR を自動化したい | releaser-pleaser |
| 同上。GitHub 側の release-please と設定をそろえたい。または `release-type` による各言語のファイル更新が必要 | release-please + アダプター |
| MR は不要で、マージしたらすぐにリリースしたい | semantic-release |
| リリース MR から成果物の配布まで、すべて自動化したい | リリース MR を作るツール + GoReleaser (Java なら JReleaser) |

リリース MR の用途で releaser-pleaser を先に挙げたのは、最初から GitLab に対応していて、自分でコードを保守しなくてよいからです。
ただし、ドキュメントを読む限り、次の条件があります。

- マージ方法を Fast-forward merge、Squash を必須にする必要がある
- トークンには Maintainer ロールが必要
- 標準で更新するのは CHANGELOG と、目印のコメントを付けた行。`package.json` には専用の更新機能がある。release-please ほど多くの言語には対応していない

## まとめ

- release-please は GitLab に未対応だが、`Scm` インターフェースのおかげで、小さなアダプターを書けば動かせる
- 無償版の self-hosted GitLab でも、プロジェクトアクセストークンを使えば必要な機能がそろう
- 内部のファイルに依存するので、バージョンは固定しておく
- 保守を避けたいなら、GitLab に対応した releaser-pleaser を先に検討する
- GoReleaser と JReleaser は成果物の配布を受け持つツール。GitLab では GoReleaser が最も手軽で、release-please とも組み合わせられる

差し替えが必要なのは API を呼ぶ部分だけなので、本体を fork するよりは保守の負担を抑えられます。

## 参考

- [googleapis/release-please](https://github.com/googleapis/release-please)
- [release-please: Manifest Driven](https://github.com/googleapis/release-please/blob/main/docs/manifest-releaser.md) (設定ファイルの説明)
- [GitLab: Project access tokens](https://docs.gitlab.com/user/project/settings/project_access_tokens/)
- [GitLab: Commits API](https://docs.gitlab.com/api/commits/)
- [releaser-pleaser: Getting started on GitLab](https://apricote.github.io/releaser-pleaser/tutorials/gitlab.html)
- [GoReleaser: GitLab](https://goreleaser.com/customization/publish/scm/gitlab/) / [GitLab CI](https://goreleaser.com/customization/ci/gitlab/)
- [JReleaser: GitLab](https://jreleaser.org/guide/latest/reference/release/gitlab.html) / [GitLab CI](https://jreleaser.org/guide/latest/continuous-integration/gitlab-ci.html)
