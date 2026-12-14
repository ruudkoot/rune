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

  fun parseIpV4 (s : string) : Word8Vector.vector option =
    case String.fields (fn c => c = #".") s of
      [a, b, c, d] =>
        let
          fun octet x =
            if String.size x = 0 orelse (String.size x > 1 andalso String.sub (x, 0) = #"0")
               orelse not (List.all Char.isDigit (String.explode x)) then NONE
            else
              case Int.fromString x of
                SOME v => if v >= 0 andalso v <= 255 then SOME (Word8.fromInt v) else NONE
              | NONE => NONE
        in
          case (octet a, octet b, octet c, octet d) of
            (SOME x0, SOME x1, SOME x2, SOME x3) => SOME (Word8Vector.fromList [x0, x1, x2, x3])
          | _ => NONE
        end
    | _ => NONE

  fun parseHex16 (s : string) : int option =
    let
      val n = String.size s
      fun isHex c = Char.isDigit c orelse (c >= #"a" andalso c <= #"f") orelse (c >= #"A" andalso c <= #"F")
      fun hexVal c =
        if Char.isDigit c then Char.ord c - Char.ord #"0"
        else if c >= #"a" andalso c <= #"f" then 10 + Char.ord c - Char.ord #"a"
        else 10 + Char.ord c - Char.ord #"A"
    in
      if n < 1 orelse n > 4 orelse not (List.all isHex (String.explode s)) then NONE
      else SOME (List.foldl (fn (c, acc) => acc * 16 + hexVal c) 0 (String.explode s))
    end

  fun parseIpV6 (raw : string) : Word8Vector.vector option =
    let
      val s =
        if String.size raw >= 2 andalso String.sub (raw, 0) = #"[" andalso String.sub (raw, String.size raw - 1) = #"]" then
          String.substring (raw, 1, String.size raw - 2)
        else raw
      fun hasColon () = CharVector.exists (fn c => c = #":") s
    in
      if not (hasColon ()) then NONE
      else
        let
          (* Split on "::" at most once *)
          val n = String.size s
          fun findDouble i =
            if i + 1 >= n then NONE
            else if String.sub (s, i) = #":" andalso String.sub (s, i + 1) = #":" then SOME i
            else findDouble (i + 1)
          fun parseGroupList "" = SOME []
            | parseGroupList part =
                let
                  val fields = String.fields (fn c => c = #":") part
                  fun go [] acc = SOME (List.rev acc)
                    | go [last] acc =
                        if CharVector.exists (fn c => c = #".") last then
                          (case parseIpV4 last of
                             SOME v4 =>
                               let
                                 val g1 = Word8.toInt (Word8Vector.sub (v4, 0)) * 256 + Word8.toInt (Word8Vector.sub (v4, 1))
                                 val g2 = Word8.toInt (Word8Vector.sub (v4, 2)) * 256 + Word8.toInt (Word8Vector.sub (v4, 3))
                               in SOME (List.rev (g2 :: g1 :: acc)) end
                           | NONE => NONE)
                        else
                          (case parseHex16 last of SOME g => SOME (List.rev (g :: acc)) | NONE => NONE)
                    | go (f :: rest) acc =
                        (case parseHex16 f of SOME g => go rest (g :: acc) | NONE => NONE)
                in go fields [] end
          val groupsOpt =
            case findDouble 0 of
              NONE =>
                (case parseGroupList s of SOME gs => if length gs = 8 then SOME gs else NONE | NONE => NONE)
            | SOME idx =>
                let
                  val leftS = String.substring (s, 0, idx)
                  val rightS = String.extract (s, idx + 2, NONE)
                in
                  if String.isSubstring "::" rightS then NONE
                  else
                    case (parseGroupList leftS, parseGroupList rightS) of
                      (SOME lg, SOME rg) =>
                        let val zeros = 8 - length lg - length rg
                        in if zeros >= 1 then SOME (lg @ List.tabulate (zeros, fn _ => 0) @ rg) else NONE end
                    | _ => NONE
                end
        in
          case groupsOpt of
            NONE => NONE
          | SOME gs =>
              let val v = Vector.fromList gs
              in SOME (Word8Vector.tabulate (16, fn i =>
                   let val g = Vector.sub (v, i div 2)
                   in Word8.fromInt (if i mod 2 = 0 then g div 256 else g mod 256) end)) end
        end
    end

  fun normalizeDns (raw : string) : string =
    let
      val t = Ascii.trim raw
      val stripped =
        if String.size t > 0 andalso String.sub (t, String.size t - 1) = #"." then
          String.substring (t, 0, String.size t - 1)
        else t
      val hasNonAscii = CharVector.exists (fn c => Char.ord c >= 128) stripped
    in
      if hasNonAscii then
        (Idna.toAscii stripped handle Idna.InvalidDomain _ => Ascii.toLower stripped)
      else Ascii.toLower stripped
    end

  fun parseHostId (s : string) : host_id =
    let val t = Ascii.trim s
    in
      case parseIpV4 t of
        SOME v4 => IpV4 v4
      | NONE =>
          (case parseIpV6 t of
             SOME v6 => IpV6 v6
           | NONE => DnsName (normalizeDns t))
    end

  (* Strict RFC 9525 / RFC 6125 wildcard matching *)
  fun matchDnsPattern {pattern : string, host : string} : bool =
    let
      val pat = normalizeDns pattern
      val h = normalizeDns host
    in
      if pat = "" orelse h = "" then false
      else if not (CharVector.exists (fn c => c = #"*") pat) then pat = h
      else
        let
          val pLabels = String.fields (fn c => c = #".") pat
          val hLabels = String.fields (fn c => c = #".") h
        in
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
    end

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

  fun dnsMatchesConstraint (name : string, constraint : string) : bool =
    let
      val n = normalizeDns name
      val c = Ascii.toLower (Ascii.trim constraint)
    in
      if c = "" then true
      else if String.sub (c, 0) = #"." then
        String.isSuffix c n andalso String.size n > String.size c
      else
        n = c orelse String.isSuffix ("." ^ c) n
    end

  fun ipMatchesConstraint (ip : Word8Vector.vector, constraint : Word8Vector.vector) : bool =
    let
      val ipLen = Word8Vector.length ip
      val cLen = Word8Vector.length constraint
    in
      if cLen <> 2 * ipLen orelse (ipLen <> 4 andalso ipLen <> 16) then false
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

  fun emailMatchesConstraint (email : string, constraint : string) : bool =
    let
      val e = Ascii.toLower (Ascii.trim email)
      val c = Ascii.toLower (Ascii.trim constraint)
    in
      if CharVector.exists (fn ch => ch = #"@") c then e = c
      else
        case String.fields (fn ch => ch = #"@") e of
          [_, hostPart] => dnsMatchesConstraint (hostPart, c)
        | _ => false
    end

  fun uriHostOf (u : string) : string option =
    let
      val parsed = Uri.parse (Uri.Rfc3986, u)
      val comps = Uri.components parsed
    in
      case #authority comps of
        NONE => NONE
      | SOME auth =>
          let
            val noUser = case String.fields (fn c => c = #"@") auth of [_, h] => h | _ => auth
            val noPort =
              if String.size noUser > 0 andalso String.sub (noUser, 0) = #"[" then noUser
              else case String.fields (fn c => c = #":") noUser of h :: _ => h | [] => noUser
          in if noPort = "" then NONE else SOME noPort end
    end
    handle _ => NONE

  fun uriMatchesConstraint (u : string, constraint : string) : bool =
    case uriHostOf u of
      NONE => false
    | SOME h => dnsMatchesConstraint (h, constraint)

  fun gnMatchesSubtree (gn : PkiName.general_name, sub : X509Ext.general_subtree) : bool option =
    case (gn, #base sub) of
      (PkiName.GnDnsName d, PkiName.GnDnsName c) => SOME (dnsMatchesConstraint (d, c))
    | (PkiName.GnIpAddress ip, PkiName.GnIpAddress c) =>
        if Word8Vector.length c = 2 * Word8Vector.length ip then SOME (ipMatchesConstraint (ip, c)) else NONE
    | (PkiName.GnRfc822Name e, PkiName.GnRfc822Name c) => SOME (emailMatchesConstraint (e, c))
    | (PkiName.GnUri u, PkiName.GnUri c) => SOME (uriMatchesConstraint (u, c))
    | (PkiName.GnDirectoryName dn, PkiName.GnDirectoryName c) => SOME (PkiName.isPrefixOf (c, dn))
    | _ => NONE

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
        val subjNames =
          (if null (#rdns (#subject cert)) then [] else [PkiName.GnDirectoryName (#subject cert)])
          @ sans
        fun checkOneNc ({permitted, excluded} : X509Ext.name_constraints) : string option =
          let
            fun checkOneName (gn : PkiName.general_name) : string option =
              let
                (* 1. Check excluded subtrees of matching form *)
                fun checkExcl [] = NONE
                  | checkExcl (s :: rest) =
                      (bump ();
                       case gnMatchesSubtree (gn, s) of
                         SOME true => SOME "subject name matched an excluded NameConstraints subtree"
                       | _ => checkExcl rest)
                (* 2. If ANY permitted subtree of matching form exists, at least one MUST match *)
                val relevantPerm = List.filter (fn s => isSome (gnMatchesSubtree (gn, s))) permitted
                val permErr =
                  if null relevantPerm then NONE
                  else if List.exists (fn s => (bump (); gnMatchesSubtree (gn, s) = SOME true)) relevantPerm then NONE
                  else SOME "subject name is not within any permitted NameConstraints subtree"
              in
                case checkExcl excluded of
                  SOME err => SOME err
                | NONE => permErr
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
