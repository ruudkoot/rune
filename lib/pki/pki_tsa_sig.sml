(* RFC 3161 Time-Stamp Protocol (TSP / TSA): `TimeStampReq` builder,
   `TimeStampResp` and `TSTInfo` parser, and cryptographic timestamp token
   verification over `PkiCms`.

   Area: Cryptography and digests *)
signature PKI_TSA =
sig
  (* Decoded RFC 3161 section 2.4.2 `TSTInfo` payload. *)
  type tst_info = {
    version : int,
    policy : Asn1Oid.oid,
    hashAlgorithm : PkiAlg.hash_alg,
    hashedMessage : Word8Vector.vector,
    serialNumber : IntInf.int,
    genTime : DateTime.instant,
    nonce : IntInf.int option
  }

  (* Parsed RFC 3161 `TimeStampResp`. *)
  type timestamp_resp = {
    status : int,
    tstInfo : tst_info option,
    cmsInfo : PkiCms.signed_data_info option
  }

  (* `buildRequest {hash, message, nonce, certReq}` encodes a DER RFC 3161 `TimeStampReq`. *)
  val buildRequest : {
    hash : PkiAlg.hash_alg,
    message : Word8Vector.vector,
    nonce : IntInf.int option,
    certReq : bool
  } -> Word8Vector.vector

  (* `parseResponse der` decodes a DER RFC 3161 `TimeStampResp` (and embedded `TSTInfo` + CMS signature). *)
  val parseResponse : Word8Vector.vector -> timestamp_resp

  (* `verifyResponse spec` verifies the TSA CMS signature, message imprint hash, and optional nonce, returning `SOME tstInfo` if valid. *)
  val verifyResponse : {
    respDer : Word8Vector.vector,
    message : Word8Vector.vector,
    expectedNonce : IntInf.int option,
    extraCerts : X509.certificate list
  } -> tst_info option

  (* `issueResponse rng spec` constructs and signs a valid RFC 3161 `TimeStampResp` (for testing & TSA tooling). *)
  val issueResponse : CryptoRandom.source -> {
    tsaCert : X509.certificate,
    tsaKey : PkiKey.private_key,
    sigAlg : PkiAlg.sig_alg,
    policy : Asn1Oid.oid,
    hash : PkiAlg.hash_alg,
    message : Word8Vector.vector,
    serialNumber : IntInf.int,
    genTime : DateTime.instant,
    nonce : IntInf.int option
  } -> Word8Vector.vector
end
