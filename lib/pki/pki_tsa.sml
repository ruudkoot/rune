(* PkiTsa: RFC 3161 Time-Stamp Protocol (TimeStampReq, TimeStampResp, TSTInfo)
   over PkiCms (docs/plans/lib/pki.md, M10).

   Implements: PKI_TSA *)
structure PkiTsa :> PKI_TSA =
struct
  type tst_info = {
    version : int,
    policy : Asn1Oid.oid,
    hashAlgorithm : PkiAlg.hash_alg,
    hashedMessage : Word8Vector.vector,
    serialNumber : IntInf.int,
    genTime : DateTime.instant,
    nonce : IntInf.int option
  }

  type timestamp_resp = {
    status : int,
    tstInfo : tst_info option,
    cmsInfo : PkiCms.signed_data_info option
  }

  fun fail (k, c, m) = raise PkiConfig.PkiError {kind = k, code = c, message = m}
  fun oidTlv oid = Asn1.TlvPrimitive {tag = Asn1Tag.oidTag, bytes = Asn1Oid.encodeContent oid}
  fun octTlv bs = Asn1.TlvPrimitive {tag = Asn1Tag.octetStringTag, bytes = bs}
  fun intInfTlv n = Asn1.toTlv Asn1Config.der (Asn1.Integer n)
  fun boolTlv b = Asn1.TlvPrimitive {tag = Asn1Tag.boolTag, bytes = Word8Vector.fromList [if b then 0wxFF else 0w0]}

  fun buildRequest {hash, message, nonce, certReq} : Word8Vector.vector =
    let
      val imprint = Asn1.TlvConstructed {
        tag = Asn1Tag.sequenceTag,
        children = [PkiAlg.encodeHashAlgId hash, octTlv (PkiAlg.hashBytes (hash, message))]
      }
      val noncePart = case nonce of SOME n => [intInfTlv n] | NONE => []
      val crPart = if certReq then [boolTlv true] else []
    in
      Asn1.encodeTlvDer (Asn1.TlvConstructed {
        tag = Asn1Tag.sequenceTag,
        children = intInfTlv (IntInf.fromInt 1) :: imprint :: noncePart @ crPart
      })
    end

  fun parseTstInfo (der : Word8Vector.vector) : tst_info =
    case Asn1.parseTlvWith Asn1Config.ber der of
      Asn1.TlvConstructed {children = vTlv :: polTlv :: impTlv :: serTlv :: gtTlv :: rest, ...} =>
        let
          val ver = case Asn1.fromTlv Asn1Config.ber vTlv of Asn1.Integer x => IntInf.toInt x | _ => fail (PkiConfig.MalformedDer, "PKI-TST", "bad version")
          val pol = case polTlv of Asn1.TlvPrimitive {bytes, ...} => Asn1Oid.decodeContent bytes | _ => fail (PkiConfig.MalformedDer, "PKI-TST", "bad policy OID")
          val (hAlg, hMsg) =
            case impTlv of
              Asn1.TlvConstructed {children = [algT, Asn1.TlvPrimitive {bytes = hm, ...}], ...} => (PkiAlg.parseHashAlgId algT, hm)
            | _ => fail (PkiConfig.MalformedDer, "PKI-TST", "malformed MessageImprint")
          val ser = case Asn1.fromTlv Asn1Config.ber serTlv of Asn1.Integer x => x | _ => fail (PkiConfig.MalformedDer, "PKI-TST", "bad serial")
          val gt =
            case Asn1.fromTlv Asn1Config.ber gtTlv of
              Asn1.GeneralizedTime g => (case Asn1Time.generalizedTimeToInstant g of SOME i => i | NONE => fail (PkiConfig.MalformedDer, "PKI-TST", "non-UTC genTime"))
            | _ => fail (PkiConfig.MalformedDer, "PKI-TST", "genTime must be GeneralizedTime")
          val nonceOpt =
            List.foldl (fn (t, acc) =>
              case (acc, t) of
                (SOME _, _) => acc
              | (NONE, Asn1.TlvPrimitive {tag, ...}) =>
                  if #tagClass tag = Asn1Tag.Universal andalso #number tag = IntInf.fromInt 2 then
                    (case Asn1.fromTlv Asn1Config.ber t of Asn1.Integer x => SOME x | _ => NONE)
                  else NONE
              | _ => NONE) NONE rest
        in {version = ver, policy = pol, hashAlgorithm = hAlg, hashedMessage = hMsg, serialNumber = ser, genTime = gt, nonce = nonceOpt} end
    | _ => fail (PkiConfig.MalformedDer, "PKI-TST", "malformed TSTInfo")

  fun parseResponseWithCerts (der : Word8Vector.vector, extraCerts : X509.certificate list) : timestamp_resp =
    case (Asn1.parseTlvWith Asn1Config.ber der handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, "PKI-TSA", message)) of
      Asn1.TlvConstructed {children = Asn1.TlvConstructed {children = stTlv :: _, ...} :: rest, ...} =>
        let
          val st = case Asn1.fromTlv Asn1Config.ber stTlv of Asn1.Integer n => IntInf.toInt n | _ => fail (PkiConfig.MalformedDer, "PKI-TSA", "bad PKIStatus")
          val (tstOpt, cmsOpt) =
            case rest of
              tokTlv :: _ =>
                let
                  val cms = PkiCms.verifySignedData {cmsDer = Asn1.encodeTlvDer tokTlv, detachedContent = NONE, extraCerts = extraCerts}
                  val tst = case #content cms of SOME b => SOME (parseTstInfo b) | NONE => NONE
                in (tst, SOME cms) end
            | [] => (NONE, NONE)
        in {status = st, tstInfo = tstOpt, cmsInfo = cmsOpt} end
    | _ => fail (PkiConfig.MalformedDer, "PKI-TSA", "malformed TimeStampResp")

  fun parseResponse der = parseResponseWithCerts (der, [])

  fun verifyResponse {respDer, message, expectedNonce, extraCerts} : tst_info option =
    (let
       val resp = parseResponseWithCerts (respDer, extraCerts)
     in
       case (#status resp, #tstInfo resp, #cmsInfo resp) of
         (st, SOME tst, SOME cms) =>
           if (st = 0 orelse st = 1)
              andalso #signatureValid cms
              andalso #contentType cms = PkiOid.idCtTstInfo
              andalso ConstantTime.equalBytes (PkiAlg.hashBytes (#hashAlgorithm tst, message), #hashedMessage tst)
              andalso (case expectedNonce of NONE => true | SOME n => #nonce tst = SOME n)
           then SOME tst
           else NONE
       | _ => NONE
     end)
    handle _ => NONE

  fun issueResponse rng {tsaCert, tsaKey, sigAlg, policy, hash, message, serialNumber, genTime, nonce} : Word8Vector.vector =
    let
      val imprint = Asn1.TlvConstructed {
        tag = Asn1Tag.sequenceTag,
        children = [PkiAlg.encodeHashAlgId hash, octTlv (PkiAlg.hashBytes (hash, message))]
      }
      val noncePart = case nonce of SOME n => [intInfTlv n] | NONE => []
      val tstDer = Asn1.encodeTlvDer (Asn1.TlvConstructed {
        tag = Asn1Tag.sequenceTag,
        children = [
          intInfTlv (IntInf.fromInt 1),
          oidTlv policy,
          imprint,
          intInfTlv serialNumber,
          Asn1.toTlv Asn1Config.der (Asn1.GeneralizedTime (Asn1Time.generalizedTimeFromInstant genTime))
        ] @ noncePart
      })
      val cmsDer = PkiCms.signData rng {
        contentType = PkiOid.idCtTstInfo, content = tstDer, detached = false,
        signerCert = tsaCert, signerKey = tsaKey, sigAlg = sigAlg,
        extraCerts = [], signingTime = SOME genTime
      }
      val statusInfo = Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [intInfTlv (IntInf.fromInt 0)]}
    in
      Asn1.encodeTlvDer (Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [statusInfo, Asn1.parseTlvDer cmsDer]})
    end
end
