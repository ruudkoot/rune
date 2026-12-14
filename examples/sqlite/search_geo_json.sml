(* Standalone Rune-only example: Geo-tagged technical paper search combining
   FTS5 (BM25 ranking, highlight, snippet), R*Tree 2D spatial bounding-box and
   custom MATCH geometry filtering, and JSON1 (json_extract, ->>, json_each).
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure SearchGeoJsonExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("search_geo_json failed: " ^ msg)

  fun cleanupFiles (dbPath : string) : unit =
    List.app (fn suf =>
      let val p = dbPath ^ suf
      in OS.FileSys.remove p handle OS.SysErr _ => ()
      end) ["", "-journal", "-wal", "-shm", "-subjournal"]

  fun writeText (path : string, text : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, text); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

  fun withTempDir (f : string -> 'a) : 'a =
    let
      val base = OS.FileSys.tmpName ()
      val () = (OS.FileSys.remove base handle OS.SysErr _ => ())
      val () = OS.FileSys.mkDir base
      fun cleanup () =
        (let
           val ds = OS.FileSys.openDir base
           fun lp () =
             case OS.FileSys.readDir ds of
               NONE => ()
             | SOME nm =>
                 (if nm <> "." andalso nm <> ".." then
                    (OS.FileSys.remove (OS.Path.concat (base, nm))
                     handle OS.SysErr _ => ())
                  else ();
                  lp ())
           val () = (lp () handle ex => (OS.FileSys.closeDir ds; raise ex))
           val () = OS.FileSys.closeDir ds
         in
           OS.FileSys.rmDir base
         end)
        handle OS.SysErr _ => ()
    in
      (let val r = f base val () = cleanup () in r end)
      handle ex => (cleanup (); raise ex)
    end

  datatype cli_mode = Help | Run of string option

  fun parseArgs (args : string list) : cli_mode =
    let
      fun loop ([], outOpt) = Run outOpt
        | loop ("-h" :: _, _) = Help
        | loop ("--help" :: _, _) = Help
        | loop ("--out" :: dir :: rest, _) =
            if String.size dir = 0 then raise Fail "empty --out directory"
            else loop (rest, SOME dir)
        | loop (["--out"], _) = raise Fail "missing directory after --out"
        | loop (arg :: rest, outOpt) =
            if String.isPrefix "--out=" arg then
              let val dir = String.extract (arg, 6, NONE)
              in
                if String.size dir = 0 then raise Fail "empty --out directory"
                else loop (rest, SOME dir)
              end
            else raise Fail ("unknown argument: " ^ arg ^ " (use --out DIR or --help)")
    in
      loop (args, NONE)
    end

  fun ensureDir (dir : string) : unit =
    let
      val exists = (OS.FileSys.isDir dir handle OS.SysErr _ => false)
    in
      if exists then ()
      else
        let
          val parent = OS.Path.dir dir
          val () =
            if String.size parent > 0 andalso parent <> dir andalso parent <> "." andalso parent <> "/" then
              ensureDir parent
            else ()
        in
          OS.FileSys.mkDir dir
        end
    end

  fun withOutputDir (outOpt : string option, f : string -> 'a) : 'a =
    case outOpt of
      NONE => withTempDir f
    | SOME dir => (ensureDir dir; f dir)

  fun fmt2 (x : real) : string =
    if not (Real.isFinite x) then "0.00"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 2)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 2)) x

  (* Custom R*Tree circle-distance MATCH predicate over (lon, lat) boxes *)
  fun withinRadiusGeom (args : SqliteValue.value list, box : SqliteRtree.bbox) : SqliteRtree.geom_test =
    case (args, box) of
      ([cxV, cyV, rV], [(x0, x1), (y0, y1)]) =>
        let
          val cx = SqliteValue.toReal cxV
          val cy = SqliteValue.toReal cyV
          val r = SqliteValue.toReal rV
          val nx = Real.max (x0, Real.min (cx, x1))
          val ny = Real.max (y0, Real.min (cy, y1))
          val dx = nx - cx
          val dy = ny - cy
        in
          if dx * dx + dy * dy > r * r then SqliteRtree.NotWithin
          else
            let
              val fx = if Real.abs (x0 - cx) > Real.abs (x1 - cx) then x0 - cx else x1 - cx
              val fy = if Real.abs (y0 - cy) > Real.abs (y1 - cy) then y0 - cy else y1 - cy
            in
              if fx * fx + fy * fy <= r * r then SqliteRtree.FullyWithin
              else SqliteRtree.PartlyWithin
            end
        end
    | _ => SqliteRtree.NotWithin

  fun runExample (outOpt : string option) : unit =
    withOutputDir (outOpt, fn dir =>
      let
        val dbPath = OS.Path.concat (dir, "papers_geo_fts.db")
        val reportPath = OS.Path.concat (dir, "search_results.txt")
        val () = cleanupFiles dbPath

        val catalog = [
          (1, "Transactional Storage Engines in Standard ML",
           "Design of a WAL write-ahead log and B-tree pager with crash recovery proofs.",
           4.88, 4.92, 52.35, 52.39, "Amsterdam",
           "{\"year\":2026,\"venue\":\"VLDB\",\"tags\":[\"sqlite\",\"wal\",\"btree\",\"sml\"]}"),
          (2, "Spatial Indexing via R-Star Trees",
           "Beckman split and forced reinsert algorithms for two-dimensional bounding boxes.",
           ~122.43, ~122.39, 37.76, 37.80, "San Francisco",
           "{\"year\":2025,\"venue\":\"SIGMOD\",\"tags\":[\"rtree\",\"spatial\",\"index\"]}"),
          (3, "Deterministic Simulation for Database Pagers",
           "Power-cut testing of rollback journals and WAL write-ahead logs with torn sectors.",
           8.52, 8.56, 47.36, 47.40, "Zurich",
           "{\"year\":2026,\"venue\":\"PODS\",\"tags\":[\"simulation\",\"wal\",\"recovery\"]}"),
          (4, "Full-Text Inverted Indexes with BM25",
           "Prefix-compressed B-tree segments and delta-varint doclists for phrase search.",
           2.33, 2.37, 48.84, 48.88, "Paris",
           "{\"year\":2024,\"venue\":\"ICDE\",\"tags\":[\"fts5\",\"bm25\",\"index\"]}"),
          (5, "Lock-Free WAL-Index Protocols",
           "Atomic shared memory read marks and checkpoints for concurrent database readers.",
           ~0.14, ~0.10, 51.50, 51.54, "London",
           "{\"year\":2026,\"venue\":\"SOSP\",\"tags\":[\"wal\",\"shm\",\"concurrency\"]}"),
          (6, "Compiler Intermediate Representations",
           "Direct-style lambda representations and register allocation for functional languages.",
           13.38, 13.42, 52.50, 52.54, "Berlin",
           "{\"year\":2025,\"venue\":\"PLDI\",\"tags\":[\"compiler\",\"sml\"]}")
        ]

        val (europeHits, radiusHits, tagCounts) = Sqlite.withDb dbPath (fn db =>
          let
            val () = Sqlite.registerRtreeGeom (db, "within_radius", withinRadiusGeom)
            val () = Sqlite.exec (db,
              "CREATE TABLE papers(" ^
              "  id INTEGER PRIMARY KEY," ^
              "  title TEXT NOT NULL," ^
              "  abstract TEXT NOT NULL," ^
              "  meta_json TEXT NOT NULL CHECK (json_valid(meta_json))" ^
              ");" ^
              "CREATE VIRTUAL TABLE papers_fts USING fts5(title, abstract, tokenize='unicode61');" ^
              "CREATE VIRTUAL TABLE papers_geo USING rtree(id, minLon, maxLon, minLat, maxLat, +city);")

            val () = Sqlite.withTransaction db SqliteSql.TxImmediate (fn _ =>
              List.app (fn (id, title, abs, x0, x1, y0, y1, city, meta) =>
                (Sqlite.execParams (db,
                   "INSERT INTO papers(id, title, abstract, meta_json) VALUES (?, ?, ?, ?)",
                   [SqliteValue.Int (Int64.fromInt id), SqliteValue.Text title,
                    SqliteValue.Text abs, SqliteValue.Text meta]);
                 Sqlite.execParams (db,
                   "INSERT INTO papers_fts(rowid, title, abstract) VALUES (?, ?, ?)",
                   [SqliteValue.Int (Int64.fromInt id), SqliteValue.Text title, SqliteValue.Text abs]);
                 Sqlite.execParams (db,
                   "INSERT INTO papers_geo(id, minLon, maxLon, minLat, maxLat, city) VALUES (?, ?, ?, ?, ?, ?)",
                   [SqliteValue.Int (Int64.fromInt id),
                    SqliteValue.Real x0, SqliteValue.Real x1,
                    SqliteValue.Real y0, SqliteValue.Real y1,
                    SqliteValue.Text city]))) catalog)

            (* Combined FTS5 + R*Tree Europe bbox + JSON1 query *)
            val qEurope =
              "SELECT p.id, g.city, json_extract(p.meta_json, '$.venue') AS venue, " ^
              "  p.meta_json ->> '$.year' AS yr, " ^
              "  f.rank, " ^
              "  highlight(papers_fts, 0, '[', ']') AS hl_title, " ^
              "  snippet(papers_fts, 1, '<', '>', '...', 8) AS snip " ^
              "FROM papers_fts f " ^
              "JOIN papers p ON p.id = f.rowid " ^
              "JOIN papers_geo g ON g.id = f.rowid " ^
              "WHERE papers_fts MATCH 'wal OR index*' " ^
              "  AND g.minLon <= 10.0 AND g.maxLon >= -2.0 " ^
              "  AND g.minLat <= 54.0 AND g.maxLat >= 46.0 " ^
              "ORDER BY f.rank, p.id"

            val eurRows = Sqlite.query (db, qEurope, [])
            val () = need (List.length eurRows = 4, "expected 4 European WAL/index papers")

            (* Custom R*Tree MATCH geometry query near Amsterdam (4.9, 52.37, radius 6.5 deg) *)
            val qRadius =
              "SELECT g.id, g.city, p.meta_json ->> '$.venue' " ^
              "FROM papers_geo g JOIN papers p ON p.id = g.id " ^
              "WHERE g.id MATCH 'within_radius(4.9, 52.37, 6.5)' " ^
              "ORDER BY g.id"
            val radRows = Sqlite.query (db, qRadius, [])
            val () = need (List.length radRows = 4, "expected 4 papers within 6.5 deg of Amsterdam")

            (* JSON1 json_each tag frequency breakdown for European hits *)
            val qTags =
              "SELECT j.value AS tag, count(*) AS cnt " ^
              "FROM papers p, json_each(p.meta_json, '$.tags') j " ^
              "JOIN papers_geo g ON g.id = p.id " ^
              "WHERE g.minLon <= 10.0 AND g.maxLon >= -2.0 " ^
              "GROUP BY j.value ORDER BY cnt DESC, tag ASC"
            val tagRows = Sqlite.query (db, qTags, [])
            val () = need (not (List.null tagRows), "json_each tag breakdown empty")

            (* Verify FTS5 and R*Tree internal integrity *)
            val () = Sqlite.exec (db, "INSERT INTO papers_fts(papers_fts) VALUES ('integrity-check')")
            val ic = Sqlite.colText (Option.valOf (Sqlite.queryOne (db, "PRAGMA integrity_check", [])), 0)
            val () = need (ic = "ok", "integrity_check failed")

            val eurFmt = List.map (fn r =>
              "#" ^ Int64.toString (Sqlite.colInt64 (r, 0)) ^
              " [" ^ Sqlite.colText (r, 1) ^ ", " ^ Sqlite.colText (r, 2) ^ " " ^
              Int64.toString (Sqlite.colInt64 (r, 3)) ^ "] " ^
              "bm25=" ^ fmt2 (Sqlite.colReal (r, 4)) ^
              " | " ^ Sqlite.colText (r, 5) ^
              " | " ^ Sqlite.colText (r, 6)) eurRows

            val radFmt = List.map (fn r =>
              "#" ^ Int64.toString (Sqlite.colInt64 (r, 0)) ^
              " " ^ Sqlite.colText (r, 1) ^ " (" ^ Sqlite.colText (r, 2) ^ ")") radRows

            val tagFmt = List.map (fn r =>
              Sqlite.colText (r, 0) ^ "=" ^ Int64.toString (Sqlite.colInt64 (r, 1))) tagRows
          in
            (eurFmt, radFmt, tagFmt)
          end)

        val reportText =
          "Geo-Tagged Technical Paper Search (FTS5 + R*Tree + JSON1)\n" ^
          "  europe_fts_hits (" ^ Int.toString (List.length europeHits) ^ "):\n" ^
          String.concat (List.map (fn l => "    " ^ l ^ "\n") europeHits) ^
          "  within_radius_6.5deg (" ^ Int.toString (List.length radiusHits) ^ "): " ^
          String.concatWith ", " radiusHits ^ "\n" ^
          "  json_each_tags: " ^ String.concatWith ", " tagCounts ^ "\n"
        val () = writeText (reportPath, reportText)
        val () = print reportText

        val () =
          case outOpt of
            NONE => cleanupFiles dbPath
          | SOME d =>
              print ("  saved: " ^ d ^ " (papers_geo_fts.db, search_results.txt)\n")
      in
        ()
      end)

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: search_geo_json [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = SearchGeoJsonExample.main ()
