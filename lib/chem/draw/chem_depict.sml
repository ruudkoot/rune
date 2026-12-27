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

  fun clampDim (x : real, fallback : real) : real =
    if Real.isFinite x andalso x >= 8.0 then x else fallback

  fun safePad (x : real) : real =
    if Real.isFinite x andalso x >= 0.0 then x else 14.0

  (* ---- Molecule Preparation (Sanitize, Kekulize, 2D Conformer) ---- *)

  fun find2dConformer (mol : ChemMol.t) : ChemMol.conformer option =
    List.find (fn c => not (#is3d c)) (ChemMol.conformers mol)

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
                 handle ChemError.Error _ => mol)
          val molWith2d =
            case find2dConformer sanMol of
              SOME _ => sanMol
            | NONE => ChemCoord2d.add2dConformer sanMol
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
                   handle ChemError.Error _ => molWith2d)
                else molWith2d
              end
            else molWith2d
          val pts =
            case find2dConformer kekMol of
              SOME c => Vector.map (fn p => G2.pt (#x p, #y p)) (#coords c)
            | NONE => ChemCoord2d.compute2dCoords kekMol
        in
          (kekMol, pts)
        end
    end

  (* ---- Lookup Helpers ---- *)

  fun assocFind (xs : (int * 'a) list, key : int) : 'a option =
    case List.find (fn (k, _) => k = key) xs of
      SOME (_, v) => SOME v
    | NONE => NONE

  fun isWeightedOrWavy (d : ChemMol.bond_dir) : bool =
    d = ChemMol.DirWedge orelse d = ChemMol.DirHash orelse d = ChemMol.DirWavy

  fun measureMolBox (pts : G2.point vector) : G2.box =
    let
      val n = Vector.length pts
    in
      if n = 0 then {minX = ~1.0, minY = ~1.0, maxX = 1.0, maxY = 1.0}
      else
        let
          val p0 = Vector.sub (pts, 0)
          fun loop (i, minX, minY, maxX, maxY) =
            if i >= n then {minX = minX, minY = minY, maxX = maxX, maxY = maxY}
            else
              let val p = Vector.sub (pts, i)
              in
                loop (i + 1,
                  Real.min (minX, #x p), Real.min (minY, #y p),
                  Real.max (maxX, #x p), Real.max (maxY, #y p))
              end
          val b = loop (1, #x p0, #y p0, #x p0, #y p0)
          val w = #maxX b - #minX b
          val h = #maxY b - #minY b
        in
          {
            minX = #minX b - (if w < 0.5 then 0.75 else 0.0),
            minY = #minY b - (if h < 0.5 then 0.75 else 0.0),
            maxX = #maxX b + (if w < 0.5 then 0.75 else 0.0),
            maxY = #maxY b + (if h < 0.5 then 0.75 else 0.0)
          }
        end
    end

  fun medianBondLen (mol : ChemMol.t, pts : G2.point vector) : real =
    let
      val m = ChemMol.bondCount mol
      fun collect (i, acc) =
        if i >= m then acc
        else
          let
            val bd = ChemMol.bond (mol, i)
            val d = G2.dist (Vector.sub (pts, #src bd), Vector.sub (pts, #dst bd))
          in
            if Real.isFinite d andalso d > 1.0e~4 then collect (i + 1, d :: acc)
            else collect (i + 1, acc)
          end
      val lens = ListSort.sort Real.compare (collect (0, []))
      val k = List.length lens
    in
      if k = 0 then 1.5
      else List.nth (lens, k div 2)
    end

  (* ---- Core Scene Builder inside a Target Rectangle ---- *)

  fun buildMolNodesInRect (book : FontBook.t, opts : options, molIn : ChemMol.t,
                           rect : G2.box, forcedScale : real option)
                          : Draw.node list =
    let
      val theme = #theme opts
      val (mol, pts) = ensurePrepared (#kekule opts, molIn)
      val n = ChemMol.atomCount mol
      val m = ChemMol.bondCount mol
    in
      if n = 0 then []
      else
        let
          val hlAtoms = case #highlight opts of SOME h => #atoms h | NONE => []
          val hlBonds = case #highlight opts of SOME h => #bonds h | NONE => []
          val haloR = case #highlight opts of SOME h => Real.max (2.0, #haloRadiusPt h) | NONE => 8.0
          val customLabels = #atomLabels opts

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
                         andalso not (Option.isSome (assocFind (customLabels, a)))
                         andalso not (Option.isSome (assocFind (hlAtoms, a)))
                      then
                        case ChemMol.neighbors (mol, a) of
                          [(nbr, b)] =>
                            let
                              val bd = ChemMol.bond (mol, b)
                              val nAt = ChemMol.atom (mol, nbr)
                            in
                              if #atomicNum nAt <> 1
                                 andalso not (isWeightedOrWavy (#dir bd))
                                 andalso not (Option.isSome (assocFind (hlBonds, b)))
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

          (* Compute visible bounding box for tight framing *)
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
          val visBox = measureMolBox (Vector.fromList visPtsList)
          val molW = Real.max (1.0e~3, #maxX visBox - #minX visBox)
          val molH = Real.max (1.0e~3, #maxY visBox - #minY visBox)
          val molCx = 0.5 * (#minX visBox + #maxX visBox)
          val molCy = 0.5 * (#minY visBox + #maxY visBox)

          val boxW = Real.max (4.0, #maxX rect - #minX rect)
          val boxH = Real.max (4.0, #maxY rect - #minY rect)
          val rectCx = 0.5 * (#minX rect + #maxX rect)
          val rectCy = 0.5 * (#minY rect + #maxY rect)

          val medLen = medianBondLen (mol, pts)
          val maxPtPerBond = 32.0
          val scale =
            case forcedScale of
              SOME s => s
            | NONE =>
                let
                  val sx = boxW / molW
                  val sy = boxH / molH
                  val fitScale = Real.min (sx, sy)
                in
                  Real.min (fitScale, maxPtPerBond / Real.max (0.2, medLen))
                end

          val screenPts =
            Vector.tabulate (n, fn i =>
              let val p = Vector.sub (pts, i)
              in
                G2.pt (rectCx + (#x p - molCx) * scale,
                       rectCy - (#y p - molCy) * scale)
              end)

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
            case atoms of
              [] => G2.origin
            | _ =>
                let
                  val (sx, sy, cnt) =
                    List.foldl (fn (a, (ax, ay, k)) =>
                      let val p = Vector.sub (screenPts, a)
                      in (ax + #x p, ay + #y p, k + 1) end) (0.0, 0.0, 0) atoms
                  val inv = 1.0 / Real.fromInt (Int.max (1, cnt))
                in
                  G2.pt (sx * inv, sy * inv)
                end

          fun isRingAromatic (atoms : int list) : bool =
            List.all (fn a => #aromatic (ChemMol.atom (mol, a))) atoms

          val bondRingCentroid : G2.point option array = Array.array (m, NONE)
          val bondRingScore : int array = Array.array (m, 1000000)
          val () = List.app (fn {atoms, bonds} =>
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
              val effH = #implicitH at + #explicitH at + Array.sub (suppressedH, a)
              val hasSpecial =
                #formalCharge at <> 0
                orelse Option.isSome (#isotope at)
                orelse #radicals at <> 0
                orelse Option.isSome (#atomMap at)
              val isTerminalMethyl =
                #atomicNum at = 6 andalso visDeg = 1 andalso effH = 3
                andalso not (#aromatic at) andalso not hasSpecial
              val needsSym =
                case assocFind (customLabels, a) of
                  SOME _ => true
                | NONE =>
                    #atomicNum at <> 6
                    orelse hasSpecial
                    orelse visDeg = 0
                    orelse isTerminalMethyl
            in
              case assocFind (customLabels, a) of
                SOME lbl => SOME lbl
              | NONE =>
                  if not needsSym then
                    if #showAtomIndices opts then SOME (Int.toString a)
                    else NONE
                  else
                    let
                      val sym = ChemElement.symbol (#atomicNum at)
                      val isoStr =
                        case #isotope at of
                          SOME iso => Int.toString iso
                        | NONE => ""
                      val hStr =
                        if #atomicNum at = 1 then ""
                        else if effH <= 0 then ""
                        else if effH = 1 then "H"
                        else "H" ^ Int.toString effH
                      (* Put H on the left if all visible neighbors are to the right *)
                      val hOnLeft =
                        if hStr = "" orelse visDeg = 0 then false
                        else
                          let
                            val pa = Vector.sub (screenPts, a)
                            val sumDx = List.foldl (fn (nb, acc) =>
                              acc + (#x (Vector.sub (screenPts, nb)) - #x pa)) 0.0 visNbrs
                            val avgDx = sumDx / Real.fromInt visDeg
                          in
                            avgDx > 0.25 * medLen * scale
                          end
                      val chg = #formalCharge at
                      val chgStr =
                        if chg = 0 then ""
                        else if chg = 1 then "+"
                        else if chg = ~1 then "-"
                        else if chg > 1 then Int.toString chg ^ "+"
                        else Int.toString (~chg) ^ "-"
                      val radStr =
                        if #radicals at > 0 then "." else ""
                      val mapStr =
                        case #atomMap at of
                          SOME mp => ":" ^ Int.toString mp
                        | NONE => ""
                      val idxStr =
                        if #showAtomIndices opts then "[" ^ Int.toString a ^ "]" else ""
                      val core =
                        if hOnLeft then hStr ^ isoStr ^ sym
                        else isoStr ^ sym ^ hStr
                    in
                      SOME (core ^ chgStr ^ radStr ^ mapStr ^ idxStr)
                    end
            end

          val labelArr = Array.tabulate (n, fn a =>
            if Array.sub (visibleAtom, a) then formatLabel a else NONE)

          val fontSize = Real.max (5.0, #fontSizePt theme)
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

          val bondW = Real.max (0.3, #bondWidthPt theme)
          val dblOff = Real.max (1.0, #doubleBondOffsetPt theme)
          val wedgeW = Real.max (1.5, #wedgeWidthPt theme)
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
              if len <= 1.0e~9 then G2.vec (0.0, 1.0)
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
            case assocFind (hlBonds, b) of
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

          (* 1. Highlight halos & bond underlays *)
          val hlBondNodes =
            List.mapPartial (fn (b, col) =>
              if b < 0 orelse b >= m then NONE
              else
                let val bd = ChemMol.bond (mol, b)
                in
                  if not (Array.sub (visibleAtom, #src bd))
                     orelse not (Array.sub (visibleAtom, #dst bd))
                  then NONE
                  else
                    SOME (segNode (Vector.sub (screenPts, #src bd),
                                   Vector.sub (screenPts, #dst bd),
                                   Real.max (bondW * 4.5, haloR * 0.9),
                                   [],
                                   Color.withAlpha 0.45 col))
                end) hlBonds

          val hlAtomNodes =
            List.mapPartial (fn (a, col) =>
              if a < 0 orelse a >= n orelse not (Array.sub (visibleAtom, a)) then NONE
              else
                SOME (Draw.Fill {
                  contours = P.circle (Vector.sub (screenPts, a), haloR),
                  rule = Draw.NonZero,
                  paint = Draw.Solid (Color.withAlpha 0.45 col)
                })) hlAtoms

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
                  if len <= 1.0e~6 then NONE
                  else
                    let
                      val col = bondColorFor (b, bd)
                      val dir = #dir bd
                      val ord = #order bd
                      val node =
                        case dir of
                          ChemMol.DirWedge =>
                            let
                              val nrm = unitPerp (p0, p1)
                              val halfW = 0.5 * wedgeW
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
                              val halfW = 0.5 * wedgeW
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
                              val amp = 0.35 * wedgeW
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
                                       val off = G2.scaleVec (dblOff, nrm)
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
                                       val off = G2.scaleVec (0.5 * dblOff, nrm)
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
                                   val off = G2.scaleVec (0.85 * dblOff, nrm)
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
                                   val off = G2.scaleVec (dblOff, nrm)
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
                                   val back = G2.subVec (tip, G2.scaleVec (3.5 * bondW, unitD))
                                   val h1 = G2.addVec (back, G2.scaleVec (1.8 * bondW, nrm))
                                   val h2 = G2.subVec (back, G2.scaleVec (1.8 * bondW, nrm))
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
                                   val off1 = G2.scaleVec (0.45 * dblOff, nrm)
                                   val off2 = G2.scaleVec (1.25 * dblOff, nrm)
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

          val bondNodes = List.tabulate (m, fn b => emitBond b)
          val validBondNodes = List.mapPartial (fn x => x) bondNodes

          (* 3. Atom label knockouts + text *)
          val labelNodes =
            List.mapPartial (fn a =>
              case Array.sub (layoutParaArr, a) of
                NONE => NONE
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
                      case assocFind (hlAtoms, a) of
                        SOME c => if #colorByElement theme then ChemDrawTheme.elementColor theme (#atomicNum at) else c
                      | NONE => ChemDrawTheme.elementColor theme (#atomicNum at)
                    val paraNode = Draw.Paragraph {
                      origin = G2.pt (#x p - 0.5 * #widthPt para, #y p - 0.5 * #heightPt para),
                      paragraph = para,
                      paint = Draw.Solid txtCol
                    }
                  in
                    SOME (Draw.Tagged {id = a, role = "atom", child = Draw.Group [knockout, paraNode]})
                  end) (List.tabulate (n, fn a => a))
        in
          hlBondNodes @ hlAtomNodes @ validBondNodes @ labelNodes
        end
    end

  (* ---- Public: molToDraw, molToSvg, molToImage ---- *)

  fun molToDraw (book : FontBook.t, opts : options) (mol : ChemMol.t) : Draw.scene =
    let
      val w = clampDim (#widthPt opts, 320.0)
      val h = clampDim (#heightPt opts, 240.0)
      val theme = #theme opts
      val pad = Real.min (safePad (#paddingPt theme), 0.35 * Real.min (w, h))
      val rect = {minX = pad, minY = pad, maxX = w - pad, maxY = h - pad}
      val nodes = buildMolNodesInRect (book, opts, mol, rect, NONE)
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

  fun molToImage (book : FontBook.t, opts : options, {dpi : real}) (mol : ChemMol.t) : Image.t =
    let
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
          let val (m', pts) = ensurePrepared (#kekule opts, mol)
          in (m', pts, measureMolBox pts, medianBondLen (m', pts)) end) ms

      val rPrepped = prepAll rMols
      val aPrepped = prepAll aMols
      val pPrepped = prepAll pMols

      val nR = List.length rPrepped
      val nP = List.length pPrepped
      val nA = List.length aPrepped
      val innerW = Real.max (40.0, w - 2.0 * pad)
      val innerH = Real.max (40.0, h - 2.0 * pad)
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

      fun molWidth (_, _, b : G2.box, _) = Real.max (0.6, #maxX b - #minX b)
      fun molHeight (_, _, b : G2.box, _) = Real.max (0.6, #maxY b - #minY b)

      val sumMolW =
        List.foldl (fn (x, acc) => acc + molWidth x) 0.0 rPrepped
        + List.foldl (fn (x, acc) => acc + molWidth x) 0.0 pPrepped
      val maxMolH =
        List.foldl (fn (x, acc) => Real.max (acc, molHeight x)) 1.0 (rPrepped @ pPrepped)
      val availMolW = Real.max (20.0, innerW - arrowW - Real.fromInt plusCount * plusW - Real.fromInt molGapCount * gapMol)

      val sharedScale =
        if sumMolW <= 1.0e~6 then 16.0
        else
          let
            val sx = availMolW / sumMolW
            val sy = innerH / maxMolH
          in
            Real.min (Real.min (sx, sy), 22.0)
          end

      fun drawPlus (cx : real, cy : real) : Draw.node =
        let
          val para = FontLayout.layoutParagraph {
            book = book,
            typeface = #typeface theme,
            sizePt = Real.max (10.0, #fontSizePt theme * 1.25),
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
        | (mol, _, b, _) :: rest =>
            let
              val mw = Real.max (0.6, #maxX b - #minX b) * sharedScale
              val mh = Real.max (0.6, #maxY b - #minY b) * sharedScale
              val rect = {
                minX = x0,
                minY = cy - 0.5 * mh,
                maxX = x0 + mw,
                maxY = cy + 0.5 * mh
              }
              val mNodes = buildMolNodesInRect (book, opts, mol, rect, SOME sharedScale)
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

      val (xAfterR, nodesAfterR) = drawList (xStart, rPrepped, [])
      val xArrow0 = xAfterR + (if nR > 0 then gapMol else 0.0)
      val xArrow1 = xArrow0 + arrowW - 8.0 * chromeScale
      val arrowY = cy + (if nA > 0 then 12.0 else 0.0)
      val bw = Real.max (0.8, #bondWidthPt theme)
      val arrowLine = Draw.Stroke {
        contours = [[G2.SegLine (G2.pt (xArrow0 + 4.0 * chromeScale, arrowY), G2.pt (xArrow1 - 4.0 * chromeScale, arrowY))]],
        style = {widthPt = bw, cap = P.CapRound, join = P.JoinRound, dash = [], dashOffset = 0.0},
        paint = Draw.Solid (#bondColor theme)
      }
      val arrowHead = Draw.Fill {
        contours = P.polygon (Vector.fromList [
          G2.pt (xArrow1, arrowY),
          G2.pt (xArrow1 - 7.0, arrowY - 3.2),
          G2.pt (xArrow1 - 5.2, arrowY),
          G2.pt (xArrow1 - 7.0, arrowY + 3.2)
        ]),
        rule = Draw.NonZero,
        paint = Draw.Solid (#bondColor theme)
      }

      val agentNodes =
        if nA = 0 then []
        else
          let
            val agScale = sharedScale * 0.65
            val agW = arrowW - 8.0
            val agH = Real.max (18.0, arrowY - pad - 6.0)
            val eachH = agH / Real.fromInt nA
            fun goAgents (k, xs, acc) =
              case xs of
                [] => acc
              | (aMol, _, _, _) :: tl =>
                  let
                    val r = {
                      minX = xArrow0 + 4.0,
                      minY = pad + Real.fromInt k * eachH,
                      maxX = xArrow0 + 4.0 + agW,
                      maxY = pad + Real.fromInt (k + 1) * eachH - 2.0
                    }
                    val ns = buildMolNodesInRect (book, opts, aMol, r, SOME agScale)
                  in
                    goAgents (k + 1, tl, ns @ acc)
                  end
          in
            goAgents (0, aPrepped, [])
          end

      val xProd0 = xArrow0 + arrowW + (if nP > 0 then gapMol else 0.0)
      val (_, allNodes) = drawList (xProd0, pPrepped, arrowHead :: arrowLine :: (agentNodes @ nodesAfterR))
    in
      {
        widthPt = w,
        heightPt = h,
        background = SOME (#background theme),
        root = Draw.Group allNodes
      }
    end

  (* ---- Public: gridToDraw via VizFigure ---- *)

  fun gridToDraw (book : FontBook.t,
                  {cols : int, cellWidthPt : real, cellHeightPt : real, gapPt : real, theme : ChemDrawTheme.t})
                 (items : (string * ChemMol.t) list) : Draw.scene =
    let
      val cw = clampDim (cellWidthPt, 160.0)
      val ch = clampDim (cellHeightPt, 140.0)
      val cN = Int.max (1, cols)
      val gap = if Real.isFinite gapPt andalso gapPt >= 0.0 then gapPt else 8.0
    in
      if List.null items then
        {widthPt = cw, heightPt = ch, background = SOME (#background theme), root = Draw.Empty}
      else
        let
          val vizTh = #base theme
          val labelSz = Real.max (6.5, Real.min (12.0, #fontSizePt theme * 0.9))
          val capH = if List.exists (fn (s, _) => s <> "") items then labelSz + 10.0 else 4.0

          fun makeCell (lbl, mol) =
            let
              val mOpts : options = {
                widthPt = cw,
                heightPt = Real.max (24.0, ch - capH),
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
                      sizePt = labelSz,
                      maxWidthPt = SOME (Real.max (20.0, cw - 8.0)),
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
              val cellScene : Draw.scene = {
                widthPt = cw,
                heightPt = ch,
                background = SOME (#background theme),
                root = Draw.Group ([#root mScene, border] @ capNodes)
              }
            in
              VizFigure.single (VizFigure.fromScene cellScene)
            end

          val figs = List.map makeCell items
          val nItems = List.length figs
          val rN = Int.max (1, (nItems + cN - 1) div cN)
          val fig = VizFigure.withTheme vizTh (VizFigure.grid {rows = rN, cols = cN, gapPt = gap} figs)
        in
          VizFigure.toDraw book fig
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
