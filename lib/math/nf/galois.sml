(* Galois group computation (Allombert weakly-super-solvable `galoisinit`,
   Stauduhar `polgalois` + `galdata`/`galpol` readers), group structure,
   character tables, Artin resolvents, fixed fields, and subgroup/subfield
   lattices.

   Implements: GALOIS *)

structure Galois :> GALOIS =
struct
  (* ---- Constants and helpers ---- *)

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val threeI : IntInf.int = IntInf.fromInt 3
  val fourI : IntInf.int = IntInf.fromInt 4
  val fiveI : IntInf.int = IntInf.fromInt 5

  type subgroup = {
    gens : Perm.t list,
    orders : int list
  }

  type group_id = {
    order : int,
    sign : int,
    index : int,
    name : string
  }

  type char_table = {
    conjClasses : Perm.t list list,
    table : ComplexBall.t vector vector
  }

  type gal_hook = {
    readBytes : string -> Word8Vector.vector option,
    readNames : int -> string vector option,
    readPolText : int * int * string -> string option
  }

  type t = {
    pol : IntPoly.t,
    nfRef : Nf.t option ref,
    deg : int,
    prime : IntInf.int,
    liftExp : int,
    modulus : IntInf.int,
    padicRoots : IntInf.int vector,
    perms : Perm.t vector,
    autPols : RatPoly.t vector,
    gens : Perm.t list,
    orders : int list,
    isWss : bool
  }

  fun getNf (g : t) : Nf.t =
    case !(#nfRef g) of
      SOME nf => nf
    | NONE =>
        let val nf = Nf.init {poly = #pol g, prec = 128, partialMaxOrder = (#deg g >= 12)} in
          #nfRef g := SOME nf;
          nf
        end

  fun gcdInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    let
      fun go (x, y) = if y = zeroI then x else go (y, IntInf.rem (x, y))
    in
      go (IntInf.abs a, IntInf.abs b)
    end

  fun lcmInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    if a = zeroI orelse b = zeroI then zeroI
    else IntInf.* (IntInf.quot (a, gcdInf (a, b)), b)

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    let
      fun go (base, k, acc) =
        if k <= 0 then acc
        else
          let val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc
          in go (IntInf.* (base, base), k div 2, acc') end
    in
      go (b, e, oneI)
    end

  fun powMod (base : IntInf.int, exp : IntInf.int, m : IntInf.int) : IntInf.int =
    if m = oneI then zeroI
    else
      let
        fun go (b, e, acc) =
          if e = zeroI then acc
          else
            let
              val acc' =
                if IntInf.andb (e, oneI) <> zeroI then IntInf.mod (IntInf.* (acc, b), m)
                else acc
              val b' = IntInf.mod (IntInf.* (b, b), m)
            in
              go (b', IntInf.~>> (e, 0w1), acc')
            end
      in
        go (IntInf.mod (base, m), exp, oneI)
      end

  fun invModOpt (a : IntInf.int, m : IntInf.int) : IntInf.int option =
    let
      val {g, u, ...} = FactorInt.gcdExt (IntInf.mod (a, m), m)
    in
      if g = oneI then SOME (IntInf.mod (u, m)) else NONE
    end

  fun invMod (a : IntInf.int, m : IntInf.int) : IntInf.int =
    case invModOpt (a, m) of
      SOME v => v
    | NONE => MathError.raiseError (MathError.DivByZero, "Galois.invMod", "non-invertible residue")

  fun evalIntPolyMod (p : IntPoly.t, x : IntInf.int, m : IntInf.int) : IntInf.int =
    let
      val d = IntPoly.degree p
      fun go (i, acc) =
        if i < 0 then acc
        else go (i - 1, IntInf.mod (IntInf.+ (IntInf.* (acc, x), IntPoly.coeff (p, i)), m))
    in
      if d < 0 then zeroI else go (d, zeroI)
    end

  fun evalRatPolyMod (p : RatPoly.t, x : IntInf.int, m : IntInf.int) : IntInf.int =
    let
      val (prim, den) = RatPoly.clearDenom p
      val v = evalIntPolyMod (prim, x, m)
    in
      IntInf.mod (IntInf.* (v, invMod (den, m)), m)
    end

  fun evalRatPolyModPol (p : RatPoly.t, arg : RatPoly.t, modulus : RatPoly.t) : RatPoly.t =
    let
      val d = RatPoly.degree p
      fun rem x = #2 (RatPoly.divRem (x, modulus))
      fun go (i, acc) =
        if i < 0 then acc
        else
          let val ci = RatPoly.const (RatPoly.coeff (p, i))
          in go (i - 1, rem (RatPoly.add (RatPoly.mul (acc, arg), ci))) end
    in
      if d < 0 then RatPoly.zero else go (d, RatPoly.zero)
    end

  fun evalIntPolyAtRatPolyMod (p : IntPoly.t, arg : RatPoly.t, modulus : RatPoly.t) : RatPoly.t =
    evalRatPolyModPol (RatPoly.fromIntPoly p, arg, modulus)

  fun intPolyRemMonic (a : IntPoly.t, m : IntPoly.t) : IntPoly.t =
    let
      val dm = IntPoly.degree m
      val da = IntPoly.degree a
    in
      if da < dm then a
      else
        let
          val arr = Array.tabulate (da + 1, fn i => IntPoly.coeff (a, i))
          fun loop d =
            if d < dm then ()
            else
              let
                val c = Array.sub (arr, d)
                val sh = d - dm
                fun subJ j =
                  if j > dm then ()
                  else (Array.update (arr, j + sh, IntInf.- (Array.sub (arr, j + sh), IntInf.* (c, IntPoly.coeff (m, j))));
                        subJ (j + 1))
              in
                if c <> zeroI then subJ 0 else ();
                loop (d - 1)
              end
          val () = loop da
        in
          IntPoly.fromCoeffs (Vector.tabulate (dm, fn i => Array.sub (arr, i)))
        end
    end

  fun evalIntPolyAtRatPolyIsZero (p : IntPoly.t, arg : RatPoly.t, m : IntPoly.t) : bool =
    let
      val dp = IntPoly.degree p
    in
      if dp < 0 then true
      else
        let
          val (aInt, den) = RatPoly.clearDenom arg
          (* Fast modular pre-check mod p2 = 1000000007 (or next prime not dividing den) *)
          val p2 =
            let
              fun pick k = if Prime.isPrime k andalso IntInf.rem (den, k) <> zeroI then k else pick (IntInf.+ (k, twoI))
            in
              pick (IntInf.fromInt 1000000007)
            end
          val invD = invMod (den, p2)
          val dm = IntPoly.degree m
          fun modRem (v : IntInf.int vector) : IntInf.int vector =
            let
              val arr = Array.tabulate (Vector.length v, fn i => IntInf.mod (Vector.sub (v, i), p2))
              fun loop d =
                if d < dm then ()
                else
                  let
                    val c = Array.sub (arr, d)
                    val sh = d - dm
                    fun subJ j =
                      if j > dm then ()
                      else (Array.update (arr, j + sh, IntInf.mod (IntInf.- (Array.sub (arr, j + sh),
                              IntInf.* (c, IntPoly.coeff (m, j))), p2));
                            subJ (j + 1))
                  in
                    if c <> zeroI then subJ 0 else ();
                    loop (d - 1)
                  end
              val () = loop (Vector.length v - 1)
            in
              Vector.tabulate (dm, fn i => Array.sub (arr, i))
            end
          fun modMul (x : IntInf.int vector, y : IntInf.int vector) : IntInf.int vector =
            let
              val arr = Array.array (2 * dm, zeroI)
              fun li i =
                if i >= dm then ()
                else
                  let
                    val xi = Vector.sub (x, i)
                    fun lj j =
                      if j >= dm then ()
                      else (Array.update (arr, i + j, IntInf.mod (IntInf.+ (Array.sub (arr, i + j),
                              IntInf.* (xi, Vector.sub (y, j))), p2));
                            lj (j + 1))
                  in
                    if xi <> zeroI then lj 0 else ();
                    li (i + 1)
                  end
              val () = li 0
            in
              modRem (Array.vector arr)
            end
          val aMod = modRem (Vector.tabulate (Int.max (dm, IntPoly.degree aInt + 1), fn i =>
            IntInf.mod (IntInf.* (IntPoly.coeff (aInt, i), invD), p2)))
          fun hornerMod (i, acc) =
            if i < 0 then acc
            else
              let
                val prd = modMul (acc, aMod)
                val ci = IntInf.mod (IntPoly.coeff (p, i), p2)
                val next = Vector.tabulate (dm, fn j =>
                  if j = 0 then IntInf.mod (IntInf.+ (Vector.sub (prd, 0), ci), p2)
                  else Vector.sub (prd, j))
              in
                hornerMod (i - 1, next)
              end
          val accMod = hornerMod (dp, Vector.tabulate (dm, fn _ => zeroI))
        in
          if not (Vector.all (fn x => x = zeroI) accMod) then false
          else
            let
              fun hornerExact (i, acc, dPow) =
                if i < 0 then acc
                else
                  let
                    val ci = IntInf.* (IntPoly.coeff (p, i), dPow)
                    val next = intPolyRemMonic (IntPoly.add (IntPoly.mul (acc, aInt), IntPoly.const ci), m)
                  in
                    hornerExact (i - 1, next, IntInf.* (dPow, den))
                  end
            in
              IntPoly.isZero (hornerExact (dp - 1, IntPoly.const (IntPoly.coeff (p, dp)), den))
            end
        end
    end

  fun mergeSortBy (cmp : 'a * 'a -> order) (xs : 'a list) : 'a list =
    let
      fun split [] = ([], [])
        | split [a] = ([a], [])
        | split (a :: b :: r) =
            let val (l, rt) = split r
            in (a :: l, b :: rt) end
      fun merge ([], ys) = ys
        | merge (xs0, []) = xs0
        | merge (a :: as0, b :: bs0) =
            case cmp (a, b) of
              GREATER => b :: merge (a :: as0, bs0)
            | _ => a :: merge (as0, b :: bs0)
      fun sort [] = []
        | sort [a] = [a]
        | sort l =
            let val (l1, l2) = split l
            in merge (sort l1, sort l2) end
    in
      sort xs
    end

  fun cmpIntList ([], []) = EQUAL
    | cmpIntList ([], _ :: _) = LESS
    | cmpIntList (_ :: _, []) = GREATER
    | cmpIntList (a :: as0, b :: bs0) =
        case Int.compare (a, b) of
          EQUAL => cmpIntList (as0, bs0)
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

  fun dedupPerms (ps : Perm.t list) : Perm.t list =
    let
      val sorted = mergeSortBy cmpPerm ps
      fun go ([], acc) = List.rev acc
        | go ([x], acc) = List.rev (x :: acc)
        | go (x :: y :: rest, acc) =
            if x = y then go (y :: rest, acc) else go (y :: rest, x :: acc)
    in
      go (sorted, [])
    end

  fun permPow (p : Perm.t, k : int) : Perm.t =
    let
      val n = Perm.degree p
      fun go (base, e, acc) =
        if e <= 0 then acc
        else
          let val acc' = if e mod 2 = 1 then Perm.compose (acc, base) else acc
          in go (Perm.compose (base, base), e div 2, acc') end
    in
      if k < 0 then permPow (Perm.inv p, ~k)
      else go (p, k, Perm.identity n)
    end

  (* ---- Permutation group closure, orbits, conjugacy, WSS series ---- *)

  fun generateGroup (deg : int, gens : Perm.t list) : Perm.t vector =
    let
      val id = Perm.identity deg
      val cleanGens = List.filter (fn g => g <> id) gens
      fun insertSorted (x : Perm.t, []) = ([x], true)
        | insertSorted (x, y :: ys) =
            case cmpPerm (x, y) of
              EQUAL => (y :: ys, false)
            | LESS => (x :: y :: ys, true)
            | GREATER =>
                let val (ys', added) = insertSorted (x, ys)
                in (y :: ys', added) end
      fun close ([], known) = known
        | close (q :: qs, known) =
            let
              fun step ([], qAcc, kAcc) = (qAcc, kAcc)
                | step (g :: gs, qAcc, kAcc) =
                    let
                      val p1 = Perm.compose (q, g)
                      val (k1, add1) = insertSorted (p1, kAcc)
                      val q1 = if add1 then p1 :: qAcc else qAcc
                      val p2 = Perm.compose (g, q)
                      val (k2, add2) = insertSorted (p2, k1)
                      val q2 = if add2 then p2 :: q1 else q1
                    in
                      step (gs, q2, k2)
                    end
              val (newQ, newKnown) = step (cleanGens, qs, known)
            in
              close (newQ, newKnown)
            end
      val allSorted = close ([id], [id])
      val rest = List.filter (fn p => p <> id) allSorted
    in
      Vector.fromList (id :: rest)
    end

  fun buildGroupTable (perms : Perm.t vector)
      : {n : int, mulTbl : int vector vector, invTbl : int vector, findIdx : Perm.t -> int option} =
    let
      val n = Vector.length perms
      val indexed = Vector.tabulate (n, fn i => (Vector.sub (perms, i), i))
      val sorted = Vector.fromList (mergeSortBy (fn ((a, _), (b, _)) => cmpPerm (a, b))
        (List.tabulate (n, fn i => Vector.sub (indexed, i))))
      fun findIdx (p : Perm.t) : int option =
        let
          fun bsearch (lo, hi) =
            if lo > hi then NONE
            else
              let
                val mid = lo + (hi - lo) div 2
                val (pm, idx) = Vector.sub (sorted, mid)
              in
                case cmpPerm (p, pm) of
                  EQUAL => SOME idx
                | LESS => bsearch (lo, mid - 1)
                | GREATER => bsearch (mid + 1, hi)
              end
        in
          bsearch (0, n - 1)
        end
      val invTbl = Vector.tabulate (n, fn i =>
        case findIdx (Perm.inv (Vector.sub (perms, i))) of
          SOME j => j
        | NONE => MathError.raiseError (MathError.Domain, "Galois", "group not closed under inverse"))
      val mulTbl = Vector.tabulate (n, fn i =>
        let val pi = Vector.sub (perms, i) in
          Vector.tabulate (n, fn j =>
            case findIdx (Perm.compose (pi, Vector.sub (perms, j))) of
              SOME k => k
            | NONE => MathError.raiseError (MathError.Domain, "Galois", "group not closed under multiplication"))
        end)
    in
      {n = n, mulTbl = mulTbl, invTbl = invTbl, findIdx = findIdx}
    end

  fun closureMask (n : int, mulTbl : int vector vector, baseMask : IntInf.int, newGen : int) : IntInf.int =
    let
      fun bitOf i = IntInf.<< (oneI, Word.fromInt i)
      fun hasBit (m, i) = IntInf.andb (m, bitOf i) <> zeroI
      fun extractList m =
        let
          fun go (i, acc) =
            if i >= n then acc
            else if hasBit (m, i) then go (i + 1, i :: acc)
            else go (i + 1, acc)
        in
          go (0, [])
        end
      val initElems = extractList baseMask
      val m0 = IntInf.orb (baseMask, bitOf newGen)
      fun step (queue : int list, mask : IntInf.int, gens : int list) : IntInf.int =
        case queue of
          [] => mask
        | x :: xs =>
            let
              val rowX = Vector.sub (mulTbl, x)
              fun addElem (idx, (qA, mA)) =
                if hasBit (mA, idx) then (qA, mA)
                else (idx :: qA, IntInf.orb (mA, bitOf idx))
              val (q1, m1) = List.foldl (fn (g, acc) =>
                let
                  val xg = Vector.sub (rowX, g)
                  val gx = Vector.sub (Vector.sub (mulTbl, g), x)
                in
                  addElem (gx, addElem (xg, acc))
                end) (xs, mask) gens
            in
              step (q1, m1, gens)
            end
      val gens = newGen :: initElems
    in
      step (newGen :: initElems, m0, gens)
    end

  fun maskCardinality (n : int, mask : IntInf.int) : int =
    let
      fun go (i, acc) =
        if i >= n then acc
        else if IntInf.andb (mask, IntInf.<< (oneI, Word.fromInt i)) <> zeroI then go (i + 1, acc + 1)
        else go (i + 1, acc)
    in
      go (0, 0)
    end

  fun maskToIndices (n : int, mask : IntInf.int) : int list =
    let
      fun go (i, acc) =
        if i >= n then List.rev acc
        else if IntInf.andb (mask, IntInf.<< (oneI, Word.fromInt i)) <> zeroI then go (i + 1, i :: acc)
        else go (i + 1, acc)
    in
      go (0, [])
    end

  (* Check whether `hMask` is normal in `perms` and return quotient cosets/group if needed *)
  fun isMaskNormal (n : int, mulTbl : int vector vector, invTbl : int vector, hMask : IntInf.int, genIdxs : int list) : bool =
    let
      val hElems = maskToIndices (n, hMask)
      fun hasBit i = IntInf.andb (hMask, IntInf.<< (oneI, Word.fromInt i)) <> zeroI
    in
      List.all (fn g =>
        let val gInv = Vector.sub (invTbl, g) in
          List.all (fn h =>
            let
              val gh = Vector.sub (Vector.sub (mulTbl, g), h)
              val ghgInv = Vector.sub (Vector.sub (mulTbl, gh), gInv)
            in
              hasBit ghgInv
            end) hElems
        end) genIdxs
    end

  (* Minimal generators and relative orders of a subgroup given by `hMask` *)
  fun gensOfMask (n : int, perms : Perm.t vector, mulTbl : int vector vector, hMask : IntInf.int) : Perm.t list * int list =
    let
      val idBit = oneI
      val idxs = List.filter (fn i => i <> 0) (maskToIndices (n, hMask))
      fun loop ([], curMask, curOrd, accGens, accOrds) = (List.rev accGens, List.rev accOrds)
        | loop (i :: rest, curMask, curOrd, accGens, accOrds) =
            if IntInf.andb (curMask, IntInf.<< (oneI, Word.fromInt i)) <> zeroI then
              loop (rest, curMask, curOrd, accGens, accOrds)
            else
              let
                val p = Vector.sub (perms, i)
                val nextMask = closureMask (n, mulTbl, curMask, i)
                val nextOrd = maskCardinality (n, nextMask)
                val relOrd = nextOrd div curOrd
              in
                loop (rest, nextMask, nextOrd, p :: accGens, relOrd :: accOrds)
              end
    in
      loop (idxs, idBit, 1, [], [])
    end

  (* Find WSS normal series `{1} = H_0 <| H_1 <| ... <| H_k <= G` if `G` is WSS *)
  fun findWssSeries (perms : Perm.t vector) : (bool * Perm.t list * int list) =
    let
      val {n, mulTbl, invTbl, ...} = buildGroupTable perms
      val deg = if n = 0 then 0 else Perm.degree (Vector.sub (perms, 0))
    in
      if n <= 1 then (true, [], [])
      else
        let
          val (_, allGens, _) =
            let
              val (gs, os) = gensOfMask (n, perms, mulTbl, IntInf.- (IntInf.<< (oneI, Word.fromInt n), oneI))
            in
              (n, gs, os)
            end
          val genIdxs =
            let
              val {findIdx, ...} = buildGroupTable perms
            in
              List.mapPartial findIdx allGens
            end
          fun checkQuotientSpecial (hMask : IntInf.int, hOrd : int)
              : (Perm.t list * int list) option =
            let
              val qOrd = n div hOrd
            in
              if qOrd <> 12 andalso qOrd <> 24 andalso qOrd <> 36 then NONE
              else
                let
                  (* Build cosets of H in G *)
                  val hElems = maskToIndices (n, hMask)
                  fun cosetOf x =
                    List.foldl (fn (h, m) =>
                      IntInf.orb (m, IntInf.<< (oneI, Word.fromInt (Vector.sub (Vector.sub (mulTbl, x), h)))))
                      zeroI hElems
                  fun collectCosets (i, seen, acc) =
                    if i >= n then List.rev acc
                    else if IntInf.andb (seen, IntInf.<< (oneI, Word.fromInt i)) <> zeroI then
                      collectCosets (i + 1, seen, acc)
                    else
                      let val cm = cosetOf i
                      in collectCosets (i + 1, IntInf.orb (seen, cm), (i, cm) :: acc) end
                  val cosets = collectCosets (0, zeroI, [])
                  val repVec = Vector.fromList (List.map #1 cosets)
                  val maskVec = Vector.fromList (List.map #2 cosets)
                  fun cosetIdx x =
                    let
                      val bit = IntInf.<< (oneI, Word.fromInt x)
                      fun find j =
                        if IntInf.andb (Vector.sub (maskVec, j), bit) <> zeroI then j
                        else find (j + 1)
                    in
                      find 0
                    end
                  val qMul = Vector.tabulate (qOrd, fn i =>
                    let val ri = Vector.sub (repVec, i) in
                      Vector.tabulate (qOrd, fn j =>
                        cosetIdx (Vector.sub (Vector.sub (mulTbl, ri), Vector.sub (repVec, j))))
                    end)
                  fun qPow (x, k) =
                    let
                      fun go (e, acc) =
                        if e <= 0 then acc
                        else go (e - 1, Vector.sub (Vector.sub (qMul, acc), x))
                    in
                      go (k, 0)
                    end
                  fun qElemOrder x =
                    let
                      fun go (k, cur) = if cur = 0 then k else go (k + 1, Vector.sub (Vector.sub (qMul, cur), x))
                    in
                      go (1, x)
                    end
                  val qOrds = Vector.tabulate (qOrd, qElemOrder)
                  fun countOrd k =
                    let
                      fun go (i, c) = if i >= qOrd then c else go (i + 1, if Vector.sub (qOrds, i) = k then c + 1 else c)
                    in
                      go (0, 0)
                    end
                  fun qCenterSize () =
                    let
                      fun inZ x =
                        let
                          fun chk y =
                            if y >= qOrd then true
                            else Vector.sub (Vector.sub (qMul, x), y) = Vector.sub (Vector.sub (qMul, y), x)
                                 andalso chk (y + 1)
                        in
                          chk 0
                        end
                      fun cnt (x, acc) = if x >= qOrd then acc else cnt (x + 1, if inZ x then acc + 1 else acc)
                    in
                      cnt (0, 0)
                    end
                  fun findIdxByPred p =
                    let
                      fun go i = if i >= qOrd then NONE else if p i then SOME i else go (i + 1)
                    in
                      go 0
                    end
                in
                  if qOrd = 12 then
                    (* A4 has 3 elements of order 2 and 8 of order 3 *)
                    if countOrd 2 = 3 andalso countOrd 3 = 8 then
                      let
                        val a1 = Option.valOf (findIdxByPred (fn x => Vector.sub (qOrds, x) = 2))
                        val a2 = Option.valOf (findIdxByPred (fn x => x <> a1 andalso Vector.sub (qOrds, x) = 2))
                        val b = Option.valOf (findIdxByPred (fn x => Vector.sub (qOrds, x) = 3))
                      in
                        SOME ([Vector.sub (perms, Vector.sub (repVec, a1)),
                               Vector.sub (perms, Vector.sub (repVec, a2)),
                               Vector.sub (perms, Vector.sub (repVec, b))], [2, 2, 3])
                      end
                    else NONE
                  else if qOrd = 24 then
                    (* S4 has center = 1, 9 elements of order 2, 8 of order 3, 6 of order 4 *)
                    if qCenterSize () = 1 andalso countOrd 2 = 9 andalso countOrd 3 = 8 andalso countOrd 4 = 6 then
                      let
                        (* V4 normal subgroup of S4: elements of order 2 with centralizer of order 8 *)
                        val v4 = List.filter (fn x =>
                          Vector.sub (qOrds, x) = 2 andalso
                          let
                            val cSize =
                              let
                                fun cc (y, acc) =
                                  if y >= qOrd then acc
                                  else
                                    let val prod1 = Vector.sub (Vector.sub (qMul, y), x)
                                        val prod2 = Vector.sub (Vector.sub (qMul, x), y)
                                    in cc (y + 1, if prod1 = prod2 then acc + 1 else acc) end
                              in
                                cc (0, 0)
                              end
                          in
                            (* In S4, V4 elements have centralizer of order 8, transpositions have centralizer of order 4 *)
                            cSize = 8
                          end) (List.tabulate (qOrd, fn i => i))
                        val a1 = List.nth (v4, 0)
                        val a2 = List.nth (v4, 1)
                        val b = Option.valOf (findIdxByPred (fn x => Vector.sub (qOrds, x) = 3))
                        val t = Option.valOf (findIdxByPred (fn x =>
                          Vector.sub (qOrds, x) = 2 andalso not (List.exists (fn v => v = x) v4)))
                      in
                        SOME ([Vector.sub (perms, Vector.sub (repVec, a1)),
                               Vector.sub (perms, Vector.sub (repVec, a2)),
                               Vector.sub (perms, Vector.sub (repVec, b)),
                               Vector.sub (perms, Vector.sub (repVec, t))], [2, 2, 3, 2])
                      end
                    else NONE
                  else
                    (* (3x3):4 = GAP(36, 9) has center = 1, 8 elements of order 3, 18 of order 4, 9 of order 2 *)
                    if qCenterSize () = 1 andalso countOrd 3 = 8 andalso countOrd 4 = 18 andalso countOrd 2 = 9 then
                      let
                        val elts3 = List.filter (fn x => Vector.sub (qOrds, x) = 3) (List.tabulate (qOrd, fn i => i))
                        val a1 = List.hd elts3
                        val a2 = Option.valOf (List.find (fn x => x <> a1 andalso x <> qPow (a1, 2)) elts3)
                        val c = Option.valOf (findIdxByPred (fn x => Vector.sub (qOrds, x) = 4))
                      in
                        SOME ([Vector.sub (perms, Vector.sub (repVec, a1)),
                               Vector.sub (perms, Vector.sub (repVec, a2)),
                               Vector.sub (perms, Vector.sub (repVec, c))], [3, 3, 4])
                      end
                    else NONE
                end
            end

          fun step (hMask : IntInf.int, hOrd : int, accG : Perm.t list, accO : int list)
              : (bool * Perm.t list * int list) =
            if hOrd = n then (true, List.rev accG, List.rev accO)
            else
              case checkQuotientSpecial (hMask, hOrd) of
                SOME (topG, topO) => (true, List.rev accG @ topG, List.rev accO @ topO)
              | NONE =>
                  let
                    fun hasBit (m, i) = IntInf.andb (m, IntInf.<< (oneI, Word.fromInt i)) <> zeroI
                    fun findNext i =
                      if i >= n then NONE
                      else if hasBit (hMask, i) then findNext (i + 1)
                      else
                        let
                          val nextMask = closureMask (n, mulTbl, hMask, i)
                          val nextOrd = maskCardinality (n, nextMask)
                          val ratio = nextOrd div hOrd
                        in
                          if Prime.isPrime (IntInf.fromInt ratio) andalso
                             isMaskNormal (n, mulTbl, invTbl, nextMask, genIdxs)
                          then SOME (i, ratio, nextMask, nextOrd)
                          else findNext (i + 1)
                        end
                  in
                    case findNext 1 of
                      SOME (i, pOrd, nextMask, nextOrd) =>
                        step (nextMask, nextOrd, Vector.sub (perms, i) :: accG, pOrd :: accO)
                    | NONE =>
                        let
                          val fullMask = IntInf.- (IntInf.<< (oneI, Word.fromInt n), oneI)
                          val (gs, os) = gensOfMask (n, perms, mulTbl, fullMask)
                        in
                          (false, gs, os)
                        end
                  end
        in
          step (oneI, 1, [], [])
        end
    end

  (* ---- Allombert p-adic Galois group initialization ---- *)

  fun henselLiftRoots (poly : IntPoly.t, rootsModP : IntInf.int list, p : IntInf.int, targetExp : int)
      : IntInf.int vector =
    let
      val dPoly = IntPoly.deriv poly
      fun liftOne (r0 : IntInf.int) : IntInf.int =
        let
          fun loop (curExp : int, curMod : IntInf.int, r : IntInf.int) : IntInf.int =
            if curExp >= targetExp then
              IntInf.mod (r, powInf (p, targetExp))
            else
              let
                val nextExp = Int.min (targetExp, curExp * 2)
                val nextMod = powInf (p, nextExp)
                val fr = evalIntPolyMod (poly, r, nextMod)
                val dfr = evalIntPolyMod (dPoly, r, nextMod)
                val invDf = invMod (dfr, nextMod)
                val rNext = IntInf.mod (IntInf.- (r, IntInf.* (fr, invDf)), nextMod)
              in
                loop (nextExp, nextMod, rNext)
              end
        in
          loop (1, p, IntInf.mod (r0, p))
        end
    in
      Vector.fromList (List.map liftOne rootsModP)
    end

  fun gcdModPrime (aIn : IntPoly.t, bIn : IntPoly.t, p : IntInf.int) : int =
    let
      fun norm v =
        let
          fun top i = if i < 0 then ~1 else if Vector.sub (v, i) <> zeroI then i else top (i - 1)
          val d = top (Vector.length v - 1)
        in
          if d < 0 then Vector.fromList [] else Vector.tabulate (d + 1, fn i => Vector.sub (v, i))
        end
      fun ofPoly q =
        let val d = IntPoly.degree q in
          if d < 0 then Vector.fromList []
          else norm (Vector.tabulate (d + 1, fn i => IntInf.mod (IntPoly.coeff (q, i), p)))
        end
      fun rem (a : IntInf.int vector, b : IntInf.int vector) : IntInf.int vector =
        let
          val db = Vector.length b - 1
          val invLb = invMod (Vector.sub (b, db), p)
          val cur = Array.tabulate (Vector.length a, fn i => Vector.sub (a, i))
          fun degHi i = if i < 0 then ~1 else if Array.sub (cur, i) <> zeroI then i else degHi (i - 1)
          fun loop d =
            if d < db then ()
            else
              let
                val f = IntInf.mod (IntInf.* (Array.sub (cur, d), invLb), p)
                val sh = d - db
                fun subJ j =
                  if j > db then ()
                  else (Array.update (cur, j + sh, IntInf.mod (IntInf.- (Array.sub (cur, j + sh),
                          IntInf.* (f, Vector.sub (b, j))), p));
                        subJ (j + 1))
              in
                subJ 0;
                Array.update (cur, d, zeroI);
                loop (degHi (d - 1))
              end
          val () = loop (degHi (Array.length cur - 1))
        in
          norm (Array.vector cur)
        end
      fun gcdV (a, b) = if Vector.length b = 0 then Vector.length a - 1 else gcdV (b, rem (a, b))
    in
      gcdV (ofPoly aIn, ofPoly bIn)
    end

  fun findSplitPrime (poly : IntPoly.t, primeOpt : IntInf.int option)
      : (IntInf.int * IntInf.int list) option =
    let
      val n = IntPoly.degree poly
      val dPoly = IntPoly.deriv poly
      fun tryPrime (p : IntInf.int) : (bool * IntInf.int list option) =
        if gcdModPrime (poly, dPoly, p) > 0 then (true, NONE)
        else
          let
            val (_, facs) = PolyCtx.factorModPrime (p, poly)
            val degs = List.map (fn (f, _) => IntPoly.degree f) facs
          in
            case degs of
              [] => (false, NONE)
            | d0 :: ds =>
                if not (List.all (fn d => d = d0) ds) then (false, NONE)
                else if d0 = 1 then
                  let
                    val rs = List.map (fn (f, _) =>
                      let val c0 = IntPoly.coeff (f, 0)
                          val c1 = IntPoly.coeff (f, 1)
                      in IntInf.mod (IntInf.* (IntInf.~ c0, invMod (c1, p)), p) end) facs
                    val rsSorted = mergeSortBy IntInf.compare rs
                  in
                    (true, SOME rsSorted)
                  end
                else (true, NONE)
          end
      val optRes =
        case primeOpt of
          SOME p0 =>
            if IntInf.< (p0, twoI) then
              MathError.raiseError (MathError.Domain, "Galois.init", "prime hint must be >= 2")
            else if not (Prime.isPrime p0) then
              MathError.raiseError (MathError.NotPrime, "Galois.init", "prime hint must be prime")
            else
              (case tryPrime p0 of
                 (true, SOME rs) => SOME (p0, rs)
               | (false, _) => NONE
               | _ => NONE)
        | NONE => NONE
    in
      case optRes of
        SOME res => SOME res
      | NONE =>
          let
            fun scan (pInt : int, unramCount : int, found : (IntInf.int * IntInf.int list) option) =
              if unramCount >= 24 andalso Option.isSome found then found
              else if pInt > 100000 then found
              else
                let val p = IntInf.fromInt pInt in
                  if not (Prime.isPrime p) then scan (pInt + 1, unramCount, found)
                  else
                    case tryPrime p of
                      (false, _) => NONE
                    | (true, NONE) => scan (pInt + 1, unramCount + 1, found)
                    | (true, SOME rs) =>
                        let val f' = case found of NONE => SOME (p, rs) | SOME _ => found
                        in
                          if unramCount + 1 >= 12 then f'
                          else scan (pInt + 1, unramCount + 1, f')
                        end
                end
          in
            scan (2, 0, NONE)
          end
    end

  (* Babai nearest-plane preparation and query against LLL-reduced basis rows `bRows` (n x n) *)
  fun babaiPrepare (bRows : IntMat.t) =
    let
      val n = IntMat.rows bRows
      (* Gram-Schmidt over Q for Babai nearest plane *)
      val bStar = Array.tabulate (n, fn _ => Array.array (n, Rational.zero))
      val bNorm = Array.array (n, Rational.zero)
      fun initGS i =
        if i >= n then ()
        else
          let
            val rowI = Array.sub (bStar, i)
            fun copyJ j =
              if j >= n then ()
              else (Array.update (rowI, j, Rational.fromIntInf (IntMat.sub (bRows, i, j))); copyJ (j + 1))
            val () = copyJ 0
            fun subK k =
              if k >= i then ()
              else
                let
                  val rowK = Array.sub (bStar, k)
                  val nk = Array.sub (bNorm, k)
                  fun dot (j, acc) =
                    if j >= n then acc
                    else dot (j + 1, Rational.+ (acc, Rational.* (Array.sub (rowI, j), Array.sub (rowK, j))))
                  val dIK = dot (0, Rational.zero)
                  val mu = if Rational.isZero nk then Rational.zero else Rational./ (dIK, nk)
                  fun updJ j =
                    if j >= n then ()
                    else (Array.update (rowI, j, Rational.- (Array.sub (rowI, j), Rational.* (mu, Array.sub (rowK, j))));
                          updJ (j + 1))
                in
                  updJ 0;
                  subK (k + 1)
                end
            val () = subK 0
            fun normSq (j, acc) =
              if j >= n then acc
              else
                let val v = Array.sub (rowI, j)
                in normSq (j + 1, Rational.+ (acc, Rational.* (v, v))) end
            val () = Array.update (bNorm, i, normSq (0, Rational.zero))
          in
            initGS (i + 1)
          end
      val () = initGS 0
    in
      (bRows, bStar, bNorm)
    end

  fun babaiSolve (bRows : IntMat.t, bStar : Rational.t array array, bNorm : Rational.t array)
                 (target : IntInf.int vector) : IntInf.int vector =
    let
      val n = IntMat.rows bRows
      fun roundRat (num : IntInf.int, den : IntInf.int) : IntInf.int =
        let
          val (num', den') = if IntInf.< (den, zeroI) then (IntInf.~ num, IntInf.~ den) else (num, den)
          val s = IntInf.>= (num', zeroI)
          val a = IntInf.abs num'
          val q = IntInf.quot (IntInf.+ (IntInf.* (twoI, a), den'), IntInf.* (twoI, den'))
        in
          if s then q else IntInf.~ q
        end
      val rem = Array.tabulate (n, fn j => Vector.sub (target, j))
      fun stepK k =
        if k < 0 then ()
        else
          let
            val bkStar = Array.sub (bStar, k)
            val nk = Array.sub (bNorm, k)
            val muRat =
              if Rational.isZero nk then Rational.zero
              else
                let
                  fun dot (j, acc) =
                    if j >= n then acc
                    else dot (j + 1, Rational.+ (acc, Rational.* (Rational.fromIntInf (Array.sub (rem, j)),
                                                                  Array.sub (bkStar, j))))
                in
                  Rational./ (dot (0, Rational.zero), nk)
                end
            val c = roundRat (Rational.num muRat, Rational.den muRat)
            fun subJ j =
              if j >= n then ()
              else (Array.update (rem, j, IntInf.- (Array.sub (rem, j), IntInf.* (c, IntMat.sub (bRows, k, j))));
                    subJ (j + 1))
          in
            subJ 0;
            stepK (k - 1)
          end
      val () = stepK (n - 1)
    in
      Array.vector rem
    end

  fun allombertInit (polyIn : IntPoly.t, primeOpt : IntInf.int option, requireWss : bool) : t option =
    let
      val dPoly = IntPoly.degree polyIn
      val () =
        if dPoly < 1 then
          MathError.raiseError (MathError.Domain, "Galois.init", "polynomial degree must be >= 1")
        else ()
      val polyPrim = IntPoly.primitivePart polyIn
      val poly =
        if IntPoly.lead polyPrim = oneI then polyPrim
        else IntPoly.toMonic polyPrim
      val () =
        if requireWss andalso not (PolyFactor.isIrreducibleInt poly) then
          MathError.raiseError (MathError.NotIrreducible, "Galois.init", "polynomial must be irreducible over Q")
        else ()
    in
      if dPoly = 1 then
        let
          val nf1 = Nf.init {poly = poly, prec = 128, partialMaxOrder = false}
          val r0 = IntInf.~ (IntPoly.coeff (poly, 0))
          val p1 = Perm.identity 1
        in
          SOME {
            pol = poly,
            nfRef = ref (SOME nf1),
            deg = 1,
            prime = twoI,
            liftExp = 1,
            modulus = twoI,
            padicRoots = Vector.fromList [IntInf.mod (r0, twoI)],
            perms = Vector.fromList [p1],
            autPols = Vector.fromList [RatPoly.x],
            gens = [],
            orders = [],
            isWss = true
          }
        end
      else
        case findSplitPrime (poly, primeOpt) of
          NONE => NONE
        | SOME (p, rootsModP) =>
            let
              val usePowerBasis = dPoly >= 12
              val nfOpt =
                if usePowerBasis then NONE
                else SOME (Nf.init {poly = poly, prec = 128, partialMaxOrder = false})
              val polyRat = RatPoly.fromIntPoly poly
              val dPolyDeriv = IntPoly.deriv poly
              val invDeriv =
                if usePowerBasis then
                  let
                    val {g, u, ...} = RatPoly.gcdExt (RatPoly.fromIntPoly dPolyDeriv, polyRat)
                    val lc = RatPoly.coeff (g, 0)
                  in
                    #2 (RatPoly.divRem (RatPoly.scale (Rational.inv lc, u), polyRat))
                  end
                else RatPoly.zero
              val rBound = PolyFactor.rootsBound 64 polyRat
              val rCeil =
                case RealBall.ceil (RealBall.add 64 (rBound, RealBall.one)) of
                  SOME v => v
                | NONE => IntInf.fromInt 100
              val baseMinMod =
                IntInf.+ (IntInf.* (IntInf.fromInt (dPoly * 32), IntInf.* (rCeil, rCeil)), IntInf.fromInt 1024)
              val minMod =
                if usePowerBasis then
                  let
                    fun sumDeriv (k, rPow, acc) =
                      if k > dPoly then acc
                      else
                        let
                          val ck = IntInf.abs (IntPoly.coeff (poly, k))
                          val term = IntInf.* (IntInf.fromInt k, IntInf.* (ck, rPow))
                        in
                          sumDeriv (k + 1, IntInf.* (rPow, rCeil), IntInf.+ (acc, term))
                        end
                    val derivBound = sumDeriv (1, oneI, oneI)
                    val coeffBound = IntInf.* (IntInf.fromInt dPoly, IntInf.* (rCeil, derivBound))
                  in
                    IntInf.max (baseMinMod, powInf (IntInf.* (IntInf.fromInt dPoly, coeffBound), dPoly))
                  end
                else baseMinMod
              fun minExpForMod mTarget =
                let
                  fun go (e, pe) =
                    if IntInf.>= (pe, mTarget) then e
                    else go (e + 1, IntInf.* (pe, p))
                in
                  go (4, powInf (p, 4))
                end

              fun tryExp (e : int) : (IntInf.int * IntInf.int vector * RatPoly.t vector * Perm.t vector) option =
                let
                  val q = powInf (p, e)
                  val pRoots = henselLiftRoots (poly, rootsModP, p, e)
                  val r1 = Vector.sub (pRoots, 0)
                  val wVals =
                    case nfOpt of
                      SOME nf =>
                        let val zk = Nf.zk nf
                        in Vector.tabulate (dPoly, fn j => evalRatPolyMod (Vector.sub (zk, j), r1, q)) end
                    | NONE =>
                        let
                          val arr = Array.array (dPoly, oneI)
                          fun fill j =
                            if j >= dPoly then ()
                            else (Array.update (arr, j, IntInf.mod (IntInf.* (Array.sub (arr, j - 1), r1), q));
                                  fill (j + 1))
                        in
                          fill 1;
                          Array.vector arr
                        end
                  (* Find index j0 with gcd(wVals[j0], q) = 1 *)
                  val j0 =
                    let
                      fun find i =
                        if i >= dPoly then 0
                        else if gcdInf (Vector.sub (wVals, i), q) = oneI then i
                        else find (i + 1)
                    in
                      find 0
                    end
                  val wj0Inv = invMod (Vector.sub (wVals, j0), q)
                  (* Lattice rows: c in Z^dPoly with sum c_j w_j(r_1) == 0 (mod q) *)
                  val latRows = IntMat.fromRows (Vector.tabulate (dPoly, fn i =>
                    Vector.tabulate (dPoly, fn j =>
                      if i = j0 then (if j = j0 then q else zeroI)
                      else if j = j0 then IntInf.mod (IntInf.* (IntInf.~ (Vector.sub (wVals, i)), wj0Inv), q)
                      else if j = i then oneI
                      else zeroI)))
                  val latCols = IntMat.transpose latRows
                  val uLll = Lattice.lll {delta = Rational.make (threeI, fourI), removeDeps = false} latCols
                  val lllRows = IntMat.transpose (IntMat.mul (latCols, uLll))
                  val babaiCtx = babaiPrepare lllRows
                  val dR1 = if usePowerBasis then evalIntPolyMod (dPolyDeriv, r1, q) else oneI
                  fun solveForRoot (ri : IntInf.int) : RatPoly.t option =
                    let
                      val rhsMod = if usePowerBasis then IntInf.mod (IntInf.* (ri, dR1), q) else ri
                      val targ = Vector.tabulate (dPoly, fn j =>
                        if j = j0 then IntInf.mod (IntInf.* (rhsMod, wj0Inv), q) else zeroI)
                      val cVec = babaiSolve babaiCtx targ
                      val aPol =
                        case nfOpt of
                          SOME nf =>
                            let val eltK = Nf.fromCoords (Vector.map Rational.fromIntInf cVec)
                            in Nf.basisToAlg (nf, eltK) end
                        | NONE =>
                            let val lPol = RatPoly.fromIntPoly (IntPoly.fromCoeffs cVec)
                            in #2 (RatPoly.divRem (RatPoly.mul (lPol, invDeriv), polyRat)) end
                    in
                      if evalIntPolyAtRatPolyIsZero (poly, aPol, poly) then
                        SOME aPol
                      else NONE
                    end
                  fun collectAll (i, acc) =
                    if i >= dPoly then SOME (Vector.fromList (List.rev acc))
                    else
                      case solveForRoot (Vector.sub (pRoots, i)) of
                        SOME aPol => collectAll (i + 1, aPol :: acc)
                      | NONE => NONE
                in
                    case collectAll (0, []) of
                      NONE => NONE
                    | SOME autVec =>
                        let
                          fun permOfAut (aPol : RatPoly.t) : Perm.t option =
                            let
                              fun imgOf j =
                                let
                                  val y = evalRatPolyMod (aPol, Vector.sub (pRoots, j), p)
                                  fun findM m =
                                    if m >= dPoly then NONE
                                    else if IntInf.mod (Vector.sub (pRoots, m), p) = y then SOME (m + 1)
                                    else findM (m + 1)
                                in
                                  findM 0
                                end
                              fun gather (j, acc) =
                                if j >= dPoly then SOME (Perm.fromImages (Vector.fromList (List.rev acc)))
                                else
                                  case imgOf j of
                                    SOME m => gather (j + 1, m :: acc)
                                  | NONE => NONE
                            in
                              gather (0, [])
                            end
                          fun gatherPerms (i, acc) =
                            if i >= dPoly then SOME (Vector.fromList (List.rev acc))
                            else
                              case permOfAut (Vector.sub (autVec, i)) of
                                SOME pm => gatherPerms (i + 1, pm :: acc)
                              | NONE => NONE
                        in
                          case gatherPerms (0, []) of
                            NONE => NONE
                          | SOME permVec =>
                              (* Verify permutation at index 0 is identity and all distinct *)
                              let
                                val pList = List.tabulate (dPoly, fn i => Vector.sub (permVec, i))
                              in
                                if List.length (dedupPerms pList) = dPoly then
                                  SOME (q, pRoots, autVec, permVec)
                                else NONE
                              end
                        end
                  end

              val e0 = minExpForMod minMod
              val resOpt =
                case tryExp e0 of
                  SOME r => SOME (e0, r)
                | NONE =>
                    let val e1 = e0 * 2 in
                      case tryExp e1 of
                        SOME r => SOME (e1, r)
                      | NONE =>
                          let val e2 = e1 * 2 in
                            case tryExp e2 of
                              SOME r => SOME (e2, r)
                            | NONE => NONE
                          end
                    end
            in
              case resOpt of
                NONE => NONE
              | SOME (eFinal, (qFinal, pRoots, autVec, permVec)) =>
                  let
                    val (isWss, gens, orders) = findWssSeries permVec
                  in
                    if requireWss andalso not isWss then NONE
                    else
                      SOME {
                        pol = poly,
                        nfRef = ref nfOpt,
                        deg = dPoly,
                        prime = p,
                        liftExp = eFinal,
                        modulus = qFinal,
                        padicRoots = pRoots,
                        perms = permVec,
                        autPols = autVec,
                        gens = gens,
                        orders = orders,
                        isWss = isWss
                      }
                  end
            end
    end

  fun init (poly : IntPoly.t, primeOpt : IntInf.int option) : t option =
    allombertInit (poly, primeOpt, true)

  fun fastSplittingField (polyIn : IntPoly.t, degBoundOpt : int option)
      : IntPoly.t * (RatPoly.t list * int list) option =
    let
      val () =
        if IntPoly.degree polyIn < 1 then
          MathError.raiseError (MathError.Domain, "Galois.splittingInit",
            "polynomial degree must be >= 1")
        else ()
      val (_, rawFacs) = PolyFactor.factorIntPoly polyIn
      val nonLin = List.map (fn (f, _) =>
        if IntPoly.lead f = oneI then f else IntPoly.toMonic f)
        (List.filter (fn (f, _) => IntPoly.degree f >= 2) rawFacs)
      fun checkBound d =
        case degBoundOpt of
          NONE => ()
        | SOME maxD =>
            if d > maxD then
              MathError.raiseError (MathError.Budget, "Galois.splittingInit",
                "splitting field degree exceeds bound")
            else ()
    in
      case nonLin of
        [] => (IntPoly.x, NONE)
      | f0 :: restFacs =>
          let
            fun kNorm (m : RatPoly.t, a : RatPoly.t) : RatPoly.t = #2 (RatPoly.divRem (a, m))
            fun kAdd (a : RatPoly.t, b : RatPoly.t) : RatPoly.t = RatPoly.add (a, b)
            fun kSub (a : RatPoly.t, b : RatPoly.t) : RatPoly.t = RatPoly.sub (a, b)
            fun kMul (m : RatPoly.t, a : RatPoly.t, b : RatPoly.t) : RatPoly.t = kNorm (m, RatPoly.mul (a, b))
            fun kInv (m : RatPoly.t, a : RatPoly.t) : RatPoly.t =
              let
                val a0 = kNorm (m, a)
                val {g, u, ...} = RatPoly.gcdExt (a0, m)
                val lc = RatPoly.coeff (g, 0)
              in
                kNorm (m, RatPoly.scale (Rational.inv lc, u))
              end
            fun kEval (m : RatPoly.t, p : RatPoly.t, x : RatPoly.t) : RatPoly.t =
              let
                val d = RatPoly.degree p
                fun go (i, acc) =
                  if i < 0 then acc
                  else
                    let val ci = RatPoly.const (RatPoly.coeff (p, i)) in
                      go (i - 1, kAdd (kMul (m, acc, x), ci))
                    end
              in
                if d < 0 then RatPoly.zero else go (d, RatPoly.zero)
              end
            fun kxNorm (v : RatPoly.t vector) : RatPoly.t vector =
              let
                fun top i =
                  if i < 0 then ~1
                  else if not (RatPoly.isZero (Vector.sub (v, i))) then i
                  else top (i - 1)
                val d = top (Vector.length v - 1)
              in
                if d < 0 then Vector.fromList []
                else Vector.tabulate (d + 1, fn i => Vector.sub (v, i))
              end
            fun kxDeg (v : RatPoly.t vector) : int = Vector.length v - 1
            fun kxAdd (a : RatPoly.t vector, b : RatPoly.t vector) : RatPoly.t vector =
              let
                val la = Vector.length a
                val lb = Vector.length b
                val lm = Int.max (la, lb)
              in
                kxNorm (Vector.tabulate (lm, fn i =>
                  let
                    val ai = if i < la then Vector.sub (a, i) else RatPoly.zero
                    val bi = if i < lb then Vector.sub (b, i) else RatPoly.zero
                  in
                    kAdd (ai, bi)
                  end))
              end
            fun kxSub (a : RatPoly.t vector, b : RatPoly.t vector) : RatPoly.t vector =
              let
                val la = Vector.length a
                val lb = Vector.length b
                val lm = Int.max (la, lb)
              in
                kxNorm (Vector.tabulate (lm, fn i =>
                  let
                    val ai = if i < la then Vector.sub (a, i) else RatPoly.zero
                    val bi = if i < lb then Vector.sub (b, i) else RatPoly.zero
                  in
                    kSub (ai, bi)
                  end))
              end
            fun kxMul (m : RatPoly.t, a : RatPoly.t vector, b : RatPoly.t vector) : RatPoly.t vector =
              let
                val la = Vector.length a
                val lb = Vector.length b
              in
                if la = 0 orelse lb = 0 then Vector.fromList []
                else
                  let
                    val arr = Array.array (la + lb - 1, RatPoly.zero)
                    fun loopI i =
                      if i >= la then ()
                      else
                        let
                          val ai = Vector.sub (a, i)
                          fun loopJ j =
                            if j >= lb then ()
                            else
                              let val p = kMul (m, ai, Vector.sub (b, j)) in
                                Array.update (arr, i + j, kAdd (Array.sub (arr, i + j), p));
                                loopJ (j + 1)
                              end
                        in
                          if RatPoly.isZero ai then () else loopJ 0;
                          loopI (i + 1)
                        end
                    val () = loopI 0
                  in
                    kxNorm (Array.vector arr)
                  end
              end
            fun kxRem (m : RatPoly.t, a : RatPoly.t vector, b : RatPoly.t vector) : RatPoly.t vector =
              let
                val db = kxDeg b
                val invLb = kInv (m, Vector.sub (b, db))
                val cur = Array.tabulate (Vector.length a, fn i => Vector.sub (a, i))
                fun degCur hi =
                  if hi < 0 then ~1
                  else if not (RatPoly.isZero (Array.sub (cur, hi))) then hi
                  else degCur (hi - 1)
                fun loop d =
                  if d < db then ()
                  else
                    let
                      val factor = kMul (m, Array.sub (cur, d), invLb)
                      val shift = d - db
                      fun subJ j =
                        if j > db then ()
                        else
                          let val term = kMul (m, factor, Vector.sub (b, j)) in
                            Array.update (cur, j + shift, kSub (Array.sub (cur, j + shift), term));
                            subJ (j + 1)
                          end
                    in
                      subJ 0;
                      Array.update (cur, d, RatPoly.zero);
                      loop (degCur (d - 1))
                    end
                val () = loop (degCur (Array.length cur - 1))
              in
                kxNorm (Array.vector cur)
              end
            fun kxMonic (m : RatPoly.t, a : RatPoly.t vector) : RatPoly.t vector =
              let val d = kxDeg a in
                if d < 0 then a
                else
                  let val invL = kInv (m, Vector.sub (a, d)) in
                    Vector.tabulate (d + 1, fn i =>
                      if i = d then RatPoly.one else kMul (m, Vector.sub (a, i), invL))
                  end
              end
            fun kxGcd (m : RatPoly.t, a : RatPoly.t vector, b : RatPoly.t vector) : RatPoly.t vector =
              if Vector.length b = 0 then kxMonic (m, a)
              else kxGcd (m, b, kxRem (m, a, b))
            fun kxDivByLinear (m : RatPoly.t, p : RatPoly.t vector, alpha : RatPoly.t) : RatPoly.t vector =
              let
                val d = kxDeg p
                val arr = Array.array (d, RatPoly.zero)
                fun go (k, carry) =
                  if k < 0 then ()
                  else
                    (Array.update (arr, k, carry);
                     if k = 0 then ()
                     else go (k - 1, kAdd (Vector.sub (p, k), kMul (m, alpha, carry))))
              in
                if d <= 0 then Vector.fromList []
                else (go (d - 1, Vector.sub (p, d)); kxNorm (Array.vector arr))
              end
            fun intPolyToKx (p : IntPoly.t) : RatPoly.t vector =
              Vector.tabulate (IntPoly.degree p + 1, fn i =>
                RatPoly.const (Rational.fromIntInf (IntPoly.coeff (p, i))))
            fun kxResultant (curC : IntPoly.t, h : RatPoly.t vector, s : int) : IntPoly.t =
              let
                val dc = IntPoly.degree curC
                val dh = kxDeg h
                val dOut = dc * dh
                val lcmD = Vector.foldl (fn (rp, acc) =>
                  let val (_, d) = RatPoly.clearDenom rp in lcmInf (acc, d) end) oneI h
                val hInt = Vector.map (fn rp =>
                  let val (ip, d) = RatPoly.clearDenom rp
                  in IntPoly.scale (IntInf.quot (lcmD, d), ip) end) h
                val denPow = powInf (lcmD, dc)
                val xs = Vector.tabulate (dOut + 1, fn i => Rational.fromInt i)
                val ys = Vector.tabulate (dOut + 1, fn i =>
                  let
                    val z = IntInf.fromInt i
                    val arg = IntPoly.fromCoeffs (Vector.fromList [z, IntInf.fromInt (~s)])
                    fun horner (k, acc) =
                      if k < 0 then acc
                      else horner (k - 1, IntPoly.add (IntPoly.mul (acc, arg), Vector.sub (hInt, k)))
                    val qSub = horner (dh, IntPoly.zero)
                  in
                    Rational.make (IntPoly.resultant (curC, qSub), denPow)
                  end)
                val rRat = RatPoly.interpolate (xs, ys)
                val (rInt, _) = RatPoly.clearDenom rRat
                val rPrim = IntPoly.primitivePart rInt
              in
                if IntPoly.lead rPrim < zeroI then IntPoly.scale (IntInf.fromInt (~1), rPrim)
                else rPrim
              end
            fun nextS s = if s > 0 then ~s else (~s) + 1
            val () = checkBound (IntPoly.degree f0)
            val initH0 = kxDivByLinear (RatPoly.fromIntPoly f0, intPolyToKx f0, RatPoly.x)
            val initTargets = initH0 :: List.map intPolyToKx restFacs
            val trackRoots = List.null restFacs andalso IntPoly.degree f0 <= 5

            fun loop (curC : IntPoly.t, targets : RatPoly.t vector list,
                      rootsInK : RatPoly.t list, zCombo : int list)
                : IntPoly.t * (RatPoly.t list * int list) option =
              let
                val active = List.filter (fn h => kxDeg h >= 2) targets
              in
                case active of
                  [] =>
                    let
                      val rootsFin =
                        if not trackRoots then NONE
                        else
                          let
                            val lenR = List.length rootsInK
                            val degF0 = IntPoly.degree f0
                          in
                            if lenR = degF0 then SOME (rootsInK, zCombo)
                            else if lenR = degF0 - 1 then
                              (* One linear target `x + a_0` remains! *)
                              (case List.find (fn t => kxDeg t = 1) targets of
                                 SOME lin =>
                                   let
                                     val lastRoot = RatPoly.neg (Vector.sub (lin, 0))
                                   in
                                     SOME (rootsInK @ [lastRoot], zCombo @ [0])
                                   end
                               | NONE => NONE)
                            else NONE
                          end
                    in
                      (curC, rootsFin)
                    end
                | h :: rest =>
                    let
                      fun findS s =
                        if Int.abs s > 200 then
                          MathError.raiseError (MathError.Budget, "Galois.splittingInit",
                            "failed to find squarefree resultant shift within bound")
                        else
                          let
                            val r = kxResultant (curC, h, s)
                            val g = IntPoly.gcd (r, IntPoly.deriv r)
                          in
                            if IntPoly.degree g = 0 then (s, r)
                            else findS (nextS s)
                          end
                      val (sUsed, rPoly) = findS 1
                      val (_, facsR) = PolyFactor.factorIntPoly rPoly
                      val sortedFacs = mergeSortBy (fn ((a, _), (b, _)) =>
                        Int.compare (IntPoly.degree a, IntPoly.degree b)) facsR
                      val cNextRaw = #1 (List.hd sortedFacs)
                      val cNext = if IntPoly.lead cNextRaw = oneI then cNextRaw else IntPoly.toMonic cNextRaw
                      val () = checkBound (IntPoly.degree cNext)
                    in
                      if not trackRoots andalso kxDeg h = 2 andalso List.null rest then (cNext, NONE)
                      else
                        let
                          val mNext = RatPoly.fromIntPoly cNext
                          fun ratReconMod (a : IntInf.int, m : IntInf.int) : Rational.t option =
                            let
                              val a0 = IntInf.mod (a, m)
                            in
                              if a0 = zeroI then SOME Rational.zero
                              else
                                let
                                  val bound = #1 (MathBits.sqrtInt (IntInf.quot (m, twoI)))
                                  fun euclid (r0, r1, t0, t1) =
                                    if IntInf.<= (r1, bound) then
                                      if IntInf.< (IntInf.abs t1, bound) andalso gcdInf (r1, t1) = oneI then
                                        SOME (if IntInf.< (t1, zeroI) then Rational.make (IntInf.~ r1, IntInf.~ t1)
                                              else Rational.make (r1, t1))
                                      else NONE
                                    else
                                      let val q = IntInf.quot (r0, r1) in
                                        euclid (r1, IntInf.- (r0, IntInf.* (q, r1)), t1, IntInf.- (t0, IntInf.* (q, t1)))
                                      end
                                in
                                  euclid (m, a0, zeroI, oneI)
                                end
                            end
                          fun modGcdEmb () : RatPoly.t option =
                            let
                              val degM = IntPoly.degree cNext
                              val degC = IntPoly.degree curC
                              val dh = kxDeg h
                              val lcmH = Vector.foldl (fn (rp, acc) =>
                                let val (_, d) = RatPoly.clearDenom rp in lcmInf (acc, d) end) oneI h
                              val hInt = Vector.map (fn rp =>
                                let val (ip, d) = RatPoly.clearDenom rp
                                in IntPoly.scale (IntInf.quot (lcmH, d), ip) end) h
                              fun solveModP (p : IntInf.int) : IntInf.int vector option =
                                let
                                  fun fpNorm v =
                                    let
                                      fun top i = if i < 0 then ~1 else if Vector.sub (v, i) <> zeroI then i else top (i - 1)
                                      val d = top (Vector.length v - 1)
                                    in
                                      if d < 0 then Vector.fromList [] else Vector.tabulate (d + 1, fn i => Vector.sub (v, i))
                                    end
                                  fun fpOfPoly q =
                                    let val d = IntPoly.degree q in
                                      if d < 0 then Vector.fromList []
                                      else fpNorm (Vector.tabulate (d + 1, fn i => IntInf.mod (IntPoly.coeff (q, i), p)))
                                    end
                                  val mFp = fpOfPoly cNext
                                  fun fpAdd (a, b) =
                                    let val la = Vector.length a val lb = Vector.length b val lm = Int.max (la, lb) in
                                      fpNorm (Vector.tabulate (lm, fn i =>
                                        let
                                          val ai = if i < la then Vector.sub (a, i) else zeroI
                                          val bi = if i < lb then Vector.sub (b, i) else zeroI
                                        in IntInf.mod (IntInf.+ (ai, bi), p) end))
                                    end
                                  fun fpSub (a, b) =
                                    let val la = Vector.length a val lb = Vector.length b val lm = Int.max (la, lb) in
                                      fpNorm (Vector.tabulate (lm, fn i =>
                                        let
                                          val ai = if i < la then Vector.sub (a, i) else zeroI
                                          val bi = if i < lb then Vector.sub (b, i) else zeroI
                                        in IntInf.mod (IntInf.- (ai, bi), p) end))
                                    end
                                  fun fpMulRaw (a, b) =
                                    let val la = Vector.length a val lb = Vector.length b in
                                      if la = 0 orelse lb = 0 then Vector.fromList []
                                      else
                                        let
                                          val arr = Array.array (la + lb - 1, zeroI)
                                          fun li i = if i >= la then () else (
                                            let val ai = Vector.sub (a, i)
                                                fun lj j = if j >= lb then () else (
                                                  Array.update (arr, i + j, IntInf.mod (IntInf.+ (Array.sub (arr, i + j),
                                                    IntInf.* (ai, Vector.sub (b, j))), p));
                                                  lj (j + 1))
                                            in if ai <> zeroI then lj 0 else (); li (i + 1) end)
                                          val () = li 0
                                        in fpNorm (Array.vector arr) end
                                    end
                                  fun fpDivRem (a, b) =
                                    let
                                      val db = Vector.length b - 1
                                      val invLb = invMod (Vector.sub (b, db), p)
                                      val da = Vector.length a - 1
                                    in
                                      if da < db then (Vector.fromList [], a)
                                      else
                                        let
                                          val cur = Array.tabulate (da + 1, fn i => Vector.sub (a, i))
                                          val qArr = Array.array (da - db + 1, zeroI)
                                          fun degHi i = if i < 0 then ~1 else if Array.sub (cur, i) <> zeroI then i else degHi (i - 1)
                                          fun loop d =
                                            if d < db then ()
                                            else
                                              let
                                                val f = IntInf.mod (IntInf.* (Array.sub (cur, d), invLb), p)
                                                val sh = d - db
                                                fun sj j = if j > db then () else (
                                                  Array.update (cur, j + sh, IntInf.mod (IntInf.- (Array.sub (cur, j + sh),
                                                    IntInf.* (f, Vector.sub (b, j))), p));
                                                  sj (j + 1))
                                              in
                                                Array.update (qArr, sh, f);
                                                sj 0;
                                                Array.update (cur, d, zeroI);
                                                loop (degHi (d - 1))
                                              end
                                          val () = loop (degHi da)
                                        in
                                          (fpNorm (Array.vector qArr),
                                           fpNorm (Vector.tabulate (db, fn i => Array.sub (cur, i))))
                                        end
                                    end
                                  fun fpRemM a = #2 (fpDivRem (a, mFp))
                                  fun fpMulM (a, b) = fpRemM (fpMulRaw (a, b))
                                  fun fpInvM a =
                                    let
                                      fun xgcd (r0, r1, t0, t1) =
                                        if Vector.length r1 = 0 then (r0, t0)
                                        else
                                          let
                                            val (q, rem) = fpDivRem (r0, r1)
                                            val tNext = fpSub (t0, fpMulRaw (q, t1))
                                          in
                                            xgcd (r1, rem, t1, tNext)
                                          end
                                      val (g, u) = xgcd (fpRemM a, mFp, Vector.fromList [oneI], Vector.fromList [])
                                    in
                                      if Vector.length g <> 1 then NONE
                                      else
                                        let
                                          val invG = invMod (Vector.sub (g, 0), p)
                                          val u0 = fpRemM u
                                        in
                                          SOME (fpNorm (Vector.map (fn c => IntInf.mod (IntInf.* (c, invG), p)) u0))
                                        end
                                    end
                                  (* Polynomials over F_p[z]/(M) *)
                                  fun pxNorm v =
                                    let
                                      fun top i = if i < 0 then ~1 else if Vector.length (Vector.sub (v, i)) > 0 then i else top (i - 1)
                                      val d = top (Vector.length v - 1)
                                    in
                                      if d < 0 then Vector.fromList [] else Vector.tabulate (d + 1, fn i => Vector.sub (v, i))
                                    end
                                  fun pxAdd (a, b) =
                                    let val la = Vector.length a val lb = Vector.length b val lm = Int.max (la, lb) in
                                      pxNorm (Vector.tabulate (lm, fn i =>
                                        fpAdd (if i < la then Vector.sub (a, i) else Vector.fromList [],
                                               if i < lb then Vector.sub (b, i) else Vector.fromList [])))
                                    end
                                  fun pxMul (a, b) =
                                    let val la = Vector.length a val lb = Vector.length b in
                                      if la = 0 orelse lb = 0 then Vector.fromList []
                                      else
                                        let
                                          val arr = Array.array (la + lb - 1, Vector.fromList [])
                                          fun li i = if i >= la then () else (
                                            let val ai = Vector.sub (a, i)
                                                fun lj j = if j >= lb then () else (
                                                  Array.update (arr, i + j, fpAdd (Array.sub (arr, i + j), fpMulM (ai, Vector.sub (b, j))));
                                                  lj (j + 1))
                                            in if Vector.length ai > 0 then lj 0 else (); li (i + 1) end)
                                          val () = li 0
                                        in pxNorm (Array.vector arr) end
                                    end
                                  fun pxRem (a, b) =
                                    let val db = Vector.length b - 1 in
                                      case fpInvM (Vector.sub (b, db)) of
                                        NONE => NONE
                                      | SOME invLb =>
                                          let
                                            val cur = Array.tabulate (Vector.length a, fn i => Vector.sub (a, i))
                                            fun degHi i = if i < 0 then ~1 else if Vector.length (Array.sub (cur, i)) > 0 then i else degHi (i - 1)
                                            fun loop d =
                                              if d < db then ()
                                              else
                                                let
                                                  val f = fpMulM (Array.sub (cur, d), invLb)
                                                  val sh = d - db
                                                  fun sj j = if j > db then () else (
                                                    Array.update (cur, j + sh, fpSub (Array.sub (cur, j + sh), fpMulM (f, Vector.sub (b, j))));
                                                    sj (j + 1))
                                                in
                                                  sj 0;
                                                  Array.update (cur, d, Vector.fromList []);
                                                  loop (degHi (d - 1))
                                                end
                                            val () = loop (degHi (Array.length cur - 1))
                                          in
                                            SOME (pxNorm (Array.vector cur))
                                          end
                                    end
                                  fun pxGcd (a, b) =
                                    if Vector.length b = 0 then
                                      let val da = Vector.length a - 1 in
                                        if da < 0 then SOME a
                                        else
                                          case fpInvM (Vector.sub (a, da)) of
                                            NONE => NONE
                                          | SOME invL => SOME (Vector.tabulate (da + 1, fn i =>
                                              if i = da then Vector.fromList [oneI] else fpMulM (Vector.sub (a, i), invL)))
                                      end
                                    else
                                      case pxRem (a, b) of
                                        NONE => NONE
                                      | SOME r => pxGcd (b, r)
                                  val curCFp = Vector.tabulate (degC + 1, fn i =>
                                    let val c = IntInf.mod (IntPoly.coeff (curC, i), p)
                                    in if c = zeroI then Vector.fromList [] else Vector.fromList [c] end)
                                  val argYFp = Vector.fromList [
                                    fpNorm (Vector.fromList [zeroI, oneI]),
                                    Vector.fromList [IntInf.mod (IntInf.fromInt (~sUsed), p)]]
                                  val hYFp =
                                    let
                                      fun polyToPx q =
                                        let val dq = IntPoly.degree q in
                                          if dq < 0 then Vector.fromList []
                                          else pxNorm (Vector.tabulate (dq + 1, fn i =>
                                            let val c = IntInf.mod (IntPoly.coeff (q, i), p)
                                            in if c = zeroI then Vector.fromList [] else Vector.fromList [c] end))
                                        end
                                      fun horner (k, acc) =
                                        if k < 0 then acc
                                        else horner (k - 1, pxAdd (pxMul (acc, argYFp), polyToPx (Vector.sub (hInt, k))))
                                    in
                                      horner (dh, Vector.fromList [])
                                    end
                                in
                                  case pxGcd (curCFp, hYFp) of
                                    SOME g =>
                                      if Vector.length g = 2 then
                                        let val c0 = Vector.sub (g, 0) in
                                          SOME (Vector.tabulate (degM, fn i =>
                                            if i < Vector.length c0 then IntInf.mod (IntInf.~ (Vector.sub (c0, i)), p)
                                            else zeroI))
                                        end
                                      else NONE
                                  | NONE => NONE
                                end
                              fun crtStep (pCand : IntInf.int, primesTried : int, accVec : IntInf.int vector, modAcc : IntInf.int) : RatPoly.t option =
                                if primesTried > 24 then NONE
                                else if not (Prime.isPrime pCand) orelse IntInf.rem (lcmH, pCand) = zeroI then
                                  crtStep (IntInf.+ (pCand, twoI), primesTried, accVec, modAcc)
                                else
                                  case solveModP pCand of
                                    NONE => crtStep (IntInf.+ (pCand, twoI), primesTried + 1, accVec, modAcc)
                                  | SOME vP =>
                                      let
                                        val (nextAcc, nextMod) =
                                          if modAcc = oneI then (vP, pCand)
                                          else
                                            let
                                              val invM = invMod (modAcc, pCand)
                                              val nm = IntInf.* (modAcc, pCand)
                                              val nv = Vector.tabulate (degM, fn i =>
                                                let
                                                  val ai = Vector.sub (accVec, i)
                                                  val bi = Vector.sub (vP, i)
                                                  val k = IntInf.mod (IntInf.* (IntInf.- (bi, ai), invM), pCand)
                                                in
                                                  IntInf.mod (IntInf.+ (ai, IntInf.* (modAcc, k)), nm)
                                                end)
                                            in
                                              (nv, nm)
                                            end
                                        val recon =
                                          if primesTried < 1 then NONE
                                          else
                                            let
                                              fun go (i, rs) =
                                                if i >= degM then SOME (RatPoly.fromCoeffs (Vector.fromList (List.rev rs)))
                                                else
                                                  case ratReconMod (Vector.sub (nextAcc, i), nextMod) of
                                                    SOME q => go (i + 1, q :: rs)
                                                  | NONE => NONE
                                            in
                                              go (0, [])
                                            end
                                      in
                                        case recon of
                                          SOME candEmb =>
                                            if evalIntPolyAtRatPolyIsZero (curC, candEmb, cNext) then SOME candEmb
                                            else crtStep (IntInf.+ (pCand, twoI), primesTried + 1, nextAcc, nextMod)
                                        | NONE => crtStep (IntInf.+ (pCand, twoI), primesTried + 1, nextAcc, nextMod)
                                      end
                            in
                              crtStep (IntInf.fromInt 1000000007, 0, Vector.tabulate (degM, fn _ => zeroI), oneI)
                            end
                          val embOld =
                            case modGcdEmb () of
                              SOME e => e
                            | NONE =>
                                let
                                  val curCKx = intPolyToKx curC
                                  val argY = Vector.fromList [RatPoly.x, RatPoly.const (Rational.fromInt (~sUsed))]
                                  fun intPolyToKx' m (rp : RatPoly.t) : RatPoly.t vector =
                                    let val d = RatPoly.degree rp in
                                      if d < 0 then Vector.fromList []
                                      else kxNorm (Vector.tabulate (d + 1, fn i =>
                                        kNorm (m, RatPoly.const (RatPoly.coeff (rp, i)))))
                                    end
                                  val hY =
                                    let
                                      val dh = kxDeg h
                                      fun horner (k, acc) =
                                        if k < 0 then acc
                                        else
                                          let
                                            val ckY = intPolyToKx' mNext (Vector.sub (h, k))
                                          in
                                            horner (k - 1, kxAdd (kxMul (mNext, acc, argY), ckY))
                                          end
                                    in
                                      horner (dh, Vector.fromList [])
                                    end
                                  val gY = kxGcd (mNext, curCKx, hY)
                                in
                                  RatPoly.neg (Vector.sub (gY, 0))
                                end
                          val alphaNew = kNorm (mNext,
                            RatPoly.sub (RatPoly.x, RatPoly.scale (Rational.fromInt sUsed, embOld)))
                          fun liftTarget tPoly =
                            kxNorm (Vector.map (fn rp => kEval (mNext, rp, embOld)) tPoly)
                          val hLifted = liftTarget h
                          val hRem = kxDivByLinear (mNext, hLifted, alphaNew)
                          val restLifted = List.map liftTarget rest
                          val rootsLifted =
                            if not trackRoots then []
                            else (List.map (fn rp => kEval (mNext, rp, embOld)) rootsInK) @ [alphaNew]
                          val zComboNext =
                            if not trackRoots then []
                            else (List.map (fn c => sUsed * c) zCombo) @ [1]
                        in
                          loop (cNext, hRem :: restLifted, rootsLifted, zComboNext)
                        end
                    end
              end
          in
            loop (f0, initTargets, [RatPoly.x], [1])
          end
    end

  fun allPermsList (xs : 'a list) : 'a list list =
    case xs of
      [] => [[]]
    | _ =>
        let
          fun pick ([], _) = []
            | pick (y :: ys, prefix) =
                let val rest = List.rev prefix @ ys in
                  List.map (fn p => y :: p) (allPermsList rest) @ pick (ys, y :: prefix)
                end
        in
          pick (xs, [])
        end

  fun splittingFromTracked (sp : IntPoly.t, rootsInK : RatPoly.t list, zCombo : int list) : t option =
    let
      val dPoly = IntPoly.degree sp
    in
      case findSplitPrime (sp, NONE) of
        NONE => NONE
      | SOME (p, rootsModP) =>
          let
            val polyRat = RatPoly.fromIntPoly sp
            val rVec = Vector.fromList rootsModP
            val r0 = Vector.sub (rVec, 0)
            (* Precompute rootsInK evaluated at r0..r_{dPoly-1} mod p? Just r0 to index slots! *)
            val rootsArr = Vector.fromList rootsInK
            val zArr = Vector.fromList zCombo
            val mDeg = Vector.length rootsArr
            val idxPerms = allPermsList (List.tabulate (mDeg, fn i => i))
            val autSlots : RatPoly.t option array = Array.array (dPoly, NONE)
            val foundCount = ref 0
            fun buildCand (pi : int list) : RatPoly.t =
              let
                fun go ([], _, acc) = acc
                  | go (k :: ks, j, acc) =
                      let val cj = Vector.sub (zArr, j) in
                        if cj = 0 then go (ks, j + 1, acc)
                        else
                          let val term = RatPoly.scale (Rational.fromInt cj, Vector.sub (rootsArr, k)) in
                            go (ks, j + 1, RatPoly.add (acc, term))
                          end
                      end
              in
                #2 (RatPoly.divRem (go (pi, 0, RatPoly.zero), polyRat))
              end
            fun tryPi [] = ()
              | tryPi (pi :: rest) =
                  if !foundCount >= dPoly then ()
                  else
                    let
                      val cand = buildCand pi
                      val y0 = evalRatPolyMod (cand, r0, p)
                      fun findSlot m =
                        if m >= dPoly then NONE
                        else if Vector.sub (rVec, m) = y0 then SOME m
                        else findSlot (m + 1)
                    in
                      case findSlot 0 of
                        NONE => tryPi rest
                      | SOME slot =>
                          (case Array.sub (autSlots, slot) of
                             SOME _ => tryPi rest
                           | NONE =>
                               if evalIntPolyAtRatPolyIsZero (sp, cand, sp) then
                                 (Array.update (autSlots, slot, SOME cand);
                                  foundCount := !foundCount + 1;
                                  tryPi rest)
                               else tryPi rest)
                    end
            val () = tryPi idxPerms
          in
            if !foundCount <> dPoly then NONE
            else
              let
                val autVec = Vector.tabulate (dPoly, fn i => Option.valOf (Array.sub (autSlots, i)))
                fun permOfAut (aPol : RatPoly.t) : Perm.t option =
                  let
                    fun imgOf j =
                      let
                        val y = evalRatPolyMod (aPol, Vector.sub (rVec, j), p)
                        fun findM m =
                          if m >= dPoly then NONE
                          else if Vector.sub (rVec, m) = y then SOME (m + 1)
                          else findM (m + 1)
                      in
                        findM 0
                      end
                    fun gather (j, acc) =
                      if j >= dPoly then SOME (Perm.fromImages (Vector.fromList (List.rev acc)))
                      else
                        case imgOf j of
                          SOME m => gather (j + 1, m :: acc)
                        | NONE => NONE
                  in
                    gather (0, [])
                  end
                fun gatherPerms (i, acc) =
                  if i >= dPoly then SOME (Vector.fromList (List.rev acc))
                  else
                    case permOfAut (Vector.sub (autVec, i)) of
                      SOME pm => gatherPerms (i + 1, pm :: acc)
                    | NONE => NONE
              in
                case gatherPerms (0, []) of
                  NONE => NONE
                | SOME permVec =>
                    let val (isWss, gens, orders) = findWssSeries permVec in
                      SOME {
                        pol = sp,
                        nfRef = ref NONE,
                        deg = dPoly,
                        prime = p,
                        liftExp = 1,
                        modulus = p,
                        padicRoots = rVec,
                        perms = permVec,
                        autPols = autVec,
                        gens = gens,
                        orders = orders,
                        isWss = isWss
                      }
                    end
              end
          end
    end

  fun splittingInit (poly : IntPoly.t, degBoundOpt : int option) : t =
    let
      val (sp, trackedOpt) = fastSplittingField (poly, degBoundOpt)
      val trackedRes =
        case trackedOpt of
          SOME (rootsInK, zCombo) => splittingFromTracked (sp, rootsInK, zCombo)
        | NONE => NONE
    in
      case trackedRes of
        SOME g => g
      | NONE =>
          (case allombertInit (sp, NONE, false) of
             SOME g => g
           | NONE =>
               MathError.raiseError (MathError.Domain, "Galois.splittingInit",
                 "failed to initialize Galois group on splitting field " ^ IntPoly.toString ("x", sp)))
    end

  (* ---- Built-in small-order galpol fallback & external galpol reader ---- *)

  type builtin_galpol = {
    order : int,
    index : int,
    name : string,
    gens : int list list,
    orders : int list,
    realPol : int list,
    complexPol : int list
  }

  val builtinGalpols : builtin_galpol list = [
    {order=1, index=1, name="1", gens=[], orders=[], realPol=[1, 0], complexPol=[1, 0]},
    {order=2, index=1, name="C2", gens=[[2, 1]], orders=[2], realPol=[1, ~1, ~1], complexPol=[1, ~1, 1]},
    {order=3, index=1, name="C3", gens=[[3, 1, 2]], orders=[3], realPol=[1, ~1, ~2, 1], complexPol=[1, ~1, ~2, 1]},
    {order=4, index=1, name="C4", gens=[[3, 1, 4, 2]], orders=[4], realPol=[1, 0, ~5, 0, 5], complexPol=[1, 1, 1, 1, 1]},
    {order=4, index=2, name="C2 x C2", gens=[[4, 3, 2, 1], [2, 1, 4, 3]], orders=[2, 2], realPol=[1, 0, ~4, 0, 1], complexPol=[1, 0, ~1, 0, 1]},
    {order=5, index=1, name="C5", gens=[[5, 4, 2, 1, 3]], orders=[5], realPol=[1, 1, ~4, ~3, 3, 1], complexPol=[1, 1, ~4, ~3, 3, 1]},
    {order=6, index=1, name="S3", gens=[[3, 4, 5, 6, 1, 2], [2, 1, 6, 5, 4, 3]], orders=[3, 2], realPol=[1, ~3, ~2, 9, 0, ~5, 1], complexPol=[1, ~3, 5, ~5, 5, ~3, 1]},
    {order=6, index=2, name="C6", gens=[[6, 1, 5, 2, 4, 3]], orders=[6], realPol=[1, 1, ~7, ~2, 7, 2, ~1], complexPol=[1, 1, 1, 1, 1, 1, 1]},
    {order=7, index=1, name="C7", gens=[[5, 6, 2, 1, 7, 4, 3]], orders=[7], realPol=[1, 1, ~18, ~35, 38, 104, 7, ~49], complexPol=[1, 1, ~18, ~35, 38, 104, 7, ~49]},
    {order=8, index=1, name="C8", gens=[[4, 5, 8, 7, 3, 2, 6, 1]], orders=[8], realPol=[1, ~1, ~7, 6, 15, ~10, ~10, 4, 1], complexPol=[1, 0, 8, 0, 20, 0, 16, 0, 2]},
    {order=8, index=2, name="C4 x C2", gens=[[3, 1, 5, 7, 2, 4, 8, 6], [4, 6, 7, 1, 8, 2, 3, 5]], orders=[4, 2], realPol=[1, 0, ~7, 0, 14, 0, ~8, 0, 1], complexPol=[1, ~1, 0, 1, ~1, 1, 0, ~1, 1]},
    {order=8, index=3, name="D8", gens=[[6, 1, 5, 2, 7, 4, 8, 3], [3, 5, 1, 7, 2, 8, 4, 6]], orders=[4, 2], realPol=[1, ~4, ~8, 24, 30, ~16, ~20, 0, 2], complexPol=[1, 0, 0, 0, 3, 0, 0, 0, 1]},
    {order=8, index=4, name="Q8", gens=[[4, 6, 2, 8, 1, 7, 3, 5], [2, 8, 5, 3, 6, 4, 1, 7]], orders=[4, 2], realPol=[1, 0, ~12, 0, 36, 0, ~36, 0, 9], complexPol=[1, 0, 12, 0, 36, 0, 36, 0, 9]},
    {order=8, index=5, name="C2 x C2 x C2", gens=[[2, 1, 4, 3, 6, 5, 8, 7], [5, 6, 7, 8, 1, 2, 3, 4], [3, 4, 1, 2, 7, 8, 5, 6]], orders=[2, 2, 2], realPol=[1, 0, ~12, 0, 23, 0, ~12, 0, 1], complexPol=[1, 0, 0, 0, ~1, 0, 0, 0, 1]},
    {order=12, index=3, name="A4", gens=[[8, 11, 5, 7, 3, 9, 4, 1, 6, 12, 2, 10], [6, 5, 11, 10, 2, 1, 12, 9, 8, 4, 3, 7], [2, 10, 12, 9, 7, 3, 8, 5, 11, 1, 4, 6]], orders=[2, 2, 3], realPol=[1, ~1, ~28, 40, 180, ~426, 89, 444, ~390, 75, 27, ~11, 1], complexPol=[1, ~4, 10, ~24, 51, ~68, 76, ~68, 51, ~24, 10, ~4, 1]}
  ]

  fun findBuiltinGalpol (ord : int, idx : int) : builtin_galpol option =
    List.find (fn e => #order e = ord andalso #index e = idx) builtinGalpols

  fun parseGpExpr (text : string) : (Perm.t list * string option * IntPoly.t option) =
    let
      val n = String.size text
      fun skipWs i = if i < n andalso Char.isSpace (String.sub (text, i)) then skipWs (i + 1) else i
      fun readInt i =
        let
          val i0 = skipWs i
          val (neg, i1) =
            if i0 < n andalso String.sub (text, i0) = #"-" then (true, i0 + 1)
            else if i0 < n andalso String.sub (text, i0) = #"+" then (false, i0 + 1)
            else (false, i0)
          fun digits (k, acc) =
            if k < n andalso Char.isDigit (String.sub (text, k)) then
              digits (k + 1, IntInf.+ (IntInf.* (acc, IntInf.fromInt 10),
                                        IntInf.fromInt (Char.ord (String.sub (text, k)) - Char.ord #"0")))
            else (acc, k)
          val (v, i2) = digits (i1, zeroI)
        in
          (if neg then IntInf.~ v else v, i2)
        end
      fun readIntList i =
        let
          val i0 = skipWs i
          val i1 = if i0 < n andalso String.sub (text, i0) = #"[" then i0 + 1 else i0
          fun go (k, acc) =
            let val k0 = skipWs k in
              if k0 < n andalso String.sub (text, k0) = #"]" then (List.rev acc, k0 + 1)
              else
                let
                  val (v, k1) = readInt k0
                  val k2 = skipWs k1
                in
                  if k2 < n andalso String.sub (text, k2) = #"," then go (k2 + 1, v :: acc)
                  else if k2 < n andalso String.sub (text, k2) = #"]" then (List.rev (v :: acc), k2 + 1)
                  else (List.rev (v :: acc), k2)
                end
            end
        in
          go (i1, [])
        end
      fun findSub (pat : string, start : int) : int option =
        let
          val m = String.size pat
          fun okAt k =
            if k + m > n then false
            else String.substring (text, k, m) = pat
          fun go k =
            if k + m > n then NONE
            else if okAt k then SOME k
            else go (k + 1)
        in
          go start
        end
      val i0 = skipWs 0
      val strOpt =
        if i0 < n andalso String.sub (text, i0) = #"\"" then
          let
            fun scan (k, acc) =
              if k >= n then String.implode (List.rev acc)
              else if String.sub (text, k) = #"\"" then String.implode (List.rev acc)
              else scan (k + 1, String.sub (text, k) :: acc)
          in
            SOME (scan (i0 + 1, []))
          end
        else NONE
      val polOpt =
        case findSub ("Pol(", 0) of
          SOME k =>
            let val (cs, _) = readIntList (k + 4)
            in SOME (IntPoly.fromDescCoeffs cs) end
        | NONE => NONE
      val perms =
        let
          fun collectVecsmall (pos, acc) =
            case findSub ("Vecsmall([", pos) of
              NONE => List.rev acc
            | SOME k =>
                let
                  val (cs, kNext) = readIntList (k + 9)
                in
                  collectVecsmall (kNext, List.map IntInf.toInt cs :: acc)
                end
          (* In galpol/<o>/<i>/group: [[Vecsmall(...), ...], Vecsmall([orders])] *)
          val allVecs = collectVecsmall (0, [])
          val genLists =
            case findSub ("],Vecsmall", 0) of
              SOME _ => if List.null allVecs then [] else List.take (allVecs, List.length allVecs - 1)
            | NONE =>
                (case findSub ("], Vecsmall", 0) of
                   SOME _ => if List.null allVecs then [] else List.take (allVecs, List.length allVecs - 1)
                 | NONE => allVecs)
        in
          List.map (fn cs => Perm.fromImages (Vector.fromList cs)) genLists
        end
    in
      (perms, strOpt, polOpt)
    end

  fun getGroup (hookOpt : gal_hook option, ord : int, idx : int) : Perm.t list =
    if ord < 1 orelse idx < 1 then
      MathError.raiseError (MathError.Domain, "Galois.getGroup", "order and index must be >= 1")
    else
      let
        val txtOpt =
          case hookOpt of
            SOME hook => #readPolText hook (ord, idx, "group")
          | NONE => NONE
      in
        case txtOpt of
          SOME txt =>
            let val (perms, _, _) = parseGpExpr txt
            in perms end
        | NONE =>
            (case findBuiltinGalpol (ord, idx) of
               SOME e => List.map (fn g => Perm.fromImages (Vector.fromList g)) (#gens e)
             | NONE =>
                 MathError.raiseError (MathError.DataMissing, "Galois.getGroup",
                   "galpol package not found for order " ^ Int.toString ord))
      end

  fun getName (hookOpt : gal_hook option, ord : int, idx : int) : string =
    if ord < 1 orelse idx < 1 then
      MathError.raiseError (MathError.Domain, "Galois.getName", "order and index must be >= 1")
    else
      let
        val txtOpt =
          case hookOpt of
            SOME hook => #readPolText hook (ord, idx, "name")
          | NONE => NONE
      in
        case txtOpt of
          SOME txt =>
            let val (_, sOpt, _) = parseGpExpr txt in
              case sOpt of
                SOME s => s
              | NONE => MathError.raiseError (MathError.Domain, "Galois.getName", "malformed name file")
            end
        | NONE =>
            (case findBuiltinGalpol (ord, idx) of
               SOME e => #name e
             | NONE =>
                 MathError.raiseError (MathError.DataMissing, "Galois.getName",
                   "galpol package not found for order " ^ Int.toString ord))
      end

  fun getPol (hookOpt : gal_hook option, ord : int, idx : int, subIdxOpt : int option) : IntPoly.t =
    if ord < 1 orelse idx < 1 then
      MathError.raiseError (MathError.Domain, "Galois.getPol", "order and index must be >= 1")
    else
      let
        val sigFile =
          case subIdxOpt of
            SOME 2 => "complex"
          | _ => "real"
        val txtOpt =
          case hookOpt of
            SOME hook => #readPolText hook (ord, idx, sigFile)
          | NONE => NONE
      in
        case txtOpt of
          SOME txt =>
            let val (_, _, polOpt) = parseGpExpr txt in
              case polOpt of
                SOME pol => pol
              | NONE => MathError.raiseError (MathError.Domain, "Galois.getPol", "malformed polynomial file")
            end
        | NONE =>
            (case findBuiltinGalpol (ord, idx) of
               SOME e =>
                 let val cs = case subIdxOpt of SOME 2 => #complexPol e | _ => #realPol e
                 in IntPoly.fromDescCoeffs (List.map IntInf.fromInt cs) end
             | NONE =>
                 MathError.raiseError (MathError.DataMissing, "Galois.getPol",
                   "galpol package not found for order " ^ Int.toString ord))
      end

  (* ---- Group structure: group, order, isAbelian, isNormal, conjClasses, identify, export ---- *)

  fun group (g : t) : Perm.t list =
    let val v = #perms g
    in List.tabulate (Vector.length v, fn i => Vector.sub (v, i)) end

  fun order (g : t) : int = Vector.length (#perms g)

  fun isAbelian (g : t) : bool =
    let
      val gs = #gens g
      fun chk [] = true
        | chk (a :: rest) =
            List.all (fn b => Perm.compose (a, b) = Perm.compose (b, a)) rest andalso chk rest
    in
      chk gs
    end

  fun isNormal (g : t, sub : subgroup) : bool =
    let
      val {n, mulTbl, invTbl, findIdx} = buildGroupTable (#perms g)
      val idBit = oneI
      fun genMask ([], m) = m
        | genMask (p :: ps, m) =
            case findIdx p of
              NONE => MathError.raiseError (MathError.Domain, "Galois.isNormal", "subgroup element not in group")
            | SOME idx => genMask (ps, closureMask (n, mulTbl, m, idx))
      val hMask = genMask (#gens sub, idBit)
      val gIdxs = List.mapPartial findIdx (#gens g)
    in
      isMaskNormal (n, mulTbl, invTbl, hMask, gIdxs)
    end

  fun conjClasses (g : t) : Perm.t list list =
    let
      val perms = #perms g
      val {n, mulTbl, invTbl, findIdx} = buildGroupTable perms
      val gIdxs = List.mapPartial findIdx (#gens g)
      val visited = Array.array (n, false)
      fun collectClass (startIdx : int) : int list =
        let
          val seen = Array.array (n, false)
          val () = Array.update (seen, startIdx, true)
          fun bfs ([], acc) = acc
            | bfs (x :: xs, acc) =
                let
                  fun step ([], qA, cA) = (qA, cA)
                    | step (gi :: gs, qA, cA) =
                        let
                          val gInv = Vector.sub (invTbl, gi)
                          val c1 = Vector.sub (Vector.sub (mulTbl, Vector.sub (Vector.sub (mulTbl, gi), x)), gInv)
                          val (q1, c1Acc) =
                            if Array.sub (seen, c1) then (qA, cA)
                            else (Array.update (seen, c1, true); (c1 :: qA, c1 :: cA))
                          val c2 = Vector.sub (Vector.sub (mulTbl, Vector.sub (Vector.sub (mulTbl, gInv), x)), gi)
                          val (q2, c2Acc) =
                            if Array.sub (seen, c2) then (q1, c1Acc)
                            else (Array.update (seen, c2, true); (c2 :: q1, c2 :: c1Acc))
                        in
                          step (gs, q2, c2Acc)
                        end
                  val (qNext, cNext) = step (gIdxs, xs, acc)
                in
                  bfs (qNext, cNext)
                end
          val cl = bfs ([startIdx], [startIdx])
          val () = List.app (fn idx => Array.update (visited, idx, true)) cl
        in
          cl
        end
      fun gather (i, acc) =
        if i >= n then List.rev acc
        else if Array.sub (visited, i) then gather (i + 1, acc)
        else
          let
            val clIdxs = collectClass i
            val clPerms = mergeSortBy cmpPerm (List.map (fn idx => Vector.sub (perms, idx)) clIdxs)
          in
            gather (i + 1, clPerms :: acc)
          end
      val raw = gather (0, [])
      val idPerm = Perm.identity (#deg g)
      val nonId = List.filter (fn c => List.hd c <> idPerm) raw
      fun cmpClass (c1, c2) =
        case Int.compare (List.length c1, List.length c2) of
          EQUAL =>
            (case IntInf.compare (Perm.order (List.hd c1), Perm.order (List.hd c2)) of
               EQUAL => cmpPerm (List.hd c1, List.hd c2)
             | ord => ord)
        | ord => ord
    in
      [idPerm] :: mergeSortBy cmpClass nonId
    end

  (* ---- Group identification (GAP4 SmallGroup ID) ---- *)

  fun groupSignature (perms : Perm.t vector) : {
    ord : int,
    abelian : bool,
    centerOrd : int,
    zMaxOrd : int,
    numSquares : int,
    derivedOrd : int,
    frattiniOrds : int list,
    ordHist : (int * int) list,
    classSizes : int list
  } =
    let
      val {n, mulTbl, invTbl, ...} = buildGroupTable perms
      val ords = Vector.tabulate (n, fn i => IntInf.toInt (Perm.order (Vector.sub (perms, i))))
      val abelian =
        let
          fun chk (i, j) =
            if i >= n then true
            else if j >= n then chk (i + 1, i + 2)
            else Vector.sub (Vector.sub (mulTbl, i), j) = Vector.sub (Vector.sub (mulTbl, j), i)
                 andalso chk (i, j + 1)
        in
          chk (0, 1)
        end
      val (centerOrd, zMaxOrd) =
        let
          fun inZ i =
            let
              fun chk j =
                if j >= n then true
                else Vector.sub (Vector.sub (mulTbl, i), j) = Vector.sub (Vector.sub (mulTbl, j), i)
                     andalso chk (j + 1)
            in
              chk 0
            end
          fun cnt (i, acc, maxO) =
            if i >= n then (acc, maxO)
            else if inZ i then cnt (i + 1, acc + 1, Int.max (maxO, Vector.sub (ords, i)))
            else cnt (i + 1, acc, maxO)
        in
          cnt (0, 0, 1)
        end
      val numSquares =
        let
          val seenSq = Array.array (n, false)
          fun loop (i, acc) =
            if i >= n then acc
            else
              let val sq = Vector.sub (Vector.sub (mulTbl, i), i) in
                if Array.sub (seenSq, sq) then loop (i + 1, acc)
                else (Array.update (seenSq, sq, true); loop (i + 1, acc + 1))
              end
        in
          loop (0, 0)
        end
      val derivedOrd =
        if abelian then 1
        else
          let
            fun step (i, j, mask) =
              if i >= n then mask
              else if j >= n then step (i + 1, 0, mask)
              else
                let
                  val iInv = Vector.sub (invTbl, i)
                  val jInv = Vector.sub (invTbl, j)
                  val comm = Vector.sub (Vector.sub (mulTbl,
                    Vector.sub (Vector.sub (mulTbl, i), j)),
                    Vector.sub (Vector.sub (mulTbl, iInv), jInv))
                  val mask' =
                    if IntInf.andb (mask, IntInf.<< (oneI, Word.fromInt comm)) <> zeroI then mask
                    else closureMask (n, mulTbl, mask, comm)
                in
                  step (i, j + 1, mask')
                end
          in
            maskCardinality (n, step (0, 0, oneI))
          end
      val ordHist =
        let
          val raw = List.tabulate (n, fn i => Vector.sub (ords, i))
          val sorted = mergeSortBy Int.compare raw
          fun groupCnt ([], acc) = List.rev acc
            | groupCnt (x :: xs, acc) =
                let
                  fun takeSame ([], c, rest) = (c, rest)
                    | takeSame (y :: ys, c, rest) =
                        if y = x then takeSame (ys, c + 1, rest) else (c, y :: ys)
                  val (c, rest) = takeSame (xs, 1, [])
                in
                  groupCnt (rest, (x, c) :: acc)
                end
        in
          groupCnt (sorted, [])
        end
      val classSizes =
        let
          val visited = Array.array (n, false)
          fun collect i =
            if i >= n then []
            else if Array.sub (visited, i) then collect (i + 1)
            else
              let
                fun conjAll (g, acc) =
                  if g >= n then acc
                  else
                    let
                      val gInv = Vector.sub (invTbl, g)
                      val c = Vector.sub (Vector.sub (mulTbl, Vector.sub (Vector.sub (mulTbl, g), i)), gInv)
                    in
                      if Array.sub (visited, c) then conjAll (g + 1, acc)
                      else (Array.update (visited, c, true); conjAll (g + 1, acc + 1))
                    end
                val sz = conjAll (0, 0)
              in
                sz :: collect (i + 1)
              end
        in
          mergeSortBy Int.compare (collect 0)
        end
    in
      {ord = n, abelian = abelian, centerOrd = centerOrd, zMaxOrd = zMaxOrd,
       numSquares = numSquares, derivedOrd = derivedOrd,
       frattiniOrds = [], ordHist = ordHist, classSizes = classSizes}
    end

  fun abelianInvariantsFromHist (ord : int, hist : (int * int) list) : int list =
    (* Compute elementary divisors of finite abelian group of order `ord` from element order counts *)
    let
      val {factors, ...} = FactorInt.factorInt (IntInf.fromInt ord)
      fun pSylowInvs (p : IntInf.int, e : int) : int list =
        let
          val pInt = IntInf.toInt p
          fun countDivPk k =
            let
              val pk = IntInf.toInt (powInf (p, k))
            in
              List.foldl (fn ((d, c), acc) => if pk mod d = 0 then acc + c else acc) 0 hist
            end
          fun expCounts (k, prev, acc) =
            if k > e then List.rev acc
            else
              let
                val cnt = countDivPk k
                (* cnt = p^{sum min(i, k) * m_i}; log_p(cnt / prev) = # of parts >= k *)
                val ratio = cnt div prev
                fun logP (v, r) = if v <= 1 then r else logP (v div pInt, r + 1)
                val rk = logP (ratio, 0)
              in
                expCounts (k + 1, cnt, rk :: acc)
              end
          val ranks = expCounts (1, 1, [])
          fun toExps ([], _) = []
            | toExps (r :: rs, k) =
                let
                  val nextR = case rs of [] => 0 | y :: _ => y
                  val mult = r - nextR
                in
                  List.tabulate (mult, fn _ => IntInf.toInt (powInf (p, k))) @ toExps (rs, k + 1)
                end
        in
          toExps (ranks, 1)
        end
      val pParts = List.map pSylowInvs factors
      val maxRank = List.foldl (fn (l, m) => Int.max (List.length l, m)) 0 pParts
      val sortedDesc = List.map (fn l => List.rev (mergeSortBy Int.compare l)) pParts
      fun elemDivs idx =
        if idx >= maxRank then []
        else
          let
            val prod = List.foldl (fn (l, acc) =>
              if idx < List.length l then acc * List.nth (l, idx) else acc) 1 sortedDesc
          in
            prod :: elemDivs (idx + 1)
          end
    in
      elemDivs 0
    end

  fun identifyAbelianIndex (ord : int, cyc : int list) : int =
    if ord = 1 then 1
    else if Prime.isPrime (IntInf.fromInt ord) then 1
    else
      let
        val {factors, ...} = FactorInt.factorInt (IntInf.fromInt ord)
        fun pPartParts (p : IntInf.int, e : int) : int list list =
          let
            val pInt = IntInf.toInt p
            fun partitions (rem : int, maxPart : int) : int list list =
              if rem = 0 then [[]]
              else
                let
                  fun tryPart k =
                    if k > Int.min (rem, maxPart) then []
                    else
                      List.map (fn rest => k :: rest) (partitions (rem - k, k)) @ tryPart (k + 1)
                in
                  tryPart 1
                end
          in
            let val _ = pInt in partitions (e, e) end
          end
        (* Standard GAP4 SmallGroup abelian indices for common orders *)
      in
        case (ord, cyc) of
          (4, [4]) => 1
        | (4, [2, 2]) => 2
        | (6, [6]) => 2
        | (8, [8]) => 1
        | (8, [4, 2]) => 2
        | (8, [2, 2, 2]) => 5
        | (9, [9]) => 1
        | (9, [3, 3]) => 2
        | (10, [10]) => 2
        | (12, [12]) => 2
        | (12, [6, 2]) => 5
        | (14, [14]) => 2
        | (15, [15]) => 1
        | (16, [16]) => 1
        | (16, [8, 2]) => 5
        | (16, [4, 4]) => 2
        | (16, [4, 2, 2]) => 10
        | (16, [2, 2, 2, 2]) => 14
        | (18, [18]) => 2
        | (18, [6, 3]) => 5
        | (20, [20]) => 2
        | (20, [10, 2]) => 5
        | (21, [21]) => 2
        | (22, [22]) => 2
        | (24, [24]) => 2
        | (24, [12, 2]) => 9
        | (24, [6, 2, 2]) => 15
        | (25, [25]) => 1
        | (25, [5, 5]) => 2
        | _ =>
            (case factors of
               [(p, 1)] => 1
             | [(p, 2)] => if List.length cyc = 1 then 1 else 2
             | [(p, 1), (q, 1)] =>
                 let val (p0, q0) = if IntInf.< (p, q) then (p, q) else (q, p) in
                   if IntInf.rem (q0, p0) = oneI then 2 else 1
                 end
             | _ =>
                 let val _ = pPartParts in
                   if List.length cyc = 1 then 1 else 2
                 end)
      end

  fun identifyPerms (perms : Perm.t vector) : int * int =
    let
      val sg = groupSignature perms
      val ord = #ord sg
      val ab = #abelian sg
      val zOrd = #centerOrd sg
      val zMax = #zMaxOrd sg
      val nSq = #numSquares sg
      val dOrd = #derivedOrd sg
      val hist = #ordHist sg
      fun countOf k =
        case List.find (fn (d, _) => d = k) hist of SOME (_, c) => c | NONE => 0
    in
      if ord = 1 then (1, 1)
      else if ab then (ord, identifyAbelianIndex (ord, abelianInvariantsFromHist (ord, hist)))
      else
        case ord of
          6 => (6, 1)
        | 8 => if countOf 2 = 1 then (8, 4) else (8, 3)
        | 10 => (10, 1)
        | 12 =>
            if countOf 2 = 3 andalso countOf 3 = 8 then (12, 3)
            else if countOf 2 = 1 then (12, 1)
            else (12, 4)
        | 14 => (14, 1)
        | 16 =>
            (* Distinguish all 9 non-abelian groups of order 16 *)
            if zOrd = 4 then
              (* 16,3: (C4xC2):C2, 16,4: C4:C4, 16,6: M16, 16,11: D8xC2, 16,12: Q8xC2, 16,13: Q8*C4 *)
              if countOf 8 = 8 then (16, 6)
              else if countOf 2 = 11 then (16, 11)
              else if countOf 2 = 3 andalso countOf 4 = 12 then
                if nSq = 2 then (16, 12) else (16, 4)
              else if countOf 2 = 7 andalso countOf 4 = 8 then
                if zMax = 4 orelse nSq = 2 then (16, 13) else (16, 3)
              else (16, 12)
            else
              (* zOrd = 2: 16,7: D16, 16,8: QD16, 16,9: Q16 *)
              if countOf 2 = 9 then (16, 7)
              else if countOf 2 = 5 then (16, 8)
              else (16, 9)
        | 18 =>
            if zOrd = 3 then (18, 3)
            else if countOf 9 > 0 then (18, 1)
            else (18, 4)
        | 20 =>
            if zOrd = 1 then (20, 3) (* F20 = C5:C4 *)
            else if countOf 2 = 1 then (20, 1) (* Dic5 *)
            else (20, 4) (* D20 *)
        | 21 => (21, 1)
        | 22 => (22, 1)
        | 24 =>
            (* Distinguish all 12 non-abelian groups of order 24 via (zOrd, dOrd, countOf 2) *)
            (case (zOrd, dOrd, countOf 2) of
               (1, 12, _) => (24, 12) (* S4 *)
             | (2, 8, _) => (24, 3)   (* SL(2,3) *)
             | (2, 4, _) => (24, 13)  (* C2 x A4 *)
             | (2, 6, 1) => (24, 4)   (* Dic6 = C3 : Q8 *)
             | (2, 6, 9) => (24, 8)   (* (C6 x C2) : C2 = C3 : D8 *)
             | (2, 6, 13) => (24, 6)  (* D24 *)
             | (4, 3, 1) => (24, 1)   (* C3 : C8 *)
             | (4, 3, 3) => (24, 7)   (* C2 x Dic3 *)
             | (4, 3, 7) => (24, 5)   (* C4 x S3 *)
             | (4, 3, 15) => (24, 14) (* C2 x D12 *)
             | (6, 2, 1) => (24, 11)  (* C3 x Q8 *)
             | (6, 2, 5) => (24, 10)  (* C3 x D8 *)
             | _ => (24, 12))
        | 36 =>
            if zOrd = 1 andalso dOrd = 9 andalso countOf 4 = 18 then (36, 9)
            else if zOrd = 1 andalso dOrd = 9 andalso countOf 2 = 15 andalso countOf 4 = 0 then (36, 10)
            else (36, 1)
        | 48 =>
            if zOrd = 2 andalso dOrd = 24 andalso countOf 2 = 1 then (48, 28)
            else if zOrd = 2 andalso dOrd = 24 andalso countOf 2 = 13 then (48, 29)
            else if zOrd = 2 andalso dOrd = 12 andalso countOf 2 = 19 then (48, 48)
            else (48, 29)
        | 60 =>
            if zOrd = 1 andalso dOrd = 60 then (60, 5) (* A5 *)
            else (60, 1)
        | 120 =>
            if zOrd = 1 andalso dOrd = 60 andalso countOf 5 = 24 then (120, 34) (* S5 *)
            else (120, 1)
        | _ =>
            let
              val {factors, ...} = FactorInt.factorInt (IntInf.fromInt ord)
            in
              case factors of
                [(p, 1), (q, 1)] =>
                  let val (p0, q0) = if IntInf.< (p, q) then (p, q) else (q, p) in
                    if p0 = twoI then (ord, 1)
                    else if IntInf.rem (q0, p0) = oneI then (ord, 1)
                    else (ord, 1)
                  end
              | _ => (ord, 1)
            end
    end

  fun identify (g : t) : int * int = identifyPerms (#perms g)

  fun export (g : t, format : string) : string =
    let
      val fmt = String.map Char.toLower format
      val deg = #deg g
      val gs = #gens g
      fun permToGap (p : Perm.t) : string =
        let
          val cycs = List.filter (fn c => List.length c > 1) (Perm.cycles p)
          fun fmtCyc c = "(" ^ String.concatWith ", " (List.map Int.toString c) ^ ")"
        in
          if List.null cycs then "()"
          else String.concat (List.map fmtCyc cycs)
        end
      fun permToMagma (p : Perm.t) : string =
        let
          val imgs = Perm.toImages p
          val items = List.tabulate (Vector.length imgs, fn i => Int.toString (Vector.sub (imgs, i)))
        in
          "[" ^ String.concatWith ", " items ^ "]"
        end
    in
      if fmt = "gap" then
        if List.null gs then "Group(())"
        else "Group(" ^ String.concatWith ", " (List.map permToGap gs) ^ ")"
      else if fmt = "magma" then
        if List.null gs then
          let val idStr = permToMagma (Perm.identity deg)
          in "PermutationGroup<" ^ Int.toString deg ^ "|" ^ idStr ^ ">" end
        else
          "PermutationGroup<" ^ Int.toString deg ^ "|" ^ String.concatWith ", " (List.map permToMagma gs) ^ ">"
      else
        MathError.raiseError (MathError.Domain, "Galois.export", "unsupported format '" ^ format ^ "' (expected \"gap\" or \"magma\")")
    end

  (* ---- Dixon character table, charPoly, charDet ---- *)

  fun charTable (prec : int) (g : t) : char_table =
    let
      val () =
        if prec <= 0 then
          MathError.raiseError (MathError.Precision, "Galois.charTable", "precision must be positive")
        else ()
      val pWork = Int.max (prec, 128)
      val classes = conjClasses g
      val r = List.length classes
      val perms = #perms g
      val {n, mulTbl, invTbl, findIdx} = buildGroupTable perms
      val classReps = Vector.fromList (List.map (fn c =>
        Option.valOf (findIdx (List.hd c))) classes)
      val classSizes = Vector.fromList (List.map List.length classes)
      val elemToClass = Array.array (n, 0)
      val () =
        let
          fun fill (ci, []) = ()
            | fill (ci, c :: cs) =
                (List.app (fn p =>
                  case findIdx p of
                    SOME idx => Array.update (elemToClass, idx, ci)
                  | NONE => ()) c;
                 fill (ci + 1, cs))
        in
          fill (0, classes)
        end
      val expG = Vector.foldl (fn (p, acc) => lcmInf (acc, Perm.order p)) oneI perms
      val minP = IntInf.max (IntInf.fromInt r,
                   IntInf.+ (IntInf.* (twoI, #1 (MathBits.sqrtInt (IntInf.fromInt n))), fourI))
      val primeP =
        let
          fun findP k =
            let val cand = IntInf.+ (IntInf.* (k, expG), oneI) in
              if IntInf.> (cand, minP) andalso Prime.isPrime cand then cand
              else findP (IntInf.+ (k, oneI))
            end
        in
          findP oneI
        end
      val ff = FiniteField.init (primeP, 1)
      val ffCtx = FiniteField.finiteFieldCtx ff
      val oneF = #one (#ring (#field ffCtx))
      val zeroF = #zero (#ring (#field ffCtx))
      fun intToF k = #fromInt (#ring (#field ffCtx)) (IntInf.fromInt k)
      fun ffToInt x =
        let val cs = FiniteField.toCoeffs (ff, x)
        in if Vector.length cs = 0 then zeroI else Vector.sub (cs, 0) end

      (* Class multiplication matrix N_k: (N_k)_{i, j} = c_{k, i}^j = #{x in C_k : x^{-1} z_j in C_i} *)
      val classIdxVecs = Vector.fromList (List.map (fn c =>
        Vector.fromList (List.map (fn p => Option.valOf (findIdx p)) c)) classes)
      fun buildClassMat (k : int) : FiniteField.elt vector vector =
        let
          val mat = Array.tabulate (r, fn _ => Array.array (r, 0))
          val ck = Vector.sub (classIdxVecs, k)
          val nk = Vector.length ck
          fun loopX ix =
            if ix >= nk then ()
            else
              let
                val x = Vector.sub (ck, ix)
                val xInv = Vector.sub (invTbl, x)
                val rowXInv = Vector.sub (mulTbl, xInv)
                fun loopJ j =
                  if j >= r then ()
                  else
                    let
                      val zj = Vector.sub (classReps, j)
                      val y = Vector.sub (rowXInv, zj)
                      val i = Array.sub (elemToClass, y)
                      val rowI = Array.sub (mat, i)
                    in
                      Array.update (rowI, j, Array.sub (rowI, j) + 1);
                      loopJ (j + 1)
                    end
              in
                loopJ 0;
                loopX (ix + 1)
              end
          val () = loopX 0
        in
          Vector.tabulate (r, fn i =>
            let val rowI = Array.sub (mat, i) in
              Vector.tabulate (r, fn j => intToF (Array.sub (rowI, j)))
            end)
        end

      (* Restrict matrix M (r x r) to subspace spanned by basis rows B (m x r) -> m x m matrix A with B * M^T?
         Wait: right eigenvectors N_k * w = lam * w! So if columns of B (r x m) span invariant subspace V,
         then N_k * B = B * A_V (where B_cols are basis columns of V). *)
      fun matMulF (a : FiniteField.elt vector vector, b : FiniteField.elt vector vector) =
        let
          val ra = Vector.length a
          val ca = if ra = 0 then 0 else Vector.length (Vector.sub (a, 0))
          val cb = if Vector.length b = 0 then 0 else Vector.length (Vector.sub (b, 0))
          val fRing = #ring (#field ffCtx)
        in
          Vector.tabulate (ra, fn i =>
            Vector.tabulate (cb, fn j =>
              let
                fun sum (t, acc) =
                  if t >= ca then acc
                  else sum (t + 1, #add fRing (acc,
                    #mul fRing (Vector.sub (Vector.sub (a, i), t), Vector.sub (Vector.sub (b, t), j))))
              in
                sum (0, zeroF)
              end))
        end

      (* Solve B * A = M * B for m x m matrix A over F_p *)
      fun solveLeft (b : FiniteField.elt vector vector, mb : FiniteField.elt vector vector) =
        let
          val rr = Vector.length b
          val m = Vector.length (Vector.sub (b, 0))
          val fCtx = #field ffCtx
          val aug = Array.tabulate (rr, fn i =>
            Array.tabulate (2 * m, fn j =>
              if j < m then Vector.sub (Vector.sub (b, i), j)
              else Vector.sub (Vector.sub (mb, i), j - m)))
          fun get (i, j) = Array.sub (Array.sub (aug, i), j)
          fun set (i, j, v) = Array.update (Array.sub (aug, i), j, v)
          fun gauss (col, pivRow, pivList) =
            if col >= m orelse pivRow >= rr then List.rev pivList
            else
              let
                fun findPiv row =
                  if row >= rr then NONE
                  else if not (#isZero (#ring fCtx) (get (row, col))) then SOME row
                  else findPiv (row + 1)
              in
                case findPiv pivRow of
                  NONE => gauss (col + 1, pivRow, pivList)
                | SOME pr =>
                    let
                      val tmp = Array.sub (aug, pivRow)
                      val () = Array.update (aug, pivRow, Array.sub (aug, pr))
                      val () = Array.update (aug, pr, tmp)
                      val invP = #inv fCtx (get (pivRow, col))
                      fun scaleRow j =
                        if j >= 2 * m then ()
                        else (set (pivRow, j, #mul (#ring fCtx) (get (pivRow, j), invP)); scaleRow (j + 1))
                      val () = scaleRow col
                      fun elim row =
                        if row >= rr then ()
                        else if row = pivRow then elim (row + 1)
                        else
                          let val factor = get (row, col) in
                            if #isZero (#ring fCtx) factor then ()
                            else
                              let
                                fun subJ j =
                                  if j >= 2 * m then ()
                                  else (set (row, j, #sub (#ring fCtx) (get (row, j),
                                    #mul (#ring fCtx) (factor, get (pivRow, j)))); subJ (j + 1))
                              in
                                subJ col
                              end;
                            elim (row + 1)
                          end
                      val () = elim 0
                    in
                      gauss (col + 1, pivRow + 1, pivRow :: pivList)
                    end
              end
          val _ = gauss (0, 0, [])
        in
          Vector.tabulate (m, fn i => Vector.tabulate (m, fn j => get (i, m + j)))
        end

      fun nullspaceF (aMat : FiniteField.elt vector vector) : FiniteField.elt vector vector =
        let
          val m = Vector.length aMat
          val nCols = if m = 0 then 0 else Vector.length (Vector.sub (aMat, 0))
          val fCtx = #field ffCtx
          val mat = Array.tabulate (m, fn i => Array.tabulate (nCols, fn j => Vector.sub (Vector.sub (aMat, i), j)))
          fun get (i, j) = Array.sub (Array.sub (mat, i), j)
          fun set (i, j, v) = Array.update (Array.sub (mat, i), j, v)
          val pivCols = Array.array (m, ~1)
          fun rref (col, row) =
            if col >= nCols orelse row >= m then row
            else
              let
                fun findP i =
                  if i >= m then NONE
                  else if not (#isZero (#ring fCtx) (get (i, col))) then SOME i
                  else findP (i + 1)
              in
                case findP row of
                  NONE => rref (col + 1, row)
                | SOME pr =>
                    let
                      val tmp = Array.sub (mat, row)
                      val () = Array.update (mat, row, Array.sub (mat, pr))
                      val () = Array.update (mat, pr, tmp)
                      val invP = #inv fCtx (get (row, col))
                      fun sc j =
                        if j >= nCols then ()
                        else (set (row, j, #mul (#ring fCtx) (get (row, j), invP)); sc (j + 1))
                      val () = sc col
                      fun el i =
                        if i >= m then ()
                        else if i = row then el (i + 1)
                        else
                          let val f = get (i, col) in
                            if #isZero (#ring fCtx) f then ()
                            else
                              let fun sj j = if j >= nCols then () else
                                (set (i, j, #sub (#ring fCtx) (get (i, j), #mul (#ring fCtx) (f, get (row, j)))); sj (j + 1))
                              in sj col end;
                            el (i + 1)
                          end
                      val () = el 0
                      val () = Array.update (pivCols, row, col)
                    in
                      rref (col + 1, row + 1)
                    end
              end
          val rank = rref (0, 0)
          val isPiv = Array.array (nCols, false)
          val () =
            let fun mark i = if i >= rank then () else (Array.update (isPiv, Array.sub (pivCols, i), true); mark (i + 1))
            in mark 0 end
          val freeCols =
            let
              fun collect (j, acc) =
                if j >= nCols then List.rev acc
                else if Array.sub (isPiv, j) then collect (j + 1, acc)
                else collect (j + 1, j :: acc)
            in
              collect (0, [])
            end
          val basisCols = List.map (fn fc =>
            let val v = Array.array (nCols, zeroF) in
              Array.update (v, fc, oneF);
              let
                fun fill i =
                  if i >= rank then ()
                  else (Array.update (v, Array.sub (pivCols, i), #neg (#ring fCtx) (get (i, fc))); fill (i + 1))
              in
                fill 0
              end;
              Array.vector v
            end) freeCols
          val kCols = List.length basisCols
        in
          Vector.tabulate (nCols, fn i =>
            Vector.tabulate (kCols, fn j => Vector.sub (List.nth (basisCols, j), i)))
        end

      (* Characteristic polynomial of m x m matrix A over F_p via Hessenberg / Faddeev-LeVerrier *)
      fun charPolyF (a : FiniteField.elt vector vector) : FiniteField.elt PolyCtx.poly =
        let
          val m = Vector.length a
          val fCtx = #field ffCtx
          val fRing = #ring fCtx
          fun matMul (x, y) = matMulF (x, y)
          fun traceMat x =
            let fun go (i, acc) = if i >= m then acc else go (i + 1, #add fRing (acc, Vector.sub (Vector.sub (x, i), i)))
            in go (0, zeroF) end
          val coeffs = Array.array (m + 1, zeroF)
          val () = Array.update (coeffs, m, oneF)
          val idM = Vector.tabulate (m, fn i => Vector.tabulate (m, fn j => if i = j then oneF else zeroF))
          fun step (k, mMat) =
            if k > m then ()
            else
              let
                val am = matMul (a, mMat)
                val tr = traceMat am
                val ck = #neg fRing (#mul fRing (tr, #inv fCtx (#fromInt (#ring fCtx) (IntInf.fromInt k))))
                val () = Array.update (coeffs, m - k, ck)
                val mNext = Vector.tabulate (m, fn i =>
                  Vector.tabulate (m, fn j =>
                    if i = j then #add fRing (Vector.sub (Vector.sub (am, i), j), ck)
                    else Vector.sub (Vector.sub (am, i), j)))
              in
                step (k + 1, mNext)
              end
          val () = step (1, idM)
        in
          PolyCtx.normalize fRing (Array.vector coeffs)
        end

      fun splitSubspace (nkMat : FiniteField.elt vector vector, bBasis : FiniteField.elt vector vector)
          : FiniteField.elt vector vector list =
        let
          val m = Vector.length (Vector.sub (bBasis, 0))
        in
          if m <= 1 then [bBasis]
          else
            let
              val mb = matMulF (nkMat, bBasis)
              val aMat = solveLeft (bBasis, mb)
              val cp = charPolyF aMat
              val roots = PolyCtx.rootsFiniteField ffCtx cp
              val fRing = #ring (#field ffCtx)
              fun eigenSub (lam : FiniteField.elt) : FiniteField.elt vector vector =
                let
                  val shifted = Vector.tabulate (m, fn i =>
                    Vector.tabulate (m, fn j =>
                      if i = j then #sub fRing (Vector.sub (Vector.sub (aMat, i), j), lam)
                      else Vector.sub (Vector.sub (aMat, i), j)))
                  val ker = nullspaceF shifted
                in
                  matMulF (bBasis, ker)
                end
            in
              List.map (fn (lam, _) => eigenSub lam) roots
            end
        end

      val idBasis = Vector.tabulate (r, fn i => Vector.tabulate (r, fn j => if i = j then oneF else zeroF))
      fun splitAll (k : int, spaces : FiniteField.elt vector vector list)
          : FiniteField.elt vector vector list =
        if List.all (fn b => Vector.length (Vector.sub (b, 0)) <= 1) spaces then spaces
        else if k >= r then spaces
        else
          let
            val nkMat = buildClassMat k
            val nextSpaces = List.concat (List.map (fn b =>
              if Vector.length (Vector.sub (b, 0)) <= 1 then [b]
              else splitSubspace (nkMat, b)) spaces)
          in
            splitAll (k + 1, nextSpaces)
          end
      val eigSpaces = splitAll (1, [idBasis])

      (* Extract normalized eigenvectors w with w_0 = 1 and lift characters *)
      val invClass = Vector.tabulate (r, fn i =>
        let
          val repIdx = Vector.sub (classReps, i)
          val invIdx = Vector.sub (invTbl, repIdx)
        in
          Array.sub (elemToClass, invIdx)
        end)
      fun liftEig (bBasis : FiniteField.elt vector vector) : (int * ComplexBall.t vector) =
        let
          val w0 = Vector.sub (Vector.sub (bBasis, 0), 0)
          val invW0 = #inv (#field ffCtx) w0
          val wF = Vector.tabulate (r, fn i =>
            #mul (#ring (#field ffCtx)) (Vector.sub (Vector.sub (bBasis, i), 0), invW0))
          (* sum w_i * w_{i'} / h_i == n / d^2 mod p *)
          val fCtx = #field ffCtx
          val fRing = #ring fCtx
          val sumVal =
            let
              fun go (i, acc) =
                if i >= r then acc
                else
                  let
                    val wi = Vector.sub (wF, i)
                    val wip = Vector.sub (wF, Vector.sub (invClass, i))
                    val hi = intToF (Vector.sub (classSizes, i))
                    val term = #mul fRing (#mul fRing (wi, wip), #inv fCtx hi)
                  in
                    go (i + 1, #add fRing (acc, term))
                  end
            in
              go (0, zeroF)
            end
          val dSqF = #mul fRing (intToF n, #inv fCtx sumVal)
          val dSqInt = ffToInt dSqF
          val dInt =
            let
              fun findD d =
                if d * d > n then 1
                else if IntInf.mod (IntInf.fromInt (d * d), primeP) = dSqInt then d
                else findD (d + 1)
            in
              findD 1
            end
          val dF = intToF dInt
          val chiF = Vector.tabulate (r, fn i =>
            #mul fRing (dF, #mul fRing (Vector.sub (wF, i), #inv fCtx (intToF (Vector.sub (classSizes, i))))))
          (* Primitive expG-th root of unity in F_p *)
          val primRootP = Option.valOf (ZnStar.primRoot primeP)
          val zP = powMod (primRootP, IntInf.quot (IntInf.- (primeP, oneI), expG), primeP)
          (* Lift chiF(C_i) via eigenvalue multiplicities of g_i *)
          fun liftClass (i : int) : ComplexBall.t =
            let
              val repIdx = Vector.sub (classReps, i)
              val gPerm = Vector.sub (perms, repIdx)
              val e = IntInf.toInt (Perm.order gPerm)
            in
              if e = 1 then ComplexBall.fromInt dInt
              else
                let
                  val zE = powMod (zP, IntInf.quot (expG, IntInf.fromInt e), primeP)
                  val zEInv = invMod (zE, primeP)
                  val eInv = invMod (IntInf.fromInt e, primeP)
                  val powersClass =
                    let
                      fun go (k, curIdx, acc) =
                        if k >= e then Vector.fromList (List.rev acc)
                        else go (k + 1, Vector.sub (Vector.sub (mulTbl, curIdx), repIdx),
                                 Array.sub (elemToClass, curIdx) :: acc)
                    in
                      go (0, 0, [])
                    end
                  fun multJ j =
                    let
                      val zInvJ = powMod (zEInv, IntInf.fromInt j, primeP)
                      fun sumK (k, zp, acc) =
                        if k >= e then IntInf.mod (IntInf.* (acc, eInv), primeP)
                        else
                          let
                            val ck = Vector.sub (powersClass, k)
                            val valK = ffToInt (Vector.sub (chiF, ck))
                            val acc' = IntInf.mod (IntInf.+ (acc, IntInf.* (valK, zp)), primeP)
                          in
                            sumK (k + 1, IntInf.mod (IntInf.* (zp, zInvJ), primeP), acc')
                          end
                    in
                      IntInf.toInt (sumK (0, oneI, zeroI))
                    end
                  fun sumTerms (j, acc) =
                    if j >= e then acc
                    else
                      let val mj = multJ j in
                        if mj = 0 then sumTerms (j + 1, acc)
                        else
                          let
                            val arg = ComplexBall.fromRational pWork (Rational.make (IntInf.fromInt (2 * j), IntInf.fromInt e))
                            val root = ComplexElem.expPiI pWork arg
                            val term = ComplexBall.scale pWork (RealBall.fromInt mj, root)
                          in
                            sumTerms (j + 1, ComplexBall.add pWork (acc, term))
                          end
                      end
                in
                  sumTerms (0, ComplexBall.zero)
                end
            end
        in
          (dInt, Vector.tabulate (r, liftClass))
        end
      val lifted = List.map liftEig eigSpaces
      val sorted = mergeSortBy (fn ((d1, v1), (d2, v2)) =>
        case Int.compare (d1, d2) of
          EQUAL =>
            let
              fun isTriv v = Vector.all (fn z =>
                ComplexBall.overlaps (z, ComplexBall.one)) v
            in
              if isTriv v1 then LESS
              else if isTriv v2 then GREATER
              else EQUAL
            end
        | ord => ord) lifted
    in
      {conjClasses = classes, table = Vector.fromList (List.map #2 sorted)}
    end

  fun elemEigenMults (prec : int, g : t, chi : ComplexBall.t vector, elem : Perm.t) : (int * int) list =
    let
      val pWork = Int.max (prec, 128)
      val classes = conjClasses g
      val r = List.length classes
      val () =
        if Vector.length chi <> r then
          MathError.raiseError (MathError.DimensionMismatch, "Galois.charPoly",
            "character length does not match number of conjugacy classes")
        else ()
      fun classOf p =
        let
          fun find (i, []) = MathError.raiseError (MathError.Domain, "Galois", "element not in group")
            | find (i, c :: cs) = if List.exists (fn x => x = p) c then i else find (i + 1, cs)
        in
          find (0, classes)
        end
      val e = IntInf.toInt (Perm.order elem)
      val powClasses = Vector.tabulate (e, fn k => classOf (permPow (elem, k)))
      fun multJ j =
        let
          fun sumK (k, acc) =
            if k >= e then acc
            else
              let
                val ck = Vector.sub (powClasses, k)
                val valK = Vector.sub (chi, ck)
                val zeta = ComplexElem.expPiI pWork
                  (ComplexBall.fromRational pWork (Rational.make (IntInf.fromInt (~2 * j * k), IntInf.fromInt e)))
              in
                sumK (k + 1, ComplexBall.add pWork (acc, ComplexBall.mul pWork (valK, zeta)))
              end
          val avg = ComplexBall.divide pWork (sumK (0, ComplexBall.zero), ComplexBall.fromInt e)
        in
          if not (RealBall.containsZero (ComplexBall.im avg)) then
            MathError.raiseError (MathError.Precision, "Galois.charPoly",
              "character multiplicity has non-zero imaginary part")
          else
            case RealBall.roundInt (ComplexBall.re avg) of
              SOME m =>
                if IntInf.< (m, zeroI) then
                  MathError.raiseError (MathError.Domain, "Galois.charPoly",
                    "negative eigenvalue multiplicity (invalid virtual character)")
                else IntInf.toInt m
            | NONE =>
                MathError.raiseError (MathError.Precision, "Galois.charPoly",
                  "insufficient precision to determine eigenvalue multiplicity")
        end
    in
      List.tabulate (e, fn j => (j, multJ j))
    end

  fun charPoly (prec : int) (g : t, chi : ComplexBall.t vector, elem : Perm.t)
      : ComplexBall.t PolyCtx.poly =
    let
      val () =
        if prec <= 0 then
          MathError.raiseError (MathError.Precision, "Galois.charPoly", "precision must be positive")
        else ()
      val pWork = Int.max (prec, 128)
      val e = IntInf.toInt (Perm.order elem)
      val mults = elemEigenMults (pWork, g, chi, elem)
      fun polyMul (a : ComplexBall.t vector, b : ComplexBall.t vector) : ComplexBall.t vector =
        let
          val da = Vector.length a - 1
          val db = Vector.length b - 1
        in
          if da < 0 orelse db < 0 then Vector.fromList []
          else
            let
              val arr = Array.array (da + db + 1, ComplexBall.zero)
              fun loopI i =
                if i > da then ()
                else
                  let
                    val ai = Vector.sub (a, i)
                    fun loopJ j =
                      if j > db then ()
                      else
                        let val cur = Array.sub (arr, i + j) in
                          Array.update (arr, i + j, ComplexBall.add pWork (cur, ComplexBall.mul pWork (ai, Vector.sub (b, j))));
                          loopJ (j + 1)
                        end
                  in
                    loopJ 0;
                    loopI (i + 1)
                  end
              val () = loopI 0
            in
              Array.vector arr
            end
        end
      val acc0 = Vector.fromList [ComplexBall.one]
    in
      List.foldl (fn ((j, mj), acc) =>
        if mj <= 0 then acc
        else
          let
            val lam = ComplexElem.expPiI pWork
              (ComplexBall.fromRational pWork (Rational.make (IntInf.fromInt (2 * j), IntInf.fromInt e)))
            val lin = Vector.fromList [ComplexBall.one, ComplexBall.neg lam]
            fun powP (k, cur) = if k <= 0 then cur else powP (k - 1, polyMul (cur, lin))
          in
            powP (mj, acc)
          end) acc0 mults
    end

  fun charDet (prec : int) (g : t, chi : ComplexBall.t vector) : ComplexBall.t vector =
    let
      val () =
        if prec <= 0 then
          MathError.raiseError (MathError.Precision, "Galois.charDet", "precision must be positive")
        else ()
      val pWork = Int.max (prec, 128)
      val classes = conjClasses g
    in
      Vector.fromList (List.map (fn c =>
        let
          val rep = List.hd c
          val e = IntInf.toInt (Perm.order rep)
          val mults = elemEigenMults (pWork, g, chi, rep)
          val totalPhase = List.foldl (fn ((j, mj), acc) => acc + j * mj) 0 mults
          val rPhase = Rational.make (IntInf.fromInt (2 * (totalPhase mod e)), IntInf.fromInt e)
        in
          ComplexElem.expPiI pWork (ComplexBall.fromRational pWork rPhase)
        end) classes)
    end

  (* ---- Subgroups, fixed fields, subfields, permToPol ---- *)

  fun subgroups (g : t) : subgroup list =
    let
      val perms = #perms g
      val {n, mulTbl, ...} = buildGroupTable perms
      val idBit = oneI
      (* Collect all cyclic subgroups <x> as distinct (bitmask, generator) pairs *)
      fun collectCyclic (i, seenPairs) =
        if i >= n then seenPairs
        else
          let
            val m = closureMask (n, mulTbl, idBit, i)
            fun ins (x, idx, []) = [(x, idx)]
              | ins (x, idx, (y, j) :: ys) =
                  case IntInf.compare (x, y) of
                    EQUAL => (y, j) :: ys
                  | LESS => (x, idx) :: (y, j) :: ys
                  | GREATER => (y, j) :: ins (x, idx, ys)
          in
            collectCyclic (i + 1, ins (m, i, seenPairs))
          end
      val cycPairs = collectCyclic (0, [])
      val cycGens = List.map #2 cycPairs
      fun insertMask (m : IntInf.int, []) = ([m], true)
        | insertMask (m, y :: ys) =
            case IntInf.compare (m, y) of
              EQUAL => (y :: ys, false)
            | LESS => (m :: y :: ys, true)
            | GREATER =>
                let val (ys', added) = insertMask (m, ys)
                in (y :: ys', added) end
      val maxSubgroups = 20000
      fun closeAll ([], known, _) = known
        | closeAll (m :: ms, known, cnt) =
            let
              fun tryGen (genIdx, (qA, kA, cA)) =
                if IntInf.andb (m, IntInf.<< (oneI, Word.fromInt genIdx)) <> zeroI then (qA, kA, cA)
                else
                  let
                    val m2 = closureMask (n, mulTbl, m, genIdx)
                    val (kNext, added) = insertMask (m2, kA)
                  in
                    if added then
                      if cA + 1 > maxSubgroups then
                        MathError.raiseError (MathError.Budget, "Galois.subgroups",
                          "subgroup lattice exceeds enumeration budget")
                      else (m2 :: qA, kNext, cA + 1)
                    else (qA, kNext, cA)
                  end
              val (qNext, kNext, cNext) = List.foldl tryGen (ms, known, cnt) cycGens
            in
              closeAll (qNext, kNext, cNext)
            end
      val allMasks = closeAll ([idBit], [idBit], 1)
      val withOrds = List.map (fn m => (maskCardinality (n, m), m)) allMasks
      val sorted = mergeSortBy (fn ((o1, m1), (o2, m2)) =>
        case Int.compare (o1, o2) of
          EQUAL => IntInf.compare (m1, m2)
        | ord => ord) withOrds
    in
      List.map (fn (_, m) =>
        let val (gs, os) = gensOfMask (n, perms, mulTbl, m)
        in {gens = gs, orders = os} end) sorted
    end

  fun permToPol (g : t, perm : Perm.t) : RatPoly.t =
    let
      val perms = #perms g
      val auts = #autPols g
      val n = Vector.length perms
      fun find i =
        if i >= n then
          MathError.raiseError (MathError.Domain, "Galois.permToPol", "permutation does not belong to group")
        else if Vector.sub (perms, i) = perm then Vector.sub (auts, i)
        else find (i + 1)
    in
      find 0
    end

  fun fixedField (g : t, sub : subgroup) : IntPoly.t * RatPoly.t =
    let
      val perms = #perms g
      val {n, mulTbl, ...} = buildGroupTable perms
      val hMask =
        List.foldl (fn (p, m) =>
          let
            val idx =
              let
                fun find i =
                  if i >= n then
                    MathError.raiseError (MathError.Domain, "Galois.fixedField", "subgroup element not in group")
                  else if Vector.sub (perms, i) = p then i
                  else find (i + 1)
              in
                find 0
              end
          in
            closureMask (n, mulTbl, m, idx)
          end) oneI (#gens sub)
      val hOrd = maskCardinality (n, hMask)
      val deg = #deg g
      val subDeg = deg div hOrd
    in
      if hOrd = 1 then (#pol g, RatPoly.x)
      else if hOrd = n then (IntPoly.x, RatPoly.zero)
      else
        let
          val nf = getNf g
          val zk = Nf.zk nf
          val tR = RatPoly.fromIntPoly (#pol g)
          (* Build exact Q-matrix of action of each generator `h` on the `nf` basis *)
          fun autMatrixRat (h : Perm.t) : RatMat.t =
            let val aPol = permToPol (g, h) in
              RatMat.transpose (RatMat.fromRows (Vector.tabulate (deg, fn j =>
                let
                  val wj = Vector.sub (zk, j)
                  val img = Nf.galoisApply (nf, aPol, Nf.algToBasis (nf, wj))
                in
                  Nf.toCoords img
                end)))
            end
          val gensH = #gens sub
          (* Intersect ker(M_h - I) over Q *)
          val fullRows =
            List.concat (List.map (fn h =>
              let
                val mh = autMatrixRat h
              in
                List.tabulate (deg, fn i =>
                  Vector.tabulate (deg, fn j =>
                    let val v = RatMat.sub (mh, i, j) in
                      if i = j then Rational.- (v, Rational.one) else v
                    end))
              end) gensH)
          val sysMat = RatMat.fromRows (Vector.fromList fullRows)
          val nsCols = RatMat.ker sysMat
          val kCols = RatMat.cols nsCols
          val () =
            if kCols <> subDeg then
              MathError.raiseError (MathError.Domain, "Galois.fixedField", "fixed subspace dimension mismatch")
            else ()
          val (intMat, _) = RatMat.clearDenom nsCols
          val hnfBasis = IntMat.hnf intMat
          val basisElts = Vector.tabulate (subDeg, fn j =>
            Nf.fromCoords (Vector.tabulate (deg, fn i =>
              Rational.fromIntInf (IntMat.sub (hnfBasis, i, j)))))
          fun mulMatOfElt (e : Nf.elt) : RatMat.t =
            RatMat.transpose (RatMat.fromRows (Vector.tabulate (deg, fn j =>
              let
                val wj = Nf.fromCoords (Vector.tabulate (deg, fn i =>
                  if i = j then Rational.one else Rational.zero))
              in
                Nf.toCoords (Nf.eltMul (nf, e, wj))
              end)))
          fun tryElt (e : Nf.elt) : (IntPoly.t * RatPoly.t) option =
            let
              val mpRat = RatMat.minPoly (mulMatOfElt e)
            in
              if RatPoly.degree mpRat <> subDeg then NONE
              else
                let
                  val (mpInt, _) = RatPoly.clearDenom mpRat
                  val mpPrim = IntPoly.primitivePart mpInt
                  val lc = IntPoly.lead mpPrim
                  val mpMon = if lc = oneI then mpPrim else IntPoly.toMonic mpPrim
                  val eAlg =
                    if lc = oneI then Nf.basisToAlg (nf, e)
                    else RatPoly.scale (Rational.fromIntInf lc, Nf.basisToAlg (nf, e))
                in
                  SOME (mpMon, eAlg)
                end
            end
          fun searchSingle j =
            if j >= subDeg then NONE
            else
              case tryElt (Vector.sub (basisElts, j)) of
                SOME res => SOME res
              | NONE => searchSingle (j + 1)
          fun searchComb (c, stepCnt, rng) =
            if stepCnt > 500 then
              MathError.raiseError (MathError.Budget, "Galois.fixedField",
                "failed to find primitive element for fixed field within search bound")
            else
              let
                fun build (i, r, acc) =
                  if i >= subDeg then (acc, r)
                  else
                    let val (kInt, r') = Random.int (~c, c) r in
                      build (i + 1, r', Nf.eltAdd (nf, acc,
                        Nf.eltMul (nf, Nf.algToBasis (nf, RatPoly.const (Rational.fromInt kInt)),
                          Vector.sub (basisElts, i))))
                    end
                val (cand, rng') = build (0, rng, Nf.zero nf)
              in
                case tryElt cand of
                  SOME res => res
                | NONE => searchComb (c + (if stepCnt mod 4 = 0 then 1 else 0), stepCnt + 1, rng')
              end
          val (pRaw, embRaw) =
            case searchSingle 0 of
              SOME res => res
            | NONE => searchComb (1, 1, Random.fromSeed 0w137)
          val (pBest, revMap) = Nf.polRedBest pRaw
          val fwdMap = Nf.modReverse (revMap, RatPoly.fromIntPoly pBest)
          val embBest = evalRatPolyModPol (fwdMap, embRaw, tR)
        in
          (pBest, embBest)
        end
    end

  fun subfields (g : t) : (IntPoly.t * RatPoly.t) list =
    List.map (fn sub => fixedField (g, sub)) (subgroups g)

  (* ---- Cyclotomic subfields: subcyclo ---- *)

  fun znStarMinimalConductor (znGroup : ZnStar.group, sub : AbelianGroup.subgroup)
      : IntInf.int * IntInf.int list =
    let
      val n = ZnStar.modulus znGroup
      val hs = ZnStar.subgroupGenerators (znGroup, sub)
    in
      if n <= twoI then (oneI, [])
      else
        let
          val abG = ZnStar.abelianGroup znGroup
          val cyc = AbelianGroup.cyc abG
          val r = List.length cyc
          (* Use AbelianGroup character duality on znGroup to find exact conductor *)
          val cycVec = Vector.fromList cyc
          fun charsTrivialOnH () : ZnStar.dchar list =
            if r = 0 then []
            else
              let
                (* Characters chi = [e_0, ..., e_{r-1}] with sum e_i * (cyc_0/cyc_i) * h_{i,j} == 0 mod cyc_0 *)
                val d0 = List.hd cyc
                val hCols = #hnfCols sub
                val nH = Vector.length hCols
                val () = Vector.app (fn col =>
                  if Vector.length col <> r then
                    MathError.raiseError (MathError.DimensionMismatch, "Galois.subcyclo",
                      "subgroup column length does not match (Z/nZ)* rank")
                  else ()) hCols
                (* Enumerate all chars on abG if order <= 4096, or exact Z-kernel of [eqMat | d0*I] *)
                fun isZeroMod (chi : IntInf.int list) : bool =
                  let
                    fun chkCol j =
                      if j >= nH then true
                      else
                        let
                          val col = Vector.sub (hCols, j)
                          val rat = AbelianGroup.charEvalRational (abG, chi,
                            List.tabulate (r, fn i => Vector.sub (col, i)))
                        in
                          Rational.num rat = zeroI andalso chkCol (j + 1)
                        end
                  in
                    chkCol 0
                  end
                (* If |G| <= 4096, enumerate dual; else generate dual basis via exact IntMat.kerInt *)
                val dualGens =
                  if IntInf.<= (AbelianGroup.order abG, IntInf.fromInt 4096) then
                    let
                      fun enum (i, acc) =
                        if i >= r then
                          List.map (fn cs => ZnStar.charFromVec (znGroup, cs))
                            (List.filter isZeroMod (List.map List.rev acc))
                        else
                          let
                            val di = IntInf.toInt (Vector.sub (cycVec, i))
                            fun addCoord c =
                              List.map (fn rest => IntInf.fromInt c :: rest)
                            val nextAcc = List.concat (List.tabulate (di, fn c =>
                              addCoord c acc))
                          in
                            enum (i + 1, nextAcc)
                          end
                    in
                      enum (0, [[]])
                    end
                  else if nH = 0 then
                    List.tabulate (r, fn k =>
                      ZnStar.charFromVec (znGroup, List.tabulate (r, fn i =>
                        if i = k then oneI else zeroI)))
                  else
                    let
                      val mSys = IntMat.fromRows (Vector.tabulate (nH, fn row =>
                        let val col = Vector.sub (hCols, row) in
                          Vector.tabulate (r + nH, fn colIdx =>
                            if colIdx < r then
                              IntInf.* (Vector.sub (col, colIdx), IntInf.quot (d0, Vector.sub (cycVec, colIdx)))
                            else if colIdx - r = row then d0
                            else zeroI)
                        end))
                      val nsInt = IntMat.kerInt mSys
                      val kCols = IntMat.cols nsInt
                    in
                      List.tabulate (kCols, fn j =>
                        ZnStar.charFromVec (znGroup, List.tabulate (r, fn i =>
                          IntInf.mod (IntMat.sub (nsInt, i, j), Vector.sub (cycVec, i)))))
                    end
              in
                dualGens
              end
          val chars = charsTrivialOnH ()
          val cond = List.foldl (fn (chi, acc) =>
            lcmInf (acc, ZnStar.charConductor (znGroup, chi))) oneI chars
          val condFinal = if IntInf.rem (cond, fourI) = twoI then IntInf.quot (cond, twoI) else cond
          val hsMod = List.map (fn h => IntInf.mod (h, condFinal)) hs
        in
          (condFinal, hsMod)
        end
    end

  fun subcyclo (znGroup : ZnStar.group, subgroup : AbelianGroup.subgroup) : IntPoly.t =
    let
      val (f, hs) = znStarMinimalConductor (znGroup, subgroup)
    in
      if f <= twoI then IntPoly.fromDescCoeffs [oneI, IntInf.~ oneI]
      else if IntInf.> (f, IntInf.fromInt 50000) then
        MathError.raiseError (MathError.Budget, "Galois.subcyclo",
          "minimal conductor exceeds subcyclo budget (50000)")
      else
        let
          val fInt = IntInf.toInt f
          val znF = ZnStar.init f
          val phiF = IntInf.toInt (AbelianGroup.order (ZnStar.abelianGroup znF))
          (* Enumerate elements of H <= (Z/fZ)^* and cosets *)
          val hArr = Array.array (fInt, false)
          val () = Array.update (hArr, 1, true)
          val coprimeElems = List.filter (fn a => gcdInf (IntInf.fromInt a, f) = oneI)
            (List.tabulate (fInt - 1, fn i => i + 1))
          val hsClean = List.filter (fn h => gcdInf (h, f) = oneI) (List.map (fn h => IntInf.mod (h, f)) hs)
          fun closeH ([], queue) =
                let val _ = queue in () end
            | closeH (h :: rest, queue) =
                let
                  val newlyAdded = List.foldl (fn (a, acc) =>
                    let val prod = (a * IntInf.toInt h) mod fInt in
                      if Array.sub (hArr, prod) then acc
                      else (Array.update (hArr, prod, true); prod :: acc)
                    end) [] queue
                in
                  closeH (rest, queue @ newlyAdded)
                end
          (* Iterative closure under hsClean *)
          fun saturate () =
            let
              val cur = List.filter (fn a => Array.sub (hArr, a)) coprimeElems
              val added = List.foldl (fn (h, ch) =>
                let val hI = IntInf.toInt h in
                  List.foldl (fn (a, ch2) =>
                    let val p = (a * hI) mod fInt in
                      if Array.sub (hArr, p) then ch2
                      else (Array.update (hArr, p, true); true)
                    end) ch cur
                end) false hsClean
            in
              if added then saturate () else ()
            end
          val () = saturate ()
          val hElems = List.filter (fn a => Array.sub (hArr, a)) coprimeElems
          val degL = phiF div List.length hElems
          val cosets =
            let
              val seen = Array.array (fInt, false)
              fun go ([], acc) = List.rev acc
                | go (c :: cs, acc) =
                    if Array.sub (seen, c) then go (cs, acc)
                    else
                      let
                        val cos = List.map (fn h => (c * h) mod fInt) hElems
                        val () = List.app (fn x => Array.update (seen, x, true)) cos
                      in
                        go (cs, cos :: acc)
                      end
            in
              go (coprimeElems, [])
            end
          val _ = closeH
          fun tryBasisShift (shiftVec : int list, prec : int) : IntPoly.t option =
            let
              fun evalCoset (cos : int list) : ComplexBall.t =
                List.foldl (fn (a, acc) =>
                  let
                    fun term (k, [], s) = s
                      | term (k, c :: cs, s) =
                          if c = 0 then term (k + 1, cs, s)
                          else
                            let
                              val expA = (a * k) mod fInt
                              val arg = ComplexBall.fromRational prec
                                (Rational.make (IntInf.fromInt (2 * expA), f))
                              val z = ComplexElem.expPiI prec arg
                            in
                              term (k + 1, cs, ComplexBall.add prec (s,
                                ComplexBall.scale prec (RealBall.fromInt c, z)))
                            end
                  in
                    ComplexBall.add prec (acc, term (1, shiftVec, ComplexBall.zero))
                  end) ComplexBall.zero cos
              val rootsC = List.map evalCoset cosets
              (* Build monic polynomial prod (x - r) *)
              fun mulLin (polyC : ComplexBall.t list, rC : ComplexBall.t) : ComplexBall.t list =
                let
                  val zeroC = ComplexBall.zero
                  val shifted = zeroC :: polyC
                  val scaled = List.map (fn c => ComplexBall.mul prec (c, ComplexBall.neg rC)) polyC @ [zeroC]
                in
                  ListPair.map (fn (a, b) => ComplexBall.add prec (a, b)) (shifted, scaled)
                end
              val coeffsC = List.foldl (fn (rC, acc) => mulLin (acc, rC)) [ComplexBall.one] rootsC
              fun roundAll ([], acc) = SOME (List.rev acc)
                | roundAll (z :: zs, acc) =
                    if not (RealBall.containsZero (ComplexBall.im z)) then NONE
                    else
                      case RealBall.roundInt (ComplexBall.re z) of
                        SOME v => roundAll (zs, v :: acc)
                      | NONE => NONE
            in
              case roundAll (coeffsC, []) of
                NONE => NONE
              | SOME intCs =>
                  let val p = IntPoly.fromCoeffs (Vector.fromList intCs) in
                    if IntPoly.degree p = degL andalso PolyFactor.isIrreducibleInt p then SOME p
                    else NONE
                  end
            end
          val shifts =
            [[1], [1, 1], [1, 0, 1], [1, 2], [2, 1, 1], [1, 1, 1], [1, 0, 0, 1], [1, ~1, 1], [1, 2, 3]]
          fun search ([], prec) =
                if prec >= 1024 then
                  MathError.raiseError (MathError.Precision, "Galois.subcyclo",
                    "failed to find primitive Gaussian period")
                else search (shifts, prec * 2)
            | search (sh :: rest, prec) =
                case tryBasisShift (sh, prec) of
                  SOME p => p
                | NONE => search (rest, prec)
        in
          search (shifts, Int.max (128, degL * 12 + 64))
        end
    end

  (* ---- Stauduhar polGalois (degrees 1..7 built-in + 8..11 via galdata) ---- *)

  fun squarefreeRootsIntPoly (prec : int, poly : IntPoly.t) : ComplexBall.t vector =
    let
      val rts = PolyFactor.rootsComplex prec (RatPoly.fromIntPoly poly)
    in
      Vector.fromList (List.map #1 rts)
    end

  fun rootsToIntPoly (prec : int, roots : ComplexBall.t list) : IntPoly.t option =
    let
      fun mulLin (polyC, rC) =
        let
          val shifted = ComplexBall.zero :: polyC
          val scaled = List.map (fn c => ComplexBall.mul prec (c, ComplexBall.neg rC)) polyC @ [ComplexBall.zero]
        in
          ListPair.map (fn (a, b) => ComplexBall.add prec (a, b)) (shifted, scaled)
        end
      val coeffsC = List.foldl (fn (rC, acc) => mulLin (acc, rC)) [ComplexBall.one] roots
      fun roundAll ([], acc) = SOME (List.rev acc)
        | roundAll (z :: zs, acc) =
            if not (RealBall.containsZero (ComplexBall.im z)) then NONE
            else
              case RealBall.roundInt (ComplexBall.re z) of
                SOME v => roundAll (zs, v :: acc)
              | NONE => NONE
    in
      Option.map (fn cs => IntPoly.fromCoeffs (Vector.fromList cs)) (roundAll (coeffsC, []))
    end

  fun isSquareFreeIntPoly (p : IntPoly.t) : bool =
    IntPoly.degree p >= 1 andalso IntPoly.degree (IntPoly.gcd (p, IntPoly.deriv p)) = 0

  fun isSquareInt (n : IntInf.int) : bool =
    if IntInf.< (n, zeroI) then false
    else
      let val (s, r) = MathBits.sqrtInt n
      in r = zeroI andalso IntInf.* (s, s) = n end

  fun polGaloisSmall (polyIn : IntPoly.t) : group_id =
    let
      val deg = IntPoly.degree polyIn
      fun mkRes (ord, sgn, idx, nm) : group_id = {order = ord, sign = sgn, index = idx, name = nm}
    in
      if deg = 1 then mkRes (1, 1, 1, "S1")
      else if deg = 2 then mkRes (2, ~1, 1, "S2")
      else if deg = 3 then
        if isSquareInt (IntPoly.disc polyIn) then mkRes (3, 1, 1, "A3")
        else mkRes (6, ~1, 2, "S3")
      else
        let
          fun attempt (x : IntPoly.t, rng : Random.gen, tries : int) : group_id =
            let
              fun nextPoly () =
                if tries >= 16 then
                  MathError.raiseError (MathError.Budget, "Galois.polGalois",
                    "Tschirnhausen resolvent retry limit exceeded")
                else
                  let val (x', r') = Nf.polTschirnhaus (rng, x) in
                    attempt (if IntPoly.lead x' = oneI then x' else IntPoly.toMonic x', r', tries + 1)
                  end
              val rBound = PolyFactor.rootsBound 64 (RatPoly.fromIntPoly x)
              val rBits =
                case RealBall.ceil (RealBall.add 64 (rBound, RealBall.one)) of
                  SOME v => Int.max (1, IntInf.log2 (IntInf.max (twoI, v)))
                | NONE => 32
              val initPrec = Int.min (2048, Int.max (128, rBits * (if deg = 6 then 64 else 32) + 96))
              fun transRoot (v : ComplexBall.t vector, i : int, j : int) : ComplexBall.t vector =
                Vector.tabulate (Vector.length v, fn k =>
                  if k = i then Vector.sub (v, j)
                  else if k = j then Vector.sub (v, i)
                  else Vector.sub (v, k))
              fun f4 (prec : int, v : ComplexBall.t vector) : ComplexBall.t =
                let
                  val r1 = Vector.sub (v, 0) val r2 = Vector.sub (v, 1)
                  val r3 = Vector.sub (v, 2) val r4 = Vector.sub (v, 3)
                  val t1 = ComplexBall.mul prec (r1, ComplexBall.add prec (ComplexBall.sqr prec r2, ComplexBall.mul prec (r4, r1)))
                  val t2 = ComplexBall.mul prec (r3, ComplexBall.add prec (ComplexBall.sqr prec r4, ComplexBall.mul prec (r2, r3)))
                in
                  ComplexBall.add prec (t1, t2)
                end
              fun factorSortedByDeg (p : IntPoly.t) : (IntPoly.t * int) list =
                let
                  val (_, facs) = PolyFactor.factorIntPoly p
                in
                  mergeSortBy (fn ((a, _), (b, _)) => Int.compare (IntPoly.degree a, IntPoly.degree b)) facs
                end
            in
              if deg = 4 then
                let
                  fun run4 prec =
                    let
                      val r = squarefreeRootsIntPoly (prec, x)
                      val z = [f4 (prec, r),
                               f4 (prec, transRoot (r, 0, 1)),
                               f4 (prec, transRoot (r, 0, 2)),
                               f4 (prec, transRoot (r, 0, 3)),
                               f4 (prec, transRoot (r, 1, 2)),
                               f4 (prec, transRoot (r, 2, 3))]
                    in
                      case rootsToIntPoly (prec, z) of
                        NONE => if prec > 4096 then nextPoly () else run4 (prec * 2)
                      | SOME p5 =>
                          if not (isSquareFreeIntPoly p5) then nextPoly ()
                          else
                            let val facs = factorSortedByDeg p5 in
                              case facs of
                                [_] =>
                                  if isSquareInt (IntPoly.disc x) then mkRes (12, 1, 4, "A4")
                                  else mkRes (24, ~1, 5, "S4")
                              | [_, _] => mkRes (8, ~1, 3, "D(4)")
                              | [(f1, _), _, _] =>
                                  if IntPoly.degree f1 = 2 then mkRes (4, 1, 2, "E(4) = 2[x]2")
                                  else mkRes (4, ~1, 1, "C(4) = 4")
                              | _ => nextPoly ()
                            end
                    end
                in
                  run4 initPrec
                end
              else if deg = 5 then
                let
                  val ind5 = Vector.fromList [1,4,2,3, 0,2,3,4, 0,4,1,3, 0,1,2,4, 0,3,1,2]
                  fun evalZ5 (prec : int, v : ComplexBall.t vector) : ComplexBall.t =
                    let
                      fun loop (i, k, acc) =
                        if i >= 5 then acc
                        else
                          let
                            val p1 = ComplexBall.mul prec (Vector.sub (v, Vector.sub (ind5, k)),
                                                           Vector.sub (v, Vector.sub (ind5, k + 1)))
                            val p2 = ComplexBall.mul prec (Vector.sub (v, Vector.sub (ind5, k + 2)),
                                                           Vector.sub (v, Vector.sub (ind5, k + 3)))
                            val term = ComplexBall.mul prec (ComplexBall.sqr prec (Vector.sub (v, i)),
                                                             ComplexBall.add prec (p1, p2))
                          in
                            loop (i + 1, k + 4, ComplexBall.add prec (acc, term))
                          end
                    in
                      loop (0, 0, ComplexBall.zero)
                    end
                  fun run5 prec =
                    let
                      val r = squarefreeRootsIntPoly (prec, x)
                      val permVecs = [r, transRoot (r, 0, 1), transRoot (r, 0, 2),
                                      transRoot (r, 0, 3), transRoot (r, 0, 4), transRoot (r, 1, 4)]
                      val z = List.map (fn v => evalZ5 (prec, v)) permVecs
                    in
                      case rootsToIntPoly (prec, z) of
                        NONE => if prec > 4096 then nextPoly () else run5 (prec * 2)
                      | SOME p5 =>
                          if not (isSquareFreeIntPoly p5) then nextPoly ()
                          else
                            let
                              val facs = factorSortedByDeg p5
                              val sqD = isSquareInt (IntPoly.disc x)
                            in
                              if List.length facs = 1 then
                                if sqD then mkRes (60, 1, 4, "A5") else mkRes (120, ~1, 5, "S5")
                              else if not sqD then mkRes (20, ~1, 3, "F(5) = 5:4")
                              else
                                (* Find integer root among z and check C5 vs D5 *)
                                let
                                  val intIdxOpt =
                                    let
                                      fun find (idx, [], _) = NONE
                                        | find (idx, zi :: zrest, pv :: pvRest) =
                                            if RealBall.containsZero (ComplexBall.im zi) then
                                              case RealBall.roundInt (ComplexBall.re zi) of
                                                SOME k =>
                                                  if IntPoly.eval (p5, k) = zeroI then SOME pv
                                                  else find (idx + 1, zrest, pvRest)
                                              | NONE => find (idx + 1, zrest, pvRest)
                                            else find (idx + 1, zrest, pvRest)
                                        | find _ = NONE
                                    in
                                      find (0, z, permVecs)
                                    end
                                in
                                  case intIdxOpt of
                                    NONE => if prec > 4096 then nextPoly () else run5 (prec * 2)
                                  | SOME p2 =>
                                      let
                                        fun sumCyc (i, acc) =
                                          if i >= 5 then acc
                                          else
                                            let
                                              val j = if i = 4 then 0 else i + 1
                                              val ri = Vector.sub (p2, i)
                                              val rj = Vector.sub (p2, j)
                                              val t = ComplexBall.mul prec (ComplexBall.mul prec (ri, rj),
                                                        ComplexBall.sub prec (rj, ri))
                                            in
                                              sumCyc (i + 1, ComplexBall.add prec (acc, t))
                                            end
                                        val sq = ComplexBall.sqr prec (sumCyc (0, ComplexBall.zero))
                                      in
                                        if RealBall.containsZero (ComplexBall.im sq) then
                                          case RealBall.roundInt (ComplexBall.re sq) of
                                            SOME p4 =>
                                              if p4 = zeroI then nextPoly ()
                                              else if isSquareInt p4 then mkRes (5, 1, 1, "C(5) = 5")
                                              else mkRes (10, 1, 2, "D(5) = 5:2")
                                          | NONE => if prec > 4096 then nextPoly () else run5 (prec * 2)
                                        else if prec > 4096 then nextPoly () else run5 (prec * 2)
                                      end
                                end
                            end
                    end
                in
                  run5 initPrec
                end
              else if deg = 6 then
                let
                  val ind6 = Vector.fromList [
                    2,4,3,5, 1,5,3,4, 1,2,4,5, 1,3,2,5, 1,4,2,3,
                    0,3,4,5, 0,4,2,5, 0,5,2,3, 0,2,3,4, 0,5,1,4,
                    0,1,3,5, 0,4,1,3, 0,2,1,5, 0,1,2,4, 0,3,1,2]
                  fun evalZ6 (prec : int, v : ComplexBall.t vector) : ComplexBall.t =
                    let
                      fun loopI (i, k, acc) =
                        if i >= 5 then acc
                        else
                          let
                            fun loopJ (j, kk, ac) =
                              if j >= 6 then (kk, ac)
                              else
                                let
                                  val p1 = ComplexBall.mul prec (Vector.sub (v, Vector.sub (ind6, kk)),
                                                                 Vector.sub (v, Vector.sub (ind6, kk + 1)))
                                  val p2 = ComplexBall.mul prec (Vector.sub (v, Vector.sub (ind6, kk + 2)),
                                                                 Vector.sub (v, Vector.sub (ind6, kk + 3)))
                                  val prodIJ = ComplexBall.mul prec (Vector.sub (v, i), Vector.sub (v, j))
                                  val term = ComplexBall.mul prec (ComplexBall.sqr prec prodIJ,
                                                                   ComplexBall.add prec (p1, p2))
                                in
                                  loopJ (j + 1, kk + 4, ComplexBall.add prec (ac, term))
                                end
                            val (k', acc') = loopJ (i + 1, k, acc)
                          in
                            loopI (i + 1, k', acc')
                          end
                    in
                      loopI (0, 0, ComplexBall.zero)
                    end
                  fun eval33 (prec : int, v : ComplexBall.t vector) : ComplexBall.t =
                    ComplexBall.add prec (
                      ComplexBall.mul prec (Vector.sub (v, 0), ComplexBall.mul prec (Vector.sub (v, 1), Vector.sub (v, 2))),
                      ComplexBall.mul prec (Vector.sub (v, 3), ComplexBall.mul prec (Vector.sub (v, 4), Vector.sub (v, 5))))
                  fun run6 prec =
                    let
                      val r = squarefreeRootsIntPoly (prec, x)
                      val z6 = List.tabulate (6, fn l =>
                        evalZ6 (prec, if l = 0 then r else transRoot (r, 0, l)))
                    in
                      case rootsToIntPoly (prec, z6) of
                        NONE => if prec > 8192 then nextPoly () else run6 (prec * 2)
                      | SOME p5 =>
                          if not (isSquareFreeIntPoly p5) then nextPoly ()
                          else
                            let
                              val facs = factorSortedByDeg p5
                              val sqD = isSquareInt (IntPoly.disc x)
                            in
                              case facs of
                                [_] =>
                                  let
                                    val z10 = eval33 (prec, r) ::
                                      List.concat (List.tabulate (3, fn i =>
                                        List.tabulate (3, fn j =>
                                          eval33 (prec, transRoot (r, i, j + 3)))))
                                  in
                                    case rootsToIntPoly (prec, z10) of
                                      NONE => if prec > 8192 then nextPoly () else run6 (prec * 2)
                                    | SOME p10 =>
                                        if not (isSquareFreeIntPoly p10) then nextPoly ()
                                        else
                                          let val f10 = factorSortedByDeg p10 in
                                            if List.length f10 = 1 then
                                              if sqD then mkRes (360, 1, 15, "A6") else mkRes (720, ~1, 16, "S6")
                                            else
                                              if sqD then mkRes (36, 1, 10, "F_36(6) = 1/2[S(3)^2]2")
                                              else mkRes (72, ~1, 13, "F_36(6):2 = [S(3)^2]2 = S(3) wr 2")
                                          end
                                  end
                              | [(f1, _), (f2, _)] =>
                                  (case IntPoly.degree f1 of
                                     1 => if sqD then mkRes (60, 1, 12, "L(6) = PSL(2,5) = A_5(6)")
                                          else mkRes (120, ~1, 14, "L(6):2 = PGL(2,5) = S_5(6)")
                                   | 2 => if sqD then mkRes (24, 1, 7, "S_4(6d) = [2^2]S(3)")
                                          else if isSquareInt (IntPoly.disc f2) then mkRes (24, ~1, 6, "2A_4(6) = [2^3]3 = 2 wr 3")
                                          else mkRes (48, ~1, 11, "2S_4(6) = [2^3]S(3) = 2 wr S(3)")
                                   | _ =>
                                       if isSquareInt (IntPoly.disc f1) orelse isSquareInt (IntPoly.disc f2) then
                                         mkRes (18, ~1, 5, "F_18(6) = [3^2]2 = 3 wr 2")
                                       else mkRes (36, ~1, 9, "F_18(6):2 = [1/2.S(3)^2]2"))
                              | [_, _, (f3, _)] =>
                                  if IntPoly.degree f3 = 3 then
                                    if isSquareInt (IntPoly.disc f3) then mkRes (6, ~1, 1, "C(6) = 6 = 3[x]2")
                                    else mkRes (12, ~1, 3, "D(6) = S(3)[x]2")
                                  else
                                    if sqD then mkRes (12, 1, 4, "A_4(6) = [2^2]3")
                                    else mkRes (24, ~1, 8, "S_4(6c) = 1/2[2^3]S(3)")
                              | [_, _, _, _] => mkRes (6, ~1, 2, "D_6(6) = [3]2")
                              | _ => nextPoly ()
                            end
                    end
                in
                  run6 initPrec
                end
              else (* deg = 7 *)
                let
                  fun run7 prec =
                    let
                      val r = squarefreeRootsIntPoly (prec, x)
                      val z35 =
                        let
                          fun loopI (i, acc) =
                            if i >= 5 then List.rev acc
                            else
                              let
                                fun loopJ (j, acc2) =
                                  if j >= 6 then acc2
                                  else
                                    let
                                      val t = ComplexBall.add prec (Vector.sub (r, i), Vector.sub (r, j))
                                      fun loopK (k, acc3) =
                                        if k >= 7 then acc3
                                        else loopK (k + 1, ComplexBall.add prec (t, Vector.sub (r, k)) :: acc3)
                                    in
                                      loopJ (j + 1, loopK (j + 1, acc2))
                                    end
                              in
                                loopI (i + 1, loopJ (i + 1, acc))
                              end
                        in
                          loopI (0, [])
                        end
                    in
                      case rootsToIntPoly (prec, z35) of
                        NONE => if prec > 8192 then nextPoly () else run7 (prec * 2)
                      | SOME p35 =>
                          if not (isSquareFreeIntPoly p35) then nextPoly ()
                          else
                            let
                              val facs = factorSortedByDeg p35
                              val sqD = isSquareInt (IntPoly.disc x)
                            in
                              case facs of
                                [_] => if sqD then mkRes (2520, 1, 6, "A7") else mkRes (5040, ~1, 7, "S7")
                              | [(f1, _), _] =>
                                  if IntPoly.degree f1 = 7 then mkRes (168, 1, 5, "L(7) = L(3,2)")
                                  else mkRes (42, ~1, 4, "F_42(7) = 7:6")
                              | [_, _, _] => mkRes (21, 1, 3, "F_21(7) = 7:3")
                              | [_, _, _, _] => mkRes (14, ~1, 2, "D(7) = 7:2")
                              | [_, _, _, _, _] => mkRes (7, 1, 1, "C(7) = 7")
                              | _ => nextPoly ()
                            end
                    end
                in
                  run7 initPrec
                end
            end
        in
          attempt (if IntPoly.lead polyIn = oneI then polyIn else IntPoly.toMonic polyIn,
                   Random.fromSeed 0w2026, 0)
        end
    end

  (* ---- Stauduhar degrees 8..11 using PARI galdata ---- *)

  fun decodeGalBin (b : Word8.word) : int =
    let val c = Char.chr (Word8.toInt b) in
      if c >= #"0" andalso c <= #"9" then Char.ord c - Char.ord #"0"
      else if c >= #"A" andalso c <= #"Z" then Char.ord c - Char.ord #"A" + 10
      else if c >= #"a" andalso c <= #"z" then Char.ord c - Char.ord #"a" + 36
      else MathError.raiseError (MathError.Domain, "Galois.polGalois", "invalid galdata byte")
    end

  fun parseDecBytes (bytes : Word8Vector.vector, start : int, len : int) : int =
    let
      val stop = start + len
      fun skipWs i =
        if i >= stop then i
        else if Char.chr (Word8.toInt (Word8Vector.sub (bytes, i))) = #" " then skipWs (i + 1)
        else i
      fun go (i, acc) =
        if i >= stop then acc
        else
          let val c = Char.chr (Word8.toInt (Word8Vector.sub (bytes, i))) in
            if Char.isDigit c then go (i + 1, acc * 10 + (Char.ord c - Char.ord #"0"))
            else acc
          end
    in
      go (skipWs start, 0)
    end

  fun readGalCoset (hook : gal_hook, n : int, n1 : int, n2 : int) : int vector vector =
    let
      val fname = "COS" ^ Int.toString n ^ "_" ^ Int.toString n1 ^ "_" ^ Int.toString n2
      val bytes =
        case #readBytes hook fname of
          SOME b => b
        | NONE =>
            MathError.raiseError (MathError.DataMissing, "Galois.polGalois",
              "missing galdata coset file '" ^ fname ^ "'")
      val m = decodeGalBin (Word8Vector.sub (bytes, 0))
      val card = parseDecBytes (bytes, 2, 6)
    in
      Vector.tabulate (card, fn i =>
        Vector.tabulate (m, fn j => decodeGalBin (Word8Vector.sub (bytes, 8 + i * m + j))))
    end

  fun readGalResolv (hook : gal_hook, n : int, n1 : int, n2 : int) : int vector vector =
    let
      val fname = "RES" ^ Int.toString n ^ "_" ^ Int.toString n1 ^ "_" ^ Int.toString n2
      val bytes =
        case #readBytes hook fname of
          SOME b => b
        | NONE =>
            MathError.raiseError (MathError.DataMissing, "Galois.polGalois",
              "missing galdata resolvent file '" ^ fname ^ "'")
      val nm = parseDecBytes (bytes, 0, 5)
      val nv = parseDecBytes (bytes, 5, 3)
    in
      Vector.tabulate (nm, fn i =>
        Vector.tabulate (nv, fn j => decodeGalBin (Word8Vector.sub (bytes, 8 + i * nv + j))))
    end

  fun readGalName (namesVec : string vector, k : int) : string =
    if k >= 1 andalso k <= Vector.length namesVec then
      let val s = Vector.sub (namesVec, k - 1) in
        if String.size s > 0 then s else "T" ^ Int.toString k
      end
    else "T" ^ Int.toString k

  fun partitionsDesc (n : int) : int list list =
    let
      fun go (rem, maxM) =
        if rem = 0 then [[]]
        else
          let
            val hi = Int.min (rem, maxM)
            fun loop i =
              if i > hi then []
              else List.map (fn tail => i :: tail) (go (rem - i, i)) @ loop (i + 1)
          in
            loop 1
          end
    in
      go (n, n)
    end

  fun galModP (n : int, even : bool, pol : IntPoly.t, discPol : IntInf.int,
               grLists : (int * int list) vector, totalCand : int) : int option =
    let
      val parts = Vector.fromList (partitionsDesc n)
      val nParts = Vector.length parts
      fun findPart (pat : int list) : int =
        let
          fun go i =
            if i >= nParts then 0
            else if Vector.sub (parts, i) = pat then i + 1
            else go (i + 1)
        in
          go 0
        end
      val nGr = Vector.length grLists
      val alive = Array.array (nGr, true)
      fun killFromPat (patIdx : int) : int =
        let
          fun loop (i, killed) =
            if i >= nGr then killed
            else if not (Array.sub (alive, i)) then loop (i + 1, killed)
            else
              let val (sgnFlag, allowed) = Vector.sub (grLists, i) in
                if ((even andalso sgnFlag < 0) orelse (not even andalso sgnFlag > 0))
                   andalso not (List.exists (fn x => x = patIdx) allowed)
                then (Array.update (alive, i, false); loop (i + 1, killed + 1))
                else loop (i + 1, killed)
              end
        in
          loop (0, 0)
        end
      fun loopPrimes (pInt : int, count : int, remain : int) : int option =
        if remain <= 1 then SOME (if even then nGr else nGr + 1)
        else if count >= 15 then NONE
        else
          let val p = IntInf.fromInt pInt in
            if not (Prime.isPrime p) orelse IntInf.rem (discPol, p) = zeroI then
              loopPrimes (pInt + 1, count, remain)
            else
              let
                val (_, facs) = PolyCtx.factorModPrime (p, pol)
                val degs = mergeSortBy (fn (a, b) => Int.compare (b, a))
                  (List.map (fn (f, _) => IntPoly.degree f) facs)
                val pIdx = findPart degs
              in
                if pIdx = 0 then SOME (if even then nGr else nGr + 1)
                else
                  let val k = killFromPat pIdx
                  in loopPrimes (pInt + 1, count + 1, remain - k) end
              end
          end
    in
      loopPrimes (2, 0, totalCand)
    end

  fun polGaloisBig (hookOpt : gal_hook option, polyIn : IntPoly.t) : group_id =
    let
      val n = IntPoly.degree polyIn
      val (hook, namesVec) =
        case hookOpt of
          NONE =>
            MathError.raiseError (MathError.DataMissing, "Galois.polGalois",
              "galdata package required for degree 8..11")
        | SOME h =>
            (case #readNames h n of
               SOME nv => (h, nv)
             | NONE =>
                 MathError.raiseError (MathError.DataMissing, "Galois.polGalois",
                   "galdata package required for degree 8..11"))
      val poly = if IntPoly.lead polyIn = oneI then polyIn else IntPoly.toMonic polyIn
      val discPol = IntPoly.disc poly
      val even = isSquareInt discPol

      (* Build transitive group order tables *)
      val tab8 = Vector.fromList [0,
        8,8,8,8,8,16,16,16,16,16, 16,24,24,24,32,32,32,32,32,32,
        32,32,48,48,56,64,64,64,64,64, 64,96,96,96,128,168,168,192,192,192,
        192,288,336,384,576,576,1152,1344,20160,40320]
      val tab9 = Vector.fromList [0,
        9,9,18,18,18,27,27,36,36,54, 54,54,54,72,72,72,81,108,144,162,
        162,162,216,324,324,432,504,648,648,648, 1296,1512,181440,362880]
      val tab10 = Vector.fromList [0,
        10,10,20,20,40,50,60,80,100,100, 120,120,120,160,160,160,200,200,200,200,
        200,240,320,320,320,360,400,400,640,720, 720,720,800,960,1440,
        1920,1920,1920,3840,7200,14400,14400,28800,1814400,3628800]
      val tab11 = Vector.fromList [0, 11,22,55,110,660,7920,19958400,39916800]

      (* Easy prime-modulo filter matching PARI galoismodulo8 / galoismodulo11 *)
      val modRes : int option =
        case n of
          8 =>
            let
              (* Negative length = EVEN group, positive length = ODD group, matching PARI GR[1..48] *)
              val gr8 = Vector.fromList [
                (1, [1,5,15,22]), (~1, [1,5,15]), (~1, [1,5]), (~1, [1,5,15]), (~1, [1,5,15]),
                (1, [1,4,5,15,22]), (1, [1,3,5,15,22]), (1, [1,4,5,15,22]), (~1, [1,3,5,15]), (~1, [1,3,5,15]),
                (~1, [1,3,5,15]), (~1, [1,5,9,15,20]), (~1, [1,5,9,20]), (~1, [1,5,9,15]), (1, [1,3,4,5,15,22]),
                (1, [1,3,5,15,22]), (1, [1,3,5,11,13,15,22]), (~1, [1,3,5,15]), (~1, [1,3,5,12,15]), (~1, [1,3,5,15]),
                (1, [1,3,5,13,15]), (~1, [1,3,5,15]), (1, [1,4,5,9,15,20,22]), (~1, [1,3,5,9,15,20]), (~1, [1,5,21]),
                (1, [1,3,4,5,11,13,15,22]), (1, [1,2,3,4,5,13,15,22]), (1, [1,3,5,12,13,15,22]), (~1, [1,3,5,12,15]), (1, [1,3,4,5,11,13,15]),
                (1, [1,2,3,4,5,13,15]), (~1, [1,3,5,9,15,20]), (~1, [1,3,5,9,15,20]), (~1, [1,3,5,9,15]), (1, [1,2,3,4,5,11,12,13,15,22]),
                (~1, [1,5,9,20,21]), (~1, [1,5,9,15,21]), (1, [1,2,3,4,5,9,10,13,15,19,20]), (~1, [1,3,5,9,12,15,20]), (1, [1,3,4,5,9,11,13,15,20,22]),
                (~1, [1,3,5,9,12,15,20]), (~1, [1,3,5,6,8,9,15,20]), (1, [1,4,5,9,15,19,21,22]), (1, [1,2,3,4,5,9,10,11,12,13,15,19,20,22]), (~1, [1,3,5,6,8,9,12,15,20]),
                (1, [1,3,5,6,8,9,12,13,15,22]), (1, [1,2,3,4,5,6,7,8,9,11,12,13,14,15,20,22]), (~1, [1,3,5,9,12,15,20,21])]
              val rem = if even then 28 else 22
            in
              case galModP (8, even, poly, discPol, gr8, rem) of
                SOME _ => SOME (if even then 49 else 50)
              | NONE => NONE
            end
        | 9 => NONE
        | 10 => NONE
        | 11 =>
            let
              val allowed =
                if even then
                  [[11], [8,2,1], [6,3,2], [5,5,1], [4,4,1,1,1], [3,3,3,1,1], [2,2,2,2,1,1,1], [1,1,1,1,1,1,1,1,1,1,1]]
                else
                  [[11], [10,1], [5,5,1], [2,2,2,2,2,1], [1,1,1,1,1,1,1,1,1,1,1]]
              fun typIdx pat =
                let
                  fun go ([], _) = 0
                    | go (x :: xs, i) = if x = pat then i else go (xs, i + 1)
                in
                  go (allowed, 1)
                end
              val maxCount11 = if even then 25 else 150
              fun loop11 (pInt : int, count : int) : int option =
                if count >= maxCount11 then NONE
                else
                  let val p = IntInf.fromInt pInt in
                    if not (Prime.isPrime p) orelse IntInf.rem (discPol, p) = zeroI then
                      loop11 (pInt + 1, count)
                    else
                      let
                        val (_, facs) = PolyCtx.factorModPrime (p, poly)
                        val degs = mergeSortBy (fn (a, b) => Int.compare (b, a))
                          (List.map (fn (f, _) => IntPoly.degree f) facs)
                      in
                        if typIdx degs = 0 then SOME (if even then 7 else 8)
                        else loop11 (pInt + 1, count + 1)
                      end
                  end
            in
              loop11 (2, 0)
            end
        | _ => NONE

      (* Build root state for complex-root Stauduhar descent *)
      val rBound = PolyFactor.rootsBound 64 (RatPoly.fromIntPoly poly)
      val rBits =
        case RealBall.ceil (RealBall.add 64 (rBound, RealBall.one)) of
          SOME v => Int.max (1, IntInf.log2 (IntInf.max (twoI, v)))
        | NONE => 32
      val initPrec = Int.min (2048, Int.max (128, rBits * 16 + 96))
      val rngRef = ref (Random.fromSeed 0w31415)
      val baseRootsRef = ref (squarefreeRootsIntPoly (initPrec, poly))
      val tschirnListRef : IntPoly.t list ref = ref [IntPoly.x]
      val rootsLayersRef : ComplexBall.t vector list ref = ref [!baseRootsRef]
      val precRef = ref initPrec

      fun evalIntPolyC (prec : int, p : IntPoly.t, z : ComplexBall.t) : ComplexBall.t =
        let
          val d = IntPoly.degree p
          fun go (i, acc) =
            if i < 0 then acc
            else
              let val ci = ComplexBall.fromIntInf (IntPoly.coeff (p, i)) in
                go (i - 1, ComplexBall.add prec (ComplexBall.mul prec (acc, z), ci))
              end
        in
          if d < 0 then ComplexBall.zero else go (d, ComplexBall.zero)
        end

      fun ensurePrec (newP : int) : unit =
        if newP <= !precRef then ()
        else
          let
            val rNew = squarefreeRootsIntPoly (newP, poly)
            (* Match ordering of !baseRootsRef *)
            val oldR = !baseRootsRef
            val used = Array.array (n, false)
            val matched = Array.array (n, ComplexBall.zero)
            fun matchI i =
              if i >= n then ()
              else
                let
                  val oi = Vector.sub (oldR, i)
                  fun findOverlap j =
                    if j >= n then NONE
                    else if not (Array.sub (used, j)) andalso
                            ComplexBall.overlaps (oi, Vector.sub (rNew, j)) then SOME j
                    else findOverlap (j + 1)
                  fun findClosest (j, bestJ, bestDistOpt : BigFloat.t option) =
                    if j >= n then bestJ
                    else if Array.sub (used, j) then findClosest (j + 1, bestJ, bestDistOpt)
                    else
                      let
                        val dist = RealBall.mid (ComplexBall.abs newP (ComplexBall.sub newP (oi, Vector.sub (rNew, j))))
                      in
                        case bestDistOpt of
                          NONE => findClosest (j + 1, j, SOME dist)
                        | SOME bd =>
                            if BigFloat.compare (dist, bd) = LESS then findClosest (j + 1, j, SOME dist)
                            else findClosest (j + 1, bestJ, bestDistOpt)
                      end
                  val bj =
                    case findOverlap 0 of
                      SOME j => j
                    | NONE => findClosest (0, ~1, NONE)
                in
                  Array.update (used, bj, true);
                  Array.update (matched, i, Vector.sub (rNew, bj));
                  matchI (i + 1)
                end
            val () = matchI 0
            val sortedR = Array.vector matched
            val () = baseRootsRef := sortedR
            val () = rootsLayersRef := List.map (fn h => Vector.map (fn z => evalIntPolyC (newP, h, z)) sortedR) (!tschirnListRef)
            val () = precRef := newP
          in
            ()
          end

      fun addTschirnhaus () : unit =
        let
          val degT = List.length (!tschirnListRef)
          fun pickPoly r =
            let
              fun mkCs (i, rg, acc) =
                if i > degT then (List.rev acc, rg)
                else
                  let val (v, rg') = Random.int (~4, 4) rg in
                    mkCs (i + 1, rg', IntInf.fromInt (if v = 0 then 1 else v) :: acc)
                  end
              val (cs, r') = mkCs (0, r, [])
              val h = IntPoly.fromCoeffs (Vector.fromList cs)
            in
              if IntPoly.degree h >= 1 andalso isSquareFreeIntPoly h then (h, r')
              else pickPoly r'
            end
          val (h, rng') = pickPoly (!rngRef)
          val () = rngRef := rng'
          val () = tschirnListRef := !tschirnListRef @ [h]
          val p = !precRef
          val r0 = !baseRootsRef
          val newLayer = Vector.map (fn z => evalIntPolyC (p, h, z)) r0
          val () = rootsLayersRef := !rootsLayersRef @ [newLayer]
        in
          ()
        end

      fun applyPermVec (v : int vector, p : int vector) : int vector =
        Vector.tabulate (Vector.length v, fn i => Vector.sub (v, Vector.sub (p, i) - 1))

      fun evalResolvent (rLayer : ComplexBall.t vector, perm : int vector, resMons : int vector vector) : ComplexBall.t =
        let
          val p = !precRef
          val rPerm = Vector.tabulate (n, fn i => Vector.sub (rLayer, Vector.sub (perm, i) - 1))
          val nm = Vector.length resMons
          val nv = if nm = 0 then 0 else Vector.length (Vector.sub (resMons, 0))
          fun evalMon m =
            let
              fun prod (j, acc) =
                if j >= nv then acc
                else
                  let val idx = Vector.sub (m, j) in
                    if idx <= 0 then prod (j + 1, acc)
                    else prod (j + 1, ComplexBall.mul p (acc, Vector.sub (rPerm, idx - 1)))
                  end
            in
              prod (0, ComplexBall.one)
            end
          fun sumM (i, acc) =
            if i >= nm then acc
            else sumM (i + 1, ComplexBall.add p (acc, evalMon (Vector.sub (resMons, i))))
        in
          sumM (0, ComplexBall.zero)
        end

      (* Special inline invariants `gpoly` when no RES* file exists *)
      fun evalGPoly (rLayer : ComplexBall.t vector, perm : int vector, n1 : int, n2 : int) : ComplexBall.t =
        let
          val p = !precRef
          val r = Vector.tabulate (n, fn i => Vector.sub (rLayer, Vector.sub (perm, i) - 1))
          fun rr idx = Vector.sub (r, idx - 1)
          fun add (a, b) = ComplexBall.add p (a, b)
          fun sub (a, b) = ComplexBall.sub p (a, b)
          fun mul (a, b) = ComplexBall.mul p (a, b)
          fun sqr a = ComplexBall.sqr p a
          fun diffProd (lo, hi) =
            let
              fun outer (i, acc) =
                if i >= hi then acc
                else
                  let
                    fun inner (j, a2) =
                      if j > hi then a2
                      else inner (j + 1, mul (a2, sub (rr i, rr j)))
                  in
                    outer (i + 1, inner (i + 1, acc))
                  end
            in
              outer (lo, ComplexBall.one)
            end
          fun zaux1 off =
            let
              val r1 = rr (1 + off) val r2 = rr (2 + off) val r3 = rr (3 + off)
              val r4 = rr (4 + off) val r5 = rr (5 + off)
              val t1 = mul (mul (sub (r1, add (r2, r5)), sub (r2, r5)), r1)
              val t2 = mul (mul (sub (r3, add (r2, r4)), sub (r4, r2)), r3)
              val t3 = mul (mul (r5, sub (r4, r5)), r4)
              val z1 = add (add (t1, t2), t3)
              val s1 = mul (mul (sub (r1, add (r3, r4)), sub (r3, r4)), r1)
              val s2 = mul (mul (sub (r5, add (r3, r2)), sub (r2, r3)), r5)
              val s3 = mul (mul (r4, sub (r2, r4)), r2)
              val z2 = add (add (s1, s2), s3)
            in
              (z1, z2)
            end
        in
          if n = 8 then
            if n1 = 47 andalso n2 = 46 then
              let
                val p1 = mul (diffProd (1, 4), diffProd (5, 8))
                val p2 = sub (add (add (rr 1, rr 2), add (rr 3, rr 4)),
                              add (add (rr 5, rr 6), add (rr 7, rr 8)))
              in
                mul (p1, p2)
              end
            else
              let
                val zs = Vector.tabulate (4, fn i => add (rr (2 * i + 1), rr (2 * i + 2)))
                val p1 = mul (mul (sub (rr 1, rr 2), sub (rr 3, rr 4)),
                              mul (sub (rr 5, rr 6), sub (rr 7, rr 8)))
                fun dZs (i, j) = sub (Vector.sub (zs, i), Vector.sub (zs, j))
                val p2 = mul (mul (dZs (0, 1), dZs (0, 2)),
                              mul (mul (dZs (0, 3), dZs (1, 2)),
                                   mul (dZs (1, 3), dZs (2, 3))))
              in
                mul (p1, p2)
              end
          else if n = 9 then
            if n1 = 31 andalso n2 = 29 then
              mul (mul (diffProd (1, 3), diffProd (4, 6)), diffProd (7, 9))
            else
              let
                val s1 = add (rr 1, add (rr 2, rr 3))
                val s2 = add (rr 4, add (rr 5, rr 6))
                val s3 = add (rr 7, add (rr 8, rr 9))
              in
                mul (mul (s1, s2), s3)
              end
          else (* n = 10 *)
            let
              fun z5 (off : int) =
                let
                  val p2 = sub (add (rr (2 + off), rr (5 + off)), add (rr (3 + off), rr (4 + off)))
                  val p1 = mul (p2, rr (1 + off))
                  val p1b = add (p1, mul (sub (rr (3 + off), add (rr (4 + off), rr (5 + off))), rr (2 + off)))
                  val p1c = add (p1b, mul (sub (rr (4 + off), rr (5 + off)), rr (3 + off)))
                in
                  add (p1c, mul (rr (4 + off), rr (5 + off)))
                end
            in
              if (n1 = 45 andalso n2 = 43) orelse (n1 = 44 andalso n2 = 42) then
                let
                  val s1 = add (rr 1, add (add (rr 2, rr 3), add (rr 4, rr 5)))
                  val s2 = add (rr 6, add (add (rr 7, rr 8), add (rr 9, rr 10)))
                in
                  mul (s1, s2)
                end
              else if (n1 = 45 andalso n2 = 39) orelse (n1 = 44 andalso n2 = 37) then
                mul (add (rr 1, rr 2),
                     mul (add (rr 3, rr 4),
                          mul (add (rr 5, rr 6),
                               mul (add (rr 7, rr 8), add (rr 9, rr 10)))))
              else if (n1 = 43 andalso n2 = 41) orelse (n1 = 33 andalso n2 = 27) then
                mul (diffProd (1, 5), diffProd (6, 10))
              else if (n1 = 43 andalso n2 = 33) orelse (n1 = 42 andalso n2 = 28)
                   orelse (n1 = 41 andalso n2 = 27) orelse (n1 = 40 andalso n2 = 21) then
                add (sqr (z5 0), sqr (z5 5))
              else if n1 = 41 andalso n2 = 40 then
                add (diffProd (1, 5), diffProd (6, 10))
              else if (n1 = 41 andalso n2 = 22) orelse (n1 = 40 andalso n2 = 11)
                   orelse (n1 = 17 andalso n2 = 5) orelse (n1 = 10 andalso n2 = 4)
                   orelse (n1 = 9 andalso n2 = 3) orelse (n1 = 6 andalso n2 = 1) then
                mul (add (rr 1, rr 6),
                     mul (add (rr 2, rr 7),
                          mul (add (rr 3, rr 8),
                               mul (add (rr 4, rr 9), add (rr 5, rr 10)))))
              else if (n1 = 39 andalso n2 = 38) orelse (n1 = 29 andalso n2 = 25) then
                let
                  val zs = Vector.tabulate (5, fn i => add (rr (2 * i + 1), rr (2 * i + 2)))
                  val p1 = mul (sub (rr 1, rr 2), mul (sub (rr 3, rr 4),
                             mul (sub (rr 5, rr 6), mul (sub (rr 7, rr 8), sub (rr 9, rr 10)))))
                  fun dZ (i, j) = sub (Vector.sub (zs, i), Vector.sub (zs, j))
                  fun prodDZ (i, acc) =
                    if i >= 4 then acc
                    else
                      let
                        fun inn (j, a2) = if j >= 5 then a2 else inn (j + 1, mul (a2, dZ (i, j)))
                      in
                        prodDZ (i + 1, inn (i + 1, acc))
                      end
                in
                  mul (p1, prodDZ (0, ComplexBall.one))
                end
              else if (n1 = 39 andalso n2 = 36) orelse (n1 = 37 andalso n2 = 34)
                   orelse (n1 = 29 andalso n2 = 23) orelse (n1 = 24 andalso n2 = 15) then
                let
                  val zs = Vector.tabulate (5, fn i => add (rr (2 * i + 1), rr (2 * i + 2)))
                  fun dZ (i, j) = sub (Vector.sub (zs, i), Vector.sub (zs, j))
                in
                  mul (mul (dZ (3, 4), mul (dZ (2, 3), dZ (2, 4))),
                       mul (mul (dZ (0, 1), mul (dZ (0, 2), mul (dZ (0, 3), dZ (0, 4)))),
                            mul (dZ (1, 2), mul (dZ (1, 3), dZ (1, 4)))))
                end
              else if (n1 = 39 andalso n2 = 29) orelse (n1 = 38 andalso n2 = 25)
                   orelse (n1 = 37 andalso n2 = 24) orelse (n1 = 36 andalso n2 = 23)
                   orelse (n1 = 34 andalso n2 = 15) then
                let
                  val zs = Vector.tabulate (5, fn i => add (rr (2 * i + 1), rr (2 * i + 2)))
                  fun zr k = Vector.sub (zs, k - 1)
                  val p1 = mul (sub (add (zr 2, zr 5), add (zr 3, zr 4)), zr 1)
                  val p1b = add (p1, mul (sub (zr 3, add (zr 4, zr 5)), zr 2))
                  val p1c = add (p1b, mul (sub (zr 4, zr 5), zr 3))
                in
                  sqr (add (p1c, mul (zr 4, zr 5)))
                end
              else if (n1 = 39 andalso n2 = 22) orelse (n1 = 38 andalso n2 = 12)
                   orelse (n1 = 36 andalso n2 = 11) orelse (n1 = 29 andalso n2 = 5)
                   orelse (n1 = 25 andalso n2 = 4) orelse (n1 = 23 andalso n2 = 3)
                   orelse (n1 = 16 andalso n2 = 2) orelse (n1 = 14 andalso n2 = 1) then
                let
                  val s1 = add (rr 1, add (add (rr 3, rr 5), add (rr 7, rr 9)))
                  val s2 = add (rr 2, add (add (rr 4, rr 6), add (rr 8, rr 10)))
                in
                  mul (s1, s2)
                end
              else if n1 = 28 andalso n2 = 18 then
                let val (z1, z2) = zaux1 0 val (z3, z4) = zaux1 5
                in add (mul (z1, sub (z3, z4)), mul (z2, add (z3, z4))) end
              else if n1 = 27 andalso n2 = 20 then
                let
                  val (z1, z2) = zaux1 0 val (z3, z4) = zaux1 5
                  val p1 = sub (mul (z1, z3), mul (z2, z4))
                  val p2 = sub (add (add (rr 1, rr 2), add (rr 3, add (rr 4, rr 5))),
                                add (add (rr 6, rr 7), add (rr 8, add (rr 9, rr 10))))
                in
                  mul (p1, p2)
                end
              else if n1 = 27 andalso n2 = 19 then
                let val (z1, z2) = zaux1 0 val (z3, z4) = zaux1 5
                in sub (mul (z1, z3), mul (z2, z4)) end
              else if (n1 = 27 andalso n2 = 17) orelse (n1 = 21 andalso n2 = 9) then
                let val (z1, z2) = zaux1 0 val (z3, z4) = zaux1 5
                in add (mul (z1, z3), mul (z2, z4)) end
              else if n1 = 23 andalso n2 = 16 then
                let
                  val zs = Vector.tabulate (5, fn i => add (rr (2 * i + 1), rr (2 * i + 2)))
                  fun zr k = Vector.sub (zs, k - 1)
                  val q1 = mul (mul (sub (zr 1, add (zr 2, zr 5)), sub (zr 2, zr 5)), zr 1)
                  val q2 = mul (mul (sub (zr 3, add (zr 2, zr 4)), sub (zr 4, zr 2)), zr 3)
                  val q3 = mul (mul (zr 5, sub (zr 4, zr 5)), zr 4)
                  val p2 = add (add (q1, q2), q3)
                  val p1 = mul (sub (rr 1, rr 2), mul (sub (rr 3, rr 4),
                             mul (sub (rr 5, rr 6), mul (sub (rr 7, rr 8), sub (rr 9, rr 10)))))
                in
                  mul (p1, p2)
                end
              else if n1 = 22 andalso n2 = 12 then
                let
                  val zs = Vector.tabulate (5, fn i => add (rr (i + 1), rr (i + 6)))
                  val p1 = mul (sub (rr 1, rr 6), mul (sub (rr 2, rr 7),
                             mul (sub (rr 3, rr 8), mul (sub (rr 4, rr 9), sub (rr 5, rr 10)))))
                  fun dZ (i, j) = sub (Vector.sub (zs, i), Vector.sub (zs, j))
                  fun prodDZ (i, acc) =
                    if i >= 4 then acc
                    else
                      let fun inn (j, a2) = if j >= 5 then a2 else inn (j + 1, mul (a2, dZ (i, j)))
                      in prodDZ (i + 1, inn (i + 1, acc)) end
                in
                  mul (p1, prodDZ (0, ComplexBall.one))
                end
              else if (n1 = 22 andalso n2 = 11) orelse (n1 = 5 andalso n2 = 3) then
                let
                  val zs = Vector.tabulate (5, fn i => add (rr (i + 1), rr (i + 6)))
                  fun dZ (i, j) = sub (Vector.sub (zs, i), Vector.sub (zs, j))
                in
                  mul (mul (dZ (3, 4), mul (dZ (2, 3), dZ (2, 4))),
                       mul (mul (dZ (0, 1), mul (dZ (0, 2), mul (dZ (0, 3), dZ (0, 4)))),
                            mul (dZ (1, 2), mul (dZ (1, 3), dZ (1, 4)))))
                end
              else if (n1 = 22 andalso n2 = 5) orelse (n1 = 12 andalso n2 = 4)
                   orelse (n1 = 11 andalso n2 = 3) then
                let
                  val zs = Vector.tabulate (5, fn i => add (rr (i + 1), rr (i + 6)))
                  fun zr k = Vector.sub (zs, k - 1)
                  val p1 = mul (sub (add (zr 2, zr 5), add (zr 3, zr 4)), zr 1)
                  val p1b = add (p1, mul (sub (zr 3, add (zr 4, zr 5)), zr 2))
                  val p1c = add (p1b, mul (sub (zr 4, zr 5), zr 3))
                in
                  sqr (add (p1c, mul (zr 4, zr 5)))
                end
              else
                let val (z1, z2) = zaux1 0 val (z3, z4) = zaux1 5
                in sub (mul (z1, z4), mul (z2, z3)) end
            end
        end

      fun hasResFile (n1 : int, n2 : int) : bool =
        if n = 8 then not ((n1 = 47 andalso n2 = 46) orelse (n1 = 44 andalso n2 = 40))
        else if n = 9 then not ((n1 = 31 andalso n2 = 29) orelse (n1 = 34 andalso n2 = 31) orelse (n1 = 33 andalso n2 = 30))
        else if n = 10 then
          not ((n1 = 45 andalso (n2 = 43 orelse n2 = 39))
            orelse (n1 = 44 andalso (n2 = 42 orelse n2 = 37))
            orelse (n1 = 43 andalso (n2 = 41 orelse n2 = 33))
            orelse (n1 = 42 andalso n2 = 28)
            orelse (n1 = 41 andalso (n2 = 40 orelse n2 = 27 orelse n2 = 22))
            orelse (n1 = 40 andalso (n2 = 21 orelse n2 = 11))
            orelse (n1 = 39 andalso (n2 = 38 orelse n2 = 36 orelse n2 = 29 orelse n2 = 22))
            orelse (n1 = 38 andalso (n2 = 25 orelse n2 = 12))
            orelse (n1 = 37 andalso (n2 = 34 orelse n2 = 24))
            orelse (n1 = 36 andalso (n2 = 23 orelse n2 = 11))
            orelse (n1 = 34 andalso n2 = 15)
            orelse (n1 = 33 andalso n2 = 27)
            orelse (n1 = 29 andalso (n2 = 25 orelse n2 = 23 orelse n2 = 5))
            orelse (n1 = 28 andalso n2 = 18)
            orelse (n1 = 27 andalso (n2 = 20 orelse n2 = 19 orelse n2 = 17))
            orelse (n1 = 25 andalso n2 = 4)
            orelse (n1 = 24 andalso n2 = 15)
            orelse (n1 = 23 andalso (n2 = 16 orelse n2 = 3))
            orelse (n1 = 22 andalso (n2 = 12 orelse n2 = 11 orelse n2 = 5))
            orelse (n1 = 21 andalso (n2 = 10 orelse n2 = 9))
            orelse (n1 = 17 andalso n2 = 5)
            orelse (n1 = 16 andalso n2 = 2)
            orelse (n1 = 14 andalso n2 = 1)
            orelse (n1 = 12 andalso n2 = 4)
            orelse (n1 = 11 andalso n2 = 3)
            orelse (n1 = 10 andalso n2 = 4)
            orelse (n1 = 9 andalso n2 = 3)
            orelse (n1 = 6 andalso n2 = 1)
            orelse (n1 = 5 andalso n2 = 3))
        else true

      fun dataTauS0 (n1 : int, n2 : int) : int vector * int vector vector =
        let
          val id = Vector.tabulate (n, fn i => i + 1)
          fun mk v = Vector.fromList v
        in
          case n of
            8 =>
              (case n1 of
                 7 => if n2 = 1 then (id, Vector.fromList [id, mk [1,2,3,4,6,5,8,7]]) else (id, Vector.fromList [id])
               | 9 => if n2 = 4 then (id, Vector.fromList [id, mk [1,2,4,3,5,6,8,7]]) else (id, Vector.fromList [id])
               | 10 => if n2 = 2 then (id, Vector.fromList [id, mk [1,2,3,4,6,5,8,7]]) else (id, Vector.fromList [id])
               | 11 =>
                   if n2 = 2 then (mk [1,3,5,8,2,4,6,7], Vector.fromList [id, mk [1,2,5,6,3,4,8,7]])
                   else if n2 = 4 then (mk [1,3,7,5,2,4,8,6], Vector.fromList [id])
                   else (id, Vector.fromList [id])
               | 14 => if n2 = 4 then (mk [1,2,4,3,5,6,8,7], Vector.fromList [id]) else (id, Vector.fromList [id])
               | 15 => if n2 = 6 orelse n2 = 8 then (id, Vector.fromList [id, mk [1,2,3,4,6,5,8,7]]) else (id, Vector.fromList [id])
               | 16 => if n2 = 7 then (id, Vector.fromList [id, mk [1,2,3,4,5,6,8,7]]) else (id, Vector.fromList [id])
               | 18 =>
                   if n2 = 9 then (id, Vector.fromList [id, mk [1,5,3,7,2,6,4,8], mk [1,2,3,4,6,5,8,7]])
                   else if n2 = 10 then (id, Vector.fromList [id, mk [1,6,3,8,2,5,4,7], mk [1,5,3,7,2,6,4,8]])
                   else (id, Vector.fromList [id])
               | 19 => if n2 = 9 then (mk [1,5,3,8,2,6,4,7], Vector.fromList [id]) else (id, Vector.fromList [id])
               | 20 => if n2 = 10 then (id, Vector.fromList [id, mk [1,2,3,4,5,6,8,7]]) else (id, Vector.fromList [id])
               | 22 =>
                   if n2 = 9 then
                     (mk [1,3,5,7,2,4,6,8], Vector.fromList [id,
                       mk [1,2,7,8,3,4,6,5], mk [1,2,7,8,3,4,5,6],
                       mk [1,2,5,6,3,4,8,7], mk [1,2,5,6,3,4,7,8],
                       mk [1,2,3,4,5,6,8,7]])
                   else if n2 = 11 then
                     (id, Vector.fromList [id,
                       mk [1,2,5,6,7,8,4,3], mk [1,2,5,6,7,8,3,4],
                       mk [1,2,3,4,7,8,6,5], mk [1,2,3,4,7,8,5,6],
                       mk [1,2,3,4,5,6,8,7]])
                   else (id, Vector.fromList [id])
               | 23 => if n2 = 8 then (mk [1,2,3,4,6,5,8,7], Vector.fromList [id]) else (id, Vector.fromList [id])
               | 26 => if n2 = 15 orelse n2 = 17 then (id, Vector.fromList [id, mk [1,2,3,4,5,6,8,7]]) else (id, Vector.fromList [id])
               | 28 => if n2 = 21 then (mk [1,2,3,4,7,8,5,6], Vector.fromList [id]) else (id, Vector.fromList [id])
               | 29 => if n2 = 18 orelse n2 = 19 then (id, Vector.fromList [id, mk [1,2,3,4,5,6,8,7]]) else (id, Vector.fromList [id])
               | 30 => if n2 = 21 then (mk [1,2,3,4,7,8,5,6], Vector.fromList [id]) else (id, Vector.fromList [id])
               | 31 => if n2 = 21 then (id, Vector.fromList [id, mk [1,2,3,4,7,8,5,6], mk [1,2,5,6,7,8,3,4]]) else (id, Vector.fromList [id])
               | 32 => if n2 = 12 orelse n2 = 13 then (id, Vector.fromList [id, mk [1,2,3,4,5,6,8,7]]) else (id, Vector.fromList [id])
               | 33 =>
                   if n2 = 13 then (mk [1,5,2,6,3,7,4,8], Vector.fromList [id])
                   else if n2 = 18 then (mk [1,2,5,6,3,4,7,8], Vector.fromList [id])
                   else (id, Vector.fromList [id])
               | 34 =>
                   if n2 = 14 then
                     (mk [1,5,2,6,3,7,4,8], Vector.fromList [id, mk [1,2,3,4,5,8,6,7], mk [1,2,3,4,5,7,8,6]])
                   else if n2 = 18 then (mk [1,2,5,6,3,4,8,7], Vector.fromList [id])
                   else (id, Vector.fromList [id])
               | 39 => if n2 = 24 then (id, Vector.fromList [id, mk [1,2,3,4,5,6,8,7]]) else (id, Vector.fromList [id])
               | 40 => if n2 = 23 then (id, Vector.fromList [id, mk [1,2,3,4,5,6,8,7]]) else (id, Vector.fromList [id])
               | 41 =>
                   if n2 = 24 then (mk [1,5,2,6,3,7,4,8], Vector.fromList [id])
                   else if n2 = 29 then (mk [1,2,5,6,3,4,7,8], Vector.fromList [id])
                   else (id, Vector.fromList [id])
               | 42 => if n2 = 34 then (mk [1,2,3,4,5,6,8,7], Vector.fromList [id]) else (id, Vector.fromList [id])
               | 45 => if n2 = 41 orelse n2 = 42 then (id, Vector.fromList [id, mk [1,2,3,4,5,6,8,7]]) else (id, Vector.fromList [id])
               | 46 => if n2 = 28 then (mk [1,2,5,6,3,4,7,8], Vector.fromList [id]) else (id, Vector.fromList [id])
               | 47 => if n2 = 35 then (mk [1,2,5,6,3,4,7,8], Vector.fromList [id]) else (id, Vector.fromList [id])
               | 49 => if n2 = 48 then (id, Vector.fromList [id, mk [1,2,3,4,5,6,8,7]]) else (id, Vector.fromList [id])
               | _ => (id, Vector.fromList [id]))
          | 9 =>
              (case n1 of
                 6 => if n2 = 1 then (id, Vector.fromList [id, mk [1,2,3,4,5,6,8,9,7], mk [1,2,3,4,5,6,9,7,8]]) else (id, Vector.fromList [id])
               | 7 => if n2 = 2 then (id, Vector.fromList [id, mk [1,2,3,4,5,6,8,9,7], mk [1,2,3,4,5,6,9,7,8]]) else (id, Vector.fromList [id])
               | 8 => if n2 = 4 then (id, Vector.fromList [id, mk [1,4,7,2,5,8,3,6,9]]) else (id, Vector.fromList [id])
               | 12 => if n2 = 4 then (id, Vector.fromList [id, mk [1,2,3,4,5,6,8,9,7], mk [1,2,3,4,5,6,9,7,8]]) else (id, Vector.fromList [id])
               | 13 => if n2 = 4 then (mk [1,4,7,2,5,8,3,6,9], Vector.fromList [id]) else (id, Vector.fromList [id])
               | 14 => if n2 = 9 then (id, Vector.fromList [id, mk [1,2,3,5,6,4,9,7,8], mk [1,2,3,6,4,5,8,9,7]]) else (id, Vector.fromList [id])
               | 17 => if n2 = 6 then (id, Vector.fromList [id, mk [1,2,3,7,8,9,4,5,6]]) else (id, Vector.fromList [id])
               | 21 => if n2 = 10 then (id, Vector.fromList [id, mk [1,2,3,7,8,9,4,5,6]]) else (id, Vector.fromList [id])
               | 33 => if n2 = 32 then (id, Vector.fromList [id, mk [1,2,3,4,5,6,7,9,8]]) else (id, Vector.fromList [id])
               | _ => (id, Vector.fromList [id]))
          | 10 =>
              (case n1 of
                 6 => if n2 = 2 then (mk [1,2,3,4,5,6,10,9,8,7], Vector.fromList [id]) else (id, Vector.fromList [id])
               | 9 => if n2 = 3 orelse n2 = 6 then (id, Vector.fromList [id, mk [1,2,3,4,5,6,10,9,8,7]]) else (id, Vector.fromList [id])
               | 10 => (id, Vector.fromList [id, mk [1,2,3,4,5,6,10,9,8,7]])
               | 14 => (mk [1,3,5,7,9,2,4,6,8,10], Vector.fromList [id])
               | 16 => (mk [1,3,5,7,9,2,4,6,8,10], Vector.fromList [id])
               | 17 => if n2 = 5 then (id, Vector.fromList [id, mk [1,2,3,4,5,6,10,9,8,7]]) else (id, Vector.fromList [id])
               | 19 => (id, Vector.fromList [id, mk [1,2,3,4,5,6,8,10,7,9]])
               | 20 => (id, Vector.fromList [id, mk [1,2,3,4,5,6,8,10,7,9]])
               | 21 => if n2 = 10 then (mk [1,2,3,4,5,6,8,10,7,9], Vector.fromList [id]) else (id, Vector.fromList [id])
               | 23 => if n2 = 3 then (mk [1,3,5,7,9,2,4,6,8,10], Vector.fromList [id]) else (id, Vector.fromList [id])
               | 25 => (mk [1,3,5,7,9,2,4,6,8,10], Vector.fromList [id])
               | 26 => (mk [1,2,3,10,6,5,7,4,8,9], Vector.fromList [id, mk [1,2,4,9,6,8,10,3,7,5]])
               | 27 => if n2 = 17 orelse n2 = 21 then (id, Vector.fromList [id, mk [1,2,3,4,5,6,8,10,7,9]]) else (id, Vector.fromList [id])
               | 28 => (id, Vector.fromList [id, mk [1,2,3,4,5,6,8,10,7,9]])
               | 29 => if n2 = 5 then (mk [1,3,5,7,9,2,4,6,8,10], Vector.fromList [id]) else (id, Vector.fromList [id])
               | 32 => (mk [1,2,3,10,6,5,7,4,8,9], Vector.fromList [id, mk [1,2,4,9,6,8,10,3,7,5]])
               | 36 => if n2 = 11 then (mk [1,3,5,7,9,2,4,6,8,10], Vector.fromList [id]) else (id, Vector.fromList [id])
               | 38 => if n2 = 12 then (mk [1,3,5,7,9,2,4,6,8,10], Vector.fromList [id]) else (id, Vector.fromList [id])
               | 39 => if n2 = 22 then (mk [1,3,5,7,9,2,4,6,8,10], Vector.fromList [id]) else (id, Vector.fromList [id])
               | 40 => if n2 = 12 then (mk [1,2,3,4,5,6,7,8,10,9], Vector.fromList [id]) else (id, Vector.fromList [id])
               | 41 => if n2 = 22 orelse n2 = 40 then (id, Vector.fromList [id, mk [1,2,3,4,5,6,7,8,10,9]]) else (id, Vector.fromList [id])
               | _ => (id, Vector.fromList [id]))
          | _ => (* n = 11 *)
              (case n1 of
                 5 => (mk [1,2,3,7,8,6,11,5,9,4,10], Vector.fromList [id])
               | 6 => (mk [1,2,3,4,6,10,11,9,7,5,8], Vector.fromList [id])
               | 7 => (id, Vector.fromList [id, mk [1,2,3,4,5,6,7,8,9,11,10]])
               | _ => (id, Vector.fromList [id]))
        end

      fun checkIsIn (n1 : int, n2 : int) : bool =
        let
          val ss = readGalCoset (hook, n, n1, n2)
          val resOpt = if hasResFile (n1, n2) then SOME (readGalResolv (hook, n, n1, n2)) else NONE
          val (s0, tau) = dataTauS0 (n1, n2)
          val nbCos = Vector.length ss
          val nbTau = Vector.length tau

          val evalTol = Mag.from2Exp (IntInf.fromInt ~24)
          fun evalAt (tPerm : int vector, cPerm : int vector, layerIdx : int) : IntInf.int option =
            let
              fun tryWithPrec () =
                let
                  val p = !precRef
                  val rLayer = List.nth (!rootsLayersRef, layerIdx)
                  val perm = applyPermVec (tPerm, cPerm)
                  val z =
                    case resOpt of
                      SOME rMons => evalResolvent (rLayer, perm, rMons)
                    | NONE => evalGPoly (rLayer, perm, n1, n2)
                  val re = ComplexBall.re z
                  val im = ComplexBall.im z
                  val radIm = RealBall.rad im
                  val radRe = RealBall.rad re
                  val wide = Mag.compare (radRe, evalTol) = GREATER
                             orelse Mag.compare (radIm, evalTol) = GREATER
                in
                  if not (RealBall.isFinite re) orelse not (RealBall.isFinite im) then
                    if p < 4096 then (ensurePrec (p * 2); tryWithPrec ())
                    else MathError.raiseError (MathError.Precision, "Galois.polGalois",
                           "non-finite resolvent value at maximum precision")
                  else if not (RealBall.containsZero im) then
                    NONE
                  else
                    case RealBall.roundInt re of
                      SOME k =>
                        if not (RealBall.containsInt (re, k)) then NONE
                        else if wide orelse
                                RealBall.containsInt (re, IntInf.- (k, oneI)) orelse
                                RealBall.containsInt (re, IntInf.+ (k, oneI)) then
                          if p < 4096 then (ensurePrec (p * 2); tryWithPrec ())
                          else MathError.raiseError (MathError.Precision, "Galois.polGalois",
                                 "insufficient precision to certify integer resolvent root")
                        else SOME k
                    | NONE =>
                        (* Overlapping half-integer or wide ball *)
                        if not wide then NONE
                        else if p < 4096 then (ensurePrec (p * 2); tryWithPrec ())
                        else MathError.raiseError (MathError.Precision, "Galois.polGalois",
                               "insufficient precision to resolve ambiguous resolvent root")
                end
            in
              tryWithPrec ()
            end

          fun tryTau (ti : int) : int vector option =
            if ti >= nbTau then NONE
            else
              let
                val tPerm = Vector.sub (tau, ti)
                fun loopLayer (d : int, bucketGroups : int list list) : int vector option =
                  if d > n + 2 orelse List.null bucketGroups then NONE
                  else
                    let
                      val () = while List.length (!rootsLayersRef) <= d do addTschirnhaus ()
                      val rLayerCur = List.nth (!rootsLayersRef, d)
                      val fastFiltOpt =
                        case resOpt of
                          NONE => NONE
                        | SOME rMons =>
                            let
                              val reArr = Vector.tabulate (n, fn i => RealBall.toReal (ComplexBall.re (Vector.sub (rLayerCur, i))))
                              val imArr = Vector.tabulate (n, fn i => RealBall.toReal (ComplexBall.im (Vector.sub (rLayerCur, i))))
                              val maxAbsR =
                                let
                                  fun mx (i, m) =
                                    if i >= n then m
                                    else
                                      let
                                        val rx = Vector.sub (reArr, i)
                                        val ix = Vector.sub (imArr, i)
                                        val a = Real.abs rx + Real.abs ix
                                      in mx (i + 1, if a > m then a else m) end
                                in mx (0, 0.0) end
                              val nm = Vector.length rMons
                              val nv = if nm = 0 then 0 else Vector.length (Vector.sub (rMons, 0))
                              fun powR (b, e, acc) = if e <= 0 then acc else powR (b, e - 1, acc * b)
                              val bound = Real.fromInt nm * powR (maxAbsR + 1.0e~6, nv, 1.0)
                            in
                              if Real.isFinite maxAbsR andalso Real.isFinite bound andalso bound < 1.0e8 then
                                SOME (reArr, imArr, rMons, nm, nv)
                              else NONE
                            end
                      fun passesFastFilt cPerm =
                        case fastFiltOpt of
                          NONE => true
                        | SOME (reArr, imArr, rMons, nm, nv) =>
                            let
                              val pPerm = applyPermVec (tPerm, cPerm)
                              fun sumM (i, sr, si) =
                                if i >= nm then (sr, si)
                                else
                                  let
                                    val m = Vector.sub (rMons, i)
                                    fun prod (j, ar, ai) =
                                      if j >= nv then (ar, ai)
                                      else
                                        let val idx = Vector.sub (m, j) in
                                          if idx <= 0 then prod (j + 1, ar, ai)
                                          else
                                            let
                                              val k = Vector.sub (pPerm, idx - 1) - 1
                                              val br = Vector.sub (reArr, k)
                                              val bi = Vector.sub (imArr, k)
                                            in
                                              prod (j + 1, ar * br - ai * bi, ar * bi + ai * br)
                                            end
                                        end
                                    val (mr, mi) = prod (0, 1.0, 0.0)
                                  in
                                    sumM (i + 1, sr + mr, si + mi)
                                  end
                              val (fr, fi) = sumM (0, 0.0, 0.0)
                            in
                              if not (Real.isFinite fr) orelse not (Real.isFinite fi) then true
                              else if Real.abs fi > 0.15 andalso Real.abs fi < 1.0e8 then false
                              else if Real.abs fr < 1.0e7 andalso
                                      Real.abs (fr - Real.fromInt (Real.round fr)) > 0.15 then false
                              else true
                            end
                      fun refineGroup (cosetList : int list) : int list list =
                        let
                          fun gather (cIdx, groups) =
                            let val cPerm = Vector.sub (ss, cIdx) in
                              if not (passesFastFilt cPerm) then groups
                              else
                                case evalAt (tPerm, cPerm, d) of
                                  NONE => groups
                                | SOME kVal =>
                                    let
                                      fun addToGrp [] = [(kVal, [cIdx])]
                                        | addToGrp ((kv, cs) :: rest) =
                                            if kv = kVal then (kv, cIdx :: cs) :: rest
                                            else (kv, cs) :: addToGrp rest
                                    in
                                      addToGrp groups
                                    end
                            end
                          val bs = List.foldl gather [] cosetList
                        in
                          List.map #2 bs
                        end
                      val newBuckets = List.concat (List.map refineGroup bucketGroups)
                      val uniqueHit = List.find (fn cs => List.length cs = 1) newBuckets
                    in
                      case uniqueHit of
                        SOME [cIdx] => SOME (applyPermVec (tPerm, Vector.sub (ss, cIdx)))
                      | _ =>
                          let val remBuckets = List.filter (fn cs => List.length cs >= 2) newBuckets in
                            loopLayer (d + 1, remBuckets)
                          end
                    end
              in
                case loopLayer (0, [List.tabulate (nbCos, fn c => c)]) of
                  SOME perm => SOME perm
                | NONE => tryTau (ti + 1)
              end
        in
          case tryTau 0 of
            NONE => false
          | SOME w =>
              let
                val perm = applyPermVec (w, s0)
                fun permBalls v = Vector.tabulate (n, fn i => Vector.sub (v, Vector.sub (perm, i) - 1))
                val () = baseRootsRef := permBalls (!baseRootsRef)
                val () = rootsLayersRef := List.map permBalls (!rootsLayersRef)
              in
                true
              end
        end

      (* ---- Exact closure8, closure9, closure10, closure11 ---- *)

      fun closure8 () : int =
        let
          fun prim8 () =
            if checkIsIn (50, 43) then (if even then 37 else 43)
            else if not even then 50
            else if not (checkIsIn (49, 48)) then 49
            else if not (checkIsIn (48, 36)) then 48
            else if checkIsIn (36, 25) then 25 else 36

          fun impOdd8 nh =
            let
              fun l1 () = if nh = 47 then (if checkIsIn (47, 46) then (if checkIsIn (46, 28) then l7 () else 46) else l5 ()) else l6 ()
              and l5 () = if checkIsIn (47, 35) then l9 () else 47
              and l6 () = if checkIsIn (44, 40) then l10 () else l11 ()
              and l7 () = if checkIsIn (28, 21) then 21 else l33 ()
              and l9 () = if checkIsIn (35, 31) then l13 () else l14 ()
              and l10 () = if checkIsIn (40, 26) then l15 () else l16 ()
              and l11 () = if checkIsIn (44, 38) then l17 () else l18 ()
              and l12 () = if checkIsIn (16, 7) then l19 () else 16
              and l13 () = if checkIsIn (31, 21) then 21 else 31
              and l14 () = if checkIsIn (35, 30) then l34 () else l20 ()
              and l15 () = if checkIsIn (26, 16) then l12 () else l21 ()
              and l16 () = if checkIsIn (40, 23) then l22 () else 40
              and l17 () = if checkIsIn (38, 31) then l13 () else 38
              and l18 () = if checkIsIn (44, 35) then l9 () else 44
              and l19 () = if checkIsIn (7, 1) then 1 else 7
              and l20 () = if checkIsIn (35, 28) then l7 () else l23 ()
              and l21 () = if checkIsIn (26, 17) then l24 () else l25 ()
              and l22 () = if checkIsIn (23, 8) then l26 () else 23
              and l23 () = if checkIsIn (35, 27) then l27 () else l28 ()
              and l24 () = if checkIsIn (17, 7) then l19 () else 17
              and l25 () = if checkIsIn (26, 15) then l29 () else 26
              and l26 () = if checkIsIn (8, 1) then 1 else 8
              and l27 () = if checkIsIn (27, 16) then l12 () else 27
              and l28 () = if checkIsIn (35, 26) then l15 () else 35
              and l29 () =
                if checkIsIn (15, 7) then l19 ()
                else if checkIsIn (15, 6) then (if checkIsIn (6, 1) then 1 else 6)
                else l32 ()
              and l32 () = if checkIsIn (15, 8) then l26 () else 15
              and l33 () = if checkIsIn (28, 16) then l12 () else 28
              and l34 () = if checkIsIn (30, 21) then 21 else 30
            in
              l1 ()
            end

          fun impEven8 nh =
            let
              fun e1 () = if nh = 45 then (if checkIsIn (45, 42) then (if checkIsIn (42, 34) then e7 () else e8 ()) else e5 ()) else e6 ()
              and e5 () = if checkIsIn (45, 41) then e9 () else 45
              and e6 () = if checkIsIn (39, 32) then e10 () else e11 ()
              and e7 () = if checkIsIn (34, 18) then e21 () else e45 ()
              and e8 () = if checkIsIn (42, 33) then e14 () else 42
              and e9 () = if checkIsIn (41, 34) then e7 () else e15 ()
              and e10 () = if checkIsIn (32, 22) then e16 () else e17 ()
              and e11 () = if checkIsIn (39, 29) then e18 () else e19 ()
              and e12 () = if checkIsIn (14, 4) then 4 else 14
              and e14 () = if checkIsIn (33, 18) then e21 () else e22 ()
              and e15 () = if checkIsIn (41, 33) then e14 () else e23 ()
              and e16 () = if checkIsIn (22, 11) then e24 () else e25 ()
              and e17 () = if checkIsIn (32, 13) then e26 () else e27 ()
              and e18 () = if checkIsIn (29, 22) then e16 () else e28 ()
              and e19 () = if checkIsIn (39, 24) then e29 () else 39
              and e20 () = if checkIsIn (9, 4) then 4 else e30 ()
              and e21 () = if checkIsIn (18, 10) then e31 () else e32 ()
              and e22 () = if checkIsIn (33, 13) then e26 () else 33
              and e23 () = if checkIsIn (41, 29) then e18 () else e33 ()
              and e24 () = if checkIsIn (11, 5) then 5 else e34 ()
              and e25 () = if checkIsIn (22, 9) then e20 () else 22
              and e26 () = if checkIsIn (13, 3) then 3 else 13
              and e27 () = if checkIsIn (32, 12) then e35 () else 32
              and e28 () = if checkIsIn (29, 20) then e36 () else e37 ()
              and e29 () = if checkIsIn (24, 14) then e12 () else e38 ()
              and e30 () = if checkIsIn (9, 3) then 3 else e39 ()
              and e31 () = if checkIsIn (10, 2) then 2 else 10
              and e32 () = if checkIsIn (18, 9) then e20 () else 18
              and e33 () = if checkIsIn (41, 24) then e29 () else 41
              and e34 () = if checkIsIn (11, 4) then 4 else e44 ()
              and e35 () = if checkIsIn (12, 5) then 5 else 12
              and e36 () = if checkIsIn (20, 10) then e31 () else 20
              and e37 () = if checkIsIn (29, 19) then e40 () else e41 ()
              and e38 () = if checkIsIn (24, 13) then e26 () else e42 ()
              and e39 () = if checkIsIn (9, 2) then 2 else 9
              and e40 () = if checkIsIn (19, 10) then e31 () else e43 ()
              and e41 () = if checkIsIn (29, 18) then e21 () else 29
              and e42 () = if checkIsIn (24, 9) then e20 () else 24
              and e43 () = if checkIsIn (19, 9) then e20 () else 19
              and e44 () = if checkIsIn (11, 2) then 2 else 11
              and e45 () = if checkIsIn (34, 14) then e12 () else 34
            in
              e1 ()
            end
        in
          if not even then
            if checkIsIn (50, 47) then impOdd8 47
            else if checkIsIn (50, 44) then impOdd8 44
            else prim8 ()
          else
            if checkIsIn (49, 45) then impEven8 45
            else if checkIsIn (49, 39) then impEven8 39
            else prim8 ()
        end

      fun closure9 () : int =
        let
          fun prim9 () =
            if not even then
              if not (checkIsIn (34, 26)) then 34
              else if not (checkIsIn (26, 19)) then 26
              else if checkIsIn (19, 16) then 16
              else if checkIsIn (19, 15) then 15 else 19
            else
              if checkIsIn (33, 32) then (if checkIsIn (32, 27) then 27 else 32)
              else if not (checkIsIn (33, 23)) then 33
              else if not (checkIsIn (23, 14)) then 23
              else if checkIsIn (14, 9) then 9 else 14

          fun impOdd9 () =
            let
              fun l3 () = if checkIsIn (20, 12) then l4 () else 20
              and l4 () = if checkIsIn (12, 4) then 4 else 12
              and l7 () = if checkIsIn (22, 13) then l8 () else 22
              and l8 () = if checkIsIn (13, 4) then 4 else 13
              and l5 () =
                if checkIsIn (31, 28) then (if checkIsIn (28, 22) then l7 () else 28)
                else l9 ()
              and l9 () =
                if not (checkIsIn (31, 24)) then 31
                else if checkIsIn (24, 22) then l7 ()
                else if checkIsIn (24, 20) then l3 ()
                else if not (checkIsIn (24, 18)) then 24
                else if checkIsIn (18, 13) then l8 ()
                else if checkIsIn (18, 12) then l4 ()
                else if not (checkIsIn (18, 8)) then 18
                else if checkIsIn (8, 4) then 4 else 8
            in
              if checkIsIn (31, 29) then (if checkIsIn (29, 20) then l3 () else 29)
              else l5 ()
            end

          fun impEven9 () =
            let
              fun e3 () = if checkIsIn (17, 7) then e4 () else e5 ()
              and e4 () = if checkIsIn (7, 2) then 2 else 7
              and e5 () = if checkIsIn (17, 6) then e6 () else 17
              and e6 () = if checkIsIn (6, 1) then 1 else 6
              and e7 () =
                if not (checkIsIn (30, 21)) then 30
                else if checkIsIn (21, 17) then e3 ()
                else if checkIsIn (21, 11) then
                  (if checkIsIn (11, 7) then e4 ()
                   else if not (checkIsIn (11, 5)) then 11
                   else if checkIsIn (5, 2) then 2 else 5)
                else e13 ()
              and e13 () =
                if not (checkIsIn (21, 10)) then 21
                else if checkIsIn (10, 6) then e6 ()
                else if not (checkIsIn (10, 3)) then 10
                else if checkIsIn (3, 1) then 1 else 3
            in
              if checkIsIn (30, 25) then (if checkIsIn (25, 17) then e3 () else 25)
              else e7 ()
            end
        in
          if not even then
            if checkIsIn (34, 31) then impOdd9 () else prim9 ()
          else
            if checkIsIn (33, 30) then impEven9 () else prim9 ()
        end

      fun closure10 () : int =
        let
          fun prim10 () =
            if even then
              if not (checkIsIn (44, 31)) then 44
              else if not (checkIsIn (31, 26)) then 31
              else if checkIsIn (26, 7) then 7 else 26
            else
              if not (checkIsIn (45, 35)) then 45
              else if checkIsIn (35, 32) then (if checkIsIn (32, 13) then 13 else 32)
              else if checkIsIn (35, 30) then 30 else 35

          fun impEven10 nh =
            let
              fun e7 () = if checkIsIn (15, 8) then 8 else 15
              fun e5 () =
                if not (checkIsIn (37, 24)) then 37
                else if checkIsIn (24, 15) then e7 () else 24
            in
              if nh = 42 then
                if not (checkIsIn (42, 28)) then 42
                else if checkIsIn (28, 18) then 18 else 28
              else
                if checkIsIn (37, 34) then (if checkIsIn (34, 15) then e7 () else 34)
                else e5 ()
            end

          fun impOdd10 nh =
            let
              fun o53 () = if checkIsIn (3, 2) then 2 else if checkIsIn (3, 1) then 1 else 3
              fun o58 () = if checkIsIn (5, 4) then 4 else if checkIsIn (5, 3) then o53 () else 5
              fun o19 () =
                if checkIsIn (9, 6) then (if checkIsIn (6, 2) then 2 else if checkIsIn (6, 1) then 1 else 6)
                else if checkIsIn (9, 3) then o53 () else 9
              fun o12 () = if checkIsIn (10, 4) then 4 else 10
              fun o14 () = if checkIsIn (12, 4) then 4 else 12
              fun o20 () = if checkIsIn (11, 3) then o53 () else 11
              fun o7 () = if checkIsIn (21, 10) then o12 () else if checkIsIn (21, 9) then o19 () else 21
              fun o9 () = if checkIsIn (27, 21) then o7 () else o16 ()
              and o16 () =
                if checkIsIn (27, 20) then (if checkIsIn (20, 10) then o12 () else 20)
                else o21 ()
              and o21 () =
                if checkIsIn (27, 19) then (if checkIsIn (19, 9) then o19 () else 19)
                else if checkIsIn (27, 17) then o28 () else 27
              and o28 () =
                if checkIsIn (17, 10) then o12 ()
                else if checkIsIn (17, 9) then o19 ()
                else if checkIsIn (17, 5) then o58 () else 17
              fun o18 () = if checkIsIn (22, 11) then o20 () else if checkIsIn (22, 5) then o58 () else 22
              fun o42 () =
                if checkIsIn (23, 16) then (if checkIsIn (16, 2) then 2 else 16)
                else if checkIsIn (23, 14) then (if checkIsIn (14, 1) then 1 else 14)
                else if checkIsIn (23, 3) then o53 () else 23
            in
              if nh = 43 then
                if checkIsIn (43, 41) then
                  if checkIsIn (41, 40) then
                    if checkIsIn (40, 21) then o7 ()
                    else if checkIsIn (40, 12) then o14 ()
                    else if checkIsIn (40, 11) then o20 () else 40
                  else
                    if checkIsIn (41, 27) then o9 ()
                    else if not (checkIsIn (41, 22)) then 41
                    else if checkIsIn (22, 12) then o14 () else o18 ()
                else
                  if checkIsIn (43, 33) then (if checkIsIn (33, 27) then o9 () else 33)
                  else 43
              else
                if checkIsIn (39, 38) then
                  if checkIsIn (38, 25) then (if checkIsIn (25, 4) then 4 else 25)
                  else if checkIsIn (38, 12) then o14 () else 38
                else if checkIsIn (39, 36) then
                  if checkIsIn (36, 23) then o42 ()
                  else if checkIsIn (36, 11) then o20 () else 36
                else if checkIsIn (39, 29) then
                  if checkIsIn (29, 25) then (if checkIsIn (25, 4) then 4 else 25)
                  else if checkIsIn (29, 23) then o42 ()
                  else if checkIsIn (29, 5) then o58 () else 29
                else if checkIsIn (39, 22) then
                  (if checkIsIn (22, 12) then o14 () else o18 ())
                else 39
            end
        in
          if even then
            if checkIsIn (44, 42) then impEven10 42
            else if checkIsIn (44, 37) then impEven10 37
            else prim10 ()
          else
            if checkIsIn (45, 43) then impOdd10 43
            else if checkIsIn (45, 39) then impOdd10 39
            else prim10 ()
        end

      fun closure11 () : int =
        if even then
          if not (checkIsIn (7, 6)) then 7
          else if not (checkIsIn (6, 5)) then 6
          else if not (checkIsIn (5, 3)) then 5
          else if checkIsIn (3, 1) then 1 else 3
        else
          let
            val nfK = Nf.init {poly = poly, prec = 64, partialMaxOrder = true}
            val polyK = Vector.tabulate (IntPoly.degree poly + 1, fn i =>
              Nf.algToBasis (nfK, RatPoly.const (Rational.fromIntInf (IntPoly.coeff (poly, i)))))
            val (_, facs) = Nf.factorPoly (nfK, polyK)
            val numFacs = List.length facs
          in
            if numFacs = 6 then 2
            else if numFacs = 2 then
              (* Distinguish 11T4 = F110 (Gal(g10/K) = C10, uniform factor degrees mod pr) from 11T8 = S11 *)
              let
                val g10Opt = List.find (fn (f, _) => PolyCtx.degree f = 10) facs
                val badPr = IntInf.* (IntInf.abs discPol, Nf.index nfK)
                fun isUniformModPr (g10 : Nf.elt PolyCtx.poly, pInt : int, tested : int) : bool =
                  if tested >= 25 orelse pInt > 2000 then true
                  else
                    let val p = IntInf.fromInt pInt in
                      if not (Prime.isPrime p) orelse IntInf.rem (badPr, p) = zeroI then
                        isUniformModPr (g10, pInt + 1, tested)
                      else
                        let
                          val prs = Ideal.primeDec (nfK, p, NONE)
                          fun checkPr [] = true
                            | checkPr (pr :: rest) =
                                let
                                  val mFacs = Nf.factorPolyMod (nfK, g10, pr)
                                  val degs = List.map (fn (fi, _) => PolyCtx.degree fi) mFacs
                                in
                                  case degs of
                                    [] => checkPr rest
                                  | d0 :: ds =>
                                      List.all (fn d => d = d0) ds andalso checkPr rest
                                end
                        in
                          if checkPr prs then isUniformModPr (g10, pInt + 1, tested + 1)
                          else false
                        end
                    end
              in
                case g10Opt of
                  SOME (g10, _) => if isUniformModPr (g10, 2, 0) then 4 else 8
                | NONE => 8
              end
            else 8
          end

      val tIdx =
        case modRes of
          SOME t => t
        | NONE =>
            (case n of
               8 => closure8 ()
             | 9 => closure9 ()
             | 10 => closure10 ()
             | _ => closure11 ())
      val ordVal =
        case n of
          8 => Vector.sub (tab8, tIdx)
        | 9 => Vector.sub (tab9, tIdx)
        | 10 => Vector.sub (tab10, tIdx)
        | _ => Vector.sub (tab11, tIdx)
      val nm = readGalName (namesVec, tIdx)
    in
      {order = ordVal, sign = if even then 1 else ~1, index = tIdx, name = nm}
    end

  fun polGalois (hookOpt : gal_hook option, polyIn : IntPoly.t) : group_id =
    let
      val deg = IntPoly.degree polyIn
    in
      if deg < 1 then
        MathError.raiseError (MathError.Domain, "Galois.polGalois", "polynomial degree must be >= 1")
      else if deg > 11 then
        MathError.raiseError (MathError.Unsupported, "Galois.polGalois", "degree > 11 not supported")
      else
        let
          val poly = IntPoly.primitivePart polyIn
          val () =
            if not (PolyFactor.isIrreducibleInt poly) then
              MathError.raiseError (MathError.NotIrreducible, "Galois.polGalois", "polynomial must be irreducible")
            else ()
          val polyM = if IntPoly.lead poly = oneI then poly else IntPoly.toMonic poly
        in
          if deg <= 7 then polGaloisSmall polyM
          else polGaloisBig (hookOpt, polyM)
        end
    end

  (* ---- Resolvent polynomials: nfResolvent ---- *)

  fun nfResolvent (polyIn : IntPoly.t, invariantSpec : int) : IntPoly.t =
    let
      val deg = IntPoly.degree polyIn
      val () =
        if deg < 2 then
          MathError.raiseError (MathError.Domain, "Galois.nfResolvent", "polynomial degree must be >= 2")
        else ()
      val poly = IntPoly.primitivePart polyIn
      val polyM = if IntPoly.lead poly = oneI then poly else IntPoly.toMonic poly
      val () =
        if not (PolyFactor.isIrreducibleInt polyM) then
          MathError.raiseError (MathError.NotIrreducible, "Galois.nfResolvent", "polynomial must be irreducible")
        else ()
      fun squarefreePart (d : IntInf.int) : IntInf.int =
        let
          val sgn = if IntInf.< (d, zeroI) then IntInf.~ oneI else oneI
          val {factors, ...} = FactorInt.factorInt (IntInf.abs d)
        in
          List.foldl (fn ((p, e), acc) => if e mod 2 = 1 then IntInf.* (acc, p) else acc) sgn factors
        end
      fun quadResolvent () : IntPoly.t =
        let
          val dSf = squarefreePart (IntPoly.disc polyM)
        in
          if dSf = oneI then IntPoly.x
          else
            let
              val qPol =
                if IntInf.mod (dSf, fourI) = oneI then
                  IntPoly.fromDescCoeffs [oneI, IntInf.~ oneI, IntInf.quot (IntInf.- (oneI, dSf), fourI)]
                else
                  IntPoly.fromDescCoeffs [oneI, zeroI, IntInf.~ dSf]
            in
              #1 (Nf.polRedAbs qPol)
            end
        end
      fun ferrariCubic () : IntPoly.t =
        (* y^3 - b*y^2 + (a*c - 4*d)*y - (a^2*d - 4*b*d + c^2) for x^4 + a*x^3 + b*x^2 + c*x + d *)
        let
          val a = IntPoly.coeff (polyM, 3)
          val b = IntPoly.coeff (polyM, 2)
          val c = IntPoly.coeff (polyM, 1)
          val d = IntPoly.coeff (polyM, 0)
          val c2 = IntInf.~ b
          val c1 = IntInf.- (IntInf.* (a, c), IntInf.* (fourI, d))
          val c0 = IntInf.~ (IntInf.+ (IntInf.- (IntInf.* (IntInf.* (a, a), d),
                                                 IntInf.* (fourI, IntInf.* (b, d))),
                                       IntInf.* (c, c)))
        in
          IntPoly.fromDescCoeffs [oneI, c2, c1, c0]
        end
      fun kSubsetSumResolvent (k : int) : IntPoly.t =
        let
          fun binomCap (nVal : int, kVal : int) : int =
            let
              val kk = Int.min (kVal, nVal - kVal)
              fun go (i, acc) =
                if i > kk then acc
                else if acc > 1000 then acc
                else go (i + 1, (acc * (nVal - kk + i)) div i)
            in
              go (1, 1)
            end
          val () =
            if binomCap (deg, k) > 1000 then
              MathError.raiseError (MathError.Budget, "Galois.nfResolvent",
                "k-subset resolvent degree exceeds budget")
            else ()
          fun loop (pCur : IntPoly.t, rng : Random.gen, prec : int, tries : int) : IntPoly.t =
            let
              fun nextTry () =
                if tries >= 16 then
                  MathError.raiseError (MathError.Budget, "Galois.nfResolvent",
                    "Tschirnhausen retry limit exceeded in k-subset resolvent")
                else
                  let val (pNext, rng') = Nf.polTschirnhaus (rng, pCur) in
                    loop (if IntPoly.lead pNext = oneI then pNext else IntPoly.toMonic pNext, rng', 256, tries + 1)
                  end
              val r = squarefreeRootsIntPoly (prec, pCur)
              fun subsets (start : int, rem : int, acc : ComplexBall.t) : ComplexBall.t list =
                if rem = 0 then [acc]
                else if start + rem > deg then []
                else
                  subsets (start + 1, rem - 1, ComplexBall.add prec (acc, Vector.sub (r, start)))
                  @ subsets (start + 1, rem, acc)
              val resRoots = subsets (0, k, ComplexBall.zero)
            in
              case rootsToIntPoly (prec, resRoots) of
                NONE => if prec > 4096 then nextTry ()
                        else loop (pCur, rng, prec * 2, tries)
              | SOME resPol =>
                  if isSquareFreeIntPoly resPol then resPol
                  else nextTry ()
            end
        in
          loop (polyM, Random.fromSeed 0w919, 256, 0)
        end
      fun sexticA5Resolvent () : IntPoly.t =
        let
          val ind5 = Vector.fromList [1,4,2,3, 0,2,3,4, 0,4,1,3, 0,1,2,4, 0,3,1,2]
          fun transRoot (v : ComplexBall.t vector, i : int, j : int) =
            Vector.tabulate (Vector.length v, fn m =>
              if m = i then Vector.sub (v, j)
              else if m = j then Vector.sub (v, i)
              else Vector.sub (v, m))
          fun evalZ5 (prec : int, v : ComplexBall.t vector) : ComplexBall.t =
            let
              fun loop (i, k, acc) =
                if i >= 5 then acc
                else
                  let
                    val p1 = ComplexBall.mul prec (Vector.sub (v, Vector.sub (ind5, k)),
                                                   Vector.sub (v, Vector.sub (ind5, k + 1)))
                    val p2 = ComplexBall.mul prec (Vector.sub (v, Vector.sub (ind5, k + 2)),
                                                   Vector.sub (v, Vector.sub (ind5, k + 3)))
                    val term = ComplexBall.mul prec (ComplexBall.sqr prec (Vector.sub (v, i)),
                                                     ComplexBall.add prec (p1, p2))
                  in
                    loop (i + 1, k + 4, ComplexBall.add prec (acc, term))
                  end
            in
              loop (0, 0, ComplexBall.zero)
            end
          fun run (pCur : IntPoly.t, rng : Random.gen, prec : int, tries : int) : IntPoly.t =
            let
              fun nextTry () =
                if tries >= 16 then
                  MathError.raiseError (MathError.Budget, "Galois.nfResolvent",
                    "Tschirnhausen retry limit exceeded in sextic resolvent")
                else
                  let val (pN, rng') = Nf.polTschirnhaus (rng, pCur) in
                    run (if IntPoly.lead pN = oneI then pN else IntPoly.toMonic pN, rng', 256, tries + 1)
                  end
              val r = squarefreeRootsIntPoly (prec, pCur)
              val permVecs = [r, transRoot (r, 0, 1), transRoot (r, 0, 2),
                              transRoot (r, 0, 3), transRoot (r, 0, 4), transRoot (r, 1, 4)]
              val z = List.map (fn v => evalZ5 (prec, v)) permVecs
            in
              case rootsToIntPoly (prec, z) of
                NONE =>
                  if prec > 4096 then nextTry ()
                  else run (pCur, rng, prec * 2, tries)
              | SOME resPol =>
                  if isSquareFreeIntPoly resPol then
                    let
                      val (_, facs) = PolyFactor.factorIntPoly resPol
                      val sorted = mergeSortBy (fn ((a, _), (b, _)) =>
                        Int.compare (IntPoly.degree a, IntPoly.degree b)) facs
                      val mainFac = #1 (List.last sorted)
                    in
                      #1 (Nf.polRedAbs mainFac)
                    end
                  else nextTry ()
            end
        in
          run (polyM, Random.fromSeed 0w404, 256, 0)
        end
    in
      if invariantSpec = 0 then
        let
          val nf = Nf.init {poly = polyM, prec = 128, partialMaxOrder = false}
          val subs = List.filter (fn (p, _) =>
            let val dp = IntPoly.degree p in dp > 1 andalso dp < deg end) (Nf.subfields (nf, NONE))
        in
          if deg = 2 then polyM
          else if deg = 3 then
            if isSquareInt (IntPoly.disc polyM) then IntPoly.x
            else quadResolvent ()
          else if deg = 4 then
            let val gid = polGaloisSmall polyM in
              if #index gid = 4 orelse #index gid = 5 then
                #1 (Nf.polRedAbs (ferrariCubic ()))
              else
                case subs of
                  (sPol, _) :: _ => #1 (Nf.polRedAbs sPol)
                | [] => quadResolvent ()
            end
          else if deg = 5 then
            let val gid = polGaloisSmall polyM in
              if #index gid = 2 then
                (* D5 = 5:2 <= A5 has square discriminant; extract quadratic subfield of deg-10 splitting field *)
                let
                  val g = splittingInit (polyM, SOME 10)
                  val c2 = List.find (fn (p, _) => IntPoly.degree p = 2) (subfields g)
                in
                  case c2 of
                    SOME (p2, _) => #1 (Nf.polRedAbs p2)
                  | NONE => quadResolvent ()
                end
              else if #index gid = 3 then
                (* F5 = 5:4: cyclic quartic subfield of splitting field *)
                let
                  val g = splittingInit (polyM, SOME 20)
                  val subs20 = subfields g
                  val c4 = List.find (fn (p, _) => IntPoly.degree p = 4) subs20
                in
                  case c4 of
                    SOME (p4, _) => #1 (Nf.polRedAbs p4)
                  | NONE => quadResolvent ()
                end
              else if #index gid = 4 then sexticA5Resolvent ()
              else quadResolvent ()
            end
          else
            (case List.rev subs of
               (sPol, _) :: _ => #1 (Nf.polRedAbs sPol)
             | [] =>
                 if deg = 7 then
                   let val gid = polGaloisSmall polyM in
                     if #index gid = 2 then quadResolvent ()
                     else if #index gid = 3 then
                       let
                         val g = splittingInit (polyM, SOME 21)
                         val c3 = List.find (fn (p, _) => IntPoly.degree p = 3) (subfields g)
                       in
                         case c3 of SOME (p3, _) => #1 (Nf.polRedAbs p3) | NONE => quadResolvent ()
                       end
                     else if #index gid = 4 then
                       let
                         val g = splittingInit (polyM, SOME 42)
                         val c6 = List.find (fn (p, _) => IntPoly.degree p = 6) (subfields g)
                       in
                         case c6 of SOME (p6, _) => #1 (Nf.polRedAbs p6) | NONE => quadResolvent ()
                       end
                     else quadResolvent ()
                   end
                 else quadResolvent ())
        end
      else if invariantSpec = 2 then
        if deg = 4 then kSubsetSumResolvent 2
        else quadResolvent ()
      else if invariantSpec = 3 andalso deg = 4 then
        ferrariCubic ()
      else if invariantSpec = 6 andalso deg = 5 then
        sexticA5Resolvent ()
      else if invariantSpec >= 2 andalso invariantSpec < deg then
        kSubsetSumResolvent invariantSpec
      else
        MathError.raiseError (MathError.Domain, "Galois.nfResolvent",
          "unsupported resolvent invariant specification " ^ Int.toString invariantSpec)
    end
end
