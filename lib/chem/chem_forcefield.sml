(* Molecular mechanics force fields (UFF Z = 1..103 and MMFF94 99 organic types)
   with exact analytic gradients, restraints, L-BFGS minimization, and
   symplectic Velocity-Verlet molecular dynamics.

   Implements: CHEM_FORCEFIELD *)
structure ChemForceField :> CHEM_FORCEFIELD =
struct
  datatype ff_kind = UFF | MMFF94

  datatype restraint =
      DistRestraint of {i : int, j : int, minDist : real, maxDist : real, k : real}
    | AngleRestraint of {i : int, j : int, kIdx : int, minDeg : real, maxDeg : real, k : real}
    | TorsionRestraint of {i : int, j : int, kIdx : int, l : int, minDeg : real, maxDeg : real, k : real}
    | PositionRestraint of {i : int, target : Geom3d.point3, k : real}

  val radPerDeg = Math.pi / 180.0
  val degPerRad = 180.0 / Math.pi
  val kcalPerMolA2ToFs2 = 4.184e~4  (* (kcal/(mol*A)) / amu -> A/fs^2 *)
  (* Gas constant R = N_A * k_B in kcal/(mol*K) derived from CODATA 2022 PhysConst *)
  val kBoltzmann =
    UncertainQuantity.value PhysConst.gasConstantR
    / (1000.0 * Unit.factorToReal (Unit.factor SiUnits.calorieTh))

  fun ensureSanitized (mol : ChemMol.t) : ChemMol.t =
    case ChemMol.sanitizeState mol of
      ChemMol.Sanitized _ => mol
    | ChemMol.Unsanitized => ChemPerceive.sanitize ChemPerceive.defaultOptions mol

  fun checkFinitePt (p : Geom3d.point3) : unit =
    if Real.isFinite (#x p) andalso Real.isFinite (#y p) andalso Real.isFinite (#z p) then ()
    else ChemError.fail (ChemError.Format, "FF-NAN", "non-finite 3D coordinate")

  fun checkMolCoords (mol : ChemMol.t, coords : Geom3d.point3 vector) : unit =
    let
      val n = ChemMol.atomCount mol
    in
      if Vector.length coords <> n then
        ChemError.fail (ChemError.Format, "FF-LEN",
          "coordinate vector length " ^ Int.toString (Vector.length coords)
          ^ " does not match atomCount " ^ Int.toString n)
      else Vector.app checkFinitePt coords
    end

  fun checkIdx (n : int, idx : int) : unit =
    if idx < 0 orelse idx >= n then
      ChemError.fail (ChemError.Format, "FF-IDX",
        "atom index " ^ Int.toString idx ^ " out of bounds")
    else ()

  fun validateRestraints (n : int, restraints : restraint list) : unit =
    List.app (fn r =>
      case r of
        DistRestraint {i, j, minDist, maxDist, k} =>
          (checkIdx (n, i); checkIdx (n, j);
           if not (Real.isFinite minDist) orelse not (Real.isFinite maxDist)
              orelse not (Real.isFinite k) orelse minDist < 0.0 orelse maxDist < minDist orelse k < 0.0
           then ChemError.fail (ChemError.Format, "FF-RESTR", "invalid DistRestraint parameters")
           else ())
      | AngleRestraint {i, j, kIdx, minDeg, maxDeg, k} =>
          (checkIdx (n, i); checkIdx (n, j); checkIdx (n, kIdx);
           if not (Real.isFinite minDeg) orelse not (Real.isFinite maxDeg)
              orelse not (Real.isFinite k) orelse maxDeg < minDeg orelse k < 0.0
           then ChemError.fail (ChemError.Format, "FF-RESTR", "invalid AngleRestraint parameters")
           else ())
      | TorsionRestraint {i, j, kIdx, l, minDeg, maxDeg, k} =>
          (checkIdx (n, i); checkIdx (n, j); checkIdx (n, kIdx); checkIdx (n, l);
           if not (Real.isFinite minDeg) orelse not (Real.isFinite maxDeg)
              orelse not (Real.isFinite k) orelse k < 0.0
           then ChemError.fail (ChemError.Format, "FF-RESTR", "invalid TorsionRestraint parameters")
           else ())
      | PositionRestraint {i, target, k} =>
          (checkIdx (n, i); checkFinitePt target;
           if not (Real.isFinite k) orelse k < 0.0 then
             ChemError.fail (ChemError.Format, "FF-RESTR", "invalid PositionRestraint parameters")
           else ())) restraints

  fun bondOrderReal (mol : ChemMol.t, b : int) : real =
    let
      val bd = ChemMol.bond (mol, b)
    in
      case #order bd of
        ChemMol.Single =>
          let
            val u = #src bd
            val v = #dst bd
            val zu = #atomicNum (ChemMol.atom (mol, u))
            val zv = #atomicNum (ChemMol.atom (mol, v))
            fun isCarbonyl c =
              #atomicNum (ChemMol.atom (mol, c)) = 6 andalso
              List.exists (fn (x, bx) =>
                #atomicNum (ChemMol.atom (mol, x)) = 8
                andalso #order (ChemMol.bond (mol, bx)) = ChemMol.Double) (ChemMol.neighbors (mol, c))
          in
            if (zu = 7 andalso isCarbonyl v) orelse (zv = 7 andalso isCarbonyl u) then 1.41
            else 1.0
          end
      | ChemMol.Aromatic => 1.5
      | ChemMol.Double => 2.0
      | ChemMol.Triple => 3.0
      | ChemMol.Quadruple => 4.0
      | ChemMol.Dative => 1.0
      | ChemMol.Hydrogen => 0.5
      | ChemMol.BondAny => 1.0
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

  (* Sparse O(n)-memory topological distance lookup (up to 3 hops; >=4 returns 4) for cutoff evaluations *)
  fun computeSparseHopLookup (mol : ChemMol.t) : int * int -> int =
    let
      val n = ChemMol.atomCount mol
      val dist = Array.array (n, ~1)
      val q = Array.array (n, 0)
      val adjMaps = Vector.tabulate (n, fn src =>
        let
          val () = Array.update (dist, src, 0)
          val () = Array.update (q, 0, src)
          val mpRef = ref (IntMap.empty : int IntMap.map)
          fun bfs (head, tail) =
            if head >= tail then tail
            else
              let
                val u = Array.sub (q, head)
                val du = Array.sub (dist, u)
              in
                if du >= 3 then bfs (head + 1, tail)
                else
                  let
                    val tailRef = ref tail
                  in
                    List.app (fn (v, _) =>
                      if Array.sub (dist, v) < 0 then
                        let val dv = du + 1
                        in
                          Array.update (dist, v, dv);
                          if v > src then mpRef := IntMap.insert (!mpRef, v, dv) else ();
                          Array.update (q, !tailRef, v);
                          tailRef := !tailRef + 1
                        end
                      else ()) (ChemMol.neighbors (mol, u));
                    bfs (head + 1, !tailRef)
                  end
              end
          val visitedCount = bfs (0, 1)
          fun clearVisited k =
            if k >= visitedCount then ()
            else (Array.update (dist, Array.sub (q, k), ~1); clearVisited (k + 1))
        in
          clearVisited 0;
          !mpRef
        end)
    in
      fn (i, j) =>
        if i = j then 0
        else
          let
            val (a, b) = if i < j then (i, j) else (j, i)
          in
            case IntMap.find (Vector.sub (adjMaps, a), b) of
              SOME d => d
            | NONE => 4
          end
    end

  (* Compute topological distance classification up to 4: 0=self, 1=1-2, 2=1-3, 3=1-4, 4=>=1-5 *)
  fun computeHopTable (mol : ChemMol.t) : int array =
    let
      val n = ChemMol.atomCount mol
      val hops = Array.array (n * n, 4)
      val q = Array.array (n, 0)
      val dist = Array.array (n, ~1)
      fun bfs src =
        let
          val () =
            let fun clr i = if i >= n then () else (Array.update (dist, i, ~1); clr (i + 1))
            in clr 0
            end
          val () = Array.update (dist, src, 0)
          val () = Array.update (q, 0, src)
          val () = Array.update (hops, src * n + src, 0)
          fun lp (head, tail) =
            if head >= tail then ()
            else
              let
                val u = Array.sub (q, head)
                val du = Array.sub (dist, u)
              in
                if du >= 3 then lp (head + 1, tail)
                else
                  let
                    val tailRef = ref tail
                  in
                    List.app (fn (v, _) =>
                      if Array.sub (dist, v) < 0 then
                        let val dv = du + 1
                        in
                          Array.update (dist, v, dv);
                          Array.update (hops, src * n + v, dv);
                          Array.update (q, !tailRef, v);
                          tailRef := !tailRef + 1
                        end
                      else ()) (ChemMol.neighbors (mol, u));
                    lp (head + 1, !tailRef)
                  end
              end
        in
          lp (0, 1)
        end
      fun loopS s =
        if s >= n then ()
        else (bfs s; loopS (s + 1))
    in
      loopS 0;
      hops
    end

  fun buildHopLookup (mol : ChemMol.t, cutoffOpt : real option) : int * int -> int =
    case cutoffOpt of
      SOME _ => computeSparseHopLookup mol
    | NONE =>
        let val n = ChemMol.atomCount mol
        in
          if n <= 512 then
            let val hops = computeHopTable mol
            in fn (i, j) => Array.sub (hops, i * n + j)
            end
          else computeSparseHopLookup mol
        end

  (* ---- Shared Analytic Derivative Helpers ---- *)

  fun addGradVec (g : real array, idx : int, v : Geom3d.vec3) : unit =
    let
      val base = 3 * idx
    in
      Array.update (g, base, Array.sub (g, base) + #dx v);
      Array.update (g, base + 1, Array.sub (g, base + 1) + #dy v);
      Array.update (g, base + 2, Array.sub (g, base + 2) + #dz v)
    end

  fun ptAt (coords : Geom3d.point3 vector, i : int) : Geom3d.point3 =
    Vector.sub (coords, i)

  fun clampCos (c : real) : real =
    if c > 1.0 then 1.0 else if c < ~1.0 then ~1.0 else c

  (* Angle cos(theta), sin(theta), theta, and gradient wrt cos(theta) *)
  fun angleCosAndGrad (pi : Geom3d.point3, pj : Geom3d.point3, pk : Geom3d.point3)
      : (real * real * real * Geom3d.vec3 * Geom3d.vec3 * Geom3d.vec3) option =
    let
      val uVec = Geom3d.diff3 (pi, pj)
      val vVec = Geom3d.diff3 (pk, pj)
      val r1 = Geom3d.norm3 uVec
      val r2 = Geom3d.norm3 vVec
    in
      if r1 <= 1.0e~10 orelse r2 <= 1.0e~10 then NONE
      else
        let
          val u = Geom3d.scale3 (1.0 / r1, uVec)
          val v = Geom3d.scale3 (1.0 / r2, vVec)
          val c = clampCos (Geom3d.dot3 (u, v))
          val sinT = Geom3d.norm3 (Geom3d.cross3 (u, v))
          val th = Math.atan2 (sinT, c)
          val dCdI = Geom3d.scale3 (1.0 / r1, Geom3d.subVec3 (v, Geom3d.scale3 (c, u)))
          val dCdK = Geom3d.scale3 (1.0 / r2, Geom3d.subVec3 (u, Geom3d.scale3 (c, v)))
          val dCdJ = Geom3d.negVec3 (Geom3d.addVec3 (dCdI, dCdK))
        in
          SOME (c, sinT, th, dCdI, dCdJ, dCdK)
        end
    end

  (* Torsion cos(phi) and exact gradient wrt (i, j, k, l) *)
  fun torsionCosAndGrad (pi : Geom3d.point3, pj : Geom3d.point3,
                         pk : Geom3d.point3, pl : Geom3d.point3)
      : (real * Geom3d.vec3 * Geom3d.vec3 * Geom3d.vec3 * Geom3d.vec3) option =
    let
      val b1 = Geom3d.diff3 (pj, pi)
      val b2 = Geom3d.diff3 (pk, pj)
      val b3 = Geom3d.diff3 (pl, pk)
      val mVec = Geom3d.cross3 (b1, b2)
      val nVec = Geom3d.cross3 (b2, b3)
      val mNorm = Geom3d.norm3 mVec
      val nNorm = Geom3d.norm3 nVec
    in
      if mNorm <= 1.0e~9 orelse nNorm <= 1.0e~9 then NONE
      else
        let
          val mUnit = Geom3d.scale3 (1.0 / mNorm, mVec)
          val nUnit = Geom3d.scale3 (1.0 / nNorm, nVec)
          val c = clampCos (Geom3d.dot3 (mUnit, nUnit))
          val dCdM = Geom3d.scale3 (1.0 / mNorm, Geom3d.subVec3 (nUnit, Geom3d.scale3 (c, mUnit)))
          val dCdN = Geom3d.scale3 (1.0 / nNorm, Geom3d.subVec3 (mUnit, Geom3d.scale3 (c, nUnit)))
          val dCdb1 = Geom3d.cross3 (b2, dCdM)
          val dCdb2 = Geom3d.addVec3 (Geom3d.cross3 (dCdM, b1), Geom3d.cross3 (b3, dCdN))
          val dCdb3 = Geom3d.cross3 (dCdN, b2)
          val dCdI = Geom3d.negVec3 dCdb1
          val dCdJ = Geom3d.subVec3 (dCdb1, dCdb2)
          val dCdK = Geom3d.subVec3 (dCdb2, dCdb3)
          val dCdL = dCdb3
        in
          SOME (c, dCdI, dCdJ, dCdK, dCdL)
        end
    end

  (* Out-of-plane sin(chi) = (r_ji x r_jk) . r_jl / (|r_ji x r_jk| |r_jl|) and exact gradient *)
  fun oopSinAndGrad (pi : Geom3d.point3, pj : Geom3d.point3,
                     pk : Geom3d.point3, pl : Geom3d.point3)
      : (real * Geom3d.vec3 * Geom3d.vec3 * Geom3d.vec3 * Geom3d.vec3) option =
    let
      val rji = Geom3d.diff3 (pi, pj)
      val rjk = Geom3d.diff3 (pk, pj)
      val rjl = Geom3d.diff3 (pl, pj)
      val nVec = Geom3d.cross3 (rji, rjk)
      val nNorm = Geom3d.norm3 nVec
      val lNorm = Geom3d.norm3 rjl
    in
      if nNorm <= 1.0e~9 orelse lNorm <= 1.0e~9 then NONE
      else
        let
          val nUnit = Geom3d.scale3 (1.0 / nNorm, nVec)
          val lUnit = Geom3d.scale3 (1.0 / lNorm, rjl)
          val s = clampCos (Geom3d.dot3 (nUnit, lUnit))
          val dSdN = Geom3d.scale3 (1.0 / nNorm, Geom3d.subVec3 (lUnit, Geom3d.scale3 (s, nUnit)))
          val dSdL = Geom3d.scale3 (1.0 / lNorm, Geom3d.subVec3 (nUnit, Geom3d.scale3 (s, lUnit)))
          val dSdI = Geom3d.cross3 (rjk, dSdN)
          val dSdK = Geom3d.cross3 (dSdN, rji)
          val dSdJ = Geom3d.negVec3 (Geom3d.addVec3 (dSdI, Geom3d.addVec3 (dSdK, dSdL)))
        in
          SOME (s, dSdI, dSdJ, dSdK, dSdL)
        end
    end

  (* ---- UFF Atom Typing & Evaluation ---- *)

  fun uffTypeForAtom (mol : ChemMol.t, a : int) : ChemFfUffData.uff_param =
    let
      val at = ChemMol.atom (mol, a)
      val z = #atomicNum at
      val hyb = #hybridization at
      val arom = #aromatic at
      val deg = ChemMol.degree (mol, a) + #explicitH at + #implicitH at
      val nbrs = ChemMol.neighbors (mol, a)
      fun get lbl =
        case ChemFfUffData.lookupLabel lbl of
          SOME p => p
        | NONE => ChemFfUffData.fallbackForZ z
    in
      case z of
        1 => if deg >= 2 then get "H_b" else get "H_"
      | 5 => if hyb = ChemMol.Sp2 orelse arom then get "B_2" else get "B_3"
      | 6 =>
          if arom then get "C_R"
          else (case hyb of ChemMol.Sp => get "C_1" | ChemMol.Sp2 => get "C_2" | _ => get "C_3")
      | 7 =>
          if arom then get "N_R"
          else if hyb = ChemMol.Sp then get "N_1"
          else if hyb = ChemMol.Sp2 then get "N_2"
          else
            let
              val adjPi = List.exists (fn (x, _) =>
                let val xAt = ChemMol.atom (mol, x)
                in (#hybridization xAt = ChemMol.Sp2 orelse #aromatic xAt)
                   andalso (#atomicNum xAt = 6 orelse #atomicNum xAt = 16)
                end) nbrs
            in
              if adjPi andalso #formalCharge at = 0 then get "N_R" else get "N_3"
            end
      | 8 =>
          if arom then get "O_R"
          else if hyb = ChemMol.Sp then get "O_1"
          else if hyb = ChemMol.Sp2 then get "O_2"
          else
            let
              val adjPi = List.exists (fn (x, _) =>
                let val xAt = ChemMol.atom (mol, x)
                in (#hybridization xAt = ChemMol.Sp2 orelse #aromatic xAt)
                   andalso #atomicNum xAt = 6
                end) nbrs
            in
              if adjPi then get "O_R" else get "O_3"
            end
      | 9 => get "F_"
      | 15 => if deg >= 4 orelse ChemMol.totalValence (mol, a) >= 5 then get "P_3+5" else get "P_3+3"
      | 16 =>
          if arom then get "S_R"
          else if deg >= 4 orelse ChemMol.totalValence (mol, a) >= 5 then get "S_3+6"
          else if deg = 3 orelse ChemMol.totalValence (mol, a) >= 4 then get "S_3+4"
          else if hyb = ChemMol.Sp2 andalso ChemMol.degree (mol, a) = 1 then get "S_2"
          else get "S_3+2"
      | 17 => get "Cl"
      | 22 => if deg >= 5 then get "Ti6+4" else get "Ti3+4"
      | 26 => if deg >= 5 then get "Fe6+2" else get "Fe3+2"
      | 35 => get "Br"
      | 42 => if deg >= 5 then get "Mo6+6" else get "Mo3+6"
      | 53 => get "I_"
      | 74 => if deg >= 5 then get "W_6+6" else get "W_3+6"
      | _ => ChemFfUffData.fallbackForZ z
    end

  fun uffEquilBondLen (p1 : ChemFfUffData.uff_param, p2 : ChemFfUffData.uff_param, bo : real) : real =
    let
      val rSum = #r1 p1 + #r1 p2
      val rBO = ~0.1332 * rSum * Math.ln (Real.max (0.1, bo))
      val s1 = Math.sqrt (#chi p1)
      val s2 = Math.sqrt (#chi p2)
      val denom = #chi p1 * #r1 p1 + #chi p2 * #r1 p2
      val rEN =
        if denom > 1.0e~12 then
          (#r1 p1 * #r1 p2 * (s1 - s2) * (s1 - s2)) / denom
        else 0.0
    in
      Real.max (0.6, rSum + rBO - rEN)
    end

  fun prepareUff (mol : ChemMol.t, cutoffOpt : real option)
      : Geom3d.point3 vector * real array -> real =
    let
      val n = ChemMol.atomCount mol
      val m = ChemMol.bondCount mol
      val uffTypes = Vector.tabulate (n, fn a => uffTypeForAtom (mol, a))
      val boVec = Vector.tabulate (m, fn b => bondOrderReal (mol, b))
      val r0Vec = Vector.tabulate (m, fn b =>
        let
          val bd = ChemMol.bond (mol, b)
          val p1 = Vector.sub (uffTypes, #src bd)
          val p2 = Vector.sub (uffTypes, #dst bd)
        in
          uffEquilBondLen (p1, p2, Vector.sub (boVec, b))
        end)
      val hopOf = buildHopLookup (mol, cutoffOpt)
    in
      fn (coords : Geom3d.point3 vector, g : real array) =>
        let
          val totalE = ref 0.0

          (* 1. Bond stretch *)
          val () =
            let
              fun loopB b =
                if b >= m then ()
                else
                  let
                    val bd = ChemMol.bond (mol, b)
                    val i = #src bd
                    val j = #dst bd
                    val p1 = Vector.sub (uffTypes, i)
                    val p2 = Vector.sub (uffTypes, j)
                    val r0 = Vector.sub (r0Vec, b)
                    val k = 664.12 * (#z1 p1) * (#z1 p2) / (r0 * r0 * r0)
                    val dv = Geom3d.diff3 (ptAt (coords, i), ptAt (coords, j))
                    val r = Geom3d.norm3 dv
                    val dr = r - r0
                    val e = 0.5 * k * dr * dr
                  in
                    totalE := !totalE + e;
                    if r > 1.0e~12 then
                      let
                        val dEdr = k * dr
                        val gv = Geom3d.scale3 (dEdr / r, dv)
                      in
                        addGradVec (g, i, gv);
                        addGradVec (g, j, Geom3d.negVec3 gv)
                      end
                    else ();
                    loopB (b + 1)
                  end
            in
              loopB 0
            end

          (* 2. Angle bend *)
          val () =
            let
              fun loopJ j =
                if j >= n then ()
                else
                  let
                    val pJ = Vector.sub (uffTypes, j)
                    val nbrs = ChemMol.neighbors (mol, j)
                    val degJ = List.length nbrs
                    val th0Deg = #theta0 pJ
                    val th0 = th0Deg * radPerDeg
                    val c0 = Math.cos th0
                    val s0Sq = 1.0 - c0 * c0
                    fun pairs [] = ()
                      | pairs ((i, bij) :: rest) =
                          (List.app (fn (k, bjk) =>
                             let
                               val pI = Vector.sub (uffTypes, i)
                               val pK = Vector.sub (uffTypes, k)
                               val rij0 = Vector.sub (r0Vec, bij)
                               val rjk0 = Vector.sub (r0Vec, bjk)
                               val rikSq = rij0 * rij0 + rjk0 * rjk0 - 2.0 * rij0 * rjk0 * c0
                               val rik0 = Math.sqrt (Real.max (0.25, rikSq))
                               val rik5 = rik0 * rik0 * rik0 * rik0 * rik0
                               val kIJK =
                                 664.12 * (#z1 pI) * (#z1 pK) / rik5
                                 * (3.0 * rij0 * rjk0 * s0Sq - rikSq * c0)
                               val kVal = Real.max (10.0, kIJK)
                             in
                               case angleCosAndGrad (ptAt (coords, i), ptAt (coords, j), ptAt (coords, k)) of
                                 NONE => ()
                               | SOME (c, _, _, dCdI, dCdJ, dCdK) =>
                               let
                                 val (e, dEdC) =
                                   if Real.abs (th0Deg - 180.0) < 1.0 then
                                     (* Linear sp: K * (1 + cos theta) *)
                                     (kVal * (1.0 + c), kVal)
                                   else if Real.abs (th0Deg - 120.0) < 1.0 andalso degJ = 3 then
                                     (* Trigonal sp2: (K / 9) * (1 - cos(3*theta)) *)
                                     let val cos3 = 4.0 * c * c * c - 3.0 * c
                                     in ((kVal / 9.0) * (1.0 - cos3), ~(kVal / 9.0) * (12.0 * c * c - 3.0))
                                     end
                                   else if Real.abs (th0Deg - 90.0) < 1.0 andalso (degJ = 4 orelse degJ = 6) then
                                     (* Square-planar / octahedral: (K / 16) * (1 - cos(4*theta)) *)
                                     let val cos4 = 8.0 * c * c * c * c - 8.0 * c * c + 1.0
                                     in ((kVal / 16.0) * (1.0 - cos4), ~(kVal / 16.0) * (32.0 * c * c * c - 16.0 * c))
                                     end
                                   else
                                     (* General Fourier 3-term: K * (C0 + C1*c + C2*(2*c^2 - 1)) *)
                                     let
                                       val c2 = 1.0 / (4.0 * Real.max (0.05, s0Sq))
                                       val c1 = ~4.0 * c2 * c0
                                       val cc0 = c2 * (2.0 * c0 * c0 + 1.0)
                                     in
                                       (kVal * (cc0 + c1 * c + c2 * (2.0 * c * c - 1.0)),
                                        kVal * (c1 + 4.0 * c2 * c))
                                     end
                               in
                                 totalE := !totalE + e;
                                 addGradVec (g, i, Geom3d.scale3 (dEdC, dCdI));
                                 addGradVec (g, j, Geom3d.scale3 (dEdC, dCdJ));
                                 addGradVec (g, k, Geom3d.scale3 (dEdC, dCdK))
                               end
                         end) rest;
                       pairs rest)
              in
                pairs nbrs;
                loopJ (j + 1)
              end
        in
          loopJ 0
        end

      (* 3. Proper torsions *)
      val () =
        let
          fun loopB b =
            if b >= m then ()
            else
              let
                val bd = ChemMol.bond (mol, b)
                val j = #src bd
                val k = #dst bd
                val atJ = ChemMol.atom (mol, j)
                val atK = ChemMol.atom (mol, k)
                val pJ = Vector.sub (uffTypes, j)
                val pK = Vector.sub (uffTypes, k)
                val hybJ = #hybridization atJ
                val hybK = #hybridization atK
                val bo = Vector.sub (boVec, b)
                val jNbrs = List.filter (fn (x, _) => x <> k) (ChemMol.neighbors (mol, j))
                val kNbrs = List.filter (fn (x, _) => x <> j) (ChemMol.neighbors (mol, k))
                val numTors = Real.fromInt (Int.max (1, List.length jNbrs * List.length kNbrs))
              in
                if hybJ = ChemMol.Sp orelse hybK = ChemMol.Sp then ()
                else if List.null jNbrs orelse List.null kNbrs then ()
                else
                  let
                    val (nFold, cosNPhi0, vTotal) =
                      if hybJ = ChemMol.Sp3 andalso hybK = ChemMol.Sp3 then
                        let
                          val zj = #atomicNum atJ
                          val zk = #atomicNum atK
                          val isGrp16J = zj = 8 orelse zj = 16 orelse zj = 34 orelse zj = 52
                          val isGrp16K = zk = 8 orelse zk = 16 orelse zk = 34 orelse zk = 52
                        in
                          if isGrp16J andalso isGrp16K then
                            (2, ~1.0, Math.sqrt (Real.max (0.0, #v1 pJ * #v1 pK)) + 2.0)
                          else
                            (3, ~1.0, Math.sqrt (Real.max (0.0, #v1 pJ * #v1 pK)))
                        end
                      else if (hybJ = ChemMol.Sp2 orelse #aromatic atJ)
                              andalso (hybK = ChemMol.Sp2 orelse #aromatic atK) then
                        let
                          val v = 5.0 * Math.sqrt (Real.max (0.0, #u1 pJ * #u1 pK))
                                  * (1.0 + 4.18 * Math.ln (Real.max (1.0, bo)))
                        in
                          (2, 1.0, v)
                        end
                      else
                        (6, 1.0, 1.0)
                    val vPer = vTotal / numTors
                  in
                    if vPer > 1.0e~10 then
                      List.app (fn (i, _) =>
                        List.app (fn (l, _) =>
                          if i = l then ()
                          else
                            case torsionCosAndGrad (ptAt (coords, i), ptAt (coords, j),
                                                    ptAt (coords, k), ptAt (coords, l)) of
                              NONE => ()
                            | SOME (c, dCdI, dCdJ, dCdK, dCdL) =>
                                let
                                  val (cosN, dCosNdC) =
                                    case nFold of
                                      2 => (2.0 * c * c - 1.0, 4.0 * c)
                                    | 3 => (4.0 * c * c * c - 3.0 * c, 12.0 * c * c - 3.0)
                                    | _ =>
                                        (* n = 6: cos(6*phi) = 32*c^6 - 48*c^4 + 18*c^2 - 1 *)
                                        let
                                          val c2 = c * c
                                          val c4 = c2 * c2
                                        in
                                          (32.0 * c4 * c2 - 48.0 * c4 + 18.0 * c2 - 1.0,
                                           192.0 * c4 * c - 192.0 * c2 * c + 36.0 * c)
                                        end
                                  val e = 0.5 * vPer * (1.0 - cosNPhi0 * cosN)
                                  val dEdC = ~0.5 * vPer * cosNPhi0 * dCosNdC
                                in
                                  totalE := !totalE + e;
                                  addGradVec (g, i, Geom3d.scale3 (dEdC, dCdI));
                                  addGradVec (g, j, Geom3d.scale3 (dEdC, dCdJ));
                                  addGradVec (g, k, Geom3d.scale3 (dEdC, dCdK));
                                  addGradVec (g, l, Geom3d.scale3 (dEdC, dCdL))
                                end) kNbrs) jNbrs
                    else ()
                  end;
                loopB (b + 1)
              end
        in
          loopB 0
        end

      (* 4. Out-of-plane inversion for trigonal planar centers *)
      val () =
        let
          fun loopJ j =
            if j >= n then ()
            else
              let
                val atJ = ChemMol.atom (mol, j)
                val zj = #atomicNum atJ
                val hyb = #hybridization atJ
                val nbrs = List.map #1 (ChemMol.neighbors (mol, j))
              in
                if (hyb = ChemMol.Sp2 orelse #aromatic atJ)
                   andalso (zj = 6 orelse zj = 7 orelse zj = 8 orelse zj = 5 orelse zj = 15)
                then
                  case nbrs of
                    [i, k, l] =>
                      let
                        val bondedToO2 =
                          List.exists (fn x =>
                            let val ax = ChemMol.atom (mol, x)
                            in (#atomicNum ax = 8 orelse #atomicNum ax = 16)
                               andalso ChemMol.degree (mol, x) = 1
                            end) nbrs
                        val kInv = (if zj = 6 andalso bondedToO2 then 50.0 else 6.0) / 3.0
                        fun applyPerm (a1, a2, a3) =
                          case oopSinAndGrad (ptAt (coords, a1), ptAt (coords, j),
                                              ptAt (coords, a2), ptAt (coords, a3)) of
                            NONE => ()
                          | SOME (s, dSd1, dSdJ, dSd2, dSd3) =>
                              let
                                (* E = K_inv * (1 + cos(2*Y)) = K_inv * 2 * s^2 *)
                                val e = 2.0 * kInv * s * s
                                val dEdS = 4.0 * kInv * s
                              in
                                totalE := !totalE + e;
                                addGradVec (g, a1, Geom3d.scale3 (dEdS, dSd1));
                                addGradVec (g, j, Geom3d.scale3 (dEdS, dSdJ));
                                addGradVec (g, a2, Geom3d.scale3 (dEdS, dSd2));
                                addGradVec (g, a3, Geom3d.scale3 (dEdS, dSd3))
                              end
                      in
                        applyPerm (i, k, l);
                        applyPerm (k, l, i);
                        applyPerm (l, i, k)
                      end
                  | _ => ()
                else ();
                loopJ (j + 1)
              end
        in
          loopJ 0
        end

      (* 5. Nonbonded LJ 12-6 vdW for pairs at topological distance >= 3 *)
      fun evalPair (i : int, j : int, dv : Geom3d.vec3, r : real) =
        let
          val hd = hopOf (i, j)
        in
          if hd < 3 then ()
          else
            let
              val pI = Vector.sub (uffTypes, i)
              val pJ = Vector.sub (uffTypes, j)
              val xIJ = Math.sqrt (#x1 pI * #x1 pJ)
              val dIJ = Math.sqrt (#d1 pI * #d1 pJ)
              val rMin = Real.max (0.05, 0.05 * xIJ)
            in
              if r < rMin then
                (* C1-continuous linear repulsive wall below rMin avoids r = 0 singularity / overflow *)
                let
                  val ratio = xIJ / rMin
                  val r2 = ratio * ratio
                  val u = r2 * r2 * r2
                  val eMin = dIJ * (u * u - 2.0 * u)
                  val dEdrMin = dIJ * (~12.0 * (u * u - u) / rMin)
                  val e = eMin + dEdrMin * (r - rMin)
                in
                  totalE := !totalE + e;
                  if r > 1.0e~12 then
                    let val gv = Geom3d.scale3 (dEdrMin / r, dv)
                    in
                      addGradVec (g, i, gv);
                      addGradVec (g, j, Geom3d.negVec3 gv)
                    end
                  else ()
                end
              else
                let
                  val ratio = xIJ / r
                  val r2 = ratio * ratio
                  val u = r2 * r2 * r2
                  val e = dIJ * (u * u - 2.0 * u)
                  val dEdr = dIJ * (~12.0 * (u * u - u) / r)
                  val gv = Geom3d.scale3 (dEdr / r, dv)
                in
                  totalE := !totalE + e;
                  addGradVec (g, i, gv);
                  addGradVec (g, j, Geom3d.negVec3 gv)
                end
            end
        end
      val () =
        case cutoffOpt of
          NONE =>
            let
              fun lpI i =
                if i >= n then ()
                else
                  let
                    fun lpJ j =
                      if j >= n then ()
                      else
                        let
                          val dv = Geom3d.diff3 (ptAt (coords, i), ptAt (coords, j))
                          val r = Geom3d.norm3 dv
                        in
                          evalPair (i, j, dv, r);
                          lpJ (j + 1)
                        end
                  in
                    lpJ (i + 1);
                    lpI (i + 1)
                  end
            in
              lpI 0
            end
        | SOME rCut =>
            let
              val cellSz = Real.max (1.0, rCut * 0.5)
              val pts = Vector.tabulate (n, fn i => (i, Vector.sub (coords, i)))
              val grid =
                (Geom3dSpatial.buildCellGrid cellSz pts)
                handle Domain =>
                  ChemError.fail (ChemError.Format, "FF-COORDS",
                    "coordinates out of supported spatial grid range")
              val pairs = Geom3dSpatial.queryPairsWithin (grid, rCut)
            in
              List.app (fn (i, j, r) =>
                let val dv = Geom3d.diff3 (ptAt (coords, i), ptAt (coords, j))
                in evalPair (i, j, dv, r)
                end) pairs
            end
        in
          !totalE
        end
    end

  (* ---- MMFF94 Atom Typing & Evaluation ---- *)

  fun mmffTypeForAtom (mol : ChemMol.t, a : int) : int =
    let
      val at = ChemMol.atom (mol, a)
      val z = #atomicNum at
      val q = #formalCharge at
      val hyb = #hybridization at
      val arom = #aromatic at
      val nbrs = ChemMol.neighbors (mol, a)
      val deg = List.length nbrs

      fun hasDblTo targetZ =
        List.exists (fn (x, b) =>
          #atomicNum (ChemMol.atom (mol, x)) = targetZ
          andalso #order (ChemMol.bond (mol, b)) = ChemMol.Double) nbrs

      fun countAdjZ targetZ =
        List.foldl (fn ((x, _), acc) =>
          if #atomicNum (ChemMol.atom (mol, x)) = targetZ then acc + 1 else acc) 0 nbrs

      fun isBondedToCarbonyl () =
        List.exists (fn (x, _) =>
          let val ax = ChemMol.atom (mol, x)
          in #atomicNum ax = 6 andalso not (#aromatic ax) andalso
             List.exists (fn (y, by) =>
               let val zy = #atomicNum (ChemMol.atom (mol, y))
                   val ord = #order (ChemMol.bond (mol, by))
               in (zy = 8 orelse zy = 16) andalso ord = ChemMol.Double
               end) (ChemMol.neighbors (mol, x))
          end) nbrs

      fun isBondedToSulfonyl () =
        List.exists (fn (x, _) =>
          #atomicNum (ChemMol.atom (mol, x)) = 16 andalso
          List.length (List.filter (fn (y, by) =>
            #atomicNum (ChemMol.atom (mol, y)) = 8
            andalso #order (ChemMol.bond (mol, by)) = ChemMol.Double) (ChemMol.neighbors (mol, x))) >= 2) nbrs

      fun minRingSize () =
        case ChemMol.ringInfo mol of
          NONE => NONE
        | SOME ri =>
            List.foldl (fn (r : {atoms : int list, bonds : int list}, best) =>
              if List.exists (fn x => x = a) (#atoms r) then
                let val l = List.length (#atoms r)
                in case best of NONE => SOME l | SOME b => SOME (Int.min (b, l))
                end
              else best) NONE (#sssr ri)
    in
      case z of
        1 =>
          (case nbrs of
             (p, _) :: _ =>
               let
                 val pAt = ChemMol.atom (mol, p)
                 val pz = #atomicNum pAt
                 val pq = #formalCharge pAt
               in
                 if pz = 8 then
                   let
                     val pNbrs = ChemMol.neighbors (mol, p)
                     val pAllH = List.all (fn (x, _) => #atomicNum (ChemMol.atom (mol, x)) = 1) pNbrs
                   in
                     if pq > 0 then 50
                     else if pq = 0 andalso ChemMol.totalHydrogens (mol, p) = 2 andalso pAllH then 31
                     else
                       let
                         val onC = List.find (fn (x, _) => #atomicNum (ChemMol.atom (mol, x)) = 6) pNbrs
                       in
                         case onC of
                           SOME (c, _) =>
                             let
                               val cAt = ChemMol.atom (mol, c)
                               val hasCO = List.exists (fn (y, by) =>
                                 #atomicNum (ChemMol.atom (mol, y)) = 8 andalso
                                 #order (ChemMol.bond (mol, by)) = ChemMol.Double) (ChemMol.neighbors (mol, c))
                             in
                               if hasCO then 24
                               else if #aromatic cAt orelse #hybridization cAt = ChemMol.Sp2 then 29
                               else 21
                             end
                         | NONE => 21
                       end
                   end
                 else if pz = 7 then
                   if pq > 0 then 36
                   else if List.exists (fn (x, _) =>
                     #atomicNum (ChemMol.atom (mol, x)) = 6 andalso
                     List.exists (fn (y, by) =>
                       #atomicNum (ChemMol.atom (mol, y)) = 8 andalso
                       #order (ChemMol.bond (mol, by)) = ChemMol.Double) (ChemMol.neighbors (mol, x)))
                     (ChemMol.neighbors (mol, p))
                   then 28
                   else if #hybridization pAt = ChemMol.Sp2 orelse #aromatic pAt then 27
                   else 23
                 else if pz = 16 then 71
                 else if pz = 15 then 77
                 else 5
               end
           | [] => 5)
      | 3 => 92
      | 6 =>
          if arom then
            (case minRingSize () of
               SOME 5 =>
                 if q > 0 then 80
                 else if List.exists (fn (x, _) => #atomicNum (ChemMol.atom (mol, x)) <> 6) nbrs then 63
                 else 64
             | _ => 37)
          else if hyb = ChemMol.Sp then 4
          else if hyb = ChemMol.Sp2 then
            let
              val oNbrs = List.filter (fn (x, _) => #atomicNum (ChemMol.atom (mol, x)) = 8) nbrs
              val hasOminus = List.exists (fn (x, _) => #formalCharge (ChemMol.atom (mol, x)) < 0) oNbrs
            in
              if hasDblTo 8 andalso hasOminus then 41
              else if hasDblTo 8 orelse hasDblTo 16 then 3
              else if minRingSize () = SOME 4 then 30
              else 2
            end
          else
            (case minRingSize () of
               SOME 3 => 22
             | SOME 4 => 20
             | _ => 1)
      | 7 =>
          if arom then
            (case minRingSize () of
               SOME 5 =>
                 if q > 0 then 79
                 else if q < 0 then 81
                 else if ChemMol.totalHydrogens (mol, a) > 0 orelse deg = 3 then 40
                 else 65
             | _ =>
                 if q > 0 then 58 else 39)
          else if hyb = ChemMol.Sp then
            if q > 0 then 53 else 42
          else if q > 0 then
            if deg = 4 then 61
            else if countAdjZ 8 >= 2 then 45
            else 34
          else if isBondedToSulfonyl () then 43
          else if isBondedToCarbonyl () then 10
          else if hasDblTo 7 then 48
          else if hyb = ChemMol.Sp2 orelse hasDblTo 6 orelse hasDblTo 8 then 9
          else 8
      | 8 =>
          let
            fun isOnNitroN () =
              deg = 1 andalso List.exists (fn (x, _) =>
                let val ax = ChemMol.atom (mol, x)
                in
                  #atomicNum ax = 7 andalso #formalCharge ax > 0 andalso
                  List.length (List.filter (fn (y, _) =>
                    #atomicNum (ChemMol.atom (mol, y)) = 8) (ChemMol.neighbors (mol, x))) >= 2
                end) nbrs
            fun isOnCarboxylateC () =
              deg = 1 andalso List.exists (fn (x, _) =>
                #atomicNum (ChemMol.atom (mol, x)) = 6 andalso
                let
                  val xNbrs = ChemMol.neighbors (mol, x)
                  val hasO2 = List.exists (fn (y, by) =>
                    #atomicNum (ChemMol.atom (mol, y)) = 8 andalso
                    #order (ChemMol.bond (mol, by)) = ChemMol.Double) xNbrs
                  val hasOminus = List.exists (fn (y, _) =>
                    #atomicNum (ChemMol.atom (mol, y)) = 8 andalso
                    #formalCharge (ChemMol.atom (mol, y)) < 0) xNbrs
                in
                  hasO2 andalso hasOminus
                end) nbrs
            val allHNbrs = List.all (fn (x, _) => #atomicNum (ChemMol.atom (mol, x)) = 1) nbrs
          in
            if arom then (if q > 0 then 85 else 59)
            else if isOnCarboxylateC () orelse isOnNitroN () then 32
            else if q < 0 then 35
            else if q > 0 then 49
            else if deg = 1 andalso hasDblTo 6 then 7
            else if deg = 1 andalso hasDblTo 16 then 82
            else if deg = 1 andalso hasDblTo 15 then 83
            else if deg = 1 andalso hasDblTo 7 then 47
            else if List.exists (fn (x, _) =>
              let val ax = ChemMol.atom (mol, x)
              in #atomicNum ax = 7 andalso #formalCharge ax > 0
              end) nbrs
            then 47
            else if q = 0 andalso ChemMol.totalHydrogens (mol, a) = 2 andalso allHNbrs then 70
            else 6
          end
      | 9 => if deg = 0 andalso q < 0 then 89 else 11
      | 11 => 93
      | 12 => 99
      | 14 => 19
      | 15 => if deg >= 4 orelse hasDblTo 8 then 26 else 25
      | 16 =>
          if arom then 44
          else if q < 0 andalso deg <= 1 then 72
          else if List.length (List.filter (fn (x, bx) =>
            #atomicNum (ChemMol.atom (mol, x)) = 8 andalso
            #order (ChemMol.bond (mol, bx)) = ChemMol.Double) nbrs) >= 2 orelse deg >= 4
          then 18
          else if hasDblTo 8 orelse deg = 3 then 17
          else if hasDblTo 6 then 16
          else if countAdjZ 16 >= 1 then 74
          else 15
      | 17 => if deg = 0 andalso q < 0 then 90 else 12
      | 19 => 94
      | 20 => 96
      | 26 => if q >= 3 then 88 else 87
      | 29 => if q >= 2 then 98 else 97
      | 30 => 95
      | 35 => if deg = 0 andalso q < 0 then 91 else 13
      | 53 => 14
      | _ => 1
    end

  fun prepareMmff94 (mol : ChemMol.t, cutoffOpt : real option)
      : Geom3d.point3 vector * real array -> real =
    let
      val n = ChemMol.atomCount mol
      val m = ChemMol.bondCount mol
      val mTypes = Vector.tabulate (n, fn a => mmffTypeForAtom (mol, a))
      val mProps = Vector.tabulate (n, fn a => ChemFfMmffData.getProp (Vector.sub (mTypes, a)))
      val boVec = Vector.tabulate (m, fn b => bondOrderReal (mol, b))
      val bondParamsVec = Vector.tabulate (m, fn b =>
        let
          val bd = ChemMol.bond (mol, b)
          val t1 = Vector.sub (mTypes, #src bd)
          val t2 = Vector.sub (mTypes, #dst bd)
          val bo = Vector.sub (boVec, b)
        in
          ChemFfMmffData.bondParams (t1, t2, bo, #aromatic bd)
        end)
      val cs = ~2.0
      val cbRad = ~0.007 * degPerRad
      val mdynToKcal = 143.9325

      (* Precompute MMFF94 angle & stretch-bend terms once per topology *)
      val angleTerms =
        let
          val acc = ref ([] : (int * int * int * int * int * real * real * bool * real * real) list)
          fun loopJ j =
            if j >= n then ()
            else
              let
                val tJ = Vector.sub (mTypes, j)
                val nbrs = ChemMol.neighbors (mol, j)
                fun pairs [] = ()
                  | pairs ((i, bij) :: rest) =
                      (List.app (fn (k, bjk) =>
                         let
                           val tI = Vector.sub (mTypes, i)
                           val tK = Vector.sub (mTypes, k)
                           val rsz = pairInSameRingSize (mol, i, k)
                           val (ka, th0Deg, isLin) = ChemFfMmffData.angleParams (tI, tJ, tK, rsz)
                           val (kbaIJ, kbaJK) = ChemFfMmffData.stretchBendParams (tI, tJ, tK, isLin)
                         in
                           acc := (i, j, k, bij, bjk, ka, th0Deg, isLin, kbaIJ, kbaJK) :: !acc
                         end) rest;
                       pairs rest)
              in
                pairs nbrs;
                loopJ (j + 1)
              end
        in
          loopJ 0;
          Vector.fromList (List.rev (!acc))
        end

      (* Partial charges via formal charges (conserving total charge), resonance symmetrization, and empirical BCIs *)
      val charges = Array.tabulate (n, fn a =>
        Real.fromInt (#formalCharge (ChemMol.atom (mol, a))))
      val () =
        let
          fun symCenter c =
            if c >= n then ()
            else
              let
                val cz = #atomicNum (ChemMol.atom (mol, c))
              in
                if cz = 6 orelse cz = 7 orelse cz = 15 orelse cz = 16 then
                  let
                    val termOs = List.filter (fn (x, _) =>
                      let val tx = Vector.sub (mTypes, x)
                      in
                        #atomicNum (ChemMol.atom (mol, x)) = 8
                        andalso ChemMol.degree (mol, x) = 1
                        andalso (tx = 32 orelse tx = 82 orelse tx = 83 orelse tx = 84)
                      end) (ChemMol.neighbors (mol, c))
                    val kO = List.length termOs
                  in
                    if kO >= 2 then
                      let
                        val sumQ = List.foldl (fn ((x, _), acc) => acc + Array.sub (charges, x)) 0.0 termOs
                        val avgQ = sumQ / Real.fromInt kO
                      in
                        List.app (fn (x, _) => Array.update (charges, x, avgQ)) termOs
                      end
                    else ()
                  end
                else ();
                symCenter (c + 1)
              end
        in
          symCenter 0
        end
      val () =
        let
          fun loopB b =
            if b >= m then ()
            else
              let
                val bd = ChemMol.bond (mol, b)
                val i = #src bd
                val j = #dst bd
                val ti = Vector.sub (mTypes, i)
                val tj = Vector.sub (mTypes, j)
                val dQ = ChemFfMmffData.bci (ti, tj)
              in
                Array.update (charges, i, Array.sub (charges, i) + dQ);
                Array.update (charges, j, Array.sub (charges, j) - dQ);
                loopB (b + 1)
              end
        in
          loopB 0
        end
      val chargesVec = Array.vector charges
      val hopOf = buildHopLookup (mol, cutoffOpt)
    in
      fn (coords : Geom3d.point3 vector, g : real array) =>
        let
          val totalE = ref 0.0

          (* 1. Quartic bond stretch *)
          val rActualArr = Array.array (m, 0.0)
          val () =
            let
              fun loopB b =
                if b >= m then ()
                else
                  let
                    val bd = ChemMol.bond (mol, b)
                    val i = #src bd
                    val j = #dst bd
                    val (kb, r0) = Vector.sub (bondParamsVec, b)
                    val dv = Geom3d.diff3 (ptAt (coords, i), ptAt (coords, j))
                    val r = Geom3d.norm3 dv
                    val dr = r - r0
                    val e = 0.5 * mdynToKcal * kb * dr * dr *
                            (1.0 + cs * dr + (7.0 / 12.0) * cs * cs * dr * dr)
                  in
                    Array.update (rActualArr, b, r);
                    totalE := !totalE + e;
                    if r > 1.0e~12 then
                      let
                        val dEdr = mdynToKcal * kb * dr *
                                   (1.0 + 1.5 * cs * dr + (7.0 / 6.0) * cs * cs * dr * dr)
                        val gv = Geom3d.scale3 (dEdr / r, dv)
                      in
                        addGradVec (g, i, gv);
                        addGradVec (g, j, Geom3d.negVec3 gv)
                      end
                    else ();
                    loopB (b + 1)
                  end
            in
              loopB 0
            end

          (* 2. Cubic angle bend + linear handling + 3. Stretch-bend coupling *)
          val () =
            Vector.app (fn (i, j, k, bij, bjk, ka, th0Deg, isLin, kbaIJ, kbaJK) =>
              case angleCosAndGrad (ptAt (coords, i), ptAt (coords, j), ptAt (coords, k)) of
                NONE => ()
              | SOME (c, sinT, thRad, dCdI, dCdJ, dCdK) =>
                  if isLin then
                    let
                      val e = mdynToKcal * ka * (1.0 + c)
                      val dEdC = mdynToKcal * ka
                    in
                      totalE := !totalE + e;
                      addGradVec (g, i, Geom3d.scale3 (dEdC, dCdI));
                      addGradVec (g, j, Geom3d.scale3 (dEdC, dCdJ));
                      addGradVec (g, k, Geom3d.scale3 (dEdC, dCdK))
                    end
                  else
                    let
                      val dth = thRad - th0Deg * radPerDeg
                      val eAng = 0.5 * mdynToKcal * ka * dth * dth * (1.0 + cbRad * dth)
                      val dEAngdTh = mdynToKcal * ka * dth * (1.0 + 1.5 * cbRad * dth)

                      val (_, r0IJ) = Vector.sub (bondParamsVec, bij)
                      val (_, r0JK) = Vector.sub (bondParamsVec, bjk)
                      val rIJ = Array.sub (rActualArr, bij)
                      val rJK = Array.sub (rActualArr, bjk)
                      val drIJ = rIJ - r0IJ
                      val drJK = rJK - r0JK
                      val sbForce = kbaIJ * drIJ + kbaJK * drJK
                      val eSb = mdynToKcal * sbForce * dth
                      val dESbdTh = mdynToKcal * sbForce

                      val dEdTh = dEAngdTh + dESbdTh
                      val () = totalE := !totalE + eAng + eSb
                      val () =
                        if sinT > 1.0e~8 then
                          let val dEdC = ~(dEdTh / sinT)
                          in
                            addGradVec (g, i, Geom3d.scale3 (dEdC, dCdI));
                            addGradVec (g, j, Geom3d.scale3 (dEdC, dCdJ));
                            addGradVec (g, k, Geom3d.scale3 (dEdC, dCdK))
                          end
                        else ()
                      val () =
                        if rIJ > 1.0e~12 andalso Real.abs kbaIJ > 0.0 then
                          let
                            val dEdR = mdynToKcal * kbaIJ * dth
                            val dv = Geom3d.diff3 (ptAt (coords, i), ptAt (coords, j))
                            val gv = Geom3d.scale3 (dEdR / rIJ, dv)
                          in
                            addGradVec (g, i, gv);
                            addGradVec (g, j, Geom3d.negVec3 gv)
                          end
                        else ()
                      val () =
                        if rJK > 1.0e~12 andalso Real.abs kbaJK > 0.0 then
                          let
                            val dEdR = mdynToKcal * kbaJK * dth
                            val dv = Geom3d.diff3 (ptAt (coords, k), ptAt (coords, j))
                            val gv = Geom3d.scale3 (dEdR / rJK, dv)
                          in
                            addGradVec (g, k, gv);
                            addGradVec (g, j, Geom3d.negVec3 gv)
                          end
                        else ()
                    in
                      ()
                    end) angleTerms

      (* 4. Proper 3-term Fourier torsions *)
      val () =
        let
          fun loopB b =
            if b >= m then ()
            else
              let
                val bd = ChemMol.bond (mol, b)
                val j = #src bd
                val k = #dst bd
                val tJ = Vector.sub (mTypes, j)
                val tK = Vector.sub (mTypes, k)
                val bo = Vector.sub (boVec, b)
                val jNbrs = List.filter (fn (x, _) => x <> k) (ChemMol.neighbors (mol, j))
                val kNbrs = List.filter (fn (x, _) => x <> j) (ChemMol.neighbors (mol, k))
                val nTor = Real.fromInt (Int.max (1, List.length jNbrs * List.length kNbrs))
              in
                List.app (fn (i, _) =>
                  List.app (fn (l, _) =>
                    if i = l then ()
                    else
                      let
                        val tI = Vector.sub (mTypes, i)
                        val tL = Vector.sub (mTypes, l)
                        val (v1, v2, v3) = ChemFfMmffData.torsionParams (tI, tJ, tK, tL, bo, #aromatic bd)
                        val v1p = v1 / nTor
                        val v2p = v2 / nTor
                        val v3p = v3 / nTor
                      in
                        if Real.abs v1p + Real.abs v2p + Real.abs v3p <= 1.0e~10 then ()
                        else
                          case torsionCosAndGrad (ptAt (coords, i), ptAt (coords, j),
                                                  ptAt (coords, k), ptAt (coords, l)) of
                            NONE => ()
                          | SOME (c, dCdI, dCdJ, dCdK, dCdL) =>
                              let
                                val cos2 = 2.0 * c * c - 1.0
                                val cos3 = 4.0 * c * c * c - 3.0 * c
                                val e = 0.5 * (v1p * (1.0 + c) + v2p * (1.0 - cos2) + v3p * (1.0 + cos3))
                                val dEdC = 0.5 * (v1p - 4.0 * v2p * c + v3p * (12.0 * c * c - 3.0))
                              in
                                totalE := !totalE + e;
                                addGradVec (g, i, Geom3d.scale3 (dEdC, dCdI));
                                addGradVec (g, j, Geom3d.scale3 (dEdC, dCdJ));
                                addGradVec (g, k, Geom3d.scale3 (dEdC, dCdK));
                                addGradVec (g, l, Geom3d.scale3 (dEdC, dCdL))
                              end
                      end) kNbrs) jNbrs;
                loopB (b + 1)
              end
        in
          loopB 0
        end

      (* 5. Wilson out-of-plane wag *)
      val () =
        let
          fun loopJ j =
            if j >= n then ()
            else
              let
                val tJ = Vector.sub (mTypes, j)
                val kOop = ChemFfMmffData.oopParam tJ
              in
                if kOop > 0.0 then
                  case List.map #1 (ChemMol.neighbors (mol, j)) of
                    [i, k, l] =>
                      let
                        val kPer = kOop / 3.0
                        fun applyPerm (a1, a2, a3) =
                          case oopSinAndGrad (ptAt (coords, a1), ptAt (coords, j),
                                              ptAt (coords, a2), ptAt (coords, a3)) of
                            NONE => ()
                          | SOME (s, dSd1, dSdJ, dSd2, dSd3) =>
                              let
                                val chi = Math.asin s
                                val cosChi = Math.sqrt (Real.max (1.0e~12, 1.0 - s * s))
                                val e = 0.5 * mdynToKcal * kPer * chi * chi
                                val dEdS = mdynToKcal * kPer * chi / cosChi
                              in
                                totalE := !totalE + e;
                                addGradVec (g, a1, Geom3d.scale3 (dEdS, dSd1));
                                addGradVec (g, j, Geom3d.scale3 (dEdS, dSdJ));
                                addGradVec (g, a2, Geom3d.scale3 (dEdS, dSd2));
                                addGradVec (g, a3, Geom3d.scale3 (dEdS, dSd3))
                              end
                      in
                        applyPerm (i, k, l);
                        applyPerm (k, l, i);
                        applyPerm (l, i, k)
                      end
                  | _ => ()
                else ();
                loopJ (j + 1)
              end
        in
          loopJ 0
        end

      (* 6. Nonbonded buffered Coulomb + buffered 14-7 vdW *)
      val coulombConst = 332.0716
      val elecDelta = 0.05

      fun evalNonbonded (i : int, j : int, dv : Geom3d.vec3, r : real) =
        let
          val hd = hopOf (i, j)
        in
          if hd < 3 then ()
          else
            let
              val pI = Vector.sub (mProps, i)
              val pJ = Vector.sub (mProps, j)

              (* Electrostatics: 1-4 scaled by 0.75, >=1-5 by 1.0 *)
              val qi = Vector.sub (chargesVec, i)
              val qj = Vector.sub (chargesVec, j)
              val sElec = if hd = 3 then 0.75 else 1.0
              val rPlusD = r + elecDelta
              val eElec = sElec * coulombConst * qi * qj / rPlusD
              val dEElecDr = ~(sElec * coulombConst * qi * qj / (rPlusD * rPlusD))

              (* Buffered 14-7 vdW *)
              val aI = #vdwAlpha pI
              val aJ = #vdwAlpha pJ
              val rII = #vdwA pI * Math.pow (aI, 0.25)
              val rJJ = #vdwA pJ * Math.pow (aJ, 0.25)
              val gamma = (rII - rJJ) / (rII + rJJ)
              val isDaPair =
                (#da pI = ChemFfMmffData.DaDonor andalso #da pJ = ChemFfMmffData.DaAcceptor)
                orelse (#da pJ = ChemFfMmffData.DaDonor andalso #da pI = ChemFfMmffData.DaAcceptor)
              val rStar =
                if isDaPair then 0.5 * (rII + rJJ)
                else 0.5 * (rII + rJJ) * (1.0 + 0.2 * (1.0 - Math.exp (~12.0 * gamma * gamma)))
              val rStar6 = rStar * rStar * rStar * rStar * rStar * rStar
              val rStar7 = rStar6 * rStar
              val eps0 =
                (181.16 * #vdwG pI * #vdwG pJ * aI * aJ)
                / (Math.sqrt (aI / #vdwN pI) + Math.sqrt (aJ / #vdwN pJ))
                / rStar6
              val epsIJ = if isDaPair then 0.5 * eps0 else eps0

              val denom1 = r + 0.07 * rStar
              val t1 = 1.07 * rStar / denom1
              val t1Pow2 = t1 * t1
              val t1Pow7 = t1Pow2 * t1Pow2 * t1Pow2 * t1
              val r2 = r * r
              val r6 = r2 * r2 * r2
              val r7 = r6 * r
              val denom2 = r7 + 0.12 * rStar7
              val t2 = 1.12 * rStar7 / denom2

              val eVdw = epsIJ * t1Pow7 * (t2 - 2.0)
              val dt1Pow7Dr = ~(7.0 * t1Pow7 / denom1)
              val dt2Dr = ~(7.0 * r6 * t2 / denom2)
              val dEVdwDr = epsIJ * (dt1Pow7Dr * (t2 - 2.0) + t1Pow7 * dt2Dr)

              val dEdr = dEElecDr + dEVdwDr
            in
              totalE := !totalE + eElec + eVdw;
              if r > 1.0e~12 then
                let val gv = Geom3d.scale3 (dEdr / r, dv)
                in
                  addGradVec (g, i, gv);
                  addGradVec (g, j, Geom3d.negVec3 gv)
                end
              else ()
            end
        end

      val () =
        case cutoffOpt of
          NONE =>
            let
              fun lpI i =
                if i >= n then ()
                else
                  let
                    fun lpJ j =
                      if j >= n then ()
                      else
                        let
                          val dv = Geom3d.diff3 (ptAt (coords, i), ptAt (coords, j))
                          val r = Geom3d.norm3 dv
                        in
                          evalNonbonded (i, j, dv, r);
                          lpJ (j + 1)
                        end
                  in
                    lpJ (i + 1);
                    lpI (i + 1)
                  end
            in
              lpI 0
            end
        | SOME rCut =>
            let
              val cellSz = Real.max (1.0, rCut * 0.5)
              val pts = Vector.tabulate (n, fn i => (i, Vector.sub (coords, i)))
              val grid =
                (Geom3dSpatial.buildCellGrid cellSz pts)
                handle Domain =>
                  ChemError.fail (ChemError.Format, "FF-COORDS",
                    "coordinates out of supported spatial grid range")
              val pairs = Geom3dSpatial.queryPairsWithin (grid, rCut)
            in
              List.app (fn (i, j, r) =>
                let val dv = Geom3d.diff3 (ptAt (coords, i), ptAt (coords, j))
                in evalNonbonded (i, j, dv, r)
                end) pairs
            end
        in
          !totalE
        end
    end

  (* ---- Flat-Bottom Harmonic Restraints ---- *)

  fun evalRestraints (coords : Geom3d.point3 vector, restraints : restraint list, g : real array) : real =
    let
      val totalE = ref 0.0
      fun apply r =
        case r of
          DistRestraint {i, j, minDist, maxDist, k} =>
            let
              val dv = Geom3d.diff3 (ptAt (coords, i), ptAt (coords, j))
              val d = Geom3d.norm3 dv
            in
              if d < minDist then
                let
                  val diff = d - minDist
                in
                  totalE := !totalE + 0.5 * k * diff * diff;
                  if d > 1.0e~12 then
                    let val gv = Geom3d.scale3 (k * diff / d, dv)
                    in
                      addGradVec (g, i, gv);
                      addGradVec (g, j, Geom3d.negVec3 gv)
                    end
                  else ()
                end
              else if d > maxDist then
                let
                  val diff = d - maxDist
                in
                  totalE := !totalE + 0.5 * k * diff * diff;
                  if d > 1.0e~12 then
                    let val gv = Geom3d.scale3 (k * diff / d, dv)
                    in
                      addGradVec (g, i, gv);
                      addGradVec (g, j, Geom3d.negVec3 gv)
                    end
                  else ()
                end
              else ()
            end
        | AngleRestraint {i, j, kIdx, minDeg, maxDeg, k} =>
            (case angleCosAndGrad (ptAt (coords, i), ptAt (coords, j), ptAt (coords, kIdx)) of
               NONE => ()
             | SOME (_, sinT, thRad, dCdI, dCdJ, dCdK) =>
                 let
                   val thDeg = thRad * degPerRad
                   val diffDeg =
                     if thDeg < minDeg then thDeg - minDeg
                     else if thDeg > maxDeg then thDeg - maxDeg
                     else 0.0
                 in
                   if Real.abs diffDeg > 0.0 then
                     (totalE := !totalE + 0.5 * k * diffDeg * diffDeg;
                      if sinT > 1.0e~8 then
                        let val dEdC = ~(k * diffDeg * degPerRad / sinT)
                        in
                          addGradVec (g, i, Geom3d.scale3 (dEdC, dCdI));
                          addGradVec (g, j, Geom3d.scale3 (dEdC, dCdJ));
                          addGradVec (g, kIdx, Geom3d.scale3 (dEdC, dCdK))
                        end
                      else ())
                   else ()
                 end)
        | TorsionRestraint {i, j, kIdx, l, minDeg, maxDeg, k} =>
            let
              val pi = ptAt (coords, i)
              val pj = ptAt (coords, j)
              val pk = ptAt (coords, kIdx)
              val pl = ptAt (coords, l)
              val b1 = Geom3d.diff3 (pj, pi)
              val b2 = Geom3d.diff3 (pk, pj)
              val b3 = Geom3d.diff3 (pl, pk)
              val mVec = Geom3d.cross3 (b1, b2)
              val nVec = Geom3d.cross3 (b2, b3)
              val mNormSq = Geom3d.normSq3 mVec
              val nNormSq = Geom3d.normSq3 nVec
              val b2Norm = Geom3d.norm3 b2
            in
              if mNormSq > 1.0e~18 andalso nNormSq > 1.0e~18 andalso b2Norm > 1.0e~9 then
                let
                  val phiDeg = Geom3d.dihedral3 (pi, pj, pk, pl) * degPerRad
                  fun wrapDeg d =
                    let val r = Real.rem (d + 180.0, 360.0)
                        val r' = if r < 0.0 then r + 360.0 else r
                    in r' - 180.0
                    end
                  val lo = wrapDeg minDeg
                  val hi = wrapDeg maxDeg
                  val inRange =
                    if maxDeg - minDeg >= 360.0 then true
                    else if lo <= hi then phiDeg >= lo andalso phiDeg <= hi
                    else phiDeg >= lo orelse phiDeg <= hi
                in
                  if not inRange then
                    let
                      val dLo = wrapDeg (phiDeg - lo)
                      val dHi = wrapDeg (phiDeg - hi)
                      val diffDeg = if Real.abs dLo <= Real.abs dHi then dLo else dHi
                      val dEdPhi = k * diffDeg * degPerRad
                      val b2Sq = b2Norm * b2Norm
                      val dPhidI = Geom3d.scale3 (~(b2Norm / mNormSq), mVec)
                      val dPhidL = Geom3d.scale3 (b2Norm / nNormSq, nVec)
                      val c1 = Geom3d.dot3 (b1, b2) / b2Sq
                      val c2 = Geom3d.dot3 (b3, b2) / b2Sq
                      val dPhidJ = Geom3d.addVec3 (Geom3d.scale3 (~(1.0 + c1), dPhidI), Geom3d.scale3 (c2, dPhidL))
                      val dPhidK = Geom3d.subVec3 (Geom3d.scale3 (c1, dPhidI), Geom3d.scale3 (1.0 + c2, dPhidL))
                    in
                      totalE := !totalE + 0.5 * k * diffDeg * diffDeg;
                      addGradVec (g, i, Geom3d.scale3 (dEdPhi, dPhidI));
                      addGradVec (g, j, Geom3d.scale3 (dEdPhi, dPhidJ));
                      addGradVec (g, kIdx, Geom3d.scale3 (dEdPhi, dPhidK));
                      addGradVec (g, l, Geom3d.scale3 (dEdPhi, dPhidL))
                    end
                  else ()
                end
              else ()
            end
        | PositionRestraint {i, target, k} =>
            let
              val dv = Geom3d.diff3 (ptAt (coords, i), target)
            in
              totalE := !totalE + 0.5 * k * Geom3d.normSq3 dv;
              addGradVec (g, i, Geom3d.scale3 (k, dv))
            end
    in
      List.app apply restraints;
      !totalE
    end

  (* ---- Public Entry Points ---- *)

  fun validateCutoff (cutoffOpt : real option) : unit =
    case cutoffOpt of
      NONE => ()
    | SOME r =>
        if not (Real.isFinite r) orelse r < 0.0 then
          ChemError.fail (ChemError.Format, "FF-CUTOFF", "invalid nonbondedCutoff")
        else ()

  fun prepareForceField (kind : ff_kind, mol : ChemMol.t, cutoffOpt : real option)
      : Geom3d.point3 vector * real array -> real =
    case kind of
      UFF => prepareUff (mol, cutoffOpt)
    | MMFF94 => prepareMmff94 (mol, cutoffOpt)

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

  fun energyAndGrad {kind : ff_kind, nonbondedCutoff : real option, restraints : restraint list}
      (mol0 : ChemMol.t) (coords : Geom3d.point3 vector) : real * Geom3d.vec3 vector =
    let
      val mol = ensureSanitized mol0
      val n = ChemMol.atomCount mol
      val () = checkMolCoords (mol, coords)
      val () = validateCutoff nonbondedCutoff
      val () = validateRestraints (n, restraints)
    in
      if n = 0 then (0.0, Vector.fromList [])
      else
        let
          val evalBase = prepareForceField (kind, mol, nonbondedCutoff)
          val gArr = Array.array (3 * n, 0.0)
          val eBase = evalBase (coords, gArr)
          val eRestr = evalRestraints (coords, restraints, gArr)
          val gradVec = Vector.tabulate (n, fn i =>
            Geom3d.vec3 (Array.sub (gArr, 3 * i),
                         Array.sub (gArr, 3 * i + 1),
                         Array.sub (gArr, 3 * i + 2)))
        in
          (eBase + eRestr, gradVec)
        end
    end

  fun findConformer (mol : ChemMol.t, confId : int) : ChemMol.conformer =
    case List.find (fn c => #id c = confId) (ChemMol.conformers mol) of
      SOME c => c
    | NONE =>
        ChemError.fail (ChemError.Format, "FF-CONF",
          "conformer " ^ Int.toString confId ^ " not found")

  fun minimize {kind : ff_kind, maxIter : int, gradTol : real,
                nonbondedCutoff : real option, restraints : restraint list}
      (mol0 : ChemMol.t) (confId : int)
      : {mol : ChemMol.t, energy : real, converged : bool, iterations : int} =
    let
      val mol = ensureSanitized mol0
      val n = ChemMol.atomCount mol
      val conf = findConformer (mol, confId)
      val coords0 = #coords conf
      val () = checkMolCoords (mol, coords0)
      val () = validateCutoff nonbondedCutoff
      val () = validateRestraints (n, restraints)
      val () =
        if maxIter < 0 orelse not (Real.isFinite gradTol) orelse gradTol < 0.0 then
          ChemError.fail (ChemError.Format, "FF-MINOPTS", "invalid maxIter or gradTol")
        else ()
    in
      if n = 0 then
        {mol = mol, energy = 0.0, converged = true, iterations = 0}
      else
        let
          val x0 = RealVector.tabulate (3 * n, fn idx =>
            let val p = Vector.sub (coords0, idx div 3)
            in case idx mod 3 of 0 => #x p | 1 => #y p | _ => #z p
            end)
          fun vecToPts (v : RealVector.vector) : Geom3d.point3 vector =
            Vector.tabulate (n, fn i =>
              Geom3d.pt3 (RealVector.sub (v, 3 * i), RealVector.sub (v, 3 * i + 1), RealVector.sub (v, 3 * i + 2)))
          val evalBase = prepareForceField (kind, mol, nonbondedCutoff)
          val gScratch = Array.array (3 * n, 0.0)
          fun evalFresh (v : RealVector.vector) : real * RealVector.vector =
            let
              val () = Array.modify (fn _ => 0.0) gScratch
              val pts = vecToPts v
              val eBase = evalBase (pts, gScratch)
              val eRestr = evalRestraints (pts, restraints, gScratch)
            in
              (eBase + eRestr, RealVector.tabulate (3 * n, fn i => Array.sub (gScratch, i)))
            end
          val lastX : RealVector.vector option ref = ref NONE
          val lastEG : (real * RealVector.vector) ref = ref (0.0, x0)
          fun evalCached (v : RealVector.vector) : real * RealVector.vector =
            case !lastX of
              SOME prev =>
                if vecEqBits (v, prev) then !lastEG
                else
                  let val eg = evalFresh v
                  in lastX := SOME v; lastEG := eg; eg
                  end
            | NONE =>
                let val eg = evalFresh v
                in lastX := SOME v; lastEG := eg; eg
                end
          val resOpt =
            SOME (Optimize.lbfgs {
              objective = fn v => #1 (evalCached v),
              grad = fn v => #2 (evalCached v),
              initial = x0,
              historySize = Int.min (80, Int.max (30, 3 * n)),
              gradTol = gradTol,
              stepTol = 1.0e~12,
              maxIter = maxIter
            })
            handle MathError.Error _ => NONE
        in
          case resOpt of
            SOME res =>
              if Real.isFinite (#objective res) andalso RealVector.all Real.isFinite (#params res) then
                let
                  val finalPts = vecToPts (#params res)
                  val molOut = ChemMol.withConformer (mol, {id = confId, is3d = true, coords = finalPts})
                in
                  {mol = molOut, energy = #objective res, converged = #converged res, iterations = #iterations res}
                end
              else
                let val (e0, _) = evalFresh x0
                in {mol = mol, energy = e0, converged = false, iterations = #iterations res}
                end
          | NONE =>
              let val (e0, _) = evalFresh x0
              in {mol = mol, energy = e0, converged = false, iterations = 0}
              end
        end
    end

  fun boxMuller (rng : Random.gen) : real * real * Random.gen =
    let
      val (u1Raw, rng1) = Random.real rng
      val (u2, rng2) = Random.real rng1
      val u1 = Real.max (1.0e~12, u1Raw)
      val r = Math.sqrt (~2.0 * Math.ln u1)
      val th = 2.0 * Math.pi * u2
    in
      (r * Math.cos th, r * Math.sin th, rng2)
    end

  fun velocityVerlet {kind : ff_kind, dtFs : real, steps : int,
                      temperatureK : real, seed : Word64.word}
      (mol0 : ChemMol.t) (confId : int) : ChemMol.t =
    let
      val mol = ensureSanitized mol0
      val n = ChemMol.atomCount mol
      val conf = findConformer (mol, confId)
      val coords0 = #coords conf
      val () = checkMolCoords (mol, coords0)
      val () =
        if not (Real.isFinite dtFs) orelse dtFs <= 0.0
           orelse steps < 0 orelse not (Real.isFinite temperatureK)
        then
          ChemError.fail (ChemError.Format, "FF-MDOPTS", "invalid velocityVerlet parameters")
        else ()
    in
      if n = 0 orelse steps = 0 then mol
      else
        let
          val masses = Vector.tabulate (n, fn i =>
            let
              val at = ChemMol.atom (mol, i)
              val z = #atomicNum at
              val m =
                case #isotope at of
                  SOME mn =>
                    (case ChemElement.isotopeMass (z, mn) of SOME im => im | NONE => Real.fromInt mn)
                | NONE => ChemElement.atomicWeight z
            in
              if m > 0.1 then m else 1.008
            end)
          val vx = Array.array (n, 0.0)
          val vy = Array.array (n, 0.0)
          val vz = Array.array (n, 0.0)
          val () =
            if temperatureK > 0.0 then
              let
                val rngRef = ref (Random.fromSeed seed)
                fun initV i =
                  if i >= n then ()
                  else
                    let
                      val sigma = Math.sqrt (kBoltzmann * temperatureK * kcalPerMolA2ToFs2 / Vector.sub (masses, i))
                      val (n1, n2, r1) = boxMuller (!rngRef)
                      val (n3, _, r2) = boxMuller r1
                    in
                      rngRef := r2;
                      Array.update (vx, i, sigma * n1);
                      Array.update (vy, i, sigma * n2);
                      Array.update (vz, i, sigma * n3);
                      initV (i + 1)
                    end
                val () = initV 0
              in
                if n > 1 then
                  let
                    val (px, py, pz, mTot) =
                      let
                        fun sumP (i, sx, sy, sz, sm) =
                          if i >= n then (sx, sy, sz, sm)
                          else
                            let val mi = Vector.sub (masses, i)
                            in sumP (i + 1, sx + mi * Array.sub (vx, i),
                                            sy + mi * Array.sub (vy, i),
                                            sz + mi * Array.sub (vz, i),
                                            sm + mi)
                            end
                      in sumP (0, 0.0, 0.0, 0.0, 0.0)
                      end
                    val cmx = px / mTot
                    val cmy = py / mTot
                    val cmz = pz / mTot
                    fun subCm i =
                      if i >= n then ()
                      else
                        (Array.update (vx, i, Array.sub (vx, i) - cmx);
                         Array.update (vy, i, Array.sub (vy, i) - cmy);
                         Array.update (vz, i, Array.sub (vz, i) - cmz);
                         subCm (i + 1))
                  in
                    subCm 0
                  end
                else ()
              end
            else ()

          val pxArr = Array.tabulate (n, fn i => #x (Vector.sub (coords0, i)))
          val pyArr = Array.tabulate (n, fn i => #y (Vector.sub (coords0, i)))
          val pzArr = Array.tabulate (n, fn i => #z (Vector.sub (coords0, i)))
          val evalBase = prepareForceField (kind, mol, NONE)
          val gScratch = Array.array (3 * n, 0.0)

          fun evalAtCurrent () : Geom3d.vec3 vector =
            let
              val pts = Vector.tabulate (n, fn i =>
                let
                  val x = Array.sub (pxArr, i)
                  val y = Array.sub (pyArr, i)
                  val z = Array.sub (pzArr, i)
                in
                  if Real.isFinite x andalso Real.isFinite y andalso Real.isFinite z then
                    Geom3d.pt3 (x, y, z)
                  else
                    ChemError.fail (ChemError.Convergence, "FF-MD-BLOWUP",
                      "molecular dynamics coordinates diverged to non-finite values")
                end)
              val () = Array.modify (fn _ => 0.0) gScratch
              val e = evalBase (pts, gScratch)
              val () =
                if not (Real.isFinite e) then
                  ChemError.fail (ChemError.Convergence, "FF-MD-BLOWUP",
                    "molecular dynamics energy diverged to non-finite value")
                else ()
            in
              Vector.tabulate (n, fn i =>
                let
                  val gx = Array.sub (gScratch, 3 * i)
                  val gy = Array.sub (gScratch, 3 * i + 1)
                  val gz = Array.sub (gScratch, 3 * i + 2)
                in
                  if Real.isFinite gx andalso Real.isFinite gy andalso Real.isFinite gz then
                    Geom3d.vec3 (gx, gy, gz)
                  else
                    ChemError.fail (ChemError.Convergence, "FF-MD-BLOWUP",
                      "molecular dynamics forces diverged to non-finite values")
                end)
            end

          val halfDt = 0.5 * dtFs
          fun stepLoop (step : int, gCur : Geom3d.vec3 vector) =
            if step >= steps then ()
            else
              let
                fun halfKickAndDrift i =
                  if i >= n then ()
                  else
                    let
                      val gi = Vector.sub (gCur, i)
                      val invM = ~(kcalPerMolA2ToFs2 / Vector.sub (masses, i))
                      val vxHalf = Array.sub (vx, i) + halfDt * invM * #dx gi
                      val vyHalf = Array.sub (vy, i) + halfDt * invM * #dy gi
                      val vzHalf = Array.sub (vz, i) + halfDt * invM * #dz gi
                    in
                      Array.update (vx, i, vxHalf);
                      Array.update (vy, i, vyHalf);
                      Array.update (vz, i, vzHalf);
                      Array.update (pxArr, i, Array.sub (pxArr, i) + dtFs * vxHalf);
                      Array.update (pyArr, i, Array.sub (pyArr, i) + dtFs * vyHalf);
                      Array.update (pzArr, i, Array.sub (pzArr, i) + dtFs * vzHalf);
                      halfKickAndDrift (i + 1)
                    end
                val () = halfKickAndDrift 0
                val gNext = evalAtCurrent ()
                fun secondHalfKick i =
                  if i >= n then ()
                  else
                    let
                      val gi = Vector.sub (gNext, i)
                      val invM = ~(kcalPerMolA2ToFs2 / Vector.sub (masses, i))
                    in
                      Array.update (vx, i, Array.sub (vx, i) + halfDt * invM * #dx gi);
                      Array.update (vy, i, Array.sub (vy, i) + halfDt * invM * #dy gi);
                      Array.update (vz, i, Array.sub (vz, i) + halfDt * invM * #dz gi);
                      secondHalfKick (i + 1)
                    end
              in
                secondHalfKick 0;
                stepLoop (step + 1, gNext)
              end
          val () = stepLoop (0, evalAtCurrent ())
          val finalCoords = Vector.tabulate (n, fn i =>
            Geom3d.pt3 (Array.sub (pxArr, i), Array.sub (pyArr, i), Array.sub (pzArr, i)))
        in
          ChemMol.withConformer (mol, {id = confId, is3d = true, coords = finalCoords})
        end
    end
end
