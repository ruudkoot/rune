(* Persistent ACID B-tree RDF 1.1/1.2 quadstore backed by lib/sqlite
   (docs/plans/lib/rdf.md, M11).

   Implements: RDF_SQLITE *)
structure RdfSqlite :> RDF_SQLITE =
struct
  structure T = RdfTerm
  structure G = RdfGraph
  structure SV = SqliteValue

  type store = {
    db : Sqlite.db,
    spCounter : int ref
  }

  val maxDecodeDepth = 256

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
    "CREATE INDEX IF NOT EXISTS idx_rdf_gpos ON rdf_quads (g, p, o, s);",
    "CREATE INDEX IF NOT EXISTS idx_rdf_gosp ON rdf_quads (g, o, s, p);"
  ]

  val insertSql = "INSERT OR IGNORE INTO rdf_quads (g, s, p, o) VALUES (?1, ?2, ?3, ?4)"
  val deleteSql = "DELETE FROM rdf_quads WHERE g = ?1 AND s = ?2 AND p = ?3 AND o = ?4"

  fun initDb (db : Sqlite.db) : store =
    (Sqlite.exec (db, schemaSql); {db = db, spCounter = ref 0})
    handle ex => (Sqlite.close db handle _ => (); raise ex)

  fun openDb path = initDb (Sqlite.openDb path)
  fun openMemory () = initDb (Sqlite.openMemory ())
  fun close ({db, ...} : store) = Sqlite.close db

  fun withTransaction (st as {db, spCounter} : store) (f : store -> 'a) : 'a =
    if Sqlite.inTransaction db then
      let
        val n = !spCounter + 1
        val () = spCounter := n
        val spName = "rdf_sp_" ^ Int.toString n
      in
        Sqlite.withSavepoint db spName (fn _ => f st)
      end
    else
      Sqlite.withTransaction db SqliteSql.TxImmediate (fn _ => f st)

  (* ---- Lossless, Canonical, Backward-Compatible RDF Term Codec ---- *)

  fun isAsciiAlphaNum (c : char) : bool =
    (c >= #"A" andalso c <= #"Z")
    orelse (c >= #"a" andalso c <= #"z")
    orelse (c >= #"0" andalso c <= #"9")

  fun isSafePlainBlank (id : string) : bool =
    let val n = String.size id
    in
      if n = 0 then false
      else
        let
          val c0 = String.sub (id, 0)
          val firstOk = isAsciiAlphaNum c0 orelse c0 = #"_"
          val lastOk = String.sub (id, n - 1) <> #"."
          fun restOk i =
            if i >= n then true
            else
              let val c = String.sub (id, i)
              in
                if isAsciiAlphaNum c orelse c = #"_" orelse c = #"-" orelse c = #"." then
                  restOk (i + 1)
                else false
              end
        in
          firstOk andalso lastOk andalso restOk 1
        end
    end

  fun encTerm (t : T.term) : string =
    case t of
      T.Iri _ => RdfCanon.formatCanonicalTerm t
    | T.Literal _ => RdfCanon.formatCanonicalTerm t
    | T.Blank id =>
        if isSafePlainBlank id then "_:" ^ id
        else "B" ^ RdfCanon.formatCanonicalTerm (T.stringLit id)
    | T.TripleTerm (s, p, obj) =>
        "<<( " ^ encTerm s ^ " " ^ encTerm p ^ " " ^ encTerm obj ^ " )>>"

  fun encGraph T.DefaultGraph = ""
    | encGraph (T.NamedGraph t) = encTerm t

  fun failDec (raw : string) =
    RdfError.fail (RdfError.IoError, "RDF-SQL-DEC", "failed to decode stored RDF term: " ^ raw)

  fun hexDigitVal (c : char) : int option =
    if c >= #"0" andalso c <= #"9" then SOME (Char.ord c - Char.ord #"0")
    else if c >= #"a" andalso c <= #"f" then SOME (Char.ord c - Char.ord #"a" + 10)
    else if c >= #"A" andalso c <= #"F" then SOME (Char.ord c - Char.ord #"A" + 10)
    else NONE

  fun utf8EncodeCp (cp : int) : string =
    if cp < 0x80 then
      String.str (Char.chr cp)
    else if cp < 0x800 then
      String.implode [
        Char.chr (0xC0 + (cp div 64)),
        Char.chr (0x80 + (cp mod 64))
      ]
    else if cp < 0x10000 then
      String.implode [
        Char.chr (0xE0 + (cp div 4096)),
        Char.chr (0x80 + ((cp div 64) mod 64)),
        Char.chr (0x80 + (cp mod 64))
      ]
    else
      String.implode [
        Char.chr (0xF0 + (cp div 262144)),
        Char.chr (0x80 + ((cp div 4096) mod 64)),
        Char.chr (0x80 + ((cp div 64) mod 64)),
        Char.chr (0x80 + (cp mod 64))
      ]

  fun readHexScalar (raw : string, i0 : int, count : int) : string * int =
    let
      val n = String.size raw
      fun lp (k, pos, acc) =
        if k = 0 then (acc, pos)
        else if acc > 0x10FFFF orelse pos >= n then failDec raw
        else
          case hexDigitVal (String.sub (raw, pos)) of
            NONE => failDec raw
          | SOME d => lp (k - 1, pos + 1, acc * 16 + d)
      val (cp, nextI) = lp (count, i0, 0)
    in
      if cp < 0 orelse cp > 0x10FFFF orelse (cp >= 0xD800 andalso cp <= 0xDFFF) then
        failDec raw
      else (utf8EncodeCp cp, nextI)
    end

  fun parseIriAt (raw : string, i0 : int) : string * int =
    let
      val n = String.size raw
      fun lp (i, acc) =
        if i >= n then failDec raw
        else
          let val c = String.sub (raw, i)
          in
            if c = #">" then (String.concat (List.rev acc), i + 1)
            else if c = #"\\" then
              if i + 1 >= n then failDec raw
              else
                case String.sub (raw, i + 1) of
                  #"u" =>
                    let val (enc, nxt) = readHexScalar (raw, i + 2, 4)
                    in lp (nxt, enc :: acc) end
                | #"U" =>
                    let val (enc, nxt) = readHexScalar (raw, i + 2, 8)
                    in lp (nxt, enc :: acc) end
                | _ => failDec raw
            else lp (i + 1, String.str c :: acc)
          end
    in
      if i0 < n andalso String.sub (raw, i0) = #"<" then lp (i0 + 1, [])
      else failDec raw
    end

  fun parseQuotedAt (raw : string, i0 : int) : string * int =
    let
      val n = String.size raw
      fun lp (i, acc) =
        if i >= n then failDec raw
        else
          let val c = String.sub (raw, i)
          in
            if c = #"\"" then (String.concat (List.rev acc), i + 1)
            else if c = #"\n" orelse c = #"\r" then failDec raw
            else if c = #"\\" then
              if i + 1 >= n then failDec raw
              else
                case String.sub (raw, i + 1) of
                  #"t" => lp (i + 2, "\t" :: acc)
                | #"b" => lp (i + 2, "\008" :: acc)
                | #"n" => lp (i + 2, "\n" :: acc)
                | #"r" => lp (i + 2, "\r" :: acc)
                | #"f" => lp (i + 2, "\012" :: acc)
                | #"\"" => lp (i + 2, "\"" :: acc)
                | #"'" => lp (i + 2, "'" :: acc)
                | #"\\" => lp (i + 2, "\\" :: acc)
                | #"u" =>
                    let val (enc, nxt) = readHexScalar (raw, i + 2, 4)
                    in lp (nxt, enc :: acc) end
                | #"U" =>
                    let val (enc, nxt) = readHexScalar (raw, i + 2, 8)
                    in lp (nxt, enc :: acc) end
                | _ => failDec raw
            else lp (i + 1, String.str c :: acc)
          end
    in
      if i0 < n andalso String.sub (raw, i0) = #"\"" then lp (i0 + 1, [])
      else failDec raw
    end

  fun skipSpaces (s : string, i : int) : int =
    let val n = String.size s
    in if i < n andalso String.sub (s, i) = #" " then skipSpaces (s, i + 1) else i end

  fun parseTermAt (depth : int, raw : string, i0 : int) : T.term * int =
    if depth > maxDecodeDepth then
      RdfError.fail (RdfError.LimitExceeded, "RDF-SQL-DEPTH", "stored RDF term exceeds max nesting depth")
    else
      let
        val i = if depth > 0 then skipSpaces (raw, i0) else i0
        val n = String.size raw
      in
        if i >= n then failDec raw
        else if i + 3 <= n andalso String.substring (raw, i, 3) = "<<(" then
          let
            val (ts, i1) = parseTermAt (depth + 1, raw, i + 3)
            val (tp, i2) = parseTermAt (depth + 1, raw, i1)
            val (to_, i3) = parseTermAt (depth + 1, raw, i2)
            val i4 = skipSpaces (raw, i3)
          in
            if i4 + 3 <= n andalso String.substring (raw, i4, 3) = ")>>" then
              (T.TripleTerm (ts, tp, to_), i4 + 3)
            else failDec raw
          end
        else
          case String.sub (raw, i) of
            #"<" =>
              let val (u, nxt) = parseIriAt (raw, i)
              in (T.Iri u, nxt) end
          | #"_" =>
              if i + 1 < n andalso String.sub (raw, i + 1) = #":" then
                let
                  fun scanEnd j =
                    if j < n andalso String.sub (raw, j) <> #" " then scanEnd (j + 1) else j
                  val endI = scanEnd (i + 2)
                in
                  if endI <= i + 2 then failDec raw
                  else (T.Blank (String.substring (raw, i + 2, endI - (i + 2))), endI)
                end
              else failDec raw
          | #"B" =>
              if i + 1 < n andalso String.sub (raw, i + 1) = #"\"" then
                let val (id, nxt) = parseQuotedAt (raw, i + 1)
                in (T.Blank id, nxt) end
              else failDec raw
          | #"\"" =>
              let
                val (lex, i1) = parseQuotedAt (raw, i)
              in
                if i1 < n andalso String.sub (raw, i1) = #"@" then
                  let
                    fun scanTag j =
                      if j < n andalso String.sub (raw, j) <> #" " then scanTag (j + 1) else j
                    val i2 = scanTag (i1 + 1)
                    val rawTag = String.substring (raw, i1 + 1, i2 - (i1 + 1))
                    fun findDoubleDash k =
                      if k + 1 >= String.size rawTag then NONE
                      else if String.sub (rawTag, k) = #"-" andalso String.sub (rawTag, k + 1) = #"-" then SOME k
                      else findDoubleDash (k + 1)
                  in
                    case findDoubleDash 0 of
                      NONE =>
                        if String.size rawTag = 0 then failDec raw
                        else (T.Literal {lex = lex, datatypeIri = RdfVocab.rdfLangString, lang = SOME rawTag, dir = NONE}, i2)
                    | SOME dd =>
                        let
                          val tg = String.substring (rawTag, 0, dd)
                          val dirStr = String.extract (rawTag, dd + 2, NONE)
                        in
                          case T.parseDirection dirStr of
                            SOME d =>
                              if String.size tg = 0 then failDec raw
                              else (T.Literal {lex = lex, datatypeIri = RdfVocab.rdfDirLangString, lang = SOME tg, dir = SOME d}, i2)
                          | NONE => failDec raw
                        end
                  end
                else if i1 + 2 < n andalso String.sub (raw, i1) = #"^"
                        andalso String.sub (raw, i1 + 1) = #"^"
                        andalso String.sub (raw, i1 + 2) = #"<" then
                  let val (dt, i2) = parseIriAt (raw, i1 + 2)
                  in (T.Literal {lex = lex, datatypeIri = dt, lang = NONE, dir = NONE}, i2) end
                else (T.stringLit lex, i1)
              end
          | _ => failDec raw
      end

  fun decTerm (raw : string) : T.term =
    let
      val (t, endI) = parseTermAt (0, raw, 0)
    in
      if endI = String.size raw then t
      else failDec raw
    end

  fun decGraph "" = T.DefaultGraph
    | decGraph s = T.NamedGraph (decTerm s)

  fun execQuadStmt (stmt : Sqlite.stmt, {s, p, obj, g} : T.quad) : unit =
    (Sqlite.reset stmt;
     Sqlite.bindText (stmt, 1, encGraph g);
     Sqlite.bindText (stmt, 2, encTerm s);
     Sqlite.bindText (stmt, 3, encTerm p);
     Sqlite.bindText (stmt, 4, encTerm obj);
     ignore (Sqlite.stepAll stmt))

  fun addQuad ({db, ...} : store, {s, p, obj, g} : T.quad) : unit =
    Sqlite.execParams (db, insertSql,
      [SV.Text (encGraph g), SV.Text (encTerm s), SV.Text (encTerm p), SV.Text (encTerm obj)])

  fun addQuads (st : store, qs : T.quad list) : unit =
    if null qs then ()
    else
      withTransaction st (fn {db, ...} =>
        Sqlite.withStmt (db, insertSql) (fn stmt =>
          List.app (fn q => execQuadStmt (stmt, q)) qs))

  fun removeQuad ({db, ...} : store, {s, p, obj, g} : T.quad) : unit =
    Sqlite.execParams (db, deleteSql,
      [SV.Text (encGraph g), SV.Text (encTerm s), SV.Text (encTerm p), SV.Text (encTerm obj)])

  fun containsQuad ({db, ...} : store, {s, p, obj, g} : T.quad) : bool =
    Option.isSome (Sqlite.queryOne (db,
      "SELECT 1 FROM rdf_quads WHERE g = ?1 AND s = ?2 AND p = ?3 AND o = ?4 LIMIT 1",
      [SV.Text (encGraph g), SV.Text (encTerm s), SV.Text (encTerm p), SV.Text (encTerm obj)]))

  fun quadCount ({db, ...} : store) : int =
    case Sqlite.queryOne (db, "SELECT COUNT(*) FROM rdf_quads", []) of
      SOME r => Sqlite.colInt (r, 0)
    | NONE => 0

  fun matchQuads ({db, ...} : store) {s, p, obj, g} : T.quad list =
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
      val rows = Sqlite.query (db, sql, List.rev (!paramsRev))
    in
      List.map (fn r => {
        g = decGraph (Sqlite.colText (r, 0)),
        s = decTerm (Sqlite.colText (r, 1)),
        p = decTerm (Sqlite.colText (r, 2)),
        obj = decTerm (Sqlite.colText (r, 3))
      }) rows
    end

  fun loadDataset (st, ds) = addQuads (st, G.quads ds)

  fun dumpDataset ({db, ...} : store) : G.dataset =
    Sqlite.withStmt (db, "SELECT g, s, p, o FROM rdf_quads") (fn stmt =>
      Sqlite.fold (fn (r, ds) =>
        G.addQuad ({
          g = decGraph (Sqlite.colText (r, 0)),
          s = decTerm (Sqlite.colText (r, 1)),
          p = decTerm (Sqlite.colText (r, 2)),
          obj = decTerm (Sqlite.colText (r, 3))
        }, ds)) G.emptyDataset stmt)

  fun sparqlQuery opts st q = RdfSparql.query opts (dumpDataset st) q

  fun sparqlUpdate opts st u =
    withTransaction st (fn s1 as {db, ...} =>
      let
        val beforeDs = dumpDataset s1
        val afterDs = RdfSparql.executeUpdate opts beforeDs u
        val ops = RdfPatch.diffDatasets {source = beforeDs, target = afterDs}
        val dels = List.mapPartial (fn RdfPatch.DelQuad q => SOME q | _ => NONE) ops
        val adds = List.mapPartial (fn RdfPatch.AddQuad q => SOME q | _ => NONE) ops
      in
        (if null dels then ()
         else Sqlite.withStmt (db, deleteSql) (fn stmt => List.app (fn q => execQuadStmt (stmt, q)) dels));
        (if null adds then ()
         else Sqlite.withStmt (db, insertSql) (fn stmt => List.app (fn q => execQuadStmt (stmt, q)) adds))
      end)
end
