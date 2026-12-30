(* libraries: test/unit calendar relation astro astro/io astro/relation *)
(* Unit tests for AstroRel (FitsTable/VOTable/AstroPhot <-> Rel.t, DateTime/
   CivilDate columns, and skyJoin including RA=0/360 wrap, nulls, and
   colliding column names). *)
structure AstroRelTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun wrapDiag (f : unit -> unit) : unit =
    f ()
    handle AstroError.Error e => Expect.fail (AstroError.format e)

  fun colSpec (name, ct, rep, tnull) : FitsTable.column_spec = {
    name = name,
    colType = ct,
    repeat = rep,
    tdim = NONE,
    unit = NONE,
    tscale = NONE,
    tzero = NONE,
    tnull = tnull,
    tdisp = NONE,
    comment = NONE
  }

  fun testFitsAndVotableRoundTrip () =
    let
      val tbl = FitsTable.fromColumns [
        {spec = colSpec ("ID", FitsTable.ColInt32, FitsTable.Fixed 1, NONE),
         cells = Vector.fromList [
           FitsTable.Int32Cell (Vector.fromList [Int32.fromInt 1]),
           FitsTable.Int32Cell (Vector.fromList [Int32.fromInt 2])
         ]},
        {spec = colSpec ("NAME", FitsTable.ColAscii, FitsTable.Fixed 8, NONE),
         cells = Vector.fromList [
           FitsTable.AsciiCell "StarA   ",
           FitsTable.AsciiCell "StarB   "
         ]},
        {spec = colSpec ("FLUX", FitsTable.ColFloat64, FitsTable.Fixed 1, NONE),
         cells = Vector.fromList [
           FitsTable.Float64Cell (Vector.fromList [123.5]),
           FitsTable.NullCell
         ]},
        {spec = colSpec ("VALID", FitsTable.ColLogical, FitsTable.Fixed 1, NONE),
         cells = Vector.fromList [
           FitsTable.LogicalCell (Vector.fromList [true]),
           FitsTable.LogicalCell (Vector.fromList [false])
         ]}
      ]
      val rFromFits = AstroRel.fitsTableToRel tbl
      val tblBack = AstroRel.relToFitsTable rFromFits
      val fluxBack = FitsTable.getReals (tblBack, "FLUX")

      val vt = AstroVo.fromFitsTable {name = SOME "CAT", coosys = [], table = tbl}
      val rFromVo = AstroRel.votableToRel vt
      val vtBack = AstroRel.relToVotable {name = SOME "CAT2", coosys = [], rel = rFromVo}

      (* DateTime.instant and CivilDate.t columns round-trip through relToFitsTable / relToVotable *)
      val cId = RelCol.int "obs_id"
      val cDate = RelCol.date "obs_date"
      val cInst = RelCol.instant "obs_utc"
      val d1 = CivilDate.fromYmd {year = 2024, month = 6, day = 15}
      val d2 = CivilDate.fromYmd {year = 2024, month = 6, day = 16}
      val t1 = DateTime.instantFromUtcPlain (DateTime.makePlain (d1, TimeOfDay.noon))
      val t2 = DateTime.instantFromUtcPlain (DateTime.makePlain (d2, TimeOfDay.midnight))
      val rCal = Rel.fromColumns [
        RelCol.fromVector cId (Vector.fromList [10, 20]),
        RelCol.fromVector cDate (Vector.fromList [d1, d2]),
        RelCol.fromVector cInst (Vector.fromList [t1, t2])
      ]
      val fitsCal = AstroRel.relToFitsTable rCal
      val voCal = AstroRel.relToVotable {name = SOME "CAL", coosys = [], rel = rCal}
      val rCalFromFits = AstroRel.fitsTableToRel fitsCal
      val rCalFromVo = AstroRel.votableToRel voCal
    in
      check ("fitsTableToRel <-> relToFitsTable preserves rows, cols, and nulls",
        Rel.nrows rFromFits = 2 andalso Rel.ncols rFromFits = 4
        andalso FitsTable.nrows tblBack = 2
        andalso (case Vector.sub (fluxBack, 0) of SOME x => approx (1.0e~9, x, 123.5) | NONE => false)
        andalso (case Vector.sub (fluxBack, 1) of NONE => true | SOME _ => false));
      check ("votableToRel <-> relToVotable round-trip",
        Rel.nrows rFromVo = 2 andalso FitsTable.nrows (#data vtBack) = 2);
      check ("DateTime.instant and CivilDate.t columns convert to FITS and VOTable",
        FitsTable.nrows fitsCal = 2 andalso FitsTable.ncols fitsCal = 3
        andalso FitsTable.nrows (#data voCal) = 2
        andalso Rel.nrows rCalFromFits = 2 andalso Rel.nrows rCalFromVo = 2)
    end

  fun testSourcesToRelAndSkyJoin () =
    let
      val img = FitsArray.fromReals2d {width = 32, height = 32, bitpix = FitsArray.F64} (fn (x, y) =>
        let val dx = Real.fromInt x - 16.0 val dy = Real.fromInt y - 16.0
        in 1000.0 * Math.exp (~0.2 * (dx * dx + dy * dy)) end)
      val {sources, ...} = AstroPhot.detectSources {
        threshold = 10.0, minArea = 3, connectivity = 8,
        deblendLevels = 0, deblendContrast = 0.005, limits = AstroLimits.default
      } {image = AstroIo.fitsArrayToImage2d img, rmsOpt = NONE, maskOpt = NONE}
      val rSrc = AstroRel.sourcesToRel sources

      (* skyJoin with RA = 0/360 wraparound, nulls, and colliding column names ("id", "mag") *)
      val lId = RelCol.int "id"
      val lRa = RelCol.real "ra"
      val lDec = RelCol.real "dec"
      val lMag = RelCol.real "mag"
      val rId = RelCol.int "id"
      val rRa = RelCol.real "ra"
      val rDec = RelCol.real "dec"
      val rMag = RelCol.real "mag"
      val sepCol = RelCol.real "sep_arcsec"

      val leftRel = Rel.fromColumns [
        RelCol.fromVector lId (Vector.fromList [1, 2, 3]),
        RelCol.fromOptVector lRa (Vector.fromList [SOME 359.9995, SOME 120.0, NONE]),
        RelCol.fromOptVector lDec (Vector.fromList [SOME 10.0, SOME ~25.0, SOME 0.0]),
        RelCol.fromVector lMag (Vector.fromList [12.1, 14.5, 16.0])
      ]
      val rightRel = Rel.fromColumns [
        RelCol.fromVector rId (Vector.fromList [101, 102, 103]),
        RelCol.fromOptVector rRa (Vector.fromList [SOME 0.0005, SOME 120.5, NONE]),
        RelCol.fromOptVector rDec (Vector.fromList [SOME 10.0, SOME ~25.0, SOME 0.0]),
        RelCol.fromVector rMag (Vector.fromList [12.2, 14.6, 16.1])
      ]
      val joined = AstroRel.skyJoin {
        left = leftRel,
        right = rightRel,
        leftRa = lRa,
        leftDec = lDec,
        rightRa = rRa,
        rightDec = rDec,
        maxSep = AstroConst.arcsec 10.0,
        sepCol = sepCol
      }
      val seps = Rel.getCol sepCol joined
    in
      check ("sourcesToRel produces 14 expected columns",
        Rel.nrows rSrc = Vector.length sources andalso Rel.ncols rSrc = 14
        andalso Rel.hasCol (rSrc, "id") andalso Rel.hasCol (rSrc, "kron_r") andalso Rel.hasCol (rSrc, "flags"));
      check ("skyJoin matches across RA=0/360 wrap, skips nulls, and resolves colliding column names",
        Rel.nrows joined = 1
        andalso Vector.length seps = 1
        andalso approx (0.2, Vector.sub (seps, 0), 3.6 * Math.cos (10.0 * AstroConst.degToRad))
        andalso Rel.ncols joined >= 7);

      (* Audit regressions: keyed relations, existing *_right column collision, empty catalogs, O(N) TNULL *)
      let
        val keyedLeft = Rel.fromColumnsWithKey [RelCol.any lId] [
          RelCol.fromVector lId (Vector.fromList [1, 2]),
          RelCol.fromVector lRa (Vector.fromList [10.0, 20.0]),
          RelCol.fromVector lDec (Vector.fromList [5.0, ~5.0])
        ]
        val rIdRight = RelCol.int "id_right"
        val keyedRight = Rel.fromColumnsWithKey [RelCol.any rId] [
          RelCol.fromVector rId (Vector.fromList [101, 102]),
          RelCol.fromVector rIdRight (Vector.fromList [777, 888]),
          RelCol.fromVector rRa (Vector.fromList [10.0005, 50.0]),
          RelCol.fromVector rDec (Vector.fromList [5.0, 0.0])
        ]
        val keyedJoined = AstroRel.skyJoin {
          left = keyedLeft,
          right = keyedRight,
          leftRa = lRa,
          leftDec = lDec,
          rightRa = rRa,
          rightDec = rDec,
          maxSep = AstroConst.arcsec 10.0,
          sepCol = sepCol
        }
        val emptyRight = Rel.fromColumns [
          RelCol.fromVector rId (Vector.fromList []),
          RelCol.fromVector rRa (Vector.fromList []),
          RelCol.fromVector rDec (Vector.fromList [])
        ]
        val emptyJoined = AstroRel.skyJoin {
          left = keyedLeft,
          right = emptyRight,
          leftRa = lRa,
          leftDec = lDec,
          rightRa = rRa,
          rightDec = rDec,
          maxSep = AstroConst.arcsec 10.0,
          sepCol = sepCol
        }
        (* Pigeonhole TNULL selection when all presets and -2..-20 are used *)
        val cNullInt = RelCol.int "k"
        val presetVals = [
          SOME ~2147483648, SOME ~2147483647, SOME ~999999, SOME ~1, SOME 2147483647, NONE
        ] @ List.tabulate (25, fn i => SOME (~(i + 2)))
        val rTnull = Rel.fromColumns [RelCol.fromOptVector cNullInt (Vector.fromList presetVals)]
        val ftTnull = AstroRel.relToFitsTable rTnull
        val rTnullBack = AstroRel.fitsTableToRel ftTnull
        val kBack = Rel.getColOpt (RelCol.int64 "k") rTnullBack
      in
        check ("skyJoin succeeds on relations with declared candidate keys and existing *_right column",
          Rel.nrows keyedJoined = 1
          andalso Rel.hasCol (keyedJoined, "id")
          andalso Rel.hasCol (keyedJoined, "id_right")
          andalso Rel.hasCol (keyedJoined, "id_right_2")
          andalso Vector.sub (Rel.getCol rIdRight keyedJoined, 0) = 777
          andalso Vector.sub (Rel.getCol (RelCol.int "id_right_2") keyedJoined, 0) = 101);
        check ("skyJoin on empty right catalog returns 0 rows with full output schema",
          Rel.nrows emptyJoined = 0 andalso Rel.hasCol (emptyJoined, "sep_arcsec"));
        check ("relToFitsTable chooses unused pigeonhole TNULL sentinel and round-trips nulls",
          Vector.length kBack = List.length presetVals
          andalso (case Vector.sub (kBack, 5) of NONE => true | SOME _ => false)
          andalso (case Vector.sub (kBack, 0) of SOME v => v = Int64.fromInt ~2147483648 | NONE => false));
        Expect.raises ("skyJoin rejects negative maxSep",
          fn AstroError.Error {code = AstroError.InvalidArgument, ...} => true | _ => false,
          fn () => AstroRel.skyJoin {
            left = keyedLeft, right = keyedRight,
            leftRa = lRa, leftDec = lDec, rightRa = rRa, rightDec = rDec,
            maxSep = AstroConst.arcsec ~1.0, sepCol = sepCol
          })
      end
    end

  val tests =
    Test.describe "astro/relation"
      [Test.it "fits-and-votable-roundtrip" (fn () => wrapDiag testFitsAndVotableRoundTrip),
       Test.it "sources-and-sky-join" (fn () => wrapDiag testSourcesToRelAndSkyJoin)]
end

structure AstroRelTestsMain =
  Main (struct val name = "astro/relation" val tests = AstroRelTests.tests end)
val () = AstroRelTestsMain.main ()
