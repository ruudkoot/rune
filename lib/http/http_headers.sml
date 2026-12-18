(* Internal shared HTTP/2 and HTTP/3 header block validation, pseudo-header
   rules, hop-by-hop filtering, and HPACK/QPACK sensitive-field tagging. *)
structure HttpHeaders =
struct
  val isAllLower : string -> bool =
    CharVector.all (fn c => not (c >= #"A" andalso c <= #"Z"))

  fun isForbiddenHopByHop (k : string, v : string) : bool =
    k = "connection" orelse k = "keep-alive" orelse k = "proxy-connection"
    orelse k = "transfer-encoding" orelse k = "upgrade"
    orelse (k = "te" andalso String.map Char.toLower v <> "trailers")

  fun isSensitiveName (k : string) : bool =
    k = "authorization"
    orelse k = "proxy-authorization"
    orelse k = "cookie"
    orelse k = "set-cookie"

  fun toLowerFields {forbid : string * string -> bool} (hdrs : HttpTypes.headers) : HttpHpack.header_field list =
    List.mapPartial (fn (k, v) =>
      let val lk = String.map Char.toLower k
      in
        if lk = "host" orelse forbid (lk, v) then NONE
        else SOME {name = lk, value = v, sensitive = isSensitiveName lk}
      end) (HttpTypes.headersToList hdrs)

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
      val () = List.app (fn (k, v) =>
        let
          val () =
            if String.size k = 0 orelse not (isAllLower k) then
              onError ("HDR-UPPER", "uppercase or empty header name: " ^ k)
            else if not (HttpTypes.isValidFieldValue v) then
              onError ("HDR-VAL", "invalid header value for " ^ k)
            else ()
        in
          if String.sub (k, 0) = #":" then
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
             else regRev := (k, v) :: !regRev)
        end) pairs
      val hdrs = HttpTypes.headersFromList (List.rev (!regRev))
      val contentLen =
        if isTrailer then NONE
        else
          case HttpTypes.getAllHeaders (hdrs, "content-length") of
            [] => NONE
          | cl :: rest =>
              if not (List.all (fn x => x = cl) rest) then
                (onError ("HDR-DUP-CL", "conflicting Content-Length header"); NONE)
              else
                case IntInf.fromString cl of
                  SOME n =>
                    if IntInf.< (n, IntInf.fromInt 0) then
                      (onError ("HDR-NEG-CL", "negative Content-Length header"); NONE)
                    else SOME n
                | NONE => (onError ("HDR-BAD-CL", "invalid Content-Length header"); NONE)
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
