---
title: "DPoP は何を守るのか"
date: 2026-12-20T12:00:00+09:00
draft: false
tags: ["OAuth", "DPoP", "セキュリティ", "GitHub", "AWS", "Azure"]
image: cover.png
author: "@yteraoka"
categories:
  - IT
description: |
  GitHub に gh CLI への DPoP 導入を求める X のポストを見かけたので、OAuth 2.0 の DPoP (RFC 9449) が何を守り、何を守らないのかを整理した。
  AWS CLI、Azure CLI、gh CLI が実際に何を守っているのかも、それぞれのソースコードを読んで確認した。
  2026 年 12 月に gh CLI で既定になった期限付きトークンとの違いも整理した。
---

X でこんなポストを見かけました。

{{< x user="ryansdwilson" id="2134361057988653508" >}}

要約すると次のような内容です。

- GitHub は重要なインフラなのだから、gh CLI に DPoP とハードウェアに紐づいたトークンを導入する責任がある
- 盗まれた GitHub トークンが 1Password や Redis への攻撃に使われた
- AWS CLI は DPoP と PKCE を、Azure CLI はデバイスに紐づくブローカーを使っている
- 技術系のリーダーは GitHub にこれを急いで対応するよう一緒に求めてほしい

「DPoP を入れればトークンが盗まれても安全」と受け取られがちですが、実際には守れるものと守れないものがあります。
この記事では、DPoP (RFC 9449) が **何を守り、何を守らないのか** を仕組みから整理します。
そのうえで、AWS CLI、Azure CLI、gh CLI のソースコードを読み、それぞれが実際に何を守っているのかを確認しました。

先に結論を書いておきます。

- DPoP が守るのは、**漏れたトークンを別の場所で使われること**
- DPoP が守らないのは、**秘密鍵そのものを盗まれること** と **攻撃者がクライアントのマシン上で動いている間の悪用**
- どこまで守れるかは **秘密鍵をどこに保存するか** で決まる。ポストが DPoP と並べて「ハードウェアに紐づいたトークン」を求めているのはこのため

## 守りたいもの: Bearer トークンの弱点

OAuth 2.0 のアクセストークンは、ほとんどが **Bearer トークン** (RFC 6750) です。

```http
GET /user HTTP/1.1
Host: api.github.com
Authorization: Bearer gho_xxxxxxxxxxxxxxxxxxxx
```

Bearer は「持参人」という意味です。
このトークンを持っている人なら **誰でも** 使えます。
リソースサーバーが確認するのはトークンが有効かどうかだけで、送ってきたのが正規のクライアントかどうかは確認しません。

そのため、トークンがどこかから漏れると、そのまま第三者に悪用されます。
漏れる経路には次のようなものがあります。

- 開発者のマシンに入り込んだマルウェア (悪意のある npm パッケージなど) が、設定ファイルやキーチェーンから読み出す
- CI のログ、エラーメッセージ、クラッシュダンプに出力されてしまう
- 誤って Git リポジトリにコミットしてしまう
- プロキシや中継サーバーで記録される

ネットワーク経路は TLS で守られています。
問題は、TLS の終端より手前、つまりクライアントや周辺のシステムでトークンが盗まれるケースです。

この問題への答えが **Sender-Constrained Token** (送信者に紐づいたトークン) という考え方です。
トークンを特定の鍵に紐づけ、その鍵を持っていることを証明できた場合だけトークンを使えるようにします。
こうすれば、**トークンが漏れても、鍵が漏れていなければ使われない** という状態を作れます。

OAuth にはこれを実現する方式として、次の 2 つが標準化されています。

- [RFC 8705](https://www.rfc-editor.org/rfc/rfc8705): OAuth 2.0 Mutual-TLS (mTLS)。クライアント証明書にトークンを紐づける
- [RFC 9449](https://www.rfc-editor.org/rfc/rfc9449): OAuth 2.0 Demonstrating Proof of Possession (**DPoP**)。アプリケーション層 (HTTP ヘッダー) で鍵の所持を証明する

## DPoP はどうやって守るのか

DPoP は 2023 年 9 月に RFC 9449 として公開されました。
考え方はシンプルです。

1. クライアントは自分で公開鍵と秘密鍵のペアを作る (クライアント証明書のような事前登録は不要)
2. リクエストごとに、秘密鍵で署名した短い JWT (**DPoP proof**) を作り、`DPoP` ヘッダーに入れて送る
3. 認可サーバーは、proof に含まれる公開鍵の指紋 (thumbprint) をトークンに埋め込んで発行する
4. リソースサーバーは、トークンに埋め込まれた指紋と、リクエストに付いた proof の公開鍵が一致し、署名も正しいことを確認する

mTLS と違って TLS 層の設定は必要ありません。
HTTP ヘッダーを付けるだけなので、ブラウザの SPA、モバイルアプリ、CLI のような **パブリッククライアント** でも導入しやすいのが特徴です。

ここからは仕組みの各部分が **何を守っているのか** に注目して見ていきます。

### proof JWT: 1 回のリクエストにしか使えない証明

DPoP proof は普通の JWS (JWT) です。
RFC 9449 の例を少し整形したものを示します。

ヘッダー:

```json
{
  "typ": "dpop+jwt",
  "alg": "ES256",
  "jwk": {
    "kty": "EC",
    "crv": "P-256",
    "x": "l8tFrhx-34tV3hRICRDY9zCkDlpBhF42UQUfWVAWBFs",
    "y": "9VE4jf_Ok_o64zbTTlcuNJajHmt6v9TDVrU0CdvGRDA"
  }
}
```

ペイロード:

```json
{
  "jti": "-BwC3ESc6acc2lTc",
  "htm": "POST",
  "htu": "https://server.example.com/token",
  "iat": 1562262616
}
```

それぞれのフィールドが守っているものを表にまとめます。

| フィールド | 意味 | 守っているもの |
|---|---|---|
| `typ` | 固定値 `dpop+jwt` | ほかの用途の JWT を proof として流用されること |
| `alg` | 署名アルゴリズム。非対称鍵のアルゴリズムに限る (`none` や `HS256` は不可) | 公開鍵だけで署名を偽造されること |
| `jwk` | 検証に使う **公開鍵**。秘密鍵の成分は含めない | (トークンとの紐づけに使う) |
| `jti` | proof ごとの一意な ID | 同じ proof の再送 (リプレイ) |
| `htm` | この proof を使う HTTP メソッド | proof を別のメソッドで使われること |
| `htu` | この proof を使う URL (クエリとフラグメントは除く) | proof を別のエンドポイントで使われること |
| `iat` | proof を作った時刻 | 古い proof を使われること |
| `ath` | アクセストークンの SHA-256 ハッシュ。リソースサーバーに送るときに必須 | proof を別のアクセストークンと組み合わせて使われること |
| `nonce` | サーバーが `DPoP-Nonce` ヘッダーで渡した値 | 未来の時刻で作り置きされた proof を使われること (後述) |

proof は **リクエストのたびに新しく作ります**。
そのため、通信の途中やログから proof が 1 つ漏れても、攻撃者がそれを使える余地はほとんどありません。

### トークンの発行: トークンを鍵に紐づける

トークンエンドポイントへのリクエストに `DPoP` ヘッダーで proof を付けます。

```http
POST /token HTTP/1.1
Host: server.example.com
Content-Type: application/x-www-form-urlencoded
DPoP: eyJ0eXAiOiJkcG9wK2p3dCIsImFsZyI6IkVTMjU2IiwiandrIjp7Imt0eSI6Ik...

grant_type=authorization_code
&client_id=s6BhdRkqt3
&code=SplxlOBeZQQYbYS6WxSbIA
&redirect_uri=https%3A%2F%2Fclient.example.com%2Fcb
&code_verifier=bEaL42izcC-o-xBk0K2vuJ6U-y1p9r_wW2dFWIWgjz-
```

認可サーバーは proof を検証し、`token_type` が `DPoP` のトークンを返します。

```json
{
  "access_token": "Kz~8mXK1EalYznwH-LC-1fBAo.4Ljp~zsPE_NeO.gxU",
  "token_type": "DPoP",
  "expires_in": 2677,
  "refresh_token": "Q..Zkm29lexi8VnWg2zPW1x-tgGad0Ibc3s3EwM_Ni4-g"
}
```

アクセストークンが JWT の場合は、`cnf` (confirmation) クレームの `jkt` に公開鍵の JWK Thumbprint ([RFC 7638](https://www.rfc-editor.org/rfc/rfc7638)) が入ります。

```json
{
  "sub": "someone@example.com",
  "iss": "https://server.example.com",
  "exp": 1562266216,
  "cnf": {
    "jkt": "0ZcOCORZNYy-DWpqq30jZyJGHTN0d2HglBV3uiguA4I"
  }
}
```

アクセストークンが JWT ではない (opaque な) 場合は、Token Introspection ([RFC 7662](https://www.rfc-editor.org/rfc/rfc7662)) のレスポンスに同じ `cnf.jkt` が入ります。

この時点で、アクセストークンは「この鍵を持っているクライアント専用」になります。

### リソースへのアクセス: 漏れたアクセストークンを使わせない

`Authorization` ヘッダーのスキームは `Bearer` ではなく **`DPoP`** になります。
さらに、アクセストークンのハッシュ (`ath`) を含めた新しい proof を `DPoP` ヘッダーに付けます。

```http
GET /protectedresource HTTP/1.1
Host: resource.example.org
Authorization: DPoP Kz~8mXK1EalYznwH-LC-1fBAo.4Ljp~zsPE_NeO.gxU
DPoP: eyJ0eXAiOiJkcG9wK2p3dCIsImFsZyI6IkVTMjU2IiwiandrIjp7Imt0eSI6Ik...
```

この proof のペイロードは次のようになります。

```json
{
  "jti": "e1j3V_bKic8-LAEB",
  "htm": "GET",
  "htu": "https://resource.example.org/protectedresource",
  "iat": 1562262618,
  "ath": "fUHyO2r2Z3DZ53EsNrWBb0xWXoaNy59IiKCAqksmQEo"
}
```

リソースサーバーは、トークンの `cnf.jkt` と proof の `jwk` の thumbprint が一致することを確認します。
攻撃者がアクセストークンだけを盗んでも、秘密鍵がなければこの proof を作れないので、トークンを使えません。
**これが DPoP が守るものの中心です。**

### リフレッシュ: 長く使えるトークンも守る

パブリッククライアントの場合、**リフレッシュトークンも同じ鍵に紐づきます**。
リフレッシュのリクエストにも、同じ鍵で署名した proof が必要です。

CLI のように長期間使うクライアントでは、アクセストークンよりもリフレッシュトークンを盗まれるほうが被害は大きくなります。
リフレッシュトークンがあれば、新しいアクセストークンを何度でも手に入れられるからです。
DPoP はこのリフレッシュトークンも守れます。

コンフィデンシャルクライアントの場合は、クライアント認証 (client secret など) がすでにリフレッシュトークンを守っています。
そのため、リフレッシュトークンを DPoP の鍵に紐づけるかどうかは認可サーバーが決められます。

### `dpop_jkt`: 横取りされた認可コードを使わせない

Authorization Code Flow では、認可リクエストに `dpop_jkt` パラメータを付けられます。
値は使う予定の公開鍵の thumbprint です。

```
GET /authorize?response_type=code
    &client_id=s6BhdRkqt3
    &redirect_uri=https%3A%2F%2Fclient.example.com%2Fcb
    &code_challenge=E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM
    &code_challenge_method=S256
    &dpop_jkt=NzbLsXh8uDCcd-6MNwXF4W_7noWXFZAfHkxZsRGC9Xs
```

認可サーバーは、発行した認可コードをこの thumbprint に紐づけます。
トークンリクエストの proof が別の鍵で署名されていたら、そのコードは引き換えられません。
認可コードの横取りは PKCE でも防げますが、`dpop_jkt` を使うと、コードを受け取ったクライアントと鍵を持つクライアントが同じであることまで確認できます。

### nonce: 作り置きされた proof を使わせない

proof の `iat` はクライアントが自分で決める値です。
そのため、攻撃者が一時的にクライアントの中でコードを実行できると、**未来の時刻の proof をまとめて作っておき**、あとで使うことができます。

これを防ぐために、サーバーは nonce を渡せます。
認可サーバーは `400 Bad Request` で `use_dpop_nonce` エラーを返し、`DPoP-Nonce` ヘッダーで nonce を渡します。

```http
HTTP/1.1 400 Bad Request
Content-Type: application/json
DPoP-Nonce: eyJ7S_zG.eyJH0-Z.HX4w-7v

{
  "error": "use_dpop_nonce",
  "error_description": "Authorization server requires nonce in DPoP proof"
}
```

リソースサーバーの場合は `401` と `WWW-Authenticate` ヘッダーで同じことを伝えます。

```http
HTTP/1.1 401 Unauthorized
WWW-Authenticate: DPoP error="use_dpop_nonce", error_description="Resource server requires nonce in DPoP proof"
DPoP-Nonce: eyJ7S_zG.eyJH0-Z.HX4w-7v
```

クライアントは受け取った nonce を `nonce` クレームに入れて proof を作り直し、リクエストを再送します。
サーバーは nonce を定期的に変えられるので、作り置きされた proof は使えなくなります。
新しい nonce は、エラーのときだけでなく、成功したレスポンスの `DPoP-Nonce` ヘッダーで渡すこともできます。
クライアントは次のリクエストでその nonce を使えば、エラーと再送の往復を省けます。
認可サーバーとリソースサーバーの nonce はそれぞれ独立していて、別々に管理されます。
つまり nonce は、**攻撃者がマシンから追い出されたあと** の悪用を防ぐ仕組みです。

### メタデータ: DPoP なしへのダウングレードを防ぐ

クライアントのメタデータで `dpop_bound_access_tokens: true` を指定すると、そのクライアントは常に DPoP を使う必要があります。
DPoP なしのトークンリクエストは拒否されるので、攻撃者が DPoP を付けずにトークンを取得する (ダウングレードする) ことを防げます。
認可サーバーのメタデータ ([RFC 8414](https://www.rfc-editor.org/rfc/rfc8414)) の `dpop_signing_alg_values_supported` には、サーバーが対応している署名アルゴリズムが入ります。

### 全体の流れ

ここまでの流れをまとめると、次のようなシーケンスになります。
サーバーが nonce を要求する場合のやり取りはオレンジで示しています。
最初のリクエストで nonce を要求されて再送し、成功したレスポンスで次回用の nonce を受け取る流れです。

{{< figure src="dpop-sequence.svg" alt="DPoP のシーケンス: Client は鍵ペアを生成し、PKCE と dpop_jkt を付けて認可リクエストを送る。POST /token に DPoP proof を付けると、nonce を要求する Authorization Server は 400 use_dpop_nonce と DPoP-Nonce ヘッダーを返す。Client は nonce を含めた proof で再送し、Authorization Server は proof と nonce を検証して jkt を記録し、cnf.jkt 付きのアクセストークン、jkt に紐づくリフレッシュトークン、次回用の DPoP-Nonce を返す。Resource Server へのアクセスでも、401 と WWW-Authenticate: DPoP error=use_dpop_nonce と DPoP-Nonce で nonce を要求され、ath と nonce を含む proof で再送すると、proof と nonce を検証し cnf.jkt と照合して 200 OK を返す。リフレッシュ時は同じ鍵で、前回受け取った nonce を含めた proof を付け、新しいアクセストークンと次回用の nonce を受け取る。" >}}

サーバーが proof を受け取ったときに確認すべき内容は、RFC 9449 の Section 4.3 で決められています。
署名、`typ`、`alg`、`htm`、`htu`、`iat`、`nonce`、`ath`、`cnf.jkt` との一致を確認し、さらに `jti` を一定時間覚えておいてリプレイを拒否します。
どれか 1 つでも確認を省くと、上の表の「守っているもの」が守れなくなります。

## 試す: 盗んだトークンだけでは使えない

「アクセストークンだけを盗んでも使えない」ことを確かめるため、標準ライブラリだけで proof を作って検証する Go のコードを書きました。
検証は署名と thumbprint の照合だけの最小限のものです。

```go
package main

import (
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/json"
	"fmt"
	"math/big"
	"strings"
	"time"
)

var b64 = base64.RawURLEncoding

// 公開鍵を JWK (RFC 7517) 形式の map にする
func publicJWK(pub *ecdsa.PublicKey) map[string]string {
	return map[string]string{
		"kty": "EC",
		"crv": "P-256",
		"x":   b64.EncodeToString(pub.X.FillBytes(make([]byte, 32))),
		"y":   b64.EncodeToString(pub.Y.FillBytes(make([]byte, 32))),
	}
}

// RFC 7638 JWK Thumbprint: 必須メンバーだけを辞書順に並べた JSON の SHA-256
func thumbprint(jwk map[string]string) string {
	s := fmt.Sprintf(`{"crv":"%s","kty":"%s","x":"%s","y":"%s"}`,
		jwk["crv"], jwk["kty"], jwk["x"], jwk["y"])
	sum := sha256.Sum256([]byte(s))
	return b64.EncodeToString(sum[:])
}

// DPoP proof JWT を作る。accessToken が空でなければ ath を入れる
func makeProof(key *ecdsa.PrivateKey, htm, htu, accessToken, nonce string) string {
	header := map[string]any{
		"typ": "dpop+jwt",
		"alg": "ES256",
		"jwk": publicJWK(&key.PublicKey),
	}
	jti := make([]byte, 16)
	rand.Read(jti)
	claims := map[string]any{
		"jti": b64.EncodeToString(jti),
		"htm": htm,
		"htu": htu,
		"iat": time.Now().Unix(),
	}
	if accessToken != "" {
		sum := sha256.Sum256([]byte(accessToken))
		claims["ath"] = b64.EncodeToString(sum[:])
	}
	if nonce != "" {
		claims["nonce"] = nonce
	}
	h, _ := json.Marshal(header)
	c, _ := json.Marshal(claims)
	signingInput := b64.EncodeToString(h) + "." + b64.EncodeToString(c)

	digest := sha256.Sum256([]byte(signingInput))
	r, s, _ := ecdsa.Sign(rand.Reader, key, digest[:])
	// JWS の ES256 署名は ASN.1 DER ではなく r || s (各 32 byte) の連結
	sig := append(r.FillBytes(make([]byte, 32)), s.FillBytes(make([]byte, 32))...)
	return signingInput + "." + b64.EncodeToString(sig)
}

// サーバー側の最低限の検証 (署名と jwk の整合性、jkt の一致のみ)
func verify(proof, expectedJkt string) error {
	parts := strings.Split(proof, ".")
	if len(parts) != 3 {
		return fmt.Errorf("malformed JWT")
	}

	hb, _ := b64.DecodeString(parts[0])
	var header struct {
		Typ string            `json:"typ"`
		Alg string            `json:"alg"`
		JWK map[string]string `json:"jwk"`
	}
	if err := json.Unmarshal(hb, &header); err != nil {
		return err
	}
	if header.Typ != "dpop+jwt" || header.Alg != "ES256" {
		return fmt.Errorf("unexpected typ/alg")
	}
	xb, _ := b64.DecodeString(header.JWK["x"])
	yb, _ := b64.DecodeString(header.JWK["y"])
	pub := &ecdsa.PublicKey{Curve: elliptic.P256(),
		X: new(big.Int).SetBytes(xb), Y: new(big.Int).SetBytes(yb)}

	sig, _ := b64.DecodeString(parts[2])
	digest := sha256.Sum256([]byte(parts[0] + "." + parts[1]))
	if !ecdsa.Verify(pub, digest[:],
		new(big.Int).SetBytes(sig[:32]), new(big.Int).SetBytes(sig[32:])) {
		return fmt.Errorf("invalid signature")
	}
	if expectedJkt != "" && thumbprint(header.JWK) != expectedJkt {
		return fmt.Errorf("key does not match cnf.jkt")
	}
	return nil
}

func decodePart(p string) string {
	b, _ := b64.DecodeString(p)
	var v any
	json.Unmarshal(b, &v)
	out, _ := json.MarshalIndent(v, "", "  ")
	return string(out)
}

func main() {
	key, _ := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	jkt := thumbprint(publicJWK(&key.PublicKey))
	fmt.Println("jkt:", jkt)

	accessToken := "Kz~8mXK1EalYznwH-LC-1fBAo.4Ljp~zsPE_NeO.gxU"
	proof := makeProof(key, "GET", "https://resource.example.org/protectedresource", accessToken, "")
	fmt.Println("proof:", proof)

	parts := strings.Split(proof, ".")
	fmt.Println("header:", decodePart(parts[0]))
	fmt.Println("payload:", decodePart(parts[1]))

	fmt.Println("verify (正しい鍵):", verify(proof, jkt))

	other, _ := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	stolen := makeProof(other, "GET", "https://resource.example.org/protectedresource", accessToken, "")
	fmt.Println("verify (攻撃者の鍵):", verify(stolen, jkt))
}
```

実行結果です。

```console
$ go run main.go
jkt: E8TYxtvYL0RPwJuRbN0zGKVpAaDVymTjeyg3WApDJdc
proof: eyJhbGciOiJFUzI1NiIsImp3ayI6eyJjcnYiOiJQLTI1NiIsImt0eSI6IkVDIiwieCI6IjZBZXllMTE1VGpvbWliRkZKT0JCVFFGY0pPVW5iU1ZJZWNHWnk3R3ZZUEEiLCJ5IjoiaWZBc2Zwa0R5ZFhCWERjcV9SamN4S0RjTDhzMVBKT3hMMnM4NUlUeFRpYyJ9LCJ0eXAiOiJkcG9wK2p3dCJ9.eyJhdGgiOiJmVUh5TzJyMlozRFo1M0VzTnJXQmIweFdYb2FOeTU5SWlLQ0Fxa3NtUUVvIiwiaHRtIjoiR0VUIiwiaHR1IjoiaHR0cHM6Ly9yZXNvdXJjZS5leGFtcGxlLm9yZy9wcm90ZWN0ZWRyZXNvdXJjZSIsImlhdCI6MTc5NzczNjMyMiwianRpIjoiMmtxSmx2UHY5amI0YmtLMmMzc3YxZyJ9.O0P5ROSyM4hJDyuxpX3V-YfwfEton4Id9Xgoe0nisidny86UwsYj6QFC2R7eSrmeUypLUNQFiX3r9nrxDW39jA
header: {
  "alg": "ES256",
  "jwk": {
    "crv": "P-256",
    "kty": "EC",
    "x": "6Aeye115TjomibFFJOBBTQFcJOUnbSVIecGZy7GvYPA",
    "y": "ifAsfpkDydXBXDcq_RjcxKDcL8s1PJOxL2s85ITxTic"
  },
  "typ": "dpop+jwt"
}
payload: {
  "ath": "fUHyO2r2Z3DZ53EsNrWBb0xWXoaNy59IiKCAqksmQEo",
  "htm": "GET",
  "htu": "https://resource.example.org/protectedresource",
  "iat": 1797736322,
  "jti": "2kqJlvPv9jb4bkK2c3sv1g"
}
verify (正しい鍵): <nil>
verify (攻撃者の鍵): key does not match cnf.jkt
```

RFC 9449 の例と同じアクセストークンを使ったので、`ath` の値は RFC に載っている値 (`fUHyO2r2...`) と一致しました。
攻撃者が同じアクセストークンを持っていても、自分の鍵で作った proof は `cnf.jkt` と一致しないので拒否されます。

実際に使うときは、自分で実装せずに検証済みのライブラリを使いましょう。
JWT の検証では、アルゴリズムの取り違えなど細かい落とし穴が多いためです。

## DPoP が守るもの、守らないもの

ここまでの内容を、攻撃のシナリオ別に整理します。
DPoP の効果は秘密鍵の保存場所で大きく変わるので、「鍵をファイルに保存する場合」と「鍵をハードウェアで作る場合」に分けています。

| シナリオ | Bearer | DPoP (鍵をファイルに保存) | DPoP (鍵をハードウェアで作る) |
|---|---|---|---|
| アクセストークンがログやリポジトリに漏れる | 悪用される | **守れる** | **守れる** |
| リフレッシュトークンが漏れる | 悪用される | **守れる** (パブリッククライアント) | **守れる** |
| proof が漏れる | (該当なし) | **守れる** | **守れる** |
| 認可コードを横取りされる | PKCE で守る | PKCE + `dpop_jkt` で守る | PKCE + `dpop_jkt` で守る |
| トークンのキャッシュファイルを丸ごと盗まれる | 悪用される | 悪用される (鍵も一緒に盗まれる) | **守れる** (鍵は持ち出せない) |
| マルウェアがマシン上で動いている間 | 悪用される | 悪用される | 悪用される (その間は proof を作れる) |
| マルウェアを駆除したあと | 盗んだトークンを期限まで使われる | 盗んだ鍵とトークンを使われる | nonce を使っていれば **守れる** |

この表から、次の 3 点が分かります。

1. **DPoP の基本的な効果は「トークンだけが漏れた場合」に効く**。ログへの出力、誤ったコミット、中継サーバーでの記録など、トークンだけが外に出るケースはこれで守れる
2. **鍵をトークンと同じ場所に保存すると、ファイルごと盗まれたときに守れない**。開発者のマシンを狙うマルウェアは、まさにこの「ファイルごと盗む」攻撃をする
3. **攻撃者がマシン上で動いている間は、どの方式でも守れない**。ハードウェアの鍵でも、正規のクライアントと同じように署名を頼めてしまう。守れるのは「そのマシンの外に持ち出して使われること」と「攻撃が終わったあとに使われること」まで

ポストが「DPoP **and hardware-bound tokens**」と書いているのは、2 番目の問題を解決するためだと思います。
TPM、macOS の Secure Enclave、YubiKey などのハードウェアの中で鍵を作れば、秘密鍵を外に取り出せません (non-exportable)。
マルウェアが盗んだトークンは別のマシンでは使えなくなり、悪用できるのは「そのマシン上で動いている間だけ」に限られます。
macOS の Secure Enclave で鍵を作って使う方法は、[こちらの Qiita の記事](https://qiita.com/GeneLab_999/items/92f1b8457b838f52a0f5) で説明とサンプルコード付きで紹介されています。
ブラウザでも、WebCrypto で `extractable: false` の鍵を作り IndexedDB に保存すれば、JavaScript から鍵の中身を読み出せなくなります。

### 有効期限との違い: 「期間」と「場所」

盗まれたトークンへの対策としては、トークンの有効期限を短くする方法もよく使われます。
後で紹介するように、gh CLI も 2026 年 12 月から期限付きのトークンを既定にしました。
有効期限と DPoP は、守る軸が違います。

| | 有効期限を短くする | DPoP |
|---|---|---|
| 制限するもの | 盗まれたトークンを **使える期間** | 盗まれたトークンを **使える場所** (鍵を持つクライアント) |
| 盗まれた直後 | 期限までは悪用される | 鍵がなければ使えない |
| リフレッシュトークンを盗まれたとき | 攻撃者が自分でリフレッシュし続けられる | 鍵がなければリフレッシュできない |
| 導入の手間 | サーバーとクライアントのリフレッシュ対応だけ | proof の作成と検証が必要 |

この 2 つは対立するものではなく、組み合わせて使うものです。
DPoP を使っていても、鍵ごと盗まれる可能性はあります。
その場合に被害の期間を限るのは有効期限です。
逆に、有効期限だけでは、期限内の悪用とリフレッシュトークンの悪用は防げません。

### mTLS (RFC 8705) との比較

同じ「送信者に紐づいたトークン」でも、mTLS とは向き不向きが違います。

| | DPoP | mTLS |
|---|---|---|
| 証明する場所 | アプリケーション層 (HTTP ヘッダー) | TLS 層 (クライアント証明書) |
| 鍵の準備 | クライアントがその場で作る | 証明書の発行や配布が必要 (自己署名も可) |
| ブラウザや SPA | 使える | 実質的に使えない |
| TLS 終端プロキシ | 影響を受けない | 証明書をバックエンドに伝える仕組みが必要 |
| リクエストごとのコスト | 署名と検証が毎回必要 | ハンドシェイク時だけ |

守れる範囲はどちらも同じで、鍵の保存場所で決まります。

金融 API 向けの FAPI 2.0 Security Profile では、送信者に紐づいたトークンが必須です。
その方式として mTLS と DPoP のどちらかを選べます。
Bluesky (AT Protocol) の OAuth は DPoP を必須にしています。
Okta、Auth0、Keycloak などの主要な IdP も DPoP に対応しています。

## 各 CLI は実際に何を守っているか

ポストでは「AWS CLI は DPoP と PKCE、Azure CLI はデバイスに紐づくブローカー」と書かれています。
それぞれが具体的に **何を守っているのか** を、ソースコードを読んで確認しました (2026 年 12 月時点の各リポジトリのデフォルトブランチ)。

### AWS CLI `aws login`: リフレッシュトークンを DPoP で守る

AWS CLI v2.32.0 (2025 年 11 月) で `aws login` コマンドが追加されました。
マネジメントコンソールにサインインするのと同じ認証情報で CLI や SDK を使えるようにするコマンドです。
CHANGELOG には次のように書かれています。

> feature:credentials: Adds the ``aws login`` command, which allows you to use your AWS Management Console credentials for CLI and SDK authentication.

処理は `awscli/customizations/login/utils.py` と `awscli/botocore/credentials.py` にあり、流れは次のとおりです。

1. 実行するたびに P-256 の鍵ペアを新しく作り、PKCE の `code_verifier` と `code_challenge` も作る
2. ブラウザで `/v1/authorize` を開く。ブラウザのないリモート環境では `--remote` を使い、別のデバイスで認証する
3. ローカルのコールバックサーバーで認可コードを受け取る
4. `signin` サービスの `CreateOAuth2Token` を呼ぶ。このとき `DPoP` ヘッダーに proof を付ける
5. 一時的な認証情報 (`accessKeyId`, `secretAccessKey`, `sessionToken`) とリフレッシュトークンを受け取り、`~/.aws/login/cache/` に保存する
6. 一時的な認証情報の期限が近づいたら、リフレッシュトークンと新しい proof を使って `CreateOAuth2Token` を呼び直す

proof を作る `build_dpop_header` は RFC 9449 に沿った素直な実装です。

```python
def build_dpop_header(private_key, uri, uid=None, ts=None):
    x, y = private_key.get_public_coords()
    jwk = {
        "kty": "EC",
        "x": base64_url_encode_no_padding(x),
        "y": base64_url_encode_no_padding(y),
        "crv": "P-256",
    }

    header = {
        "typ": "dpop+jwt",
        "alg": "ES256",
        "jwk": jwk,
    }

    payload = {
        "htm": "POST",
        "htu": uri,
        "iat": ts or int(time.time()),
        "jti": uid or str(uuid.uuid4()),
    }
    ...
```

ここで DPoP が守っているのは **リフレッシュトークンだけ** です。
AWS API の呼び出しには、これまでと同じ SigV4 の一時的な認証情報を使います。
SigV4 はリクエストに署名する方式なので Bearer トークンとは違いますが、`secretAccessKey` は共有鍵です。
一時的な認証情報を盗まれると、有効期限までは別のマシンから悪用されます。

さらに、DPoP の秘密鍵は、キャッシュの JSON ファイルに PEM 形式で保存されています。

```python
        token = {
            'accessToken': {
                'accessKeyId': output['accessToken']['accessKeyId'],
                'secretAccessKey': output['accessToken']['secretAccessKey'],
                'sessionToken': output['accessToken']['sessionToken'],
                'accountId': account_id,
                'expiresAt': expires_timestamp.strftime('%Y-%m-%dT%H:%M:%SZ'),
            },
            'tokenType': output['tokenType'],
            'clientId': client_id,
            'refreshToken': output['refreshToken'],
            'idToken': output['idToken'],
            'dpopKey': self._serialize_to_pem(self._private_key),
        }
```

先ほどの表に当てはめると「DPoP (鍵をファイルに保存)」の列です。
リフレッシュトークンだけが漏れた場合は守れますが、`~/.aws/login/cache/` のファイルを丸ごと盗まれた場合は守れません。
それでも、長期間使えるアクセスキー (`~/.aws/credentials`) に比べれば、盗まれたときの被害は大きく減ります。

IAM Identity Center 向けの `aws sso login` は、v2.22.0 から PKCE 付きの Authorization Code Flow が既定になりました。

> feature:``sso``: Add support and default to the OAuth 2.0 Authorization Code Flow with PKCE for ``aws sso login``.

それまでは Device Authorization Grant (デバイスコードフロー) を使っていました。
今も `--use-device-code` を付ければデバイスコードフローを使えます。
デバイスコードフローは、攻撃者が発行したコードを被害者に入力させる **デバイスコードフィッシング** に悪用されることがあります。
PKCE 付きの Authorization Code Flow は、トークンを盗む前の段階、つまり **ログインそのもの** を守る変更です。

### Azure CLI: リフレッシュトークンをブローカーとデバイスで守る

Azure CLI は、Windows では **WAM (Web Account Manager)** というブローカー経由でサインインします。
WAM は OS に組み込まれた認証コンポーネントです。
`azure-cli-core` の HISTORY を見ると、次のように段階的に導入されています。

- 2.41.0: Windows で WAM によるログインをプレビューとして追加 (`az config set core.allow_broker=true` でオプトイン)
- 2.61.0: **[BREAKING CHANGE] Windows では WAM を既定の認証方式に変更**
- 2.91.0: macOS でもブローカー認証をプレビューとして追加 (`az config set core.enable_broker_on_mac=true` でオプトイン)

`_profile.py` には次のような設定があります。

```python
    # On Windows, use core.enable_broker_on_windows=false to disable broker (WAM) for authentication.
    enable_broker_on_windows = cli_ctx.config.getboolean('core', 'enable_broker_on_windows', fallback=True)
    # On macOS, broker authentication is opt-in. Use core.enable_broker_on_mac=true to enable it.
    enable_broker_on_mac = cli_ctx.config.getboolean('core', 'enable_broker_on_mac', fallback=False)
```

ブローカーを使うと、**リフレッシュトークンを Azure CLI 自身が持たなくなります**。
リフレッシュトークンは OS (WAM) が管理し、Entra ID に参加したデバイスでは TPM で守られた Primary Refresh Token (PRT) を使ってデバイスに紐づけられます。
Azure CLI は、必要なときにブローカーからアクセストークンをもらうだけです。
マルウェアが Azure CLI のトークンキャッシュを盗んでも、別のマシンで使えるリフレッシュトークンは手に入りません。
リフレッシュトークンについては、先ほどの表の「ハードウェアで作る」列に近い守り方です。

一方で、**アクセストークンは守られていません**。
MSAL のブローカー連携には、PoP (Proof-of-Possession) 形式のアクセストークンを要求する機能があります。
`msal/broker.py` のコメントによると、その場合の `Authorization` ヘッダーは `pop SignedHttpRequest` になります。
これは DPoP ではなく、Microsoft 独自の Signed HTTP Request (SHR) という方式です。
ただし、Azure CLI のコードを探した範囲では、この PoP 用のパラメータを使っている箇所は見つかりませんでした。
Azure Resource Manager を呼ぶアクセストークンは Bearer のままのようです。
アクセストークンを盗まれると、有効期限までは別のマシンから使われます。

ブローカーを使わない Linux や macOS (既定) では、MSAL のトークンキャッシュをファイルに保存します。
キャッシュの暗号化は Windows でだけ既定で有効になっています。

```python
def should_encrypt_token_cache(cli_ctx):
    # Only enable encryption for Windows (for now).
    fallback = sys.platform.startswith('win32')
```

macOS や Linux では `~/.azure/` の下にリフレッシュトークンが平文で保存されるので、ファイルを盗まれると何も守れません。

### gh CLI: 期限付きトークンで「使える期間」を短くする

GitHub は 2026 年 12 月 16 日に、gh CLI で新しくログインしたときは期限付きのトークンを既定で使うようになったと発表しました。

- [GitHub CLI: Expiring tokens by default for new sign-ins](https://blog.github.com/changelog/2026-12-16-github-cli-expiring-tokens-by-default-for-new-logins-ga/)

changelog の要点は次のとおりです。

- GitHub CLI 2.108 から、`gh auth login` でブラウザを使った OAuth のデバイスフローでサインインすると、**有効期間の短い OAuth アクセストークン** を既定で要求する。gh が必要に応じて自動でリフレッシュするので、サインインしたままでいられる。目的は、漏れたアクセストークンを使える期間を限ること
- 2026 年 10 月から `--expiring` でオプトインできていた ([changelog](https://blog.github.com/changelog/2026-10-21-github-cli-opt-in-to-expiring-auto-refreshing-oauth-tokens/))。`--expiring` フラグはもう不要で、非推奨 (deprecated) になった
- **既存の認証情報は自動では切り替わらない**。`gh auth logout` でサインアウトしてから `gh auth login` でサインインし直すことが強く推奨されている
- Git over HTTPS を使う場合は、`gh auth setup-git` で gh を credential helper に設定すると、gh が Git 用のトークンもリフレッシュできる。git 2.46 以降が推奨されていて、その場合 gh はキャッシュ用の credential helper に期限付きトークンを保存しないよう伝えられる
- スクリプトや gh の拡張機能でトークンが必要なときは、保存しておかずに、使うたびに `gh auth token` で取得する。gh は自分が管理するトークンはリフレッシュできるが、スクリプトが保存したコピーは更新できない
- 使えるのは github.com、ghe.com、GitHub Enterprise Server 3.23 以降。それより古い GitHub Enterprise Server では、期限のないトークンにフォールバックする
- 新しい既定が適用されるのは、新しく OAuth でサインインした場合だけ。PAT など自分で渡したトークンには影響しない
- 期限のないトークンが必要なら、`gh auth login --no-expiring` を使うか、設定の `expiring_credentials` を `disabled` にする

gh のソースコードとリリースの履歴を見ると、次のように対応しています。

- **v2.103.0 (2026-10-21)**: `gh auth login --expiring` で期限付きのトークンを要求できるようになった (オプトイン)
- **v2.108.0 (2026-12-16)**: changelog と同じ日のリリース。`gh auth login` のヘルプが「既定で期限付きの認証情報を要求し、自動でリフレッシュする」に変わった

仕組みを見ると、OAuth 2.0 の標準的なリフレッシュトークンの使い方です。

- ログイン時に `offline_access` スコープを付けて要求し、アクセストークンとリフレッシュトークン (`ghr_` で始まる) を受け取る
- 期限付きの認証情報は、従来の `oauth_token` とは別の `refreshable_oauth_token` という項目に、それぞれの有効期限 (`expires_in`, `refresh_token_expires_in`) と一緒に保存する
- アクセストークンの期限が近づくと、gh が自動でリフレッシュする。**リフレッシュのたびにリフレッシュトークンも新しいものに入れ替わる** (ローテーション)
- 有効期限の長さは changelog には書かれていない。gh のテストコードは、アクセストークンの有効期限を 8 時間 (`expires_in=28800`) として書かれている。実際の有効期限はサーバーが返す値で決まる

git の credential helper にも工夫があります。
期限付きのトークンは、リフレッシュされた時点で古いものが使えなくなります。
そのため、`git-credential-cache` のようなキャッシュ用の helper に保存されると、期限切れのトークンが使い回されてしまいます。
gh は git 2.46 以降で使える `authtype` capability を使い、トークンに `ephemeral=1` を付けて渡します。
こうすると、キャッシュ用の helper はそのトークンを保存しません。

```go
	if authtypeCapability && cred.IsRefreshable() {
		// Express the credential through the opaque credential field so we can also mark it
		// ephemeral. authtype=Basic with base64(user:token) produces the same Authorization header
		// as the username/password form, so this is byte-identical Basic auth on the wire.
		encoded := base64.StdEncoding.EncodeToString([]byte(gotUser + ":" + gotToken))
		...
		fmt.Fprint(opts.IO.Out, "authtype=Basic\n")
		fmt.Fprintf(opts.IO.Out, "credential=%s\n", encoded)
		fmt.Fprint(opts.IO.Out, "ephemeral=1\n")
		return nil
	}
```

コメントにあるとおり、ネットワーク上を流れるのは従来と同じ Basic 認証のヘッダーです。

では、期限付きトークンで何が守られるのでしょうか。
これまでの gh のトークン (`gho_`) には有効期限がなく、ユーザーが取り消すまで使えました。
盗まれたトークンも、気付いて取り消すまで何か月でも使えたことになります。
期限付きトークンなら、盗まれたアクセストークンは短時間で使えなくなります。
これは大きな改善です。
ただし、既存のログインは自動では切り替わらないので、恩恵を受けるには `gh auth logout` と `gh auth login` でサインインし直す必要があります。

ただし、**期限付きトークンは DPoP の代わりにはなりません**。
守る軸が違うからです。

- 期限付きトークンは、盗まれたトークンを **使える期間** を短くする
- DPoP は、盗まれたトークンを **使える場所** を、鍵を持つクライアントに限定する

期限付きになっても、トークンは Bearer トークンのままです。
期限が切れるまでの間は、盗んだトークンを別のマシンから使えます。
さらに、リフレッシュトークンも Bearer です。
キーチェーンや `hosts.yml` からリフレッシュトークンごと盗まれると、攻撃者は自分でリフレッシュして新しいアクセストークンを手に入れ続けられます。
ローテーションのおかげで、正規の gh と攻撃者が同じリフレッシュトークンを使うと、どちらかのリフレッシュが失敗します。
そのため「ユーザーが再ログインを求められて異変に気付く」きっかけにはなりますが、それで攻撃者を締め出せるわけではありません。

そのほかの点は次のとおりです。

- `gh auth login` は、既定で OAuth の **デバイスフロー** を使う。ホストがデバイスフローに対応していない場合だけ Web フローに切り替える (`cli/oauth` の `DetectFlow`)
- `cli/oauth` には PKCE の実装も DPoP の実装もない
- トークンは OS のキーチェーン (macOS Keychain、Windows Credential Manager、Linux の Secret Service) に保存される。キーチェーンを使えない場合や `--insecure-storage` を指定した場合は、平文のファイル (`hosts.yml`) に保存される
- 要求するスコープは最低でも `repo`、`read:org`、`gist`

キーチェーンに保存していても、同じユーザーで動くプロセスなら `gh auth token` でトークンを取り出せます。
2025 年に Nx の悪意あるバージョンが配布された事件 (s1ngularity) では、マルウェアが `gh auth token` を実行して GitHub トークンを集めていました。
期限付きトークンになっても、この攻撃でトークンを盗まれること自体は防げません。
防げるのは、盗まれたトークンが何か月も使われ続けることです。

### 3 つの CLI の比較

| 何が漏れたら / 何を盗まれたら | AWS CLI (`aws login`) | Azure CLI (Windows) | gh CLI |
|---|---|---|---|
| リフレッシュトークンだけが漏れる | **守れる** (DPoP) | **守れる** (CLI は持っていない) | 悪用される (攻撃者が自分でリフレッシュできる) |
| API 用の認証情報が漏れる | 期限まで悪用される (SigV4 の一時的な認証情報) | 期限まで悪用される (Bearer) | 期限まで悪用される (Bearer)。v2.108.0 からは新規ログインで期限付き |
| トークンのキャッシュを丸ごと盗まれる | 悪用される (鍵もファイルにある) | リフレッシュトークンは **守れる** (TPM / PRT) | 悪用される |
| ログインのフロー | Authorization Code + PKCE | ブローカー (WAM) | デバイスフロー (既定) |
| 守っている軸 | 場所 (リフレッシュトークン) | 場所 (リフレッシュトークン) | 期間 |

AWS CLI も Azure CLI も、主に守っているのは **長く使えるリフレッシュトークン** です。
API の呼び出しに使う短命な認証情報は、どちらも盗まれれば期限までは使われます。
長く使える認証情報ほど盗まれたときの被害が大きいので、まずそこを守るのは合理的です。

## どこが対応すれば何が守れるか

DPoP には、クライアント、認可サーバー、リソースサーバーの 3 者が関わります。

- **クライアント**: 鍵ペアを作り、リクエストごとに proof を作って `DPoP` ヘッダーで送る
- **認可サーバー**: トークンリクエストの proof を検証し、トークンを鍵に紐づけて発行する (`token_type: DPoP`、`cnf.jkt`)。リフレッシュのときは、同じ鍵の proof かどうかを確認する
- **リソースサーバー**: `Authorization: DPoP` と proof を検証し、トークンの `cnf.jkt` と照合する

効果を最大限に得るには 3 者すべての対応が必要です。
ただし段階的に導入でき、どこまで対応したかで守れる範囲が変わります。

| クライアント | 認可サーバー | リソースサーバー | 結果 |
|---|---|---|---|
| 未対応 | どちらでも | どちらでも | 従来どおりの Bearer トークン |
| 対応 | 未対応 | どちらでも | 認可サーバーは `DPoP` ヘッダーを無視して Bearer トークンを発行する。クライアントはレスポンスの `token_type` が `Bearer` であることで、DPoP が使われていないと分かる |
| 対応 | 対応 | 未対応 | **リフレッシュトークンは守れる**。アクセストークンは守れない (後述) |
| 対応 | 対応 | 対応 | アクセストークンもリフレッシュトークンも守れる |

認可サーバーは、proof を付けてきたクライアントにだけ DPoP のトークンを発行すればよいので、DPoP のクライアントと従来のクライアントを同時に扱えます。

「クライアントと認可サーバーだけ」でも意味があります。
リフレッシュを処理して proof を検証するのは認可サーバーなので、長く使えるリフレッシュトークンを守れるからです。
前の節で見た AWS CLI の `aws login` がまさにこの形です。
DPoP を検証しているのは認可サーバー側の `signin` サービス (`CreateOAuth2Token`) だけで、AWS API の呼び出しには従来の SigV4 の一時的な認証情報を使っています。

アクセストークンが opaque で、リソースサーバーが Token Introspection で検証する構成では、認可サーバーがイントロスペクションのレスポンスに `cnf.jkt` を含める必要があります。

### リソースサーバーだけが対応していない場合

リソースサーバーだけが DPoP に対応していない場合、DPoP に紐づいたアクセストークンを Bearer トークンとして使えるのでしょうか。
多くの場合は使えてしまいます。

まず、クライアントが `Authorization: DPoP <token>` で送ると、DPoP を知らないリソースサーバーはこの認証スキームを解釈できず、401 で拒否するのが普通です。
そのため、このリソースサーバーを使うには、クライアントが `Authorization: Bearer <token>` に切り替えて送る必要があります。

Bearer として送ると、DPoP に紐づいたトークンでも多くの場合は受け付けられます。

- **JWT のアクセストークン**: リソースサーバーは署名、`iss`、`aud`、`exp` などを検証する。JWT では知らないクレームは無視するのが慣例なので、`cnf.jkt` は無視されて受け付けられる
- **opaque なトークン**: イントロスペクションのレスポンスで `active: true` なら受け付ける。`cnf.jkt` が含まれていても、DPoP を知らないリソースサーバーはそれを見ない

リソースサーバーがトークンの種類が Bearer であることを明示的に確認していれば拒否されますが、そうした実装は多くありません。

これは互換性の面では便利です。
DPoP に対応していないリソースサーバーでも、同じトークンを使い続けられます。
しかしセキュリティの面では、そのまま穴になります。
正規のクライアントが Bearer として使えるなら、トークンを盗んだ攻撃者も同じように Bearer として使えます。
そのリソースサーバーに対しては、アクセストークンは DPoP で何も守られていない状態です。

逆に、DPoP と Bearer の両方を受け付けるリソースサーバーは、鍵に紐づいたトークンが `Bearer` で送られてきたら拒否する必要があります。
そうしないと、攻撃者は盗んだトークンを Bearer として送るだけで DPoP を回避できます。

認可サーバー側でできる対策もあります。

- **対象ごとに発行するトークンを分ける**: DPoP を検証できるリソースサーバー向けにだけ DPoP のトークンを発行し、対応していないリソースサーバー向けは `aud` やスコープを分けた別のトークンにする。こうすれば、DPoP で守られたトークンが盗まれても、守られていないリソースサーバーで使われることはない
- **有効期限を短くする**: 対応していないリソースサーバー向けのトークンは期限を短くして、盗まれたときに使える期間を限る

つまり、**同じトークンを受け付けるリソースサーバーが複数あると、守りの強さは対応していないリソースサーバーに揃ってしまう** ということです。

## GitHub に DPoP が入ると何が守られるか

gh CLI は期限付きトークンになったことで、盗まれたトークンを使える **期間** はすでに短くなりました。
DPoP が入ると、これに加えて使える **場所** も制限できます。

gh CLI に DPoP が入った場合に新たに守れるようになるものは、次のとおりです。

- ログ、CI の出力、誤ったコミットなどで **トークンだけが漏れた場合** の、期限が切れるまでの悪用
- 漏れたリフレッシュトークンを使って、攻撃者が新しいアクセストークンを手に入れ続けること
- 鍵をハードウェアで作れば、マルウェアが `gh auth token` やキーチェーンから **トークンを盗み出して別のマシンで使うこと**

一方で、DPoP が入っても守れないものもあります。

- マルウェアが開発者のマシン上で動いている間に、gh や git を通して行う操作
- PAT (personal access token)、GitHub App のトークン、Actions の `GITHUB_TOKEN` など、gh の OAuth 以外で発行されるトークン

また、DPoP はクライアントだけでは実装できません。
少なくとも次の対応が必要です。

1. **認可サーバー (github.com/login/oauth)** が proof を検証し、DPoP に紐づいたトークンを発行する
2. **リソースサーバー (api.github.com、GraphQL API)** が `Authorization: DPoP` と proof を検証する。リクエストのたびに署名の検証と `jti` の記録が必要になり、GitHub の規模ではかなりの負荷になる
3. **Git over HTTPS** への対応。前の節で見たとおり、API だけが DPoP に対応しても、Git over HTTPS が同じトークンを Bearer (Basic 認証) として受け付ける限り、盗まれたトークンは git の clone や push に使えてしまう。gh は Git の credential helper としてトークンを渡し、Git はそれを HTTP Basic 認証で送る。git 2.46 で入った `authtype` capability を使えば、helper が `Authorization` ヘッダーのスキームと値を指定できる (gh も期限付きトークンで使っている)。しかし DPoP では、それに加えてリクエストごとに URL とメソッドを含めた proof を作り、`DPoP` ヘッダーで送る必要がある。今の credential helper の仕組みでは、これはそのまま扱えない。ここが対応しないと、git の操作に使うトークンは守れない
4. **既存のトークンの扱い**。Bearer トークンを前提にした仕組みが大量にあるので、DPoP を必須にしていくには長い移行期間が必要になる

まずは gh CLI の OAuth App 経由のトークンだけに絞って、オプトインで始めるのが現実的だと思います。
クライアントのメタデータで `dpop_bound_access_tokens` を宣言し、鍵を Secure Enclave や TPM で作れば、ポストが求めている「ハードウェアに紐づいたトークン」になります。
GitHub Enterprise 向けに、DPoP に紐づいていないトークンを組織のポリシーで拒否できるようにすれば、本当に守りたい組織から導入できます。

開発者のマシンを狙うサプライチェーン攻撃が増えるなか、「盗まれても別の場所では使えない」トークンの価値は高まっています。
AWS や Microsoft が CLI の認証を強化しているのを見ると、GitHub への要望が出てくるのも自然だと感じました。

## まとめ

DPoP は何を守るのか、を改めて整理します。

- **守るもの**: 漏れたアクセストークンやリフレッシュトークンを、別の場所で使われること。proof の流用やリプレイ、DPoP なしへのダウングレード、(nonce を使えば) 攻撃が終わったあとの悪用も防げる
- **守らないもの**: 秘密鍵そのものを盗まれること。攻撃者がクライアントのマシン上で動いている間の悪用
- **どこが対応すれば守れるか**: クライアントと認可サーバーが対応すればリフレッシュトークンを守れる。アクセストークンを守るにはリソースサーバーの対応が必要で、同じトークンを Bearer として受け付けるリソースサーバーが 1 つでも残ると、そこが穴になる
- **有効期限との違い**: 有効期限は盗まれたトークンを使える **期間** を、DPoP は使える **場所** を制限する。2 つは組み合わせて使うもの
- **守れる範囲を決めるもの**: 秘密鍵の保存場所。トークンと同じファイルに保存すると、ファイルごと盗まれたときに守れない。ハードウェアで作った取り出せない鍵と組み合わせて、初めて「盗まれても別のマシンでは使えない」トークンになる

実際の CLI では、次のようになっていました。

- AWS CLI の `aws login` は、DPoP でリフレッシュトークンを守っている。ただし鍵はファイルに保存されている
- Azure CLI は、Windows では WAM ブローカーでリフレッシュトークンをデバイスに紐づけている。アクセストークンは Bearer のまま
- gh CLI は、v2.108.0 (2026-12-16) から新規ログインで期限付きトークンが既定になり、盗まれたトークンを使える **期間** は短くなった。しかし、使える **場所** は制限していない。DPoP を入れるには、GitHub のサーバー側と Git の対応が必要になる

## 参考

- [RFC 9449: OAuth 2.0 Demonstrating Proof of Possession (DPoP)](https://www.rfc-editor.org/rfc/rfc9449)
- [RFC 8705: OAuth 2.0 Mutual-TLS Client Authentication and Certificate-Bound Access Tokens](https://www.rfc-editor.org/rfc/rfc8705)
- [RFC 7638: JSON Web Key (JWK) Thumbprint](https://www.rfc-editor.org/rfc/rfc7638)
- [RFC 7636: Proof Key for Code Exchange (PKCE)](https://www.rfc-editor.org/rfc/rfc7636)
- [aws/aws-cli](https://github.com/aws/aws-cli) (`awscli/customizations/login/`, `awscli/botocore/credentials.py`)
- [Simplified developer access to AWS with 'aws login' (AWS Security Blog)](https://aws.amazon.com/blogs/security/simplified-developer-access-to-aws-with-aws-login/)
- [Azure/azure-cli](https://github.com/Azure/azure-cli) (`src/azure-cli-core/azure/cli/core/_profile.py`, `auth/`)
- [Sign in with Web Account Manager (WAM) using Azure CLI](https://learn.microsoft.com/cli/azure/authenticate-azure-cli-web-account-manager)
- [Proof-of-Possession (PoP) tokens (MSAL.NET)](https://learn.microsoft.com/entra/msal/dotnet/advanced/proof-of-possession-tokens)
- [GitHub CLI: Expiring tokens by default for new sign-ins](https://blog.github.com/changelog/2026-12-16-github-cli-expiring-tokens-by-default-for-new-logins-ga/)
- [GitHub CLI: Opt in to expiring, auto-refreshing OAuth tokens](https://blog.github.com/changelog/2026-10-21-github-cli-opt-in-to-expiring-auto-refreshing-oauth-tokens/)
- [Using expiring tokens with Git (GitHub Docs)](https://docs.github.com/github-cli/github-cli/authenticating-with-github-cli#using-expiring-tokens-with-git)
- [cli/cli](https://github.com/cli/cli) (`pkg/cmd/auth/login/`, `pkg/cmd/auth/gitcredential/`, `internal/authflow/`), [cli/oauth](https://github.com/cli/oauth)
- [git-credential: authtype / ephemeral (git 2.46)](https://git-scm.com/docs/git-credential/2.46.0#IOFMT)
