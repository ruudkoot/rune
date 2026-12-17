# signature EC

[Cryptographic Primitives](../README.md) &rsaquo; Cryptography &rsaquo; **EC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 38 of 38 entries documented |
| Tests | not listed |
| Source | [lib/crypto/ec\_sig.sml](../../../../lib/crypto/ec_sig.sml) |

## Synopsis

```sml
signature EC
structure Ec :> EC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Ec`](../str/Ec.md) | Ec: Jacobian-projective NIST P-256/P-384/P-521/secp256k1 (ECDSA RFC 6979 &amp; ECDH), RFC 7748 X25519/X448 Montgomery ladder, RFC 8032 Ed25519/Ed448 Twisted Edwards, and RFC 7919 FFDHE (docs/plans/lib/pki.md, M3). | [lib/crypto/ec.sml](../../../../lib/crypto/ec.sml) |

Elliptic curves &amp; Diffie-Hellman primitives for PKI and TLS 1.3 / 1.2:
\- Jacobian-projective NIST P-256 (`secp256r1`), P-384 (`secp384r1`),
  P-521 (`secp521r1`), and `secp256k1` (SEC 1 compressed &amp; uncompressed,
  RFC 6979 deterministic ECDSA, NIST SP 800-56A ECDH)
\- RFC 7748 Montgomery X25519 and X448
\- RFC 8032 Twisted Edwards Ed25519 (Pure/ctx/ph) and Ed448
\- RFC 7919 FFDHE 2048 / 3072 / 4096

## Contents

[Weierstrass Curves (P-256, P-384, P-521, secp256k1)](#weierstrass-curves-p-256-p-384-p-521-secp256k1) &middot;
[Montgomery XDH: RFC 7748 X25519 and X448](#montgomery-xdh-rfc-7748-x25519-and-x448) &middot;
[Twisted Edwards EdDSA: RFC 8032 Ed25519 and Ed448](#twisted-edwards-eddsa-rfc-8032-ed25519-and-ed448) &middot;
[RFC 7919 FFDHE](#rfc-7919-ffdhe)

## Interface

<pre>
signature EC =
sig
  exception <a href="#exn-ecerror">EcError</a> of {<a href="#fld-ecerror.code">code</a> : string, <a href="#fld-ecerror.message">message</a> : string}
  datatype <a href="#type-curve">curve</a> = <a href="#con-p256">P256</a> | <a href="#con-p384">P384</a> | <a href="#con-p521">P521</a> | <a href="#con-secp256k1">Secp256k1</a>
  datatype <a href="#type-hash_alg">hash_alg</a> = <a href="#con-sha1">Sha1</a> | <a href="#con-sha224">Sha224</a> | <a href="#con-sha256">Sha256</a> | <a href="#con-sha384">Sha384</a> | <a href="#con-sha512">Sha512</a>
  datatype <a href="#type-ffdhe_group">ffdhe_group</a> = <a href="#con-ffdhe2048">Ffdhe2048</a> | <a href="#con-ffdhe3072">Ffdhe3072</a> | <a href="#con-ffdhe4096">Ffdhe4096</a>
  type <a href="#type-point">point</a> = {<a href="#fld-point.x">x</a> : IntInf.int, <a href="#fld-point.y">y</a> : IntInf.int}
  val <a href="#val-coordbytelen">coordByteLen</a> : curve -&gt; int
  val <a href="#val-curveorder">curveOrder</a> : curve -&gt; IntInf.int
  val <a href="#val-isoncurve">isOnCurve</a> : curve -&gt; point -&gt; bool
  val <a href="#val-decodepoint">decodePoint</a> : curve -&gt; Word8Vector.vector -&gt; point option
  val <a href="#val-encodepoint">encodePoint</a> : curve -&gt; {<a href="#fld-encodepoint.compressed">compressed</a> : bool} -&gt; point -&gt; Word8Vector.vector
  val <a href="#val-publicfromscalar">publicFromScalar</a> : curve -&gt; IntInf.int -&gt; point
  val <a href="#val-generatekey">generateKey</a> : CryptoRandom.source -&gt; curve -&gt; {<a href="#fld-generatekey.d">d</a> : IntInf.int, <a href="#fld-generatekey.pub">pub</a> : point}
  val <a href="#val-ecdh">ecdh</a> : curve -&gt; {<a href="#fld-ecdh.privatescalar">privateScalar</a> : IntInf.int, <a href="#fld-ecdh.peerpublicbytes">peerPublicBytes</a> : Word8Vector.vector} -&gt; Word8Vector.vector option
  val <a href="#val-ecdsasign">ecdsaSign</a> : {
    <a href="#fld-ecdsasign.curve">curve</a> : curve,
    <a href="#fld-ecdsasign.hash">hash</a> : hash_alg,
    <a href="#fld-ecdsasign.privatescalar">privateScalar</a> : IntInf.int,
    <a href="#fld-ecdsasign.message">message</a> : Word8Vector.vector
  } -&gt; {r : IntInf.int, s : IntInf.int}
  val <a href="#val-ecdsaverify">ecdsaVerify</a> : {
    <a href="#fld-ecdsaverify.curve">curve</a> : curve,
    <a href="#fld-ecdsaverify.hash">hash</a> : hash_alg,
    <a href="#fld-ecdsaverify.publicpoint">publicPoint</a> : point,
    <a href="#fld-ecdsaverify.message">message</a> : Word8Vector.vector,
    <a href="#fld-ecdsaverify.sigval">sigVal</a> : {r : IntInf.int, s : IntInf.int}
  } -&gt; bool
  val <a href="#val-ecdsasigtoraw">ecdsaSigToRaw</a> : curve -&gt; {<a href="#fld-ecdsasigtoraw.r">r</a> : IntInf.int, <a href="#fld-ecdsasigtoraw.s">s</a> : IntInf.int} -&gt; Word8Vector.vector
  val <a href="#val-ecdsasigfromraw">ecdsaSigFromRaw</a> : curve -&gt; Word8Vector.vector -&gt; {<a href="#fld-ecdsasigfromraw.r">r</a> : IntInf.int, <a href="#fld-ecdsasigfromraw.s">s</a> : IntInf.int} option
  val <a href="#val-ecdsasigtoder">ecdsaSigToDer</a> : {<a href="#fld-ecdsasigtoder.r">r</a> : IntInf.int, <a href="#fld-ecdsasigtoder.s">s</a> : IntInf.int} -&gt; Word8Vector.vector
  val <a href="#val-ecdsasigfromder">ecdsaSigFromDer</a> : Word8Vector.vector -&gt; {<a href="#fld-ecdsasigfromder.r">r</a> : IntInf.int, <a href="#fld-ecdsasigfromder.s">s</a> : IntInf.int} option
  val <a href="#val-x25519base">x25519Base</a> : Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-x25519">x25519</a> : {<a href="#fld-x25519.scalar32">scalar32</a> : Word8Vector.vector, <a href="#fld-x25519.peerpub32">peerPub32</a> : Word8Vector.vector} -&gt; Word8Vector.vector option
  val <a href="#val-x25519generatekey">x25519GenerateKey</a> : CryptoRandom.source -&gt; {<a href="#fld-x25519generatekey.privatekey">privateKey</a> : Word8Vector.vector, <a href="#fld-x25519generatekey.publickey">publicKey</a> : Word8Vector.vector}
  val <a href="#val-x448base">x448Base</a> : Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-x448">x448</a> : {<a href="#fld-x448.scalar56">scalar56</a> : Word8Vector.vector, <a href="#fld-x448.peerpub56">peerPub56</a> : Word8Vector.vector} -&gt; Word8Vector.vector option
  val <a href="#val-x448generatekey">x448GenerateKey</a> : CryptoRandom.source -&gt; {<a href="#fld-x448generatekey.privatekey">privateKey</a> : Word8Vector.vector, <a href="#fld-x448generatekey.publickey">publicKey</a> : Word8Vector.vector}
  val <a href="#val-ed25519publicfromseed">ed25519PublicFromSeed</a> : Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-ed25519generatekey">ed25519GenerateKey</a> : CryptoRandom.source -&gt; {<a href="#fld-ed25519generatekey.seed">seed</a> : Word8Vector.vector, <a href="#fld-ed25519generatekey.publickey">publicKey</a> : Word8Vector.vector}
  val <a href="#val-ed25519sign">ed25519Sign</a> : {<a href="#fld-ed25519sign.seed32">seed32</a> : Word8Vector.vector, <a href="#fld-ed25519sign.message">message</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-ed25519verify">ed25519Verify</a> : {<a href="#fld-ed25519verify.publickey32">publicKey32</a> : Word8Vector.vector, <a href="#fld-ed25519verify.message">message</a> : Word8Vector.vector, <a href="#fld-ed25519verify.signature64">signature64</a> : Word8Vector.vector} -&gt; bool
  val <a href="#val-ed25519ctxsign">ed25519CtxSign</a> : {<a href="#fld-ed25519ctxsign.seed32">seed32</a> : Word8Vector.vector, <a href="#fld-ed25519ctxsign.context">context</a> : Word8Vector.vector, <a href="#fld-ed25519ctxsign.prehash">prehash</a> : bool, <a href="#fld-ed25519ctxsign.message">message</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-ed25519ctxverify">ed25519CtxVerify</a> : {<a href="#fld-ed25519ctxverify.publickey32">publicKey32</a> : Word8Vector.vector, <a href="#fld-ed25519ctxverify.context">context</a> : Word8Vector.vector, <a href="#fld-ed25519ctxverify.prehash">prehash</a> : bool, <a href="#fld-ed25519ctxverify.message">message</a> : Word8Vector.vector, <a href="#fld-ed25519ctxverify.signature64">signature64</a> : Word8Vector.vector} -&gt; bool
  val <a href="#val-ed448publicfromseed">ed448PublicFromSeed</a> : Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-ed448generatekey">ed448GenerateKey</a> : CryptoRandom.source -&gt; {<a href="#fld-ed448generatekey.seed">seed</a> : Word8Vector.vector, <a href="#fld-ed448generatekey.publickey">publicKey</a> : Word8Vector.vector}
  val <a href="#val-ed448sign">ed448Sign</a> : {<a href="#fld-ed448sign.seed57">seed57</a> : Word8Vector.vector, <a href="#fld-ed448sign.context">context</a> : Word8Vector.vector, <a href="#fld-ed448sign.message">message</a> : Word8Vector.vector} -&gt; Word8Vector.vector
  val <a href="#val-ed448verify">ed448Verify</a> : {<a href="#fld-ed448verify.publickey57">publicKey57</a> : Word8Vector.vector, <a href="#fld-ed448verify.context">context</a> : Word8Vector.vector, <a href="#fld-ed448verify.message">message</a> : Word8Vector.vector, <a href="#fld-ed448verify.signature114">signature114</a> : Word8Vector.vector} -&gt; bool
  val <a href="#val-ffdhebytelen">ffdheByteLen</a> : ffdhe_group -&gt; int
  val <a href="#val-ffdhegeneratekey">ffdheGenerateKey</a> : CryptoRandom.source -&gt; ffdhe_group -&gt; {<a href="#fld-ffdhegeneratekey.privatekey">privateKey</a> : IntInf.int, <a href="#fld-ffdhegeneratekey.publickeybytes">publicKeyBytes</a> : Word8Vector.vector}
  val <a href="#val-ffdheagree">ffdheAgree</a> : ffdhe_group -&gt; {<a href="#fld-ffdheagree.privatekey">privateKey</a> : IntInf.int, <a href="#fld-ffdheagree.peerpublicbytes">peerPublicBytes</a> : Word8Vector.vector} -&gt; Word8Vector.vector option
end
</pre>

### <a name="exn-ecerror"></a>`EcError`

```sml
exception EcError of {code : string, message : string}
```

Raised on invalid points, scalars, keys, or curve parameters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ecerror.code"></a>`code` | `string` |  |
| <a name="fld-ecerror.message"></a>`message` | `string` |  |

### <a name="type-curve"></a>`curve`

```sml
datatype curve = P256 | P384 | P521 | Secp256k1
```

Short Weierstrass prime-field curves.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-p256"></a>`P256` |  |  |
| <a name="con-p384"></a>`P384` |  |  |
| <a name="con-p521"></a>`P521` |  |  |
| <a name="con-secp256k1"></a>`Secp256k1` |  |  |

### <a name="type-hash_alg"></a>`hash_alg`

```sml
datatype hash_alg = Sha1 | Sha224 | Sha256 | Sha384 | Sha512
```

Hash algorithms for RFC 6979 deterministic ECDSA nonce derivation.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-sha1"></a>`Sha1` |  |  |
| <a name="con-sha224"></a>`Sha224` |  |  |
| <a name="con-sha256"></a>`Sha256` |  |  |
| <a name="con-sha384"></a>`Sha384` |  |  |
| <a name="con-sha512"></a>`Sha512` |  |  |

### <a name="type-ffdhe_group"></a>`ffdhe_group`

```sml
datatype ffdhe_group = Ffdhe2048 | Ffdhe3072 | Ffdhe4096
```

RFC 7919 Finite-Field Diffie-Hellman groups (`ffdhe2048`/`3072`/`4096`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ffdhe2048"></a>`Ffdhe2048` |  |  |
| <a name="con-ffdhe3072"></a>`Ffdhe3072` |  |  |
| <a name="con-ffdhe4096"></a>`Ffdhe4096` |  |  |

### <a name="type-point"></a>`point`

```sml
type point = {x : IntInf.int, y : IntInf.int}
```

Affine non-infinity point `(x, y)` on a Weierstrass curve.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-point.x"></a>`x` | `IntInf.int` |  |
| <a name="fld-point.y"></a>`y` | `IntInf.int` |  |

## Weierstrass Curves (P-256, P-384, P-521, secp256k1)

### <a name="val-coordbytelen"></a>`coordByteLen`

```sml
val coordByteLen : curve -> int
```

`coordByteLen c` returns the fixed field element byte width (`32`, `48`, `66`, or `32`).

### <a name="val-curveorder"></a>`curveOrder`

```sml
val curveOrder : curve -> IntInf.int
```

`curveOrder c` returns the prime subgroup order `n` of `c`.

### <a name="val-isoncurve"></a>`isOnCurve`

```sml
val isOnCurve : curve -> point -> bool
```

`isOnCurve c pt` verifies `0 <= x, y < p` and `y^2 = x^3 + a*x + b (mod p)`.

### <a name="val-decodepoint"></a>`decodePoint`

```sml
val decodePoint : curve -> Word8Vector.vector -> point option
```

`decodePoint c bytes` decodes a SEC 1 uncompressed (`0x04`) or compressed (`0x02`/`0x03`) point and validates [`isOnCurve`](#val-isoncurve).

### <a name="val-encodepoint"></a>`encodePoint`

```sml
val encodePoint : curve -> {compressed : bool} -> point -> Word8Vector.vector
```

`encodePoint c {compressed} pt` encodes `pt` as SEC 1 uncompressed or compressed bytes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodepoint.compressed"></a>`compressed` | `bool` |  |

### <a name="val-publicfromscalar"></a>`publicFromScalar`

```sml
val publicFromScalar : curve -> IntInf.int -> point
```

`publicFromScalar c d` computes `d * G` on `c` (verifying `1 <= d < n`).

### <a name="val-generatekey"></a>`generateKey`

```sml
val generateKey : CryptoRandom.source -> curve -> {d : IntInf.int, pub : point}
```

`generateKey rng c` generates a uniform EC private scalar `d in [1, n - 1]` and its public point.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-generatekey.d"></a>`d` | `IntInf.int` |  |
| <a name="fld-generatekey.pub"></a>`pub` | `point` |  |

### <a name="val-ecdh"></a>`ecdh`

```sml
val ecdh : curve -> {privateScalar : IntInf.int, peerPublicBytes : Word8Vector.vector} -> Word8Vector.vector option
```

`ecdh c {privateScalar, peerPublicBytes}` performs NIST SP 800-56A ECDH, returning fixed-width `x`\-coordinate bytes or `NONE`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ecdh.privatescalar"></a>`privateScalar` | `IntInf.int` |  |
| <a name="fld-ecdh.peerpublicbytes"></a>`peerPublicBytes` | `Word8Vector.vector` |  |

### <a name="val-ecdsasign"></a>`ecdsaSign`

```sml
val ecdsaSign : {
  curve : curve,
  hash : hash_alg,
  privateScalar : IntInf.int,
  message : Word8Vector.vector
} -> {r : IntInf.int, s : IntInf.int}
```

`ecdsaSign {curve, hash, privateScalar, message}` computes a deterministic RFC 6979 ECDSA signature `{r, s}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ecdsasign.curve"></a>`curve` | `curve` |  |
| <a name="fld-ecdsasign.hash"></a>`hash` | `hash_alg` |  |
| <a name="fld-ecdsasign.privatescalar"></a>`privateScalar` | `IntInf.int` |  |
| <a name="fld-ecdsasign.message"></a>`message` | `Word8Vector.vector` |  |

### <a name="val-ecdsaverify"></a>`ecdsaVerify`

```sml
val ecdsaVerify : {
  curve : curve,
  hash : hash_alg,
  publicPoint : point,
  message : Word8Vector.vector,
  sigVal : {r : IntInf.int, s : IntInf.int}
} -> bool
```

`ecdsaVerify {curve, hash, publicPoint, message, sigVal}` verifies an ECDSA signature `{r, s}` (rejecting `r` or `s` outside `[1, n - 1]`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ecdsaverify.curve"></a>`curve` | `curve` |  |
| <a name="fld-ecdsaverify.hash"></a>`hash` | `hash_alg` |  |
| <a name="fld-ecdsaverify.publicpoint"></a>`publicPoint` | `point` |  |
| <a name="fld-ecdsaverify.message"></a>`message` | `Word8Vector.vector` |  |
| <a name="fld-ecdsaverify.sigval"></a>`sigVal` | `{r : IntInf.int, s : IntInf.int}` |  |

### <a name="val-ecdsasigtoraw"></a>`ecdsaSigToRaw`

```sml
val ecdsaSigToRaw : curve -> {r : IntInf.int, s : IntInf.int} -> Word8Vector.vector
```

`ecdsaSigToRaw c {r, s}` encodes `{r, s}` as fixed-width `r || s` (XMLDSig / JWS).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ecdsasigtoraw.r"></a>`r` | `IntInf.int` |  |
| <a name="fld-ecdsasigtoraw.s"></a>`s` | `IntInf.int` |  |

### <a name="val-ecdsasigfromraw"></a>`ecdsaSigFromRaw`

```sml
val ecdsaSigFromRaw : curve -> Word8Vector.vector -> {r : IntInf.int, s : IntInf.int} option
```

`ecdsaSigFromRaw c raw` decodes fixed-width `r || s`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ecdsasigfromraw.r"></a>`r` | `IntInf.int` |  |
| <a name="fld-ecdsasigfromraw.s"></a>`s` | `IntInf.int` |  |

### <a name="val-ecdsasigtoder"></a>`ecdsaSigToDer`

```sml
val ecdsaSigToDer : {r : IntInf.int, s : IntInf.int} -> Word8Vector.vector
```

`ecdsaSigToDer {r, s}` encodes `{r, s}` as canonical X.690 DER `SEQUENCE { INTEGER r, INTEGER s }` (X.509 / TLS).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ecdsasigtoder.r"></a>`r` | `IntInf.int` |  |
| <a name="fld-ecdsasigtoder.s"></a>`s` | `IntInf.int` |  |

### <a name="val-ecdsasigfromder"></a>`ecdsaSigFromDer`

```sml
val ecdsaSigFromDer : Word8Vector.vector -> {r : IntInf.int, s : IntInf.int} option
```

`ecdsaSigFromDer der` strictly parses canonical DER `Ecdsa-Sig-Value`, rejecting negative/zero/overpadded integers and trailing bytes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ecdsasigfromder.r"></a>`r` | `IntInf.int` |  |
| <a name="fld-ecdsasigfromder.s"></a>`s` | `IntInf.int` |  |

## Montgomery XDH: RFC 7748 X25519 and X448

### <a name="val-x25519base"></a>`x25519Base`

```sml
val x25519Base : Word8Vector.vector -> Word8Vector.vector
```

`x25519Base scalar32` computes the 32-byte X25519 public key `X25519(scalar32, 9)`.

### <a name="val-x25519"></a>`x25519`

```sml
val x25519 : {scalar32 : Word8Vector.vector, peerPub32 : Word8Vector.vector} -> Word8Vector.vector option
```

`x25519 {scalar32, peerPub32}` computes the 32-byte RFC 7748 X25519 shared secret, returning `NONE` if the output is all-zero (low-order peer point!).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-x25519.scalar32"></a>`scalar32` | `Word8Vector.vector` |  |
| <a name="fld-x25519.peerpub32"></a>`peerPub32` | `Word8Vector.vector` |  |

### <a name="val-x25519generatekey"></a>`x25519GenerateKey`

```sml
val x25519GenerateKey : CryptoRandom.source -> {privateKey : Word8Vector.vector, publicKey : Word8Vector.vector}
```

`x25519GenerateKey rng` generates a fresh 32-byte X25519 keypair `{privateKey, publicKey}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-x25519generatekey.privatekey"></a>`privateKey` | `Word8Vector.vector` |  |
| <a name="fld-x25519generatekey.publickey"></a>`publicKey` | `Word8Vector.vector` |  |

### <a name="val-x448base"></a>`x448Base`

```sml
val x448Base : Word8Vector.vector -> Word8Vector.vector
```

`x448Base scalar56` computes the 56-byte X448 public key `X448(scalar56, 5)`.

### <a name="val-x448"></a>`x448`

```sml
val x448 : {scalar56 : Word8Vector.vector, peerPub56 : Word8Vector.vector} -> Word8Vector.vector option
```

`x448 {scalar56, peerPub56}` computes the 56-byte RFC 7748 X448 shared secret, returning `NONE` if all-zero.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-x448.scalar56"></a>`scalar56` | `Word8Vector.vector` |  |
| <a name="fld-x448.peerpub56"></a>`peerPub56` | `Word8Vector.vector` |  |

### <a name="val-x448generatekey"></a>`x448GenerateKey`

```sml
val x448GenerateKey : CryptoRandom.source -> {privateKey : Word8Vector.vector, publicKey : Word8Vector.vector}
```

`x448GenerateKey rng` generates a fresh 56-byte X448 keypair `{privateKey, publicKey}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-x448generatekey.privatekey"></a>`privateKey` | `Word8Vector.vector` |  |
| <a name="fld-x448generatekey.publickey"></a>`publicKey` | `Word8Vector.vector` |  |

## Twisted Edwards EdDSA: RFC 8032 Ed25519 and Ed448

### <a name="val-ed25519publicfromseed"></a>`ed25519PublicFromSeed`

```sml
val ed25519PublicFromSeed : Word8Vector.vector -> Word8Vector.vector
```

`ed25519PublicFromSeed seed32` derives the 32-byte Ed25519 public key from 32-byte private seed `seed32`.

### <a name="val-ed25519generatekey"></a>`ed25519GenerateKey`

```sml
val ed25519GenerateKey : CryptoRandom.source -> {seed : Word8Vector.vector, publicKey : Word8Vector.vector}
```

`ed25519GenerateKey rng` generates a fresh 32-byte Ed25519 keypair `{seed, publicKey}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ed25519generatekey.seed"></a>`seed` | `Word8Vector.vector` |  |
| <a name="fld-ed25519generatekey.publickey"></a>`publicKey` | `Word8Vector.vector` |  |

### <a name="val-ed25519sign"></a>`ed25519Sign`

```sml
val ed25519Sign : {seed32 : Word8Vector.vector, message : Word8Vector.vector} -> Word8Vector.vector
```

`ed25519Sign {seed32, message}` produces a deterministic 64-byte RFC 8032 PureEdDSA Ed25519 signature.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ed25519sign.seed32"></a>`seed32` | `Word8Vector.vector` |  |
| <a name="fld-ed25519sign.message"></a>`message` | `Word8Vector.vector` |  |

### <a name="val-ed25519verify"></a>`ed25519Verify`

```sml
val ed25519Verify : {publicKey32 : Word8Vector.vector, message : Word8Vector.vector, signature64 : Word8Vector.vector} -> bool
```

`ed25519Verify {publicKey32, message, signature64}` verifies an Ed25519 signature strictly enforcing canonical `R`, canonical `A`, and `S < L`.

**Example** `let val kp = Ec.ed25519GenerateKey (CryptoRandom.drbgFromSeed (Byte.stringToBytes "ed")) val m = Byte.stringToBytes "hi" val s = Ec.ed25519Sign {seed32 = #seed kp, message = m} in Ec.ed25519Verify {publicKey32 = #publicKey kp, message = m, signature64 = s} end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ed25519verify.publickey32"></a>`publicKey32` | `Word8Vector.vector` |  |
| <a name="fld-ed25519verify.message"></a>`message` | `Word8Vector.vector` |  |
| <a name="fld-ed25519verify.signature64"></a>`signature64` | `Word8Vector.vector` |  |

### <a name="val-ed25519ctxsign"></a>`ed25519CtxSign`

```sml
val ed25519CtxSign : {seed32 : Word8Vector.vector, context : Word8Vector.vector, prehash : bool, message : Word8Vector.vector} -> Word8Vector.vector
```

`ed25519CtxSign {seed32, context, prehash, message}` signs under RFC 8032 `Ed25519ctx` (`prehash = false`) or `Ed25519ph` (`prehash = true`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ed25519ctxsign.seed32"></a>`seed32` | `Word8Vector.vector` |  |
| <a name="fld-ed25519ctxsign.context"></a>`context` | `Word8Vector.vector` |  |
| <a name="fld-ed25519ctxsign.prehash"></a>`prehash` | `bool` |  |
| <a name="fld-ed25519ctxsign.message"></a>`message` | `Word8Vector.vector` |  |

### <a name="val-ed25519ctxverify"></a>`ed25519CtxVerify`

```sml
val ed25519CtxVerify : {publicKey32 : Word8Vector.vector, context : Word8Vector.vector, prehash : bool, message : Word8Vector.vector, signature64 : Word8Vector.vector} -> bool
```

`ed25519CtxVerify {publicKey32, context, prehash, message, signature64}` verifies an `Ed25519ctx` or `Ed25519ph` signature.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ed25519ctxverify.publickey32"></a>`publicKey32` | `Word8Vector.vector` |  |
| <a name="fld-ed25519ctxverify.context"></a>`context` | `Word8Vector.vector` |  |
| <a name="fld-ed25519ctxverify.prehash"></a>`prehash` | `bool` |  |
| <a name="fld-ed25519ctxverify.message"></a>`message` | `Word8Vector.vector` |  |
| <a name="fld-ed25519ctxverify.signature64"></a>`signature64` | `Word8Vector.vector` |  |

### <a name="val-ed448publicfromseed"></a>`ed448PublicFromSeed`

```sml
val ed448PublicFromSeed : Word8Vector.vector -> Word8Vector.vector
```

`ed448PublicFromSeed seed57` derives the 57-byte Ed448 public key from 57-byte private seed `seed57`.

### <a name="val-ed448generatekey"></a>`ed448GenerateKey`

```sml
val ed448GenerateKey : CryptoRandom.source -> {seed : Word8Vector.vector, publicKey : Word8Vector.vector}
```

`ed448GenerateKey rng` generates a fresh 57-byte Ed448 keypair `{seed, publicKey}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ed448generatekey.seed"></a>`seed` | `Word8Vector.vector` |  |
| <a name="fld-ed448generatekey.publickey"></a>`publicKey` | `Word8Vector.vector` |  |

### <a name="val-ed448sign"></a>`ed448Sign`

```sml
val ed448Sign : {seed57 : Word8Vector.vector, context : Word8Vector.vector, message : Word8Vector.vector} -> Word8Vector.vector
```

`ed448Sign {seed57, context, message}` produces a deterministic 114-byte RFC 8032 Ed448 signature (empty `context` for Pure Ed448).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ed448sign.seed57"></a>`seed57` | `Word8Vector.vector` |  |
| <a name="fld-ed448sign.context"></a>`context` | `Word8Vector.vector` |  |
| <a name="fld-ed448sign.message"></a>`message` | `Word8Vector.vector` |  |

### <a name="val-ed448verify"></a>`ed448Verify`

```sml
val ed448Verify : {publicKey57 : Word8Vector.vector, context : Word8Vector.vector, message : Word8Vector.vector, signature114 : Word8Vector.vector} -> bool
```

`ed448Verify {publicKey57, context, message, signature114}` strictly verifies a 114-byte RFC 8032 Ed448 signature.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ed448verify.publickey57"></a>`publicKey57` | `Word8Vector.vector` |  |
| <a name="fld-ed448verify.context"></a>`context` | `Word8Vector.vector` |  |
| <a name="fld-ed448verify.message"></a>`message` | `Word8Vector.vector` |  |
| <a name="fld-ed448verify.signature114"></a>`signature114` | `Word8Vector.vector` |  |

## RFC 7919 FFDHE

### <a name="val-ffdhebytelen"></a>`ffdheByteLen`

```sml
val ffdheByteLen : ffdhe_group -> int
```

`ffdheByteLen g` returns the modulus byte length (`256`, `384`, or `512`).

### <a name="val-ffdhegeneratekey"></a>`ffdheGenerateKey`

```sml
val ffdheGenerateKey : CryptoRandom.source -> ffdhe_group -> {privateKey : IntInf.int, publicKeyBytes : Word8Vector.vector}
```

`ffdheGenerateKey rng g` generates an ephemeral FFDHE keypair `{privateKey, publicKeyBytes}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ffdhegeneratekey.privatekey"></a>`privateKey` | `IntInf.int` |  |
| <a name="fld-ffdhegeneratekey.publickeybytes"></a>`publicKeyBytes` | `Word8Vector.vector` |  |

### <a name="val-ffdheagree"></a>`ffdheAgree`

```sml
val ffdheAgree : ffdhe_group -> {privateKey : IntInf.int, peerPublicBytes : Word8Vector.vector} -> Word8Vector.vector option
```

`ffdheAgree g {privateKey, peerPublicBytes}` validates `2 <= Y <= p - 2` and returns the fixed-width shared secret bytes, or `NONE`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ffdheagree.privatekey"></a>`privateKey` | `IntInf.int` |  |
| <a name="fld-ffdheagree.peerpublicbytes"></a>`peerPublicBytes` | `Word8Vector.vector` |  |

---

<sub>Generated by runedoc from lib/crypto/ec\_sig.sml; do not edit.</sub>
