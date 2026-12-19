---
title: "SwitchBot の一部デバイスは BLE で認証なしに操作できた"
date: 2026-12-19T12:00:00+09:00
description: |
  X のポストを見て驚いたので、SwitchBot デバイスを BLE で直接操作する sbot-ble というツールを Claude に作ってもらって試してみました。
  電球とパスワード未設定の Bot は認証なしで操作できました。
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

## sbot-ble とは

SwitchBot のクラウド API やトークンは使わずに、近くにある SwitchBot デバイスに BLE で直接つないで操作するコマンドです。
Go で書かれていて、BLE ライブラリには [tinygo.org/x/bluetooth](https://github.com/tinygo-org/bluetooth) を使っています。
Windows, Linux (BlueZ, Raspberry Pi でも可), macOS で動きます。

現在対応しているのは次の 2 種類です。

- スマート電球 (Color Bulb): `sbot-ble bulb`
- ボタンを押す Bot: `sbot-ble bot`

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

我が家ではスマートロックに CANDYHOUSE の SESAME を使っています ([SESAME 5 のモーターを DIY で交換しました](/2026/07/replace-sesame5-moter/))。
CANDYHOUSE のデバイスはスイッチを押すボット (SESAME Bot) も含めて、操作には秘密鍵が必要になっているようです。
デバイスを登録したときに得られる鍵を持っていないと操作できないため、SwitchBot の電球や Bot のように近くにいるだけで誰でも操作できるということはなさそうです。

## まとめ

- SwitchBot の電球と、パスワードを設定していない Bot は BLE で認証なしに操作できた
- スマートロックなどは認証なしでは操作できない
- Bot にはアプリからパスワードを設定できるので設定しておくのが良い (ただし強固な認証ではない)
- CANDYHOUSE のデバイスは SESAME Bot も含めて操作に秘密鍵が必要

電波の届く範囲は思っているよりも広いので、使っているスマートホームデバイスがどんな仕組みで操作されているのかは一度確認しておくと良さそうです。

ツールのほうは Claude に頼んだら、仕様の調査から実装、Windows 対応のハマりどころの回避、GoReleaser でのリリース設定までほぼお任せでできてしまいました。こういう「ちょっと試してみたい」ことのハードルがすごく下がりましたね。
