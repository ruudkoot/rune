(* Small-molecule file format parsers, writers, and constant-memory
   compressed SDF streaming.

   Implements: CHEM_MOLFILE *)
structure ChemMolFile :> CHEM_MOLFILE =
struct
  (* ---- Common String, Number, and Limit Helpers ---- *)

  fun isSpace (c : char) : bool =
    c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n"

  fun trim (s : string) : string =
    Substring.string
      (Substring.dropr isSpace (Substring.dropl isSpace (Substring.full s)))

  fun stripUtf8Bom (s : string) : string =
    if String.size s >= 3
       andalso Char.ord (String.sub (s, 0)) = 239
       andalso Char.ord (String.sub (s, 1)) = 187
       andalso Char.ord (String.sub (s, 2)) = 191
    then String.substring (s, 3, String.size s - 3)
    else s

  fun stripTrailingCr (s : string) : string =
    let val n = String.size s
    in
      if n > 0 andalso String.sub (s, n - 1) = #"\r" then
        String.substring (s, 0, n - 1)
      else s
    end

  fun splitLines (s0 : string) : string list =
    let
      val s = stripUtf8Bom s0
      val n = String.size s
      fun go (i, start, acc) =
        if i >= n then
          if start >= n then List.rev acc
          else List.rev (String.substring (s, start, n - start) :: acc)
        else
          let val c = String.sub (s, i)
          in
            if c = #"\n" then
              go (i + 1, i + 1, String.substring (s, start, i - start) :: acc)
            else if c = #"\r" then
              let
                val line = String.substring (s, start, i - start)
                val nextI = if i + 1 < n andalso String.sub (s, i + 1) = #"\n" then i + 2 else i + 1
              in
                go (nextI, nextI, line :: acc)
              end
            else go (i + 1, start, acc)
          end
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

  fun sliceSafe (s : string, lo : int, hi : int) : string =
    let
      val n = String.size s
      val a = Int.max (0, Int.min (lo, n))
      val b = Int.max (a, Int.min (hi, n))
    in
      String.substring (s, a, b - a)
    end

  fun sliceTrim (s : string, lo : int, hi : int) : string =
    trim (sliceSafe (s, lo, hi))

  fun checkInputBytes (lim : ChemLimits.limits, s : string, code : string) : unit =
    (ChemLimits.validate lim;
     if IntInf.> (IntInf.fromInt (String.size s), #maxInputBytes lim) then
       ChemError.fail (ChemError.LimitExceeded, code,
         "input byte length exceeds maxInputBytes")
     else ())

  fun parseIntInfOpt (s : string) : IntInf.int option =
    let
      val t = trim s
      val n = String.size t
      fun checkRest i =
        if i >= n then true
        else
          let val c = String.sub (t, i)
          in c >= #"0" andalso c <= #"9" andalso checkRest (i + 1)
          end
    in
      if n = 0 then NONE
      else
        let
          val c0 = String.sub (t, 0)
          val (isNeg, start) =
            if c0 = #"-" then (true, 1)
            else if c0 = #"+" then (false, 1)
            else (false, 0)
        in
          if start >= n orelse not (checkRest start) then NONE
          else
            let
              val digits = if start = 0 then t else String.substring (t, start, n - start)
              val smlStr = if isNeg then "~" ^ digits else digits
            in
              IntInf.fromString smlStr
            end
        end
    end

  fun parseIntInfStrict (s : string, ctx : string) : IntInf.int =
    case parseIntInfOpt s of
      SOME v => v
    | NONE => ChemError.fail (ChemError.Format, "MF-INT", "invalid integer '" ^ s ^ "' in " ^ ctx)

  fun parseIntBounded (s : string, lo : int, hi : int, cat : ChemError.category,
                       code : string, ctx : string) : int =
    let
      val v = parseIntInfStrict (s, ctx)
    in
      if IntInf.< (v, IntInf.fromInt lo) then
        ChemError.fail (ChemError.Format, code,
          ctx ^ " value " ^ IntInf.toString v ^ " below minimum " ^ Int.toString lo)
      else if IntInf.> (v, IntInf.fromInt hi) then
        ChemError.fail (cat, code,
          ctx ^ " value " ^ IntInf.toString v ^ " outside allowed range ["
          ^ Int.toString lo ^ ", " ^ Int.toString hi ^ "]")
      else IntInf.toInt v
    end

  fun parseIntStrict (s : string, ctx : string) : int =
    let
      val v = parseIntInfStrict (s, ctx)
      val minI = IntInf.fromInt (Option.getOpt (Int.minInt, ~1073741824))
      val maxI = IntInf.fromInt (Option.getOpt (Int.maxInt, 1073741823))
    in
      if IntInf.< (v, minI) orelse IntInf.> (v, maxI) then
        ChemError.fail (ChemError.Format, "MF-INT-RANGE", "integer out of range in " ^ ctx)
      else IntInf.toInt v
    end

  fun parseIntStrictOpt (s : string) : int option =
    case parseIntInfOpt s of
      NONE => NONE
    | SOME v =>
        let
          val minI = IntInf.fromInt (Option.getOpt (Int.minInt, ~1073741824))
          val maxI = IntInf.fromInt (Option.getOpt (Int.maxInt, 1073741823))
        in
          if IntInf.< (v, minI) orelse IntInf.> (v, maxI) then NONE
          else SOME (IntInf.toInt v)
        end

  fun parseRealStrict (s : string, ctx : string) : real =
    let
      val t = trim s
      val n = String.size t
      fun isDig c = c >= #"0" andalso c <= #"9"
      fun scanDigs i = if i < n andalso isDig (String.sub (t, i)) then scanDigs (i + 1) else i
      val i0 =
        if n > 0 andalso (String.sub (t, 0) = #"+" orelse String.sub (t, 0) = #"-") then 1
        else 0
      val i1 = scanDigs i0
      val hasInt = i1 > i0
      val (hasDot, dotPos, i2, hasFrac) =
        if i1 < n andalso String.sub (t, i1) = #"." then
          let val j = scanDigs (i1 + 1)
          in (true, i1, j, j > i1 + 1)
          end
        else (false, ~1, i1, false)
      val (valid, expPos) =
        if not (hasInt orelse hasFrac) then (false, ~1)
        else if i2 = n then (true, ~1)
        else
          let val ec = String.sub (t, i2)
          in
            if ec <> #"e" andalso ec <> #"E" then (false, ~1)
            else
              let
                val e0 = i2 + 1
                val e1 =
                  if e0 < n andalso (String.sub (t, e0) = #"+" orelse String.sub (t, e0) = #"-") then
                    e0 + 1
                  else e0
                val e2 = scanDigs e1
              in
                (e2 > e1 andalso e2 = n, i2)
              end
          end
    in
      if not valid then
        ChemError.fail (ChemError.Format, "MF-REAL", "invalid real '" ^ s ^ "' in " ^ ctx)
      else
        let
          val buf = CharBuf.new (n + 2)
          fun emit i =
            if i >= n then ()
            else
              let val c = String.sub (t, i)
              in
                if i = 0 andalso c = #"+" then emit (i + 1)
                else if i = 0 andalso c = #"-" then (CharBuf.pushChar (buf, #"~"); emit (i + 1))
                else if hasDot andalso not hasFrac andalso i = dotPos then
                  (CharBuf.pushChar (buf, #"."); CharBuf.pushChar (buf, #"0"); emit (i + 1))
                else if i = expPos then
                  (CharBuf.pushChar (buf, #"e"); emit (i + 1))
                else if expPos >= 0 andalso i = expPos + 1 andalso c = #"+" then
                  emit (i + 1)
                else if expPos >= 0 andalso i = expPos + 1 andalso c = #"-" then
                  (CharBuf.pushChar (buf, #"~"); emit (i + 1))
                else
                  (CharBuf.pushChar (buf, c); emit (i + 1))
              end
          val () = emit 0
        in
          (case Real.fromString (CharBuf.toString buf) of
             SOME r =>
               if Real.isFinite r then r
               else ChemError.fail (ChemError.Format, "MF-REAL", "non-finite real in " ^ ctx)
           | NONE => ChemError.fail (ChemError.Format, "MF-REAL", "invalid real '" ^ s ^ "' in " ^ ctx))
          handle Overflow =>
            ChemError.fail (ChemError.Format, "MF-REAL", "real overflow in " ^ ctx)
        end
    end

  fun smlRealToAscii (s : string) : string =
    String.map (fn c => if c = #"~" then #"-" else c) s

  fun fmtRealFixed (dec : int) (x : real) : string =
    let
      val y = if not (Real.isFinite x) then 0.0
              else if Real.abs x < 0.5 * Math.pow (10.0, Real.fromInt (~dec)) then 0.0
              else x
    in
      smlRealToAscii (Real.fmt (StringCvt.FIX (SOME dec)) y)
    end

  fun padLeft (width : int, s : string) : string =
    let val n = String.size s
    in
      if n >= width then s
      else String.implode (List.tabulate (width - n, fn _ => #" ")) ^ s
    end

  fun padRight (width : int, s : string) : string =
    let val n = String.size s
    in
      if n >= width then s
      else s ^ String.implode (List.tabulate (width - n, fn _ => #" "))
    end

  fun fmtIntWidth (width : int, n : int) : string =
    padLeft (width, smlRealToAscii (Int.toString n))

  fun fmtRealWidth (width : int, dec : int, x : real) : string =
    let
      fun tryDec d =
        let val s = fmtRealFixed d x
        in
          if String.size s <= width orelse d <= 0 then padLeft (width, s)
          else tryDec (d - 1)
        end
    in
      tryDec dec
    end

  fun emptyAtom (z : int) : ChemMol.atom =
    {
      atomicNum = z,
      formalCharge = 0,
      isotope = NONE,
      explicitH = 0,
      implicitH = 0,
      radicals = 0,
      aromatic = false,
      hybridization = ChemMol.HybUnspecified,
      stereo = ChemMol.AtomStereoNone,
      cip = NONE,
      atomMap = NONE,
      props = []
    }

  fun mkBond (src : int, dst : int, ord : ChemMol.bond_order, arom : bool,
              stereo : ChemMol.bond_stereo, dir : ChemMol.bond_dir) : ChemMol.bond =
    {
      src = src,
      dst = dst,
      order = ord,
      aromatic = arom,
      conjugated = arom,
      stereo = stereo,
      cip = NONE,
      dir = dir,
      stereoAtoms = NONE
    }

  fun resolveElementSymbol (rawSym : string, ctx : string) : int * int option =
    let val sym = trim rawSym
    in
      if sym = "*" orelse sym = "R" orelse sym = "R#" orelse sym = "A"
         orelse sym = "Q" orelse sym = "Du" orelse sym = "LP"
      then (0, NONE)
      else if sym = "D" then (1, SOME 2)
      else if sym = "T" then (1, SOME 3)
      else
        case ChemElement.bySymbol sym of
          SOME el => (#atomicNum el, NONE)
        | NONE =>
            ChemError.fail (ChemError.Format, "MF-ELEM",
              "unknown element symbol '" ^ sym ^ "' in " ^ ctx)
    end

  fun primaryConformerCoords (mol : ChemMol.t) : (bool * Geom3d.point3 vector) option =
    case ChemMol.conformers mol of
      [] => NONE
    | c :: _ => SOME (#is3d c, #coords c)

  fun atomCoordsAt (coordsOpt : (bool * Geom3d.point3 vector) option, i : int) : real * real * real =
    case coordsOpt of
      NONE => (0.0, 0.0, 0.0)
    | SOME (_, vec) =>
        let val p = Vector.sub (vec, i)
        in (#x p, #y p, #z p)
        end

  fun sanitizeMolSafe (lim : ChemLimits.limits, mol : ChemMol.t) : ChemMol.t =
    ChemPerceive.sanitize {
      aromaticity = ChemMol.AromaticityRdkit,
      assignCip = true,
      kekulizeCheck = true,
      limits = lim
    } mol

  (* ---- MDL Molfile V2000 & V3000 ---- *)

  fun molBondTypeToOrder (bt : int) : ChemMol.bond_order * bool =
    case bt of
      1 => (ChemMol.Single, false)
    | 2 => (ChemMol.Double, false)
    | 3 => (ChemMol.Triple, false)
    | 4 => (ChemMol.Aromatic, true)
    | 5 => (ChemMol.BondAny, false)
    | 6 => (ChemMol.BondAny, false)
    | 7 => (ChemMol.BondAny, false)
    | 8 => (ChemMol.BondAny, false)
    | 9 => (ChemMol.Dative, false)
    | 10 => (ChemMol.Hydrogen, false)
    | _ =>
        ChemError.fail (ChemError.Format, "MOL-BTYPE",
          "unsupported MDL bond type " ^ Int.toString bt)

  fun orderToMolBondType (ord : ChemMol.bond_order) : int =
    case ord of
      ChemMol.Single => 1
    | ChemMol.Double => 2
    | ChemMol.Triple => 3
    | ChemMol.Aromatic => 4
    | ChemMol.Quadruple => 1
    | ChemMol.Dative => 9
    | ChemMol.Hydrogen => 10
    | ChemMol.BondAny => 8

  fun radCodeToElectrons (code : int) : int =
    case code of
      0 => 0
    | 1 => 2
    | 2 => 1
    | 3 => 2
    | _ =>
        ChemError.fail (ChemError.Format, "MOL-RAD",
          "invalid MDL radical code " ^ Int.toString code)

  fun electronsToRadCode (rad : int) : int =
    if rad <= 0 then 0
    else if rad = 1 then 2
    else 3

  fun v2000ChargeAndRad (code : int) : int * int =
    case code of
      0 => (0, 0)
    | 1 => (3, 0)
    | 2 => (2, 0)
    | 3 => (1, 0)
    | 4 => (0, 1)
    | 5 => (~1, 0)
    | 6 => (~2, 0)
    | 7 => (~3, 0)
    | _ => (0, 0)

  fun parseV2000Lines (lim : ChemLimits.limits, title : string, line2 : string,
                       countsLine : string, restLines : string list) : ChemMol.t =
    let
      val nAtoms = parseIntBounded (sliceSafe (countsLine, 0, 3), 0, #maxAtoms lim,
        ChemError.LimitExceeded, "MOL-MAX-ATOMS", "V2000 atom count")
      val nBonds = parseIntBounded (sliceSafe (countsLine, 3, 6), 0, #maxBonds lim,
        ChemError.LimitExceeded, "MOL-MAX-BONDS", "V2000 bond count")

      fun takeExactLines (0, ls, acc) = (List.rev acc, ls)
        | takeExactLines (k, [], _) =
            ChemError.fail (ChemError.Format, "MOL-TRUNCATED",
              "truncated V2000 molfile block")
        | takeExactLines (k, l :: ls, acc) = takeExactLines (k - 1, ls, l :: acc)

      val (atomLines, afterAtoms) = takeExactLines (nAtoms, restLines, [])
      val (bondLines, propLines) = takeExactLines (nBonds, afterAtoms, [])

      val charges = Array.array (nAtoms, 0)
      val blockCharges = Array.array (nAtoms, 0)
      val blockRads = Array.array (nAtoms, 0)
      val rads = Array.array (nAtoms, 0)
      val blockIsos : int option array = Array.array (nAtoms, NONE)
      val symIsos : int option array = Array.array (nAtoms, NONE)
      val isos : int option array = Array.array (nAtoms, NONE)
      val mIsoSet = Array.array (nAtoms, false)
      val baseAtoms : ChemMol.atom array = Array.array (nAtoms, emptyAtom 0)
      val coords = Array.array (nAtoms, Geom3d.origin3)
      val hasNonZeroZ = ref false
      val hasAnyCoords = ref false

      fun parseAtomLines ([], _) = ()
        | parseAtomLines (ln :: lns, idx) =
            let
              val x = parseRealStrict (sliceSafe (ln, 0, 10), "V2000 atom X")
              val y = parseRealStrict (sliceSafe (ln, 10, 20), "V2000 atom Y")
              val z = parseRealStrict (sliceSafe (ln, 20, 30), "V2000 atom Z")
              val symStr = sliceTrim (ln, 31, 34)
              val (zNum, symIso) = resolveElementSymbol (symStr, "V2000 atom")
              val massDiff =
                let val ms = sliceTrim (ln, 34, 36)
                in if ms = "" then 0 else parseIntStrict (ms, "V2000 massDiff")
                end
              val chgCode =
                let val cs = sliceTrim (ln, 36, 39)
                in if cs = "" then 0 else parseIntStrict (cs, "V2000 charge code")
                end
              val (bChg, bRad) = v2000ChargeAndRad chgCode
              val valCode =
                let val vs = sliceTrim (ln, 48, 51)
                in if vs = "" then 0 else parseIntStrict (vs, "V2000 valence")
                end
              val amap =
                let val ms = sliceTrim (ln, 60, 63)
                in
                  if ms = "" then NONE
                  else
                    let val m = parseIntStrict (ms, "V2000 atomMap")
                    in if m > 0 then SOME m else NONE
                    end
                end
              val iso =
                case symIso of
                  SOME i => SOME i
                | NONE =>
                    if massDiff = 0 orelse zNum = 0 then NONE
                    else
                      let val mNum = Real.round (ChemElement.monoisotopicMass zNum) + massDiff
                      in
                        if mNum <= 0 then
                          ChemError.fail (ChemError.Format, "MOL-ISO",
                            "V2000 mass difference yields non-positive isotope")
                        else SOME mNum
                      end
              val () =
                if Real.abs z > 1.0e~6 then hasNonZeroZ := true else ()
              val () =
                if Real.abs x > 1.0e~6 orelse Real.abs y > 1.0e~6 orelse Real.abs z > 1.0e~6 then
                  hasAnyCoords := true
                else ()
              val expH = if valCode = 15 then 0 else 0
            in
              Array.update (coords, idx, Geom3d.pt3 (x, y, z));
              Array.update (blockCharges, idx, bChg);
              Array.update (blockRads, idx, bRad);
              Array.update (blockIsos, idx, iso);
              Array.update (symIsos, idx, symIso);
              Array.update (baseAtoms, idx, {
                atomicNum = zNum,
                formalCharge = bChg,
                isotope = iso,
                explicitH = expH,
                implicitH = 0,
                radicals = bRad,
                aromatic = false,
                hybridization = ChemMol.HybUnspecified,
                stereo = ChemMol.AtomStereoNone,
                cip = NONE,
                atomMap = amap,
                props = if valCode = 15 then [("valence", "0")] else []
              });
              parseAtomLines (lns, idx + 1)
            end
      val () = parseAtomLines (atomLines, 0)

      val hasWedgeOrHash = ref false
      val bld = ChemMol.Builder.new ()
      val () = ChemMol.Builder.setTitle (bld, title)

      (* Add placeholder atoms first so bonds can be validated, then update atoms after M lines *)
      fun pushPlaceholders i =
        if i >= nAtoms then ()
        else (ignore (ChemMol.Builder.addAtom (bld, Array.sub (baseAtoms, i))); pushPlaceholders (i + 1))
      val () = pushPlaceholders 0

      fun parseBondLines [] = ()
        | parseBondLines (ln :: lns) =
            let
              val a1 = parseIntStrict (sliceSafe (ln, 0, 3), "V2000 bond atom1")
              val a2 = parseIntStrict (sliceSafe (ln, 3, 6), "V2000 bond atom2")
              val bt = parseIntStrict (sliceSafe (ln, 6, 9), "V2000 bond type")
              val stCode =
                let val ss = sliceTrim (ln, 9, 12)
                in if ss = "" then 0 else parseIntStrict (ss, "V2000 bond stereo")
                end
              val () =
                if a1 < 1 orelse a1 > nAtoms orelse a2 < 1 orelse a2 > nAtoms then
                  ChemError.fail (ChemError.Format, "MOL-BOND-IDX",
                    "V2000 bond atom index out of range")
                else ()
              val (ord, isAr) = molBondTypeToOrder bt
              val (bSt, bDir) =
                case stCode of
                  0 => (ChemMol.BondStereoNone, ChemMol.DirNone)
                | 1 =>
                    if ord = ChemMol.Single orelse ord = ChemMol.Dative orelse ord = ChemMol.BondAny then
                      (hasWedgeOrHash := true; (ChemMol.BondStereoNone, ChemMol.DirWedge))
                    else (ChemMol.BondStereoNone, ChemMol.DirNone)
                | 3 =>
                    if ord = ChemMol.Double then (ChemMol.StereoEither, ChemMol.DirNone)
                    else (ChemMol.BondStereoNone, ChemMol.DirWavy)
                | 4 => (ChemMol.BondStereoNone, ChemMol.DirWavy)
                | 6 =>
                    if ord = ChemMol.Single orelse ord = ChemMol.Dative orelse ord = ChemMol.BondAny then
                      (hasWedgeOrHash := true; (ChemMol.BondStereoNone, ChemMol.DirHash))
                    else (ChemMol.BondStereoNone, ChemMol.DirNone)
                | _ => (ChemMol.BondStereoNone, ChemMol.DirNone)
            in
              ignore (ChemMol.Builder.addBond (bld, mkBond (a1 - 1, a2 - 1, ord, isAr, bSt, bDir)));
              parseBondLines lns
            end
      val () = parseBondLines bondLines

      val sawMChg = ref false
      val sawMRad = ref false
      val sawMIso = ref false

      fun parseMPairs (ln : string, ctx : string) : (int * int) list =
        let
          val cnt = parseIntStrict (sliceSafe (ln, 6, 9), ctx ^ " count")
          val () =
            if cnt < 0 orelse cnt > 8 then
              ChemError.fail (ChemError.Format, "MOL-M-COUNT",
                ctx ^ " entry count " ^ Int.toString cnt ^ " invalid")
            else ()
          fun fixedLoop (k, acc) =
            if k >= cnt then SOME (List.rev acc)
            else
              let
                val off = 9 + k * 8
                val aStr = sliceTrim (ln, off, off + 4)
                val vStr = sliceTrim (ln, off + 4, off + 8)
              in
                if aStr = "" orelse vStr = "" then NONE
                else
                  case (parseIntStrictOpt aStr, parseIntStrictOpt vStr) of
                    (SOME a, SOME v) => fixedLoop (k + 1, (a, v) :: acc)
                  | _ => NONE
              end
        in
          case fixedLoop (0, []) of
            SOME ps => ps
          | NONE =>
              let
                val toks = splitFields (sliceSafe (ln, 9, String.size ln))
                fun tokLoop (0, _, acc) = List.rev acc
                  | tokLoop (k, aStr :: vStr :: rest, acc) =
                      let
                        val a = parseIntStrict (aStr, ctx ^ " atom")
                        val v = parseIntStrict (vStr, ctx ^ " value")
                      in
                        tokLoop (k - 1, rest, (a, v) :: acc)
                      end
                  | tokLoop _ =
                      ChemError.fail (ChemError.Format, "MOL-M-TRUNC",
                        "truncated " ^ ctx ^ " property line")
              in
                tokLoop (cnt, toks, [])
              end
        end

      fun dropN (0, xs) = xs
        | dropN (_, []) = []
        | dropN (k, _ :: xs) = dropN (k - 1, xs)

      fun parseProps [] = ()
        | parseProps (ln :: lns) =
            if String.isPrefix "M  END" ln then ()
            else if String.isPrefix "S  SKP" ln then
              let
                val skipCnt = parseIntBounded (sliceSafe (ln, 6, 9), 0, 999,
                  ChemError.Format, "MOL-SKP", "S SKP count")
              in
                parseProps (dropN (skipCnt, lns))
              end
            else if String.isPrefix "M  CHG" ln then
              let
                val ps = parseMPairs (ln, "M CHG")
              in
                sawMChg := true;
                List.app (fn (a, v) =>
                  if a < 1 orelse a > nAtoms then
                    ChemError.fail (ChemError.Format, "MOL-CHG-IDX", "M CHG atom index out of range")
                  else Array.update (charges, a - 1, v)) ps;
                parseProps lns
              end
            else if String.isPrefix "M  ISO" ln then
              let
                val ps = parseMPairs (ln, "M ISO")
              in
                sawMIso := true;
                List.app (fn (a, v) =>
                  if a < 1 orelse a > nAtoms then
                    ChemError.fail (ChemError.Format, "MOL-ISO-IDX", "M ISO atom index out of range")
                  else if v < 0 then
                    ChemError.fail (ChemError.Format, "MOL-ISO", "M ISO negative mass number")
                  else
                    (Array.update (mIsoSet, a - 1, true);
                     Array.update (isos, a - 1, if v = 0 then NONE else SOME v))) ps;
                parseProps lns
              end
            else if String.isPrefix "M  RAD" ln then
              let
                val ps = parseMPairs (ln, "M RAD")
              in
                sawMRad := true;
                List.app (fn (a, v) =>
                  if a < 1 orelse a > nAtoms then
                    ChemError.fail (ChemError.Format, "MOL-RAD-IDX", "M RAD atom index out of range")
                  else Array.update (rads, a - 1, radCodeToElectrons v)) ps;
                parseProps lns
              end
            else parseProps lns
      val () = parseProps propLines

      (* Per MDL CTfile spec, any M CHG or M RAD line supersedes all atom-block charge/radical codes,
         and any M ISO line supersedes all atom-block massDiff values. *)
      val sawMChgOrRad = !sawMChg orelse !sawMRad
      fun finalizeAtoms i =
        if i >= nAtoms then ()
        else
          let
            val at = Array.sub (baseAtoms, i)
            val chg = if sawMChgOrRad then Array.sub (charges, i) else Array.sub (blockCharges, i)
            val rad = if sawMChgOrRad then Array.sub (rads, i) else Array.sub (blockRads, i)
            val iso =
              if !sawMIso then
                if Array.sub (mIsoSet, i) then Array.sub (isos, i)
                else Array.sub (symIsos, i)
              else Array.sub (blockIsos, i)
          in
            ChemMol.Builder.setAtom (bld, i, {
              atomicNum = #atomicNum at,
              formalCharge = chg,
              isotope = iso,
              explicitH = #explicitH at,
              implicitH = #implicitH at,
              radicals = rad,
              aromatic = #aromatic at,
              hybridization = #hybridization at,
              stereo = #stereo at,
              cip = #cip at,
              atomMap = #atomMap at,
              props = #props at
            });
            finalizeAtoms (i + 1)
          end
      val () = finalizeAtoms 0

      val () =
        if nAtoms > 0 then
          let
            val dimFlag = sliceTrim (line2, 20, 22)
            val is3d =
              if !hasWedgeOrHash andalso not (!hasNonZeroZ) then false
              else if dimFlag = "3D" then true
              else if dimFlag = "2D" then false
              else !hasNonZeroZ
          in
            ChemMol.Builder.setConformer (bld, {
              id = 0,
              is3d = is3d,
              coords = Array.vector coords
            })
          end
        else ()
    in
      sanitizeMolSafe (lim, ChemMol.Builder.freeze bld)
    end

  (* ---- MDL Molfile V3000 ---- *)

  fun collectV30Statements (lines : string list) : string list =
    let
      fun stripM30 (ln : string) : string option =
        if String.isPrefix "M  V30 " ln then
          SOME (String.substring (ln, 7, String.size ln - 7))
        else if ln = "M  V30" then SOME ""
        else NONE

      fun endsWithDash (s : string) : string option =
        let
          val t = Substring.dropr (fn c => c = #" " orelse c = #"\t" orelse c = #"\r") (Substring.full s)
          val n = Substring.size t
        in
          if n > 0 andalso Substring.sub (t, n - 1) = #"-" then
            SOME (Substring.string (Substring.slice (t, 0, SOME (n - 1))))
          else NONE
        end

      fun flushCur (curOpt : CharBuf.t option, acc) =
        case curOpt of
          NONE => List.rev acc
        | SOME cb => List.rev (CharBuf.toString cb :: acc)

      fun loop ([], curOpt, acc) = flushCur (curOpt, acc)
        | loop (ln :: lns, curOpt, acc) =
            if String.isPrefix "M  END" ln then flushCur (curOpt, acc)
            else
              case stripM30 ln of
                NONE => loop (lns, curOpt, acc)
              | SOME body =>
                  (case endsWithDash body of
                     SOME prefix =>
                       let
                         val cb =
                           case curOpt of
                             SOME c => c
                           | NONE => CharBuf.new 64
                       in
                         CharBuf.pushString (cb, prefix);
                         loop (lns, SOME cb, acc)
                       end
                   | NONE =>
                       (case curOpt of
                          NONE => loop (lns, NONE, body :: acc)
                        | SOME cb =>
                            (CharBuf.pushString (cb, body);
                             loop (lns, NONE, CharBuf.toString cb :: acc))))
    in
      loop (lines, NONE, [])
    end

  fun tokenizeV30 (stmt : string) : string list =
    let
      val n = String.size stmt
      fun skipWs i = if i < n andalso isSpace (String.sub (stmt, i)) then skipWs (i + 1) else i
      fun readTok (i, inQuote, parenDepth, buf) =
        if i >= n then
          if inQuote then
            ChemError.fail (ChemError.Format, "V30-UNTERM-QUOTE",
              "unterminated quoted string in V3000 statement")
          else if parenDepth > 0 then
            ChemError.fail (ChemError.Format, "V30-UNTERM-PAREN",
              "unterminated '(' in V3000 statement")
          else (CharBuf.toString buf, i)
        else
          let val c = String.sub (stmt, i)
          in
            if inQuote then
              if c = #"\"" then
                if i + 1 < n andalso String.sub (stmt, i + 1) = #"\"" then
                  (CharBuf.pushChar (buf, #"\""); readTok (i + 2, true, parenDepth, buf))
                else
                  readTok (i + 1, false, parenDepth, buf)
              else (CharBuf.pushChar (buf, c); readTok (i + 1, true, parenDepth, buf))
            else if c = #"\"" then
              readTok (i + 1, true, parenDepth, buf)
            else if c = #"(" then
              (CharBuf.pushChar (buf, c); readTok (i + 1, false, parenDepth + 1, buf))
            else if c = #")" then
              if parenDepth <= 0 then
                ChemError.fail (ChemError.Format, "V30-UNMATCHED-PAREN",
                  "unmatched ')' in V3000 statement")
              else (CharBuf.pushChar (buf, c); readTok (i + 1, false, parenDepth - 1, buf))
            else if parenDepth = 0 andalso isSpace c then
              (CharBuf.toString buf, i)
            else
              (CharBuf.pushChar (buf, c); readTok (i + 1, false, parenDepth, buf))
          end
      fun loop (i, acc) =
        let val i0 = skipWs i
        in
          if i0 >= n then List.rev acc
          else
            let
              val buf = CharBuf.new 32
              val (tok, i1) = readTok (i0, false, 0, buf)
            in
              loop (i1, tok :: acc)
            end
        end
    in
      loop (0, [])
    end

  fun splitKv (tok : string) : (string * string) option =
    let
      val n = String.size tok
      fun findEq i =
        if i >= n then NONE
        else if String.sub (tok, i) = #"=" then
          SOME (String.substring (tok, 0, i), String.substring (tok, i + 1, n - i - 1))
        else findEq (i + 1)
    in
      findEq 0
    end

  fun parseParenIntList (lim : ChemLimits.limits, s : string, ctx : string) : int list =
    let
      val t = trim s
      val n = String.size t
      val inner =
        if n >= 2 andalso String.sub (t, 0) = #"(" andalso String.sub (t, n - 1) = #")" then
          String.substring (t, 1, n - 2)
        else ChemError.fail (ChemError.Format, "V30-LIST", "expected '(...)' in " ^ ctx)
      val parts = splitFields inner
    in
      case parts of
        [] => []
      | cntStr :: rest =>
          let
            val cnt = parseIntBounded (cntStr, 0, #maxAtoms lim,
              ChemError.LimitExceeded, "V30-LIST-LEN", ctx)
          in
            if List.length rest <> cnt then
              ChemError.fail (ChemError.Format, "V30-LIST-CNT",
                "list count mismatch in " ^ ctx)
            else List.map (fn x => parseIntStrict (x, ctx)) rest
          end
    end

  fun parseV3000Lines (lim : ChemLimits.limits, title : string, line2 : string,
                       restLines : string list) : ChemMol.t =
    let
      val stmts = collectV30Statements restLines
      datatype sec = Top | Ctab | AtomSec | BondSec | CollSec | OtherSec

      val bld = ChemMol.Builder.new ()
      val () = ChemMol.Builder.setTitle (bld, title)

      val expectedAtoms = ref (~1)
      val expectedBonds = ref (~1)
      val atomMap : int IntMap.map ref = ref IntMap.empty
      val atomCountRef = ref 0
      val bondCountRef = ref 0
      val coordsRev : Geom3d.point3 list ref = ref []
      val hasNonZeroZ = ref false
      val hasWedgeOrHash = ref false
      val sawEndCtab = ref false
      val secRef = ref Top

      fun parseAtomStmt (toks : string list) : unit =
        case toks of
          idxStr :: symStr :: xStr :: yStr :: zStr :: aamapStr :: kvs =>
            let
              val cnt = !atomCountRef
              val () =
                if cnt >= #maxAtoms lim then
                  ChemError.fail (ChemError.LimitExceeded, "V30-MAX-ATOMS",
                    "V3000 atom count exceeds maxAtoms")
                else ()
              val extId = parseIntStrict (idxStr, "V3000 atom id")
              val () =
                case IntMap.find (!atomMap, extId) of
                  SOME _ => ChemError.fail (ChemError.Format, "V30-DUP-ATOM",
                    "duplicate V3000 atom id " ^ Int.toString extId)
                | NONE => ()
              val (zNum, symIso) = resolveElementSymbol (symStr, "V3000 atom")
              val x = parseRealStrict (xStr, "V3000 atom X")
              val y = parseRealStrict (yStr, "V3000 atom Y")
              val z = parseRealStrict (zStr, "V3000 atom Z")
              val aam = parseIntStrict (aamapStr, "V3000 aamap")
              val aamOpt = if aam > 0 then SOME aam else NONE
              val chg = ref 0
              val isoRef = ref symIso
              val radRef = ref 0
              val expHRef = ref 0
              val propsRef = ref ([] : (string * string) list)

              fun handleKv tok =
                case splitKv tok of
                  NONE => ()
                | SOME (k, v) =>
                    if k = "CHG" then chg := parseIntStrict (v, "V3000 CHG")
                    else if k = "MASS" then
                      let val m = parseIntStrict (v, "V3000 MASS")
                      in
                        if m < 0 then
                          ChemError.fail (ChemError.Format, "V30-MASS",
                            "negative V3000 MASS value")
                        else isoRef := (if m > 0 then SOME m else NONE)
                      end
                    else if k = "RAD" then
                      radRef := radCodeToElectrons (parseIntStrict (v, "V3000 RAD"))
                    else if k = "HCOUNT" then
                      let val h = parseIntStrict (v, "V3000 HCOUNT")
                      in if h > 0 then expHRef := h else ()
                      end
                    else if k = "VAL" then
                      let val vl = parseIntStrict (v, "V3000 VAL")
                      in if vl < 0 then propsRef := ("valence", "0") :: !propsRef else ()
                      end
                    else if k = "CFG" then
                      propsRef := ("v30_cfg", v) :: !propsRef
                    else ()
              val () = List.app handleKv kvs
              val denseId = ChemMol.Builder.addAtom (bld, {
                atomicNum = zNum,
                formalCharge = !chg,
                isotope = !isoRef,
                explicitH = !expHRef,
                implicitH = 0,
                radicals = !radRef,
                aromatic = false,
                hybridization = ChemMol.HybUnspecified,
                stereo = ChemMol.AtomStereoNone,
                cip = NONE,
                atomMap = aamOpt,
                props = !propsRef
              })
            in
              atomMap := IntMap.insert (!atomMap, extId, denseId);
              atomCountRef := cnt + 1;
              if Real.abs z > 1.0e~6 then hasNonZeroZ := true else ();
              coordsRev := Geom3d.pt3 (x, y, z) :: !coordsRev
            end
        | _ =>
            ChemError.fail (ChemError.Format, "V30-ATOM-LINE",
              "malformed V3000 ATOM line")

      fun parseBondStmt (toks : string list) : unit =
        case toks of
          _ :: btStr :: a1Str :: a2Str :: kvs =>
            let
              val cnt = !bondCountRef
              val () =
                if cnt >= #maxBonds lim then
                  ChemError.fail (ChemError.LimitExceeded, "V30-MAX-BONDS",
                    "V3000 bond count exceeds maxBonds")
                else ()
              val bt = parseIntStrict (btStr, "V3000 bond type")
              val e1 = parseIntStrict (a1Str, "V3000 bond atom1")
              val e2 = parseIntStrict (a2Str, "V3000 bond atom2")
              val d1 =
                case IntMap.find (!atomMap, e1) of
                  SOME d => d
                | NONE => ChemError.fail (ChemError.Format, "V30-BOND-ATOM",
                    "unknown V3000 atom id " ^ Int.toString e1)
              val d2 =
                case IntMap.find (!atomMap, e2) of
                  SOME d => d
                | NONE => ChemError.fail (ChemError.Format, "V30-BOND-ATOM",
                    "unknown V3000 atom id " ^ Int.toString e2)
              val (ord, isAr) = molBondTypeToOrder bt
              val cfgRef = ref 0
              fun handleKv tok =
                case splitKv tok of
                  NONE => ()
                | SOME (k, v) =>
                    if k = "CFG" then cfgRef := parseIntStrict (v, "V3000 bond CFG")
                    else ()
              val () = List.app handleKv kvs
              val (bSt, bDir) =
                case !cfgRef of
                  0 => (ChemMol.BondStereoNone, ChemMol.DirNone)
                | 1 =>
                    if ord = ChemMol.Single orelse ord = ChemMol.Dative orelse ord = ChemMol.BondAny then
                      (hasWedgeOrHash := true; (ChemMol.BondStereoNone, ChemMol.DirWedge))
                    else (ChemMol.BondStereoNone, ChemMol.DirNone)
                | 2 =>
                    if ord = ChemMol.Double then (ChemMol.StereoEither, ChemMol.DirNone)
                    else (ChemMol.BondStereoNone, ChemMol.DirWavy)
                | 3 =>
                    if ord = ChemMol.Single orelse ord = ChemMol.Dative orelse ord = ChemMol.BondAny then
                      (hasWedgeOrHash := true; (ChemMol.BondStereoNone, ChemMol.DirHash))
                    else (ChemMol.BondStereoNone, ChemMol.DirNone)
                | _ => (ChemMol.BondStereoNone, ChemMol.DirNone)
            in
              ignore (ChemMol.Builder.addBond (bld, mkBond (d1, d2, ord, isAr, bSt, bDir)));
              bondCountRef := cnt + 1
            end
        | _ =>
            ChemError.fail (ChemError.Format, "V30-BOND-LINE",
              "malformed V3000 BOND line")

      fun parseCollectionStmt (toks : string list) : unit =
        case toks of
          [] => ()
        | name :: kvs =>
            let
              val kindOpt =
                if name = "MDLV30/STEABS" then SOME ChemMol.StereoAbs
                else if String.isPrefix "MDLV30/STERAC" name then
                  let
                    val nStr = String.substring (name, 13, String.size name - 13)
                    val gn = parseIntStrict (nStr, "V3000 STERAC")
                  in
                    if gn <= 0 then
                      ChemError.fail (ChemError.Format, "V30-STERAC",
                        "V3000 STERAC group number must be positive")
                    else SOME (ChemMol.StereoAnd gn)
                  end
                else if String.isPrefix "MDLV30/STEREL" name then
                  let
                    val nStr = String.substring (name, 13, String.size name - 13)
                    val gn = parseIntStrict (nStr, "V3000 STEREL")
                  in
                    if gn <= 0 then
                      ChemError.fail (ChemError.Format, "V30-STEREL",
                        "V3000 STEREL group number must be positive")
                    else SOME (ChemMol.StereoOr gn)
                  end
                else NONE
            in
              case kindOpt of
                NONE => ()
              | SOME kind =>
                  let
                    val atomsOpt =
                      List.find (fn tok =>
                        case splitKv tok of
                          SOME ("ATOMS", _) => true
                        | _ => false) kvs
                  in
                    case atomsOpt of
                      NONE => ()
                    | SOME tok =>
                        case splitKv tok of
                          SOME (_, listStr) =>
                            let
                              val extIds = parseParenIntList (lim, listStr, "V3000 COLLECTION ATOMS")
                              val denseIds = List.map (fn eid =>
                                case IntMap.find (!atomMap, eid) of
                                  SOME d => d
                                | NONE => ChemError.fail (ChemError.Format, "V30-COLL-ATOM",
                                    "unknown V3000 atom id in collection")) extIds
                            in
                              ChemMol.Builder.addStereoGroup (bld, {kind = kind, atoms = denseIds})
                            end
                        | NONE => ()
                  end
            end

      fun processStmt stmt =
        let val toks = tokenizeV30 stmt
        in
          case (!secRef, toks) of
            (_, []) => ()
          | (Top, ["BEGIN", "CTAB"]) => secRef := Ctab
          | (Ctab, ["END", "CTAB"]) => (sawEndCtab := true; secRef := Top)
          | (Ctab, "COUNTS" :: naStr :: nbStr :: _) =>
              let
                val na = parseIntBounded (naStr, 0, #maxAtoms lim,
                  ChemError.LimitExceeded, "V30-MAX-ATOMS", "V3000 COUNTS atoms")
                val nb = parseIntBounded (nbStr, 0, #maxBonds lim,
                  ChemError.LimitExceeded, "V30-MAX-BONDS", "V3000 COUNTS bonds")
              in
                expectedAtoms := na;
                expectedBonds := nb
              end
          | (Ctab, ["BEGIN", "ATOM"]) => secRef := AtomSec
          | (AtomSec, ["END", "ATOM"]) => secRef := Ctab
          | (AtomSec, _) => parseAtomStmt toks
          | (Ctab, ["BEGIN", "BOND"]) => secRef := BondSec
          | (BondSec, ["END", "BOND"]) => secRef := Ctab
          | (BondSec, _) => parseBondStmt toks
          | (Ctab, ["BEGIN", "COLLECTION"]) => secRef := CollSec
          | (CollSec, ["END", "COLLECTION"]) => secRef := Ctab
          | (CollSec, _) => parseCollectionStmt toks
          | (Ctab, "BEGIN" :: _) => secRef := OtherSec
          | (OtherSec, "END" :: _) => secRef := Ctab
          | _ => ()
        end

      val () = List.app processStmt stmts
      val () =
        if not (!sawEndCtab) then
          ChemError.fail (ChemError.Format, "V30-TRUNCATED", "missing M  V30 END CTAB")
        else if !expectedAtoms >= 0 andalso !atomCountRef <> !expectedAtoms then
          ChemError.fail (ChemError.Format, "V30-COUNTS",
            "V3000 atom count mismatch with COUNTS")
        else if !expectedBonds >= 0 andalso !bondCountRef <> !expectedBonds then
          ChemError.fail (ChemError.Format, "V30-COUNTS",
            "V3000 bond count mismatch with COUNTS")
        else ()

      val () =
        if !atomCountRef > 0 then
          let
            val dimFlag = sliceTrim (line2, 20, 22)
            val is3d =
              if !hasWedgeOrHash andalso not (!hasNonZeroZ) then false
              else if dimFlag = "3D" then true
              else if dimFlag = "2D" then false
              else !hasNonZeroZ
          in
            ChemMol.Builder.setConformer (bld, {
              id = 0,
              is3d = is3d,
              coords = Vector.fromList (List.rev (!coordsRev))
            })
          end
        else ()
      val rawV30 = ChemMol.Builder.freeze bld
      val finalV30 =
        if !hasWedgeOrHash orelse !hasNonZeroZ then rawV30
        else
          let
            val nV = ChemMol.atomCount rawV30
            val fb = ChemMol.Builder.fromMol rawV30
            fun upd i =
              if i >= nV then ()
              else
                let
                  val at = ChemMol.atom (rawV30, i)
                  val st' =
                    case List.find (fn (k, _) => k = "v30_cfg") (#props at) of
                      SOME (_, "1") => ChemMol.TetraCW
                    | SOME (_, "2") => ChemMol.TetraCCW
                    | _ => #stereo at
                in
                  if st' <> #stereo at then
                    ChemMol.Builder.setAtom (fb, i, {
                      atomicNum = #atomicNum at, formalCharge = #formalCharge at,
                      isotope = #isotope at, explicitH = #explicitH at,
                      implicitH = #implicitH at, radicals = #radicals at,
                      aromatic = #aromatic at, hybridization = #hybridization at,
                      stereo = st', cip = #cip at, atomMap = #atomMap at,
                      props = #props at
                    })
                  else ();
                  upd (i + 1)
                end
            val () = upd 0
          in
            ChemMol.Builder.freeze fb
          end
    in
      sanitizeMolSafe (lim, finalV30)
    end

  fun parseMolLines (lim : ChemLimits.limits, lines : string list) : ChemMol.t =
    case lines of
      title :: line2 :: _ :: countsLine :: rest =>
        if String.isSubstring "V3000" countsLine then
          parseV3000Lines (lim, trim title, line2, rest)
        else
          parseV2000Lines (lim, trim title, line2, countsLine, rest)
    | _ =>
        ChemError.fail (ChemError.Format, "MOL-HEADER",
          "MDL Molfile requires at least 4 header/counts lines")

  fun parseMolWith (lim : ChemLimits.limits) (s : string) : ChemMol.t =
    (checkInputBytes (lim, s, "MOL-INPUT-BYTES");
     parseMolLines (lim, splitLines s))

  fun parseMol (s : string) : ChemMol.t =
    parseMolWith ChemLimits.defaults s

  fun sanitizeTitle (s : string) : string =
    let val clean = String.map (fn c => if c = #"\n" orelse c = #"\r" then #" " else c) s
    in
      if String.size clean > 80 then String.substring (clean, 0, 80) else clean
    end

  fun toMolV2000 (mol : ChemMol.t) : string =
    let
      val n = ChemMol.atomCount mol
      val m = ChemMol.bondCount mol
      val () =
        if n > 999 orelse m > 999 then
          ChemError.fail (ChemError.Format, "MOL-V2000-LIMIT",
            "V2000 supports at most 999 atoms and 999 bonds")
        else ()
      val coordsOpt = primaryConformerCoords mol
      val dimStr =
        case coordsOpt of
          SOME (true, _) => "3D"
        | _ => "2D"
      val isChiral =
        List.exists (fn sg => #kind sg = ChemMol.StereoAbs) (ChemMol.stereoGroups mol)
      val buf = CharBuf.new 512
      val () = CharBuf.pushString (buf, sanitizeTitle (ChemMol.title mol) ^ "\n")
      val () = CharBuf.pushString (buf, "  RuneChem          " ^ dimStr ^ "\n\n")
      val () = CharBuf.pushString (buf,
        fmtIntWidth (3, n) ^ fmtIntWidth (3, m)
        ^ "  0  0" ^ (if isChiral then "  1" else "  0")
        ^ "  0  0  0  0  0999 V2000\n")

      val chgList = ref ([] : (int * int) list)
      val isoList = ref ([] : (int * int) list)
      val radList = ref ([] : (int * int) list)

      fun writeAtoms i =
        if i >= n then ()
        else
          let
            val at = ChemMol.atom (mol, i)
            val (x, y, z) = atomCoordsAt (coordsOpt, i)
            val sym = ChemElement.symbol (#atomicNum at)
            val aam = Option.getOpt (#atomMap at, 0)
            val () =
              if #formalCharge at <> 0 then chgList := (i + 1, #formalCharge at) :: !chgList else ()
            val () =
              case #isotope at of
                SOME iso => isoList := (i + 1, iso) :: !isoList
              | NONE => ()
            val () =
              if #radicals at > 0 then radList := (i + 1, electronsToRadCode (#radicals at)) :: !radList
              else ()
          in
            CharBuf.pushString (buf,
              fmtRealWidth (10, 4, x)
              ^ fmtRealWidth (10, 4, y)
              ^ fmtRealWidth (10, 4, z)
              ^ " " ^ padRight (3, sym)
              ^ " 0  0  0  0  0  0  0  0  0"
              ^ fmtIntWidth (3, aam)
              ^ "  0  0\n");
            writeAtoms (i + 1)
          end
      val () = writeAtoms 0

      fun writeBonds b =
        if b >= m then ()
        else
          let
            val bd = ChemMol.bond (mol, b)
            val bt = orderToMolBondType (#order bd)
            val st =
              case (#dir bd, #stereo bd) of
                (ChemMol.DirWedge, _) => 1
              | (ChemMol.DirHash, _) => 6
              | (ChemMol.DirWavy, _) => 4
              | (_, ChemMol.StereoEither) => if #order bd = ChemMol.Double then 3 else 4
              | _ => 0
          in
            CharBuf.pushString (buf,
              fmtIntWidth (3, #src bd + 1)
              ^ fmtIntWidth (3, #dst bd + 1)
              ^ fmtIntWidth (3, bt)
              ^ fmtIntWidth (3, st)
              ^ "  0  0  0\n");
            writeBonds (b + 1)
          end
      val () = writeBonds 0

      fun writeMChunks (tag : string, ps : (int * int) list) : unit =
        let
          fun take8 (0, xs, acc) = (List.rev acc, xs)
            | take8 (_, [], acc) = (List.rev acc, [])
            | take8 (k, x :: xs, acc) = take8 (k - 1, xs, x :: acc)
          fun emit [] = ()
            | emit xs =
                let val (chunk, rest) = take8 (8, xs, [])
                in
                  CharBuf.pushString (buf, tag ^ fmtIntWidth (3, List.length chunk));
                  List.app (fn (a, v) =>
                    CharBuf.pushString (buf, fmtIntWidth (4, a) ^ fmtIntWidth (4, v))) chunk;
                  CharBuf.pushChar (buf, #"\n");
                  emit rest
                end
        in
          emit (List.rev ps)
        end

      val () = writeMChunks ("M  CHG", !chgList)
      val () = writeMChunks ("M  ISO", !isoList)
      val () = writeMChunks ("M  RAD", !radList)
      val () = CharBuf.pushString (buf, "M  END\n")
    in
      CharBuf.toString buf
    end

  fun toMolV3000 (mol : ChemMol.t) : string =
    let
      val n = ChemMol.atomCount mol
      val m = ChemMol.bondCount mol
      val coordsOpt = primaryConformerCoords mol
      val dimStr =
        case coordsOpt of
          SOME (true, _) => "3D"
        | _ => "2D"
      val isChiral =
        List.exists (fn sg => #kind sg = ChemMol.StereoAbs) (ChemMol.stereoGroups mol)
      val buf = CharBuf.new 512
      val () = CharBuf.pushString (buf, sanitizeTitle (ChemMol.title mol) ^ "\n")
      val () = CharBuf.pushString (buf, "  RuneChem          " ^ dimStr ^ "\n\n")
      val () = CharBuf.pushString (buf, "  0  0  0     0  0            999 V3000\n")
      val () = CharBuf.pushString (buf, "M  V30 BEGIN CTAB\n")
      val () = CharBuf.pushString (buf,
        "M  V30 COUNTS " ^ Int.toString n ^ " " ^ Int.toString m ^ " 0 0 "
        ^ (if isChiral then "1" else "0") ^ "\n")

      val () = CharBuf.pushString (buf, "M  V30 BEGIN ATOM\n")
      fun writeAtoms i =
        if i >= n then ()
        else
          let
            val at = ChemMol.atom (mol, i)
            val (x, y, z) = atomCoordsAt (coordsOpt, i)
            val sym = ChemElement.symbol (#atomicNum at)
            val aam = Option.getOpt (#atomMap at, 0)
            val chgStr =
              if #formalCharge at <> 0 then " CHG=" ^ smlRealToAscii (Int.toString (#formalCharge at))
              else ""
            val isoStr =
              case #isotope at of
                SOME iso => " MASS=" ^ Int.toString iso
              | NONE => ""
            val radStr =
              if #radicals at > 0 then " RAD=" ^ Int.toString (electronsToRadCode (#radicals at))
              else ""
          in
            CharBuf.pushString (buf,
              "M  V30 " ^ Int.toString (i + 1) ^ " " ^ sym
              ^ " " ^ fmtRealFixed 4 x ^ " " ^ fmtRealFixed 4 y ^ " " ^ fmtRealFixed 4 z
              ^ " " ^ Int.toString aam ^ chgStr ^ isoStr ^ radStr ^ "\n");
            writeAtoms (i + 1)
          end
      val () = writeAtoms 0
      val () = CharBuf.pushString (buf, "M  V30 END ATOM\n")

      val () = CharBuf.pushString (buf, "M  V30 BEGIN BOND\n")
      fun writeBonds b =
        if b >= m then ()
        else
          let
            val bd = ChemMol.bond (mol, b)
            val bt = orderToMolBondType (#order bd)
            val cfgStr =
              case (#dir bd, #stereo bd) of
                (ChemMol.DirWedge, _) => " CFG=1"
              | (ChemMol.DirHash, _) => " CFG=3"
              | (ChemMol.DirWavy, _) => " CFG=2"
              | (_, ChemMol.StereoEither) => if #order bd = ChemMol.Double then " CFG=2" else ""
              | _ => ""
          in
            CharBuf.pushString (buf,
              "M  V30 " ^ Int.toString (b + 1) ^ " " ^ Int.toString bt
              ^ " " ^ Int.toString (#src bd + 1) ^ " " ^ Int.toString (#dst bd + 1)
              ^ cfgStr ^ "\n");
            writeBonds (b + 1)
          end
      val () = writeBonds 0
      val () = CharBuf.pushString (buf, "M  V30 END BOND\n")

      val sgs = ChemMol.stereoGroups mol
      val () =
        if List.null sgs then ()
        else
          (CharBuf.pushString (buf, "M  V30 BEGIN COLLECTION\n");
           List.app (fn {kind, atoms} =>
             let
               val kName =
                 case kind of
                   ChemMol.StereoAbs => "MDLV30/STEABS"
                 | ChemMol.StereoAnd k => "MDLV30/STERAC" ^ Int.toString k
                 | ChemMol.StereoOr k => "MDLV30/STEREL" ^ Int.toString k
               val aStrs = List.map (fn a => Int.toString (a + 1)) atoms
               val prefix = "M  V30 " ^ kName ^ " ATOMS=(" ^ Int.toString (List.length atoms)
               fun emitAtoms ([], curLine) = CharBuf.pushString (buf, curLine ^ ")\n")
                 | emitAtoms (x :: xs, curLine) =
                     if String.size curLine + 1 + String.size x > 74 then
                       (CharBuf.pushString (buf, curLine ^ " -\n");
                        emitAtoms (xs, "M  V30 " ^ x))
                     else
                       emitAtoms (xs, curLine ^ " " ^ x)
             in
               emitAtoms (aStrs, prefix)
             end) sgs;
           CharBuf.pushString (buf, "M  V30 END COLLECTION\n"))

      val () = CharBuf.pushString (buf, "M  V30 END CTAB\nM  END\n")
    in
      CharBuf.toString buf
    end

  (* ---- SDF Records & Constant-Memory Streaming SdfStream ---- *)

  fun extractTagName (headerLine : string) : string option =
    let
      val n = String.size headerLine
      fun findChar (c, i) =
        if i >= n then NONE
        else if String.sub (headerLine, i) = c then SOME i
        else findChar (c, i + 1)
    in
      case findChar (#"<", 0) of
        NONE => NONE
      | SOME lo =>
          case findChar (#">", lo + 1) of
            NONE => NONE
          | SOME hi => SOME (String.substring (headerLine, lo + 1, hi - lo - 1))
    end

  fun parseSdfRecordLines (lim : ChemLimits.limits, lines : string list) : ChemMol.t =
    let
      fun splitAtMEnd (_, [], _) =
            ChemError.fail (ChemError.Format, "SDF-NO-MEND",
              "SDF record missing M  END terminator")
        | splitAtMEnd (lineIdx, ln :: lns, acc) =
            if lineIdx >= 4 andalso String.isPrefix "M  END" ln then
              (List.rev (ln :: acc), lns)
            else splitAtMEnd (lineIdx + 1, lns, ln :: acc)

      val (ctabLines, propLines) = splitAtMEnd (0, lines, [])
      val mol0 = parseMolLines (lim, ctabLines)

      fun readPropValues ([], acc) = (String.concatWith "\n" (List.rev acc), [])
        | readPropValues (ln :: lns, acc) =
            if trim ln = "" then (String.concatWith "\n" (List.rev acc), lns)
            else readPropValues (lns, ln :: acc)

      fun parseProps ([], m) = m
        | parseProps (ln :: lns, m) =
            if String.isPrefix ">" ln then
              case extractTagName ln of
                NONE => parseProps (lns, m)
              | SOME key =>
                  let val (v, rest) = readPropValues (lns, [])
                  in parseProps (rest, ChemMol.setProp (m, key, v))
                  end
            else parseProps (lns, m)
    in
      parseProps (propLines, mol0)
    end

  fun parseSdfWith (lim : ChemLimits.limits) (s : string) : ChemMol.t list =
    let
      val () = checkInputBytes (lim, s, "SDF-INPUT-BYTES")
      val lines = splitLines s
      fun collectRecords ([], curRev, acc) =
            let val cur = List.rev curRev
            in
              if List.all (fn l => trim l = "") cur then List.rev acc
              else List.rev (parseSdfRecordLines (lim, cur) :: acc)
            end
        | collectRecords (ln :: lns, curRev, acc) =
            if trim ln = "$$$$" then
              let val recLines = List.rev curRev
              in
                if List.null recLines then
                  ChemError.fail (ChemError.Format, "SDF-EMPTY-REC", "empty SDF record before $$$$")
                else
                  collectRecords (lns, [], parseSdfRecordLines (lim, recLines) :: acc)
              end
            else collectRecords (lns, ln :: curRev, acc)
    in
      collectRecords (lines, [], [])
    end

  fun parseSdf (s : string) : ChemMol.t list =
    parseSdfWith ChemLimits.defaults s

  fun toSdf (mols : ChemMol.t list) : string =
    let
      val buf = CharBuf.new 1024
      fun cleanPropKey k =
        String.map (fn c => if c = #">" orelse c = #"<" orelse c = #"\n" orelse c = #"\r" then #"_" else c) k
      fun emitOne mol =
        let
          val useV3000 =
            ChemMol.atomCount mol > 999
            orelse ChemMol.bondCount mol > 999
            orelse not (List.null (ChemMol.stereoGroups mol))
          val body = if useV3000 then toMolV3000 mol else toMolV2000 mol
        in
          CharBuf.pushString (buf, body);
          List.app (fn (k, v) =>
            CharBuf.pushString (buf, ">  <" ^ cleanPropKey k ^ ">\n" ^ v ^ "\n\n"))
            (ChemMol.props mol);
          CharBuf.pushString (buf, "$$$$\n")
        end
    in
      List.app emitOne mols;
      CharBuf.toString buf
    end

  structure SdfStream =
  struct
    datatype codec =
        CodecPlain
      | CodecGzip of Gzip.inflater
      | CodecBzip2 of Bzip2.inflater
      | CodecXz of Xz.inflater
      | CodecZstd of Zstd.inflater

    type stream = {
      lim : ChemLimits.limits,
      src : ByteSource.source,
      pb : PullBuf.t,
      chunk : Word8Vector.vector ref,
      chunkPos : int ref,
      lineBuf : ByteBuf.t,
      firstLine : bool ref,
      skipNextLf : bool ref,
      eof : bool ref,
      closed : bool ref
    }

    fun mapCompressError (ex : exn) : 'a =
      case ex of
        Deflate.CompressError {code, message, ...} =>
          if code = "OUTPUT-LIMIT" orelse code = "ZSTD-WINDOW-LIMIT" orelse code = "LZMA-DICT-LIMIT" then
            ChemError.fail (ChemError.LimitExceeded, code, message)
          else
            ChemError.fail (ChemError.Format, code, message)
      | PullBuf.StreamLimitExceeded {limit} =>
          ChemError.fail (ChemError.LimitExceeded, "SDF-DECOMP-LIMIT",
            "decompressed stream exceeds limit " ^ IntInf.toString limit)
      | IO.Io {name, function, ...} =>
          ChemError.fail (ChemError.Format, "SDF-IO",
            "I/O error in " ^ function ^ " for " ^ name)
      | _ => raise ex

    fun detectCodec (lim : ChemLimits.limits, pathOpt : string option, head : Word8Vector.vector) : codec =
      let
        val maxDecompPos = IntInf.max (IntInf.fromInt 0, #maxDecompressedBytes lim)
        val maxOut = SOME maxDecompPos
        val maxWin = IntInf.min (maxDecompPos, Zstd.defaultMaxWindowBytes)
        val maxDictOpt =
          case #maxDictSize Xz.defaultDecodeOptions of
            NONE =>
              let val maxI = IntInf.fromInt (Option.getOpt (Int.maxInt, 1073741823))
              in SOME (IntInf.toInt (IntInf.min (maxDecompPos, maxI)))
              end
          | SOME d => SOME (IntInf.toInt (IntInf.min (maxDecompPos, IntInf.fromInt d)))
        fun mkXz () =
          CodecXz (Xz.newInflater {
            maxOutput = maxOut,
            maxDictSize = maxDictOpt,
            verifyCheck = true,
            concatenated = true
          })
        fun mkZstd () =
          CodecZstd (Zstd.newInflater {
            maxOutput = maxOut,
            maxWindowBytes = SOME maxWin,
            multiFrame = true
          })
        val n = Word8Vector.length head
        fun hasSuffix suf =
          case pathOpt of
            SOME p => String.isSuffix suf (String.map Char.toLower p)
          | NONE => false
      in
        if n = 0 then CodecPlain
        else if Gzip.isGzip head then CodecGzip (Gzip.newInflater {maxOutput = maxOut})
        else if Bzip2.isBzip2 head then CodecBzip2 (Bzip2.newInflater {maxOutput = maxOut, multiStream = true})
        else if Xz.isXz head then mkXz ()
        else if Zstd.isZstd head then mkZstd ()
        else if hasSuffix ".gz" then CodecGzip (Gzip.newInflater {maxOutput = maxOut})
        else if hasSuffix ".bz2" then CodecBzip2 (Bzip2.newInflater {maxOutput = maxOut, multiStream = true})
        else if hasSuffix ".xz" then mkXz ()
        else if hasSuffix ".zst" then mkZstd ()
        else CodecPlain
      end

    fun openInternal (lim : ChemLimits.limits, pathOpt : string option, src : ByteSource.source) : stream =
      let
        val () = ChemLimits.validate lim
        val head = ByteSource.readAt (src, IntInf.fromInt 0, 6)
          handle ex => mapCompressError ex
        val codec = detectCodec (lim, pathOpt, head)
        val srcPos = ref (IntInf.fromInt 0)
        val rawEof = ref false
        val isCompressed =
          case codec of
            CodecPlain => false
          | _ => true

        fun readRawChunk () : Word8Vector.vector =
          let
            val v = ByteSource.readAt (src, !srcPos, 16384)
              handle ex => mapCompressError ex
            val got = Word8Vector.length v
          in
            srcPos := IntInf.+ (!srcPos, IntInf.fromInt got);
            v
          end

        fun nextChunk () : Word8VectorSlice.slice option =
          if !rawEof then NONE
          else
            case codec of
              CodecPlain =>
                let val v = readRawChunk ()
                in
                  if Word8Vector.length v = 0 then (rawEof := true; NONE)
                  else SOME (Word8VectorSlice.full v)
                end
            | CodecGzip inf =>
                let
                  fun pull () =
                    let val v = readRawChunk ()
                    in
                      if Word8Vector.length v = 0 then
                        (rawEof := true;
                         (Gzip.finishInflate inf handle ex => mapCompressError ex);
                         NONE)
                      else
                        let
                          val {out, ...} =
                            Gzip.inflateChunk (inf, Word8VectorSlice.full v)
                            handle ex => mapCompressError ex
                        in
                          if Word8Vector.length out > 0 then SOME (Word8VectorSlice.full out)
                          else pull ()
                        end
                    end
                in
                  pull ()
                end
            | CodecBzip2 inf =>
                let
                  fun pull () =
                    let val v = readRawChunk ()
                    in
                      if Word8Vector.length v = 0 then
                        (rawEof := true;
                         (Bzip2.finishInflate inf handle ex => mapCompressError ex);
                         NONE)
                      else
                        let
                          val {out, ...} =
                            Bzip2.inflateChunk (inf, Word8VectorSlice.full v)
                            handle ex => mapCompressError ex
                        in
                          if Word8Vector.length out > 0 then SOME (Word8VectorSlice.full out)
                          else pull ()
                        end
                    end
                in
                  pull ()
                end
            | CodecXz inf =>
                let
                  fun pull () =
                    let val v = readRawChunk ()
                    in
                      if Word8Vector.length v = 0 then
                        (rawEof := true;
                         (Xz.finishInflate inf handle ex => mapCompressError ex);
                         NONE)
                      else
                        let
                          val {out, ...} =
                            Xz.inflateChunk (inf, Word8VectorSlice.full v)
                            handle ex => mapCompressError ex
                        in
                          if Word8Vector.length out > 0 then SOME (Word8VectorSlice.full out)
                          else pull ()
                        end
                    end
                in
                  pull ()
                end
            | CodecZstd inf =>
                let
                  fun pull () =
                    let val v = readRawChunk ()
                    in
                      if Word8Vector.length v = 0 then
                        (rawEof := true;
                         (Zstd.finishInflate inf handle ex => mapCompressError ex);
                         NONE)
                      else
                        let
                          val {out, ...} =
                            Zstd.inflateChunk (inf, Word8VectorSlice.full v)
                            handle ex => mapCompressError ex
                        in
                          if Word8Vector.length out > 0 then SOME (Word8VectorSlice.full out)
                          else pull ()
                        end
                    end
                in
                  pull ()
                end

        val pb = PullBuf.fromChunks {
          nextChunk = nextChunk,
          maxBytes = if isCompressed then SOME (#maxDecompressedBytes lim) else NONE
        }
      in
        {
          lim = lim,
          src = src,
          pb = pb,
          chunk = ref (Word8Vector.fromList []),
          chunkPos = ref 0,
          lineBuf = ByteBuf.new 128,
          firstLine = ref true,
          skipNextLf = ref false,
          eof = ref false,
          closed = ref false
        }
      end

    fun openSource (lim : ChemLimits.limits) (src : ByteSource.source) : stream =
      openInternal (lim, NONE, src)

    fun openFile (lim : ChemLimits.limits) (path : string) : stream =
      let
        val src = ByteSource.fromFile path
          handle ex => mapCompressError ex
      in
        openInternal (lim, SOME path, src)
        handle ex => (ByteSource.close src handle _ => (); raise ex)
      end

    fun close (strm : stream) : unit =
      if !(#closed strm) then ()
      else
        (#closed strm := true;
         #eof strm := true;
         ByteSource.close (#src strm) handle _ => ())

    fun readLine (strm : stream) : string option =
      if !(#eof strm) orelse !(#closed strm) then NONE
      else
        let
          val lb = #lineBuf strm
          val () = ByteBuf.clear lb
          val maxLineBytes = #maxInputBytes (#lim strm)
          val seenAny = ref false

          fun finishLine (raw : string) : string =
            if !(#firstLine strm) then
              (#firstLine strm := false; stripUtf8Bom raw)
            else raw

          fun refill () : bool =
            let
              val v = PullBuf.takeUpTo (#pb strm, 8192)
                handle ex => mapCompressError ex
              val len = Word8Vector.length v
            in
              if len = 0 then (#eof strm := true; false)
              else (#chunk strm := v; #chunkPos strm := 0; true)
            end

          fun scan () : string option =
            let
              val v = !(#chunk strm)
              val n = Word8Vector.length v
              val pos = !(#chunkPos strm)
            in
              if pos >= n then
                if refill () then scan ()
                else if not (!seenAny) andalso ByteBuf.length lb = 0 then NONE
                else SOME (finishLine (stripTrailingCr (ByteBuf.toString lb)))
              else if !(#skipNextLf strm) then
                (#skipNextLf strm := false;
                 if Word8Vector.sub (v, pos) = 0wx0A then
                   (#chunkPos strm := pos + 1; scan ())
                 else scan ())
              else
                let
                  val () = seenAny := true
                  fun findEol i =
                    if i >= n then ~1
                    else
                      let val b = Word8Vector.sub (v, i)
                      in if b = 0wx0A orelse b = 0wx0D then i else findEol (i + 1)
                      end
                  val eolIdx = findEol pos
                in
                  if eolIdx >= 0 then
                    let
                      val take = eolIdx - pos
                      val b = Word8Vector.sub (v, eolIdx)
                      val () =
                        if IntInf.> (IntInf.fromInt (ByteBuf.length lb + take), maxLineBytes) then
                          ChemError.fail (ChemError.LimitExceeded, "SDF-LINE-BYTES",
                            "SDF line exceeds maxInputBytes")
                        else ()
                    in
                      if take > 0 then
                        ByteBuf.pushSlice (lb, Word8VectorSlice.slice (v, pos, SOME take))
                      else ();
                      if b = 0wx0D then
                        if eolIdx + 1 < n andalso Word8Vector.sub (v, eolIdx + 1) = 0wx0A then
                          #chunkPos strm := eolIdx + 2
                        else if eolIdx + 1 >= n then
                          (#chunkPos strm := n; #skipNextLf strm := true)
                        else
                          #chunkPos strm := eolIdx + 1
                      else
                        #chunkPos strm := eolIdx + 1;
                      SOME (finishLine (ByteBuf.toString lb))
                    end
                  else
                    let
                      val take = n - pos
                      val () =
                        if IntInf.> (IntInf.fromInt (ByteBuf.length lb + take), maxLineBytes) then
                          ChemError.fail (ChemError.LimitExceeded, "SDF-LINE-BYTES",
                            "SDF line exceeds maxInputBytes")
                        else ()
                    in
                      ByteBuf.pushSlice (lb, Word8VectorSlice.slice (v, pos, SOME take));
                      #chunkPos strm := n;
                      scan ()
                    end
                end
            end
        in
          scan ()
        end

    fun next (strm : stream) : ChemMol.t option =
      if !(#closed strm) orelse !(#eof strm) then NONE
      else
        let
          val maxRecBytes = #maxInputBytes (#lim strm)
          val recBytes = ref (IntInf.fromInt 0)
          fun readRec linesRev =
            case readLine strm of
              NONE =>
                let val lines = List.rev linesRev
                in
                  if List.null lines orelse List.all (fn l => trim l = "") lines then NONE
                  else SOME (parseSdfRecordLines (#lim strm, lines))
                end
            | SOME ln =>
                if trim ln = "$$$$" then
                  let val lines = List.rev linesRev
                  in
                    if List.null lines then
                      ChemError.fail (ChemError.Format, "SDF-EMPTY-REC",
                        "empty SDF record before $$$$")
                    else SOME (parseSdfRecordLines (#lim strm, lines))
                  end
                else
                  let
                    val nextBytes = IntInf.+ (!recBytes, IntInf.fromInt (String.size ln + 1))
                  in
                    if IntInf.> (nextBytes, maxRecBytes) then
                      ChemError.fail (ChemError.LimitExceeded, "SDF-REC-BYTES",
                        "SDF record exceeds maxInputBytes")
                    else
                      (recBytes := nextBytes;
                       readRec (ln :: linesRev))
                  end
        in
          readRec []
        end
  end

  (* ---- Tripos MOL2 ---- *)

  fun sybylTypeToElemAndProps (stype : string) : int * bool * ChemMol.hybridization * int =
    let
      val (prefix, suffix) =
        let
          val n = String.size stype
          fun findDot i =
            if i >= n then (stype, "")
            else if String.sub (stype, i) = #"." then
              (String.substring (stype, 0, i), String.substring (stype, i + 1, n - i - 1))
            else findDot (i + 1)
        in
          findDot 0
        end
      val (zNum, _) = resolveElementSymbol (prefix, "MOL2 atom type")
      val isArom = (suffix = "ar")
      val hyb =
        if suffix = "ar" orelse suffix = "2" orelse suffix = "pl3"
           orelse suffix = "am" orelse suffix = "co2" orelse suffix = "cat"
        then ChemMol.Sp2
        else if suffix = "1" then ChemMol.Sp
        else if suffix = "3" orelse suffix = "4" orelse suffix = "O" orelse suffix = "O2" then
          ChemMol.Sp3
        else ChemMol.HybUnspecified
      val chg = if stype = "N.4" then 1 else 0
    in
      (zNum, isArom, hyb, chg)
    end

  fun mol2BondOrder (btype : string) : ChemMol.bond_order * bool * bool =
    if btype = "1" then (ChemMol.Single, false, false)
    else if btype = "2" then (ChemMol.Double, false, false)
    else if btype = "3" then (ChemMol.Triple, false, false)
    else if btype = "ar" then (ChemMol.Aromatic, true, true)
    else if btype = "am" then (ChemMol.Single, false, true)
    else if btype = "du" orelse btype = "un" then (ChemMol.BondAny, false, false)
    else if btype = "nc" then (ChemMol.Hydrogen, false, false)
    else
      ChemError.fail (ChemError.Format, "MOL2-BTYPE",
        "unsupported Tripos MOL2 bond type '" ^ btype ^ "'")

  fun parseMol2With (lim : ChemLimits.limits) (s : string) : ChemMol.t =
    let
      val () = checkInputBytes (lim, s, "MOL2-INPUT-BYTES")
      val lines = splitLines s
      datatype m2sec = NoneSec | MolSec of int | AtomSec | BondSec | SkipSec

      val bld = ChemMol.Builder.new ()
      val atomMap : int IntMap.map ref = ref IntMap.empty
      val sybylTypes : string DynArray.t = DynArray.new (16, "")
      val coordsRev : Geom3d.point3 list ref = ref []
      val hasNonZeroZ = ref false
      val atomCountRef = ref 0
      val bondCountRef = ref 0
      val sawMolecule = ref false
      val doneRecord = ref false
      val secRef = ref NoneSec

      fun handleLine ln =
        if !doneRecord then ()
        else
          let val t = trim ln
          in
            if String.isPrefix "#" t then ()
            else if t = "" then
              (case !secRef of
                 MolSec 0 => (ChemMol.Builder.setTitle (bld, ""); secRef := MolSec 1)
               | _ => ())
            else if String.isPrefix "@<TRIPOS>" t then
              let val secName = String.substring (t, 9, String.size t - 9)
              in
                if secName = "MOLECULE" then
                  (if !sawMolecule then (doneRecord := true; secRef := SkipSec)
                   else (sawMolecule := true; secRef := MolSec 0))
                else if secName = "ATOM" then secRef := AtomSec
                else if secName = "BOND" then secRef := BondSec
                else secRef := SkipSec
              end
            else
              case !secRef of
                NoneSec => ()
              | SkipSec => ()
              | MolSec 0 =>
                  (ChemMol.Builder.setTitle (bld, t);
                   secRef := MolSec 1)
              | MolSec 1 =>
                  let val toks = splitFields t
                  in
                    (case toks of
                       naStr :: nbStr :: _ =>
                         (ignore (parseIntBounded (naStr, 0, #maxAtoms lim,
                            ChemError.LimitExceeded, "MOL2-MAX-ATOMS", "MOL2 atom count"));
                          ignore (parseIntBounded (nbStr, 0, #maxBonds lim,
                            ChemError.LimitExceeded, "MOL2-MAX-BONDS", "MOL2 bond count")))
                     | [naStr] =>
                         ignore (parseIntBounded (naStr, 0, #maxAtoms lim,
                           ChemError.LimitExceeded, "MOL2-MAX-ATOMS", "MOL2 atom count"))
                     | [] => ());
                    secRef := MolSec 2
                  end
              | MolSec k => secRef := MolSec (k + 1)
              | AtomSec =>
                  let val toks = splitFields t
                  in
                    case toks of
                      idStr :: _ :: xStr :: yStr :: zStr :: stype :: _ =>
                        let
                          val cnt = !atomCountRef
                          val () =
                            if cnt >= #maxAtoms lim then
                              ChemError.fail (ChemError.LimitExceeded, "MOL2-MAX-ATOMS",
                                "MOL2 atom count exceeds maxAtoms")
                            else ()
                          val extId = parseIntStrict (idStr, "MOL2 atom id")
                          val () =
                            case IntMap.find (!atomMap, extId) of
                              SOME _ => ChemError.fail (ChemError.Format, "MOL2-DUP-ATOM",
                                "duplicate MOL2 atom id " ^ Int.toString extId)
                            | NONE => ()
                        val x = parseRealStrict (xStr, "MOL2 atom X")
                        val y = parseRealStrict (yStr, "MOL2 atom Y")
                        val z = parseRealStrict (zStr, "MOL2 atom Z")
                        val (zNum, isAr, hyb, chg) = sybylTypeToElemAndProps stype
                        val denseId = ChemMol.Builder.addAtom (bld, {
                          atomicNum = zNum,
                          formalCharge = chg,
                          isotope = NONE,
                          explicitH = 0,
                          implicitH = 0,
                          radicals = 0,
                          aromatic = isAr,
                          hybridization = hyb,
                          stereo = ChemMol.AtomStereoNone,
                          cip = NONE,
                          atomMap = NONE,
                          props = []
                        })
                      in
                        atomMap := IntMap.insert (!atomMap, extId, denseId);
                        DynArray.push (sybylTypes, stype);
                        atomCountRef := cnt + 1;
                        if Real.abs z > 1.0e~6 then hasNonZeroZ := true else ();
                        coordsRev := Geom3d.pt3 (x, y, z) :: !coordsRev
                      end
                  | _ =>
                      ChemError.fail (ChemError.Format, "MOL2-ATOM",
                        "malformed @<TRIPOS>ATOM line")
                end
            | BondSec =>
                let val toks = splitFields t
                in
                  case toks of
                    _ :: a1Str :: a2Str :: btype :: _ =>
                      let
                        val cnt = !bondCountRef
                        val () =
                          if cnt >= #maxBonds lim then
                            ChemError.fail (ChemError.LimitExceeded, "MOL2-MAX-BONDS",
                              "MOL2 bond count exceeds maxBonds")
                          else ()
                        val e1 = parseIntStrict (a1Str, "MOL2 bond origin")
                        val e2 = parseIntStrict (a2Str, "MOL2 bond target")
                        val d1 =
                          case IntMap.find (!atomMap, e1) of
                            SOME d => d
                          | NONE => ChemError.fail (ChemError.Format, "MOL2-BOND-ATOM",
                              "unknown MOL2 atom id " ^ Int.toString e1)
                        val d2 =
                          case IntMap.find (!atomMap, e2) of
                            SOME d => d
                          | NONE => ChemError.fail (ChemError.Format, "MOL2-BOND-ATOM",
                              "unknown MOL2 atom id " ^ Int.toString e2)
                        val (ord, isAr, isConj) = mol2BondOrder btype
                      in
                        ignore (ChemMol.Builder.addBond (bld, {
                          src = d1,
                          dst = d2,
                          order = ord,
                          aromatic = isAr,
                          conjugated = isConj,
                          stereo = ChemMol.BondStereoNone,
                          cip = NONE,
                          dir = ChemMol.DirNone,
                          stereoAtoms = NONE
                        }));
                        bondCountRef := cnt + 1
                      end
                  | _ =>
                      ChemError.fail (ChemError.Format, "MOL2-BOND",
                        "malformed @<TRIPOS>BOND line")
                end
        end

      val () = List.app handleLine lines
      val () =
        if not (!sawMolecule) then
          ChemError.fail (ChemError.Format, "MOL2-NO-HEADER",
            "missing @<TRIPOS>MOLECULE header")
        else ()
      val () =
        if !atomCountRef > 0 then
          ChemMol.Builder.setConformer (bld, {
            id = 0,
            is3d = !hasNonZeroZ,
            coords = Vector.fromList (List.rev (!coordsRev))
          })
        else ()

      val rawMol = ChemMol.Builder.freeze bld

      (* Normalize MOL2 resonant functional groups (e.g. O.co2 carboxylates / C.cat guanidinium)
         where Sybyl marks acyclic bonds as 'ar' so ChemPerceive.sanitize succeeds cleanly. *)
      val n = ChemMol.atomCount rawMol
      val m = ChemMol.bondCount rawMol
      val normBld = ChemMol.Builder.fromMol rawMol
      val fixCarboxy =
        let
          fun scanA a =
            if a >= n then ()
            else
              let
                val nbrs = ChemMol.neighbors (rawMol, a)
                val co2Nbrs =
                  List.filter (fn (nbr, b) =>
                    #order (ChemMol.bond (rawMol, b)) = ChemMol.Aromatic
                    andalso DynArray.sub (sybylTypes, nbr) = "O.co2") nbrs
              in
                (case co2Nbrs of
                   [(o1, b1), (o2, b2)] =>
                     let
                       val bd1 = ChemMol.bond (rawMol, b1)
                       val bd2 = ChemMol.bond (rawMol, b2)
                       val atO2 = ChemMol.atom (rawMol, o2)
                     in
                       ChemMol.Builder.setBond (normBld, b1, {
                         src = #src bd1, dst = #dst bd1, order = ChemMol.Double,
                         aromatic = false, conjugated = true, stereo = #stereo bd1,
                         cip = #cip bd1, dir = #dir bd1, stereoAtoms = #stereoAtoms bd1
                       });
                       ChemMol.Builder.setBond (normBld, b2, {
                         src = #src bd2, dst = #dst bd2, order = ChemMol.Single,
                         aromatic = false, conjugated = true, stereo = #stereo bd2,
                         cip = #cip bd2, dir = #dir bd2, stereoAtoms = #stereoAtoms bd2
                       });
                       ChemMol.Builder.setAtom (normBld, o2, {
                         atomicNum = #atomicNum atO2, formalCharge = ~1,
                         isotope = #isotope atO2, explicitH = #explicitH atO2,
                         implicitH = #implicitH atO2, radicals = #radicals atO2,
                         aromatic = false, hybridization = ChemMol.Sp2,
                         stereo = #stereo atO2, cip = #cip atO2,
                         atomMap = #atomMap atO2, props = #props atO2
                       })
                     end
                 | _ => ());
                (if DynArray.sub (sybylTypes, a) = "C.cat" then
                   let
                     val aromNbrs =
                       List.filter (fn (_, b) =>
                         #order (ChemMol.bond (rawMol, b)) = ChemMol.Aromatic) nbrs
                   in
                     case aromNbrs of
                       (n1, b1) :: rest =>
                         let
                           val bd1 = ChemMol.bond (rawMol, b1)
                           val atN1 = ChemMol.atom (rawMol, n1)
                         in
                           ChemMol.Builder.setBond (normBld, b1, {
                             src = #src bd1, dst = #dst bd1, order = ChemMol.Double,
                             aromatic = false, conjugated = true, stereo = #stereo bd1,
                             cip = #cip bd1, dir = #dir bd1, stereoAtoms = #stereoAtoms bd1
                           });
                           ChemMol.Builder.setAtom (normBld, n1, {
                             atomicNum = #atomicNum atN1, formalCharge = 1,
                             isotope = #isotope atN1, explicitH = #explicitH atN1,
                             implicitH = #implicitH atN1, radicals = #radicals atN1,
                             aromatic = false, hybridization = ChemMol.Sp2,
                             stereo = #stereo atN1, cip = #cip atN1,
                             atomMap = #atomMap atN1, props = #props atN1
                           });
                           List.app (fn (_, bx) =>
                             let val bdx = ChemMol.bond (rawMol, bx)
                             in
                               ChemMol.Builder.setBond (normBld, bx, {
                                 src = #src bdx, dst = #dst bdx, order = ChemMol.Single,
                                 aromatic = false, conjugated = true, stereo = #stereo bdx,
                                 cip = #cip bdx, dir = #dir bdx, stereoAtoms = #stereoAtoms bdx
                               })
                             end) rest
                         end
                     | [] => ()
                   end
                 else ());
                scanA (a + 1)
              end
          val () = scanA 0
        in
          ChemMol.Builder.freeze normBld
        end
    in
      sanitizeMolSafe (lim, fixCarboxy)
    end

  fun parseMol2 (s : string) : ChemMol.t =
    parseMol2With ChemLimits.defaults s

  fun sybylAtomType (mol : ChemMol.t, a : int) : string =
    let
      val at = ChemMol.atom (mol, a)
      val z = #atomicNum at
      val sym = ChemElement.symbol z
      val hyb = #hybridization at
    in
      if z = 0 then "Du"
      else if z = 1 then "H"
      else if z = 9 orelse z = 17 orelse z = 35 orelse z = 53 then sym
      else if #aromatic at then sym ^ ".ar"
      else if z = 6 then
        (case hyb of
           ChemMol.Sp => "C.1"
         | ChemMol.Sp2 => "C.2"
         | _ => "C.3")
      else if z = 7 then
        if #formalCharge at > 0 andalso ChemMol.degree (mol, a) + #explicitH at >= 4 then "N.4"
        else
          (case hyb of
             ChemMol.Sp => "N.1"
           | ChemMol.Sp2 =>
               if List.exists (fn (nbr, _) =>
                    #atomicNum (ChemMol.atom (mol, nbr)) = 6 andalso
                    List.exists (fn (n2, b2) =>
                      #atomicNum (ChemMol.atom (mol, n2)) = 8 andalso
                      #order (ChemMol.bond (mol, b2)) = ChemMol.Double)
                      (ChemMol.neighbors (mol, nbr))) (ChemMol.neighbors (mol, a))
               then "N.am" else "N.2"
           | _ => "N.3")
      else if z = 8 then
        (case hyb of
           ChemMol.Sp2 => "O.2"
         | _ => "O.3")
      else if z = 16 then
        let
          val dblO = List.foldl (fn ((nbr, b), acc) =>
            if #atomicNum (ChemMol.atom (mol, nbr)) = 8
               andalso #order (ChemMol.bond (mol, b)) = ChemMol.Double
            then acc + 1 else acc) 0 (ChemMol.neighbors (mol, a))
        in
          if dblO >= 2 then "S.O2"
          else if dblO = 1 then "S.O"
          else if hyb = ChemMol.Sp2 then "S.2"
          else "S.3"
        end
      else if z = 15 then "P.3"
      else sym
    end

  fun toMol2 (mol : ChemMol.t) : string =
    let
      val n = ChemMol.atomCount mol
      val m = ChemMol.bondCount mol
      val coordsOpt = primaryConformerCoords mol
      val tName =
        let val s = trim (ChemMol.title mol)
        in if s = "" then "molecule" else s
        end
      val buf = CharBuf.new 512
      val () = CharBuf.pushString (buf,
        "@<TRIPOS>MOLECULE\n"
        ^ tName ^ "\n"
        ^ Int.toString n ^ " " ^ Int.toString m ^ " 1 0 0\n"
        ^ "SMALL\n"
        ^ "NO_CHARGES\n\n"
        ^ "@<TRIPOS>ATOM\n")

      fun writeAtoms i =
        if i >= n then ()
        else
          let
            val sym = ChemElement.symbol (#atomicNum (ChemMol.atom (mol, i)))
            val aName = (if sym = "*" then "Du" else sym) ^ Int.toString (i + 1)
            val (x, y, z) = atomCoordsAt (coordsOpt, i)
            val stype = sybylAtomType (mol, i)
          in
            CharBuf.pushString (buf,
              fmtIntWidth (7, i + 1) ^ " " ^ padRight (8, aName)
              ^ fmtRealWidth (10, 4, x)
              ^ fmtRealWidth (10, 4, y)
              ^ fmtRealWidth (10, 4, z)
              ^ " " ^ padRight (7, stype) ^ " 1 LIG 0.0000\n");
            writeAtoms (i + 1)
          end
      val () = writeAtoms 0

      val () = CharBuf.pushString (buf, "@<TRIPOS>BOND\n")
      fun writeBonds b =
        if b >= m then ()
        else
          let
            val bd = ChemMol.bond (mol, b)
            val bt =
              case #order bd of
                ChemMol.Single => "1"
              | ChemMol.Double => "2"
              | ChemMol.Triple => "3"
              | ChemMol.Aromatic => "ar"
              | ChemMol.Hydrogen => "nc"
              | ChemMol.BondAny => "un"
              | ChemMol.Dative => "1"
              | ChemMol.Quadruple => "1"
          in
            CharBuf.pushString (buf,
              fmtIntWidth (6, b + 1)
              ^ fmtIntWidth (6, #src bd + 1)
              ^ fmtIntWidth (6, #dst bd + 1)
              ^ " " ^ bt ^ "\n");
            writeBonds (b + 1)
          end
      val () = writeBonds 0
    in
      CharBuf.toString buf
    end

  (* ---- XYZ & Extended XYZ + Bond Perception ---- *)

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

  fun parseExtXyzProperties (propStr : string) : (int option * int option * int option) =
    (* Properties=name:type:count:... -> returns (speciesCol, posCol, zCol) *)
    let
      val parts = String.fields (fn c => c = #":") propStr
      fun walk (name :: _ :: cntStr :: rest, col, spCol, posCol, zCol) =
            let
              val cnt = parseIntBounded (cntStr, 1, 65536, ChemError.Format, "XYZ-PROPS",
                "extXYZ Properties count")
              val () =
                if name = "pos" andalso cnt < 3 then
                  ChemError.fail (ChemError.Format, "XYZ-PROPS",
                    "extXYZ Properties 'pos' must have count >= 3")
                else ()
              val sp' = if name = "species" then SOME col else spCol
              val pos' = if name = "pos" then SOME col else posCol
              val z' = if name = "Z" orelse name = "numbers" then SOME col else zCol
              val nextCol = col + cnt
              val () =
                if nextCol > 1048576 then
                  ChemError.fail (ChemError.Format, "XYZ-PROPS",
                    "extXYZ Properties total columns out of bounds")
                else ()
            in
              walk (rest, nextCol, sp', pos', z')
            end
        | walk ([], _, spCol, posCol, zCol) = (spCol, posCol, zCol)
        | walk _ =
            ChemError.fail (ChemError.Format, "XYZ-PROPS",
              "malformed Extended XYZ Properties descriptor")
    in
      walk (parts, 0, NONE, NONE, NONE)
    end

  fun parseXyzWith (lim : ChemLimits.limits) (s : string) : ChemMol.t =
    let
      val () = checkInputBytes (lim, s, "XYZ-INPUT-BYTES")
      val lines = splitLines s
    in
      case lines of
        cntLine :: commentLine :: atomLines =>
          let
            val nAtoms = parseIntBounded (cntLine, 0, #maxAtoms lim,
              ChemError.LimitExceeded, "XYZ-MAX-ATOMS", "XYZ atom count")
            val kvs = parseExtXyzHeader commentLine
            val propSpec =
              case List.find (fn (k, _) => k = "Properties") kvs of
                SOME (_, v) => SOME (parseExtXyzProperties v)
              | NONE => NONE
            val (spCol, posCol, zCol) =
              case propSpec of
                SOME (spOpt, posOpt, zOpt) =>
                  (spOpt, Option.getOpt (posOpt, 1), zOpt)
              | NONE => (SOME 0, 1, NONE)

            val bld = ChemMol.Builder.new ()
            val () = ChemMol.Builder.setTitle (bld, trim commentLine)
            val () = List.app (fn (k, v) => ChemMol.Builder.setProp (bld, k, v)) kvs

            fun takeAtoms (0, _, acc) = List.rev acc
              | takeAtoms (_, [], _) =
                  ChemError.fail (ChemError.Format, "XYZ-TRUNCATED",
                    "truncated XYZ coordinate lines")
              | takeAtoms (k, ln :: lns, acc) =
                  if trim ln = "" then takeAtoms (k, lns, acc)
                  else takeAtoms (k - 1, lns, ln :: acc)

            val selectedLines = takeAtoms (nAtoms, atomLines, [])
            val coordsRev = ref ([] : Geom3d.point3 list)

            fun parseOne ln =
              let
                val toks = Vector.fromList (splitFields ln)
                val nt = Vector.length toks
                fun getCol idx =
                  if idx >= 0 andalso idx < nt then Vector.sub (toks, idx)
                  else ChemError.fail (ChemError.Format, "XYZ-COLS",
                    "too few columns in XYZ atom line")
                val zNum =
                  case zCol of
                    SOME zc =>
                      let val zv = parseIntStrict (getCol zc, "XYZ atomic number")
                      in
                        if zv >= 0 andalso zv <= ChemElement.maxAtomicNum then zv
                        else ChemError.fail (ChemError.Valence, "XYZ-Z",
                          "invalid atomic number in XYZ")
                      end
                  | NONE =>
                      let
                        val sp = getCol (Option.getOpt (spCol, 0))
                      in
                        case parseIntInfOpt sp of
                          SOME zvInf =>
                            if IntInf.>= (zvInf, IntInf.fromInt 0)
                               andalso IntInf.<= (zvInf, IntInf.fromInt ChemElement.maxAtomicNum)
                            then IntInf.toInt zvInf
                            else ChemError.fail (ChemError.Valence, "XYZ-Z",
                              "invalid atomic number in XYZ")
                        | NONE => #1 (resolveElementSymbol (sp, "XYZ atom"))
                      end
                val x = parseRealStrict (getCol posCol, "XYZ X")
                val y = parseRealStrict (getCol (posCol + 1), "XYZ Y")
                val z = parseRealStrict (getCol (posCol + 2), "XYZ Z")
              in
                ignore (ChemMol.Builder.addAtom (bld, emptyAtom zNum));
                coordsRev := Geom3d.pt3 (x, y, z) :: !coordsRev
              end

            val () = List.app parseOne selectedLines
            val () =
              if nAtoms > 0 then
                ChemMol.Builder.setConformer (bld, {
                  id = 0,
                  is3d = true,
                  coords = Vector.fromList (List.rev (!coordsRev))
                })
              else ()
          in
            ChemMol.Builder.freeze bld
          end
      | _ =>
          ChemError.fail (ChemError.Format, "XYZ-HEADER",
            "XYZ format requires atom count line and comment line")
    end

  fun parseXyz (s : string) : ChemMol.t =
    parseXyzWith ChemLimits.defaults s

  fun toXyz (mol : ChemMol.t) : string =
    let
      val n = ChemMol.atomCount mol
      val coordsOpt = primaryConformerCoords mol
      val buf = CharBuf.new 512
      val headerLine =
        case ChemMol.getProp (mol, "Lattice") of
          SOME lat =>
            let
              val pbcPart =
                case ChemMol.getProp (mol, "pbc") of
                  SOME p => " pbc=\"" ^ p ^ "\""
                | NONE => ""
            in
              "Lattice=\"" ^ lat ^ "\" Properties=species:S:1:pos:R:3" ^ pbcPart
            end
        | NONE => sanitizeTitle (ChemMol.title mol)
      val () = CharBuf.pushString (buf, Int.toString n ^ "\n" ^ headerLine ^ "\n")
      fun writeAtoms i =
        if i >= n then ()
        else
          let
            val sym = ChemElement.symbol (#atomicNum (ChemMol.atom (mol, i)))
            val (x, y, z) = atomCoordsAt (coordsOpt, i)
          in
            CharBuf.pushString (buf,
              padRight (4, sym)
              ^ " " ^ fmtRealWidth (12, 6, x)
              ^ " " ^ fmtRealWidth (12, 6, y)
              ^ " " ^ fmtRealWidth (12, 6, z) ^ "\n");
            writeAtoms (i + 1)
          end
      val () = writeAtoms 0
    in
      CharBuf.toString buf
    end

  val perceiveBonds : ChemLimits.limits -> ChemMol.t -> ChemMol.t =
    ChemGeom3d.perceiveBonds

  (* ---- Chemical Markup Language (CML via lib/xml) ---- *)

  fun xmlLocalName (el : Xml.element) : string =
    #localName (#name el)

  fun findChildLocal (el : Xml.element, lname : string) : Xml.element option =
    List.find (fn ch => xmlLocalName ch = lname) (Xml.childElements el)

  fun findChildrenLocal (el : Xml.element, lname : string) : Xml.element list =
    List.filter (fn ch => xmlLocalName ch = lname) (Xml.childElements el)

  fun cmlBondOrder (s : string) : ChemMol.bond_order * bool =
    let val t = trim s
    in
      if t = "1" orelse t = "S" orelse t = "s" then (ChemMol.Single, false)
      else if t = "2" orelse t = "D" orelse t = "d" then (ChemMol.Double, false)
      else if t = "3" orelse t = "T" orelse t = "t" then (ChemMol.Triple, false)
      else if t = "A" orelse t = "a" orelse t = "aromatic" then (ChemMol.Aromatic, true)
      else if t = "H" then (ChemMol.Hydrogen, false)
      else if t = "unknown" then (ChemMol.BondAny, false)
      else
        ChemError.fail (ChemError.Format, "CML-BORD",
          "unsupported CML bond order '" ^ t ^ "'")
    end

  fun parseCmlWith (lim : ChemLimits.limits) (s : string) : ChemMol.t =
    let
      val () = checkInputBytes (lim, s, "CML-INPUT-BYTES")
      val maxI = IntInf.fromInt (Option.getOpt (Int.maxInt, 1073741823))
      val xmlMaxBytes = IntInf.toInt (IntInf.min (#maxInputBytes lim, maxI))
      val xmlMaxExpanded = IntInf.toInt (IntInf.min (#maxDecompressedBytes lim, maxI))
      val baseLim = XmlConfig.defaultLimits
      val xmlCfg =
        XmlConfig.withLimits {
          maxInputBytes = SOME xmlMaxBytes,
          maxElementDepth = #maxElementDepth baseLim,
          maxEntityDepth = #maxEntityDepth baseLim,
          maxEntityExpansions = #maxEntityExpansions baseLim,
          maxExpandedBytes = SOME xmlMaxExpanded,
          maxAttributes = #maxAttributes baseLim,
          maxTokenBytes = #maxTokenBytes baseLim,
          maxDtdStates = #maxDtdStates baseLim
        } XmlConfig.default
      val doc =
        Xml.parseWith xmlCfg (stripUtf8Bom s)
        handle XmlPos.XmlError {category, message, ...} =>
          ChemError.fail (
            case category of XmlPos.Limit => ChemError.LimitExceeded | _ => ChemError.Format,
            "CML-XML", message)
      val root = #root doc
      val molElem =
        if xmlLocalName root = "molecule" then root
        else
          case findChildLocal (root, "molecule") of
            SOME m => m
          | NONE =>
              ChemError.fail (ChemError.Format, "CML-NO-MOL",
                "CML document contains no <molecule> element")

      val bld = ChemMol.Builder.new ()
      val () =
        case Xml.attrVal (molElem, "title") of
          SOME t => ChemMol.Builder.setTitle (bld, t)
        | NONE =>
            (case Xml.attrVal (molElem, "id") of
               SOME idStr => ChemMol.Builder.setTitle (bld, idStr)
             | NONE => ())

      val atomIdMap : int StringMap.map ref = ref StringMap.empty
      val coordsRev : Geom3d.point3 list ref = ref []
      val hasAnyCoords = ref false
      val is3dRef = ref false
      val atomCnt = ref 0
      val bondCnt = ref 0

      val () =
        case findChildLocal (molElem, "atomArray") of
          NONE => ()
        | SOME aa =>
            let val atomElems = findChildrenLocal (aa, "atom")
            in
              if not (List.null atomElems) then
                List.app (fn aEl =>
                  let
                    val cnt = !atomCnt
                    val () =
                      if cnt >= #maxAtoms lim then
                        ChemError.fail (ChemError.LimitExceeded, "CML-MAX-ATOMS",
                          "CML atom count exceeds maxAtoms")
                      else ()
                    val idStr =
                      case Xml.attrVal (aEl, "id") of
                        SOME i => i
                      | NONE => "a" ^ Int.toString (cnt + 1)
                    val () =
                      if StringMap.member (!atomIdMap, idStr) then
                        ChemError.fail (ChemError.Format, "CML-DUP-ATOM",
                          "duplicate CML atom id '" ^ idStr ^ "'")
                      else ()
                    val sym =
                      case Xml.attrVal (aEl, "elementType") of
                        SOME e => e
                      | NONE =>
                          ChemError.fail (ChemError.Format, "CML-ELEM",
                            "CML <atom> missing elementType")
                    val (zNum, symIso) = resolveElementSymbol (sym, "CML atom")
                    val chg =
                      case Xml.attrVal (aEl, "formalCharge") of
                        SOME c => parseIntStrict (c, "CML formalCharge")
                      | NONE => 0
                    val isoOpt =
                      case Xml.attrVal (aEl, "isotopeNumber") of
                        SOME iv =>
                          let val m = parseIntStrict (iv, "CML isotopeNumber")
                          in
                            if m <= 0 then
                              ChemError.fail (ChemError.Format, "CML-ISO", "invalid CML isotopeNumber")
                            else SOME m
                          end
                      | NONE =>
                          (case Xml.attrVal (aEl, "isotope") of
                             SOME iv =>
                               let val m = parseIntStrict (iv, "CML isotope")
                               in
                                 if m <= 0 then
                                   ChemError.fail (ChemError.Format, "CML-ISO", "invalid CML isotope")
                                 else SOME m
                               end
                           | NONE => symIso)
                    val rad =
                      case Xml.attrVal (aEl, "spinMultiplicity") of
                        SOME sm =>
                          let val v = parseIntStrict (sm, "CML spinMultiplicity")
                          in
                            if v < 1 then
                              ChemError.fail (ChemError.Format, "CML-SPIN", "invalid CML spinMultiplicity")
                            else v - 1
                          end
                      | NONE => 0
                    val expH =
                      case Xml.attrVal (aEl, "hydrogenCount") of
                        SOME hc =>
                          let val h = parseIntStrict (hc, "CML hydrogenCount")
                          in
                            if h < 0 then
                              ChemError.fail (ChemError.Format, "CML-HCNT", "negative CML hydrogenCount")
                            else h
                          end
                      | NONE => 0
                    val (x, y, z) =
                      case (Xml.attrVal (aEl, "x3"), Xml.attrVal (aEl, "y3"), Xml.attrVal (aEl, "z3")) of
                        (SOME xs, SOME ys, SOME zs) =>
                          (hasAnyCoords := true; is3dRef := true;
                           (parseRealStrict (xs, "CML x3"),
                            parseRealStrict (ys, "CML y3"),
                            parseRealStrict (zs, "CML z3")))
                      | _ =>
                          (case (Xml.attrVal (aEl, "x2"), Xml.attrVal (aEl, "y2")) of
                             (SOME xs, SOME ys) =>
                               (hasAnyCoords := true;
                                (parseRealStrict (xs, "CML x2"),
                                 parseRealStrict (ys, "CML y2"),
                                 0.0))
                           | _ => (0.0, 0.0, 0.0))
                    val denseId = ChemMol.Builder.addAtom (bld, {
                      atomicNum = zNum,
                      formalCharge = chg,
                      isotope = isoOpt,
                      explicitH = expH,
                      implicitH = 0,
                      radicals = rad,
                      aromatic = false,
                      hybridization = ChemMol.HybUnspecified,
                      stereo = ChemMol.AtomStereoNone,
                      cip = NONE,
                      atomMap = NONE,
                      props = []
                    })
                  in
                    atomIdMap := StringMap.insert (!atomIdMap, idStr, denseId);
                    atomCnt := cnt + 1;
                    coordsRev := Geom3d.pt3 (x, y, z) :: !coordsRev
                  end) atomElems
              else
                (* Compact CML <atomArray atomID="..." elementType="..." .../> *)
                case (Xml.attrVal (aa, "atomID"), Xml.attrVal (aa, "elementType")) of
                  (SOME idsStr, SOME elsStr) =>
                    let
                      val ids = splitFields idsStr
                      val els = splitFields elsStr
                      val nIds = List.length ids
                      val () =
                        if nIds > #maxAtoms lim then
                          ChemError.fail (ChemError.LimitExceeded, "CML-MAX-ATOMS",
                            "CML atom count exceeds maxAtoms")
                        else if nIds <> List.length els then
                          ChemError.fail (ChemError.Format, "CML-COMPACT",
                            "mismatched compact CML atomArray lengths")
                        else ()
                      fun optVec attrName =
                        case Xml.attrVal (aa, attrName) of
                          NONE => NONE
                        | SOME str =>
                            let val v = Vector.fromList (splitFields str)
                            in
                              if Vector.length v <> nIds then
                                ChemError.fail (ChemError.Format, "CML-COMPACT",
                                  "mismatched compact CML " ^ attrName ^ " length")
                              else SOME v
                            end
                      val x3s = optVec "x3"
                      val y3s = optVec "y3"
                      val z3s = optVec "z3"
                      val x2s = optVec "x2"
                      val y2s = optVec "y2"
                      val chgs = optVec "formalCharge"
                      fun subOr (NONE, _, def) = def
                        | subOr (SOME v, i, _) = Vector.sub (v, i)
                      fun addCompact ([], _, _) = ()
                        | addCompact (idStr :: idRest, elStr :: elRest, i) =
                            let
                              val () =
                                if StringMap.member (!atomIdMap, idStr) then
                                  ChemError.fail (ChemError.Format, "CML-DUP-ATOM",
                                    "duplicate CML atom id '" ^ idStr ^ "'")
                                else ()
                              val (zNum, symIso) = resolveElementSymbol (elStr, "CML compact atom")
                              val chg = parseIntStrict (subOr (chgs, i, "0"), "CML formalCharge")
                              val (x, y, z) =
                                case (x3s, y3s, z3s) of
                                  (SOME _, SOME _, SOME _) =>
                                    (hasAnyCoords := true; is3dRef := true;
                                     (parseRealStrict (subOr (x3s, i, "0"), "CML x3"),
                                      parseRealStrict (subOr (y3s, i, "0"), "CML y3"),
                                      parseRealStrict (subOr (z3s, i, "0"), "CML z3")))
                                | _ =>
                                    (case (x2s, y2s) of
                                       (SOME _, SOME _) =>
                                         (hasAnyCoords := true;
                                          (parseRealStrict (subOr (x2s, i, "0"), "CML x2"),
                                           parseRealStrict (subOr (y2s, i, "0"), "CML y2"),
                                           0.0))
                                     | _ => (0.0, 0.0, 0.0))
                              val denseId = ChemMol.Builder.addAtom (bld, {
                                atomicNum = zNum, formalCharge = chg, isotope = symIso,
                                explicitH = 0, implicitH = 0, radicals = 0, aromatic = false,
                                hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone,
                                cip = NONE, atomMap = NONE, props = []
                              })
                            in
                              atomIdMap := StringMap.insert (!atomIdMap, idStr, denseId);
                              atomCnt := i + 1;
                              coordsRev := Geom3d.pt3 (x, y, z) :: !coordsRev;
                              addCompact (idRest, elRest, i + 1)
                            end
                        | addCompact _ =
                            ChemError.fail (ChemError.Format, "CML-COMPACT",
                              "mismatched compact CML atomArray lengths")
                    in
                      addCompact (ids, els, 0)
                    end
                | _ => ()
            end

      val () =
        case findChildLocal (molElem, "bondArray") of
          NONE => ()
        | SOME ba =>
            let
              val bondElems = findChildrenLocal (ba, "bond")
            in
              if not (List.null bondElems) then
                List.app (fn bEl =>
                  let
                    val cnt = !bondCnt
                    val () =
                      if cnt >= #maxBonds lim then
                        ChemError.fail (ChemError.LimitExceeded, "CML-MAX-BONDS",
                          "CML bond count exceeds maxBonds")
                      else ()
                    val refs =
                      case Xml.attrVal (bEl, "atomRefs2") of
                        SOME r => splitFields r
                      | NONE =>
                          ChemError.fail (ChemError.Format, "CML-BOND-REFS",
                            "CML <bond> missing atomRefs2")
                    val (a1Id, a2Id) =
                      case refs of
                        [r1, r2] => (r1, r2)
                      | _ => ChemError.fail (ChemError.Format, "CML-BOND-REFS",
                          "CML atomRefs2 must contain 2 atom references")
                    val d1 =
                      case StringMap.find (!atomIdMap, a1Id) of
                        SOME d => d
                      | NONE => ChemError.fail (ChemError.Format, "CML-BOND-ATOM",
                          "unknown CML atom id '" ^ a1Id ^ "'")
                    val d2 =
                      case StringMap.find (!atomIdMap, a2Id) of
                        SOME d => d
                      | NONE => ChemError.fail (ChemError.Format, "CML-BOND-ATOM",
                          "unknown CML atom id '" ^ a2Id ^ "'")
                    val (ord, isAr) =
                      case Xml.attrVal (bEl, "order") of
                        SOME os => cmlBondOrder os
                      | NONE => (ChemMol.Single, false)
                    val (bSt, bDir) =
                      case findChildLocal (bEl, "bondStereo") of
                        NONE => (ChemMol.BondStereoNone, ChemMol.DirNone)
                      | SOME bsEl =>
                          let val t = trim (Xml.textContent bsEl)
                          in
                            if t = "W" then (ChemMol.BondStereoNone, ChemMol.DirWedge)
                            else if t = "H" then (ChemMol.BondStereoNone, ChemMol.DirHash)
                            else if t = "C" then (ChemMol.StereoCis, ChemMol.DirNone)
                            else if t = "T" then (ChemMol.StereoTrans, ChemMol.DirNone)
                            else (ChemMol.BondStereoNone, ChemMol.DirNone)
                          end
                  in
                    ignore (ChemMol.Builder.addBond (bld, mkBond (d1, d2, ord, isAr, bSt, bDir)));
                    bondCnt := cnt + 1
                  end) bondElems
              else
                (* Compact CML <bondArray atomRef1="..." atomRef2="..." order="..."/> *)
                case (Xml.attrVal (ba, "atomRef1"), Xml.attrVal (ba, "atomRef2")) of
                  (SOME r1Str, SOME r2Str) =>
                    let
                      val r1s = splitFields r1Str
                      val r2s = splitFields r2Str
                      val nBonds = List.length r1s
                      val () =
                        if nBonds > #maxBonds lim then
                          ChemError.fail (ChemError.LimitExceeded, "CML-MAX-BONDS",
                            "CML bond count exceeds maxBonds")
                        else if nBonds <> List.length r2s then
                          ChemError.fail (ChemError.Format, "CML-COMPACT",
                            "mismatched compact CML bondArray lengths")
                        else ()
                      val ordVec =
                        case Xml.attrVal (ba, "order") of
                          NONE => NONE
                        | SOME osStr =>
                            let val v = Vector.fromList (splitFields osStr)
                            in
                              if Vector.length v <> nBonds then
                                ChemError.fail (ChemError.Format, "CML-COMPACT",
                                  "mismatched compact CML bondArray order length")
                              else SOME v
                            end
                      fun addCompactBonds ([], [], _) = ()
                        | addCompactBonds (a1Id :: rest1, a2Id :: rest2, i) =
                            let
                              val d1 =
                                case StringMap.find (!atomIdMap, a1Id) of
                                  SOME d => d
                                | NONE => ChemError.fail (ChemError.Format, "CML-BOND-ATOM",
                                    "unknown CML atom id '" ^ a1Id ^ "'")
                              val d2 =
                                case StringMap.find (!atomIdMap, a2Id) of
                                  SOME d => d
                                | NONE => ChemError.fail (ChemError.Format, "CML-BOND-ATOM",
                                    "unknown CML atom id '" ^ a2Id ^ "'")
                              val (ord, isAr) =
                                case ordVec of
                                  SOME v => cmlBondOrder (Vector.sub (v, i))
                                | NONE => (ChemMol.Single, false)
                            in
                              ignore (ChemMol.Builder.addBond (bld,
                                mkBond (d1, d2, ord, isAr, ChemMol.BondStereoNone, ChemMol.DirNone)));
                              bondCnt := i + 1;
                              addCompactBonds (rest1, rest2, i + 1)
                            end
                        | addCompactBonds _ =
                            ChemError.fail (ChemError.Format, "CML-COMPACT",
                              "mismatched compact CML bondArray lengths")
                    in
                      addCompactBonds (r1s, r2s, 0)
                    end
                | _ => ()
            end

      val () =
        if !hasAnyCoords andalso !atomCnt > 0 then
          ChemMol.Builder.setConformer (bld, {
            id = 0,
            is3d = !is3dRef,
            coords = Vector.fromList (List.rev (!coordsRev))
          })
        else ()
    in
      sanitizeMolSafe (lim, ChemMol.Builder.freeze bld)
    end

  fun parseCml (s : string) : ChemMol.t =
    parseCmlWith ChemLimits.defaults s

  fun mkXmlAttr (name : string, value : string) : Xml.attribute =
    {
      name = {uri = NONE, localName = name, prefix = NONE},
      value = value,
      attrType = XmlDtd.CData,
      specified = true
    }

  fun mkXmlElem (name : string, ns : {prefix : string option, uri : string} list,
                 attrs : Xml.attribute list, children : Xml.node list) : Xml.element =
    {
      name = {uri = SOME "http://www.xml-cml.org/schema", localName = name, prefix = NONE},
      namespaces = ns,
      attributes = attrs,
      children = children
    }

  fun toCml (mol : ChemMol.t) : string =
    let
      val n = ChemMol.atomCount mol
      val m = ChemMol.bondCount mol
      val coordsOpt = primaryConformerCoords mol

      val atomNodes = List.tabulate (n, fn i =>
        let
          val at = ChemMol.atom (mol, i)
          val sym = ChemElement.symbol (#atomicNum at)
          val baseAttrs = [
            mkXmlAttr ("id", "a" ^ Int.toString (i + 1)),
            mkXmlAttr ("elementType", sym)
          ]
          val coordAttrs =
            case coordsOpt of
              NONE => []
            | SOME (is3d, vec) =>
                let val p = Vector.sub (vec, i)
                in
                  if is3d then
                    [mkXmlAttr ("x3", fmtRealFixed 4 (#x p)),
                     mkXmlAttr ("y3", fmtRealFixed 4 (#y p)),
                     mkXmlAttr ("z3", fmtRealFixed 4 (#z p))]
                  else
                    [mkXmlAttr ("x2", fmtRealFixed 4 (#x p)),
                     mkXmlAttr ("y2", fmtRealFixed 4 (#y p))]
                end
          val chgAttrs =
            if #formalCharge at <> 0 then
              [mkXmlAttr ("formalCharge", smlRealToAscii (Int.toString (#formalCharge at)))]
            else []
          val isoAttrs =
            case #isotope at of
              SOME iso => [mkXmlAttr ("isotopeNumber", Int.toString iso)]
            | NONE => []
        in
          Xml.Element (mkXmlElem ("atom", [], baseAttrs @ coordAttrs @ chgAttrs @ isoAttrs, []))
        end)

      val bondNodes = List.tabulate (m, fn b =>
        let
          val bd = ChemMol.bond (mol, b)
          val ordStr =
            case #order bd of
              ChemMol.Single => "1"
            | ChemMol.Double => "2"
            | ChemMol.Triple => "3"
            | ChemMol.Aromatic => "A"
            | ChemMol.Hydrogen => "H"
            | ChemMol.BondAny => "unknown"
            | ChemMol.Dative => "1"
            | ChemMol.Quadruple => "1"
          val stKids =
            case (#dir bd, #stereo bd) of
              (ChemMol.DirWedge, _) =>
                [Xml.Element (mkXmlElem ("bondStereo", [], [], [Xml.Text "W"]))]
            | (ChemMol.DirHash, _) =>
                [Xml.Element (mkXmlElem ("bondStereo", [], [], [Xml.Text "H"]))]
            | (_, ChemMol.StereoCis) =>
                [Xml.Element (mkXmlElem ("bondStereo", [], [], [Xml.Text "C"]))]
            | (_, ChemMol.StereoTrans) =>
                [Xml.Element (mkXmlElem ("bondStereo", [], [], [Xml.Text "T"]))]
            | _ => []
        in
          Xml.Element (mkXmlElem ("bond", [], [
            mkXmlAttr ("id", "b" ^ Int.toString (b + 1)),
            mkXmlAttr ("atomRefs2", "a" ^ Int.toString (#src bd + 1) ^ " a" ^ Int.toString (#dst bd + 1)),
            mkXmlAttr ("order", ordStr)
          ], stKids))
        end)

      val molAttrs =
        if trim (ChemMol.title mol) <> "" then [mkXmlAttr ("title", ChemMol.title mol)]
        else []

      val rootElem = mkXmlElem (
        "molecule",
        [{prefix = NONE, uri = "http://www.xml-cml.org/schema"}],
        molAttrs,
        [Xml.Element (mkXmlElem ("atomArray", [], [], atomNodes)),
         Xml.Element (mkXmlElem ("bondArray", [], [], bondNodes))])

      val doc : Xml.document = {
        version = XmlName.V1_0,
        encoding = SOME "UTF-8",
        standalone = NONE,
        baseUri = NONE,
        prolog = [],
        doctype = NONE,
        root = rootElem,
        epilog = []
      }
    in
      Xml.pretty 80 doc
    end

  (* ---- CommonChem JSON (via lib/json) ---- *)

  fun jsonIntField (key : string, obj : Json.value, def : int) : int =
    case Json.getField (key, obj) of
      NONE => def
    | SOME v =>
        case Json.toInt v of
          SOME i => i
        | NONE => ChemError.fail (ChemError.Format, "CCJSON-INT",
            "expected integer for CommonChem field '" ^ key ^ "'")

  fun jsonRealVal (v : Json.value, ctx : string) : real =
    case Json.toReal v of
      SOME r =>
        if Real.isFinite r then r
        else ChemError.fail (ChemError.Format, "CCJSON-REAL", "non-finite real in " ^ ctx)
    | NONE => ChemError.fail (ChemError.Format, "CCJSON-REAL", "expected number in " ^ ctx)

  fun parseCommonChemJsonWith (lim : ChemLimits.limits) (s : string) : ChemMol.t =
    let
      val () = checkInputBytes (lim, s, "CCJSON-INPUT-BYTES")
      val root =
        Json.parse (stripUtf8Bom s)
        handle JsonPos.JsonError {category, message, ...} =>
          ChemError.fail (
            case category of JsonPos.Limit => ChemError.LimitExceeded | _ => ChemError.Format,
            "CCJSON-PARSE", message)

      val _ =
        case Json.getField ("commonchem", root) of
          SOME (Json.Object _) => ()
        | SOME _ => ChemError.fail (ChemError.Format, "CCJSON-HDR", "invalid commonchem header")
        | NONE => ()

      val molObj =
        case Json.getField ("molecules", root) of
          SOME (Json.Array (m0 :: _)) => m0
        | SOME (Json.Array []) =>
            ChemError.fail (ChemError.Format, "CCJSON-EMPTY", "CommonChem molecules array is empty")
        | _ =>
            ChemError.fail (ChemError.Format, "CCJSON-MOLS",
              "CommonChem JSON missing 'molecules' array")

      val bld = ChemMol.Builder.new ()
      val () =
        case Json.getField ("name", molObj) of
          SOME (Json.String nm) => ChemMol.Builder.setTitle (bld, nm)
        | _ => ()

      val atomVals =
        case Json.getField ("atoms", molObj) of
          SOME (Json.Array xs) => xs
        | NONE => []
        | _ => ChemError.fail (ChemError.Format, "CCJSON-ATOMS", "invalid CommonChem 'atoms' field")

      val nAtomVals = List.length atomVals
      val () =
        if nAtomVals > #maxAtoms lim then
          ChemError.fail (ChemError.LimitExceeded, "CCJSON-MAX-ATOMS",
            "CommonChem atom count exceeds maxAtoms")
        else ()

      val () =
        List.app (fn aVal =>
          let
            val z = jsonIntField ("z", aVal, 6)
            val chg = jsonIntField ("chg", aVal, 0)
            val impH = jsonIntField ("impHs", aVal, 0)
            val isoInt = jsonIntField ("isotope", aVal, 0)
            val rad = jsonIntField ("radical", aVal, 0)
            val () =
              if impH < 0 orelse isoInt < 0 orelse rad < 0 then
                ChemError.fail (ChemError.Format, "CCJSON-ATOM-VAL",
                  "negative impHs, isotope, or radical in CommonChem atom")
              else ()
            val iso = if isoInt > 0 then SOME isoInt else NONE
            val st =
              case Json.getField ("stereo", aVal) of
                SOME (Json.String "cw") => ChemMol.TetraCW
              | SOME (Json.String "ccw") => ChemMol.TetraCCW
              | _ => ChemMol.AtomStereoNone
          in
            ignore (ChemMol.Builder.addAtom (bld, {
              atomicNum = z,
              formalCharge = chg,
              isotope = iso,
              explicitH = 0,
              implicitH = impH,
              radicals = rad,
              aromatic = false,
              hybridization = ChemMol.HybUnspecified,
              stereo = st,
              cip = NONE,
              atomMap = NONE,
              props = []
            }))
          end) atomVals

      val bondVals =
        case Json.getField ("bonds", molObj) of
          SOME (Json.Array xs) => xs
        | NONE => []
        | _ => ChemError.fail (ChemError.Format, "CCJSON-BONDS", "invalid CommonChem 'bonds' field")

      val () =
        if List.length bondVals > #maxBonds lim then
          ChemError.fail (ChemError.LimitExceeded, "CCJSON-MAX-BONDS",
            "CommonChem bond count exceeds maxBonds")
        else ()

      val () =
        List.app (fn bVal =>
          let
            val (src, dst) =
              case Json.getField ("atoms", bVal) of
                SOME (Json.Array [a1, a2]) =>
                  (case (Json.toInt a1, Json.toInt a2) of
                     (SOME u, SOME v) => (u, v)
                   | _ => ChemError.fail (ChemError.Format, "CCJSON-BOND-ATOMS",
                       "CommonChem bond atoms must be integers"))
              | _ => ChemError.fail (ChemError.Format, "CCJSON-BOND-ATOMS",
                  "CommonChem bond missing 2-element 'atoms' array")
            val isAr =
              case Json.getField ("aromatic", bVal) of
                SOME (Json.Bool true) => true
              | _ => false
            val bo = jsonIntField ("bo", bVal, 1)
            val (ord, aromFlag) =
              if isAr then (ChemMol.Aromatic, true)
              else
                case bo of
                  0 => (ChemMol.Hydrogen, false)
                | 1 => (ChemMol.Single, false)
                | 2 => (ChemMol.Double, false)
                | 3 => (ChemMol.Triple, false)
                | 4 => (ChemMol.Quadruple, false)
                | _ => ChemError.fail (ChemError.Format, "CCJSON-BO",
                    "unsupported CommonChem bond order " ^ Int.toString bo)
            val bSt =
              case Json.getField ("stereo", bVal) of
                SOME (Json.String "cis") => ChemMol.StereoCis
              | SOME (Json.String "trans") => ChemMol.StereoTrans
              | SOME (Json.String "either") => ChemMol.StereoEither
              | SOME (Json.String "e") => ChemMol.StereoE
              | SOME (Json.String "z") => ChemMol.StereoZ
              | _ => ChemMol.BondStereoNone
            val saOpt =
              case Json.getField ("stereoAtoms", bVal) of
                SOME (Json.Array [s1, s2]) =>
                  (case (Json.toInt s1, Json.toInt s2) of
                     (SOME i1, SOME i2) =>
                       if i1 >= 0 andalso i1 < nAtomVals andalso i2 >= 0 andalso i2 < nAtomVals then
                         SOME (i1, i2)
                       else ChemError.fail (ChemError.Format, "CCJSON-STEREO-ATOMS",
                         "CommonChem stereoAtoms index out of range")
                   | _ => ChemError.fail (ChemError.Format, "CCJSON-STEREO-ATOMS",
                       "CommonChem stereoAtoms must be integers"))
              | SOME Json.Null => NONE
              | SOME _ => ChemError.fail (ChemError.Format, "CCJSON-STEREO-ATOMS",
                  "CommonChem stereoAtoms must be a 2-element integer array")
              | NONE => NONE
          in
            ignore (ChemMol.Builder.addBond (bld, {
              src = src,
              dst = dst,
              order = ord,
              aromatic = aromFlag,
              conjugated = aromFlag,
              stereo = bSt,
              cip = NONE,
              dir = ChemMol.DirNone,
              stereoAtoms = saOpt
            }))
          end) bondVals

      val confVals =
        case Json.getField ("conformers", molObj) of
          SOME (Json.Array xs) => xs
        | NONE => []
        | _ => ChemError.fail (ChemError.Format, "CCJSON-CONFS", "invalid CommonChem 'conformers' field")

      val () =
        if List.length confVals > #maxConformers lim then
          ChemError.fail (ChemError.LimitExceeded, "CCJSON-MAX-CONFS",
            "CommonChem conformer count exceeds maxConformers")
        else ()

      val () =
        let
          fun addConfs ([], _) = ()
            | addConfs (cVal :: rest, cid) =
                let
                  val dim = jsonIntField ("dim", cVal, 3)
                  val () =
                    if dim <> 2 andalso dim <> 3 then
                      ChemError.fail (ChemError.Format, "CCJSON-DIM",
                        "CommonChem conformer dim must be 2 or 3")
                    else ()
                  val is3d = (dim = 3)
                  val ptsList =
                    case Json.getField ("coords", cVal) of
                      SOME (Json.Array rows) =>
                        List.map (fn row =>
                          case row of
                            Json.Array [xV, yV] =>
                              Geom3d.pt3 (jsonRealVal (xV, "coord"), jsonRealVal (yV, "coord"), 0.0)
                          | Json.Array [xV, yV, zV] =>
                              Geom3d.pt3 (jsonRealVal (xV, "coord"),
                                          jsonRealVal (yV, "coord"),
                                          if is3d then jsonRealVal (zV, "coord") else 0.0)
                          | _ => ChemError.fail (ChemError.Format, "CCJSON-COORD",
                              "invalid CommonChem coordinate tuple")) rows
                    | _ => ChemError.fail (ChemError.Format, "CCJSON-COORDS",
                        "CommonChem conformer missing 'coords'")
                in
                  ChemMol.Builder.setConformer (bld, {
                    id = cid,
                    is3d = is3d,
                    coords = Vector.fromList ptsList
                  });
                  addConfs (rest, cid + 1)
                end
        in
          addConfs (confVals, 0)
        end

      val () =
        case Json.getField ("properties", molObj) of
          SOME (Json.Object kvs) =>
            List.app (fn (k, v) =>
              let
                val vStr =
                  case v of
                    Json.String sv => sv
                  | Json.Number nv => nv
                  | Json.Bool bv => Bool.toString bv
                  | Json.Null => ""
                  | _ => Json.encode v
              in
                ChemMol.Builder.setProp (bld, k, vStr)
              end) kvs
        | _ => ()
    in
      sanitizeMolSafe (lim, ChemMol.Builder.freeze bld)
    end

  fun parseCommonChemJson (s : string) : ChemMol.t =
    parseCommonChemJsonWith ChemLimits.defaults s

  fun jsonReal (x : real) : Json.value =
    Json.Number (fmtRealFixed 6 x)

  fun toCommonChemJson (mol : ChemMol.t) : string =
    let
      val n = ChemMol.atomCount mol
      val m = ChemMol.bondCount mol
      val atomJson = List.tabulate (n, fn i =>
        let
          val at = ChemMol.atom (mol, i)
          val base = [
            ("z", Json.int (#atomicNum at)),
            ("chg", Json.int (#formalCharge at)),
            ("impHs", Json.int (#implicitH at))
          ]
          val isoPart =
            case #isotope at of
              SOME iso => [("isotope", Json.int iso)]
            | NONE => []
          val radPart =
            if #radicals at > 0 then [("radical", Json.int (#radicals at))]
            else []
          val stPart =
            case #stereo at of
              ChemMol.TetraCW => [("stereo", Json.String "cw")]
            | ChemMol.TetraCCW => [("stereo", Json.String "ccw")]
            | _ => []
        in
          Json.Object (base @ isoPart @ radPart @ stPart)
        end)

      val bondJson = List.tabulate (m, fn b =>
        let
          val bd = ChemMol.bond (mol, b)
          val bo =
            case #order bd of
              ChemMol.Hydrogen => 0
            | ChemMol.Single => 1
            | ChemMol.Double => 2
            | ChemMol.Triple => 3
            | ChemMol.Quadruple => 4
            | ChemMol.Aromatic => 1
            | ChemMol.Dative => 1
            | ChemMol.BondAny => 1
          val base = [
            ("atoms", Json.Array [Json.int (#src bd), Json.int (#dst bd)]),
            ("bo", Json.int bo)
          ]
          val arPart =
            if #aromatic bd orelse #order bd = ChemMol.Aromatic then [("aromatic", Json.Bool true)]
            else []
          val stPart =
            case #stereo bd of
              ChemMol.StereoCis => [("stereo", Json.String "cis")]
            | ChemMol.StereoTrans => [("stereo", Json.String "trans")]
            | ChemMol.StereoEither => [("stereo", Json.String "either")]
            | ChemMol.StereoE => [("stereo", Json.String "e")]
            | ChemMol.StereoZ => [("stereo", Json.String "z")]
            | ChemMol.BondStereoNone => []
          val saPart =
            case #stereoAtoms bd of
              SOME (s1, s2) => [("stereoAtoms", Json.Array [Json.int s1, Json.int s2])]
            | NONE => []
        in
          Json.Object (base @ arPart @ stPart @ saPart)
        end)

      val confJson = List.map (fn c =>
        let
          val dim = if #is3d c then 3 else 2
          val coords = Vector.foldr (fn (p, acc) =>
            let
              val row =
                if #is3d c then [jsonReal (#x p), jsonReal (#y p), jsonReal (#z p)]
                else [jsonReal (#x p), jsonReal (#y p)]
            in
              Json.Array row :: acc
            end) [] (#coords c)
        in
          Json.Object [("dim", Json.int dim), ("coords", Json.Array coords)]
        end) (ChemMol.conformers mol)

      val molFields =
        (if trim (ChemMol.title mol) <> "" then [("name", Json.String (ChemMol.title mol))] else [])
        @ [("atoms", Json.Array atomJson), ("bonds", Json.Array bondJson)]
        @ (if List.null confJson then [] else [("conformers", Json.Array confJson)])
        @ (if List.null (ChemMol.props mol) then []
           else [("properties", Json.Object (List.map (fn (k, v) => (k, Json.String v)) (ChemMol.props mol)))])

      val doc = Json.Object [
        ("commonchem", Json.Object [("version", Json.int 10)]),
        ("molecules", Json.Array [Json.Object molFields])
      ]
    in
      Json.encodeIndented 2 doc
    end
end
