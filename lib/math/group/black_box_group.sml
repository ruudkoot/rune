(* Black-box groups (`H71`) and immutable Celler-Leedham-Green-Murray-Niemeyer-O'Brien
   Product Replacement (`RandomProcess`) with optional straight-line program
   (`SlpGroup.slp`) witness tracking and zero mutable state.

   Implements: BLACK_BOX_GROUP where type slp = SlpGroup.slp *)
structure BlackBoxGroup :> BLACK_BOX_GROUP where type slp = SlpGroup.slp =
struct
  type budget = GroupBudget.t
  type slp = SlpGroup.slp

  type 'g t = {
    ctx : 'g RingCtx.group_ctx,
    gens : 'g vector,
    slpGroup : SlpGroup.group
  }

  type 'g witness = {
    elem : 'g,
    slp : slp
  }

  type pr_opts = {
    slots : int,
    scrambleSteps : int,
    trackSlp : bool
  }

  type 'g random_process = {
    group : 'g t,
    slots : 'g vector,
    acc : 'g,
    trackSlp : bool,
    dagStepsRev : SlpGroup.step list,
    dagLen : int,
    slotNodes : int vector,
    accNode : int
  }

  val defaultPrOpts : pr_opts = {
    slots = 12,
    scrambleSteps = 80,
    trackSlp = false
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  (* ---- Polymorphic AVL map for black-box deduplication / collision tables ---- *)

  datatype ('k, 'v) avl =
      Leaf
    | Node of int * 'k * 'v * ('k, 'v) avl * ('k, 'v) avl

  fun height Leaf = 0 | height (Node (h, _, _, _, _)) = h

  fun mkNode (k, v, l, r) =
    let val hl = height l val hr = height r in
      Node ((if hl > hr then hl else hr) + 1, k, v, l, r)
    end

  fun rotRight (Node (_, k, v, Node (_, lk, lv, ll, lr), r)) =
        mkNode (lk, lv, ll, mkNode (k, v, lr, r))
    | rotRight t = t

  fun rotLeft (Node (_, k, v, l, Node (_, rk, rv, rl, rr))) =
        mkNode (rk, rv, mkNode (k, v, l, rl), rr)
    | rotLeft t = t

  fun balance (k, v, l, r) =
    let val hl = height l val hr = height r in
      if hl > hr + 1 then
        case l of
          Node (_, _, _, ll, lr) =>
            if height ll >= height lr then rotRight (mkNode (k, v, l, r))
            else rotRight (mkNode (k, v, rotLeft l, r))
        | Leaf => mkNode (k, v, l, r)
      else if hr > hl + 1 then
        case r of
          Node (_, _, _, rl, rr) =>
            if height rr >= height rl then rotLeft (mkNode (k, v, l, r))
            else rotLeft (mkNode (k, v, l, rotRight r))
        | Leaf => mkNode (k, v, l, r)
      else mkNode (k, v, l, r)
    end

  fun avlFind cmp (t, key) =
    case t of
      Leaf => NONE
    | Node (_, k, v, l, r) =>
        case cmp (key, k) of
          EQUAL => SOME v
        | LESS => avlFind cmp (l, key)
        | GREATER => avlFind cmp (r, key)

  fun avlInsertKeepFirst cmp (t, key, value) =
    case t of
      Leaf => (Node (1, key, value, Leaf, Leaf), true)
    | Node (_, k, v, l, r) =>
        case cmp (key, k) of
          EQUAL => (t, false)
        | LESS =>
            let val (l', added) = avlInsertKeepFirst cmp (l, key, value) in
              if added then (balance (k, v, l', r), true) else (t, false)
            end
        | GREATER =>
            let val (r', added) = avlInsertKeepFirst cmp (r, key, value) in
              if added then (balance (k, v, l, r'), true) else (t, false)
            end

  fun avlKeys t =
    let
      fun go (Leaf, acc) = acc
        | go (Node (_, k, _, l, r), acc) = go (l, k :: go (r, acc))
    in
      go (t, [])
    end

  (* ---- Construction and inspection ---- *)

  fun make (ctx : 'g RingCtx.group_ctx, gens : 'g list) : 'g t =
    let val v = Vector.fromList gens in
      {ctx = ctx, gens = v, slpGroup = SlpGroup.makeGroup (Vector.length v)}
    end

  fun groupCtx (g : 'g t) : 'g RingCtx.group_ctx = #ctx g

  fun generators (g : 'g t) : 'g list = Vector.foldr op:: [] (#gens g)

  fun numGenerators (g : 'g t) : int = Vector.length (#gens g)

  fun identity (g : 'g t) : 'g = #identity (#ctx g)

  fun isTrivial (g : 'g t) : bool =
    let val isId = #isIdentity (#ctx g) in
      Vector.all isId (#gens g)
    end

  fun isAbelian (g : 'g t) : bool =
    let
      val ctx = #ctx g
      val v = #gens g
      val n = Vector.length v
      fun checkI i =
        if i >= n then true
        else
          let
            val gi = Vector.sub (v, i)
            fun checkJ j =
              if j >= n then true
              else
                let val gj = Vector.sub (v, j) in
                  #equal ctx (#mul ctx (gi, gj), #mul ctx (gj, gi))
                  andalso checkJ (j + 1)
                end
          in
            checkJ (i + 1) andalso checkI (i + 1)
          end
    in
      #isAbelian ctx orelse checkI 0
    end

  (* ---- Product Replacement (`RandomProcess`) ---- *)

  fun prStep (proc : 'g random_process, rng : Random.gen) : 'g random_process * Random.gen =
    let
      val ctx = #ctx (#group proc)
      val slots = #slots proc
      val k = Vector.length slots
      val (i, rng1) = Random.int (0, k - 1) rng
      val (jRaw, rng2) = Random.int (0, k - 2) rng1
      val j = if jRaw >= i then jRaw + 1 else jRaw
      val (leftMul, rng3) = Random.bool rng2
      val (invertJ, rng4) = Random.bool rng3
      val (accLeft, rng5) = Random.bool rng4
      val si = Vector.sub (slots, i)
      val sj = Vector.sub (slots, j)
      val y = if invertJ then #inv ctx sj else sj
      val newI = if leftMul then #mul ctx (y, si) else #mul ctx (si, y)
      val newAcc = if accLeft then #mul ctx (newI, #acc proc) else #mul ctx (#acc proc, newI)
      val slots' = Vector.tabulate (k, fn idx => if idx = i then newI else Vector.sub (slots, idx))
    in
      if not (#trackSlp proc) then
        ({group = #group proc,
          slots = slots',
          acc = newAcc,
          trackSlp = false,
          dagStepsRev = [],
          dagLen = 0,
          slotNodes = #slotNodes proc,
          accNode = 0},
         rng5)
      else
        let
          val sn = #slotNodes proc
          val ni = Vector.sub (sn, i)
          val nj = Vector.sub (sn, j)
          val (yNode, steps1, len1) =
            if invertJ then
              (#dagLen proc, SlpGroup.Inv nj :: #dagStepsRev proc, #dagLen proc + 1)
            else
              (nj, #dagStepsRev proc, #dagLen proc)
          val newINode = len1
          val mulStepI = if leftMul then SlpGroup.Mul (yNode, ni) else SlpGroup.Mul (ni, yNode)
          val steps2 = mulStepI :: steps1
          val len2 = len1 + 1
          val newAccNode = len2
          val mulStepAcc =
            if accLeft then SlpGroup.Mul (newINode, #accNode proc)
            else SlpGroup.Mul (#accNode proc, newINode)
          val steps3 = mulStepAcc :: steps2
          val len3 = len2 + 1
          val sn' = Vector.tabulate (k, fn idx => if idx = i then newINode else Vector.sub (sn, idx))
        in
          ({group = #group proc,
            slots = slots',
            acc = newAcc,
            trackSlp = true,
            dagStepsRev = steps3,
            dagLen = len3,
            slotNodes = sn',
            accNode = newAccNode},
           rng5)
        end
    end

  fun initRandomProcess (opts : pr_opts) (g : 'g t, rng : Random.gen)
      : 'g random_process * Random.gen =
    if #slots opts < 2 orelse #scrambleSteps opts < 0 then
      MathError.raiseError
        (MathError.Domain, "BlackBoxGroup.initRandomProcess",
         "slots must be >= 2 and scrambleSteps >= 0")
    else
      let
        val ng = Vector.length (#gens g)
        val k = Int.max (#slots opts, ng)
        val id = #identity (#ctx g)
        val slots =
          if ng = 0 then Vector.tabulate (k, fn _ => id)
          else Vector.tabulate (k, fn i => Vector.sub (#gens g, i mod ng))
        val (initStepsRev, initLen, slotNodes, accNode) =
          if not (#trackSlp opts) then
            ([], 0, Vector.fromList [], 0)
          else
            let
              (* Node 0 is Identity; nodes 1..ng are Gen 0..Gen (ng-1) *)
              fun buildGens (i, revAcc) =
                if i >= ng then revAcc
                else buildGens (i + 1, SlpGroup.Gen i :: revAcc)
              val stepsRev = buildGens (0, [SlpGroup.Identity])
              val sNodes =
                if ng = 0 then Vector.tabulate (k, fn _ => 0)
                else Vector.tabulate (k, fn i => 1 + (i mod ng))
            in
              (stepsRev, 1 + ng, sNodes, 0)
            end
        val proc0 : 'g random_process = {
          group = g,
          slots = slots,
          acc = id,
          trackSlp = #trackSlp opts,
          dagStepsRev = initStepsRev,
          dagLen = initLen,
          slotNodes = slotNodes,
          accNode = accNode
        }
        fun scramble (0, p, r) = (p, r)
          | scramble (n, p, r) =
              let val (p', r') = prStep (p, r) in
                scramble (n - 1, p', r')
              end
      in
        scramble (#scrambleSteps opts, proc0, rng)
      end

  fun random (proc : 'g random_process, rng : Random.gen) : 'g * 'g random_process * Random.gen =
    let val (proc', rng') = prStep (proc, rng) in
      (#acc proc', proc', rng')
    end

  fun randomWithSlp (proc : 'g random_process, rng : Random.gen)
      : 'g witness * 'g random_process * Random.gen =
    if not (#trackSlp proc) then
      MathError.raiseError
        (MathError.Domain, "BlackBoxGroup.randomWithSlp",
         "random_process was initialized with trackSlp = false")
    else
      let
        val (proc', rng') = prStep (proc, rng)
        val rawSlp =
          SlpGroup.fromSteps
            (#slpGroup (#group proc'),
             Vector.fromList (List.rev (#dagStepsRev proc')),
             #accNode proc')
        val compSlp = SlpGroup.compress rawSlp
      in
        ({elem = #acc proc', slp = compSlp}, proc', rng')
      end

  (* ---- Randomized black-box structural probes ---- *)

  fun normalClosureSample (bdg : budget) (g : 'g t, subGens : 'g list, trials : int, rng : Random.gen)
      : 'g list * Random.gen =
    if trials < 0 then
      MathError.raiseError
        (MathError.Domain, "BlackBoxGroup.normalClosureSample", "trials must be >= 0")
    else
      let
        val ctx = #ctx g
        val cmp = #compare ctx
        val isId = #isIdentity ctx
        val maxT = Int.min (trials, #maxIters (#math bdg))
        val (initSet, seedList) =
          List.foldl
            (fn (x, (s, acc)) =>
              if isId x then (s, acc)
              else
                let val (s', added) = avlInsertKeepFirst cmp (s, x, ()) in
                  if added then (s', x :: acc) else (s, acc)
                end)
            (Leaf, [])
            subGens
        val seeds = Vector.fromList (List.rev seedList)
        val nSeeds = Vector.length seeds
      in
        if nSeeds = 0 then ([], rng)
        else
          let
            val (proc0, rng0) = initRandomProcess defaultPrOpts (g, rng)
            fun loop (0, _, r, seen) = (avlKeys seen, r)
              | loop (k, proc, r, seen) =
                  let
                    val (x, proc', r1) = random (proc, r)
                    val (idx, r2) = Random.int (0, nSeeds - 1) r1
                    val c = GroupOps.conjugate ctx (Vector.sub (seeds, idx), x)
                    val (seen', _) =
                      if isId c then (seen, false)
                      else avlInsertKeepFirst cmp (seen, c, ())
                  in
                    loop (k - 1, proc', r2, seen')
                  end
          in
            loop (maxT, proc0, rng0, initSet)
          end
      end

  fun derivedSubgroupSample (bdg : budget) (g : 'g t, trials : int, rng : Random.gen)
      : 'g list * Random.gen =
    if trials < 0 then
      MathError.raiseError
        (MathError.Domain, "BlackBoxGroup.derivedSubgroupSample", "trials must be >= 0")
    else
      let
        val ctx = #ctx g
        val cmp = #compare ctx
        val isId = #isIdentity ctx
        val v = #gens g
        val n = Vector.length v
        fun addComm (x, y, s) =
          let val c = GroupOps.commutator ctx (x, y) in
            if isId c then s else #1 (avlInsertKeepFirst cmp (s, c, ()))
          end
        fun pairLoop (i, j, s) =
          if i >= n then s
          else if j >= n then pairLoop (i + 1, i + 2, s)
          else pairLoop (i, j + 1, addComm (Vector.sub (v, i), Vector.sub (v, j), s))
        val initSet = pairLoop (0, 1, Leaf)
        val maxT = Int.min (trials, #maxIters (#math bdg))
        val (proc0, rng0) = initRandomProcess defaultPrOpts (g, rng)
        fun loop (0, _, r, seen) = (avlKeys seen, r)
          | loop (k, proc, r, seen) =
              let
                val (x, proc1, r1) = random (proc, r)
                val (y, proc2, r2) = random (proc1, r1)
              in
                loop (k - 1, proc2, r2, addComm (x, y, seen))
              end
      in
        loop (maxT, proc0, rng0, initSet)
      end

  fun findElementOfOrder (bdg : budget) (g : 'g t, targetOrder : IntInf.int, trials : int, rng : Random.gen)
      : 'g witness option * Random.gen =
    if IntInf.<= (targetOrder, zeroI) orelse trials < 0 then
      MathError.raiseError
        (MathError.Domain, "BlackBoxGroup.findElementOfOrder",
         "targetOrder must be > 0 and trials >= 0")
    else if targetOrder = oneI then
      (SOME {elem = identity g, slp = SlpGroup.identity (#slpGroup g)}, rng)
    else
      let
        val ctx = #ctx g
        val opts : pr_opts = {slots = 12, scrambleSteps = 50, trackSlp = true}
        val (proc0, rng0) = initRandomProcess opts (g, rng)
        val maxT = Int.min (trials, #maxIters (#math bdg))
        fun loop (0, _, r) = (NONE, r)
          | loop (k, proc, r) =
              let
                val ({elem = x, slp = w}, proc', r') = randomWithSlp (proc, r)
              in
                case GroupOps.elemOrder bdg ctx x of
                  SOME ord =>
                    if IntInf.rem (ord, targetOrder) = zeroI then
                      let
                        val exp = IntInf.quot (ord, targetOrder)
                        val y = #pow ctx (x, exp)
                        val slpY = SlpGroup.compress (SlpGroup.pow (w, exp))
                      in
                        (SOME {elem = y, slp = slpY}, r')
                      end
                    else
                      loop (k - 1, proc', r')
                | NONE => loop (k - 1, proc', r')
              end
      in
        loop (maxT, proc0, rng0)
      end

  fun estimateOrder (bdg : budget) (_ : MathError.rand_mode) (g : 'g t, rng : Random.gen)
      : IntInf.int MathError.verified * Random.gen =
    case GroupOps.closure bdg (#ctx g) (generators g) of
      MathError.Decided elems =>
        ({value = IntInf.fromInt (List.length elems), provenance = MathError.Proven}, rng)
    | MathError.Undetermined _ =>
        (* Birthday collision estimator + element-order LCM lower bound *)
        let
          val ctx = #ctx g
          val cmp = #compare ctx
          val (proc0, rng0) = initRandomProcess defaultPrOpts (g, rng)
          val maxSamples = Int.min (4096, #maxCosets bdg)
          fun sample (k, proc, r, seen, collisions, lcmOrd) =
            if k >= maxSamples orelse collisions >= 16 then
              (k, collisions, lcmOrd, r)
            else
              let
                val (x, proc', r') = random (proc, r)
                val (seen', added) = avlInsertKeepFirst cmp (seen, x, ())
                val col' = if added then collisions else collisions + 1
                val lcm' =
                  case GroupOps.elemOrder bdg ctx x of
                    SOME oX => FactorInt.lcm (lcmOrd, oX)
                  | NONE => lcmOrd
              in
                sample (k + 1, proc', r', seen', col', lcm')
              end
          val (k, cols, lcmOrd, rng1) = sample (0, proc0, rng0, Leaf, 0, oneI)
          val est =
            if cols > 0 then
              let
                val raw = IntInf.quot (IntInf.* (IntInf.fromInt k, IntInf.fromInt (k - 1)),
                                       IntInf.* (twoI, IntInf.fromInt cols))
                val mult = IntInf.quot (IntInf.+ (raw, IntInf.quot (lcmOrd, twoI)), lcmOrd)
              in
                if IntInf.<= (mult, zeroI) then lcmOrd else IntInf.* (mult, lcmOrd)
              end
            else
              lcmOrd
        in
          ({value = est, provenance = MathError.Probable}, rng1)
        end

  fun centralizerSample (bdg : budget) (g : 'g t, x : 'g, trials : int, rng : Random.gen)
      : 'g list * Random.gen =
    if trials < 0 then
      MathError.raiseError
        (MathError.Domain, "BlackBoxGroup.centralizerSample", "trials must be >= 0")
    else
      let
        val ctx = #ctx g
        val cmp = #compare ctx
        val eq = #equal ctx
        val mul = #mul ctx
        val isId = #isIdentity ctx
        fun commutes y = eq (mul (x, y), mul (y, x))
        fun insertIfComm (y, s) =
          if isId y orelse not (commutes y) then s
          else #1 (avlInsertKeepFirst cmp (s, y, ()))
        val initSet0 = insertIfComm (x, Leaf)
        val initSet = Vector.foldl insertIfComm initSet0 (#gens g)
        val isInvolution = not (isId x) andalso isId (mul (x, x))
        val maxT = Int.min (trials, #maxIters (#math bdg))
        val (proc0, rng0) = initRandomProcess defaultPrOpts (g, rng)
        fun loop (0, _, r, seen, _) = (avlKeys seen, r)
          | loop (k, proc, r, seen, conjTbl) =
              let
                val (y, proc', r') = random (proc, r)
                val seen1 = insertIfComm (y, seen)
                val conjX = GroupOps.conjugate ctx (x, y)
                val (seen2, conjTbl') =
                  case avlFind cmp (conjTbl, conjX) of
                    SOME prev =>
                      (* prev^-1 * x * prev = y^-1 * x * y => y * prev^-1 in C_G(x) *)
                      (insertIfComm (mul (y, #inv ctx prev), seen1), conjTbl)
                  | NONE =>
                      (seen1, #1 (avlInsertKeepFirst cmp (conjTbl, conjX, y)))
                val seen3 =
                  if isInvolution then
                    let val c = GroupOps.commutator ctx (x, y) in
                      case GroupOps.elemOrder bdg ctx c of
                        SOME m =>
                          if IntInf.rem (m, twoI) = oneI then
                            let val half = IntInf.quot (m, twoI) in
                              insertIfComm (mul (y, #pow ctx (c, half)), seen2)
                            end
                          else
                            let
                              val half = IntInf.quot (m, twoI)
                              val sA = insertIfComm (#pow ctx (c, half), seen2)
                              val c2 = GroupOps.commutator ctx (x, #inv ctx y)
                            in
                              case GroupOps.elemOrder bdg ctx c2 of
                                SOME m2 =>
                                  if IntInf.rem (m2, twoI) = zeroI then
                                    insertIfComm (#pow ctx (c2, IntInf.quot (m2, twoI)), sA)
                                  else
                                    insertIfComm (mul (#inv ctx y, #pow ctx (c2, IntInf.quot (m2, twoI))), sA)
                              | NONE => sA
                            end
                      | NONE => seen2
                    end
                  else
                    seen2
              in
                loop (k - 1, proc', r', seen3, conjTbl')
              end
      in
        loop (maxT, proc0, rng0, initSet, Leaf)
      end

  fun homFromImages (g : 'a t, dst : 'b RingCtx.group_ctx, images : 'b list)
      : ('a witness, 'b) MathMap.hom =
    let
      val imgVec = Vector.fromList images
    in
      if Vector.length imgVec <> numGenerators g then
        MathError.raiseError
          (MathError.DimensionMismatch, "BlackBoxGroup.homFromImages",
           "expected " ^ Int.toString (numGenerators g) ^ " images, got " ^ Int.toString (Vector.length imgVec))
      else
        MathMap.makeHom {
          kind = MathMap.GroupHom,
          map = MathMap.totalMap {
            domainName = "BlackBoxGroup(" ^ #name (#ctx g) ^ ")",
            codomainName = #name dst,
            apply = fn (w : 'a witness) => SlpGroup.evaluate dst (#slp w, imgVec),
            preimageOpt = NONE
          },
          isInjectiveOpt = NONE,
          isSurjectiveOpt = NONE,
          kernelGensOpt = NONE,
          imageGensOpt = SOME images
        }
    end
end
