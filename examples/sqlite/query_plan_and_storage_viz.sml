(* Standalone Rune-only example: Composes lib/sqlite with lib/plot (Png, SvgDraw,
   PdfDraw) to inspect EXPLAIN QUERY PLAN plans (SCAN vs INDEX vs COVERING INDEX),
   measure indexed vs unindexed query scaling, B-tree page/freelist compaction via
   VACUUM, and WAL checkpoint latencies, rendering a 2x2 publication-grade figure.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure QueryPlanAndStorageVizExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("query_plan_and_storage_viz failed: " ^ msg)

  fun cleanupFiles (dbPath : string) : unit =
    List.app (fn suf =>
      let val p = dbPath ^ suf
      in OS.FileSys.remove p handle OS.SysErr _ => ()
      end) ["", "-journal", "-wal", "-shm", "-subjournal"]

  fun fmt2 (x : real) : string =
    if not (Real.isFinite x) then "0.00"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 2)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 2)) x

  fun hasAsciiPrefix (v : Word8Vector.vector, s : string) : bool =
    let
      val n = String.size s
      fun lp i =
        if i >= n then true
        else Word8.toInt (Word8Vector.sub (v, i)) = Char.ord (String.sub (s, i))
             andalso lp (i + 1)
    in
      Word8Vector.length v >= n andalso lp 0
    end

  fun readAllBytes (path : string) : Word8Vector.vector option =
    let
      val ins = BinIO.openIn path
      fun lp acc =
        let val chunk = BinIO.inputN (ins, 65536)
        in
          if Word8Vector.length chunk = 0 then Word8Vector.concat (List.rev acc)
          else lp (chunk :: acc)
        end
      val bytes = lp [] handle ex => (BinIO.closeIn ins; raise ex)
      val () = BinIO.closeIn ins
    in
      SOME bytes
    end
    handle IO.Io _ => NONE

  fun writeBytes (path : string, bytes : Word8Vector.vector) : unit =
    let
      val outs = BinIO.openOut path
      val () = (BinIO.output (outs, bytes); BinIO.closeOut outs)
               handle ex => (BinIO.closeOut outs; raise ex)
    in () end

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

  fun loadPublicationBook () : FontBook.t * bool =
    let
      val paths = [
        "/usr/share/texmf/fonts/opentype/public/lm/lmroman10-regular.otf"
      ]
      fun addIf (p, b) =
        case readAllBytes p of
          NONE => b
        | SOME bytes =>
            (FontBook.addFontBytes (b, bytes)
             handle OpenType.OpenTypeError _ => b)
      val book = List.foldl addIf (FontBook.default ()) paths
      val hasLm =
        List.exists (fn fi => String.isPrefix "Latin Modern" (#family fi)) (FontBook.faces book)
    in
      (book, hasLm)
    end

  fun memberInt (x : int, xs : int list) : bool =
    List.exists (fn y => y = x) xs

  fun uniqueSvgTagIds (sc : Draw.scene) : Draw.scene =
    let
      val seen : int list ref = ref []
      val nextFrag = ref 100000
      fun freshId (orig : int) : int =
        if not (memberInt (orig, !seen)) then
          (seen := orig :: !seen; orig)
        else
          let val k = !nextFrag in nextFrag := k + 1; k end
      fun walk (n : Draw.node) : Draw.node =
        case n of
          Draw.Tagged {id, role, child} =>
            Draw.Tagged {id = freshId id, role = role, child = walk child}
        | Draw.Group ns => Draw.Group (List.map walk ns)
        | Draw.Transform (m, c) => Draw.Transform (m, walk c)
        | Draw.Clip {contours, rule, child} =>
            Draw.Clip {contours = contours, rule = rule, child = walk child}
        | Draw.Mask {mode, mask, child} =>
            Draw.Mask {mode = mode, mask = walk mask, child = walk child}
        | Draw.Opacity (a, c) => Draw.Opacity (a, walk c)
        | Draw.Blend (bm, c) => Draw.Blend (bm, walk c)
        | Draw.DropShadow {dxPt, dyPt, blurRadiusPt, color, child} =>
            Draw.DropShadow {
              dxPt = dxPt, dyPt = dyPt, blurRadiusPt = blurRadiusPt,
              color = color, child = walk child
            }
        | leaf => leaf
    in
      {
        widthPt = #widthPt sc,
        heightPt = #heightPt sc,
        background = #background sc,
        root = walk (#root sc)
      }
    end

  fun measureMs (f : unit -> 'a) : 'a * real =
    let
      val t0 = Time.now ()
      val r = f ()
      val t1 = Time.now ()
      val us = Real.fromLargeInt (Time.toMicroseconds (Time.- (t1, t0)))
      val ms = us / 1000.0
    in
      (r, if ms < 0.01 then 0.01 else ms)
    end

  fun populateEvents (db : Sqlite.db, n : int) : unit =
    (Sqlite.exec (db, "CREATE TABLE events(id INTEGER PRIMARY KEY, cat INT, ts INT, payload TEXT)");
     Sqlite.withTransaction db SqliteSql.TxImmediate (fn _ =>
       Sqlite.withStmt (db, "INSERT INTO events(id, cat, ts, payload) VALUES (?, ?, ?, ?)") (fn st =>
         let
           fun lp i =
             if i > n then ()
             else
               (Sqlite.bindInt (st, 1, i);
                Sqlite.bindInt (st, 2, i mod 100);
                Sqlite.bindInt (st, 3, i * 13);
                Sqlite.bindText (st, 4, "event_payload_0123456789abcdef");
                ignore (Sqlite.step st);
                Sqlite.reset st;
                lp (i + 1))
         in
           lp 1
         end)))

  fun timePointQueries (db : Sqlite.db, sql : string, iters : int) : real =
    let
      val (_, ms) = measureMs (fn () =>
        Sqlite.withStmt (db, sql) (fn st =>
          let
            fun pull n = case Sqlite.step st of SOME _ => pull (n + 1) | NONE => n
            fun lp (i, acc) =
              if i >= iters then acc
              else
                let
                  val c = i mod 100
                  val () = Sqlite.bindInt (st, 1, c)
                  val cnt = pull 0
                  val () = Sqlite.reset st
                in
                  lp (i + 1, acc + cnt)
                end
          in
            lp (0, 0)
          end))
    in
      ms
    end

  fun eqpDetails (db : Sqlite.db, sql : string) : string =
    String.concatWith "; " (List.map #detail (Sqlite.explainQueryPlan (db, sql)))

  fun runExample (outOpt : string option) : unit =
    withOutputDir (outOpt, fn dir =>
      let
        (* 1. Measure Unindexed SCAN vs Secondary INDEX vs COVERING INDEX scaling *)
        val sizes = [250, 500, 1000, 2000]
        val querySql = "SELECT ts FROM events WHERE cat = ? AND ts >= 0"
        val scanPts : (real * real) list ref = ref []
        val idxPts : (real * real) list ref = ref []
        val covPts : (real * real) list ref = ref []
        val planReport : string list ref = ref []

        val () = List.app (fn n =>
          Sqlite.withMemory (fn db =>
            let
              val () = populateEvents (db, n)
              val eqpScan = eqpDetails (db, querySql)
              val tScan = timePointQueries (db, querySql, 40)

              val () = Sqlite.exec (db, "CREATE INDEX idx_ev_cat ON events(cat); ANALYZE;")
              val eqpIdx = eqpDetails (db, querySql)
              val tIdx = timePointQueries (db, querySql, 40)

              val () = Sqlite.exec (db, "DROP INDEX idx_ev_cat; CREATE INDEX idx_ev_cat_ts ON events(cat, ts); ANALYZE;")
              val eqpCov = eqpDetails (db, querySql)
              val tCov = timePointQueries (db, querySql, 40)

              val fnR = Real.fromInt n
              val () = scanPts := (fnR, tScan) :: !scanPts
              val () = idxPts := (fnR, tIdx) :: !idxPts
              val () = covPts := (fnR, tCov) :: !covPts
              val () =
                if n = 2000 then
                  (need (String.isSubstring "SCAN" eqpScan, "expected SCAN without index: " ^ eqpScan);
                   need (String.isSubstring "INDEX" eqpIdx, "expected INDEX search: " ^ eqpIdx);
                   need (String.isSubstring "COVERING INDEX" eqpCov, "expected COVERING INDEX search: " ^ eqpCov);
                   planReport := [eqpScan, eqpIdx, eqpCov])
                else ()
            in () end)) sizes

        (* 2. B-tree Storage & Freelist Compaction across Initial / Delete-50% / VACUUM *)
        val storDbPath = OS.Path.concat (dir, "storage_profile.db")
        val () = cleanupFiles storDbPath
        fun pageMetrics (db : Sqlite.db) : real * real =
          let
            val pc = Sqlite.colReal (Option.valOf (Sqlite.queryOne (db, "PRAGMA page_count", [])), 0)
            val fc = Sqlite.colReal (Option.valOf (Sqlite.queryOne (db, "PRAGMA freelist_count", [])), 0)
          in
            (pc - fc, fc)
          end
        val (liveInit, freeInit, liveDel, freeDel, liveVac, freeVac) =
          Sqlite.withDb storDbPath (fn db =>
            let
              val () = Sqlite.exec (db, "PRAGMA journal_mode = DELETE; PRAGMA synchronous = OFF;")
              val () = populateEvents (db, 2000)
              val () = Sqlite.exec (db, "CREATE INDEX idx_ev_cat_ts ON events(cat, ts)")
              val (li, fi) = pageMetrics db
              val () = Sqlite.exec (db, "DELETE FROM events WHERE (id % 2) = 0")
              val (ld, fd) = pageMetrics db
              val () = Sqlite.exec (db, "VACUUM")
              val (lv, fv) = pageMetrics db
              val ic = Sqlite.colText (Option.valOf (Sqlite.queryOne (db, "PRAGMA integrity_check", [])), 0)
              val () = need (ic = "ok" andalso fd > 0.0 andalso Real.== (fv, 0.0) andalso lv < ld + fd,
                             "expected freelist on delete and zero freelist after VACUUM")
            in
              (li, fi, ld, fd, lv, fv)
            end)
        val () = cleanupFiles storDbPath

        (* 3. WAL Write Burst & Checkpoint Latency Curves *)
        val burstCounts = [10, 25, 50, 100]
        val walWritePts : (real * real) list ref = ref []
        val walCkptPts : (real * real) list ref = ref []
        val () = List.app (fn commits =>
          let
            val walDbPath = OS.Path.concat (dir, "wal_burst_" ^ Int.toString commits ^ ".db")
            val () = cleanupFiles walDbPath
            val (tBurst, tCkpt) = Sqlite.withDb walDbPath (fn db =>
              let
                val () = Sqlite.exec (db, "PRAGMA journal_mode = WAL; PRAGMA synchronous = OFF; PRAGMA wal_autocheckpoint = 0;")
                val () = Sqlite.exec (db, "CREATE TABLE log(id INTEGER PRIMARY KEY, seq INT, note TEXT)")
                val (_, msW) = measureMs (fn () =>
                  Sqlite.withStmt (db, "INSERT INTO log(seq, note) VALUES (?, ?)") (fn st =>
                    let
                      fun loop c =
                        if c >= commits then ()
                        else
                          (Sqlite.withTransaction db SqliteSql.TxImmediate (fn _ =>
                             let
                               fun ins j =
                                 if j >= 5 then ()
                                 else
                                   (Sqlite.bindInt (st, 1, c * 5 + j);
                                    Sqlite.bindText (st, 2, "wal_frame");
                                    ignore (Sqlite.step st);
                                    Sqlite.reset st;
                                    ins (j + 1))
                             in
                               ins 0
                             end);
                           loop (c + 1))
                    in
                      loop 0
                    end))
                val (_, msC) = measureMs (fn () =>
                  ignore (Sqlite.query (db, "PRAGMA wal_checkpoint(TRUNCATE)", [])))
              in
                (msW, msC)
              end)
            val () = cleanupFiles walDbPath
          in
            walWritePts := (Real.fromInt commits, tBurst) :: !walWritePts;
            walCkptPts := (Real.fromInt commits, tCkpt) :: !walCkptPts
          end) burstCounts

        (* 4. Compose 2x2 Publication-Grade Figure via lib/plot *)
        val (book, hasLm) = loadPublicationBook ()
        val cBlue = Vector.sub (ColorPalette.okabeIto, 4)
        val cOrange = Vector.sub (ColorPalette.okabeIto, 0)
        val cGreen = Vector.sub (ColorPalette.okabeIto, 2)
        val cVerm = Vector.sub (ColorPalette.okabeIto, 5)
        val theme = PlotTheme.publication

        val scanVec = Vector.fromList (List.rev (!scanPts))
        val idxVec = Vector.fromList (List.rev (!idxPts))
        val covVec = Vector.fromList (List.rev (!covPts))
        val maxScaleY =
          Vector.foldl (fn ((_, y), m) => Real.max (m, y)) 1.0
            (Vector.concat [scanVec, idxVec, covVec])

        val panel1 =
          Plot.single (
            Plot.withTheme theme (
              Plot.withSizePt (280.0, 195.0) (
                Plot.withTitle "Query Scaling (40x Lookups)" (
                  Plot.withXLabel "Table Rows (N)" (
                    Plot.withYLabel "Elapsed (ms)" (
                      Plot.withYLim (0.0, maxScaleY * 1.18) (
                        Plot.withLegend Plot.LegendTopLeft (
                          Plot.plot2d [
                            Plot.withLabel "Table SCAN" (
                              Plot.withColor cVerm (Plot.withLineWidth 1.8 (Plot.line scanVec))),
                            Plot.withLabel "Secondary INDEX" (
                              Plot.withColor cBlue (Plot.withLineWidth 1.8 (Plot.line idxVec))),
                            Plot.withLabel "COVERING INDEX" (
                              Plot.withColor cGreen (Plot.withLineWidth 1.8 (Plot.line covVec)))
                          ]))))))))

        val storGroups = [
          ("Initial", [("Active Pages", liveInit), ("Freelist Pages", freeInit)]),
          ("Delete 50%", [("Active Pages", liveDel), ("Freelist Pages", freeDel)]),
          ("VACUUM", [("Active Pages", liveVac), ("Freelist Pages", freeVac)])
        ]
        val maxPages = Real.max (liveInit + freeInit, Real.max (liveDel + freeDel, liveVac))
        val panel2 =
          Plot.single (
            Plot.withTheme theme (
              Plot.withSizePt (280.0, 195.0) (
                Plot.withTitle "B-Tree Storage & VACUUM Compaction" (
                  Plot.withXLabel "Lifecycle Phase" (
                    Plot.withYLabel "Pages (4 KiB)" (
                      Plot.withYLim (0.0, maxPages * 1.2) (
                        Plot.withLegend Plot.LegendTopRight (
                          Plot.plot2d [Plot.groupedBar storGroups]))))))))

        val walWVec = Vector.fromList (List.rev (!walWritePts))
        val walCVec = Vector.fromList (List.rev (!walCkptPts))
        val maxWalY =
          Vector.foldl (fn ((_, y), m) => Real.max (m, y)) 1.0
            (Vector.concat [walWVec, walCVec])
        val panel3 =
          Plot.single (
            Plot.withTheme theme (
              Plot.withSizePt (280.0, 195.0) (
                Plot.withTitle "WAL Burst & Checkpoint Latency" (
                  Plot.withXLabel "Commits (5 rows each)" (
                    Plot.withYLabel "Elapsed (ms)" (
                      Plot.withYLim (0.0, maxWalY * 1.2) (
                        Plot.withLegend Plot.LegendTopLeft (
                          Plot.plot2d [
                            Plot.withLabel "WAL Commits" (
                              Plot.withColor cBlue (Plot.withLineWidth 1.8 (Plot.line walWVec))),
                            Plot.withLabel "TRUNCATE Ckpt" (
                              Plot.withColor cOrange (Plot.withLineWidth 1.8 (Plot.line walCVec)))
                          ]))))))))

        val (_, lastScanMs) = List.hd (!scanPts)
        val (_, lastIdxMs) = List.hd (!idxPts)
        val (_, lastCovMs) = List.hd (!covPts)
        val planGroups = [
          ("SCAN", [("Elapsed ms", lastScanMs)]),
          ("INDEX", [("Elapsed ms", lastIdxMs)]),
          ("COVERING", [("Elapsed ms", lastCovMs)])
        ]
        val panel4 =
          Plot.single (
            Plot.withTheme theme (
              Plot.withSizePt (280.0, 195.0) (
                Plot.withTitle "Access Path Comparison (N=2000)" (
                  Plot.withXLabel "Planner Access Path" (
                    Plot.withYLabel "40 Queries (ms)" (
                      Plot.withYLim (0.0, Real.max (lastScanMs, Real.max (lastIdxMs, lastCovMs)) * 1.2) (
                        Plot.plot2d [Plot.groupedBar planGroups])))))))

        val figure = Plot.grid {rows = 2, cols = 2, gapPt = 14.0} [panel1, panel2, panel3, panel4]
        val cf = Plot.compile book figure
        val () = need (Vector.length (#panels2d cf) = 4, "expected 4 panels in compiled figure")

        (* Render PNG, SVG 2, and PDF 2.0 and validate all 3 *)
        val rasterImg = Plot.toImage (book, {dpi = 72.0, supersample = 1}) figure
        val imgW = Image.width rasterImg
        val imgH = Image.height rasterImg
        val pngBytes = Png.encode rasterImg
        val pngHdr = Png.inspectHeader pngBytes
        val () = need (#width pngHdr = imgW andalso #height pngHdr = imgH, "PNG header mismatch")

        val drawScene = Plot.toDraw book figure
        val svgDoc = SvgDraw.fromDraw (uniqueSvgTagIds drawScene)
        val svgDiags = SvgValidate.validate Svg.Svg2 svgDoc
        val () = need (SvgValidate.isValid Svg.Svg2 svgDoc andalso List.null svgDiags,
                       "SVG 2 validation failed")
        val svgText = Svg.toString svgDoc

        val pdfOpts : PdfDraw.options = {
          version = Pdf.Pdf2_0,
          title = SOME "SQLite Query Plan and Storage Visualization",
          author = SOME "Rune SQLite Example",
          embedOutlineFallback = false
        }
        val pdfBytes = PdfDraw.fromDrawBytes (book, pdfOpts) drawScene
        val () = need (hasAsciiPrefix (pdfBytes, "%PDF-2.0"), "missing %PDF-2.0 header")
        val pdfDoc = Pdf.parse pdfBytes
        val pdfDiags = PdfValidate.validate PdfValidate.ProfilePdf2_0 pdfDoc
        val () = need (Pdf.version pdfDoc = Pdf.Pdf2_0 andalso Pdf.pageCount pdfDoc = 1
                       andalso List.null pdfDiags,
                       "PDF 2.0 validation failed")

        val pPng = OS.Path.concat (dir, "sqlite_viz.png")
        val pSvg = OS.Path.concat (dir, "sqlite_viz.svg")
        val pPdf = OS.Path.concat (dir, "sqlite_viz.pdf")
        val pTxt = OS.Path.concat (dir, "sqlite_viz.txt")
        val () = writeBytes (pPng, pngBytes)
        val () = writeText (pSvg, svgText)
        val () = writeBytes (pPdf, pdfBytes)

        val summary =
          "SQLite Query Plan and Storage Visualization\n" ^
          "  plans (N=2000): " ^ String.concatWith " | " (!planReport) ^ "\n" ^
          "  scaling (N=2000): scan=" ^ fmt2 lastScanMs ^ "ms idx=" ^ fmt2 lastIdxMs ^
          "ms cov=" ^ fmt2 lastCovMs ^ "ms\n" ^
          "  storage (pages): init=" ^ fmt2 liveInit ^ "(free=" ^ fmt2 freeInit ^
          ") del50=" ^ fmt2 liveDel ^ "(free=" ^ fmt2 freeDel ^
          ") vacuum=" ^ fmt2 liveVac ^ "(free=" ^ fmt2 freeVac ^ ")\n" ^
          "  artifacts: latinModern=" ^ Bool.toString hasLm ^
          " png=" ^ Int.toString imgW ^ "x" ^ Int.toString imgH ^ "(" ^ Int.toString (Word8Vector.length pngBytes) ^ "B)" ^
          " svg2=" ^ Int.toString (String.size svgText) ^ "B(diags=0)" ^
          " pdf2=" ^ Int.toString (Word8Vector.length pdfBytes) ^ "B(diags=0)\n"
        val () = writeText (pTxt, summary)
        val () = print summary

        val () =
          case outOpt of
            NONE => ()
          | SOME d => print ("  saved: " ^ d ^ " (sqlite_viz.{png,svg,pdf,txt})\n")
      in
        ()
      end)

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: query_plan_and_storage_viz [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = QueryPlanAndStorageVizExample.main ()
