(* Uniform Resource Identifiers (RFC 3986) and Internationalized Resource
   Identifiers (RFC 3987) (docs/plans/lib/xml.md, M2). *)

(* Implements: URI *)
structure Uri :> URI =
struct
  datatype syntax = Rfc3986 | Rfc3987

  type components = {
    scheme : string option,
    authority : string option,
    path : string,
    query : string option,
    fragment : string option
  }

  datatype host =
      RegName of string
    | IPv4 of string
    | IPv6 of string
    | IPvFuture of string

  type authority_parts = {
    userinfo : string option,
    host : host,
    port : int option
  }

  type t = {
    raw : string,
    scheme : string option,
    authority : string option,
    path : string,
    query : string option,
    fragment : string option
  }

  exception InvalidUri of int * string

  fun fail (i, msg) = raise InvalidUri (i, msg)

  val isAlpha = Ascii.isAlpha
  val isDigit = Ascii.isDigit
  val isHex = Ascii.isHexDigit

  fun isUnreserved c =
    Ascii.isAlphaNum c orelse c = #"-" orelse c = #"." orelse c = #"_" orelse c = #"~"

  val isUnreservedAscii = isUnreserved

  fun isSubDelim c =
    c = #"!" orelse c = #"$" orelse c = #"&" orelse c = #"'" orelse c = #"(" orelse c = #")"
    orelse c = #"*" orelse c = #"+" orelse c = #"," orelse c = #";" orelse c = #"="

  (* RFC 3987 section 2.2 ucschar *)
  fun isUcsChar cp =
    (cp >= 0x00A0 andalso cp <= 0xD7FF)
    orelse (cp >= 0xF900 andalso cp <= 0xFDCF)
    orelse (cp >= 0xFDF0 andalso cp <= 0xFFEF)
    orelse (cp >= 0x10000 andalso cp <= 0x1FFFD)
    orelse (cp >= 0x20000 andalso cp <= 0x2FFFD)
    orelse (cp >= 0x30000 andalso cp <= 0x3FFFD)
    orelse (cp >= 0x40000 andalso cp <= 0x4FFFD)
    orelse (cp >= 0x50000 andalso cp <= 0x5FFFD)
    orelse (cp >= 0x60000 andalso cp <= 0x6FFFD)
    orelse (cp >= 0x70000 andalso cp <= 0x7FFFD)
    orelse (cp >= 0x80000 andalso cp <= 0x8FFFD)
    orelse (cp >= 0x90000 andalso cp <= 0x9FFFD)
    orelse (cp >= 0xA0000 andalso cp <= 0xAFFFD)
    orelse (cp >= 0xB0000 andalso cp <= 0xBFFFD)
    orelse (cp >= 0xC0000 andalso cp <= 0xCFFFD)
    orelse (cp >= 0xD0000 andalso cp <= 0xDFFFD)
    orelse (cp >= 0xE1000 andalso cp <= 0xEFFFD)

  (* RFC 3987 section 2.2 iprivate (permitted in iquery only) *)
  fun isIPrivate cp =
    (cp >= 0xE000 andalso cp <= 0xF8FF)
    orelse (cp >= 0xF0000 andalso cp <= 0xFFFFD)
    orelse (cp >= 0x100000 andalso cp <= 0x10FFFD)

  fun checkPct (s, i, stop, base) =
    if i + 2 >= stop then fail (base + i, "incomplete percent-encoding")
    else if isHex (String.sub (s, i + 1)) andalso isHex (String.sub (s, i + 2)) then i + 3
    else fail (base + i, "invalid hexadecimal digits in percent-encoding")

  fun validateChars (syntax, allowPrivate, allowAscii, s, start, stop) =
    let
      fun loop i =
        if i >= stop then ()
        else
          let val c = String.sub (s, i)
          in
            if c = #"%" then
              loop (checkPct (s, i, stop, 0))
            else if Char.ord c < 0x80 then
              if allowAscii c then loop (i + 1)
              else fail (i, "invalid character in URI component")
            else
              case syntax of
                Rfc3986 => fail (i, "non-ASCII byte in RFC 3986 URI")
              | Rfc3987 =>
                  (case Utf8.decode (s, i) of
                     NONE => fail (i, "ill-formed UTF-8 in IRI")
                   | SOME (cp, len) =>
                       if i + len > stop then fail (i, "truncated UTF-8 in IRI")
                       else if isUcsChar cp orelse (allowPrivate andalso isIPrivate cp) then
                         loop (i + len)
                       else
                         fail (i, "disallowed Unicode scalar value in IRI"))
          end
    in
      loop start
    end

  fun isSchemeChar c = isAlpha c orelse isDigit c orelse c = #"+" orelse c = #"-" orelse c = #"."

  fun validateIPv4 (s, start, stop) =
    case IpAddr.fromString (String.substring (s, start, stop - start)) of
      SOME ip => IpAddr.version ip = IpAddr.V4
    | NONE => false

  fun validateIPv6 (s, start, stop) =
    case IpAddr.fromString (String.substring (s, start, stop - start)) of
      SOME ip => IpAddr.version ip = IpAddr.V6
    | NONE => false

  fun validateIPvFuture (s, start, stop) =
    if start >= stop orelse (String.sub (s, start) <> #"v" andalso String.sub (s, start) <> #"V") then false
    else
      let
        fun scanHex i =
          if i < stop andalso isHex (String.sub (s, i)) then scanHex (i + 1) else i
        val dotIdx = scanHex (start + 1)
      in
        if dotIdx = start + 1 orelse dotIdx >= stop orelse String.sub (s, dotIdx) <> #"." then false
        else if dotIdx + 1 >= stop then false
        else
          let
            fun scanRest i =
              if i >= stop then true
              else
                let val c = String.sub (s, i)
                in
                  if isUnreservedAscii c orelse isSubDelim c orelse c = #":" then scanRest (i + 1)
                  else false
                end
          in
            scanRest (dotIdx + 1)
          end
      end

  fun validateAuthority (syntax, s, start, stop) =
    let
      fun findAt i =
        if i >= stop then NONE
        else if String.sub (s, i) = #"@" then SOME i
        else findAt (i + 1)

      val hostStart =
        case findAt start of
          NONE => start
        | SOME atIdx =>
            (validateChars (syntax, false, fn c => isUnreservedAscii c orelse isSubDelim c orelse c = #":",
                            s, start, atIdx);
             atIdx + 1)

      fun checkPort pStart =
        let
          fun loop i =
            if i >= stop then ()
            else if isDigit (String.sub (s, i)) then loop (i + 1)
            else fail (i, "invalid character in URI port")
        in
          loop pStart
        end
    in
      if hostStart < stop andalso String.sub (s, hostStart) = #"[" then
        let
          fun findClose i =
            if i >= stop then fail (hostStart, "unclosed IP-literal in URI authority")
            else if String.sub (s, i) = #"]" then i
            else findClose (i + 1)
          val closeIdx = findClose (hostStart + 1)
          val ok =
            if closeIdx > hostStart + 1
               andalso (String.sub (s, hostStart + 1) = #"v" orelse String.sub (s, hostStart + 1) = #"V")
            then validateIPvFuture (s, hostStart + 1, closeIdx)
            else validateIPv6 (s, hostStart + 1, closeIdx)
        in
          if not ok then fail (hostStart, "invalid IP-literal in URI authority")
          else if closeIdx + 1 = stop then ()
          else if String.sub (s, closeIdx + 1) = #":" then checkPort (closeIdx + 2)
          else fail (closeIdx + 1, "expected ':' or end of authority after IP-literal")
        end
      else
        let
          fun findColon i =
            if i >= stop then NONE
            else if String.sub (s, i) = #":" then SOME i
            else findColon (i + 1)
          val hostStop =
            case findColon hostStart of
              NONE => stop
            | SOME cIdx => (checkPort (cIdx + 1); cIdx)
        in
          validateChars (syntax, false, fn c => isUnreservedAscii c orelse isSubDelim c,
                         s, hostStart, hostStop)
        end
    end

  fun isPcharAscii c = isUnreservedAscii c orelse isSubDelim c orelse c = #":" orelse c = #"@"

  fun parse (syntax, s) =
    let
      val n = size s

      (* Check if a scheme precedes '/', '?', '#'. *)
      fun findScheme i =
        if i >= n then NONE
        else
          let val c = String.sub (s, i)
          in
            if c = #":" then
              if i > 0 andalso isAlpha (String.sub (s, 0)) then SOME i
              else fail (0, "invalid scheme in URI")
            else if c = #"/" orelse c = #"?" orelse c = #"#" then NONE
            else if i = 0 then
              if isAlpha c then findScheme 1 else NONE
            else if isSchemeChar c then findScheme (i + 1)
            else NONE
          end

      val (schemeOpt, afterScheme) =
        case findScheme 0 of
          NONE => (NONE, 0)
        | SOME colonIdx => (SOME (String.substring (s, 0, colonIdx)), colonIdx + 1)

      (* Locate fragment '#' first (from afterScheme), then query '?' before it. *)
      fun findChar (ch, i, stop) =
        if i >= stop then NONE
        else if String.sub (s, i) = ch then SOME i
        else findChar (ch, i + 1, stop)

      val fragIdxOpt = findChar (#"#", afterScheme, n)
      val beforeFrag = case fragIdxOpt of SOME i => i | NONE => n
      val queryIdxOpt = findChar (#"?", afterScheme, beforeFrag)
      val beforeQuery = case queryIdxOpt of SOME i => i | NONE => beforeFrag

      val (authOpt, pathStart) =
        if afterScheme + 1 < beforeQuery
           andalso String.sub (s, afterScheme) = #"/"
           andalso String.sub (s, afterScheme + 1) = #"/"
        then
          let
            val authStart = afterScheme + 2
            val authStop =
              case findChar (#"/", authStart, beforeQuery) of
                SOME slashIdx => slashIdx
              | NONE => beforeQuery
            val () = validateAuthority (syntax, s, authStart, authStop)
          in
            (SOME (String.substring (s, authStart, authStop - authStart)), authStop)
          end
        else
          (NONE, afterScheme)

      (* Validate path: for relative-path with no scheme and no authority,
         the first segment cannot contain ':' (RFC 3986 path-noscheme). *)
      val () =
        let
          val () =
            if schemeOpt = NONE andalso authOpt = NONE
               andalso pathStart < beforeQuery andalso String.sub (s, pathStart) <> #"/"
            then
              let
                fun checkFirstSeg i =
                  if i >= beforeQuery then ()
                  else
                    let val c = String.sub (s, i)
                    in
                      if c = #"/" then ()
                      else if c = #":" then fail (i, "colon in first segment of relative URI path")
                      else checkFirstSeg (i + 1)
                    end
              in
                checkFirstSeg pathStart
              end
            else ()
        in
          validateChars (syntax, false, fn c => isPcharAscii c orelse c = #"/",
                         s, pathStart, beforeQuery)
        end

      val path = String.substring (s, pathStart, beforeQuery - pathStart)

      val queryOpt =
        case queryIdxOpt of
          NONE => NONE
        | SOME qIdx =>
            (validateChars (syntax, true, fn c => isPcharAscii c orelse c = #"/" orelse c = #"?",
                            s, qIdx + 1, beforeFrag);
             SOME (String.substring (s, qIdx + 1, beforeFrag - (qIdx + 1))))

      val fragOpt =
        case fragIdxOpt of
          NONE => NONE
        | SOME fIdx =>
            (validateChars (syntax, false, fn c => isPcharAscii c orelse c = #"/" orelse c = #"?",
                            s, fIdx + 1, n);
             SOME (String.substring (s, fIdx + 1, n - (fIdx + 1))))
    in
      {raw = s, scheme = schemeOpt, authority = authOpt, path = path,
       query = queryOpt, fragment = fragOpt}
    end

  fun isValid (syntax, s) =
    (ignore (parse (syntax, s)); true)
    handle InvalidUri _ => false

  fun hasScheme (u : t) = Option.isSome (#scheme u)

  fun isAbsolute (u : t) = Option.isSome (#scheme u) andalso not (Option.isSome (#fragment u))

  fun components ({scheme, authority, path, query, fragment, ...} : t) : components =
    {scheme = scheme, authority = authority, path = path, query = query, fragment = fragment}

  fun toString (u : t) = #raw u

  (* RFC 3986 section 5.2.4 remove_dot_segments in O(n) time and space. *)
  fun removeDotSegments input =
    let
      val n = String.size input
      fun dropLast [] = []
        | dropLast (_ :: xs) = xs
      fun subAt (i, c) = i < n andalso String.sub (input, i) = c
      fun findSlash i =
        if i >= n then n
        else if String.sub (input, i) = #"/" then i
        else findSlash (i + 1)

      fun loop (i, outRev) =
        if i >= n then String.concat (List.rev outRev)
        else
          let val rem = n - i in
            if rem >= 3 andalso subAt (i, #".") andalso subAt (i + 1, #".") andalso subAt (i + 2, #"/") then
              loop (i + 3, outRev)
            else if rem >= 2 andalso subAt (i, #".") andalso subAt (i + 1, #"/") then
              loop (i + 2, outRev)
            else if rem >= 3 andalso subAt (i, #"/") andalso subAt (i + 1, #".") andalso subAt (i + 2, #"/") then
              loop (i + 2, outRev)
            else if rem = 2 andalso subAt (i, #"/") andalso subAt (i + 1, #".") then
              String.concat (List.rev ("/" :: outRev))
            else if rem >= 4 andalso subAt (i, #"/") andalso subAt (i + 1, #".")
                    andalso subAt (i + 2, #".") andalso subAt (i + 3, #"/") then
              loop (i + 3, dropLast outRev)
            else if rem = 3 andalso subAt (i, #"/") andalso subAt (i + 1, #".") andalso subAt (i + 2, #".") then
              String.concat (List.rev ("/" :: dropLast outRev))
            else if (rem = 1 andalso subAt (i, #"."))
                    orelse (rem = 2 andalso subAt (i, #".") andalso subAt (i + 1, #".")) then
              String.concat (List.rev outRev)
            else
              let
                val start = if String.sub (input, i) = #"/" then i + 1 else i
                val cut = findSlash start
              in
                loop (cut, String.substring (input, i, cut - i) :: outRev)
              end
          end
    in
      loop (0, [])
    end

  (* RFC 3986 section 5.2.3 merge *)
  fun mergePaths (baseAuth, basePath, relPath) =
    if Option.isSome baseAuth andalso basePath = "" then
      "/" ^ relPath
    else
      let
        fun lastSlash i =
          if i < 0 then ~1
          else if String.sub (basePath, i) = #"/" then i
          else lastSlash (i - 1)
        val idx = lastSlash (size basePath - 1)
      in
        if idx < 0 then relPath
        else String.substring (basePath, 0, idx + 1) ^ relPath
      end

  fun firstSegHasColon (s : string) : bool =
    let
      val n = String.size s
      fun loop i =
        if i >= n then false
        else
          let val c = String.sub (s, i) in
            if c = #"/" then false
            else if c = #":" then true
            else loop (i + 1)
          end
    in
      loop 0
    end

  (* RFC 3986 section 5.3 recompose, preserving RFC 3986 section 3.3 / Errata
     4547 invariants so authority-less paths never begin with "//" and
     schemeless, authority-less relative paths never have ":" in their first
     segment. *)
  fun recompose ({scheme, authority, path, query, fragment} : components) : t =
    let
      val safePath =
        if not (Option.isSome authority) andalso String.isPrefix "//" path then
          "/." ^ path
        else if not (Option.isSome scheme) andalso not (Option.isSome authority)
                andalso String.size path > 0 andalso String.sub (path, 0) <> #"/"
                andalso firstSegHasColon path then
          "./" ^ path
        else
          path
      val parts =
        (case scheme of SOME s => [s, ":"] | NONE => [])
        @ (case authority of SOME a => ["//", a] | NONE => [])
        @ [safePath]
        @ (case query of SOME q => ["?", q] | NONE => [])
        @ (case fragment of SOME f => ["#", f] | NONE => [])
      val raw = String.concat parts
    in
      {raw = raw, scheme = scheme, authority = authority, path = safePath,
       query = query, fragment = fragment}
    end

  (* RFC 3986 section 5.2.2 transform references *)
  fun resolve {base : t, reference : t} =
    case #scheme base of
      NONE => fail (0, "base URI must have a scheme")
    | SOME baseScheme =>
        let
          val (tScheme, tAuth, tPath, tQuery) =
            case #scheme reference of
              SOME rs =>
                (SOME rs, #authority reference, removeDotSegments (#path reference), #query reference)
            | NONE =>
                (case #authority reference of
                   SOME ra =>
                     (SOME baseScheme, SOME ra, removeDotSegments (#path reference), #query reference)
                 | NONE =>
                     if #path reference = "" then
                       (SOME baseScheme, #authority base, #path base,
                        case #query reference of SOME rq => SOME rq | NONE => #query base)
                     else if String.sub (#path reference, 0) = #"/" then
                       (SOME baseScheme, #authority base, removeDotSegments (#path reference), #query reference)
                     else
                       (SOME baseScheme, #authority base,
                        removeDotSegments (mergePaths (#authority base, #path base, #path reference)),
                        #query reference))
        in
          recompose {scheme = tScheme, authority = tAuth, path = tPath,
                     query = tQuery, fragment = #fragment reference}
        end

  fun resolveSchemeless {base : t, reference : t} : t =
    if Option.isSome (#scheme base) then
      resolve {base = base, reference = reference}
    else
      case #scheme reference of
        SOME rs =>
          recompose {scheme = SOME rs, authority = #authority reference,
                     path = removeDotSegments (#path reference),
                     query = #query reference, fragment = #fragment reference}
      | NONE =>
          let
            val (tAuth, tPath, tQuery) =
              case #authority reference of
                SOME ra => (SOME ra, removeDotSegments (#path reference), #query reference)
              | NONE =>
                  if #path reference = "" then
                    (#authority base, #path base,
                     case #query reference of SOME rq => SOME rq | NONE => #query base)
                  else if String.sub (#path reference, 0) = #"/" then
                    (#authority base, removeDotSegments (#path reference), #query reference)
                  else
                    (#authority base,
                     removeDotSegments (mergePaths (#authority base, #path base, #path reference)),
                     #query reference)
          in
            recompose {scheme = NONE, authority = tAuth, path = tPath,
                       query = tQuery, fragment = #fragment reference}
          end

  fun relativize {base : t, target : t} : t =
    if #scheme base <> #scheme target orelse #authority base <> #authority target orelse not (Option.isSome (#scheme base)) then
      target
    else
      let
        val bp = #path base
        val tp = #path target
        fun verify cand =
          if toString (resolve {base = base, reference = cand}) = toString target then cand
          else target
      in
        if bp = tp andalso (#query base = #query target orelse Option.isSome (#query target)) then
          let
            val q = if #query base = #query target then NONE else #query target
          in
            verify (recompose {scheme = NONE, authority = NONE, path = "", query = q, fragment = #fragment target})
          end
        else if (String.size bp > 0 andalso String.sub (bp, 0) = #"/"
                 orelse (bp = "" andalso Option.isSome (#authority base)))
                andalso String.size tp > 0 andalso String.sub (tp, 0) = #"/" then
          let
            fun splitDir p =
              if p = "" then ([], "")
              else
                let
                  val segs = String.fields (fn c => c = #"/") (String.extract (p, 1, NONE))
                in
                  case List.rev segs of
                    [] => ([], "")
                  | lastSeg :: revInit => (List.rev revInit, lastSeg)
                end
            val (bDirs, _) = splitDir bp
            val (tDirs, tFile) = splitDir tp
            fun stripCommon (b :: bs, t :: ts) = if b = t then stripCommon (bs, ts) else (b :: bs, t :: ts)
              | stripCommon pair = pair
            val (remB, remT) = stripCommon (bDirs, tDirs)
            val ups = List.tabulate (length remB, fn _ => "..")
            val relSegs = ups @ remT @ [tFile]
            val relPath0 = String.concatWith "/" relSegs
            val relPath =
              if relPath0 = "" then "./"
              else if String.sub (relPath0, 0) = #"/" then "./" ^ relPath0
              else if relPath0 = "." orelse relPath0 = ".." then "./" ^ relPath0
              else if firstSegHasColon relPath0 then "./" ^ relPath0
              else relPath0
          in
            verify (recompose {scheme = NONE, authority = NONE, path = relPath, query = #query target, fragment = #fragment target})
          end
        else target
      end

  val hexDigits = "0123456789ABCDEF"

  fun percentEncode keep s =
    let
      val n = String.size s
      fun count (i, extra) =
        if i >= n then extra
        else count (i + 1, if keep (String.sub (s, i)) then extra else extra + 2)
      val extra = count (0, 0)
    in
      if extra = 0 then s
      else
        let
          val out = CharArray.array (n + extra, #" ")
          fun fill (i, j) =
            if i >= n then CharArray.vector out
            else
              let val c = String.sub (s, i)
              in
                if keep c then
                  (CharArray.update (out, j, c); fill (i + 1, j + 1))
                else
                  let val b = Char.ord c
                  in
                    CharArray.update (out, j, #"%");
                    CharArray.update (out, j + 1, String.sub (hexDigits, b div 16));
                    CharArray.update (out, j + 2, String.sub (hexDigits, b mod 16));
                    fill (i + 1, j + 3)
                  end
              end
        in
          fill (0, 0)
        end
    end

  fun percentDecode s =
    let
      val n = String.size s
      fun scan (i, outLen) =
        if i >= n then SOME outLen
        else if String.sub (s, i) = #"%" then
          if i + 2 >= n then NONE
          else
            case (Ascii.hexVal (String.sub (s, i + 1)), Ascii.hexVal (String.sub (s, i + 2))) of
              (SOME _, SOME _) => scan (i + 3, outLen + 1)
            | _ => NONE
        else
          scan (i + 1, outLen + 1)
    in
      case scan (0, 0) of
        NONE => NONE
      | SOME outLen =>
          if outLen = n then SOME s
          else
            let
              val out = CharArray.array (outLen, #" ")
              fun fill (i, j) =
                if i >= n then SOME (CharArray.vector out)
                else if String.sub (s, i) = #"%" then
                  let
                    val hi = Option.valOf (Ascii.hexVal (String.sub (s, i + 1)))
                    val lo = Option.valOf (Ascii.hexVal (String.sub (s, i + 2)))
                  in
                    CharArray.update (out, j, Char.chr (hi * 16 + lo));
                    fill (i + 3, j + 1)
                  end
                else
                  (CharArray.update (out, j, String.sub (s, i));
                   fill (i + 1, j + 1))
            in
              fill (0, 0)
            end
    end

  fun encodeForUri s = percentEncode isUnreserved s

  fun escapeHtmlUri s =
    percentEncode (fn c => let val b = Char.ord c in b >= 0x20 andalso b <= 0x7E end) s

  fun pctEncodeNonAscii s =
    percentEncode (fn c => Char.ord c < 0x80) s

  fun iriToUri ({raw, scheme, authority, path, query, fragment} : t) : t =
    {raw = pctEncodeNonAscii raw,
     scheme = scheme,
     authority = Option.map pctEncodeNonAscii authority,
     path = pctEncodeNonAscii path,
     query = Option.map pctEncodeNonAscii query,
     fragment = Option.map pctEncodeNonAscii fragment}

  (* ---- Authority parsing and IDNA host conversions ---- *)

  val uriIdnaCfg = Idna.withAllowTrailingDot true Idna.default

  fun splitAuthorityRaw (syntax, s) : {userinfo : string option, host : host, portRaw : string option} =
    let
      val stop = String.size s
      val () = validateAuthority (syntax, s, 0, stop)

      fun findAt i =
        if i >= stop then NONE
        else if String.sub (s, i) = #"@" then SOME i
        else findAt (i + 1)

      val (userinfoOpt, hostStart) =
        case findAt 0 of
          NONE => (NONE, 0)
        | SOME atIdx => (SOME (String.substring (s, 0, atIdx)), atIdx + 1)
    in
      if hostStart < stop andalso String.sub (s, hostStart) = #"[" then
        let
          fun findClose i =
            if String.sub (s, i) = #"]" then i else findClose (i + 1)
          val closeIdx = findClose (hostStart + 1)
          val inner = String.substring (s, hostStart + 1, closeIdx - (hostStart + 1))
          val h =
            if size inner > 0 andalso (String.sub (inner, 0) = #"v" orelse String.sub (inner, 0) = #"V") then
              IPvFuture inner
            else
              IPv6 inner
          val portRaw =
            if closeIdx + 1 < stop andalso String.sub (s, closeIdx + 1) = #":" then
              SOME (String.substring (s, closeIdx + 2, stop - (closeIdx + 2)))
            else NONE
        in
          {userinfo = userinfoOpt, host = h, portRaw = portRaw}
        end
      else
        let
          fun findColon i =
            if i >= stop then NONE
            else if String.sub (s, i) = #":" then SOME i
            else findColon (i + 1)
          val (hostStop, portRaw) =
            case findColon hostStart of
              NONE => (stop, NONE)
            | SOME cIdx => (cIdx, SOME (String.substring (s, cIdx + 1, stop - (cIdx + 1))))
          val hostStr = String.substring (s, hostStart, hostStop - hostStart)
          val h =
            if validateIPv4 (s, hostStart, hostStop) then IPv4 hostStr
            else RegName hostStr
        in
          {userinfo = userinfoOpt, host = h, portRaw = portRaw}
        end
    end

  fun parsePortOpt (portRaw : string option) : int option =
    case portRaw of
      NONE => NONE
    | SOME "" => NONE
    | SOME p =>
        let
          fun loop (i, acc) =
            if i >= size p then acc
            else
              let val d = Char.ord (String.sub (p, i)) - Char.ord #"0"
              in
                if acc > 65535 then fail (0, "URI port number out of range")
                else loop (i + 1, acc * 10 + d)
              end
          val v = loop (0, 0)
        in
          if v > 65535 then fail (0, "URI port number out of range")
          else SOME v
        end

  fun parseAuthority (syntax, s) : authority_parts =
    let
      val {userinfo, host, portRaw} = splitAuthorityRaw (syntax, s)
    in
      {userinfo = userinfo, host = host, port = parsePortOpt portRaw}
    end

  fun authority (u : t) : authority_parts option =
    case #authority u of
      NONE => NONE
    | SOME a => SOME (parseAuthority (Rfc3987, a))

  fun regNameToAscii (h : string) : string =
    if h = "" then ""
    else
      let
        val decoded =
          case percentDecode h of
            SOME d => if Utf8.isValid d then d else h
          | NONE => h
      in
        Idna.toAsciiWith uriIdnaCfg decoded
        handle Idna.InvalidDomain (e :: _) => fail (0, "invalid IDNA host: " ^ Idna.formatError e)
             | Idna.InvalidDomain [] => fail (0, "invalid IDNA host")
      end

  fun formatHost (h : host) : string =
    case h of
      RegName s => s
    | IPv4 s => s
    | IPv6 s => "[" ^ s ^ "]"
    | IPvFuture s => "[" ^ s ^ "]"

  fun rebuildAuthority (userinfoOpt, hostStr, portRaw) : string =
    let
      val uPart = case userinfoOpt of NONE => "" | SOME ui => ui ^ "@"
      val pPart = case portRaw of NONE => "" | SOME p => ":" ^ p
    in
      uPart ^ hostStr ^ pPart
    end

  fun iriToAsciiUri ({scheme, authority, path, query, fragment, ...} : t) : t =
    let
      val newAuth =
        case authority of
          NONE => NONE
        | SOME a =>
            let
              val {userinfo, host, portRaw} = splitAuthorityRaw (Rfc3987, a)
              val hostStr =
                case host of
                  RegName h => regNameToAscii h
                | IPv4 ip => ip
                | IPv6 ip => "[" ^ Ascii.toLower ip ^ "]"
                | IPvFuture ip => "[" ^ Ascii.toLower ip ^ "]"
            in
              SOME (rebuildAuthority (Option.map pctEncodeNonAscii userinfo, hostStr, portRaw))
            end
    in
      recompose {
        scheme = scheme,
        authority = newAuth,
        path = pctEncodeNonAscii path,
        query = Option.map pctEncodeNonAscii query,
        fragment = Option.map pctEncodeNonAscii fragment
      }
    end

  fun isValidIriRegName (s : string) : bool =
    (validateChars (Rfc3987, false, fn c => isUnreservedAscii c orelse isSubDelim c, s, 0, String.size s); true)
    handle InvalidUri _ => false

  fun uriToDisplayIri ({scheme, authority, path, query, fragment, ...} : t) : t =
    case authority of
      NONE => recompose {scheme = scheme, authority = NONE, path = path, query = query, fragment = fragment}
    | SOME a =>
        let
          val {userinfo, host, portRaw} = splitAuthorityRaw (Rfc3987, a)
          val hostStr =
            case host of
              RegName "" => ""
            | RegName h =>
                let val disp = IdnaSecurity.safeDisplayDefault h
                in
                  if disp <> "" andalso isValidIriRegName disp then disp else h
                end
            | other => formatHost other
        in
          recompose {
            scheme = scheme,
            authority = SOME (rebuildAuthority (userinfo, hostStr, portRaw)),
            path = path,
            query = query,
            fragment = fragment
          }
        end

  fun normalizeHost (s : string) : string =
    let
      val n = String.size s
    in
      if n = 0 then ""
      else if String.sub (s, 0) = #"[" then
        if n >= 2 andalso String.sub (s, n - 1) = #"]" then
          let
            val inner = String.substring (s, 1, n - 2)
            val ok =
              if size inner > 0 andalso (String.sub (inner, 0) = #"v" orelse String.sub (inner, 0) = #"V") then
                validateIPvFuture (s, 1, n - 1)
              else
                validateIPv6 (s, 1, n - 1)
          in
            if ok then "[" ^ Ascii.toLower inner ^ "]"
            else fail (0, "invalid IP-literal host")
          end
        else
          fail (0, "unclosed IP-literal host")
      else if validateIPv4 (s, 0, n) then
        s
      else
        regNameToAscii s
    end
end
