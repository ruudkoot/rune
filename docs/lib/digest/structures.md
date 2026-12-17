# Structures and what they implement

[Digests](README.md)

Every public structure of the library, with the signature it says it implements. Each has a page of
its own, which shows its members with the types it gives them; the signature's page says what they
mean. A signature of *none* means that no signature of the library names the structure: its own page
is then the only place it is described. *in* before a signature means that the signature of the
structure around it specifies this one.

`:>` before a signature means that the source seals the structure with it, so that its types are its
own; `:` that it matches it, which the test suite checks. Either way a program sees the members that
the signature names and no others.

| Structure |  | Signature | Realisations |  | Source |
| --- | --- | --- | --- | --- | --- |
| [`Blake2b`](str/Blake2b.md) | :> | [`BLAKE2`](sig/BLAKE2.md) |  |  | [lib/digest/blake2.sml](../../../lib/digest/blake2.sml) |
| [`Blake2b256`](str/Blake2b256.md) | :> | [`DIGEST`](sig/DIGEST.md) |  |  | [lib/digest/blake2.sml](../../../lib/digest/blake2.sml) |
| [`Blake2b512`](str/Blake2b512.md) | :> | [`DIGEST`](sig/DIGEST.md) |  |  | [lib/digest/blake2.sml](../../../lib/digest/blake2.sml) |
| [`Blake2s`](str/Blake2s.md) | :> | [`BLAKE2`](sig/BLAKE2.md) |  |  | [lib/digest/blake2.sml](../../../lib/digest/blake2.sml) |
| [`Blake2s256`](str/Blake2s256.md) | :> | [`DIGEST`](sig/DIGEST.md) |  |  | [lib/digest/blake2.sml](../../../lib/digest/blake2.sml) |
| [`ConstantTime`](str/ConstantTime.md) | :> | [`CONSTANT_TIME`](sig/CONSTANT_TIME.md) |  |  | [lib/digest/constant\_time.sml](../../../lib/digest/constant_time.sml) |
| [`Fnv1a`](str/Fnv1a.md) | :> | [`FNV1A`](sig/FNV1A.md) |  |  | [lib/digest/fnv1a.sml](../../../lib/digest/fnv1a.sml) |
| [`HkdfSha256`](str/HkdfSha256.md) | : | [`HKDF`](sig/HKDF.md) |  | an application of `HkdfFn` | [lib/digest/hkdf\_fn.sml](../../../lib/digest/hkdf_fn.sml) |
| [`HkdfSha384`](str/HkdfSha384.md) | : | [`HKDF`](sig/HKDF.md) |  | an application of `HkdfFn` | [lib/digest/hkdf\_fn.sml](../../../lib/digest/hkdf_fn.sml) |
| [`HkdfSha512`](str/HkdfSha512.md) | : | [`HKDF`](sig/HKDF.md) |  | an application of `HkdfFn` | [lib/digest/hkdf\_fn.sml](../../../lib/digest/hkdf_fn.sml) |
| [`HmacMd5`](str/HmacMd5.md) | : | [`HMAC`](sig/HMAC.md) |  | an application of `HmacFn` | [lib/digest/hmac\_fn.sml](../../../lib/digest/hmac_fn.sml) |
| [`HmacSha1`](str/HmacSha1.md) | : | [`HMAC`](sig/HMAC.md) |  | an application of `HmacFn` | [lib/digest/hmac\_fn.sml](../../../lib/digest/hmac_fn.sml) |
| [`HmacSha224`](str/HmacSha224.md) | : | [`HMAC`](sig/HMAC.md) |  | an application of `HmacFn` | [lib/digest/hmac\_fn.sml](../../../lib/digest/hmac_fn.sml) |
| [`HmacSha256`](str/HmacSha256.md) | : | [`HMAC`](sig/HMAC.md) |  | an application of `HmacFn` | [lib/digest/hmac\_fn.sml](../../../lib/digest/hmac_fn.sml) |
| [`HmacSha384`](str/HmacSha384.md) | : | [`HMAC`](sig/HMAC.md) |  | an application of `HmacFn` | [lib/digest/hmac\_fn.sml](../../../lib/digest/hmac_fn.sml) |
| [`HmacSha3_256`](str/HmacSha3_256.md) | : | [`HMAC`](sig/HMAC.md) |  | an application of `HmacFn` | [lib/digest/hmac\_fn.sml](../../../lib/digest/hmac_fn.sml) |
| [`HmacSha3_512`](str/HmacSha3_512.md) | : | [`HMAC`](sig/HMAC.md) |  | an application of `HmacFn` | [lib/digest/hmac\_fn.sml](../../../lib/digest/hmac_fn.sml) |
| [`HmacSha512`](str/HmacSha512.md) | : | [`HMAC`](sig/HMAC.md) |  | an application of `HmacFn` | [lib/digest/hmac\_fn.sml](../../../lib/digest/hmac_fn.sml) |
| [`Md5`](str/Md5.md) | :> | [`DIGEST`](sig/DIGEST.md) |  |  | [lib/digest/md5.sml](../../../lib/digest/md5.sml) |
| [`Murmur2`](str/Murmur2.md) | :> | [`MURMUR2`](sig/MURMUR2.md) |  |  | [lib/digest/murmur2.sml](../../../lib/digest/murmur2.sml) |
| [`Pbkdf2Sha1`](str/Pbkdf2Sha1.md) | : | [`PBKDF2`](sig/PBKDF2.md) |  | an application of `Pbkdf2Fn` | [lib/digest/pbkdf2\_fn.sml](../../../lib/digest/pbkdf2_fn.sml) |
| [`Pbkdf2Sha256`](str/Pbkdf2Sha256.md) | : | [`PBKDF2`](sig/PBKDF2.md) |  | an application of `Pbkdf2Fn` | [lib/digest/pbkdf2\_fn.sml](../../../lib/digest/pbkdf2_fn.sml) |
| [`Pbkdf2Sha384`](str/Pbkdf2Sha384.md) | : | [`PBKDF2`](sig/PBKDF2.md) |  | an application of `Pbkdf2Fn` | [lib/digest/pbkdf2\_fn.sml](../../../lib/digest/pbkdf2_fn.sml) |
| [`Pbkdf2Sha512`](str/Pbkdf2Sha512.md) | : | [`PBKDF2`](sig/PBKDF2.md) |  | an application of `Pbkdf2Fn` | [lib/digest/pbkdf2\_fn.sml](../../../lib/digest/pbkdf2_fn.sml) |
| [`Sha1`](str/Sha1.md) | :> | [`DIGEST`](sig/DIGEST.md) |  |  | [lib/digest/sha1.sml](../../../lib/digest/sha1.sml) |
| [`Sha224`](str/Sha224.md) | :> | [`DIGEST`](sig/DIGEST.md) |  |  | [lib/digest/sha256.sml](../../../lib/digest/sha256.sml) |
| [`Sha256`](str/Sha256.md) | :> | [`DIGEST`](sig/DIGEST.md) |  |  | [lib/digest/sha256.sml](../../../lib/digest/sha256.sml) |
| [`Sha384`](str/Sha384.md) | :> | [`DIGEST`](sig/DIGEST.md) |  |  | [lib/digest/sha512.sml](../../../lib/digest/sha512.sml) |
| [`Sha3_224`](str/Sha3_224.md) | :> | [`DIGEST`](sig/DIGEST.md) |  |  | [lib/digest/sha3.sml](../../../lib/digest/sha3.sml) |
| [`Sha3_256`](str/Sha3_256.md) | :> | [`DIGEST`](sig/DIGEST.md) |  |  | [lib/digest/sha3.sml](../../../lib/digest/sha3.sml) |
| [`Sha3_384`](str/Sha3_384.md) | :> | [`DIGEST`](sig/DIGEST.md) |  |  | [lib/digest/sha3.sml](../../../lib/digest/sha3.sml) |
| [`Sha3_512`](str/Sha3_512.md) | :> | [`DIGEST`](sig/DIGEST.md) |  |  | [lib/digest/sha3.sml](../../../lib/digest/sha3.sml) |
| [`Sha512`](str/Sha512.md) | :> | [`DIGEST`](sig/DIGEST.md) |  |  | [lib/digest/sha512.sml](../../../lib/digest/sha512.sml) |
| [`Shake128`](str/Shake128.md) | :> | [`XOF`](sig/XOF.md) |  |  | [lib/digest/sha3.sml](../../../lib/digest/sha3.sml) |
| [`Shake256`](str/Shake256.md) | :> | [`XOF`](sig/XOF.md) |  |  | [lib/digest/sha3.sml](../../../lib/digest/sha3.sml) |

---

<sub>Generated by runedoc; do not edit.</sub>
