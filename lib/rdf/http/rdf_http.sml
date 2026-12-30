(* W3C SPARQL 1.1/1.2 Protocol, Graph Store HTTP Protocol, JSON-LD loader, and
   federated SERVICE executor over lib/http (docs/plans/lib/rdf.md, M11).

   Implements: RDF_HTTP *)
structure RdfHttp :> RDF_HTTP =
struct
  structure T = RdfTerm
  structure G = RdfGraph

  val defaultMaxRespBytes = #maxInputBytes RdfLimits.defaults
  val maxErrorSnippetBytes = 8192
  val statusNotAcceptable = 406

  fun headerCi (hs : HttpTypes.headers, key : string) : string option =
    HttpTypes.getHeader (hs, key)

  fun mkHeaders ps = HttpTypes.headersFromList ps

  fun hasCtlOrNul (s : string) : bool =
    CharVector.exists (fn c => let val b = Char.ord c in b < 32 orelse b = 127 end) s

  fun isSafeHttpUrl (uStr : string) : bool =
    if String.size uStr = 0 orelse hasCtlOrNul uStr then false
    else
      (let
         val u = Uri.parse (Uri.Rfc3987, uStr)
         val scheme = Option.map Ascii.toLower (#scheme (Uri.components u))
         val schemeOk = (scheme = SOME "http" orelse scheme = SOME "https")
       in
         schemeOk andalso
         (case Uri.authority u of
            SOME {userinfo = NONE, host = Uri.RegName h, ...} => String.size h > 0
          | SOME {userinfo = NONE, host = Uri.IPv4 h, ...} => String.size h > 0
          | SOME {userinfo = NONE, host = Uri.IPv6 h, ...} => String.size h > 0
          | _ => false)
       end) handle _ => false

  fun sendChecked (cli : HttpClient.client, errCode : string, url : string, mkReq : unit -> HttpTypes.request) : HttpTypes.response =
    if not (isSafeHttpUrl url) then
      RdfError.fail (RdfError.IriError, errCode, "invalid or disallowed HTTP(S) URL: " ^ url)
    else
      let
        val req =
          mkReq ()
          handle HttpError.Error e =>
            RdfError.fail (RdfError.IoError, errCode, HttpError.toString e)
      in
        HttpClient.sendWithRedirectCheck (cli, isSafeHttpUrl, req)
        handle HttpError.Error {kind = HttpError.LimitExceeded, message, ...} =>
                 RdfError.fail (RdfError.LimitExceeded, "RDF-HTTP-LIMIT", message)
             | HttpError.Error e =>
                 RdfError.fail (RdfError.IoError, errCode, HttpError.toString e)
      end

  fun readRespOk (maxB : int, errCode : string, errPrefix : string, resp : HttpTypes.response) : string =
    if #status resp < 200 orelse #status resp >= 300 then
      let
        val rawSnip =
          (HttpTypes.readBodyText {maxBytes = maxErrorSnippetBytes} (#body resp))
          handle _ => (HttpTypes.closeBody (#body resp); "")
        val snip =
          if String.size rawSnip > 512 then String.substring (rawSnip, 0, 512)
          else rawSnip
        val suffix = if String.size snip > 0 then ": " ^ snip else ""
      in
        RdfError.fail (RdfError.IoError, errCode, errPrefix ^ " HTTP " ^ Int.toString (#status resp) ^ suffix)
      end
    else
      HttpTypes.readBodyText {maxBytes = maxB} (#body resp)
      handle HttpError.Error {kind = HttpError.LimitExceeded, message, ...} =>
               RdfError.fail (RdfError.LimitExceeded, "RDF-HTTP-LIMIT", message)
           | HttpError.Error e =>
               RdfError.fail (RdfError.IoError, errCode, HttpError.toString e)

  fun queryRemote (cli, {endpoint, query, accept}) : RdfSparql.query_result =
    let
      val acc = Option.getOpt (accept, "application/sparql-results+json, text/turtle;q=0.9")
      val resp =
        sendChecked (cli, "RDF-HTTP-STATUS", endpoint, fn () =>
          HttpTypes.makeRequest {
            method = HttpTypes.Post,
            url = endpoint,
            headers = mkHeaders [("Content-Type", "application/sparql-query; charset=utf-8"), ("Accept", acc)],
            body = HttpTypes.textBody query
          })
      val body = readRespOk (defaultMaxRespBytes, "RDF-HTTP-STATUS", "SPARQL endpoint returned", resp)
      val ess =
        case headerCi (#headers resp, "content-type") of
          NONE => "application/sparql-results+json"
        | SOME ct =>
            (case MediaType.parse ct of
               SOME mt => MediaType.essence mt
             | NONE => RdfError.fail (RdfError.IoError, "RDF-HTTP-CT", "malformed Content-Type in SPARQL response: " ^ ct))
    in
      if ess = "application/sparql-results+json" orelse ess = "application/json" then
        RdfSparql.parseJsonResults body
      else if ess = "application/sparql-results+xml" then
        RdfSparql.parseXmlResults body
      else
        case RdfFormat.fromMimeType ess of
          SOME RdfFormat.Rdfa =>
            RdfError.fail (RdfError.IoError, "RDF-HTTP-CT", "unexpected HTML/RDFa Content-Type for SPARQL response: " ^ ess)
        | SOME fmt =>
            RdfSparql.GraphResult (RdfFormat.parseGraph {format = fmt, baseIri = SOME endpoint, profile = T.Rdf1_2, limits = RdfLimits.defaults} body)
        | NONE =>
            RdfError.fail (RdfError.IoError, "RDF-HTTP-CT", "unsupported Content-Type in SPARQL response: " ^ ess)
    end

  fun updateRemote (cli, {endpoint, update}) : unit =
    let
      val resp =
        sendChecked (cli, "RDF-HTTP-UPD", endpoint, fn () =>
          HttpTypes.makeRequest {
            method = HttpTypes.Post,
            url = endpoint,
            headers = mkHeaders [("Content-Type", "application/sparql-update; charset=utf-8")],
            body = HttpTypes.textBody update
          })
      val _ = readRespOk (65536, "RDF-HTTP-UPD", "SPARQL update returned", resp)
    in
      ()
    end

  fun gspUrl (endpoint : string, graphIri : string option) : string =
    if not (isSafeHttpUrl endpoint) then
      RdfError.fail (RdfError.IriError, "RDF-GSP-URL", "invalid or disallowed Graph Store endpoint URL: " ^ endpoint)
    else
      let
        val u =
          Uri.parse (Uri.Rfc3987, endpoint)
          handle _ => RdfError.fail (RdfError.IriError, "RDF-GSP-URL", "invalid Graph Store endpoint URL: " ^ endpoint)
        val comps = Uri.components u
        val () =
          if Option.isSome (#fragment comps) then
            RdfError.fail (RdfError.IriError, "RDF-GSP-URL", "Graph Store endpoint URL must not contain a fragment")
          else ()
        val sep = if Option.isSome (#query comps) then "&" else "?"
      in
        case graphIri of
          NONE => endpoint ^ sep ^ "default"
        | SOME g =>
            if T.isValidIri g then endpoint ^ sep ^ "graph=" ^ Uri.encodeForUri g
            else RdfError.fail (RdfError.IriError, "RDF-GSP-IRI", "invalid Graph Store graph IRI: " ^ g)
      end

  fun graphStoreGet (cli, {endpoint, graphIri, format}) : G.graph =
    let
      val url = gspUrl (endpoint, graphIri)
      val resp =
        sendChecked (cli, "RDF-GSP-GET", url, fn () =>
          HttpTypes.makeRequest {
            method = HttpTypes.Get,
            url = url,
            headers = mkHeaders [("Accept", RdfFormat.mimeType format)],
            body = HttpTypes.Empty
          })
      val body = readRespOk (defaultMaxRespBytes, "RDF-GSP-GET", "GSP GET failed with", resp)
      val parseFmt =
        case headerCi (#headers resp, "content-type") of
          NONE => format
        | SOME ct =>
            (case Option.mapPartial (RdfFormat.fromMimeType o MediaType.essence) (MediaType.parse ct) of
               SOME RdfFormat.Rdfa =>
                 if format = RdfFormat.Rdfa then RdfFormat.Rdfa
                 else RdfError.fail (RdfError.IoError, "RDF-GSP-CT", "unexpected HTML/RDFa Content-Type in GSP GET response: " ^ ct)
             | SOME f => f
             | NONE => RdfError.fail (RdfError.IoError, "RDF-GSP-CT", "unsupported Content-Type in GSP GET response: " ^ ct))
      val effBase = case graphIri of SOME _ => graphIri | NONE => SOME endpoint
    in
      RdfFormat.parseGraph {format = parseFmt, baseIri = effBase, profile = T.Rdf1_2, limits = RdfLimits.defaults} body
    end

  fun graphStorePut (cli, {endpoint, graphIri, format, graph}) : unit =
    let
      val url = gspUrl (endpoint, graphIri)
      val payload = RdfFormat.serializeDataset {format = format, baseIri = graphIri, prefixes = RdfVocab.standardPrefixes} (G.fromGraph graph)
      val resp =
        sendChecked (cli, "RDF-GSP-PUT", url, fn () =>
          HttpTypes.makeRequest {
            method = HttpTypes.Put,
            url = url,
            headers = mkHeaders [("Content-Type", RdfFormat.mimeType format ^ "; charset=utf-8")],
            body = HttpTypes.textBody payload
          })
      val _ = readRespOk (65536, "RDF-GSP-PUT", "GSP PUT failed with", resp)
    in
      ()
    end

  fun graphStorePost (cli, {endpoint, graphIri, format, graph}) : unit =
    let
      val url = gspUrl (endpoint, graphIri)
      val payload = RdfFormat.serializeDataset {format = format, baseIri = graphIri, prefixes = RdfVocab.standardPrefixes} (G.fromGraph graph)
      val resp =
        sendChecked (cli, "RDF-GSP-POST", url, fn () =>
          HttpTypes.makeRequest {
            method = HttpTypes.Post,
            url = url,
            headers = mkHeaders [("Content-Type", RdfFormat.mimeType format ^ "; charset=utf-8")],
            body = HttpTypes.textBody payload
          })
      val _ = readRespOk (65536, "RDF-GSP-POST", "GSP POST failed with", resp)
    in
      ()
    end

  fun graphStoreDelete (cli, {endpoint, graphIri}) : unit =
    let
      val url = gspUrl (endpoint, graphIri)
      val resp =
        sendChecked (cli, "RDF-GSP-DEL", url, fn () =>
          HttpTypes.makeRequest {
            method = HttpTypes.Delete,
            url = url,
            headers = HttpTypes.emptyHeaders,
            body = HttpTypes.Empty
          })
      val _ = readRespOk (65536, "RDF-GSP-DEL", "GSP DELETE failed with", resp)
    in
      ()
    end

  (* ---- Server Router (/sparql & /graph-store) ---- *)

  val offeredGraphTypes : MediaType.t list =
    List.mapPartial MediaType.parse [
      "text/turtle", "application/ld+json", "application/rdf+xml",
      "application/n-triples", "application/n-quads", "application/trig"
    ]

  val offeredTabularTypes : MediaType.t list =
    List.mapPartial MediaType.parse [
      "application/sparql-results+json", "application/sparql-results+xml",
      "text/tab-separated-values", "text/csv"
    ]

  fun fmtOfGraphMime (ess : string) : RdfFormat.format =
    if ess = "application/n-triples" then RdfFormat.NTriples
    else if ess = "application/n-quads" then RdfFormat.NQuads
    else if ess = "application/trig" then RdfFormat.TriG
    else if ess = "application/rdf+xml" then RdfFormat.RdfXml
    else if ess = "application/ld+json" then RdfFormat.JsonLd
    else RdfFormat.Turtle

  fun negotiateResult (acceptOpt : string option, res : RdfSparql.query_result) : (string * string) option =
    case res of
      RdfSparql.GraphResult gr =>
        let
          val chosenOpt =
            case acceptOpt of
              NONE => SOME RdfFormat.Turtle
            | SOME a =>
                if Ascii.trim a = "" then SOME RdfFormat.Turtle
                else
                  Option.map (fmtOfGraphMime o MediaType.essence)
                    (MediaType.negotiate {accept = a, offered = offeredGraphTypes})
        in
          Option.map (fn fmt =>
            (RdfFormat.mimeType fmt ^ "; charset=utf-8",
             RdfFormat.serializeDataset {format = fmt, baseIri = NONE, prefixes = RdfVocab.standardPrefixes} (G.fromGraph gr)))
            chosenOpt
        end
    | _ =>
        let
          val chosenOpt =
            case acceptOpt of
              NONE => SOME "application/sparql-results+json"
            | SOME a =>
                if Ascii.trim a = "" then SOME "application/sparql-results+json"
                else Option.map MediaType.essence (MediaType.negotiate {accept = a, offered = offeredTabularTypes})
        in
          Option.map (fn ess =>
            if ess = "application/sparql-results+xml" then
              ("application/sparql-results+xml; charset=utf-8", RdfSparql.toXmlResults res)
            else if ess = "text/tab-separated-values" then
              ("text/tab-separated-values; charset=utf-8", RdfSparql.toTsvResults res)
            else if ess = "text/csv" then
              ("text/csv; charset=utf-8", RdfSparql.toCsvResults res)
            else
              ("application/sparql-results+json; charset=utf-8", RdfSparql.toJsonResults res))
            chosenOpt
        end

  datatype body_read = BodyOk of string | BodyTooLarge | BodyInvalid of string
  datatype gsp_target = GspTarget of T.graph_name | GspBadTarget of string

  fun readReqBodyText (req : HttpTypes.request, maxB : int) : body_read =
    BodyOk (HttpTypes.readBodyText {maxBytes = maxB} (#body req))
    handle HttpError.Error {kind = HttpError.LimitExceeded, ...} => BodyTooLarge
         | HttpError.Error e => BodyInvalid (HttpError.toString e)

  fun sparqlRouter {dataset : G.dataset ref, allowUpdate : bool, limits : RdfLimits.limits} : HttpRouter.router =
    let
      val evalOpts : RdfSparql.eval_options = {
        baseIri = NONE, nowUtc = NONE, serviceExecutor = NONE, limits = limits
      }
      fun runQueryResp (req : HttpTypes.request, qStr : string) : HttpTypes.response =
        (let
           val res = RdfSparql.query evalOpts (!dataset) qStr
         in
           case negotiateResult (headerCi (#headers req, "accept"), res) of
             SOME (ct, body) =>
               HttpTypes.makeResponse {status = HttpTypes.statusOk, headers = mkHeaders [("Content-Type", ct)], body = HttpTypes.textBody body}
           | NONE =>
               HttpTypes.textResponse (statusNotAcceptable, "Not Acceptable")
         end)
        handle RdfError.Error e => HttpTypes.textResponse (HttpTypes.statusBadRequest, RdfError.toString e)

      fun runUpdateResp (uStr : string) : HttpTypes.response =
        if not allowUpdate then HttpTypes.textResponse (HttpTypes.statusForbidden, "SPARQL updates disabled")
        else
          ((dataset := RdfSparql.executeUpdate evalOpts (!dataset) uStr;
            HttpTypes.makeResponse {status = HttpTypes.statusNoContent, headers = HttpTypes.emptyHeaders, body = HttpTypes.Empty})
           handle RdfError.Error e => HttpTypes.textResponse (HttpTypes.statusBadRequest, RdfError.toString e))

      fun handleSparqlGet ({req, ...} : HttpRouter.route_ctx) =
        let
          val qs = HttpRouter.queryParams req
          val updates = List.filter (fn (k, _) => k = "update") qs
          val queries = List.filter (fn (k, _) => k = "query") qs
        in
          if not (null updates) then
            HttpTypes.makeResponse {
              status = HttpTypes.statusMethodNotAllowed,
              headers = mkHeaders [("Allow", "POST"), ("Content-Type", "text/plain; charset=utf-8")],
              body = HttpTypes.textBody "SPARQL updates are not allowed via GET; use POST"
            }
          else
            case queries of
              [(_, qStr)] =>
                if Ascii.trim qStr = "" then HttpTypes.textResponse (HttpTypes.statusBadRequest, "empty 'query' parameter")
                else runQueryResp (req, qStr)
            | [] => HttpTypes.textResponse (HttpTypes.statusBadRequest, "missing 'query' parameter")
            | _ => HttpTypes.textResponse (HttpTypes.statusBadRequest, "duplicate 'query' parameter")
        end

      fun handleSparqlPost ({req, ...} : HttpRouter.route_ctx) =
        let
          val ctOpt = Option.mapPartial MediaType.parse (headerCi (#headers req, "content-type"))
        in
          case ctOpt of
            NONE =>
              (HttpTypes.closeBody (#body req);
               HttpTypes.textResponse (HttpTypes.statusUnsupportedMediaType,
                 "missing or invalid Content-Type; expected application/sparql-query, application/sparql-update, or application/x-www-form-urlencoded"))
          | SOME mt =>
              let val ess = MediaType.essence mt
              in
                if ess = "application/sparql-query" then
                  (case readReqBodyText (req, #maxInputBytes limits) of
                     BodyTooLarge => HttpTypes.textResponse (HttpTypes.statusPayloadTooLarge, "SPARQL query exceeds maxInputBytes")
                   | BodyInvalid msg => HttpTypes.textResponse (HttpTypes.statusBadRequest, msg)
                   | BodyOk body => runQueryResp (req, body))
                else if ess = "application/sparql-update" then
                  if not allowUpdate then
                    (HttpTypes.closeBody (#body req);
                     HttpTypes.textResponse (HttpTypes.statusForbidden, "SPARQL updates disabled"))
                  else
                    (case readReqBodyText (req, #maxInputBytes limits) of
                       BodyTooLarge => HttpTypes.textResponse (HttpTypes.statusPayloadTooLarge, "SPARQL update exceeds maxInputBytes")
                     | BodyInvalid msg => HttpTypes.textResponse (HttpTypes.statusBadRequest, msg)
                     | BodyOk body => runUpdateResp body)
                else if ess = "application/x-www-form-urlencoded" then
                  (case readReqBodyText (req, #maxInputBytes limits) of
                     BodyTooLarge => HttpTypes.textResponse (HttpTypes.statusPayloadTooLarge, "SPARQL form body exceeds maxInputBytes")
                   | BodyInvalid msg => HttpTypes.textResponse (HttpTypes.statusBadRequest, msg)
                   | BodyOk body =>
                       let
                         val ps = HttpBody.parseQuery body
                         val queries = List.filter (fn (k, _) => k = "query") ps
                         val updates = List.filter (fn (k, _) => k = "update") ps
                       in
                         case (queries, updates) of
                           (_ :: _, _ :: _) =>
                             HttpTypes.textResponse (HttpTypes.statusBadRequest, "cannot specify both 'query' and 'update' parameters")
                         | ([(_, qStr)], []) => runQueryResp (req, qStr)
                         | (_ :: _ :: _, []) =>
                             HttpTypes.textResponse (HttpTypes.statusBadRequest, "duplicate 'query' parameter")
                         | ([], [(_, uStr)]) => runUpdateResp uStr
                         | ([], _ :: _ :: _) =>
                             HttpTypes.textResponse (HttpTypes.statusBadRequest, "duplicate 'update' parameter")
                         | ([], []) =>
                             HttpTypes.textResponse (HttpTypes.statusBadRequest, "missing 'query' or 'update' parameter")
                       end)
                else
                  (HttpTypes.closeBody (#body req);
                   HttpTypes.textResponse (HttpTypes.statusUnsupportedMediaType,
                     "unsupported Content-Type '" ^ ess ^ "' for SPARQL POST"))
              end
        end

      fun targetGraphFromReq (req : HttpTypes.request) : gsp_target =
        let
          val ps = HttpRouter.queryParams req
          val graphs = List.filter (fn (k, _) => k = "graph") ps
          val defaults = List.filter (fn (k, _) => k = "default") ps
        in
          case (graphs, defaults) of
            (_ :: _, _ :: _) => GspBadTarget "cannot specify both 'default' and 'graph' parameters"
          | ([], [(_, "")]) => GspTarget T.DefaultGraph
          | ([], [(_, _)]) => GspBadTarget "'default' parameter must not carry a value"
          | ([], _ :: _ :: _) => GspBadTarget "duplicate 'default' parameter"
          | ([(_, u)], []) =>
              if T.isValidIri u then GspTarget (T.NamedGraph (T.Iri u))
              else GspBadTarget ("invalid 'graph' IRI: " ^ u)
          | (_ :: _ :: _, []) => GspBadTarget "duplicate 'graph' parameter"
          | ([], []) => GspBadTarget "specify ?default or ?graph=IRI"
        end

      fun handleGspGet ({req, ...} : HttpRouter.route_ctx) =
        case targetGraphFromReq req of
          GspBadTarget msg => HttpTypes.textResponse (HttpTypes.statusBadRequest, msg)
        | GspTarget gn =>
            let
              val grOpt =
                case gn of
                  T.DefaultGraph => SOME (G.defaultGraph (!dataset))
                | T.NamedGraph nm => G.namedGraph (!dataset, nm)
            in
              case grOpt of
                NONE => HttpTypes.textResponse (HttpTypes.statusNotFound, "graph not found")
              | SOME gr =>
                  (case negotiateResult (headerCi (#headers req, "accept"), RdfSparql.GraphResult gr) of
                     SOME (ct, body) =>
                       HttpTypes.makeResponse {status = HttpTypes.statusOk, headers = mkHeaders [("Content-Type", ct)], body = HttpTypes.textBody body}
                   | NONE =>
                       HttpTypes.textResponse (statusNotAcceptable, "Not Acceptable"))
            end

      fun handleGspWrite (replace : bool) ({req, ...} : HttpRouter.route_ctx) =
        if not allowUpdate then
          (HttpTypes.closeBody (#body req);
           HttpTypes.textResponse (HttpTypes.statusForbidden, "Graph Store writes disabled"))
        else
          case targetGraphFromReq req of
            GspBadTarget msg =>
              (HttpTypes.closeBody (#body req);
               HttpTypes.textResponse (HttpTypes.statusBadRequest, msg))
          | GspTarget gn =>
              let
                val fmtOpt =
                  case Option.mapPartial MediaType.parse (headerCi (#headers req, "content-type")) of
                    NONE => NONE
                  | SOME mt =>
                      (case RdfFormat.fromMimeType (MediaType.essence mt) of
                         SOME RdfFormat.Rdfa => NONE
                       | x => x)
              in
                case fmtOpt of
                  NONE =>
                    (HttpTypes.closeBody (#body req);
                     HttpTypes.textResponse (HttpTypes.statusUnsupportedMediaType, "missing or unsupported RDF Content-Type"))
                | SOME fmt =>
                    (case readReqBodyText (req, #maxInputBytes limits) of
                       BodyTooLarge => HttpTypes.textResponse (HttpTypes.statusPayloadTooLarge, "RDF payload exceeds maxInputBytes")
                     | BodyInvalid msg => HttpTypes.textResponse (HttpTypes.statusBadRequest, msg)
                     | BodyOk body =>
                         let
                           val baseOpt =
                             case gn of
                               T.NamedGraph (T.Iri u) => SOME u
                             | _ => NONE
                         in
                           ((let
                               val inG = RdfFormat.parseGraph {format = fmt, baseIri = baseOpt, profile = T.Rdf1_2, limits = limits} body
                               val () =
                                 case gn of
                                   T.DefaultGraph =>
                                     dataset := G.withDefaultGraph (if replace then inG else G.merge (G.defaultGraph (!dataset), inG), !dataset)
                                 | T.NamedGraph nm =>
                                     let val cur = Option.getOpt (G.namedGraph (!dataset, nm), G.empty)
                                     in dataset := G.withNamedGraph (nm, if replace then inG else G.merge (cur, inG), !dataset) end
                             in HttpTypes.makeResponse {status = HttpTypes.statusNoContent, headers = HttpTypes.emptyHeaders, body = HttpTypes.Empty} end)
                            handle RdfError.Error e => HttpTypes.textResponse (HttpTypes.statusBadRequest, RdfError.toString e))
                         end)
              end

      fun handleGspDelete ({req, ...} : HttpRouter.route_ctx) =
        if not allowUpdate then HttpTypes.textResponse (HttpTypes.statusForbidden, "Graph Store writes disabled")
        else
          case targetGraphFromReq req of
            GspBadTarget msg => HttpTypes.textResponse (HttpTypes.statusBadRequest, msg)
          | GspTarget T.DefaultGraph =>
              (dataset := G.withDefaultGraph (G.empty, !dataset);
               HttpTypes.makeResponse {status = HttpTypes.statusNoContent, headers = HttpTypes.emptyHeaders, body = HttpTypes.Empty})
          | GspTarget (T.NamedGraph nm) =>
              (case G.namedGraph (!dataset, nm) of
                 NONE => HttpTypes.textResponse (HttpTypes.statusNotFound, "graph not found")
               | SOME _ =>
                   (dataset := G.removeNamedGraph (nm, !dataset);
                    HttpTypes.makeResponse {status = HttpTypes.statusNoContent, headers = HttpTypes.emptyHeaders, body = HttpTypes.Empty}))
    in
      HttpRouter.delete ("/graph-store", handleGspDelete)
        (HttpRouter.post ("/graph-store", handleGspWrite false)
          (HttpRouter.put ("/graph-store", handleGspWrite true)
            (HttpRouter.get ("/graph-store", handleGspGet)
              (HttpRouter.post ("/sparql", handleSparqlPost)
                (HttpRouter.get ("/sparql", handleSparqlGet) HttpRouter.empty)))))
    end

  fun httpDocumentLoader {client, allowedHosts, maxBytes} : RdfJsonLd.document_loader =
    let
      fun normalizeAllowEntry (raw : string) : string option =
        let
          val t = Ascii.trim raw
        in
          if String.size t = 0 orelse hasCtlOrNul t then NONE
          else
            let
              val cand =
                if String.isSubstring ":" t andalso not (String.isPrefix "[" t) then "[" ^ t ^ "]"
                else t
              val norm = Uri.normalizeHost cand
              val n = String.size norm
              val stripped =
                if n > 0 andalso String.sub (norm, n - 1) = #"." then String.substring (norm, 0, n - 1)
                else norm
            in
              if String.size stripped > 0 then SOME stripped else NONE
            end
            handle _ => NONE
        end
      val normAllowed = List.mapPartial normalizeAllowEntry allowedHosts

      fun isAllowedUrl (uStr : string) : bool =
        if String.size uStr = 0 orelse hasCtlOrNul uStr then false
        else
          (let
             val u = Uri.parse (Uri.Rfc3987, uStr)
             val scheme = Option.map Ascii.toLower (#scheme (Uri.components u))
             val schemeOk = (scheme = SOME "http" orelse scheme = SOME "https")
             val hostOpt =
               case Uri.authority u of
                 SOME {userinfo = NONE, host = Uri.RegName h, ...} =>
                   if String.size h = 0 orelse CharVector.exists (fn c => c = #"%") h
                      orelse String.sub (h, String.size h - 1) = #"." then NONE
                   else SOME (Uri.normalizeHost h)
               | SOME {userinfo = NONE, host = Uri.IPv4 h, ...} => SOME h
               | SOME {userinfo = NONE, host = Uri.IPv6 h, ...} => SOME (Uri.normalizeHost ("[" ^ h ^ "]"))
               | _ => NONE
           in
             schemeOk andalso
             (case hostOpt of
                SOME hostStr => hostStr <> "" andalso List.exists (fn a => a = hostStr) normAllowed
              | NONE => false)
           end) handle _ => false
    in
      if maxBytes <= 0 orelse null normAllowed then (fn _ => NONE)
      else
        fn url =>
          if not (isAllowedUrl url) then NONE
          else
            (let
               val lastUrl = ref url
               fun checkHop hopUrl =
                 if isAllowedUrl hopUrl then (lastUrl := hopUrl; true)
                 else false
               val req = HttpTypes.makeRequest {
                 method = HttpTypes.Get, url = url,
                 headers = mkHeaders [("Accept", "application/ld+json, application/json;q=0.9")],
                 body = HttpTypes.Empty
               }
               (* SSRF defense: validate normalized allowedHosts on initial URL and every redirect hop *)
               val resp = HttpClient.sendWithRedirectCheck (client, checkHop, req)
             in
               if #status resp >= 200 andalso #status resp < 300 then
                 let val txt = HttpTypes.readBodyText {maxBytes = maxBytes} (#body resp)
                 in SOME {documentUrl = !lastUrl, document = Json.decode txt} end
               else
                 (HttpTypes.closeBody (#body resp); NONE)
             end) handle _ => NONE
    end

  fun httpServiceExecutor cli : RdfSparql.service_executor =
    fn {endpoint, query} =>
      case queryRemote (cli, {endpoint = endpoint, query = query, accept = SOME "application/sparql-results+json"}) of
        RdfSparql.SelectResult {rows, ...} => rows
      | _ => []
end
