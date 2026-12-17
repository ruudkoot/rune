(* X509Crl: RFC 5280 section 5 X.509 v2 CRL parser, delta CRL merger,
   signature verifier, and issuer (docs/plans/lib/pki.md, M9).

   Implements: X509_CRL *)
structure X509Crl :> X509_CRL =
struct
  datatype crl_reason =
      Unspecified | KeyCompromise | CaCompromise | AffiliationChanged
    | Superseded | CessationOfOperation | CertificateHold
    | RemoveFromCrl | PrivilegeWithdrawn | AaCompromise

  type revoked_entry = {
    serialNumber : IntInf.int,
    revocationDate : DateTime.instant,
    reason : crl_reason option,
    invalidityDate : DateTime.instant option
  }

  type crl = {
    version : int,
    signatureAlgorithm : PkiAlg.sig_alg,
    issuer : PkiName.name,
    thisUpdate : DateTime.instant,
    nextUpdate : DateTime.instant option,
    revoked : revoked_entry list,
    crlNumber : IntInf.int option,
    deltaCrlIndicator : IntInf.int option,
    authorityKeyId : X509Ext.authority_key_id option,
    extensions : X509Ext.extension list,
    signatureBytes : Word8Vector.vector,
    rawDer : Word8Vector.vector,
    tbsDer : Word8Vector.vector
  }

  datatype check_result = NotRevoked | Revoked of revoked_entry

  fun fail (k, c, m) = raise PkiConfig.PkiError {kind = k, code = c, message = m}

  fun reasonFromInt 0 = SOME Unspecified | reasonFromInt 1 = SOME KeyCompromise
    | reasonFromInt 2 = SOME CaCompromise | reasonFromInt 3 = SOME AffiliationChanged
    | reasonFromInt 4 = SOME Superseded | reasonFromInt 5 = SOME CessationOfOperation
    | reasonFromInt 6 = SOME CertificateHold | reasonFromInt 8 = SOME RemoveFromCrl
    | reasonFromInt 9 = SOME PrivilegeWithdrawn | reasonFromInt 10 = SOME AaCompromise
    | reasonFromInt _ = NONE

  fun reasonToInt r =
    case r of
      Unspecified => 0 | KeyCompromise => 1 | CaCompromise => 2 | AffiliationChanged => 3
    | Superseded => 4 | CessationOfOperation => 5 | CertificateHold => 6
    | RemoveFromCrl => 8 | PrivilegeWithdrawn => 9 | AaCompromise => 10

  fun isTimeTlv (Asn1.TlvPrimitive {tag, ...}) =
        #tagClass tag = Asn1Tag.Universal andalso (#number tag = IntInf.fromInt 23 orelse #number tag = IntInf.fromInt 24)
    | isTimeTlv _ = false

  fun parseTimeTlv (cfg, tlv) =
    case (Asn1.fromTlv cfg tlv handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, "PKI-CRL-TIME", message)) of
      Asn1.UtcTime u => Asn1Time.utcTimeToInstant u
    | Asn1.GeneralizedTime g =>
        (case Asn1Time.generalizedTimeToInstant g of SOME i => i | NONE => fail (PkiConfig.MalformedDer, "PKI-CRL-TIME", "non-UTC CRL time"))
    | _ => fail (PkiConfig.MalformedDer, "PKI-CRL-TIME", "expected UTCTime or GeneralizedTime")

  fun encodeTimeTlv (inst : DateTime.instant) : Asn1.tlv =
    let
      val {year, ...} = CivilDate.toYmd (#date (Asn1Time.generalizedTimeFromInstant inst))
    in
      if year >= 1950 andalso year <= 2049 then
        Asn1.toTlv Asn1Config.der (Asn1.UtcTime (Asn1Time.utcTimeFromInstant inst))
      else
        Asn1.toTlv Asn1Config.der (Asn1.GeneralizedTime (Asn1Time.generalizedTimeFromInstant inst))
    end

  fun parseRevokedEntry (cfg, tlv) : revoked_entry =
    case tlv of
      Asn1.TlvConstructed {children = serTlv :: dtTlv :: extOpt, ...} =>
        let
          val serial = case Asn1.fromTlv cfg serTlv of Asn1.Integer n => n | _ => fail (PkiConfig.MalformedDer, "PKI-CRL-SER", "bad revoked serial")
          val revDate = parseTimeTlv (cfg, dtTlv)
          val reasonRef = ref (NONE : crl_reason option)
          val invRef = ref (NONE : DateTime.instant option)
          val () =
            case extOpt of
              [extsTlv] =>
                let val exts = X509Ext.parseExtensions {maxExtensions = 32} extsTlv
                in
                  List.app (fn e =>
                    if #oid e = PkiOid.extCrlReason then
                      (case Asn1.fromTlv cfg (Asn1.parseTlvDer (#rawValue e)) of
                         Asn1.Enumerated n => reasonRef := reasonFromInt (IntInf.toInt n)
                       | _ => ())
                    else if #oid e = PkiOid.extInvalidityDate then
                      (invRef := SOME (parseTimeTlv (cfg, Asn1.parseTlvDer (#rawValue e))) handle _ => ())
                    else ()) exts
                end
            | _ => ()
        in {serialNumber = serial, revocationDate = revDate, reason = !reasonRef, invalidityDate = !invRef} end
    | _ => fail (PkiConfig.MalformedDer, "PKI-CRL-ENT", "malformed revokedCertificates entry")

  fun parseDerWith (policy, lim) der =
    let
      val () = if Word8Vector.length der > #maxCrlBytes lim then fail (PkiConfig.SecurityLimitExceeded, "PKI-CRL-SIZE", "CRL exceeds maxCrlBytes") else ()
      val cfg = PkiConfig.asn1ConfigFor (policy, lim)
      val doc = Asn1Doc.parseBytesWith cfg der
        handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, "PKI-CRL-DER", message)
      val (tbsTlv, outerAlgTlv, sigBsTlv) =
        case Asn1Doc.toTlv doc of
          Asn1.TlvConstructed {children = [t0, t1, t2], ...} => (t0, t1, t2)
        | _ => fail (PkiConfig.MalformedDer, "PKI-CRL", "CertificateList must have 3 fields")
      val tbsDer = Option.getOpt (Asn1Doc.rawSlice (doc, Asn1Path.fromSegments [Asn1Path.Index 0]), Asn1.encodeTlvDer tbsTlv)
      val outerAlg = PkiAlg.parseSigAlgId policy outerAlgTlv
      val sigBytes =
        case sigBsTlv of
          Asn1.TlvPrimitive {tag, bytes} =>
            if #number tag = IntInf.fromInt 3 andalso Word8Vector.length bytes >= 1 andalso Word8Vector.sub (bytes, 0) = 0w0 then
              Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, 1, NONE))
            else fail (PkiConfig.MalformedDer, "PKI-CRL-SIG", "bad CRL signature BIT STRING")
        | _ => fail (PkiConfig.MalformedDer, "PKI-CRL-SIG", "bad CRL signature")
      val tbsCh = case tbsTlv of Asn1.TlvConstructed {children, ...} => children | _ => fail (PkiConfig.MalformedDer, "PKI-CRL-TBS", "bad TBSCertList")
      val (version, rest0) =
        case tbsCh of
          (t0 as Asn1.TlvPrimitive {tag, ...}) :: r =>
            if #tagClass tag = Asn1Tag.Universal andalso #number tag = IntInf.fromInt 2 then
              (case Asn1.fromTlv cfg t0 of Asn1.Integer v => (IntInf.toInt v + 1, r) | _ => (1, tbsCh))
            else (1, tbsCh)
        | _ => (1, tbsCh)
      val (tbsAlgTlv, issTlv, thisTlv, tail1) =
        case rest0 of
          a :: b :: c :: r => (a, b, c, r)
        | _ => fail (PkiConfig.MalformedDer, "PKI-CRL-FIELDS", "TBSCertList missing required fields")
      val tbsAlg = PkiAlg.parseSigAlgId policy tbsAlgTlv
      val () = if outerAlg <> tbsAlg then fail (PkiConfig.MalformedDer, "PKI-CRL-ALG", "CRL outer signatureAlgorithm != TBSCertList.signature") else ()
      val issuer = PkiName.parseTlv (issTlv, SOME (Asn1.encodeTlvDer issTlv))
      val thisUpdate = parseTimeTlv (cfg, thisTlv)
      val (nextUpdate, tail2) =
        case tail1 of
          t :: r => if isTimeTlv t then (SOME (parseTimeTlv (cfg, t)), r) else (NONE, tail1)
        | [] => (NONE, [])
      val (revoked, tail3) =
        case tail2 of
          Asn1.TlvConstructed {tag, children} :: r =>
            if #tagClass tag = Asn1Tag.Universal andalso #number tag = IntInf.fromInt 16 then
              if length children > #maxCrlEntries lim then
                fail (PkiConfig.SecurityLimitExceeded, "PKI-CRL-LIMIT", "CRL entries exceed maxCrlEntries")
              else (List.map (fn ch => parseRevokedEntry (cfg, ch)) children, r)
            else ([], tail2)
        | _ => ([], tail2)
      val exts =
        case tail3 of
          [Asn1.TlvConstructed {tag, children = [extsSeq]}] =>
            if #tagClass tag = Asn1Tag.Context andalso #number tag = IntInf.fromInt 0 then
              X509Ext.parseExtensions {maxExtensions = #maxExtensions lim} extsSeq
            else []
        | _ => []
      fun findIntExt oid =
        case List.find (fn e => #oid e = oid) exts of
          SOME e => (case Asn1.fromTlv cfg (Asn1.parseTlvDer (#rawValue e)) of Asn1.Integer n => SOME n | _ => NONE)
        | NONE => NONE
      val akiOpt =
        case List.find (fn e => #oid e = PkiOid.extAuthorityKeyId) exts of
          SOME {parsed = X509Ext.ExtAuthorityKeyId a, ...} => SOME a
        | _ => NONE
    in
      {version = version, signatureAlgorithm = outerAlg, issuer = issuer,
       thisUpdate = thisUpdate, nextUpdate = nextUpdate, revoked = revoked,
       crlNumber = findIntExt PkiOid.extCrlNumber, deltaCrlIndicator = findIntExt PkiOid.extDeltaCrlIndicator,
       authorityKeyId = akiOpt, extensions = exts,
       signatureBytes = sigBytes, rawDer = der, tbsDer = tbsDer}
    end

  fun parseDer der = parseDerWith (PkiConfig.WebPkiCompat, PkiConfig.defaultLimits) der
  fun parsePem pem =
    let val blk = Asn1.parsePem pem handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedPem, "PKI-CRL-PEM", message)
    in
      if #label blk = "X509 CRL" then parseDer (#bytes blk)
      else fail (PkiConfig.MalformedPem, "PKI-CRL-PEM", "expected X509 CRL PEM block")
    end
  fun encodePem (c : crl) = Asn1.encodePem {label = "X509 CRL", headers = [], bytes = #rawDer c}

  fun verifySignature {crl = c, issuerKey} =
    PkiKey.verify {key = issuerKey, alg = #signatureAlgorithm c, data = #tbsDer c, sigBytes = #signatureBytes c}

  fun isFreshAt (c : crl, t : DateTime.instant) : bool =
    DateTime.compareInstant (#thisUpdate c, t) <> GREATER
    andalso (case #nextUpdate c of NONE => true | SOME nu => DateTime.compareInstant (t, nu) <> GREATER)

  fun mergeDelta {base : crl, delta : crl} : crl =
    let
      val tbl = ref StringMap.empty
      val () = List.app (fn e => tbl := StringMap.insert (!tbl, IntInf.toString (#serialNumber e), e)) (#revoked base)
      val () = List.app (fn e =>
        let val k = IntInf.toString (#serialNumber e)
        in
          if #reason e = SOME RemoveFromCrl then
            tbl := StringMap.remove (!tbl, k)
          else tbl := StringMap.insert (!tbl, k, e)
        end) (#revoked delta)
    in
      {version = #version delta, signatureAlgorithm = #signatureAlgorithm delta, issuer = #issuer delta,
       thisUpdate = #thisUpdate delta, nextUpdate = #nextUpdate delta,
       revoked = StringMap.listItems (!tbl),
       crlNumber = #crlNumber delta, deltaCrlIndicator = NONE,
       authorityKeyId = #authorityKeyId delta, extensions = #extensions delta,
       signatureBytes = #signatureBytes delta, rawDer = #rawDer delta, tbsDer = #tbsDer delta}
    end

  fun checkCert (c : crl, serial : IntInf.int) : check_result =
    case List.find (fn e => #serialNumber e = serial) (#revoked c) of
      SOME e => Revoked e
    | NONE => NotRevoked

  fun issue rng {issuer, issuerKey, sigAlg, thisUpdate, nextUpdate, crlNumber, revoked} : crl =
    let
      val revTlvs = List.map (fn e =>
        let
          val entExts =
            (case #reason e of
               NONE => []
             | SOME r => [{oid = PkiOid.extCrlReason, critical = false,
                           rawValue = Asn1.encodeDer (Asn1.Enumerated (IntInf.fromInt (reasonToInt r))),
                           parsed = X509Ext.ExtUnknown (Word8Vector.fromList [])}])
          val extPart = if null entExts then [] else [X509Ext.encodeExtensions entExts]
        in
          Asn1.TlvConstructed {
            tag = Asn1Tag.sequenceTag,
            children = Asn1.toTlv Asn1Config.der (Asn1.Integer (#serialNumber e)) :: encodeTimeTlv (#revocationDate e) :: extPart
          }
        end) revoked
      val revPart = if null revTlvs then [] else [Asn1.TlvConstructed {tag = Asn1Tag.sequenceTag, children = revTlvs}]
      val crlExts =
        (case crlNumber of
           SOME n => [{oid = PkiOid.extCrlNumber, critical = false,
                       rawValue = Asn1.encodeDer (Asn1.Integer n),
                       parsed = X509Ext.ExtUnknown (Word8Vector.fromList [])}]
         | NONE => [])
      val extPart = if null crlExts then [] else [Asn1.TlvConstructed {tag = Asn1Tag.context (true, 0), children = [X509Ext.encodeExtensions crlExts]}]
      val nextPart = case nextUpdate of SOME nu => [encodeTimeTlv nu] | NONE => []
      val tbsTlv = Asn1.TlvConstructed {
        tag = Asn1Tag.sequenceTag,
        children =
          [Asn1.toTlv Asn1Config.der (Asn1.Integer (IntInf.fromInt 1)),
           PkiAlg.encodeSigAlgId sigAlg,
           PkiName.toTlv issuer,
           encodeTimeTlv thisUpdate]
          @ nextPart @ revPart @ extPart
      }
      val tbsDer = Asn1.encodeTlvDer tbsTlv
      val sigBytes = PkiKey.sign rng {key = issuerKey, alg = sigAlg, data = tbsDer}
      val rawDer = Asn1.encodeTlvDer (Asn1.TlvConstructed {
        tag = Asn1Tag.sequenceTag,
        children = [
          tbsTlv, PkiAlg.encodeSigAlgId sigAlg,
          Asn1.TlvPrimitive {tag = Asn1Tag.bitStringTag, bytes = Word8Vector.concat [Word8Vector.fromList [0w0], sigBytes]}
        ]
      })
    in parseDerWith (PkiConfig.StrictDer, PkiConfig.defaultLimits) rawDer end
end
