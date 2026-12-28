(* Publication-grade 2D skeletal chemical depiction over Draw, SvgDraw, and VizFigure.

   Implements: CHEM_DEPICT *)
structure ChemDepict :> CHEM_DEPICT =
struct
  structure G2 = Geom2d
  structure P = DrawPath

  type highlight = {
    atoms : (int * Color.t) list,
    bonds : (int * Color.t) list,
    haloRadiusPt : real
  }

  type options = {
    widthPt : real,
    heightPt : real,
    theme : ChemDrawTheme.t,
    kekule : bool,
    showExplicitH : bool,
    showAtomIndices : bool,
    atomLabels : (int * string) list,
    highlight : highlight option
  }

  val defaultOptions : options = {
    widthPt = 320.0,
    heightPt = 240.0,
    theme = ChemDrawTheme.rdkitLight,
    kekule = false,
    showExplicitH = false,
    showAtomIndices = false,
    atomLabels = [],
    highlight = NONE
  }

  val maxCanvasDimPt : real = 100000.0
  val maxGridCols : int = 64
  val maxGridCells : int = 1024
  val maxGridDimPt : real = 32768.0

  fun clampDim (x : real, fallback : real) : real =
    if Real.isFinite x andalso x >= 8.0 then Real.min (maxCanvasDimPt, x)
    else fallback

  fun safePad (x : real) : real =
    if Real.isFinite x andalso x >= 0.0 then Real.min (500.0, x) else 14.0

  fun sanitizeMetric (x : real, lo : real, hi : real, fallback : real) : real =
    if Real.isFinite x andalso x > 0.0 then Real.max (lo, Real.min (hi, x))
    else fallback

  fun intToAscii (k : int) : string =
    String.map (fn #"~" => #"-" | c => c) (Int.toString k)

  fun intInfToAscii (k : IntInf.int) : string =
    String.map (fn #"~" => #"-" | c => c) (IntInf.toString k)

  (* ---- Molecule Preparation (Sanitize, Kekulize, 2D Conformer) ---- *)

  fun fallbackCircleCoords (n : int) : G2.point vector =
    if n <= 0 then Vector.fromList []
    else if n = 1 then Vector.fromList [G2.origin]
    else
      let
        val fnR = Real.fromInt n
        val r = Real.max (1.5, 1.5 / (2.0 * Math.sin (Math.pi / fnR)))
        val step = 2.0 * Math.pi / fnR
      in
        Vector.tabulate (n, fn i =>
          let val ang = Real.fromInt i * step
          in G2.pt (r * Math.cos ang, r * Math.sin ang) end)
      end

  fun findValid2dConformer (mol : ChemMol.t, n : int) : ChemMol.conformer option =
    List.find (fn c =>
      not (#is3d c)
      andalso Vector.length (#coords c) = n
      andalso Vector.all (fn p => Real.isFinite (#x p) andalso Real.isFinite (#y p)) (#coords c))
      (ChemMol.conformers mol)

  fun ensurePrepared (kekule : bool, mol : ChemMol.t) : ChemMol.t * G2.point vector =
    let
      val n = ChemMol.atomCount mol
    in
      if n = 0 then (mol, Vector.fromList [])
      else
        let
          val sanMol =
            case ChemMol.sanitizeState mol of
              ChemMol.Sanitized _ => mol
            | ChemMol.Unsanitized =>
                (ChemPerceive.sanitize ChemPerceive.defaultOptions mol
                 handle ChemError.Error _ => mol
                      | Overflow => mol)
          val molWith2d =
            case findValid2dConformer (sanMol, n) of
              SOME _ => sanMol
            | NONE =>
                (ChemCoord2d.add2dConformer sanMol
                 handle ChemError.Error _ => sanMol
                      | Overflow => sanMol)
          val kekMol =
            if kekule then
              let
                val m = ChemMol.bondCount molWith2d
                fun hasArom i =
                  if i >= m then false
                  else if #order (ChemMol.bond (molWith2d, i)) = ChemMol.Aromatic then true
                  else hasArom (i + 1)
              in
                if hasArom 0 then
                  (ChemPerceive.kekulize {clearAromaticFlags = false} molWith2d
                   handle ChemError.Error _ => molWith2d
                        | Overflow => molWith2d)
                else molWith2d
              end
            else molWith2d
          val rawPts =
            case findValid2dConformer (kekMol, n) of
              SOME c => Vector.map (fn p => G2.pt (#x p, #y p)) (#coords c)
            | NONE =>
                (ChemCoord2d.compute2dCoords kekMol
                 handle ChemError.Error _ => fallbackCircleCoords n
                      | Overflow => fallbackCircleCoords n)
          val pts =
            if Vector.length rawPts = n andalso Vector.all G2.isFinitePoint rawPts
            then rawPts
            else fallbackCircleCoords n
        in
          (kekMol, pts)
        end
    end

  (* ---- Lookup & Overflow-Safe Span Helpers ---- *)

  fun isWeightedOrWavy (d : ChemMol.bond_dir) : bool =
    d = ChemMol.DirWedge orelse d = ChemMol.DirHash orelse d = ChemMol.DirWavy

  type pts_span = {
    cx : real,
    cy : real,
    halfW : real,
    halfH : real
  }

  datatype scale_policy =
      AutoScale
    | MaxScale of real

  fun measurePointsSpan (pts : G2.point list) : pts_span =
    let
      fun init [] = NONE
        | init (p :: rest) =
            if G2.isFinitePoint p then SOME (p, rest) else init rest
    in
      case init pts of
        NONE => {cx = 0.0, cy = 0.0, halfW = 0.0, halfH = 0.0}
      | SOME (p0, rest) =>
          let
            fun loop ([], minX, minY, maxX, maxY) =
                  {
                    cx = 0.5 * minX + 0.5 * maxX,
                    cy = 0.5 * minY + 0.5 * maxY,
                    halfW = 0.5 * maxX - 0.5 * minX,
                    halfH = 0.5 * maxY - 0.5 * minY
                  }
              | loop (p :: tl, minX, minY, maxX, maxY) =
                  if G2.isFinitePoint p then
                    loop (tl,
                      Real.min (minX, #x p), Real.min (minY, #y p),
                      Real.max (maxX, #x p), Real.max (maxY, #y p))
                  else
                    loop (tl, minX, minY, maxX, maxY)
          in
            loop (rest, #x p0, #y p0, #x p0, #y p0)
          end
    end

  fun measureMolSpan (pts : G2.point vector) : pts_span =
    let
      val n = Vector.length pts
      fun firstFinite i =
        if i >= n then NONE
        else
          let val p = Vector.sub (pts, i)
          in if G2.isFinitePoint p then SOME (i, p) else firstFinite (i + 1) end
    in
      case firstFinite 0 of
        NONE => {cx = 0.0, cy = 0.0, halfW = 0.0, halfH = 0.0}
      | SOME (i0, p0) =>
          let
            fun loop (i, minX, minY, maxX, maxY) =
              if i >= n then
                {
                  cx = 0.5 * minX + 0.5 * maxX,
                  cy = 0.5 * minY + 0.5 * maxY,
                  halfW = 0.5 * maxX - 0.5 * minX,
                  halfH = 0.5 * maxY - 0.5 * minY
                }
              else
                let val p = Vector.sub (pts, i)
                in
                  if G2.isFinitePoint p then
                    loop (i + 1,
                      Real.min (minX, #x p), Real.min (minY, #y p),
                      Real.max (maxX, #x p), Real.max (maxY, #y p))
                  else
                    loop (i + 1, minX, minY, maxX, maxY)
                end
          in
            loop (i0 + 1, #x p0, #y p0, #x p0, #y p0)
          end
    end

  fun medianBondLenVec (mol : ChemMol.t, pts : G2.point vector, defaultVal : real) : real =
    let
      val m = ChemMol.bondCount mol
      fun collect (i, acc) =
        if i >= m then acc
        else
          let
            val bd = ChemMol.bond (mol, i)
            val d = G2.dist (Vector.sub (pts, #src bd), Vector.sub (pts, #dst bd))
          in
            if Real.isFinite d andalso d > 1.0e~6 then collect (i + 1, d :: acc)
            else collect (i + 1, acc)
          end
      val lens = ListSort.sort Real.compare (collect (0, []))
      val k = List.length lens
    in
      if k = 0 then defaultVal
      else List.nth (lens, k div 2)
    end

  (* ---- Core Scene Builder inside a Target Rectangle ---- *)

  fun buildPreparedMolNodesInRect (book : FontBook.t, opts : options,
                                   mol : ChemMol.t, pts : G2.point vector,
                                   rect : G2.box, scalePolicy : scale_policy)
                                  : Draw.node list =
    let
      val theme = #theme opts
      val n = ChemMol.atomCount mol
      val m = ChemMol.bondCount mol
    in
      if n = 0 then []
      else
        let
          val hlAtoms = case #highlight opts of SOME h => #atoms h | NONE => []
          val hlBonds = case #highlight opts of SOME h => #bonds h | NONE => []
          val haloR =
            case #highlight opts of
              SOME h => sanitizeMetric (#haloRadiusPt h, 2.0, 128.0, 8.0)
            | NONE => 8.0
          val customLabels = #atomLabels opts

          (* O(1) dense lookup tables with leftmost-entry-wins semantics *)
          val hlAtomArr : Color.t option array = Array.array (n, NONE)
          val () = List.app (fn (a, col) =>
            if a >= 0 andalso a < n andalso not (Option.isSome (Array.sub (hlAtomArr, a)))
            then Array.update (hlAtomArr, a, SOME col)
            else ()) hlAtoms

          val hlBondArr : Color.t option array = Array.array (m, NONE)
          val () = List.app (fn (b, col) =>
            if b >= 0 andalso b < m andalso not (Option.isSome (Array.sub (hlBondArr, b)))
            then Array.update (hlBondArr, b, SOME col)
            else ()) hlBonds

          val customLabelArr : string option array = Array.array (n, NONE)
          val () = List.app (fn (a, lbl) =>
            if a >= 0 andalso a < n andalso not (Option.isSome (Array.sub (customLabelArr, a)))
            then Array.update (customLabelArr, a, SOME lbl)
            else ()) customLabels

          (* Determine suppressible explicit hydrogens without renumbering indices *)
          val visibleAtom = Array.array (n, true)
          val suppressedH = Array.array (n, 0)
          val () =
            if #showExplicitH opts then ()
            else
              let
                fun checkAtom a =
                  if a >= n then ()
                  else
                    let val at = ChemMol.atom (mol, a)
                    in
                      if #atomicNum at = 1 andalso #formalCharge at = 0
                         andalso not (Option.isSome (#isotope at))
                         andalso #radicals at = 0
                         andalso not (Option.isSome (#atomMap at))
                         andalso not (Option.isSome (Array.sub (customLabelArr, a)))
                         andalso not (Option.isSome (Array.sub (hlAtomArr, a)))
                      then
                        case ChemMol.neighbors (mol, a) of
                          [(nbr, b)] =>
                            let
                              val bd = ChemMol.bond (mol, b)
                              val nAt = ChemMol.atom (mol, nbr)
                            in
                              if #atomicNum nAt <> 1
                                 andalso not (isWeightedOrWavy (#dir bd))
                                 andalso not (Option.isSome (Array.sub (hlBondArr, b)))
                              then (
                                Array.update (visibleAtom, a, false);
                                Array.update (suppressedH, nbr, Array.sub (suppressedH, nbr) + 1)
                              )
                              else ()
                            end
                        | _ => ()
                      else ();
                      checkAtom (a + 1)
                    end
              in
                checkAtom 0
              end

          (* Compute visible bounding span overflow-safely for tight framing *)
          val visPtsList =
            let
              fun loop (i, acc) =
                if i >= n then acc
                else if Array.sub (visibleAtom, i) then loop (i + 1, Vector.sub (pts, i) :: acc)
                else loop (i + 1, acc)
              val res = loop (0, [])
            in
              if List.null res then List.tabulate (n, fn i => Vector.sub (pts, i)) else res
            end
          val visSpan = measurePointsSpan visPtsList
          val rawSpan = Real.max (#halfW visSpan, #halfH visSpan)

          val boxW = Real.max (4.0, #maxX rect - #minX rect)
          val boxH = Real.max (4.0, #maxY rect - #minY rect)
          val rectCx = 0.5 * #minX rect + 0.5 * #maxX rect
          val rectCy = 0.5 * #minY rect + 0.5 * #maxY rect

          val (screenPts, renderedBondLenPt) =
            if not (Real.isFinite rawSpan) orelse rawSpan <= 1.0e~12 then
              (Vector.tabulate (n, fn _ => G2.pt (rectCx, rectCy)), 24.0)
            else
              let
                val halfCx = 0.5 * #cx visSpan
                val halfCy = 0.5 * #cy visSpan
                val uPts =
                  Vector.tabulate (n, fn i =>
                    let val p = Vector.sub (pts, i)
                    in
                      G2.pt ((0.5 * #x p - halfCx) / rawSpan,
                             (0.5 * #y p - halfCy) / rawSpan)
                    end)
                val medLenU = medianBondLenVec (mol, uPts, 0.5)
                val wU = Real.max (0.25, #halfW visSpan / rawSpan)
                val hU = Real.max (0.25, #halfH visSpan / rawSpan)
                val fitScaleU = Real.min (boxW / wU, boxH / hU)
                val maxPtPerBond = 32.0
                val bondCapScaleU =
                  if medLenU > 1.0e~6 then maxPtPerBond / medLenU else fitScaleU
                val autoScaleU = Real.min (fitScaleU, bondCapScaleU)
                val sU =
                  case scalePolicy of
                    AutoScale => autoScaleU
                  | MaxScale s =>
                      let val cand = 2.0 * rawSpan * s
                      in
                        if Real.isFinite cand andalso cand > 0.0
                        then Real.min (fitScaleU, cand)
                        else autoScaleU
                      end
                val sPts =
                  Vector.tabulate (n, fn i =>
                    let val u = Vector.sub (uPts, i)
                    in
                      G2.pt (rectCx + #x u * sU, rectCy - #y u * sU)
                    end)
              in
                (sPts, Real.max (4.0, medLenU * sU))
              end

          (* Ring info for inner-ring double/aromatic bond offsets *)
          val ri =
            case ChemMol.ringInfo mol of
              SOME r => r
            | NONE =>
                (ChemPerceive.perceiveRings ChemLimits.defaults mol
                 handle ChemError.Error _ =>
                   {sssr = [], relevantCycles = [],
                    atomRingMembership = Vector.tabulate (n, fn _ => false),
                    bondRingMembership = Vector.tabulate (m, fn _ => false)})

          val allRings =
            if not (List.null (#relevantCycles ri)) then #relevantCycles ri
            else #sssr ri

          fun ringCentroid (atoms : int list) : G2.point =
            let
              val (sx, sy, cnt) =
                List.foldl (fn (a, (ax, ay, k)) =>
                  if a >= 0 andalso a < n then
                    let val p = Vector.sub (screenPts, a)
                    in (ax + #x p, ay + #y p, k + 1) end
                  else (ax, ay, k)) (0.0, 0.0, 0) atoms
            in
              if cnt = 0 then G2.origin
              else
                let val inv = 1.0 / Real.fromInt cnt
                in G2.pt (sx * inv, sy * inv) end
            end

          fun isRingAromatic (atoms : int list) : bool =
            not (List.null atoms)
            andalso List.all (fn a => a >= 0 andalso a < n andalso #aromatic (ChemMol.atom (mol, a))) atoms

          val bondRingCentroid : G2.point option array = Array.array (m, NONE)
          val bondRingScore : int array = Array.array (m, 1000000)
          val () = List.app (fn {atoms, bonds} =>
            if List.null atoms then ()
            else
              let
                val sz = List.length atoms
                val score = (if isRingAromatic atoms then 0 else 100) + sz
                val c = ringCentroid atoms
              in
                List.app (fn b =>
                  if b >= 0 andalso b < m andalso score < Array.sub (bondRingScore, b) then (
                    Array.update (bondRingScore, b, score);
                    Array.update (bondRingCentroid, b, SOME c)
                  ) else ()) bonds
              end) allRings

          (* Compute atom labels and text orientation *)
          fun visibleNeighbors (a : int) : int list =
            List.foldr (fn ((nbr, _), acc) =>
              if Array.sub (visibleAtom, nbr) then nbr :: acc else acc)
              [] (ChemMol.neighbors (mol, a))

          fun formatLabel (a : int) : string option =
            let
              val at = ChemMol.atom (mol, a)
              val visNbrs = visibleNeighbors a
              val visDeg = List.length visNbrs
              val impH = IntInf.fromInt (Int.max (0, #implicitH at))
              val expH = IntInf.fromInt (Int.max (0, #explicitH at))
              val supH = IntInf.fromInt (Int.max (0, Array.sub (suppressedH, a)))
              val effH = IntInf.+ (IntInf.+ (impH, expH), supH)
              val hasSpecial =
                #formalCharge at <> 0
                orelse (case #isotope at of SOME iso => iso > 0 | NONE => false)
                orelse #radicals at > 0
                orelse Option.isSome (#atomMap at)
              val isTerminalMethyl =
                #atomicNum at = 6 andalso visDeg = 1
                andalso effH = IntInf.fromInt 3
                andalso not (#aromatic at) andalso not hasSpecial
              val needsSym =
                case Array.sub (customLabelArr, a) of
                  SOME _ => true
                | NONE =>
                    #atomicNum at <> 6
                    orelse hasSpecial
                    orelse visDeg = 0
                    orelse isTerminalMethyl
            in
              case Array.sub (customLabelArr, a) of
                SOME lbl => SOME lbl
              | NONE =>
                  if not needsSym then
                    if #showAtomIndices opts then SOME (intToAscii a)
                    else NONE
                  else
                    let
                      val sym = ChemElement.symbol (#atomicNum at)
                      val isoStr =
                        case #isotope at of
                          SOME iso => if iso > 0 then intToAscii iso else ""
                        | NONE => ""
                      val hStr =
                        if #atomicNum at = 1 orelse IntInf.<= (effH, IntInf.fromInt 0) then ""
                        else if effH = IntInf.fromInt 1 then "H"
                        else "H" ^ intInfToAscii effH
                      (* Put H on the left if all visible neighbors are to the right and no isotope prefix *)
                      val hOnLeft =
                        if hStr = "" orelse isoStr <> "" orelse visDeg = 0 then false
                        else
                          let
                            val pa = Vector.sub (screenPts, a)
                            val sumDx = List.foldl (fn (nb, acc) =>
                              acc + (#x (Vector.sub (screenPts, nb)) - #x pa)) 0.0 visNbrs
                            val avgDx = sumDx / Real.fromInt visDeg
                          in
                            avgDx > 0.25 * renderedBondLenPt
                          end
                      val chg = #formalCharge at
                      val chgStr =
                        if chg = 0 then ""
                        else if chg = 1 then "+"
                        else if chg = ~1 then "-"
                        else if chg > 1 then intToAscii chg ^ "+"
                        else intInfToAscii (IntInf.~ (IntInf.fromInt chg)) ^ "-"
                      val radStr =
                        if #radicals at > 0 then
                          CharVector.tabulate (Int.min (4, #radicals at), fn _ => #".")
                        else ""
                      val mapStr =
                        case #atomMap at of
                          SOME mp => ":" ^ intToAscii mp
                        | NONE => ""
                      val idxStr =
                        if #showAtomIndices opts then "[" ^ intToAscii a ^ "]" else ""
                      val core =
                        if hOnLeft then hStr ^ sym
                        else isoStr ^ sym ^ hStr
                    in
                      SOME (core ^ chgStr ^ radStr ^ mapStr ^ idxStr)
                    end
            end

          val labelArr = Array.tabulate (n, fn a =>
            if Array.sub (visibleAtom, a) then formatLabel a else NONE)

          val fontSize = sanitizeMetric (#fontSizePt theme, 5.0, 72.0, 10.0)
          val layoutParaArr = Array.tabulate (n, fn a =>
            case Array.sub (labelArr, a) of
              NONE => NONE
            | SOME txt =>
                if txt = "" then NONE
                else
                  let
                    val p = FontLayout.layoutParagraph {
                      book = book,
                      typeface = #typeface theme,
                      sizePt = fontSize,
                      maxWidthPt = NONE,
                      lineHeightFactor = 1.0,
                      baseDir = FontBidi.DirLtr,
                      wrap = FontLayout.NoWrap,
                      align = FontLayout.AlignLeft,
                      tabularNums = true
                    } txt
                  in
                    SOME p
                  end)

          val bondW = sanitizeMetric (#bondWidthPt theme, 0.3, 12.0, 1.0)
          val dblOff = sanitizeMetric (#doubleBondOffsetPt theme, 1.0, 24.0, 2.6)
          val wedgeW = sanitizeMetric (#wedgeWidthPt theme, 1.5, 32.0, 4.2)
          val bondCol = #bondColor theme

          fun segNode (p0 : G2.point, p1 : G2.point, w : real, dash : real list, col : Color.t) : Draw.node =
            Draw.Stroke {
              contours = [[G2.SegLine (p0, p1)]],
              style = {widthPt = w, cap = P.CapRound, join = P.JoinRound, dash = dash, dashOffset = 0.0},
              paint = Draw.Solid col
            }

          fun unitPerp (p0 : G2.point, p1 : G2.point) : G2.vec =
            let
              val d = G2.subPt (p1, p0)
              val len = G2.norm d
            in
              if not (Real.isFinite len) orelse len <= 1.0e~9 then G2.vec (0.0, 1.0)
              else G2.vec (~(#dy d) / len, #dx d / len)
            end

          fun inwardPerp (b : int, p0 : G2.point, p1 : G2.point) : G2.vec =
            let
              val nrm = unitPerp (p0, p1)
              val mid = G2.lerpPt 0.5 (p0, p1)
            in
              case Array.sub (bondRingCentroid, b) of
                SOME c =>
                  let val toC = G2.subPt (c, mid)
                  in if G2.dot (nrm, toC) >= 0.0 then nrm else G2.negVec nrm end
              | NONE => nrm
            end

          fun bondColorFor (b : int, bd : ChemMol.bond) : Color.t =
            case Array.sub (hlBondArr, b) of
              SOME c => c
            | NONE =>
                if #colorByElement theme then
                  let
                    val z1 = #atomicNum (ChemMol.atom (mol, #src bd))
                    val z2 = #atomicNum (ChemMol.atom (mol, #dst bd))
                  in
                    if z1 = z2 then ChemDrawTheme.elementColor theme z1
                    else bondCol
                  end
                else bondCol

          (* 1. Highlight halos & bond underlays (deduplicated via dense arrays) *)
          val hlBondNodes =
            let
              fun collect (b, acc) =
                if b >= m then List.rev acc
                else
                  case Array.sub (hlBondArr, b) of
                    NONE => collect (b + 1, acc)
                  | SOME col =>
                      let
                        val bd = ChemMol.bond (mol, b)
                        val u = #src bd
                        val v = #dst bd
                      in
                        if not (Array.sub (visibleAtom, u))
                           orelse not (Array.sub (visibleAtom, v))
                        then collect (b + 1, acc)
                        else
                          let
                            val p0 = Vector.sub (screenPts, u)
                            val p1 = Vector.sub (screenPts, v)
                            val len = G2.dist (p0, p1)
                          in
                            if not (Real.isFinite len) orelse len <= 1.0e~6 then
                              collect (b + 1, acc)
                            else
                              let
                                val nd = segNode (p0, p1,
                                  Real.max (bondW * 4.5, haloR * 0.9),
                                  [],
                                  Color.withAlpha 0.45 col)
                              in
                                collect (b + 1, nd :: acc)
                              end
                          end
                      end
            in
              collect (0, [])
            end

          val hlAtomNodes =
            let
              fun collect (a, acc) =
                if a >= n then List.rev acc
                else
                  case Array.sub (hlAtomArr, a) of
                    NONE => collect (a + 1, acc)
                  | SOME col =>
                      if not (Array.sub (visibleAtom, a)) then collect (a + 1, acc)
                      else
                        let
                          val nd = Draw.Fill {
                            contours = P.circle (Vector.sub (screenPts, a), haloR),
                            rule = Draw.NonZero,
                            paint = Draw.Solid (Color.withAlpha 0.45 col)
                          }
                        in
                          collect (a + 1, nd :: acc)
                        end
            in
              collect (0, [])
            end

          (* 2. Bond geometry *)
          fun emitBond (b : int) : Draw.node option =
            let
              val bd = ChemMol.bond (mol, b)
              val u = #src bd
              val v = #dst bd
            in
              if not (Array.sub (visibleAtom, u)) orelse not (Array.sub (visibleAtom, v)) then NONE
              else
                let
                  val p0 = Vector.sub (screenPts, u)
                  val p1 = Vector.sub (screenPts, v)
                  val dVec = G2.subPt (p1, p0)
                  val len = G2.norm dVec
                in
                  if not (Real.isFinite len) orelse len <= 1.0e~6 then NONE
                  else
                    let
                      val col = bondColorFor (b, bd)
                      val dir = #dir bd
                      val ord = #order bd
                      val effDblOff = Real.min (dblOff, 0.28 * len)
                      val effWedgeW = Real.min (wedgeW, 0.45 * len)
                      val node =
                        case dir of
                          ChemMol.DirWedge =>
                            let
                              val nrm = unitPerp (p0, p1)
                              val halfW = 0.5 * effWedgeW
                              val endPt = if Option.isSome (Array.sub (layoutParaArr, v))
                                          then G2.lerpPt 0.80 (p0, p1) else p1
                              val w1 = G2.addVec (endPt, G2.scaleVec (halfW, nrm))
                              val w2 = G2.subVec (endPt, G2.scaleVec (halfW, nrm))
                            in
                              Draw.Fill {
                                contours = P.polygon (Vector.fromList [p0, w1, w2]),
                                rule = Draw.NonZero,
                                paint = Draw.Solid col
                              }
                            end
                        | ChemMol.DirHash =>
                            let
                              val nrm = unitPerp (p0, p1)
                              val halfW = 0.5 * effWedgeW
                              val steps = 6
                              val endFrac = if Option.isSome (Array.sub (layoutParaArr, v))
                                            then 0.80 else 0.94
                              val bars = List.tabulate (steps, fn k =>
                                let
                                  val t = 0.14 + (endFrac - 0.14) * Real.fromInt k / Real.fromInt (steps - 1)
                                  val c = G2.lerpPt t (p0, p1)
                                  val hw = halfW * (0.18 + 0.82 * t)
                                  val a = G2.addVec (c, G2.scaleVec (hw, nrm))
                                  val q = G2.subVec (c, G2.scaleVec (hw, nrm))
                                in
                                  [G2.SegLine (a, q)]
                                end)
                            in
                              Draw.Stroke {
                                contours = bars,
                                style = {widthPt = Real.max (0.5, bondW * 0.85),
                                         cap = P.CapRound, join = P.JoinRound,
                                         dash = [], dashOffset = 0.0},
                                paint = Draw.Solid col
                              }
                            end
                        | ChemMol.DirWavy =>
                            let
                              val nrm = unitPerp (p0, p1)
                              val amp = 0.35 * effWedgeW
                              val kPts = 11
                              val ptsW = Vector.tabulate (kPts, fn i =>
                                let
                                  val t = Real.fromInt i / Real.fromInt (kPts - 1)
                                  val base = G2.lerpPt t (p0, p1)
                                  val s = if i = 0 orelse i = kPts - 1 then 0.0
                                          else Math.sin (Real.fromInt i * Math.pi * 0.5) * amp
                                in
                                  G2.addVec (base, G2.scaleVec (s, nrm))
                                end)
                            in
                              Draw.Stroke {
                                contours = P.polyline ptsW,
                                style = {widthPt = bondW, cap = P.CapRound, join = P.JoinRound,
                                         dash = [], dashOffset = 0.0},
                                paint = Draw.Solid col
                              }
                            end
                        | _ =>
                            (case ord of
                               ChemMol.Double =>
                                 let
                                   val nrm = inwardPerp (b, p0, p1)
                                   val inRing = Option.isSome (Array.sub (bondRingCentroid, b))
                                 in
                                   if inRing then
                                     let
                                       val off = G2.scaleVec (effDblOff, nrm)
                                       val q0 = G2.addVec (G2.lerpPt 0.14 (p0, p1), off)
                                       val q1 = G2.addVec (G2.lerpPt 0.86 (p0, p1), off)
                                     in
                                       Draw.Group [
                                         segNode (p0, p1, bondW, [], col),
                                         segNode (q0, q1, bondW, [], col)
                                       ]
                                     end
                                   else
                                     let
                                       val off = G2.scaleVec (0.5 * effDblOff, nrm)
                                       val a0 = G2.addVec (p0, off)
                                       val a1 = G2.addVec (p1, off)
                                       val b0 = G2.subVec (p0, off)
                                       val b1 = G2.subVec (p1, off)
                                     in
                                       Draw.Group [
                                         segNode (a0, a1, bondW, [], col),
                                         segNode (b0, b1, bondW, [], col)
                                       ]
                                     end
                                 end
                             | ChemMol.Triple =>
                                 let
                                   val nrm = unitPerp (p0, p1)
                                   val off = G2.scaleVec (0.85 * effDblOff, nrm)
                                   val s0 = G2.lerpPt 0.08 (p0, p1)
                                   val s1 = G2.lerpPt 0.92 (p0, p1)
                                 in
                                   Draw.Group [
                                     segNode (p0, p1, bondW, [], col),
                                     segNode (G2.addVec (s0, off), G2.addVec (s1, off), bondW, [], col),
                                     segNode (G2.subVec (s0, off), G2.subVec (s1, off), bondW, [], col)
                                   ]
                                 end
                             | ChemMol.Aromatic =>
                                 let
                                   val nrm = inwardPerp (b, p0, p1)
                                   val off = G2.scaleVec (effDblOff, nrm)
                                   val q0 = G2.addVec (G2.lerpPt 0.13 (p0, p1), off)
                                   val q1 = G2.addVec (G2.lerpPt 0.87 (p0, p1), off)
                                 in
                                   Draw.Group [
                                     segNode (p0, p1, bondW, [], col),
                                     segNode (q0, q1, bondW * 0.9, [2.2, 1.8], col)
                                   ]
                                 end
                             | ChemMol.Dative =>
                                 let
                                   val nrm = unitPerp (p0, p1)
                                   val unitD = G2.scaleVec (1.0 / len, dVec)
                                   val tip = G2.lerpPt 0.88 (p0, p1)
                                   val headLen = Real.min (3.5 * bondW, 0.4 * len)
                                   val headHalfW = Real.min (1.8 * bondW, 0.25 * len)
                                   val back = G2.subVec (tip, G2.scaleVec (headLen, unitD))
                                   val h1 = G2.addVec (back, G2.scaleVec (headHalfW, nrm))
                                   val h2 = G2.subVec (back, G2.scaleVec (headHalfW, nrm))
                                 in
                                   Draw.Group [
                                     segNode (p0, tip, bondW, [], col),
                                     Draw.Fill {
                                       contours = P.polygon (Vector.fromList [tip, h1, h2]),
                                       rule = Draw.NonZero,
                                       paint = Draw.Solid col
                                     }
                                   ]
                                 end
                             | ChemMol.Hydrogen =>
                                 segNode (p0, p1, bondW * 0.85, [2.0, 2.0], col)
                             | ChemMol.BondAny =>
                                 segNode (p0, p1, bondW * 0.85, [2.5, 2.0], col)
                             | ChemMol.Quadruple =>
                                 let
                                   val nrm = unitPerp (p0, p1)
                                   val off1 = G2.scaleVec (0.45 * effDblOff, nrm)
                                   val off2 = G2.scaleVec (1.25 * effDblOff, nrm)
                                 in
                                   Draw.Group [
                                     segNode (G2.addVec (p0, off1), G2.addVec (p1, off1), bondW, [], col),
                                     segNode (G2.subVec (p0, off1), G2.subVec (p1, off1), bondW, [], col),
                                     segNode (G2.addVec (p0, off2), G2.addVec (p1, off2), bondW, [], col),
                                     segNode (G2.subVec (p0, off2), G2.subVec (p1, off2), bondW, [], col)
                                   ]
                                 end
                             | ChemMol.Single =>
                                 segNode (p0, p1, bondW, [], col))
                    in
                      SOME (Draw.Tagged {id = b, role = "bond", child = node})
                    end
                end
            end

          val validBondNodes =
            let
              fun collect (b, acc) =
                if b >= m then List.rev acc
                else
                  case emitBond b of
                    SOME nd => collect (b + 1, nd :: acc)
                  | NONE => collect (b + 1, acc)
            in
              collect (0, [])
            end

          (* 3. Atom label knockouts + text *)
          val labelNodes =
            let
              fun collect (a, acc) =
                if a >= n then List.rev acc
                else
                  case Array.sub (layoutParaArr, a) of
                    NONE => collect (a + 1, acc)
                  | SOME para =>
                      let
                        val p = Vector.sub (screenPts, a)
                        val at = ChemMol.atom (mol, a)
                        val pw = Real.max (fontSize * 0.6, #widthPt para)
                        val ph = Real.max (fontSize * 0.9, #heightPt para)
                        val padX = 1.8
                        val padY = 0.8
                        val kBox = {
                          minX = #x p - 0.5 * pw - padX,
                          minY = #y p - 0.5 * ph - padY,
                          maxX = #x p + 0.5 * pw + padX,
                          maxY = #y p + 0.5 * ph + padY
                        }
                        val knockout = Draw.Fill {
                          contours = P.roundedRect (kBox, 2.5, 2.5),
                          rule = Draw.NonZero,
                          paint = Draw.Solid (#background theme)
                        }
                        val txtCol =
                          case Array.sub (hlAtomArr, a) of
                            SOME c =>
                              if #colorByElement theme then ChemDrawTheme.elementColor theme (#atomicNum at)
                              else if Color.contrastRatio (#background theme, c) >= 3.0 then c
                              else ChemDrawTheme.elementColor theme (#atomicNum at)
                          | NONE => ChemDrawTheme.elementColor theme (#atomicNum at)
                        val paraNode = Draw.Paragraph {
                          origin = G2.pt (#x p - 0.5 * #widthPt para, #y p - 0.5 * #heightPt para),
                          paragraph = para,
                          paint = Draw.Solid txtCol
                        }
                        val nd = Draw.Tagged {id = a, role = "atom", child = Draw.Group [knockout, paraNode]}
                      in
                        collect (a + 1, nd :: acc)
                      end
            in
              collect (0, [])
            end
        in
          hlBondNodes @ hlAtomNodes @ validBondNodes @ labelNodes
        end
    end

  fun buildMolNodesInRect (book : FontBook.t, opts : options, molIn : ChemMol.t,
                           rect : G2.box, scalePolicy : scale_policy)
                          : Draw.node list =
    let
      val (mol, pts) = ensurePrepared (#kekule opts, molIn)
    in
      buildPreparedMolNodesInRect (book, opts, mol, pts, rect, scalePolicy)
    end

  (* ---- Public: molToDraw, molToSvg, molToImage ---- *)

  fun molToDraw (book : FontBook.t, opts : options) (mol : ChemMol.t) : Draw.scene =
    let
      val w = clampDim (#widthPt opts, 320.0)
      val h = clampDim (#heightPt opts, 240.0)
      val theme = #theme opts
      val pad = Real.min (safePad (#paddingPt theme), 0.35 * Real.min (w, h))
      val rect = {minX = pad, minY = pad, maxX = w - pad, maxY = h - pad}
      val nodes = buildMolNodesInRect (book, opts, mol, rect, AutoScale)
    in
      {
        widthPt = w,
        heightPt = h,
        background = SOME (#background theme),
        root = Draw.Group nodes
      }
    end

  fun molToSvg (book : FontBook.t, opts : options) (mol : ChemMol.t) : Svg.document =
    SvgDraw.fromDraw (molToDraw (book, opts) mol)

  fun validateImageDims (rawW : real, rawH : real, dpi : real) : unit =
    let
      val lim = DrawRaster.defaultLimits
    in
      if not (Real.isFinite dpi) orelse dpi <= 0.0 then
        raise DrawRaster.RasterLimitError "Invalid DPI (must be positive and finite)"
      else if not (Real.isFinite rawW) orelse not (Real.isFinite rawH) then
        raise DrawRaster.RasterLimitError "Invalid scene dimensions (widthPt and heightPt must be finite)"
      else
        let
          val w = if rawW >= 8.0 then rawW else 320.0
          val h = if rawH >= 8.0 then rawH else 240.0
          val ptToPx = dpi / 72.0
          val wf = w * ptToPx
          val hf = h * ptToPx
          val maxW = #maxWidthPx lim
          val maxH = #maxHeightPx lim
          val maxP = #maxPixels lim
        in
          if not (Real.isFinite wf) orelse not (Real.isFinite hf) then
            raise DrawRaster.RasterLimitError "Scaled canvas dimensions overflowed"
          else if wf > Real.fromInt maxW + 1.0e~6 orelse hf > Real.fromInt maxH + 1.0e~6 then
            raise DrawRaster.RasterLimitError "Canvas dimensions exceed maxWidthPx or maxHeightPx"
          else
            let
              val pw = Int.max (1, Real.ceil (wf - 1.0e~9))
              val ph = Int.max (1, Real.ceil (hf - 1.0e~9))
              val pix = IntInf.* (IntInf.fromInt pw, IntInf.fromInt ph)
            in
              if pw > maxW orelse ph > maxH
                 orelse IntInf.> (pix, IntInf.fromInt maxP)
                 orelse IntInf.> (IntInf.* (IntInf.fromInt 4, pix), IntInf.fromInt Array.maxLen)
              then raise DrawRaster.RasterLimitError "Canvas pixel count exceeds raster limits"
              else ()
            end
        end
    end

  fun molToImage (book : FontBook.t, opts : options, {dpi : real}) (mol : ChemMol.t) : Image.t =
    let
      val () = validateImageDims (#widthPt opts, #heightPt opts, dpi)
      val sc = molToDraw (book, opts) mol
      val rOpts : DrawRaster.options = {
        dpi = dpi,
        tolerancePx = 0.05,
        hintText = FontRaster.HintNone,
        lcdText = false,
        clipRectPx = NONE,
        limits = DrawRaster.defaultLimits
      }
    in
      DrawRaster.rasterize rOpts sc
    end

  (* ---- Public: reactionToDraw ---- *)

  fun reactionToDraw (book : FontBook.t, opts : options) (rxn : ChemReaction.reaction) : Draw.scene =
    let
      val w = clampDim (#widthPt opts, 480.0)
      val h = clampDim (#heightPt opts, 220.0)
      val theme = #theme opts
      val pad = Real.min (safePad (#paddingPt theme), 0.25 * Real.min (w, h))
      val rMols = ChemReaction.reactants rxn
      val aMols = ChemReaction.agents rxn
      val pMols = ChemReaction.products rxn

      fun prepAll ms =
        List.map (fn mol =>
          let
            val (m', pts) = ensurePrepared (#kekule opts, mol)
            val sp = measureMolSpan pts
          in
            (m', pts, sp)
          end) ms

      val rPrepped = prepAll rMols
      val aPrepped = prepAll aMols
      val pPrepped = prepAll pMols

      val nR = List.length rPrepped
      val nP = List.length pPrepped
      val nA = List.length aPrepped
      val innerW = Real.max (24.0, w - 2.0 * pad)
      val innerH = Real.max (24.0, h - 2.0 * pad)
      val plusCount = Int.max (0, nR - 1) + Int.max (0, nP - 1)
      val molGapCount = 2 * plusCount + (if nR > 0 then 1 else 0) + (if nP > 0 then 1 else 0)

      val rawPlusW = 18.0
      val rawArrowW = if nA > 0 then 96.0 else 64.0
      val rawGapMol = 10.0
      val rawFixedW = rawArrowW + Real.fromInt plusCount * rawPlusW + Real.fromInt molGapCount * rawGapMol
      val chromeScale =
        if rawFixedW > 0.75 * innerW then (0.75 * innerW) / rawFixedW else 1.0
      val plusW = rawPlusW * chromeScale
      val arrowW = rawArrowW * chromeScale
      val gapMol = rawGapMol * chromeScale

      fun isExtremeSpan (sp : pts_span) : bool =
        not (Real.isFinite (#halfW sp)) orelse not (Real.isFinite (#halfH sp))
        orelse #halfW sp > 1.0e6 orelse #halfH sp > 1.0e6

      fun slotDims (_, pts : G2.point vector, sp : pts_span) : real * real * bool =
        if Vector.length pts = 0 then (1.5, 1.5, false)
        else if isExtremeSpan sp then
          let
            val major = Real.max (#halfW sp, #halfH sp)
          in
            if not (Real.isFinite major) orelse major <= 1.0e~12 then (1.5, 1.5, true)
            else
              (Real.max (0.6, 3.0 * (#halfW sp / major)),
               Real.max (0.6, 3.0 * (#halfH sp / major)),
               true)
          end
        else
          let
            val rawW = 2.0 * #halfW sp
            val rawH = 2.0 * #halfH sp
            val ew = if rawW < 0.5 then rawW + 1.5 else rawW
            val eh = if rawH < 0.5 then rawH + 1.5 else rawH
          in
            (Real.max (0.6, ew), Real.max (0.6, eh), false)
          end

      val rEntries = List.map (fn item => (item, slotDims item)) rPrepped
      val pEntries = List.map (fn item => (item, slotDims item)) pPrepped

      val sumMolW =
        List.foldl (fn ((_, (mw, _, _)), acc) => acc + mw) 0.0 rEntries
        + List.foldl (fn ((_, (mw, _, _)), acc) => acc + mw) 0.0 pEntries
      val maxMolH =
        List.foldl (fn ((_, (_, mh, _)), acc) => Real.max (acc, mh)) 1.0 (rEntries @ pEntries)
      val availMolW = Real.max (12.0, innerW - arrowW - Real.fromInt plusCount * plusW - Real.fromInt molGapCount * gapMol)

      val sharedScale =
        if not (Real.isFinite sumMolW) orelse sumMolW <= 1.0e~6 then 16.0
        else
          let
            val sx = availMolW / sumMolW
            val sy = innerH / Real.max (0.6, maxMolH)
            val s = Real.min (Real.min (sx, sy), 22.0)
          in
            if Real.isFinite s andalso s > 0.0 then s else 16.0
          end

      val baseFontSz = sanitizeMetric (#fontSizePt theme, 5.0, 72.0, 10.0)
      val plusFontSz = Real.max (5.0, Real.min (18.0, baseFontSz * 1.25) * Real.min (1.0, Real.max (0.4, chromeScale * 1.15)))

      fun drawPlus (cx : real, cy : real) : Draw.node =
        let
          val para = FontLayout.layoutParagraph {
            book = book,
            typeface = #typeface theme,
            sizePt = plusFontSz,
            maxWidthPt = NONE,
            lineHeightFactor = 1.0,
            baseDir = FontBidi.DirLtr,
            wrap = FontLayout.NoWrap,
            align = FontLayout.AlignLeft,
            tabularNums = true
          } "+"
        in
          Draw.Paragraph {
            origin = G2.pt (cx - 0.5 * #widthPt para, cy - 0.5 * #heightPt para),
            paragraph = para,
            paint = Draw.Solid (#foreground theme)
          }
        end

      val cy = 0.5 * h
      val totalDrawnW =
        sumMolW * sharedScale + Real.fromInt plusCount * plusW
        + arrowW + Real.fromInt molGapCount * gapMol
      val xStart = Real.max (pad, 0.5 * (w - totalDrawnW))

      fun drawList (x0 : real, items, accNodes : Draw.node list) : real * Draw.node list =
        case items of
          [] => (x0, accNodes)
        | ((mol, pts, _), (slotW, slotH, isExtreme)) :: rest =>
            let
              val mw = slotW * sharedScale
              val mh = slotH * sharedScale
              val rect = {
                minX = x0,
                minY = cy - 0.5 * mh,
                maxX = x0 + mw,
                maxY = cy + 0.5 * mh
              }
              val pol = if isExtreme then AutoScale else MaxScale sharedScale
              val mNodes = buildPreparedMolNodesInRect (book, opts, mol, pts, rect, pol)
              val xNext = x0 + mw
            in
              case rest of
                [] => (xNext, mNodes @ accNodes)
              | _ =>
                  let
                    val pNode = drawPlus (xNext + gapMol + 0.5 * plusW, cy)
                  in
                    drawList (xNext + gapMol + plusW + gapMol, rest, pNode :: (mNodes @ accNodes))
                  end
            end

      val (xAfterR, nodesAfterR) = drawList (xStart, rEntries, [])
      val xArrow0 = xAfterR + (if nR > 0 then gapMol else 0.0)
      val arrowMargin = 4.0 * chromeScale
      val xArrowStart = xArrow0 + arrowMargin
      val xArrow1 = xArrow0 + Real.min (arrowW, Real.max (arrowMargin + 1.0, arrowW - 2.0 * arrowMargin))
      val arrowShift = if nA > 0 then Real.min (12.0, 0.20 * innerH) else 0.0
      val arrowY = cy + arrowShift
      val bw = sanitizeMetric (#bondWidthPt theme, 0.8, 12.0, 1.0)
      val headScale = Real.max (0.3, chromeScale)
      val headLen = Real.min (7.0 * headScale, 0.45 * Real.max (2.0, xArrow1 - xArrowStart))
      val headHalfY = 0.46 * headLen
      val headNotchX = xArrow1 - 0.74 * headLen
      val arrowLine = Draw.Stroke {
        contours = [[G2.SegLine (G2.pt (xArrowStart, arrowY), G2.pt (headNotchX, arrowY))]],
        style = {widthPt = bw, cap = P.CapRound, join = P.JoinRound, dash = [], dashOffset = 0.0},
        paint = Draw.Solid (#bondColor theme)
      }
      val arrowHead = Draw.Fill {
        contours = P.polygon (Vector.fromList [
          G2.pt (xArrow1, arrowY),
          G2.pt (xArrow1 - headLen, arrowY - headHalfY),
          G2.pt (headNotchX, arrowY),
          G2.pt (xArrow1 - headLen, arrowY + headHalfY)
        ]),
        rule = Draw.NonZero,
        paint = Draw.Solid (#bondColor theme)
      }

      val agentNodes =
        if nA = 0 then []
        else
          let
            val agScale = sharedScale * 0.65
            val agW = Real.max (6.0, arrowW - 2.0 * arrowMargin)
            val agH = Real.max (6.0, arrowY - pad - 4.0)
            val eachH = agH / Real.fromInt nA
            fun goAgents (k, xs, acc) =
              case xs of
                [] => acc
              | (aMol, aPts, _) :: tl =>
                  let
                    val yTop = pad + Real.fromInt k * eachH
                    val yBot = Real.max (yTop + 4.0, pad + Real.fromInt (k + 1) * eachH - 2.0)
                    val r = {
                      minX = xArrowStart,
                      minY = yTop,
                      maxX = xArrowStart + agW,
                      maxY = yBot
                    }
                    val ns = buildPreparedMolNodesInRect (book, opts, aMol, aPts, r, MaxScale agScale)
                  in
                    goAgents (k + 1, tl, ns @ acc)
                  end
          in
            goAgents (0, aPrepped, [])
          end

      val xProd0 = xArrow0 + arrowW + (if nP > 0 then gapMol else 0.0)
      val (_, allNodes) = drawList (xProd0, pEntries, arrowHead :: arrowLine :: (agentNodes @ nodesAfterR))
    in
      {
        widthPt = w,
        heightPt = h,
        background = SOME (#background theme),
        root = Draw.Group allNodes
      }
    end

  (* ---- Public: gridToDraw via VizFigure (with IntInf DoS bounds) ---- *)

  fun takeList (0, _) = []
    | takeList (_, []) = []
    | takeList (k, x :: xs) = x :: takeList (k - 1, xs)

  fun gridToDraw (book : FontBook.t,
                  {cols : int, cellWidthPt : real, cellHeightPt : real, gapPt : real, theme : ChemDrawTheme.t})
                 (items : (string * ChemMol.t) list) : Draw.scene =
    let
      val cw = Real.min (maxGridDimPt, clampDim (cellWidthPt, 160.0))
      val ch = Real.min (maxGridDimPt, clampDim (cellHeightPt, 140.0))
      val gap = if Real.isFinite gapPt andalso gapPt >= 0.0 then Real.min (200.0, gapPt) else 8.0
    in
      if List.null items then
        {widthPt = cw, heightPt = ch, background = SOME (#background theme), root = Draw.Empty}
      else
        let
          val maxColsByDim = Int.max (1, Real.floor ((maxGridDimPt + gap) / (cw + gap)))
          val cN = Int.max (1, Int.min (Int.min (maxGridCols, maxColsByDim), cols))
          val maxRowsByDim = Int.max (1, Real.floor ((maxGridDimPt + gap) / (ch + gap)))
          val maxCellsByDim = IntInf.* (IntInf.fromInt cN, IntInf.fromInt maxRowsByDim)
          val maxCells = IntInf.toInt (IntInf.min (IntInf.fromInt maxGridCells, maxCellsByDim))
          val cappedItems = takeList (Int.max (1, maxCells), items)
          val nItems = List.length cappedItems
          val rN = ((nItems - 1) div cN) + 1

          val vizTh = #base theme
          val themeFontSz = sanitizeMetric (#fontSizePt theme, 5.0, 72.0, 10.0)
          val labelSz = Real.max (6.5, Real.min (12.0, themeFontSz * 0.9))
          val hasCaptions = List.exists (fn (s, _) => s <> "") cappedItems
          val capH =
            if hasCaptions then Real.min (0.45 * ch, labelSz + 10.0)
            else Real.min (4.0, 0.2 * ch)
          val effLabelSz = Real.max (5.0, Real.min (labelSz, Real.max (5.0, capH - 4.0)))

          fun makeCellScene (lbl, mol) : Draw.scene =
            let
              val mOpts : options = {
                widthPt = cw,
                heightPt = Real.max (8.0, ch - capH),
                theme = theme,
                kekule = false,
                showExplicitH = false,
                showAtomIndices = false,
                atomLabels = [],
                highlight = NONE
              }
              val mScene = molToDraw (book, mOpts) mol
              val border = Draw.Stroke {
                contours = P.roundedRect ({minX = 1.0, minY = 1.0, maxX = cw - 1.0, maxY = ch - 1.0}, 4.0, 4.0),
                style = {widthPt = 0.6, cap = P.CapRound, join = P.JoinRound, dash = [], dashOffset = 0.0},
                paint = Draw.Solid (#borderColor vizTh)
              }
              val capNodes =
                if lbl = "" then []
                else
                  let
                    val para = FontLayout.layoutParagraph {
                      book = book,
                      typeface = #typeface theme,
                      sizePt = effLabelSz,
                      maxWidthPt = SOME (Real.max (4.0, cw - 8.0)),
                      lineHeightFactor = 1.1,
                      baseDir = FontBidi.DirLtr,
                      wrap = FontLayout.GreedyWrap,
                      align = FontLayout.AlignCenter,
                      tabularNums = true
                    } lbl
                  in
                    [Draw.Paragraph {
                      origin = G2.pt (0.5 * (cw - #widthPt para), ch - capH + 2.0),
                      paragraph = para,
                      paint = Draw.Solid (#foreground theme)
                    }]
                  end
            in
              {
                widthPt = cw,
                heightPt = ch,
                background = SOME (#background theme),
                root = Draw.Group ([#root mScene, border] @ capNodes)
              }
            end
        in
          if rN <= 16 andalso cN <= 16 then
            let
              val figs = List.map (fn item => VizFigure.single (VizFigure.fromScene (makeCellScene item))) cappedItems
              val fig = VizFigure.withTheme vizTh (VizFigure.grid {rows = rN, cols = cN, gapPt = gap} figs)
            in
              VizFigure.toDraw book fig
            end
          else
            let
              val totalW = Real.fromInt cN * cw + Real.fromInt (cN - 1) * gap
              val totalH = Real.fromInt rN * ch + Real.fromInt (rN - 1) * gap
              fun placeCells (_, [], acc) = List.rev acc
                | placeCells (k, item :: rest, acc) =
                    let
                      val r = k div cN
                      val c = k mod cN
                      val ox = Real.fromInt c * (cw + gap)
                      val oy = Real.fromInt r * (ch + gap)
                      val cellSc = makeCellScene item
                      val cellBg = Draw.Fill {
                        contours = P.rect {minX = 0.0, minY = 0.0, maxX = cw, maxY = ch},
                        rule = Draw.NonZero,
                        paint = Draw.Solid (#background theme)
                      }
                      val placed = Draw.translate (ox, oy) (Draw.Group [cellBg, #root cellSc])
                    in
                      placeCells (k + 1, rest, placed :: acc)
                    end
            in
              {
                widthPt = totalW,
                heightPt = totalH,
                background = SOME (#background vizTh),
                root = Draw.Group (placeCells (0, cappedItems, []))
              }
            end
        end
    end

  fun toPanel (opts : options) (mol : ChemMol.t) : VizFigure.panel =
    let
      val nomW = clampDim (#widthPt opts, 320.0)
      val nomH = clampDim (#heightPt opts, 240.0)
    in
      VizFigure.makePanel {
        sizePt = (nomW, nomH),
        render = fn book => fn {nextTag, overrideSizePt, ...} =>
          let
            val (w, h) =
              case overrideSizePt of
                SOME (ow, oh) => (clampDim (ow, nomW), clampDim (oh, nomH))
              | NONE => (nomW, nomH)
            val adjOpts : options = {
              widthPt = w,
              heightPt = h,
              theme = #theme opts,
              kekule = #kekule opts,
              showExplicitH = #showExplicitH opts,
              showAtomIndices = #showAtomIndices opts,
              atomLabels = #atomLabels opts,
              highlight = #highlight opts
            }
          in
            {
              scene = molToDraw (book, adjOpts) mol,
              nextTag = nextTag,
              payload = NONE
            }
          end
      }
    end
end
