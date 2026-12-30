(* Chemical perception, aromaticity, Blossom Kekulization, IUPAC 2013 CIP
   stereochemistry, and canonical atom ranking.

   Implements: CHEM_PERCEIVE *)
structure ChemPerceive :> CHEM_PERCEIVE =
struct
  type sanitize_options = {
    aromaticity : ChemMol.aromaticity_model,
    assignCip : bool,
    kekulizeCheck : bool,
    limits : ChemLimits.limits
  }

  val defaultOptions : sanitize_options = {
    aromaticity = ChemMol.AromaticityRdkit,
    assignCip = true,
    kekulizeCheck = true,
    limits = ChemLimits.defaults
  }

  (* ---- Ring perception ---- *)

  fun perceiveRings (lim : ChemLimits.limits) (mol : ChemMol.t) : ChemMol.ring_info =
    let
      val () = ChemLimits.validate lim
      val n = ChemMol.atomCount mol
      val m = ChemMol.bondCount mol
      val () =
        if n > #maxAtoms lim then
          ChemError.fail (ChemError.LimitExceeded, "LIM-ATOMS",
            "atom count " ^ Int.toString n ^ " exceeds maxAtoms " ^ Int.toString (#maxAtoms lim))
        else if m > #maxBonds lim then
          ChemError.fail (ChemError.LimitExceeded, "LIM-BONDS",
            "bond count " ^ Int.toString m ^ " exceeds maxBonds " ^ Int.toString (#maxBonds lim))
        else ()
    in
      if n = 0 orelse m = 0 then
        {
          sssr = [],
          relevantCycles = [],
          atomRingMembership = Vector.tabulate (n, fn _ => false),
          bondRingMembership = Vector.tabulate (m, fn _ => false)
        }
      else
        let
          (* Compute exact cyclomatic number (SSSR rank) = m - n + numComps in O(n + m)
             before running cycle-basis algorithms so acyclic molecules fast-path and
             dense graphs exceeding maxRings are rejected immediately. *)
          val vis = Array.array (n, false)
          val q = DynArray.new (16, 0)
          val numComps = ref 0
          fun bfs start =
            let
              val () = numComps := !numComps + 1
              val () = Array.update (vis, start, true)
              val () = DynArray.clear q
              val () = DynArray.push (q, start)
              fun step h =
                if h >= DynArray.length q then ()
                else
                  let val u = DynArray.sub (q, h)
                  in
                    List.app (fn (v, _) =>
                      if not (Array.sub (vis, v)) then
                        (Array.update (vis, v, true); DynArray.push (q, v))
                      else ()) (ChemMol.neighbors (mol, u));
                    step (h + 1)
                  end
            in
              step 0
            end
          fun countComps a =
            if a >= n then ()
            else (if not (Array.sub (vis, a)) then bfs a else (); countComps (a + 1))
          val () = countComps 0
          val cyclomatic = m - n + !numComps
          val maxR = #maxRings lim
          val maxSz = #maxRingSize lim
        in
          if cyclomatic <= 0 then
            {
              sssr = [],
              relevantCycles = [],
              atomRingMembership = Vector.tabulate (n, fn _ => false),
              bondRingMembership = Vector.tabulate (m, fn _ => false)
            }
          else if cyclomatic > maxR then
            ChemError.fail (ChemError.LimitExceeded, "LIM-RINGS",
              "cyclomatic ring count " ^ Int.toString cyclomatic
              ^ " exceeds maxRings " ^ Int.toString maxR)
          else
            let
              val csr = ChemMol.toGraphCsr mol
              val vw = GraphCsr.fullView csr
              val mcb = GraphStruct.minimumCycleBasis vw
              val rel = GraphStruct.relevantCycles vw
              val () =
                if List.length (#cycles mcb) > maxR orelse List.length (#cycles rel) > maxR then
                  ChemError.fail (ChemError.LimitExceeded, "LIM-RINGS",
                    "ring count exceeds maxRings " ^ Int.toString maxR)
                else ()
              fun convCycles (cs : GraphStruct.cycle list) =
                List.mapPartial (fn {nodes, edges} =>
                  if List.length nodes <= maxSz then SOME {atoms = nodes, bonds = edges}
                  else NONE) cs
              val sssr = convCycles (#cycles mcb)
              val relCycles = convCycles (#cycles rel)
              val aMem = Array.array (n, false)
              val bMem = Array.array (m, false)
              val () =
                List.app (fn {atoms, bonds} =>
                  (List.app (fn a => Array.update (aMem, a, true)) atoms;
                   List.app (fn b => Array.update (bMem, b, true)) bonds)) relCycles
            in
              {
                sssr = sssr,
                relevantCycles = relCycles,
                atomRingMembership = Array.vector aMem,
                bondRingMembership = Array.vector bMem
              }
            end
        end
    end

  (* ---- Valence & Kekule helpers ---- *)

  fun nonAromaticBondOrderValence (ord : ChemMol.bond_order) : int =
    case ord of
      ChemMol.Single => 1
    | ChemMol.Double => 2
    | ChemMol.Triple => 3
    | ChemMol.Quadruple => 4
    | ChemMol.Aromatic => 1
    | ChemMol.Dative => 1
    | ChemMol.Hydrogen => 0
    | ChemMol.BondAny => 1

  fun targetValencesForAtom (at : ChemMol.atom) : int list * bool =
    let
      val z = #atomicNum at
      val q = #formalCharge at
      val rad = #radicals at
      val defVals = ChemElement.defaultValences z
      fun adjust v =
        if z = 1 orelse z = 3 orelse z = 11 orelse z = 19 orelse z = 37 orelse z = 55 orelse z = 87 then
          Int.max (0, v - Int.abs q - rad)
        else if z = 4 orelse z = 12 orelse z = 20 orelse z = 38 orelse z = 56 orelse z = 88 then
          Int.max (0, v - Int.abs q - rad)
        else if z = 5 orelse z = 13 orelse z = 31 orelse z = 49 orelse z = 81 then
          Int.max (0, v - q - rad)
        else if z = 6 orelse z = 14 orelse z = 32 orelse z = 50 orelse z = 82 then
          Int.max (0, v - Int.abs q - rad)
        else if z = 7 orelse z = 15 orelse z = 33 orelse z = 51 orelse z = 83
                orelse z = 8 orelse z = 16 orelse z = 34 orelse z = 52 orelse z = 84
                orelse z = 9 orelse z = 17 orelse z = 35 orelse z = 53 orelse z = 85 then
          Int.max (0, v + q - rad)
        else
          Int.max (0, v - rad)
      val adj = List.map adjust defVals
      val isMainGroup =
        z = 1 orelse z = 2 orelse (z >= 5 andalso z <= 10)
        orelse (z >= 13 andalso z <= 18) orelse (z >= 31 andalso z <= 36)
        orelse (z >= 49 andalso z <= 54) orelse (z >= 81 andalso z <= 86)
    in
      (adj, isMainGroup)
    end

  fun allowedExplicitHypervalent (z : int, q : int, expVal : int) : bool =
    if z = 17 orelse z = 35 orelse z = 53 orelse z = 85 then
      (q = 0 andalso (expVal = 3 orelse expVal = 5 orelse expVal = 7))
      orelse (q = 1 andalso (expVal = 2 orelse expVal = 4 orelse expVal = 6))
      orelse (q = ~1 andalso (expVal = 2 orelse expVal = 4 orelse expVal = 6))
    else if z = 36 orelse z = 54 orelse z = 86 then
      q = 0 andalso (expVal = 2 orelse expVal = 4 orelse expVal = 6 orelse expVal = 8)
    else if (z = 13 orelse z = 14 orelse z = 15) andalso q < 0 then
      expVal <= 6
    else false

  fun computeImplicitHForAtom (at : ChemMol.atom, explicitValence : int) : int =
    if #atomicNum at = 0 then 0
    else
      let
        val (targets, isMain) = targetValencesForAtom at
        val z = #atomicNum at
        val q = #formalCharge at
      in
        case targets of
          [] => 0
        | _ =>
            let
              fun findMin [] = NONE
                | findMin (t :: rest) =
                    if explicitValence <= t then SOME (t - explicitValence)
                    else findMin rest
            in
              case findMin targets of
                SOME ih => ih
              | NONE =>
                  if allowedExplicitHypervalent (z, q, explicitValence) then 0
                  else if not isMain then 0
                  else
                    ChemError.fail (ChemError.Valence, "VAL-EXCEEDED",
                      "explicit valence " ^ Int.toString explicitValence
                      ^ " exceeds allowed valence for " ^ ChemElement.symbol z)
            end
      end

  fun tentativeSigmaAndH (mol : ChemMol.t, a : ChemMol.atom_id) : int * int =
    let
      val at = ChemMol.atom (mol, a)
      val nbrs = ChemMol.neighbors (mol, a)
      val hasArom = List.exists (fn (_, b) =>
        #order (ChemMol.bond (mol, b)) = ChemMol.Aromatic orelse #aromatic (ChemMol.bond (mol, b))) nbrs
      val hasNonAromMult = List.exists (fn (_, b) =>
        let val ord = #order (ChemMol.bond (mol, b))
        in ord = ChemMol.Double orelse ord = ChemMol.Triple orelse ord = ChemMol.Quadruple
        end) nbrs
      val expH = #explicitH at
      val expBondsVal =
        List.foldl (fn ((_, b), acc) => acc + nonAromaticBondOrderValence (#order (ChemMol.bond (mol, b))))
          0 nbrs
      val z = #atomicNum at
      val q = #formalCharge at
      val impH =
        if #implicitH at > 0 then #implicitH at
        else if hasArom then
          if (z = 6 orelse z = 14 orelse z = 32) andalso q = 0 then
            if not hasNonAromMult then
              Int.max (0, 4 - (expBondsVal + 1 + expH + #radicals at))
            else
              Int.max (0, 4 - (expBondsVal + expH + #radicals at))
          else if z = 5 andalso q = 0 then
            Int.max (0, 3 - (expBondsVal + expH + #radicals at))
          else 0
        else
          (computeImplicitHForAtom (at, expBondsVal + expH)
           handle ChemError.Error _ => 0)
      val deg = List.length nbrs
    in
      (deg + expH + impH, expH + impH)
    end

  fun needsKekuleDouble (mol : ChemMol.t, a : ChemMol.atom_id, useImplicitH : bool) : bool =
    let
      val at = ChemMol.atom (mol, a)
      val z = #atomicNum at
      val q = #formalCharge at
      val nbrs = ChemMol.neighbors (mol, a)
      val hasNonAromMultiple =
        List.exists (fn (_, b) =>
          let val ord = #order (ChemMol.bond (mol, b))
          in ord = ChemMol.Double orelse ord = ChemMol.Triple orelse ord = ChemMol.Quadruple
          end) nbrs
    in
      if hasNonAromMultiple then false
      else
        let
          val expH = #explicitH at
          val impH =
            if useImplicitH then #implicitH at
            else if #implicitH at > 0 then #implicitH at
            else
              let
                val (_, hSum) = tentativeSigmaAndH (mol, a)
                val expHNbrs = List.foldl (fn ((nbr, _), acc) =>
                  if #atomicNum (ChemMol.atom (mol, nbr)) = 1 then acc + 1 else acc) 0 nbrs
              in
                Int.max (0, hSum - expH - expHNbrs)
              end
          val hCnt = expH + impH +
            List.foldl (fn ((nbr, _), acc) =>
              if #atomicNum (ChemMol.atom (mol, nbr)) = 1 then acc + 1 else acc) 0 nbrs
          val heavyDeg =
            List.foldl (fn ((nbr, _), acc) =>
              if #atomicNum (ChemMol.atom (mol, nbr)) = 1 then acc else acc + 1) 0 nbrs
          val totalSigma = heavyDeg + hCnt
        in
          if z = 8 orelse z = 16 orelse z = 34 orelse z = 52 then
            q > 0
          else if z = 7 orelse z = 15 orelse z = 33 then
            (totalSigma - q) = 2
          else if z = 6 orelse z = 14 orelse z = 32 then
            q = 0
          else if z = 5 then
            q < 0
          else
            false
        end
    end

  (* Compute Kekule matching on bonds with order = Aromatic (or aromatic = true if none are Aromatic).
     Returns SOME matchedBondSet if valid, or NONE if no perfect matching exists. *)
  fun solveKekuleMatching (mol : ChemMol.t, useImplicitH : bool) : IntSet.set option =
    let
      val n = ChemMol.atomCount mol
      val m = ChemMol.bondCount mol
      val aromBondIds = DynArray.new (16, 0)
      fun collectBonds b =
        if b >= m then ()
        else
          let val bd = ChemMol.bond (mol, b)
          in
            if #order bd = ChemMol.Aromatic then DynArray.push (aromBondIds, b) else ();
            collectBonds (b + 1)
          end
      val () = collectBonds 0
      val numAromBonds = DynArray.length aromBondIds
    in
      if numAromBonds = 0 then SOME IntSet.empty
      else
        let
          val atomInArom = Array.array (n, false)
          val () = DynArray.app (fn b =>
            let val bd = ChemMol.bond (mol, b)
            in
              Array.update (atomInArom, #src bd, true);
              Array.update (atomInArom, #dst bd, true)
            end) aromBondIds
          val atomToDense = Array.array (n, ~1)
          val denseCount = ref 0
          fun markAtoms a =
            if a >= n then ()
            else
              (if Array.sub (atomInArom, a) andalso needsKekuleDouble (mol, a, useImplicitH) then
                 (Array.update (atomToDense, a, !denseCount);
                  denseCount := !denseCount + 1)
               else ();
               markAtoms (a + 1))
          val () = markAtoms 0
          val k = !denseCount
        in
          if k = 0 then SOME IntSet.empty
          else if k mod 2 <> 0 then NONE
          else
            let
              val edges = DynArray.new (numAromBonds, (0, 0))
              val edgeOrigBond = DynArray.new (numAromBonds, 0)
              val () = DynArray.app (fn b =>
                let
                  val bd = ChemMol.bond (mol, b)
                  val du = Array.sub (atomToDense, #src bd)
                  val dv = Array.sub (atomToDense, #dst bd)
                in
                  if du >= 0 andalso dv >= 0 then
                    (DynArray.push (edges, (du, dv));
                     DynArray.push (edgeOrigBond, b))
                  else ()
                end) aromBondIds
              val csr = GraphCsr.fromEdgesUnweighted {
                direction = GraphCsr.Undirected,
                nodeCount = k,
                edges = DynArray.toList edges
              }
              val res = GraphMatch.blossomCardinality (GraphCsr.fullView csr)
            in
              if (#size res) * 2 = k then
                let
                  val matchedSet =
                    List.foldl (fn (eIdx, s) =>
                      IntSet.add (s, DynArray.sub (edgeOrigBond, eIdx)))
                      IntSet.empty (#edges res)
                in
                  SOME matchedSet
                end
              else NONE
            end
        end
    end

  fun kekulize {clearAromaticFlags : bool} (mol : ChemMol.t) : ChemMol.t =
    case solveKekuleMatching (mol, true) of
      NONE =>
        ChemError.fail (ChemError.Aromaticity, "KEKULE-FAIL",
          "no valid Kekule matching exists for aromatic system")
    | SOME matchedBonds =>
        let
          val bld = ChemMol.Builder.fromMol mol
          val n = ChemMol.atomCount mol
          val m = ChemMol.bondCount mol
          fun updAtoms a =
            if a >= n then ()
            else
              let
                val at = ChemMol.atom (mol, a)
                val at' =
                  if clearAromaticFlags andalso #aromatic at then
                    {
                      atomicNum = #atomicNum at,
                      formalCharge = #formalCharge at,
                      isotope = #isotope at,
                      explicitH = #explicitH at,
                      implicitH = #implicitH at,
                      radicals = #radicals at,
                      aromatic = false,
                      hybridization = #hybridization at,
                      stereo = #stereo at,
                      cip = #cip at,
                      atomMap = #atomMap at,
                      props = #props at
                    }
                  else at
              in
                ChemMol.Builder.setAtom (bld, a, at');
                updAtoms (a + 1)
              end
          fun updBonds b =
            if b >= m then ()
            else
              let
                val bd = ChemMol.bond (mol, b)
                val isArom = #order bd = ChemMol.Aromatic
                val ord' =
                  if not isArom then #order bd
                  else if IntSet.member (matchedBonds, b) then ChemMol.Double
                  else ChemMol.Single
                val arom' = if clearAromaticFlags then false else #aromatic bd
                val conj' = #conjugated bd orelse isArom orelse #aromatic bd
              in
                ChemMol.Builder.setBond (bld, b, {
                  src = #src bd,
                  dst = #dst bd,
                  order = ord',
                  aromatic = arom',
                  conjugated = conj',
                  stereo = #stereo bd,
                  cip = #cip bd,
                  dir = #dir bd,
                  stereoAtoms = #stereoAtoms bd
                });
                updBonds (b + 1)
              end
        in
          updAtoms 0;
          updBonds 0;
          ChemMol.Builder.freeze bld
        end

  (* ---- Aromaticity perception (RDKit / OpenSMILES / MDL) ---- *)

  fun isHueckelCount (pi : int) : bool =
    pi >= 2 andalso Rational.isInt (Rational.make (IntInf.fromInt (pi - 2), IntInf.fromInt 4))

  fun isMoreElectronegative (zSrc : int, zExo : int) : bool =
    case (ChemElement.electronegativity zSrc, ChemElement.electronegativity zExo) of
      (SOME e1, SOME e2) => e2 > e1 + 0.1
    | _ => zExo = 7 orelse zExo = 8 orelse zExo = 16 orelse zExo = 34

  fun atomPiContribution (model : ChemMol.aromaticity_model, mol : ChemMol.t,
                          ringAtomMask : bool vector, cycleAtomSet : IntSet.set,
                          a : ChemMol.atom_id) : int option =
    let
      val at = ChemMol.atom (mol, a)
      val z = #atomicNum at
      val q = #formalCharge at
      val rad = #radicals at
      val nbrs = ChemMol.neighbors (mol, a)
      val hasTripleOrQuad =
        List.exists (fn (_, b) =>
          let val ord = #order (ChemMol.bond (mol, b))
          in ord = ChemMol.Triple orelse ord = ChemMol.Quadruple
          end) nbrs
    in
      if hasTripleOrQuad orelse rad > 1 then NONE
      else
        let
          val (sigmaDeg, hSum) = tentativeSigmaAndH (mol, a)
          val isArylCarbonRad = (rad = 1 andalso z = 6 andalso q = 0 andalso sigmaDeg = 2)
        in
          if rad > 0 andalso not isArylCarbonRad then NONE
          else
            let
              val hasInRingDouble =
                List.exists (fn (nbr, b) =>
                  IntSet.member (cycleAtomSet, nbr) andalso
                  #order (ChemMol.bond (mol, b)) = ChemMol.Double) nbrs
              val hasInRingDoubleOrArom =
                hasInRingDouble orelse
                List.exists (fn (nbr, b) =>
                  IntSet.member (cycleAtomSet, nbr) andalso
                  #order (ChemMol.bond (mol, b)) = ChemMol.Aromatic) nbrs
              val exoDoubleTargets =
                List.mapPartial (fn (nbr, b) =>
                  if not (IntSet.member (cycleAtomSet, nbr))
                     andalso #order (ChemMol.bond (mol, b)) = ChemMol.Double
                  then SOME (nbr, #atomicNum (ChemMol.atom (mol, nbr)))
                  else NONE) nbrs
              val hasExoDouble = not (List.null exoDoubleTargets)
              val exoAllMoreEN =
                hasExoDouble andalso List.all (fn (nbr, zExo) =>
                  not (Vector.sub (ringAtomMask, nbr)) andalso isMoreElectronegative (z, zExo))
                  exoDoubleTargets
            in
              case model of
                ChemMol.AromaticityMdl =>
                  if hasExoDouble orelse rad > 0 then NONE
                  else if z = 6 andalso q = 0 andalso sigmaDeg = 3 then SOME 1
                  else if z = 7 andalso q = 0 andalso sigmaDeg = 2 andalso hasInRingDoubleOrArom then SOME 1
                  else NONE
              | ChemMol.AromaticityOpenSmiles =>
                  let
                    val allowedEl =
                      z = 5 orelse z = 6 orelse z = 7 orelse z = 8
                      orelse z = 15 orelse z = 16 orelse z = 33 orelse z = 34
                  in
                    if not allowedEl then NONE
                    else if hasExoDouble andalso not exoAllMoreEN then NONE
                    else if hasExoDouble andalso exoAllMoreEN then SOME 0
                    else if isArylCarbonRad then SOME 1
                    else if z = 6 then
                      if q = 0 andalso sigmaDeg = 3 then SOME 1
                      else if q = 1 andalso sigmaDeg <= 3 then SOME 0
                      else if q = ~1 andalso sigmaDeg <= 3 then SOME 2
                      else NONE
                    else if z = 7 orelse z = 15 orelse z = 33 then
                      if q = 0 andalso sigmaDeg = 3 then
                        if hasInRingDouble andalso hSum = 0 then NONE else SOME 2
                      else if q = 0 andalso sigmaDeg = 2 andalso hasInRingDoubleOrArom then SOME 1
                      else if q = 1 andalso sigmaDeg = 3 then SOME 1
                      else if q = ~1 andalso sigmaDeg = 2 then SOME 2
                      else NONE
                    else if z = 8 orelse z = 16 orelse z = 34 then
                      if q = 0 andalso sigmaDeg = 2 then SOME 2
                      else if q = 1 andalso sigmaDeg = 2 andalso hasInRingDoubleOrArom then SOME 1
                      else NONE
                    else if z = 5 then
                      if q = 0 andalso sigmaDeg = 3 then SOME 0
                      else if q = ~1 andalso sigmaDeg = 3 then SOME 1
                      else NONE
                    else NONE
                  end
              | ChemMol.AromaticityRdkit =>
                  let
                    val allowedEl =
                      z = 5 orelse z = 6 orelse z = 7 orelse z = 8
                      orelse z = 14 orelse z = 15 orelse z = 16
                      orelse z = 32 orelse z = 33 orelse z = 34 orelse z = 52
                  in
                    if not allowedEl then NONE
                    else if hasExoDouble andalso not exoAllMoreEN then NONE
                    else if hasExoDouble andalso exoAllMoreEN then
                      if (z = 6 orelse z = 7 orelse z = 15 orelse z = 16) andalso sigmaDeg <= 3 then SOME 0
                      else NONE
                    else if isArylCarbonRad then SOME 1
                    else if z = 6 orelse z = 14 orelse z = 32 then
                      if q = 0 andalso sigmaDeg = 3 then SOME 1
                      else if q = 1 andalso sigmaDeg <= 3 then SOME 0
                      else if q = ~1 andalso sigmaDeg <= 3 then SOME 2
                      else NONE
                    else if z = 7 orelse z = 15 orelse z = 33 then
                      if q = 0 andalso sigmaDeg = 3 then
                        if hasInRingDouble andalso hSum = 0 then NONE else SOME 2
                      else if q = 0 andalso sigmaDeg = 2 andalso hasInRingDoubleOrArom then SOME 1
                      else if q = 1 andalso sigmaDeg = 3 then SOME 1
                      else if q = ~1 andalso sigmaDeg = 2 then SOME 2
                      else NONE
                    else if z = 8 orelse z = 16 orelse z = 34 orelse z = 52 then
                      if q = 0 andalso sigmaDeg = 2 then SOME 2
                      else if q = 1 andalso sigmaDeg = 2 andalso hasInRingDoubleOrArom then SOME 1
                      else NONE
                    else if z = 5 then
                      if q = 0 andalso sigmaDeg = 3 then SOME 0
                      else if q = ~1 andalso sigmaDeg = 3 then SOME 1
                      else NONE
                    else NONE
                  end
            end
        end
    end

  fun checkCycleAromatic (model : ChemMol.aromaticity_model, mol : ChemMol.t,
                          ringAtomMask : bool vector, atomList : ChemMol.atom_id list) : bool =
    let
      val len = List.length atomList
    in
      if model = ChemMol.AromaticityMdl andalso len <> 6 then false
      else
        let
          val aSet = List.foldl (fn (a, s) => IntSet.add (s, a)) IntSet.empty atomList
          fun sumPi ([], acc) = SOME acc
            | sumPi (a :: rest, acc) =
                case atomPiContribution (model, mol, ringAtomMask, aSet, a) of
                  NONE => NONE
                | SOME p => sumPi (rest, acc + p)
        in
          case sumPi (atomList, 0) of
            NONE => false
          | SOME totalPi => isHueckelCount totalPi
        end
    end

  fun xorEdgeSets (mol : ChemMol.t, edgeLists : ChemMol.bond_id list list)
      : (ChemMol.atom_id list * ChemMol.bond_id list) option =
    let
      val toggle =
        List.foldl (fn (es, s) =>
          List.foldl (fn (e, acc) =>
            if IntSet.member (acc, e) then IntSet.remove (acc, e)
            else IntSet.add (acc, e)) s es) IntSet.empty edgeLists
      val eList = IntSet.toList toggle
    in
      if List.length eList < 3 then NONE
      else
        let
          val degMap =
            List.foldl (fn (b, mp) =>
              let
                val bd = ChemMol.bond (mol, b)
                val u = #src bd
                val v = #dst bd
                val du = case IntMap.find (mp, u) of SOME d => d + 1 | NONE => 1
                val mp1 = IntMap.insert (mp, u, du)
                val dv = case IntMap.find (mp1, v) of SOME d => d + 1 | NONE => 1
              in
                IntMap.insert (mp1, v, dv)
              end) IntMap.empty eList
          val allDeg2 = IntMap.all (fn d => d = 2) degMap
        in
          if not allDeg2 then NONE
          else
            let
              val numV = IntMap.size degMap
            in
              if numV <> List.length eList then NONE
              else
                let
                  val adjMap =
                    List.foldl (fn (b, mp) =>
                      let
                        val bd = ChemMol.bond (mol, b)
                        val u = #src bd
                        val v = #dst bd
                        val lu = case IntMap.find (mp, u) of SOME xs => v :: xs | NONE => [v]
                        val mp1 = IntMap.insert (mp, u, lu)
                        val lv = case IntMap.find (mp1, v) of SOME xs => u :: xs | NONE => [u]
                      in
                        IntMap.insert (mp1, v, lv)
                      end) IntMap.empty eList
                  val start = #1 (valOf (IntMap.firsti degMap))
                  fun walk (cur, prev, visited, count) =
                    if count = numV then cur = start
                    else
                      let
                        val nbrs = case IntMap.find (adjMap, cur) of SOME xs => xs | NONE => []
                        val nextOpt = List.find (fn x => x <> prev) nbrs
                      in
                        case nextOpt of
                          NONE => false
                        | SOME nxt =>
                            if nxt = start then count + 1 = numV
                            else if IntSet.member (visited, nxt) then false
                            else walk (nxt, cur, IntSet.add (visited, nxt), count + 1)
                      end
                in
                  if walk (start, ~1, IntSet.singleton start, 0) then
                    SOME (IntMap.keys degMap, eList)
                  else NONE
                end
            end
        end
    end

  fun setAromaticity (model : ChemMol.aromaticity_model) (mol : ChemMol.t) : ChemMol.t =
    let
      val ri =
        case ChemMol.ringInfo mol of
          SOME r => r
        | NONE => perceiveRings ChemLimits.defaults mol
      val relCycles = #relevantCycles ri
      val n = ChemMol.atomCount mol
      val m = ChemMol.bondCount mol
      val aromAtom = Array.array (n, false)
      val aromBond = Array.array (m, false)

      fun markRing (atoms, bonds) =
        (List.app (fn a => Array.update (aromAtom, a, true)) atoms;
         List.app (fn b => Array.update (aromBond, b, true)) bonds)

      val cycVec = Vector.fromList relCycles
      val numCyc = Vector.length cycVec
      val ringAtomMask = #atomRingMembership ri
      val () =
        Vector.app (fn {atoms, bonds} =>
          if checkCycleAromatic (model, mol, ringAtomMask, atoms) then markRing (atoms, bonds) else ()) cycVec

      val ringsForBond = Array.array (m, [] : int list)
      val () =
        Vector.appi (fn (riIdx, {bonds, ...}) =>
          List.app (fn b =>
            Array.update (ringsForBond, b, riIdx :: Array.sub (ringsForBond, b))) bonds) cycVec

      (* Fused ring perimeter checks for RDKit and OpenSMILES models (e.g. azulene, porphyrin). *)
      val () =
        if model = ChemMol.AromaticityMdl orelse numCyc < 2 then ()
        else
          let
            val rAdjSet = Array.array (numCyc, IntSet.empty)
            fun buildBondAdj b =
              if b >= m then ()
              else
                let
                  val rs = Array.sub (ringsForBond, b)
                  fun linkPairs [] = ()
                    | linkPairs (i :: rest) =
                        (List.app (fn j =>
                           (Array.update (rAdjSet, i, IntSet.add (Array.sub (rAdjSet, i), j));
                            Array.update (rAdjSet, j, IntSet.add (Array.sub (rAdjSet, j), i)))) rest;
                         linkPairs rest)
                in
                  linkPairs rs;
                  buildBondAdj (b + 1)
                end
            val () = buildBondAdj 0
            val rAdj = Array.tabulate (numCyc, fn i => IntSet.toList (Array.sub (rAdjSet, i)))

            val compSeen = Array.array (numCyc, false)
            fun getComp start =
              let
                val q = DynArray.new (8, 0)
                val () = Array.update (compSeen, start, true)
                val () = DynArray.push (q, start)
                fun bfs h =
                  if h >= DynArray.length q then ()
                  else
                    let val u = DynArray.sub (q, h)
                    in
                      List.app (fn v =>
                        if not (Array.sub (compSeen, v)) then
                          (Array.update (compSeen, v, true); DynArray.push (q, v))
                        else ()) (Array.sub (rAdj, u));
                      bfs (h + 1)
                    end
              in
                bfs 0;
                DynArray.toList q
              end

            fun processComp comp =
              let
                val k = List.length comp
              in
                if k < 2 then ()
                else if k <= 8 then
                  let
                    val compArr = Vector.fromList comp
                    fun enumSubsets (idx, chosen) =
                      if idx >= k then
                        if List.length chosen >= 2 then
                          let
                            val edgeLists = List.map (fn ci => #bonds (Vector.sub (cycVec, ci))) chosen
                          in
                            case xorEdgeSets (mol, edgeLists) of
                              NONE => ()
                            | SOME (atoms, bonds) =>
                                if List.length atoms <= 24 andalso checkCycleAromatic (model, mol, ringAtomMask, atoms) then
                                  markRing (atoms, bonds)
                                else ()
                          end
                        else ()
                      else
                        (enumSubsets (idx + 1, Vector.sub (compArr, idx) :: chosen);
                         enumSubsets (idx + 1, chosen))
                  in
                    enumSubsets (0, [])
                  end
                else
                  (* Pairwise and triple fused envelopes for very large fused systems. *)
                  List.app (fn ci =>
                    List.app (fn cj =>
                      if ci < cj then
                        case xorEdgeSets (mol, [#bonds (Vector.sub (cycVec, ci)),
                                                #bonds (Vector.sub (cycVec, cj))]) of
                          NONE => ()
                        | SOME (atoms, bonds) =>
                            if List.length atoms <= 24 andalso checkCycleAromatic (model, mol, ringAtomMask, atoms) then
                              markRing (atoms, bonds)
                            else ()
                      else ()) (Array.sub (rAdj, ci))) comp
              end

            fun walkComps i =
              if i >= numCyc then ()
              else
                (if not (Array.sub (compSeen, i)) then processComp (getComp i) else ();
                 walkComps (i + 1))
          in
            walkComps 0
          end

      (* Also mark fused interior chords (e.g. azulene central bond) shared between two
         non-4-membered rings whose atoms are all aromatic. *)
      val () =
        if model = ChemMol.AromaticityMdl then ()
        else
          let
            fun checkChord b =
              if b >= m then ()
              else
                (if not (Array.sub (aromBond, b)) then
                   let
                     val bd = ChemMol.bond (mol, b)
                   in
                     if Array.sub (aromAtom, #src bd) andalso Array.sub (aromAtom, #dst bd) then
                       let
                         val incRings = Array.sub (ringsForBond, b)
                         val eligibleChord =
                           List.length incRings >= 2 andalso
                           List.all (fn rIdx =>
                             let val rAtoms = #atoms (Vector.sub (cycVec, rIdx))
                             in List.length rAtoms >= 5
                                andalso List.all (fn a => Array.sub (aromAtom, a)) rAtoms
                             end) incRings
                       in
                         if eligibleChord then Array.update (aromBond, b, true) else ()
                       end
                     else ()
                   end
                 else ();
                 checkChord (b + 1))
          in
            checkChord 0
          end

      val bld = ChemMol.Builder.fromMol mol
      val () = ChemMol.Builder.setRingInfo (bld, SOME ri)
      fun updA a =
        if a >= n then ()
        else
          let
            val at = ChemMol.atom (mol, a)
            val isAr = Array.sub (aromAtom, a)
            val z = #atomicNum at
            val nbrs = ChemMol.neighbors (mol, a)
            val hadArom = List.exists (fn (_, b) =>
              #order (ChemMol.bond (mol, b)) = ChemMol.Aromatic) nbrs
            val impH' =
              if isAr andalso not hadArom andalso #implicitH at = 0
                 andalso (z = 7 orelse z = 15 orelse z = 33)
              then
                let
                  val (_, hSum) = tentativeSigmaAndH (mol, a)
                  val expHNbrs = List.foldl (fn ((nbr, _), acc) =>
                    if #atomicNum (ChemMol.atom (mol, nbr)) = 1 then acc + 1 else acc) 0 nbrs
                in
                  Int.max (0, hSum - #explicitH at - expHNbrs)
                end
              else #implicitH at
          in
            ChemMol.Builder.setAtom (bld, a, {
              atomicNum = #atomicNum at,
              formalCharge = #formalCharge at,
              isotope = #isotope at,
              explicitH = #explicitH at,
              implicitH = impH',
              radicals = #radicals at,
              aromatic = isAr,
              hybridization = #hybridization at,
              stereo = #stereo at,
              cip = #cip at,
              atomMap = #atomMap at,
              props = #props at
            });
            updA (a + 1)
          end
      fun updB b =
        if b >= m then ()
        else
          let
            val bd = ChemMol.bond (mol, b)
            val isAr = Array.sub (aromBond, b)
            val ord' = if isAr then ChemMol.Aromatic else #order bd
          in
            ChemMol.Builder.setBond (bld, b, {
              src = #src bd,
              dst = #dst bd,
              order = ord',
              aromatic = isAr,
              conjugated = #conjugated bd orelse isAr,
              stereo = #stereo bd,
              cip = #cip bd,
              dir = #dir bd,
              stereoAtoms = #stereoAtoms bd
            });
            updB (b + 1)
          end
    in
      updA 0;
      updB 0;
      ChemMol.Builder.freeze bld
    end

  (* ---- IUPAC 2013 CIP Stereochemistry ---- *)

  datatype cip_dnode =
      DAtom of {
        atom : int,           (* >= 0 for real atom, ~1 for implicit H / lone pair, ~2 for phantom 0 *)
        zNum : IntInf.int,    (* fractional Z numerator (normal atom: Z, den = 1) *)
        zDen : IntInf.int,
        mass : real,
        isDup : bool,
        dupDist : int,
        dist : int,
        inBond : int,         (* incoming bond_id if >= 0 *)
        parentAtom : int,
        ancestors : int IntMap.map
      }

  fun cmpFracZ ((n1, d1), (n2, d2)) : order =
    IntInf.compare (IntInf.* (n1, d2), IntInf.* (n2, d1))

  fun makeRealDNode (mol : ChemMol.t, a : int, dist : int, inBond : int,
                     parentAtom : int, ancestors : int IntMap.map) : cip_dnode =
    if a < 0 then
      DAtom {
        atom = ~1,
        zNum = IntInf.fromInt 1,
        zDen = IntInf.fromInt 1,
        mass = ChemElement.atomicWeight 1,
        isDup = false,
        dupDist = dist,
        dist = dist,
        inBond = ~1,
        parentAtom = parentAtom,
        ancestors = ancestors
      }
    else
      let
        val at = ChemMol.atom (mol, a)
        val z = #atomicNum at
        val m =
          case #isotope at of
            NONE => ChemElement.atomicWeight z
          | SOME mn =>
              (case ChemElement.isotopeMass (z, mn) of
                 SOME im => im
               | NONE => Real.fromInt mn)
      in
        DAtom {
          atom = a,
          zNum = IntInf.fromInt z,
          zDen = IntInf.fromInt 1,
          mass = m,
          isDup = false,
          dupDist = dist,
          dist = dist,
          inBond = inBond,
          parentAtom = parentAtom,
          ancestors = IntMap.insert (ancestors, a, dist)
        }
      end

  fun atomCipMass (mol : ChemMol.t, a : int) : real =
    let
      val at = ChemMol.atom (mol, a)
      val z = #atomicNum at
    in
      case #isotope at of
        NONE => ChemElement.atomicWeight z
      | SOME mn =>
          (case ChemElement.isotopeMass (z, mn) of
             SOME im => im
           | NONE => Real.fromInt mn)
    end

  fun makeDupDNodeWithMass (a : int, dupDist : int, dist : int,
                            zNum : IntInf.int, zDen : IntInf.int, mass : real) : cip_dnode =
    DAtom {
      atom = a,
      zNum = zNum,
      zDen = zDen,
      mass = mass,
      isDup = true,
      dupDist = dupDist,
      dist = dist,
      inBond = ~1,
      parentAtom = ~1,
      ancestors = IntMap.empty
    }

  fun makeDupDNode (mol : ChemMol.t, a : int, dupDist : int, dist : int,
                    zNum : IntInf.int, zDen : IntInf.int) : cip_dnode =
    makeDupDNodeWithMass (a, dupDist, dist, zNum, zDen, atomCipMass (mol, a))

  fun makePhantom0 (dist : int) : cip_dnode =
    DAtom {
      atom = ~2,
      zNum = IntInf.fromInt 0,
      zDen = IntInf.fromInt 1,
      mass = 0.0,
      isDup = true,
      dupDist = dist,
      dist = dist,
      inBond = ~1,
      parentAtom = ~1,
      ancestors = IntMap.empty
    }

  fun makeLonePair (dist : int) : cip_dnode =
    DAtom {
      atom = ~2,
      zNum = IntInf.fromInt 0,
      zDen = IntInf.fromInt 1,
      mass = 0.0,
      isDup = false,
      dupDist = dist,
      dist = dist,
      inBond = ~1,
      parentAtom = ~1,
      ancestors = IntMap.empty
    }

  fun dnodeChildren (mol : ChemMol.t, nd : cip_dnode) : cip_dnode list =
    case nd of
      DAtom {atom, isDup, dist, inBond, parentAtom, ancestors, ...} =>
        if atom = ~1 orelse atom = ~2 then []
        else if isDup then
          [makePhantom0 (dist + 1), makePhantom0 (dist + 1), makePhantom0 (dist + 1)]
        else if atom < 0 then []
        else
          let
            val at = ChemMol.atom (mol, atom)
            val nbrs = ChemMol.neighbors (mol, atom)
            val acc = ref []

            (* Incoming multiple-bond back-duplicate(s) to parentAtom *)
            val () =
              if inBond >= 0 andalso parentAtom >= 0 then
                let
                  val bd = ChemMol.bond (mol, inBond)
                  val pDist = case IntMap.find (ancestors, parentAtom) of SOME d => d | NONE => dist - 1
                  val pZ = IntInf.fromInt (#atomicNum (ChemMol.atom (mol, parentAtom)))
                  fun addDups k =
                    if k <= 0 then ()
                    else
                      (acc := makeDupDNode (mol, parentAtom, pDist, dist + 1, pZ, IntInf.fromInt 1) :: !acc;
                       addDups (k - 1))
                in
                  case #order bd of
                    ChemMol.Double => addDups 1
                  | ChemMol.Triple => addDups 2
                  | ChemMol.Quadruple => addDups 3
                  | _ => ()
                end
              else ()

            (* Aromatic averaged duplicate if atom participates in aromatic pi system *)
            val aromNbrs =
              List.filter (fn (nbr, b) =>
                #order (ChemMol.bond (mol, b)) = ChemMol.Aromatic
                andalso needsKekuleDouble (mol, nbr, true)) nbrs
            val () =
              if #aromatic at andalso needsKekuleDouble (mol, atom, true) andalso not (List.null aromNbrs) then
                let
                  val zSum = List.foldl (fn ((nbr, _), s) =>
                    IntInf.+ (s, IntInf.fromInt (#atomicNum (ChemMol.atom (mol, nbr)))))
                    (IntInf.fromInt 0) aromNbrs
                  val mSum = List.foldl (fn ((nbr, _), s) => s + atomCipMass (mol, nbr)) 0.0 aromNbrs
                  val nCnt = List.length aromNbrs
                  val cnt = IntInf.fromInt nCnt
                  val avgMass = mSum / Real.fromInt nCnt
                in
                  acc := makeDupDNodeWithMass (~3, dist + 1, dist + 1, zSum, cnt, avgMass) :: !acc
                end
              else ()

            (* Outgoing real bonds (excluding parent via inBond) *)
            val () =
              List.app (fn (nbr, b) =>
                if b = inBond then ()
                else
                  let
                    val bd = ChemMol.bond (mol, b)
                    val mult =
                      case #order bd of
                        ChemMol.Double => 1
                      | ChemMol.Triple => 2
                      | ChemMol.Quadruple => 3
                      | _ => 0
                  in
                    case IntMap.find (ancestors, nbr) of
                      SOME ancDist =>
                        (* Ring closure duplicate node *)
                        let
                          val zN = IntInf.fromInt (#atomicNum (ChemMol.atom (mol, nbr)))
                          fun addAll k =
                            if k <= 0 then ()
                            else
                              (acc := makeDupDNode (mol, nbr, ancDist, dist + 1, zN, IntInf.fromInt 1) :: !acc;
                               addAll (k - 1))
                        in
                          addAll (1 + mult)
                        end
                    | NONE =>
                        let
                          val realChild = makeRealDNode (mol, nbr, dist + 1, b, atom, ancestors)
                          val zN = IntInf.fromInt (#atomicNum (ChemMol.atom (mol, nbr)))
                          fun addDups k =
                            if k <= 0 then ()
                            else
                              (acc := makeDupDNode (mol, nbr, dist + 1, dist + 1, zN, IntInf.fromInt 1) :: !acc;
                               addDups (k - 1))
                        in
                          acc := realChild :: !acc;
                          addDups mult
                        end
                  end) nbrs

            (* Unindexed implicit/explicit H children *)
            val hCnt = #explicitH at + #implicitH at
            fun addHs k =
              if k <= 0 then ()
              else
                (acc := makeRealDNode (mol, ~1, dist + 1, ~1, atom, ancestors) :: !acc;
                 addHs (k - 1))
            val () = addHs hCnt
          in
            !acc
          end

  datatype cip_rule =
      Rule1a
    | Rule1b
    | Rule2
    | Rule3
    | Rule4a
    | Rule4b
    | Rule4c
    | Rule5

  fun cipBondRank (bd : ChemMol.bond) : int =
    case #cip bd of
      SOME ChemMol.CipZ => 4
    | SOME ChemMol.CipE => 3
    | _ =>
        (case #stereo bd of
           ChemMol.StereoZ => 4
         | ChemMol.StereoCis => 2
         | ChemMol.StereoE => 3
         | ChemMol.StereoTrans => 1
         | _ => 0)

  fun cipAtomStereoRank (at : ChemMol.atom) : int =
    case #cip at of
      SOME ChemMol.CipR => 4
    | SOME ChemMol.CipS => 3
    | SOME ChemMol.CipLowerR => 2
    | SOME ChemMol.CipLowerS => 1
    | _ => 0

  fun nodeMetric (mol : ChemMol.t, cipAtoms : ChemMol.cip_label option array,
                  cipBonds : ChemMol.cip_label option array, rule : cip_rule,
                  nd : cip_dnode) : order * (cip_dnode -> order) =
    (* Helper returns direct comparison via compareNodes *)
    (EQUAL, fn _ => EQUAL)

  fun rulePrefix (r : cip_rule) : cip_rule list =
    case r of
      Rule1a => [Rule1a]
    | Rule1b => [Rule1a, Rule1b]
    | Rule2 => [Rule1a, Rule1b, Rule2]
    | Rule3 => [Rule1a, Rule1b, Rule2, Rule3]
    | Rule4a => [Rule1a, Rule1b, Rule2, Rule3, Rule4a]
    | Rule4b => [Rule1a, Rule1b, Rule2, Rule3, Rule4a]
    | Rule4c => [Rule1a, Rule1b, Rule2, Rule3, Rule4a, Rule4c]
    | Rule5 => [Rule1a, Rule1b, Rule2, Rule3, Rule4a, Rule4c, Rule5]

  fun compareNodeMetric (mol : ChemMol.t,
                         cipAtoms : ChemMol.cip_label option array,
                         cipBonds : ChemMol.cip_label option array,
                         isSterAtom : bool array,
                         isSterBond : bool array,
                         rootAtom : int,
                         rule : cip_rule,
                         DAtom a : cip_dnode,
                         DAtom b : cip_dnode) : order =
    (* Higher priority returns GREATER *)
    case rule of
      Rule1a => cmpFracZ ((#zNum a, #zDen a), (#zNum b, #zDen b))
    | Rule1b =>
        (* Shorter dupDist has HIGHER priority *)
        Int.compare (#dupDist b, #dupDist a)
    | Rule2 =>
        if Real.abs (#mass a - #mass b) <= 1.0e~7 then EQUAL
        else Real.compare (#mass a, #mass b)
    | Rule3 =>
        let
          fun bondScore (DAtom x) =
            if #inBond x < 0 orelse #isDup x then 0
            else
              case Array.sub (cipBonds, #inBond x) of
                SOME ChemMol.CipZ => 4
              | SOME ChemMol.CipE => 2
              | _ =>
                  (case #stereo (ChemMol.bond (mol, #inBond x)) of
                     ChemMol.StereoZ => 4
                   | ChemMol.StereoCis => 3
                   | ChemMol.StereoE => 2
                   | ChemMol.StereoTrans => 1
                   | _ => 0)
        in
          Int.compare (bondScore (DAtom a), bondScore (DAtom b))
        end
    | Rule4a =>
        let
          fun hasStereo (DAtom x) =
            if #atom x < 0 orelse #isDup x orelse #atom x = rootAtom then 0
            else
              let
                val aScore =
                  if isSome (Array.sub (cipAtoms, #atom x)) orelse Array.sub (isSterAtom, #atom x) then 1
                  else 0
                val bScore =
                  if #inBond x >= 0 then
                    if isSome (Array.sub (cipBonds, #inBond x)) orelse Array.sub (isSterBond, #inBond x) then 1
                    else 0
                  else 0
              in
                Int.max (aScore, bScore)
              end
        in
          Int.compare (hasStereo (DAtom a), hasStereo (DAtom b))
        end
    | Rule4b => EQUAL
    | Rule4c =>
        let
          fun pseudoScore (DAtom x) =
            if #atom x < 0 orelse #isDup x orelse #atom x = rootAtom then 0
            else
              case Array.sub (cipAtoms, #atom x) of
                SOME ChemMol.CipLowerR => 2
              | SOME ChemMol.CipLowerS => 1
              | _ => 0
        in
          Int.compare (pseudoScore (DAtom a), pseudoScore (DAtom b))
        end
    | Rule5 =>
        let
          fun rsScore (DAtom x) =
            if #atom x < 0 orelse #isDup x orelse #atom x = rootAtom then 0
            else
              case Array.sub (cipAtoms, #atom x) of
                SOME ChemMol.CipR => 2
              | SOME ChemMol.CipS => 1
              | _ => 0
        in
          Int.compare (rsScore (DAtom a), rsScore (DAtom b))
        end

  val maxCipDepth = 32
  val maxCipFrontier = 1024
  val maxCipSteps = 8000

  fun compareTreesByRule (mol : ChemMol.t,
                          cipAtoms : ChemMol.cip_label option array,
                          cipBonds : ChemMol.cip_label option array,
                          isSterAtom : bool array,
                          isSterBond : bool array,
                          rootAtom : int,
                          rule : cip_rule,
                          n1 : cip_dnode,
                          n2 : cip_dnode) : order =
    let
      val stepsLeft = ref maxCipSteps
      fun cmpMetric (r, x, y) =
        compareNodeMetric (mol, cipAtoms, cipBonds, isSterAtom, isSterBond, rootAtom, r, x, y)

      fun isTerminalLeaf (DAtom x) = #atom x < 0 orelse #isDup x

      fun cmpLayerWithRule (r, layer1, layer2, depth) =
        if !stepsLeft <= 0 then EQUAL
        else
          let
            val () = stepsLeft := !stepsLeft - 1
            fun scan ([], []) = EQUAL
              | scan ([], _) = LESS
              | scan (_, []) = GREATER
              | scan (x :: xs, y :: ys) =
                  case cmpMetric (r, x, y) of
                    EQUAL => scan (xs, ys)
                  | ord => ord
          in
            case scan (layer1, layer2) of
              GREATER => GREATER
            | LESS => LESS
            | EQUAL =>
                if depth >= maxCipDepth orelse List.null layer1 orelse !stepsLeft <= 0 then EQUAL
                else if List.all isTerminalLeaf layer1 andalso List.all isTerminalLeaf layer2 then EQUAL
                else
                  let
                    val pref = rulePrefix r
                    fun cmpChildPair (c1 as DAtom a1, c2 as DAtom a2) =
                      if (#atom a1 = ~1 orelse #atom a1 = ~2) andalso #atom a1 = #atom a2 then EQUAL
                      else if isTerminalLeaf c1 andalso isTerminalLeaf c2 then
                        let
                          fun tryLeaf [] = EQUAL
                            | tryLeaf (pr :: rest) =
                                case cmpMetric (pr, c2, c1) of
                                  EQUAL => tryLeaf rest
                                | ord => ord
                        in
                          tryLeaf pref
                        end
                      else
                        let
                          fun tryPref [] = EQUAL
                            | tryPref (pr :: rest) =
                                case cmpLayerWithRule (pr, [c2], [c1], depth + 1) of
                                  EQUAL => tryPref rest
                                | ord => ord
                        in
                          tryPref pref
                        end
                    fun expandLayer layer =
                      List.concat (List.map (fn nd =>
                        let val cs = dnodeChildren (mol, nd)
                        in
                          case cs of
                            [] => []
                          | [_] => cs
                          | [c1, c2] =>
                              (case cmpChildPair (c1, c2) of
                                 GREATER => [c2, c1]
                               | _ => cs)
                          | _ => ListSort.sort cmpChildPair cs
                        end) layer)
                    val next1 = expandLayer layer1
                    val next2 = expandLayer layer2
                  in
                    if List.length next1 > maxCipFrontier orelse List.length next2 > maxCipFrontier then
                      EQUAL
                    else
                      cmpLayerWithRule (r, next1, next2, depth + 1)
                  end
          end
    in
      cmpLayerWithRule (rule, [n1], [n2], 0)
    end

  fun collectBfsRS (mol : ChemMol.t,
                    cipAtoms : ChemMol.cip_label option array,
                    cipBonds : ChemMol.cip_label option array,
                    isSterAtom : bool array,
                    isSterBond : bool array,
                    rootAtom : int,
                    startNode : cip_dnode) : ChemMol.cip_label list =
    let
      val bfsSteps = ref maxCipSteps
      fun cmpDesc x y =
        if !bfsSteps <= 0 then EQUAL
        else
          let
            val () = bfsSteps := !bfsSteps - 1
            fun try [] = EQUAL
              | try (r :: rs) =
                  case compareTreesByRule (mol, cipAtoms, cipBonds, isSterAtom, isSterBond, rootAtom, r, y, x) of
                    EQUAL => try rs
                  | ord => ord
          in
            try [Rule1a, Rule1b, Rule2, Rule3, Rule4a, Rule4c, Rule5]
          end
      fun loop ([], _, acc) = List.rev acc
        | loop (layer, depth, acc) =
            let
              val acc' =
                List.foldl (fn (DAtom x, aList) =>
                  if #atom x < 0 orelse #isDup x orelse #atom x = rootAtom then aList
                  else
                    case Array.sub (cipAtoms, #atom x) of
                      SOME (c as ChemMol.CipR) => c :: aList
                    | SOME (c as ChemMol.CipS) => c :: aList
                    | _ => aList) acc layer
            in
              if depth >= maxCipDepth orelse List.length layer > maxCipFrontier orelse !bfsSteps <= 0 then
                List.rev acc'
              else
                let
                  val nextL =
                    List.concat (List.map (fn nd =>
                      let val cs = dnodeChildren (mol, nd)
                      in if List.length cs <= 1 then cs else ListSort.sort (fn (a, b) => cmpDesc a b) cs
                      end) layer)
                in
                  loop (nextL, depth + 1, acc')
                end
            end
    in
      loop ([startNode], 0, [])
    end

  fun compareRule4b (mol : ChemMol.t,
                     cipAtoms : ChemMol.cip_label option array,
                     cipBonds : ChemMol.cip_label option array,
                     isSterAtom : bool array,
                     isSterBond : bool array,
                     rootAtom : int,
                     n1 : cip_dnode,
                     n2 : cip_dnode) : order =
    let
      fun toLikeUnlike [] = []
        | toLikeUnlike (refLbl :: rest) =
            true :: List.map (fn l => l = refLbl) rest
      val lu1 = toLikeUnlike (collectBfsRS (mol, cipAtoms, cipBonds, isSterAtom, isSterBond, rootAtom, n1))
      val lu2 = toLikeUnlike (collectBfsRS (mol, cipAtoms, cipBonds, isSterAtom, isSterBond, rootAtom, n2))
      fun cmpLu ([], []) = EQUAL
        | cmpLu ([], _) = LESS
        | cmpLu (_, []) = GREATER
        | cmpLu (true :: xs, false :: ys) = GREATER
        | cmpLu (false :: xs, true :: ys) = LESS
        | cmpLu (_ :: xs, _ :: ys) = cmpLu (xs, ys)
    in
      cmpLu (lu1, lu2)
    end

  datatype cip_cmp_outcome =
      CipTie
    | CipWinStrict of order   (* decided by rules 1a..4c *)
    | CipWinRule5 of order    (* decided only by Rule 5 *)

  fun compareLigandsFull (mol : ChemMol.t,
                          cipAtoms : ChemMol.cip_label option array,
                          cipBonds : ChemMol.cip_label option array,
                          isSterAtom : bool array,
                          isSterBond : bool array,
                          rootAtom : int,
                          allowStereoRules : bool,
                          n1 : cip_dnode,
                          n2 : cip_dnode) : cip_cmp_outcome =
    let
      fun tryRules [] = EQUAL
        | tryRules (r :: rs) =
            case compareTreesByRule (mol, cipAtoms, cipBonds, isSterAtom, isSterBond, rootAtom, r, n1, n2) of
              EQUAL => tryRules rs
            | ord => ord
      val baseRules =
        if allowStereoRules then [Rule1a, Rule1b, Rule2, Rule3, Rule4a]
        else [Rule1a, Rule1b, Rule2]
    in
      case tryRules baseRules of
        GREATER => CipWinStrict GREATER
      | LESS => CipWinStrict LESS
      | EQUAL =>
          if not allowStereoRules then CipTie
          else
            (case compareRule4b (mol, cipAtoms, cipBonds, isSterAtom, isSterBond, rootAtom, n1, n2) of
               GREATER => CipWinStrict GREATER
             | LESS => CipWinStrict LESS
             | EQUAL =>
                 (case compareTreesByRule (mol, cipAtoms, cipBonds, isSterAtom, isSterBond, rootAtom, Rule4c, n1, n2) of
                    GREATER => CipWinStrict GREATER
                  | LESS => CipWinStrict LESS
                  | EQUAL =>
                      (case compareTreesByRule (mol, cipAtoms, cipBonds, isSterAtom, isSterBond, rootAtom, Rule5, n1, n2) of
                         GREATER => CipWinRule5 GREATER
                       | LESS => CipWinRule5 LESS
                       | EQUAL => CipTie)))
    end

  fun sortLigandsDesc (mol : ChemMol.t,
                       cipAtoms : ChemMol.cip_label option array,
                       cipBonds : ChemMol.cip_label option array,
                       isSterAtom : bool array,
                       isSterBond : bool array,
                       rootAtom : int,
                       allowStereoRules : bool,
                       ligands : (int * cip_dnode) list)
      : {sorted : (int * cip_dnode) list, hasTie : bool, usedRule5 : bool, swapParity : int} =
    let
      val usedR5 = ref false
      val hasTie = ref false
      fun cmpPair ((_, d1), (_, d2)) =
        case compareLigandsFull (mol, cipAtoms, cipBonds, isSterAtom, isSterBond, rootAtom, allowStereoRules, d2, d1) of
          CipWinStrict ord => ord
        | CipWinRule5 ord => (usedR5 := true; ord)
        | CipTie => (hasTie := true; EQUAL)

      (* Insertion sort returning exact inversion count for swap parity *)
      val arr = Array.fromList ligands
      val k = Array.length arr
      val swaps = ref 0
      fun sortI i =
        if i >= k then ()
        else
          let
            fun ins j =
              if j <= 0 then ()
              else
                let
                  val a = Array.sub (arr, j - 1)
                  val b = Array.sub (arr, j)
                in
                  case cmpPair (a, b) of
                    GREATER =>
                      (Array.update (arr, j - 1, b);
                       Array.update (arr, j, a);
                       swaps := !swaps + 1;
                       ins (j - 1))
                  | _ => ()
                end
          in
            ins i;
            sortI (i + 1)
          end
      val () = sortI 1
    in
      {
        sorted = Array.foldr op:: [] arr,
        hasTie = !hasTie,
        usedRule5 = !usedR5,
        swapParity = !swaps mod 2
      }
    end

  fun signedTetraVol (pC : Geom3d.point3, p0 : Geom3d.point3, p1 : Geom3d.point3,
                      p2 : Geom3d.point3, p3 : Geom3d.point3) : real =
    let
      val viewVec = Geom3d.diff3 (pC, p0)
      val e12 = Geom3d.diff3 (p2, p1)
      val e13 = Geom3d.diff3 (p3, p1)
    in
      Geom3d.dot3 (viewVec, Geom3d.cross3 (e12, e13))
    end

  fun inferLocalParitiesFromCoords (mol : ChemMol.t)
      : ChemMol.atom_stereo array * (ChemMol.bond_stereo * (int * int) option) array =
    let
      val n = ChemMol.atomCount mol
      val m = ChemMol.bondCount mol
      val aSt = Array.tabulate (n, fn a => #stereo (ChemMol.atom (mol, a)))
      val bSt = Array.tabulate (m, fn b =>
        let val bd = ChemMol.bond (mol, b)
        in (#stereo bd, #stereoAtoms bd)
        end)

      (* 1. Infer double bond cis/trans from SMILES DirUp/DirDown or 2D/3D coords *)
      val confOpt =
        case List.find (fn c => #is3d c) (ChemMol.conformers mol) of
          SOME c => SOME c
        | NONE =>
            (case ChemMol.conformers mol of
               c :: _ => SOME c
             | [] => NONE)

      fun relDir (center, nbr, bd : ChemMol.bond) : int =
        let
          val d = #dir bd
          val fromCenter = (#src bd = center andalso #dst bd = nbr)
        in
          case d of
            ChemMol.DirUp => if fromCenter then 1 else ~1
          | ChemMol.DirDown => if fromCenter then ~1 else 1
          | _ => 0
        end

      fun inferBond b =
        if b >= m then ()
        else
          let
            val bd = ChemMol.bond (mol, b)
            val (curSt, curSA) = Array.sub (bSt, b)
          in
            if #order bd = ChemMol.Double andalso curSt = ChemMol.BondStereoNone then
              let
                val u = #src bd
                val v = #dst bd
                val uNbrs = List.filter (fn (x, _) => x <> v) (ChemMol.neighbors (mol, u))
                val vNbrs = List.filter (fn (x, _) => x <> u) (ChemMol.neighbors (mol, v))
              in
                if List.null uNbrs orelse List.null vNbrs then ()
                else
                  let
                    val uDirs = List.mapPartial (fn (x, bu) =>
                      let val d = relDir (u, x, ChemMol.bond (mol, bu))
                      in if d <> 0 then SOME (x, d) else NONE
                      end) uNbrs
                    val vDirs = List.mapPartial (fn (y, bv) =>
                      let val d = relDir (v, y, ChemMol.bond (mol, bv))
                      in if d <> 0 then SOME (y, d) else NONE
                      end) vNbrs
                    fun dirsConsistent [] = true
                      | dirsConsistent [_] = true
                      | dirsConsistent [(_, d1), (_, d2)] = (d1 = ~d2)
                      | dirsConsistent _ = false
                  in
                    case (uDirs, vDirs) of
                      ((s1, d1) :: _, (s2, d2) :: _) =>
                        if dirsConsistent uDirs andalso dirsConsistent vDirs then
                          let
                            val st = if d1 * d2 > 0 then ChemMol.StereoCis else ChemMol.StereoTrans
                          in
                            Array.update (bSt, b, (st, SOME (s1, s2)))
                          end
                        else ()
                    | _ =>
                        (case confOpt of
                           NONE => ()
                         | SOME conf =>
                             let
                               val coords = #coords conf
                               val s1 = #1 (hd uNbrs)
                               val s2 = #1 (hd vNbrs)
                               val p1 = Vector.sub (coords, s1)
                               val pu = Vector.sub (coords, u)
                               val pv = Vector.sub (coords, v)
                               val p2 = Vector.sub (coords, s2)
                             in
                               if #is3d conf then
                                 let
                                   val v1 = Geom3d.diff3 (pu, p1)
                                   val v2 = Geom3d.diff3 (pv, pu)
                                   val v3 = Geom3d.diff3 (p2, pv)
                                   val n1 = Geom3d.cross3 (v1, v2)
                                   val n2 = Geom3d.cross3 (v2, v3)
                                 in
                                   if Geom3d.norm3 n1 > 1.0e~6 andalso Geom3d.norm3 n2 > 1.0e~6 then
                                     let
                                       val dih = Real.abs (Geom3d.dihedral3 (p1, pu, pv, p2))
                                     in
                                       if dih < 0.7 then
                                         Array.update (bSt, b, (ChemMol.StereoCis, SOME (s1, s2)))
                                       else if dih > Math.pi - 0.7 then
                                         Array.update (bSt, b, (ChemMol.StereoTrans, SOME (s1, s2)))
                                       else ()
                                     end
                                   else ()
                                 end
                               else
                                 (* 2D cross-product side test *)
                                 let
                                   val ax = #x pv - #x pu
                                   val ay = #y pv - #y pu
                                   val c1 = ax * (#y p1 - #y pu) - ay * (#x p1 - #x pu)
                                   val c2 = ax * (#y p2 - #y pu) - ay * (#x p2 - #x pu)
                                 in
                                   if c1 * c2 > 1.0e~6 then
                                     Array.update (bSt, b, (ChemMol.StereoCis, SOME (s1, s2)))
                                   else if c1 * c2 < ~1.0e~6 then
                                     Array.update (bSt, b, (ChemMol.StereoTrans, SOME (s1, s2)))
                                   else ()
                                 end
                             end)
                  end
              end
            else ();
            inferBond (b + 1)
          end
      val () = inferBond 0

      (* 2. Infer tetrahedral CW/CCW from 3D coordinates or 2D wedge/hash bonds *)
      fun canBeTetraCenter z =
        z = 6 orelse z = 14 orelse z = 32 orelse z = 15 orelse z = 33 orelse z = 16 orelse z = 34 orelse z = 7

      fun inferAtom a =
        if a >= n then ()
        else
          let
            val at = ChemMol.atom (mol, a)
            val curSt = Array.sub (aSt, a)
          in
            if curSt = ChemMol.AtomStereoNone andalso canBeTetraCenter (#atomicNum at) then
              let
                val nbrs = ChemMol.neighbors (mol, a)
                val deg = List.length nbrs
                val hTot = #explicitH at + #implicitH at
              in
                if deg = 4 orelse (deg = 3 andalso hTot <= 1) then
                  case confOpt of
                    NONE => ()
                  | SOME conf =>
                      let
                        val coords = #coords conf
                        val pC = Vector.sub (coords, a)
                        fun ptOf (x, bd : ChemMol.bond) =
                          let
                            val p = Vector.sub (coords, x)
                          in
                            if #is3d conf then p
                            else
                              let
                                val zOff =
                                  if #src bd = a then
                                    (case #dir bd of
                                       ChemMol.DirWedge => 1.0
                                     | ChemMol.DirHash => ~1.0
                                     | _ => 0.0)
                                  else 0.0
                              in
                                Geom3d.pt3 (#x p, #y p, zOff)
                              end
                          end
                        val pts = List.map (fn (x, b) => ptOf (x, ChemMol.bond (mol, b))) nbrs
                        val hasWavy =
                          not (#is3d conf) andalso
                          List.exists (fn (_, b) =>
                            let val bd = ChemMol.bond (mol, b)
                            in #src bd = a andalso #dir bd = ChemMol.DirWavy
                            end) nbrs
                        val hasWedgeOrHash =
                          not (#is3d conf) andalso not hasWavy andalso
                          List.exists (fn (_, b) =>
                            let val bd = ChemMol.bond (mol, b)
                            in #src bd = a andalso (#dir bd = ChemMol.DirWedge orelse #dir bd = ChemMol.DirHash)
                            end) nbrs
                      in
                        if (#is3d conf andalso (#atomicNum at <> 7 orelse #formalCharge at <> 0))
                           orelse hasWedgeOrHash
                        then
                          case pts of
                            [p0, p1, p2, p3] =>
                              let val v = signedTetraVol (pC, p0, p1, p2, p3)
                              in
                                if v > 1.0e~3 then Array.update (aSt, a, ChemMol.TetraCW)
                                else if v < ~1.0e~3 then Array.update (aSt, a, ChemMol.TetraCCW)
                                else ()
                              end
                          | [p0, p1, p2] =>
                              let
                                val p3Opt =
                                  if #is3d conf then
                                    let
                                      val u0 = Geom3d.normalize3 (Geom3d.diff3 (p0, pC))
                                      val u1 = Geom3d.normalize3 (Geom3d.diff3 (p1, pC))
                                      val u2 = Geom3d.normalize3 (Geom3d.diff3 (p2, pC))
                                      val sumU = Geom3d.addVec3 (u0, Geom3d.addVec3 (u1, u2))
                                    in
                                      if Geom3d.norm3 sumU > 1.0e~6 then SOME (Geom3d.sub3 (pC, sumU))
                                      else NONE
                                    end
                                  else
                                    (* In 2D with wedge/hash, virtual H sits opposite wedge z *)
                                    let
                                      val zSum = (#z p0 - #z pC) + (#z p1 - #z pC) + (#z p2 - #z pC)
                                    in
                                      SOME (Geom3d.pt3 (#x pC, #y pC, #z pC - zSum))
                                    end
                              in
                                case p3Opt of
                                  NONE => ()
                                | SOME p3 =>
                                    let val v = signedTetraVol (pC, p0, p1, p2, p3)
                                    in
                                      if v > 1.0e~3 then Array.update (aSt, a, ChemMol.TetraCW)
                                      else if v < ~1.0e~3 then Array.update (aSt, a, ChemMol.TetraCCW)
                                      else ()
                                    end
                              end
                          | _ => ()
                        else ()
                      end
                else ()
              end
            else ();
            inferAtom (a + 1)
          end
      val () = inferAtom 0
    in
      (aSt, bSt)
    end

  fun assignStereochemistry (mol : ChemMol.t) : ChemMol.t =
    let
      val n = ChemMol.atomCount mol
      val m = ChemMol.bondCount mol
    in
      if n = 0 then mol
      else
        let
          val (aParities, bParities) = inferLocalParitiesFromCoords mol
          val cipAtoms = Array.array (n, NONE : ChemMol.cip_label option)
          val cipBonds = Array.array (m, NONE : ChemMol.cip_label option)
          val cipStereoAtoms = Array.tabulate (m, fn b => #2 (Array.sub (bParities, b)))
          val isSterAtom = Array.tabulate (n, fn a =>
            let val st = Array.sub (aParities, a)
            in st = ChemMol.TetraCW orelse st = ChemMol.TetraCCW
            end)
          val isSterBond = Array.tabulate (m, fn b =>
            let
              val bd = ChemMol.bond (mol, b)
              val (bSt, _) = Array.sub (bParities, b)
            in
              #order bd = ChemMol.Double
              andalso bSt <> ChemMol.BondStereoNone
              andalso bSt <> ChemMol.StereoEither
            end)

          fun sameCipOpt (NONE, NONE) = true
            | sameCipOpt (SOME (a : ChemMol.cip_label), SOME b) = a = b
            | sameCipOpt _ = false

          fun samePairOpt (NONE, NONE) = true
            | samePairOpt (SOME (a1 : int, a2 : int), SOME (b1 : int, b2 : int)) =
                a1 = b1 andalso a2 = b2
            | samePairOpt _ = false

          fun sideTopForBond (allowStereoRules, center, other) =
            let
              val at = ChemMol.atom (mol, center)
              val anc = IntMap.insert (IntMap.singleton (other, 0), center, 0)
              val nbrs = List.filter (fn (x, _) => x <> other) (ChemMol.neighbors (mol, center))
              val base = List.map (fn (x, bx) =>
                (x, makeRealDNode (mol, x, 1, bx, center, anc))) nbrs
              val hCnt = #explicitH at + #implicitH at
              val ligs =
                if List.length base = 2 then base
                else if List.length base = 1 andalso hCnt >= 1 then
                  base @ [(~1, makeRealDNode (mol, ~1, 1, ~1, center, anc))]
                else []
            in
              case ligs of
                [_, _] =>
                  let val r = sortLigandsDesc (mol, cipAtoms, cipBonds, isSterAtom, isSterBond, center, allowStereoRules, ligs)
                  in
                    if #hasTie r then NONE
                    else
                      case #sorted r of
                        (hi, _) :: _ => SOME hi
                      | [] => NONE
                  end
              | _ => NONE
            end

          fun clearSterBond (allowStereoRules, b, changed) =
            (if allowStereoRules andalso Array.sub (isSterBond, b) then
               (Array.update (isSterBond, b, false); changed := true)
             else ();
             case Array.sub (cipBonds, b) of
               NONE => ()
             | SOME _ => (Array.update (cipBonds, b, NONE); changed := true))

          fun evalOneBond (allowStereoRules, b, changed) =
            let
              val bd = ChemMol.bond (mol, b)
              val (bSt, saOpt) = Array.sub (bParities, b)
            in
              if #order bd <> ChemMol.Double
                 orelse bSt = ChemMol.BondStereoNone
                 orelse bSt = ChemMol.StereoEither
              then ()
              else
                let
                  val u = #src bd
                  val v = #dst bd
                in
                  case sideTopForBond (allowStereoRules, u, v) of
                    NONE => clearSterBond (allowStereoRules, b, changed)
                  | SOME uHi =>
                      (case sideTopForBond (allowStereoRules, v, u) of
                         NONE => clearSterBond (allowStereoRules, b, changed)
                       | SOME vHi =>
                           let
                             val newCip =
                               case saOpt of
                                 NONE =>
                                   (case bSt of
                                      ChemMol.StereoE => SOME ChemMol.CipE
                                    | ChemMol.StereoZ => SOME ChemMol.CipZ
                                    | _ => NONE)
                               | SOME (s1, s2) =>
                                   let
                                     val (s1', s2') =
                                       if (s1 >= 0 andalso isSome (ChemMol.bondBetween (mol, u, s1)))
                                          orelse (s2 >= 0 andalso isSome (ChemMol.bondBetween (mol, v, s2)))
                                       then (s1, s2)
                                       else if (s2 >= 0 andalso isSome (ChemMol.bondBetween (mol, u, s2)))
                                               orelse (s1 >= 0 andalso isSome (ChemMol.bondBetween (mol, v, s1)))
                                       then (s2, s1)
                                       else (s1, s2)
                                     val sameSide = (uHi = s1') = (vHi = s2')
                                   in
                                     case bSt of
                                       ChemMol.StereoE =>
                                         SOME (if sameSide then ChemMol.CipE else ChemMol.CipZ)
                                     | ChemMol.StereoZ =>
                                         SOME (if sameSide then ChemMol.CipZ else ChemMol.CipE)
                                     | ChemMol.StereoCis =>
                                         SOME (if sameSide then ChemMol.CipZ else ChemMol.CipE)
                                     | ChemMol.StereoTrans =>
                                         SOME (if sameSide then ChemMol.CipE else ChemMol.CipZ)
                                     | _ => NONE
                                   end
                             val newSA =
                               case newCip of
                                 SOME _ => SOME (uHi, vHi)
                               | NONE => saOpt
                           in
                             if not (sameCipOpt (Array.sub (cipBonds, b), newCip))
                                orelse not (samePairOpt (Array.sub (cipStereoAtoms, b), newSA))
                             then
                               (Array.update (cipBonds, b, newCip);
                                Array.update (cipStereoAtoms, b, newSA);
                                changed := true)
                             else ()
                           end)
                end
            end

          fun canHaveTetraLonePair (at : ChemMol.atom, nbrs : (int * int) list) : bool =
            if #aromatic at then false
            else
              let
                val z = #atomicNum at
                val q = #formalCharge at
                val multCount =
                  List.foldl (fn ((_, b), acc) =>
                    let val ord = #order (ChemMol.bond (mol, b))
                    in
                      if ord = ChemMol.Double orelse ord = ChemMol.Triple
                         orelse ord = ChemMol.Quadruple orelse ord = ChemMol.Aromatic
                      then acc + 1 else acc
                    end) 0 nbrs
              in
                if z = 16 orelse z = 34 then
                  (q = 0 andalso multCount <= 1) orelse (q = 1 andalso multCount = 0)
                else if z = 15 orelse z = 33 then
                  q = 0 andalso multCount = 0
                else if z = 7 then
                  q = 0 andalso multCount = 0
                else if z = 6 orelse z = 14 orelse z = 32 then
                  q < 0 andalso multCount = 0
                else false
              end

          fun evalPass allowStereoRules =
            let
              val changed = ref false

              fun evalAtom a =
                if a >= n then ()
                else
                  let
                    val st = Array.sub (aParities, a)
                  in
                    if st = ChemMol.TetraCW orelse st = ChemMol.TetraCCW then
                      let
                        val at = ChemMol.atom (mol, a)
                        val nbrs = ChemMol.neighbors (mol, a)
                        val deg = List.length nbrs
                        val hTot = #explicitH at + #implicitH at
                        val baseAnc = IntMap.singleton (a, 0)
                        val rawLigands =
                          List.map (fn (nbr, b) =>
                            (nbr, makeRealDNode (mol, nbr, 1, b, a, baseAnc))) nbrs
                        val ligands =
                          if deg = 4 then rawLigands
                          else if deg = 3 andalso hTot = 1 then
                            rawLigands @ [(~1, makeRealDNode (mol, ~1, 1, ~1, a, baseAnc))]
                          else if deg = 3 andalso hTot = 0 andalso canHaveTetraLonePair (at, nbrs) then
                            rawLigands @ [(~2, makeLonePair 1)]
                          else []
                      in
                        if List.length ligands = 4 then
                          let
                            val res = sortLigandsDesc (mol, cipAtoms, cipBonds, isSterAtom, isSterBond, a, allowStereoRules, ligands)
                            val newCip =
                              if #hasTie res then NONE
                              else
                                let
                                  val cwInCip =
                                    if #swapParity res = 0 then st = ChemMol.TetraCW
                                    else st = ChemMol.TetraCCW
                                in
                                  if #usedRule5 res then
                                    SOME (if cwInCip then ChemMol.CipLowerR else ChemMol.CipLowerS)
                                  else
                                    SOME (if cwInCip then ChemMol.CipR else ChemMol.CipS)
                                end
                          in
                            if allowStereoRules andalso #hasTie res andalso Array.sub (isSterAtom, a) then
                              (Array.update (isSterAtom, a, false); changed := true)
                            else ();
                            if not (sameCipOpt (Array.sub (cipAtoms, a), newCip)) then
                              (Array.update (cipAtoms, a, newCip); changed := true)
                            else ()
                          end
                        else
                          (if allowStereoRules andalso Array.sub (isSterAtom, a) then
                             (Array.update (isSterAtom, a, false); changed := true)
                           else ())
                      end
                    else ();
                    evalAtom (a + 1)
                  end

              fun evalBond b =
                if b >= m then ()
                else (evalOneBond (allowStereoRules, b, changed); evalBond (b + 1))
            in
              evalAtom 0;
              evalBond 0;
              !changed
            end

          val _ = evalPass false
          val maxPasses = Int.max (6, Int.min (n + 2, 16))
          fun fixpoint iter =
            if iter >= maxPasses then ()
            else if evalPass true then fixpoint (iter + 1)
            else ()
          val () = fixpoint 0

          val bld = ChemMol.Builder.fromMol mol
          fun writeAtom a =
            if a >= n then ()
            else
              let
                val at = ChemMol.atom (mol, a)
                val cipOpt = Array.sub (cipAtoms, a)
                val par = Array.sub (aParities, a)
                val st' =
                  case par of
                    ChemMol.TetraCW => if isSome cipOpt then par else ChemMol.AtomStereoNone
                  | ChemMol.TetraCCW => if isSome cipOpt then par else ChemMol.AtomStereoNone
                  | _ => par
              in
                ChemMol.Builder.setAtom (bld, a, {
                  atomicNum = #atomicNum at,
                  formalCharge = #formalCharge at,
                  isotope = #isotope at,
                  explicitH = #explicitH at,
                  implicitH = #implicitH at,
                  radicals = #radicals at,
                  aromatic = #aromatic at,
                  hybridization = #hybridization at,
                  stereo = st',
                  cip = cipOpt,
                  atomMap = #atomMap at,
                  props = #props at
                });
                writeAtom (a + 1)
              end
          fun writeBond b =
            if b >= m then ()
            else
              let
                val bd = ChemMol.bond (mol, b)
                val (par, _) = Array.sub (bParities, b)
                val saOpt = Array.sub (cipStereoAtoms, b)
                val cipOpt = Array.sub (cipBonds, b)
                val st' =
                  case cipOpt of
                    SOME ChemMol.CipE => ChemMol.StereoE
                  | SOME ChemMol.CipZ => ChemMol.StereoZ
                  | _ => par
              in
                ChemMol.Builder.setBond (bld, b, {
                  src = #src bd,
                  dst = #dst bd,
                  order = #order bd,
                  aromatic = #aromatic bd,
                  conjugated = #conjugated bd,
                  stereo = st',
                  cip = cipOpt,
                  dir = #dir bd,
                  stereoAtoms = saOpt
                });
                writeBond (b + 1)
              end
        in
          writeAtom 0;
          writeBond 0;
          ChemMol.Builder.freeze bld
        end
    end

  (* ---- Sanitization ---- *)

  fun sanitize (opts : sanitize_options) (mol : ChemMol.t) : ChemMol.t =
    let
      val lim = #limits opts
      val () = ChemLimits.validate lim
      val n = ChemMol.atomCount mol
      val m = ChemMol.bondCount mol
      val () =
        if n > #maxAtoms lim then
          ChemError.fail (ChemError.LimitExceeded, "LIM-ATOMS",
            "atom count exceeds maxAtoms")
        else if m > #maxBonds lim then
          ChemError.fail (ChemError.LimitExceeded, "LIM-BONDS",
            "bond count exceeds maxBonds")
        else ()
      val () =
        let
          fun checkAtomFields a =
            if a >= n then ()
            else
              let val at = ChemMol.atom (mol, a)
              in
                if #explicitH at < 0 then
                  ChemError.fail (ChemError.Valence, "VAL-NEG-H",
                    "negative explicitH on atom " ^ Int.toString a)
                else if #radicals at < 0 then
                  ChemError.fail (ChemError.Valence, "VAL-NEG-RAD",
                    "negative radicals on atom " ^ Int.toString a)
                else checkAtomFields (a + 1)
              end
        in
          checkAtomFields 0
        end

      val ri = perceiveRings lim mol
      val molWithRings =
        let
          val bld = ChemMol.Builder.fromMol mol
        in
          ChemMol.Builder.setRingInfo (bld, SOME ri);
          ChemMol.Builder.freeze bld
        end
      val molArom = setAromaticity (#aromaticity opts) molWithRings

      (* Verify no leftover invalid Aromatic bond orders that failed setAromaticity *)
      val () =
        let
          fun checkB b =
            if b >= m then ()
            else
              let val bd = ChemMol.bond (molArom, b)
              in
                if #order bd = ChemMol.Aromatic andalso not (#aromatic bd) then
                  ChemError.fail (ChemError.Aromaticity, "AROM-INVALID",
                    "bond " ^ Int.toString b ^ " marked aromatic outside valid 4n+2 ring")
                else checkB (b + 1)
              end
        in
          checkB 0
        end

      val kekuleMatchedOpt = solveKekuleMatching (molArom, true)
      val matchedBonds =
        case kekuleMatchedOpt of
          SOME ms => ms
        | NONE =>
            if #kekulizeCheck opts then
              ChemError.fail (ChemError.Aromaticity, "KEKULE-FAIL",
                "aromatic system failed Kekulization check")
            else IntSet.empty

      fun effectiveBondValence (b : ChemMol.bond_id) : int =
        let val bd = ChemMol.bond (molArom, b)
        in
          case #order bd of
            ChemMol.Aromatic => if IntSet.member (matchedBonds, b) then 2 else 1
          | ord => nonAromaticBondOrderValence ord
        end

      val bld = ChemMol.Builder.fromMol molArom

      (* Compute implicitH and validate valence *)
      fun updateValence a =
        if a >= n then ()
        else
          let
            val at = ChemMol.atom (molArom, a)
            val nbrs = ChemMol.neighbors (molArom, a)
            val expBondsVal =
              List.foldl (fn ((_, b), acc) => acc + effectiveBondValence b) 0 nbrs
            val expVal = expBondsVal + #explicitH at
            val impH = computeImplicitHForAtom (at, expVal)
            val at' = {
              atomicNum = #atomicNum at,
              formalCharge = #formalCharge at,
              isotope = #isotope at,
              explicitH = #explicitH at,
              implicitH = impH,
              radicals = #radicals at,
              aromatic = #aromatic at,
              hybridization = #hybridization at,
              stereo = #stereo at,
              cip = #cip at,
              atomMap = #atomMap at,
              props = #props at
            }
          in
            ChemMol.Builder.setAtom (bld, a, at');
            updateValence (a + 1)
          end
      val () = updateValence 0
      val molVal = ChemMol.Builder.freeze bld

      (* Compute hybridization and conjugation *)
      val hasPi = Array.array (n, false)
      val () =
        let
          fun scanB b =
            if b >= m then ()
            else
              let
                val bd = ChemMol.bond (molVal, b)
                val ord = #order bd
              in
                if ord = ChemMol.Double orelse ord = ChemMol.Triple
                   orelse ord = ChemMol.Quadruple orelse ord = ChemMol.Aromatic
                then
                  (Array.update (hasPi, #src bd, true);
                   Array.update (hasPi, #dst bd, true))
                else ();
                scanB (b + 1)
              end
        in
          scanB 0
        end

      fun isResonanceDonor (a : ChemMol.atom_id) : bool =
        let
          val at = ChemMol.atom (molVal, a)
          val z = #atomicNum at
          val deg = ChemMol.degree (molVal, a) + #explicitH at + #implicitH at
        in
          not (Array.sub (hasPi, a))
          andalso (z = 7 orelse z = 8 orelse z = 16 orelse z = 34)
          andalso deg <= 3
        end

      val bld2 = ChemMol.Builder.fromMol molVal
      val () =
        let
          fun updB b =
            if b >= m then ()
            else
              let
                val bd = ChemMol.bond (molVal, b)
                val u = #src bd
                val v = #dst bd
                val uNbrs = ChemMol.neighbors (molVal, u)
                val vNbrs = ChemMol.neighbors (molVal, v)
                val uOtherPi = List.exists (fn (_, ob) =>
                  ob <> b andalso
                  let val oo = #order (ChemMol.bond (molVal, ob))
                  in oo = ChemMol.Double orelse oo = ChemMol.Triple orelse oo = ChemMol.Aromatic
                  end) uNbrs
                val vOtherPi = List.exists (fn (_, ob) =>
                  ob <> b andalso
                  let val oo = #order (ChemMol.bond (molVal, ob))
                  in oo = ChemMol.Double orelse oo = ChemMol.Triple orelse oo = ChemMol.Aromatic
                  end) vNbrs
                val conj =
                  #aromatic bd
                  orelse #order bd = ChemMol.Aromatic
                  orelse (Array.sub (hasPi, u) andalso Array.sub (hasPi, v)
                          andalso (#order bd = ChemMol.Single orelse uOtherPi orelse vOtherPi))
                  orelse (Array.sub (hasPi, u) andalso isResonanceDonor v)
                  orelse (Array.sub (hasPi, v) andalso isResonanceDonor u)
              in
                ChemMol.Builder.setBond (bld2, b, {
                  src = u,
                  dst = v,
                  order = #order bd,
                  aromatic = #aromatic bd,
                  conjugated = conj,
                  stereo = #stereo bd,
                  cip = #cip bd,
                  dir = #dir bd,
                  stereoAtoms = #stereoAtoms bd
                });
                updB (b + 1)
              end
        in
          updB 0
        end

      val molConj = ChemMol.Builder.freeze bld2
      val bld3 = ChemMol.Builder.fromMol molConj
      val () =
        let
          fun updA a =
            if a >= n then ()
            else
              let
                val at = ChemMol.atom (molConj, a)
                val z = #atomicNum at
                val nbrs = ChemMol.neighbors (molConj, a)
                val sigma = List.length nbrs + #explicitH at + #implicitH at
                val numTriple = List.foldl (fn ((_, b), acc) =>
                  if #order (ChemMol.bond (molConj, b)) = ChemMol.Triple then acc + 1 else acc) 0 nbrs
                val numDouble = List.foldl (fn ((_, b), acc) =>
                  if #order (ChemMol.bond (molConj, b)) = ChemMol.Double then acc + 1 else acc) 0 nbrs
                val hasConj = List.exists (fn (_, b) => #conjugated (ChemMol.bond (molConj, b))) nbrs
                val hyb =
                  if z = 0 then ChemMol.HybUnspecified
                  else if z = 1 orelse z = 2 then ChemMol.S
                  else if numTriple > 0 orelse numDouble >= 2 then ChemMol.Sp
                  else if #aromatic at orelse numDouble = 1
                          orelse (hasConj andalso isResonanceDonor a) then ChemMol.Sp2
                  else if sigma >= 6 then ChemMol.Sp3d2
                  else if sigma = 5 then ChemMol.Sp3d
                  else if sigma = 4 orelse (sigma >= 1 andalso sigma <= 3) then ChemMol.Sp3
                  else ChemMol.HybUnspecified
              in
                ChemMol.Builder.setAtom (bld3, a, {
                  atomicNum = #atomicNum at,
                  formalCharge = #formalCharge at,
                  isotope = #isotope at,
                  explicitH = #explicitH at,
                  implicitH = #implicitH at,
                  radicals = #radicals at,
                  aromatic = #aromatic at,
                  hybridization = hyb,
                  stereo = #stereo at,
                  cip = #cip at,
                  atomMap = #atomMap at,
                  props = #props at
                });
                updA (a + 1)
              end
        in
          updA 0
        end
      val () = ChemMol.Builder.setSanitizeState (bld3, ChemMol.Sanitized (#aromaticity opts))
      val molPreCip = ChemMol.Builder.freeze bld3
    in
      if #assignCip opts then assignStereochemistry molPreCip
      else molPreCip
    end

  (* ---- Canonical Atom Ranking (McKay nauty) ---- *)

  fun bondOrderRank (ord : ChemMol.bond_order) : int =
    case ord of
      ChemMol.Single => 1
    | ChemMol.Double => 2
    | ChemMol.Triple => 3
    | ChemMol.Quadruple => 4
    | ChemMol.Aromatic => 5
    | ChemMol.Dative => 6
    | ChemMol.Hydrogen => 7
    | ChemMol.BondAny => 8

  fun bondStereoRank (st : ChemMol.bond_stereo) : int =
    case st of
      ChemMol.BondStereoNone => 0
    | ChemMol.StereoE => 1
    | ChemMol.StereoZ => 2
    | ChemMol.StereoCis => 3
    | ChemMol.StereoTrans => 4
    | ChemMol.StereoEither => 5

  fun cipOptRank (lbl : ChemMol.cip_label option) : int =
    case lbl of
      NONE => 0
    | SOME ChemMol.CipR => 1
    | SOME ChemMol.CipS => 2
    | SOME ChemMol.CipLowerR => 3
    | SOME ChemMol.CipLowerS => 4
    | SOME ChemMol.CipE => 5
    | SOME ChemMol.CipZ => 6

  fun cmpIntList ([], []) = EQUAL
    | cmpIntList ([], _) = LESS
    | cmpIntList (_, []) = GREATER
    | cmpIntList (x :: xs, y :: ys) =
        case Int.compare (x, y) of
          EQUAL => cmpIntList (xs, ys)
        | ord => ord

  fun canonicalRanks {breakTies : bool, includeStereo : bool} (mol0 : ChemMol.t) : int vector =
    let
      val n = ChemMol.atomCount mol0
    in
      if n = 0 then Vector.fromList []
      else
        let
          val mol =
            if not includeStereo then mol0
            else
              let
                val needsCip =
                  let
                    fun checkA a =
                      if a >= n then false
                      else
                        let val at = ChemMol.atom (mol0, a)
                        in
                          if (#stereo at = ChemMol.TetraCW orelse #stereo at = ChemMol.TetraCCW)
                             andalso not (isSome (#cip at))
                          then true
                          else checkA (a + 1)
                        end
                    val m = ChemMol.bondCount mol0
                    fun checkB b =
                      if b >= m then false
                      else
                        let val bd = ChemMol.bond (mol0, b)
                        in
                          if (#order bd = ChemMol.Double
                              andalso #stereo bd <> ChemMol.BondStereoNone
                              andalso not (isSome (#cip bd)))
                             orelse #dir bd = ChemMol.DirUp
                             orelse #dir bd = ChemMol.DirDown
                          then true
                          else checkB (b + 1)
                        end
                  in
                    checkA 0 orelse checkB 0
                  end
              in
                if needsCip then assignStereochemistry mol0 else mol0
              end

          val m = ChemMol.bondCount mol
          val ringMask =
            case ChemMol.ringInfo mol of
              SOME ri => #atomRingMembership ri
            | NONE => #atomRingMembership (perceiveRings ChemLimits.defaults mol)

          fun atomSig (a : int) : int list =
            let
              val at = ChemMol.atom (mol, a)
              val nbrs = ChemMol.neighbors (mol, a)
              val bondSigs =
                ListSort.sort Int.compare
                  (List.map (fn (nbr, b) =>
                    let
                      val bd = ChemMol.bond (mol, b)
                      val nz = #atomicNum (ChemMol.atom (mol, nbr))
                      val stCode = if includeStereo then cipOptRank (#cip bd) else 0
                    in
                      (bondOrderRank (#order bd) * 1000 + nz) * 16 + stCode
                    end) nbrs)
              val core = [
                0,
                #atomicNum at,
                List.length nbrs,
                ChemMol.totalHydrogens (mol, a),
                #formalCharge at + 100,
                Option.getOpt (#isotope at, 0),
                if #aromatic at then 1 else 0,
                if Vector.sub (ringMask, a) then 1 else 0,
                #radicals at,
                if includeStereo then cipOptRank (#cip at) else 0
              ]
            in
              core @ bondSigs
            end

          fun bondSig (b : int) : int list =
            let
              val bd = ChemMol.bond (mol, b)
            in
              [
                1,
                bondOrderRank (#order bd),
                if includeStereo then bondStereoRank (#stereo bd) else 0,
                if includeStereo then cipOptRank (#cip bd) else 0
              ]
            end

          val totalNodes = n + m
          val sigPairs = List.tabulate (totalNodes, fn idx =>
            if idx < n then (atomSig idx, idx) else (bondSig (idx - n), idx))
          val sortedSigs = ListSort.sort (fn ((s1, _), (s2, _)) => cmpIntList (s1, s2)) sigPairs
          val colorsArr = Array.array (totalNodes, 0)
          fun assignColors ([], _, _) = ()
            | assignColors ((s, idx) :: rest, prevOpt, c) =
                let
                  val c' =
                    case prevOpt of
                      NONE => 0
                    | SOME prev => if cmpIntList (s, prev) = EQUAL then c else c + 1
                in
                  Array.update (colorsArr, idx, c');
                  assignColors (rest, SOME s, c')
                end
          val () = assignColors (sortedSigs, NONE, 0)
          val initColors = Array.vector colorsArr

          val subEdges =
            let
              fun collect (b, acc) =
                if b >= m then acc
                else
                  let val bd = ChemMol.bond (mol, b)
                  in collect (b + 1, (#src bd, n + b) :: (n + b, #dst bd) :: acc)
                  end
            in
              collect (0, [])
            end
          val subCsr = GraphCsr.fromEdgesUnweighted {
            direction = GraphCsr.Undirected,
            nodeCount = totalNodes,
            edges = subEdges
          }
          val nauty =
            GraphIso.canonicalNauty
              {limits = GraphLimits.defaultLimits, nodeColors = SOME initColors}
              (GraphCsr.fullView subCsr)
            handle GraphError.GraphError {code = GraphError.LimitExceeded, message} =>
              ChemError.fail (ChemError.LimitExceeded, "RANK-LIMIT", message)
          val rawOrder = #canonicalOrder nauty
          val atomOrder = Vector.fromList (List.filter (fn u => u < n) (Vector.foldr op:: [] rawOrder))
        in
          if breakTies then
            let
              val ranks = Array.array (n, 0)
              val () = Vector.appi (fn (r, a) => Array.update (ranks, a, r)) atomOrder
            in
              Array.vector ranks
            end
          else
            let
              val orbits = #orbits nauty
              val orbitRank = Array.array (totalNodes, ~1)
              val nextRank = ref 0
              val () = Vector.app (fn a =>
                let val orb = Vector.sub (orbits, a)
                in
                  if Array.sub (orbitRank, orb) < 0 then
                    (Array.update (orbitRank, orb, !nextRank);
                     nextRank := !nextRank + 1)
                  else ()
                end) atomOrder
            in
              Vector.tabulate (n, fn a => Array.sub (orbitRank, Vector.sub (orbits, a)))
            end
        end
    end
end
