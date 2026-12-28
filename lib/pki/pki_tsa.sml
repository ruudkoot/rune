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

  val fail = PkiAsn1.fail
  val oidTlv = PkiAsn1.oidTlv
  val octTlv = PkiAsn1.octTlv
  val intInfTlv = PkiAsn1.intInfTlv
  val boolTlv = PkiAsn1.boolTlv
  val seqTlv = PkiAsn1.seqTlv

  fun isSeqTag (tag : Asn1Tag.tag) =
    #tagClass tag = Asn1Tag.Universal andalso #number tag = IntInf.fromInt 16

  fun isOidTag (tag : Asn1Tag.tag) =
    #tagClass tag = Asn1Tag.Universal andalso #number tag = IntInf.fromInt 6

  fun isOctTag (tag : Asn1Tag.tag) =
    #tagClass tag = Asn1Tag.Universal andalso #number tag = IntInf.fromInt 4

  fun buildRequest {hash, message, nonce, certReq} : Word8Vector.vector =
    let
      val imprint = seqTlv [PkiAlg.encodeHashAlgId hash, octTlv (PkiAlg.hashBytes (hash, message))]
      val noncePart = case nonce of SOME n => [intInfTlv n] | NONE => []
      val crPart = if certReq then [boolTlv true] else []
    in
      Asn1.encodeTlvDer (seqTlv (intInfTlv (IntInf.fromInt 1) :: imprint :: noncePart @ crPart))
    end

  fun parseTstInfo (der : Word8Vector.vector) : tst_info =
    let
      val tlv = Asn1.parseTlvWith Asn1Config.ber der
        handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, "PKI-TST", message)
    in
      case tlv of
        Asn1.TlvConstructed {tag, children = vTlv :: polTlv :: impTlv :: serTlv :: gtTlv :: rest} =>
          if not (isSeqTag tag) then fail (PkiConfig.MalformedDer, "PKI-TST", "TSTInfo must be SEQUENCE")
          else
          let
            val ver =
              case (Asn1.fromTlv Asn1Config.ber vTlv
                    handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, "PKI-TST", message)) of
                Asn1.Integer x => PkiAsn1.intInfToIntBounded (PkiConfig.MalformedDer, "PKI-TST", "TSTInfo version must be 1", 1, 1, x)
              | _ => fail (PkiConfig.MalformedDer, "PKI-TST", "bad version")
            val pol =
              case polTlv of
                Asn1.TlvPrimitive {tag = pt, bytes} =>
                  if isOidTag pt then PkiAsn1.decodeOid ("PKI-TST", bytes)
                  else fail (PkiConfig.MalformedDer, "PKI-TST", "policy must be OID")
              | _ => fail (PkiConfig.MalformedDer, "PKI-TST", "bad policy OID")
            val (hAlg, hMsg) =
              case impTlv of
                Asn1.TlvConstructed {tag = it, children = [algT, Asn1.TlvPrimitive {tag = ht, bytes = hm}]} =>
                  if isSeqTag it andalso isOctTag ht then (PkiAlg.parseHashAlgId algT, hm)
                  else fail (PkiConfig.MalformedDer, "PKI-TST", "malformed MessageImprint")
              | _ => fail (PkiConfig.MalformedDer, "PKI-TST", "malformed MessageImprint")
            val ser =
              case (Asn1.fromTlv Asn1Config.ber serTlv
                    handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, "PKI-TST", message)) of
                Asn1.Integer x => x
              | _ => fail (PkiConfig.MalformedDer, "PKI-TST", "bad serial")
            val gt =
              case (Asn1.fromTlv Asn1Config.ber gtTlv
                    handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, "PKI-TST", message)) of
                Asn1.GeneralizedTime g => (case Asn1Time.generalizedTimeToInstant g of SOME i => i | NONE => fail (PkiConfig.MalformedDer, "PKI-TST", "non-UTC genTime"))
              | _ => fail (PkiConfig.MalformedDer, "PKI-TST", "genTime must be GeneralizedTime")
            val nonceOpt =
              List.foldl (fn (t, acc) =>
                case (acc, t) of
                  (SOME _, _) => acc
                | (NONE, Asn1.TlvPrimitive {tag = nt, ...}) =>
                    if #tagClass nt = Asn1Tag.Universal andalso #number nt = IntInf.fromInt 2 then
                      (case (Asn1.fromTlv Asn1Config.ber t handle Asn1Pos.Asn1Error _ => Asn1.Null) of
                         Asn1.Integer x => SOME x | _ => NONE)
                    else NONE
                | _ => NONE) NONE rest
          in {version = ver, policy = pol, hashAlgorithm = hAlg, hashedMessage = hMsg, serialNumber = ser, genTime = gt, nonce = nonceOpt} end
      | _ => fail (PkiConfig.MalformedDer, "PKI-TST", "malformed TSTInfo")
    end

  fun parseResponseWithCerts (der : Word8Vector.vector, extraCerts : X509.certificate list) : timestamp_resp =
    let
      val () =
        if Word8Vector.length der > #maxCertBytes PkiConfig.defaultLimits then
          fail (PkiConfig.SecurityLimitExceeded, "PKI-TSA-SIZE", "TimeStampResp exceeds size limit")
        else ()
      val cfg = PkiConfig.asn1ConfigFor (PkiConfig.WebPkiCompat, PkiConfig.defaultLimits)
    in
      case (Asn1.parseTlvWith cfg der handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, "PKI-TSA", message)) of
        Asn1.TlvConstructed {tag, children = Asn1.TlvConstructed {tag = stSeqTag, children = stTlv :: _} :: rest} =>
          if not (isSeqTag tag) orelse not (isSeqTag stSeqTag) then
            fail (PkiConfig.MalformedDer, "PKI-TSA", "malformed TimeStampResp")
          else
          let
            val st =
              case (Asn1.fromTlv cfg stTlv
                    handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, "PKI-TSA", message)) of
                Asn1.Integer n => PkiAsn1.intInfToIntBounded (PkiConfig.MalformedDer, "PKI-TSA", "invalid PKIStatus", 0, 5, n)
              | _ => fail (PkiConfig.MalformedDer, "PKI-TSA", "bad PKIStatus")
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
    end

  fun parseResponse der = parseResponseWithCerts (der, [])

  fun tsaCertAcceptable (sc : X509.certificate, genTime : DateTime.instant) : bool =
    let
      val noBadCrit = not (List.exists (fn e =>
        case #parsed e of
          X509Ext.ExtCtPrecertPoison => true
        | X509Ext.ExtUnknown _ => #critical e
        | _ => false) (#extensions sc))
      val ekuOk =
        case X509.extKeyUsage sc of
          NONE => true
        | SOME ekus => List.exists (fn o' => o' = PkiOid.ekuTimeStamping orelse o' = PkiOid.ekuAny) ekus
    in
      X509.isValidAt (sc, genTime) andalso noBadCrit andalso ekuOk
    end

  fun verifyResponse {respDer, message, expectedNonce, extraCerts} : tst_info option =
    (let
       val resp = parseResponseWithCerts (respDer, extraCerts)
     in
       case (#status resp, #tstInfo resp, #cmsInfo resp) of
         (st, SOME tst, SOME cms) =>
           let
             val certOk =
               case #signerCert cms of
                 SOME sc => tsaCertAcceptable (sc, #genTime tst)
               | NONE => false
           in
             if (st = 0 orelse st = 1)
                andalso #version tst = 1
                andalso #signatureValid cms
                andalso certOk
                andalso #contentType cms = PkiOid.idCtTstInfo
                andalso #hashAlgorithm tst <> PkiAlg.Md5
                andalso ConstantTime.equalBytes (PkiAlg.hashBytes (#hashAlgorithm tst, message), #hashedMessage tst)
                andalso (case expectedNonce of NONE => true | SOME n => #nonce tst = SOME n)
             then SOME tst
             else NONE
           end
       | _ => NONE
     end)
    handle _ => NONE

  fun issueResponse rng {tsaCert, tsaKey, sigAlg, policy, hash, message, serialNumber, genTime, nonce} : Word8Vector.vector =
    let
      val imprint = seqTlv [PkiAlg.encodeHashAlgId hash, octTlv (PkiAlg.hashBytes (hash, message))]
      val noncePart = case nonce of SOME n => [intInfTlv n] | NONE => []
      val tstDer = Asn1.encodeTlvDer (seqTlv ([
        intInfTlv (IntInf.fromInt 1),
        oidTlv policy,
        imprint,
        intInfTlv serialNumber,
        Asn1.toTlv Asn1Config.der (Asn1.GeneralizedTime (Asn1Time.generalizedTimeFromInstant genTime))
      ] @ noncePart))
      val cmsDer = PkiCms.signData rng {
        contentType = PkiOid.idCtTstInfo, content = tstDer, detached = false,
        signerCert = tsaCert, signerKey = tsaKey, sigAlg = sigAlg,
        extraCerts = [], signingTime = SOME genTime
      }
      val statusInfo = seqTlv [intInfTlv (IntInf.fromInt 0)]
    in
      Asn1.encodeTlvDer (seqTlv [statusInfo, Asn1.parseTlvDer cmsDer])
    end
end
