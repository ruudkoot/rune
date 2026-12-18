(* Persistent ACID B-tree RDF 1.1/1.2 quadstore backed by lib/sqlite
   (docs/plans/lib/rdf.md, M11).

   Implements: RDF_SQLITE *)
structure RdfSqlite :> RDF_SQLITE =
struct
  structure T = RdfTerm
  structure G = RdfGraph
  structure SV = SqliteValue

  type store = Sqlite.db

  val schemaSql = String.concat [
    "CREATE TABLE IF NOT EXISTS rdf_quads (",
    "  g TEXT NOT NULL,",
    "  s TEXT NOT NULL,",
    "  p TEXT NOT NULL,",
    "  o TEXT NOT NULL,",
    "  PRIMARY KEY (g, s, p, o)",
    ");",
    "CREATE INDEX IF NOT EXISTS idx_rdf_spo ON rdf_quads (s, p, o);",
    "CREATE INDEX IF NOT EXISTS idx_rdf_pos ON rdf_quads (p, o, s);",
    "CREATE INDEX IF NOT EXISTS idx_rdf_osp ON rdf_quads (o, s, p);",
    "CREATE INDEX IF NOT EXISTS idx_rdf_gpos ON rdf_quads (g, p, o, s);"
  ]

  fun initDb (db : Sqlite.db) : store =
    (Sqlite.exec (db, schemaSql); db)

  fun openDb path = initDb (Sqlite.openDb path)
  fun openMemory () = initDb (Sqlite.openMemory ())
  fun close st = Sqlite.close st

  fun withTransaction st f =
    if Sqlite.inTransaction st then f st
    else Sqlite.withTransaction st SqliteSql.TxImmediate f

  fun encTerm (t : T.term) : string = RdfCanon.formatCanonicalTerm t

  fun encGraph T.DefaultGraph = ""
    | encGraph (T.NamedGraph t) = encTerm t

  fun decTerm (raw : string) : T.term =
    let
      val line = "<http://_/_> <http://_/_> " ^ raw ^ " .\n"
      val outRef = ref (NONE : T.term option)
      val () = RdfNTriples.streamNTriplesLine RdfNTriples.defaultOptions 1 line (fn {obj, ...} => outRef := SOME obj)
    in
      case !outRef of
        SOME t => t
      | NONE => RdfError.fail (RdfError.IoError, "RDF-SQL-DEC", "failed to decode stored RDF term: " ^ raw)
    end

  fun decGraph "" = T.DefaultGraph
    | decGraph s = T.NamedGraph (decTerm s)

  fun addQuad (st, {s, p, obj, g} : T.quad) : unit =
    Sqlite.execParams (st,
      "INSERT OR IGNORE INTO rdf_quads (g, s, p, o) VALUES (?1, ?2, ?3, ?4)",
      [SV.Text (encGraph g), SV.Text (encTerm s), SV.Text (encTerm p), SV.Text (encTerm obj)])

  fun addQuads (st, qs) : unit =
    withTransaction st (fn s1 => List.app (fn q => addQuad (s1, q)) qs)

  fun removeQuad (st, {s, p, obj, g} : T.quad) : unit =
    Sqlite.execParams (st,
      "DELETE FROM rdf_quads WHERE g = ?1 AND s = ?2 AND p = ?3 AND o = ?4",
      [SV.Text (encGraph g), SV.Text (encTerm s), SV.Text (encTerm p), SV.Text (encTerm obj)])

  fun containsQuad (st, {s, p, obj, g} : T.quad) : bool =
    Option.isSome (Sqlite.queryOne (st,
      "SELECT 1 FROM rdf_quads WHERE g = ?1 AND s = ?2 AND p = ?3 AND o = ?4 LIMIT 1",
      [SV.Text (encGraph g), SV.Text (encTerm s), SV.Text (encTerm p), SV.Text (encTerm obj)]))

  fun quadCount st : int =
    case Sqlite.queryOne (st, "SELECT COUNT(*) FROM rdf_quads", []) of
      SOME r => Sqlite.colInt (r, 0)
    | NONE => 0

  fun matchQuads st {s, p, obj, g} : T.quad list =
    let
      val condsRev = ref ([] : string list)
      val paramsRev = ref ([] : SV.value list)
      fun addCond (col, v) =
        let val idx = length (!paramsRev) + 1
        in
          condsRev := (col ^ " = ?" ^ Int.toString idx) :: !condsRev;
          paramsRev := SV.Text v :: !paramsRev
        end
      val () = case g of SOME gv => addCond ("g", encGraph gv) | NONE => ()
      val () = case s of SOME sv => addCond ("s", encTerm sv) | NONE => ()
      val () = case p of SOME pv => addCond ("p", encTerm pv) | NONE => ()
      val () = case obj of SOME ov => addCond ("o", encTerm ov) | NONE => ()
      val whereClause =
        case List.rev (!condsRev) of
          [] => ""
        | cs => " WHERE " ^ String.concatWith " AND " cs
      val sql = "SELECT g, s, p, o FROM rdf_quads" ^ whereClause ^ " ORDER BY g, s, p, o"
      val rows = Sqlite.query (st, sql, List.rev (!paramsRev))
    in
      List.map (fn r => {
        g = decGraph (Sqlite.colText (r, 0)),
        s = decTerm (Sqlite.colText (r, 1)),
        p = decTerm (Sqlite.colText (r, 2)),
        obj = decTerm (Sqlite.colText (r, 3))
      }) rows
    end

  fun loadDataset (st, ds) = addQuads (st, G.quads ds)

  fun dumpDataset st = G.fromQuads (matchQuads st {s = NONE, p = NONE, obj = NONE, g = NONE})

  fun sparqlQuery opts st q = RdfSparql.query opts (dumpDataset st) q

  fun sparqlUpdate opts st u =
    withTransaction st (fn s1 =>
      let
        val beforeDs = dumpDataset s1
        val afterDs = RdfSparql.executeUpdate opts beforeDs u
        val ops = RdfPatch.diffDatasets {source = beforeDs, target = afterDs}
      in
        List.app (fn RdfPatch.AddQuad q => addQuad (s1, q)
                   | RdfPatch.DelQuad q => removeQuad (s1, q)
                   | _ => ()) ops
      end)
end
