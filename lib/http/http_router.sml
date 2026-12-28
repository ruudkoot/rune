(* HttpRouter: Path-parameter and wildcard HTTP router, composable middleware
   chain, and jail-checked static file server (docs/plans/lib/http.md, M9).

   Implements: HTTP_ROUTER *)
structure HttpRouter :> HTTP_ROUTER =
struct
  type route_ctx = {
    req : HttpTypes.request,
    params : (string * string) list
  }

  type route_handler = route_ctx -> HttpTypes.response
  type middleware = HttpServer.handler -> HttpServer.handler

  datatype seg = Lit of string | Param of string | Wild of string

  type entry = {
    method : HttpTypes.method,
    pattern : string,
    segs : seg list,
    handler : route_handler
  }

  type router = {
    routes : entry list,
    middlewares : middleware list
  }

  val empty : router = {routes = [], middlewares = []}

  fun splitPath (path : string) : string list =
    let
      val n = String.size path
      fun findQ i = if i >= n then n else if String.sub (path, i) = #"?" then i else findQ (i + 1)
      val clean = String.substring (path, 0, findQ 0)
    in List.filter (fn s => s <> "") (String.fields (fn c => c = #"/") clean) end

  fun parsePattern (pat : string) : seg list =
    List.map (fn s =>
      if String.size s > 1 andalso String.sub (s, 0) = #":" then Param (String.extract (s, 1, NONE))
      else if String.size s > 1 andalso String.sub (s, 0) = #"*" then Wild (String.extract (s, 1, NONE))
      else Lit s) (splitPath pat)

  fun matchSegs (patSegs : seg list, reqSegs : string list) : (string * string) list option =
    let
      fun lp ([], [], acc) = SOME (List.rev acc)
        | lp ([Wild nm], rest, acc) = SOME (List.rev ((nm, String.concatWith "/" rest) :: acc))
        | lp (Lit s :: ps, r :: rs, acc) = if s = r then lp (ps, rs, acc) else NONE
        | lp (Param nm :: ps, r :: rs, acc) = lp (ps, rs, (nm, r) :: acc)
        | lp _ = NONE
    in lp (patSegs, reqSegs, []) end

  fun route (method, pattern, handler) ({routes, middlewares} : router) : router = {
    routes = routes @ [{method = method, pattern = pattern, segs = parsePattern pattern, handler = handler}],
    middlewares = middlewares
  }

  fun get (p, h) = route (HttpTypes.Get, p, h)
  fun post (p, h) = route (HttpTypes.Post, p, h)
  fun put (p, h) = route (HttpTypes.Put, p, h)
  fun delete (p, h) = route (HttpTypes.Delete, p, h)
  fun patch (p, h) = route (HttpTypes.Patch, p, h)
  fun head (p, h) = route (HttpTypes.Head, p, h)
  fun options (p, h) = route (HttpTypes.Options, p, h)

  fun joinPrefix (pref : string, pat : string) : string =
    let
      val p1 = if String.isSuffix "/" pref andalso String.size pref > 1 then String.substring (pref, 0, String.size pref - 1) else pref
      val p2 = if String.isPrefix "/" pat then pat else "/" ^ pat
    in if p1 = "/" then p2 else p1 ^ p2 end

  fun group (prefix, sub : router) ({routes, middlewares} : router) : router =
    let
      val subHandlerWrapped = List.foldr (fn (mw, h) => mw h)
      val prefixed = List.map (fn e =>
        let
          val fullPat = joinPrefix (prefix, #pattern e)
          val wrappedH =
            if null (#middlewares sub) then #handler e
            else fn ctx =>
              subHandlerWrapped (fn req => #handler e {req = req, params = #params ctx}) (#middlewares sub) (#req ctx)
        in {method = #method e, pattern = fullPat, segs = parsePattern fullPat, handler = wrappedH} end) (#routes sub)
    in {routes = routes @ prefixed, middlewares = middlewares} end

  fun use mw ({routes, middlewares} : router) : router =
    {routes = routes, middlewares = middlewares @ [mw]}

  fun toHandler ({routes, middlewares} : router) : HttpServer.handler =
    let
      fun baseHandler (req : HttpTypes.request) : HttpTypes.response =
        let
          val reqSegs = splitPath (#target req)
          val allowed = ref ([] : string list)
          val headFallback = ref (NONE : (route_handler * (string * string) list) option)
          fun search [] =
                (case !headFallback of
                   SOME (h, params) => h {req = req, params = params}
                 | NONE =>
                     if null (!allowed) then HttpTypes.textResponse (HttpTypes.statusNotFound, "Not Found")
                     else
                       let
                         val h = HttpTypes.headersFromList [("Allow", String.concatWith ", " (List.rev (!allowed)))]
                       in HttpTypes.makeResponse {status = HttpTypes.statusMethodNotAllowed, headers = h, body = HttpTypes.textBody "Method Not Allowed"} end)
            | search (e :: rest) =
                case matchSegs (#segs e, reqSegs) of
                  NONE => search rest
                | SOME params =>
                    if #method e = #method req then
                      #handler e {req = req, params = params}
                    else
                      (if #method req = HttpTypes.Head andalso #method e = HttpTypes.Get andalso not (isSome (!headFallback)) then
                         headFallback := SOME (#handler e, params)
                       else ();
                       let val ms = HttpTypes.methodToString (#method e)
                       in if List.exists (fn x => x = ms) (!allowed) then () else allowed := ms :: !allowed end;
                       search rest)
        in search routes end
    in List.foldr (fn (mw, h) => mw h) baseHandler middlewares end

  fun param ({params, ...} : route_ctx, name : string) : string option =
    Option.map #2 (List.find (fn (k, _) => k = name) params)

  fun queryParams (req : HttpTypes.request) : (string * string) list =
    let
      val t = #target req
      val n = String.size t
      fun findQ i = if i >= n then NONE else if String.sub (t, i) = #"?" then SOME i else findQ (i + 1)
    in
      case findQ 0 of
        NONE => []
      | SOME qp => HttpBody.parseQuery (String.extract (t, qp + 1, NONE))
    end

  (* ---- Built-In Middlewares ---- *)

  fun addVaryToken (h : HttpTypes.headers, tok : string) : HttpTypes.headers =
    let
      val targetL = Ascii.toLower tok
      val hasIt = List.exists (fn v =>
        List.exists (fn t => Ascii.toLower (Ascii.trim t) = targetL)
          (String.fields (fn c => c = #",") v))
        (HttpTypes.getAllHeaders (h, "vary"))
    in if hasIt then h else HttpTypes.addHeader (h, "Vary", tok) end

  fun cors {allowOrigin, allowMethods, allowHeaders} next req =
    let
      fun addCors (h : HttpTypes.headers) =
        let
          val h1 = HttpTypes.setHeader (h, "Access-Control-Allow-Origin", allowOrigin)
          val h2 = if null allowMethods then h1 else HttpTypes.setHeader (h1, "Access-Control-Allow-Methods", String.concatWith ", " allowMethods)
          val h3 = if null allowHeaders then h2 else HttpTypes.setHeader (h2, "Access-Control-Allow-Headers", String.concatWith ", " allowHeaders)
        in if allowOrigin <> "*" then addVaryToken (h3, "Origin") else h3 end
    in
      if #method req = HttpTypes.Options andalso HttpTypes.hasHeader (#headers req, "origin") then
        HttpTypes.makeResponse {status = HttpTypes.statusNoContent, headers = addCors HttpTypes.emptyHeaders, body = HttpTypes.Empty}
      else
        let val resp = next req
        in {version = #version resp, status = #status resp, reason = #reason resp, headers = addCors (#headers resp), body = #body resp, trailers = #trailers resp} end
    end

  fun compress () next req =
    let
      val resp = next req
      val st = #status resp
      val noBodySt = (st >= 100 andalso st < 200) orelse st = 204 orelse st = 304
    in
      if #method req = HttpTypes.Head orelse noBodySt orelse HttpTypes.hasHeader (#headers resp, "content-encoding") then resp
      else
        case HttpTypes.getHeader (#headers req, "accept-encoding") of
          NONE => resp
        | SOME ae =>
            (case HttpBody.negotiateEncoding ae of
               HttpBody.Identity => resp
             | enc =>
                 let val raw = HttpTypes.readBodyBytes {maxBytes = #maxBodyBytes HttpLimits.defaults} (#body resp)
                 in
                   if Word8Vector.length raw < 64 then
                     {version = #version resp, status = #status resp, reason = #reason resp, headers = #headers resp, body = HttpTypes.Bytes raw, trailers = #trailers resp}
                   else
                     let
                       val comp = HttpBody.compressBytes (enc, raw)
                       val h1 = HttpTypes.setHeader (#headers resp, "Content-Encoding", HttpBody.encodingToString enc)
                       val h2 = HttpTypes.setHeader (h1, "Content-Length", Int.toString (Word8Vector.length comp))
                       val h3 = addVaryToken (h2, "Accept-Encoding")
                     in {version = #version resp, status = #status resp, reason = #reason resp, headers = h3, body = HttpTypes.Bytes comp, trailers = #trailers resp} end
                 end)
    end

  local
    exception BodyLimitHit
  in
    fun maxBodySize limit next req =
      case HttpTypes.bodyLength (#body req) of
        SOME n =>
          if IntInf.> (n, IntInf.fromInt limit) then
            (HttpTypes.closeBody (#body req);
             HttpTypes.textResponse (HttpTypes.statusPayloadTooLarge, "Payload Too Large"))
          else
            (case #body req of
               HttpTypes.Stream {length, read, close} =>
                 let
                   val seen = ref (IntInf.fromInt 0)
                   val limInf = IntInf.fromInt limit
                   fun cappedRead k =
                     let val v = read k
                         val nextSeen = IntInf.+ (!seen, IntInf.fromInt (Word8Vector.length v))
                     in
                       seen := nextSeen;
                       if IntInf.> (nextSeen, limInf) then (close () handle _ => (); raise BodyLimitHit)
                       else v
                     end
                   val wrappedReq : HttpTypes.request = {
                     version = #version req, method = #method req, scheme = #scheme req,
                     authority = #authority req, target = #target req, headers = #headers req,
                     body = HttpTypes.Stream {length = length, read = cappedRead, close = close},
                     trailers = #trailers req, remoteAddr = #remoteAddr req, tlsInfo = #tlsInfo req
                   }
                 in
                   next wrappedReq
                   handle BodyLimitHit =>
                     (close () handle _ => ();
                      HttpTypes.textResponse (HttpTypes.statusPayloadTooLarge, "Payload Too Large"))
                 end
             | _ => next req)
      | NONE =>
          (case #body req of
             HttpTypes.Stream {length, read, close} =>
               let
                 val seen = ref (IntInf.fromInt 0)
                 val limInf = IntInf.fromInt limit
                 fun cappedRead k =
                   let val v = read k
                       val nextSeen = IntInf.+ (!seen, IntInf.fromInt (Word8Vector.length v))
                   in
                     seen := nextSeen;
                     if IntInf.> (nextSeen, limInf) then (close () handle _ => (); raise BodyLimitHit)
                     else v
                   end
                 val wrappedReq : HttpTypes.request = {
                   version = #version req, method = #method req, scheme = #scheme req,
                   authority = #authority req, target = #target req, headers = #headers req,
                   body = HttpTypes.Stream {length = length, read = cappedRead, close = close},
                   trailers = #trailers req, remoteAddr = #remoteAddr req, tlsInfo = #tlsInfo req
                 }
               in
                 next wrappedReq
                 handle BodyLimitHit =>
                   (close () handle _ => ();
                    HttpTypes.textResponse (HttpTypes.statusPayloadTooLarge, "Payload Too Large"))
               end
           | _ => next req)
  end

  fun escapeQuotedRealm (s : string) : string =
    String.translate (fn c =>
      let val o0 = Char.ord c
      in
        if o0 < 32 orelse o0 = 127 then ""
        else if c = #"\\" then "\\\\"
        else if c = #"\"" then "\\\""
        else String.str c
      end) s

  fun basicAuth {realm, verify} next req =
    let
      val safeRealm = escapeQuotedRealm realm
      val ok =
        case HttpTypes.getHeader (#headers req, "authorization") of
          SOME auth => (case HttpBody.parseBasicAuth auth of SOME creds => verify creds | NONE => false)
        | NONE => false
    in
      if ok then next req
      else
        HttpTypes.makeResponse {
          status = HttpTypes.statusUnauthorized,
          headers = HttpTypes.headersFromList [("WWW-Authenticate", "Basic realm=\"" ^ safeRealm ^ "\"")],
          body = HttpTypes.textBody "Unauthorized"
        }
    end

  fun bearerAuth verify next req =
    let
      val ok =
        case HttpTypes.getHeader (#headers req, "authorization") of
          SOME auth => (case HttpBody.parseBearerAuth auth of SOME tok => verify tok | NONE => false)
        | NONE => false
    in
      if ok then next req
      else
        HttpTypes.makeResponse {
          status = HttpTypes.statusUnauthorized,
          headers = HttpTypes.headersFromList [("WWW-Authenticate", "Bearer")],
          body = HttpTypes.textBody "Unauthorized"
        }
    end

  fun securityHeaders () next req =
    let
      val resp = next req
      val h1 = HttpTypes.setHeader (#headers resp, "X-Content-Type-Options", "nosniff")
      val h2 = HttpTypes.setHeader (h1, "X-Frame-Options", "DENY")
      val h3 = HttpTypes.setHeader (h2, "Referrer-Policy", "no-referrer")
    in {version = #version resp, status = #status resp, reason = #reason resp, headers = h3, body = #body resp, trailers = #trailers resp} end

  fun accessLog logFn next req =
    let
      val resp = next req
      val () = logFn {method = HttpTypes.methodToString (#method req), target = #target req, status = #status resp}
    in resp end

  fun recover onExn next req =
    next req
    handle ex => (onExn ex; HttpTypes.textResponse (HttpTypes.statusInternalServerError, "Internal Server Error"))

  (* ---- Jail-Checked Static File Server ---- *)

  fun mimeForPath (p : string) : string =
    let val lp = Ascii.toLower p
    in
      if String.isSuffix ".html" lp orelse String.isSuffix ".htm" lp then "text/html; charset=utf-8"
      else if String.isSuffix ".css" lp then "text/css; charset=utf-8"
      else if String.isSuffix ".js" lp orelse String.isSuffix ".mjs" lp then "application/javascript; charset=utf-8"
      else if String.isSuffix ".json" lp then "application/json; charset=utf-8"
      else if String.isSuffix ".txt" lp then "text/plain; charset=utf-8"
      else if String.isSuffix ".svg" lp then "image/svg+xml"
      else if String.isSuffix ".png" lp then "image/png"
      else if String.isSuffix ".jpg" lp orelse String.isSuffix ".jpeg" lp then "image/jpeg"
      else if String.isSuffix ".gif" lp then "image/gif"
      else if String.isSuffix ".wasm" lp then "application/wasm"
      else if String.isSuffix ".pdf" lp then "application/pdf"
      else "application/octet-stream"
    end

  fun sanitizeRelPath (raw : string) : string list option =
    let
      (* Reject raw backslashes, NUL bytes, or encoded traversal before splitting *)
      val lower = Ascii.toLower raw
    in
      if CharVector.exists (fn c => c = #"\\" orelse Char.ord c = 0) raw
         orelse String.isSubstring "%00" lower
         orelse String.isSubstring "%2e" lower orelse String.isSubstring "%2f" lower orelse String.isSubstring "%5c" lower then
        NONE
      else
        let
          val segs = List.filter (fn s => s <> "") (String.fields (fn c => c = #"/") raw)
        in
          if List.exists (fn s => s = "." orelse s = ".." orelse CharVector.exists (fn c => c = #"\000" orelse c = #"\\") s) segs then
            NONE
          else SOME segs
        end
    end

  fun staticDir {root, indexFile} (ctx : route_ctx) : HttpTypes.response =
    let
      val rawRel =
        case #params ctx of
          (_, v) :: _ => v
        | [] =>
            let
              val t = #target (#req ctx)
              val n = String.size t
              fun findQ i = if i >= n then n else if String.sub (t, i) = #"?" then i else findQ (i + 1)
            in String.substring (t, 0, findQ 0) end
    in
      case sanitizeRelPath rawRel of
        NONE => HttpTypes.textResponse (HttpTypes.statusForbidden, "Forbidden")
      | SOME segs0 =>
          let
            val segs =
              if null segs0 then
                case indexFile of SOME idx => [idx] | NONE => []
              else segs0
            val fullPath =
              if null segs then root
              else
                let val base = if String.isSuffix "/" root then String.substring (root, 0, String.size root - 1) else root
                in base ^ "/" ^ String.concatWith "/" segs end
          in
            if null segs then HttpTypes.textResponse (HttpTypes.statusNotFound, "Not Found")
            else
              let
                val realRootOpt = SOME (OS.FileSys.fullPath root) handle OS.SysErr _ => NONE
                val realFileOpt = SOME (OS.FileSys.fullPath fullPath) handle OS.SysErr _ => NONE
                val inJail =
                  case (realRootOpt, realFileOpt) of
                    (SOME rr, SOME rf) =>
                      let val pfx = if rr = "/" then "/" else rr ^ "/"
                      in rf = rr orelse String.isPrefix pfx rf end
                  | (SOME _, NONE) => true
                  | (NONE, _) => false
              in
                if not inJail then HttpTypes.textResponse (HttpTypes.statusForbidden, "Forbidden")
                else
                  let
                    val exists =
                      case realFileOpt of
                        SOME rf => (OS.FileSys.access (rf, [OS.FileSys.A_READ]) andalso not (OS.FileSys.isDir rf) handle _ => false)
                      | NONE => false
                  in
                    if not exists then HttpTypes.textResponse (HttpTypes.statusNotFound, "Not Found")
                    else
                      let
                        val targetPath = Option.valOf realFileOpt
                        (* Stream file in 16 KiB chunks via ByteSource to compute size & ETag *)
                        val (totalInf, shaCtx) =
                          let
                            val src = ByteSource.fromFile targetPath
                            fun scan (off : IntInf.int, h) =
                              let val ch = ByteSource.readAt (src, off, 16384)
                              in
                                if Word8Vector.length ch = 0 then (off, h)
                                else scan (IntInf.+ (off, IntInf.fromInt (Word8Vector.length ch)), Sha256.update (h, ch))
                              end
                            val r = scan (IntInf.fromInt 0, Sha256.empty) handle ex => (ByteSource.close src; raise ex)
                            val () = ByteSource.close src
                          in r end
                        val hash = Sha256.finishHex shaCtx
                        val etag = "\"" ^ String.substring (hash, 0, 16) ^ "\""
                        val pre = HttpBody.checkPreconditions {
                          method = #method (#req ctx),
                          headers = #headers (#req ctx),
                          etag = SOME etag,
                          lastModified = NONE
                        }
                        val baseHdrs = HttpTypes.headersFromList [
                          ("Content-Type", mimeForPath targetPath),
                          ("ETag", etag),
                          ("Accept-Ranges", "bytes")
                        ]
                        fun openRangeStream (offset : IntInf.int, len : IntInf.int) : HttpTypes.body =
                          let
                            val src = ByteSource.fromFile targetPath
                            val pos = ref offset
                            val left = ref len
                            val closed = ref false
                            fun doClose () = if !closed then () else (closed := true; ByteSource.close src handle _ => ())
                            fun doRead reqN =
                              if !closed orelse IntInf.<= (!left, IntInf.fromInt 0) then (doClose (); Word8Vector.fromList [])
                              else
                                let
                                  val takeInf = if IntInf.< (IntInf.fromInt reqN, !left) then IntInf.fromInt reqN else !left
                                  val take = Int.max (1, IntInf.toInt takeInf)
                                  val v = ByteSource.readAt (src, !pos, take)
                                  val got = Word8Vector.length v
                                in
                                  if got = 0 then (doClose (); v)
                                  else (pos := IntInf.+ (!pos, IntInf.fromInt got);
                                        left := IntInf.- (!left, IntInf.fromInt got);
                                        if IntInf.<= (!left, IntInf.fromInt 0) then doClose () else ();
                                        v)
                                end
                          in
                            HttpTypes.Stream {length = SOME len, read = doRead, close = doClose}
                          end
                      in
                        case pre of
                          HttpBody.NotModified304 =>
                            HttpTypes.makeResponse {status = HttpTypes.statusNotModified, headers = baseHdrs, body = HttpTypes.Empty}
                        | HttpBody.PreconditionFailed412 =>
                            HttpTypes.textResponse (HttpTypes.statusPreconditionFailed, "Precondition Failed")
                        | HttpBody.Proceed =>
                            (case HttpTypes.getHeader (#headers (#req ctx), "range") of
                               NONE =>
                                 HttpTypes.makeResponse {
                                   status = HttpTypes.statusOk,
                                   headers = HttpTypes.addHeader (baseHdrs, "Content-Length", IntInf.toString totalInf),
                                   body = openRangeStream (IntInf.fromInt 0, totalInf)
                                 }
                             | SOME rHdr =>
                                 (case HttpBody.applyByteRange {rangeHeader = rHdr, totalLength = totalInf} of
                                    NONE =>
                                      HttpTypes.makeResponse {
                                        status = HttpTypes.statusRangeNotSatisfiable,
                                        headers = HttpTypes.addHeader (baseHdrs, "Content-Range", "bytes */" ^ IntInf.toString totalInf),
                                        body = HttpTypes.Empty
                                      }
                                  | SOME (loInf, hiInf) =>
                                      let
                                        val sliceLen = IntInf.+ (IntInf.- (hiInf, loInf), IntInf.fromInt 1)
                                        val cr = "bytes " ^ IntInf.toString loInf ^ "-" ^ IntInf.toString hiInf ^ "/" ^ IntInf.toString totalInf
                                        val h1 = HttpTypes.addHeader (baseHdrs, "Content-Range", cr)
                                        val h2 = HttpTypes.addHeader (h1, "Content-Length", IntInf.toString sliceLen)
                                      in
                                        HttpTypes.makeResponse {
                                          status = HttpTypes.statusPartialContent,
                                          headers = h2,
                                          body = openRangeStream (loInf, sliceLen)
                                        }
                                      end))
                      end
                  end
              end
          end
    end
end
