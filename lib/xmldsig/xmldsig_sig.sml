(* W3C XML Digital Signatures 1.1 (`xmldsig-core1`), ETSI XAdES-BES
   (`QualifyingProperties`), X.509 DER inspection (`lib/asn1`), and pure-SML
   RSA PKCS#1 v1.5 and deterministic ECDSA P-256/P-384 signing and verification.

   Shared by `lib/opc` and `lib/odf`.

   Area: XML and Web *)
signature XML_DSIG =
sig
  (* W3C XMLDSig namespace URI (`"http://www.w3.org/2000/09/xmldsig#"`).

     Example: `nsDs = "http://www.w3.org/2000/09/xmldsig#"` *)
  val nsDs : string

  (* ETSI XAdES 1.3.2 namespace URI (`"http://uri.etsi.org/01903/v1.3.2#"`).

     Example: `nsXades = "http://uri.etsi.org/01903/v1.3.2#"` *)
  val nsXades : string

  (* W3C Canonical XML 1.0 (without comments) algorithm URI. *)
  val uriC14n10 : string

  (* W3C Canonical XML 1.1 (without comments) algorithm URI. *)
  val uriC14n11 : string

  (* W3C Exclusive Canonical XML 1.0 (without comments) algorithm URI. *)
  val uriExcC14n : string

  (* Digest algorithm in XMLDSig `<ds:DigestMethod>` (directly reusing `PkiAlg.hash_alg`). *)
  type digest_alg = PkiAlg.hash_alg

  (* Signature algorithm in XMLDSig `<ds:SignatureMethod>` (directly reusing `PkiAlg.sig_alg`). *)
  type sig_alg = PkiAlg.sig_alg

  (* Public key extracted from X.509 `SubjectPublicKeyInfo` (`PkiKey.public_key`, including RSA, ECDSA P-256/P-384/P-521, Ed25519, Ed448). *)
  datatype public_key = datatype PkiKey.public_key

  (* Parsed X.509 certificate (`X509.certificate`). *)
  type cert_info = X509.certificate

  (* Private key material for signing (`PkiKey.private_key`; decode PKCS#8 DER via `PkiKey.parsePrivateDer`). *)
  datatype private_key = datatype PkiKey.private_key

  (* Parsed ETSI XAdES-BES qualifying properties when present. *)
  type xades_info = {
    signingTime : DateTime.instant option,
    certDigestHex : string option
  }

  (* Verification verdict for one XMLDSig `<ds:Signature>` element. *)
  datatype verify_status =
      Valid
    | DigestMismatch of {reference : string}
    | SignatureInvalid of string
    | UnsupportedAlgorithm of string
    | MalformedSignature of string

  (* Custom `<ds:Transform>` hook receiving `(algorithmUri, transformElem, inputBytes)`. *)
  type transform_hook = string * Xml.element * Word8Vector.vector -> Word8Vector.vector option

  (* Verification trust policy controlling how the signing key is authenticated. *)
  datatype trust_policy =
      EmbeddedKeyInfo
    | ExplicitKey of public_key
    | TrustAnchors of {
        trustStore : PkiTrustStore.store,
        verifyTime : DateTime.instant
      }

  (* Full verification report for one `<ds:Signature>` element. *)
  type verify_result = {
    signatureId : string option,
    algorithm : sig_alg,
    signingTime : DateTime.instant option,
    xades : xades_info option,
    signedUris : string list,
    certificates : cert_info list,
    status : verify_status
  }

  (* Raised on malformed key material or X.509 DER errors. *)
  exception SigError of string

  (* Structured classification of XMLDSig key, certificate, and signature errors. *)
  datatype error_kind =
      ErrMalformedXml
    | ErrMalformedDer
    | ErrMalformedBase64
    | ErrMalformedKey
    | ErrUnsupportedAlgorithm
    | ErrCryptographicFailure
    | ErrReference

  (* Structured error payload carried by `XmlDsigError` or returned by `classifyError`. *)
  type error_info = {
    kind : error_kind,
    code : string,
    message : string
  }

  (* Structured exception raised when explicit structured diagnostics are requested. *)
  exception XmlDsigError of error_info

  (* `classifyError msg` maps a `SigError` message `msg` to structured `error_info`. *)
  val classifyError : string -> error_info

  (* `formatError info` formats structured `error_info` into a human-readable string. *)
  val formatError : error_info -> string

  (* `digestBytes (alg, bv)` computes the cryptographic hash of `bv` under `alg`.

     Example: `Word8Vector.length (digestBytes (PkiAlg.Sha256, Byte.stringToBytes "abc")) = 32` *)
  val digestBytes : digest_alg * Word8Vector.vector -> Word8Vector.vector

  (* `digestUri alg` returns the W3C XMLDSig/XMLEnc URI for `alg`. *)
  val digestUri : digest_alg -> string

  (* `parseDigestUri uri` parses a W3C `<ds:DigestMethod>` algorithm URI.

     Example: `parseDigestUri (digestUri PkiAlg.Sha256) = SOME PkiAlg.Sha256` *)
  val parseDigestUri : string -> digest_alg option

  (* `sigUri alg` returns the W3C XMLDSig `<ds:SignatureMethod>` algorithm URI. *)
  val sigUri : sig_alg -> string

  (* `parseSigUri uri` parses a W3C `<ds:SignatureMethod>` algorithm URI.

     Example: `parseSigUri (sigUri (PkiAlg.Ecdsa PkiAlg.Sha256)) = SOME (PkiAlg.Ecdsa PkiAlg.Sha256)` *)
  val parseSigUri : string -> sig_alg option

  (* `sigDigestAlg alg` returns the digest algorithm paired with signature algorithm `alg`.

     Example: `sigDigestAlg (PkiAlg.RsaPkcs1 PkiAlg.Sha256) = PkiAlg.Sha256` *)
  val sigDigestAlg : sig_alg -> digest_alg

  (* `c14nFormOfUri (uri, incPrefs)` maps a W3C C14N algorithm URI to `Xml.canonical_form`. *)
  val c14nFormOfUri : string * string list -> Xml.canonical_form option

  (* `parseCertDer der` parses a DER-encoded X.509 certificate via `lib/asn1`. *)
  val parseCertDer : Word8Vector.vector -> cert_info

  (* `makeSelfSignedCertDer spec` builds a minimal valid DER X.509 v3 certificate.

     Carries the public key of `privateKey` under `subjectCn`. *)
  val makeSelfSignedCertDer : {subjectCn : string, privateKey : private_key} -> Word8Vector.vector

  (* `signBytes (alg, key, data)` computes a raw XMLDSig signature value (`RSA` PKCS#1 v1.5 or `ECDSA` `r||s`). *)
  val signBytes : sig_alg * private_key * Word8Vector.vector -> Word8Vector.vector

  (* `verifyBytes (alg, pubKey, data, sigBytes)` verifies an XMLDSig signature against `pubKey`. *)
  val verifyBytes : sig_alg * public_key * Word8Vector.vector * Word8Vector.vector -> bool

  (* `verifySignatureElement spec` verifies a `<ds:Signature>` element against `resolveUri` and `customTransforms`. *)
  val verifySignatureElement : {
    sigElem : Xml.element,
    inheritedNs : (string option * string) list,
    resolveUri : string -> Word8Vector.vector option,
    customTransforms : transform_hook list
  } -> verify_result

  (* `verifySignatureElementWith spec` verifies a `<ds:Signature>` element under an explicit `trustPolicy`.

     Use `ExplicitKey` or `TrustAnchors` so embedded `<ds:KeyInfo>` certificates cannot override caller-supplied keys or trust anchors. *)
  val verifySignatureElementWith : {
    sigElem : Xml.element,
    inheritedNs : (string option * string) list,
    resolveUri : string -> Word8Vector.vector option,
    customTransforms : transform_hook list,
    trustPolicy : trust_policy
  } -> verify_result

  (* `buildXadesObject spec` builds an ETSI XAdES-BES `<ds:Object>` containing
     `<xades:QualifyingProperties>` and returns `(objectElem, signedPropsId)`. *)
  val buildXadesObject : {
    signatureId : string,
    signingTime : DateTime.instant,
    certificateDer : Word8Vector.vector,
    digestAlg : digest_alg
  } -> Xml.element * string
end
