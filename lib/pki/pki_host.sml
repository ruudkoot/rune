(* PkiHost: RFC 9525 / RFC 6125 strict hostname, IDN (lib/idna), IPv4/IPv6
   matching and RFC 5280 section 4.2.1.10 NameConstraints enforcement
   (docs/plans/lib/pki.md, M8).

   Implements: PKI_HOST *)
structure PkiHost :> PKI_HOST =
struct
  datatype host_id =
      DnsName of string
    | IpV4 of Word8Vector.vector
    | IpV6 of Word8Vector.vector

  fun fromIpAddr (a : IpAddr.t) : host_id =
    case IpAddr.version a of
      IpAddr.V4 => IpV4 (IpAddr.toBytes a)
    | IpAddr.V6 => IpV6 (IpAddr.toBytes a)

  fun parseIpLiteral (raw : string) : host_id option =
    let
      val s =
        if String.size raw >= 2 andalso String.sub (raw, 0) = #"[" andalso String.sub (raw, String.size raw - 1) = #"]" then
          String.substring (raw, 1, String.size raw - 2)
        else raw
    in
      Option.map fromIpAddr (IpAddr.fromString s)
    end

  fun hasInvalidDnsChar (s : string) : bool =
    CharVector.exists (fn c =>
      let val k = Char.ord c
      in k <= 32 orelse k = 127 end) s

  fun normalizeDns (raw : string) : string =
    let
      val t = Ascii.trim raw
      val () =
        if t = "" orelse hasInvalidDnsChar t then
          PkiAsn1.fail (PkiConfig.HostnameMismatch, "PKI-HOST-DNS", "invalid characters in DNS hostname")
        else ()
      val stripped =
        if String.size t > 0 andalso String.sub (t, String.size t - 1) = #"." then
          String.substring (t, 0, String.size t - 1)
        else t
      val hasNonAscii = CharVector.exists (fn c => Char.ord c >= 128) stripped
    in
      if hasNonAscii then
        Idna.toAscii stripped
        handle Idna.InvalidDomain errs =>
          PkiAsn1.fail (PkiConfig.HostnameMismatch, "PKI-HOST-IDN",
            "invalid IDNA domain name: " ^ String.concatWith "; " (List.map #message errs))
      else Ascii.toLower stripped
    end

  fun normalizeDnsOpt (allowIdna : bool, raw : string) : string option =
    if raw = "" orelse hasInvalidDnsChar raw then NONE
    else
      let
        val stripped =
          if String.size raw > 0 andalso String.sub (raw, String.size raw - 1) = #"." then
            String.substring (raw, 0, String.size raw - 1)
          else raw
        val hasNonAscii = CharVector.exists (fn c => Char.ord c >= 128) stripped
      in
        if stripped = "" then NONE
        else if hasNonAscii then
          if allowIdna then
            (SOME (Idna.toAscii stripped) handle Idna.InvalidDomain _ => NONE)
          else NONE
        else SOME (Ascii.toLower stripped)
      end

  fun parseHostId (s : string) : host_id =
    let val t = Ascii.trim s
    in
      if t = "" orelse hasInvalidDnsChar t then
        PkiAsn1.fail (PkiConfig.HostnameMismatch, "PKI-HOST", "empty or invalid host identifier")
      else
        case parseIpLiteral t of
          SOME ip => ip
        | NONE => DnsName (normalizeDns t)
    end

  (* Strict RFC 9525 / RFC 6125 wildcard matching *)
  fun matchDnsPattern {pattern : string, host : string} : bool =
    if pattern = "" orelse host = "" orelse hasInvalidDnsChar pattern orelse hasInvalidDnsChar host then false
    else if String.sub (pattern, String.size pattern - 1) = #"." then false
    else
      case (normalizeDnsOpt (false, pattern), normalizeDnsOpt (true, host)) of
        (SOME pat, SOME h) =>
          let
            val pLabels = String.fields (fn c => c = #".") pat
            val hLabels = String.fields (fn c => c = #".") h
          in
            if List.exists (fn l => l = "") pLabels orelse List.exists (fn l => l = "") hLabels then false
            else if not (CharVector.exists (fn c => c = #"*") pat) then pat = h
            else if isSome (parseIpLiteral h) then false
            else
              case (pLabels, hLabels) of
                ("*" :: pRest, h0 :: hRest) =>
                  (* Wildcard must be sole char in leftmost label, at least 2 suffix labels (reject *.com),
                     no '*' anywhere in pRest, h0 non-empty, and never wildcard-match an xn-- label! *)
                  length pRest >= 2
                  andalso h0 <> ""
                  andalso not (String.isPrefix "xn--" h0)
                  andalso not (List.exists (fn l => CharVector.exists (fn c => c = #"*") l) pRest)
                  andalso pRest = hRest
              | _ => false
          end
      | _ => false

  fun matchCertificate {cert : X509.certificate, host : host_id, allowCommonNameFallback : bool} : bool =
    let
      val sans = X509.subjectAltNames cert
    in
      if not (null sans) then
        case host of
          DnsName h =>
            List.exists (fn PkiName.GnDnsName pat => matchDnsPattern {pattern = pat, host = h} | _ => false) sans
        | IpV4 v4 =>
            List.exists (fn PkiName.GnIpAddress bs => bs = v4 | _ => false) sans
        | IpV6 v6 =>
            List.exists (fn PkiName.GnIpAddress bs => bs = v6 | _ => false) sans
      else if not allowCommonNameFallback then false
      else
        case host of
          DnsName h =>
            List.exists (fn cn => matchDnsPattern {pattern = cn, host = h}) (PkiName.commonNames (#subject cert))
        | _ => false
    end

  (* ---- RFC 5280 Section 4.2.1.10 NameConstraints ---- *)

  fun dnsMatchesPermitted (name : string, constraint : string) : bool =
    if hasInvalidDnsChar name orelse hasInvalidDnsChar constraint then false
    else
      let
        val c = Ascii.toLower constraint
      in
        if c = "" then true
        else
          case normalizeDnsOpt (false, name) of
            NONE => false
          | SOME n =>
              if String.sub (c, 0) = #"." then
                String.isSuffix c n andalso String.size n > String.size c
              else
                n = c orelse String.isSuffix ("." ^ c) n
      end

  fun dnsOverlapsExcluded (name : string, constraint : string) : bool =
    if dnsMatchesPermitted (name, constraint) then true
    else if hasInvalidDnsChar name orelse hasInvalidDnsChar constraint then true
    else
      let
        val c = Ascii.toLower constraint
      in
        if c = "" then true
        else if String.sub (c, 0) = #"." then false
        else
          (* A wildcard SAN like '*.example.com' overlaps excluded 'bad.example.com'! *)
          matchDnsPattern {pattern = name, host = c}
      end

  fun isValidNetmask (constraint : Word8Vector.vector, ipLen : int) : bool =
    let
      fun lp (i, seenZero) =
        if i >= ipLen then true
        else
          let val b = Word8.toInt (Word8Vector.sub (constraint, ipLen + i))
          in
            if seenZero then b = 0 andalso lp (i + 1, true)
            else if b = 255 then lp (i + 1, false)
            else
              let
                fun validPartial 0 = true
                  | validPartial 128 = true | validPartial 192 = true | validPartial 224 = true
                  | validPartial 240 = true | validPartial 248 = true | validPartial 252 = true
                  | validPartial 254 = true | validPartial _ = false
              in validPartial b andalso lp (i + 1, true) end
          end
    in lp (0, false) end

  fun ipMatchesConstraint (ip : Word8Vector.vector, constraint : Word8Vector.vector) : bool =
    let
      val ipLen = Word8Vector.length ip
      val cLen = Word8Vector.length constraint
    in
      if cLen <> 2 * ipLen orelse (ipLen <> 4 andalso ipLen <> 16) then false
      else if not (isValidNetmask (constraint, ipLen)) then false
      else
        let
          fun lp i =
            if i = ipLen then true
            else
              let
                val a = Word8Vector.sub (ip, i)
                val base = Word8Vector.sub (constraint, i)
                val mask = Word8Vector.sub (constraint, ipLen + i)
              in Word8.andb (a, mask) = Word8.andb (base, mask) andalso lp (i + 1) end
        in lp 0 end
    end

  (* RFC 5280 section 4.2.1.10 host matching for rfc822Name and URI:
     without leading '.', matches exact host ONLY; with leading '.', matches subdomains ONLY. *)
  fun exactOrLeadingDotHostMatches (hostPart : string, constraint : string) : bool =
    if hasInvalidDnsChar hostPart orelse hasInvalidDnsChar constraint then false
    else
      let
        val c = Ascii.toLower constraint
      in
        if c = "" then true
        else
          case normalizeDnsOpt (false, hostPart) of
            NONE => false
          | SOME h =>
              if String.sub (c, 0) = #"." then
                String.isSuffix c h andalso String.size h > String.size c
              else h = c
      end

  fun emailMatchesConstraint (email : string, constraint : string) : bool =
    if hasInvalidDnsChar email orelse hasInvalidDnsChar constraint then false
    else
      case String.fields (fn ch => ch = #"@") email of
        [eLocal, eHost] =>
          if eLocal = "" orelse eHost = "" then false
          else if CharVector.exists (fn ch => ch = #"@") constraint then
            (case String.fields (fn ch => ch = #"@") constraint of
               [cLocal, cHost] => eLocal = cLocal andalso Ascii.toLower eHost = Ascii.toLower cHost
             | _ => false)
          else exactOrLeadingDotHostMatches (eHost, constraint)
      | _ => false

  fun uriMatchesConstraint (u : string, constraint : string) : bool =
    let
      val parsed = Uri.parse (Uri.Rfc3986, u)
    in
      case Uri.authority parsed of
        NONE => false
      | SOME auth =>
          case #host auth of
            Uri.RegName h => if h = "" then false else exactOrLeadingDotHostMatches (h, constraint)
          | Uri.IPv4 ipStr =>
              (case parseIpLiteral constraint of
                 SOME (IpV4 cBytes) =>
                   (case IpAddr.fromString ipStr of SOME ip => IpAddr.toBytes ip = cBytes | NONE => false)
               | _ => exactOrLeadingDotHostMatches (ipStr, constraint))
          | Uri.IPv6 ipStr =>
              (case parseIpLiteral constraint of
                 SOME (IpV6 cBytes) =>
                   (case IpAddr.fromString ipStr of SOME ip => IpAddr.toBytes ip = cBytes | NONE => false)
               | _ => exactOrLeadingDotHostMatches (ipStr, constraint))
          | Uri.IPvFuture h => exactOrLeadingDotHostMatches (h, constraint)
    end
    handle Uri.InvalidUri _ => false
         | PkiConfig.PkiError _ => false

  fun gnMatchesSubtree (isExcluded : bool, gn : PkiName.general_name, sub : X509Ext.general_subtree) : bool option =
    case (gn, #base sub) of
      (PkiName.GnDnsName d, PkiName.GnDnsName c) =>
        SOME (if isExcluded then dnsOverlapsExcluded (d, c) else dnsMatchesPermitted (d, c))
    | (PkiName.GnIpAddress ip, PkiName.GnIpAddress c) =>
        (* Always same GeneralName form (SOME): IPv4-only permitted constraint MUST reject IPv6! *)
        SOME (ipMatchesConstraint (ip, c))
    | (PkiName.GnRfc822Name e, PkiName.GnRfc822Name c) => SOME (emailMatchesConstraint (e, c))
    | (PkiName.GnUri u, PkiName.GnUri c) => SOME (uriMatchesConstraint (u, c))
    | (PkiName.GnDirectoryName dn, PkiName.GnDirectoryName c) => SOME (PkiName.isPrefixOf (c, dn))
    | _ => NONE

  fun subjectEmailNames (nm : PkiName.name) : PkiName.general_name list =
    List.concat (List.map (fn rdn =>
      List.mapPartial (fn a =>
        if #oid a = PkiOid.emailAddress then SOME (PkiName.GnRfc822Name (#value a))
        else NONE) rdn) (#rdns nm))

  fun checkNameConstraints {constraints : X509Ext.name_constraints list, cert : X509.certificate, maxChecks : int} : bool * string option =
    if null constraints then (true, NONE)
    else
      let
        val checks = ref 0
        fun bump () =
          (checks := !checks + 1;
           if !checks > maxChecks then
             raise PkiConfig.PkiError {
               kind = PkiConfig.SecurityLimitExceeded,
               code = "PKI-NC-LIMIT",
               message = "NameConstraints checks exceeded maxNameConstraintChecks"
             }
           else ())
        val sans = X509.subjectAltNames cert
        val hasEmailSan = List.exists (fn PkiName.GnRfc822Name _ => true | _ => false) sans
        val dnEmails = if hasEmailSan then [] else subjectEmailNames (#subject cert)
        val subjNames =
          (if null (#rdns (#subject cert)) then [] else [PkiName.GnDirectoryName (#subject cert)])
          @ dnEmails @ sans
        fun hasBadMinMax (subs : X509Ext.general_subtree list) : bool =
          List.exists (fn s => #minimum s <> 0 orelse isSome (#maximum s)) subs
        fun checkOneNc ({permitted, excluded} : X509Ext.name_constraints) : string option =
          if hasBadMinMax permitted orelse hasBadMinMax excluded then
            SOME "NameConstraints GeneralSubtree has unsupported non-zero minimum or present maximum"
          else
            let
              fun checkOneName (gn : PkiName.general_name) : string option =
                let
                  (* 1. Check excluded subtrees of matching form *)
                  fun checkExcl [] = NONE
                    | checkExcl (s :: rest) =
                        (bump ();
                         case gnMatchesSubtree (true, gn, s) of
                           SOME true => SOME "subject name matched an excluded NameConstraints subtree"
                         | _ => checkExcl rest)
                  (* 2. If ANY permitted subtree of matching form exists, at least one MUST match *)
                  fun checkPerm ([], anyRelevant) =
                        if anyRelevant then
                          SOME "subject name is not within any permitted NameConstraints subtree"
                        else NONE
                    | checkPerm (s :: rest, anyRelevant) =
                        (bump ();
                         case gnMatchesSubtree (false, gn, s) of
                           NONE => checkPerm (rest, anyRelevant)
                         | SOME true => NONE
                         | SOME false => checkPerm (rest, true))
                in
                  case checkExcl excluded of
                    SOME err => SOME err
                  | NONE => checkPerm (permitted, false)
                end
              fun lp [] = NONE
                | lp (n :: rest) = (case checkOneName n of SOME e => SOME e | NONE => lp rest)
            in lp subjNames end
        fun walkNcs [] = (true, NONE)
          | walkNcs (nc :: rest) =
              case checkOneNc nc of
                SOME err => (false, SOME err)
              | NONE => walkNcs rest
      in walkNcs constraints end
end
