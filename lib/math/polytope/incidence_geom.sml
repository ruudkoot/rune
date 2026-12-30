(* Buekenhout-Tits incidence geometries, Tits coset geometries Gamma(G; (G_i)),
   residues, truncations, flags, chambers, residual connectedness, Buekenhout
   diagrams (orders, gonalities, point/line diameters), flag transitivity, and
   automorphism/correlation groups and isomorphism via nauty. *)

(* IncidenceGeom: Buekenhout-Tits incidence and coset geometries (Magma V2.30 H155).

   Implements: INCIDENCE_GEOM *)
structure IncidenceGeom :> INCIDENCE_GEOM =
struct
  type element = int
  type elem_type = int
  type flag = element list

  type aut_group = {
    generators : Perm.t list,
    order : IntInf.int,
    orbits : int list list
  }

  type gonality_entry = {
    type1 : elem_type,
    type2 : elem_type,
    gonality : int option,
    diameter1 : int option,
    diameter2 : int option
  }

  type diagram = {
    rank : int,
    orders : int option vector,
    edges : gonality_entry list
  }

  datatype t = Geom of {
    rank : int,
    numElements : int,
    typeOf : int vector,
    byType : int vector vector,
    adj : int vector vector
  }

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  val maxCosetGroupOrder : int = 50000
  val maxChamberCount : int = 50000

  fun cmpIntList ([], []) = EQUAL
    | cmpIntList ([], _) = LESS
    | cmpIntList (_, []) = GREATER
    | cmpIntList (x :: xs, y :: ys) =
        case Int.compare (x, y) of
          EQUAL => cmpIntList (xs, ys)
        | ord => ord

  fun cmpPerm (p : Perm.t, q : Perm.t) : order =
    let
      val vp = Perm.toImages p
      val vq = Perm.toImages q
      val np = Vector.length vp
      val nq = Vector.length vq
      fun go i =
        if i >= np then EQUAL
        else
          case Int.compare (Vector.sub (vp, i), Vector.sub (vq, i)) of
            EQUAL => go (i + 1)
          | ord => ord
    in
      case Int.compare (np, nq) of
        EQUAL => go 0
      | ord => ord
    end

  structure PermMap = OrdMapFn (struct
    type ord_key = Perm.t
    val compare = cmpPerm
  end)

  structure FlagSet = OrdSetFn (struct
    type ord_key = int list
    val compare = cmpIntList
  end)

  fun sortUniqueInts (xs : int list) : int list =
    let
      val sorted = ListSort.sort Int.compare xs
      fun dedup ([], acc) = List.rev acc
        | dedup (x :: rest, []) = dedup (rest, [x])
        | dedup (x :: rest, prev :: acc) =
            if x = prev then dedup (rest, prev :: acc)
            else dedup (rest, x :: prev :: acc)
    in
      dedup (sorted, [])
    end

  fun vecMemberSorted (v : int vector, x : int) : bool =
    let
      fun bsearch (lo, hi) =
        if lo > hi then false
        else
          let
            val mid = lo + (hi - lo) div 2
            val mv = Vector.sub (v, mid)
          in
            if x = mv then true
            else if x < mv then bsearch (lo, mid - 1)
            else bsearch (mid + 1, hi)
          end
    in
      bsearch (0, Vector.length v - 1)
    end

  fun intersectSortedVecs (a : int vector, b : int vector) : int vector =
    let
      val na = Vector.length a
      val nb = Vector.length b
      fun go (ia, ib, acc) =
        if ia >= na orelse ib >= nb then Vector.fromList (List.rev acc)
        else
          let
            val va = Vector.sub (a, ia)
            val vb = Vector.sub (b, ib)
          in
            if va = vb then go (ia + 1, ib + 1, va :: acc)
            else if va < vb then go (ia + 1, ib, acc)
            else go (ia, ib + 1, acc)
          end
    in
      go (0, 0, [])
    end

  fun validateElement (oper : string, Geom r : t, e : element) : unit =
    if e < 1 orelse e > #numElements r then
      MathError.raiseError
        (MathError.Domain, oper,
         "element " ^ Int.toString e ^ " out of range 1.." ^ Int.toString (#numElements r))
    else ()

  fun validateType (oper : string, Geom r : t, ty : elem_type) : unit =
    if ty < 1 orelse ty > #rank r then
      MathError.raiseError
        (MathError.Domain, oper,
         "type " ^ Int.toString ty ^ " out of range 1.." ^ Int.toString (#rank r))
    else ()

  (* ---- Construction ---- *)

  fun buildGeom (oper : string, numTypes : int, typeOfVec : int vector,
                 incPairs : (element * element) list) : t =
    let
      val () =
        if numTypes < 0 then
          MathError.raiseError (MathError.Domain, oper, "numTypes must be >= 0")
        else ()
      val n = Vector.length typeOfVec
      val byTypeLists = Array.array (numTypes, [] : int list)
      val () =
        Vector.appi (fn (i, ty) =>
          if ty < 1 orelse ty > numTypes then
            MathError.raiseError
              (MathError.Domain, oper,
               "element " ^ Int.toString (i + 1) ^ " has invalid type " ^ Int.toString ty)
          else
            Array.update (byTypeLists, ty - 1, (i + 1) :: Array.sub (byTypeLists, ty - 1)))
          typeOfVec
      val byType =
        Vector.tabulate (numTypes, fn ti => Vector.fromList (List.rev (Array.sub (byTypeLists, ti))))
      val adjLists = Array.array (n, [] : int list)
      val () =
        List.app (fn (e1, e2) =>
          if e1 < 1 orelse e1 > n orelse e2 < 1 orelse e2 > n then
            MathError.raiseError
              (MathError.Domain, oper,
               "incidence pair (" ^ Int.toString e1 ^ ", " ^ Int.toString e2
               ^ ") out of range 1.." ^ Int.toString n)
          else if e1 = e2 then ()
          else if Vector.sub (typeOfVec, e1 - 1) = Vector.sub (typeOfVec, e2 - 1) then
            MathError.raiseError
              (MathError.Domain, oper,
               "distinct elements " ^ Int.toString e1 ^ " and " ^ Int.toString e2
               ^ " of the same type cannot be incident")
          else
            (Array.update (adjLists, e1 - 1, e2 :: Array.sub (adjLists, e1 - 1));
             Array.update (adjLists, e2 - 1, e1 :: Array.sub (adjLists, e2 - 1))))
          incPairs
      val adj =
        Vector.tabulate (n, fn i => Vector.fromList (sortUniqueInts (Array.sub (adjLists, i))))
    in
      Geom {
        rank = numTypes,
        numElements = n,
        typeOf = typeOfVec,
        byType = byType,
        adj = adj
      }
    end

  fun fromIncidence {numTypes : int, typeOf : elem_type vector, incidences : (element * element) list} : t =
    buildGeom ("IncidenceGeom.fromIncidence", numTypes, typeOf, incidences)

  fun fromPointLineBlocks (numPts : int, blocks : int list list) : t =
    let
      val oper = "IncidenceGeom.fromPointLineBlocks"
      val () =
        if numPts < 0 then
          MathError.raiseError (MathError.Domain, oper, "numPts must be >= 0")
        else ()
      val numBlks = List.length blocks
      val total = numPts + numBlks
      val typeOfVec = Vector.tabulate (total, fn i => if i < numPts then 1 else 2)
      fun collect (_, [], acc) = acc
        | collect (j, blk :: rest, acc) =
            let
              val blkElem = numPts + j
              val acc' =
                List.foldl (fn (pt, a) =>
                  if pt < 1 orelse pt > numPts then
                    MathError.raiseError
                      (MathError.Domain, oper,
                       "block point " ^ Int.toString pt ^ " out of range 1.." ^ Int.toString numPts)
                  else (pt, blkElem) :: a) acc blk
            in
              collect (j + 1, rest, acc')
            end
    in
      buildGeom (oper, 2, typeOfVec, collect (1, blocks, []))
    end

  (* Enumerate finite permutation group generated by `gens` in S_deg under a strict cap. *)
  fun enumerateGroup (oper : string, deg : int, gens : Perm.t list, maxOrder : int)
      : Perm.t vector * int PermMap.map =
    let
      val idP = Perm.identity deg
      val q = ref (Queue.enqueue (Queue.empty, idP))
      val mp = ref (PermMap.insert (PermMap.empty, idP, 0))
      val dyn = DynArray.new (32, idP)
      val () = DynArray.push (dyn, idP)
      fun bfs () =
        case Queue.dequeue (!q) of
          NONE => ()
        | SOME (cur, rest) =>
            (q := rest;
             List.app (fn g =>
               let val nxt = Perm.compose (cur, g)
               in
                 case PermMap.find (!mp, nxt) of
                   SOME _ => ()
                 | NONE =>
                     let val idx = DynArray.length dyn
                     in
                       if idx >= maxOrder then
                         MathError.raiseError
                           (MathError.Budget, oper,
                            "group order exceeds budget (" ^ Int.toString maxOrder ^ ")")
                       else
                         (mp := PermMap.insert (!mp, nxt, idx);
                          DynArray.push (dyn, nxt);
                          q := Queue.enqueue (!q, nxt))
                     end
               end) gens;
             bfs ())
      val () = bfs ()
    in
      (DynArray.toVector dyn, !mp)
    end

  fun fromCosets {groupGens : Perm.t list, parabolicGens : Perm.t list list} : t =
    let
      val oper = "IncidenceGeom.fromCosets"
      val r = List.length parabolicGens
      val allPerms = groupGens @ List.concat parabolicGens
      val deg =
        case allPerms of
          [] => 0
        | p :: _ => Perm.degree p
      val () =
        List.app (fn p =>
          if Perm.degree p <> deg then
            MathError.raiseError
              (MathError.Domain, oper,
               "permutation degree mismatch: expected " ^ Int.toString deg
               ^ ", got " ^ Int.toString (Perm.degree p))
          else ()) allPerms
      val (gElems, gMap) =
        enumerateGroup (oper, deg, groupGens, Int.min (maxCosetGroupOrder, #maxIters MathBudget.default))
      val gOrd = Vector.length gElems
      (* Verify every parabolic generator belongs to G *)
      val () =
        List.app (fn pGens =>
          List.app (fn h =>
            case PermMap.find (gMap, h) of
              SOME _ => ()
            | NONE =>
                MathError.raiseError
                  (MathError.Domain, oper, "parabolic generator does not belong to ambient group"))
            pGens) parabolicGens
      (* Build right cosets G_i * g for each parabolic subgroup G_i *)
      val maxElems = #maxDegree MathBudget.default
      val cosetOf = Array.tabulate (r, fn _ => Array.array (gOrd, 0))
      val elemTypesDyn = DynArray.new (32, 1)
      fun buildType (ti, []) = ()
        | buildType (ti, pGens :: rest) =
            let
              val (subElems, _) = enumerateGroup (oper, deg, pGens, gOrd + 1)
              val assigned = Array.sub (cosetOf, ti)
              val subLen = Vector.length subElems
              fun scanG gIdx =
                if gIdx >= gOrd then ()
                else if Array.sub (assigned, gIdx) > 0 then scanG (gIdx + 1)
                else
                  let
                    val elemId = DynArray.length elemTypesDyn + 1
                    val () =
                      if elemId > maxElems then
                        MathError.raiseError
                          (MathError.Budget, oper,
                           "coset geometry element count exceeds budget (" ^ Int.toString maxElems ^ ")")
                      else ()
                    val () = DynArray.push (elemTypesDyn, ti + 1)
                    val gPerm = Vector.sub (gElems, gIdx)
                    fun markSub si =
                      if si >= subLen then ()
                      else
                        let
                          val prod = Perm.compose (Vector.sub (subElems, si), gPerm)
                          val pIdx = Option.valOf (PermMap.find (gMap, prod))
                        in
                          Array.update (assigned, pIdx, elemId);
                          markSub (si + 1)
                        end
                  in
                    markSub 0;
                    scanG (gIdx + 1)
                  end
            in
              scanG 0;
              buildType (ti + 1, rest)
            end
      val () = buildType (0, parabolicGens)
      val n = DynArray.length elemTypesDyn
      val typeOfVec = DynArray.toVector elemTypesDyn
      val byTypeLists = Array.array (r, [] : int list)
      val () =
        Vector.appi (fn (i, ty) =>
          Array.update (byTypeLists, ty - 1, (i + 1) :: Array.sub (byTypeLists, ty - 1))) typeOfVec
      val byType =
        Vector.tabulate (r, fn ti => Vector.fromList (List.rev (Array.sub (byTypeLists, ti))))
      (* Two right cosets G_i*a and G_j*b intersect iff some g in G belongs to both! *)
      val adjLists = Array.array (n, [] : int list)
      fun scanIncidences gIdx =
        if gIdx >= gOrd then ()
        else
          let
            fun pairI ti =
              if ti >= r then ()
              else
                let
                  val ei = Array.sub (Array.sub (cosetOf, ti), gIdx)
                  fun pairJ tj =
                    if tj >= r then ()
                    else
                      let val ej = Array.sub (Array.sub (cosetOf, tj), gIdx)
                      in
                        Array.update (adjLists, ei - 1, ej :: Array.sub (adjLists, ei - 1));
                        Array.update (adjLists, ej - 1, ei :: Array.sub (adjLists, ej - 1));
                        pairJ (tj + 1)
                      end
                in
                  pairJ (ti + 1);
                  pairI (ti + 1)
                end
          in
            pairI 0;
            scanIncidences (gIdx + 1)
          end
      val () = scanIncidences 0
      val adj =
        Vector.tabulate (n, fn i => Vector.fromList (sortUniqueInts (Array.sub (adjLists, i))))
    in
      Geom {
        rank = r,
        numElements = n,
        typeOf = typeOfVec,
        byType = byType,
        adj = adj
      }
    end

  (* ---- Inspection and flags ---- *)

  fun rank (Geom r : t) : int = #rank r
  fun numElements (Geom r : t) : int = #numElements r

  fun typeOf (g as Geom r : t, e : element) : elem_type =
    (validateElement ("IncidenceGeom.typeOf", g, e);
     Vector.sub (#typeOf r, e - 1))

  fun elementsOfType (g as Geom r : t, ty : elem_type) : element list =
    (validateType ("IncidenceGeom.elementsOfType", g, ty);
     Vector.foldr (op ::) [] (Vector.sub (#byType r, ty - 1)))

  fun isIncidentRaw (Geom r : t, e1 : element, e2 : element) : bool =
    e1 = e2 orelse vecMemberSorted (Vector.sub (#adj r, e1 - 1), e2)

  fun isIncident (g : t, e1 : element, e2 : element) : bool =
    (validateElement ("IncidenceGeom.isIncident", g, e1);
     validateElement ("IncidenceGeom.isIncident", g, e2);
     isIncidentRaw (g, e1, e2))

  fun incidenceMatrix (g as Geom r : t, ty1 : elem_type, ty2 : elem_type) : IntMat.t =
    (validateType ("IncidenceGeom.incidenceMatrix", g, ty1);
     validateType ("IncidenceGeom.incidenceMatrix", g, ty2);
     let
       val v1 = Vector.sub (#byType r, ty1 - 1)
       val v2 = Vector.sub (#byType r, ty2 - 1)
       val n1 = Vector.length v1
       val n2 = Vector.length v2
     in
       IntMat.tabulate (n1, n2, fn (i, j) =>
         if isIncidentRaw (g, Vector.sub (v1, i), Vector.sub (v2, j)) then z1 else z0)
     end)

  fun isFlag (g as Geom r : t, elems : element list) : bool =
    let
      val n = #numElements r
      val rk = #rank r
      val seenType = Array.array (rk, false)
      fun checkAll ([], seenElems) = true
        | checkAll (e :: rest, seenElems) =
            if e < 1 orelse e > n then false
            else
              let val ty = Vector.sub (#typeOf r, e - 1)
              in
                if Array.sub (seenType, ty - 1) then false
                else if not (List.all (fn prev => isIncidentRaw (g, prev, e)) seenElems) then false
                else
                  (Array.update (seenType, ty - 1, true);
                   checkAll (rest, e :: seenElems))
              end
    in
      checkAll (elems, [])
    end

  fun isChamber (g as Geom r : t, elems : element list) : bool =
    List.length elems = #rank r andalso isFlag (g, elems)

  fun cotype (g as Geom r : t, fl : flag) : elem_type list =
    if not (isFlag (g, fl)) then
      MathError.raiseError (MathError.Domain, "IncidenceGeom.cotype", "input is not a valid flag")
    else
      let
        val rk = #rank r
        val present = Array.array (rk, false)
        val () = List.app (fn e => Array.update (present, Vector.sub (#typeOf r, e - 1) - 1, true)) fl
        fun collect (ty, acc) =
          if ty < 1 then acc
          else if Array.sub (present, ty - 1) then collect (ty - 1, acc)
          else collect (ty - 1, ty :: acc)
      in
        collect (rk, [])
      end

  (* ---- Residue and truncation ---- *)

  fun induceSubset (Geom r : t, keepTypesSorted : elem_type list, keepElemsSorted : element list) : t =
    let
      val newRank = List.length keepTypesSorted
      val oldRank = #rank r
      val oldN = #numElements r
      val typeMap = Array.array (oldRank, 0)
      fun fillTypes (_, []) = ()
        | fillTypes (k, ty :: rest) = (Array.update (typeMap, ty - 1, k); fillTypes (k + 1, rest))
      val () = fillTypes (1, keepTypesSorted)
      val elemMap = Array.array (oldN, 0)
      fun fillElems (_, []) = ()
        | fillElems (k, e :: rest) = (Array.update (elemMap, e - 1, k); fillElems (k + 1, rest))
      val () = fillElems (1, keepElemsSorted)
      val newN = List.length keepElemsSorted
      val keepVec = Vector.fromList keepElemsSorted
      val newTypeOf =
        Vector.tabulate (newN, fn i =>
          let val oldE = Vector.sub (keepVec, i)
          in Array.sub (typeMap, Vector.sub (#typeOf r, oldE - 1) - 1) end)
      val byTypeLists = Array.array (newRank, [] : int list)
      val () =
        Vector.appi (fn (i, ty) =>
          Array.update (byTypeLists, ty - 1, (i + 1) :: Array.sub (byTypeLists, ty - 1))) newTypeOf
      val newByType =
        Vector.tabulate (newRank, fn ti => Vector.fromList (List.rev (Array.sub (byTypeLists, ti))))
      val newAdj =
        Vector.tabulate (newN, fn i =>
          let
            val oldE = Vector.sub (keepVec, i)
            val oldNbrs = Vector.sub (#adj r, oldE - 1)
            val mapped =
              Vector.foldr (fn (nb, acc) =>
                let val ne = Array.sub (elemMap, nb - 1)
                in if ne > 0 then ne :: acc else acc end) [] oldNbrs
          in
            Vector.fromList mapped
          end)
    in
      Geom {
        rank = newRank,
        numElements = newN,
        typeOf = newTypeOf,
        byType = newByType,
        adj = newAdj
      }
    end

  fun residue (g as Geom r : t, fl : flag) : t =
    if not (isFlag (g, fl)) then
      MathError.raiseError (MathError.Domain, "IncidenceGeom.residue", "input is not a valid flag")
    else
      let
        val cot = cotype (g, fl)
        val inCot = Array.array (#rank r, false)
        val () = List.app (fn ty => Array.update (inCot, ty - 1, true)) cot
        val n = #numElements r
        fun collect (e, acc) =
          if e < 1 then acc
          else if Array.sub (inCot, Vector.sub (#typeOf r, e - 1) - 1)
                  andalso List.all (fn f => isIncidentRaw (g, e, f)) fl
          then collect (e - 1, e :: acc)
          else collect (e - 1, acc)
      in
        induceSubset (g, cot, collect (n, []))
      end

  fun truncation (g as Geom r : t, keepTypes : elem_type list) : t =
    let
      val oper = "IncidenceGeom.truncation"
      val () = List.app (fn ty => validateType (oper, g, ty)) keepTypes
      val kept = sortUniqueInts keepTypes
      val inKept = Array.array (#rank r, false)
      val () = List.app (fn ty => Array.update (inKept, ty - 1, true)) kept
      val n = #numElements r
      fun collect (e, acc) =
        if e < 1 then acc
        else if Array.sub (inKept, Vector.sub (#typeOf r, e - 1) - 1) then collect (e - 1, e :: acc)
        else collect (e - 1, acc)
    in
      induceSubset (g, kept, collect (n, []))
    end

  (* ---- Common neighbors of a flag restricted to a given type ---- *)

  fun commonOfType (Geom r : t, fl : element list, ty : elem_type) : int vector =
    let
      val base = Vector.sub (#byType r, ty - 1)
    in
      List.foldl (fn (e, cur) =>
        if Vector.length cur = 0 then cur
        else intersectSortedVecs (cur, Vector.sub (#adj r, e - 1))) base fl
    end

  (* ---- Chambers enumeration ---- *)

  fun chambers (g as Geom r : t) : flag list =
    let
      val rk = #rank r
    in
      if rk = 0 then [[]]
      else
        let
          val limit = Int.min (maxChamberCount, #maxIters MathBudget.default)
          val count = ref 0
          val acc = ref ([] : flag list)
          fun dfs (ty : int, chosen : element list) =
            if ty > rk then
              let val nextCnt = !count + 1
              in
                if nextCnt > limit then
                  MathError.raiseError
                    (MathError.Budget, "IncidenceGeom.chambers",
                     "chamber count exceeds budget (" ^ Int.toString limit ^ ")")
                else
                  (count := nextCnt;
                   acc := ListSort.sort Int.compare chosen :: !acc)
              end
            else
              let
                val cands = commonOfType (g, chosen, ty)
                val len = Vector.length cands
                fun loop i =
                  if i >= len then ()
                  else (dfs (ty + 1, Vector.sub (cands, i) :: chosen); loop (i + 1))
              in
                loop 0
              end
          val () = dfs (1, [])
        in
          ListSort.sort cmpIntList (!acc)
        end
    end

  (* ---- Thin / Firm / Thick ---- *)

  (* Check that every flag of size < rank extends to a chamber AND every corank-1 flag
     lies in `pred(count)` chambers. *)
  fun checkChamberMultiplicity (g as Geom r : t, pred : int -> bool) : bool =
    let
      val rk = #rank r
    in
      if rk = 0 then true
      else if #numElements r = 0 then false
      else
        let
          (* Check every corank-1 flag of cotype {missingTy} has pred(|extensions|) = true,
             and every partial flag extends to a chamber. *)
          val allTypes = List.tabulate (rk, fn i => i + 1)
          fun checkCorank1 (missingTy : elem_type) : bool =
            let
              val chosenTypes = List.filter (fn ty => ty <> missingTy) allTypes
              fun walk ([], fl) =
                    pred (Vector.length (commonOfType (g, fl, missingTy)))
                | walk (ty :: rest, fl) =
                    let
                      val cands = commonOfType (g, fl, ty)
                      val len = Vector.length cands
                      fun loop i =
                        if i >= len then true
                        else walk (rest, Vector.sub (cands, i) :: fl) andalso loop (i + 1)
                    in
                      loop 0
                    end
            in
              walk (chosenTypes, [])
            end
          (* Also ensure every flag of size < rank lies in at least one chamber (no dead-end elements/flags). *)
          fun hasExtension (remTypes : elem_type list, fl : element list) : bool =
            case remTypes of
              [] => true
            | ty :: rest =>
                let
                  val cands = commonOfType (g, fl, ty)
                  val len = Vector.length cands
                  fun loop i =
                    if i >= len then false
                    else hasExtension (rest, Vector.sub (cands, i) :: fl) orelse loop (i + 1)
                in
                  loop 0
                end
          fun checkAllFlagsExtend (nextTy : int, fl : element list, skipped : elem_type list) : bool =
            if nextTy > rk then
              if List.null skipped then true
              else hasExtension (List.rev skipped, fl)
            else
              (* Branch 1: skip nextTy (leaves it in cotype) *)
              let
                val okSkip = checkAllFlagsExtend (nextTy + 1, fl, nextTy :: skipped)
              in
                if not okSkip then false
                else
                  (* Branch 2: pick an element of nextTy *)
                  let
                    val cands = commonOfType (g, fl, nextTy)
                    val len = Vector.length cands
                    fun loop i =
                      if i >= len then true
                      else
                        checkAllFlagsExtend (nextTy + 1, Vector.sub (cands, i) :: fl, skipped)
                        andalso loop (i + 1)
                  in
                    loop 0
                  end
              end
          (* Verify non-empty types first *)
          val allTypesNonEmpty =
            Vector.all (fn v => Vector.length v > 0) (#byType r)
        in
          allTypesNonEmpty
          andalso List.all checkCorank1 allTypes
          andalso checkAllFlagsExtend (1, [], [])
        end
    end

  fun isThin (g : t) : bool = checkChamberMultiplicity (g, fn c => c = 2)
  fun isFirm (g : t) : bool = checkChamberMultiplicity (g, fn c => c >= 2)
  fun isThick (g : t) : bool = checkChamberMultiplicity (g, fn c => c >= 3)

  (* ---- Connectivity and Residual Connectedness ---- *)

  fun isConnected (Geom r : t) : bool =
    let
      val n = #numElements r
    in
      if n = 0 then false
      else if n = 1 then true
      else
        let
          val adj = #adj r
          val visited = Array.array (n, false)
          val () = Array.update (visited, 0, true)
          val seenCnt = ref 1
          fun bfs q =
            case Queue.dequeue q of
              NONE => ()
            | SOME (u0, rest) =>
                let
                  val q' =
                    Vector.foldl (fn (nb, accQ) =>
                      let val nb0 = nb - 1
                      in
                        if Array.sub (visited, nb0) then accQ
                        else
                          (Array.update (visited, nb0, true);
                           seenCnt := !seenCnt + 1;
                           Queue.enqueue (accQ, nb0))
                      end) rest (Vector.sub (adj, u0))
                in
                  bfs q'
                end
          val () = bfs (Queue.enqueue (Queue.empty, 0))
        in
          !seenCnt = n
        end
    end

  fun isResiduallyConnected (g as Geom r : t) : bool =
    let
      val rk = #rank r
    in
      if rk = 0 then true
      else if rk = 1 then #numElements r >= 1
      else
        let
          (* Check every flag F with corank >= 1:
             - corank = 1: Gamma_F is nonempty (at least 1 element of the missing type)
             - corank >= 2: Gamma_F is nonempty and connected *)
          fun walk (nextTy : int, fl : element list, cotypeCount : int, missingTy : elem_type) : bool =
            if nextTy > rk then
              if cotypeCount = 0 then true
              else if cotypeCount = 1 then
                Vector.length (commonOfType (g, fl, missingTy)) >= 1
              else
                let val res = residue (g, fl)
                in isConnected res end
            else
              (* Option A: leave nextTy in cotype *)
              let
                val okLeave = walk (nextTy + 1, fl, cotypeCount + 1, nextTy)
              in
                if not okLeave then false
                else if cotypeCount + (rk - nextTy) < 1 then
                  (* Choosing nextTy would leave corank 0, which needs no check *)
                  true
                else
                  let
                    val cands = commonOfType (g, fl, nextTy)
                    val len = Vector.length cands
                    fun loop i =
                      if i >= len then true
                      else
                        walk (nextTy + 1, Vector.sub (cands, i) :: fl, cotypeCount, missingTy)
                        andalso loop (i + 1)
                  in
                    loop 0
                  end
              end
        in
          walk (1, [], 0, 0)
        end
    end

  (* ---- Buekenhout Diagram: Orders, Gonalities, and Diameters ---- *)

  (* Compute (gonality, diameter1, diameter2) on a rank-2 incidence geometry. *)
  fun rank2Invariants (Geom r : t) : int option * int option * int option =
    let
      val n = #numElements r
      val pVec = Vector.sub (#byType r, 0)
      val lVec = Vector.sub (#byType r, 1)
      val adj = #adj r
    in
      if n = 0 then (NONE, NONE, NONE)
      else
        let
          val bestGirth = ref ~1
          val disconnected = ref false
          val maxD1 = ref 0
          val maxD2 = ref 0
          val dist = Array.array (n, ~1)
          val parent = Array.array (n, ~1)
          fun bfsFrom (src0 : int, isType1 : bool) =
            let
              val () = Array.modify (fn _ => ~1) dist
              val () = Array.modify (fn _ => ~1) parent
              val () = Array.update (dist, src0, 0)
              val visited = ref 1
              val ecc = ref 0
              fun loop q =
                case Queue.dequeue q of
                  NONE => ()
                | SOME (u0, rest) =>
                    let
                      val du = Array.sub (dist, u0)
                      val pu = Array.sub (parent, u0)
                      val q' =
                        Vector.foldl (fn (nb, accQ) =>
                          let
                            val nb0 = nb - 1
                            val dnb = Array.sub (dist, nb0)
                          in
                            if dnb < 0 then
                              (Array.update (dist, nb0, du + 1);
                               Array.update (parent, nb0, u0);
                               visited := !visited + 1;
                               if du + 1 > !ecc then ecc := du + 1 else ();
                               Queue.enqueue (accQ, nb0))
                            else if nb0 <> pu then
                              let val cycLen = du + dnb + 1
                              in
                                if !bestGirth < 0 orelse cycLen < !bestGirth then
                                  bestGirth := cycLen
                                else ();
                                accQ
                              end
                            else accQ
                          end) rest (Vector.sub (adj, u0))
                    in
                      loop q'
                    end
              val () = loop (Queue.enqueue (Queue.empty, src0))
            in
              if !visited < n then disconnected := true
              else if isType1 then
                (if !ecc > !maxD1 then maxD1 := !ecc else ())
              else
                (if !ecc > !maxD2 then maxD2 := !ecc else ())
            end
          val () = Vector.app (fn e => bfsFrom (e - 1, true)) pVec
          val () = Vector.app (fn e => bfsFrom (e - 1, false)) lVec
          val gonOpt = if !bestGirth < 0 then NONE else SOME (!bestGirth div 2)
          val d1Opt = if !disconnected orelse Vector.length pVec = 0 then NONE else SOME (!maxD1)
          val d2Opt = if !disconnected orelse Vector.length lVec = 0 then NONE else SOME (!maxD2)
        in
          (gonOpt, d1Opt, d2Opt)
        end
    end

  fun minGon (a : int option, b : int option) : int option =
    case (a, b) of
      (NONE, x) => x
    | (x, NONE) => x
    | (SOME x, SOME y) => SOME (Int.min (x, y))

  fun maxDiam (a : int option, b : int option) : int option =
    case (a, b) of
      (SOME x, SOME y) => SOME (Int.max (x, y))
    | _ => NONE

  fun diagram (g as Geom r : t) : diagram =
    let
      val rk = #rank r
      val allTypes = List.tabulate (rk, fn i => i + 1)
      (* Uniform order s_i = |extensions| - 1 across all flags of cotype {i} *)
      fun typeOrder (ty : elem_type) : int option =
        let
          val otherTypes = List.filter (fn t0 => t0 <> ty) allTypes
          val sawAny = ref false
          val uniformVal : int option ref = ref NONE
          val nonUniform = ref false
          fun walk ([], fl) =
                let val c = Vector.length (commonOfType (g, fl, ty))
                in
                  sawAny := true;
                  if c < 1 then nonUniform := true
                  else
                    case !uniformVal of
                      NONE => uniformVal := SOME (c - 1)
                    | SOME prev => if prev <> c - 1 then nonUniform := true else ()
                end
            | walk (t0 :: rest, fl) =
                if !nonUniform then ()
                else
                  let
                    val cands = commonOfType (g, fl, t0)
                    val len = Vector.length cands
                    fun loop i =
                      if i >= len orelse !nonUniform then ()
                      else (walk (rest, Vector.sub (cands, i) :: fl); loop (i + 1))
                  in
                    loop 0
                  end
          val () = walk (otherTypes, [])
        in
          if not (!sawAny) orelse !nonUniform then NONE else !uniformVal
        end
      val orders = Vector.tabulate (rk, fn i => typeOrder (i + 1))
      (* Pairwise rank-2 residue invariants over all flags F of cotype {i, j} *)
      fun pairEntry (ty1 : elem_type, ty2 : elem_type) : gonality_entry =
        let
          val otherTypes = List.filter (fn t0 => t0 <> ty1 andalso t0 <> ty2) allTypes
          val sawAny = ref false
          val gAcc : int option ref = ref NONE
          val d1Acc : int option ref = ref (SOME 0)
          val d2Acc : int option ref = ref (SOME 0)
          fun walk ([], fl) =
                let
                  val res = residue (g, fl)
                  val (go, d1o, d2o) = rank2Invariants res
                in
                  sawAny := true;
                  gAcc := minGon (!gAcc, go);
                  d1Acc := maxDiam (!d1Acc, d1o);
                  d2Acc := maxDiam (!d2Acc, d2o)
                end
            | walk (t0 :: rest, fl) =
                let
                  val cands = commonOfType (g, fl, t0)
                  val len = Vector.length cands
                  fun loop i =
                    if i >= len then ()
                    else (walk (rest, Vector.sub (cands, i) :: fl); loop (i + 1))
                in
                  loop 0
                end
          val () = walk (otherTypes, [])
        in
          if not (!sawAny) then
            {type1 = ty1, type2 = ty2, gonality = NONE, diameter1 = NONE, diameter2 = NONE}
          else
            {type1 = ty1, type2 = ty2, gonality = !gAcc, diameter1 = !d1Acc, diameter2 = !d2Acc}
        end
      fun buildEdges (i, j, acc) =
        if i > rk then List.rev acc
        else if j > rk then buildEdges (i + 1, i + 2, acc)
        else buildEdges (i, j + 1, pairEntry (i, j) :: acc)
    in
      {
        rank = rk,
        orders = orders,
        edges = buildEdges (1, 2, [])
      }
    end

  (* ---- Automorphism group, correlation group, isomorphism, flag transitivity ---- *)

  fun orbitsFromRepVector (n : int, repVec : int vector) : int list list =
    let
      fun go (i, mp) =
        if i >= n then mp
        else
          let
            val rep = Vector.sub (repVec, i)
            val cur = case IntMap.find (mp, rep) of NONE => [] | SOME xs => xs
          in
            go (i + 1, IntMap.insert (mp, rep, (i + 1) :: cur))
          end
      val mp = go (0, IntMap.empty)
      val orbs = List.map (fn (_, xs) => List.rev xs) (IntMap.toList mp)
    in
      ListSort.sort cmpIntList orbs
    end

  fun buildIncidenceGraph (Geom r : t) : GraphCsr.t =
    let
      val n = #numElements r
      val adj = #adj r
      fun collect (u0, acc) =
        if u0 >= n then acc
        else
          let
            val u = u0 + 1
            val acc' =
              Vector.foldl (fn (v, a) => if v > u then (u0, v - 1) :: a else a)
                acc (Vector.sub (adj, u0))
          in
            collect (u0 + 1, acc')
          end
    in
      GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = n,
        edges = collect (0, [])
      }
    end

  fun runNauty (oper : string, csr : GraphCsr.t, colors : int vector) : GraphIso.nauty_result =
    GraphIso.canonicalNauty
      {limits = GraphLimits.defaultLimits, nodeColors = SOME colors}
      (GraphCsr.fullView csr)
    handle GraphError.GraphError {message, ...} =>
      MathError.raiseError (MathError.Budget, oper, message)

  fun automorphismGroup (g as Geom r : t) : aut_group =
    let
      val n = #numElements r
    in
      if n = 0 then
        {generators = [], order = z1, orbits = []}
      else
        let
          val csr = buildIncidenceGraph g
          val res = runNauty ("IncidenceGeom.automorphismGroup", csr, #typeOf r)
          val gens =
            List.map (fn p =>
              Perm.fromImages (Vector.tabulate (n, fn i => Vector.sub (p, i) + 1)))
              (#generators res)
        in
          {
            generators = gens,
            order = #groupSize res,
            orbits = orbitsFromRepVector (n, #orbits res)
          }
        end
    end

  (* Correlation group: elements (color 0) connected to one color-1 vertex per non-empty type.
     Because every non-empty type vertex has >= 1 element neighbor and every element has a
     unique type neighbor, Aut(G_corr) acts faithfully on elements 1..n as Cor(g). *)
  fun correlationGroup (Geom r : t) : aut_group =
    let
      val n = #numElements r
    in
      if n = 0 then
        {generators = [], order = z1, orbits = []}
      else
        let
          val rk = #rank r
          val byType = #byType r
          val typeSlot = Array.array (rk, ~1)
          fun assignSlots (ti, nxt) =
            if ti >= rk then nxt
            else if Vector.length (Vector.sub (byType, ti)) > 0 then
              (Array.update (typeSlot, ti, nxt); assignSlots (ti + 1, nxt + 1))
            else assignSlots (ti + 1, nxt)
          val numNonEmpty = assignSlots (0, 0)
          val adj = #adj r
          val typeOfV = #typeOf r
          fun collectInc (u0, acc) =
            if u0 >= n then acc
            else
              let
                val u = u0 + 1
                val tyNode = n + Array.sub (typeSlot, Vector.sub (typeOfV, u0) - 1)
                val acc0 = (u0, tyNode) :: acc
                val acc1 =
                  Vector.foldl (fn (v, a) => if v > u then (u0, v - 1) :: a else a)
                    acc0 (Vector.sub (adj, u0))
              in
                collectInc (u0 + 1, acc1)
              end
          val csr =
            GraphCsr.fromEdgesUnweighted {
              direction = GraphCsr.Undirected,
              nodeCount = n + numNonEmpty,
              edges = collectInc (0, [])
            }
          val colors = Vector.tabulate (n + numNonEmpty, fn i => if i < n then 0 else 1)
          val res = runNauty ("IncidenceGeom.correlationGroup", csr, colors)
          val gens =
            List.map (fn p =>
              Perm.fromImages (Vector.tabulate (n, fn i => Vector.sub (p, i) + 1)))
              (#generators res)
        in
          {
            generators = gens,
            order = #groupSize res,
            orbits = orbitsFromRepVector (n, #orbits res)
          }
        end
    end

  fun isFlagTransitive (g as Geom r : t) : bool =
    let
      val rk = #rank r
    in
      if rk = 0 then true
      else
        let
          val chs = chambers g
          val numCh = List.length chs
        in
          if numCh = 0 then false
          else if numCh = 1 then true
          else
            let
              val aut = automorphismGroup g
              val numChInf = IntInf.fromInt numCh
            in
              if IntInf.< (#order aut, numChInf)
                 orelse IntInf.rem (#order aut, numChInf) <> z0
              then false
              else
                let
                  val gens = #generators aut
                  val c0 = List.hd chs
                  (* Represent chamber as elements ordered by type 1..rk for O(rk) generator action *)
                  fun byTypeOrder (ch : flag) : int list =
                    let
                      val arr = Array.array (rk, 0)
                      val () =
                        List.app (fn e => Array.update (arr, Vector.sub (#typeOf r, e - 1) - 1, e)) ch
                    in
                      List.tabulate (rk, fn i => Array.sub (arr, i))
                    end
                  val start = byTypeOrder c0
                  fun bfs (q, seen, cnt) =
                    case Queue.dequeue q of
                      NONE => cnt
                    | SOME (cur, rest) =>
                        let
                          val (q', seen', cnt') =
                            List.foldl (fn (gen, (qa, sa, ca)) =>
                              let val nxt = List.map (fn e => Perm.apply (gen, e)) cur
                              in
                                if FlagSet.member (sa, nxt) then (qa, sa, ca)
                                else (Queue.enqueue (qa, nxt), FlagSet.add (sa, nxt), ca + 1)
                              end) (rest, seen, cnt) gens
                        in
                          if cnt' = numCh then cnt' else bfs (q', seen', cnt')
                        end
                  val orbSize = bfs (Queue.enqueue (Queue.empty, start), FlagSet.singleton start, 1)
                in
                  orbSize = numCh
                end
            end
        end
    end

  fun isIsomorphic (g1 as Geom r1 : t, g2 as Geom r2 : t) : Perm.t option =
    if #rank r1 <> #rank r2 orelse #numElements r1 <> #numElements r2 then NONE
    else
      let
        val rk = #rank r1
        val n = #numElements r1
        fun sameTypeCounts ti =
          if ti >= rk then true
          else
            Vector.length (Vector.sub (#byType r1, ti))
            = Vector.length (Vector.sub (#byType r2, ti))
            andalso sameTypeCounts (ti + 1)
      in
        if not (sameTypeCounts 0) then NONE
        else if n = 0 then SOME (Perm.identity 0)
        else
          let
            val res1 = runNauty ("IncidenceGeom.isIsomorphic", buildIncidenceGraph g1, #typeOf r1)
            val res2 = runNauty ("IncidenceGeom.isIsomorphic", buildIncidenceGraph g2, #typeOf r2)
            val ord1 = #canonicalOrder res1
            val ord2 = #canonicalOrder res2
            val img = Array.array (n, 0)
            fun fill pos =
              if pos >= n then ()
              else
                (Array.update (img, Vector.sub (ord1, pos), Vector.sub (ord2, pos) + 1);
                 fill (pos + 1))
            val () = fill 0
            val perm = Perm.fromImages (Array.vector img)
            (* Verify type preservation and exact incidence preservation *)
            fun verifyElem u =
              if u > n then true
              else
                let
                  val v = Perm.apply (perm, u)
                  val tyOk = Vector.sub (#typeOf r1, u - 1) = Vector.sub (#typeOf r2, v - 1)
                  val adj1 = Vector.sub (#adj r1, u - 1)
                  val adj2 = Vector.sub (#adj r2, v - 1)
                  val degOk = Vector.length adj1 = Vector.length adj2
                  val nbrsOk =
                    degOk
                    andalso Vector.all (fn nb => vecMemberSorted (adj2, Perm.apply (perm, nb))) adj1
                in
                  tyOk andalso nbrsOk andalso verifyElem (u + 1)
                end
          in
            if verifyElem 1 then SOME perm else NONE
          end
      end
end
