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

  fun fail (k, c, m) = raise PkiConfig.PkiError {kind = k, code = c, message = m}
  fun octTlv bs = Asn1.TlvPrimitive {tag = Asn1Tag.octetStringTag, bytes = bs}
  fun oidTlv oid = Asn1.TlvPrimitive {tag = Asn1Tag.oidTag, bytes = Asn1Oid.encodeContent oid}
  fun intInfTlv n = Asn1.toTlv Asn1Config.der (Asn1.Integer n)
  fun genTimeTlv inst = Asn1.toTlv Asn1Config.der (Asn1.GeneralizedTime (Asn1Time.generalizedTimeFromInstant inst))

  fun spkiBitBytes (cert : X509.certificate) : Word8Vector.vector =
    case Asn1.parseTlvDer (#rawSpkiDer cert) of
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
      Asn1.TlvConstructed {children = [algTlv, Asn1.TlvPrimitive {bytes = nh, ...}, Asn1.TlvPrimitive {bytes = kh, ...}, serTlv], ...} =>
        let
          val h = PkiAlg.parseHashAlgId algTlv
          val ser = case Asn1.fromTlv Asn1Config.der serTlv of Asn1.Integer n => n | _ => fail (PkiConfig.OcspInvalid, "PKI-OCSP-CID", "bad CertID serial")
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
    case Asn1.fromTlv Asn1Config.ber tlv of
      Asn1.GeneralizedTime g =>
        (case Asn1Time.generalizedTimeToInstant g of SOME i => i | NONE => fail (PkiConfig.OcspInvalid, "PKI-OCSP-TIME", "non-UTC OCSP time"))
    | Asn1.UtcTime u => Asn1Time.utcTimeToInstant u
    | _ => fail (PkiConfig.OcspInvalid, "PKI-OCSP-TIME", "expected GeneralizedTime")

  fun parseSingleResponse (Asn1.TlvConstructed {children = cidTlv :: stTlv :: thisTlv :: rest, ...}) : single_response =
        let
          val cid = parseCertId cidTlv
          val status =
            case stTlv of
              Asn1.TlvPrimitive {tag, ...} =>
                if #tagClass tag = Asn1Tag.Context andalso #number tag = IntInf.fromInt 0 then Good
                else if #tagClass tag = Asn1Tag.Context andalso #number tag = IntInf.fromInt 2 then Unknown
                else fail (PkiConfig.OcspInvalid, "PKI-OCSP-ST", "bad CertStatus")
            | Asn1.TlvConstructed {tag, children} =>
                if #tagClass tag = Asn1Tag.Context andalso #number tag = IntInf.fromInt 1 then
                  (case children of
                     revTimeTlv :: _ => Revoked {revocationTime = parseGenTime revTimeTlv, reason = NONE}
                   | [] => fail (PkiConfig.OcspInvalid, "PKI-OCSP-REV", "missing revocationTime"))
                else fail (PkiConfig.OcspInvalid, "PKI-OCSP-ST", "bad CertStatus")
          val thisU = parseGenTime thisTlv
          val nextU =
            case List.find (fn Asn1.TlvConstructed {tag, ...} => #tagClass tag = Asn1Tag.Context andalso #number tag = IntInf.fromInt 0 | _ => false) rest of
              SOME (Asn1.TlvConstructed {children = [nt], ...}) => SOME (parseGenTime nt)
            | _ => NONE
        in {certId = cid, status = status, thisUpdate = thisU, nextUpdate = nextU} end
    | parseSingleResponse _ = fail (PkiConfig.OcspInvalid, "PKI-OCSP-SR", "malformed SingleResponse")

  fun parseBasicResponse (der : Word8Vector.vector) : basic_response =
    let
      val doc = Asn1Doc.parseBytesWith Asn1Config.ber der
        handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.OcspInvalid, "PKI-OCSP-BASIC", message)
      val (tbsTlv, algTlv, sigBsTlv, certsOpt) =
        case Asn1Doc.toTlv doc of
          Asn1.TlvConstructed {children = t0 :: t1 :: t2 :: rest, ...} => (t0, t1, t2, rest)
        | _ => fail (PkiConfig.OcspInvalid, "PKI-OCSP-BASIC", "malformed BasicOCSPResponse")
      val tbsDer = Option.getOpt (Asn1Doc.rawSlice (doc, Asn1Path.fromSegments [Asn1Path.Index 0]), Asn1.encodeTlvDer tbsTlv)
      val sigAlg = PkiAlg.parseSigAlgId PkiConfig.WebPkiCompat algTlv
      val sigBytes =
        case sigBsTlv of
          Asn1.TlvPrimitive {bytes, ...} =>
            if Word8Vector.length bytes >= 1 andalso Word8Vector.sub (bytes, 0) = 0w0 then
              Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, 1, NONE))
            else fail (PkiConfig.OcspInvalid, "PKI-OCSP-SIG", "bad OCSP signature BIT STRING")
        | _ => fail (PkiConfig.OcspInvalid, "PKI-OCSP-SIG", "bad OCSP signature")
      val certs =
        case certsOpt of
          [Asn1.TlvConstructed {tag, children = [Asn1.TlvConstructed {children = cTlvs, ...}]}] =>
            if #tagClass tag = Asn1Tag.Context andalso #number tag = IntInf.fromInt 0 then
              List.mapPartial (fn ct => SOME (X509.parseDerWith (PkiConfig.WebPkiCompat, PkiConfig.defaultLimits) (Asn1.encodeTlvDer ct)) handle _ => NONE) cTlvs
            else []
        | _ => []
      val tbsCh = case tbsTlv of Asn1.TlvConstructed {children, ...} => children | _ => fail (PkiConfig.OcspInvalid, "PKI-OCSP-DATA", "bad ResponseData")
      val rest0 =
        case tbsCh of
          Asn1.TlvConstructed {tag, ...} :: r =>
            if #tagClass tag = Asn1Tag.Context andalso #number tag = IntInf.fromInt 0 then r else tbsCh
        | _ => tbsCh
      val (_, prodTlv, respsTlv, extTail) =
        case rest0 of
          rId :: prod :: rs :: tail => (rId, prod, rs, tail)
        | _ => fail (PkiConfig.OcspInvalid, "PKI-OCSP-DATA", "ResponseData missing mandatory fields")
      val producedAt = parseGenTime prodTlv
      val responses =
        case respsTlv of
          Asn1.TlvConstructed {children, ...} => List.map parseSingleResponse children
        | _ => fail (PkiConfig.OcspInvalid, "PKI-OCSP-DATA", "responses must be SEQUENCE")
      val nonceRef = ref (NONE : Word8Vector.vector option)
      val () =
        case extTail of
          [Asn1.TlvConstructed {tag, children = [extsSeq]}] =>
            if #tagClass tag = Asn1Tag.Context andalso #number tag = IntInf.fromInt 1 then
              let val exts = X509Ext.parseExtensions {maxExtensions = 32} extsSeq
              in
                List.app (fn e =>
                  if #oid e = PkiOid.ocspNonce then
                    (case (Asn1.parseTlvDer (#rawValue e) handle _ => Asn1.TlvPrimitive {tag = Asn1Tag.octetStringTag, bytes = #rawValue e}) of
                       Asn1.TlvPrimitive {bytes = nb, ...} => nonceRef := SOME nb
                     | _ => nonceRef := SOME (#rawValue e))
                  else ()) exts
              end
            else ()
        | _ => ()
    in
      {producedAt = producedAt, responses = responses, nonce = !nonceRef, certs = certs,
       signatureAlgorithm = sigAlg, signatureBytes = sigBytes, tbsResponseDataDer = tbsDer}
    end

  fun parseResponse (der : Word8Vector.vector) : response =
    case (Asn1.parseTlvWith Asn1Config.ber der handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.OcspInvalid, "PKI-OCSP", message)) of
      Asn1.TlvConstructed {children = stTlv :: rest, ...} =>
        let
          val stCode =
            case Asn1.fromTlv Asn1Config.ber stTlv of
              Asn1.Enumerated n => IntInf.toInt n
            | _ => fail (PkiConfig.OcspInvalid, "PKI-OCSP-ST", "responseStatus must be ENUMERATED")
          val status =
            case stCode of
              0 => Successful | 1 => MalformedRequest | 2 => InternalError
            | 3 => TryLater | 5 => SigRequired | 6 => Unauthorized
            | _ => fail (PkiConfig.OcspInvalid, "PKI-OCSP-ST", "unknown OCSP responseStatus")
          val basic =
            case (status, rest) of
              (Successful, [Asn1.TlvConstructed {tag, children = [Asn1.TlvConstructed {children = [Asn1.TlvPrimitive {bytes = ob, ...}, Asn1.TlvPrimitive {bytes = rb, ...}], ...}]}]) =>
                if #tagClass tag = Asn1Tag.Context andalso #number tag = IntInf.fromInt 0 andalso Asn1Oid.decodeContent ob = PkiOid.ocspBasic then
                  SOME (parseBasicResponse rb)
                else NONE
            | _ => NONE
        in {status = status, basic = basic} end
    | _ => fail (PkiConfig.OcspInvalid, "PKI-OCSP", "malformed OCSPResponse")

  fun verifyStapled {responseDer, subject, issuer, verifyTime, expectedNonce} : cert_status option =
    (let
       val resp = parseResponse responseDer
     in
       case (#status resp, #basic resp) of
         (Successful, SOME br) =>
           let
             val nonceOk =
               case expectedNonce of
                 NONE => true
               | SOME expN => (case #nonce br of SOME gotN => ConstantTime.equalBytes (expN, gotN) | NONE => false)
             (* Verify signature against issuer directly, OR against an embedded delegated responder signed by issuer with id-kp-OCSPSigning! *)
             val sigOk =
               PkiKey.verify {key = #publicKey issuer, alg = #signatureAlgorithm br, data = #tbsResponseDataDer br, sigBytes = #signatureBytes br}
               orelse List.exists (fn rc =>
                 X509.isValidAt (rc, verifyTime)
                 andalso X509.verifySignature {cert = rc, issuerKey = #publicKey issuer}
                 andalso (case X509.extKeyUsage rc of SOME ekus => List.exists (fn o' => o' = PkiOid.ekuOcspSigning) ekus | NONE => false)
                 andalso PkiKey.verify {key = #publicKey rc, alg = #signatureAlgorithm br, data = #tbsResponseDataDer br, sigBytes = #signatureBytes br})
                 (#certs br)
             fun matchSr (sr : single_response) : bool =
               let val expCid = makeCertId {hash = #hashAlgorithm (#certId sr), issuer = issuer, subject = subject}
               in
                 #issuerNameHash (#certId sr) = #issuerNameHash expCid
                 andalso #issuerKeyHash (#certId sr) = #issuerKeyHash expCid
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
      val respId = Asn1.TlvConstructed {tag = Asn1Tag.context (true, 1), children = [PkiName.toTlv (#subject responderCert)]}
      val srTlvs = List.map (fn sr =>
        let
          val stTlv =
            case #status sr of
              Good => Asn1.TlvPrimitive {tag = Asn1Tag.context (false, 0), bytes = Word8Vector.fromList []}
            | Unknown => Asn1.TlvPrimitive {tag = Asn1Tag.context (false, 2), bytes = Word8Vector.fromList []}
            | Revoked {revocationTime, ...} =>
                Asn1.TlvConstructed {tag = Asn1Tag.context (true, 1), children = [genTimeTlv revocationTime]}
          val nuPart = case #nextUpdate sr of SOME nu => [Asn1.TlvConstructed {tag = Asn1Tag.context (true, 0), children = [genTimeTlv nu]}] | NONE => []
        in
          Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = encodeCertId (#certId sr) :: stTlv :: genTimeTlv (#thisUpdate sr) :: nuPart}
        end) responses
      val extPart =
        case nonce of
          NONE => []
        | SOME nb =>
            [Asn1.TlvConstructed {
              tag = Asn1Tag.context (true, 1),
              children = [Asn1.TlvConstructed {
                tag = Asn1Tag.sequenceTag,
                children = [Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [oidTlv PkiOid.ocspNonce, octTlv (Asn1.encodeTlvDer (octTlv nb))]}]
              }]
            }]
      val tbsTlv = Asn1.TlvConstructed {
        tag = Asn1Tag.sequenceTag,
        children = respId :: genTimeTlv producedAt :: Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = srTlvs} :: extPart
      }
      val tbsDer = Asn1.encodeTlvDer tbsTlv
      val sigBytes = PkiKey.sign rng {key = responderKey, alg = sigAlg, data = tbsDer}
      val certsPart =
        if null includeCerts then []
        else [Asn1.TlvConstructed {
          tag = Asn1Tag.context (true, 0),
          children = [Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = List.map (fn c => Asn1.parseTlvDer (#rawDer c)) includeCerts}]
        }]
      val basicDer = Asn1.encodeTlvDer (Asn1.TlvConstructed {
        tag = Asn1Tag.sequenceTag,
        children = [
          tbsTlv, PkiAlg.encodeSigAlgId sigAlg,
          Asn1.TlvPrimitive {tag = Asn1Tag.bitStringTag, bytes = Word8Vector.concat [Word8Vector.fromList [0w0], sigBytes]}
        ] @ certsPart
      })
      val respBytes = Asn1.TlvConstructed {
        tag = Asn1Tag.context (true, 0),
        children = [Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = [oidTlv PkiOid.ocspBasic, octTlv basicDer]}]
      }
    in
      Asn1.encodeTlvDer (Asn1.TlvConstructed {
        tag = Asn1Tag.sequenceTag,
        children = [Asn1.toTlv Asn1Config.der (Asn1.Enumerated (IntInf.fromInt 0)), respBytes]
      })
    end
end
