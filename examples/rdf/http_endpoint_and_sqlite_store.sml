(* Persist RDF 1.2 quads in an ACID SQLite quadstore (RdfSqlite) and query/update
   them via a W3C SPARQL Protocol & Graph Store Protocol HttpRouter (RdfHttp). *)
structure HttpEndpointAndSqliteStore =
struct
  fun main () =
    let
      val st = RdfSqlite.openMemory ()
      val () = RdfSqlite.sparqlUpdate RdfSparql.defaultOptions st
        "PREFIX ex: <http://example.org/> INSERT DATA { ex:rune ex:lang \"Standard ML\" ; ex:year 2026 }"
      val dsRef = ref (RdfSqlite.dumpDataset st)
      val handler = HttpRouter.toHandler (RdfHttp.sparqlRouter {dataset = dsRef, allowUpdate = true, limits = RdfLimits.defaults})
      val req = HttpTypes.makeRequest {
        method = HttpTypes.Get,
        url = "http://localhost/sparql?query=" ^ Uri.encodeForUri "PREFIX ex: <http://example.org/> SELECT ?l ?y WHERE { ex:rune ex:lang ?l ; ex:year ?y }",
        headers = HttpTypes.headersFromList [("Accept", "application/sparql-results+json")],
        body = HttpTypes.Empty
      }
      val resp = handler req
      val body = HttpTypes.readBodyText {maxBytes = 65536} (#body resp)
      val () = RdfSqlite.close st
    in
      if #status resp <> 200 orelse not (String.isSubstring "Standard ML" body) then
        raise Fail "http_endpoint_and_sqlite_store: failed"
      else
        print ("rdf/http_endpoint_and_sqlite_store: status=200 body=" ^ body ^ "\n")
    end
end

val () = HttpEndpointAndSqliteStore.main ()
