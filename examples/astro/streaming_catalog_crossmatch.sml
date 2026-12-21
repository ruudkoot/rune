(* Standalone Rune-only example: Constant-memory FitsStream BINTABLE catalog
   writing (with backpatched NAXIS2 + DATASUM/CHECKSUM), chunked streaming
   reads bridged to Rel.t via AstroRel.fitsTableToRel, IVOA VOTable BINARY2
   round-trip bridged via AstroRel.votableToRel, spherical KD-tree cone search
   & crossMatch (AstroVo), relational AstroRel.skyJoin, and streaming output
   of the cross-matched catalog back to a checksummed FITS BINTABLE.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure StreamingCatalogCrossmatchExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("streaming_catalog_crossmatch failed: " ^ msg)

  fun fmtFix (n : int, x : real) : string =
    if not (Real.isFinite x) then
      if x > 0.0 then "inf" else if x < 0.0 then "-inf" else "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME n)) (~x)
    else Real.fmt (StringCvt.FIX (SOME n)) x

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

  fun makeSpec (name, ct, rep, unitOpt) : FitsTable.column_spec = {
    name = name,
    colType = ct,
    repeat = rep,
    tdim = NONE,
    unit = unitOpt,
    tscale = NONE,
    tzero = NONE,
    tnull = NONE,
    tdisp = NONE,
    comment = NONE
  }

  fun synthChunk (specs : FitsTable.column_spec list, startIdx : int, count : int) : FitsTable.t =
    let
      val spId = List.nth (specs, 0)
      val spRa = List.nth (specs, 1)
      val spDec = List.nth (specs, 2)
      val spMag = List.nth (specs, 3)
      val spCls = List.nth (specs, 4)

      fun coordAt i =
        let
          val fi = Real.fromInt i
          val ra = Real.rem (10.0 + fi * 0.041, 360.0)
          val dec = ~40.0 + 80.0 * Real.rem (fi * 0.00137, 1.0)
          val mag = 12.0 + 9.0 * Real.rem (fi * 0.0731, 1.0)
          val cls = if i mod 5 = 0 then "GALAXY  " else "STAR    "
        in (ra, dec, mag, cls) end

      val cId = {
        spec = spId,
        cells = Vector.tabulate (count, fn k =>
          FitsTable.Int64Cell (Vector.fromList [Int64.fromInt (startIdx + k + 1)]))
      }
      val cRa = {
        spec = spRa,
        cells = Vector.tabulate (count, fn k =>
          let val (ra, _, _, _) = coordAt (startIdx + k)
          in FitsTable.Float64Cell (Vector.fromList [ra]) end)
      }
      val cDec = {
        spec = spDec,
        cells = Vector.tabulate (count, fn k =>
          let val (_, dec, _, _) = coordAt (startIdx + k)
          in FitsTable.Float64Cell (Vector.fromList [dec]) end)
      }
      val cMag = {
        spec = spMag,
        cells = Vector.tabulate (count, fn k =>
          let val (_, _, mag, _) = coordAt (startIdx + k)
          in FitsTable.Float32Cell (Vector.fromList [mag]) end)
      }
      val cCls = {
        spec = spCls,
        cells = Vector.tabulate (count, fn k =>
          let val (_, _, _, cls) = coordAt (startIdx + k)
          in FitsTable.AsciiCell cls end)
      }
    in
      FitsTable.fromColumns [cId, cRa, cDec, cMag, cCls]
    end

  fun runExample (outOpt : string option) : unit =
    let
      val totalRowsA = 8000
      val chunkSize = 1000
      val numChunks = totalRowsA div chunkSize

      val schemaA = [
        makeSpec ("OBJ_ID", FitsTable.ColInt64, FitsTable.Fixed 1, NONE),
        makeSpec ("RA_DEG", FitsTable.ColFloat64, FitsTable.Fixed 1, SOME "deg"),
        makeSpec ("DEC_DEG", FitsTable.ColFloat64, FitsTable.Fixed 1, SOME "deg"),
        makeSpec ("MAG_G", FitsTable.ColFloat32, FitsTable.Fixed 1, SOME "mag"),
        makeSpec ("CLASS", FitsTable.ColAscii, FitsTable.Fixed 8, NONE)
      ]

      val writeOpts : Fits.write_options = {writeChecksums = true, gzipOutput = false}
      val readOpts : Fits.read_options = {
        limits = AstroError.defaultLimits,
        strict = true,
        verifyChecksums = true,
        autoGunzip = false,
        decompressTiles = false
      }

      (* Build secondary optical/IR VOTable catalog B overlapping subset of A. *)
      val nRowsB = 400
      val cIdB = {
        spec = makeSpec ("IR_ID", FitsTable.ColInt64, FitsTable.Fixed 1, NONE),
        cells = Vector.tabulate (nRowsB, fn j =>
          FitsTable.Int64Cell (Vector.fromList [Int64.fromInt (50000 + j)]))
      }
      val cRaB = {
        spec = makeSpec ("RA_IR", FitsTable.ColFloat64, FitsTable.Fixed 1, SOME "deg"),
        cells = Vector.tabulate (nRowsB, fn j =>
          let
            val srcIdx = if j < 250 then j * 31 else 9000 + j
            val fi = Real.fromInt srcIdx
            val jitter = 0.0004 * Math.sin (Real.fromInt j) (* ~1.4 arcsec *)
            val ra = Real.rem (10.0 + fi * 0.041 + jitter, 360.0)
          in
            FitsTable.Float64Cell (Vector.fromList [ra])
          end)
      }
      val cDecB = {
        spec = makeSpec ("DEC_IR", FitsTable.ColFloat64, FitsTable.Fixed 1, SOME "deg"),
        cells = Vector.tabulate (nRowsB, fn j =>
          let
            val srcIdx = if j < 250 then j * 31 else 9000 + j
            val fi = Real.fromInt srcIdx
            val jitter = 0.0003 * Math.cos (Real.fromInt j)
            val dec = ~40.0 + 80.0 * Real.rem (fi * 0.00137, 1.0) + jitter
          in
            FitsTable.Float64Cell (Vector.fromList [dec])
          end)
      }
      val cFluxIr = {
        spec = makeSpec ("FLUX_W1_MJY", FitsTable.ColFloat64, FitsTable.Fixed 1, SOME "mJy"),
        cells = Vector.tabulate (nRowsB, fn j =>
          FitsTable.Float64Cell (Vector.fromList [1.25 + 0.05 * Real.fromInt (j mod 40)]))
      }
      val tblB = FitsTable.fromColumns [cIdB, cRaB, cDecB, cFluxIr]
      val coosysIcrs : AstroVo.votable_coosys = {
        id = "ICRS_J2000",
        system = "ICRS",
        equinox = SOME "J2000",
        epoch = SOME "J2000"
      }
      val voTbl0 = AstroVo.fromFitsTable {
        name = SOME "WISE_SUBSET",
        coosys = [coosysIcrs],
        table = tblB
      }
      val voDoc0 : AstroVo.votable_doc = {
        version = "1.4",
        description = SOME "Infrared follow-up catalog",
        tables = [voTbl0]
      }
      val voXml = AstroVo.toVotableXml AstroVo.VoBinary2 voDoc0
      val voDoc1 = AstroVo.parseVotable AstroError.defaultLimits voXml
      val () = need (List.length (#tables voDoc1) = 1, "VOTable round-trip table count")
      val relB = AstroRel.votableToRel (List.hd (#tables voDoc1))
      val () = need (Rel.nrows relB = nRowsB, "VOTable -> Rel row count mismatch")

      val (streamedRows, brightCount, coneCount, crossCount, joinedCount, szA, szOut) =
        withOutputDir (outOpt, fn dir =>
          let
            val pathA = OS.Path.concat (dir, "survey_a.fits")
            val pathOut = OS.Path.concat (dir, "crossmatched.fits")

            (* 1. Stream-write 8,000-row FITS BINTABLE catalog A in 1,000-row chunks. *)
            val sinkA = ByteSink.toFile pathA
            val wA = FitsStream.openWriter writeOpts sinkA
            val () =
              (FitsStream.writePrimaryEmpty (wA, Fits.emptyHeader);
               let
                 val tsA = FitsStream.beginBinTable {
                   writer = wA,
                   extname = SOME "SURVEY_A",
                   header = Fits.emptyHeader,
                   schema = schemaA,
                   expectedRows = NONE
                 }
                 fun writeLoop k =
                   if k >= numChunks then ()
                   else (
                     FitsStream.writeTableChunk (tsA, synthChunk (schemaA, k * chunkSize, chunkSize));
                     writeLoop (k + 1)
                   )
               in
                 writeLoop 0;
                 FitsStream.finishBinTable tsA
               end;
               FitsStream.closeWriter wA;
               ByteSink.close sinkA)
              handle ex => (ByteSink.close sinkA handle _ => (); raise ex)

            (* 2. Stream-read catalog A chunk-by-chunk, convert each to Rel.t, and filter bright sources. *)
            val srcA = ByteSource.fromFile pathA
            val rA = FitsStream.openReader readOpts srcA
            val chunksAcc : Rel.t list ref = ref []
            val totalRead = ref 0
            val magCol = RelCol.real "MAG_G"
            val () =
              (FitsStream.streamTableRows {reader = rA, hduIndex = 1, chunkRows = chunkSize}
                 (fn (_, chunkTbl) =>
                   let
                     val () = totalRead := !totalRead + FitsTable.nrows chunkTbl
                     val relChunk = AstroRel.fitsTableToRel chunkTbl
                     val brightChunk = Rel.select (RelExpr.lt (RelExpr.col magCol, RelExpr.litReal 17.5)) relChunk
                   in
                     if Rel.nrows brightChunk > 0 then
                       chunksAcc := brightChunk :: !chunksAcc
                     else ()
                   end);
               FitsStream.closeReader rA;
               ByteSource.close srcA)
              handle ex => (FitsStream.closeReader rA handle _ => (); ByteSource.close srcA handle _ => (); raise ex)

            val () = need (!totalRead = totalRowsA, "streamed row count mismatch")
            val relBrightA =
              if List.null (!chunksAcc) then raise Fail "no bright sources selected"
              else Rel.materialize (Rel.concat (List.rev (!chunksAcc)))
            val nBright = Rel.nrows relBrightA

            (* 3. Spherical KD-tree cone search & crossMatch via AstroVo. *)
            val colRaA = RelCol.real "RA_DEG"
            val colDecA = RelCol.real "DEC_DEG"
            val colIdA = RelCol.int64 "OBJ_ID"
            val raVecA = Rel.getCol colRaA relBrightA
            val decVecA = Rel.getCol colDecA relBrightA
            val idVecA = Rel.getCol colIdA relBrightA
            val coordsA = Vector.tabulate (nBright, fn i =>
              AstroFrame.icrsDeg (Vector.sub (raVecA, i), Vector.sub (decVecA, i)))
            val skyIdx = AstroVo.buildSkyIndex (Vector.tabulate (nBright, fn i =>
              (Vector.sub (coordsA, i), Vector.sub (idVecA, i))))
            val coneHits = AstroVo.coneSearch skyIdx {
              center = Vector.sub (coordsA, 0),
              radius = AstroConst.deg 5.0
            }
            val () = need (not (List.null coneHits), "expected at least 1 cone hit")

            val colRaB = RelCol.real "RA_IR"
            val colDecB = RelCol.real "DEC_IR"
            val raVecB = Rel.getCol colRaB relB
            val decVecB = Rel.getCol colDecB relB
            val coordsB = Vector.tabulate (nRowsB, fn j =>
              AstroFrame.icrsDeg (Vector.sub (raVecB, j), Vector.sub (decVecB, j)))
            val voMatches = AstroVo.crossMatch {
              catA = coordsA,
              catB = coordsB,
              maxSep = AstroConst.arcsec 5.0
            }

            (* 4. Relational AstroRel.skyJoin and streaming FITS BINTABLE output. *)
            val sepCol = RelCol.real "SEP_ARCSEC"
            val joinedRel = AstroRel.skyJoin {
              left = relBrightA,
              right = relB,
              leftRa = colRaA,
              leftDec = colDecA,
              rightRa = colRaB,
              rightDec = colDecB,
              maxSep = AstroConst.arcsec 5.0,
              sepCol = sepCol
            }
            val nJoined = Rel.nrows joinedRel
            val () = need (nJoined = Vector.length voMatches andalso nJoined > 50,
                           "skyJoin vs AstroVo.crossMatch count mismatch")

            val joinedFitsTbl = AstroRel.relToFitsTable joinedRel
            val sinkOut = ByteSink.toFile pathOut
            val wOut = FitsStream.openWriter writeOpts sinkOut
            val () =
              (FitsStream.writePrimaryEmpty (wOut, Fits.emptyHeader);
               let
                 val tsOut = FitsStream.beginBinTable {
                   writer = wOut,
                   extname = SOME "CROSSMATCH",
                   header = Fits.emptyHeader,
                   schema = FitsTable.schema joinedFitsTbl,
                   expectedRows = SOME nJoined
                 }
               in
                 FitsStream.writeTableChunk (tsOut, joinedFitsTbl);
                 FitsStream.finishBinTable tsOut
               end;
               FitsStream.closeWriter wOut;
               ByteSink.close sinkOut)
              handle ex => (ByteSink.close sinkOut handle _ => (); raise ex)

            val docBack = Fits.readFile readOpts pathOut
            val () = need (Vector.length docBack = 2, "crossmatched FITS HDU count")
            val tblBack =
              case #data (Vector.sub (docBack, 1)) of
                Fits.TableData t => t
              | _ => raise Fail "expected TableData in crossmatched FITS"
            val () = need (FitsTable.nrows tblBack = nJoined, "crossmatched FITS row count mismatch")

            val sA = Position.toInt (OS.FileSys.fileSize pathA)
            val sOut = Position.toInt (OS.FileSys.fileSize pathOut)
            val () = need (sA > 0 andalso sOut > 0, "empty output FITS file")
          in
            (!totalRead, nBright, List.length coneHits, Vector.length voMatches, nJoined, sA, sOut)
          end)
    in
      print "Streaming FITS Catalog & Relational Spherical Cross-Match Example\n";
      print ("  streamedRows=" ^ Int.toString streamedRows ^
             " brightFiltered=" ^ Int.toString brightCount ^
             " votableRows=" ^ Int.toString nRowsB ^ "\n");
      print ("  coneHits(5deg)=" ^ Int.toString coneCount ^
             " crossMatches(5arcsec)=" ^ Int.toString crossCount ^
             " skyJoinRows=" ^ Int.toString joinedCount ^ "\n");
      print ("  artifacts: surveyAFits=" ^ Int.toString szA ^
             "B crossmatchedFits=" ^ Int.toString szOut ^ "B\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  saved: " ^ dir ^ " (survey_a.fits, crossmatched.fits)\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: streaming_catalog_crossmatch [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = StreamingCatalogCrossmatchExample.main ()
