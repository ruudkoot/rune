(* X509Ocsp: RFC 6960 / RFC 5019 OCSP request builder, response parser,
   delegated responder verifier, TLS stapling validator, and responder signer
   (docs/plans/lib/pki.md, M9).

   Implements: X509_OCSP *)
structure X509Ocsp :> X509_OCSP =
struct
  datatype response_status = Successful | MalformedRequest | InternalError | TryLater | SigRequired | Unauthorized
  datatype cert_status = Good | Revoked of {revocationTime : DateTime.instant, reason : X509Crl.crl_reason option} | Unknown

  type cert_id = {
    hashAlgorithm : PkiAlg.hash_alg,
    issuerNameHash : Word8Vector.vector,
    issuerKeyHash : Word8Vector.vector,
    serialNumber : IntInf.int
  }

  type single_response = {
    certId : cert_id,
    status : cert_status,
    thisUpdate : DateTime.instant,
    nextUpdate : DateTime.instant option
  }

  type basic_response = {
    producedAt : DateTime.instant,
    responses : single_response list,
    nonce : Word8Vector.vector option,
    certs : X509.certificate list,
    signatureAlgorithm : PkiAlg.sig_alg,
    signatureBytes : Word8Vector.vector,
    tbsResponseDataDer : Word8Vector.vector
  }

  type response = {status : response_status, basic : basic_response option}

  datatype responder_id =
      RespByName of PkiName.name
    | RespByKey of Word8Vector.vector

  val fail = PkiAsn1.fail
  val octTlv = PkiAsn1.octTlv
  val oidTlv = PkiAsn1.oidTlv
  val intInfTlv = PkiAsn1.intInfTlv
  fun genTimeTlv inst = Asn1.toTlv Asn1Config.der (Asn1.GeneralizedTime (Asn1Time.generalizedTimeFromInstant inst))

  fun isSeqTag (tag : Asn1Tag.tag) =
    #tagClass tag = Asn1Tag.Universal andalso #number tag = IntInf.fromInt 16

  fun isOctTag (tag : Asn1Tag.tag) =
    #tagClass tag = Asn1Tag.Universal andalso #number tag = IntInf.fromInt 4

  fun isOidTag (tag : Asn1Tag.tag) =
    #tagClass tag = Asn1Tag.Universal andalso #number tag = IntInf.fromInt 6

  fun reasonFromInt 0 = SOME X509Crl.Unspecified | reasonFromInt 1 = SOME X509Crl.KeyCompromise
    | reasonFromInt 2 = SOME X509Crl.CaCompromise | reasonFromInt 3 = SOME X509Crl.AffiliationChanged
    | reasonFromInt 4 = SOME X509Crl.Superseded | reasonFromInt 5 = SOME X509Crl.CessationOfOperation
    | reasonFromInt 6 = SOME X509Crl.CertificateHold | reasonFromInt 8 = SOME X509Crl.RemoveFromCrl
    | reasonFromInt 9 = SOME X509Crl.PrivilegeWithdrawn | reasonFromInt 10 = SOME X509Crl.AaCompromise
    | reasonFromInt _ = NONE

  fun spkiBitBytes (cert : X509.certificate) : Word8Vector.vector =
    case (Asn1.parseTlvDer (#rawSpkiDer cert) handle Asn1Pos.Asn1Error _ => Asn1.TlvPrimitive {tag = Asn1Tag.nullTag, bytes = Word8Vector.fromList []}) of
      Asn1.TlvConstructed {children = [_, Asn1.TlvPrimitive {bytes, ...}], ...} =>
        if Word8Vector.length bytes >= 1 then Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, 1, NONE))
        else Word8Vector.fromList []
    | _ => Word8Vector.fromList []

  fun makeCertId {hash, issuer, subject} : cert_id =
    {
      hashAlgorithm = hash,
      issuerNameHash = PkiAlg.hashBytes (hash, PkiName.encodeDer (#subject issuer)),
      issuerKeyHash = PkiAlg.hashBytes (hash, spkiBitBytes issuer),
      serialNumber = #serialNumber subject
    }

  fun encodeCertId ({hashAlgorithm, issuerNameHash, issuerKeyHash, serialNumber} : cert_id) : Asn1.tlv =
    Asn1.TlvConstructed {
      tag = Asn1Tag.sequenceTag,
      children = [PkiAlg.encodeHashAlgId hashAlgorithm, octTlv issuerNameHash, octTlv issuerKeyHash, intInfTlv serialNumber]
    }

  fun parseCertId (tlv : Asn1.tlv) : cert_id =
    case tlv of
      Asn1.TlvConstructed {tag, children = [algTlv, Asn1.TlvPrimitive {tag = t1, bytes = nh}, Asn1.TlvPrimitive {tag = t2, bytes = kh}, serTlv]} =>
        if not (isSeqTag tag) orelse not (isOctTag t1) orelse not (isOctTag t2) then
          fail (PkiConfig.OcspInvalid, "PKI-OCSP-CID", "malformed CertID")
        else
        let
          val h = PkiAlg.parseHashAlgId algTlv
          val ser =
            case (Asn1.fromTlv Asn1Config.der serTlv
                  handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.OcspInvalid, "PKI-OCSP-CID", message)) of
              Asn1.Integer n => n
            | _ => fail (PkiConfig.OcspInvalid, "PKI-OCSP-CID", "bad CertID serial")
        in {hashAlgorithm = h, issuerNameHash = nh, issuerKeyHash = kh, serialNumber = ser} end
    | _ => fail (PkiConfig.OcspInvalid, "PKI-OCSP-CID", "malformed CertID")

  fun buildRequest {certIds, nonce} : Word8Vector.vector =
    let
      val reqList = Asn1.TlvConstructed {
        tag = Asn1Tag.sequenceTag,
        children = List.map (fn cid => Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [encodeCertId cid]}) certIds
      }
      val extPart =
        case nonce of
          NONE => []
        | SOME nb =>
            let
              val ext = Asn1.TlvConstructed {
                tag = Asn1Tag.sequenceTag,
                children = [oidTlv PkiOid.ocspNonce, octTlv (Asn1.encodeTlvDer (octTlv nb))]
              }
            in [Asn1.TlvConstructed {tag = Asn1Tag.context (true, 2), children = [Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [ext]}]}] end
      val tbsReq = Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = reqList :: extPart}
    in Asn1.encodeTlvDer (Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [tbsReq]}) end

  fun parseGenTime tlv =
    case (Asn1.fromTlv Asn1Config.ber tlv
          handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.OcspInvalid, "PKI-OCSP-TIME", message)) of
      Asn1.GeneralizedTime g =>
        (case Asn1Time.generalizedTimeToInstant g of SOME i => i | NONE => fail (PkiConfig.OcspInvalid, "PKI-OCSP-TIME", "non-UTC OCSP time"))
    | Asn1.UtcTime u => Asn1Time.utcTimeToInstant u
    | _ => fail (PkiConfig.OcspInvalid, "PKI-OCSP-TIME", "expected GeneralizedTime")

  fun parseSingleResponse (tlv : Asn1.tlv) : single_response * bool =
    case tlv of
      Asn1.TlvConstructed {tag, children = cidTlv :: stTlv :: thisTlv :: rest} =>
        if not (isSeqTag tag) then fail (PkiConfig.OcspInvalid, "PKI-OCSP-SR", "SingleResponse must be SEQUENCE")
        else
        let
          val cid = parseCertId cidTlv
          val status =
            case stTlv of
              Asn1.TlvPrimitive {tag = stTag, ...} =>
                if #tagClass stTag = Asn1Tag.Context andalso #number stTag = IntInf.fromInt 0 then Good
                else if #tagClass stTag = Asn1Tag.Context andalso #number stTag = IntInf.fromInt 2 then Unknown
                else fail (PkiConfig.OcspInvalid, "PKI-OCSP-ST", "bad CertStatus")
            | Asn1.TlvConstructed {tag = stTag, children} =>
                if #tagClass stTag = Asn1Tag.Context andalso #number stTag = IntInf.fromInt 1 then
                  (case children of
                     [revTimeTlv] => Revoked {revocationTime = parseGenTime revTimeTlv, reason = NONE}
                   | [revTimeTlv, Asn1.TlvConstructed {tag = rTag, children = [rEnum]}] =>
                       if #tagClass rTag = Asn1Tag.Context andalso #number rTag = IntInf.fromInt 0 then
                         let
                           val rOpt =
                             case (Asn1.fromTlv Asn1Config.ber rEnum
                                   handle Asn1Pos.Asn1Error _ => Asn1.Null) of
                               Asn1.Enumerated n =>
                                 if IntInf.>= (n, IntInf.fromInt 0) andalso IntInf.<= (n, IntInf.fromInt 10) then
                                   reasonFromInt (IntInf.toInt n)
                                 else NONE
                             | _ => NONE
                         in Revoked {revocationTime = parseGenTime revTimeTlv, reason = rOpt} end
                       else fail (PkiConfig.OcspInvalid, "PKI-OCSP-REV", "malformed revocationReason")
                   | _ => fail (PkiConfig.OcspInvalid, "PKI-OCSP-REV", "malformed RevokedInfo"))
                else fail (PkiConfig.OcspInvalid, "PKI-OCSP-ST", "bad CertStatus")
          val thisU = parseGenTime thisTlv
          val nextURef = ref (NONE : DateTime.instant option)
          val badCritRef = ref false
          val () = List.app (fn f =>
            case f of
              Asn1.TlvConstructed {tag = ft, children = [inner]} =>
                if #tagClass ft = Asn1Tag.Context then
                  case PkiAsn1.tagNumber ft of
                    SOME 0 => nextURef := SOME (parseGenTime inner)
                  | SOME 1 =>
                      let val exts = X509Ext.parseExtensions {maxExtensions = 32} inner
                      in
                        if List.exists (fn e => #critical e andalso #oid e <> PkiOid.extCtOcspScts) exts then
                          badCritRef := true
                        else ()
                      end
                  | _ => fail (PkiConfig.OcspInvalid, "PKI-OCSP-SR", "unexpected SingleResponse field")
                else fail (PkiConfig.OcspInvalid, "PKI-OCSP-SR", "unexpected SingleResponse field")
            | _ => fail (PkiConfig.OcspInvalid, "PKI-OCSP-SR", "malformed SingleResponse field")) rest
        in ({certId = cid, status = status, thisUpdate = thisU, nextUpdate = !nextURef}, !badCritRef) end
    | _ => fail (PkiConfig.OcspInvalid, "PKI-OCSP-SR", "malformed SingleResponse")

  fun parseResponderId (tlv : Asn1.tlv) : responder_id =
    case tlv of
      Asn1.TlvConstructed {tag, children = [inner]} =>
        if #tagClass tag = Asn1Tag.Context then
          case PkiAsn1.tagNumber tag of
            SOME 1 => RespByName (PkiName.parseTlv (inner, SOME (Asn1.encodeTlvDer inner)))
          | SOME 2 =>
              (case inner of
                 Asn1.TlvPrimitive {tag = kt, bytes} =>
                   if isOctTag kt then RespByKey bytes
                   else fail (PkiConfig.OcspInvalid, "PKI-OCSP-RID", "ResponderID byKey must be OCTET STRING")
               | _ => fail (PkiConfig.OcspInvalid, "PKI-OCSP-RID", "ResponderID byKey must be OCTET STRING"))
          | _ => fail (PkiConfig.OcspInvalid, "PKI-OCSP-RID", "invalid ResponderID choice")
        else fail (PkiConfig.OcspInvalid, "PKI-OCSP-RID", "ResponderID must be context-tagged")
    | _ => fail (PkiConfig.OcspInvalid, "PKI-OCSP-RID", "malformed ResponderID")

  fun parseBasicResponseFull (der : Word8Vector.vector) : basic_response * responder_id * bool =
    let
      val () =
        if Word8Vector.length der > #maxCertBytes PkiConfig.defaultLimits then
          fail (PkiConfig.SecurityLimitExceeded, "PKI-OCSP-SIZE", "BasicOCSPResponse exceeds size limit")
        else ()
      val cfg = PkiConfig.asn1ConfigFor (PkiConfig.WebPkiCompat, PkiConfig.defaultLimits)
      val doc = Asn1Doc.parseBytes cfg der
        handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.OcspInvalid, "PKI-OCSP-BASIC", message)
      val (tbsTlv, algTlv, sigBsTlv, certsOpt) =
        case Asn1Doc.toTlv doc of
          Asn1.TlvConstructed {tag, children = t0 :: t1 :: t2 :: rest} =>
            if isSeqTag tag then (t0, t1, t2, rest)
            else fail (PkiConfig.OcspInvalid, "PKI-OCSP-BASIC", "BasicOCSPResponse must be SEQUENCE")
        | _ => fail (PkiConfig.OcspInvalid, "PKI-OCSP-BASIC", "malformed BasicOCSPResponse")
      val tbsDer = Option.getOpt (Asn1Doc.rawSlice (doc, Asn1Path.fromSegments [Asn1Path.Index 0]), Asn1.encodeTlvDer tbsTlv)
      val sigAlg = PkiAlg.parseSigAlgId PkiConfig.WebPkiCompat algTlv
      val sigBytes =
        case sigBsTlv of
          Asn1.TlvPrimitive {tag, bytes} =>
            if #tagClass tag = Asn1Tag.Universal andalso #number tag = IntInf.fromInt 3
               andalso Word8Vector.length bytes >= 1 andalso Word8Vector.sub (bytes, 0) = 0w0 then
              Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, 1, NONE))
            else fail (PkiConfig.OcspInvalid, "PKI-OCSP-SIG", "bad OCSP signature BIT STRING")
        | _ => fail (PkiConfig.OcspInvalid, "PKI-OCSP-SIG", "bad OCSP signature")
      val certs =
        case certsOpt of
          [] => []
        | [Asn1.TlvConstructed {tag, children = [Asn1.TlvConstructed {tag = st, children = cTlvs}]}] =>
            if #tagClass tag = Asn1Tag.Context andalso #number tag = IntInf.fromInt 0 andalso isSeqTag st then
              let
                fun parseIdx (_, []) = []
                  | parseIdx (i, ct :: rest) =
                      let
                        val raw =
                          Option.getOpt (
                            Asn1Doc.rawSlice (doc, Asn1Path.fromSegments [Asn1Path.Index 3, Asn1Path.Index 0, Asn1Path.Index i]),
                            Asn1.encodeTlvDer ct)
                        val cOpt = SOME (X509.parseDerWith (PkiConfig.WebPkiCompat, PkiConfig.defaultLimits) raw) handle _ => NONE
                      in
                        case cOpt of SOME c => c :: parseIdx (i + 1, rest) | NONE => parseIdx (i + 1, rest)
                      end
              in parseIdx (0, cTlvs) end
            else []
        | _ => []
      val tbsCh =
        case tbsTlv of
          Asn1.TlvConstructed {tag, children} =>
            if isSeqTag tag then children else fail (PkiConfig.OcspInvalid, "PKI-OCSP-DATA", "ResponseData must be SEQUENCE")
        | _ => fail (PkiConfig.OcspInvalid, "PKI-OCSP-DATA", "bad ResponseData")
      val rest0 =
        case tbsCh of
          Asn1.TlvConstructed {tag, children = [vTlv]} :: r =>
            if #tagClass tag = Asn1Tag.Context andalso #number tag = IntInf.fromInt 0 then
              (case (Asn1.fromTlv Asn1Config.ber vTlv
                     handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.OcspInvalid, "PKI-OCSP-VER", message)) of
                 Asn1.Integer v =>
                   if v = IntInf.fromInt 0 then r
                   else fail (PkiConfig.OcspInvalid, "PKI-OCSP-VER", "unsupported OCSP ResponseData version")
               | _ => fail (PkiConfig.OcspInvalid, "PKI-OCSP-VER", "bad OCSP version"))
            else tbsCh
        | _ => tbsCh
      val (rIdTlv, prodTlv, respsTlv, extTail) =
        case rest0 of
          rId :: prod :: rs :: tail => (rId, prod, rs, tail)
        | _ => fail (PkiConfig.OcspInvalid, "PKI-OCSP-DATA", "ResponseData missing mandatory fields")
      val respId = parseResponderId rIdTlv
      val producedAt = parseGenTime prodTlv
      val (responses, singleCritBad) =
        case respsTlv of
          Asn1.TlvConstructed {tag, children} =>
            if isSeqTag tag then
              let val parsed = List.map parseSingleResponse children
              in (List.map #1 parsed, List.exists #2 parsed) end
            else fail (PkiConfig.OcspInvalid, "PKI-OCSP-DATA", "responses must be SEQUENCE")
        | _ => fail (PkiConfig.OcspInvalid, "PKI-OCSP-DATA", "responses must be SEQUENCE")
      val nonceRef = ref (NONE : Word8Vector.vector option)
      val respCritBad = ref false
      val () =
        case extTail of
          [] => ()
        | [Asn1.TlvConstructed {tag, children = [extsSeq]}] =>
            if #tagClass tag = Asn1Tag.Context andalso #number tag = IntInf.fromInt 1 then
              let val exts = X509Ext.parseExtensions {maxExtensions = 32} extsSeq
              in
                List.app (fn e =>
                  if #oid e = PkiOid.ocspNonce then
                    (case (Asn1.parseTlvDer (#rawValue e) handle _ => Asn1.TlvPrimitive {tag = Asn1Tag.octetStringTag, bytes = #rawValue e}) of
                       Asn1.TlvPrimitive {bytes = nb, ...} => nonceRef := SOME nb
                     | _ => nonceRef := SOME (#rawValue e))
                  else if #critical e then respCritBad := true
                  else ()) exts
              end
            else fail (PkiConfig.OcspInvalid, "PKI-OCSP-EXT", "unexpected field in ResponseData")
        | _ => fail (PkiConfig.OcspInvalid, "PKI-OCSP-EXT", "unexpected trailing fields in ResponseData")
      val br : basic_response = {
        producedAt = producedAt, responses = responses, nonce = !nonceRef, certs = certs,
        signatureAlgorithm = sigAlg, signatureBytes = sigBytes, tbsResponseDataDer = tbsDer
      }
    in
      (br, respId, singleCritBad orelse !respCritBad)
    end

  fun parseResponseFull (der : Word8Vector.vector) : response * (responder_id * bool) option =
    let
      val () =
        if Word8Vector.length der > #maxCertBytes PkiConfig.defaultLimits then
          fail (PkiConfig.SecurityLimitExceeded, "PKI-OCSP-SIZE", "OCSPResponse exceeds size limit")
        else ()
      val cfg = PkiConfig.asn1ConfigFor (PkiConfig.WebPkiCompat, PkiConfig.defaultLimits)
    in
      case (Asn1.parseTlvWith cfg der handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.OcspInvalid, "PKI-OCSP", message)) of
        Asn1.TlvConstructed {tag, children = stTlv :: rest} =>
          if not (isSeqTag tag) then fail (PkiConfig.OcspInvalid, "PKI-OCSP", "OCSPResponse must be SEQUENCE")
          else
          let
            val stCode =
              case (Asn1.fromTlv cfg stTlv
                    handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.OcspInvalid, "PKI-OCSP-ST", message)) of
                Asn1.Enumerated n => PkiAsn1.intInfToIntBounded (PkiConfig.OcspInvalid, "PKI-OCSP-ST", "unknown OCSP responseStatus", 0, 6, n)
              | _ => fail (PkiConfig.OcspInvalid, "PKI-OCSP-ST", "responseStatus must be ENUMERATED")
            val status =
              case stCode of
                0 => Successful | 1 => MalformedRequest | 2 => InternalError
              | 3 => TryLater | 5 => SigRequired | 6 => Unauthorized
              | _ => fail (PkiConfig.OcspInvalid, "PKI-OCSP-ST", "unknown OCSP responseStatus")
            val (basicOpt, metaOpt) =
              case (status, rest) of
                (Successful, [Asn1.TlvConstructed {tag = rt, children = [Asn1.TlvConstructed {tag = rbt, children = [Asn1.TlvPrimitive {tag = ot, bytes = ob}, Asn1.TlvPrimitive {tag = bt, bytes = rb}]}]}]) =>
                  if #tagClass rt = Asn1Tag.Context andalso #number rt = IntInf.fromInt 0
                     andalso isSeqTag rbt andalso isOidTag ot andalso isOctTag bt
                     andalso PkiAsn1.decodeOid ("PKI-OCSP-TYPE", ob) = PkiOid.ocspBasic then
                    let val (br, rid, badCrit) = parseBasicResponseFull rb
                    in (SOME br, SOME (rid, badCrit)) end
                  else (NONE, NONE)
              | _ => (NONE, NONE)
          in ({status = status, basic = basicOpt}, metaOpt) end
      | _ => fail (PkiConfig.OcspInvalid, "PKI-OCSP", "malformed OCSPResponse")
    end

  fun parseResponse der = #1 (parseResponseFull der)

  fun responderMatchesCert (rid : responder_id, cert : X509.certificate) : bool =
    case rid of
      RespByName nm => PkiName.equal (nm, #subject cert)
    | RespByKey kh => ConstantTime.equalBytes (kh, Sha1.digest (spkiBitBytes cert))

  fun certHasBadCriticalExt (cert : X509.certificate) : bool =
    List.exists (fn e =>
      case #parsed e of
        X509Ext.ExtCtPrecertPoison => true
      | X509Ext.ExtUnknown _ => #critical e
      | _ => false) (#extensions cert)

  fun isMd5SigAlg (PkiAlg.RsaPkcs1 PkiAlg.Md5) = true
    | isMd5SigAlg (PkiAlg.RsaPss {hash = PkiAlg.Md5, ...}) = true
    | isMd5SigAlg (PkiAlg.RsaPss {mgfHash = PkiAlg.Md5, ...}) = true
    | isMd5SigAlg (PkiAlg.Ecdsa PkiAlg.Md5) = true
    | isMd5SigAlg _ = false

  fun verifyStapled {responseDer, subject, issuer, verifyTime, expectedNonce} : cert_status option =
    (let
       val (resp, metaOpt) = parseResponseFull responseDer
     in
       case (#status resp, #basic resp, metaOpt) of
         (Successful, SOME br, SOME (rid, badCrit)) =>
           if badCrit orelse isMd5SigAlg (#signatureAlgorithm br) then NONE
           else
           let
             val nonceOk =
               case expectedNonce of
                 NONE => true
               | SOME expN => (case #nonce br of SOME gotN => ConstantTime.equalBytes (expN, gotN) | NONE => false)
             (* Verify signature against issuer directly, OR against an embedded delegated responder signed by issuer with id-kp-OCSPSigning! *)
             val directOk =
               responderMatchesCert (rid, issuer)
               andalso PkiKey.verify {key = #publicKey issuer, alg = #signatureAlgorithm br, data = #tbsResponseDataDer br, sigBytes = #signatureBytes br}
             val delegatedOk =
               List.exists (fn rc =>
                 responderMatchesCert (rid, rc)
                 andalso PkiName.equal (#issuer rc, #subject issuer)
                 andalso X509.isValidAt (rc, verifyTime)
                 andalso not (certHasBadCriticalExt rc)
                 andalso X509.verifySignature {cert = rc, issuerKey = #publicKey issuer}
                 andalso (case X509.extKeyUsage rc of SOME ekus => List.exists (fn o' => o' = PkiOid.ekuOcspSigning) ekus | NONE => false)
                 andalso (case X509.keyUsage rc of NONE => true | SOME ku => #digitalSignature ku orelse #contentCommitment ku)
                 andalso PkiKey.verify {key = #publicKey rc, alg = #signatureAlgorithm br, data = #tbsResponseDataDer br, sigBytes = #signatureBytes br})
                 (#certs br)
             val sigOk = directOk orelse delegatedOk
             fun matchSr (sr : single_response) : bool =
               if #hashAlgorithm (#certId sr) = PkiAlg.Md5 then false
               else
                 let val expCid = makeCertId {hash = #hashAlgorithm (#certId sr), issuer = issuer, subject = subject}
                 in
                   ConstantTime.equalBytes (#issuerNameHash (#certId sr), #issuerNameHash expCid)
                   andalso ConstantTime.equalBytes (#issuerKeyHash (#certId sr), #issuerKeyHash expCid)
                   andalso #serialNumber (#certId sr) = #serialNumber expCid
                   andalso DateTime.compareInstant (#thisUpdate sr, verifyTime) <> GREATER
                   andalso (case #nextUpdate sr of NONE => true | SOME nu => DateTime.compareInstant (verifyTime, nu) <> GREATER)
                 end
           in
             if not (nonceOk andalso sigOk) then NONE
             else Option.map #status (List.find matchSr (#responses br))
           end
       | _ => NONE
     end)
    handle _ => NONE

  fun issueBasicResponse rng {responderCert, responderKey, sigAlg, producedAt, responses, nonce, includeCerts} : Word8Vector.vector =
    let
      val respId = PkiAsn1.ctxTlv (1, [PkiName.toTlv (#subject responderCert)])
      val srTlvs = List.map (fn sr =>
        let
          val stTlv =
            case #status sr of
              Good => Asn1.TlvPrimitive {tag = Asn1Tag.context (false, 0), bytes = Word8Vector.fromList []}
            | Unknown => Asn1.TlvPrimitive {tag = Asn1Tag.context (false, 2), bytes = Word8Vector.fromList []}
            | Revoked {revocationTime, reason} =>
                let
                  val rPart =
                    case reason of
                      NONE => []
                    | SOME r =>
                        let
                          val rInt =
                            case r of
                              X509Crl.Unspecified => 0 | X509Crl.KeyCompromise => 1 | X509Crl.CaCompromise => 2
                            | X509Crl.AffiliationChanged => 3 | X509Crl.Superseded => 4 | X509Crl.CessationOfOperation => 5
                            | X509Crl.CertificateHold => 6 | X509Crl.RemoveFromCrl => 8 | X509Crl.PrivilegeWithdrawn => 9
                            | X509Crl.AaCompromise => 10
                        in [PkiAsn1.ctxTlv (0, [Asn1.toTlv Asn1Config.der (Asn1.Enumerated (IntInf.fromInt rInt))])] end
                in PkiAsn1.ctxTlv (1, genTimeTlv revocationTime :: rPart) end
          val nuPart = case #nextUpdate sr of SOME nu => [PkiAsn1.ctxTlv (0, [genTimeTlv nu])] | NONE => []
        in
          PkiAsn1.seqTlv (encodeCertId (#certId sr) :: stTlv :: genTimeTlv (#thisUpdate sr) :: nuPart)
        end) responses
      val extPart =
        case nonce of
          NONE => []
        | SOME nb =>
            [PkiAsn1.ctxTlv (1, [PkiAsn1.seqTlv [PkiAsn1.seqTlv [oidTlv PkiOid.ocspNonce, octTlv (Asn1.encodeTlvDer (octTlv nb))]]])]
      val tbsTlv = PkiAsn1.seqTlv (respId :: genTimeTlv producedAt :: PkiAsn1.seqTlv srTlvs :: extPart)
      val tbsDer = Asn1.encodeTlvDer tbsTlv
      val sigBytes = PkiKey.sign rng {key = responderKey, alg = sigAlg, data = tbsDer}
      val certsPart =
        if null includeCerts then []
        else [PkiAsn1.ctxTlv (0, [PkiAsn1.seqTlv (List.map (fn c => Asn1.parseTlvDer (#rawDer c)) includeCerts)])]
      val basicDer = Asn1.encodeTlvDer (PkiAsn1.seqTlv (
        [tbsTlv, PkiAlg.encodeSigAlgId sigAlg, PkiAsn1.bitStringTlv sigBytes] @ certsPart))
      val respBytes = PkiAsn1.ctxTlv (0, [PkiAsn1.seqTlv [oidTlv PkiOid.ocspBasic, octTlv basicDer]])
    in
      Asn1.encodeTlvDer (PkiAsn1.seqTlv [Asn1.toTlv Asn1Config.der (Asn1.Enumerated (IntInf.fromInt 0)), respBytes])
    end
end
