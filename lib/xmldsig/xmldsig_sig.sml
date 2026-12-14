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

  (* Digest algorithms supported in XMLDSig `<ds:DigestMethod>`. *)
  datatype digest_alg = DSha1 | DSha256 | DSha384 | DSha512

  (* Signature algorithms supported in XMLDSig `<ds:SignatureMethod>`. *)
  datatype sig_alg =
      RsaSha1
    | RsaSha256
    | RsaSha384
    | RsaSha512
    | EcdsaSha256
    | EcdsaSha384

  (* Decoded public key extracted from an X.509 `SubjectPublicKeyInfo`. *)
  datatype public_key =
      PubRsa of {n : IntInf.int, e : IntInf.int}
    | PubEcdsaP256 of {x : IntInf.int, y : IntInf.int}
    | PubEcdsaP384 of {x : IntInf.int, y : IntInf.int}
    | PubUnknown of string

  (* Parsed X.509 certificate summary extracted via `lib/asn1`. *)
  type cert_info = {
    subject : string,
    issuer : string,
    serialHex : string,
    notBefore : DateTime.instant option,
    notAfter : DateTime.instant option,
    publicKey : public_key,
    der : Word8Vector.vector
  }

  (* Private key material for signing (`Pkcs8Der` parses unencrypted PKCS#8 DER via `lib/asn1`). *)
  datatype private_key =
      RsaKey of {n : IntInf.int, e : IntInf.int, d : IntInf.int}
    | EcdsaP256Key of {d : IntInf.int}
    | EcdsaP384Key of {d : IntInf.int}
    | Pkcs8Der of Word8Vector.vector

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

  (* `digestBytes (alg, bv)` computes the cryptographic hash of `bv` under `alg`.

     Example: `Word8Vector.length (digestBytes (DSha256, Byte.stringToBytes "abc")) = 32` *)
  val digestBytes : digest_alg * Word8Vector.vector -> Word8Vector.vector

  (* `digestUri alg` returns the W3C XMLDSig/XMLEnc URI for `alg`. *)
  val digestUri : digest_alg -> string

  (* `parseDigestUri uri` parses a W3C `<ds:DigestMethod>` algorithm URI.

     Example: `parseDigestUri (digestUri DSha256) = SOME DSha256` *)
  val parseDigestUri : string -> digest_alg option

  (* `sigUri alg` returns the W3C XMLDSig `<ds:SignatureMethod>` algorithm URI. *)
  val sigUri : sig_alg -> string

  (* `parseSigUri uri` parses a W3C `<ds:SignatureMethod>` algorithm URI.

     Example: `parseSigUri (sigUri EcdsaSha256) = SOME EcdsaSha256` *)
  val parseSigUri : string -> sig_alg option

  (* `sigDigestAlg alg` returns the digest algorithm paired with signature algorithm `alg`.

     Example: `sigDigestAlg RsaSha256 = DSha256` *)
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

  (* `buildXadesObject spec` builds an ETSI XAdES-BES `<ds:Object>` containing
     `<xades:QualifyingProperties>` and returns `(objectElem, signedPropsId)`. *)
  val buildXadesObject : {
    signatureId : string,
    signingTime : DateTime.instant,
    certificateDer : Word8Vector.vector,
    digestAlg : digest_alg
  } -> Xml.element * string
end
