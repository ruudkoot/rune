(* PkiVerify: Bounded multi-path DAG certificate chain builder and dual
   WebPKI (RFC 9525 / CA/B Forum) + RFC 5280 section 6 PKIX verifier
   (docs/plans/lib/pki.md, M8).

   Implements: PKI_VERIFY *)
structure PkiVerify :> PKI_VERIFY =
struct
  datatype profile = WebPkiProfile | PkixProfile
  datatype revocation_mode = NoRevocation | StapledOcspOnly | SoftFail | HardFail

  type verify_error = {kind : PkiConfig.error_kind, depth : int, message : string}

  type verify_options = {
    profile : profile,
    verifyTime : DateTime.instant,
    trustStore : PkiTrustStore.store,
    intermediates : X509.certificate list,
    requiredEku : Asn1Oid.oid option,
    host : PkiHost.host_id option,
    allowCommonNameFallback : bool,
    minRsaBits : int,
    allowSha1 : bool,
    requireCtScts : int,
    ctLogs : PkiCt.ct_log list,
    stapledOcsp : Word8Vector.vector option,
    tlsSctList : Word8Vector.vector option,
    crls : X509Crl.crl list,
    revocationMode : revocation_mode,
    fetchCrl : (string -> Word8Vector.vector option) option,
    fetchOcsp : ({url : string, requestDer : Word8Vector.vector} -> Word8Vector.vector option) option,
    spkiPinsSha256 : Word8Vector.vector list,
    initialPolicySet : Asn1Oid.oid list,
    requireExplicitPolicy : bool,
    inhibitPolicyMapping : bool,
    inhibitAnyPolicy : bool,
    limits : PkiConfig.limits
  }

  type verify_result = {
    valid : bool,
    verifiedChain : X509.certificate list,
    validPolicies : Asn1Oid.oid list,
    ocspStatus : X509Ocsp.cert_status option,
    validScts : int,
    errors : verify_error list
  }

  fun defaultWebPkiOptions {trustStore, verifyTime} : verify_options = {
    profile = WebPkiProfile, verifyTime = verifyTime, trustStore = trustStore, intermediates = [],
    requiredEku = SOME PkiOid.ekuServerAuth, host = NONE, allowCommonNameFallback = false,
    minRsaBits = 2048, allowSha1 = false, requireCtScts = 0, ctLogs = [],
    stapledOcsp = NONE, tlsSctList = NONE, crls = [], revocationMode = StapledOcspOnly,
    fetchCrl = NONE, fetchOcsp = NONE, spkiPinsSha256 = [],
    initialPolicySet = [PkiOid.anyPolicy], requireExplicitPolicy = false,
    inhibitPolicyMapping = false, inhibitAnyPolicy = false, limits = PkiConfig.defaultLimits
  }

  fun defaultPkixOptions {trustStore, verifyTime} : verify_options = {
    profile = PkixProfile, verifyTime = verifyTime, trustStore = trustStore, intermediates = [],
    requiredEku = NONE, host = NONE, allowCommonNameFallback = true,
    minRsaBits = 1024, allowSha1 = true, requireCtScts = 0, ctLogs = [],
    stapledOcsp = NONE, tlsSctList = NONE, crls = [], revocationMode = NoRevocation,
    fetchCrl = NONE, fetchOcsp = NONE, spkiPinsSha256 = [],
    initialPolicySet = [PkiOid.anyPolicy], requireExplicitPolicy = false,
    inhibitPolicyMapping = false, inhibitAnyPolicy = false, limits = PkiConfig.defaultLimits
  }

  fun verifyPins {chain : X509.certificate list, spkiPinsSha256 : Word8Vector.vector list} : bool =
    null spkiPinsSha256 orelse
    List.exists (fn cert =>
      let val fp = X509.spkiSha256 cert
      in List.exists (fn pin => ConstantTime.equalBytes (fp, pin)) spkiPinsSha256 end) chain

  fun fpHex (c : X509.certificate) : string =
    Hex.encode (X509.fingerprintSha256 c)

  fun hasCriticalUnknownExt (cert : X509.certificate) : Asn1Oid.oid option =
    case List.find (fn e =>
      case #parsed e of
        X509Ext.ExtCtPrecertPoison => true
      | X509Ext.ExtUnknown _ => #critical e
      | _ => false) (#extensions cert) of
      SOME e => SOME (#oid e)
    | NONE => NONE

  fun checkKeyStrength (opts : verify_options, depth : int, cert : X509.certificate) : verify_error option =
    case #publicKey cert of
      PkiKey.PubRsa r =>
        let val bits = Rsa.keyBits r
        in
          if bits < #minRsaBits opts then
            SOME {kind = PkiConfig.WeakAlgorithm, depth = depth, message = "RSA key size " ^ Int.toString bits ^ " below minimum " ^ Int.toString (#minRsaBits opts)}
          else if bits > #maxRsaBits (#limits opts) then
            SOME {kind = PkiConfig.SecurityLimitExceeded, depth = depth, message = "RSA key size exceeds maxRsaBits"}
          else NONE
        end
    | _ => NONE

  fun checkSigPolicy (opts : verify_options, depth : int, cert : X509.certificate, isAnchor : bool) : verify_error option =
    if isAnchor then NONE
    else if not (#allowSha1 opts) andalso PkiAlg.isWeakSigAlg (#signatureAlgorithm cert) then
      SOME {kind = PkiConfig.WeakAlgorithm, depth = depth, message = "weak signature algorithm " ^ PkiAlg.sigAlgToString (#signatureAlgorithm cert) ^ " disallowed"}
    else NONE

  fun checkTime (opts : verify_options, depth : int, cert : X509.certificate) : verify_error option =
    if DateTime.compareInstant (#verifyTime opts, #notBefore cert) = LESS then
      SOME {kind = PkiConfig.NotYetValid, depth = depth, message = "certificate is not yet valid"}
    else if DateTime.compareInstant (#verifyTime opts, #notAfter cert) = GREATER then
      SOME {kind = PkiConfig.Expired, depth = depth, message = "certificate has expired"}
    else NONE

  fun ekuAllows (opts : verify_options, ekusOpt : Asn1Oid.oid list option, reqEku : Asn1Oid.oid) : bool =
    case ekusOpt of
      NONE => true
    | SOME ekus =>
        List.exists (fn o' => o' = reqEku orelse (#profile opts = PkixProfile andalso o' = PkiOid.ekuAny)) ekus

  (* Parse RFC 5280 section 5.2.5 IssuingDistributionPoint scope flags on a CRL *)
  fun crlIdpAllowsCert (crl : X509Crl.crl, cert : X509.certificate) : bool =
    case List.find (fn e => #oid e = PkiOid.extIssuingDistPoint) (#extensions crl) of
      NONE => true
    | SOME e =>
        ((case Asn1.parseTlvDer (#rawValue e) of
            Asn1.TlvConstructed {tag, children} =>
              if #tagClass tag <> Asn1Tag.Universal orelse #number tag <> IntInf.fromInt 16 then false
              else
                let
                  val onlyUser = ref false
                  val onlyCa = ref false
                  val onlySomeReasons = ref false
                  val indirect = ref false
                  val onlyAttr = ref false
                  val badField = ref false
                  fun parseImplBool bs =
                    Word8Vector.length bs = 1 andalso Word8Vector.sub (bs, 0) <> 0w0
                  val () = List.app (fn ch =>
                    case ch of
                      Asn1.TlvPrimitive {tag = ft, bytes} =>
                        if #tagClass ft = Asn1Tag.Context then
                          case PkiAsn1.tagNumber ft of
                            SOME 1 => onlyUser := parseImplBool bytes
                          | SOME 2 => onlyCa := parseImplBool bytes
                          | SOME 3 => onlySomeReasons := true
                          | SOME 4 => indirect := parseImplBool bytes
                          | SOME 5 => onlyAttr := parseImplBool bytes
                          | _ => badField := true
                        else badField := true
                    | Asn1.TlvConstructed {tag = ft, ...} =>
                        if #tagClass ft = Asn1Tag.Context andalso PkiAsn1.tagNumber ft = SOME 0 then ()
                        else badField := true) children
                  val certIsCa = X509.isCa cert
                in
                  not (!badField)
                  andalso not (!indirect)
                  andalso not (!onlyAttr)
                  andalso not (!onlySomeReasons)
                  andalso (not (!onlyUser) orelse not certIsCa)
                  andalso (not (!onlyCa) orelse certIsCa)
                end
          | _ => false)
         handle _ => false)

  fun crlHasUnknownCriticalExt (crl : X509Crl.crl) : bool =
    List.exists (fn e =>
      #critical e
      andalso #oid e <> PkiOid.extIssuingDistPoint
      andalso #oid e <> PkiOid.extDeltaCrlIndicator
      andalso #oid e <> PkiOid.extAuthorityKeyId
      andalso #oid e <> PkiOid.extCrlNumber
      andalso #oid e <> PkiOid.extFreshestCrl) (#extensions crl)

  (* RFC 5280 section 6 policy tracking over a chain root -> ... -> leaf *)
  fun evaluatePolicies (opts : verify_options, rootToLeaf : X509.certificate list) : bool * Asn1Oid.oid list * string option =
    let
      val n = length rootToLeaf - 1 (* number of non-anchor certs *)
      val explicitRef = ref (if #requireExplicitPolicy opts then 0 else n + 1)
      val inhMapRef = ref (if #inhibitPolicyMapping opts then 0 else n + 1)
      val inhAnyRef = ref (if #inhibitAnyPolicy opts then 0 else n + 1)
      val curPolsRef = ref (#initialPolicySet opts)
      val badMapRef = ref false
      fun oidMem (o', xs) = List.exists (fn x => x = o') xs
      fun dedup [] = [] | dedup (x :: xs) = if oidMem (x, xs) then dedup xs else x :: dedup xs

      fun step (idx, cert) =
        let
          val isLast = (idx = n)
          val selfIssued = X509.isSelfIssued cert
          val certPols =
            case X509.findExtension (cert, PkiOid.extCertificatePolicies) of
              SOME {parsed = X509Ext.ExtCertificatePolicies ps, ...} => ps
            | _ => []
          val mappings =
            case X509.findExtension (cert, PkiOid.extPolicyMappings) of
              SOME {parsed = X509Ext.ExtPolicyMappings ms, ...} => ms
            | _ => []
          (* RFC 5280 section 4.2.1.5: anyPolicy MUST NOT appear in policyMappings *)
          val () =
            if List.exists (fn (a, b) => a = PkiOid.anyPolicy orelse b = PkiOid.anyPolicy) mappings then
              badMapRef := true
            else ()
          (* Intersect current policy set with cert's policies *)
          val () =
            if null certPols then curPolsRef := []
            else
              let
                val cur = !curPolsRef
                val anyCur = oidMem (PkiOid.anyPolicy, cur)
                val anyCert = oidMem (PkiOid.anyPolicy, certPols) andalso (!inhAnyRef > 0 orelse (not isLast andalso selfIssued))
                val next =
                  if anyCur andalso anyCert then dedup (PkiOid.anyPolicy :: certPols)
                  else if anyCur then dedup (List.filter (fn p => p <> PkiOid.anyPolicy) certPols)
                  else if anyCert then cur
                  else List.filter (fn p => oidMem (p, certPols)) cur
              in curPolsRef := next end
          (* Apply policyMappings on intermediate certs when inhibitPolicyMapping > 0 *)
          val () =
            if not isLast andalso not (null mappings) then
              if !inhMapRef > 0 then
                let
                  val mapped = List.concat (List.map (fn p =>
                    let val targets = List.mapPartial (fn (issP, subP) => if issP = p then SOME subP else NONE) mappings
                    in if null targets then [p] else targets end) (!curPolsRef))
                in curPolsRef := dedup mapped end
              else
                let val mappedIss = List.map #1 mappings
                in curPolsRef := List.filter (fn p => not (oidMem (p, mappedIss))) (!curPolsRef) end
            else ()
          (* Decrement counters for non-self-issued intermediates (RFC 5280 section 6.1.4(h))
             and wrap-up explicit_policy decrement on non-self-issued leaf (section 6.1.5(a)) *)
          val () =
            if not isLast andalso not selfIssued then
              (if !explicitRef > 0 then explicitRef := !explicitRef - 1 else ();
               if !inhMapRef > 0 then inhMapRef := !inhMapRef - 1 else ();
               if !inhAnyRef > 0 then inhAnyRef := !inhAnyRef - 1 else ())
            else if isLast andalso not selfIssued then
              (if !explicitRef > 0 then explicitRef := !explicitRef - 1 else ())
            else ()
          (* Apply PolicyConstraints and InhibitAnyPolicy extensions *)
          val () =
            if not isLast then
              (case X509.findExtension (cert, PkiOid.extPolicyConstraints) of
                 SOME {parsed = X509Ext.ExtPolicyConstraints {requireExplicitPolicy, inhibitPolicyMapping}, ...} =>
                   (case requireExplicitPolicy of SOME k => explicitRef := Int.min (!explicitRef, k) | NONE => ();
                    case inhibitPolicyMapping of SOME k => inhMapRef := Int.min (!inhMapRef, k) | NONE => ())
               | _ => ();
               case X509.findExtension (cert, PkiOid.extInhibitAnyPolicy) of
                 SOME {parsed = X509Ext.ExtInhibitAnyPolicy k, ...} => inhAnyRef := Int.min (!inhAnyRef, k)
               | _ => ())
            else
              (* RFC 5280 section 6.1.5(b): if leaf has requireExplicitPolicy = 0, set explicit_policy = 0 *)
              (case X509.findExtension (cert, PkiOid.extPolicyConstraints) of
                 SOME {parsed = X509Ext.ExtPolicyConstraints {requireExplicitPolicy = SOME 0, ...}, ...} =>
                   explicitRef := 0
               | _ => ())
        in () end

      val nonRoot = case rootToLeaf of _ :: rest => rest | [] => []
      fun run (_, []) = () | run (i, c :: cs) = (step (i, c); run (i + 1, cs))
      val () = run (1, nonRoot)
    in
      if !badMapRef then
        (false, [], SOME "RFC 5280 policyMappings MUST NOT reference anyPolicy")
      else if !explicitRef = 0 andalso null (!curPolsRef) then
        (false, [], SOME "RFC 5280 policy validation failed: no valid policy satisfies requireExplicitPolicy")
      else (true, !curPolsRef, NONE)
    end

  (* Check a matched Subject CN hostname against DNS NameConstraints when CN fallback is used *)
  fun cnSatisfiesDnsNameConstraints (ncs : X509Ext.name_constraints list, cn : string) : bool =
    let
      fun dnsPermMatch (name, c) =
        let val n = Ascii.toLower name val cc = Ascii.toLower c
        in
          if cc = "" then true
          else if String.sub (cc, 0) = #"." then String.isSuffix cc n andalso String.size n > String.size cc
          else n = cc orelse String.isSuffix ("." ^ cc) n
        end
      fun dnsExclMatch (name, c) =
        dnsPermMatch (name, c)
        orelse (c <> "" andalso String.sub (c, 0) <> #"." andalso PkiHost.matchDnsPattern {pattern = name, host = c})
      fun checkOne ({permitted, excluded} : X509Ext.name_constraints) =
        let
          val exclHit = List.exists (fn s =>
            case #base s of PkiName.GnDnsName c => dnsExclMatch (cn, c) | _ => false) excluded
          val permDns = List.mapPartial (fn s =>
            case #base s of PkiName.GnDnsName c => SOME c | _ => NONE) permitted
          val permOk = null permDns orelse List.exists (fn c => dnsPermMatch (cn, c)) permDns
        in not exclHit andalso permOk end
    in List.all checkOne ncs end

  (* Validate one concrete candidate chain [leaf, inter1, ..., root] *)
  fun validateChain (opts : verify_options, chain : X509.certificate list) : verify_result =
    let
      val errs = ref ([] : verify_error list)
      fun addE (k, d, m) = errs := {kind = k, depth = d, message = m} :: !errs
      val n = length chain
      val rootToLeaf = List.rev chain
      val leaf = hd chain
      val issuerOpt = case chain of _ :: iss :: _ => SOME iss | _ => NONE

      (* 1. Per-certificate checks along leaf..root *)
      fun checkCerts (d, []) = ()
        | checkCerts (d, cert :: rest) =
            let
              val isLeaf = (d = 0)
              val isAnchor = null rest
              val () = case checkTime (opts, d, cert) of SOME e => errs := e :: !errs | NONE => ()
              val () = case checkKeyStrength (opts, d, cert) of SOME e => errs := e :: !errs | NONE => ()
              val () = case checkSigPolicy (opts, d, cert, isAnchor) of SOME e => errs := e :: !errs | NONE => ()
              val () =
                case hasCriticalUnknownExt cert of
                  SOME oid => addE (PkiConfig.CriticalUnknownExtension, d, "unrecognized critical extension or CT poison " ^ Asn1Oid.toString oid)
                | NONE => ()
              (* Signature verification against parent cert in chain *)
              val () =
                case rest of
                  parent :: _ =>
                    if not (X509.verifySignature {cert = cert, issuerKey = #publicKey parent}) then
                      addE (PkiConfig.BadSignature, d, "certificate signature verification failed against issuer")
                    else ()
                | [] => ()
              (* CA constraints on intermediates (and v3 check in WebPkiProfile) *)
              val () =
                if not isLeaf andalso not isAnchor then
                  let
                    val () =
                      if #profile opts = WebPkiProfile andalso #version cert < 3 then
                        addE (PkiConfig.InvalidKeyUsage, d, "WebPKI forbids v1/v2 intermediate CA certificates")
                      else ()
                    val () =
                      if not (X509.isCa cert) then
                        addE (PkiConfig.InvalidKeyUsage, d, "intermediate certificate lacks BasicConstraints cA=true")
                      else ()
                    val () =
                      case X509.keyUsage cert of
                        SOME ku => if not (#keyCertSign ku) then addE (PkiConfig.InvalidKeyUsage, d, "intermediate CA lacks keyCertSign KeyUsage") else ()
                      | NONE => if #profile opts = WebPkiProfile then addE (PkiConfig.InvalidKeyUsage, d, "intermediate CA missing KeyUsage extension") else ()
                  in () end
                else ()
              (* Leaf KeyUsage checks (RFC 5280 section 4.2.1.3 / RFC 8446 section 4.4.2.2) *)
              val () =
                if isLeaf then
                  case (#requiredEku opts, X509.keyUsage cert) of
                    (SOME reqEku, SOME ku) =>
                      if (reqEku = PkiOid.ekuServerAuth orelse reqEku = PkiOid.ekuClientAuth orelse reqEku = PkiOid.ekuOcspSigning)
                         andalso not (#digitalSignature ku) then
                        addE (PkiConfig.InvalidKeyUsage, d, "leaf certificate KeyUsage lacks digitalSignature")
                      else if (reqEku = PkiOid.ekuCodeSigning orelse reqEku = PkiOid.ekuTimeStamping)
                              andalso not (#digitalSignature ku orelse #contentCommitment ku) then
                        addE (PkiConfig.InvalidKeyUsage, d, "leaf certificate KeyUsage lacks digitalSignature/contentCommitment")
                      else ()
                  | _ => ()
                else ()
              (* EKU enforcement (skip non-leaf trust anchors per RFC 5280; still enforce on directly pinned leaf) *)
              val () =
                case #requiredEku opts of
                  NONE => ()
                | SOME reqEku =>
                    if isAnchor andalso not isLeaf then ()
                    else if not (ekuAllows (opts, X509.extKeyUsage cert, reqEku)) then
                      addE (PkiConfig.InvalidExtKeyUsage, d, "certificate ExtendedKeyUsage does not permit required purpose " ^ Asn1Oid.toString reqEku)
                    else ()
            in checkCerts (d + 1, rest) end
      val () = checkCerts (0, chain)

      (* 2. PathLenConstraint & NameConstraints top-down from root -> leaf *)
      val leafNcsRef = ref ([] : X509Ext.name_constraints list)
      fun walkTopDown ([], _, _) = ()
        | walkTopDown (cert :: rest, maxPathLeft : int option, ncs : X509Ext.name_constraints list) =
            let
              val depthFromLeaf = length rest
              val isLeaf = null rest
              val isRoot = (depthFromLeaf = n - 1)
              val selfIssued = X509.isSelfIssued cert
              val () = if isLeaf then leafNcsRef := ncs else ()
              (* RFC 5280 section 6.1.3(b)-(c): skip NameConstraints on self-issued intermediates (not leaf) *)
              val () =
                if not isRoot andalso (isLeaf orelse not selfIssued) then
                  (let val (ncOk, ncMsg) = PkiHost.checkNameConstraints {constraints = ncs, cert = cert, maxChecks = #maxNameConstraintChecks (#limits opts)}
                   in if not ncOk then addE (PkiConfig.NameConstraintViolation, depthFromLeaf, Option.getOpt (ncMsg, "NameConstraints violated")) else () end
                   handle PkiConfig.PkiError {kind, message, ...} => addE (kind, depthFromLeaf, message))
                else ()
              (* Check & update pathLenConstraint (self-issued intermediates do NOT consume pathLen per RFC 5280 section 6.1.4(l)!) *)
              val nextPathLeft =
                if isRoot then
                  (case X509.basicConstraints cert of SOME {pathLenConstraint, ...} => pathLenConstraint | NONE => NONE)
                else if isLeaf then maxPathLeft
                else
                  let
                    val dec =
                      case maxPathLeft of
                        NONE => NONE
                      | SOME k =>
                          if selfIssued then SOME k
                          else if k <= 0 then (addE (PkiConfig.PathTooLong, depthFromLeaf, "pathLenConstraint exceeded"); SOME ~1)
                          else SOME (k - 1)
                  in
                    case X509.basicConstraints cert of
                      SOME {pathLenConstraint = SOME cPl, ...} =>
                        (case dec of SOME k => SOME (Int.min (k, cPl)) | NONE => SOME cPl)
                    | _ => dec
                  end
              val nextNcs =
                case X509.nameConstraints cert of
                  SOME nc => nc :: ncs
                | NONE => ncs
            in walkTopDown (rest, nextPathLeft, nextNcs) end
      val () = walkTopDown (rootToLeaf, NONE, [])

      (* 3. Hostname / IP matching on leaf (+ DNS NameConstraints enforcement on CN fallback!) *)
      val () =
        case #host opts of
          NONE => ()
        | SOME h =>
            if not (PkiHost.matchCertificate {cert = leaf, host = h, allowCommonNameFallback = #allowCommonNameFallback opts}) then
              addE (PkiConfig.HostnameMismatch, 0, "leaf certificate does not match target host")
            else
              (case (h, #allowCommonNameFallback opts, X509.subjectAltNames leaf, !leafNcsRef) of
                 (PkiHost.DnsName targetHost, true, [], ncs as (_ :: _)) =>
                   let
                     val matchedCns = List.filter (fn cn => PkiHost.matchDnsPattern {pattern = cn, host = targetHost}) (PkiName.commonNames (#subject leaf))
                   in
                     if not (List.exists (fn cn => cnSatisfiesDnsNameConstraints (ncs, cn)) matchedCns) then
                       addE (PkiConfig.NameConstraintViolation, 0, "Subject CN matched via fallback violates ancestor DNS NameConstraints")
                     else ()
                   end
               | _ => ())

      (* 4. SPKI pin verification *)
      val () =
        if not (verifyPins {chain = chain, spkiPinsSha256 = #spkiPinsSha256 opts}) then
          addE (PkiConfig.UntrustedRoot, 0, "certificate chain did not match any configured SPKI SHA-256 pin")
        else ()

      (* 5. RFC 5280 policy tree (in PkixProfile or when explicit policies requested) *)
      val (polOk, validPols, polMsg) =
        if #profile opts = PkixProfile orelse #requireExplicitPolicy opts then
          evaluatePolicies (opts, rootToLeaf)
        else (true, [], NONE)
      val () = if not polOk then addE (PkiConfig.PolicyViolation, 0, Option.getOpt (polMsg, "policy error")) else ()

      (* 6. Revocation: stapled/fetched OCSP + supplied/fetched CRLs + delta CRLs + IDP + cRLSign + Must-Staple *)
      val ocspStatusRef = ref (NONE : X509Ocsp.cert_status option)
      val () =
        if #revocationMode opts <> NoRevocation then
          let
            fun checkLink (d : int, cert : X509.certificate, iss : X509.certificate) : unit =
              let
                val certOcspOk = ref false
                val certCrlOk = ref false
                val () =
                  if d = 0 then
                    case #stapledOcsp opts of
                      SOME ocspDer =>
                        (case X509Ocsp.verifyStapled {responseDer = ocspDer, subject = cert, issuer = iss, verifyTime = #verifyTime opts, expectedNonce = NONE} of
                           SOME (st as X509Ocsp.Good) => (ocspStatusRef := SOME st; certOcspOk := true)
                         | SOME (st as X509Ocsp.Revoked _) => (ocspStatusRef := SOME st; addE (PkiConfig.Revoked, d, "leaf certificate revoked by OCSP response"))
                         | SOME (st as X509Ocsp.Unknown) =>
                             (ocspStatusRef := SOME st;
                              if #revocationMode opts = HardFail then addE (PkiConfig.OcspInvalid, d, "OCSP status unknown under HardFail") else ())
                         | NONE =>
                             addE (PkiConfig.OcspInvalid, d, "stapled OCSP response failed cryptographic or freshness verification"))
                    | NONE => ()
                  else ()

                val () =
                  if not (!certOcspOk) then
                    case #fetchOcsp opts of
                      NONE => ()
                    | SOME fetchFn =>
                        let
                          val reqDer = X509Ocsp.buildRequest {
                            certIds = [X509Ocsp.makeCertId {hash = PkiAlg.Sha1, issuer = iss, subject = cert}],
                            nonce = NONE
                          }
                          fun tryUrls [] = ()
                            | tryUrls (url :: rest) =
                                (case fetchFn {url = url, requestDer = reqDer} of
                                   NONE => tryUrls rest
                                 | SOME respDer =>
                                     case X509Ocsp.verifyStapled {responseDer = respDer, subject = cert, issuer = iss, verifyTime = #verifyTime opts, expectedNonce = NONE} of
                                       SOME (st as X509Ocsp.Good) =>
                                         (if d = 0 then ocspStatusRef := SOME st else ();
                                          certOcspOk := true)
                                     | SOME (st as X509Ocsp.Revoked _) =>
                                         (if d = 0 then ocspStatusRef := SOME st else ();
                                          addE (PkiConfig.Revoked, d, "certificate revoked by fetched OCSP response"))
                                     | SOME (st as X509Ocsp.Unknown) =>
                                         (if d = 0 then ocspStatusRef := SOME st else ();
                                          tryUrls rest)
                                     | NONE => tryUrls rest)
                        in
                          tryUrls (X509.ocspUrls cert)
                        end
                  else ()

                (* OCSP Must-Staple (RFC 7633 TLS Feature status_request = 5) on leaf *)
                val () =
                  if d = 0 then
                    case X509.findExtension (cert, PkiOid.extTlsFeature) of
                      SOME {parsed = X509Ext.ExtTlsFeature fs, ...} =>
                        if List.exists (fn f => f = 5) fs andalso !ocspStatusRef <> SOME X509Ocsp.Good then
                          addE (PkiConfig.OcspInvalid, 0, "certificate requires OCSP Must-Staple (TLS Feature 5) without valid Good stapled OCSP")
                        else ()
                    | _ => ()
                  else ()

                (* Supplied + fetched CRLs: enforce issuer cRLSign, weak sig policy, critical extensions, IDP scope, and delta merging *)
                val fetchedCrls =
                  case #fetchCrl opts of
                    NONE => []
                  | SOME fetchFn =>
                      List.mapPartial (fn url =>
                        case fetchFn url of
                          NONE => NONE
                        | SOME crlDer =>
                            let
                              val pol = if #profile opts = WebPkiProfile then PkiConfig.WebPkiCompat else PkiConfig.StrictDer
                            in
                              SOME (X509Crl.parseDerWith (pol, #limits opts) crlDer)
                              handle PkiConfig.PkiError _ => NONE
                            end) (X509.crlUrls cert)
                val allCrls = #crls opts @ fetchedCrls
                val matchingIssuerCrls =
                  List.filter (fn c =>
                    PkiName.equal (#issuer c, #subject iss)
                    andalso not (crlHasUnknownCriticalExt c)
                    andalso crlIdpAllowsCert (c, cert)
                    andalso (not (not (#allowSha1 opts) andalso PkiAlg.isWeakSigAlg (#signatureAlgorithm c)))
                    andalso X509Crl.verifySignature {crl = c, issuerKey = #publicKey iss}) allCrls
                val issCanSignCrl =
                  case X509.keyUsage iss of
                    SOME ku => #cRLSign ku
                  | NONE => (#profile opts = PkixProfile)
                val () =
                  if not (null matchingIssuerCrls) then
                    if not issCanSignCrl then
                      addE (PkiConfig.InvalidKeyUsage, d + 1, "CRL issuer certificate lacks cRLSign KeyUsage")
                    else
                      let
                        val freshCrls = List.filter (fn c => X509Crl.isFreshAt (c, #verifyTime opts)) matchingIssuerCrls
                        val (deltaCrls, baseCrls) = List.partition (fn c => isSome (#deltaCrlIndicator c)) freshCrls
                        fun applyDeltas (base : X509Crl.crl) : X509Crl.crl =
                          case #crlNumber base of
                            NONE => base
                          | SOME bn =>
                              let
                                val matchingDeltas = List.filter (fn dc =>
                                  case (#deltaCrlIndicator dc, #crlNumber dc) of
                                    (SOME ind, SOME dn) => IntInf.>= (bn, ind) andalso IntInf.> (dn, bn)
                                  | (SOME ind, NONE) => IntInf.>= (bn, ind)
                                  | _ => false) deltaCrls
                              in
                                List.foldl (fn (dc, acc) =>
                                  X509Crl.mergeDelta {base = acc, delta = dc}
                                  handle PkiConfig.PkiError _ => acc) base matchingDeltas
                              end
                        val effectiveCrls = List.map applyDeltas baseCrls
                      in
                        List.app (fn c =>
                          case X509Crl.checkCert (c, #serialNumber cert) of
                            X509Crl.Revoked _ => addE (PkiConfig.Revoked, d, "certificate revoked by CRL")
                          | X509Crl.NotRevoked => certCrlOk := true) effectiveCrls
                      end
                  else ()
              in
                if #revocationMode opts = HardFail andalso not (!certOcspOk orelse !certCrlOk) then
                  addE (PkiConfig.OcspInvalid, d, "no valid revocation status available under HardFail")
                else ()
              end

            fun checkChainLinks (d, cert :: (rest as iss :: _)) =
                  (checkLink (d, cert, iss); checkChainLinks (d + 1, rest))
              | checkChainLinks _ = ()
          in
            checkChainLinks (0, chain)
          end
        else ()

      (* 7. Certificate Transparency SCTs *)
      val validScts =
        if #requireCtScts opts > 0 orelse not (null (#ctLogs opts)) then
          PkiCt.countValidScts {cert = leaf, issuerOpt = issuerOpt, tlsSctList = #tlsSctList opts, logs = #ctLogs opts}
        else 0
      val () =
        if validScts < #requireCtScts opts then
          addE (PkiConfig.PolicyViolation, 0, "insufficient valid Certificate Transparency SCTs: got " ^ Int.toString validScts ^ ", required " ^ Int.toString (#requireCtScts opts))
        else ()
    in
      {valid = null (!errs), verifiedChain = if null (!errs) then chain else [],
       validPolicies = validPols, ocspStatus = !ocspStatusRef,
       validScts = validScts, errors = List.rev (!errs)}
    end

  (* Bounded multi-path DAG chain builder with work-unit budget against non-anchored cliques *)
  fun verify (opts : verify_options) (leaf : X509.certificate) : verify_result =
    let
      val lim = #limits opts
      val maxDepth = #maxChainDepth lim
      val maxBuilds = #maxPathBuilds lim
      val maxWork = Int.max (maxBuilds * 8, 256)
      val buildsRef = ref 0
      val workRef = ref 0
      val bestErrRef = ref (NONE : verify_result option)
      val interStore = PkiTrustStore.fromCerts (#intermediates opts)

      fun budgetExhausted () = !buildsRef >= maxBuilds orelse !workRef >= maxWork
      fun bumpWork () = workRef := !workRef + 1

      fun tryChain (chainRev : X509.certificate list) : verify_result option =
        let
          val res = validateChain (opts, List.rev chainRev)
        in
          if #valid res then SOME res
          else (if not (isSome (!bestErrRef)) then bestErrRef := SOME res else (); NONE)
        end

      fun dfs (cur : X509.certificate, depth : int, visited : StringSet.set, chainRev : X509.certificate list) : verify_result option =
        if budgetExhausted () then NONE
        else if depth > maxDepth then NONE
        else
          let val () = bumpWork ()
          in
            if PkiTrustStore.contains (#trustStore opts, cur) then
              (buildsRef := !buildsRef + 1; tryChain chainRev)
            else
              let
                (* Try direct trust anchors first *)
                val roots = PkiTrustStore.findIssuers (#trustStore opts, cur)
                fun tryRoots [] = NONE
                  | tryRoots (r :: rs) =
                      if budgetExhausted () then NONE
                      else
                        let
                          val rfp = fpHex r
                        in
                          if StringSet.member (visited, rfp) then tryRoots rs
                          else
                            let val () = bumpWork ()
                            in
                              if not (X509.verifySignature {cert = cur, issuerKey = #publicKey r}) then tryRoots rs
                              else
                                (buildsRef := !buildsRef + 1;
                                 case tryChain (r :: chainRev) of
                                   SOME ok => SOME ok
                                 | NONE => tryRoots rs)
                            end
                        end
              in
                case tryRoots roots of
                  SOME ok => SOME ok
                | NONE =>
                    let
                      val inters = PkiTrustStore.findIssuers (interStore, cur)
                      fun tryInters [] = NONE
                        | tryInters (ic :: ics) =
                            if budgetExhausted () then NONE
                            else
                              let val ifp = fpHex ic
                              in
                                if StringSet.member (visited, ifp) then tryInters ics
                                else
                                  let val () = bumpWork ()
                                  in
                                    if not (X509.verifySignature {cert = cur, issuerKey = #publicKey ic}) then tryInters ics
                                    else
                                      case dfs (ic, depth + 1, StringSet.add (visited, ifp), ic :: chainRev) of
                                        SOME ok => SOME ok
                                      | NONE => tryInters ics
                                  end
                              end
                    in tryInters inters end
              end
          end
    in
      case dfs (leaf, 0, StringSet.singleton (fpHex leaf), [leaf]) of
        SOME ok => ok
      | NONE =>
          if budgetExhausted () then
            {valid = false, verifiedChain = [], validPolicies = [], ocspStatus = NONE, validScts = 0,
             errors = [{kind = PkiConfig.SecurityLimitExceeded, depth = 0, message = "path building exceeded maxPathBuilds/work limit"}]}
          else
            (case !bestErrRef of
               SOME r => r
             | NONE =>
                 {valid = false, verifiedChain = [], validPolicies = [], ocspStatus = NONE, validScts = 0,
                  errors = [{kind = PkiConfig.UntrustedRoot, depth = 0, message = "unable to build verified chain to a trusted root anchor"}]})
    end
end
