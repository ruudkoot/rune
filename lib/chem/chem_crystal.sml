(* Periodic crystal structures, exact rational symmetry operations, full 230
   space groups, CIF/POSCAR/extXYZ codecs, Niggli reduction, supercells,
   surface slabs, PBC neighbor lists, RDF, and powder XRD.

   Implements: CHEM_CRYSTAL *)
structure ChemCrystal :> CHEM_CRYSTAL =
struct
  type cell = {
    a : Geom3d.vec3,
    b : Geom3d.vec3,
    c : Geom3d.vec3,
    periodic : bool * bool * bool
  }

  type site = {
    atomicNum : int,
    label : string,
    frac : real * real * real,
    occupancy : real,
    charge : real
  }

  type symop = {
    rot : (int * int * int) * (int * int * int) * (int * int * int),
    trans : Rational.t * Rational.t * Rational.t
  }

  type crystal = {
    title : string,
    cell : cell,
    spaceGroup : string option,
    hallNumber : int option,
    sites : site vector
  }

  (* ---- Numeric, String, and Vector Helpers ---- *)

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

  fun degToRad (d : real) : real = d * (Math.pi / 180.0)
  fun radToDeg (r : real) : real = r * (180.0 / Math.pi)

  fun finiteVec (v : Geom3d.vec3) : bool =
    Real.isFinite (#dx v) andalso Real.isFinite (#dy v) andalso Real.isFinite (#dz v)

  fun finiteCell (c : cell) : bool =
    finiteVec (#a c) andalso finiteVec (#b c) andalso finiteVec (#c c)

  fun signedVol (c : cell) : real =
    Geom3d.dot3 (#a c, Geom3d.cross3 (#b c, #c c))

  fun cellVolume (c : cell) : real =
    Real.abs (signedVol c)

  fun validNonSingularCell (c : cell) : bool =
    finiteCell c andalso
    let val v = cellVolume c
    in Real.isFinite v andalso v > 1.0e~12
    end

  fun wrap01 (x : real) : real =
    let
      val f = x - Real.realFloor x
    in
      if f >= 1.0 - 1.0e~12 orelse f < 1.0e~12 then 0.0
      else f
    end

  fun wrapHalf (x : real) : real =
    x - Real.realRound x

  fun wrapFrac (px : bool, py : bool, pz : bool) (u : real, v : real, w : real) : real * real * real =
    (if px then wrap01 u else u,
     if py then wrap01 v else v,
     if pz then wrap01 w else w)

  fun fmtReal (prec : int, x : real) : string =
    let
      val y = if Real.abs x < 1.0e~12 then 0.0 else x
      val s = Real.fmt (StringCvt.FIX (SOME prec)) y
    in
      String.map (fn c => if c = #"~" then #"-" else c) s
    end

  fun parseRealStr (s : string, cat : ChemError.category, code : string, ctx : string) : real =
    let
      val t = trim s
      val sml = String.map (fn c => if c = #"-" then #"~" else c) t
    in
      case Real.fromString sml of
        SOME r =>
          if Real.isFinite r then r
          else ChemError.fail (cat, code, "non-finite real in " ^ ctx)
      | NONE => ChemError.fail (cat, code, "invalid real '" ^ s ^ "' in " ^ ctx)
    end

  fun parseIntInfStr (s : string, code : string, ctx : string) : IntInf.int =
    let
      val t = trim s
      val n = String.size t
      val start =
        if n > 0 andalso (String.sub (t, 0) = #"-" orelse String.sub (t, 0) = #"~" orelse String.sub (t, 0) = #"+") then 1
        else 0
      fun allDig i =
        if i >= n then true
        else
          let val c = String.sub (t, i)
          in c >= #"0" andalso c <= #"9" andalso allDig (i + 1)
          end
    in
      if n > start andalso allDig start then
        case IntInf.fromString t of
          SOME v => v
        | NONE => ChemError.fail (ChemError.Format, code, "invalid integer '" ^ s ^ "' in " ^ ctx)
      else ChemError.fail (ChemError.Format, code, "invalid integer '" ^ s ^ "' in " ^ ctx)
    end

  fun parseIntStr (s : string, code : string, ctx : string) : int =
    let
      val v = parseIntInfStr (s, code, ctx)
      val minI = IntInf.fromInt (Option.getOpt (Int.minInt, ~1073741824))
      val maxI = IntInf.fromInt (Option.getOpt (Int.maxInt, 1073741823))
    in
      if IntInf.< (v, minI) orelse IntInf.> (v, maxI) then
        ChemError.fail (ChemError.LimitExceeded, code, "integer out of range in " ^ ctx)
      else IntInf.toInt v
    end

  (* ---- Unit Cell & Lattice Geometry ---- *)

  fun fromCellParams {a, b, c, alphaDeg, betaDeg, gammaDeg, periodic} : cell =
    let
      val okNums =
        Real.isFinite a andalso Real.isFinite b andalso Real.isFinite c andalso
        Real.isFinite alphaDeg andalso Real.isFinite betaDeg andalso Real.isFinite gammaDeg
      val () =
        if not okNums then
          ChemError.fail (ChemError.Symmetry, "CRYS-CELL-NAN",
            "non-finite unit-cell parameter")
        else if a <= 0.0 orelse b <= 0.0 orelse c <= 0.0 then
          ChemError.fail (ChemError.Symmetry, "CRYS-CELL-LEN",
            "unit-cell edge lengths must be strictly positive")
        else if alphaDeg <= 0.0 orelse alphaDeg >= 180.0
                orelse betaDeg <= 0.0 orelse betaDeg >= 180.0
                orelse gammaDeg <= 0.0 orelse gammaDeg >= 180.0 then
          ChemError.fail (ChemError.Symmetry, "CRYS-CELL-ANG",
            "unit-cell angles must lie strictly inside (0, 180) degrees")
        else ()
      val ca = Math.cos (degToRad alphaDeg)
      val cb = Math.cos (degToRad betaDeg)
      val cg = Math.cos (degToRad gammaDeg)
      val sg = Math.sin (degToRad gammaDeg)
      val volFactor = 1.0 - ca * ca - cb * cb - cg * cg + 2.0 * ca * cb * cg
      val () =
        if sg <= 1.0e~12 orelse volFactor <= 1.0e~12 then
          ChemError.fail (ChemError.Symmetry, "CRYS-CELL-SING",
            "degenerate unit-cell angles give zero or negative cell volume")
        else ()
      val aVec = Geom3d.vec3 (a, 0.0, 0.0)
      val bVec = Geom3d.vec3 (b * cg, b * sg, 0.0)
      val cx = c * cb
      val cy = c * (ca - cb * cg) / sg
      val czSq = c * c - cx * cx - cy * cy
      val cz =
        if czSq > 0.0 then Math.sqrt czSq
        else ChemError.fail (ChemError.Symmetry, "CRYS-CELL-SING",
          "unit-cell angles violate triangle inequality")
    in
      {a = aVec, b = bVec, c = Geom3d.vec3 (cx, cy, cz), periodic = periodic}
    end

  fun toCellParams (cell : cell) : {
    a : real, b : real, c : real,
    alphaDeg : real, betaDeg : real, gammaDeg : real
  } =
    let
      val () =
        if not (finiteCell cell) then
          ChemError.fail (ChemError.Symmetry, "CRYS-CELL-NAN",
            "non-finite unit-cell vector")
        else ()
      val la = Geom3d.norm3 (#a cell)
      val lb = Geom3d.norm3 (#b cell)
      val lc = Geom3d.norm3 (#c cell)
      val () =
        if la <= 1.0e~12 orelse lb <= 1.0e~12 orelse lc <= 1.0e~12 then
          ChemError.fail (ChemError.Symmetry, "CRYS-CELL-LEN",
            "unit-cell vector has zero length")
        else ()
    in
      {
        a = la,
        b = lb,
        c = lc,
        alphaDeg = radToDeg (Geom3d.angle3 (#b cell, #c cell)),
        betaDeg = radToDeg (Geom3d.angle3 (#a cell, #c cell)),
        gammaDeg = radToDeg (Geom3d.angle3 (#a cell, #b cell))
      }
    end

  fun reciprocalCell (cell : cell) : {
    aStar : Geom3d.vec3, bStar : Geom3d.vec3, cStar : Geom3d.vec3
  } =
    let
      val () =
        if not (finiteCell cell) then
          ChemError.fail (ChemError.Symmetry, "CRYS-CELL-NAN",
            "non-finite unit-cell vector")
        else ()
      val v = signedVol cell
      val () =
        if not (Real.isFinite v) orelse Real.abs v <= 1.0e~12 then
          ChemError.fail (ChemError.Symmetry, "CRYS-CELL-SING",
            "cannot compute reciprocal cell of singular unit cell")
        else ()
      val invV = 1.0 / v
    in
      {
        aStar = Geom3d.scale3 (invV, Geom3d.cross3 (#b cell, #c cell)),
        bStar = Geom3d.scale3 (invV, Geom3d.cross3 (#c cell, #a cell)),
        cStar = Geom3d.scale3 (invV, Geom3d.cross3 (#a cell, #b cell))
      }
    end

  fun fracToCart (cell : cell) (u : real, v : real, w : real) : Geom3d.point3 =
    let
      val a = #a cell
      val b = #b cell
      val c = #c cell
    in
      Geom3d.pt3 (
        u * #dx a + v * #dx b + w * #dx c,
        u * #dy a + v * #dy b + w * #dy c,
        u * #dz a + v * #dz b + w * #dz c
      )
    end

  fun cartToFrac (cell : cell) (p : Geom3d.point3) : real * real * real =
    let
      val rc = reciprocalCell cell
      val pv = Geom3d.vec3 (#x p, #y p, #z p)
    in
      (Geom3d.dot3 (pv, #aStar rc),
       Geom3d.dot3 (pv, #bStar rc),
       Geom3d.dot3 (pv, #cStar rc))
    end

  (* ---- Exact Rational Symmetry Operations & 230 Space Groups ---- *)

  val identityOp : symop = {
    rot = ((1, 0, 0), (0, 1, 0), (0, 0, 1)),
    trans = (Rational.zero, Rational.zero, Rational.zero)
  }

  fun mod1Rational (r : Rational.t) : Rational.t =
    Rational.- (r, Rational.fromIntInf (Rational.floor r))

  fun parseSymComponent (comp : string, fullExpr : string) : (int * int * int) * Rational.t =
    let
      val n = String.size comp
      fun skipWs i =
        if i < n andalso isSpace (String.sub (comp, i)) then skipWs (i + 1) else i

      fun isDig c = c >= #"0" andalso c <= #"9"

      fun readDigits (i, acc) =
        if i < n andalso isDig (String.sub (comp, i)) then
          readDigits (i + 1, String.sub (comp, i) :: acc)
        else (String.implode (List.rev acc), i)

      fun axisChar c =
        case Char.toLower c of
          #"x" => SOME 0
        | #"y" => SOME 1
        | #"z" => SOME 2
        | _ => NONE

      fun parseTerm (i, cx, cy, cz, tr, firstTerm) =
        let val i0 = skipWs i
        in
          if i0 >= n then
            if firstTerm then
              ChemError.fail (ChemError.Symmetry, "CRYS-SYMOP",
                "empty symmetry triplet component in '" ^ fullExpr ^ "'")
            else ((cx, cy, cz), tr)
          else
            let
              val c0 = String.sub (comp, i0)
              val (sgn, i1) =
                if c0 = #"+" then (1, skipWs (i0 + 1))
                else if c0 = #"-" orelse c0 = #"~" then (~1, skipWs (i0 + 1))
                else if firstTerm then (1, i0)
                else ChemError.fail (ChemError.Symmetry, "CRYS-SYMOP",
                  "expected '+' or '-' in symmetry expression '" ^ fullExpr ^ "'")
              val () =
                if i1 >= n then
                  ChemError.fail (ChemError.Symmetry, "CRYS-SYMOP",
                    "trailing sign in symmetry expression '" ^ fullExpr ^ "'")
                else ()
              val c1 = String.sub (comp, i1)
            in
              case axisChar c1 of
                SOME ax =>
                  let
                    val (cx', cy', cz') =
                      case ax of
                        0 => (cx + sgn, cy, cz)
                      | 1 => (cx, cy + sgn, cz)
                      | _ => (cx, cy, cz + sgn)
                  in
                    parseTerm (i1 + 1, cx', cy', cz', tr, false)
                  end
              | NONE =>
                  if isDig c1 orelse c1 = #"." then
                    let
                      val (intPart, i2) = readDigits (i1, [])
                      val i2ws = skipWs i2
                    in
                      if i2 < n andalso String.sub (comp, i2) = #"." then
                        let
                          val (fracPart, i3) = readDigits (i2 + 1, [])
                          val () =
                            if intPart = "" andalso fracPart = "" then
                              ChemError.fail (ChemError.Symmetry, "CRYS-SYMOP",
                                "invalid decimal in symmetry expression '" ^ fullExpr ^ "'")
                            else ()
                          val decStr = (if intPart = "" then "0" else intPart) ^ "." ^
                                       (if fracPart = "" then "0" else fracPart)
                          val rVal = parseRealStr (decStr, ChemError.Symmetry, "CRYS-SYMOP", fullExpr)
                          val q =
                            case Rational.rationalize (rVal, 1.0e~6) of
                              SOME rq => rq
                            | NONE => ChemError.fail (ChemError.Symmetry, "CRYS-SYMOP",
                                "cannot rationalize '" ^ decStr ^ "'")
                          val qSigned = if sgn < 0 then Rational.~ q else q
                        in
                          parseTerm (i3, cx, cy, cz, Rational.+ (tr, qSigned), false)
                        end
                      else if intPart = "" then
                        ChemError.fail (ChemError.Symmetry, "CRYS-SYMOP",
                          "unexpected token in symmetry expression '" ^ fullExpr ^ "'")
                      else if i2ws < n andalso String.sub (comp, i2ws) = #"/" then
                        let
                          val iDen0 = skipWs (i2ws + 1)
                          val (denStr, iDen1) = readDigits (iDen0, [])
                          val () =
                            if denStr = "" then
                              ChemError.fail (ChemError.Symmetry, "CRYS-SYMOP",
                                "missing denominator in '" ^ fullExpr ^ "'")
                            else ()
                          val numI = parseIntInfStr (intPart, "CRYS-SYMOP", fullExpr)
                          val denI = parseIntInfStr (denStr, "CRYS-SYMOP", fullExpr)
                          val q =
                            Rational.make (if sgn < 0 then IntInf.~ numI else numI, denI)
                            handle Rational.DivByZero =>
                              ChemError.fail (ChemError.Symmetry, "CRYS-SYMOP-DIV0",
                                "division by zero in symmetry expression '" ^ fullExpr ^ "'")
                          val iAfter = skipWs iDen1
                        in
                          if iAfter < n andalso
                             (String.sub (comp, iAfter) = #"*"
                              orelse Option.isSome (axisChar (String.sub (comp, iAfter)))) then
                            ChemError.fail (ChemError.Symmetry, "CRYS-SYMOP",
                              "fractional rotation coefficients are not allowed in '" ^ fullExpr ^ "'")
                          else
                            parseTerm (iDen1, cx, cy, cz, Rational.+ (tr, q), false)
                        end
                      else
                        let
                          val coeff = sgn * parseIntStr (intPart, "CRYS-SYMOP", fullExpr)
                          val (afterMul, hasStar) =
                            if i2ws < n andalso String.sub (comp, i2ws) = #"*" then
                              (skipWs (i2ws + 1), true)
                            else (i2ws, false)
                        in
                          if afterMul < n then
                            case axisChar (String.sub (comp, afterMul)) of
                              SOME ax =>
                                let
                                  val (cx', cy', cz') =
                                    case ax of
                                      0 => (cx + coeff, cy, cz)
                                    | 1 => (cx, cy + coeff, cz)
                                    | _ => (cx, cy, cz + coeff)
                                in
                                  parseTerm (afterMul + 1, cx', cy', cz', tr, false)
                                end
                            | NONE =>
                                if hasStar then
                                  ChemError.fail (ChemError.Symmetry, "CRYS-SYMOP",
                                    "expected x/y/z after '*' in '" ^ fullExpr ^ "'")
                                else
                                  parseTerm (i2, cx, cy, cz,
                                    Rational.+ (tr, Rational.fromInt coeff), false)
                          else if hasStar then
                            ChemError.fail (ChemError.Symmetry, "CRYS-SYMOP",
                              "trailing '*' in '" ^ fullExpr ^ "'")
                          else
                            parseTerm (i2, cx, cy, cz,
                              Rational.+ (tr, Rational.fromInt coeff), false)
                        end
                    end
                  else
                    ChemError.fail (ChemError.Symmetry, "CRYS-SYMOP",
                      "unexpected character in symmetry expression '" ^ fullExpr ^ "'")
            end
        end
    in
      parseTerm (0, 0, 0, 0, Rational.zero, true)
    end

  fun parseSymOp (s : string) : symop =
    let
      val parts = String.fields (fn c => c = #",") s
    in
      case parts of
        [p0, p1, p2] =>
          let
            val (r0, t0) = parseSymComponent (p0, s)
            val (r1, t1) = parseSymComponent (p1, s)
            val (r2, t2) = parseSymComponent (p2, s)
          in
            {rot = (r0, r1, r2), trans = (t0, t1, t2)}
          end
      | _ =>
          ChemError.fail (ChemError.Symmetry, "CRYS-SYMOP-TUPLE",
            "symmetry operation must have 3 comma-separated components: '" ^ s ^ "'")
    end

  fun normalizeSymOp (op1 : symop) : symop =
    let
      val (t0, t1, t2) = #trans op1
    in
      {rot = #rot op1, trans = (mod1Rational t0, mod1Rational t1, mod1Rational t2)}
    end

  fun composeSymOp (op1 : symop, op2 : symop) : symop =
    let
      val ((a00, a01, a02), (a10, a11, a12), (a20, a21, a22)) = #rot op1
      val ((b00, b01, b02), (b10, b11, b12), (b20, b21, b22)) = #rot op2
      val (ta0, ta1, ta2) = #trans op1
      val (tb0, tb1, tb2) = #trans op2
      fun dotR (c0, c1, c2, x0, x1, x2) = c0 * x0 + c1 * x1 + c2 * x2
      fun applyRow (c0, c1, c2, ta) =
        mod1Rational (
          Rational.+ (ta,
            Rational.+ (Rational.* (Rational.fromInt c0, tb0),
              Rational.+ (Rational.* (Rational.fromInt c1, tb1),
                          Rational.* (Rational.fromInt c2, tb2)))))
      val r0 = (dotR (a00, a01, a02, b00, b10, b20),
                dotR (a00, a01, a02, b01, b11, b21),
                dotR (a00, a01, a02, b02, b12, b22))
      val r1 = (dotR (a10, a11, a12, b00, b10, b20),
                dotR (a10, a11, a12, b01, b11, b21),
                dotR (a10, a11, a12, b02, b12, b22))
      val r2 = (dotR (a20, a21, a22, b00, b10, b20),
                dotR (a20, a21, a22, b01, b11, b21),
                dotR (a20, a21, a22, b02, b12, b22))
    in
      {
        rot = (r0, r1, r2),
        trans = (applyRow (a00, a01, a02, ta0),
                 applyRow (a10, a11, a12, ta1),
                 applyRow (a20, a21, a22, ta2))
      }
    end

  fun symOpKey (op1 : symop) : string =
    let
      val ((r00, r01, r02), (r10, r11, r12), (r20, r21, r22)) = #rot op1
      val (t0, t1, t2) = #trans op1
      fun ints xs = String.concatWith "," (List.map Int.toString xs)
    in
      ints [r00, r01, r02, r10, r11, r12, r20, r21, r22]
      ^ "|" ^ Rational.toString t0
      ^ "|" ^ Rational.toString t1
      ^ "|" ^ Rational.toString t2
    end

  fun expandGenerators (genStrs : string list) : symop list =
    let
      val gens = List.map (normalizeSymOp o parseSymOp) genStrs
      val init = normalizeSymOp identityOp
      val seen0 = StringMap.insert (StringMap.empty, symOpKey init, ())
      fun bfs ([], _, acc, _) = List.rev acc
        | bfs (cur :: rest, seen, acc, cnt) =
            let
              fun step ([], q, s, a, c) = (q, s, a, c)
                | step (g :: gs, q, s, a, c) =
                    let
                      val prod = composeSymOp (cur, g)
                      val k = symOpKey prod
                    in
                      if StringMap.member (s, k) then step (gs, q, s, a, c)
                      else if c >= 192 then
                        ChemError.fail (ChemError.Symmetry, "CRYS-SG-ORDER",
                          "space-group generator expansion exceeded 192 operations")
                      else
                        step (gs, q @ [prod], StringMap.insert (s, k, ()), prod :: a, c + 1)
                    end
              val (q', seen', acc', cnt') = step (gens, rest, seen, acc, cnt)
            in
              bfs (q', seen', acc', cnt')
            end
    in
      bfs ([init], seen0, [init], 1)
    end

  fun spaceGroupSymOps (num : int) : symop list =
    case ChemSpacegroups.lookupNumber num of
      SOME entry => expandGenerators (#generators entry)
    | NONE =>
        ChemError.fail (ChemError.Symmetry, "CRYS-SG-NUM",
          "invalid International Tables space-group number " ^ Int.toString num ^ " (expected 1..230)")

  fun spaceGroupBySymbol (sym : string) : {number : int, symbol : string, ops : symop list} =
    case ChemSpacegroups.lookupSymbol sym of
      SOME entry =>
        {
          number = #number entry,
          symbol = #hmShort entry,
          ops = expandGenerators (#generators entry)
        }
    | NONE =>
        ChemError.fail (ChemError.Symmetry, "CRYS-SG-SYM",
          "unknown space-group symbol '" ^ sym ^ "'")

  fun formatSymOp (op1 : symop) : string =
    let
      val (r0, r1, r2) = #rot op1
      val (t0, t1, t2) = #trans op1
      fun fmtRow ((c0, c1, c2), tr) =
        let
          val buf = CharBuf.new 16
          fun pushVar (c, v) =
            if c = 0 then ()
            else
              let
                val needPlus = CharBuf.length buf > 0 andalso c > 0
              in
                if needPlus then CharBuf.pushChar (buf, #"+") else ();
                if c = 1 then CharBuf.pushChar (buf, v)
                else if c = ~1 then (CharBuf.pushChar (buf, #"-"); CharBuf.pushChar (buf, v))
                else
                  (if c < 0 then
                     (CharBuf.pushChar (buf, #"-");
                      CharBuf.pushString (buf, Int.toString (~c)))
                   else CharBuf.pushString (buf, Int.toString c);
                   CharBuf.pushChar (buf, v))
              end
          val () = pushVar (c0, #"x")
          val () = pushVar (c1, #"y")
          val () = pushVar (c2, #"z")
          val () =
            if Rational.isZero tr then
              if CharBuf.length buf = 0 then CharBuf.pushChar (buf, #"0") else ()
            else
              let
                val s = Rational.toString tr
                val needPlus = CharBuf.length buf > 0 andalso Rational.sign tr > 0
              in
                if needPlus then CharBuf.pushChar (buf, #"+") else ();
                CharBuf.pushString (buf, s)
              end
        in
          CharBuf.toString buf
        end
    in
      fmtRow (r0, t0) ^ ", " ^ fmtRow (r1, t1) ^ ", " ^ fmtRow (r2, t2)
    end

  (* ---- Symmetry Expansion ---- *)

  fun applySymOp (op1 : symop, (u, v, w) : real * real * real) : real * real * real =
    let
      val ((r00, r01, r02), (r10, r11, r12), (r20, r21, r22)) = #rot op1
      val (t0, t1, t2) = #trans op1
      fun row (c0, c1, c2, tr) =
        Real.fromInt c0 * u + Real.fromInt c1 * v + Real.fromInt c2 * w + Rational.toReal tr
    in
      (row (r00, r01, r02, t0),
       row (r10, r11, r12, t1),
       row (r20, r21, r22, t2))
    end

  fun expandSymmetry {limits : ChemLimits.limits, tol : real} (cryst : crystal) (ops : symop list) : crystal =
    let
      val () =
        if not (Real.isFinite tol) orelse tol < 0.0 then
          ChemError.fail (ChemError.Symmetry, "CRYS-TOL",
            "symmetry merge tolerance must be finite and non-negative")
        else ()
      val cell = #cell cryst
      val () =
        if not (validNonSingularCell cell) then
          ChemError.fail (ChemError.Symmetry, "CRYS-CELL-SING",
            "cannot expand symmetry on singular unit cell")
        else ()
      val nOps = List.length ops
      val () =
        if nOps > #maxSymOps limits then
          ChemError.fail (ChemError.LimitExceeded, "CRYS-MAX-SYMOPS",
            "symmetry operation count exceeds maxSymOps")
        else ()
      val nSites = Vector.length (#sites cryst)
      val () =
        if nSites > #maxAtoms limits then
          ChemError.fail (ChemError.LimitExceeded, "CRYS-MAX-ATOMS",
            "site count exceeds maxAtoms")
        else ()
      val effOps = if nOps = 0 then [identityOp] else ops
      val (px, py, pz) = #periodic cell
      val va = #a cell
      val vb = #b cell
      val vc = #c cell
      val tolSq = tol * tol

      fun periodicDistSq ((u1, v1, w1), (u2, v2, w2)) =
        let
          val du = if px then wrapHalf (u1 - u2) else u1 - u2
          val dv = if py then wrapHalf (v1 - v2) else v1 - v2
          val dw = if pz then wrapHalf (w1 - w2) else w1 - w2
          val dx = du * #dx va + dv * #dx vb + dw * #dx vc
          val dy = du * #dy va + dv * #dy vb + dw * #dy vc
          val dz = du * #dz va + dv * #dz vb + dw * #dz vc
        in
          dx * dx + dy * dy + dz * dz
        end

      fun isDup (s : site, acc : site list) : bool =
        List.exists (fn existing =>
          #atomicNum existing = #atomicNum s andalso
          periodicDistSq (#frac existing, #frac s) <= tolSq) acc

      fun addSite (s : site, (acc, cnt)) =
        let
          val fWrapped = wrapFrac (px, py, pz) (#frac s)
          val s' : site = {
            atomicNum = #atomicNum s,
            label = #label s,
            frac = fWrapped,
            occupancy = #occupancy s,
            charge = #charge s
          }
        in
          if isDup (s', acc) then (acc, cnt)
          else if cnt >= #maxAtoms limits then
            ChemError.fail (ChemError.LimitExceeded, "CRYS-MAX-ATOMS",
              "symmetry-expanded site count exceeds maxAtoms")
          else (s' :: acc, cnt + 1)
        end

      fun applyAll (i, acc, cnt) =
        if i >= nSites then List.rev acc
        else
          let
            val s0 = Vector.sub (#sites cryst, i)
            val (acc', cnt') =
              List.foldl (fn (op1, st) =>
                let
                  val fNew = applySymOp (op1, #frac s0)
                  val sImg : site = {
                    atomicNum = #atomicNum s0,
                    label = #label s0,
                    frac = fNew,
                    occupancy = #occupancy s0,
                    charge = #charge s0
                  }
                in
                  addSite (sImg, st)
                end) (acc, cnt) effOps
          in
            applyAll (i + 1, acc', cnt')
          end
    in
      {
        title = #title cryst,
        cell = cell,
        spaceGroup = #spaceGroup cryst,
        hallNumber = #hallNumber cryst,
        sites = Vector.fromList (applyAll (0, [], 0))
      }
    end

  (* ---- CIF Codec (Built on ChemCif) ---- *)

  fun getTagAny (blk : ChemCif.block, tags : string list) : ChemCif.value option =
    case tags of
      [] => NONE
    | t :: ts =>
        case ChemCif.getTag (blk, t) of
          SOME v => SOME v
        | NONE => getTagAny (blk, ts)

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

  fun parseCifWith (lim : ChemLimits.limits) (s : string) : crystal =
    let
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

      val cell = fromCellParams {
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

      val explicitSymOpsOpt : symop list option =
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
                         SOME expr => parseSymOp expr :: acc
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

      val sgEntryOpt =
        case hallStrOpt of
          SOME hs =>
            (case ChemSpacegroups.lookupSymbol hs of
               SOME e => SOME e
             | NONE =>
                 (case hmStrOpt of
                    SOME hm => ChemSpacegroups.lookupSymbol hm
                  | NONE => Option.mapPartial ChemSpacegroups.lookupNumber itNumOpt))
        | NONE =>
            (case hmStrOpt of
               SOME hm =>
                 (case ChemSpacegroups.lookupSymbol hm of
                    SOME e => SOME e
                  | NONE => Option.mapPartial ChemSpacegroups.lookupNumber itNumOpt)
             | NONE => Option.mapPartial ChemSpacegroups.lookupNumber itNumOpt)

      val symOpsToUse : symop list option =
        case explicitSymOpsOpt of
          SOME ops => SOME ops
        | NONE =>
            (case sgEntryOpt of
               SOME e => SOME (expandGenerators (#generators e))
             | NONE => NONE)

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

      fun parseRow (idx, row) : site =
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
          val (zNum, oxChg) = parseCifElementAndCharge (rawElem)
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
            if useCartn then cartToFrac cell (Geom3d.pt3 (xv, yv, zv))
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

      fun mapIndexed (i, [], acc) = Vector.fromList (List.rev acc)
        | mapIndexed (i, r :: rs, acc) = mapIndexed (i + 1, rs, parseRow (i, r) :: acc)

      val asymSites = mapIndexed (0, rows, [])
      val sgNameOpt =
        case hmStrOpt of
          SOME s => SOME s
        | NONE => Option.map #hmShort sgEntryOpt
      val hallOpt = Option.map #hallNumber sgEntryOpt
      val titleStr =
        case getStringAny (blk, ["_chemical_name_common", "_chemical_formula_structural"]) of
          SOME t => t
        | NONE => #name blk
      val baseCrystal : crystal = {
        title = titleStr,
        cell = cell,
        spaceGroup = sgNameOpt,
        hallNumber = hallOpt,
        sites = asymSites
      }
    in
      case symOpsToUse of
        NONE => baseCrystal
      | SOME ops => expandSymmetry {limits = lim, tol = 0.01} baseCrystal ops
    end

  fun parseCif (s : string) : crystal =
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

  fun toCif (cryst : crystal) : string =
    let
      val cp = toCellParams (#cell cryst)
      val vol = cellVolume (#cell cryst)
      val sgEntryOpt =
        case #hallNumber cryst of
          SOME h => ChemSpacegroups.lookupHallNumber h
        | NONE => Option.mapPartial ChemSpacegroups.lookupSymbol (#spaceGroup cryst)
      val sgHm =
        case #spaceGroup cryst of
          SOME s => s
        | NONE =>
            (case sgEntryOpt of
               SOME e => #hmShort e
             | NONE => "P 1")
      val sgNum =
        case sgEntryOpt of
          SOME e => #number e
        | NONE => 1
      val symOps =
        case sgEntryOpt of
          SOME e => expandGenerators (#generators e)
        | NONE => [identityOp]
      val symRows =
        List.map (fn op1 => [ChemCif.VScalar (formatSymOp op1)]) symOps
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

  fun parsePoscar (s : string) : crystal =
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
      val cell : cell = {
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
                  else cartToFrac cell (Geom3d.pt3 (sx, sy, sz))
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

  fun toPoscar {direct : bool} (cryst : crystal) : string =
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
      (* Group sites by element symbol preserving order of first appearance *)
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
                  let val p = fracToCart cell (#frac st)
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

  fun parseExtXyz (s : string) : crystal =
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
            val cell : cell =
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
            fun parseSite (idx, ln) : site =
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
                  frac = cartToFrac cell (Geom3d.pt3 (x, y, z)),
                  occupancy = 1.0,
                  charge = 0.0
                }
              end
            fun buildSites (i, [], acc) = Vector.fromList (List.rev acc)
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

  fun formatLatticeStr (cell : cell) : string =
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

  fun toExtXyz (cryst : crystal) : string =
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
            val p = fracToCart cell (#frac st)
          in
            CharBuf.pushString (buf,
              sym ^ " " ^ fmtReal (6, #x p) ^ " " ^ fmtReal (6, #y p) ^ " " ^ fmtReal (6, #z p) ^ "\n");
            writeAtom (i + 1)
          end
      val () = writeAtom 0
    in
      CharBuf.toString buf
    end

  (* ---- ChemMol Conversion ---- *)

  fun toChemMol (lim : ChemLimits.limits) (cryst : crystal) : ChemMol.t =
    let
      val n = Vector.length (#sites cryst)
      val () =
        if n > #maxAtoms lim then
          ChemError.fail (ChemError.LimitExceeded, "CRYS-MAX-ATOMS",
            "crystal site count exceeds maxAtoms")
        else ()
      val bld = ChemMol.Builder.new ()
      val () = ChemMol.Builder.setTitle (bld, #title cryst)
      val () = ChemMol.Builder.setProp (bld, "Lattice", formatLatticeStr (#cell cryst))
      val () = ChemMol.Builder.setProp (bld, "pbc", formatPbcStr (#periodic (#cell cryst)))
      val coords = Vector.tabulate (n, fn i =>
        let
          val st = Vector.sub (#sites cryst, i)
          val chgInt = Real.round (#charge st)
          val _ = ChemMol.Builder.addAtom (bld, {
            atomicNum = #atomicNum st,
            formalCharge = chgInt,
            isotope = NONE,
            explicitH = 0,
            implicitH = 0,
            radicals = 0,
            aromatic = false,
            hybridization = ChemMol.HybUnspecified,
            stereo = ChemMol.AtomStereoNone,
            cip = NONE,
            atomMap = NONE,
            props = if #label st = "" then [] else [("label", #label st)]
          })
        in
          fracToCart (#cell cryst) (#frac st)
        end)
      val () =
        if n > 0 then
          ChemMol.Builder.setConformer (bld, {id = 0, is3d = true, coords = coords})
        else ()
      val rawMol = ChemMol.Builder.freeze bld
    in
      ChemMolFile.perceiveBonds lim rawMol
    end

  (* ---- Niggli Reduction (Krivy-Gruber 1976 / Grosse-Kunstleve 2004) ---- *)

  type int3x3 = (int * int * int) * (int * int * int) * (int * int * int)

  fun mulInt3x3 (a : int3x3, b : int3x3) : int3x3 =
    let
      val ((a00, a01, a02), (a10, a11, a12), (a20, a21, a22)) = a
      val ((b00, b01, b02), (b10, b11, b12), (b20, b21, b22)) = b
      fun d (x0, x1, x2, y0, y1, y2) = x0 * y0 + x1 * y1 + x2 * y2
    in
      ((d (a00, a01, a02, b00, b10, b20),
        d (a00, a01, a02, b01, b11, b21),
        d (a00, a01, a02, b02, b12, b22)),
       (d (a10, a11, a12, b00, b10, b20),
        d (a10, a11, a12, b01, b11, b21),
        d (a10, a11, a12, b02, b12, b22)),
       (d (a20, a21, a22, b00, b10, b20),
        d (a20, a21, a22, b01, b11, b21),
        d (a20, a21, a22, b02, b12, b22)))
    end

  fun invUnimodular (m : int3x3) : int3x3 =
    let
      val ((a, b, c), (d, e, f), (g, h, i)) = m
      val det = a * (e * i - f * h) - b * (d * i - f * g) + c * (d * h - e * g)
      val () =
        if det <> 1 andalso det <> ~1 then
          ChemError.fail (ChemError.Symmetry, "CRYS-UNIMOD",
            "expected unimodular basis matrix")
        else ()
      val s = det
    in
      ((s * (e * i - f * h), s * (c * h - b * i), s * (b * f - c * e)),
       (s * (f * g - d * i), s * (a * i - c * g), s * (c * d - a * f)),
       (s * (d * h - e * g), s * (b * g - a * h), s * (a * e - b * d)))
    end

  fun applyMatToCell (m0 : cell, u : int3x3) : cell =
    let
      val ((u00, u01, u02), (u10, u11, u12), (u20, u21, u22)) = u
      val va = #a m0
      val vb = #b m0
      val vc = #c m0
      fun colVec (c0, c1, c2) =
        let
          val r0 = Real.fromInt c0
          val r1 = Real.fromInt c1
          val r2 = Real.fromInt c2
        in
          Geom3d.vec3 (
            r0 * #dx va + r1 * #dx vb + r2 * #dx vc,
            r0 * #dy va + r1 * #dy vb + r2 * #dy vc,
            r0 * #dz va + r1 * #dz vb + r2 * #dz vc
          )
        end
    in
      {
        a = colVec (u00, u10, u20),
        b = colVec (u01, u11, u21),
        c = colVec (u02, u12, u22),
        periodic = #periodic m0
      }
    end

  fun applyInt3x3Real (m : int3x3, (x, y, z) : real * real * real) : real * real * real =
    let
      val ((m00, m01, m02), (m10, m11, m12), (m20, m21, m22)) = m
    in
      (Real.fromInt m00 * x + Real.fromInt m01 * y + Real.fromInt m02 * z,
       Real.fromInt m10 * x + Real.fromInt m11 * y + Real.fromInt m12 * z,
       Real.fromInt m20 * x + Real.fromInt m21 * y + Real.fromInt m22 * z)
    end

  fun niggliReduce {tol : real} (cryst : crystal) : crystal =
    let
      val () =
        if not (Real.isFinite tol) orelse tol < 0.0 then
          ChemError.fail (ChemError.Symmetry, "CRYS-NIGGLI-TOL",
            "Niggli tolerance must be finite and non-negative")
        else ()
      val cell0 = #cell cryst
      val () =
        if not (finiteCell cell0) then
          ChemError.fail (ChemError.Symmetry, "CRYS-CELL-NAN",
            "non-finite unit-cell vector")
        else ()
      val sVol = signedVol cell0
      val vol = Real.abs sVol
      val () =
        if not (Real.isFinite vol) orelse vol <= 1.0e~12 then
          ChemError.fail (ChemError.Symmetry, "CRYS-CELL-SING",
            "cannot Niggli-reduce singular unit cell")
        else ()
      val rtol = if tol <= 0.0 then 1.0e~5 else tol
      val eps = rtol * Math.pow (vol, 2.0 / 3.0)
      fun gt (x, y) = x > y + eps
      fun lt (x, y) = x < y - eps
      fun eq (x, y) = not (gt (x, y)) andalso not (lt (x, y))

      val initU : int3x3 =
        if sVol < 0.0 then ((1, 0, 0), (0, 1, 0), (0, 0, ~1))
        else ((1, 0, 0), (0, 1, 0), (0, 0, 1))

      val maxIters = 10000
      fun loop (iter, u : int3x3) =
        if iter >= maxIters then
          ChemError.fail (ChemError.Convergence, "CRYS-NIGGLI-CONV",
            "Niggli reduction did not converge within iteration budget")
        else
          let
            val cur = applyMatToCell (cell0, u)
            val va = #a cur
            val vb = #b cur
            val vc = #c cur
            val bigA = Geom3d.dot3 (va, va)
            val bigB = Geom3d.dot3 (vb, vb)
            val bigC = Geom3d.dot3 (vc, vc)
            val xi = 2.0 * Geom3d.dot3 (vb, vc)
            val eta = 2.0 * Geom3d.dot3 (va, vc)
            val zeta = 2.0 * Geom3d.dot3 (va, vb)
          in
            (* Step 1 *)
            if gt (bigA, bigB) orelse (eq (bigA, bigB) andalso gt (Real.abs xi, Real.abs eta)) then
              loop (iter + 1, mulInt3x3 (u, ((0, ~1, 0), (~1, 0, 0), (0, 0, ~1))))
            (* Step 2 *)
            else if gt (bigB, bigC) orelse (eq (bigB, bigC) andalso gt (Real.abs eta, Real.abs zeta)) then
              loop (iter + 1, mulInt3x3 (u, ((~1, 0, 0), (0, 0, ~1), (0, ~1, 0))))
            else
              let
                fun sgn3 v = if lt (v, 0.0) then ~1 else if gt (v, 0.0) then 1 else 0
                val si = sgn3 xi
                val sj = sgn3 eta
                val sk = sgn3 zeta
              in
                if si * sj * sk > 0 then
                  let
                    val fa = if si > 0 then 1 else ~1
                    val fb = if sj > 0 then 1 else ~1
                    val fc = if sk > 0 then 1 else ~1
                  in
                    if fa <> 1 orelse fb <> 1 orelse fc <> 1 then
                      loop (iter + 1, mulInt3x3 (u, ((fa, 0, 0), (0, fb, 0), (0, 0, fc))))
                    else
                      step5to8 (iter, u, bigA, bigB, xi, eta, zeta)
                  end
                else
                  let
                    val fa0 = if si > 0 then ~1 else 1
                    val fb0 = if sj > 0 then ~1 else 1
                    val fc0 = if sk > 0 then ~1 else 1
                    val (fa, fb, fc) =
                      if fa0 * fb0 * fc0 < 0 then
                        if si = 0 then (~fa0, fb0, fc0)
                        else if sj = 0 then (fa0, ~fb0, fc0)
                        else (fa0, fb0, ~fc0)
                      else (fa0, fb0, fc0)
                  in
                    if fa <> 1 orelse fb <> 1 orelse fc <> 1 then
                      loop (iter + 1, mulInt3x3 (u, ((fa, 0, 0), (0, fb, 0), (0, 0, fc))))
                    else
                      step5to8 (iter, u, bigA, bigB, xi, eta, zeta)
                  end
              end
          end

      and step5to8 (iter, u, bigA, bigB, xi, eta, zeta) =
        (* Step 5 *)
        if gt (Real.abs xi, bigB)
           orelse (eq (xi, bigB) andalso lt (2.0 * eta, zeta))
           orelse (eq (xi, ~bigB) andalso lt (zeta, 0.0)) then
          let val sgn = if xi > 0.0 then 1 else ~1
          in loop (iter + 1, mulInt3x3 (u, ((1, 0, 0), (0, 1, ~sgn), (0, 0, 1))))
          end
        (* Step 6 *)
        else if gt (Real.abs eta, bigA)
                orelse (eq (eta, bigA) andalso lt (2.0 * xi, zeta))
                orelse (eq (eta, ~bigA) andalso lt (zeta, 0.0)) then
          let val sgn = if eta > 0.0 then 1 else ~1
          in loop (iter + 1, mulInt3x3 (u, ((1, 0, ~sgn), (0, 1, 0), (0, 0, 1))))
          end
        (* Step 7 *)
        else if gt (Real.abs zeta, bigA)
                orelse (eq (zeta, bigA) andalso lt (2.0 * xi, eta))
                orelse (eq (zeta, ~bigA) andalso lt (eta, 0.0)) then
          let val sgn = if zeta > 0.0 then 1 else ~1
          in loop (iter + 1, mulInt3x3 (u, ((1, ~sgn, 0), (0, 1, 0), (0, 0, 1))))
          end
        (* Step 8 *)
        else if lt (xi + eta + zeta + bigA + bigB, 0.0)
                orelse (eq (xi + eta + zeta + bigA + bigB, 0.0)
                        andalso gt (2.0 * (bigA + eta) + zeta, 0.0)) then
          loop (iter + 1, mulInt3x3 (u, ((1, 0, 1), (0, 1, 1), (0, 0, 1))))
        else u

      val uFinal = loop (0, initU)
      val uInv = invUnimodular uFinal
      val redCell = applyMatToCell (cell0, uFinal)
      val wrapF = wrapFrac (#periodic redCell)
      val redSites = Vector.map (fn st =>
        {
          atomicNum = #atomicNum st,
          label = #label st,
          frac = wrapF (applyInt3x3Real (uInv, #frac st)),
          occupancy = #occupancy st,
          charge = #charge st
        }) (#sites cryst)
    in
      {
        title = #title cryst,
        cell = redCell,
        spaceGroup = NONE,
        hallNumber = NONE,
        sites = redSites
      }
    end

  (* ---- Supercells ---- *)

  fun makeSupercell (lim : ChemLimits.limits) (na : int, nb : int, nc : int) (cryst : crystal) : crystal =
    let
      val () =
        if na <= 0 orelse nb <= 0 orelse nc <= 0 then
          ChemError.fail (ChemError.Symmetry, "CRYS-SUPER-MULT",
            "supercell multipliers must be strictly positive")
        else ()
      val nSites = Vector.length (#sites cryst)
      val totalInf =
        IntInf.* (IntInf.* (IntInf.fromInt na, IntInf.fromInt nb),
                  IntInf.* (IntInf.fromInt nc, IntInf.fromInt nSites))
      val () =
        if IntInf.> (totalInf, IntInf.fromInt (#maxAtoms lim)) then
          ChemError.fail (ChemError.LimitExceeded, "CRYS-MAX-ATOMS",
            "supercell atom count " ^ IntInf.toString totalInf ^ " exceeds maxAtoms")
        else ()
      val cell0 = #cell cryst
      val rNa = Real.fromInt na
      val rNb = Real.fromInt nb
      val rNc = Real.fromInt nc
      val newCell : cell = {
        a = Geom3d.scale3 (rNa, #a cell0),
        b = Geom3d.scale3 (rNb, #b cell0),
        c = Geom3d.scale3 (rNc, #c cell0),
        periodic = #periodic cell0
      }
      val (px, py, pz) = #periodic cell0
      fun buildCells (ix, iy, iz, acc) =
        if ix >= na then List.rev acc
        else if iy >= nb then buildCells (ix + 1, 0, 0, acc)
        else if iz >= nc then buildCells (ix, iy + 1, 0, acc)
        else
          let
            val rIx = Real.fromInt ix
            val rIy = Real.fromInt iy
            val rIz = Real.fromInt iz
            fun addSites (k, a) =
              if k >= nSites then a
              else
                let
                  val st = Vector.sub (#sites cryst, k)
                  val (u, v, w) = #frac st
                  val fNew = wrapFrac (px, py, pz) ((u + rIx) / rNa, (v + rIy) / rNb, (w + rIz) / rNc)
                  val st' : site = {
                    atomicNum = #atomicNum st,
                    label = #label st,
                    frac = fNew,
                    occupancy = #occupancy st,
                    charge = #charge st
                  }
                in
                  addSites (k + 1, st' :: a)
                end
          in
            buildCells (ix, iy, iz + 1, addSites (0, acc))
          end
    in
      {
        title = #title cryst,
        cell = newCell,
        spaceGroup = NONE,
        hallNumber = NONE,
        sites = Vector.fromList (buildCells (0, 0, 0, []))
      }
    end

  (* ---- Miller Surface Slabs ---- *)

  fun intGcd (a : int, b : int) : int =
    let
      fun go (x, 0) = x
        | go (x, y) = go (y, x mod y)
    in
      go (Int.abs a, Int.abs b)
    end

  fun extGcd (a : int, b : int) : int * int * int =
    if b = 0 then
      if a >= 0 then (a, 1, 0) else (~a, ~1, 0)
    else
      let
        val (g, x1, y1) = extGcd (b, a mod b)
      in
        (g, y1, x1 - (a div b) * y1)
      end

  fun cutSlab {miller = (h, k, l), layers : int, vacuum : real} (cryst : crystal) : crystal =
    let
      val () =
        if h = 0 andalso k = 0 andalso l = 0 then
          ChemError.fail (ChemError.Symmetry, "CRYS-SLAB-MILLER",
            "Miller indices (h, k, l) cannot all be zero")
        else if layers < 1 then
          ChemError.fail (ChemError.Symmetry, "CRYS-SLAB-LAYERS",
            "slab layers must be >= 1")
        else if not (Real.isFinite vacuum) orelse vacuum < 0.0 then
          ChemError.fail (ChemError.Symmetry, "CRYS-SLAB-VAC",
            "slab vacuum must be finite and non-negative")
        else ()
      val cell0 = #cell cryst
      val () =
        if not (validNonSingularCell cell0) then
          ChemError.fail (ChemError.Symmetry, "CRYS-CELL-SING",
            "cannot cut slab from singular unit cell")
        else ()
      val nSites = Vector.length (#sites cryst)
      val totalInf = IntInf.* (IntInf.fromInt layers, IntInf.fromInt nSites)
      val () =
        if IntInf.> (totalInf, IntInf.fromInt (#maxAtoms ChemLimits.defaults)) then
          ChemError.fail (ChemError.LimitExceeded, "CRYS-MAX-ATOMS",
            "slab atom count exceeds maxAtoms")
        else ()

      val g = intGcd (h, intGcd (k, l))
      val h0 = h div g
      val k0 = k div g
      val l0 = l div g

      (* Unimodular lattice basis [v1, v2, v3] with h0*v1 = 0, h0*v2 = 0, h0*v3 = 1, det = +1 *)
      val (v1, v2, v3) =
        if h0 = 0 andalso k0 = 0 then
          if l0 > 0 then ((1, 0, 0), (0, 1, 0), (0, 0, 1))
          else ((0, 1, 0), (1, 0, 0), (0, 0, ~1))
        else if k0 = 0 andalso l0 = 0 then
          if h0 > 0 then ((0, 1, 0), (0, 0, 1), (1, 0, 0))
          else ((0, 0, 1), (0, 1, 0), (~1, 0, 0))
        else if h0 = 0 andalso l0 = 0 then
          if k0 > 0 then ((0, 0, 1), (1, 0, 0), (0, 1, 0))
          else ((1, 0, 0), (0, 0, 1), (0, ~1, 0))
        else
          let
            val (g12, p, q) = extGcd (h0, k0)
            val v1_0 = (~(k0 div g12), h0 div g12, 0)
            val v2_0 = (~(l0 * p), ~(l0 * q), g12)
            val (_, r, s) = extGcd (g12, l0)
            val v3_0 = (p * r, q * r, s)
          in
            (v1_0, v2_0, v3_0)
          end

      fun toColMat ((a0, a1, a2), (b0, b1, b2), (c0, c1, c2)) : int3x3 =
        ((a0, b0, c0), (a1, b1, c1), (a2, b2, c2))

      (* 2D Gauss reduction on in-plane basis (b1, b2) keeping b1 x b2 parallel to (h, k, l) *)
      fun gauss2d (iter, mBasis : int3x3) =
        if iter >= 200 then mBasis
        else
          let
            val cTmp = applyMatToCell (cell0, mBasis)
            val b1 = #a cTmp
            val b2 = #b cTmp
            val n1 = Geom3d.dot3 (b1, b1)
            val n2 = Geom3d.dot3 (b2, b2)
          in
            if n1 > n2 + 1.0e~12 then
              (* Swap b1 <-> b2 and negate b3? Actually preserve orientation: (b1, b2, b3) -> (b2, -b1, b3) keeps det = +1! *)
              gauss2d (iter + 1, mulInt3x3 (mBasis, ((0, ~1, 0), (1, 0, 0), (0, 0, 1))))
            else
              let
                val mu = Real.round (Geom3d.dot3 (b1, b2) / n1)
              in
                if mu = 0 then mBasis
                else gauss2d (iter + 1, mulInt3x3 (mBasis, ((1, ~mu, 0), (0, 1, 0), (0, 0, 1))))
              end
          end

      val mBasis0 = toColMat (v1, v2, v3)
      val mBasis1 = gauss2d (0, mBasis0)
      val slabPreCell = applyMatToCell (cell0, mBasis1)
      val ezPre = Geom3d.normalize3 (Geom3d.cross3 (#a slabPreCell, #b slabPreCell))
      (* Ensure b3 has positive projection onto surface normal ezPre *)
      val mBasis =
        if Geom3d.dot3 (#c slabPreCell, ezPre) < 0.0 then
          mulInt3x3 (mBasis1, ((1, 0, 0), (0, 1, 0), (0, 0, ~1)))
        else mBasis1
      val slabBaseCell = applyMatToCell (cell0, mBasis)
      val b1 = #a slabBaseCell
      val b2 = #b slabBaseCell
      val b3 = #c slabBaseCell

      (* Rotate slab frame so b1 lies along +X, b2 in XY plane with +Y, and b1 x b2 along +Z *)
      val ex = Geom3d.normalize3 b1
      val ez = Geom3d.normalize3 (Geom3d.cross3 (b1, b2))
      val ey = Geom3d.cross3 (ez, ex)
      fun rotVec (v : Geom3d.vec3) : Geom3d.vec3 =
        Geom3d.vec3 (Geom3d.dot3 (v, ex), Geom3d.dot3 (v, ey), Geom3d.dot3 (v, ez))

      val b1r = rotVec b1
      val b2r = rotVec b2
      val b3r = rotVec b3

      val mInv = invUnimodular mBasis
      val cSlabVec = Geom3d.addVec3 (
        Geom3d.scale3 (Real.fromInt layers, b3r),
        Geom3d.vec3 (0.0, 0.0, vacuum)
      )
      val slabCell : cell = {
        a = b1r,
        b = b2r,
        c = cSlabVec,
        periodic = (true, true, false)
      }

      fun buildLayers (iz, acc) =
        if iz >= layers then List.rev acc
        else
          let
            val rIz = Real.fromInt iz
            fun addSites (k, a) =
              if k >= nSites then a
              else
                let
                  val st = Vector.sub (#sites cryst, k)
                  val (u0, v0, w0) = applyInt3x3Real (mInv, #frac st)
                  val u1 = wrap01 u0
                  val v1 = wrap01 v0
                  val w1 = wrap01 w0
                  val pCart = Geom3d.pt3 (
                    u1 * #dx b1r + v1 * #dx b2r + (w1 + rIz) * #dx b3r,
                    u1 * #dy b1r + v1 * #dy b2r + (w1 + rIz) * #dy b3r,
                    u1 * #dz b1r + v1 * #dz b2r + (w1 + rIz) * #dz b3r
                  )
                  val (su, sv, sw) = cartToFrac slabCell pCart
                  val st' : site = {
                    atomicNum = #atomicNum st,
                    label = #label st,
                    frac = (wrap01 su, wrap01 sv, sw),
                    occupancy = #occupancy st,
                    charge = #charge st
                  }
                in
                  addSites (k + 1, st' :: a)
                end
          in
            buildLayers (iz + 1, addSites (0, acc))
          end
    in
      {
        title = #title cryst,
        cell = slabCell,
        spaceGroup = NONE,
        hallNumber = NONE,
        sites = Vector.fromList (buildLayers (0, []))
      }
    end

  (* ---- Periodic Neighbor List (Delegated to Geom3dSpatial) ---- *)

  fun neighborList (cutoff : real) (cryst : crystal) : {
    i : int, j : int, shift : int * int * int, dist : real
  } list =
    let
      val () =
        if not (Real.isFinite cutoff) orelse cutoff < 0.0 then
          ChemError.fail (ChemError.Symmetry, "CRYS-CUTOFF",
            "neighbor cutoff must be finite and non-negative")
        else ()
      val cell = #cell cryst
      val () =
        if not (validNonSingularCell cell) then
          ChemError.fail (ChemError.Symmetry, "CRYS-CELL-SING",
            "cannot build neighbor list for singular unit cell")
        else ()
      val n = Vector.length (#sites cryst)
    in
      if n = 0 then []
      else
        let
          val pts = Vector.tabulate (n, fn idx =>
            (idx, fracToCart cell (#frac (Vector.sub (#sites cryst, idx)))))
          val box : Geom3dSpatial.cell_box = {
            a = #a cell,
            b = #b cell,
            c = #c cell,
            periodic = #periodic cell
          }
          val gridSize = Real.max (1.0, cutoff)
          val grid =
            Geom3dSpatial.buildPeriodicGrid (box, gridSize) pts
            handle Domain =>
              ChemError.fail (ChemError.Symmetry, "CRYS-CELL-SING",
                "invalid unit cell or coordinates for periodic neighbor list")
        in
          Geom3dSpatial.queryPeriodicPairs (grid, cutoff)
          handle Domain =>
            ChemError.fail (ChemError.Symmetry, "CRYS-CUTOFF",
              "invalid cutoff for periodic neighbor list")
        end
    end

  (* ---- Radial Distribution Function ---- *)

  fun rdf {rMax : real, bins : int} (cryst : crystal) : {r : real vector, g : real vector} =
    let
      val () =
        if not (Real.isFinite rMax) orelse rMax <= 0.0 then
          ChemError.fail (ChemError.Symmetry, "CRYS-RDF-RMAX",
            "RDF rMax must be finite and positive")
        else if bins <= 0 then
          ChemError.fail (ChemError.Symmetry, "CRYS-RDF-BINS",
            "RDF bins must be positive")
        else ()
      val vol = cellVolume (#cell cryst)
      val () =
        if not (Real.isFinite vol) orelse vol <= 1.0e~12 then
          ChemError.fail (ChemError.Symmetry, "CRYS-CELL-SING",
            "cannot compute RDF of singular unit cell")
        else ()
      val n = Vector.length (#sites cryst)
      val dr = rMax / Real.fromInt bins
      val rVec = Vector.tabulate (bins, fn k => (Real.fromInt k + 0.5) * dr)
    in
      if n = 0 then
        {r = rVec, g = Vector.tabulate (bins, fn _ => 0.0)}
      else
        let
          val pairs = neighborList rMax cryst
          val counts = Array.array (bins, 0.0)
          val () =
            List.app (fn {dist, ...} =>
              if dist > 0.0 andalso dist <= rMax then
                let
                  val idx0 = Real.floor (dist / dr)
                  val idx = Int.max (0, Int.min (bins - 1, idx0))
                in
                  Array.update (counts, idx, Array.sub (counts, idx) + 2.0)
                end
              else ()) pairs
          val rho = Real.fromInt n / vol
          val fourThirdsPi = (4.0 / 3.0) * Math.pi
          val gVec = Vector.tabulate (bins, fn k =>
            let
              val r0 = Real.fromInt k * dr
              val r1 = Real.fromInt (k + 1) * dr
              val vShell = fourThirdsPi * (r1 * r1 * r1 - r0 * r0 * r0)
              val normFactor = Real.fromInt n * rho * vShell
            in
              if normFactor <= 1.0e~15 then 0.0
              else Array.sub (counts, k) / normFactor
            end)
        in
          {r = rVec, g = gVec}
        end
    end

  (* ---- Powder X-Ray Diffraction (Waasmaier-Kirfel / Cromer-Mann) ---- *)

  type wk_coeff = (real * real * real * real * real) * (real * real * real * real * real) * real

  val wkTable : wk_coeff option vector = Vector.fromList [
    NONE (* 0: * *),
    SOME ((0.413048, 0.294953, 0.187491, 0.080701, 0.023736), (15.569946, 32.398468, 5.711404, 61.889874, 1.334118), 0.000049) (* 1: H *),
    SOME ((0.732354, 0.753896, 0.283819, 0.190003, 0.039139), (11.553918, 4.595831, 1.546299, 26.463964, 0.377523), 0.000487) (* 2: He *),
    SOME ((0.974637, 0.158472, 0.811855, 0.262416, 0.790108), (4.334946, 0.342451, 97.102966, 201.363831, 1.409234), 0.002542) (* 3: Li *),
    SOME ((1.533712, 0.638283, 0.601052, 0.106139, 1.118414), (42.662079, 0.595420, 99.106499, 0.151340, 1.843093), 0.002511) (* 4: Be *),
    SOME ((2.085185, 1.064580, 1.062788, 0.140515, 0.641784), (23.494068, 1.137894, 61.238976, 0.114886, 0.399036), 0.003823) (* 5: B *),
    SOME ((2.657506, 1.078079, 1.490909, ~4.241070, 0.713791), (14.780758, 0.776775, 42.086842, ~0.000294, 0.239535), 4.297983) (* 6: C *),
    SOME ((11.893780, 3.277479, 1.858092, 0.858927, 0.912985), (0.000158, 10.232723, 30.344690, 0.656065, 0.217287), ~11.804902) (* 7: N *),
    SOME ((2.960427, 2.508818, 0.637853, 0.722838, 1.142756), (14.182259, 5.936858, 0.112726, 34.958481, 0.390240), 0.027014) (* 8: O *),
    SOME ((3.511943, 2.772244, 0.678385, 0.915159, 1.089261), (10.687859, 4.380466, 0.093982, 27.255203, 0.313066), 0.032557) (* 9: F *),
    SOME ((4.183749, 2.905726, 0.520513, 1.135641, 1.228065), (8.175457, 3.252536, 0.063295, 21.813910, 0.224952), 0.025576) (* 10: Ne *),
    SOME ((4.910127, 3.081783, 1.262067, 1.098938, 0.560991), (3.281434, 9.119178, 0.102763, 132.013947, 0.405878), 0.079712) (* 11: Na *),
    SOME ((4.708971, 1.194814, 1.558157, 1.170413, 3.239403), (4.875207, 108.506081, 0.111516, 48.292408, 1.928171), 0.126842) (* 12: Mg *),
    SOME ((4.730796, 2.313951, 1.541980, 1.117564, 3.154754), (3.628931, 43.051167, 0.095960, 108.932388, 1.555918), 0.139509) (* 13: Al *),
    SOME ((5.275329, 3.191038, 1.511514, 1.356849, 2.519114), (2.631338, 33.730728, 0.081119, 86.288643, 1.170087), 0.145073) (* 14: Si *),
    SOME ((1.950541, 4.146930, 1.494560, 1.522042, 5.729711), (0.908139, 27.044952, 0.071280, 67.520187, 1.981173), 0.155233) (* 15: P *),
    SOME ((6.372157, 5.154568, 1.473732, 1.635073, 1.209372), (1.514347, 22.092527, 0.061373, 55.445175, 0.646925), 0.154722) (* 16: S *),
    SOME ((1.446071, 6.870609, 6.151801, 1.750347, 0.634168), (0.052357, 1.193165, 18.343416, 46.398396, 0.401005), 0.146773) (* 17: Cl *),
    SOME ((7.188004, 6.638454, 0.454180, 1.929593, 1.523654), (0.956221, 15.339877, 15.339862, 39.043823, 0.062409), 0.265954) (* 18: Ar *),
    SOME ((8.163991, 7.146945, 1.070140, 0.877316, 1.486434), (12.816323, 0.808945, 210.327011, 39.597652, 0.052821), 0.253614) (* 19: K *),
    SOME ((8.593655, 1.477324, 1.436254, 1.182839, 7.113258), (10.460644, 0.041891, 81.390381, 169.847839, 0.688098), 0.196255) (* 20: Ca *),
    SOME ((1.476566, 1.487278, 1.600187, 9.177463, 7.099750), (53.131023, 0.035325, 137.319489, 9.098031, 0.602102), 0.157765) (* 21: Sc *),
    SOME ((9.818524, 1.522646, 1.703101, 1.768774, 7.082555), (8.001879, 0.029763, 39.885422, 120.157997, 0.532405), 0.102473) (* 22: Ti *),
    SOME ((10.473575, 1.547881, 1.986381, 1.865616, 7.056250), (7.081940, 0.026040, 31.909672, 108.022842, 0.474882), 0.067744) (* 23: V *),
    SOME ((11.007069, 1.555477, 2.985293, 1.347855, 7.034779), (6.366281, 0.023987, 23.244839, 105.774498, 0.429369), 0.065510) (* 24: Cr *),
    SOME ((11.709542, 1.733414, 2.673141, 2.023368, 7.003180), (5.597120, 0.017800, 21.788420, 89.517914, 0.383054), ~0.147293) (* 25: Mn *),
    SOME ((12.311098, 1.876623, 3.066177, 2.070451, 6.975185), (5.009415, 0.014461, 18.743040, 82.767876, 0.346506), ~0.304931) (* 26: Fe *),
    SOME ((12.914510, 2.481908, 3.466894, 2.106351, 6.960892), (4.507138, 0.009126, 16.438129, 76.987320, 0.314418), ~0.936572) (* 27: Co *),
    SOME ((13.521865, 6.947285, 3.866028, 2.135900, 4.284731), (4.077277, 0.286763, 14.622634, 71.966080, 0.004437), ~2.762697) (* 28: Ni *),
    SOME ((14.014192, 4.784577, 5.056806, 1.457971, 6.932996), (3.738280, 0.003744, 13.034982, 72.554794, 0.265666), ~3.254477) (* 29: Cu *),
    SOME ((14.741002, 6.907748, 4.642337, 2.191766, 38.424042), (3.388232, 0.243315, 11.903689, 63.312130, 0.000397), ~36.915829) (* 30: Zn *),
    SOME ((15.758946, 6.841123, 4.121016, 2.714681, 2.395246), (3.121754, 0.226057, 12.482196, 66.203621, 0.007238), ~0.847395) (* 31: Ga *),
    SOME ((16.540613, 1.567900, 3.727829, 3.345098, 6.785079), (2.866618, 0.012198, 13.432163, 58.866047, 0.210974), 0.018726) (* 32: Ge *),
    SOME ((17.025642, 4.503441, 3.715904, 3.937200, 6.790175), (2.597739, 0.003012, 14.272119, 50.437996, 0.193015), ~2.984117) (* 33: As *),
    SOME ((17.354071, 4.653248, 4.259489, 4.136455, 6.749163), (2.349787, 0.002550, 15.579460, 45.181202, 0.177432), ~3.160982) (* 34: Se *),
    SOME ((17.550570, 5.411882, 3.937180, 3.880645, 6.707793), (2.119226, 16.557184, 0.002481, 42.164009, 0.162121), ~2.492088) (* 35: Br *),
    SOME ((17.655279, 6.848105, 4.171004, 3.446760, 6.685200), (1.908231, 16.606236, 0.001598, 39.917473, 0.146896), ~2.810592) (* 36: Kr *),
    SOME ((8.123134, 2.138042, 6.761702, 1.156051, 17.679546), (15.142385, 33.542667, 0.129372, 224.132507, 1.713368), 1.139548) (* 37: Rb *),
    SOME ((17.730219, 9.795867, 6.099763, 2.620025, 0.600053), (1.563060, 14.310868, 0.120574, 135.771317, 0.120574), 1.140251) (* 38: Sr *),
    SOME ((17.792040, 10.253252, 5.714949, 3.170516, 0.918251), (1.429691, 13.132816, 0.112173, 108.197029, 0.112173), 1.131787) (* 39: Y *),
    SOME ((17.859772, 10.911038, 5.821115, 3.512513, 0.746965), (1.310692, 12.319285, 0.104353, 91.777542, 0.104353), 1.124859) (* 40: Zr *),
    SOME ((17.958399, 12.063054, 5.007015, 3.287667, 1.531019), (1.211590, 12.246687, 0.098615, 75.011948, 0.098615), 1.123452) (* 41: Nb *),
    SOME ((6.236218, 17.987711, 12.973127, 3.451426, 0.210899), (0.090780, 1.108310, 11.468720, 66.684151, 0.090780), 1.108770) (* 42: Mo *),
    SOME ((17.840963, 3.428236, 1.373012, 12.947364, 6.335469), (1.005729, 41.901382, 119.320541, 9.781542, 0.083391), 1.074784) (* 43: Tc *),
    SOME ((6.271624, 17.906738, 14.123269, 3.746008, 0.908235), (0.077040, 0.928222, 9.555345, 35.860680, 123.552246), 1.043992) (* 44: Ru *),
    SOME ((6.216648, 17.919739, 3.854252, 0.840326, 15.173498), (0.070789, 0.856121, 33.889484, 121.686691, 9.029517), 0.995452) (* 45: Rh *),
    SOME ((6.121511, 4.784063, 16.631683, 4.318258, 13.246773), (0.062549, 0.784031, 8.751391, 34.489983, 0.784031), 0.883099) (* 46: Pd *),
    SOME ((6.073874, 17.155437, 4.173344, 0.852238, 17.988686), (0.055333, 7.896512, 28.443739, 110.376106, 0.716809), 0.756603) (* 47: Ag *),
    SOME ((6.080986, 18.019468, 4.018197, 1.303510, 17.974669), (0.048990, 7.273646, 29.119284, 95.831207, 0.661231), 0.603504) (* 48: Cd *),
    SOME ((6.196477, 18.816183, 4.050479, 1.638929, 17.962912), (0.042072, 6.695665, 31.009790, 103.284348, 0.610714), 0.333097) (* 49: In *),
    SOME ((19.325171, 6.281571, 4.498866, 1.856934, 17.917318), (6.118104, 0.036915, 32.529045, 95.037186, 0.565651), 0.119024) (* 50: Sn *),
    SOME ((5.394956, 6.549570, 19.650681, 1.827820, 17.867832), (33.326523, 0.030974, 5.564929, 87.130966, 0.523992), ~0.290506) (* 51: Sb *),
    SOME ((6.660302, 6.940756, 19.847015, 1.557175, 17.802427), (33.031654, 0.025750, 5.065547, 84.101616, 0.487660), ~0.806668) (* 52: Te *),
    SOME ((19.884502, 6.736593, 8.110516, 1.170953, 17.548716), (4.628591, 0.027754, 31.849096, 84.406387, 0.463550), ~0.448811) (* 53: I *),
    SOME ((19.978920, 11.774945, 9.332182, 1.244749, 17.737501), (4.143356, 0.010142, 28.796200, 75.280685, 0.413616), ~6.065902) (* 54: Xe *),
    SOME ((17.418674, 8.314444, 10.323193, 1.383834, 19.876251), (0.399828, 0.016872, 25.605827, 233.339676, 3.826915), ~2.322802) (* 55: Cs *),
    SOME ((19.747343, 17.368477, 10.465718, 2.592602, 11.003653), (3.481823, 0.371224, 21.226641, 173.834274, 0.010719), ~5.183497) (* 56: Ba *),
    SOME ((19.966019, 27.329655, 11.018425, 3.086696, 17.335455), (3.197408, 0.003446, 19.955492, 141.381973, 0.341817), ~21.745489) (* 57: La *),
    SOME ((17.355122, 43.988499, 20.546650, 3.130670, 11.353665), (0.328369, 0.002047, 3.088196, 134.907654, 18.832960), ~38.386017) (* 58: Ce *),
    SOME ((21.551311, 17.161730, 11.903859, 2.679103, 9.564197), (2.995675, 0.312491, 17.716705, 152.192825, 0.010468), ~3.871068) (* 59: Pr *),
    SOME ((17.331244, 62.783924, 12.160097, 2.663483, 22.239950), (0.300269, 0.001320, 17.026001, 148.748993, 2.910268), ~57.189842) (* 60: Nd *),
    SOME ((17.286388, 51.560162, 12.478557, 2.675515, 22.960947), (0.286620, 0.001550, 16.223755, 143.984512, 2.796480), ~45.973682) (* 61: Pm *),
    SOME ((23.700363, 23.072214, 12.777782, 2.684217, 17.204367), (2.689539, 0.003491, 15.495437, 139.862473, 0.274536), ~17.452166) (* 62: Sm *),
    SOME ((17.186195, 37.156837, 13.103387, 2.707246, 24.419271), (0.261678, 0.001995, 14.787360, 134.816299, 2.581883), ~31.586687) (* 63: Eu *),
    SOME ((24.898117, 17.104952, 13.222581, 3.266152, 48.995213), (2.435028, 0.246961, 13.996325, 110.863091, 0.001383), ~43.505684) (* 64: Gd *),
    SOME ((25.910013, 32.344139, 13.765117, 2.751404, 17.064405), (2.373912, 0.002034, 13.481969, 125.836510, 0.236916), ~26.851971) (* 65: Tb *),
    SOME ((26.671785, 88.687576, 14.065445, 2.768497, 17.067781), (2.282593, 0.000665, 12.920230, 121.937187, 0.225531), ~83.279831) (* 66: Dy *),
    SOME ((27.150190, 16.999819, 14.059334, 3.386979, 46.546471), (2.169660, 0.215414, 12.213148, 100.506783, 0.001211), ~41.165253) (* 67: Ho *),
    SOME ((28.174887, 82.493271, 14.624002, 2.802756, 17.018515), (2.120995, 0.000640, 11.915256, 114.529938, 0.207519), ~77.135223) (* 68: Er *),
    SOME ((28.925894, 76.173798, 14.904704, 2.814812, 16.998117), (2.046203, 0.000656, 11.465375, 111.411980, 0.199376), ~70.839813) (* 69: Tm *),
    SOME ((29.676760, 65.624069, 15.160854, 2.830288, 16.997850), (1.977630, 0.000720, 11.044622, 108.139153, 0.192110), ~60.313812) (* 70: Yb *),
    SOME ((30.122866, 15.099346, 56.314899, 3.540980, 16.943729), (1.883090, 10.342764, 0.000780, 89.559250, 0.183849), ~51.049416) (* 71: Lu *),
    SOME ((30.617033, 15.145351, 54.933548, 4.096253, 16.896156), (1.795613, 9.934469, 0.000739, 76.189705, 0.175914), ~49.719837) (* 72: Hf *),
    SOME ((31.066359, 15.341823, 49.278297, 4.577665, 16.828321), (1.708732, 9.618455, 0.000760, 66.346199, 0.168002), ~44.119026) (* 73: Ta *),
    SOME ((31.507900, 15.682498, 37.960129, 4.885509, 16.792112), (1.629485, 9.446448, 0.000898, 59.980675, 0.160798), ~32.864574) (* 74: W *),
    SOME ((31.888456, 16.117104, 42.390297, 5.211669, 16.767591), (1.549238, 9.233474, 0.000689, 54.516373, 0.152815), ~37.412682) (* 75: Re *),
    SOME ((32.210297, 16.678440, 48.559906, 5.455839, 16.735533), (1.473531, 9.049695, 0.000519, 50.210201, 0.145771), ~43.677956) (* 76: Os *),
    SOME ((32.004436, 1.975454, 17.070105, 15.939454, 5.990003), (1.353767, 81.014175, 0.128093, 7.661196, 26.659403), 4.018893) (* 77: Ir *),
    SOME ((31.273891, 18.445440, 17.063745, 5.555933, 1.575270), (1.316992, 8.797154, 0.124741, 40.177994, 1.316997), 4.050394) (* 78: Pt *),
    SOME ((16.777390, 19.317156, 32.979683, 5.595453, 10.576854), (0.122737, 8.621570, 1.256902, 38.008820, 0.000601), ~6.279078) (* 79: Au *),
    SOME ((16.839890, 20.023823, 28.428564, 5.881564, 4.714706), (0.115905, 8.256927, 1.195250, 39.247227, 1.195250), 4.076478) (* 80: Hg *),
    SOME ((16.630795, 19.386616, 32.808571, 1.747191, 6.356862), (0.110704, 7.181401, 1.119730, 90.660263, 26.014978), 4.066939) (* 81: Tl *),
    SOME ((16.419567, 32.738590, 6.530247, 2.342742, 19.916475), (0.105499, 1.055049, 25.025890, 80.906593, 6.664449), 4.049824) (* 82: Pb *),
    SOME ((16.282274, 32.725136, 6.678302, 2.694750, 20.576559), (0.101180, 1.002287, 25.714146, 77.057549, 6.291882), 4.040914) (* 83: Bi *),
    SOME ((16.289164, 32.807171, 21.095163, 2.505901, 7.254589), (0.098121, 0.966265, 6.046622, 76.598068, 28.096128), 4.046556) (* 84: Po *),
    SOME ((16.011461, 32.615547, 8.113899, 2.884082, 21.377867), (0.092639, 0.904416, 26.543257, 68.372963, 5.499512), 3.995684) (* 85: At *),
    SOME ((16.070229, 32.641106, 21.489658, 2.299218, 9.480184), (0.090437, 0.876409, 5.239687, 69.188477, 27.632641), 4.020977) (* 86: Rn *),
    SOME ((16.007385, 32.663830, 21.594351, 1.598497, 11.121192), (0.087031, 0.840187, 4.954467, 199.805801, 26.905106), 4.003472) (* 87: Fr *),
    SOME ((32.563690, 21.396671, 11.298093, 2.834688, 15.914965), (0.801980, 4.590666, 22.758972, 160.404388, 0.083544), 3.981773) (* 88: Ra *),
    SOME ((15.914053, 32.535042, 21.553976, 11.433394, 3.612409), (0.080511, 0.770669, 4.352206, 21.381622, 130.500748), 3.939212) (* 89: Ac *),
    SOME ((15.784024, 32.454899, 21.849222, 4.239077, 11.736191), (0.077067, 0.735137, 4.097976, 109.464111, 20.512138), 3.922533) (* 90: Th *),
    SOME ((32.740208, 21.973675, 12.957398, 3.683832, 15.744058), (0.709545, 4.050881, 19.231543, 117.255005, 0.074040), 3.886066) (* 91: Pa *),
    SOME ((15.679275, 32.824306, 13.660459, 3.687261, 22.279434), (0.071206, 0.681177, 18.236156, 112.500038, 3.930325), 3.854444) (* 92: U *),
    SOME ((32.999901, 22.638077, 14.219973, 3.672950, 15.683245), (0.657086, 3.854918, 17.435474, 109.464485, 0.068033), 3.769391) (* 93: Np *),
    SOME ((33.281178, 23.148544, 15.153755, 3.031492, 15.704215), (0.634999, 3.856168, 16.849735, 121.292038, 0.064857), 3.664200) (* 94: Pu *),
    SOME ((33.435162, 23.657259, 15.576339, 3.027023, 15.746100), (0.612785, 3.792942, 16.195778, 117.757004, 0.061755), 3.541160) (* 95: Am *),
    SOME ((15.804837, 33.480801, 24.150198, 3.655563, 15.499866), (0.058619, 0.590160, 3.674720, 100.736191, 15.408296), 3.390840) (* 96: Cm *),
    SOME ((15.889072, 33.625286, 24.710381, 3.707139, 15.839268), (0.055503, 0.569571, 3.615472, 97.694786, 14.754303), 3.213169) (* 97: Bk *),
    SOME ((33.794075, 25.467693, 16.048487, 3.657525, 16.008982), (0.550447, 3.581973, 14.357388, 96.064972, 0.052450), 3.005326) (* 98: Cf *)
  ]

  fun atomicScatteringFactor (z : int, s : real) : real =
    if z >= 1 andalso z < Vector.length wkTable then
      case Vector.sub (wkTable, z) of
        SOME ((a1, a2, a3, a4, a5), (b1, b2, b3, b4, b5), c) =>
          let val s2 = s * s
          in
            a1 * Math.exp (~b1 * s2)
            + a2 * Math.exp (~b2 * s2)
            + a3 * Math.exp (~b3 * s2)
            + a4 * Math.exp (~b4 * s2)
            + a5 * Math.exp (~b5 * s2)
            + c
          end
      | NONE => Real.fromInt z * Math.exp (~2.0 * s * s)
    else Real.fromInt z * Math.exp (~2.0 * s * s)

  fun powderXrd {wavelength : real, twoThetaMin : real, twoThetaMax : real, step : real, fwhm : real}
                (cryst : crystal) : {
    twoTheta : real vector,
    intensity : real vector,
    reflections : {h : int, k : int, l : int, twoTheta : real, intensity : real} list
  } =
    let
      val () =
        if not (Real.isFinite wavelength) orelse wavelength <= 0.0 then
          ChemError.fail (ChemError.Symmetry, "CRYS-XRD-WL",
            "XRD wavelength must be finite and positive")
        else if not (Real.isFinite twoThetaMin) orelse not (Real.isFinite twoThetaMax)
                orelse twoThetaMin < 0.0 orelse twoThetaMax > 180.0
                orelse twoThetaMin >= twoThetaMax then
          ChemError.fail (ChemError.Symmetry, "CRYS-XRD-RANGE",
            "XRD 2-theta range must satisfy 0 <= twoThetaMin < twoThetaMax <= 180")
        else if not (Real.isFinite step) orelse step <= 0.0 then
          ChemError.fail (ChemError.Symmetry, "CRYS-XRD-STEP",
            "XRD step must be finite and positive")
        else if not (Real.isFinite fwhm) orelse fwhm <= 0.0 then
          ChemError.fail (ChemError.Symmetry, "CRYS-XRD-FWHM",
            "XRD fwhm must be finite and positive")
        else ()
      val cell = #cell cryst
      val rc = reciprocalCell cell
      val aStar = #aStar rc
      val bStar = #bStar rc
      val cStar = #cStar rc
      val thetaMaxRad = degToRad (twoThetaMax * 0.5)
      val sMax = Math.sin thetaMaxRad / wavelength
      val gMax = 2.0 * sMax
      val hMax = Real.floor (Geom3d.norm3 (#a cell) * gMax) + 1
      val kMax = Real.floor (Geom3d.norm3 (#b cell) * gMax) + 1
      val lMax = Real.floor (Geom3d.norm3 (#c cell) * gMax) + 1

      val nGridReal = (twoThetaMax - twoThetaMin) / step
      val () =
        if not (Real.isFinite nGridReal) orelse nGridReal > 1000000.0 then
          ChemError.fail (ChemError.LimitExceeded, "CRYS-XRD-GRID",
            "XRD grid point count exceeds limit")
        else ()
      val nGrid = Real.floor nGridReal + 1
      val ttVec = Vector.tabulate (nGrid, fn i => twoThetaMin + Real.fromInt i * step)
      val nSites = Vector.length (#sites cryst)
    in
      if nSites = 0 then
        {
          twoTheta = ttVec,
          intensity = Vector.tabulate (nGrid, fn _ => 0.0),
          reflections = []
        }
      else
        let
          val twoPi = 2.0 * Math.pi
          val gMaxSq = gMax * gMax
          val sigma = fwhm / (2.0 * Math.sqrt (2.0 * Math.ln 2.0))
          val invTwoSigmaSq = 1.0 / (2.0 * sigma * sigma)
          val pattern = Array.array (nGrid, 0.0)
          val rawRefs = ref ([] : {h : int, k : int, l : int, twoTheta : real, intensity : real} list)

          fun addGaussian (ttPeak, peakI) =
            let
              val halfWin = 5.0 * fwhm
              val iLo = Int.max (0, Real.floor ((ttPeak - halfWin - twoThetaMin) / step))
              val iHi = Int.min (nGrid - 1, Real.ceil ((ttPeak + halfWin - twoThetaMin) / step))
              fun go idx =
                if idx > iHi then ()
                else
                  let
                    val d = Vector.sub (ttVec, idx) - ttPeak
                    val gVal = peakI * Math.exp (~(d * d) * invTwoSigmaSq)
                  in
                    Array.update (pattern, idx, Array.sub (pattern, idx) + gVal);
                    go (idx + 1)
                  end
            in
              go iLo
            end

          fun evalHkl (h, k, l) =
            if h = 0 andalso k = 0 andalso l = 0 then ()
            else
              let
                val rh = Real.fromInt h
                val rk = Real.fromInt k
                val rl = Real.fromInt l
                val gx = rh * #dx aStar + rk * #dx bStar + rl * #dx cStar
                val gy = rh * #dy aStar + rk * #dy bStar + rl * #dy cStar
                val gz = rh * #dz aStar + rk * #dz bStar + rl * #dz cStar
                val gSq = gx * gx + gy * gy + gz * gz
              in
                if gSq <= 1.0e~16 orelse gSq > gMaxSq then ()
                else
                  let
                    val gMag = Math.sqrt gSq
                    val s = 0.5 * gMag
                    val sinTheta = wavelength * s
                  in
                    if sinTheta <= 1.0e~12 orelse sinTheta > 1.0 then ()
                    else
                      let
                        val theta = Math.asin (Real.min (1.0, sinTheta))
                        val twoTheta = radToDeg (2.0 * theta)
                      in
                        if twoTheta < twoThetaMin orelse twoTheta > twoThetaMax then ()
                        else
                          let
                            fun sumStruct (idx, reAcc, imAcc) =
                              if idx >= nSites then (reAcc, imAcc)
                              else
                                let
                                  val st = Vector.sub (#sites cryst, idx)
                                  val (u, v, w) = #frac st
                                  val phase = twoPi * (rh * u + rk * v + rl * w)
                                  val fj = #occupancy st * atomicScatteringFactor (#atomicNum st, s)
                                in
                                  sumStruct (idx + 1,
                                    reAcc + fj * Math.cos phase,
                                    imAcc + fj * Math.sin phase)
                                end
                            val (fRe, fIm) = sumStruct (0, 0.0, 0.0)
                            val fSq = fRe * fRe + fIm * fIm
                          in
                            if fSq <= 1.0e~10 then ()
                            else
                              let
                                val cosTheta = Math.cos theta
                                val cos2Theta = Math.cos (2.0 * theta)
                                val denom = sinTheta * sinTheta * Real.max (1.0e~8, cosTheta)
                                val lp = (1.0 + cos2Theta * cos2Theta) / denom
                                val reflI = fSq * lp
                              in
                                addGaussian (twoTheta, reflI);
                                rawRefs := {h = h, k = k, l = l, twoTheta = twoTheta, intensity = reflI} :: !rawRefs
                              end
                          end
                      end
                  end
              end

          fun loopH h =
            if h > hMax then ()
            else
              let
                fun loopK k =
                  if k > kMax then ()
                  else
                    let
                      fun loopL l =
                        if l > lMax then ()
                        else (evalHkl (h, k, l); loopL (l + 1))
                    in
                      loopL (~lMax);
                      loopK (k + 1)
                    end
              in
                loopK (~kMax);
                loopH (h + 1)
              end

          val () = loopH (~hMax)

          (* Group reflections with identical 2-theta (within 1e-4 deg) *)
          val sortedRaw =
            ListSort.sort (fn (r1, r2) =>
              Real.compare (#twoTheta r1, #twoTheta r2)) (!rawRefs)

          fun preferRep (r1 : {h : int, k : int, l : int, twoTheta : real, intensity : real},
                         r2 : {h : int, k : int, l : int, twoTheta : real, intensity : real}) =
            let
              fun score r =
                (if #h r >= 0 andalso #k r >= 0 andalso #l r >= 0 then 1 else 0,
                 #h r, #k r, #l r)
              val (p1, h1, k1, l1) = score r1
              val (p2, h2, k2, l2) = score r2
            in
              if p1 <> p2 then p1 > p2
              else if h1 <> h2 then h1 > h2
              else if k1 <> k2 then k1 > k2
              else l1 > l2
            end

          fun mergeRefs ([], acc) = List.rev acc
            | mergeRefs (r :: rs, []) = mergeRefs (rs, [r])
            | mergeRefs (r :: rs, cur :: rest) =
                if Real.abs (#twoTheta r - #twoTheta cur) <= 1.0e~4 then
                  let
                    val rep = if preferRep (r, cur) then r else cur
                    val merged = {
                      h = #h rep, k = #k rep, l = #l rep,
                      twoTheta = #twoTheta cur,
                      intensity = #intensity cur + #intensity r
                    }
                  in
                    mergeRefs (rs, merged :: rest)
                  end
                else mergeRefs (rs, r :: cur :: rest)

          val mergedRefs = mergeRefs (sortedRaw, [])
          val maxPat =
            let
              fun go (i, m) =
                if i >= nGrid then m
                else go (i + 1, Real.max (m, Array.sub (pattern, i)))
            in
              go (0, 0.0)
            end
          val maxRef =
            List.foldl (fn (r, m) => Real.max (m, #intensity r)) 0.0 mergedRefs
          val normRefs =
            if maxRef <= 1.0e~12 then []
            else
              let val scale = 100.0 / maxRef
              in
                List.mapPartial (fn r =>
                  let val sc = #intensity r * scale
                  in
                    if sc >= 1.0e~4 then
                      SOME {h = #h r, k = #k r, l = #l r, twoTheta = #twoTheta r, intensity = sc}
                    else NONE
                  end) mergedRefs
              end
          val normPattern =
            if maxPat <= 1.0e~12 then
              Vector.tabulate (nGrid, fn _ => 0.0)
            else
              let val scale = 100.0 / maxPat
              in Vector.tabulate (nGrid, fn i => Array.sub (pattern, i) * scale)
              end
        in
          {
            twoTheta = ttVec,
            intensity = normPattern,
            reflections = normRefs
          }
        end
    end
end
