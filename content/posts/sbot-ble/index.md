---
title: "SwitchBot の一部デバイスは BLE で認証なしに操作できた"
date: 2026-12-19T12:00:00+09:00
description: |
  X のポストを見て驚いたので、SwitchBot デバイスを BLE で直接操作する sbot-ble というツールを Claude に作ってもらって試してみました。
  電球、プラグミニ、パスワード未設定の Bot は認証なしで操作できました。
tags: ["SwitchBot", "CANDYHOUSE", "Bluetooth", "BLE", "スマートホーム", "Claude Code", "Go"]
draft: false
image: cover.png
author: "@yteraoka"
categories:
  - Home IT
---

X でこのポストを見て驚きました。

{{< x user="hasegaw" id="2131946564121993525" >}}

SwitchBot のデバイスの一部は Bluetooth (BLE) 経由だと認証なしで操作できてしまうらしい。
本当なのか自分の家にあるデバイスで試してみたくなったので、Claude (Claude Code) にお願いして確認用のツールを作ってもらいました。

https://github.com/yteraoka/sbot-ble

## 以前作った SwitchBot API 用のツール

実は以前にも SwitchBot の API Key を使ってクラウド API 経由でデバイスを操作するツールを作っていました。

### sbot

[yteraoka/sbot](https://github.com/yteraoka/sbot) は SwitchBot API を叩くコマンドラインツールです。
SwitchBot アプリで取得したトークンとシークレットを環境変数 `SWITCHBOT_TOKEN`, `SWITCHBOT_CLIENT_SECRET` にセットして使います。
デバイスは ID だけでなくアプリで付けた名前でも指定できます。

```sh
sbot list                                             # 登録済みデバイスの一覧
sbot on "Bedroom Bot"                                 # ON にする
sbot bulb set brightness "My Bulb" 75                 # 電球の明るさ
sbot ac on "Bedroom AC" -t 25 --mode cool --fan-speed medium  # エアコン (赤外線リモコン)
sbot tv volume-up "Living Room TV"                    # テレビ (赤外線リモコン)
sbot scene run "Movie Time"                           # シーンの実行
```

ほかにも赤外線リモコンのカスタムボタンの実行 (`run-customize`) や Webhook の登録・更新・削除、シェル補完にも対応しています。

### sbottui

[yteraoka/sbottui](https://github.com/yteraoka/sbottui) は同じく SwitchBot API を使う TUI ツールです。
[Bubble Tea](https://github.com/charmbracelet/bubbletea) で作っていて、ターミナルでデバイスとシーンの一覧から選んで `Enter` で操作できます。
デバイスを選ぶと種類に応じた操作画面が開き、電球なら電源・明るさ・色温度、プラグミニなら電源、赤外線リモコンのエアコンなら温度・モード・風量といった具合にカーソルキーで値を変えて送信します。
シーンは選ぶだけで即実行です。

## sbot-ble とは

これらはどちらも API トークンとシークレットがないと何もできません。
今回の sbot-ble はこれらとは違い、SwitchBot のクラウド API やトークンは使わずに、近くにある SwitchBot デバイスに BLE で直接つないで操作するコマンドです。
Go で書かれていて、BLE ライブラリには [tinygo.org/x/bluetooth](https://github.com/tinygo-org/bluetooth) を使っています。
Windows, Linux (BlueZ, Raspberry Pi でも可), macOS で動きます。

対応しているデバイスは次のとおりです。

- スマート電球 (Color Bulb): `sbot-ble bulb`
- ボタンを押す Bot: `sbot-ble bot`
- プラグミニ: `sbot-ble plug`
- 温湿度計、CO2 センサー (Meter Pro CO2 など): `sbot-ble meter`
- 人感センサー: `sbot-ble motion`

プロトコルは SwitchBot 自身が [OpenWonderLabs/SwitchBotAPI-BLE](https://github.com/OpenWonderLabs/SwitchBotAPI-BLE) で公開しています。
公式ドキュメントに書かれていない部分 (色温度の値の表し方や Bot のパスワード付きコマンドの形式) は [pySwitchbot](https://github.com/sblibs/pySwitchbot) の実装に合わせてもらいました。

ちなみに Windows では tinygo の bluetooth ライブラリがアドバタイズの Service Data を返してくれず、デバイスの種類が判別できないという問題があったので、スキャン部分だけ WinRT の `BluetoothLEAdvertisementWatcher` を直接使うようにしてもらっています。
WSL2 からは Bluetooth アダプタが見えないので Windows 用のバイナリを使います。

## インストール

Homebrew や mise で入れられるようにしてあります。

```sh
brew install --cask yteraoka/cask/sbot-ble
```

```sh
mise use -g github:yteraoka/sbot-ble
```

[Releases](https://github.com/yteraoka/sbot-ble/releases) からバイナリをダウンロードしても OK です。

## 使ってみる

### 電球

`scan` で近くにある電球を探して、MAC アドレスを指定して操作します。

```sh
sbot-ble bulb scan                              # 近くの電球を一覧表示
sbot-ble bulb status all                        # 状態を取得
sbot-ble bulb on  AA:BB:CC:DD:EE:FF             # 点灯
sbot-ble bulb off all                           # 見つかった電球をすべて消灯
sbot-ble bulb brightness AA:BB:CC:DD:EE:FF 30   # 明るさ 30%
sbot-ble bulb color AA:BB:CC:DD:EE:FF 255 0 0   # 赤
sbot-ble bulb temp  AA:BB:CC:DD:EE:FF 3000 80   # 3000K・明るさ 80%
```

ペアリングも何もなしで、本当に点いたり消えたり色が変わったりしました。
`all` を指定すると電波の届く範囲にある電球すべてが対象になります。
つまり、壁の向こうやマンションの隣の部屋からでも電波が届けば同じことができてしまうということです。

### Bot

```sh
sbot-ble bot scan                       # 近くの Bot を一覧表示
sbot-ble bot status all                 # バッテリー・ファームウェア・モードを取得
sbot-ble bot press AA:BB:CC:DD:EE:FF    # 押す (押すモード)
sbot-ble bot on  AA:BB:CC:DD:EE:FF      # ON にする (スイッチモード)
sbot-ble bot off AA:BB:CC:DD:EE:FF      # OFF にする (スイッチモード)
```

Bot もパスワードを設定していなければ認証なしで押せました。

### プラグミニ

```sh
sbot-ble plug scan                      # 一覧表示 (ON/OFF・消費電力)
sbot-ble plug status all                # ON/OFF と消費電力を取得
sbot-ble plug on  AA:BB:CC:DD:EE:FF     # ON にする
sbot-ble plug off AA:BB:CC:DD:EE:FF     # OFF にする
sbot-ble plug toggle AA:BB:CC:DD:EE:FF  # ON/OFF を切り替える
```

プラグミニも認証なしで ON/OFF できてしまいました。消費電力も読めます。

我が家では Raspberry Pi がハングアップしたときに電源を入れ直せるように、Raspberry Pi の電源をプラグミニ経由にしています。
外出先からでもアプリで OFF → ON すれば再起動できて便利なのですが、これは裏を返すと、電波の届く範囲にいる人なら誰でも Raspberry Pi の電源を落とせるということです。
Raspberry Pi で何かを監視したり制御したりしている場合、それを止められてしまうことになるので危険ですね。
何をつないでいるか、勝手に OFF にされたら何が起きるかは考えておいた方が良さそうです。

### 温湿度計、CO2 センサー

```sh
sbot-ble meter scan                     # 測定値を一覧表示
sbot-ble meter status AA:BB:CC:DD:EE:FF # 1 台の測定値を表示
sbot-ble meter watch                    # 測定値が変わるたびに表示 (Ctrl+C で終了)
sbot-ble meter -json scan               # 1 台 1 行の JSON で出力
```

```text
AA:BB:CC:DD:EE:FF  rssi=-61  model="Meter Pro CO2"  temp=23.5°C humidity=45% co2=850ppm battery=90%
```

温湿度計と CO2 センサーは接続すらせず、デバイスが定期的に発信しているアドバタイズから値を読み取ります。
こちらは操作ではなく値が読めるだけですが、誰でも受信できる情報です。
CO2 濃度は人がいるかどうかで変わるので、外から在宅かどうかの推測に使えなくもないかもしれません。

### 人感センサー

```sh
sbot-ble motion scan                    # 状態を一覧表示
sbot-ble motion status AA:BB:CC:DD:EE:FF
sbot-ble motion watch                   # 動きの有無・明るさが変わるたびに表示 (Ctrl+C で終了)
sbot-ble motion -json watch             # JSON で出力
```

```text
AA:BB:CC:DD:EE:FF  rssi=-70  motion=yes last_motion=3s ago light=bright battery=90%
```

人感センサーも温湿度計と同様にアドバタイズから値を読み取ります。
動きを検知したかどうかや明るさが誰でも受信できるので、こちらは CO2 濃度よりもさらに直接的に在室状況がわかってしまいますね。

## Bot にはパスワードを設定できる

SwitchBot アプリで Bot にはパスワードを設定することができるようになっていました。
パスワードを設定すると、パスワードを知らないと操作できなくなります。

sbot-ble では `-password` オプションか環境変数 `SBOT_BLE_BOT_PASSWORD` でパスワードを指定します。

```sh
SBOT_BLE_BOT_PASSWORD=xxxx sbot-ble bot press AA:BB:CC:DD:EE:FF
```

ただし、このパスワードはコマンドに パスワードの CRC32 を付けて送るという仕組み (`0x57 0x1x` + CRC32) なので、暗号的な認証ではありません。
通信を盗聴されれば同じコマンドを再送することはできてしまいそうです。
それでも、近くを通りかかった人に適当に押される、というのは防げるので設定しておいた方が良いでしょう。

## スマートロックなどは操作できない

SwitchBot でもスマートロックなど鍵に関わるデバイスはこのように認証なしで操作することはできないようです。
さすがにそこは暗号化と鍵による認証が必要になっています。
認証なしで操作できるのは、操作されてもそこまで困らない (と判断された) 一部のデバイスということなのでしょう。

とはいえ、Bot は物理的にボタンを押すデバイスなので、何に取り付けているか次第では困ったことになります。
給湯器や電気ポット、PC の電源ボタンなどに付けている場合はパスワードを設定しておきましょう。

## CANDYHOUSE はどうか

スマートロックの SESAME などで知られる CANDYHOUSE のデバイスはどうでしょうか。
CANDYHOUSE のデバイスはスイッチを押すボット (SESAME Bot) も含めて、操作には秘密鍵が必要になっているようです。
デバイスを登録したときに得られる鍵を持っていないと操作できないため、SwitchBot の電球や Bot のように近くにいるだけで誰でも操作できるということはなさそうです。

## まとめ

- SwitchBot の電球、プラグミニ、パスワードを設定していない Bot は BLE で認証なしに操作できた
- プラグミニで Raspberry Pi などの電源を管理している場合は、誰かに勝手に電源を落とされる可能性がある
- 温湿度計、CO2 センサー、人感センサーの値は接続しなくても誰でも読める
- スマートロックなどは認証なしでは操作できない
- Bot にはアプリからパスワードを設定できるので設定しておくのが良い (ただし強固な認証ではない)
- CANDYHOUSE のデバイスは SESAME Bot も含めて操作に秘密鍵が必要

電波の届く範囲は思っているよりも広いので、使っているスマートホームデバイスがどんな仕組みで操作されているのかは一度確認しておくと良さそうです。

ツールのほうは Claude に頼んだら、仕様の調査から実装、Windows 対応のハマりどころの回避、GoReleaser でのリリース設定までほぼお任せでできてしまいました。こういう「ちょっと試してみたい」ことのハードルがすごく下がりましたね。
