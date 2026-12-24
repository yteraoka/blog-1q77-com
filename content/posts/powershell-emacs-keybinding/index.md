---
title: "PowerShell のキーバインドを Bash (Emacs) 風にする"
date: 2026-12-19T20:00:00+09:00
draft: false
tags: ['Windows', 'PowerShell']
image: cover.png
author: "@yteraoka"
categories:
  - Windows
description: |
  PSReadLine の EditMode を Emacs にして PowerShell でも Ctrl-A や Ctrl-E, Ctrl-R を使えるようにする
---

この記事は [3-shake Advent Calendar 2026](https://qiita.com/advent-calendar/2026/3-shake) シリーズ 3 の 20 日目の記事です。

普段は mac や Linux の Bash / Zsh を使っていて、たまに Windows の PowerShell を触ると
`Ctrl-A` で行頭に行けない、`Ctrl-K` で行末まで消せない、`Ctrl-W` で単語を消せない、と指が混乱します。

PowerShell の行編集は [PSReadLine](https://learn.microsoft.com/ja-jp/powershell/module/psreadline/) というモジュールが担っていて、
これには **Emacs モード** が用意されています。設定 1 行で Bash (readline) とほぼ同じ操作感になるのでその手順をメモ。

## 結論

`$PROFILE` に次の 1 行を書くだけです。

```powershell
Set-PSReadLineOption -EditMode Emacs
```

以下、少し詳しく。

## PSReadLine のバージョン確認

PSReadLine は Windows PowerShell 5.1 にも PowerShell 7 にも標準で入っています。
ただし Windows PowerShell 5.1 に同梱されているのは 2.0.0 と古いので、後述の予測入力 (Prediction) などを使いたい場合は更新しておくと良いです。

```powershell
Get-Module PSReadLine
```

```text
ModuleType Version    PreRelease Name                                ExportedCommands
---------- -------    ---------- ----                                ----------------
Script     2.3.6                 PSReadLine                          {Get-PSReadLineKeyHandler, ...
```

更新する場合は次のようにします。(Windows PowerShell 5.1 では PowerShellGet が古くて失敗することがあるので、その場合は先に `Install-Module PowerShellGet -Force -Scope CurrentUser` を実行して PowerShell を再起動します)

```powershell
Install-Module PSReadLine -Force -Scope CurrentUser
```

## まずはその場で試す

設定ファイルに書く前に、現在のセッションで実行して試せます。

```powershell
Set-PSReadLineOption -EditMode Emacs
```

これで `Ctrl-A` / `Ctrl-E` などが Bash と同じように動くようになります。
デフォルトは `Windows` モードで、他に `Vi` モードもあります。

## プロファイルに書いて永続化する

PowerShell の起動時に読み込まれるスクリプトが `$PROFILE` です。パスは次で確認できます。

```powershell
$PROFILE
```

```text
C:\Users\<user>\Documents\PowerShell\Microsoft.PowerShell_profile.ps1
```

Windows PowerShell 5.1 と PowerShell 7 ではパスが異なり (`Documents\WindowsPowerShell` と `Documents\PowerShell`)、
OneDrive でドキュメントフォルダをバックアップしている場合は `OneDrive\Documents\...` になったりもします。
両方使う場合はそれぞれに書く必要があるので注意。

また、`$PROFILE` はホストごと (コンソール、VS Code など) に別ファイルですが、
`$PROFILE.CurrentUserAllHosts` (`profile.ps1`) に書けばすべてのホストで読み込まれます。

ファイルがまだ無ければ作成して開きます。

```powershell
if (!(Test-Path $PROFILE)) { New-Item -Path $PROFILE -ItemType File -Force }
notepad $PROFILE
```

`Set-PSReadLineOption -EditMode Emacs` を書いて保存し、PowerShell を開き直せば反映されています。

### 実行ポリシー

Windows クライアントのデフォルトの実行ポリシーは `Restricted` なので、
そのままだと次のようなエラーでプロファイルが読み込まれません。

```text
このシステムではスクリプトの実行が無効になっているため、ファイル C:\Users\...\Microsoft.PowerShell_profile.ps1 を読み込むことができません。
```

その場合は現在のユーザーに対して `RemoteSigned` にします。

```powershell
Set-ExecutionPolicy -Scope CurrentUser RemoteSigned
```

## Emacs モードで使える主なキー

よく使うものを抜粋します。Bash を使っている人には馴染みのあるものばかりです。

| キー | 関数 | 動作 |
|---|---|---|
| `Ctrl-A` | BeginningOfLine | 行頭へ移動 |
| `Ctrl-E` | EndOfLine | 行末へ移動 |
| `Ctrl-F` / `Ctrl-B` | ForwardChar / BackwardChar | 1 文字進む / 戻る |
| `Alt-F` / `Alt-B` | ForwardWord / BackwardWord | 1 単語進む / 戻る |
| `Ctrl-D` | DeleteCharOrExit | カーソル位置の文字を削除 (空行なら exit) |
| `Ctrl-H` | BackwardDeleteChar | 直前の文字を削除 |
| `Ctrl-K` | KillLine | カーソルから行末まで削除 |
| `Ctrl-U` | BackwardKillLine | 行頭からカーソルまで削除 |
| `Ctrl-W` | UnixWordRubout | 直前の単語を削除 |
| `Alt-D` | KillWord | 次の単語を削除 |
| `Ctrl-Y` | Yank | 削除したテキストを貼り付け |
| `Alt-Y` | YankPop | Yank の内容を kill ring の前のものに切り替え |
| `Ctrl-P` / `Ctrl-N` | PreviousHistory / NextHistory | 履歴を戻る / 進む |
| `Ctrl-R` / `Ctrl-S` | ReverseSearchHistory / ForwardSearchHistory | 履歴のインクリメンタル検索 |
| `Alt-.` | YankLastArg | 直前のコマンドの最後の引数を挿入 |
| `Ctrl-L` | ClearScreen | 画面クリア |
| `Ctrl-_` | Undo | 元に戻す |
| `Ctrl-T` | SwapCharacters | 前後の文字を入れ替え |
| `Tab` | Complete | Bash 風の補完 (候補が複数あれば一覧表示) |
| `Ctrl-Space` | MenuComplete | メニュー形式で補完候補を選択 |

現在のキー割り当ては `Get-PSReadLineKeyHandler` で一覧表示できます。

```powershell
Get-PSReadLineKeyHandler
```

特定のキーに何が割り当てられているかを調べることもできます。

```powershell
Get-PSReadLineKeyHandler -Chord Ctrl+w
```

また、`Alt-?` を押してからキーを押すと、そのキーに割り当てられた関数を表示してくれます (WhatIsKey)。

## お好みで追加の設定

`EditMode` 以外にもいくつか設定しておくと快適になります。私の `$PROFILE` は次のようにしています。

```powershell
# Bash (Emacs) 風のキーバインド
Set-PSReadLineOption -EditMode Emacs

# Emacs モードだと削除できないときなどにビープ音が鳴るのを止める
Set-PSReadLineOption -BellStyle None

# 履歴の重複を保存しない
Set-PSReadLineOption -HistoryNoDuplicates

# 上下キーで入力済みの文字列から始まる履歴だけを辿る (zsh の history-beginning-search 的なもの)
Set-PSReadLineKeyHandler -Key UpArrow -Function HistorySearchBackward
Set-PSReadLineKeyHandler -Key DownArrow -Function HistorySearchForward

# 履歴からの予測入力 (PSReadLine 2.1.0 以降)
if ((Get-Module PSReadLine).Version -ge [version]'2.1.0') {
    Set-PSReadLineOption -PredictionSource History
}
```

### Tab 補完の挙動

Emacs モードの `Tab` は Bash と同じく「共通部分まで補完して、候補が複数あれば一覧を表示」という動作です。
Windows モードのように `Tab` を押すたびに候補が切り替わる方が好みであれば次のようにします。

```powershell
Set-PSReadLineKeyHandler -Key Tab -Function MenuComplete
```

### 予測入力 (Prediction)

`PredictionSource` を `History` にすると、fish や zsh-autosuggestions のように履歴から候補がグレーで表示されます。
行末で `Ctrl-F` (ForwardChar) または `→` を押すと候補を確定できます。

`Set-PSReadLineOption -PredictionViewStyle ListView` (2.2.0 以降) にすると候補がリストで表示されます。
`F2` で InlineView と ListView を切り替えることもできます。

### Bash とキー割り当てを揃えたい場合

Emacs モードでも Bash と違うキーや、割り当てられていないキーは `Set-PSReadLineKeyHandler` で自由に変更できます。
割り当てられる関数の一覧は `Get-PSReadLineKeyHandler -Bound -Unbound` で確認できます。

```powershell
# 例: Ctrl-D を exit しない単なる削除にする
Set-PSReadLineKeyHandler -Chord Ctrl+d -Function DeleteChar
```

## ターミナル側とキーが衝突する場合

PSReadLine の設定をしても、手前のターミナルアプリがキーを横取りしていると効きません。

### Windows Terminal

Windows Terminal はデフォルトで `Ctrl-C` (選択中のみコピー)、`Ctrl-V` (貼り付け) などを使っていますが、
Emacs モードのキーと衝突するものは少なく、基本的にはそのまま使えます。
もし何かが効かない場合は「設定」→「操作」(Actions) で該当キーの割り当てを削除するか、`settings.json` で `unbound` にします。

```json
{
    "actions": [
        { "command": "unbound", "keys": "ctrl+shift+w" }
    ]
}
```

### VS Code の統合ターミナル

VS Code では `Ctrl-K` (コードの chord)、`Ctrl-P` (Quick Open)、`Ctrl-E`、`Ctrl-B` (サイドバー) など多くのキーが VS Code 側に取られてしまいます。
`settings.json` で次のように設定すると、ターミナルにフォーカスがある時はキーがシェルに送られるようになります。

```json
{
    "terminal.integrated.sendKeybindingsToShell": true
}
```

すべてではなく一部だけで良い場合は `terminal.integrated.commandsToSkipShell` で `-` を付けてコマンドを指定して除外する方法もあります。

なお、VS Code の PowerShell 拡張の「PowerShell Extension」ターミナルは `$PROFILE` ではなく
`Microsoft.VSCode_profile.ps1` を読むので、前述の `$PROFILE.CurrentUserAllHosts` に書いておくのが楽です。

## まとめ

- PowerShell の行編集は PSReadLine が担っている
- `Set-PSReadLineOption -EditMode Emacs` で Bash (readline) 風のキーバインドになる
- `$PROFILE` に書いて永続化する (実行ポリシーにも注意)
- ターミナル側 (特に VS Code) がキーを奪っている場合はそちらの設定も必要

これで Windows でも指が迷子にならずに済みます。

## 参考

- [about_PSReadLine](https://learn.microsoft.com/ja-jp/powershell/module/psreadline/about/about_psreadline)
- [Set-PSReadLineOption](https://learn.microsoft.com/ja-jp/powershell/module/psreadline/set-psreadlineoption)
- [PSReadLine の主要な機能 (キー割り当て一覧)](https://learn.microsoft.com/ja-jp/powershell/module/psreadline/about/about_psreadline_functions)
- [about_Profiles](https://learn.microsoft.com/ja-jp/powershell/module/microsoft.powershell.core/about/about_profiles)
