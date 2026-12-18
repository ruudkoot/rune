(* ISO/IEC 29500-2 section 13 OPC Digital Signatures: W3C XMLDSig, OPC
   Relationship Transform, Exclusive C14N (`lib/xml`), SHA-1/256/384/512
   (`lib/digest`), X.509 certificate extraction (`lib/asn1`), and pure-SML
   RSA PKCS#1 v1.5 and ECDSA P-256/P-384 verification and signing.

   Area: Data formats *)
signature OPC_SIG =
sig
  (* Digest algorithms supported in XMLDSig `<ds:DigestMethod>`. *)
  datatype digest_alg = datatype XmlDsig.digest_alg

  (* Signature algorithms supported in XMLDSig `<ds:SignatureMethod>`. *)
  datatype sig_alg = datatype XmlDsig.sig_alg

  (* Public key extracted from an X.509 `SubjectPublicKeyInfo`. *)
  datatype public_key = datatype XmlDsig.public_key

  (* Parsed X.509 certificate summary extracted via `lib/asn1`. *)
  type cert_info = XmlDsig.cert_info

  (* Private key material for signing (from `lib/pki`). *)
  datatype private_key = datatype XmlDsig.private_key

  (* Summary metadata of one OPC digital signature part (`_xmlsignatures/sigN.xml`). *)
  type signature_info = {
    partName : OpcUri.part_name,
    signatureId : string option,
    signingTime : DateTime.instant option,
    algorithm : sig_alg,
    signedParts : OpcUri.part_name list,
    certificates : cert_info list
  }

  (* Verification verdict for one OPC digital signature. *)
  datatype verify_status = datatype XmlDsig.verify_status

  (* Full verification report for one signature part. *)
  type verify_report = {
    info : signature_info,
    status : verify_status
  }

  (* Raised on malformed key material or X.509 DER errors. *)
  exception SigError of string

  (* `relationshipTransform spec` applies the ISO/IEC 29500-2 section 13.2.4.24 OPC Relationship Transform.

     Filters relationships by `sourceIds` and `sourceTypes`, fills default
     `TargetMode="Internal"`, sorts by `Id`, and returns C14N 1.0 UTF-8. *)
  val relationshipTransform : {
    relsDoc : Xml.document,
    sourceIds : string list,
    sourceTypes : string list
  } -> string

  (* `parseCertDer der` parses a DER-encoded X.509 certificate via `lib/asn1`. *)
  val parseCertDer : Word8Vector.vector -> cert_info

  (* `makeSelfSignedCertDer spec` builds a minimal valid DER X.509 v3 certificate.

     Carries the public key of `privateKey` under `subjectCn`. *)
  val makeSelfSignedCertDer : {subjectCn : string, privateKey : private_key} -> Word8Vector.vector

  (* `signBytes (alg, key, data)` computes a raw XMLDSig signature value (`RSA` PKCS#1 v1.5 or `ECDSA` `r||s`). *)
  val signBytes : sig_alg * private_key * Word8Vector.vector -> Word8Vector.vector

  (* `verifyBytes (alg, pubKey, data, sigBytes)` verifies an XMLDSig signature against `pubKey`. *)
  val verifyBytes : sig_alg * public_key * Word8Vector.vector * Word8Vector.vector -> bool

  (* `verifySignatureDoc spec` verifies an OPC XMLDSig document against package part reader `readPart`. *)
  val verifySignatureDoc : {
    partName : OpcUri.part_name,
    sigDoc : Xml.document,
    readPart : OpcUri.part_name -> Word8Vector.vector option
  } -> verify_report

  (* `createSignatureDoc spec` builds a compliant ISO/IEC 29500-2 section 13 `<ds:Signature>` XML document. *)
  val createSignatureDoc : {
    algorithm : sig_alg,
    privateKey : private_key,
    certificateDer : Word8Vector.vector,
    signingTime : DateTime.instant option,
    parts : (OpcUri.part_name * string * Word8Vector.vector) list,
    relsToSign : (OpcUri.part_name * Xml.document * string list) list
  } -> Xml.document
end
