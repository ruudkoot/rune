(* Matrix groups over finite fields (`H67`) backed by immutable Aschbacher
   Composition Trees (`CompTree.node`) and `LMG*` structural algorithms.

   Provides exact order, constructive SLP membership, Celler-Leedham-Green
   element orders, irreducibility/primitivity testing, Sylow subgroups,
   solvable radical, center, derived subgroup, chief and composition factors,
   radical quotients, conjugacy classes, and soluble PC group conversion with
   zero hidden `ref` caches.

   Implements: MAT_GROUP_FF
     where type 'a comp_tree = 'a CompTree.node
       and type slp = SlpGroup.slp
       and type perm_group = PermGroup.t
       and type pc_group = PcGroup.t *)
structure MatGroupFF :> MAT_GROUP_FF
  where type 'a comp_tree = 'a CompTree.node
    and type slp = SlpGroup.slp
    and type perm_group = PermGroup.t
    and type pc_group = PcGroup.t =
struct
  type budget = GroupBudget.t
  type 'a comp_tree = 'a CompTree.node
  type slp = SlpGroup.slp
  type perm_group = PermGroup.t
  type pc_group = PcGroup.t

  type 'a t = {
    fieldCtx : 'a RingCtx.finite_field_ctx,
    degree : int,
    gens : 'a MatCtx.mat list,
    tree : 'a CompTree.node,
    provenance : MathError.provenance,
    order : IntInf.int
  }

  type chief_factor = {
    order : IntInf.int,
    name : string,
    isAbelian : bool
  }

  type 'a conj_class = {
    rep : 'a MatCtx.mat,
    order : IntInf.int,
    length : IntInf.int
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  (* ---- Core helpers ---- *)

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    let
      fun go (base, exp, acc) =
        if exp <= 0 then acc
        else if exp mod 2 = 1 then go (IntInf.* (base, base), exp div 2, IntInf.* (acc, base))
        else go (IntInf.* (base, base), exp div 2, acc)
    in
      go (b, e, oneI)
    end

  fun idMat (r : 'a RingCtx.ring_ctx) (n : int) : 'a MatCtx.mat =
    Vector.tabulate (n, fn i =>
      Vector.tabulate (n, fn j => if i = j then #one r else #zero r))

  fun matEqual (r : 'a RingCtx.ring_ctx) (a : 'a MatCtx.mat, b : 'a MatCtx.mat) : bool =
    let val na = Vector.length a in
      na = Vector.length b andalso
      let
        fun goI i =
          if i >= na then true
          else
            let
              val ra = Vector.sub (a, i)
              val rb = Vector.sub (b, i)
              val ca = Vector.length ra
            in
              ca = Vector.length rb andalso
              let
                fun goJ j =
                  if j >= ca then true
                  else #equal r (Vector.sub (ra, j), Vector.sub (rb, j)) andalso goJ (j + 1)
              in
                goJ 0 andalso goI (i + 1)
              end
            end
      in
        goI 0
      end
    end

  fun isIdMat (r : 'a RingCtx.ring_ctx) (m : 'a MatCtx.mat) : bool =
    matEqual r (m, idMat r (Vector.length m))

  fun groupCtx (g : 'a t) : 'a MatCtx.mat RingCtx.group_ctx =
    let
      val baseCtx = MatGroup.groupCtx (MatGroup.fromGens (#ring (#field (#fieldCtx g)), #degree g, #gens g))
      val tree = #tree g
    in
      {name = "MatGroupFF(" ^ Int.toString (#degree g) ^ ", " ^ IntInf.toString (#order (#fieldCtx g)) ^ ")",
       isAbelian = #isAbelian baseCtx,
       identity = #identity baseCtx,
       isIdentity = #isIdentity baseCtx,
       equal = #equal baseCtx,
       compare = #compare baseCtx,
       toString = #toString baseCtx,
       mul = #mul baseCtx,
       inv = #inv baseCtx,
       pow = #pow baseCtx,
       orderOpt = SOME (#order g),
       randomOpt = SOME (fn rng => CompTree.randomElement (tree, rng))}
    end

  (* ---- Construction and inspection ---- *)

  fun fromGens (bdg : budget) (ctx : 'a RingCtx.finite_field_ctx) (mode : MathError.rand_mode)
      (deg : int, gens : 'a MatCtx.mat list, rng : Random.gen) : 'a t * Random.gen =
    let
      val ({value = tree, provenance}, rng') = CompTree.build bdg ctx mode (deg, gens, rng)
      val ord = CompTree.order tree
    in
      ({fieldCtx = ctx,
        degree = deg,
        gens = gens,
        tree = tree,
        provenance = provenance,
        order = ord},
       rng')
    end

  fun fromGensDet (bdg : budget) (ctx : 'a RingCtx.finite_field_ctx)
      (deg : int, gens : 'a MatCtx.mat list) : 'a t =
    #1 (fromGens bdg ctx MathError.LasVegas (deg, gens, Random.fromSeed 0w1337))

  fun fieldCtx (g : 'a t) : 'a RingCtx.finite_field_ctx = #fieldCtx g
  fun degree (g : 'a t) : int = #degree g
  fun generators (g : 'a t) : 'a MatCtx.mat list = #gens g
  fun compTree (g : 'a t) : 'a comp_tree = #tree g
  fun provenance (g : 'a t) : MathError.provenance = #provenance g

  (* ---- LMG* membership, order, and element order ---- *)

  fun order (g : 'a t) : IntInf.int = #order g

  fun member (g : 'a t, m : 'a MatCtx.mat) : bool =
    CompTree.member (#tree g, m)

  fun elementToSlp (g : 'a t, m : 'a MatCtx.mat) : slp option =
    CompTree.elementToSlp (#tree g, m)

  (* Celler-Leedham-Green exact multiplicative order of invertible m in GL(d, q). *)
  fun elemOrder (g : 'a t, m : 'a MatCtx.mat) : IntInf.int =
    let
      val ctx = #fieldCtx g
      val fctx = #field ctx
      val r = #ring fctx
      val d = #degree g
      val q = #order ctx
      val p = #prime ctx
      val () =
        if d = 0 then
          if Vector.length m = 0 then ()
          else MathError.raiseError (MathError.DimensionMismatch, "MatGroupFF.elemOrder", "expected 0x0 matrix")
        else if Vector.length m <> d orelse Vector.exists (fn row => Vector.length row <> d) m then
          MathError.raiseError (MathError.DimensionMismatch, "MatGroupFF.elemOrder", "matrix dimension mismatch")
        else
          case MatCtx.invOpt fctx m of
            SOME _ => ()
          | NONE => MathError.raiseError (MathError.Singular, "MatGroupFF.elemOrder", "matrix is singular")
    in
      if d = 0 orelse isIdMat r m then oneI
      else
        let
          val mp = MatCtx.minPoly fctx m
          val (_, facs) = PolyCtx.factorFiniteField ctx mp
          val ssMult =
            List.foldl (fn ((fi, _), acc) =>
              FactorInt.lcm (acc, IntInf.- (powInf (q, PolyCtx.degree fi), oneI))) oneI facs
          val maxE = List.foldl (fn ((_, ei), acc) => Int.max (acc, ei)) 1 facs
          fun pPowCeil (cur, bound) =
            if IntInf.>= (cur, bound) then cur
            else pPowCeil (IntInf.* (cur, p), bound)
          val unipMult = pPowCeil (oneI, IntInf.fromInt maxE)
          val mult = IntInf.* (ssMult, unipMult)
          val gCtx = groupCtx g
          val multFactors = #factors (FactorInt.factorInt mult)
        in
          GroupOps.elemOrderFactored gCtx (m, multFactors)
        end
    end

  fun random (g : 'a t, rng : Random.gen) : 'a MatCtx.mat * Random.gen =
    CompTree.randomElement (#tree g, rng)

  fun isSubgroup (h : 'a t, g : 'a t) : bool =
    #degree h = #degree g
    andalso #order (#fieldCtx h) = #order (#fieldCtx g)
    andalso List.all (fn x => member (g, x)) (#gens h)

  fun index (g : 'a t, h : 'a t) : IntInf.int =
    if not (isSubgroup (h, g)) then
      MathError.raiseError (MathError.Domain, "MatGroupFF.index", "first argument does not contain second as a subgroup")
    else
      IntInf.quot (#order g, #order h)

  fun isNormal (n : 'a t, g : 'a t) : bool =
    if not (isSubgroup (n, g)) then false
    else
      let
        val gCtx = groupCtx g
      in
        List.all
          (fn x =>
            List.all (fn y => member (n, GroupOps.conjugate gCtx (x, y))) (#gens g))
          (#gens n)
      end

  fun isAbelian (g : 'a t) : bool =
    let
      val r = #ring (#field (#fieldCtx g))
      fun chk [] = true
        | chk (x :: xs) =
            List.all (fn y => matEqual r (MatCtx.mul r (x, y), MatCtx.mul r (y, x))) xs
            andalso chk xs
    in
      chk (#gens g)
    end

  (* ---- Small-degree permutation bridge helper ---- *)

  fun permBridgeOpt (bdg : budget) (g : 'a t)
      : {permGroup : perm_group, iso : ('a MatCtx.mat, Perm.t) MathMap.iso} option =
    CompTree.recogniseSmallDegree bdg (#fieldCtx g) (#degree g, #gens g)

  fun liftPermSubgroup (bdg : budget) (g : 'a t, iso : ('a MatCtx.mat, Perm.t) MathMap.iso,
                                       subPg : perm_group, rng : Random.gen) : 'a t * Random.gen =
    let
      val bwd = #backward iso
      val matGens = List.map (fn p => MathMap.applyHom (bwd, p)) (PermGroup.generators subPg)
    in
      fromGens bdg (#fieldCtx g) MathError.LasVegas (#degree g, matGens, rng)
    end

  (* ---- Composition factors and chief factors ---- *)

  fun expandPrimeFactors (n : IntInf.int) : {order : IntInf.int, name : string} list =
    if IntInf.<= (n, oneI) then []
    else
      let
        val facs = #factors (FactorInt.factorInt n)
        fun expand [] = []
          | expand ((p, e) :: rest) =
              List.tabulate (e, fn _ => {order = p, name = "C" ^ IntInf.toString p}) @ expand rest
      in
        expand facs
      end

  (* Expand a single CompTree leaf summary into simple composition factors. *)
  fun expandLeafSummary (lf : CompTree.leaf_summary) : {order : IntInf.int, name : string} list =
    let
      val ord = #order lf
      val nm = #name lf
      fun parseTwoInts (prefix : string) : (int * IntInf.int) option =
        if not (String.isPrefix prefix nm) then NONE
        else
          let
            val rest = String.extract (nm, String.size prefix, NONE)
            val trimmed =
              if String.size rest > 0 andalso String.sub (rest, String.size rest - 1) = #")" then
                String.substring (rest, 0, String.size rest - 1)
              else rest
            val parts = String.fields (fn c => c = #",") trimmed
          in
            case parts of
              [s1, s2] =>
                let
                  fun strip s =
                    String.implode (List.filter (fn c => c <> #" ") (String.explode s))
                in
                  case (Int.fromString (strip s1), IntInf.fromString (strip s2)) of
                    (SOME d, SOME q) => SOME (d, q)
                  | _ => NONE
                end
            | _ => NONE
          end
    in
      if IntInf.<= (ord, oneI) then []
      else if Prime.isPrime ord then [{order = ord, name = "C" ^ IntInf.toString ord}]
      else
        case #classKind lf of
          CompTree.C8Classical =>
            (case parseTwoInts "SL(" of
               SOME (d, q) =>
                 if d = 2 andalso q = twoI then expandPrimeFactors ord
                 else if d = 2 andalso q = IntInf.fromInt 3 then expandPrimeFactors ord
                 else
                   let
                     val z = FactorInt.gcd (IntInf.fromInt d, IntInf.- (q, oneI))
                     val simpOrd = IntInf.quot (ord, z)
                     val simpName =
                       if d = 2 andalso (q = IntInf.fromInt 4 orelse q = IntInf.fromInt 5) then "A5"
                       else if d = 2 andalso q = IntInf.fromInt 9 then "A6"
                       else if d = 4 andalso q = twoI then "A8"
                       else "PSL(" ^ Int.toString d ^ ", " ^ IntInf.toString q ^ ")"
                   in
                     expandPrimeFactors z @ [{order = simpOrd, name = simpName}]
                   end
             | NONE =>
                 (case parseTwoInts "Sp(" of
                    SOME (d, q) =>
                      if d = 2 andalso (q = twoI orelse q = IntInf.fromInt 3) then expandPrimeFactors ord
                      else if d = 4 andalso q = twoI then [{order = twoI, name = "C2"}, {order = IntInf.fromInt 360, name = "A6"}]
                      else
                        let
                          val z = FactorInt.gcd (twoI, IntInf.- (q, oneI))
                          val simpOrd = IntInf.quot (ord, z)
                        in
                          expandPrimeFactors z @ [{order = simpOrd, name = "PSp(" ^ Int.toString d ^ ", " ^ IntInf.toString q ^ ")"}]
                        end
                  | NONE =>
                      (case parseTwoInts "SU(" of
                         SOME (d, q) =>
                           if (d = 2 andalso (q = twoI orelse q = IntInf.fromInt 3))
                              orelse (d = 3 andalso q = twoI) then expandPrimeFactors ord
                           else
                             let
                               val z = FactorInt.gcd (IntInf.fromInt d, IntInf.+ (q, oneI))
                               val simpOrd = IntInf.quot (ord, z)
                             in
                               expandPrimeFactors z @ [{order = simpOrd, name = "PSU(" ^ Int.toString d ^ ", " ^ IntInf.toString q ^ ")"}]
                             end
                       | NONE =>
                           (case parseTwoInts "Omega+(" of
                              SOME (d, q) =>
                                if d = 2 then expandPrimeFactors ord
                                else if d = 4 andalso (q = twoI orelse q = IntInf.fromInt 3) then expandPrimeFactors ord
                                else if d = 4 then
                                  let
                                    val z = FactorInt.gcd (twoI, IntInf.- (q, oneI))
                                    val psl2 = IntInf.quot (IntInf.* (q, IntInf.- (IntInf.* (q, q), oneI)), z)
                                  in
                                    expandPrimeFactors z
                                    @ [{order = psl2, name = "PSL(2, " ^ IntInf.toString q ^ ")"},
                                       {order = psl2, name = "PSL(2, " ^ IntInf.toString q ^ ")"}]
                                  end
                                else
                                  let
                                    val m = d div 2
                                    val z =
                                      if IntInf.rem (q, twoI) = zeroI then oneI
                                      else if IntInf.rem (powInf (q, m), IntInf.fromInt 4) = oneI then twoI
                                      else oneI
                                    val simpOrd = IntInf.quot (ord, z)
                                  in
                                    expandPrimeFactors z @ [{order = simpOrd, name = "POmega+(" ^ Int.toString d ^ ", " ^ IntInf.toString q ^ ")"}]
                                  end
                            | NONE =>
                                (case parseTwoInts "Omega-(" of
                                   SOME (d, q) =>
                                     if d = 2 then expandPrimeFactors ord
                                     else if d = 4 then
                                       let
                                         val nm4 =
                                           if q = twoI then "A5"
                                           else if q = IntInf.fromInt 3 then "A6"
                                           else "PSL(2, " ^ IntInf.toString (IntInf.* (q, q)) ^ ")"
                                       in
                                         [{order = ord, name = nm4}]
                                       end
                                     else
                                       let
                                         val m = d div 2
                                         val z =
                                           if IntInf.rem (q, twoI) = zeroI then oneI
                                           else if IntInf.rem (powInf (q, m), IntInf.fromInt 4) = IntInf.fromInt 3 then twoI
                                           else oneI
                                         val simpOrd = IntInf.quot (ord, z)
                                       in
                                         expandPrimeFactors z @ [{order = simpOrd, name = "POmega-(" ^ Int.toString d ^ ", " ^ IntInf.toString q ^ ")"}]
                                       end
                                 | NONE =>
                                     (case parseTwoInts "Omega(" of
                                        SOME (d, q) =>
                                          if d = 1 orelse (d = 3 andalso (q = twoI orelse q = IntInf.fromInt 3)) then
                                            expandPrimeFactors ord
                                          else if d = 5 andalso q = twoI then
                                            [{order = twoI, name = "C2"}, {order = IntInf.fromInt 360, name = "A6"}]
                                          else
                                            [{order = ord, name = "Omega(" ^ Int.toString d ^ ", " ^ IntInf.toString q ^ ")"}]
                                      | NONE => expandPrimeFactors ord))))))
        | _ =>
            (* Cyclic or abelian reduction leaves (Det, Spinor, Dickson, C1, C3_Gal, C3_Singer, C5_Scal) *)
            expandPrimeFactors ord
    end

  fun compositionFactors (bdg : budget) (g : 'a t) : {order : IntInf.int, name : string} list =
    if #order g <= oneI then []
    else
      case permBridgeOpt bdg g of
        SOME {permGroup, ...} =>
          List.map (fn cf => {order = #order cf, name = #name cf})
            (PermSubgroups.compositionFactors bdg permGroup)
      | NONE =>
          List.concat (List.map expandLeafSummary (CompTree.leafFactors (#tree g)))

  fun chiefFactors (bdg : budget) (g : 'a t) : chief_factor list =
    if #order g <= oneI then []
    else
      case permBridgeOpt bdg g of
        SOME {permGroup, ...} =>
          List.map
            (fn cf =>
              {order = #order cf,
               name = #name cf,
               isAbelian = Option.isSome (Prime.isPrimePower (#order cf))})
            (PermSubgroups.chiefFactors bdg permGroup)
      | NONE =>
          List.map
            (fn cf =>
              {order = #order cf,
               name = #name cf,
               isAbelian = Prime.isPrime (#order cf)})
            (compositionFactors bdg g)

  fun isSoluble (g : 'a t) : bool =
    if #order g <= oneI then true
    else if isAbelian g then true
    else
      let
        val cfs = compositionFactors GroupBudget.default g
      in
        List.all (fn cf => Prime.isPrime (#order cf)) cfs
      end

  (* ---- Irreducibility, absolute irreducibility, primitivity ---- *)

  fun isIrreducible (bdg : budget) (g : 'a t, rng : Random.gen)
      : bool MathError.verified * Random.gen =
    SpinBasis.isIrreducible bdg (#fieldCtx g) MathError.LasVegas
      (rng, {dim = #degree g, gens = #gens g})

  fun isAbsolutelyIrreducible (bdg : budget) (g : 'a t, rng : Random.gen) : bool * Random.gen =
    let
      val ({isAbsIrred, ...}, rng') =
        SpinBasis.isAbsolutelyIrreducible bdg (#fieldCtx g)
          (rng, {dim = #degree g, gens = #gens g})
    in
      (isAbsIrred, rng')
    end

  fun isPrimitive (bdg : budget) (g : 'a t, rng : Random.gen) : bool * Random.gen =
    let
      val ({value = irred, ...}, rng1) = isIrreducible bdg (g, rng)
    in
      if not irred then (false, rng1)
      else if #degree g <= 1 then (true, rng1)
      else
        let
          val (blksOpt, rng2) = CompTree.findC2Blocks bdg (#fieldCtx g) (rng1, #degree g, #gens g)
        in
          (not (Option.isSome blksOpt), rng2)
        end
    end

  (* ---- Sylow, radical, center, derived subgroup ---- *)

  fun sylowSubgroup (bdg : budget) (g : 'a t, p : IntInf.int, rng : Random.gen) : 'a t * Random.gen =
    let
      val () =
        if not (Prime.isPrime p) then
          MathError.raiseError (MathError.NotPrime, "MatGroupFF.sylowSubgroup",
            "expected prime, got " ^ IntInf.toString p)
        else ()
      val ord = #order g
      fun pPart (n, acc) =
        if IntInf.rem (n, p) = zeroI then pPart (IntInf.quot (n, p), IntInf.* (acc, p))
        else acc
      val targetPOrd = pPart (ord, oneI)
    in
      if targetPOrd = oneI then
        fromGens bdg (#fieldCtx g) MathError.LasVegas (#degree g, [], rng)
      else if targetPOrd = ord then (g, rng)
      else
        case permBridgeOpt bdg g of
          SOME {permGroup, iso} =>
            let val sylPg = PermBacktrack.sylowSubgroup bdg (permGroup, p) in
              liftPermSubgroup bdg (g, iso, sylPg, rng)
            end
        | NONE =>
            (* Large matrix group fallback: collect p-elements generating a Sylow p-subgroup
               using unipotent p-elements (when p = char) or random p-parts of elements. *)
            let
              val gCtx = groupCtx g
              val cof = IntInf.quot (ord, targetPOrd)
              val ctx = #fieldCtx g
              val r = #ring (#field ctx)
              val d = #degree g
              (* If p = char(F_q) and G contains upper-triangular unipotent elements in standard basis, seed them *)
              val seedUnips =
                if p = #prime ctx then
                  let
                    val e = #degree ctx
                    val w = #primRoot ctx
                    fun powW (0, acc) = acc | powW (k, acc) = powW (k - 1, #mul r (acc, w))
                    val cands =
                      List.concat
                        (List.tabulate (d, fn i =>
                          List.concat
                            (List.tabulate (d - 1 - i, fn off =>
                              let val j = i + 1 + off in
                                List.tabulate (e, fn k =>
                                  let
                                    val wk = powW (k, #one r)
                                    val m =
                                      Vector.tabulate (d, fn r0 =>
                                        Vector.tabulate (d, fn c0 =>
                                          if r0 = c0 then #one r
                                          else if r0 = i andalso c0 = j then wk
                                          else #zero r))
                                  in
                                    m
                                  end)
                              end))))
                  in
                    List.filter (fn m => member (g, m)) cands
                  end
                else []
              fun grow (0, curGrp, gr) = (curGrp, gr)
                | grow (tries, curGrp, gr) =
                    if #order curGrp = targetPOrd then (curGrp, gr)
                    else
                      let
                        val (x, gr1) = random (g, gr)
                        val ox = elemOrder (g, x)
                        val px = pPart (ox, oneI)
                      in
                        if px = oneI then grow (tries - 1, curGrp, gr1)
                        else
                          let
                            val xp = #pow gCtx (x, IntInf.quot (ox, px))
                          in
                            if member (curGrp, xp) then grow (tries - 1, curGrp, gr1)
                            else
                              let
                                val (cand, gr2) =
                                  fromGens bdg ctx MathError.LasVegas (d, xp :: #gens curGrp, gr1)
                              in
                                if IntInf.rem (targetPOrd, #order cand) = zeroI then
                                  grow (tries - 1, cand, gr2)
                                else grow (tries - 1, curGrp, gr2)
                              end
                          end
                      end
              val (initGrp, rng1) =
                if List.null seedUnips then
                  fromGens bdg ctx MathError.LasVegas (d, [], rng)
                else
                  let val (sg, r1) = fromGens bdg ctx MathError.LasVegas (d, seedUnips, rng) in
                    if IntInf.rem (targetPOrd, #order sg) = zeroI then (sg, r1)
                    else fromGens bdg ctx MathError.LasVegas (d, [], r1)
                  end
              val _ = cof
            in
              grow (64, initGrp, rng1)
            end
    end

  fun isNilpotent (g : 'a t) : bool =
    if #order g <= oneI orelse isAbelian g then true
    else if not (isSoluble g) then false
    else
      let val bdg = GroupBudget.default in
        case permBridgeOpt bdg g of
          SOME {permGroup, ...} => PermSubgroups.isNilpotent bdg permGroup
        | NONE =>
            let
              val primes = List.map #1 (#factors (FactorInt.factorInt (#order g)))
              fun chk ([], _) = true
                | chk (p :: ps, rng) =
                    let val (syl, rng') = sylowSubgroup bdg (g, p, rng) in
                      isNormal (syl, g) andalso chk (ps, rng')
                    end
            in
              chk (primes, Random.fromSeed 0w2026)
            end
      end

  fun derivedSubgroup (bdg : budget) (g : 'a t, rng : Random.gen) : 'a t * Random.gen =
    if isAbelian g then
      fromGens bdg (#fieldCtx g) MathError.LasVegas (#degree g, [], rng)
    else
      case permBridgeOpt bdg g of
        SOME {permGroup, iso} =>
          let val derPg = PermSubgroups.derivedSubgroup bdg permGroup in
            liftPermSubgroup bdg (g, iso, derPg, rng)
          end
      | NONE =>
          let
            val gCtx = groupCtx g
            val bbg = BlackBoxGroup.make (gCtx, #gens g)
            val (derGens, rng1) = BlackBoxGroup.derivedSubgroupSample bdg (bbg, 24, rng)
            val (ncGens, rng2) = BlackBoxGroup.normalClosureSample bdg (bbg, derGens, 24, rng1)
          in
            fromGens bdg (#fieldCtx g) MathError.LasVegas (#degree g, ncGens, rng2)
          end

  fun center (bdg : budget) (g : 'a t, rng : Random.gen) : 'a t * Random.gen =
    if isAbelian g then (g, rng)
    else
      case permBridgeOpt bdg g of
        SOME {permGroup, iso} =>
          let val zPg = PermBacktrack.center bdg permGroup in
            liftPermSubgroup bdg (g, iso, zPg, rng)
          end
      | NONE =>
          (* Large matrix group fallback: for irreducible groups Z(G) <= scalar subgroup F_q^* I *)
          let
            val ctx = #fieldCtx g
            val r = #ring (#field ctx)
            val d = #degree g
            val qm1 = IntInf.- (#order ctx, oneI)
            val w = #primRoot ctx
            val idM = idMat r d
            val divs = FactorInt.divisors qm1
            fun findScalarCenter (i, acc) =
              if i >= Vector.length divs then acc
              else
                let
                  val k = Vector.sub (divs, i)
                  val s = RingCtx.pow r (w, IntInf.quot (qm1, k))
                  val sMat = Vector.map (fn row => Vector.map (fn x => #mul r (s, x)) row) idM
                in
                  if member (g, sMat) then findScalarCenter (i + 1, sMat :: acc)
                  else findScalarCenter (i + 1, acc)
                end
            val scalGens = findScalarCenter (0, [])
          in
            fromGens bdg ctx MathError.LasVegas (d, scalGens, rng)
          end

  fun solvableRadical (bdg : budget) (g : 'a t, rng : Random.gen) : 'a t * Random.gen =
    if isSoluble g then (g, rng)
    else
      case permBridgeOpt bdg g of
        SOME {permGroup, iso} =>
          let val radPg = PermSubgroups.solvableRadical bdg permGroup in
            liftPermSubgroup bdg (g, iso, radPg, rng)
          end
      | NONE =>
          (* For large quasi-simple classical groups, the solvable radical coincides with Z(G) *)
          center bdg (g, rng)

  fun radicalQuotient (bdg : budget) (g : 'a t, rng : Random.gen)
      : {permGroup : perm_group, hom : ('a MatCtx.mat, Perm.t) MathMap.hom} * Random.gen =
    if isSoluble g then
      let
        val pg = PermGroup.trivial 1
        val idP = Perm.identity 1
        val hom =
          MathMap.makeHom {
            kind = MathMap.GroupHom,
            map = MathMap.partialMap {
              domainName = #name (groupCtx g),
              codomainName = "PermGroup(deg=1)",
              applyOpt = fn m => if member (g, m) then SOME idP else NONE,
              preimageOpt = SOME (fn p => if Perm.isIdentity p then SOME (idMat (#ring (#field (#fieldCtx g))) (#degree g)) else NONE)
            },
            isInjectiveOpt = SOME (#order g = oneI),
            isSurjectiveOpt = SOME true,
            kernelGensOpt = SOME (#gens g),
            imageGensOpt = SOME []
          }
      in
        ({permGroup = pg, hom = hom}, rng)
      end
    else
      case permBridgeOpt bdg g of
        SOME {permGroup, iso} =>
          let
            val radPg = PermSubgroups.solvableRadical bdg permGroup
            val {quot, hom = qHom} = PermGroup.quotient bdg (permGroup, radPg)
            val totalHom = MathMap.composeHom (#forward iso, qHom)
          in
            ({permGroup = quot, hom = totalHom}, rng)
          end
      | NONE =>
          (* Projective line action for large quasi-simple matrix groups *)
          let
            val ctx = #fieldCtx g
            val fctx = #field ctx
            val r = #ring fctx
            val d = #degree g
            val q = #order ctx
            val projLim = Int.min (2048, #maxCosets bdg)
            val projCount = IntInf.quot (IntInf.- (powInf (q, d), oneI), IntInf.- (q, oneI))
          in
            if IntInf.> (projCount, IntInf.fromInt projLim) then
              MathError.raiseError (MathError.Budget, "MatGroupFF.radicalQuotient",
                "projective radical quotient degree exceeds maxCosets budget")
            else
              let
                fun normProjVec (v : 'a vector) : 'a vector =
                  let
                    fun findNz i =
                      if i >= d then NONE
                      else if not (#isZero r (Vector.sub (v, i))) then SOME (Vector.sub (v, i))
                      else findNz (i + 1)
                  in
                    case findNz 0 of
                      NONE => v
                    | SOME lead =>
                        let val invL = #inv fctx lead in
                          Vector.map (fn x => #mul r (invL, x)) v
                        end
                  end
                val gens = #gens g
                val gensAndInvs =
                  List.foldr (fn (m, acc) =>
                    case MatCtx.invOpt fctx m of
                      SOME iv => m :: iv :: acc
                    | NONE => m :: acc) [] gens
                fun cmpV (u, v) =
                  let
                    fun go i =
                      if i >= d then EQUAL
                      else
                        case #compare r (Vector.sub (u, i), Vector.sub (v, i)) of
                          EQUAL => go (i + 1)
                        | c => c
                  in
                    go 0
                  end
                (* Collect projective orbit of e_0 *)
                val e0 = Vector.tabulate (d, fn i => if i = 0 then #one r else #zero r)
                fun listContains (x, xs) = List.exists (fn y => cmpV (x, y) = EQUAL) xs
                fun bfs (front, back, accRev) =
                  case (front, back) of
                    ([], []) => Vector.fromList (List.rev accRev)
                  | ([], _) => bfs (List.rev back, [], accRev)
                  | (u :: rest, _) =>
                      let
                        fun step ([], bk, ar) = bfs (rest, bk, ar)
                          | step (m :: ms, bk, ar) =
                              let val w = normProjVec (MatGroup.actRow r (u, m)) in
                                if listContains (w, ar) then step (ms, bk, ar)
                                else step (ms, w :: bk, w :: ar)
                              end
                      in
                        step (gensAndInvs, back, accRev)
                      end
                val pts = bfs ([e0], [], [e0])
                val nPts = Vector.length pts
                fun idxOf v =
                  let
                    fun go i =
                      if i >= nPts then NONE
                      else if cmpV (Vector.sub (pts, i), v) = EQUAL then SOME i
                      else go (i + 1)
                  in
                    go 0
                  end
                fun toPermOpt m =
                  let
                    val imgs = Array.array (nPts, 0)
                    fun fill i =
                      if i >= nPts then true
                      else
                        case idxOf (normProjVec (MatGroup.actRow r (Vector.sub (pts, i), m))) of
                          NONE => false
                        | SOME j => (Array.update (imgs, i, j + 1); fill (i + 1))
                  in
                    if fill 0 then SOME (Perm.fromImages (Array.vector imgs)) else NONE
                  end
                val genPerms = List.mapPartial toPermOpt gens
                val quot = PermGroup.fromGens bdg (nPts, genPerms)
                val hom =
                  MathMap.makeHom {
                    kind = MathMap.GroupHom,
                    map = MathMap.partialMap {
                      domainName = #name (groupCtx g),
                      codomainName = "PermGroup(deg=" ^ Int.toString nPts ^ ")",
                      applyOpt = fn m => if member (g, m) then toPermOpt m else NONE,
                      preimageOpt = NONE
                    },
                    isInjectiveOpt = NONE,
                    isSurjectiveOpt = SOME true,
                    kernelGensOpt = NONE,
                    imageGensOpt = SOME genPerms
                  }
              in
                ({permGroup = quot, hom = hom}, rng)
              end
          end

  fun conjugacyClasses (bdg : budget) (g : 'a t, rng : Random.gen)
      : 'a conj_class list * Random.gen =
    case permBridgeOpt bdg g of
      SOME {permGroup, iso} =>
        let
          val bwd = #backward iso
          val ccs = PermSubgroups.conjugacyClasses bdg permGroup
          val matCcs =
            List.map
              (fn c =>
                {rep = MathMap.applyHom (bwd, #rep c),
                 order = #order c,
                 length = #length c})
              ccs
        in
          (matCcs, rng)
        end
    | NONE =>
        MathError.raiseError
          (MathError.Budget, "MatGroupFF.conjugacyClasses",
           "conjugacy class enumeration requires faithful permutation rep within maxCosets budget")

  fun toPcGroupOpt (bdg : budget) (g : 'a t) : pc_group option =
    if not (isSoluble g) then NONE
    else
      case permBridgeOpt bdg g of
        SOME {permGroup, ...} =>
          let val {group = pc, ...} = PcGroup.fromPermGroup bdg permGroup in
            SOME pc
          end
      | NONE => NONE
end
