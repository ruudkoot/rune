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

  val fail = PkiAsn1.fail

  fun isSeqTag (tag : Asn1Tag.tag) =
    #tagClass tag = Asn1Tag.Universal andalso #number tag = IntInf.fromInt 16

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
      Asn1.TlvConstructed {tag, children = serTlv :: dtTlv :: extOpt} =>
        if not (isSeqTag tag) then fail (PkiConfig.MalformedDer, "PKI-CRL-ENT", "revokedCertificates entry must be SEQUENCE")
        else
        let
          val serial =
            case (Asn1.fromTlv cfg serTlv
                  handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, "PKI-CRL-SER", message)) of
              Asn1.Integer n => n
            | _ => fail (PkiConfig.MalformedDer, "PKI-CRL-SER", "bad revoked serial")
          val revDate = parseTimeTlv (cfg, dtTlv)
          val reasonRef = ref (NONE : crl_reason option)
          val invRef = ref (NONE : DateTime.instant option)
          val () =
            case extOpt of
              [] => ()
            | [extsTlv] =>
                let val exts = X509Ext.parseExtensions {maxExtensions = 32} extsTlv
                in
                  List.app (fn e =>
                    if #oid e = PkiOid.extCrlReason then
                      let
                        val v = Asn1.fromTlv cfg (Asn1.parseTlvDer (#rawValue e))
                          handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, "PKI-CRL-REASON", message)
                      in
                        case v of
                          Asn1.Enumerated n =>
                            let val r = PkiAsn1.intInfToIntBounded (PkiConfig.MalformedDer, "PKI-CRL-REASON", "invalid CRLReason code", 0, 10, n)
                            in reasonRef := reasonFromInt r end
                        | _ => fail (PkiConfig.MalformedDer, "PKI-CRL-REASON", "CRLReason must be ENUMERATED")
                      end
                    else if #oid e = PkiOid.extInvalidityDate then
                      let val t = Asn1.parseTlvDer (#rawValue e)
                            handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, "PKI-CRL-INVDATE", message)
                      in invRef := SOME (parseTimeTlv (cfg, t)) end
                    else if #critical e then
                      fail (PkiConfig.CriticalUnknownExtension, "PKI-CRL-ENT-CRIT",
                            "unrecognized critical CRL entry extension " ^ Asn1Oid.toString (#oid e))
                    else ()) exts
                end
            | _ => fail (PkiConfig.MalformedDer, "PKI-CRL-ENT", "unexpected fields in revokedCertificates entry")
        in {serialNumber = serial, revocationDate = revDate, reason = !reasonRef, invalidityDate = !invRef} end
    | _ => fail (PkiConfig.MalformedDer, "PKI-CRL-ENT", "malformed revokedCertificates entry")

  fun parseDerWith (policy, lim) der =
    let
      val () = if Word8Vector.length der > #maxCrlBytes lim then fail (PkiConfig.SecurityLimitExceeded, "PKI-CRL-SIZE", "CRL exceeds maxCrlBytes") else ()
      val cfg = PkiConfig.asn1ConfigFor (policy, lim)
      val doc = Asn1Doc.parseBytes cfg der
        handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, "PKI-CRL-DER", message)
      val (tbsTlv, outerAlgTlv, sigBsTlv) =
        case Asn1Doc.toTlv doc of
          Asn1.TlvConstructed {tag, children = [t0, t1, t2]} =>
            if isSeqTag tag then (t0, t1, t2)
            else fail (PkiConfig.MalformedDer, "PKI-CRL", "CertificateList must be SEQUENCE")
        | _ => fail (PkiConfig.MalformedDer, "PKI-CRL", "CertificateList must have 3 fields")
      val tbsDer = Option.getOpt (Asn1Doc.rawSlice (doc, Asn1Path.fromSegments [Asn1Path.Index 0]), Asn1.encodeTlvDer tbsTlv)
      val outerAlg = PkiAlg.parseSigAlgId policy outerAlgTlv
      val sigBytes =
        case sigBsTlv of
          Asn1.TlvPrimitive {tag, bytes} =>
            if #tagClass tag = Asn1Tag.Universal andalso #number tag = IntInf.fromInt 3
               andalso Word8Vector.length bytes >= 1 andalso Word8Vector.sub (bytes, 0) = 0w0 then
              Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, 1, NONE))
            else fail (PkiConfig.MalformedDer, "PKI-CRL-SIG", "bad CRL signature BIT STRING")
        | _ => fail (PkiConfig.MalformedDer, "PKI-CRL-SIG", "bad CRL signature")
      val tbsCh =
        case tbsTlv of
          Asn1.TlvConstructed {tag, children} =>
            if isSeqTag tag then children
            else fail (PkiConfig.MalformedDer, "PKI-CRL-TBS", "TBSCertList must be SEQUENCE")
        | _ => fail (PkiConfig.MalformedDer, "PKI-CRL-TBS", "bad TBSCertList")
      val (version, issIdx, rest0) =
        case tbsCh of
          (t0 as Asn1.TlvPrimitive {tag, ...}) :: r =>
            if #tagClass tag = Asn1Tag.Universal andalso #number tag = IntInf.fromInt 2 then
              (case (Asn1.fromTlv cfg t0
                     handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, "PKI-CRL-VER", message)) of
                 Asn1.Integer v =>
                   let val vi = PkiAsn1.intInfToIntBounded (PkiConfig.MalformedDer, "PKI-CRL-VER", "invalid CRL version", 0, 1, v) + 1
                   in
                     if policy = PkiConfig.StrictDer andalso vi = 1 then
                       fail (PkiConfig.MalformedDer, "PKI-CRL-VER", "v1 CRL version must be omitted in DER")
                     else (vi, 2, r)
                   end
               | _ => fail (PkiConfig.MalformedDer, "PKI-CRL-VER", "bad CRL version"))
            else (1, 1, tbsCh)
        | _ => (1, 1, tbsCh)
      val (tbsAlgTlv, issTlv, thisTlv, tail1) =
        case rest0 of
          a :: b :: c :: r => (a, b, c, r)
        | _ => fail (PkiConfig.MalformedDer, "PKI-CRL-FIELDS", "TBSCertList missing required fields")
      val tbsAlg = PkiAlg.parseSigAlgId policy tbsAlgTlv
      val () =
        if outerAlg <> tbsAlg orelse not (Asn1.equalTlv (outerAlgTlv, tbsAlgTlv)) then
          fail (PkiConfig.MalformedDer, "PKI-CRL-ALG", "CRL outer signatureAlgorithm != TBSCertList.signature")
        else ()
      val rawIssOpt = Asn1Doc.rawSlice (doc, Asn1Path.fromSegments [Asn1Path.Index 0, Asn1Path.Index issIdx])
      val issuer = PkiName.parseTlv (issTlv, case rawIssOpt of SOME _ => rawIssOpt | NONE => SOME (Asn1.encodeTlvDer issTlv))
      val thisUpdate = parseTimeTlv (cfg, thisTlv)
      val (nextUpdate, tail2) =
        case tail1 of
          t :: r => if isTimeTlv t then (SOME (parseTimeTlv (cfg, t)), r) else (NONE, tail1)
        | [] => (NONE, [])
      val (revoked, tail3) =
        case tail2 of
          Asn1.TlvConstructed {tag, children} :: r =>
            if isSeqTag tag then
              if length children > #maxCrlEntries lim then
                fail (PkiConfig.SecurityLimitExceeded, "PKI-CRL-LIMIT", "CRL entries exceed maxCrlEntries")
              else (List.map (fn ch => parseRevokedEntry (cfg, ch)) children, r)
            else ([], tail2)
        | _ => ([], tail2)
      val exts =
        case tail3 of
          [] => []
        | [Asn1.TlvConstructed {tag, children = [extsSeq]}] =>
            if #tagClass tag = Asn1Tag.Context andalso #number tag = IntInf.fromInt 0 then
              if version < 2 then fail (PkiConfig.MalformedDer, "PKI-CRL-V1EXT", "CRL extensions require v2 CRL")
              else X509Ext.parseExtensions {maxExtensions = #maxExtensions lim} extsSeq
            else fail (PkiConfig.MalformedDer, "PKI-CRL-EXT", "unexpected field in TBSCertList")
        | _ => fail (PkiConfig.MalformedDer, "PKI-CRL-TAIL", "unexpected trailing fields in TBSCertList")
      fun findIntExt oid =
        case List.find (fn e => #oid e = oid) exts of
          SOME e =>
            (case (Asn1.fromTlv cfg (Asn1.parseTlvDer (#rawValue e))
                   handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedDer, "PKI-CRL-NUM", message)) of
               Asn1.Integer n => SOME n
             | _ => fail (PkiConfig.MalformedDer, "PKI-CRL-NUM", "expected INTEGER in CRL number extension"))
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
    let
      val pemCfg = Asn1Config.withPemMode Asn1Config.PemLenient (PkiConfig.asn1ConfigFor (PkiConfig.WebPkiCompat, PkiConfig.defaultLimits))
      val blk = Asn1.parsePemWith pemCfg pem
        handle Asn1Pos.Asn1Error {message, ...} => fail (PkiConfig.MalformedPem, "PKI-CRL-PEM", message)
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
      val () =
        if not (PkiName.equal (#issuer base, #issuer delta)) then
          fail (PkiConfig.PolicyViolation, "PKI-CRL-DELTA", "delta CRL issuer does not match base CRL issuer")
        else ()
      val () =
        case (#crlNumber base, #deltaCrlIndicator delta) of
          (SOME bn, SOME ind) =>
            if IntInf.< (bn, ind) then
              fail (PkiConfig.PolicyViolation, "PKI-CRL-DELTA", "base CRL number is older than deltaCRLIndicator")
            else ()
        | _ => ()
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
       revoked = StringMap.values (!tbl),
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
          PkiAsn1.seqTlv (PkiAsn1.intInfTlv (#serialNumber e) :: encodeTimeTlv (#revocationDate e) :: extPart)
        end) revoked
      val revPart = if null revTlvs then [] else [PkiAsn1.seqTlv revTlvs]
      val crlExts =
        (case crlNumber of
           SOME n => [{oid = PkiOid.extCrlNumber, critical = false,
                       rawValue = Asn1.encodeDer (Asn1.Integer n),
                       parsed = X509Ext.ExtUnknown (Word8Vector.fromList [])}]
         | NONE => [])
      val extPart = if null crlExts then [] else [PkiAsn1.ctxTlv (0, [X509Ext.encodeExtensions crlExts])]
      val nextPart = case nextUpdate of SOME nu => [encodeTimeTlv nu] | NONE => []
      val tbsTlv = PkiAsn1.seqTlv (
        [PkiAsn1.intTlv 1, PkiAlg.encodeSigAlgId sigAlg, PkiName.toTlv issuer, encodeTimeTlv thisUpdate]
        @ nextPart @ revPart @ extPart)
      val tbsDer = Asn1.encodeTlvDer tbsTlv
      val sigBytes = PkiKey.sign rng {key = issuerKey, alg = sigAlg, data = tbsDer}
      val rawDer = Asn1.encodeTlvDer (PkiAsn1.seqTlv [tbsTlv, PkiAlg.encodeSigAlgId sigAlg, PkiAsn1.bitStringTlv sigBytes])
    in parseDerWith (PkiConfig.StrictDer, PkiConfig.defaultLimits) rawDer end
end
