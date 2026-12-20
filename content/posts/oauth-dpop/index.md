---
title: "DPoP (RFC 9449) の仕組みを詳しく見る - 盗まれても使えないトークンへ"
date: 2026-12-20T12:00:00+09:00
draft: false
tags: ["OAuth", "DPoP", "セキュリティ", "GitHub", "AWS", "Azure"]
image: cover.png
author: "@yteraoka"
categories:
  - IT
description: |
  GitHub に gh CLI への DPoP 導入を求める X のポストを見かけたので、OAuth 2.0 の DPoP (RFC 9449) の仕組みを詳しく調べた。
  あわせて AWS CLI と Azure CLI がどのようにトークンを守っているのかを、それぞれのソースコードを読んで確認した。
---

X でこんなポストを見かけました。

{{< x user="ryansdwilson" id="2134361057988653508" >}}

要約すると次のような内容です。

- GitHub は重要なインフラなのだから、gh CLI に DPoP とハードウェアに紐づいたトークンを導入する責任がある
- 盗まれた GitHub トークンが 1Password や Redis への攻撃に使われた
- AWS CLI は DPoP と PKCE を、Azure CLI はデバイスに紐づくブローカーを使っている
- 技術系のリーダーは GitHub にこれを急いで対応するよう一緒に求めてほしい

PKCE はよく見かけますが、DPoP はまだあまり見かけません。
そこで DPoP の仕組みを RFC 9449 に沿って整理し、Go で proof を作って検証するところまで試しました。
後半では AWS CLI、Azure CLI、gh CLI のソースコードを読み、それぞれが実際にどうトークンを守っているのかを確認しています。

## Bearer トークンの何が問題か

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
OAuth にはこれを実現する方式として、次の 2 つが標準化されています。

- [RFC 8705](https://www.rfc-editor.org/rfc/rfc8705): OAuth 2.0 Mutual-TLS (mTLS)。クライアント証明書にトークンを紐づける
- [RFC 9449](https://www.rfc-editor.org/rfc/rfc9449): OAuth 2.0 Demonstrating Proof of Possession (**DPoP**)。アプリケーション層 (HTTP ヘッダー) で鍵の所持を証明する

## DPoP の概要

DPoP は 2023 年 9 月に RFC 9449 として公開されました。
考え方はシンプルです。

1. クライアントは自分で公開鍵と秘密鍵のペアを作る (クライアント証明書のような事前登録は不要)
2. リクエストごとに、秘密鍵で署名した短い JWT (**DPoP proof**) を作り、`DPoP` ヘッダーに入れて送る
3. 認可サーバーは、proof に含まれる公開鍵の指紋 (thumbprint) をトークンに埋め込んで発行する
4. リソースサーバーは、トークンに埋め込まれた指紋と、リクエストに付いた proof の公開鍵が一致し、署名も正しいことを確認する

攻撃者がアクセストークンだけを盗んでも、秘密鍵がなければ正しい proof を作れません。
そのため、盗んだトークンは使えません。

mTLS と違って TLS 層の設定は必要ありません。
HTTP ヘッダーを付けるだけなので、ブラウザの SPA、モバイルアプリ、CLI のような **パブリッククライアント** でも導入しやすいのが特徴です。

## DPoP proof JWT の中身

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

| フィールド | 意味 |
|---|---|
| `typ` | 固定値 `dpop+jwt`。ほかの用途の JWT と取り違えないためのもの |
| `alg` | 署名アルゴリズム。**非対称鍵のアルゴリズムでなければならない** (`none` や `HS256` は不可) |
| `jwk` | 署名の検証に使う **公開鍵**。秘密鍵の成分を含めてはいけない |

ペイロード:

```json
{
  "jti": "-BwC3ESc6acc2lTc",
  "htm": "POST",
  "htu": "https://server.example.com/token",
  "iat": 1562262616
}
```

| クレーム | 意味 |
|---|---|
| `jti` | proof ごとの一意な ID。サーバーはこれでリプレイ (同じ proof の再送) を検出する |
| `htm` | この proof を使う HTTP メソッド |
| `htu` | この proof を使う URL (クエリとフラグメントは除く) |
| `iat` | proof を作った時刻 |
| `ath` | リソースサーバーにアクセストークンと一緒に送るときに必須。アクセストークンの SHA-256 ハッシュを base64url エンコードした値 |
| `nonce` | サーバーから `DPoP-Nonce` ヘッダーで nonce を渡された場合に、その値を入れる |

`htm` と `htu` があるので、ある API 呼び出し用に作った proof を、別のエンドポイントや別のメソッドには流用できません。
`ath` があるので、proof と特定のアクセストークンの組み合わせも固定されます。

proof は **リクエストのたびに新しく作ります**。
1 つの proof を使い回すものではありません。

## 全体のフロー

### 1. (任意) 認可コードを鍵に紐づける

Authorization Code Flow では、認可リクエストに `dpop_jkt` パラメータを付けられます。
値は使う予定の公開鍵の JWK Thumbprint ([RFC 7638](https://www.rfc-editor.org/rfc/rfc7638)) です。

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
認可コードが横取りされたときの対策として PKCE と組み合わせて使えます。

### 2. トークンを取得する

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

アクセストークンが JWT の場合は、`cnf` (confirmation) クレームの `jkt` に公開鍵の thumbprint が入ります。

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

### 3. リソースにアクセスする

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

### 4. リフレッシュする

パブリッククライアントの場合、**リフレッシュトークンも同じ鍵に紐づきます**。
リフレッシュのリクエストにも、同じ鍵で署名した proof が必要です。

CLI のように長期間使うクライアントでは、アクセストークンよりもリフレッシュトークンを盗まれるほうが被害は大きくなります。
DPoP はリフレッシュトークンも守れるのが大きな利点です。

コンフィデンシャルクライアントの場合は、クライアント認証 (client secret など) がすでにリフレッシュトークンを守っています。
そのため、リフレッシュトークンを DPoP の鍵に紐づけるかどうかは認可サーバーが決められます。

まとめると、次のようなシーケンスになります。

```text
Client                         Authorization Server            Resource Server
  |                                    |                              |
  | generate key pair (never exported) |                              |
  |                                    |                              |
  |-- /authorize (PKCE, dpop_jkt) ---->|                              |
  |<------------ code -----------------|                              |
  |                                    |                              |
  |-- POST /token -------------------->|                              |
  |   DPoP: proof(htm=POST,htu=/token) |                              |
  |                                    | verify proof, record jkt     |
  |<-- access_token (cnf.jkt) ---------|                              |
  |    refresh_token (bound to jkt)    |                              |
  |                                    |                              |
  |-- GET /resource ------------------------------------------------->|
  |   Authorization: DPoP <access_token>                              |
  |   DPoP: proof(htm=GET,htu=/resource,ath=hash(token))              |
  |                                    |  verify proof, match cnf.jkt |
  |<----------------------------------------------------- 200 OK -----|
  |                                    |                              |
  |-- POST /token (refresh) ---------->|                              |
  |   DPoP: proof (same key)           |                              |
  |<-- new access_token ---------------|                              |
```

### サーバーが渡す nonce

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

### メタデータ

認可サーバーのメタデータ ([RFC 8414](https://www.rfc-editor.org/rfc/rfc8414)) の `dpop_signing_alg_values_supported` には、サーバーが対応している署名アルゴリズムが入ります。
クライアントのメタデータの `dpop_bound_access_tokens: true` は、そのクライアントが常に DPoP を使うことを表します。
これを指定したクライアントは DPoP なしのトークンリクエストができなくなるので、DPoP なしでのトークン取得 (ダウングレード) を防げます。

## サーバー側の検証手順

RFC 9449 の Section 4.3 では、proof を受け取ったサーバーが確認すべき内容が決められています。
主なものを挙げます。

1. `DPoP` ヘッダーがちょうど 1 つだけある
2. 正しい形式の JWT で、必須クレームがそろっている
3. `typ` が `dpop+jwt` である
4. `alg` が対応している非対称鍵のアルゴリズムである
5. `jwk` の公開鍵で署名を検証できる
6. `jwk` に秘密鍵の成分が含まれていない
7. `htm` がリクエストのメソッドと一致する
8. `htu` がリクエストの URL と一致する (クエリとフラグメントは除く)
9. nonce を渡している場合は、`nonce` が一致する
10. `iat` が許容範囲内 (数秒から数分程度) にある
11. アクセストークンと一緒に送られた場合は、`ath` がそのトークンのハッシュと一致し、公開鍵がトークンの `cnf.jkt` と一致する

さらに、`jti` を一定時間覚えておき、同じ proof が再送されたら拒否します。

## Go で proof を作って検証してみる

仕組みを確かめるため、標準ライブラリだけで proof を作って検証する Go のコードを書きました。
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

## DPoP で防げること、防げないこと

### 防げること

- **アクセストークンやリフレッシュトークンだけが漏れた場合の悪用**。ログに出た、コミットしてしまった、中継サーバーで記録された、などのケースです
- **proof だけが漏れた場合の悪用**。`htm`、`htu`、`jti`、`iat` があるので、別の用途には使えず、リプレイもできません

### 防げないこと

- **秘密鍵そのものを盗まれた場合**。DPoP の安全性は秘密鍵を守れるかどうかにかかっています
- **攻撃者がクライアントの中で任意のコードを実行できる状態**。秘密鍵を取り出せなくても、その間は正規のクライアントと同じように proof を作れます。nonce を使えば、攻撃が終わったあとまで使える proof を作り置きされることは防げます

つまり、**鍵をどこに保存するか** が重要です。
秘密鍵をトークンと同じファイルに保存していると、ファイルを丸ごと盗まれた時点で DPoP の効果はなくなります。

ポストが「DPoP **and hardware-bound tokens**」と書いているのはこのためだと思います。
TPM、macOS の Secure Enclave、YubiKey などのハードウェアの中で鍵を作れば、秘密鍵を外に取り出せません (non-exportable)。
マルウェアが鍵ファイルを盗むことはできなくなり、悪用できるのは「そのマシン上で動いている間だけ」に限られます。
ブラウザでも、WebCrypto で `extractable: false` の鍵を作り IndexedDB に保存すれば、JavaScript から鍵の中身を読み出せなくなります。

### mTLS (RFC 8705) との比較

| | DPoP | mTLS |
|---|---|---|
| 証明する場所 | アプリケーション層 (HTTP ヘッダー) | TLS 層 (クライアント証明書) |
| 鍵の準備 | クライアントがその場で作る | 証明書の発行や配布が必要 (自己署名も可) |
| ブラウザや SPA | 使える | 実質的に使えない |
| TLS 終端プロキシ | 影響を受けない | 証明書をバックエンドに伝える仕組みが必要 |
| リクエストごとのコスト | 署名と検証が毎回必要 | ハンドシェイク時だけ |

金融 API 向けの FAPI 2.0 Security Profile では、送信者に紐づいたトークンが必須です。
その方式として mTLS と DPoP のどちらかを選べます。
Bluesky (AT Protocol) の OAuth は DPoP を必須にしています。
Okta、Auth0、Keycloak などの主要な IdP も DPoP に対応しています。

## CLI ツールはどうやってトークンを守っているか

ポストでは「AWS CLI は DPoP と PKCE、Azure CLI はデバイスに紐づくブローカー」と書かれています。
実際にどうなっているのか、それぞれのソースコードを読んで確認しました (2026 年 12 月時点の各リポジトリのデフォルトブランチ)。

### AWS CLI: `aws login` は PKCE + DPoP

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

注意したいのは、DPoP が守っているのは **リフレッシュトークン** だという点です。
AWS API の呼び出しには、これまでと同じ SigV4 の一時的な認証情報を使います。
SigV4 はリクエストに署名する方式なので Bearer トークンとは違いますが、`secretAccessKey` は共有鍵です。
一時的な認証情報を盗まれると、有効期限までは悪用されます。

もう 1 つ注意したいのが鍵の保存場所です。
DPoP の秘密鍵は、キャッシュの JSON ファイルに PEM 形式で保存されています。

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

リフレッシュトークンだけが漏れた場合は DPoP が守ってくれます。
しかし、`~/.aws/login/cache/` のファイルを丸ごと盗まれた場合は守れません。
鍵はハードウェアに紐づいていないので、これは「ハードウェアに紐づいたトークン」ではありません。
長期間使えるアクセスキー (`~/.aws/credentials`) に比べれば大きく改善していますが、限界もあります。

IAM Identity Center 向けの `aws sso login` は、v2.22.0 から PKCE 付きの Authorization Code Flow が既定になりました。

> feature:``sso``: Add support and default to the OAuth 2.0 Authorization Code Flow with PKCE for ``aws sso login``.

それまでは Device Authorization Grant (デバイスコードフロー) を使っていました。
今も `--use-device-code` を付ければデバイスコードフローを使えます。
デバイスコードフローは、攻撃者が発行したコードを被害者に入力させる **デバイスコードフィッシング** に悪用されることがあります。
PKCE 付きの Authorization Code Flow に移ったのは、このリスクを減らす意味でも理にかなっています。

### Azure CLI: WAM ブローカーでデバイスに紐づける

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

一方で、アクセストークン自体は今も Bearer トークンです。
MSAL のブローカー連携には、PoP (Proof-of-Possession) 形式のアクセストークンを要求する機能があります。
`msal/broker.py` のコメントによると、その場合の `Authorization` ヘッダーは `pop SignedHttpRequest` になります。
これは DPoP ではなく、Microsoft 独自の Signed HTTP Request (SHR) という方式です。
ただし、Azure CLI のコードを探した範囲では、この PoP 用のパラメータを使っている箇所は見つかりませんでした。
Azure Resource Manager を呼ぶアクセストークンは Bearer のままのようです。

ブローカーを使わない Linux や macOS (既定) では、MSAL のトークンキャッシュをファイルに保存します。
キャッシュの暗号化は Windows でだけ既定で有効になっています。

```python
def should_encrypt_token_cache(cli_ctx):
    # Only enable encryption for Windows (for now).
    fallback = sys.platform.startswith('win32')
```

macOS や Linux では `~/.azure/` の下にリフレッシュトークンが平文で保存されるので、注意が必要です。

### gh CLI の現状

比較のために gh CLI (v2.108.0 と main ブランチ) も確認しました。

- `gh auth login` は、既定で OAuth の **デバイスフロー** を使う。ホストがデバイスフローに対応していない場合だけ Web フローに切り替える (`cli/oauth` の `DetectFlow`)
- `cli/oauth` には PKCE の実装も DPoP の実装もない
- トークンは OS のキーチェーン (macOS Keychain、Windows Credential Manager、Linux の Secret Service) に保存される。キーチェーンを使えない場合や `--insecure-storage` を指定した場合は、平文のファイル (`hosts.yml`) に保存される
- 最近のバージョンでは、**有効期限付きのトークン** をリフレッシュしながら使うのが既定になった。リフレッシュのたびにトークンがローテーションされる。GitHub Enterprise Server は 3.23 以降が必要
- 要求するスコープは最低でも `repo`、`read:org`、`gist`

キーチェーンに保存していても、同じユーザーで動くプロセスなら `gh auth token` でトークンを取り出せます。
2025 年に Nx の悪意あるバージョンが配布された事件 (s1ngularity) では、マルウェアが `gh auth token` を実行して GitHub トークンを集めていました。
有効期限付きのトークンになったことで、盗まれたときの影響は以前より限られます。
それでも Bearer トークンであることに変わりはなく、盗まれたトークンは期限が切れるまで別のマシンから使えます。

3 つを並べると次のようになります。

| | AWS CLI (`aws login`) | Azure CLI (Windows) | gh CLI |
|---|---|---|---|
| 認可フロー | Authorization Code + PKCE | ブローカー (WAM) | デバイスフロー (既定) |
| リフレッシュトークンの保護 | DPoP で鍵に紐づける (鍵はファイルに保存) | OS のブローカーが保持し、デバイスに紐づける | 期限付きでローテーションする (鍵には紐づけない) |
| API 呼び出しに使う認証情報 | SigV4 の一時的な認証情報 | Bearer アクセストークン | Bearer トークン |
| ハードウェアへの紐づけ | なし | あり (TPM / PRT) | なし |

## GitHub が DPoP に対応するには

DPoP はクライアントだけでは実装できません。
少なくとも次の対応が必要です。

1. **認可サーバー (github.com/login/oauth)** が proof を検証し、DPoP に紐づいたトークンを発行する
2. **リソースサーバー (api.github.com、GraphQL API)** が `Authorization: DPoP` と proof を検証する。リクエストのたびに署名の検証と `jti` の記録が必要になり、GitHub の規模ではかなりの負荷になる
3. **Git over HTTPS** への対応。gh は Git の credential helper としてトークンを渡しているが、Git は HTTP Basic 認証でトークンを送る。DPoP では、リクエストごとに `Authorization` と `DPoP` の 2 つのヘッダーを作る必要があり、今の credential helper の仕組みではそのまま扱えない
4. **既存のトークンの扱い**。PAT (personal access token)、GitHub App のトークン、Actions の `GITHUB_TOKEN` など、Bearer トークンを前提にした仕組みが大量にある。DPoP を必須にしていくには長い移行期間が必要になる

一方で、gh CLI の OAuth App 経由のトークンだけに絞って、オプトインで始めるのなら現実的だと思います。
クライアントのメタデータで `dpop_bound_access_tokens` を宣言する方法が考えられます。
鍵を Secure Enclave や TPM で作れば、ポストが求めている「ハードウェアに紐づいたトークン」になります。
GitHub Enterprise 向けに、DPoP に紐づいていないトークンを組織のポリシーで拒否できるようにすれば、本当に守りたい組織から導入できます。

開発者のマシンを狙うサプライチェーン攻撃が増えるなか、「盗まれても別の場所では使えない」トークンの価値は高まっています。
AWS や Microsoft が CLI の認証を強化しているのを見ると、GitHub への要望が出てくるのも自然だと感じました。

## まとめ

- Bearer トークンは持っている人なら誰でも使えるので、漏れるとそのまま悪用される
- DPoP (RFC 9449) は、クライアントが作った鍵にトークンを紐づけ、リクエストのたびに署名付きの proof で鍵を持っていることを証明する仕組み
- proof には `htm`、`htu`、`iat`、`jti`、`ath`、`nonce` が入り、用途を限定してリプレイを防ぐ
- パブリッククライアントではリフレッシュトークンも鍵に紐づくので、CLI のような長期間使うクライアントで特に効果が大きい
- 安全性は鍵をどこに保存するかで決まる。ハードウェアで作った取り出せない鍵と組み合わせるのが理想
- AWS CLI の `aws login` は PKCE と DPoP を使っているが、鍵はファイルに保存される
- Azure CLI は WAM ブローカーでリフレッシュトークンをデバイスに紐づけているが、アクセストークンは Bearer のまま
- gh CLI は有効期限付きトークンには対応したが、DPoP やデバイスへの紐づけはまだない。対応には GitHub のサーバー側と Git の対応が必要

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
- [cli/cli](https://github.com/cli/cli), [cli/oauth](https://github.com/cli/oauth)
