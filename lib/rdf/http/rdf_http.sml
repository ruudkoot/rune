(* W3C SPARQL 1.1/1.2 Protocol, Graph Store HTTP Protocol, JSON-LD loader, and
   federated SERVICE executor over lib/http (docs/plans/lib/rdf.md, M11).

   Implements: RDF_HTTP *)
structure RdfHttp :> RDF_HTTP =
struct
  structure T = RdfTerm
  structure G = RdfGraph

  fun respBodyText (maxB : int, resp : HttpTypes.response) : string =
    HttpTypes.readBodyText {maxBytes = maxB} (#body resp)

  fun headerCi (hs : HttpTypes.headers, key : string) : string option =
    HttpTypes.getHeader (hs, key)

  fun mkHeaders ps = HttpTypes.headersFromList ps

  fun queryRemote (cli, {endpoint, query, accept}) : RdfSparql.query_result =
    let
      val acc = Option.getOpt (accept, "application/sparql-results+json, text/turtle;q=0.9")
      val req = HttpTypes.makeRequest {
        method = HttpTypes.Post,
        url = endpoint,
        headers = mkHeaders [("Content-Type", "application/sparql-query; charset=utf-8"), ("Accept", acc)],
        body = HttpTypes.textBody query
      }
      val resp = HttpClient.send (cli, req)
      val body = respBodyText (33554432, resp)
    in
      if #status resp < 200 orelse #status resp >= 300 then
        RdfError.fail (RdfError.IoError, "RDF-HTTP-STATUS", "SPARQL endpoint returned HTTP " ^ Int.toString (#status resp) ^ ": " ^ body)
      else
        let
          val ess =
            case MediaType.parse (Option.getOpt (headerCi (#headers resp, "content-type"), "application/sparql-results+json")) of
              SOME mt => MediaType.essence mt
            | NONE => "application/sparql-results+json"
        in
          if ess = "application/sparql-results+json" then RdfSparql.parseJsonResults body
          else if ess = "application/sparql-results+xml" then RdfSparql.parseXmlResults body
          else
            case RdfFormat.fromMimeType ess of
              SOME fmt => RdfSparql.GraphResult (RdfFormat.parseGraph {format = fmt, baseIri = SOME endpoint, profile = T.Rdf1_2, limits = RdfLimits.defaults} body)
            | NONE => RdfSparql.parseJsonResults body
        end
    end

  fun updateRemote (cli, {endpoint, update}) : unit =
    let
      val req = HttpTypes.makeRequest {
        method = HttpTypes.Post,
        url = endpoint,
        headers = mkHeaders [("Content-Type", "application/sparql-update; charset=utf-8")],
        body = HttpTypes.textBody update
      }
      val resp = HttpClient.send (cli, req)
      val body = respBodyText (65536, resp)
    in
      if #status resp >= 200 andalso #status resp < 300 then ()
      else RdfError.fail (RdfError.IoError, "RDF-HTTP-UPD", "SPARQL update returned HTTP " ^ Int.toString (#status resp) ^ ": " ^ body)
    end

  fun gspUrl (endpoint : string, graphIri : string option) : string =
    case graphIri of
      NONE => endpoint ^ "?default"
    | SOME u => endpoint ^ "?graph=" ^ Uri.encodeForUri u

  fun graphStoreGet (cli, {endpoint, graphIri, format}) : G.graph =
    let
      val req = HttpTypes.makeRequest {
        method = HttpTypes.Get,
        url = gspUrl (endpoint, graphIri),
        headers = mkHeaders [("Accept", RdfFormat.mimeType format)],
        body = HttpTypes.Empty
      }
      val resp = HttpClient.send (cli, req)
      val body = respBodyText (33554432, resp)
    in
      if #status resp >= 200 andalso #status resp < 300 then
        RdfFormat.parseGraph {format = format, baseIri = graphIri, profile = T.Rdf1_2, limits = RdfLimits.defaults} body
      else RdfError.fail (RdfError.IoError, "RDF-GSP-GET", "GSP GET failed with HTTP " ^ Int.toString (#status resp))
    end

  fun graphStorePut (cli, {endpoint, graphIri, format, graph}) : unit =
    let
      val payload = RdfFormat.serializeDataset {format = format, baseIri = graphIri, prefixes = RdfVocab.standardPrefixes} (G.fromGraph graph)
      val req = HttpTypes.makeRequest {
        method = HttpTypes.Put,
        url = gspUrl (endpoint, graphIri),
        headers = mkHeaders [("Content-Type", RdfFormat.mimeType format ^ "; charset=utf-8")],
        body = HttpTypes.textBody payload
      }
      val resp = HttpClient.send (cli, req)
      val _ = respBodyText (65536, resp)
    in
      if #status resp >= 200 andalso #status resp < 300 then ()
      else RdfError.fail (RdfError.IoError, "RDF-GSP-PUT", "GSP PUT failed with HTTP " ^ Int.toString (#status resp))
    end

  fun graphStorePost (cli, {endpoint, graphIri, format, graph}) : unit =
    let
      val payload = RdfFormat.serializeDataset {format = format, baseIri = graphIri, prefixes = RdfVocab.standardPrefixes} (G.fromGraph graph)
      val req = HttpTypes.makeRequest {
        method = HttpTypes.Post,
        url = gspUrl (endpoint, graphIri),
        headers = mkHeaders [("Content-Type", RdfFormat.mimeType format ^ "; charset=utf-8")],
        body = HttpTypes.textBody payload
      }
      val resp = HttpClient.send (cli, req)
      val _ = respBodyText (65536, resp)
    in
      if #status resp >= 200 andalso #status resp < 300 then ()
      else RdfError.fail (RdfError.IoError, "RDF-GSP-POST", "GSP POST failed with HTTP " ^ Int.toString (#status resp))
    end

  fun graphStoreDelete (cli, {endpoint, graphIri}) : unit =
    let
      val req = HttpTypes.makeRequest {
        method = HttpTypes.Delete,
        url = gspUrl (endpoint, graphIri),
        headers = HttpTypes.emptyHeaders,
        body = HttpTypes.Empty
      }
      val resp = HttpClient.send (cli, req)
      val _ = respBodyText (65536, resp)
    in
      if #status resp >= 200 andalso #status resp < 300 then ()
      else RdfError.fail (RdfError.IoError, "RDF-GSP-DEL", "GSP DELETE failed with HTTP " ^ Int.toString (#status resp))
    end

  (* ---- Server Router (/sparql & /graph-store) ---- *)

  fun negotiateResult (acceptOpt : string option, res : RdfSparql.query_result) : string * string =
    let
      val accepts = case acceptOpt of SOME a => MediaType.parseAccept a | NONE => []
      fun wants sub =
        List.exists (fn {mediaType, q} =>
          q > 0.0 andalso (MediaType.essence mediaType = sub orelse #subtype mediaType = "*" orelse String.isSubstring sub (MediaType.essence mediaType))) accepts
      fun fmtOfMime ess =
        if ess = "application/n-triples" then RdfFormat.NTriples
        else if ess = "application/rdf+xml" then RdfFormat.RdfXml
        else if ess = "application/ld+json" then RdfFormat.JsonLd
        else RdfFormat.Turtle
    in
      case res of
        RdfSparql.GraphResult gr =>
          let
            val offered = List.mapPartial (fn s => MediaType.parse s) ["text/turtle", "application/ld+json", "application/rdf+xml", "application/n-triples"]
            val fmt =
              case acceptOpt of
                SOME a =>
                  (case MediaType.negotiate {accept = a, offered = offered} of
                     SOME mt => fmtOfMime (MediaType.essence mt)
                   | NONE => RdfFormat.Turtle)
              | NONE => RdfFormat.Turtle
          in
            (RdfFormat.mimeType fmt ^ "; charset=utf-8",
             RdfFormat.serializeDataset {format = fmt, baseIri = NONE, prefixes = RdfVocab.standardPrefixes} (G.fromGraph gr))
          end
      | _ =>
          if wants "sparql-results+xml" then ("application/sparql-results+xml; charset=utf-8", RdfSparql.toXmlResults res)
          else if wants "text/tab-separated-values" then ("text/tab-separated-values; charset=utf-8", RdfSparql.toTsvResults res)
          else if wants "text/csv" then ("text/csv; charset=utf-8", RdfSparql.toCsvResults res)
          else ("application/sparql-results+json; charset=utf-8", RdfSparql.toJsonResults res)
    end

  fun sparqlRouter {dataset : G.dataset ref, allowUpdate : bool, limits : RdfLimits.limits} : HttpRouter.router =
    let
      val evalOpts : RdfSparql.eval_options = {
        baseIri = NONE, nowUtc = NONE, serviceExecutor = NONE, limits = limits
      }
      fun runQueryResp (req : HttpTypes.request, qStr : string) : HttpTypes.response =
        (let
           val res = RdfSparql.query evalOpts (!dataset) qStr
           val (ct, body) = negotiateResult (headerCi (#headers req, "accept"), res)
         in HttpTypes.makeResponse {status = HttpTypes.statusOk, headers = mkHeaders [("Content-Type", ct)], body = HttpTypes.textBody body} end)
        handle RdfError.Error e => HttpTypes.textResponse (HttpTypes.statusBadRequest, RdfError.toString e)

      fun handleSparqlGet ({req, ...} : HttpRouter.route_ctx) =
        let val qs = HttpRouter.queryParams req
        in
          case List.find (fn (k, _) => k = "query") qs of
            SOME (_, qStr) => runQueryResp (req, qStr)
          | NONE => HttpTypes.textResponse (HttpTypes.statusBadRequest, "missing 'query' parameter")
        end

      fun handleSparqlPost ({req, ...} : HttpRouter.route_ctx) =
        let
          val ess =
            case Option.mapPartial MediaType.parse (headerCi (#headers req, "content-type")) of
              SOME mt => MediaType.essence mt
            | NONE => ""
          val body = HttpTypes.readBodyText {maxBytes = #maxInputBytes limits} (#body req)
        in
          if ess = "application/sparql-update" then
            if not allowUpdate then HttpTypes.textResponse (HttpTypes.statusForbidden, "SPARQL updates disabled")
            else
              ((dataset := RdfSparql.executeUpdate evalOpts (!dataset) body;
                HttpTypes.makeResponse {status = HttpTypes.statusNoContent, headers = HttpTypes.emptyHeaders, body = HttpTypes.Empty})
               handle RdfError.Error e => HttpTypes.textResponse (HttpTypes.statusBadRequest, RdfError.toString e))
          else if ess = "application/x-www-form-urlencoded" then
            let val ps = HttpBody.parseQuery body
            in
              case List.find (fn (k, _) => k = "query") ps of
                SOME (_, qStr) => runQueryResp (req, qStr)
              | NONE =>
                  (case List.find (fn (k, _) => k = "update") ps of
                     SOME (_, uStr) =>
                       if not allowUpdate then HttpTypes.textResponse (HttpTypes.statusForbidden, "SPARQL updates disabled")
                       else ((dataset := RdfSparql.executeUpdate evalOpts (!dataset) uStr;
                              HttpTypes.makeResponse {status = HttpTypes.statusNoContent, headers = HttpTypes.emptyHeaders, body = HttpTypes.Empty})
                             handle RdfError.Error e => HttpTypes.textResponse (HttpTypes.statusBadRequest, RdfError.toString e))
                   | NONE => HttpTypes.textResponse (HttpTypes.statusBadRequest, "missing 'query' or 'update' parameter"))
            end
          else runQueryResp (req, body)
        end

      fun targetGraphFromReq (req : HttpTypes.request) : T.graph_name option =
        let val ps = HttpRouter.queryParams req
        in
          case List.find (fn (k, _) => k = "graph") ps of
            SOME (_, u) => SOME (T.NamedGraph (T.Iri u))
          | NONE => if List.exists (fn (k, _) => k = "default") ps then SOME T.DefaultGraph else NONE
        end

      fun handleGspGet ({req, ...} : HttpRouter.route_ctx) =
        case targetGraphFromReq req of
          NONE => HttpTypes.textResponse (HttpTypes.statusBadRequest, "specify ?default or ?graph=IRI")
        | SOME gn =>
            let
              val grOpt =
                case gn of
                  T.DefaultGraph => SOME (G.defaultGraph (!dataset))
                | T.NamedGraph nm => G.namedGraph (!dataset, nm)
            in
              case grOpt of
                NONE => HttpTypes.textResponse (HttpTypes.statusNotFound, "graph not found")
              | SOME gr =>
                  let val (ct, body) = negotiateResult (headerCi (#headers req, "accept"), RdfSparql.GraphResult gr)
                  in HttpTypes.makeResponse {status = HttpTypes.statusOk, headers = mkHeaders [("Content-Type", ct)], body = HttpTypes.textBody body} end
            end

      fun handleGspWrite (replace : bool) ({req, ...} : HttpRouter.route_ctx) =
        if not allowUpdate then HttpTypes.textResponse (HttpTypes.statusForbidden, "Graph Store writes disabled")
        else
          case targetGraphFromReq req of
            NONE => HttpTypes.textResponse (HttpTypes.statusBadRequest, "specify ?default or ?graph=IRI")
          | SOME gn =>
              let
                val ct = Option.getOpt (headerCi (#headers req, "content-type"), "text/turtle")
                val fmt = Option.getOpt (RdfFormat.fromMimeType ct, RdfFormat.Turtle)
                val body = HttpTypes.readBodyText {maxBytes = #maxInputBytes limits} (#body req)
              in
                ((let
                    val inG = RdfFormat.parseGraph {format = fmt, baseIri = NONE, profile = T.Rdf1_2, limits = limits} body
                    val () =
                      case gn of
                        T.DefaultGraph =>
                          dataset := G.withDefaultGraph (if replace then inG else G.union (G.defaultGraph (!dataset), inG), !dataset)
                      | T.NamedGraph nm =>
                          let val cur = Option.getOpt (G.namedGraph (!dataset, nm), G.empty)
                          in dataset := G.withNamedGraph (nm, if replace then inG else G.union (cur, inG), !dataset) end
                  in HttpTypes.makeResponse {status = HttpTypes.statusNoContent, headers = HttpTypes.emptyHeaders, body = HttpTypes.Empty} end)
                 handle RdfError.Error e => HttpTypes.textResponse (HttpTypes.statusBadRequest, RdfError.toString e))
              end

      fun handleGspDelete ({req, ...} : HttpRouter.route_ctx) =
        if not allowUpdate then HttpTypes.textResponse (HttpTypes.statusForbidden, "Graph Store writes disabled")
        else
          case targetGraphFromReq req of
            NONE => HttpTypes.textResponse (HttpTypes.statusBadRequest, "specify ?default or ?graph=IRI")
          | SOME T.DefaultGraph =>
              (dataset := G.withDefaultGraph (G.empty, !dataset);
               HttpTypes.makeResponse {status = HttpTypes.statusNoContent, headers = HttpTypes.emptyHeaders, body = HttpTypes.Empty})
          | SOME (T.NamedGraph nm) =>
              (dataset := G.removeNamedGraph (nm, !dataset);
               HttpTypes.makeResponse {status = HttpTypes.statusNoContent, headers = HttpTypes.emptyHeaders, body = HttpTypes.Empty})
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
      fun isAllowedUrl (uStr : string) : bool =
        (let
           val u = Uri.parse (Uri.Rfc3987, uStr)
           val scheme = Option.map Ascii.toLower (#scheme (Uri.components u))
           val schemeOk = (scheme = SOME "http" orelse scheme = SOME "https")
           val hostStr =
             case Uri.authority u of
               SOME {host = Uri.RegName h, ...} => Ascii.toLower h
             | SOME {host = Uri.IPv4 h, ...} => h
             | SOME {host = Uri.IPv6 h, ...} => h
             | _ => ""
         in
           schemeOk andalso hostStr <> ""
           andalso List.exists (fn a => Ascii.toLower a = hostStr) allowedHosts
         end) handle _ => false
    in
      fn url =>
        if not (isAllowedUrl url) then NONE
        else
          (let
             val req = HttpTypes.makeRequest {
               method = HttpTypes.Get, url = url,
               headers = mkHeaders [("Accept", "application/ld+json, application/json;q=0.9")],
               body = HttpTypes.Empty
             }
             (* Bug #7 SSRF fix: validate allowedHosts on initial URL AND every 3xx redirect hop! *)
             val resp = HttpClient.sendWithRedirectCheck (client, isAllowedUrl, req)
           in
             if #status resp >= 200 andalso #status resp < 300 then
               let val txt = HttpTypes.readBodyText {maxBytes = maxBytes} (#body resp)
               in SOME {documentUrl = url, document = Json.decode txt} end
             else NONE
           end) handle _ => NONE
    end

  fun httpServiceExecutor cli : RdfSparql.service_executor =
    fn {endpoint, query} =>
      case queryRemote (cli, {endpoint = endpoint, query = query, accept = SOME "application/sparql-results+json"}) of
        RdfSparql.SelectResult {rows, ...} => rows
      | _ => []
end
