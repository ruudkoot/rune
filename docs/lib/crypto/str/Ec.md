# structure Ec

[Cryptographic Primitives](../README.md) &rsaquo; Cryptography &rsaquo; [Structures](../structures.md) &rsaquo; **Ec**

|  |  |
| --- | --- |
| Signature | [`EC`](../sig/EC.md) |
| Status | required |
| Members | 38 |
| Tests | not listed |
| Source | [lib/crypto/ec.sml](../../../../lib/crypto/ec.sml) |

## Synopsis

```sml
structure Ec :> EC
```

Ec: Jacobian-projective NIST P-256/P-384/P-521/secp256k1 (ECDSA RFC 6979 &amp;
ECDH), RFC 7748 X25519/X448 Montgomery ladder, RFC 8032 Ed25519/Ed448
Twisted Edwards, and RFC 7919 FFDHE (docs/plans/lib/pki.md, M3).

## Members

What each means is on [`EC`](../sig/EC.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`curve`](../sig/EC.md#type-curve) | `P256` &#124; `P384` &#124; `P521` &#124; `Secp256k1` |
| datatype | [`ffdhe_group`](../sig/EC.md#type-ffdhe_group) | `Ffdhe2048` &#124; `Ffdhe3072` &#124; `Ffdhe4096` |
| datatype | [`hash_alg`](../sig/EC.md#type-hash_alg) | `Sha1` &#124; `Sha224` &#124; `Sha256` &#124; `Sha384` &#124; `Sha512` |
| type | [`point`](../sig/EC.md#type-point) | `{x : IntInf.int, y : IntInf.int}` |
| exception | [`EcError`](../sig/EC.md#exn-ecerror) | `of {code : string, message : string}` |
| val | [`coordByteLen`](../sig/EC.md#val-coordbytelen) | `curve -> int` |
| val | [`curveOrder`](../sig/EC.md#val-curveorder) | `curve -> IntInf.int` |
| val | [`decodePoint`](../sig/EC.md#val-decodepoint) | `curve -> Word8Vector.vector -> point option` |
| val | [`ecdh`](../sig/EC.md#val-ecdh) | `curve -> {peerPublicBytes : Word8Vector.vector, privateScalar : IntInf.int} -> Word8Vector.vector option` |
| val | [`ecdsaSigFromDer`](../sig/EC.md#val-ecdsasigfromder) | `Word8Vector.vector -> {r : IntInf.int, s : IntInf.int} option` |
| val | [`ecdsaSigFromRaw`](../sig/EC.md#val-ecdsasigfromraw) | `curve -> Word8Vector.vector -> {r : IntInf.int, s : IntInf.int} option` |
| val | [`ecdsaSigToDer`](../sig/EC.md#val-ecdsasigtoder) | `{r : IntInf.int, s : IntInf.int} -> Word8Vector.vector` |
| val | [`ecdsaSigToRaw`](../sig/EC.md#val-ecdsasigtoraw) | `curve -> {r : IntInf.int, s : IntInf.int} -> Word8Vector.vector` |
| val | [`ecdsaSign`](../sig/EC.md#val-ecdsasign) | `{curve : curve, hash : hash_alg, message : Word8Vector.vector, privateScalar : IntInf.int} -> {r : IntInf.int, s : IntInf.int}` |
| val | [`ecdsaVerify`](../sig/EC.md#val-ecdsaverify) | `{curve : curve, hash : hash_alg, message : Word8Vector.vector, publicPoint : point, sigVal : {r : IntInf.int, s : IntInf.int}} -> bool` |
| val | [`ed25519CtxSign`](../sig/EC.md#val-ed25519ctxsign) | `{context : Word8Vector.vector, message : Word8Vector.vector, prehash : bool, seed32 : Word8Vector.vector} -> Word8Vector.vector` |
| val | [`ed25519CtxVerify`](../sig/EC.md#val-ed25519ctxverify) | `{context : Word8Vector.vector, message : Word8Vector.vector, prehash : bool, publicKey32 : Word8Vector.vector, signature64 : Word8Vector.vector} -> bool` |
| val | [`ed25519GenerateKey`](../sig/EC.md#val-ed25519generatekey) | `CryptoRandom.source -> {publicKey : Word8Vector.vector, seed : Word8Vector.vector}` |
| val | [`ed25519PublicFromSeed`](../sig/EC.md#val-ed25519publicfromseed) | `Word8Vector.vector -> Word8Vector.vector` |
| val | [`ed25519Sign`](../sig/EC.md#val-ed25519sign) | `{message : Word8Vector.vector, seed32 : Word8Vector.vector} -> Word8Vector.vector` |
| val | [`ed25519Verify`](../sig/EC.md#val-ed25519verify) | `{message : Word8Vector.vector, publicKey32 : Word8Vector.vector, signature64 : Word8Vector.vector} -> bool` |
| val | [`ed448GenerateKey`](../sig/EC.md#val-ed448generatekey) | `CryptoRandom.source -> {publicKey : Word8Vector.vector, seed : Word8Vector.vector}` |
| val | [`ed448PublicFromSeed`](../sig/EC.md#val-ed448publicfromseed) | `Word8Vector.vector -> Word8Vector.vector` |
| val | [`ed448Sign`](../sig/EC.md#val-ed448sign) | `{context : Word8Vector.vector, message : Word8Vector.vector, seed57 : Word8Vector.vector} -> Word8Vector.vector` |
| val | [`ed448Verify`](../sig/EC.md#val-ed448verify) | `{context : Word8Vector.vector, message : Word8Vector.vector, publicKey57 : Word8Vector.vector, signature114 : Word8Vector.vector} -> bool` |
| val | [`encodePoint`](../sig/EC.md#val-encodepoint) | `curve -> {compressed : bool} -> point -> Word8Vector.vector` |
| val | [`ffdheAgree`](../sig/EC.md#val-ffdheagree) | `ffdhe_group -> {peerPublicBytes : Word8Vector.vector, privateKey : IntInf.int} -> Word8Vector.vector option` |
| val | [`ffdheByteLen`](../sig/EC.md#val-ffdhebytelen) | `ffdhe_group -> int` |
| val | [`ffdheGenerateKey`](../sig/EC.md#val-ffdhegeneratekey) | `CryptoRandom.source -> ffdhe_group -> {privateKey : IntInf.int, publicKeyBytes : Word8Vector.vector}` |
| val | [`generateKey`](../sig/EC.md#val-generatekey) | `CryptoRandom.source -> curve -> {d : IntInf.int, pub : point}` |
| val | [`isOnCurve`](../sig/EC.md#val-isoncurve) | `curve -> point -> bool` |
| val | [`publicFromScalar`](../sig/EC.md#val-publicfromscalar) | `curve -> IntInf.int -> point` |
| val | [`x25519`](../sig/EC.md#val-x25519) | `{peerPub32 : Word8Vector.vector, scalar32 : Word8Vector.vector} -> Word8Vector.vector option` |
| val | [`x25519Base`](../sig/EC.md#val-x25519base) | `Word8Vector.vector -> Word8Vector.vector` |
| val | [`x25519GenerateKey`](../sig/EC.md#val-x25519generatekey) | `CryptoRandom.source -> {privateKey : Word8Vector.vector, publicKey : Word8Vector.vector}` |
| val | [`x448`](../sig/EC.md#val-x448) | `{peerPub56 : Word8Vector.vector, scalar56 : Word8Vector.vector} -> Word8Vector.vector option` |
| val | [`x448Base`](../sig/EC.md#val-x448base) | `Word8Vector.vector -> Word8Vector.vector` |
| val | [`x448GenerateKey`](../sig/EC.md#val-x448generatekey) | `CryptoRandom.source -> {privateKey : Word8Vector.vector, publicKey : Word8Vector.vector}` |

---

<sub>Generated by runedoc from lib/crypto/ec.sml; do not edit.</sub>
