(* HttpCookie: RFC 6265bis Set-Cookie / Cookie codecs and Secure/Domain/Path/
   SameSite cookie jar (docs/plans/lib/http.md, M4).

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

  fun toLower (s : string) = String.map Char.toLower s

  fun trim (s : string) =
    let
      val n = String.size s
      fun isW c = c = #" " orelse c = #"\t"
      fun lo i = if i < n andalso isW (String.sub (s, i)) then lo (i + 1) else i
      fun hi i = if i > 0 andalso isW (String.sub (s, i - 1)) then hi (i - 1) else i
      val a = lo 0 val b = hi n
    in if a >= b then "" else String.substring (s, a, b - a) end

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
    case String.fields (fn c => c = #";") hdr of
      [] => NONE
    | nvRaw :: attrs =>
        (case splitEq nvRaw of
           NONE => NONE
         | SOME (name, value) =>
             if name = "" then NONE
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
                             if String.isPrefix "/" v then path := SOME v else ()
                           else if lk = "expires" then
                             (case CalendarFormat.fromHttpDate v of SOME inst => exp := SOME inst | NONE => ())
                           else if lk = "max-age" then
                             (case Int.fromString v of SOME n => maxAge := SOME n | NONE => ())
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
    List.mapPartial (fn part =>
      case splitEq part of
        SOME (k, v) => if k = "" then NONE else SOME (k, v)
      | NONE => NONE) (String.fields (fn c => c = #";") hdr)

  fun formatCookieHeader (pairs : (string * string) list) : string =
    String.concatWith "; " (List.map (fn (k, v) => k ^ "=" ^ v) pairs)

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

  fun store (j : jar, {requestUrl, now, setCookieHeaders}) : unit =
    case (SOME (Uri.parse (Uri.Rfc3986, requestUrl)) handle _ => NONE) of
      NONE => ()
    | SOME u =>
        (case (hostFromUri u handle _ => NONE) of
           NONE => ()
         | SOME reqHostL =>
             let
               val comp = Uri.components u
               val reqPath = let val p = #path comp in if p = "" then "/" else p end
             in
               List.app (fn hdr =>
                 case parseSetCookie hdr of
                   NONE => ()
                 | SOME ck =>
                     let
                       val (effDom, hostOnly, allowed) =
                         case #domain ck of
                           NONE => (reqHostL, true, true)
                         | SOME d => (d, false, domainMatches (reqHostL, d, false))
                       val effPath = Option.getOpt (#path ck, defaultPath reqPath)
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
                             j := {
                               cookie = ck, domain = effDom, hostOnly = hostOnly,
                               path = effPath, expiry = expiry
                             } :: without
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
                 andalso pathMatches (reqPath, #path st)) (!j)
             in List.map (fn st => (#name (#cookie st), #value (#cookie st))) (List.rev matched) end)

  fun allCookies (j : jar) : cookie list = List.map #cookie (!j)
end
