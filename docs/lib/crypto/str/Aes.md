# structure Aes

[Cryptographic Primitives](../README.md) &rsaquo; Cryptography &rsaquo; [Structures](../structures.md) &rsaquo; **Aes**

|  |  |
| --- | --- |
| Signature | [`AES`](../sig/AES.md) |
| Status | required |
| Members | 35 |
| Tests | not listed |
| Source | [lib/crypto/aes.sml](../../../../lib/crypto/aes.sml) |

## Synopsis

```sml
structure Aes :> AES
```

Aes: Pure Standard ML FIPS 197 AES-128/192/256 with 32-bit T-tables,
ECB/CBC/CTR-BE/CTR-LE, constant-time PKCS\#7 unpad, W3C XML Enc 1.1 pad,
NIST SP 800-38D GCM (4-bit Shoup GHASH), RFC 3610 CCM/CCM\_8, and RFC 3394 /
5649 AES Key Wrap (docs/plans/lib/pki.md, M2).

Note: Table-driven AES trades cache-timing isolation for \~5-10x speed in
Rune's managed VM; AEAD tag checks and PKCS\#7 unpadding remain constant-time.

## Members

What each means is on [`AES`](../sig/AES.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`cbc_state`](../sig/AES.md#type-cbc_state) | *a type of its own* |
| type | [`gcm_key`](../sig/AES.md#type-gcm_key) | *a type of its own* |
| type | [`key`](../sig/AES.md#type-key) | *a type of its own* |
| exception | [`AesError`](../sig/AES.md#exn-aeserror) | `of {code : string, message : string}` |
| val | [`cbcDecrypt`](../sig/AES.md#val-cbcdecrypt) | `{data : Word8Vector.vector, iv : Word8Vector.vector, key : key} -> Word8Vector.vector` |
| val | [`cbcDecryptBlocks`](../sig/AES.md#val-cbcdecryptblocks) | `cbc_state * Word8VectorSlice.slice -> Word8Vector.vector` |
| val | [`cbcDecryptPkcs7`](../sig/AES.md#val-cbcdecryptpkcs7) | `{data : Word8Vector.vector, iv : Word8Vector.vector, key : key} -> Word8Vector.vector` |
| val | [`cbcDecryptW3cPad`](../sig/AES.md#val-cbcdecryptw3cpad) | `{data : Word8Vector.vector, iv : Word8Vector.vector, key : key} -> Word8Vector.vector` |
| val | [`cbcEncrypt`](../sig/AES.md#val-cbcencrypt) | `{data : Word8Vector.vector, iv : Word8Vector.vector, key : key} -> Word8Vector.vector` |
| val | [`cbcEncryptBlocks`](../sig/AES.md#val-cbcencryptblocks) | `cbc_state * Word8VectorSlice.slice -> Word8Vector.vector` |
| val | [`cbcEncryptPkcs7`](../sig/AES.md#val-cbcencryptpkcs7) | `{data : Word8Vector.vector, iv : Word8Vector.vector, key : key} -> Word8Vector.vector` |
| val | [`cbcEncryptW3cPad`](../sig/AES.md#val-cbcencryptw3cpad) | `{data : Word8Vector.vector, iv : Word8Vector.vector, key : key, padBytes : Word8Vector.vector} -> Word8Vector.vector` |
| val | [`cbcEncryptZeroPad`](../sig/AES.md#val-cbcencryptzeropad) | `{data : Word8Vector.vector, iv : Word8Vector.vector, key : key} -> Word8Vector.vector` |
| val | [`ccmDecrypt`](../sig/AES.md#val-ccmdecrypt) | `{aad : Word8Vector.vector, ciphertext : Word8Vector.vector, key : key, nonce : Word8Vector.vector, tag : Word8Vector.vector} -> Word8Vector.vector` |
| val | [`ccmEncrypt`](../sig/AES.md#val-ccmencrypt) | `{aad : Word8Vector.vector, key : key, nonce : Word8Vector.vector, plaintext : Word8Vector.vector, tagLen : int} -> {ciphertext : Word8Vector.vector, tag : Word8Vector.vector}` |
| val | [`ctrCryptBE`](../sig/AES.md#val-ctrcryptbe) | `{data : Word8Vector.vector, iv16 : Word8Vector.vector, key : key} -> Word8Vector.vector` |
| val | [`ctrCryptLE`](../sig/AES.md#val-ctrcryptle) | `{data : Word8Vector.vector, initialCounter : IntInf.int, key : key} -> Word8Vector.vector` |
| val | [`decryptBlock`](../sig/AES.md#val-decryptblock) | `key * Word8Vector.vector -> Word8Vector.vector` |
| val | [`decryptBlockInto`](../sig/AES.md#val-decryptblockinto) | `key * Word8Array.array * Word8Array.array -> unit` |
| val | [`ecbDecrypt`](../sig/AES.md#val-ecbdecrypt) | `{data : Word8Vector.vector, key : key} -> Word8Vector.vector` |
| val | [`ecbEncrypt`](../sig/AES.md#val-ecbencrypt) | `{data : Word8Vector.vector, key : key} -> Word8Vector.vector` |
| val | [`ecbEncryptZeroPad`](../sig/AES.md#val-ecbencryptzeropad) | `{data : Word8Vector.vector, key : key} -> Word8Vector.vector` |
| val | [`encryptBlock`](../sig/AES.md#val-encryptblock) | `key * Word8Vector.vector -> Word8Vector.vector` |
| val | [`encryptBlockInto`](../sig/AES.md#val-encryptblockinto) | `key * Word8Array.array * Word8Array.array -> unit` |
| val | [`expandGcmKey`](../sig/AES.md#val-expandgcmkey) | `key -> gcm_key` |
| val | [`expandKey`](../sig/AES.md#val-expandkey) | `Word8Vector.vector -> key` |
| val | [`gcmDecrypt`](../sig/AES.md#val-gcmdecrypt) | `{aad : Word8Vector.vector, ciphertext : Word8Vector.vector, iv : Word8Vector.vector, key : key, tag : Word8Vector.vector} -> Word8Vector.vector` |
| val | [`gcmDecryptWith`](../sig/AES.md#val-gcmdecryptwith) | `{aad : Word8Vector.vector, ciphertext : Word8Vector.vector, gcmKey : gcm_key, iv : Word8Vector.vector, tag : Word8Vector.vector} -> Word8Vector.vector` |
| val | [`gcmEncrypt`](../sig/AES.md#val-gcmencrypt) | `{aad : Word8Vector.vector, iv : Word8Vector.vector, key : key, plaintext : Word8Vector.vector} -> {ciphertext : Word8Vector.vector, tag : Word8Vector.vector}` |
| val | [`gcmEncryptWith`](../sig/AES.md#val-gcmencryptwith) | `{aad : Word8Vector.vector, gcmKey : gcm_key, iv : Word8Vector.vector, plaintext : Word8Vector.vector} -> {ciphertext : Word8Vector.vector, tag : Word8Vector.vector}` |
| val | [`keyUnwrap`](../sig/AES.md#val-keyunwrap) | `{ciphertext : Word8Vector.vector, kek : key} -> Word8Vector.vector` |
| val | [`keyUnwrapPad`](../sig/AES.md#val-keyunwrappad) | `{ciphertext : Word8Vector.vector, kek : key} -> Word8Vector.vector` |
| val | [`keyWrap`](../sig/AES.md#val-keywrap) | `{kek : key, plaintext : Word8Vector.vector} -> Word8Vector.vector` |
| val | [`keyWrapPad`](../sig/AES.md#val-keywrappad) | `{kek : key, plaintext : Word8Vector.vector} -> Word8Vector.vector` |
| val | [`newCbcState`](../sig/AES.md#val-newcbcstate) | `{iv : Word8Vector.vector, key : key} -> cbc_state` |

---

<sub>Generated by runedoc from lib/crypto/aes.sml; do not edit.</sub>
