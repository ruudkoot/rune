(* 3D molecular geometry, Z-matrix conversion, symmetry-aware RMSD,
   and ETKDG-style distance-geometry conformer generation.

   Implements: CHEM_GEOM3D *)
structure ChemGeom3d :> CHEM_GEOM3D =
struct
  type zmatrix_row = {
    atomicNum : int,
    bondRef : int option,
    bondLen : real,
    angleRef : int option,
    angleDeg : real,
    dihedralRef : int option,
    dihedralDeg : real
  }

  val radPerDeg = Math.pi / 180.0
  val degPerRad = 180.0 / Math.pi

  fun ensureSanitized (mol : ChemMol.t) : ChemMol.t =
    case ChemMol.sanitizeState mol of
      ChemMol.Sanitized _ => mol
    | ChemMol.Unsanitized => ChemPerceive.sanitize ChemPerceive.defaultOptions mol

  fun checkFinitePt (p : Geom3d.point3) : unit =
    if Real.isFinite (#x p) andalso Real.isFinite (#y p) andalso Real.isFinite (#z p) then ()
    else ChemError.fail (ChemError.Format, "GEOM-NAN", "non-finite 3D coordinate")

  fun checkCoords (coords : Geom3d.point3 vector) : unit =
    Vector.app checkFinitePt coords

  fun checkMolCoords (mol : ChemMol.t, coords : Geom3d.point3 vector) : unit =
    let
      val n = ChemMol.atomCount mol
    in
      if Vector.length coords <> n then
        ChemError.fail (ChemError.Format, "GEOM-LEN",
          "coordinate vector length " ^ Int.toString (Vector.length coords)
          ^ " does not match atomCount " ^ Int.toString n)
      else checkCoords coords
    end

  fun checkIdx (n : int, idx : int) : unit =
    if idx < 0 orelse idx >= n then
      ChemError.fail (ChemError.Format, "GEOM-IDX",
        "atom index " ^ Int.toString idx ^ " out of bounds 0.." ^ Int.toString (n - 1))
    else ()

  fun bondLength (coords : Geom3d.point3 vector, i : int, j : int) : real =
    let
      val n = Vector.length coords
      val () = (checkIdx (n, i); checkIdx (n, j))
      val pi = Vector.sub (coords, i)
      val pj = Vector.sub (coords, j)
      val () = (checkFinitePt pi; checkFinitePt pj)
    in
      Geom3d.dist3 (pi, pj)
    end

  fun bondAngle (coords : Geom3d.point3 vector, i : int, j : int, k : int) : real =
    let
      val n = Vector.length coords
      val () = (checkIdx (n, i); checkIdx (n, j); checkIdx (n, k))
      val pi = Vector.sub (coords, i)
      val pj = Vector.sub (coords, j)
      val pk = Vector.sub (coords, k)
      val () = (checkFinitePt pi; checkFinitePt pj; checkFinitePt pk)
      val u = Geom3d.diff3 (pi, pj)
      val v = Geom3d.diff3 (pk, pj)
    in
      Geom3d.angle3 (u, v) * degPerRad
    end

  fun dihedralAngle (coords : Geom3d.point3 vector, i : int, j : int, k : int, l : int) : real =
    let
      val n = Vector.length coords
      val () = (checkIdx (n, i); checkIdx (n, j); checkIdx (n, k); checkIdx (n, l))
      val pi = Vector.sub (coords, i)
      val pj = Vector.sub (coords, j)
      val pk = Vector.sub (coords, k)
      val pl = Vector.sub (coords, l)
      val () = (checkFinitePt pi; checkFinitePt pj; checkFinitePt pk; checkFinitePt pl)
    in
      Geom3d.dihedral3 (pi, pj, pk, pl) * degPerRad
    end

  fun setDihedral (mol : ChemMol.t, coords : Geom3d.point3 vector,
                   i : int, j : int, k : int, l : int, deg : real) : Geom3d.point3 vector =
    let
      val n = ChemMol.atomCount mol
      val () = checkMolCoords (mol, coords)
      val () = (checkIdx (n, i); checkIdx (n, j); checkIdx (n, k); checkIdx (n, l))
      val () =
        if not (Real.isFinite deg) then
          ChemError.fail (ChemError.Format, "GEOM-NAN", "non-finite target dihedral angle")
        else ()
      val jkBond =
        case ChemMol.bondBetween (mol, j, k) of
          SOME b => b
        | NONE =>
            ChemError.fail (ChemError.Format, "GEOM-NOBOND",
              "atoms " ^ Int.toString j ^ " and " ^ Int.toString k ^ " are not bonded")
      val pj = Vector.sub (coords, j)
      val pk = Vector.sub (coords, k)
      val axis = Geom3d.diff3 (pk, pj)
      val () =
        if Geom3d.norm3 axis <= 1.0e~12 then
          ChemError.fail (ChemError.Format, "GEOM-ZEROAXIS",
            "zero-length bond axis between atoms " ^ Int.toString j ^ " and " ^ Int.toString k)
        else ()

      val kSide = Array.array (n, false)
      val queue = DynArray.new (16, 0)
      val () = Array.update (kSide, k, true)
      val () = DynArray.push (queue, k)

      fun bfs head =
        if head >= DynArray.length queue then ()
        else
          let
            val u = DynArray.sub (queue, head)
          in
            List.app (fn (v, b) =>
              if b = jkBond then ()
              else if v = j then
                ChemError.fail (ChemError.Format, "GEOM-RINGBOND",
                  "cannot rotate dihedral across a ring bond")
              else if not (Array.sub (kSide, v)) then
                (Array.update (kSide, v, true);
                 DynArray.push (queue, v))
              else ()) (ChemMol.neighbors (mol, u));
            bfs (head + 1)
          end
      val () = bfs 0

      val () =
        if Array.sub (kSide, i) orelse not (Array.sub (kSide, l)) then
          ChemError.fail (ChemError.Format, "GEOM-SIDE",
            "atoms i and l must lie on opposite sides of bond (j, k)")
        else ()

      val pi = Vector.sub (coords, i)
      val pl = Vector.sub (coords, l)
      val curRad = Geom3d.dihedral3 (pi, pj, pk, pl)
      val deltaRad = deg * radPerDeg - curRad
      val rot = Geom3d.rodriguesRotate3 {pivot = pj, axis = axis, angleRad = deltaRad}
    in
      Vector.tabulate (n, fn idx =>
        if Array.sub (kSide, idx) then rot (Vector.sub (coords, idx))
        else Vector.sub (coords, idx))
    end

  (* ---- Z-matrix conversion ---- *)

  fun toZMatrix (mol : ChemMol.t, coords : Geom3d.point3 vector) : zmatrix_row vector =
    let
      val n = ChemMol.atomCount mol
      val () = checkMolCoords (mol, coords)

      fun bondedEarlier (a : int, limit : int) : int list =
        List.mapPartial (fn (nbr, _) =>
          if nbr < limit then SOME nbr else NONE) (ChemMol.neighbors (mol, a))

      fun nearestEarlier (a : int, exclude : int list) : int =
        let
          val pa = Vector.sub (coords, a)
          fun excluded x = List.exists (fn e => e = x) exclude
          fun lp (j, bestJ, bestD) =
            if j >= a then bestJ
            else if excluded j then lp (j + 1, bestJ, bestD)
            else
              let val d = Geom3d.dist3 (pa, Vector.sub (coords, j))
              in
                if bestJ < 0 orelse d < bestD then lp (j + 1, j, d)
                else lp (j + 1, bestJ, bestD)
              end
        in
          lp (0, ~1, 0.0)
        end

      fun nonCollinearChoice (b : int, a : int, limit : int, cands : int list) : int =
        let
          val pb = Vector.sub (coords, b)
          val pa = Vector.sub (coords, a)
          val u = Geom3d.normalize3 (Geom3d.diff3 (pa, pb))
          fun isNonCol x =
            let
              val px = Vector.sub (coords, x)
              val v = Geom3d.normalize3 (Geom3d.diff3 (px, pa))
            in
              Geom3d.norm3 (Geom3d.cross3 (u, v)) > 1.0e~4
            end
        in
          case List.find isNonCol cands of
            SOME x => x
          | NONE =>
              let
                fun scan j =
                  if j >= limit then
                    (case cands of x :: _ => x | [] => 0)
                  else if j <> b andalso j <> a andalso isNonCol j then j
                  else scan (j + 1)
              in
                scan 0
              end
        end

      fun makeRow (i : int) : zmatrix_row =
        let
          val z = #atomicNum (ChemMol.atom (mol, i))
        in
          if i = 0 then
            {
              atomicNum = z,
              bondRef = NONE,
              bondLen = 0.0,
              angleRef = NONE,
              angleDeg = 0.0,
              dihedralRef = NONE,
              dihedralDeg = 0.0
            }
          else if i = 1 then
            {
              atomicNum = z,
              bondRef = SOME 0,
              bondLen = bondLength (coords, 1, 0),
              angleRef = NONE,
              angleDeg = 0.0,
              dihedralRef = NONE,
              dihedralDeg = 0.0
            }
          else
            let
              val nbrsI = bondedEarlier (i, i)
              val bRef =
                case nbrsI of
                  x :: _ => x
                | [] => nearestEarlier (i, [])
              val bLen = bondLength (coords, i, bRef)
              val nbrsB = List.filter (fn x => x <> bRef) (bondedEarlier (bRef, i))
              val aCands = nbrsB @ (List.filter (fn x => x <> bRef) nbrsI)
              val aRef =
                case aCands of
                  x :: _ => x
                | [] => nearestEarlier (i, [bRef])
              val aDeg = bondAngle (coords, i, bRef, aRef)
            in
              if i = 2 then
                {
                  atomicNum = z,
                  bondRef = SOME bRef,
                  bondLen = bLen,
                  angleRef = SOME aRef,
                  angleDeg = aDeg,
                  dihedralRef = NONE,
                  dihedralDeg = 0.0
                }
              else
                let
                  val nbrsA = List.filter (fn x => x <> bRef andalso x <> aRef) (bondedEarlier (aRef, i))
                  val nbrsB2 = List.filter (fn x => x <> bRef andalso x <> aRef) nbrsB
                  val dCands = nbrsA @ nbrsB2
                  val dRefRaw =
                    case dCands of
                      _ :: _ => nonCollinearChoice (bRef, aRef, i, dCands)
                    | [] =>
                        let val nr = nearestEarlier (i, [bRef, aRef])
                        in nonCollinearChoice (bRef, aRef, i, [nr])
                        end
                  val dRef =
                    if dRefRaw = bRef orelse dRefRaw = aRef then
                      let
                        fun pick j =
                          if j >= i then 0
                          else if j <> bRef andalso j <> aRef then j
                          else pick (j + 1)
                      in pick 0
                      end
                    else dRefRaw
                  val dDeg = dihedralAngle (coords, i, bRef, aRef, dRef)
                in
                  {
                    atomicNum = z,
                    bondRef = SOME bRef,
                    bondLen = bLen,
                    angleRef = SOME aRef,
                    angleDeg = aDeg,
                    dihedralRef = SOME dRef,
                    dihedralDeg = dDeg
                  }
                end
            end
        end
    in
      Vector.tabulate (n, makeRow)
    end

  fun anyPerp (u : Geom3d.vec3) : Geom3d.vec3 =
    let
      val cand =
        if Real.abs (#dx u) < 0.8 then Geom3d.unitX
        else Geom3d.unitY
      val p = Geom3d.cross3 (u, cand)
    in
      Geom3d.normalize3 p
    end

  fun fromZMatrix (rows : zmatrix_row vector) : Geom3d.point3 vector =
    let
      val n = Vector.length rows
      val pts = Array.array (n, Geom3d.origin3)

      fun checkRef (i : int, rOpt : int option, label : string) : int option =
        case rOpt of
          NONE => NONE
        | SOME r =>
            if r < 0 orelse r >= i then
              ChemError.fail (ChemError.Format, "ZMAT-REF",
                "invalid " ^ label ^ " reference " ^ Int.toString r ^ " at row " ^ Int.toString i)
            else SOME r

      fun build i =
        if i >= n then ()
        else
          let
            val row = Vector.sub (rows, i)
            val bLen = #bondLen row
            val aDeg = #angleDeg row
            val dDeg = #dihedralDeg row
            val () =
              if not (Real.isFinite bLen) orelse bLen < 0.0
                 orelse not (Real.isFinite aDeg) orelse not (Real.isFinite dDeg)
              then
                ChemError.fail (ChemError.Format, "ZMAT-VAL",
                  "invalid numeric entry in Z-matrix row " ^ Int.toString i)
              else ()
            val bOpt = checkRef (i, #bondRef row, "bondRef")
            val aOpt = checkRef (i, #angleRef row, "angleRef")
            val dOpt = checkRef (i, #dihedralRef row, "dihedralRef")
            val () =
              case (bOpt, aOpt, dOpt) of
                (NONE, SOME _, _) =>
                  ChemError.fail (ChemError.Format, "ZMAT-REF",
                    "angleRef requires bondRef at row " ^ Int.toString i)
              | (NONE, _, SOME _) =>
                  ChemError.fail (ChemError.Format, "ZMAT-REF",
                    "dihedralRef requires bondRef at row " ^ Int.toString i)
              | (SOME _, NONE, SOME _) =>
                  ChemError.fail (ChemError.Format, "ZMAT-REF",
                    "dihedralRef requires angleRef at row " ^ Int.toString i)
              | (SOME b, SOME a, NONE) =>
                  if a = b then
                    ChemError.fail (ChemError.Format, "ZMAT-REF",
                      "duplicate bondRef/angleRef at row " ^ Int.toString i)
                  else ()
              | (SOME b, SOME a, SOME d) =>
                  if a = b orelse d = a orelse d = b then
                    ChemError.fail (ChemError.Format, "ZMAT-REF",
                      "duplicate Z-matrix references at row " ^ Int.toString i)
                  else ()
              | _ => ()
            val pt =
              case (bOpt, aOpt, dOpt) of
                (NONE, _, _) => Geom3d.pt3 (Real.fromInt i * 3.0, 0.0, 0.0)
              | (SOME b, NONE, _) =>
                  Geom3d.add3 (Array.sub (pts, b), Geom3d.vec3 (bLen, 0.0, 0.0))
              | (SOME b, SOME a, NONE) =>
                  let
                    val pb = Array.sub (pts, b)
                    val pa = Array.sub (pts, a)
                    val e1Raw = Geom3d.diff3 (pa, pb)
                    val e1 =
                      if Geom3d.norm3 e1Raw <= 1.0e~12 then Geom3d.unitX
                      else Geom3d.normalize3 e1Raw
                    val e2 = anyPerp e1
                    val th = aDeg * radPerDeg
                    val dir = Geom3d.addVec3 (
                      Geom3d.scale3 (Math.cos th, e1),
                      Geom3d.scale3 (Math.sin th, e2))
                  in
                    Geom3d.add3 (pb, Geom3d.scale3 (bLen, dir))
                  end
              | (SOME b, SOME a, SOME d) =>
                  let
                    val pb = Array.sub (pts, b)
                    val pa = Array.sub (pts, a)
                    val pd = Array.sub (pts, d)
                    val e1Raw = Geom3d.diff3 (pa, pb)
                    val e1 =
                      if Geom3d.norm3 e1Raw <= 1.0e~12 then Geom3d.unitX
                      else Geom3d.normalize3 e1Raw
                    val vAD = Geom3d.diff3 (pd, pa)
                    val n2Raw = Geom3d.cross3 (e1, vAD)
                    val n2 =
                      if Geom3d.norm3 n2Raw <= 1.0e~12 then anyPerp e1
                      else Geom3d.normalize3 n2Raw
                    val e2 = Geom3d.normalize3 (Geom3d.cross3 (n2, e1))
                    val th = aDeg * radPerDeg
                    val phi = dDeg * radPerDeg
                    val radial = Geom3d.addVec3 (
                      Geom3d.scale3 (Math.cos phi, e2),
                      Geom3d.scale3 (~(Math.sin phi), n2))
                    val dir = Geom3d.addVec3 (
                      Geom3d.scale3 (Math.cos th, e1),
                      Geom3d.scale3 (Math.sin th, radial))
                  in
                    Geom3d.add3 (pb, Geom3d.scale3 (bLen, dir))
                  end
            val () =
              if not (Real.isFinite (#x pt) andalso Real.isFinite (#y pt) andalso Real.isFinite (#z pt)) then
                ChemError.fail (ChemError.Format, "ZMAT-VAL",
                  "non-finite coordinate produced at Z-matrix row " ^ Int.toString i)
              else ()
          in
            Array.update (pts, i, pt);
            build (i + 1)
          end
      val () = build 0
    in
      Array.vector pts
    end

  (* ---- Kabsch & Symmetry-aware RMSD ---- *)

  fun safeKabschAlign (c1 : Geom3d.point3 vector, c2 : Geom3d.point3 vector) =
    Geom3d.kabschAlign (c1, c2)
    handle Domain =>
      ChemError.fail (ChemError.Format, "RMSD-DOMAIN",
        "numerical overflow or invalid coordinates in Kabsch alignment")

  fun kabschRmsd (c1 : Geom3d.point3 vector, c2 : Geom3d.point3 vector) : real =
    let
      val () =
        if Vector.length c1 <> Vector.length c2 then
          ChemError.fail (ChemError.Format, "RMSD-LEN",
            "coordinate vector length mismatch in kabschRmsd")
        else (checkCoords c1; checkCoords c2)
    in
      #rmsd (safeKabschAlign (c1, c2))
    end

  fun bestSymmetryRmsd {heavyOnly : bool}
      (mol0 : ChemMol.t, c1 : Geom3d.point3 vector, c2 : Geom3d.point3 vector) : real =
    let
      val mol = ensureSanitized mol0
      val n = ChemMol.atomCount mol
      val () = checkMolCoords (mol, c1)
      val () = checkMolCoords (mol, c2)
    in
      if n = 0 then 0.0
      else
        let
          val hasHeavy =
            let
              fun lp i =
                if i >= n then false
                else if #atomicNum (ChemMol.atom (mol, i)) > 1 then true
                else lp (i + 1)
            in lp 0
            end
          val heavyMode = heavyOnly andalso hasHeavy
          val isTermH = Array.tabulate (n, fn i =>
            let
              val at = ChemMol.atom (mol, i)
              val nbrs = ChemMol.neighbors (mol, i)
            in
              #atomicNum at = 1 andalso List.length nbrs = 1
              andalso #atomicNum (ChemMol.atom (mol, #1 (hd nbrs))) > 1
            end)
          val excludeFromSkel = Array.tabulate (n, fn i =>
            if heavyMode then #atomicNum (ChemMol.atom (mol, i)) = 1
            else Array.sub (isTermH, i))
          val hasSkeleton =
            let
              fun lp i =
                if i >= n then false
                else if not (Array.sub (excludeFromSkel, i)) then true
                else lp (i + 1)
            in lp 0
            end
          val oldToSkel = Array.array (n, ~1)
          val skelAtomsDyn = DynArray.new (n, 0)
          fun collectSkel i =
            if i >= n then ()
            else
              (if not hasSkeleton orelse not (Array.sub (excludeFromSkel, i)) then
                 (Array.update (oldToSkel, i, DynArray.length skelAtomsDyn);
                  DynArray.push (skelAtomsDyn, i))
               else ();
               collectSkel (i + 1))
          val () = collectSkel 0
          val k = DynArray.length skelAtomsDyn
          val skelAtoms = DynArray.toVector skelAtomsDyn
          val skelC1 = Vector.tabulate (k, fn i => Vector.sub (c1, Vector.sub (skelAtoms, i)))
          val skelC2 = Vector.tabulate (k, fn i => Vector.sub (c2, Vector.sub (skelAtoms, i)))

          val termHsArr = Array.array (k, [] : int list)
          val totalTermHs = ref 0
          val () =
            let
              fun addH i =
                if i < 0 then ()
                else
                  (if not heavyMode andalso hasSkeleton andalso Array.sub (isTermH, i) then
                     let
                       val p = #1 (hd (ChemMol.neighbors (mol, i)))
                       val sIdx = Array.sub (oldToSkel, p)
                     in
                       if sIdx >= 0 then
                         (Array.update (termHsArr, sIdx, i :: Array.sub (termHsArr, sIdx));
                          totalTermHs := !totalTermHs + 1)
                       else ()
                     end
                   else ();
                   addH (i - 1))
            in
              addH (n - 1)
            end
          val termHsVec = Array.vector termHsArr

          val edgesDyn = DynArray.new (ChemMol.bondCount mol, (0, 0))
          val ordersDyn = DynArray.new (ChemMol.bondCount mol, ChemMol.Single)
          val m = ChemMol.bondCount mol
          fun collectE b =
            if b >= m then ()
            else
              let
                val bd = ChemMol.bond (mol, b)
                val su = Array.sub (oldToSkel, #src bd)
                val dv = Array.sub (oldToSkel, #dst bd)
              in
                if su >= 0 andalso dv >= 0 then
                  (DynArray.push (edgesDyn, (su, dv));
                   DynArray.push (ordersDyn, #order bd))
                else ();
                collectE (b + 1)
              end
          val () = collectE 0
          val edgeOrders = DynArray.toVector ordersDyn
          val csr = GraphCsr.fromEdgesUnweighted {
            direction = GraphCsr.Undirected,
            nodeCount = k,
            edges = DynArray.toList edgesDyn
          }
          val vw = GraphCsr.fullView csr

          fun hSig h =
            let val at = ChemMol.atom (mol, h)
            in (#isotope at, #formalCharge at)
            end

          fun cmpOptInt (NONE, NONE) = EQUAL
            | cmpOptInt (NONE, SOME _) = LESS
            | cmpOptInt (SOME _, NONE) = GREATER
            | cmpOptInt (SOME a, SOME b) = Int.compare (a, b)

          fun cmpHSig ((i1, q1), (i2, q2)) =
            case cmpOptInt (i1, i2) of
              EQUAL => Int.compare (q1, q2)
            | ord => ord

          fun atomSig skelIdx =
            let
              val a = Vector.sub (skelAtoms, skelIdx)
              val at = ChemMol.atom (mol, a)
              val totH = ChemMol.totalHydrogens (mol, a)
              val hs = Vector.sub (termHsVec, skelIdx)
              val hSigs =
                if heavyMode then []
                else ListSort.sort cmpHSig (List.map hSig hs)
            in
              (#atomicNum at, #formalCharge at, #isotope at, #aromatic at, totH, List.length hs, hSigs)
            end

          val sigVec = Vector.tabulate (k, atomSig)
          val glim : GraphLimits.limits = {
            maxNodes = #maxAtoms ChemLimits.defaults,
            maxEdges = #maxBonds ChemLimits.defaults,
            maxCrossings = #maxCrossings GraphLimits.defaultLimits,
            maxIsoStates = #maxMatchStates ChemLimits.defaults,
            exactBudget = #exactBudget GraphLimits.defaultLimits
          }
          val opts : GraphIso.vf2_options = {
            limits = glim,
            predicates = {
              nodeMatch = SOME (fn (u, v) => Vector.sub (sigVec, u) = Vector.sub (sigVec, v)),
              edgeMatch = SOME (fn (e1, e2) => Vector.sub (edgeOrders, e1) = Vector.sub (edgeOrders, e2))
            },
            maxMatches = SOME 256
          }
          val idPerm = Vector.tabulate (k, fn i => i)
          val permsRaw =
            (GraphIso.vf2AllIso opts (vw, vw))
            handle GraphError.GraphError _ => []
          val perms = if List.null permsRaw then [idPerm] else permsRaw

          fun allPerms [] = [[]]
            | allPerms xs =
                let
                  fun ins x [] = [[x]]
                    | ins x (y :: ys) = (x :: y :: ys) :: List.map (fn zs => y :: zs) (ins x ys)
                  fun go [] = [[]]
                    | go (x :: rest) = List.concat (List.map (ins x) (go rest))
                in
                  go xs
                end

          fun distSq3 (a : Geom3d.point3, b : Geom3d.point3) =
            let
              val dx = #x a - #x b
              val dy = #y a - #y b
              val dz = #z a - #z b
            in
              dx * dx + dy * dy + dz * dz
            end

          fun pairHsWithTransform (xform : Geom3d.mat4, hs1 : int list, hs2 : int list) : int list =
            let
              val d = List.length hs1
            in
              if d = 0 then []
              else if d = 1 then hs1
              else if d <= 4 then
                let
                  val p1Pts = List.map (fn h =>
                    (h, hSig h, Geom3d.transformPoint4 (xform, Vector.sub (c1, h)))) hs1
                  val p2Info = List.map (fn h => (hSig h, Vector.sub (c2, h))) hs2
                  val candPerms = allPerms p1Pts
                  fun score [] [] acc = SOME acc
                    | score ((_, sig1, pt1) :: r1) ((sig2, pt2) :: r2) acc =
                        if sig1 <> sig2 then NONE
                        else score r1 r2 (acc + distSq3 (pt1, pt2))
                    | score _ _ _ = NONE
                  fun pickBest ([], bestOpt) =
                        (case bestOpt of SOME (p, _) => List.map #1 p | NONE => hs1)
                    | pickBest (p :: ps, bestOpt) =
                        (case score p p2Info 0.0 of
                           NONE => pickBest (ps, bestOpt)
                         | SOME s =>
                             (case bestOpt of
                                NONE => pickBest (ps, SOME (p, s))
                              | SOME (_, bs) =>
                                  if s < bs then pickBest (ps, SOME (p, s))
                                  else pickBest (ps, bestOpt)))
                in
                  pickBest (candPerms, NONE)
                end
              else
                (* Greedy nearest-neighbor matching for d >= 5 *)
                let
                  val used = Array.array (d, false)
                  val hs1Arr = Array.fromList hs1
                  val pts1 = Vector.tabulate (d, fn idx =>
                    Geom3d.transformPoint4 (xform, Vector.sub (c1, Array.sub (hs1Arr, idx))))
                  fun matchEach [] = []
                    | matchEach (h2 :: rest) =
                        let
                          val pt2 = Vector.sub (c2, h2)
                          val s2 = hSig h2
                          fun findMin (checkSig : bool, j, bestJ, bestD) =
                            if j >= d then bestJ
                            else if Array.sub (used, j) then findMin (checkSig, j + 1, bestJ, bestD)
                            else
                              let
                                val h1 = Array.sub (hs1Arr, j)
                                val ok = (not checkSig) orelse (hSig h1 = s2)
                                val d2 = distSq3 (Vector.sub (pts1, j), pt2)
                              in
                                if ok andalso (bestJ < 0 orelse d2 < bestD) then
                                  findMin (checkSig, j + 1, j, d2)
                                else findMin (checkSig, j + 1, bestJ, bestD)
                              end
                          val pick = findMin (true, 0, ~1, 0.0)
                          val pick' = if pick >= 0 then pick else findMin (false, 0, ~1, 0.0)
                        in
                          if pick' >= 0 then
                            (Array.update (used, pick', true);
                             Array.sub (hs1Arr, pick') :: matchEach rest)
                          else matchEach rest
                        end
                in
                  matchEach hs2
                end
            end

          fun isCollinearSkel () : bool =
            if k <= 2 then true
            else
              let
                val p0 = Vector.sub (skelC2, 0)
                val p1 = Vector.sub (skelC2, 1)
                val e01 = Geom3d.diff3 (p1, p0)
                fun chk i =
                  if i >= k then true
                  else
                    let
                      val e0i = Geom3d.diff3 (Vector.sub (skelC2, i), p0)
                    in
                      if Geom3d.norm3 (Geom3d.cross3 (e01, e0i)) > 1.0e~4 then false
                      else chk (i + 1)
                    end
              in
                chk 2
              end

          fun evalFullWithXform (perm : int vector, xform : Geom3d.mat4) : real =
            let
              val fullPerm = Array.array (n, Geom3d.origin3)
              fun fillSkel s =
                if s >= k then ()
                else
                  let
                    val s1 = Vector.sub (perm, s)
                    val a2 = Vector.sub (skelAtoms, s)
                    val a1 = Vector.sub (skelAtoms, s1)
                    val () = Array.update (fullPerm, a2, Vector.sub (c1, a1))
                    val hs2 = Vector.sub (termHsVec, s)
                    val hs1 = Vector.sub (termHsVec, s1)
                    val matchedHs1 = pairHsWithTransform (xform, hs1, hs2)
                    fun setHs ([], _) = ()
                      | setHs (_, []) = ()
                      | setHs (h2 :: r2, h1 :: r1) =
                          (Array.update (fullPerm, h2, Vector.sub (c1, h1));
                           setHs (r2, r1))
                  in
                    setHs (hs2, matchedHs1);
                    fillSkel (s + 1)
                  end
              val () = fillSkel 0
            in
              #rmsd (safeKabschAlign (Array.vector fullPerm, c2))
            end

          fun hSigsMatch ([], []) = true
            | hSigsMatch (h2 :: r2, h1 :: r1) = hSig h2 = hSig h1 andalso hSigsMatch (r2, r1)
            | hSigsMatch _ = false
        in
          if heavyMode orelse !totalTermHs = 0 then
            let
              val baseRmsd = kabschRmsd (skelC1, skelC2)
            in
              List.foldl (fn (perm, best) =>
                let
                  val permC1 = Vector.tabulate (k, fn idx =>
                    Vector.sub (skelC1, Vector.sub (perm, idx)))
                  val r = #rmsd (safeKabschAlign (permC1, skelC2))
                in
                  if r < best then r else best
                end) baseRmsd perms
            end
          else if k = 1 then
            let
              val sAtom = Vector.sub (skelAtoms, 0)
              val hs = Vector.sub (termHsVec, 0)
              val hsPerms =
                if List.length hs <= 4 then
                  List.filter (fn hp => hSigsMatch (hs, hp)) (allPerms hs)
                else [hs]
              val baseRmsd = kabschRmsd (c1, c2)
            in
              List.foldl (fn (hp, best) =>
                let
                  val fullPerm = Array.array (n, Geom3d.origin3)
                  val () = Array.update (fullPerm, sAtom, Vector.sub (c1, sAtom))
                  fun setH ([], _) = ()
                    | setH (_, []) = ()
                    | setH (h2 :: r2, h1 :: r1) =
                        (Array.update (fullPerm, h2, Vector.sub (c1, h1));
                         setH (r2, r1))
                  val () = setH (hs, hp)
                  val r = #rmsd (safeKabschAlign (Array.vector fullPerm, c2))
                in
                  if r < best then r else best
                end) baseRmsd hsPerms
            end
          else if isCollinearSkel () then
            let
              val baseRmsd = kabschRmsd (c1, c2)
              fun findAnchorSkel s =
                if s >= k then NONE
                else if not (List.null (Vector.sub (termHsVec, s))) then SOME s
                else findAnchorSkel (s + 1)
            in
              case findAnchorSkel 0 of
                NONE => baseRmsd
              | SOME sAnc =>
                  let
                    val hAnc2 = hd (Vector.sub (termHsVec, sAnc))
                    val hAnc2Sig = hSig hAnc2
                    val anc2Vec = Vector.tabulate (k + 1, fn idx =>
                      if idx < k then Vector.sub (skelC2, idx)
                      else Vector.sub (c2, hAnc2))
                  in
                    List.foldl (fn (perm, best) =>
                      let
                        val s1Anc = Vector.sub (perm, sAnc)
                        val hs1Anc = List.filter (fn h => hSig h = hAnc2Sig) (Vector.sub (termHsVec, s1Anc))
                      in
                        List.foldl (fn (hAnc1, bAcc) =>
                          let
                            val anc1Vec = Vector.tabulate (k + 1, fn idx =>
                              if idx < k then Vector.sub (skelC1, Vector.sub (perm, idx))
                              else Vector.sub (c1, hAnc1))
                            val {rotation, translation, ...} = safeKabschAlign (anc1Vec, anc2Vec)
                            val xform = Geom3d.mul4 (
                              Geom3d.translate4 (#dx translation, #dy translation, #dz translation),
                              rotation)
                            val r = evalFullWithXform (perm, xform)
                          in
                            if r < bAcc then r else bAcc
                          end) best hs1Anc
                      end) baseRmsd perms
                  end
            end
          else
            let
              val baseRmsd = kabschRmsd (c1, c2)
            in
              List.foldl (fn (perm, best) =>
                let
                  val permSkelC1 = Vector.tabulate (k, fn idx =>
                    Vector.sub (skelC1, Vector.sub (perm, idx)))
                  val {rotation, translation, ...} = safeKabschAlign (permSkelC1, skelC2)
                  val xform = Geom3d.mul4 (
                    Geom3d.translate4 (#dx translation, #dy translation, #dz translation),
                    rotation)
                  val r = evalFullWithXform (perm, xform)
                in
                  if r < best then r else best
                end) baseRmsd perms
            end
        end
    end

  (* ---- ETKDG-style Distance Geometry Conformer Embedding ---- *)

  fun idealBondLength (mol : ChemMol.t, u : int, v : int, bd : ChemMol.bond) : real =
    let
      val zu = #atomicNum (ChemMol.atom (mol, u))
      val zv = #atomicNum (ChemMol.atom (mol, v))
      val rSum = ChemElement.covalentRadius zu + ChemElement.covalentRadius zv
      val rBase = if rSum <= 0.1 then 1.5 else rSum
      val boShift =
        case #order bd of
          ChemMol.Single => 0.0
        | ChemMol.Aromatic => ~0.10
        | ChemMol.Double => ~0.18
        | ChemMol.Triple => ~0.30
        | ChemMol.Quadruple => ~0.38
        | ChemMol.Dative => 0.05
        | ChemMol.Hydrogen => 0.35
        | ChemMol.BondAny => 0.0
      val enDiff =
        case (ChemElement.electronegativity zu, ChemElement.electronegativity zv) of
          (SOME eu, SOME ev) => Real.abs (eu - ev)
        | _ => 0.0
      val enCorr = ~0.04 * enDiff
    in
      Real.max (0.65, rBase + boShift + enCorr)
    end

  fun atomRingSizeMin (mol : ChemMol.t, a : int) : int option =
    case ChemMol.ringInfo mol of
      NONE => NONE
    | SOME ri =>
        let
          fun chk (r : {atoms : int list, bonds : int list}, best) =
            if List.exists (fn x => x = a) (#atoms r) then
              let val len = List.length (#atoms r)
              in
                case best of
                  NONE => SOME len
                | SOME b => SOME (Int.min (b, len))
              end
            else best
        in
          List.foldl chk NONE (#sssr ri)
        end

  fun pairInSameRingSize (mol : ChemMol.t, u : int, v : int) : int option =
    case ChemMol.ringInfo mol of
      NONE => NONE
    | SOME ri =>
        let
          fun chk (r : {atoms : int list, bonds : int list}, best) =
            if List.exists (fn x => x = u) (#atoms r)
               andalso List.exists (fn x => x = v) (#atoms r)
            then
              let val len = List.length (#atoms r)
              in
                case best of
                  NONE => SOME len
                | SOME b => SOME (Int.min (b, len))
              end
            else best
        in
          List.foldl chk NONE (#sssr ri)
        end

  fun idealAngleRad (mol : ChemMol.t, i : int, j : int, k : int) : real =
    let
      val atJ = ChemMol.atom (mol, j)
      val baseDeg =
        case #hybridization atJ of
          ChemMol.Sp => 180.0
        | ChemMol.Sp2 => 120.0
        | ChemMol.Sp3 => 109.4712206
        | ChemMol.Sp3d => 90.0
        | ChemMol.Sp3d2 => 90.0
        | _ =>
            let val deg = ChemMol.degree (mol, j) + #explicitH atJ + #implicitH atJ
            in
              if deg <= 2 then 120.0 else 109.4712206
            end
      val ringAdj =
        case pairInSameRingSize (mol, i, k) of
          SOME 3 => 60.0
        | SOME 4 => 90.0
        | SOME 5 => if baseDeg < 115.0 then 108.0 else 112.0
        | _ =>
            (case atomRingSizeMin (mol, j) of
               SOME 3 => if baseDeg < 115.0 then 115.0 else baseDeg
             | _ => baseDeg)
    in
      ringAdj * radPerDeg
    end

  fun dist14AtTorsion (d12 : real, d23 : real, d34 : real, th1 : real, th2 : real, phi : real) : real =
    let
      val px = d12 * Math.cos th1
      val py = d12 * Math.sin th1
      val qx = d23 - d34 * Math.cos th2
      val qy = d34 * Math.sin th2 * Math.cos phi
      val qz = d34 * Math.sin th2 * Math.sin phi
      val dx = qx - px
      val dy = qy - py
      val dz = qz
    in
      Math.sqrt (dx * dx + dy * dy + dz * dz)
    end

  fun vdwLowerBound (mol : ChemMol.t, u : int, v : int) : real =
    let
      val ru = ChemElement.vdwRadius (#atomicNum (ChemMol.atom (mol, u)))
      val rv = ChemElement.vdwRadius (#atomicNum (ChemMol.atom (mol, v)))
      val rSum = if ru + rv <= 0.2 then 2.4 else ru + rv
    in
      0.78 * rSum
    end

  (* Build and triangle-smooth bounds for a connected component (or single molecule). *)
  fun embedComponent (mol : ChemMol.t,
                      {seed : Word64.word, enforceChirality : bool, useTorsions : bool})
      : Geom3d.point3 vector =
    let
      val n = ChemMol.atomCount mol
      val m = ChemMol.bondCount mol
    in
      if n = 0 then Vector.fromList []
      else if n = 1 then Vector.fromList [Geom3d.origin3]
      else if n = 2 then
        let
          val d =
            case ChemMol.bondBetween (mol, 0, 1) of
              SOME b => idealBondLength (mol, 0, 1, ChemMol.bond (mol, b))
            | NONE => 2.5
        in
          Vector.fromList [Geom3d.origin3, Geom3d.pt3 (d, 0.0, 0.0)]
        end
      else if n > 1024 then
        ChemError.fail (ChemError.LimitExceeded, "DG-MAX-ATOMS",
          "distance geometry component atom count " ^ Int.toString n ^ " exceeds limit 1024")
      else
        let
          val infBound = 1.0e6
          val L = Array.array (n * n, 0.0)
          val U = Array.array (n * n, infBound)
          fun getL (i, j) = Array.sub (L, i * n + j)
          fun getU (i, j) = Array.sub (U, i * n + j)
          fun setLU (i, j, lo, hi) =
            (Array.update (L, i * n + j, lo);
             Array.update (L, j * n + i, lo);
             Array.update (U, i * n + j, hi);
             Array.update (U, j * n + i, hi))
          fun tighten (i, j, lo, hi) =
            if i = j then ()
            else
              let
                val curL = getL (i, j)
                val curU = getU (i, j)
                val newL = Real.max (curL, lo)
                val newU = Real.min (curU, hi)
              in
                setLU (i, j, newL, newU)
              end
          val () =
            let
              fun initDiag i =
                if i >= n then ()
                else (setLU (i, i, 0.0, 0.0); initDiag (i + 1))
            in
              initDiag 0
            end

          (* Shortest hop distances to distinguish 1-2, 1-3, 1-4, >=1-5 *)
          val csr = ChemMol.toGraphCsr mol
          val apsp = GraphPath.floydWarshall (GraphCsr.fullView csr)
          fun hopDist (i, j) = Real.round (GraphPath.apspDist (apsp, i, j))

          val bondLenArr = Array.tabulate (m, fn b =>
            let val bd = ChemMol.bond (mol, b)
            in idealBondLength (mol, #src bd, #dst bd, bd)
            end)

          (* 1. 1-2 covalent bond bounds *)
          val () =
            let
              fun addB b =
                if b >= m then ()
                else
                  let
                    val bd = ChemMol.bond (mol, b)
                    val d = Array.sub (bondLenArr, b)
                    val tol = 0.015
                  in
                    tighten (#src bd, #dst bd, Real.max (0.5, d - tol), d + tol);
                    addB (b + 1)
                  end
            in
              addB 0
            end

          (* 2. 1-3 angle bounds *)
          val () =
            let
              fun addAngles j =
                if j >= n then ()
                else
                  let
                    val nbrs = ChemMol.neighbors (mol, j)
                    fun pairs [] = ()
                      | pairs ((i, b1) :: rest) =
                          (List.app (fn (k, b2) =>
                             let
                               val d1 = Array.sub (bondLenArr, b1)
                               val d2 = Array.sub (bondLenArr, b2)
                               val th = idealAngleRad (mol, i, j, k)
                               val d13 = Math.sqrt (Real.max (0.0,
                                 d1 * d1 + d2 * d2 - 2.0 * d1 * d2 * Math.cos th))
                               val tol = 0.04
                             in
                               tighten (i, k, Real.max (0.8, d13 - tol), d13 + tol)
                             end) rest;
                           pairs rest)
                  in
                    pairs nbrs;
                    addAngles (j + 1)
                  end
            in
              addAngles 0
            end

          (* Helper: determine if double bond j-k enforces cis or trans for (i, l) *)
          fun doubleBondPairTarget (j : int, k : int, bd : ChemMol.bond, i : int, l : int) : int option =
            if #order bd <> ChemMol.Double andalso #order bd <> ChemMol.Aromatic then NONE
            else if #order bd = ChemMol.Aromatic then
              (case pairInSameRingSize (mol, i, l) of
                 SOME rsz => if rsz <= 7 then SOME 1 else NONE
               | NONE => NONE)
            else
              let
                val st = #stereo bd
              in
                if st = ChemMol.BondStereoNone orelse st = ChemMol.StereoEither then
                  (case pairInSameRingSize (mol, i, l) of
                     SOME rsz => if rsz <= 7 then SOME 1 else NONE
                   | NONE => NONE)
                else
                  case #stereoAtoms bd of
                    NONE => NONE
                  | SOME (s1, s2) =>
                      let
                        val jMatch =
                          if s1 = i orelse s2 = i then SOME true
                          else if List.exists (fn (x, _) => x = s1 orelse x = s2) (ChemMol.neighbors (mol, j)) then SOME false
                          else NONE
                        val kMatch =
                          if s1 = l orelse s2 = l then SOME true
                          else if List.exists (fn (x, _) => x = s1 orelse x = s2) (ChemMol.neighbors (mol, k)) then SOME false
                          else NONE
                        val wantSameAsStereoAtoms =
                          case st of
                            ChemMol.StereoCis => true
                          | ChemMol.StereoZ => true
                          | ChemMol.StereoTrans => false
                          | ChemMol.StereoE => false
                          | _ => true
                      in
                        case (jMatch, kMatch) of
                          (SOME jm, SOME km) =>
                            let
                              val sameSide = (jm = km) = wantSameAsStereoAtoms
                            in
                              SOME (if sameSide then 1 else ~1)
                            end
                        | _ => NONE
                      end
              end

          (* 3. 1-4 torsion bounds *)
          val () =
            let
              fun addTorsions b =
                if b >= m then ()
                else
                  let
                    val bd = ChemMol.bond (mol, b)
                    val j = #src bd
                    val k = #dst bd
                    val djk = Array.sub (bondLenArr, b)
                    val jNbrs = List.filter (fn (x, _) => x <> k) (ChemMol.neighbors (mol, j))
                    val kNbrs = List.filter (fn (x, _) => x <> j) (ChemMol.neighbors (mol, k))
                  in
                    List.app (fn (i, bij) =>
                      List.app (fn (l, bkl) =>
                        if i = l orelse isSome (ChemMol.bondBetween (mol, i, l)) then ()
                        else if hopDist (i, l) < 3 then ()
                        else
                          let
                            val dij = Array.sub (bondLenArr, bij)
                            val dkl = Array.sub (bondLenArr, bkl)
                            val th1 = idealAngleRad (mol, i, j, k)
                            val th2 = idealAngleRad (mol, j, k, l)
                            val dCis = dist14AtTorsion (dij, djk, dkl, th1, th2, 0.0)
                            val dTrans = dist14AtTorsion (dij, djk, dkl, th1, th2, Math.pi)
                            val dMin = Real.min (dCis, dTrans)
                            val dMax = Real.max (dCis, dTrans)
                          in
                            case doubleBondPairTarget (j, k, bd, i, l) of
                              SOME 1 =>
                                tighten (i, l, Real.max (1.2, dCis - 0.08), dCis + 0.08)
                            | SOME ~1 =>
                                tighten (i, l, Real.max (1.2, dTrans - 0.08), dTrans + 0.08)
                            | _ =>
                                (case pairInSameRingSize (mol, i, l) of
                                   SOME rsz =>
                                     if rsz <= 6 then
                                       let
                                         val dGauche = dist14AtTorsion (dij, djk, dkl, th1, th2, Math.pi / 3.0)
                                       in
                                         tighten (i, l, Real.max (1.2, Real.min (dCis, dGauche) - 0.15),
                                                  Real.max (dCis, dGauche) + 0.25)
                                       end
                                     else
                                       tighten (i, l, Real.max (1.2, dMin - 0.15), dMax + 0.15)
                                 | NONE =>
                                     tighten (i, l, Real.max (1.2, dMin - 0.15), dMax + 0.15))
                          end) kNbrs) jNbrs;
                    addTorsions (b + 1)
                  end
            in
              addTorsions 0
            end

          (* 4. Nonbonded vdW lower bounds for pairs at topological distance >= 4 *)
          val () =
            let
              fun addVdwI i =
                if i >= n then ()
                else
                  let
                    fun addVdwJ j =
                      if j >= n then ()
                      else
                        let
                          val hd = hopDist (i, j)
                        in
                          if hd >= 4 then
                            let
                              val lb = vdwLowerBound (mol, i, j)
                              val curU = getU (i, j)
                              val safeLb = if curU < infBound * 0.5 then Real.min (lb, curU - 0.02) else lb
                            in
                              tighten (i, j, safeLb, curU)
                            end
                          else ();
                          addVdwJ (j + 1)
                        end
                  in
                    addVdwJ (i + 1);
                    addVdwI (i + 1)
                  end
            in
              addVdwI 0
            end

          (* 5. O(N^3) Triangle-Inequality Bounds Smoothing *)
          fun smoothBounds () =
            let
              fun loopK k =
                if k >= n then ()
                else
                  let
                    fun loopI i =
                      if i >= n then ()
                      else
                        let
                          fun loopJ j =
                            if j >= n then ()
                            else
                              if i = k orelse j = k then loopJ (j + 1)
                              else
                                let
                                  val uik = getU (i, k)
                                  val ukj = getU (k, j)
                                  val lik = getL (i, k)
                                  val lkj = getL (k, j)
                                  val uij = Real.min (getU (i, j), uik + ukj)
                                  val lij1 = Real.max (getL (i, j), lik - ukj)
                                  val lij = Real.max (lij1, lkj - uik)
                                in
                                  setLU (i, j, lij, uij);
                                  loopJ (j + 1)
                                end
                        in
                          loopJ (i + 1);
                          loopI (i + 1)
                        end
                  in
                    loopI 0;
                    loopK (k + 1)
                  end
              val () = loopK 0
              fun verifyI i =
                if i >= n then ()
                else
                  let
                    fun verifyJ j =
                      if j >= n then ()
                      else
                        let
                          val lij = getL (i, j)
                          val uij = getU (i, j)
                        in
                          if lij > uij + 1.0e~4 then
                            ChemError.fail (ChemError.Convergence, "DG-BOUNDS",
                              "inconsistent triangle-smoothed distance bounds between atoms "
                              ^ Int.toString i ^ " and " ^ Int.toString j)
                          else if lij > uij then
                            setLU (i, j, uij, uij)
                          else ();
                          verifyJ (j + 1)
                        end
                  in
                    verifyJ (i + 1);
                    verifyI (i + 1)
                  end
            in
              verifyI 0
            end
          val () = smoothBounds ()

          (* Collect chiral centers, planar sp2 centers, double bonds, and rotatable torsions *)
          datatype chiral_spec =
              Chiral4 of {c : int, n0 : int, n1 : int, n2 : int, n3 : int, sign : real}
            | Chiral3 of {c : int, n0 : int, n1 : int, n2 : int, sign : real}

          val chiralSpecs : chiral_spec list =
            if not enforceChirality then []
            else
              let
                fun collect a acc =
                  if a >= n then List.rev acc
                  else
                    let
                      val at = ChemMol.atom (mol, a)
                      val st = #stereo at
                    in
                      if st = ChemMol.TetraCW orelse st = ChemMol.TetraCCW then
                        let
                          val sgn = if st = ChemMol.TetraCW then 1.0 else ~1.0
                          val nbrs = List.map #1 (ChemMol.neighbors (mol, a))
                        in
                          case nbrs of
                            [n0, n1, n2, n3] =>
                              collect (a + 1) (Chiral4 {c = a, n0 = n0, n1 = n1, n2 = n2, n3 = n3, sign = sgn} :: acc)
                          | [n0, n1, n2] =>
                              if #explicitH at + #implicitH at <= 1 then
                                collect (a + 1) (Chiral3 {c = a, n0 = n0, n1 = n1, n2 = n2, sign = sgn} :: acc)
                              else collect (a + 1) acc
                          | _ => collect (a + 1) acc
                        end
                      else collect (a + 1) acc
                    end
              in
                collect 0 []
              end

          val planarCenters : (int * int * int * int) list =
            let
              fun collect a acc =
                if a >= n then List.rev acc
                else
                  let
                    val at = ChemMol.atom (mol, a)
                  in
                    if #hybridization at = ChemMol.Sp2 then
                      case List.map #1 (ChemMol.neighbors (mol, a)) of
                        [n0, n1, n2] => collect (a + 1) ((a, n0, n1, n2) :: acc)
                      | _ => collect (a + 1) acc
                    else collect (a + 1) acc
                  end
            in
              collect 0 []
            end

          (* Double bond E/Z planar + cis/trans constraint quadruples (i, j, k, l, targetSign: +1 cis, ~1 trans) *)
          val dbStereoTerms : (int * int * int * int * real) list =
            let
              fun collect b acc =
                if b >= m then List.rev acc
                else
                  let
                    val bd = ChemMol.bond (mol, b)
                  in
                    if #order bd = ChemMol.Double orelse #order bd = ChemMol.Aromatic then
                      let
                        val j = #src bd
                        val k = #dst bd
                        val jNbrs = List.filter (fn (x, _) => x <> k) (ChemMol.neighbors (mol, j))
                        val kNbrs = List.filter (fn (x, _) => x <> j) (ChemMol.neighbors (mol, k))
                      in
                        case (jNbrs, kNbrs) of
                          ((i, _) :: _, (l, _) :: _) =>
                            (case doubleBondPairTarget (j, k, bd, i, l) of
                               SOME sgn => collect (b + 1) ((i, j, k, l, Real.fromInt sgn) :: acc)
                             | NONE => collect (b + 1) acc)
                        | _ => collect (b + 1) acc
                      end
                    else collect (b + 1) acc
                  end
            in
              collect 0 []
            end

          val rotTorsions : (int * int * int * int * int) list =
            if not useTorsions then []
            else
              let
                val isRingBond =
                  case ChemMol.ringInfo mol of
                    SOME ri => (fn b => Vector.sub (#bondRingMembership ri, b))
                  | NONE => (fn _ => false)
                fun collect b acc =
                  if b >= m then List.rev acc
                  else
                    let val bd = ChemMol.bond (mol, b)
                    in
                      if #order bd = ChemMol.Single andalso not (isRingBond b) then
                        let
                          val j = #src bd
                          val k = #dst bd
                          val hj = #hybridization (ChemMol.atom (mol, j))
                          val hk = #hybridization (ChemMol.atom (mol, k))
                          val jNbrs = List.filter (fn (x, _) => x <> k) (ChemMol.neighbors (mol, j))
                          val kNbrs = List.filter (fn (x, _) => x <> j) (ChemMol.neighbors (mol, k))
                        in
                          case (jNbrs, kNbrs) of
                            ((i, _) :: _, (l, _) :: _) =>
                              if hj = ChemMol.Sp3 andalso hk = ChemMol.Sp3 then
                                collect (b + 1) ((i, j, k, l, 3) :: acc)
                              else if hj = ChemMol.Sp2 andalso hk = ChemMol.Sp2 then
                                collect (b + 1) ((i, j, k, l, 2) :: acc)
                              else
                                collect (b + 1) acc
                          | _ => collect (b + 1) acc
                        end
                      else collect (b + 1) acc
                    end
              in
                collect 0 []
              end

          (* Prebuild distance-pair list for fast objective/gradient *)
          val pairList : (int * int * real * real * real) vector =
            let
              val dyn = DynArray.new (n * (n - 1) div 2, (0, 0, 0.0, 0.0, 1.0))
              fun addI i =
                if i >= n then ()
                else
                  let
                    fun addJ j =
                      if j >= n then ()
                      else
                        let
                          val lo = getL (i, j)
                          val hi = getU (i, j)
                          val hd = hopDist (i, j)
                          val w = if hd <= 2 then 4.0 else if hd = 3 then 2.0 else 1.0
                        in
                          DynArray.push (dyn, (i, j, lo * lo, hi * hi, w));
                          addJ (j + 1)
                        end
                  in
                    addJ (i + 1);
                    addI (i + 1)
                  end
            in
              addI 0;
              DynArray.toVector dyn
            end

          (* Sample distances and compute initial 4D coordinates via metric matrix *)
          fun sampleInitial4D (rng0 : Random.gen) : RealVector.vector * Random.gen =
            let
              val D = Array.array (n * n, 0.0)
              val curL = Array.tabulate (n * n, fn idx => Array.sub (L, idx))
              val curU = Array.tabulate (n * n, fn idx => Array.sub (U, idx))
              val doMetrize = (n <= 60)

              fun updatePairTriangle (a, b, d) =
                let
                  fun upd k =
                    if k >= n then ()
                    else
                      (if k <> a andalso k <> b then
                         let
                           val uak = Array.sub (curU, a * n + k)
                           val lak = Array.sub (curL, a * n + k)
                           val ubk = Array.sub (curU, b * n + k)
                           val lbk = Array.sub (curL, b * n + k)
                           val newUbk = Real.min (ubk, uak + d)
                           val newLbk = Real.max (lbk, Real.max (lak - d, d - uak))
                           val newLbk' = Real.min (newLbk, newUbk)
                           val newUak = Real.min (uak, ubk + d)
                           val newLak = Real.max (lak, Real.max (lbk - d, d - ubk))
                           val newLak' = Real.min (newLak, newUak)
                         in
                           Array.update (curL, b * n + k, newLbk');
                           Array.update (curL, k * n + b, newLbk');
                           Array.update (curU, b * n + k, newUbk);
                           Array.update (curU, k * n + b, newUbk);
                           Array.update (curL, a * n + k, newLak');
                           Array.update (curL, k * n + a, newLak');
                           Array.update (curU, a * n + k, newUak);
                           Array.update (curU, k * n + a, newUak)
                         end
                       else ();
                       upd (k + 1))
                in
                  upd 0
                end

              fun sampleI (i, rng) =
                if i >= n then rng
                else
                  let
                    fun sampleJ (j, r) =
                      if j >= n then r
                      else
                        let
                          val lo = Array.sub (curL, i * n + j)
                          val hi = Array.sub (curU, i * n + j)
                          val hiSafe = Real.max (lo, hi)
                          val (u, r') = Random.real r
                          val d = lo + u * (hiSafe - lo)
                        in
                          Array.update (D, i * n + j, d);
                          Array.update (D, j * n + i, d);
                          if doMetrize then
                            (Array.update (curL, i * n + j, d);
                             Array.update (curL, j * n + i, d);
                             Array.update (curU, i * n + j, d);
                             Array.update (curU, j * n + i, d);
                             updatePairTriangle (i, j, d))
                          else ();
                          sampleJ (j + 1, r')
                        end
                  in
                    sampleI (i + 1, sampleJ (i + 1, rng))
                  end
              val rng1 = sampleI (0, rng0)

              (* Centered metric matrix G *)
              val d0Sq = Array.array (n, 0.0)
              val sumAll = ref 0.0
              val invN = 1.0 / Real.fromInt n
              val () =
                let
                  fun rowS i =
                    if i >= n then ()
                    else
                      let
                        fun colS (j, acc) =
                          if j >= n then acc
                          else
                            let val dij = Array.sub (D, i * n + j)
                            in colS (j + 1, acc + dij * dij)
                            end
                        val s = colS (0, 0.0) * invN
                      in
                        Array.update (d0Sq, i, s);
                        sumAll := !sumAll + s;
                        rowS (i + 1)
                      end
                in
                  rowS 0
                end
              val sAvg = !sumAll * invN
              val gMat = Tensor.tabulate TensorDtype.f64 ([n, n], fn [i, j] =>
                let
                  val dij = Array.sub (D, i * n + j)
                  val d0i = Array.sub (d0Sq, i) - 0.5 * sAvg
                  val d0j = Array.sub (d0Sq, j) - 0.5 * sAvg
                in
                  0.5 * (d0i + d0j - dij * dij)
                end | _ => 0.0)
              val {values, vectors} =
                (Lapack.eigh {uplo = Lapack.Lower} gMat)
                handle MathError.Error _ =>
                  ChemError.fail (ChemError.Convergence, "DG-EIGH",
                    "metric matrix eigendecomposition failed")
              val coords4 = Array.array (4 * n, 0.0)
              val rngRef = ref rng1
              val kDims = Int.min (4, n)
              fun fillDim d =
                if d >= kDims then ()
                else
                  let
                    val eigCol = n - 1 - d
                    val ev = Tensor.get (values, [eigCol])
                    val scale = if Real.isFinite ev andalso ev > 0.0 then Math.sqrt ev else 0.0
                    fun fillAtom i =
                      if i >= n then ()
                      else
                        (Array.update (coords4, 4 * i + d, scale * Tensor.get (vectors, [i, eigCol]));
                         fillAtom (i + 1))
                  in
                    fillAtom 0;
                    fillDim (d + 1)
                  end
              val () = fillDim 0

              (* Tiny seeded 4D jitter to avoid planar saddle points *)
              val () =
                let
                  fun jitter i =
                    if i >= n then ()
                    else
                      let
                        val (u, r') = Random.real (!rngRef)
                        val () = rngRef := r'
                      in
                        Array.update (coords4, 4 * i + 3,
                          Array.sub (coords4, 4 * i + 3) + 0.05 * (u - 0.5));
                        jitter (i + 1)
                      end
                in
                  jitter 0
                end
            in
              (RealVector.tabulate (Array.length coords4, fn i => Array.sub (coords4, i)), !rngRef)
            end

          (* 4D/3D Objective and Exact Analytic Gradient *)
          fun evalEnergyAndGrad (dim : int, wWeight : real, chiralWeight : real)
                                (x : RealVector.vector) : real * RealVector.vector =
            let
              val g = RealArray.array (dim * n, 0.0)
              val totalE = ref 0.0
              fun addG (atomIdx, comp, dv) =
                let val idx = dim * atomIdx + comp
                in RealArray.update (g, idx, RealArray.sub (g, idx) + dv)
                end
              fun coord (atomIdx, comp) = RealVector.sub (x, dim * atomIdx + comp)
              fun pt3Of i = Geom3d.pt3 (coord (i, 0), coord (i, 1), coord (i, 2))

              (* 1. Distance bounds violations *)
              val () = Vector.app (fn (i, j, lSq, uSq, w) =>
                let
                  val dx = coord (i, 0) - coord (j, 0)
                  val dy = coord (i, 1) - coord (j, 1)
                  val dz = coord (i, 2) - coord (j, 2)
                  val dw = if dim = 4 then coord (i, 3) - coord (j, 3) else 0.0
                  val dSq = dx * dx + dy * dy + dz * dz + dw * dw
                in
                  if dSq > uSq andalso uSq > 1.0e~8 then
                    let
                      val ratio = (dSq - uSq) / uSq
                      val e = w * ratio * ratio
                      val dRatio = (4.0 * w * ratio) / uSq
                    in
                      totalE := !totalE + e;
                      addG (i, 0, dRatio * dx); addG (j, 0, ~(dRatio * dx));
                      addG (i, 1, dRatio * dy); addG (j, 1, ~(dRatio * dy));
                      addG (i, 2, dRatio * dz); addG (j, 2, ~(dRatio * dz));
                      if dim = 4 then
                        (addG (i, 3, dRatio * dw); addG (j, 3, ~(dRatio * dw)))
                      else ()
                    end
                  else if dSq < lSq andalso lSq > 1.0e~8 then
                    let
                      val denom = lSq + 1.0e~4
                      val ratio = (lSq - dSq) / denom
                      val e = w * ratio * ratio
                      val dRatio = ~(4.0 * w * ratio) / denom
                    in
                      totalE := !totalE + e;
                      addG (i, 0, dRatio * dx); addG (j, 0, ~(dRatio * dx));
                      addG (i, 1, dRatio * dy); addG (j, 1, ~(dRatio * dy));
                      addG (i, 2, dRatio * dz); addG (j, 2, ~(dRatio * dz));
                      if dim = 4 then
                        (addG (i, 3, dRatio * dw); addG (j, 3, ~(dRatio * dw)))
                      else ()
                    end
                  else ()
                end) pairList

              (* 2. Chiral volume penalty *)
              val () =
                if chiralWeight <= 0.0 then ()
                else
                  List.app (fn spec =>
                    case spec of
                      Chiral4 {c, n0, n1, n2, n3, sign} =>
                        let
                          val pC = pt3Of c
                          val p0 = pt3Of n0
                          val p1 = pt3Of n1
                          val p2 = pt3Of n2
                          val p3 = pt3Of n3
                          val v = Geom3d.diff3 (pC, p0)
                          val e12 = Geom3d.diff3 (p2, p1)
                          val e13 = Geom3d.diff3 (p3, p1)
                          val cr = Geom3d.cross3 (e12, e13)
                          val vol = Geom3d.dot3 (v, cr)
                          val targetMin = 0.8
                          val signedVol = sign * vol
                        in
                          if signedVol < targetMin then
                            let
                              val diff = signedVol - targetMin
                              val e = chiralWeight * diff * diff
                              val dEdVol = 2.0 * chiralWeight * diff * sign
                              val gC = Geom3d.scale3 (dEdVol, cr)
                              val g0 = Geom3d.negVec3 gC
                              val g2 = Geom3d.scale3 (dEdVol, Geom3d.cross3 (e13, v))
                              val g3 = Geom3d.scale3 (dEdVol, Geom3d.cross3 (v, e12))
                              val g1 = Geom3d.negVec3 (Geom3d.addVec3 (g2, g3))
                              fun addV (idx, vv : Geom3d.vec3) =
                                (addG (idx, 0, #dx vv); addG (idx, 1, #dy vv); addG (idx, 2, #dz vv))
                            in
                              totalE := !totalE + e;
                              addV (c, gC); addV (n0, g0); addV (n1, g1); addV (n2, g2); addV (n3, g3)
                            end
                          else ()
                        end
                    | Chiral3 {c, n0, n1, n2, sign} =>
                        let
                          val pC = pt3Of c
                          val p0 = pt3Of n0
                          val p1 = pt3Of n1
                          val p2 = pt3Of n2
                          val d0 = Geom3d.diff3 (p0, pC)
                          val d1 = Geom3d.diff3 (p1, pC)
                          val d2 = Geom3d.diff3 (p2, pC)
                          (* Note: ChemPerceive signedTetraVol has opposite sign to d0 . (d1 x d2) *)
                          val vol = ~(Geom3d.dot3 (d0, Geom3d.cross3 (d1, d2)))
                          val targetMin = 0.4
                          val signedVol = sign * vol
                        in
                          if signedVol < targetMin then
                            let
                              val diff = signedVol - targetMin
                              val e = chiralWeight * diff * diff
                              val dEdVol = ~(2.0 * chiralWeight * diff * sign)
                              val g0 = Geom3d.scale3 (dEdVol, Geom3d.cross3 (d1, d2))
                              val g1 = Geom3d.scale3 (dEdVol, Geom3d.cross3 (d2, d0))
                              val g2 = Geom3d.scale3 (dEdVol, Geom3d.cross3 (d0, d1))
                              val gC = Geom3d.negVec3 (Geom3d.addVec3 (g0, Geom3d.addVec3 (g1, g2)))
                              fun addV (idx, vv : Geom3d.vec3) =
                                (addG (idx, 0, #dx vv); addG (idx, 1, #dy vv); addG (idx, 2, #dz vv))
                            in
                              totalE := !totalE + e;
                              addV (c, gC); addV (n0, g0); addV (n1, g1); addV (n2, g2)
                            end
                          else ()
                        end) chiralSpecs

              (* 3. Planar improper volume for sp2 centers *)
              val planarWeight = 2.0
              val () =
                List.app (fn (c, n0, n1, n2) =>
                  let
                    val pC = pt3Of c
                    val d0 = Geom3d.diff3 (pt3Of n0, pC)
                    val d1 = Geom3d.diff3 (pt3Of n1, pC)
                    val d2 = Geom3d.diff3 (pt3Of n2, pC)
                    val vol = Geom3d.dot3 (d0, Geom3d.cross3 (d1, d2))
                    val e = planarWeight * vol * vol
                    val dEdVol = 2.0 * planarWeight * vol
                    val g0 = Geom3d.scale3 (dEdVol, Geom3d.cross3 (d1, d2))
                    val g1 = Geom3d.scale3 (dEdVol, Geom3d.cross3 (d2, d0))
                    val g2 = Geom3d.scale3 (dEdVol, Geom3d.cross3 (d0, d1))
                    val gC = Geom3d.negVec3 (Geom3d.addVec3 (g0, Geom3d.addVec3 (g1, g2)))
                    fun addV (idx, vv : Geom3d.vec3) =
                      (addG (idx, 0, #dx vv); addG (idx, 1, #dy vv); addG (idx, 2, #dz vv))
                  in
                    totalE := !totalE + e;
                    addV (c, gC); addV (n0, g0); addV (n1, g1); addV (n2, g2)
                  end) planarCenters

              (* 4. Double-bond E/Z torsion cos(phi) term *)
              val () =
                List.app (fn (i, j, k, l, targetSgn) =>
                  let
                    val b1 = Geom3d.diff3 (pt3Of j, pt3Of i)
                    val b2 = Geom3d.diff3 (pt3Of k, pt3Of j)
                    val b3 = Geom3d.diff3 (pt3Of l, pt3Of k)
                    val mVec = Geom3d.cross3 (b1, b2)
                    val nVec = Geom3d.cross3 (b2, b3)
                    val mNorm = Geom3d.norm3 mVec
                    val nNorm = Geom3d.norm3 nVec
                  in
                    if mNorm > 1.0e~6 andalso nNorm > 1.0e~6 then
                      let
                        val mUnit = Geom3d.scale3 (1.0 / mNorm, mVec)
                        val nUnit = Geom3d.scale3 (1.0 / nNorm, nVec)
                        val c = Geom3d.dot3 (mUnit, nUnit)
                        (* targetSgn = +1 for cis (c -> +1), -1 for trans (c -> -1) *)
                        val diff = c - targetSgn
                        val wDb = 0.5
                        val e = wDb * diff * diff
                        val dEdC = 2.0 * wDb * diff
                        val dCdM = Geom3d.scale3 (1.0 / mNorm,
                          Geom3d.subVec3 (nUnit, Geom3d.scale3 (c, mUnit)))
                        val dCdN = Geom3d.scale3 (1.0 / nNorm,
                          Geom3d.subVec3 (mUnit, Geom3d.scale3 (c, nUnit)))
                        val dCdb1 = Geom3d.cross3 (b2, dCdM)
                        val dCdb2 = Geom3d.addVec3 (Geom3d.cross3 (dCdM, b1), Geom3d.cross3 (b3, dCdN))
                        val dCdb3 = Geom3d.cross3 (dCdN, b2)
                        val gI = Geom3d.scale3 (~dEdC, dCdb1)
                        val gJ = Geom3d.scale3 (dEdC, Geom3d.subVec3 (dCdb1, dCdb2))
                        val gK = Geom3d.scale3 (dEdC, Geom3d.subVec3 (dCdb2, dCdb3))
                        val gL = Geom3d.scale3 (dEdC, dCdb3)
                        fun addV (idx, vv : Geom3d.vec3) =
                          (addG (idx, 0, #dx vv); addG (idx, 1, #dy vv); addG (idx, 2, #dz vv))
                      in
                        totalE := !totalE + e;
                        addV (i, gI); addV (j, gJ); addV (k, gK); addV (l, gL)
                      end
                    else ()
                  end) dbStereoTerms

              (* 5. ETKDG-style torsion preferences *)
              val () =
                List.app (fn (i, j, k, l, mult) =>
                  let
                    val b1 = Geom3d.diff3 (pt3Of j, pt3Of i)
                    val b2 = Geom3d.diff3 (pt3Of k, pt3Of j)
                    val b3 = Geom3d.diff3 (pt3Of l, pt3Of k)
                    val mVec = Geom3d.cross3 (b1, b2)
                    val nVec = Geom3d.cross3 (b2, b3)
                    val mNorm = Geom3d.norm3 mVec
                    val nNorm = Geom3d.norm3 nVec
                  in
                    if mNorm > 1.0e~6 andalso nNorm > 1.0e~6 then
                      let
                        val mUnit = Geom3d.scale3 (1.0 / mNorm, mVec)
                        val nUnit = Geom3d.scale3 (1.0 / nNorm, nVec)
                        val c = Geom3d.dot3 (mUnit, nUnit)
                        val wTor = 0.08
                        val (e, dEdC) =
                          if mult = 3 then
                            (* wTor * (1 + cos(3*phi)) = wTor * (1 + 4*c^3 - 3*c) *)
                            (wTor * (1.0 + 4.0 * c * c * c - 3.0 * c),
                             wTor * (12.0 * c * c - 3.0))
                          else
                            (* mult = 2: wTor * (1 - cos(2*phi)) = wTor * (2 - 2*c^2) *)
                            (wTor * (2.0 - 2.0 * c * c),
                             wTor * (~4.0 * c))
                        val dCdM = Geom3d.scale3 (1.0 / mNorm,
                          Geom3d.subVec3 (nUnit, Geom3d.scale3 (c, mUnit)))
                        val dCdN = Geom3d.scale3 (1.0 / nNorm,
                          Geom3d.subVec3 (mUnit, Geom3d.scale3 (c, nUnit)))
                        val dCdb1 = Geom3d.cross3 (b2, dCdM)
                        val dCdb2 = Geom3d.addVec3 (Geom3d.cross3 (dCdM, b1), Geom3d.cross3 (b3, dCdN))
                        val dCdb3 = Geom3d.cross3 (dCdN, b2)
                        val gI = Geom3d.scale3 (~dEdC, dCdb1)
                        val gJ = Geom3d.scale3 (dEdC, Geom3d.subVec3 (dCdb1, dCdb2))
                        val gK = Geom3d.scale3 (dEdC, Geom3d.subVec3 (dCdb2, dCdb3))
                        val gL = Geom3d.scale3 (dEdC, dCdb3)
                        fun addV (idx, vv : Geom3d.vec3) =
                          (addG (idx, 0, #dx vv); addG (idx, 1, #dy vv); addG (idx, 2, #dz vv))
                      in
                        totalE := !totalE + e;
                        addV (i, gI); addV (j, gJ); addV (k, gK); addV (l, gL)
                      end
                    else ()
                  end) rotTorsions

              (* 6. Fourth-dimension collapse penalty *)
              val () =
                if dim = 4 andalso wWeight > 0.0 then
                  let
                    fun addW i =
                      if i >= n then ()
                      else
                        let val wi = coord (i, 3)
                        in
                          totalE := !totalE + wWeight * wi * wi;
                          addG (i, 3, 2.0 * wWeight * wi);
                          addW (i + 1)
                        end
                  in
                    addW 0
                  end
                else ()
            in
              (!totalE, RealArray.vector g)
            end

          fun vecEqBits (a : RealVector.vector, b : RealVector.vector) : bool =
            let
              val na = RealVector.length a
              fun lp i =
                if i >= na then true
                else if Real.== (RealVector.sub (a, i), RealVector.sub (b, i)) then lp (i + 1)
                else false
            in
              na = RealVector.length b andalso lp 0
            end

          fun runLbfgs (dim : int, wWeight : real, chiralWeight : real, maxIt : int, x0 : RealVector.vector) : RealVector.vector =
            let
              val lastX : RealVector.vector option ref = ref NONE
              val lastEG : (real * RealVector.vector) ref = ref (0.0, x0)
              fun evalCached (v : RealVector.vector) : real * RealVector.vector =
                case !lastX of
                  SOME prev =>
                    if vecEqBits (v, prev) then !lastEG
                    else
                      let val eg = evalEnergyAndGrad (dim, wWeight, chiralWeight) v
                      in lastX := SOME v; lastEG := eg; eg
                      end
                | NONE =>
                    let val eg = evalEnergyAndGrad (dim, wWeight, chiralWeight) v
                    in lastX := SOME v; lastEG := eg; eg
                    end
              val cand =
                (#params (Optimize.lbfgs {
                  objective = fn v => #1 (evalCached v),
                  grad = fn v => #2 (evalCached v),
                  initial = x0,
                  historySize = 10,
                  gradTol = 1.0e~4,
                  stepTol = 1.0e~8,
                  maxIter = maxIt
                }))
                handle MathError.Error _ => x0
            in
              if RealVector.all Real.isFinite cand then cand else x0
            end

          fun checkChiralityOk (pts : Geom3d.point3 vector) : bool =
            List.all (fn spec =>
              case spec of
                Chiral4 {c, n0, n1, n2, n3, sign} =>
                  let
                    val pC = Vector.sub (pts, c)
                    val p0 = Vector.sub (pts, n0)
                    val p1 = Vector.sub (pts, n1)
                    val p2 = Vector.sub (pts, n2)
                    val p3 = Vector.sub (pts, n3)
                    val vol = Geom3d.dot3 (Geom3d.diff3 (pC, p0),
                      Geom3d.cross3 (Geom3d.diff3 (p2, p1), Geom3d.diff3 (p3, p1)))
                  in
                    sign * vol > 0.1
                  end
              | Chiral3 {c, n0, n1, n2, sign} =>
                  let
                    val pC = Vector.sub (pts, c)
                    val d0 = Geom3d.diff3 (Vector.sub (pts, n0), pC)
                    val d1 = Geom3d.diff3 (Vector.sub (pts, n1), pC)
                    val d2 = Geom3d.diff3 (Vector.sub (pts, n2), pC)
                    val vol = ~(Geom3d.dot3 (d0, Geom3d.cross3 (d1, d2)))
                  in
                    sign * vol > 0.05
                  end) chiralSpecs

          fun tryEmbed (attempt : int, rng : Random.gen) : Geom3d.point3 vector =
            let
              val (x4_0, rng') = sampleInitial4D rng
              val cw = if enforceChirality then 2.0 else 0.0
              val x4_1 = runLbfgs (4, 0.05, cw, 200, x4_0)
              val x4_2 = runLbfgs (4, 1.0, cw, 150, x4_1)
              val x3_0 = RealVector.tabulate (3 * n, fn idx =>
                let
                  val a = idx div 3
                  val c = idx mod 3
                in
                  RealVector.sub (x4_2, 4 * a + c)
                end)
              val x3_1 = runLbfgs (3, 0.0, cw * 2.0, 200, x3_0)
              val pts = Vector.tabulate (n, fn i =>
                Geom3d.pt3 (RealVector.sub (x3_1, 3 * i),
                            RealVector.sub (x3_1, 3 * i + 1),
                            RealVector.sub (x3_1, 3 * i + 2)))
              val finiteOk =
                Vector.all (fn p =>
                  Real.isFinite (#x p) andalso Real.isFinite (#y p) andalso Real.isFinite (#z p)) pts
            in
              if not finiteOk then
                if attempt < 4 then tryEmbed (attempt + 1, rng')
                else ChemError.fail (ChemError.Convergence, "DG-NONFINITE",
                  "distance geometry embedding produced non-finite coordinates")
              else if not enforceChirality orelse checkChiralityOk pts orelse attempt >= 4 then pts
              else tryEmbed (attempt + 1, rng')
            end
        in
          tryEmbed (0, Random.fromSeed seed)
        end
    end

  fun embedConformer (opts as {seed : Word64.word, enforceChirality : bool, useTorsions : bool})
      (mol0 : ChemMol.t) : Geom3d.point3 vector =
    let
      val mol = ensureSanitized mol0
      val n = ChemMol.atomCount mol
    in
      if n = 0 then Vector.fromList []
      else
        let
          val frags = ChemMol.splitFragments mol
        in
          if List.length frags = 1 then
            embedComponent (mol, opts)
          else
            (* Embed each connected component independently and offset along X *)
            let
              val comps = Array.array (n, ~1)
              val compCnt = ref 0
              val q = DynArray.new (16, 0)
              fun bfs start =
                let
                  val cid = !compCnt
                  val () = compCnt := cid + 1
                  val () = Array.update (comps, start, cid)
                  val () = DynArray.clear q
                  val () = DynArray.push (q, start)
                  fun lp h =
                    if h >= DynArray.length q then ()
                    else
                      let val u = DynArray.sub (q, h)
                      in
                        List.app (fn (v, _) =>
                          if Array.sub (comps, v) < 0 then
                            (Array.update (comps, v, cid); DynArray.push (q, v))
                          else ()) (ChemMol.neighbors (mol, u));
                        lp (h + 1)
                      end
                in lp 0
                end
              fun findC a =
                if a >= n then ()
                else (if Array.sub (comps, a) < 0 then bfs a else (); findC (a + 1))
              val () = findC 0
              val outCoords = Array.array (n, Geom3d.origin3)
              val xOffset = ref 0.0
              fun processFrag (cid, frag :: rest) =
                let
                  val fPts = embedComponent (frag, {
                    seed = seed + Word64.fromInt cid,
                    enforceChirality = enforceChirality,
                    useTorsions = useTorsions
                  })
                  val minX = Vector.foldl (fn (p, acc) => Real.min (#x p, acc)) 1.0e30 fPts
                  val maxX = Vector.foldl (fn (p, acc) => Real.max (#x p, acc)) ~1.0e30 fPts
                  val shift = !xOffset - minX
                  val cursor = ref 0
                  fun writeA a =
                    if a >= n then ()
                    else
                      (if Array.sub (comps, a) = cid then
                         let
                           val p = Vector.sub (fPts, !cursor)
                         in
                           Array.update (outCoords, a, Geom3d.pt3 (#x p + shift, #y p, #z p));
                           cursor := !cursor + 1
                         end
                       else ();
                       writeA (a + 1))
                in
                  writeA 0;
                  xOffset := !xOffset + (maxX - minX) + 4.0;
                  processFrag (cid + 1, rest)
                end
                | processFrag (_, []) = ()
            in
              processFrag (0, frags);
              Array.vector outCoords
            end
        end
    end

  fun embedMultiple {numConfs : int, seed : Word64.word, pruneRmsd : real option, limits : ChemLimits.limits}
      (mol0 : ChemMol.t) : ChemMol.t =
    let
      val () = ChemLimits.validate limits
      val () =
        if numConfs < 0 then
          ChemError.fail (ChemError.Format, "DG-NUMCONFS", "numConfs must be non-negative")
        else if numConfs > #maxConformers limits then
          ChemError.fail (ChemError.LimitExceeded, "LIM-CONFS",
            "numConfs " ^ Int.toString numConfs ^ " exceeds maxConformers "
            ^ Int.toString (#maxConformers limits))
        else ()
      val () =
        case pruneRmsd of
          NONE => ()
        | SOME r =>
            if not (Real.isFinite r) orelse r < 0.0 then
              ChemError.fail (ChemError.Format, "DG-PRUNE", "invalid pruneRmsd threshold")
            else ()
      val mol = ensureSanitized mol0
      val () =
        if ChemMol.atomCount mol > #maxAtoms limits then
          ChemError.fail (ChemError.LimitExceeded, "LIM-ATOMS",
            "atom count exceeds maxAtoms")
        else if ChemMol.bondCount mol > #maxBonds limits then
          ChemError.fail (ChemError.LimitExceeded, "LIM-BONDS",
            "bond count exceeds maxBonds")
        else ()
      val maxTries = if numConfs > 100000000 then numConfs else numConfs * 3
      val useSym = ChemMol.atomCount mol <= 60

      fun isTooClose (cand : Geom3d.point3 vector, accepted : Geom3d.point3 vector list) : bool =
        case pruneRmsd of
          NONE => false
        | SOME thresh =>
            List.exists (fn prev =>
              let
                val r =
                  if useSym then bestSymmetryRmsd {heavyOnly = true} (mol, cand, prev)
                  else kabschRmsd (cand, prev)
              in
                r < thresh
              end) accepted

      fun loop (attempt : int, accepted : Geom3d.point3 vector list) : Geom3d.point3 vector list =
        if List.length accepted >= numConfs orelse attempt >= maxTries then List.rev accepted
        else
          let
            val s = Random.hash (seed + Word64.fromInt attempt * 0wx9E3779B97F4A7C15)
            val cand = embedConformer {seed = s, enforceChirality = true, useTorsions = true} mol
          in
            if isTooClose (cand, accepted) then loop (attempt + 1, accepted)
            else loop (attempt + 1, cand :: accepted)
          end

      val confCoords = loop (0, [])
      val bld = ChemMol.Builder.fromMol mol
      fun attach (i, []) = ()
        | attach (i, c :: cs) =
            (ChemMol.Builder.setConformer (bld, {id = i, is3d = true, coords = c});
             attach (i + 1, cs))
    in
      attach (0, confCoords);
      ChemMol.Builder.freeze bld
    end

  fun perceiveBonds (lim : ChemLimits.limits) (mol : ChemMol.t) : ChemMol.t =
    let
      val () = ChemLimits.validate lim
      val n = ChemMol.atomCount mol
      val () =
        if n > #maxAtoms lim then
          ChemError.fail (ChemError.LimitExceeded, "XYZ-MAX-ATOMS",
            "atom count exceeds maxAtoms")
        else ()
    in
      if n <= 1 then mol
      else
        let
          val coords =
            case List.find (fn c => #is3d c) (ChemMol.conformers mol) of
              SOME c => #coords c
            | NONE =>
                (case ChemMol.conformers mol of
                   c :: _ => #coords c
                 | [] => ChemError.fail (ChemError.Format, "XYZ-NO-COORDS",
                     "cannot perceive bonds without conformer coordinates"))
          val () = checkMolCoords (mol, coords)
          val covRadii = Vector.tabulate (n, fn i =>
            ChemElement.covalentRadius (#atomicNum (ChemMol.atom (mol, i))))
          val maxR = Vector.foldl (fn (r, acc) => Real.max (r, acc)) 0.5 covRadii
          val tol = 0.45
          val minDist = 0.40
          val cutoff = 2.0 * maxR + tol
          val cellSize = Real.max (1.0, cutoff)
          val indexedPts = Vector.tabulate (n, fn i => (i, Vector.sub (coords, i)))
          val grid =
            (Geom3dSpatial.buildCellGrid cellSize indexedPts)
            handle Domain =>
              ChemError.fail (ChemError.Format, "XYZ-COORDS",
                "coordinates out of supported spatial grid range")
          val rawPairs = Geom3dSpatial.queryPairsWithin (grid, cutoff)
          val sortedPairs =
            ListSort.sort (fn ((a1, b1, _), (a2, b2, _)) =>
              case Int.compare (Int.min (a1, b1), Int.min (a2, b2)) of
                EQUAL => Int.compare (Int.max (a1, b1), Int.max (a2, b2))
              | ord => ord) rawPairs

          val bld = ChemMol.Builder.fromMol mol
          val bondCnt = ref (ChemMol.bondCount mol)

          fun addPerceived (i, j, d) =
            let
              val u = Int.min (i, j)
              val v = Int.max (i, j)
              val zu = #atomicNum (ChemMol.atom (mol, u))
              val zv = #atomicNum (ChemMol.atom (mol, v))
            in
              if zu = 0 orelse zv = 0 then ()
              else if d >= minDist andalso d <= Vector.sub (covRadii, u) + Vector.sub (covRadii, v) + tol then
                case ChemMol.bondBetween (mol, u, v) of
                  SOME _ => ()
                | NONE =>
                    if !bondCnt >= #maxBonds lim then
                      ChemError.fail (ChemError.LimitExceeded, "XYZ-MAX-BONDS",
                        "perceived bond count exceeds maxBonds")
                    else
                      (ignore (ChemMol.Builder.addBond (bld, {
                         src = u,
                         dst = v,
                         order = ChemMol.Single,
                         aromatic = false,
                         conjugated = false,
                         stereo = ChemMol.BondStereoNone,
                         cip = NONE,
                         dir = ChemMol.DirNone,
                         stereoAtoms = NONE
                       }));
                       bondCnt := !bondCnt + 1)
              else ()
            end
        in
          List.app addPerceived sortedPairs;
          ChemMol.Builder.setSanitizeState (bld, ChemMol.Unsanitized);
          ChemMol.Builder.freeze bld
        end
    end
end
