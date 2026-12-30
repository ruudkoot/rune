(* Internal shared HTTP/2 and HTTP/3 header block validation, pseudo-header
   rules, hop-by-hop filtering, and HPACK/QPACK sensitive-field tagging. *)
structure HttpHeaders =
struct
  val isAllLower : string -> bool =
    CharVector.all (fn c => not (c >= #"A" andalso c <= #"Z"))

  fun isOws (c : char) : bool = c = #" " orelse c = #"\t"
  val trimOws = Ascii.trimWith isOws

  fun isValidH2FieldValue (v : string) : bool =
    HttpTypes.isValidFieldValue v
    andalso (let val n = String.size v
             in n = 0 orelse (not (isOws (String.sub (v, 0))) andalso not (isOws (String.sub (v, n - 1)))) end)

  fun isValidScheme (s : string) : bool =
    let val n = String.size s
    in
      n > 0
      andalso Ascii.isAlpha (String.sub (s, 0))
      andalso CharVector.all (fn c => Ascii.isAlphaNum c orelse c = #"+" orelse c = #"-" orelse c = #".") s
    end

  fun isValidAuthority (a : string) : bool =
    String.size a > 0
    andalso not (CharVector.exists (fn c =>
      Char.ord c <= 0x20 orelse Char.ord c >= 0x7F
      orelse c = #"@" orelse c = #"/" orelse c = #"\\" orelse c = #"?" orelse c = #"#") a)
    andalso isSome (HostPort.fromString a)

  fun isValidRequestPath (scheme : string, methodStr : string, path : string) : bool =
    let val ls = Ascii.toLower scheme
    in
      String.size path > 0
      andalso not (CharVector.exists (fn c => Char.ord c <= 0x20 orelse Char.ord c >= 0x7F) path)
      andalso (if ls = "http" orelse ls = "https" then
                 String.sub (path, 0) = #"/" orelse (methodStr = "OPTIONS" andalso path = "*")
               else true)
    end

  fun parseStrictStatus (s : string) : int option =
    if String.size s = 3 andalso CharVector.all Char.isDigit s then
      case IntInf.fromString s of
        SOME n =>
          let val v = IntInf.toInt n
          in if v >= 100 andalso v <= 599 then SOME v else NONE end
      | NONE => NONE
    else NONE

  fun isForbiddenHopByHop (k : string, v : string) : bool =
    k = "connection" orelse k = "keep-alive" orelse k = "proxy-connection"
    orelse k = "transfer-encoding" orelse k = "upgrade"
    orelse (k = "te" andalso Ascii.toLower v <> "trailers")

  fun isSensitiveName (k : string) : bool =
    k = "authorization"
    orelse k = "proxy-authorization"
    orelse k = "cookie"
    orelse k = "set-cookie"

  fun toLowerFields {forbid : string * string -> bool} (hdrs : HttpTypes.headers) : HttpHpack.header_field list =
    let
      val connNames =
        List.concat (List.map (fn v =>
          List.mapPartial (fn tok =>
            let val t = Ascii.toLower (trimOws tok)
            in if t = "" then NONE else SOME t end)
            (String.fields (fn c => c = #",") v))
          (HttpTypes.getAllHeaders (hdrs, "connection")))
      fun isConnNamed lk = List.exists (fn c => c = lk) connNames
    in
      List.mapPartial (fn (k, v) =>
        let
          val lk = Ascii.toLower k
          val tv = trimOws v
        in
          if lk = "host" orelse forbid (lk, tv) orelse isConnNamed lk then NONE
          else SOME {name = lk, value = tv, sensitive = isSensitiveName lk}
        end) (HttpTypes.headersToList hdrs)
    end

  type decoded_block = {
    methodOpt : string option,
    schemeOpt : string option,
    authOpt : string option,
    pathOpt : string option,
    protoOpt : string option,
    statusOpt : string option,
    headers : HttpTypes.headers,
    contentLen : IntInf.int option
  }

  fun decodeBlock {
    isClient : bool,
    isTrailer : bool,
    pairs : (string * string) list,
    allowProtocol : bool,
    onError : string * string -> unit
  } : decoded_block =
    let
      val pseudoDone = ref isTrailer
      val methodOpt = ref (NONE : string option)
      val schemeOpt = ref (NONE : string option)
      val authOpt = ref (NONE : string option)
      val pathOpt = ref (NONE : string option)
      val protoOpt = ref (NONE : string option)
      val statusOpt = ref (NONE : string option)
      val regRev = ref ([] : (string * string) list)
      val cookiesRev = ref ([] : string list)
      val () = List.app (fn (k, v) =>
        if String.size k = 0 orelse not (isAllLower k) then
          onError ("HDR-UPPER", "uppercase or empty header name: " ^ k)
        else if not (isValidH2FieldValue v) then
          onError ("HDR-VAL", "invalid header value or leading/trailing OWS for " ^ k)
        else if String.sub (k, 0) = #":" then
          if !pseudoDone then
            onError ("HDR-PSEUDO-ORDER", "pseudo-header after regular header or in trailers")
          else if k = ":method" andalso not isClient then
            (if isSome (!methodOpt) then onError ("HDR-DUP-PSEUDO", "duplicate :method") else methodOpt := SOME v)
          else if k = ":scheme" andalso not isClient then
            (if isSome (!schemeOpt) then onError ("HDR-DUP-PSEUDO", "duplicate :scheme") else schemeOpt := SOME v)
          else if k = ":authority" andalso not isClient then
            (if isSome (!authOpt) then onError ("HDR-DUP-PSEUDO", "duplicate :authority") else authOpt := SOME v)
          else if k = ":path" andalso not isClient then
            (if isSome (!pathOpt) then onError ("HDR-DUP-PSEUDO", "duplicate :path") else pathOpt := SOME v)
          else if allowProtocol andalso k = ":protocol" andalso not isClient then
            (if isSome (!protoOpt) then onError ("HDR-DUP-PSEUDO", "duplicate :protocol") else protoOpt := SOME v)
          else if k = ":status" andalso isClient then
            (if isSome (!statusOpt) then onError ("HDR-DUP-PSEUDO", "duplicate :status") else statusOpt := SOME v)
          else
            onError ("HDR-UNKNOWN-PSEUDO", "invalid pseudo-header: " ^ k)
        else
          (pseudoDone := true;
           if not (HttpTypes.isValidFieldName k) orelse isForbiddenHopByHop (k, v) then
             onError ("HDR-FORBIDDEN", "forbidden hop-by-hop or invalid header: " ^ k)
           else if k = "cookie" then
             cookiesRev := v :: !cookiesRev
           else
             regRev := (k, v) :: !regRev)) pairs
      val regList0 = List.rev (!regRev)
      val regList =
        if null (!cookiesRev) then regList0
        else regList0 @ [("cookie", String.concatWith "; " (List.rev (!cookiesRev)))]
      val hdrs = HttpTypes.headersFromList regList
      (* Validate Host header uniqueness and consistency with :authority (RFC 9113 s.8.3.1) *)
      val () =
        if isTrailer then
          if HttpTypes.hasHeader (hdrs, "host") orelse HttpTypes.hasHeader (hdrs, "content-length") then
            onError ("HDR-TRAILER-FORBIDDEN", "forbidden Host or Content-Length in trailers")
          else ()
        else
          let
            val hosts = HttpTypes.getAllHeaders (hdrs, "host")
          in
            (case !authOpt of
               SOME a =>
                 if not (isValidAuthority a) then
                   onError ("HDR-BAD-AUTH", "invalid :authority pseudo-header: " ^ a)
                 else ()
             | NONE => ());
            case hosts of
              [] => ()
            | [h] =>
                if not (isValidAuthority h) then
                  onError ("HDR-BAD-HOST", "invalid Host header: " ^ h)
                else
                  (case !authOpt of
                     SOME a =>
                       if Ascii.toLower a <> Ascii.toLower h then
                         onError ("HDR-AUTH-HOST", ":authority and Host header disagree")
                       else ()
                   | NONE => ())
            | _ => onError ("HDR-DUP-HOST", "multiple Host headers")
          end
      val contentLen =
        if isTrailer then NONE
        else
          let
            fun parseCl s =
              let val n = String.size s
              in
                if n = 0 orelse n > 20 orelse not (CharVector.all Char.isDigit s) then
                  (onError ("HDR-BAD-CL", "invalid Content-Length header"); IntInf.fromInt 0)
                else
                  case IntInf.fromString s of
                    SOME v => v
                  | NONE => (onError ("HDR-BAD-CL", "invalid Content-Length header"); IntInf.fromInt 0)
              end
          in
            case HttpTypes.getAllHeaders (hdrs, "content-length") of
              [] => NONE
            | cl :: rest =>
                let
                  val v0 = parseCl cl
                  val vs = List.map parseCl rest
                in
                  if not (List.all (fn x => x = v0) vs) then
                    (onError ("HDR-DUP-CL", "conflicting Content-Length header"); NONE)
                  else SOME v0
                end
          end
    in
      {
        methodOpt = !methodOpt,
        schemeOpt = !schemeOpt,
        authOpt = !authOpt,
        pathOpt = !pathOpt,
        protoOpt = !protoOpt,
        statusOpt = !statusOpt,
        headers = hdrs,
        contentLen = contentLen
      }
    end
end
