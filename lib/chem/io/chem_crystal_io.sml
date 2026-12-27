(* Periodic crystal file I/O codecs: CIF, VASP POSCAR/CONTCAR, and Extended XYZ.

   Implements: CHEM_CRYSTAL_IO *)
structure ChemCrystalIo :> CHEM_CRYSTAL_IO =
struct
  fun isSpace (c : char) : bool =
    c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n"

  fun trim (s : string) : string =
    Substring.string
      (Substring.dropr isSpace (Substring.dropl isSpace (Substring.full s)))

  fun stripTrailingCr (s : string) : string =
    let val n = String.size s
    in
      if n > 0 andalso String.sub (s, n - 1) = #"\r" then
        String.substring (s, 0, n - 1)
      else s
    end

  fun splitLines (s : string) : string list =
    let
      val n = String.size s
      fun go (i, start, acc) =
        if i >= n then
          if start >= n then List.rev acc
          else List.rev (stripTrailingCr (String.substring (s, start, n - start)) :: acc)
        else if String.sub (s, i) = #"\n" then
          let val ln = stripTrailingCr (String.substring (s, start, i - start))
          in go (i + 1, i + 1, ln :: acc)
          end
        else go (i + 1, start, acc)
    in
      go (0, 0, [])
    end

  fun splitFields (s : string) : string list =
    let
      val n = String.size s
      fun skipWs i = if i < n andalso isSpace (String.sub (s, i)) then skipWs (i + 1) else i
      fun takeTok i = if i < n andalso not (isSpace (String.sub (s, i))) then takeTok (i + 1) else i
      fun go (i, acc) =
        let val i0 = skipWs i
        in
          if i0 >= n then List.rev acc
          else
            let val i1 = takeTok i0
            in go (i1, String.substring (s, i0, i1 - i0) :: acc)
            end
        end
    in
      go (0, [])
    end

  fun fmtReal (prec : int, x : real) : string =
    let
      val y = if Real.isFinite x andalso Real.abs x < 0.5e~12 then 0.0 else x
      val s = Real.fmt (StringCvt.FIX (SOME prec)) y
    in
      String.map (fn c => if c = #"~" then #"-" else c) s
    end

  fun parseRealStr (s : string, cat : ChemError.category, code : string, ctx : string) : real =
    let
      val t = String.map (fn c => if c = #"-" then #"~" else c) (trim s)
    in
      case Real.fromString t of
        SOME r =>
          if Real.isFinite r then r
          else ChemError.fail (cat, code, "non-finite real '" ^ s ^ "' in " ^ ctx)
      | NONE =>
          ChemError.fail (cat, code, "invalid real '" ^ s ^ "' in " ^ ctx)
    end

  fun parseIntInfStr (s : string, code : string, ctx : string) : IntInf.int =
    let
      val t = trim s
      val tSml =
        if String.size t > 0 andalso String.sub (t, 0) = #"-" then
          "~" ^ String.substring (t, 1, String.size t - 1)
        else t
    in
      case IntInf.fromString tSml of
        SOME v => v
      | NONE =>
          ChemError.fail (ChemError.Format, code, "invalid integer '" ^ s ^ "' in " ^ ctx)
    end

  fun parseIntStr (s : string, code : string, ctx : string) : int =
    let
      val v = parseIntInfStr (s, code, ctx)
      val maxI = IntInf.fromInt (Option.getOpt (Int.maxInt, 1073741823))
      val minI = IntInf.fromInt (Option.getOpt (Int.minInt, ~1073741824))
    in
      if IntInf.> (v, maxI) orelse IntInf.< (v, minI) then
        ChemError.fail (ChemError.LimitExceeded, code, "integer overflow in " ^ ctx)
      else IntInf.toInt v
    end

  fun validNonSingularCell (c : ChemCrystal.cell) : bool =
    let
      fun finiteVec (v : Geom3d.vec3) =
        Real.isFinite (#dx v) andalso Real.isFinite (#dy v) andalso Real.isFinite (#dz v)
      val vol = ChemCrystal.cellVolume c
    in
      finiteVec (#a c) andalso finiteVec (#b c) andalso finiteVec (#c c)
      andalso Real.isFinite vol andalso vol > 1.0e~12
    end

  (* ---- CIF Codec (Built on ChemCif) ---- *)

  fun getRealAny (blk : ChemCif.block, tags : string list) : real option =
    case tags of
      [] => NONE
    | t :: ts =>
        case ChemCif.getReal (blk, t) of
          SOME r => SOME r
        | NONE => getRealAny (blk, ts)

  fun getStringAny (blk : ChemCif.block, tags : string list) : string option =
    case tags of
      [] => NONE
    | t :: ts =>
        case ChemCif.getString (blk, t) of
          SOME s => SOME s
        | NONE => getStringAny (blk, ts)

  fun getIntAny (blk : ChemCif.block, tags : string list) : int option =
    case tags of
      [] => NONE
    | t :: ts =>
        case ChemCif.getInt (blk, t) of
          SOME n => SOME n
        | NONE => getIntAny (blk, ts)

  fun loopColAny (tbl : ChemCif.loop_table, tags : string list) : int option =
    case tags of
      [] => NONE
    | t :: ts =>
        case ChemCif.loopColumnIndex (tbl, t) of
          SOME idx => SOME idx
        | NONE => loopColAny (tbl, ts)

  fun parseCifElementAndCharge (raw : string) : int * real =
    let
      val t = trim raw
      val n = String.size t
      fun isAlpha c = (c >= #"a" andalso c <= #"z") orelse (c >= #"A" andalso c <= #"Z")
      fun isDig c = c >= #"0" andalso c <= #"9"
      fun countAlpha (i, k) =
        if i < n andalso isAlpha (String.sub (t, i)) andalso k < 2 then countAlpha (i + 1, k + 1)
        else k
      val maxAlpha = countAlpha (0, 0)
      val (symStr, restIdx) =
        if maxAlpha >= 2 then
          let val two = String.substring (t, 0, 2)
          in
            case ChemElement.bySymbol two of
              SOME _ => (two, 2)
            | NONE =>
                let val one = String.substring (t, 0, 1)
                in (one, 1)
                end
          end
        else if maxAlpha = 1 then
          (String.substring (t, 0, 1), 1)
        else ("", 0)
      val zNum =
        if symStr = "" then
          ChemError.fail (ChemError.Format, "CRYS-CIF-ELEM",
            "cannot resolve element from CIF atom symbol '" ^ raw ^ "'")
        else if symStr = "D" orelse symStr = "d" orelse symStr = "T" orelse symStr = "t" then 1
        else
          case ChemElement.bySymbol symStr of
            SOME el => #atomicNum el
          | NONE =>
              ChemError.fail (ChemError.Format, "CRYS-CIF-ELEM",
                "unknown element symbol '" ^ symStr ^ "' in CIF site '" ^ raw ^ "'")
      val suffix = String.substring (t, restIdx, n - restIdx)
      val chg =
        if suffix = "+" then 1.0
        else if suffix = "-" then ~1.0
        else
          let
            val sn = String.size suffix
          in
            if sn >= 2 andalso (String.sub (suffix, sn - 1) = #"+" orelse String.sub (suffix, sn - 1) = #"-") then
              let
                val numPart = String.substring (suffix, 0, sn - 1)
                fun allDigits i =
                  if i >= String.size numPart then true
                  else isDig (String.sub (numPart, i)) andalso allDigits (i + 1)
              in
                if String.size numPart > 0 andalso allDigits 0 then
                  let val mag = Real.fromInt (parseIntStr (numPart, "CRYS-CIF-CHG", raw))
                  in if String.sub (suffix, sn - 1) = #"-" then ~mag else mag
                  end
                else 0.0
              end
            else 0.0
          end
    in
      (zNum, chg)
    end

  fun parseCifWith (lim : ChemLimits.limits) (s : string) : ChemCrystal.crystal =
    let
      val () = ChemLimits.validate lim
      val doc = ChemCif.parseWith lim s
      val cellBlocks =
        List.filter (fn blk =>
          Option.isSome (getRealAny (blk, ["_cell_length_a", "_cell.length_a"]))) (#blocks doc)
      val blk =
        case cellBlocks of
          b :: _ => b
        | [] =>
            ChemError.fail (ChemError.Format, "CRYS-CIF-NOCELL",
              "CIF document contains no data block with _cell_length_a")

      fun reqCellReal (tags, name) =
        case getRealAny (blk, tags) of
          SOME r => r
        | NONE =>
            ChemError.fail (ChemError.Format, "CRYS-CIF-CELL",
              "missing required CIF cell tag " ^ name)

      val a = reqCellReal (["_cell_length_a", "_cell.length_a"], "_cell_length_a")
      val b = reqCellReal (["_cell_length_b", "_cell.length_b"], "_cell_length_b")
      val c = reqCellReal (["_cell_length_c", "_cell.length_c"], "_cell_length_c")
      val alpha = Option.getOpt (getRealAny (blk, ["_cell_angle_alpha", "_cell.angle_alpha"]), 90.0)
      val beta  = Option.getOpt (getRealAny (blk, ["_cell_angle_beta", "_cell.angle_beta"]), 90.0)
      val gamma = Option.getOpt (getRealAny (blk, ["_cell_angle_gamma", "_cell.angle_gamma"]), 90.0)

      val cell = ChemCrystal.fromCellParams {
        a = a, b = b, c = c,
        alphaDeg = alpha, betaDeg = beta, gammaDeg = gamma,
        periodic = (true, true, true)
      }

      val symopLoopOpt =
        case ChemCif.findLoop (blk, "_space_group_symop_operation_xyz") of
          SOME t => SOME t
        | NONE =>
            (case ChemCif.findLoop (blk, "_space_group_symop.operation_xyz") of
               SOME t => SOME t
             | NONE =>
                 (case ChemCif.findLoop (blk, "_symmetry_equiv_pos_as_xyz") of
                    SOME t => SOME t
                  | NONE => ChemCif.findLoop (blk, "_symmetry_equiv.pos_as_xyz")))

      val explicitSymOpsOpt : ChemCrystal.symop list option =
        case symopLoopOpt of
          NONE => NONE
        | SOME tbl =>
            (case loopColAny (tbl, [
               "_space_group_symop_operation_xyz",
               "_space_group_symop.operation_xyz",
               "_symmetry_equiv_pos_as_xyz",
               "_symmetry_equiv.pos_as_xyz"
             ]) of
               NONE => NONE
             | SOME col =>
                 let
                   val rows = #rows tbl
                   val () =
                     if List.length rows > #maxSymOps lim then
                       ChemError.fail (ChemError.LimitExceeded, "CRYS-MAX-SYMOPS",
                         "CIF symmetry operation loop exceeds maxSymOps")
                     else ()
                   fun extractRow (row, acc) =
                     let val v = List.nth (row, col)
                     in
                       case ChemCif.valueToString v of
                         SOME expr => ChemCrystal.parseSymOp expr :: acc
                       | NONE => acc
                     end
                   val parsed = List.rev (List.foldl extractRow [] rows)
                 in
                   if List.null parsed then NONE else SOME parsed
                 end)

      val hallStrOpt = getStringAny (blk, [
        "_space_group_name_Hall", "_symmetry_space_group_name_Hall", "_space_group.name_Hall"
      ])
      val hmStrOpt = getStringAny (blk, [
        "_symmetry_space_group_name_H-M", "_space_group_name_H-M_alt",
        "_space_group.name_H-M_full", "_symmetry.space_group_name_H-M"
      ])
      val itNumOpt = getIntAny (blk, [
        "_space_group_IT_number", "_symmetry_Int_Tables_number", "_space_group.IT_number"
      ])

      val sgSymbolOpt =
        case hallStrOpt of
          SOME hs => SOME hs
        | NONE => hmStrOpt

      val sgEntryOpt =
        case hallStrOpt of
          SOME hs =>
            (case ChemCrystal.lookupSpaceGroup {hallNumber = NONE, symbol = SOME hs, number = NONE} of
               SOME e => SOME e
             | NONE => ChemCrystal.lookupSpaceGroup {hallNumber = NONE, symbol = hmStrOpt, number = itNumOpt})
        | NONE =>
            ChemCrystal.lookupSpaceGroup {hallNumber = NONE, symbol = sgSymbolOpt, number = itNumOpt}

      val symOpsToUse : ChemCrystal.symop list option =
        case explicitSymOpsOpt of
          SOME ops => SOME ops
        | NONE => Option.map #ops sgEntryOpt

      val atomLoop =
        case ChemCif.findLoop (blk, "_atom_site_") of
          SOME t => t
        | NONE =>
            (case ChemCif.findLoop (blk, "_atom_site.") of
               SOME t => t
             | NONE =>
                 ChemError.fail (ChemError.Format, "CRYS-CIF-NOATOMS",
                   "CIF block contains no _atom_site loop"))

      val lblCol = loopColAny (atomLoop, ["_atom_site_label", "_atom_site.label"])
      val symCol = loopColAny (atomLoop, ["_atom_site_type_symbol", "_atom_site.type_symbol"])
      val fxCol = loopColAny (atomLoop, ["_atom_site_fract_x", "_atom_site.fract_x"])
      val fyCol = loopColAny (atomLoop, ["_atom_site_fract_y", "_atom_site.fract_y"])
      val fzCol = loopColAny (atomLoop, ["_atom_site_fract_z", "_atom_site.fract_z"])
      val cxCol = loopColAny (atomLoop, ["_atom_site_Cartn_x", "_atom_site.Cartn_x"])
      val cyCol = loopColAny (atomLoop, ["_atom_site_Cartn_y", "_atom_site.Cartn_y"])
      val czCol = loopColAny (atomLoop, ["_atom_site_Cartn_z", "_atom_site.Cartn_z"])
      val occCol = loopColAny (atomLoop, ["_atom_site_occupancy", "_atom_site.occupancy"])
      val chgCol = loopColAny (atomLoop, ["_atom_site_charge", "_atom_site.charge"])

      val useCartn =
        not (Option.isSome fxCol andalso Option.isSome fyCol andalso Option.isSome fzCol)
      val () =
        if useCartn andalso
           not (Option.isSome cxCol andalso Option.isSome cyCol andalso Option.isSome czCol) then
          ChemError.fail (ChemError.Format, "CRYS-CIF-COORDS",
            "CIF _atom_site loop missing fractional and Cartesian coordinates")
        else ()

      val rows = #rows atomLoop
      val () =
        if List.length rows > #maxAtoms lim then
          ChemError.fail (ChemError.LimitExceeded, "CRYS-MAX-ATOMS",
            "CIF _atom_site row count exceeds maxAtoms")
        else ()

      fun parseRow (idx, row) : ChemCrystal.site =
        let
          val rowVec = Vector.fromList row
          fun colOpt cOpt =
            case cOpt of
              SOME c => SOME (Vector.sub (rowVec, c))
            | NONE => NONE
          val lblStr =
            case Option.mapPartial ChemCif.valueToString (colOpt lblCol) of
              SOME s => s
            | NONE => "A" ^ Int.toString (idx + 1)
          val rawElem =
            case Option.mapPartial ChemCif.valueToString (colOpt symCol) of
              SOME s => s
            | NONE => lblStr
          val (zNum, oxChg) = parseCifElementAndCharge rawElem
          val (xCol, yCol, zCol) =
            if useCartn then (valOf cxCol, valOf cyCol, valOf czCol)
            else (valOf fxCol, valOf fyCol, valOf fzCol)
          fun reqCoord (c, axisName) =
            case ChemCif.valueToReal (Vector.sub (rowVec, c)) of
              SOME r =>
                if Real.isFinite r then r
                else ChemError.fail (ChemError.Format, "CRYS-CIF-COORD",
                  "non-finite CIF coordinate " ^ axisName)
            | NONE =>
                ChemError.fail (ChemError.Format, "CRYS-CIF-COORD",
                  "invalid CIF coordinate " ^ axisName)
          val xv = reqCoord (xCol, "x")
          val yv = reqCoord (yCol, "y")
          val zv = reqCoord (zCol, "z")
          val frac =
            if useCartn then ChemCrystal.cartToFrac cell (Geom3d.pt3 (xv, yv, zv))
            else (xv, yv, zv)
          val occ =
            case Option.mapPartial ChemCif.valueToReal (colOpt occCol) of
              SOME r => r
            | NONE => 1.0
          val chg =
            case Option.mapPartial ChemCif.valueToReal (colOpt chgCol) of
              SOME r => r
            | NONE => oxChg
        in
          {atomicNum = zNum, label = lblStr, frac = frac, occupancy = occ, charge = chg}
        end

      fun mapIndexed (_, [], acc) = Vector.fromList (List.rev acc)
        | mapIndexed (i, r :: rs, acc) = mapIndexed (i + 1, rs, parseRow (i, r) :: acc)

      val asymSites = mapIndexed (0, rows, [])
      val sgNameOpt =
        case hmStrOpt of
          SOME s => SOME s
        | NONE => Option.map #symbol sgEntryOpt
      val hallOpt = Option.map #hallNumber sgEntryOpt
      val titleStr =
        case getStringAny (blk, ["_chemical_name_common", "_chemical_formula_structural"]) of
          SOME t => t
        | NONE => #name blk
      val baseCrystal : ChemCrystal.crystal = {
        title = titleStr,
        cell = cell,
        spaceGroup = sgNameOpt,
        hallNumber = hallOpt,
        sites = asymSites
      }
    in
      case symOpsToUse of
        NONE => baseCrystal
      | SOME ops => ChemCrystal.expandSymmetry {limits = lim, tol = 0.01} baseCrystal ops
    end

  fun parseCif (s : string) : ChemCrystal.crystal =
    parseCifWith ChemLimits.defaults s

  fun sanitizeBlockName (s : string) : string =
    let
      val t = trim s
      val clean =
        String.map (fn c =>
          if (c >= #"a" andalso c <= #"z")
             orelse (c >= #"A" andalso c <= #"Z")
             orelse (c >= #"0" andalso c <= #"9")
             orelse c = #"_" orelse c = #"-" then c
          else #"_") t
    in
      if clean = "" then "crystal" else clean
    end

  fun toCif (cryst : ChemCrystal.crystal) : string =
    let
      val cp = ChemCrystal.toCellParams (#cell cryst)
      val vol = ChemCrystal.cellVolume (#cell cryst)
      val sgEntryOpt =
        ChemCrystal.lookupSpaceGroup {
          hallNumber = #hallNumber cryst,
          symbol = #spaceGroup cryst,
          number = NONE
        }
      val sgHm =
        case #spaceGroup cryst of
          SOME s => s
        | NONE =>
            (case sgEntryOpt of
               SOME e => #symbol e
             | NONE => "P 1")
      val sgNum =
        case sgEntryOpt of
          SOME e => #number e
        | NONE => 1
      val symOps =
        case sgEntryOpt of
          SOME e => #ops e
        | NONE => [ChemCrystal.parseSymOp "x, y, z"]
      val symRows =
        List.map (fn op1 => [ChemCif.VScalar (ChemCrystal.formatSymOp op1)]) symOps
      val n = Vector.length (#sites cryst)
      val atomRows =
        List.tabulate (n, fn i =>
          let
            val st = Vector.sub (#sites cryst, i)
            val sym = ChemElement.symbol (#atomicNum st)
            val lbl =
              if trim (#label st) = "" then sym ^ Int.toString (i + 1)
              else #label st
            val (fx, fy, fz) = #frac st
          in
            [
              ChemCif.VScalar lbl,
              ChemCif.VScalar sym,
              ChemCif.VScalar (fmtReal (6, fx)),
              ChemCif.VScalar (fmtReal (6, fy)),
              ChemCif.VScalar (fmtReal (6, fz)),
              ChemCif.VScalar (fmtReal (4, #occupancy st))
            ]
          end)
      val items =
        (if trim (#title cryst) <> "" then
           [ChemCif.TagItem ("_chemical_name_common", ChemCif.VScalar (#title cryst))]
         else []) @ [
        ChemCif.TagItem ("_cell_length_a", ChemCif.VScalar (fmtReal (6, #a cp))),
        ChemCif.TagItem ("_cell_length_b", ChemCif.VScalar (fmtReal (6, #b cp))),
        ChemCif.TagItem ("_cell_length_c", ChemCif.VScalar (fmtReal (6, #c cp))),
        ChemCif.TagItem ("_cell_angle_alpha", ChemCif.VScalar (fmtReal (4, #alphaDeg cp))),
        ChemCif.TagItem ("_cell_angle_beta", ChemCif.VScalar (fmtReal (4, #betaDeg cp))),
        ChemCif.TagItem ("_cell_angle_gamma", ChemCif.VScalar (fmtReal (4, #gammaDeg cp))),
        ChemCif.TagItem ("_cell_volume", ChemCif.VScalar (fmtReal (6, vol))),
        ChemCif.TagItem ("_symmetry_space_group_name_H-M", ChemCif.VScalar sgHm),
        ChemCif.TagItem ("_space_group_IT_number", ChemCif.VScalar (Int.toString sgNum)),
        ChemCif.LoopItem {
          tags = ["_symmetry_equiv_pos_as_xyz"],
          rows = symRows
        },
        ChemCif.LoopItem {
          tags = [
            "_atom_site_label",
            "_atom_site_type_symbol",
            "_atom_site_fract_x",
            "_atom_site_fract_y",
            "_atom_site_fract_z",
            "_atom_site_occupancy"
          ],
          rows = atomRows
        }
      ]
      val doc : ChemCif.cif_doc = {
        version = "1.1",
        blocks = [{
          name = sanitizeBlockName (#title cryst),
          items = items,
          saveFrames = []
        }]
      }
    in
      ChemCif.toString doc
    end

  (* ---- VASP POSCAR / CONTCAR ---- *)

  fun parsePoscar (s : string) : ChemCrystal.crystal =
    let
      val lim = ChemLimits.defaults
      val () =
        if IntInf.> (IntInf.fromInt (String.size s), #maxInputBytes lim) then
          ChemError.fail (ChemError.LimitExceeded, "CRYS-POSCAR-BYTES",
            "POSCAR input exceeds maxInputBytes")
        else ()
      val lines = Vector.fromList (splitLines s)
      val nLines = Vector.length lines
      val () =
        if nLines < 8 then
          ChemError.fail (ChemError.Format, "CRYS-POSCAR-SHORT",
            "POSCAR requires at least 8 lines")
        else ()
      val titleStr = trim (Vector.sub (lines, 0))
      val scaleRaw = parseRealStr (Vector.sub (lines, 1), ChemError.Format, "CRYS-POSCAR-SCALE", "POSCAR scale")
      val () =
        if Real.abs scaleRaw <= 1.0e~12 then
          ChemError.fail (ChemError.Format, "CRYS-POSCAR-SCALE",
            "POSCAR scale factor must be non-zero")
        else ()
      fun parseVecLine idx =
        case splitFields (Vector.sub (lines, idx)) of
          xStr :: yStr :: zStr :: _ =>
            Geom3d.vec3 (
              parseRealStr (xStr, ChemError.Format, "CRYS-POSCAR-VEC", "POSCAR lattice x"),
              parseRealStr (yStr, ChemError.Format, "CRYS-POSCAR-VEC", "POSCAR lattice y"),
              parseRealStr (zStr, ChemError.Format, "CRYS-POSCAR-VEC", "POSCAR lattice z"))
        | _ => ChemError.fail (ChemError.Format, "CRYS-POSCAR-VEC",
            "POSCAR lattice line requires 3 components")
      val a0 = parseVecLine 2
      val b0 = parseVecLine 3
      val c0 = parseVecLine 4
      val scaleFactor =
        if scaleRaw > 0.0 then scaleRaw
        else
          let
            val rawVol = Real.abs (Geom3d.dot3 (a0, Geom3d.cross3 (b0, c0)))
          in
            if not (Real.isFinite rawVol) orelse rawVol <= 1.0e~12 then
              ChemError.fail (ChemError.Symmetry, "CRYS-POSCAR-SING",
                "POSCAR lattice has zero or non-finite volume")
            else Math.pow (Real.abs scaleRaw / rawVol, 1.0 / 3.0)
          end
      val cell : ChemCrystal.cell = {
        a = Geom3d.scale3 (scaleFactor, a0),
        b = Geom3d.scale3 (scaleFactor, b0),
        c = Geom3d.scale3 (scaleFactor, c0),
        periodic = (true, true, true)
      }
      val () =
        if not (Real.isFinite scaleFactor) orelse not (validNonSingularCell cell) then
          ChemError.fail (ChemError.Symmetry, "CRYS-POSCAR-SING",
            "POSCAR lattice is singular or non-finite")
        else ()

      val toks5 = splitFields (Vector.sub (lines, 5))
      fun isIntTok tok =
        let val n = String.size tok
            fun go i = i < n andalso (String.sub (tok, i) >= #"0" andalso String.sub (tok, i) <= #"9")
                       andalso (i + 1 >= n orelse go (i + 1))
        in n > 0 andalso go 0
        end
      val isVasp5 = not (List.null toks5) andalso not (List.all isIntTok toks5)
      val (speciesList, countsList, nextLine) =
        if isVasp5 then
          let
            val toks6 = splitFields (Vector.sub (lines, 6))
            val cnts = List.map (fn t => parseIntStr (t, "CRYS-POSCAR-CNT", "POSCAR atom count")) toks6
          in
            (toks5, cnts, 7)
          end
        else
          let
            val cnts = List.map (fn t => parseIntStr (t, "CRYS-POSCAR-CNT", "POSCAR atom count")) toks5
            val titleToks = splitFields titleStr
          in
            if List.length titleToks = List.length cnts then
              (titleToks, cnts, 6)
            else
              ChemError.fail (ChemError.Format, "CRYS-POSCAR-ELEM",
                "VASP 4 POSCAR without species line requires element symbols in title line")
          end
      val () =
        if List.length speciesList <> List.length countsList orelse List.null countsList then
          ChemError.fail (ChemError.Format, "CRYS-POSCAR-SPECIES",
            "POSCAR species and count lists must be non-empty and match in length")
        else ()
      val totalAtomsInf =
        List.foldl (fn (cnt, acc) =>
          if cnt < 0 then
            ChemError.fail (ChemError.Format, "CRYS-POSCAR-CNT", "negative atom count in POSCAR")
          else IntInf.+ (acc, IntInf.fromInt cnt)) (IntInf.fromInt 0) countsList
      val () =
        if IntInf.> (totalAtomsInf, IntInf.fromInt (#maxAtoms lim)) then
          ChemError.fail (ChemError.LimitExceeded, "CRYS-MAX-ATOMS",
            "POSCAR atom count exceeds maxAtoms")
        else ()
      val totalAtoms = IntInf.toInt totalAtomsInf

      val () =
        if nextLine >= nLines then
          ChemError.fail (ChemError.Format, "CRYS-POSCAR-MODE", "missing POSCAR coordinate mode line")
        else ()
      val lineMode0 = trim (Vector.sub (lines, nextLine))
      val firstChar0 =
        if lineMode0 = "" then #" " else Char.toLower (String.sub (lineMode0, 0))
      val modeLineIdx =
        if firstChar0 = #"s" then nextLine + 1 else nextLine
      val () =
        if modeLineIdx >= nLines then
          ChemError.fail (ChemError.Format, "CRYS-POSCAR-MODE", "missing POSCAR Direct/Cartesian line")
        else ()
      val modeStr = trim (Vector.sub (lines, modeLineIdx))
      val modeChar =
        if modeStr = "" then #" " else Char.toLower (String.sub (modeStr, 0))
      val isDirect =
        if modeChar = #"d" then true
        else if modeChar = #"c" orelse modeChar = #"k" then false
        else
          ChemError.fail (ChemError.Format, "CRYS-POSCAR-MODE",
            "invalid POSCAR coordinate mode '" ^ modeStr ^ "' (expected Direct or Cartesian)")
      val coordStart = modeLineIdx + 1
      val () =
        if coordStart + totalAtoms > nLines then
          ChemError.fail (ChemError.Format, "CRYS-POSCAR-TRUNC",
            "truncated POSCAR coordinate lines")
        else ()

      val expandedZs =
        let
          fun expand ([], [], acc) = List.rev acc
            | expand (sp :: sps, cnt :: cnts, acc) =
                let
                  val zNum =
                    case ChemElement.bySymbol sp of
                      SOME el => #atomicNum el
                    | NONE =>
                        ChemError.fail (ChemError.Format, "CRYS-POSCAR-ELEM",
                          "unknown element symbol '" ^ sp ^ "' in POSCAR")
                  fun rep (0, a) = a
                    | rep (k, a) = rep (k - 1, zNum :: a)
                in
                  expand (sps, cnts, rep (cnt, acc))
                end
            | expand _ = []
        in
          Vector.fromList (expand (speciesList, countsList, []))
        end

      val sites =
        Vector.tabulate (totalAtoms, fn i =>
          let
            val zNum = Vector.sub (expandedZs, i)
            val sym = ChemElement.symbol zNum
            val ln = Vector.sub (lines, coordStart + i)
            val (x, y, z) =
              case splitFields ln of
                xs :: ys :: zs :: _ =>
                  (parseRealStr (xs, ChemError.Format, "CRYS-POSCAR-COORD", "POSCAR x"),
                   parseRealStr (ys, ChemError.Format, "CRYS-POSCAR-COORD", "POSCAR y"),
                   parseRealStr (zs, ChemError.Format, "CRYS-POSCAR-COORD", "POSCAR z"))
              | _ =>
                  ChemError.fail (ChemError.Format, "CRYS-POSCAR-COORD",
                    "POSCAR coordinate line requires 3 numbers")
            val frac =
              if isDirect then (x, y, z)
              else
                let
                  val sx = scaleFactor * x
                  val sy = scaleFactor * y
                  val sz = scaleFactor * z
                in
                  if not (Real.isFinite sx andalso Real.isFinite sy andalso Real.isFinite sz) then
                    ChemError.fail (ChemError.Symmetry, "CRYS-POSCAR-COORD",
                      "scaled POSCAR Cartesian coordinate overflowed")
                  else ChemCrystal.cartToFrac cell (Geom3d.pt3 (sx, sy, sz))
                end
          in
            {
              atomicNum = zNum,
              label = sym ^ Int.toString (i + 1),
              frac = frac,
              occupancy = 1.0,
              charge = 0.0
            }
          end)
    in
      {
        title = titleStr,
        cell = cell,
        spaceGroup = NONE,
        hallNumber = NONE,
        sites = sites
      }
    end

  fun toPoscar {direct : bool} (cryst : ChemCrystal.crystal) : string =
    let
      val cell = #cell cryst
      val buf = CharBuf.new 512
      val titleStr = if trim (#title cryst) = "" then "crystal" else trim (#title cryst)
      fun fmtVec (v : Geom3d.vec3) =
        "  " ^ fmtReal (10, #dx v) ^ " " ^ fmtReal (10, #dy v) ^ " " ^ fmtReal (10, #dz v) ^ "\n"
      val () = CharBuf.pushString (buf, titleStr ^ "\n1.0\n")
      val () = CharBuf.pushString (buf, fmtVec (#a cell))
      val () = CharBuf.pushString (buf, fmtVec (#b cell))
      val () = CharBuf.pushString (buf, fmtVec (#c cell))

      val n = Vector.length (#sites cryst)
      fun groupSites (i, orderRev, groups) =
        if i >= n then (List.rev orderRev, groups)
        else
          let
            val st = Vector.sub (#sites cryst, i)
            val sym = ChemElement.symbol (#atomicNum st)
          in
            case StringMap.find (groups, sym) of
              SOME lst => groupSites (i + 1, orderRev, StringMap.insert (groups, sym, st :: lst))
            | NONE => groupSites (i + 1, sym :: orderRev, StringMap.insert (groups, sym, [st]))
          end
      val (symOrder, groups) = groupSites (0, [], StringMap.empty)
      val groupedPairs =
        List.map (fn sym => (sym, List.rev (valOf (StringMap.find (groups, sym))))) symOrder
      val () =
        if List.null groupedPairs then
          CharBuf.pushString (buf, "\n0\n")
        else
          (CharBuf.pushString (buf,
             String.concatWith " " (List.map #1 groupedPairs) ^ "\n");
           CharBuf.pushString (buf,
             String.concatWith " " (List.map (fn (_, lst) => Int.toString (List.length lst)) groupedPairs) ^ "\n"))
      val () = CharBuf.pushString (buf, if direct then "Direct\n" else "Cartesian\n")
      val () =
        List.app (fn (_, lst) =>
          List.app (fn st =>
            let
              val (c0, c1, c2) =
                if direct then #frac st
                else
                  let val p = ChemCrystal.fracToCart cell (#frac st)
                  in (#x p, #y p, #z p)
                  end
            in
              CharBuf.pushString (buf,
                "  " ^ fmtReal (10, c0) ^ " " ^ fmtReal (10, c1) ^ " " ^ fmtReal (10, c2) ^ "\n")
            end) lst) groupedPairs
    in
      CharBuf.toString buf
    end

  (* ---- Extended XYZ ---- *)

  fun parseExtXyzHeader (line : string) : (string * string) list =
    let
      val n = String.size line
      fun skipWs i = if i < n andalso isSpace (String.sub (line, i)) then skipWs (i + 1) else i
      fun readQuoted (i, buf) =
        if i >= n then (CharBuf.toString buf, i)
        else
          let val c = String.sub (line, i)
          in
            if c = #"\"" then (CharBuf.toString buf, i + 1)
            else if c = #"\\" andalso i + 1 < n then
              (CharBuf.pushChar (buf, String.sub (line, i + 1)); readQuoted (i + 2, buf))
            else (CharBuf.pushChar (buf, c); readQuoted (i + 1, buf))
          end
      fun readWord (i, buf) =
        if i >= n orelse isSpace (String.sub (line, i)) then (CharBuf.toString buf, i)
        else (CharBuf.pushChar (buf, String.sub (line, i)); readWord (i + 1, buf))
      fun loop (i, acc) =
        let val i0 = skipWs i
        in
          if i0 >= n then List.rev acc
          else
            let
              fun findEq j =
                if j >= n orelse isSpace (String.sub (line, j)) then NONE
                else if String.sub (line, j) = #"=" then SOME j
                else findEq (j + 1)
            in
              case findEq i0 of
                NONE =>
                  let val (_, i1) = readWord (i0, CharBuf.new 16)
                  in loop (i1, acc)
                  end
              | SOME eqIdx =>
                  let
                    val key = String.substring (line, i0, eqIdx - i0)
                    val vStart = eqIdx + 1
                    val (valStr, nextI) =
                      if vStart < n andalso String.sub (line, vStart) = #"\"" then
                        readQuoted (vStart + 1, CharBuf.new 32)
                      else readWord (vStart, CharBuf.new 16)
                  in
                    loop (nextI, (key, valStr) :: acc)
                  end
            end
        end
    in
      loop (0, [])
    end

  fun parsePbcFlag (s : string) : bool =
    let val l = String.map Char.toLower (trim s)
    in
      l = "t" orelse l = "true" orelse l = "1"
    end

  fun parseExtXyz (s : string) : ChemCrystal.crystal =
    let
      val lim = ChemLimits.defaults
      val () =
        if IntInf.> (IntInf.fromInt (String.size s), #maxInputBytes lim) then
          ChemError.fail (ChemError.LimitExceeded, "CRYS-EXTXYZ-BYTES",
            "Extended XYZ input exceeds maxInputBytes")
        else ()
      val lines = splitLines s
    in
      case lines of
        cntLine :: commentLine :: atomLines =>
          let
            val nAtomsInf = parseIntInfStr (cntLine, "CRYS-EXTXYZ-CNT", "Extended XYZ atom count")
            val () =
              if IntInf.< (nAtomsInf, IntInf.fromInt 0) then
                ChemError.fail (ChemError.Format, "CRYS-EXTXYZ-CNT",
                  "negative atom count in Extended XYZ")
              else if IntInf.> (nAtomsInf, IntInf.fromInt (#maxAtoms lim)) then
                ChemError.fail (ChemError.LimitExceeded, "CRYS-MAX-ATOMS",
                  "Extended XYZ atom count exceeds maxAtoms")
              else ()
            val nAtoms = IntInf.toInt nAtomsInf
            val kvs = parseExtXyzHeader commentLine
            fun findKey k =
              Option.map #2 (List.find (fn (kk, _) => String.map Char.toLower kk = k) kvs)
            val latStr =
              case findKey "lattice" of
                SOME ls => ls
              | NONE =>
                  ChemError.fail (ChemError.Format, "CRYS-EXTXYZ-NOLAT",
                    "Extended XYZ missing Lattice=\"...\" field")
            val latNums =
              List.map (fn t => parseRealStr (t, ChemError.Format, "CRYS-EXTXYZ-LAT", "Lattice"))
                (splitFields latStr)
            val pbc =
              case findKey "pbc" of
                SOME ps =>
                  (case splitFields ps of
                     [a, b, c] => (parsePbcFlag a, parsePbcFlag b, parsePbcFlag c)
                   | _ =>
                       ChemError.fail (ChemError.Format, "CRYS-EXTXYZ-PBC",
                         "Extended XYZ pbc requires 3 flags"))
              | NONE => (true, true, true)
            val cell : ChemCrystal.cell =
              case latNums of
                [ax, ay, az, bx, by, bz, cx, cy, cz] =>
                  {
                    a = Geom3d.vec3 (ax, ay, az),
                    b = Geom3d.vec3 (bx, by, bz),
                    c = Geom3d.vec3 (cx, cy, cz),
                    periodic = pbc
                  }
              | _ =>
                  ChemError.fail (ChemError.Format, "CRYS-EXTXYZ-LAT",
                    "Extended XYZ Lattice must have 9 numbers")
            val () =
              if not (validNonSingularCell cell) then
                ChemError.fail (ChemError.Symmetry, "CRYS-EXTXYZ-SING",
                  "Extended XYZ Lattice has zero or non-finite volume")
              else ()

            val (spCol, posCol, zCol) =
              case findKey "properties" of
                NONE => (SOME 0, 1, NONE)
              | SOME propStr =>
                  let
                    val parts = String.fields (fn c => c = #":") propStr
                    fun walk (name :: _ :: cntStr :: rest, col, sC, pC, zC) =
                          let
                            val cnt = parseIntStr (cntStr, "CRYS-EXTXYZ-PROPS", "Properties")
                            val ln = String.map Char.toLower name
                            val s' = if ln = "species" then SOME col else sC
                            val p' = if ln = "pos" andalso cnt >= 3 then SOME col else pC
                            val z' = if ln = "z" orelse ln = "numbers" then SOME col else zC
                          in
                            walk (rest, col + cnt, s', p', z')
                          end
                      | walk ([], _, sC, pC, zC) = (sC, Option.getOpt (pC, 1), zC)
                      | walk _ =
                          ChemError.fail (ChemError.Format, "CRYS-EXTXYZ-PROPS",
                            "malformed Extended XYZ Properties descriptor")
                  in
                    walk (parts, 0, NONE, NONE, NONE)
                  end

            fun takeAtoms (0, _, acc) = List.rev acc
              | takeAtoms (_, [], _) =
                  ChemError.fail (ChemError.Format, "CRYS-EXTXYZ-TRUNC",
                    "truncated Extended XYZ coordinate lines")
              | takeAtoms (k, ln :: lns, acc) =
                  if trim ln = "" then takeAtoms (k, lns, acc)
                  else takeAtoms (k - 1, lns, ln :: acc)

            val selected = takeAtoms (nAtoms, atomLines, [])
            fun parseSite (idx, ln) : ChemCrystal.site =
              let
                val toks = Vector.fromList (splitFields ln)
                val nt = Vector.length toks
                fun getC c =
                  if c >= 0 andalso c < nt then Vector.sub (toks, c)
                  else ChemError.fail (ChemError.Format, "CRYS-EXTXYZ-COLS",
                    "too few columns in Extended XYZ atom line")
                val zNum =
                  case zCol of
                    SOME zc =>
                      let val zv = parseIntStr (getC zc, "CRYS-EXTXYZ-Z", "Extended XYZ Z")
                      in
                        if zv >= 0 andalso zv <= ChemElement.maxAtomicNum then zv
                        else ChemError.fail (ChemError.Valence, "CRYS-EXTXYZ-Z",
                          "atomic number out of range in Extended XYZ")
                      end
                  | NONE =>
                      let val sp = getC (Option.getOpt (spCol, 0))
                      in
                        case ChemElement.bySymbol sp of
                          SOME el => #atomicNum el
                        | NONE =>
                            ChemError.fail (ChemError.Format, "CRYS-EXTXYZ-ELEM",
                              "unknown element '" ^ sp ^ "' in Extended XYZ")
                      end
                val x = parseRealStr (getC posCol, ChemError.Format, "CRYS-EXTXYZ-POS", "pos x")
                val y = parseRealStr (getC (posCol + 1), ChemError.Format, "CRYS-EXTXYZ-POS", "pos y")
                val z = parseRealStr (getC (posCol + 2), ChemError.Format, "CRYS-EXTXYZ-POS", "pos z")
                val sym = ChemElement.symbol zNum
              in
                {
                  atomicNum = zNum,
                  label = sym ^ Int.toString (idx + 1),
                  frac = ChemCrystal.cartToFrac cell (Geom3d.pt3 (x, y, z)),
                  occupancy = 1.0,
                  charge = 0.0
                }
              end
            fun buildSites (_, [], acc) = Vector.fromList (List.rev acc)
              | buildSites (i, ln :: lns, acc) = buildSites (i + 1, lns, parseSite (i, ln) :: acc)
            val titleStr = Option.getOpt (findKey "title", "")
          in
            {
              title = titleStr,
              cell = cell,
              spaceGroup = NONE,
              hallNumber = NONE,
              sites = buildSites (0, selected, [])
            }
          end
      | _ =>
          ChemError.fail (ChemError.Format, "CRYS-EXTXYZ-HDR",
            "Extended XYZ requires atom count line and header line")
    end

  fun formatLatticeStr (cell : ChemCrystal.cell) : string =
    let
      val a = #a cell
      val b = #b cell
      val c = #c cell
    in
      String.concatWith " " [
        fmtReal (6, #dx a), fmtReal (6, #dy a), fmtReal (6, #dz a),
        fmtReal (6, #dx b), fmtReal (6, #dy b), fmtReal (6, #dz b),
        fmtReal (6, #dx c), fmtReal (6, #dy c), fmtReal (6, #dz c)
      ]
    end

  fun formatPbcStr (px : bool, py : bool, pz : bool) : string =
    (if px then "T" else "F") ^ " " ^ (if py then "T" else "F") ^ " " ^ (if pz then "T" else "F")

  fun toExtXyz (cryst : ChemCrystal.crystal) : string =
    let
      val cell = #cell cryst
      val n = Vector.length (#sites cryst)
      val buf = CharBuf.new 512
      val latStr = formatLatticeStr cell
      val pbcStr = formatPbcStr (#periodic cell)
      val () = CharBuf.pushString (buf,
        Int.toString n ^ "\nLattice=\"" ^ latStr ^ "\" Properties=species:S:1:pos:R:3 pbc=\"" ^ pbcStr ^ "\"\n")
      fun writeAtom i =
        if i >= n then ()
        else
          let
            val st = Vector.sub (#sites cryst, i)
            val sym = ChemElement.symbol (#atomicNum st)
            val p = ChemCrystal.fracToCart cell (#frac st)
          in
            CharBuf.pushString (buf,
              sym ^ " " ^ fmtReal (6, #x p) ^ " " ^ fmtReal (6, #y p) ^ " " ^ fmtReal (6, #z p) ^ "\n");
            writeAtom (i + 1)
          end
      val () = writeAtom 0
    in
      CharBuf.toString buf
    end
end
