(* Pure-geometry 2D molecular coordinate layout, ring-template and spring
   placement, `E`/`Z` double-bond enforcement, overlap resolution, and
   tetrahedral wedge/hash assignment.

   Implements: CHEM_COORD2D *)
structure ChemCoord2d :> CHEM_COORD2D =
struct
  val bondLen = 1.5
  val pi = Math.pi
  val eps = 1.0e~12

  (* ---- 2D Vector Helpers ---- *)

  fun vAdd (u : Geom2d.vec, v : Geom2d.vec) : Geom2d.vec =
    Geom2d.addVecs (u, v)

  fun vSub (u : Geom2d.vec, v : Geom2d.vec) : Geom2d.vec =
    Geom2d.subVecs (u, v)

  fun vScale (s : real, v : Geom2d.vec) : Geom2d.vec =
    Geom2d.scaleVec (s, v)

  fun vRot (v : Geom2d.vec, rad : real) : Geom2d.vec =
    let
      val c = Math.cos rad
      val s = Math.sin rad
    in
      Geom2d.vec (#dx v * c - #dy v * s, #dx v * s + #dy v * c)
    end

  fun vUnitOr (v : Geom2d.vec, fallback : Geom2d.vec) : Geom2d.vec =
    let val n = Geom2d.norm v
    in
      if n > 1.0e~9 then Geom2d.scaleVec (1.0 / n, v)
      else fallback
    end

  fun ptCentroid (pts : Geom2d.point list) : Geom2d.point =
    case pts of
      [] => Geom2d.origin
    | _ =>
        let
          val invN = 1.0 / Real.fromInt (List.length pts)
          val (sx, sy) = List.foldl (fn (p, (ax, ay)) => (ax + #x p, ay + #y p)) (0.0, 0.0) pts
        in
          Geom2d.pt (sx * invN, sy * invN)
        end

  (* ---- Molecule Perception Helpers ---- *)

  fun perceiveForLayout (mol : ChemMol.t) : ChemMol.t * ChemMol.ring_info =
    let
      val pmol =
        case ChemMol.sanitizeState mol of
          ChemMol.Sanitized _ => mol
        | ChemMol.Unsanitized =>
            (ChemPerceive.sanitize ChemPerceive.defaultOptions mol
             handle ChemError.Error _ => mol)
      val ri =
        case ChemMol.ringInfo pmol of
          SOME r => r
        | NONE => ChemPerceive.perceiveRings ChemLimits.defaults pmol
    in
      (pmol, ri)
    end

  fun isSpAtom (mol : ChemMol.t, a : int) : bool =
    let
      val at = ChemMol.atom (mol, a)
    in
      if #hybridization at = ChemMol.Sp then true
      else
        let
          val nbrs = ChemMol.neighbors (mol, a)
          val hasTriple = List.exists (fn (_, b) =>
            #order (ChemMol.bond (mol, b)) = ChemMol.Triple) nbrs
          val dblCount = List.foldl (fn ((_, b), acc) =>
            if #order (ChemMol.bond (mol, b)) = ChemMol.Double then acc + 1 else acc) 0 nbrs
        in
          hasTriple orelse dblCount >= 2
        end
    end

  (* ---- Simple Local CIP-like Priority for E/Z Fallback ---- *)

  fun cmpIntList ([], []) = EQUAL
    | cmpIntList ([], _) = LESS
    | cmpIntList (_, []) = GREATER
    | cmpIntList (x :: xs, y :: ys) =
        case Int.compare (x, y) of
          EQUAL => cmpIntList (xs, ys)
        | ord => ord

  fun cipSigList (mol : ChemMol.t, root : int, prev : int, depth : int) : int list =
    let
      val at = ChemMol.atom (mol, root)
      val z = #atomicNum at
      val iso = Option.getOpt (#isotope at, 0)
    in
      if depth <= 0 then [z, iso]
      else
        let
          val nbrs = List.filter (fn (x, _) => x <> prev) (ChemMol.neighbors (mol, root))
          val childMax =
            List.foldl (fn ((nbr, b), best) =>
              let
                val bd = ChemMol.bond (mol, b)
                val mult =
                  case #order bd of
                    ChemMol.Double => 2
                  | ChemMol.Triple => 3
                  | ChemMol.Quadruple => 4
                  | _ => 1
                val sub = mult :: cipSigList (mol, nbr, root, depth - 1)
              in
                case cmpIntList (sub, best) of
                  GREATER => sub
                | _ => best
              end) [] nbrs
        in
          [z, iso, List.length nbrs] @ childMax
        end
    end

  fun pickDoubleRefAndSide (mol : ChemMol.t, u : int, v : int, b : int)
      : (int option * int option * bool) =
    (* Returns (uRefOpt, vRefOpt, wantTrans) *)
    let
      val bd = ChemMol.bond (mol, b)
      val uNbrs = List.filter (fn (x, _) => x <> v) (ChemMol.neighbors (mol, u))
      val vNbrs = List.filter (fn (x, _) => x <> u) (ChemMol.neighbors (mol, v))
      fun relDir (center, nbr, bx) =
        let
          val bdx = ChemMol.bond (mol, bx)
          val d = #dir bdx
          val fromC = (#src bdx = center andalso #dst bdx = nbr)
        in
          case d of
            ChemMol.DirUp => if fromC then 1 else ~1
          | ChemMol.DirDown => if fromC then ~1 else 1
          | _ => 0
        end
      val uDirOpt = List.find (fn (x, bx) => relDir (u, x, bx) <> 0) uNbrs
      val vDirOpt = List.find (fn (y, by) => relDir (v, y, by) <> 0) vNbrs
      fun bestByCip (center, other, nbrs) =
        case nbrs of
          [] => NONE
        | [(x, _)] => SOME x
        | (x1, _) :: (x2, _) :: _ =>
            let
              val s1 = cipSigList (mol, x1, center, 4)
              val s2 = cipSigList (mol, x2, center, 4)
            in
              case cmpIntList (s1, s2) of
                LESS => SOME x2
              | _ => SOME x1
            end
      fun orientedStereoAtoms () =
        case #stereoAtoms bd of
          NONE => NONE
        | SOME (sa, sb) =>
            let
              val saOnU = List.exists (fn (x, _) => x = sa) uNbrs
              val sbOnV = List.exists (fn (y, _) => y = sb) vNbrs
              val sbOnU = List.exists (fn (x, _) => x = sb) uNbrs
              val saOnV = List.exists (fn (y, _) => y = sa) vNbrs
            in
              if saOnU andalso sbOnV then SOME (sa, sb)
              else if sbOnU andalso saOnV then SOME (sb, sa)
              else NONE
            end
    in
      case (uDirOpt, vDirOpt) of
        (SOME (s1, b1), SOME (s2, b2)) =>
          let
            val d1 = relDir (u, s1, b1)
            val d2 = relDir (v, s2, b2)
            (* Both d1 and d2 are oriented outward from u/v, so equal signs mean cis. *)
            val isCis = (d1 * d2 > 0)
          in
            (SOME s1, SOME s2, not isCis)
          end
      | _ =>
          (case #stereo bd of
             ChemMol.StereoCis =>
               (case orientedStereoAtoms () of
                  SOME (s1, s2) => (SOME s1, SOME s2, false)
                | NONE => (case uNbrs of (x, _) :: _ => SOME x | [] => NONE,
                           case vNbrs of (y, _) :: _ => SOME y | [] => NONE,
                           false))
           | ChemMol.StereoTrans =>
               (case orientedStereoAtoms () of
                  SOME (s1, s2) => (SOME s1, SOME s2, true)
                | NONE => (case uNbrs of (x, _) :: _ => SOME x | [] => NONE,
                           case vNbrs of (y, _) :: _ => SOME y | [] => NONE,
                           true))
           | ChemMol.StereoZ =>
               (case orientedStereoAtoms () of
                  SOME (s1, s2) => (SOME s1, SOME s2, false)
                | NONE => (bestByCip (u, v, uNbrs), bestByCip (v, u, vNbrs), false))
           | ChemMol.StereoE =>
               (case orientedStereoAtoms () of
                  SOME (s1, s2) => (SOME s1, SOME s2, true)
                | NONE => (bestByCip (u, v, uNbrs), bestByCip (v, u, vNbrs), true))
           | _ =>
               (bestByCip (u, v, uNbrs), bestByCip (v, u, vNbrs), true))
    end

  (* ---- Connected Components ---- *)

  fun connectedComponents (mol : ChemMol.t) : int list list =
    let
      val n = ChemMol.atomCount mol
      val seen = Array.array (n, false)
      val comps = ref []
      fun bfs start =
        let
          val q = DynArray.new (16, 0)
          val () = Array.update (seen, start, true)
          val () = DynArray.push (q, start)
          fun step i =
            if i >= DynArray.length q then ()
            else
              let val u = DynArray.sub (q, i)
              in
                List.app (fn (v, _) =>
                  if not (Array.sub (seen, v)) then
                    (Array.update (seen, v, true); DynArray.push (q, v))
                  else ()) (ChemMol.neighbors (mol, u));
                step (i + 1)
              end
          val () = step 0
        in
          ListSort.sort Int.compare (DynArray.toList q)
        end
      fun loop a =
        if a >= n then ()
        else
          (if not (Array.sub (seen, a)) then comps := bfs a :: !comps else ();
           loop (a + 1))
      val () = loop 0
    in
      List.rev (!comps)
    end

  (* ---- Ring System Decomposition and Layout ---- *)

  type ring_rec = {
    atoms : int list,
    bonds : int list,
    atomSet : IntSet.set,
    bondSet : IntSet.set
  }

  type ring_assembly = {
    rings : ring_rec vector,
    atoms : int list,
    atomSet : IntSet.set,
    bonds : (int * int) list
  }

  fun buildRingAssemblies (mol : ChemMol.t, ri : ChemMol.ring_info, compSet : IntSet.set)
      : ring_assembly list =
    let
      val compRings =
        List.mapPartial (fn {atoms, bonds} =>
          case atoms of
            [] => NONE
          | a0 :: _ =>
              if IntSet.member (compSet, a0) then
                SOME {
                  atoms = atoms,
                  bonds = bonds,
                  atomSet = List.foldl (fn (a, s) => IntSet.add (s, a)) IntSet.empty atoms,
                  bondSet = List.foldl (fn (b, s) => IntSet.add (s, b)) IntSet.empty bonds
                }
              else NONE) (#sssr ri)
      val rVec = Vector.fromList compRings
      val numR = Vector.length rVec
    in
      if numR = 0 then []
      else
        let
          val rAdj = Array.array (numR, [])
          fun buildAdj i =
            if i >= numR then ()
            else
              let
                val si = #atomSet (Vector.sub (rVec, i))
                fun scanJ j =
                  if j >= numR then ()
                  else
                    (if not (IntSet.disjoint (si, #atomSet (Vector.sub (rVec, j)))) then
                       (Array.update (rAdj, i, j :: Array.sub (rAdj, i));
                        Array.update (rAdj, j, i :: Array.sub (rAdj, j)))
                     else ();
                     scanJ (j + 1))
              in
                scanJ (i + 1);
                buildAdj (i + 1)
              end
          val () = buildAdj 0

          val seen = Array.array (numR, false)
          val assemblies = ref []
          fun getGroup start =
            let
              val q = DynArray.new (8, 0)
              val () = Array.update (seen, start, true)
              val () = DynArray.push (q, start)
              fun step h =
                if h >= DynArray.length q then ()
                else
                  let val u = DynArray.sub (q, h)
                  in
                    List.app (fn v =>
                      if not (Array.sub (seen, v)) then
                        (Array.update (seen, v, true); DynArray.push (q, v))
                      else ()) (Array.sub (rAdj, u));
                    step (h + 1)
                  end
              val () = step 0
              val rIdxs = ListSort.sort Int.compare (DynArray.toList q)
              val subRings = Vector.fromList (List.map (fn idx => Vector.sub (rVec, idx)) rIdxs)
              val aSet = Vector.foldl (fn (r, s) =>
                IntSet.union (s, #atomSet r)) IntSet.empty subRings
              val aList = IntSet.toList aSet
              val bSet = Vector.foldl (fn (r, s) =>
                IntSet.union (s, #bondSet r)) IntSet.empty subRings
              (* Also include any bond in mol whose both endpoints lie in aSet *)
              val m = ChemMol.bondCount mol
              fun collectEdges (b, acc) =
                if b >= m then List.rev acc
                else
                  let val bd = ChemMol.bond (mol, b)
                  in
                    if IntSet.member (aSet, #src bd) andalso IntSet.member (aSet, #dst bd)
                       orelse IntSet.member (bSet, b)
                    then collectEdges (b + 1, (#src bd, #dst bd) :: acc)
                    else collectEdges (b + 1, acc)
                  end
            in
              {
                rings = subRings,
                atoms = aList,
                atomSet = aSet,
                bonds = collectEdges (0, [])
              }
            end
          fun loop i =
            if i >= numR then ()
            else
              (if not (Array.sub (seen, i)) then
                 assemblies := getGroup i :: !assemblies
               else ();
               loop (i + 1))
          val () = loop 0
        in
          (* Place largest ring assemblies first *)
          ListSort.sort (fn (a1, a2) =>
            case Int.compare (List.length (#atoms a2), List.length (#atoms a1)) of
              EQUAL => Int.compare (hd (#atoms a1), hd (#atoms a2))
            | ord => ord) (!assemblies)
        end
    end

  fun placeRegularPolygon (atoms : int list, center : Geom2d.point, startAngle : real)
      : (int * Geom2d.point) list =
    case atoms of
      [] => []
    | [a] => [(a, center)]
    | [a, b] =>
        let
          val dx = 0.5 * bondLen * Math.cos startAngle
          val dy = 0.5 * bondLen * Math.sin startAngle
        in
          [(a, Geom2d.pt (#x center + dx, #y center + dy)),
           (b, Geom2d.pt (#x center - dx, #y center - dy))]
        end
    | _ =>
        let
          val k = List.length atoms
          val fk = Real.fromInt k
          val radius = (0.5 * bondLen) / Math.sin (pi / fk)
          val step = 2.0 * pi / fk
          fun go ([], _) = []
            | go (a :: rest, i) =
                let
                  val ang = startAngle + Real.fromInt i * step
                  val p = Geom2d.pt (#x center + radius * Math.cos ang,
                                     #y center + radius * Math.sin ang)
                in
                  (a, p) :: go (rest, i + 1)
                end
        in
          go (atoms, 0)
        end

  fun rotateListToStart (xs : int list, target : int) : int list =
    let
      fun split ([], acc) = List.rev acc
        | split (h :: t, acc) =
            if h = target then (h :: t) @ List.rev acc
            else split (t, h :: acc)
    in
      split (xs, [])
    end

  fun isBridgedAssembly (ra : ring_assembly) : bool =
    let
      val rings = #rings ra
      val nr = Vector.length rings
    in
      if nr <= 1 then false
      else
        let
          (* Check if any pair of rings shares >= 3 atoms or >= 2 bonds *)
          fun checkPairs i =
            if i >= nr then false
            else
              let
                val ri = Vector.sub (rings, i)
                fun checkJ j =
                  if j >= nr then false
                  else
                    let
                      val rj = Vector.sub (rings, j)
                      val sharedA = IntSet.size (IntSet.intersection (#atomSet ri, #atomSet rj))
                      val sharedB = IntSet.size (IntSet.intersection (#bondSet ri, #bondSet rj))
                    in
                      if sharedA >= 3 orelse sharedB >= 2 then true
                      else checkJ (j + 1)
                    end
              in
                if checkJ (i + 1) then true else checkPairs (i + 1)
              end
          (* Also check if any bond belongs to >= 3 SSSR rings *)
          val bondCounts =
            Vector.foldl (fn (r, mp) =>
              List.foldl (fn (b, acc) =>
                let val c = case IntMap.find (acc, b) of SOME v => v + 1 | NONE => 1
                in IntMap.insert (acc, b, c)
                end) mp (#bonds r)) IntMap.empty rings
          val sharedBy3 = IntMap.exists (fn c => c >= 3) bondCounts
        in
          checkPairs 0 orelse sharedBy3
        end
    end

  fun solveAssemblyKamadaKawai (ra : ring_assembly) : (int * Geom2d.point) list =
    let
      val atoms = #atoms ra
      val k = List.length atoms
      val atomVec = Vector.fromList atoms
    in
      if k = 0 then []
      else if k > 256 then
        (* Large bridged assembly fallback: deterministic golden-spiral placement avoiding O(k^2) OOM *)
        List.tabulate (k, fn i =>
          let
            val fi = Real.fromInt i
            val r = bondLen * 0.85 * Math.sqrt (fi + 1.0)
            val th = fi * 2.399963229728653
          in
            (Vector.sub (atomVec, i), Geom2d.pt (r * Math.cos th, r * Math.sin th))
          end)
      else
        let
          val idxMap =
            let
              val (_, mp) = List.foldl (fn (a, (i, m)) => (i + 1, IntMap.insert (m, a, i)))
                (0, IntMap.empty) atoms
            in
              mp
            end
          fun denseOf a = valOf (IntMap.find (idxMap, a))
          val denseEdges =
            List.map (fn (u, v) => (denseOf u, denseOf v)) (#bonds ra)
          val adj = Array.array (k, [])
          val () = List.app (fn (u, v) =>
            (Array.update (adj, u, v :: Array.sub (adj, u));
             Array.update (adj, v, u :: Array.sub (adj, v)))) denseEdges

          (* All-pairs shortest graph distances *)
          val distMat = Array.array (k * k, k + 1)
          val bfsRank = Array.array (k, 0)
          val bfsDepth = Array.array (k, 0)
          fun runBfs src =
            let
              val q = DynArray.new (k, 0)
              val () = Array.update (distMat, src * k + src, 0)
              val () = DynArray.push (q, src)
              fun step h =
                if h >= DynArray.length q then ()
                else
                  let
                    val u = DynArray.sub (q, h)
                    val du = Array.sub (distMat, src * k + u)
                  in
                    List.app (fn v =>
                      if Array.sub (distMat, src * k + v) > du + 1 then
                        (Array.update (distMat, src * k + v, du + 1);
                         DynArray.push (q, v))
                      else ()) (Array.sub (adj, u));
                    step (h + 1)
                  end
              val () = step 0
            in
              if src = 0 then
                DynArray.appi (fn (rank, u) =>
                  (Array.update (bfsRank, u, rank);
                   Array.update (bfsDepth, u, Array.sub (distMat, u)))) q
              else ()
            end
          fun allBfs i = if i >= k then () else (runBfs i; allBfs (i + 1))
          val () = allBfs 0

          (* Non-degenerate deterministic multi-start 2D initializations *)
          fun makeSeed (seedId : int) : RealVector.vector =
            RealVector.tabulate (2 * k, fn idx =>
              let
                val i = idx div 2
                val isY = (idx mod 2 = 1)
                val fk = Real.fromInt (Int.max (1, k))
                val fi = Real.fromInt i
              in
                if seedId = 0 then
                  let
                    val d = Real.fromInt (Array.sub (bfsDepth, i))
                    val r = bondLen * (0.45 + 0.72 * d + 0.14 * Real.fromInt ((i * 7 + 3) mod 5) / 5.0)
                    val th = (2.0 * pi * Real.fromInt (Array.sub (bfsRank, i)) / fk)
                             + 0.13 * Math.sin (1.7 * fi)
                  in
                    if isY then r * Math.sin th else r * Math.cos th
                  end
                else if seedId = 1 then
                  let
                    val r = bondLen * fk / (2.0 * pi)
                    val th = 2.0 * pi * fi / fk
                    val rPert = r * (1.0 + 0.08 * Math.cos (2.3 * fi))
                  in
                    if isY then rPert * Math.sin th else rPert * Math.cos th
                  end
                else if seedId = 2 then
                  let
                    val inner = (Array.sub (bfsDepth, i) mod 2 = 1)
                    val r = if inner then 0.75 * bondLen else 1.55 * bondLen
                    val th = 2.0 * pi * Real.fromInt (Array.sub (bfsRank, i)) / fk
                             + (if inner then 0.31 else 0.0)
                  in
                    if isY then r * Math.sin th else r * Math.cos th
                  end
                else
                  let
                    val r = bondLen * 0.75 * Math.sqrt (fi + 1.0)
                    val th = fi * 2.399963229728653
                  in
                    if isY then r * Math.sin th else r * Math.cos th
                  end
              end)

          fun evalKK (bondWeight : real, repWeight : real, repCut : real) (v : RealVector.vector)
              : real * RealVector.vector =
            let
              val g = RealArray.array (2 * k, 0.0)
              val eRef = ref 0.0
              fun loopI i =
                if i >= k then ()
                else
                  let
                    val xi = RealVector.sub (v, 2 * i)
                    val yi = RealVector.sub (v, 2 * i + 1)
                    fun loopJ j =
                      if j >= k then ()
                      else
                        let
                          val xj = RealVector.sub (v, 2 * j)
                          val yj = RealVector.sub (v, 2 * j + 1)
                          val dx = xi - xj
                          val dy = yi - yj
                          val d2 = dx * dx + dy * dy + 1.0e~12
                          val d = Math.sqrt d2
                          val dg = Array.sub (distMat, i * k + j)
                          val dgReal = Real.fromInt dg
                          val (target, w) =
                            if dg = 1 then (bondLen, bondWeight)
                            else (bondLen * 0.84 * dgReal, 2.5 / (dgReal * dgReal))
                          val diff = d - target
                          val () = eRef := !eRef + w * diff * diff
                          val fac0 = 2.0 * w * diff / d
                          val (eRep, facRep) =
                            if dg >= 2 andalso d < repCut then
                              let val rd = repCut - d
                              in (repWeight * rd * rd, ~2.0 * repWeight * rd / d)
                              end
                            else (0.0, 0.0)
                          val () = eRef := !eRef + eRep
                          val fac = fac0 + facRep
                          val gx = fac * dx
                          val gy = fac * dy
                        in
                          RealArray.update (g, 2 * i, RealArray.sub (g, 2 * i) + gx);
                          RealArray.update (g, 2 * i + 1, RealArray.sub (g, 2 * i + 1) + gy);
                          RealArray.update (g, 2 * j, RealArray.sub (g, 2 * j) - gx);
                          RealArray.update (g, 2 * j + 1, RealArray.sub (g, 2 * j + 1) - gy);
                          loopJ (j + 1)
                        end
                  in
                    loopJ (i + 1);
                    loopI (i + 1)
                  end
              val () = loopI 0
            in
              (!eRef, RealArray.vector g)
            end

          fun runLbfgs (bw, rw, rc, startVec, iters) =
            let
              val res =
                Optimize.lbfgs {
                  objective = fn x => #1 (evalKK (bw, rw, rc) x),
                  grad = fn x => #2 (evalKK (bw, rw, rc) x),
                  initial = startVec,
                  historySize = 10,
                  gradTol = 1.0e~4,
                  stepTol = 1.0e~7,
                  maxIter = iters
                }
              val p = #params res
            in
              if RealVector.all Real.isFinite p then p else startVec
            end
            handle MathError.Error _ => startVec

          fun layoutScore (v : RealVector.vector) : real =
            if not (RealVector.all Real.isFinite v) then Real.posInf
            else
              let
                val (e, _) = evalKK (35.0, 180.0, 0.98 * bondLen) v
              in
                if not (Real.isFinite e) then Real.posInf
                else
                  let
                    val minNb = ref 1.0e9
                    fun scanI i =
                      if i >= k then ()
                      else
                        let
                          val xi = RealVector.sub (v, 2 * i)
                          val yi = RealVector.sub (v, 2 * i + 1)
                          fun scanJ j =
                            if j >= k then ()
                            else
                              (if Array.sub (distMat, i * k + j) >= 2 then
                                 let
                                   val dx = xi - RealVector.sub (v, 2 * j)
                                   val dy = yi - RealVector.sub (v, 2 * j + 1)
                                   val d = Math.sqrt (dx * dx + dy * dy)
                                 in
                                   if d < !minNb then minNb := d else ()
                                 end
                               else ();
                               scanJ (j + 1))
                        in
                          scanJ (i + 1);
                          scanI (i + 1)
                        end
                    val () = scanI 0
                  in
                    if !minNb < 0.72 * bondLen then e + 1000.0 * (bondLen - !minNb)
                    else e
                  end
              end

          val candidates = List.tabulate (4, fn sid =>
            let
              val s0 = makeSeed sid
              val s1 = runLbfgs (24.0, 140.0, 0.95 * bondLen, s0, 200)
            in
              runLbfgs (40.0, 180.0, 0.98 * bondLen, s1, 120)
            end)

          val bestVec =
            let
              val initSeed = makeSeed 0
              val (chosen, _) =
                List.foldl (fn (c, (bV, bS)) =>
                  let val sc = layoutScore c
                  in if Real.isFinite sc andalso sc < bS then (c, sc) else (bV, bS)
                  end) (initSeed, Real.posInf) candidates
            in
              chosen
            end
        in
          List.tabulate (k, fn i =>
            (Vector.sub (atomVec, i), Geom2d.pt (RealVector.sub (bestVec, 2 * i), RealVector.sub (bestVec, 2 * i + 1))))
        end
    end

  fun layoutRingAssembly (ra : ring_assembly) : (int * Geom2d.point) list =
    let
      val rings = #rings ra
      val nr = Vector.length rings
    in
      if nr = 0 then []
      else if nr = 1 then
        let
          val r0 = Vector.sub (rings, 0)
          val k = List.length (#atoms r0)
          val ang0 = if k = 6 then pi / 6.0 else 0.0
        in
          placeRegularPolygon (#atoms r0, Geom2d.origin, ang0)
        end
      else if isBridgedAssembly ra then
        solveAssemblyKamadaKawai ra
      else
        let
          (* Greedy BFS polygon placement with fusion/spiro handling *)
          val posMap = ref (IntMap.empty : Geom2d.point IntMap.map)
          val placedRings = Array.array (nr, false)
          val ringCentroids = Array.array (nr, Geom2d.origin)

          (* Pick largest ring as root *)
          val rootIdx =
            let
              fun findBest (i, bestI, bestSz) =
                if i >= nr then bestI
                else
                  let val sz = List.length (#atoms (Vector.sub (rings, i)))
                  in
                    if sz > bestSz then findBest (i + 1, i, sz)
                    else findBest (i + 1, bestI, bestSz)
                  end
            in
              findBest (0, 0, ~1)
            end

          val r0 = Vector.sub (rings, rootIdx)
          val k0 = List.length (#atoms r0)
          val ang0 = if k0 = 6 then pi / 6.0 else 0.0
          val pts0 = placeRegularPolygon (#atoms r0, Geom2d.origin, ang0)
          val () = List.app (fn (a, p) => posMap := IntMap.insert (!posMap, a, p)) pts0
          val () = Array.update (placedRings, rootIdx, true)
          val () = Array.update (ringCentroids, rootIdx, ptCentroid (List.map #2 pts0))

          fun findNextRing () : (int * int) option =
            (* Returns (unplacedRingIdx, parentPlacedRingIdx) prioritizing 2-atom fused, then 1-atom spiro, then other *)
            let
              val best = ref NONE
              val bestScore = ref ~1
              fun scan i =
                if i >= nr then ()
                else if Array.sub (placedRings, i) then scan (i + 1)
                else
                  let
                    val ri = Vector.sub (rings, i)
                    val placedCount =
                      List.foldl (fn (a, c) =>
                        if isSome (IntMap.find (!posMap, a)) then c + 1 else c) 0 (#atoms ri)
                  in
                    if placedCount > 0 then
                      let
                        fun scanP p =
                          if p >= nr then ()
                          else if not (Array.sub (placedRings, p)) then scanP (p + 1)
                          else
                            let
                              val rp = Vector.sub (rings, p)
                              val shA = IntSet.size (IntSet.intersection (#atomSet ri, #atomSet rp))
                              val shB = IntSet.size (IntSet.intersection (#bondSet ri, #bondSet rp))
                              val sc =
                                if shA = 2 andalso shB = 1 andalso placedCount = 2 then 1000
                                else if shA = 1 andalso shB = 0 andalso placedCount = 1 then 500
                                else if shA >= 2 then 200 + placedCount
                                else if shA = 1 then 100 + placedCount
                                else 0
                            in
                              if sc > !bestScore then
                                (bestScore := sc; best := SOME (i, p))
                              else ();
                              scanP (p + 1)
                            end
                      in
                        scanP 0
                      end
                    else ();
                    scan (i + 1)
                  end
              val () = scan 0
            in
              !best
            end

          val failedGreedy = ref false

          fun placeNextLoop () =
            case findNextRing () of
              NONE => ()
            | SOME (rIdx, pIdx) =>
                let
                  val rq = Vector.sub (rings, rIdx)
                  val rp = Vector.sub (rings, pIdx)
                  val qAtoms = #atoms rq
                  val k = List.length qAtoms
                  val fk = Real.fromInt k
                  val cP = Array.sub (ringCentroids, pIdx)
                  val placedInQ = List.filter (fn a => isSome (IntMap.find (!posMap, a))) qAtoms
                in
                  case placedInQ of
                    [s] =>
                      (* Spiro junction *)
                      let
                        val pS = valOf (IntMap.find (!posMap, s))
                        val pAtoms = #atoms rp
                        val pVec = Vector.fromList pAtoms
                        val plen = Vector.length pVec
                        fun findIdx i =
                          if i >= plen then 0
                          else if Vector.sub (pVec, i) = s then i
                          else findIdx (i + 1)
                        val si = findIdx 0
                        val nPrev = Vector.sub (pVec, (si + plen - 1) mod plen)
                        val nNext = Vector.sub (pVec, (si + 1) mod plen)
                        val vOut =
                          case (IntMap.find (!posMap, nPrev), IntMap.find (!posMap, nNext)) of
                            (SOME pp, SOME pn) =>
                              vAdd (Geom2d.subPt (pS, pp), Geom2d.subPt (pS, pn))
                          | _ => Geom2d.subPt (pS, cP)
                        val uOut = vUnitOr (vOut, vUnitOr (Geom2d.subPt (pS, cP), Geom2d.vec (1.0, 0.0)))
                        val radius = (0.5 * bondLen) / Math.sin (pi / fk)
                        val cQ = Geom2d.addVec (pS, vScale (radius, uOut))
                        val angS = Math.atan2 (#y pS - #y cQ, #x pS - #x cQ)
                        val rotAtoms = rotateListToStart (qAtoms, s)
                        val pts = placeRegularPolygon (rotAtoms, cQ, angS)
                      in
                        List.app (fn (a, pt) =>
                          if not (isSome (IntMap.find (!posMap, a))) then
                            posMap := IntMap.insert (!posMap, a, pt)
                          else ()) pts;
                        Array.update (placedRings, rIdx, true);
                        Array.update (ringCentroids, rIdx, cQ);
                        placeNextLoop ()
                      end
                  | [u0, v0] =>
                      (* Check if u0 and v0 are adjacent in rq *)
                      let
                        val rot0 = rotateListToStart (qAtoms, u0)
                        val isAdjForward =
                          case rot0 of
                            _ :: second :: _ => second = v0
                          | _ => false
                        val orderedQ =
                          if isAdjForward then rot0
                          else rotateListToStart (List.rev qAtoms, u0)
                        val isAdj =
                          case orderedQ of
                            _ :: second :: _ => second = v0
                          | _ => false
                      in
                        if not isAdj then
                          (failedGreedy := true)
                        else
                          let
                            val pU = valOf (IntMap.find (!posMap, u0))
                            val pV = valOf (IntMap.find (!posMap, v0))
                            val mid = Geom2d.lerpPt 0.5 (pU, pV)
                            val edgeVec = Geom2d.subPt (pV, pU)
                            val edgeLen = Geom2d.norm edgeVec
                          in
                            if edgeLen < 1.0e~6 then
                              (failedGreedy := true)
                            else
                              let
                                val e = vScale (1.0 / edgeLen, edgeVec)
                                val nLeft = Geom2d.vec (~(#dy e), #dx e)
                                val nRight = Geom2d.vec (#dy e, ~(#dx e))
                                val sideP = Geom2d.cross (e, Geom2d.subPt (cP, mid))
                                val (nOut, stepSign) =
                                  if sideP >= 0.0 then (nRight, ~1.0)
                                  else (nLeft, 1.0)
                                val apothem = (0.5 * edgeLen) / Math.tan (pi / fk)
                                val radius = (0.5 * edgeLen) / Math.sin (pi / fk)
                                val cQ = Geom2d.addVec (mid, vScale (apothem, nOut))
                                val angU = Math.atan2 (#y pU - #y cQ, #x pU - #x cQ)
                                val stepAng = stepSign * (2.0 * pi / fk)
                                fun placeQ ([], _) = ()
                                  | placeQ (a :: rest, j) =
                                      (if j >= 2 andalso not (isSome (IntMap.find (!posMap, a))) then
                                         let
                                           val ang = angU + Real.fromInt j * stepAng
                                           val pt = Geom2d.pt (#x cQ + radius * Math.cos ang,
                                                               #y cQ + radius * Math.sin ang)
                                         in
                                           posMap := IntMap.insert (!posMap, a, pt)
                                         end
                                       else ();
                                       placeQ (rest, j + 1))
                              in
                                placeQ (orderedQ, 0);
                                Array.update (placedRings, rIdx, true);
                                Array.update (ringCentroids, rIdx, cQ);
                                placeNextLoop ()
                              end
                          end
                      end
                  | _ =>
                      (* Peri-fused or complex shared path: fallback to spring solver *)
                      (failedGreedy := true)
                end

          val () = placeNextLoop ()

          (* Validate greedy placement: all atoms placed, good bond lengths, no collisions *)
          val allPlaced = List.all (fn a => isSome (IntMap.find (!posMap, a))) (#atoms ra)
          val qualityOk =
            not (!failedGreedy) andalso allPlaced andalso
            let
              val ptsArr = Array.fromList (List.map (fn a => (a, valOf (IntMap.find (!posMap, a)))) (#atoms ra))
              val len = Array.length ptsArr
              val bondsOk = List.all (fn (u, v) =>
                let
                  val pu = valOf (IntMap.find (!posMap, u))
                  val pv = valOf (IntMap.find (!posMap, v))
                  val d = Geom2d.dist (pu, pv)
                in
                  d >= 0.72 * bondLen andalso d <= 1.35 * bondLen
                end) (#bonds ra)
              fun noClash i =
                if i >= len then true
                else
                  let
                    val (_, piPt) = Array.sub (ptsArr, i)
                    fun scanJ j =
                      if j >= len then true
                      else
                        let
                          val (_, pjPt) = Array.sub (ptsArr, j)
                          val d = Geom2d.dist (piPt, pjPt)
                        in
                          if d < 0.68 * bondLen then false else scanJ (j + 1)
                        end
                  in
                    if scanJ (i + 1) then noClash (i + 1) else false
                  end
            in
              bondsOk andalso noClash 0
            end
        in
          if qualityOk then
            List.map (fn a => (a, valOf (IntMap.find (!posMap, a)))) (#atoms ra)
          else
            solveAssemblyKamadaKawai ra
        end
    end

  (* ---- Tree Diameter and Subtree Weights for Acyclic Backbone Layout ---- *)

  fun treeDiameterStart (mol : ChemMol.t, compAtoms : int list) : int =
    case compAtoms of
      [] => 0
    | [a] => a
    | a0 :: _ =>
        let
          val n = ChemMol.atomCount mol
          fun farthestFrom src =
            let
              val dist = Array.array (n, ~1)
              val q = DynArray.new (List.length compAtoms, 0)
              val () = Array.update (dist, src, 0)
              val () = DynArray.push (q, src)
              val bestA = ref src
              val bestD = ref 0
              fun step h =
                if h >= DynArray.length q then ()
                else
                  let
                    val u = DynArray.sub (q, h)
                    val du = Array.sub (dist, u)
                    val () =
                      if du > !bestD then (bestD := du; bestA := u) else ()
                  in
                    List.app (fn (v, _) =>
                      if Array.sub (dist, v) < 0 then
                        (Array.update (dist, v, du + 1); DynArray.push (q, v))
                      else ()) (ChemMol.neighbors (mol, u));
                    step (h + 1)
                  end
              val () = step 0
            in
              !bestA
            end
          val end1 = farthestFrom a0
          val end2 = farthestFrom end1
        in
          Int.min (end1, end2)
        end

  (* ---- Full Component 2D Layout ---- *)

  fun layoutComponent (mol : ChemMol.t, ri : ChemMol.ring_info, compAtoms : int list)
      : (int * Geom2d.point) list =
    case compAtoms of
      [] => []
    | [a] => [(a, Geom2d.origin)]
    | [a, b] => [(a, Geom2d.origin), (b, Geom2d.pt (bondLen, 0.0))]
    | _ =>
        let
          val n = ChemMol.atomCount mol
          val m = ChemMol.bondCount mol
          val compSet = List.foldl (fn (a, s) => IntSet.add (s, a)) IntSet.empty compAtoms
          val assemblies = buildRingAssemblies (mol, ri, compSet)

          (* Map each atom in a ring assembly to its assembly index *)
          val atomToAssembly = Array.array (n, ~1)
          val assemblyVec = Vector.fromList assemblies
          val () = Vector.appi (fn (ai, ra) =>
            List.app (fn a => Array.update (atomToAssembly, a, ai)) (#atoms ra)) assemblyVec

          val placed = Array.array (n, false)
          val pos = Array.array (n, Geom2d.origin)
          val parentArr = Array.array (n, ~1)
          val assemblyDone = Array.array (Vector.length assemblyVec, false)
          val queue = DynArray.new (List.length compAtoms, 0)

          fun placeAtom (a, p, par) =
            (Array.update (placed, a, true);
             Array.update (pos, a, p);
             Array.update (parentArr, a, par);
             DynArray.push (queue, a))

          (* Longest acyclic path depth from an unplaced atom (bounded visit budget) *)
          fun unplacedSubtreeSpan (start : int, fromAtom : int) : int * int =
            let
              val visited = ref (IntSet.singleton fromAtom)
              val visitCnt = ref 0
              val maxSpanVisits = 256
              fun dfs (u, d) =
                if !visitCnt >= maxSpanVisits then (d, 0)
                else
                  let
                    val () = (visited := IntSet.add (!visited, u); visitCnt := !visitCnt + 1)
                    val nbrs = ChemMol.neighbors (mol, u)
                    val (maxD, cnt) =
                      List.foldl (fn ((v, _), (md, c)) =>
                        if !visitCnt >= maxSpanVisits orelse Array.sub (placed, v) orelse IntSet.member (!visited, v) then (md, c)
                        else
                          let val (vd, vc) = dfs (v, d + 1)
                          in (Int.max (md, vd), c + vc)
                          end) (d, 1) nbrs
                  in
                    (maxD, cnt)
                  end
            in
              dfs (start, 1)
            end

          fun sortUnplacedNbrs (u : int, nbrs : (int * int) list) : (int * int) list =
            case nbrs of
              [] => []
            | [_] => nbrs
            | _ =>
                let
                  val scored = List.map (fn (v, b) =>
                    let
                      val (depth, cnt) = unplacedSubtreeSpan (v, u)
                      val z = #atomicNum (ChemMol.atom (mol, v))
                      val isHeavy = if z = 1 then 0 else 1
                    in
                      ((isHeavy, depth, cnt, z, ~v), (v, b))
                    end) nbrs
                  val sorted = ListSort.sort (fn (((h1, d1, c1, z1, nv1), _), ((h2, d2, c2, z2, nv2), _)) =>
                    case Int.compare (h2, h1) of
                      EQUAL =>
                        (case Int.compare (d2, d1) of
                           EQUAL =>
                             (case Int.compare (c2, c1) of
                                EQUAL =>
                                  (case Int.compare (z2, z1) of
                                     EQUAL => Int.compare (nv2, nv1)
                                   | ord => ord)
                              | ord => ord)
                         | ord => ord)
                    | ord => ord) scored
                in
                  List.map #2 sorted
                end

          (* Attach an unplaced ring assembly anchored at atom v coming from u at pV *)
          fun attachRingAssembly (ai : int, anchorV : int, fromU : int, pV : Geom2d.point) : unit =
            let
              val () = Array.update (assemblyDone, ai, true)
              val ra = Vector.sub (assemblyVec, ai)
              val localPts = layoutRingAssembly ra
              val cent = ptCentroid (List.map #2 localPts)
              val anchorLocal =
                case List.find (fn (a, _) => a = anchorV) localPts of
                  SOME (_, pt) => pt
                | NONE => cent
              val outDesired = vUnitOr (Geom2d.subPt (pV, Array.sub (pos, fromU)), Geom2d.vec (1.0, 0.0))
              val localOut =
                let
                  val dC = Geom2d.subPt (cent, anchorLocal)
                in
                  if Geom2d.norm dC > 1.0e~6 then Geom2d.normalize dC
                  else
                    (* Anchor sits at centroid (symmetric): average vector of ring neighbors *)
                    let
                      val localMap = List.foldl (fn ((a, p), mp) => IntMap.insert (mp, a, p))
                        IntMap.empty localPts
                      val sumV = List.foldl (fn ((nbr, _), acc) =>
                        if Array.sub (atomToAssembly, nbr) = ai then
                          case IntMap.find (localMap, nbr) of
                            SOME np => vAdd (acc, Geom2d.subPt (np, anchorLocal))
                          | NONE => acc
                        else acc) Geom2d.zeroVec (ChemMol.neighbors (mol, anchorV))
                    in
                      vUnitOr (sumV, Geom2d.vec (1.0, 0.0))
                    end
                end
              val angDesired = Math.atan2 (#dy outDesired, #dx outDesired)
              val angLocal = Math.atan2 (#dy localOut, #dx localOut)
              val rotAng = angDesired - angLocal
            in
              List.app (fn (a, lpt) =>
                let
                  val rel = Geom2d.subPt (lpt, anchorLocal)
                  val rVec = vRot (rel, rotAng)
                  val worldPt = Geom2d.addVec (pV, rVec)
                in
                  if a = anchorV then
                    placeAtom (a, pV, fromU)
                  else
                    placeAtom (a, worldPt, anchorV)
                end) localPts
            end

          (* Initial placement *)
          val () =
            if Vector.length assemblyVec > 0 then
              let
                val ra0 = Vector.sub (assemblyVec, 0)
                val () = Array.update (assemblyDone, 0, true)
                val pts0 = layoutRingAssembly ra0
                val cent0 = ptCentroid (List.map #2 pts0)
              in
                List.app (fn (a, pt) =>
                  let val shifted = Geom2d.pt (#x pt - #x cent0, #y pt - #y cent0)
                  in placeAtom (a, shifted, ~1)
                  end) pts0
              end
            else
              let
                val v0 = treeDiameterStart (mol, compAtoms)
                val () = placeAtom (v0, Geom2d.origin, ~1)
                val nbrs0 = sortUnplacedNbrs (v0, ChemMol.neighbors (mol, v0))
              in
                case nbrs0 of
                  [] => ()
                | (v1, _) :: _ =>
                    let
                      val ang =
                        if isSpAtom (mol, v0) orelse isSpAtom (mol, v1) then 0.0
                        else ~(pi / 6.0)
                      val p1 = Geom2d.pt (bondLen * Math.cos ang, bondLen * Math.sin ang)
                    in
                      placeAtom (v1, p1, v0)
                    end
              end

          (* BFS outward placement *)
          fun processAtom (u : int) : unit =
            let
              val pU = Array.sub (pos, u)
              val allNbrs = ChemMol.neighbors (mol, u)
              val placedNbrs = List.filter (fn (x, _) => Array.sub (placed, x)) allNbrs
              val unplacedNbrs = sortUnplacedNbrs (u, List.filter (fn (x, _) => not (Array.sub (placed, x))) allNbrs)
            in
              if List.null unplacedNbrs then ()
              else
                let
                  val dirs =
                    case (placedNbrs, List.length unplacedNbrs) of
                      ([], 1) => [Geom2d.vec (1.0, 0.0)]
                    | ([], 2) =>
                        if isSpAtom (mol, u) then [Geom2d.vec (1.0, 0.0), Geom2d.vec (~1.0, 0.0)]
                        else [Geom2d.vec (Math.cos (pi / 6.0), Math.sin (pi / 6.0)),
                              Geom2d.vec (~(Math.cos (pi / 6.0)), Math.sin (pi / 6.0))]
                    | ([], _) =>
                        let val k = List.length unplacedNbrs
                        in
                          List.tabulate (k, fn i =>
                            let val ang = 2.0 * pi * Real.fromInt i / Real.fromInt k
                            in Geom2d.vec (Math.cos ang, Math.sin ang)
                            end)
                        end
                    | ([(p, b_pu)], k) =>
                        let
                          val pP = Array.sub (pos, p)
                          val inDir = vUnitOr (Geom2d.subPt (pU, pP), Geom2d.vec (1.0, 0.0))
                        in
                          if isSpAtom (mol, u) then
                            if k = 1 then [inDir]
                            else if k = 2 then [inDir, vRot (inDir, 2.0 * pi / 3.0)]
                            else List.tabulate (k, fn i =>
                               vRot (inDir, Real.fromInt i * (2.0 * pi / Real.fromInt (k + 1))))
                          else if k = 1 then
                            let
                              val bd_pu = ChemMol.bond (mol, b_pu)
                              val (v1, _) = hd unplacedNbrs
                              val pNbrsExclU = List.filter (fn (x, _) => x <> u andalso Array.sub (placed, x))
                                (ChemMol.neighbors (mol, p))
                            in
                              if #order bd_pu = ChemMol.Double andalso not (List.null pNbrsExclU) then
                                (* Enforce E/Z double-bond geometry *)
                                let
                                  val (uRefOpt, vRefOpt, wantTrans) = pickDoubleRefAndSide (mol, p, u, b_pu)
                                  val sP =
                                    case uRefOpt of
                                      SOME r =>
                                        if Array.sub (placed, r) then r else #1 (hd pNbrsExclU)
                                    | NONE => #1 (hd pNbrsExclU)
                                  val pSP = Array.sub (pos, sP)
                                  val sideP = Geom2d.cross (inDir, Geom2d.subPt (pSP, pP))
                                  val candPlus = vRot (inDir, pi / 3.0)
                                  val candMinus = vRot (inDir, ~(pi / 3.0))
                                  val cPlus = Geom2d.cross (inDir, candPlus)
                                  val needSameSide =
                                    case vRefOpt of
                                      SOME vr => if vr = v1 then not wantTrans else wantTrans
                                    | NONE => not wantTrans
                                  val pickPlus =
                                    if Real.abs sideP < 1.0e~6 then true
                                    else if needSameSide then cPlus * sideP > 0.0
                                    else cPlus * sideP < 0.0
                                in
                                  [if pickPlus then candPlus else candMinus]
                                end
                              else
                                (* Trans zigzag based on grandparent turn direction *)
                                let
                                  val gpOpt =
                                    let val gp = Array.sub (parentArr, p)
                                    in
                                      if gp >= 0 andalso gp <> u andalso Array.sub (placed, gp) then SOME gp
                                      else
                                        case pNbrsExclU of
                                          (x, _) :: _ => SOME x
                                        | [] => NONE
                                    end
                                  val candPlus = vRot (inDir, pi / 3.0)
                                  val candMinus = vRot (inDir, ~(pi / 3.0))
                                in
                                  case gpOpt of
                                    SOME gp =>
                                      let
                                        val gpDir = vUnitOr (Geom2d.subPt (pP, Array.sub (pos, gp)), inDir)
                                        val turnP = Geom2d.cross (gpDir, inDir)
                                      in
                                        if turnP > 1.0e~5 then [candMinus]
                                        else if turnP < ~1.0e~5 then [candPlus]
                                        else if #dy inDir >= 0.0 then [candMinus]
                                        else [candPlus]
                                      end
                                  | NONE =>
                                      if #dy inDir >= 0.0 then [candMinus] else [candPlus]
                                end
                            end
                          else if k = 2 then
                            let
                              val bd_pu = ChemMol.bond (mol, b_pu)
                              val (v1, _) = List.nth (unplacedNbrs, 0)
                              val (v2, _) = List.nth (unplacedNbrs, 1)
                              val pNbrsExclU = List.filter (fn (x, _) => x <> u andalso Array.sub (placed, x))
                                (ChemMol.neighbors (mol, p))
                              val candPlus = vRot (inDir, pi / 3.0)
                              val candMinus = vRot (inDir, ~(pi / 3.0))
                            in
                              if #order bd_pu = ChemMol.Double andalso not (List.null pNbrsExclU) then
                                let
                                  val (uRefOpt, vRefOpt, wantTrans) = pickDoubleRefAndSide (mol, p, u, b_pu)
                                  val sP =
                                    case uRefOpt of
                                      SOME r => if Array.sub (placed, r) then r else #1 (hd pNbrsExclU)
                                    | NONE => #1 (hd pNbrsExclU)
                                  val sideP = Geom2d.cross (inDir, Geom2d.subPt (Array.sub (pos, sP), pP))
                                  val cPlus = Geom2d.cross (inDir, candPlus)
                                  val v1SameSide =
                                    case vRefOpt of
                                      SOME vr => if vr = v1 then not wantTrans else wantTrans
                                    | NONE => not wantTrans
                                  val v1Plus =
                                    if Real.abs sideP < 1.0e~6 then true
                                    else if v1SameSide then cPlus * sideP > 0.0
                                    else cPlus * sideP < 0.0
                                in
                                  if v1Plus then [candPlus, candMinus] else [candMinus, candPlus]
                                end
                              else
                                (* Put heavier/longer main chain on alternating trans side *)
                                let
                                  val gpOpt =
                                    let val gp = Array.sub (parentArr, p)
                                    in
                                      if gp >= 0 andalso gp <> u andalso Array.sub (placed, gp) then SOME gp
                                      else
                                        case pNbrsExclU of
                                          (x, _) :: _ => SOME x
                                        | [] => NONE
                                    end
                                  val firstPlus =
                                    case gpOpt of
                                      SOME gp =>
                                        let val gpDir = vUnitOr (Geom2d.subPt (pP, Array.sub (pos, gp)), inDir)
                                        in Geom2d.cross (gpDir, inDir) < ~1.0e~5
                                        end
                                    | NONE => #dy inDir < 0.0
                                in
                                  if firstPlus then [candPlus, candMinus] else [candMinus, candPlus]
                                end
                            end
                          else
                            (* k >= 3: e.g. tetrahedral C with 3 unplaced neighbors *)
                            let
                              val backDir = Geom2d.negVec inDir
                            in
                              if k = 3 then
                                [inDir, vRot (backDir, pi / 2.0), vRot (backDir, ~(pi / 2.0))]
                              else
                                let val spread = (2.0 * pi) / Real.fromInt (k + 1)
                                in
                                  List.tabulate (k, fn i =>
                                    vRot (backDir, Real.fromInt (i + 1) * spread))
                                end
                            end
                        end
                    | (p1 :: p2 :: _, k) =>
                        let
                          val sumIn = List.foldl (fn ((pn, _), acc) =>
                            vAdd (acc, vUnitOr (Geom2d.subPt (Array.sub (pos, pn), pU), Geom2d.zeroVec)))
                            Geom2d.zeroVec placedNbrs
                          val bis =
                            if Geom2d.norm sumIn > 1.0e~5 then
                              Geom2d.normalize (Geom2d.negVec sumIn)
                            else
                              let
                                val d1 = vUnitOr (Geom2d.subPt (Array.sub (pos, #1 p1), pU), Geom2d.vec (1.0, 0.0))
                              in
                                Geom2d.vec (~(#dy d1), #dx d1)
                              end
                        in
                          if k = 1 then [bis]
                          else if k = 2 then
                            [vRot (bis, 0.56), vRot (bis, ~0.56)]
                          else
                            let
                              val maxSpread = pi * 0.65
                              val step = (2.0 * maxSpread) / Real.fromInt (k - 1)
                            in
                              List.tabulate (k, fn i =>
                                vRot (bis, ~maxSpread + Real.fromInt i * step))
                            end
                        end

                  fun placeChildren ([], _) = ()
                    | placeChildren (_, []) = ()
                    | placeChildren ((v, _) :: restV, d :: restD) =
                        let
                          val () =
                            if not (Array.sub (placed, v)) then
                              let
                                val pV = Geom2d.addVec (pU, vScale (bondLen, d))
                                val ai = Array.sub (atomToAssembly, v)
                              in
                                if ai >= 0 andalso not (Array.sub (assemblyDone, ai)) then
                                  attachRingAssembly (ai, v, u, pV)
                                else
                                  placeAtom (v, pV, u)
                              end
                            else ()
                        in
                          placeChildren (restV, restD)
                        end
                in
                  placeChildren (unplacedNbrs, dirs)
                end
            end

          fun bfsLoop i =
            if i >= DynArray.length queue then ()
            else
              (processAtom (DynArray.sub (queue, i));
               bfsLoop (i + 1))
          val () = bfsLoop 0

          (* ---- Overlap Check and Resolution (Subtree Flip + Spatial Hash + L-BFGS) ---- *)
          val kComp = List.length compAtoms
          val compVec = Vector.fromList compAtoms
          val compIdxMap =
            let
              val (_, mp) = List.foldl (fn (a, (i, acc)) => (i + 1, IntMap.insert (acc, a, i)))
                (0, IntMap.empty) compAtoms
            in
              mp
            end
          fun cIdx a = valOf (IntMap.find (compIdxMap, a))

          val compBonds =
            let
              fun collect (b, acc) =
                if b >= m then List.rev acc
                else
                  let val bd = ChemMol.bond (mol, b)
                  in
                    if IntSet.member (compSet, #src bd) then
                      collect (b + 1, (b, #src bd, #dst bd) :: acc)
                    else collect (b + 1, acc)
                  end
            in
              collect (0, [])
            end

          (* Check if nonbonded atoms collide using Geom2dSpatial *)
          fun countClashes (thresh : real) : int * bool =
            let
              val half = 0.55 * thresh
              val boxes = Vector.tabulate (kComp, fn i =>
                let
                  val a = Vector.sub (compVec, i)
                  val p = Array.sub (pos, a)
                in
                  (i, Geom2d.boxFromRect {x = #x p - half, y = #y p - half, width = 2.0 * half, height = 2.0 * half})
                end)
              val sh = Geom2dSpatial.buildHash thresh boxes
              val clashCnt = ref 0
              val severe = ref false
              fun scanI i =
                if i >= kComp then ()
                else
                  let
                    val a = Vector.sub (compVec, i)
                    val pa = Array.sub (pos, a)
                    val qbox = Geom2d.boxFromRect {x = #x pa - thresh, y = #y pa - thresh,
                                                   width = 2.0 * thresh, height = 2.0 * thresh}
                    val cands = Geom2dSpatial.queryHashBox (sh, qbox)
                  in
                    List.app (fn j =>
                      if j > i then
                        let
                          val b = Vector.sub (compVec, j)
                          val pb = Array.sub (pos, b)
                          val d = Geom2d.dist (pa, pb)
                        in
                          if d < thresh andalso not (isSome (ChemMol.bondBetween (mol, a, b))) then
                            (clashCnt := !clashCnt + 1;
                             if d < 0.72 * bondLen then severe := true else ())
                          else ()
                        end
                      else ()) cands;
                    scanI (i + 1)
                  end
              val () = scanI 0
            in
              (!clashCnt, !severe)
            end

          (* Try flipping acyclic rotatable single-bond subtrees if any clash exists *)
          val (initClashes, _) = countClashes (0.85 * bondLen)
          val () =
            if initClashes > 0 andalso kComp <= 120 then
              let
                fun collectSubtree (root, blocked) =
                  let
                    val s = ref (IntSet.singleton root)
                    val q = DynArray.new (16, 0)
                    val () = DynArray.push (q, root)
                    fun step h =
                      if h >= DynArray.length q then ()
                      else
                        let val u = DynArray.sub (q, h)
                        in
                          List.app (fn (v, _) =>
                            if v <> blocked andalso not (IntSet.member (!s, v)) then
                              (s := IntSet.add (!s, v); DynArray.push (q, v))
                            else ()) (ChemMol.neighbors (mol, u));
                          step (h + 1)
                        end
                    val () = step 0
                  in
                    DynArray.toList q
                  end

                fun reflectAcrossLine (pA : Geom2d.point, pB : Geom2d.point, p : Geom2d.point) : Geom2d.point =
                  let
                    val dir = vUnitOr (Geom2d.subPt (pB, pA), Geom2d.vec (1.0, 0.0))
                    val ap = Geom2d.subPt (p, pA)
                    val proj = Geom2d.dot (ap, dir)
                    val foot = Geom2d.addVec (pA, vScale (proj, dir))
                    val perp = Geom2d.subPt (p, foot)
                  in
                    Geom2d.addVec (foot, Geom2d.negVec perp)
                  end

                val bondRingMask = #bondRingMembership ri
                val curClashes = ref initClashes
              in
                List.app (fn (bId, u, v) =>
                  if !curClashes = 0 then ()
                  else if not (Vector.sub (bondRingMask, bId))
                          andalso #order (ChemMol.bond (mol, bId)) = ChemMol.Single
                          andalso ChemMol.degree (mol, u) >= 2
                          andalso ChemMol.degree (mol, v) >= 2
                  then
                    let
                      val hasAdjDouble =
                        List.exists (fn (_, ob) => #order (ChemMol.bond (mol, ob)) = ChemMol.Double)
                          (ChemMol.neighbors (mol, u) @ ChemMol.neighbors (mol, v))
                    in
                      if hasAdjDouble then ()
                      else
                        let
                          val subU = collectSubtree (u, v)
                          val subV = collectSubtree (v, u)
                          val flipSide =
                            if List.length subV <= List.length subU then subV else subU
                          val saved = List.map (fn a => (a, Array.sub (pos, a))) flipSide
                          val pU = Array.sub (pos, u)
                          val pV = Array.sub (pos, v)
                          val () = List.app (fn a =>
                            Array.update (pos, a, reflectAcrossLine (pU, pV, Array.sub (pos, a)))) flipSide
                          val (newClashes, _) = countClashes (0.85 * bondLen)
                        in
                          if newClashes < !curClashes then curClashes := newClashes
                          else List.app (fn (a, p) => Array.update (pos, a, p)) saved
                        end
                    end
                  else ()) compBonds
              end
            else ()

          (* If clashes still remain (or severe bridged distortion), refine via Optimize.lbfgs *)
          val (postFlipClashes, postFlipSevere) = countClashes (0.82 * bondLen)
          val () =
            if postFlipClashes > 0 orelse postFlipSevere then
              let
                (* Nudge any near-coincident atoms deterministically (spatial hash for large components) *)
                val () =
                  let
                    fun nudgePair (i, j) =
                      let
                        val a = Vector.sub (compVec, i)
                        val b = Vector.sub (compVec, j)
                        val pa = Array.sub (pos, a)
                        val pb = Array.sub (pos, b)
                      in
                        if Geom2d.dist (pa, pb) < 0.08 then
                          let
                            val ang = 2.1 * Real.fromInt (j + 1)
                            val np = Geom2d.pt (#x pb + 0.12 * Math.cos ang,
                                                #y pb + 0.12 * Math.sin ang)
                          in
                            Array.update (pos, b, np)
                          end
                        else ()
                      end
                  in
                    if kComp <= 45 then
                      let
                        fun nudgeI i =
                          if i >= kComp then ()
                          else
                            let
                              fun nudgeJ j =
                                if j >= kComp then ()
                                else (nudgePair (i, j); nudgeJ (j + 1))
                            in
                              nudgeJ (i + 1);
                              nudgeI (i + 1)
                            end
                      in
                        nudgeI 0
                      end
                    else
                      let
                        val thresh = 0.16
                        val half = 0.08
                        val boxes = Vector.tabulate (kComp, fn i =>
                          let val p = Array.sub (pos, Vector.sub (compVec, i))
                          in
                            (i, Geom2d.boxFromRect {x = #x p - half, y = #y p - half,
                                                    width = thresh, height = thresh})
                          end)
                        val sh = Geom2dSpatial.buildHash thresh boxes
                        fun scanI i =
                          if i >= kComp then ()
                          else
                            let
                              val p = Array.sub (pos, Vector.sub (compVec, i))
                              val qb = Geom2d.boxFromRect {x = #x p - thresh, y = #y p - thresh,
                                                           width = 2.0 * thresh, height = 2.0 * thresh}
                            in
                              List.app (fn j => if j > i then nudgePair (i, j) else ())
                                (Geom2dSpatial.queryHashBox (sh, qb));
                              scanI (i + 1)
                            end
                      in
                        scanI 0
                      end
                  end

                (* Collect 1-2 bonds, 1-3 angle targets, and 1-4 E/Z double-bond constraints *)
                val bondTerms = List.map (fn (_, u, v) => (cIdx u, cIdx v, bondLen, 100.0)) compBonds

                val angleTerms =
                  let
                    val acc = ref []
                    fun addCenter v =
                      let
                        val nbrs = ChemMol.neighbors (mol, v)
                        val isSp = isSpAtom (mol, v)
                        val vRing = Vector.sub (#atomRingMembership ri, v)
                        fun pairs [] = ()
                          | pairs ((u, _) :: rest) =
                              (List.app (fn (w, _) =>
                                 if u < w then
                                   let
                                     val isBondedUW = isSome (ChemMol.bondBetween (mol, u, w))
                                   in
                                     if not isBondedUW then
                                       let
                                         val dInit = Geom2d.dist (Array.sub (pos, u), Array.sub (pos, w))
                                         val (target, wt) =
                                           if isSp then (2.0 * bondLen, 50.0)
                                           else if vRing then (Real.max (bondLen, dInit), 15.0)
                                           else (Real.max (1.2 * bondLen, dInit), 25.0)
                                       in
                                         acc := (cIdx u, cIdx w, target, wt) :: !acc
                                       end
                                     else ()
                                   end
                                 else ()) rest;
                               pairs rest)
                      in
                        pairs nbrs
                      end
                    val () = List.app addCenter compAtoms
                  in
                    !acc
                  end

                val ezTerms =
                  let
                    val acc = ref []
                    val () = List.app (fn (bId, u, v) =>
                      let val bd = ChemMol.bond (mol, bId)
                      in
                        if #order bd = ChemMol.Double
                           andalso not (Vector.sub (#bondRingMembership ri, bId))
                           andalso (#stereo bd = ChemMol.StereoE orelse #stereo bd = ChemMol.StereoZ
                                    orelse #stereo bd = ChemMol.StereoCis orelse #stereo bd = ChemMol.StereoTrans)
                        then
                          let
                            val (uRefOpt, vRefOpt, wantTrans) = pickDoubleRefAndSide (mol, u, v, bId)
                          in
                            case (uRefOpt, vRefOpt) of
                              (SOME s1, SOME s2) =>
                                let
                                  val target = if wantTrans then bondLen * Math.sqrt 7.0 else 2.0 * bondLen
                                in
                                  acc := (cIdx s1, cIdx s2, target, 40.0) :: !acc
                                end
                            | _ => ()
                          end
                        else ()
                      end) compBonds
                  in
                    !acc
                  end

                val allDistTerms = bondTerms @ angleTerms @ ezTerms

                (* Build 1-2/1-3 exclusion table without i*kComp+j 31-bit overflow *)
                val excl123Arr = Array.array (kComp, IntSet.empty)
                fun addExcl (i, j) =
                  let val (lo, hi) = if i < j then (i, j) else (j, i)
                  in Array.update (excl123Arr, lo, IntSet.add (Array.sub (excl123Arr, lo), hi))
                  end
                fun isExcluded (i, j) =
                  let val (lo, hi) = if i < j then (i, j) else (j, i)
                  in IntSet.member (Array.sub (excl123Arr, lo), hi)
                  end
                val () = List.app (fn (i, j, _, _) => addExcl (i, j)) bondTerms
                val () = List.app (fn (i, j, _, _) => addExcl (i, j)) angleTerms

                val repCut = 1.05 * bondLen
                val repW = 85.0

                fun evalComp (v : RealVector.vector) : real * RealVector.vector =
                  let
                    val g = RealArray.array (2 * kComp, 0.0)
                    val eRef = ref 0.0
                    val () = List.app (fn (i, j, target, wt) =>
                      let
                        val dx = RealVector.sub (v, 2 * i) - RealVector.sub (v, 2 * j)
                        val dy = RealVector.sub (v, 2 * i + 1) - RealVector.sub (v, 2 * j + 1)
                        val d = Math.sqrt (dx * dx + dy * dy + 1.0e~12)
                        val diff = d - target
                        val () = eRef := !eRef + wt * diff * diff
                        val fac = 2.0 * wt * diff / d
                        val gx = fac * dx
                        val gy = fac * dy
                      in
                        RealArray.update (g, 2 * i, RealArray.sub (g, 2 * i) + gx);
                        RealArray.update (g, 2 * i + 1, RealArray.sub (g, 2 * i + 1) + gy);
                        RealArray.update (g, 2 * j, RealArray.sub (g, 2 * j) - gx);
                        RealArray.update (g, 2 * j + 1, RealArray.sub (g, 2 * j + 1) - gy)
                      end) allDistTerms

                    fun addRep (i, j) =
                      if isExcluded (i, j) then ()
                      else
                        let
                          val dx = RealVector.sub (v, 2 * i) - RealVector.sub (v, 2 * j)
                          val dy = RealVector.sub (v, 2 * i + 1) - RealVector.sub (v, 2 * j + 1)
                          val d = Math.sqrt (dx * dx + dy * dy + 1.0e~12)
                        in
                          if d < repCut then
                            let
                              val rd = repCut - d
                              val () = eRef := !eRef + repW * rd * rd
                              val fac = ~2.0 * repW * rd / d
                              val gx = fac * dx
                              val gy = fac * dy
                            in
                              RealArray.update (g, 2 * i, RealArray.sub (g, 2 * i) + gx);
                              RealArray.update (g, 2 * i + 1, RealArray.sub (g, 2 * i + 1) + gy);
                              RealArray.update (g, 2 * j, RealArray.sub (g, 2 * j) - gx);
                              RealArray.update (g, 2 * j + 1, RealArray.sub (g, 2 * j + 1) - gy)
                            end
                          else ()
                        end

                    val () =
                      if kComp <= 45 then
                        let
                          fun loopI i =
                            if i >= kComp then ()
                            else
                              let fun loopJ j = if j >= kComp then () else (addRep (i, j); loopJ (j + 1))
                              in loopJ (i + 1); loopI (i + 1)
                              end
                        in
                          loopI 0
                        end
                      else
                        let
                          val half = 0.55 * repCut
                          val boxes = Vector.tabulate (kComp, fn i =>
                            let
                              val xi = RealVector.sub (v, 2 * i)
                              val yi = RealVector.sub (v, 2 * i + 1)
                            in
                              (i, Geom2d.boxFromRect {x = xi - half, y = yi - half,
                                                      width = 2.0 * half, height = 2.0 * half})
                            end)
                          val sh = Geom2dSpatial.buildHash repCut boxes
                          fun scanI i =
                            if i >= kComp then ()
                            else
                              let
                                val xi = RealVector.sub (v, 2 * i)
                                val yi = RealVector.sub (v, 2 * i + 1)
                                val qb = Geom2d.boxFromRect {x = xi - repCut, y = yi - repCut,
                                                             width = 2.0 * repCut, height = 2.0 * repCut}
                              in
                                List.app (fn j => if j > i then addRep (i, j) else ())
                                  (Geom2dSpatial.queryHashBox (sh, qb));
                                scanI (i + 1)
                              end
                        in
                          scanI 0
                        end
                  in
                    (!eRef, RealArray.vector g)
                  end

                val initV = RealVector.tabulate (2 * kComp, fn idx =>
                  let
                    val a = Vector.sub (compVec, idx div 2)
                    val p = Array.sub (pos, a)
                  in
                    if idx mod 2 = 0 then #x p else #y p
                  end)
                val optParams =
                  let
                    val p =
                      (#params (Optimize.lbfgs {
                        objective = fn x => #1 (evalComp x),
                        grad = fn x => #2 (evalComp x),
                        initial = initV,
                        historySize = 10,
                        gradTol = 1.0e~3,
                        stepTol = 1.0e~6,
                        maxIter = 150
                      }))
                      handle MathError.Error _ => initV
                  in
                    if RealVector.all Real.isFinite p then p else initV
                  end
              in
                Vector.appi (fn (i, a) =>
                  Array.update (pos, a, Geom2d.pt (RealVector.sub (optParams, 2 * i),
                                                  RealVector.sub (optParams, 2 * i + 1)))) compVec
              end
            else ()

          (* ---- Canonical Principal-Axis Horizontal Orientation ---- *)
          val rawPts = List.map (fn a => Array.sub (pos, a)) compAtoms
          val cent = ptCentroid rawPts
          val (cxx, cyy, cxy) =
            List.foldl (fn (p, (ax, ay, axy)) =>
              let
                val dx = #x p - #x cent
                val dy = #y p - #y cent
              in
                (ax + dx * dx, ay + dy * dy, axy + dx * dy)
              end) (0.0, 0.0, 0.0) rawPts
          val aniso = Math.sqrt ((cxx - cyy) * (cxx - cyy) + 4.0 * cxy * cxy)
          val rotAng =
            if aniso > 1.0e~4 * (cxx + cyy + 1.0) then
              let
                val th = 0.5 * Math.atan2 (2.0 * cxy, cxx - cyy)
                (* Choose principal axis orientation pointing along +x where possible *)
                val thNorm =
                  if th > pi * 0.5 then th - pi
                  else if th <= ~(pi * 0.5) then th + pi
                  else th
              in
                ~thNorm
              end
            else 0.0
          val rotMat = Geom2d.rotateRad rotAng
        in
          List.map (fn a =>
            let
              val p = Array.sub (pos, a)
              val rel = Geom2d.pt (#x p - #x cent, #y p - #y cent)
            in
              (a, Geom2d.applyPoint (rotMat, rel))
            end) compAtoms
        end

  (* ---- Public: compute2dCoords ---- *)

  fun compute2dCoords (mol0 : ChemMol.t) : Geom2d.point vector =
    let
      val n = ChemMol.atomCount mol0
    in
      if n = 0 then Vector.fromList []
      else
        let
          val (mol, ri) = perceiveForLayout mol0
          val comps = connectedComponents mol
          val outArr = Array.array (n, Geom2d.origin)
          val xCursor = ref 0.0
          val gap = 2.0 * bondLen

          fun placeComp comp =
            let
              val pts = layoutComponent (mol, ri, comp)
              val (minX, maxX, minY, maxY) =
                List.foldl (fn ((_, p), (mnX, mxX, mnY, mxY)) =>
                  (Real.min (mnX, #x p), Real.max (mxX, #x p),
                   Real.min (mnY, #y p), Real.max (mxY, #y p)))
                  (Real.posInf, Real.negInf, Real.posInf, Real.negInf) pts
              val midY = 0.5 * (minY + maxY)
              val shiftX = !xCursor - minX
              val () =
                List.app (fn (a, p) =>
                  Array.update (outArr, a, Geom2d.pt (#x p + shiftX, #y p - midY))) pts
            in
              xCursor := !xCursor + (maxX - minX) + gap
            end
        in
          List.app placeComp comps;
          Array.vector outArr
        end
    end

  (* ---- Tetrahedral Wedge/Hash Assignment ---- *)

  fun signedTetraVol2D (pC : Geom2d.point, p0 : Geom2d.point, p1 : Geom2d.point,
                        p2 : Geom2d.point, p3 : Geom2d.point,
                        z0 : real, z1 : real, z2 : real, z3 : real) : real =
    let
      val v0 = Geom3d.pt3 (#x p0, #y p0, z0)
      val v1 = Geom3d.pt3 (#x p1, #y p1, z1)
      val v2 = Geom3d.pt3 (#x p2, #y p2, z2)
      val v3 = Geom3d.pt3 (#x p3, #y p3, z3)
      val vC = Geom3d.pt3 (#x pC, #y pC, 0.0)
      val viewVec = Geom3d.diff3 (vC, v0)
      val e12 = Geom3d.diff3 (v2, v1)
      val e13 = Geom3d.diff3 (v3, v1)
    in
      Geom3d.dot3 (viewVec, Geom3d.cross3 (e12, e13))
    end

  fun evalWedgeSign (coords : Geom2d.point vector, a : int, nbrs : (int * int) list,
                     wedgeIdx : int) : real =
    let
      val pC = Vector.sub (coords, a)
      fun zAt i = if i = wedgeIdx then 1.0 else 0.0
    in
      case nbrs of
        [(n0, _), (n1, _), (n2, _), (n3, _)] =>
          signedTetraVol2D (pC,
            Vector.sub (coords, n0), Vector.sub (coords, n1),
            Vector.sub (coords, n2), Vector.sub (coords, n3),
            zAt 0, zAt 1, zAt 2, zAt 3)
      | [(n0, _), (n1, _), (n2, _)] =>
          (* Matches ChemPerceive.inferLocalParitiesFromCoords 2D virtual H rule:
             p3 = (pC.x, pC.y, -zSum) = (pC.x, pC.y, -1.0) *)
          signedTetraVol2D (pC,
            Vector.sub (coords, n0), Vector.sub (coords, n1),
            Vector.sub (coords, n2), pC,
            zAt 0, zAt 1, zAt 2, ~1.0)
      | _ => 0.0
    end

  fun assignWedgeBonds (mol : ChemMol.t, coords : Geom2d.point vector) : ChemMol.t =
    let
      val n = ChemMol.atomCount mol
      val m = ChemMol.bondCount mol
      val () =
        if Vector.length coords <> n then
          ChemError.fail (ChemError.Format, "COORD2D-LEN",
            "coordinate vector length " ^ Int.toString (Vector.length coords)
            ^ " does not match atom count " ^ Int.toString n)
        else
          Vector.app (fn p =>
            if Geom2d.isFinitePoint p then ()
            else ChemError.fail (ChemError.Format, "COORD2D-FINITE",
              "non-finite 2D coordinate in assignWedgeBonds")) coords
    in
      if n = 0 then mol
      else
        let
          val ri =
            case ChemMol.ringInfo mol of
              SOME r => r
            | NONE => ChemPerceive.perceiveRings ChemLimits.defaults mol
          val bondRingCount = Array.array (m, 0)
          val () = List.app (fn {bonds, ...} =>
            List.app (fn b => Array.update (bondRingCount, b, Array.sub (bondRingCount, b) + 1)) bonds)
            (#relevantCycles ri)

          val bld = ChemMol.Builder.fromMol mol
          val usedBond = Array.array (m, false)

          (* Clear pre-existing wedge/hash/wavy annotations on bonds incident to tetrahedral centers *)
          val () =
            let
              fun clearB b =
                if b >= m then ()
                else
                  let
                    val bd = ChemMol.bond (mol, b)
                    val d = #dir bd
                  in
                    if d = ChemMol.DirWedge orelse d = ChemMol.DirHash orelse d = ChemMol.DirWavy then
                      let
                        val sSt = #stereo (ChemMol.atom (mol, #src bd))
                        val dSt = #stereo (ChemMol.atom (mol, #dst bd))
                      in
                        if sSt = ChemMol.TetraCW orelse sSt = ChemMol.TetraCCW
                           orelse dSt = ChemMol.TetraCW orelse dSt = ChemMol.TetraCCW
                        then
                          ChemMol.Builder.setBond (bld, b, {
                            src = #src bd,
                            dst = #dst bd,
                            order = #order bd,
                            aromatic = #aromatic bd,
                            conjugated = #conjugated bd,
                            stereo = #stereo bd,
                            cip = #cip bd,
                            dir = ChemMol.DirNone,
                            stereoAtoms = #stereoAtoms bd
                          })
                        else ()
                      end
                    else ();
                    clearB (b + 1)
                  end
            in
              clearB 0
            end

          fun processCenter a =
            if a >= n then ()
            else
              let
                val at = ChemMol.atom (mol, a)
                val st = #stereo at
              in
                if st = ChemMol.TetraCW orelse st = ChemMol.TetraCCW then
                  let
                    val nbrs = ChemMol.neighbors (mol, a)
                    val deg = List.length nbrs
                    val hTot = #explicitH at + #implicitH at
                  in
                    if deg = 4 orelse (deg = 3 andalso hTot <= 1) then
                      let
                        val indexed = List.tabulate (deg, fn i => (i, List.nth (nbrs, i)))
                        fun candScore (i, (nbr, b)) =
                          let
                            val bd = ChemMol.bond (mol, b)
                            val nAt = ChemMol.atom (mol, nbr)
                            val isH = (#atomicNum nAt = 1)
                            val rCnt = Array.sub (bondRingCount, b)
                            val isUsed = Array.sub (usedBond, b)
                            val isSingle = (#order bd = ChemMol.Single)
                            val isDative = (#order bd = ChemMol.Dative)
                            val isDirNone = (#dir bd = ChemMol.DirNone orelse #dir bd = ChemMol.DirWedge
                                             orelse #dir bd = ChemMol.DirHash orelse #dir bd = ChemMol.DirWavy)
                            val nStereo = (#stereo nAt <> ChemMol.AtomStereoNone)
                            val base =
                              if isUsed then 1000 + rCnt
                              else if isDative then 400 + rCnt
                              else if isH andalso rCnt = 0 andalso isDirNone then 0
                              else if rCnt = 0 andalso isSingle andalso not nStereo andalso isDirNone then 10
                              else if rCnt = 0 andalso isSingle andalso isDirNone then 20
                              else if isSingle andalso not nStereo andalso isDirNone then 30 + rCnt
                              else if isSingle andalso isDirNone then 100 + rCnt
                              else if isDirNone then 200 + rCnt
                              else 300 + rCnt
                          in
                            (base, b, i, nbr)
                          end
                        val sortedCands = ListSort.sort (fn ((s1, b1, _, _), (s2, b2, _, _)) =>
                          case Int.compare (s1, s2) of
                            EQUAL => Int.compare (b1, b2)
                          | ord => ord) (List.map candScore indexed)

                        fun tryPick (minVol : real) [] = false
                          | tryPick minVol ((_, b, i, nbr) :: rest) =
                              if Array.sub (usedBond, b) then tryPick minVol rest
                              else
                                let val vWedge = evalWedgeSign (coords, a, nbrs, i)
                                in
                                  if Real.abs vWedge > minVol then
                                    let
                                      val useWedge =
                                        (st = ChemMol.TetraCW andalso vWedge > 0.0)
                                        orelse (st = ChemMol.TetraCCW andalso vWedge < 0.0)
                                      val dir' = if useWedge then ChemMol.DirWedge else ChemMol.DirHash
                                      val bd = ChemMol.bond (mol, b)
                                    in
                                      ChemMol.Builder.setBond (bld, b, {
                                        src = a,
                                        dst = nbr,
                                        order = #order bd,
                                        aromatic = #aromatic bd,
                                        conjugated = #conjugated bd,
                                        stereo = #stereo bd,
                                        cip = #cip bd,
                                        dir = dir',
                                        stereoAtoms = #stereoAtoms bd
                                      });
                                      Array.update (usedBond, b, true);
                                      true
                                    end
                                  else
                                    tryPick minVol rest
                                end
                      in
                        if tryPick 1.0e~2 sortedCands then ()
                        else ignore (tryPick 1.0e~3 sortedCands)
                      end
                    else ()
                  end
                else ();
                processCenter (a + 1)
              end

          val () = processCenter 0
        in
          ChemMol.Builder.freeze bld
        end
    end

  (* ---- Public: add2dConformer ---- *)

  fun add2dConformer (mol : ChemMol.t) : ChemMol.t =
    let
      val pts2d = compute2dCoords mol
      val pts3d = Vector.map (fn p => Geom3d.pt3 (#x p, #y p, 0.0)) pts2d
      val conf : ChemMol.conformer = {
        id = 0,
        is3d = false,
        coords = pts3d
      }
      val molWithConf = ChemMol.withConformer (mol, conf)
    in
      assignWedgeBonds (molWithConf, pts2d)
    end
end
