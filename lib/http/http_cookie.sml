(* HttpCookie: RFC 6265bis Set-Cookie / Cookie codecs and Secure/Domain/Path/
   SameSite/__Host-/__Secure- cookie jar (docs/plans/lib/http.md, M4).

   Implements: HTTP_COOKIE *)
structure HttpCookie :> HTTP_COOKIE =
struct
  datatype same_site = Strict | Lax | NoneSite

  type cookie = {
    name : string,
    value : string,
    domain : string option,
    hostOnly : bool,
    path : string option,
    expires : DateTime.instant option,
    maxAge : int option,
    secure : bool,
    httpOnly : bool,
    sameSite : same_site option
  }

  type stored = {
    cookie : cookie,
    domain : string,
    hostOnly : bool,
    path : string,
    expiry : DateTime.instant option
  }

  type jar = stored list ref

  val maxCookieBytes = 4096
  val maxJarCookies = 1024

  fun toLower (s : string) = Ascii.toLower s

  fun trim (s : string) =
    let
      val n = String.size s
      fun isW c = c = #" " orelse c = #"\t"
      fun lo i = if i < n andalso isW (String.sub (s, i)) then lo (i + 1) else i
      fun hi i = if i > 0 andalso isW (String.sub (s, i - 1)) then hi (i - 1) else i
      val a = lo 0 val b = hi n
    in if a >= b then "" else String.substring (s, a, b - a) end

  fun hasCtl (s : string) : bool =
    CharVector.exists (fn c =>
      let val o0 = Char.ord c
      in o0 < 32 orelse o0 = 127 end) s

  fun isValidCookieValue (s : string) : bool =
    not (hasCtl s) andalso not (CharVector.exists (fn c => c = #";") s)

  fun isValidCookieDomain (d : string) : bool =
    String.size d > 0
    andalso not (hasCtl d)
    andalso not (String.isPrefix "." d)
    andalso not (String.isSubstring ".." d)
    andalso not (CharVector.exists (fn c =>
      c = #" " orelse c = #"\t" orelse c = #";" orelse c = #"," orelse c = #"/" orelse c = #"\\") d)

  fun isValidCookiePath (p : string) : bool =
    String.isPrefix "/" p
    andalso not (hasCtl p)
    andalso not (CharVector.exists (fn c => c = #";") p)

  fun parseStrictMaxAge (s : string) : int option =
    let
      val n = String.size s
      val maxClamp = IntInf.fromInt 1000000000
    in
      if n = 0 then NONE
      else if String.sub (s, 0) = #"-" then
        let val rest = String.extract (s, 1, NONE)
        in
          if String.size rest = 0 orelse not (CharVector.all Char.isDigit rest) then NONE
          else
            case IntInf.fromString rest of
              NONE => NONE
            | SOME v =>
                let val clamped = IntInf.toInt (IntInf.min (v, maxClamp))
                in SOME (~clamped) end
        end
      else if CharVector.all Char.isDigit s then
        case IntInf.fromString s of
          NONE => NONE
        | SOME v => SOME (IntInf.toInt (IntInf.min (v, maxClamp)))
      else NONE
    end

  fun splitEq (s : string) : (string * string) option =
    let
      val n = String.size s
      fun find i = if i >= n then NONE else if String.sub (s, i) = #"=" then SOME i else find (i + 1)
    in
      case find 0 of
        NONE => NONE
      | SOME pos => SOME (trim (String.substring (s, 0, pos)), trim (String.extract (s, pos + 1, NONE)))
    end

  fun parseSetCookie (hdr : string) : cookie option =
    if String.size hdr > maxCookieBytes orelse hasCtl hdr then NONE
    else
      case String.fields (fn c => c = #";") hdr of
        [] => NONE
      | nvRaw :: attrs =>
          (case splitEq nvRaw of
             NONE => NONE
           | SOME (name, value) =>
               if not (HttpTypes.isValidFieldName name) orelse not (isValidCookieValue value) then NONE
               else
                 let
                   val dom = ref (NONE : string option)
                   val path = ref (NONE : string option)
                   val exp = ref (NONE : DateTime.instant option)
                   val maxAge = ref (NONE : int option)
                   val sec = ref false
                   val httpOnly = ref false
                   val ss = ref (NONE : same_site option)
                   val () = List.app (fn aRaw =>
                     let val a = trim aRaw
                     in
                       case splitEq a of
                         NONE =>
                           let val la = toLower a
                           in
                             if la = "secure" then sec := true
                             else if la = "httponly" then httpOnly := true
                             else ()
                           end
                       | SOME (k, v) =>
                           let val lk = toLower k
                           in
                             if lk = "domain" then
                               let
                                 val d0 = toLower v
                                 val d1 = if String.isPrefix "." d0 then String.extract (d0, 1, NONE) else d0
                               in if d1 <> "" then dom := SOME d1 else () end
                             else if lk = "path" then
                               if isValidCookiePath v then path := SOME v else ()
                             else if lk = "expires" then
                               (case CalendarFormat.fromHttpDate v of SOME inst => exp := SOME inst | NONE => ())
                             else if lk = "max-age" then
                               (case parseStrictMaxAge v of SOME n => maxAge := SOME n | NONE => ())
                             else if lk = "samesite" then
                               (case toLower v of
                                  "strict" => ss := SOME Strict
                                | "lax" => ss := SOME Lax
                                | "none" => ss := SOME NoneSite
                                | _ => ())
                             else ()
                           end
                     end) attrs
                 in
                   SOME {
                     name = name, value = value, domain = !dom,
                     hostOnly = not (isSome (!dom)), path = !path,
                     expires = !exp, maxAge = !maxAge, secure = !sec,
                     httpOnly = !httpOnly, sameSite = !ss
                   }
                 end)

  fun formatSetCookie (c : cookie) : string =
    let
      val () =
        if not (HttpTypes.isValidFieldName (#name c)) then
          HttpError.fail (HttpError.InvalidHeader, "HTTP-COOKIE-NAME", "invalid cookie name: " ^ #name c)
        else if not (isValidCookieValue (#value c)) then
          HttpError.fail (HttpError.InvalidHeader, "HTTP-COOKIE-VAL", "invalid cookie value")
        else ()
      val () =
        case #domain c of
          SOME d =>
            if not (isValidCookieDomain d) then
              HttpError.fail (HttpError.InvalidHeader, "HTTP-COOKIE-DOM", "invalid cookie Domain attribute: " ^ d)
            else ()
        | NONE => ()
      val () =
        case #path c of
          SOME p =>
            if not (isValidCookiePath p) then
              HttpError.fail (HttpError.InvalidHeader, "HTTP-COOKIE-PATH", "invalid cookie Path attribute: " ^ p)
            else ()
        | NONE => ()
      val parts = ref [#name c ^ "=" ^ #value c]
      fun add s = parts := s :: !parts
      val () = case #domain c of SOME d => add ("Domain=" ^ d) | NONE => ()
      val () = case #path c of SOME p => add ("Path=" ^ p) | NONE => ()
      val () = case #expires c of SOME e => add ("Expires=" ^ CalendarFormat.toHttpDate e) | NONE => ()
      val () = case #maxAge c of SOME m => add ("Max-Age=" ^ Int.toString m) | NONE => ()
      val () = if #secure c then add "Secure" else ()
      val () = if #httpOnly c then add "HttpOnly" else ()
      val () =
        case #sameSite c of
          SOME Strict => add "SameSite=Strict"
        | SOME Lax => add "SameSite=Lax"
        | SOME NoneSite => add "SameSite=None"
        | NONE => ()
    in String.concatWith "; " (List.rev (!parts)) end

  fun parseCookieHeader (hdr : string) : (string * string) list =
    if hasCtl hdr then []
    else
      List.mapPartial (fn part =>
        case splitEq part of
          SOME (k, v) =>
            if HttpTypes.isValidFieldName k andalso isValidCookieValue v then SOME (k, v)
            else NONE
        | NONE => NONE) (String.fields (fn c => c = #";") hdr)

  fun formatCookieHeader (pairs : (string * string) list) : string =
    let
      val () = List.app (fn (k, v) =>
        if not (HttpTypes.isValidFieldName k) then
          HttpError.fail (HttpError.InvalidHeader, "HTTP-COOKIE-NAME", "invalid cookie name: " ^ k)
        else if not (isValidCookieValue v) then
          HttpError.fail (HttpError.InvalidHeader, "HTTP-COOKIE-VAL", "invalid cookie value")
        else ()) pairs
    in String.concatWith "; " (List.map (fn (k, v) => k ^ "=" ^ v) pairs) end

  fun newJar () : jar = ref []

  (* RFC 6265 section 5.1.3 domain matching, rejecting IP literals and TLD/public supercookies *)
  fun isPublicSuffix (dom : string) : bool =
    let
      val ld0 = toLower dom
      fun stripTrailingDots n =
        if n > 0 andalso String.sub (ld0, n - 1) = #"." then stripTrailingDots (n - 1)
        else n
      val n1 = stripTrailingDots (String.size ld0)
      val i0 = if n1 > 0 andalso String.sub (ld0, 0) = #"." then 1 else 0
      val ld = if n1 <= i0 then "" else String.substring (ld0, i0, n1 - i0)
      val twoLabelPublic = [
        "co.uk", "org.uk", "ac.uk", "gov.uk", "me.uk", "net.uk",
        "com.au", "net.au", "org.au", "edu.au", "gov.au",
        "co.jp", "ne.jp", "or.jp", "ac.jp", "go.jp",
        "com.cn", "net.cn", "org.cn", "gov.cn", "edu.cn",
        "com.br", "net.br", "org.br", "co.in", "net.in", "org.in",
        "co.nz", "org.nz", "co.za", "co.kr", "com.mx", "com.tw", "com.hk", "com.sg"
      ]
    in
      ld = ""
      orelse not (CharVector.exists (fn c => c = #".") ld)
      orelse List.exists (fn p => p = ld) twoLabelPublic
    end

  fun domainMatches (host : string, dom : string, hostOnly : bool) : bool =
    let val lh = toLower host val ld = toLower dom
    in
      if hostOnly then lh = ld
      else if not (isValidCookieDomain ld) then false
      else if isSome (IpAddr.fromString lh) orelse isSome (IpAddr.fromString ld) then false
      else if isPublicSuffix ld then false
      else lh = ld orelse String.isSuffix ("." ^ ld) lh
    end

  (* RFC 6265 section 5.1.4 default path & path matching *)
  fun defaultPath (reqPath : string) : string =
    if not (String.isPrefix "/" reqPath) then "/"
    else
      let
        val n = String.size reqPath
        fun lastSlash i = if i <= 0 then 0 else if String.sub (reqPath, i) = #"/" then i else lastSlash (i - 1)
        val idx = lastSlash (n - 1)
      in if idx <= 0 then "/" else String.substring (reqPath, 0, idx) end

  fun pathMatches (reqPath : string, cookiePath : string) : bool =
    reqPath = cookiePath
    orelse (String.isPrefix cookiePath reqPath
            andalso (String.isSuffix "/" cookiePath
                     orelse (String.size reqPath > String.size cookiePath
                             andalso String.sub (reqPath, String.size cookiePath) = #"/")))

  fun isExpired (expiry : DateTime.instant option, now : DateTime.instant) : bool =
    case expiry of
      NONE => false
    | SOME e => DateTime.compareInstant (e, now) <> GREATER

  fun clearExpired (j : jar, now : DateTime.instant) : unit =
    j := List.filter (fn st => not (isExpired (#expiry st, now))) (!j)

  fun hostFromUri (u : Uri.t) : string option =
    case Uri.authority u of
      NONE => NONE
    | SOME {host = Uri.RegName h, ...} => if h = "" then NONE else SOME (toLower h)
    | SOME {host = Uri.IPv4 h, ...} => SOME h
    | SOME {host = Uri.IPv6 h, ...} => SOME (toLower h)
    | SOME {host = Uri.IPvFuture h, ...} => SOME (toLower h)

  fun dropLast (xs : 'a list) : 'a list =
    case List.rev xs of
      [] => []
    | _ :: rest => List.rev rest

  fun store (j : jar, {requestUrl, now, setCookieHeaders}) : unit =
    case (SOME (Uri.parse (Uri.Rfc3986, requestUrl)) handle _ => NONE) of
      NONE => ()
    | SOME u =>
        (case (hostFromUri u handle _ => NONE) of
           NONE => ()
         | SOME reqHostL =>
             let
               val comp = Uri.components u
               val isSecureOrigin =
                 case #scheme comp of
                   SOME s => let val ls = toLower s in ls = "https" orelse ls = "wss" end
                 | NONE => false
               val reqPath = let val p = #path comp in if p = "" then "/" else p end
             in
               List.app (fn hdr =>
                 case parseSetCookie hdr of
                   NONE => ()
                 | SOME ck =>
                     let
                       val (effDom, hostOnly, domAllowed) =
                         case #domain ck of
                           NONE => (reqHostL, true, true)
                         | SOME d => (d, false, domainMatches (reqHostL, d, false))
                       val effPath = Option.getOpt (#path ck, defaultPath reqPath)
                       val lname = toLower (#name ck)
                       (* RFC 6265bis: __Secure- and __Host- prefixes, Secure-from-HTTP, SameSite=None+Secure *)
                       val secureAttrOk = (not (#secure ck)) orelse isSecureOrigin
                       val sameSiteOk = (#sameSite ck <> SOME NoneSite) orelse #secure ck
                       val securePrefixOk =
                         (not (String.isPrefix "__secure-" lname))
                         orelse (isSecureOrigin andalso #secure ck)
                       val hostPrefixOk =
                         (not (String.isPrefix "__host-" lname))
                         orelse (isSecureOrigin andalso #secure ck andalso not (isSome (#domain ck)) andalso #path ck = SOME "/")
                       (* RFC 6265bis "Leave Secure Cookies Alone": non-secure origin cannot overwrite/shadow Secure cookie *)
                       val blocksExistingSecure =
                         (not isSecureOrigin)
                         andalso List.exists (fn st =>
                           not (isExpired (#expiry st, now))
                           andalso #secure (#cookie st)
                           andalso #name (#cookie st) = #name ck
                           andalso (domainMatches (reqHostL, #domain st, #hostOnly st)
                                    orelse domainMatches (#domain st, effDom, hostOnly))
                           andalso (pathMatches (effPath, #path st) orelse pathMatches (#path st, effPath))) (!j)
                       val allowed =
                         domAllowed andalso secureAttrOk andalso sameSiteOk
                         andalso securePrefixOk andalso hostPrefixOk
                         andalso not blocksExistingSecure
                       val expiry =
                         case #maxAge ck of
                           SOME sec =>
                             SOME (DateTime.instantAdd (now, DateTime.durationFromSeconds (IntInf.fromInt sec)))
                         | NONE => #expires ck
                     in
                       if not allowed then ()
                       else
                         let
                           val without = List.filter (fn st =>
                             not (#name (#cookie st) = #name ck andalso #domain st = effDom andalso #path st = effPath)) (!j)
                         in
                           if isExpired (expiry, now) then j := without
                           else
                             let
                               val live =
                                 if length without >= maxJarCookies then
                                   let val pruned = List.filter (fn st => not (isExpired (#expiry st, now))) without
                                   in if length pruned >= maxJarCookies then dropLast pruned else pruned end
                                 else without
                             in
                               j := {
                                 cookie = ck, domain = effDom, hostOnly = hostOnly,
                                 path = effPath, expiry = expiry
                               } :: live
                             end
                         end
                     end) setCookieHeaders
             end)

  fun cookiesForUrl (j : jar, {url, now}) : (string * string) list =
    case (SOME (Uri.parse (Uri.Rfc3986, url)) handle _ => NONE) of
      NONE => []
    | SOME u =>
        (case (hostFromUri u handle _ => NONE) of
           NONE => []
         | SOME host =>
             let
               val comp = Uri.components u
               val isSecure =
                 case #scheme comp of
                   SOME s => let val ls = toLower s in ls = "https" orelse ls = "wss" end
                 | NONE => false
               val reqPath = let val p = #path comp in if p = "" then "/" else p end
               val matched = List.filter (fn st =>
                 not (isExpired (#expiry st, now))
                 andalso (not (#secure (#cookie st)) orelse isSecure)
                 andalso domainMatches (host, #domain st, #hostOnly st)
                 andalso pathMatches (reqPath, #path st)) (List.rev (!j))
               (* RFC 6265 section 5.4: longer cookie paths come first *)
               fun insertByPathLen (x : stored, []) = [x]
                 | insertByPathLen (x : stored, y :: ys) =
                     if String.size (#path x) > String.size (#path y) then x :: y :: ys
                     else y :: insertByPathLen (x, ys)
               val sorted = List.foldl insertByPathLen [] matched
             in List.map (fn st => (#name (#cookie st), #value (#cookie st))) sorted end)

  fun allCookies (j : jar) : cookie list = List.map #cookie (!j)
end
