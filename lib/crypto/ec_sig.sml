(* Elliptic curves & Diffie-Hellman primitives for PKI and TLS 1.3 / 1.2:
   - Jacobian-projective NIST P-256 (`secp256r1`), P-384 (`secp384r1`),
     P-521 (`secp521r1`), and `secp256k1` (SEC 1 compressed & uncompressed,
     RFC 6979 deterministic ECDSA, NIST SP 800-56A ECDH)
   - RFC 7748 Montgomery X25519 and X448
   - RFC 8032 Twisted Edwards Ed25519 (Pure/ctx/ph) and Ed448
   - RFC 7919 FFDHE 2048 / 3072 / 4096

   Area: Cryptography *)
signature EC =
sig
  (* Raised on invalid points, scalars, keys, or curve parameters. *)
  exception EcError of {code : string, message : string}

  (* Short Weierstrass prime-field curves. *)
  datatype curve = P256 | P384 | P521 | Secp256k1

  (* Hash algorithms for RFC 6979 deterministic ECDSA nonce derivation. *)
  datatype hash_alg = Sha1 | Sha224 | Sha256 | Sha384 | Sha512

  (* RFC 7919 Finite-Field Diffie-Hellman groups (`ffdhe2048`/`3072`/`4096`). *)
  datatype ffdhe_group = Ffdhe2048 | Ffdhe3072 | Ffdhe4096

  (* Affine non-infinity point `(x, y)` on a Weierstrass curve. *)
  type point = {x : IntInf.int, y : IntInf.int}

  (* ---- Weierstrass Curves (P-256, P-384, P-521, secp256k1) ---- *)

  (* `coordByteLen c` returns the fixed field element byte width (`32`, `48`, `66`, or `32`). *)
  val coordByteLen : curve -> int

  (* `curveOrder c` returns the prime subgroup order `n` of `c`. *)
  val curveOrder : curve -> IntInf.int

  (* `isOnCurve c pt` verifies `0 <= x, y < p` and `y^2 = x^3 + a*x + b (mod p)`. *)
  val isOnCurve : curve -> point -> bool

  (* `decodePoint c bytes` decodes a SEC 1 uncompressed (`0x04`) or compressed (`0x02`/`0x03`) point and validates `isOnCurve`. *)
  val decodePoint : curve -> Word8Vector.vector -> point option

  (* `encodePoint c {compressed} pt` encodes `pt` as SEC 1 uncompressed or compressed bytes. *)
  val encodePoint : curve -> {compressed : bool} -> point -> Word8Vector.vector

  (* `publicFromScalar c d` computes `d * G` on `c` (verifying `1 <= d < n`). *)
  val publicFromScalar : curve -> IntInf.int -> point

  (* `generateKey rng c` generates a uniform EC private scalar `d in [1, n - 1]` and its public point. *)
  val generateKey : CryptoRandom.source -> curve -> {d : IntInf.int, pub : point}

  (* `ecdh c {privateScalar, peerPublicBytes}` performs NIST SP 800-56A ECDH, returning fixed-width `x`-coordinate bytes or `NONE`. *)
  val ecdh : curve -> {privateScalar : IntInf.int, peerPublicBytes : Word8Vector.vector} -> Word8Vector.vector option

  (* `ecdsaSign {curve, hash, privateScalar, message}` computes a deterministic RFC 6979 ECDSA signature `{r, s}`. *)
  val ecdsaSign : {
    curve : curve,
    hash : hash_alg,
    privateScalar : IntInf.int,
    message : Word8Vector.vector
  } -> {r : IntInf.int, s : IntInf.int}

  (* `ecdsaVerify {curve, hash, publicPoint, message, sigVal}` verifies an ECDSA signature `{r, s}` (rejecting `r` or `s` outside `[1, n - 1]`). *)
  val ecdsaVerify : {
    curve : curve,
    hash : hash_alg,
    publicPoint : point,
    message : Word8Vector.vector,
    sigVal : {r : IntInf.int, s : IntInf.int}
  } -> bool

  (* `ecdsaSigToRaw c {r, s}` encodes `{r, s}` as fixed-width `r || s` (XMLDSig / JWS). *)
  val ecdsaSigToRaw : curve -> {r : IntInf.int, s : IntInf.int} -> Word8Vector.vector

  (* `ecdsaSigFromRaw c raw` decodes fixed-width `r || s`. *)
  val ecdsaSigFromRaw : curve -> Word8Vector.vector -> {r : IntInf.int, s : IntInf.int} option

  (* `ecdsaSigToDer {r, s}` encodes `{r, s}` as canonical X.690 DER `SEQUENCE { INTEGER r, INTEGER s }` (X.509 / TLS). *)
  val ecdsaSigToDer : {r : IntInf.int, s : IntInf.int} -> Word8Vector.vector

  (* `ecdsaSigFromDer der` strictly parses canonical DER `Ecdsa-Sig-Value`, rejecting negative/zero/overpadded integers and trailing bytes. *)
  val ecdsaSigFromDer : Word8Vector.vector -> {r : IntInf.int, s : IntInf.int} option

  (* ---- Montgomery XDH: RFC 7748 X25519 and X448 ---- *)

  (* `x25519Base scalar32` computes the 32-byte X25519 public key `X25519(scalar32, 9)`. *)
  val x25519Base : Word8Vector.vector -> Word8Vector.vector

  (* `x25519 {scalar32, peerPub32}` computes the 32-byte RFC 7748 X25519 shared secret, returning `NONE` if the output is all-zero (low-order peer point!). *)
  val x25519 : {scalar32 : Word8Vector.vector, peerPub32 : Word8Vector.vector} -> Word8Vector.vector option

  (* `x25519GenerateKey rng` generates a fresh 32-byte X25519 keypair `{privateKey, publicKey}`. *)
  val x25519GenerateKey : CryptoRandom.source -> {privateKey : Word8Vector.vector, publicKey : Word8Vector.vector}

  (* `x448Base scalar56` computes the 56-byte X448 public key `X448(scalar56, 5)`. *)
  val x448Base : Word8Vector.vector -> Word8Vector.vector

  (* `x448 {scalar56, peerPub56}` computes the 56-byte RFC 7748 X448 shared secret, returning `NONE` if all-zero. *)
  val x448 : {scalar56 : Word8Vector.vector, peerPub56 : Word8Vector.vector} -> Word8Vector.vector option

  (* `x448GenerateKey rng` generates a fresh 56-byte X448 keypair `{privateKey, publicKey}`. *)
  val x448GenerateKey : CryptoRandom.source -> {privateKey : Word8Vector.vector, publicKey : Word8Vector.vector}

  (* ---- Twisted Edwards EdDSA: RFC 8032 Ed25519 and Ed448 ---- *)

  (* `ed25519PublicFromSeed seed32` derives the 32-byte Ed25519 public key from 32-byte private seed `seed32`. *)
  val ed25519PublicFromSeed : Word8Vector.vector -> Word8Vector.vector

  (* `ed25519GenerateKey rng` generates a fresh 32-byte Ed25519 keypair `{seed, publicKey}`. *)
  val ed25519GenerateKey : CryptoRandom.source -> {seed : Word8Vector.vector, publicKey : Word8Vector.vector}

  (* `ed25519Sign {seed32, message}` produces a deterministic 64-byte RFC 8032 PureEdDSA Ed25519 signature. *)
  val ed25519Sign : {seed32 : Word8Vector.vector, message : Word8Vector.vector} -> Word8Vector.vector

  (* `ed25519Verify {publicKey32, message, signature64}` verifies an Ed25519 signature strictly enforcing canonical `R`, canonical `A`, and `S < L`.

     Example: `let val kp = Ec.ed25519GenerateKey (CryptoRandom.drbgFromSeed (Byte.stringToBytes "ed")) val m = Byte.stringToBytes "hi" val s = Ec.ed25519Sign {seed32 = #seed kp, message = m} in Ec.ed25519Verify {publicKey32 = #publicKey kp, message = m, signature64 = s} end` *)
  val ed25519Verify : {publicKey32 : Word8Vector.vector, message : Word8Vector.vector, signature64 : Word8Vector.vector} -> bool

  (* `ed25519CtxSign {seed32, context, prehash, message}` signs under RFC 8032 `Ed25519ctx` (`prehash = false`) or `Ed25519ph` (`prehash = true`). *)
  val ed25519CtxSign : {seed32 : Word8Vector.vector, context : Word8Vector.vector, prehash : bool, message : Word8Vector.vector} -> Word8Vector.vector

  (* `ed25519CtxVerify {publicKey32, context, prehash, message, signature64}` verifies an `Ed25519ctx` or `Ed25519ph` signature. *)
  val ed25519CtxVerify : {publicKey32 : Word8Vector.vector, context : Word8Vector.vector, prehash : bool, message : Word8Vector.vector, signature64 : Word8Vector.vector} -> bool

  (* `ed448PublicFromSeed seed57` derives the 57-byte Ed448 public key from 57-byte private seed `seed57`. *)
  val ed448PublicFromSeed : Word8Vector.vector -> Word8Vector.vector

  (* `ed448GenerateKey rng` generates a fresh 57-byte Ed448 keypair `{seed, publicKey}`. *)
  val ed448GenerateKey : CryptoRandom.source -> {seed : Word8Vector.vector, publicKey : Word8Vector.vector}

  (* `ed448Sign {seed57, context, message}` produces a deterministic 114-byte RFC 8032 Ed448 signature (empty `context` for Pure Ed448). *)
  val ed448Sign : {seed57 : Word8Vector.vector, context : Word8Vector.vector, message : Word8Vector.vector} -> Word8Vector.vector

  (* `ed448Verify {publicKey57, context, message, signature114}` strictly verifies a 114-byte RFC 8032 Ed448 signature. *)
  val ed448Verify : {publicKey57 : Word8Vector.vector, context : Word8Vector.vector, message : Word8Vector.vector, signature114 : Word8Vector.vector} -> bool

  (* ---- RFC 7919 FFDHE ---- *)

  (* `ffdheByteLen g` returns the modulus byte length (`256`, `384`, or `512`). *)
  val ffdheByteLen : ffdhe_group -> int

  (* `ffdheGenerateKey rng g` generates an ephemeral FFDHE keypair `{privateKey, publicKeyBytes}`. *)
  val ffdheGenerateKey : CryptoRandom.source -> ffdhe_group -> {privateKey : IntInf.int, publicKeyBytes : Word8Vector.vector}

  (* `ffdheAgree g {privateKey, peerPublicBytes}` validates `2 <= Y <= p - 2` and returns the fixed-width shared secret bytes, or `NONE`. *)
  val ffdheAgree : ffdhe_group -> {privateKey : IntInf.int, peerPublicBytes : Word8Vector.vector} -> Word8Vector.vector option
end
