(* Artin braid groups `B_n` (Magma V2.30 Chapter `H82`) with Artin and
   Birman-Ko-Lee (BKL) dual Garside normal forms, Elrifai-Morton / Gebhardt
   ultra-summit conjugacy and centralizers, and Burau / Lawrence-Krammer
   representations.

   Implements: BRAID_GROUP *)
structure BraidGroup :> BRAID_GROUP =
struct
  structure E = MathError
  structure RC = RingCtx

  type budget = {
    math : MathBudget.t,
    maxCosets : int,
    maxBacktrackNodes : int,
    maxRewriteRules : int,
    maxFsaStates : int,
    maxSubgroups : int,
    maxCompTreeDepth : int
  }

  datatype presentation =
      Artin
    | Bkl

  type t = {
    strands : int,
    pres : presentation
  }

  type braid = {
    strands : int,
    pres : presentation,
    inf : int,
    factors : Perm.t list
  }

  type garside_nf = {
    infimum : int,
    factors : Perm.t list
  }

  type laurent_poly = (int * IntInf.int) list
  type laurent2_poly = (int * int * IntInf.int) list

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val negOneI : IntInf.int = IntInf.fromInt ~1

  (* ---- Ordering structures for Perm.t, pairs, and braids ---- *)

  fun comparePerm (p : Perm.t, q : Perm.t) : order =
    let
      val vp = Perm.toImages p
      val vq = Perm.toImages q
      val np = Vector.length vp
      val nq = Vector.length vq
    in
      case Int.compare (np, nq) of
        EQUAL =>
          let
            fun go i =
              if i >= np then EQUAL
              else
                case Int.compare (Vector.sub (vp, i), Vector.sub (vq, i)) of
                  EQUAL => go (i + 1)
                | ord => ord
          in
            go 0
          end
      | ord => ord
    end

  fun comparePermList ([], []) = EQUAL
    | comparePermList ([], _ :: _) = LESS
    | comparePermList (_ :: _, []) = GREATER
    | comparePermList (p :: ps, q :: qs) =
        case comparePerm (p, q) of
          EQUAL => comparePermList (ps, qs)
        | ord => ord

  fun comparePres (Artin, Artin) = EQUAL
    | comparePres (Artin, Bkl) = LESS
    | comparePres (Bkl, Artin) = GREATER
    | comparePres (Bkl, Bkl) = EQUAL

  fun compareBraid (a : braid, b : braid) : order =
    case Int.compare (#strands a, #strands b) of
      EQUAL =>
        (case comparePres (#pres a, #pres b) of
           EQUAL =>
             (case Int.compare (#inf a, #inf b) of
                EQUAL => comparePermList (#factors a, #factors b)
              | ord => ord)
         | ord => ord)
    | ord => ord

  structure PermSet = OrdSetFn (struct
    type ord_key = Perm.t
    val compare = comparePerm
  end)

  structure PairMap = OrdMapFn (struct
    type ord_key = int * int
    fun compare ((a1, b1), (a2, b2)) =
      case Int.compare (a1, a2) of
        EQUAL => Int.compare (b1, b2)
      | ord => ord
  end)

  structure BraidMap = OrdMapFn (struct
    type ord_key = braid
    val compare = compareBraid
  end)

  structure BraidSet = OrdSetFn (struct
    type ord_key = braid
    val compare = compareBraid
  end)

  (* ---- Permutation and Garside structure operations ---- *)

  fun transposition (n : int, i : int, j : int) : Perm.t =
    Perm.fromImages (Vector.tabulate (n, fn k =>
      let val pt = k + 1
      in if pt = i then j else if pt = j then i else pt end))

  fun artinDelta (n : int) : Perm.t =
    Perm.fromImages (Vector.tabulate (n, fn k => n - k))

  fun bklDelta (n : int) : Perm.t =
    Perm.fromImages (Vector.tabulate (n, fn k => if k + 1 = n then 1 else k + 2))

  (* Artin left GCD of two permutations in S_n under right-action compose.
     Left divisor s_i of p iff i^p > (i+1)^p. *)
  fun artinLeftGcd (n : int) (x : Perm.t, y : Perm.t) : Perm.t =
    let
      val xv = Perm.toImages x
      val yv = Perm.toImages y
      val xa = Array.tabulate (n, fn i => Vector.sub (xv, i))
      val ya = Array.tabulate (n, fn i => Vector.sub (yv, i))
      val mInv = Array.tabulate (n, fn i => i + 1)

      fun isCommonDescent i =
        i >= 0 andalso i < n - 1
        andalso Array.sub (xa, i) > Array.sub (xa, i + 1)
        andalso Array.sub (ya, i) > Array.sub (ya, i + 1)

      fun initStack (i, stk) =
        if i >= n - 1 then stk
        else if isCommonDescent i then initStack (i + 1, i :: stk)
        else initStack (i + 1, stk)

      fun swap (arr, i, j) =
        let
          val t = Array.sub (arr, i)
        in
          Array.update (arr, i, Array.sub (arr, j));
          Array.update (arr, j, t)
        end

      fun go [] = ()
        | go (i :: rest) =
            if not (isCommonDescent i) then go rest
            else
              let
                val () = swap (xa, i, i + 1)
                val () = swap (ya, i, i + 1)
                val () = swap (mInv, i, i + 1)
                val s1 = if i > 0 andalso isCommonDescent (i - 1) then (i - 1) :: rest else rest
                val s2 = if i + 1 < n - 1 andalso isCommonDescent (i + 1) then (i + 1) :: s1 else s1
              in
                go s2
              end

      val () = go (initStack (0, []))
    in
      Perm.inv (Perm.fromImages (Vector.tabulate (n, fn i => Array.sub (mInv, i))))
    end

  fun artinRightGcd (n : int) (x : Perm.t, y : Perm.t) : Perm.t =
    Perm.inv (artinLeftGcd n (Perm.inv x, Perm.inv y))

  (* Artin simple to reduced positive Artin word (1-based generator indices). *)
  fun artinSimpleToWord (n : int) (p : Perm.t) : int list =
    let
      val pv = Perm.toImages p
      val a = Array.tabulate (n, fn i => Vector.sub (pv, i))
      fun findDescent i =
        if i >= n - 1 then NONE
        else if Array.sub (a, i) > Array.sub (a, i + 1) then SOME i
        else findDescent (i + 1)
      fun go acc =
        case findDescent 0 of
          NONE => List.rev acc
        | SOME i =>
            let
              val t = Array.sub (a, i)
              val () = Array.update (a, i, Array.sub (a, i + 1))
              val () = Array.update (a, i + 1, t)
            in
              go ((i + 1) :: acc)
            end
    in
      go []
    end

  (* BKL left & right GCD = partition meet in the non-crossing partition lattice NC(n). *)
  fun bklGcd (n : int) (x : Perm.t, y : Perm.t) : Perm.t =
    let
      fun blockIds p =
        let
          val arr = Array.array (n, 0)
          val cycs = Perm.cycles p
          fun fill (_, []) = ()
            | fill (cid, cyc :: rest) =
                (List.app (fn pt => Array.update (arr, pt - 1, cid)) cyc;
                 fill (cid + 1, rest))
          val () = fill (0, cycs)
        in
          arr
        end
      val bx = blockIds x
      val by = blockIds y
      fun groupPts (pt, mp) =
        if pt > n then mp
        else
          let
            val key = (Array.sub (bx, pt - 1), Array.sub (by, pt - 1))
            val cur = case PairMap.find (mp, key) of SOME xs => xs | NONE => []
          in
            groupPts (pt + 1, PairMap.insert (mp, key, pt :: cur))
          end
      val groups = groupPts (1, PairMap.empty)
      val img = Array.tabulate (n, fn i => i + 1)
      fun applyBlock revPts =
        case List.rev revPts of
          [] => ()
        | [_] => ()
        | first :: rest =>
            let
              fun link (prev, []) = Array.update (img, prev - 1, first)
                | link (prev, nxt :: rs) =
                    (Array.update (img, prev - 1, nxt); link (nxt, rs))
            in
              link (first, rest)
            end
      val () = PairMap.app applyBlock groups
    in
      Perm.fromImages (Vector.tabulate (n, fn i => Array.sub (img, i)))
    end

  (* BKL band generator a_{i, j} (1 <= i < j <= n) as signed Artin word:
     (sigma_{j-1} ... sigma_{i+1}) * sigma_i * (sigma_{i+1}^-1 ... sigma_{j-1}^-1). *)
  fun bklBandToArtin (i : int, j : int) : int list =
    let
      fun down (k, acc) =
        if k <= i then acc
        else down (k - 1, k :: acc)
      fun up (k, acc) =
        if k >= j then acc
        else up (k + 1, (~k) :: acc)
      val prefix = List.rev (down (j - 1, []))
      val suffix = List.rev (up (i + 1, []))
    in
      prefix @ (i :: suffix)
    end

  (* BKL simple to signed Artin word:
     each ascending cycle (i_1 < i_2 < ... < i_k) = a_{i_{k-1}, i_k} ... a_{i_1, i_2}. *)
  fun bklSimpleToWord (p : Perm.t) : int list =
    let
      val cycs = Perm.cycles p
      fun cycleToBands (cyc : int list) : int list =
        case cyc of
          [] => []
        | [_] => []
        | _ =>
            let
              fun pairs ([], acc) = acc
                | pairs ([_], acc) = acc
                | pairs (a :: (rest as b :: _), acc) =
                    pairs (rest, bklBandToArtin (a, b) :: acc)
            in
              List.concat (pairs (cyc, []))
            end
    in
      List.concat (List.map cycleToBands cycs)
    end

  type garside_ops = {
    n : int,
    pres : presentation,
    idPerm : Perm.t,
    delta : Perm.t,
    period : int,
    deltaPows : Perm.t vector,
    deltaInvPows : Perm.t vector,
    tauPow : int * Perm.t -> Perm.t,
    leftComp : Perm.t -> Perm.t,
    rightComp : Perm.t -> Perm.t,
    leftGcd : Perm.t * Perm.t -> Perm.t,
    rightGcd : Perm.t * Perm.t -> Perm.t,
    leftLcm : Perm.t * Perm.t -> Perm.t,
    simpleToArtin : Perm.t -> int list,
    atoms : Perm.t list
  }

  fun makeOps (g : t) : garside_ops =
    let
      val n = #strands g
      val pres = #pres g
      val idP = Perm.identity n
      val (del, per, lGcd, rGcd, sToArt, atms) =
        case pres of
          Artin =>
            let
              val d = artinDelta n
              val ats = List.tabulate (n - 1, fn i => transposition (n, i + 1, i + 2))
            in
              (d, 2, artinLeftGcd n, artinRightGcd n, artinSimpleToWord n, ats)
            end
        | Bkl =>
            let
              val d = bklDelta n
              fun allTrans (i, j, acc) =
                if i >= n then List.rev acc
                else if j > n then allTrans (i + 1, i + 2, acc)
                else allTrans (i, j + 1, transposition (n, i, j) :: acc)
              val bg = bklGcd n
            in
              (d, n, bg, bg, bklSimpleToWord, allTrans (1, 2, []))
            end

      val delPows =
        Vector.tabulate (per, fn k => Perm.pow (del, IntInf.fromInt k))
      val delInvPows =
        Vector.tabulate (per, fn k => Perm.inv (Vector.sub (delPows, k)))

      fun modPos (k : int, m : int) : int =
        let val r = k mod m
        in if r < 0 then r + m else r end

      (* tau^k(p) = delta^-k * p * delta^k *)
      fun tauPow (k : int, p : Perm.t) : Perm.t =
        let
          val r = modPos (k, per)
        in
          if r = 0 then p
          else
            let
              val dk = Vector.sub (delPows, r)
              val dInvK = Vector.sub (delInvPows, r)
            in
              Perm.compose (Perm.compose (dInvK, p), dk)
            end
        end

      (* leftComp(p) * p = delta => leftComp(p) = delta * p^-1 *)
      fun leftComp (p : Perm.t) : Perm.t =
        Perm.compose (del, Perm.inv p)

      (* p * rightComp(p) = delta => rightComp(p) = p^-1 * delta *)
      fun rightComp (p : Perm.t) : Perm.t =
        Perm.compose (Perm.inv p, del)

      (* X \/L Y = leftComp (rightGcd (rightComp X, rightComp Y)) *)
      fun leftLcm (x : Perm.t, y : Perm.t) : Perm.t =
        leftComp (rGcd (rightComp x, rightComp y))
    in
      {
        n = n,
        pres = pres,
        idPerm = idP,
        delta = del,
        period = per,
        deltaPows = delPows,
        deltaInvPows = delInvPows,
        tauPow = tauPow,
        leftComp = leftComp,
        rightComp = rightComp,
        leftGcd = lGcd,
        rightGcd = rGcd,
        leftLcm = leftLcm,
        simpleToArtin = sToArt,
        atoms = atms
      }
    end

  fun checkBraid (oper : string, g : t, b : braid) : unit =
    if #strands b <> #strands g orelse #pres b <> #pres g then
      E.raiseError
        (E.Domain, oper,
         "braid does not belong to the specified braid group")
    else ()

  fun makeBraid (ops : garside_ops, inf : int, factors : Perm.t list) : braid =
    {strands = #n ops, pres = #pres ops, inf = inf, factors = factors}

  (* ---- Core Garside left-greedy normal form arithmetic ---- *)

  fun leftWeightPair (ops : garside_ops) (a : Perm.t, b : Perm.t) : Perm.t * Perm.t =
    let
      val d = #leftGcd ops (#rightComp ops a, b)
    in
      if d = #idPerm ops then (a, b)
      else (Perm.compose (a, d), Perm.compose (Perm.inv d, b))
    end

  (* Multiply canonical left-greedy factors fs on the LEFT by a single simple s.
     Returns (dInf, fs') with s * prod(fs) = Delta^dInf * prod(fs') and dInf in {0, 1}. *)
  fun mulSimpleLeft (ops : garside_ops) (s : Perm.t, fs : Perm.t list) : int * Perm.t list =
    let
      val idP = #idPerm ops
      val del = #delta ops
      fun pass (cur : Perm.t, []) =
            if cur = idP then [] else [cur]
        | pass (cur, f :: rest) =
            let
              val (g0, f') = leftWeightPair ops (cur, f)
            in
              if f' = idP then g0 :: rest
              else g0 :: pass (f', rest)
            end
    in
      if s = idP then (0, fs)
      else if s = del then (1, fs)
      else
        case pass (s, fs) of
          [] => (0, [])
        | g0 :: rest =>
            if g0 = del then (1, rest)
            else (0, g0 :: rest)
    end

  (* Normalize Delta^p1 * prod(leftFs) * Delta^shift0 * prod(rightFs) where rightFs is left-weighted. *)
  fun mulFactorsLeft
      (ops : garside_ops)
      (p1 : int, shift0 : int, leftFs : Perm.t list, rightFs : Perm.t list) : braid =
    let
      val (shift', fs') =
        List.foldr
          (fn (f, (sh, fsAcc)) =>
            let
              val s = #tauPow ops (sh, f)
              val (d, fsNext) = mulSimpleLeft ops (s, fsAcc)
            in
              (sh + d, fsNext)
            end)
          (shift0, rightFs)
          leftFs
    in
      makeBraid (ops, p1 + shift', fs')
    end

  fun mulOps (ops : garside_ops) (a : braid, b : braid) : braid =
    mulFactorsLeft ops (#inf a, #inf b, #factors a, #factors b)

  (* Exact closed-form O(r) inversion: result is already in canonical left-greedy normal form. *)
  fun invOps (ops : garside_ops) (a : braid) : braid =
    let
      val p = #inf a
      val fs = #factors a
      val r = List.length fs
      val newInf = ~(p + r)
      fun build ([], _, acc) = acc
        | build (f :: rest, idx, acc) =
            (* f is f_idx (1-based from left, so in reversed output it lands at j = r + 1 - idx
               with tau exponent -(p + r - j) = -(p + idx - 1)). *)
            let
              val g = #tauPow ops (~(p + idx - 1), #leftComp ops f)
            in
              build (rest, idx + 1, g :: acc)
            end
    in
      makeBraid (ops, newInf, build (fs, 1, []))
    end

  fun simpleBraid (ops : garside_ops, s : Perm.t) : braid =
    if s = #idPerm ops then makeBraid (ops, 0, [])
    else if s = #delta ops then makeBraid (ops, 1, [])
    else makeBraid (ops, 0, [s])

  fun conjugateOps (ops : garside_ops) (a : braid, c : braid) : braid =
    mulOps ops (mulOps ops (invOps ops c, a), c)

  (* ---- Public constructors and normal forms ---- *)

  fun make (n : int, pres : presentation) : t =
    if n < 2 then
      E.raiseError
        (E.Domain, "BraidGroup.make",
         "number of strands must be >= 2, got " ^ Int.toString n)
    else
      {strands = n, pres = pres}

  fun strands (g : t) : int = #strands g

  fun presentationKind (g : t) : presentation = #pres g

  fun identity (g : t) : braid =
    {strands = #strands g, pres = #pres g, inf = 0, factors = []}

  fun fundamentalElement (g : t) : braid =
    {strands = #strands g, pres = #pres g, inf = 1, factors = []}

  fun artinGenerator (g : t, i : int) : braid =
    let
      val n = #strands g
    in
      if i < 1 orelse i >= n then
        E.raiseError
          (E.Domain, "BraidGroup.artinGenerator",
           "Artin generator index " ^ Int.toString i
           ^ " out of range 1.." ^ Int.toString (n - 1))
      else
        let
          val ops = makeOps g
        in
          simpleBraid (ops, transposition (n, i, i + 1))
        end
    end

  fun artinGenerators (g : t) : braid list =
    let
      val ops = makeOps g
      val n = #strands g
    in
      List.tabulate (n - 1, fn i => simpleBraid (ops, transposition (n, i + 1, i + 2)))
    end

  fun fromArtinList (ops : garside_ops) (letters : int list) : braid =
    let
      val n = #n ops
      fun genBraid x =
        if x = 0 orelse x <= ~n orelse x >= n then
          E.raiseError
            (E.Domain, "BraidGroup.fromArtinWord",
             "Artin generator letter " ^ Int.toString x
             ^ " out of range [-" ^ Int.toString (n - 1) ^ ", "
             ^ Int.toString (n - 1) ^ "] \\ {0}")
        else if x > 0 then
          simpleBraid (ops, transposition (n, x, x + 1))
        else
          invOps ops (simpleBraid (ops, transposition (n, ~x, ~x + 1)))
      val idB = makeBraid (ops, 0, [])
    in
      List.foldl (fn (x, acc) => mulOps ops (acc, genBraid x)) idB letters
    end

  fun bklGenerator (g : t, i : int, j : int) : braid =
    let
      val n = #strands g
    in
      if i < 1 orelse j <= i orelse j > n then
        E.raiseError
          (E.Domain, "BraidGroup.bklGenerator",
           "BKL indices (" ^ Int.toString i ^ ", " ^ Int.toString j
           ^ ") must satisfy 1 <= i < j <= " ^ Int.toString n)
      else
        let
          val ops = makeOps g
        in
          case #pres g of
            Bkl => simpleBraid (ops, transposition (n, i, j))
          | Artin => fromArtinList ops (bklBandToArtin (i, j))
        end
    end

  fun fromArtinWord (g : t, word : int vector) : braid =
    fromArtinList (makeOps g) (Vector.foldr (op ::) [] word)

  fun freeReduceIntList (xs : int list) : int vector =
    let
      fun go ([], stk) = Vector.fromList (List.rev stk)
        | go (x :: rest, stk) =
            case stk of
              top :: sRest =>
                if top + x = 0 then go (rest, sRest)
                else go (rest, x :: stk)
            | [] => go (rest, [x])
    in
      go (xs, [])
    end

  fun toArtinWord (g : t, b : braid) : int vector =
    let
      val () = checkBraid ("BraidGroup.toArtinWord", g, b)
      val ops = makeOps g
      val delWord = #simpleToArtin ops (#delta ops)
      val delInvWord = List.rev (List.map (fn x => ~x) delWord)
      val p = #inf b
      fun repeatWord (_, 0, acc) = acc
        | repeatWord (w, k, acc) = repeatWord (w, k - 1, w @ acc)
      val prefix =
        if p > 0 then repeatWord (delWord, p, [])
        else if p < 0 then repeatWord (delInvWord, ~p, [])
        else []
      val factorWords = List.concat (List.map (#simpleToArtin ops) (#factors b))
    in
      freeReduceIntList (prefix @ factorWords)
    end

  fun leftNormalForm (g : t, b : braid) : garside_nf =
    let
      val () = checkBraid ("BraidGroup.leftNormalForm", g, b)
    in
      {infimum = #inf b, factors = #factors b}
    end

  fun rightWeightPair (ops : garside_ops) (a : Perm.t, b : Perm.t) : Perm.t * Perm.t =
    let
      val d = #rightGcd ops (a, #leftComp ops b)
    in
      if d = #idPerm ops then (a, b)
      else (Perm.compose (a, Perm.inv d), Perm.compose (d, b))
    end

  fun rightNormalForm (g : t, b : braid) : garside_nf =
    let
      val () = checkBraid ("BraidGroup.rightNormalForm", g, b)
      val ops = makeOps g
      val idP = #idPerm ops
      (* Insert simple s on the RIGHT of a right-weighted reversed list revAcc. *)
      fun insertRight (revAcc : Perm.t list, s : Perm.t) : Perm.t list =
        case revAcc of
          [] => if s = idP then [] else [s]
        | r :: rest =>
            let
              val (r', s') = rightWeightPair ops (r, s)
            in
              if r' = idP then s' :: rest
              else s' :: insertRight (rest, r')
            end
      val revFactors =
        List.foldl (fn (f, acc) => insertRight (acc, f)) [] (#factors b)
    in
      {infimum = #inf b, factors = List.rev revFactors}
    end

  fun infimum (g : t, b : braid) : int =
    (checkBraid ("BraidGroup.infimum", g, b); #inf b)

  fun canonicalLength (g : t, b : braid) : int =
    (checkBraid ("BraidGroup.canonicalLength", g, b); List.length (#factors b))

  fun supremum (g : t, b : braid) : int =
    (checkBraid ("BraidGroup.supremum", g, b); #inf b + List.length (#factors b))

  (* ---- Arithmetic and permutation projection ---- *)

  fun mul (g : t, a : braid, b : braid) : braid =
    (checkBraid ("BraidGroup.mul", g, a);
     checkBraid ("BraidGroup.mul", g, b);
     mulOps (makeOps g) (a, b))

  fun inv (g : t, a : braid) : braid =
    (checkBraid ("BraidGroup.inv", g, a);
     invOps (makeOps g) a)

  fun pow (g : t, a : braid, k : IntInf.int) : braid =
    let
      val () = checkBraid ("BraidGroup.pow", g, a)
      val ops = makeOps g
      val idB = makeBraid (ops, 0, [])
      val twoI = IntInf.fromInt 2
      fun go (base, exp, acc) =
        if exp = zeroI then acc
        else
          let
            val (q, r) = IntInf.quotRem (exp, twoI)
            val acc' = if r = oneI then mulOps ops (acc, base) else acc
          in
            if q = zeroI then acc'
            else go (mulOps ops (base, base), q, acc')
          end
    in
      if k = zeroI orelse a = idB then idB
      else if IntInf.< (k, zeroI) then go (invOps ops a, IntInf.~ k, idB)
      else go (a, k, idB)
    end

  fun conjugate (g : t, a : braid, b : braid) : braid =
    (checkBraid ("BraidGroup.conjugate", g, a);
     checkBraid ("BraidGroup.conjugate", g, b);
     conjugateOps (makeOps g) (a, b))

  fun commutator (g : t, a : braid, b : braid) : braid =
    let
      val () = checkBraid ("BraidGroup.commutator", g, a)
      val () = checkBraid ("BraidGroup.commutator", g, b)
      val ops = makeOps g
      val aInv = invOps ops a
      val bInv = invOps ops b
    in
      mulOps ops (mulOps ops (aInv, bInv), mulOps ops (a, b))
    end

  fun inducedPerm (g : t, b : braid) : Perm.t =
    let
      val () = checkBraid ("BraidGroup.inducedPerm", g, b)
      val ops = makeOps g
      val base = Perm.pow (#delta ops, IntInf.fromInt (#inf b))
    in
      List.foldl (fn (f, acc) => Perm.compose (acc, f)) base (#factors b)
    end

  fun isPure (g : t, b : braid) : bool =
    Perm.isIdentity (inducedPerm (g, b))

  fun formatBraid (g : t, b : braid) : string =
    let
      val w = toArtinWord (g, b)
      val len = Vector.length w
      fun fmtRun (gen, e) =
        let val nm = "s" ^ Int.toString gen
        in
          if e = 1 then nm
          else if e < 0 then nm ^ "^-" ^ Int.toString (~e)
          else nm ^ "^" ^ Int.toString e
        end
      fun go (i, curG, curE, acc) =
        if i >= len then
          if curG = 0 then List.rev acc
          else List.rev (fmtRun (curG, curE) :: acc)
        else
          let
            val x = Vector.sub (w, i)
            val gen = if x > 0 then x else ~x
            val sgn = if x > 0 then 1 else ~1
          in
            if curG = 0 then go (i + 1, gen, sgn, acc)
            else if curG = gen then go (i + 1, curG, curE + sgn, acc)
            else go (i + 1, gen, sgn, fmtRun (curG, curE) :: acc)
          end
    in
      if len = 0 then "1"
      else String.concatWith " * " (go (0, 0, 0, []))
    end

  fun groupCtx (g : t) : braid RC.group_ctx =
    let
      val idB = identity g
    in
      {
        name = "B_" ^ Int.toString (#strands g),
        isAbelian = #strands g <= 2,
        identity = idB,
        isIdentity = fn b => b = idB,
        equal = fn (a, b) => a = b,
        compare = compareBraid,
        toString = fn b => formatBraid (g, b),
        mul = fn (a, b) => mul (g, a, b),
        inv = fn a => inv (g, a),
        pow = fn (a, k) => pow (g, a, k),
        orderOpt = NONE,
        randomOpt = NONE
      }
    end

  (* ---- Cycling, decycling, and Gebhardt Ultra-Summit Sets ---- *)

  fun cyclingOps (ops : garside_ops) (b : braid) : braid * Perm.t * braid =
    case #factors b of
      [] => (b, #idPerm ops, makeBraid (ops, 0, []))
    | f1 :: rest =>
        let
          val p = #inf b
          val cPerm = #tauPow ops (~p, f1)
          val cBraid = simpleBraid (ops, cPerm)
          (* cycled = Delta^p * f2 * ... * fr * cPerm *)
          val cycled = mulFactorsLeft ops (p, 0, rest @ [cPerm], [])
        in
          (cycled, cPerm, cBraid)
        end

  fun cycling (g : t, b : braid) : braid * braid =
    let
      val () = checkBraid ("BraidGroup.cycling", g, b)
      val (cycled, _, cBraid) = cyclingOps (makeOps g) b
    in
      (cycled, cBraid)
    end

  fun decyclingOps (ops : garside_ops) (b : braid) : braid * braid =
    case List.rev (#factors b) of
      [] => (b, makeBraid (ops, 0, []))
    | fr :: revInit =>
        let
          val p = #inf b
          val cBraid = invOps ops (simpleBraid (ops, fr))
          val front = #tauPow ops (p, fr)
          val (d, fs') = mulSimpleLeft ops (front, List.rev revInit)
        in
          (makeBraid (ops, p + d, fs'), cBraid)
        end

  fun decycling (g : t, b : braid) : braid * braid =
    (checkBraid ("BraidGroup.decycling", g, b);
     decyclingOps (makeOps g) b)

  (* Move b into its Ultra Summit Set USS(b), returning (x0, c0) with c0^-1 * b * c0 = x0. *)
  fun moveToUss (ops : garside_ops) (b : braid) : braid * braid =
    let
      val idB = makeBraid (ops, 0, [])

      (* Phase 1: maximize inf by repeated cycling *)
      fun maxInf (cur : braid, conj : braid, seen : BraidSet.set) : braid * braid =
        if List.null (#factors cur) then (cur, conj)
        else
          let
            val (nxt, _, cStep) = cyclingOps ops cur
            val conj' = mulOps ops (conj, cStep)
          in
            if #inf nxt > #inf cur then
              maxInf (nxt, conj', BraidSet.singleton nxt)
            else if BraidSet.member (seen, nxt) then
              (cur, conj)
            else
              maxInf (nxt, conj', BraidSet.add (seen, nxt))
          end

      (* Phase 2: minimize sup by repeated decycling *)
      fun minSup (cur : braid, conj : braid, seen : BraidSet.set) : braid * braid =
        if List.null (#factors cur) then (cur, conj)
        else
          let
            val (nxt, cStep) = decyclingOps ops cur
            val conj' = mulOps ops (conj, cStep)
            val supCur = #inf cur + List.length (#factors cur)
            val supNxt = #inf nxt + List.length (#factors nxt)
          in
            if supNxt < supCur then
              minSup (nxt, conj', BraidSet.singleton nxt)
            else if BraidSet.member (seen, nxt) then
              (cur, conj)
            else
              minSup (nxt, conj', BraidSet.add (seen, nxt))
          end

      (* Phase 3: enter a periodic cycling orbit inside SSS(b) -> USS(b) *)
      fun enterPeriodic (cur : braid, conj : braid, seen : BraidSet.set) : braid * braid =
        if List.null (#factors cur) then (cur, conj)
        else if BraidSet.member (seen, cur) then (cur, conj)
        else
          let
            val (nxt, _, cStep) = cyclingOps ops cur
          in
            enterPeriodic (nxt, mulOps ops (conj, cStep), BraidSet.add (seen, cur))
          end

      val (b1, c1) = maxInf (b, idB, BraidSet.singleton b)
      val (b2, c2) = minSup (b1, c1, BraidSet.singleton b1)
    in
      enterPeriodic (b2, c2, BraidSet.empty)
    end

  (* Franco-Gonzalez-Meneses SSS closure:
     given x in SSS(b) and simple s0, compute the unique minimal simple s >=L s0
     such that s^-1 * x * s in SSS(b). *)
  fun sssClosure (ops : garside_ops) (x : braid, xInv : braid, s0 : Perm.t) : Perm.t =
    let
      val del = #delta ops
      val lLcm = #leftLcm ops
      val tauP = #tauPow ops

      (* infReq(y, s): unique minimal simple u such that
         tau^{inf y}(s) <=L f_1 ... f_r * s iff u <=L s. *)
      fun infReq (y : braid, s : Perm.t) : Perm.t =
        let
          val u0 = tauP (#inf y, s)
          fun step (f, u) = Perm.compose (Perm.inv f, lLcm (u, f))
        in
          List.foldl step u0 (#factors y)
        end

      fun fixpt (s : Perm.t) : Perm.t =
        if s = del then del
        else
          let
            val w1 = infReq (x, s)
            val w2 = infReq (xInv, s)
            val s' = lLcm (lLcm (s, w1), w2)
          in
            if s' = s then s else fixpt s'
          end
    in
      fixpt s0
    end

  (* Cycling orbit of x in USS(b): returns vector of cycling conjugators [iota(x_0), ..., iota(x_{m-1})]. *)
  fun cyclingOrbitIotas (ops : garside_ops) (x : braid) : Perm.t vector =
    let
      fun go (cur, acc) =
        let
          val (nxt, iotaCur, _) = cyclingOps ops cur
          val acc' = iotaCur :: acc
        in
          if nxt = x then Vector.fromList (List.rev acc')
          else go (nxt, acc')
        end
    in
      if List.null (#factors x) then Vector.fromList []
      else go (x, [])
    end

  (* Iterated transport phi^m(s) along the m-step cycling orbit of x in USS(b).
     Returns (s_next, y_0) where y_0 = s^-1 * x * s and s_next = phi^m(s). *)
  fun transportCycle (ops : garside_ops) (x : braid, iotas : Perm.t vector, s : Perm.t) : Perm.t =
    let
      val m = Vector.length iotas
      val y0 = conjugateOps ops (x, simpleBraid (ops, s))
      fun step (k, curS, curY) =
        if k >= m then curS
        else
          let
            val (nxtY, iotaY, _) = cyclingOps ops curY
            val iotaX = Vector.sub (iotas, k)
            (* phi_x(s) = iota(x)^-1 * s * iota(y), guaranteed simple by Gebhardt Prop. 2.7 *)
            val nxtS = Perm.compose (Perm.compose (Perm.inv iotaX, curS), iotaY)
          in
            step (k + 1, nxtS, nxtY)
          end
    in
      step (0, s, y0)
    end

  (* Test whether s in C_x^SSS is periodic under phi^m (iff s^-1 * x * s in USS(b)),
     returning (isPeriodic, cycleElements). *)
  fun transportOrbitInfo (ops : garside_ops) (x : braid, iotas : Perm.t vector, s0 : Perm.t) : bool * Perm.t list =
    let
      fun go (cur : Perm.t, revTrail : Perm.t list, seen : PermSet.set) =
        let
          val nxt = transportCycle ops (x, iotas, cur)
        in
          if nxt = s0 then (true, s0 :: revTrail)
          else if PermSet.member (seen, nxt) then
            let
              fun takeUntil ([], acc) = acc
                | takeUntil (z :: zs, acc) =
                    if z = nxt then z :: acc
                    else takeUntil (zs, z :: acc)
            in
              (false, takeUntil (revTrail, []))
            end
          else
            go (nxt, nxt :: revTrail, PermSet.add (seen, nxt))
        end
    in
      if s0 = #delta ops then (true, [s0])
      else go (s0, [s0], PermSet.singleton s0)
    end

  fun isLeftDiv (ops : garside_ops) (a : Perm.t, b : Perm.t) : bool =
    #leftGcd ops (a, b) = a

  (* Minimal non-trivial simple elements s in [1, Delta] with s^-1 * x * s in USS(b). *)
  fun minimalUssConjugators (ops : garside_ops) (x : braid) : Perm.t list =
    let
      val del = #delta ops
      val idP = #idPerm ops
      val atoms = #atoms ops
      val lLcm = #leftLcm ops
      val tauP = #tauPow ops
    in
      if List.null (#factors x) then
        (* r = 0: x = Delta^p; s^-1 * Delta^p * s = Delta^p iff tau^p(s) = s. *)
        let
          val p = #inf x
          fun closeTau s =
            let val s' = lLcm (s, tauP (p, s))
            in if s' = s then s else closeTau s' end
          val raw = List.map closeTau atoms
          val uniq = PermSet.toList (PermSet.fromList raw)
          fun isMin s =
            not (List.exists (fn other => other <> s andalso isLeftDiv ops (other, s)) uniq)
        in
          List.filter isMin uniq
        end
      else
        let
          val xInv = invOps ops x
          val iotas = cyclingOrbitIotas ops x
          val initSeeds = List.map (fn u => sssClosure ops (x, xInv, u)) atoms
          val (initQ, initVis) =
            List.foldl
              (fn (s, (q, vis)) =>
                if PermSet.member (vis, s) then (q, vis)
                else (Queue.enqueue (q, s), PermSet.add (vis, s)))
              (Queue.empty, PermSet.empty)
              initSeeds

          fun search (q, vis, cands) =
            case Queue.dequeue q of
              NONE => cands
            | SOME (s, q1) =>
                if List.exists (fn c => c <> s andalso isLeftDiv ops (c, s)) cands then
                  search (q1, vis, cands)
                else
                  let
                    val (isPer, cycElts) = transportOrbitInfo ops (x, iotas, s)
                  in
                    if isPer then
                      let
                        val cands' =
                          if List.exists (fn c => c = s) cands then cands
                          else s :: cands
                      in
                        search (q1, vis, cands')
                      end
                    else
                      let
                        (* Every element in the periodic tail of the orbit is in S_USS *)
                        val cands1 =
                          List.foldl
                            (fn (ce, cs) =>
                              if ce = idP orelse List.exists (fn c => c = ce) cs then cs
                              else ce :: cs)
                            cands
                            cycElts
                        (* Expand s by atoms a where s * a is simple, i.e., a <=L rightComp(s) *)
                        val rc = #rightComp ops s
                        val (q2, vis2) =
                          List.foldl
                            (fn (a, (qa, va)) =>
                              if isLeftDiv ops (a, rc) then
                                let
                                  val sa = Perm.compose (s, a)
                                  val s' = sssClosure ops (x, xInv, sa)
                                in
                                  if PermSet.member (va, s') then (qa, va)
                                  else (Queue.enqueue (qa, s'), PermSet.add (va, s'))
                                end
                              else (qa, va))
                            (q1, vis)
                            atoms
                      in
                        search (q2, vis2, cands1)
                      end
                  end

          val allCands =
            PermSet.toList (PermSet.fromList (search (initQ, initVis, [])))
          fun isMin s =
            s <> idP
            andalso not (List.exists (fn other => other <> s andalso isLeftDiv ops (other, s)) allCands)
        in
          List.filter isMin allCands
        end
    end

  (* Explore USS(x0) with optional early target search and optional edge recording. *)
  fun exploreUss
      (bdg : budget,
       ops : garside_ops,
       x0 : braid,
       targetOpt : braid option,
       recordLoops : bool)
      : (braid option * braid BraidMap.map * braid list, int) E.decision =
    let
      val maxNodes = #maxBacktrackNodes bdg
      val maxIters = #maxIters (#math bdg)
      val idB = makeBraid (ops, 0, [])
    in
      if maxNodes < 1 then
        E.Undetermined {reason = "maxBacktrackNodes budget < 1", partial = 0}
      else if targetOpt = SOME x0 then
        E.Decided (SOME idB, BraidMap.singleton (x0, idB), [])
      else
        let
          fun bfs (q, visited, loops, steps) =
            case Queue.dequeue q of
              NONE => E.Decided (NONE, visited, loops)
            | SOME (cur, q1) =>
                if steps > maxIters then
                  E.Undetermined
                    {reason = "ultra-summit search exceeded maxIters budget",
                     partial = BraidMap.size visited}
                else
                  let
                    val pathCur = BraidMap.lookup (visited, cur)
                    val mins = minimalUssConjugators ops cur
                    fun processEdges ([], qa, va, la, st) = bfs (qa, va, la, st)
                      | processEdges (s :: rest, qa, va, la, st) =
                          let
                            val sBraid = simpleBraid (ops, s)
                            val nxt = conjugateOps ops (cur, sBraid)
                            val pathVia = mulOps ops (pathCur, sBraid)
                          in
                            case BraidMap.find (va, nxt) of
                              SOME pathNxt =>
                                let
                                  val la' =
                                    if recordLoops then
                                      let
                                        val h = mulOps ops (pathVia, invOps ops pathNxt)
                                      in
                                        if h = idB then la else h :: la
                                      end
                                    else la
                                in
                                  processEdges (rest, qa, va, la', st + 1)
                                end
                            | NONE =>
                                if targetOpt = SOME nxt then
                                  E.Decided (SOME pathVia, BraidMap.insert (va, nxt, pathVia), la)
                                else if BraidMap.size va + 1 > maxNodes then
                                  E.Undetermined
                                    {reason = "ultra-summit set exceeded maxBacktrackNodes budget",
                                     partial = BraidMap.size va}
                                else
                                  processEdges
                                    (rest,
                                     Queue.enqueue (qa, nxt),
                                     BraidMap.insert (va, nxt, pathVia),
                                     la,
                                     st + 1)
                          end
                  in
                    processEdges (mins, q1, visited, loops, steps + 1)
                  end
        in
          bfs (Queue.enqueue (Queue.empty, x0), BraidMap.singleton (x0, idB), [], 0)
        end
    end

  fun ultraSummitSet (bdg : budget) (g : t, b : braid) : (braid list, int) E.decision =
    let
      val () = checkBraid ("BraidGroup.ultraSummitSet", g, b)
      val ops = makeOps g
      val (x0, _) = moveToUss ops b
    in
      case exploreUss (bdg, ops, x0, NONE, false) of
        E.Undetermined u => E.Undetermined u
      | E.Decided (_, visited, _) => E.Decided (BraidMap.keys visited)
    end

  fun sortedCycleType (p : Perm.t) : int list =
    ListSort.sort Int.compare (List.map List.length (Perm.cycles p))

  fun artinExponentSum (g : t, b : braid) : int =
    let
      val w = toArtinWord (g, b)
    in
      Vector.foldl (fn (x, acc) => if x > 0 then acc + 1 else acc - 1) 0 w
    end

  fun isConjugate (bdg : budget) (g : t, u : braid, v : braid) : (braid option, int) E.decision =
    let
      val () = checkBraid ("BraidGroup.isConjugate", g, u)
      val () = checkBraid ("BraidGroup.isConjugate", g, v)
      val ops = makeOps g
    in
      if u = v then
        E.Decided (SOME (identity g))
      else if artinExponentSum (g, u) <> artinExponentSum (g, v) then
        E.Decided NONE
      else if sortedCycleType (inducedPerm (g, u)) <> sortedCycleType (inducedPerm (g, v)) then
        E.Decided NONE
      else
        let
          val (x0, cu) = moveToUss ops u
          val (y0, cv) = moveToUss ops v
          val supX = #inf x0 + List.length (#factors x0)
          val supY = #inf y0 + List.length (#factors y0)
        in
          if #inf x0 <> #inf y0 orelse supX <> supY then
            E.Decided NONE
          else
            case exploreUss (bdg, ops, x0, SOME y0, false) of
              E.Undetermined uRes => E.Undetermined uRes
            | E.Decided (NONE, _, _) => E.Decided NONE
            | E.Decided (SOME cPath, _, _) =>
                (* c = cu * cPath * cv^-1 satisfies c^-1 * u * c = v *)
                let
                  val c = mulOps ops (mulOps ops (cu, cPath), invOps ops cv)
                in
                  E.Decided (SOME c)
                end
        end
    end

  fun centralizer (bdg : budget) (g : t, b : braid) : (braid list, int) E.decision =
    let
      val () = checkBraid ("BraidGroup.centralizer", g, b)
      val ops = makeOps g
      val (x0, c0) = moveToUss ops b
    in
      case exploreUss (bdg, ops, x0, NONE, true) of
        E.Undetermined u => E.Undetermined u
      | E.Decided (_, _, loops) =>
          let
            val c0Inv = invOps ops c0
            val idB = identity g
            val conjGens =
              List.map (fn h => mulOps ops (mulOps ops (c0, h), c0Inv)) loops
            val uniqGens =
              BraidSet.toList
                (List.foldl
                  (fn (gen, s) => if gen = idB then s else BraidSet.add (s, gen))
                  BraidSet.empty
                  conjGens)
          in
            E.Decided uniqGens
          end
    end

  (* ---- Sparse Laurent polynomial rings Z[t, t^-1] and Z[q^+-1, t^+-1] ---- *)

  fun lpAdd (xs : laurent_poly, ys : laurent_poly) : laurent_poly =
    case (xs, ys) of
      ([], _) => ys
    | (_, []) => xs
    | ((e1, c1) :: r1, (e2, c2) :: r2) =>
        if e1 < e2 then (e1, c1) :: lpAdd (r1, ys)
        else if e1 > e2 then (e2, c2) :: lpAdd (xs, r2)
        else
          let val s = IntInf.+ (c1, c2)
          in if s = zeroI then lpAdd (r1, r2) else (e1, s) :: lpAdd (r1, r2) end

  fun lpNeg (xs : laurent_poly) : laurent_poly =
    List.map (fn (e, c) => (e, IntInf.~ c)) xs

  fun lpSub (xs : laurent_poly, ys : laurent_poly) : laurent_poly =
    lpAdd (xs, lpNeg ys)

  fun lpScaleTerm ((e, c) : int * IntInf.int, ys : laurent_poly) : laurent_poly =
    if c = zeroI then []
    else List.map (fn (ey, cy) => (e + ey, IntInf.* (c, cy))) ys

  fun lpMul (xs : laurent_poly, ys : laurent_poly) : laurent_poly =
    case (xs, ys) of
      ([], _) => []
    | (_, []) => []
    | _ => List.foldl (fn (term, acc) => lpAdd (acc, lpScaleTerm (term, ys))) [] xs

  fun lpCompare (xs : laurent_poly, ys : laurent_poly) : order =
    case (xs, ys) of
      ([], []) => EQUAL
    | ([], _ :: _) => LESS
    | (_ :: _, []) => GREATER
    | ((e1, c1) :: r1, (e2, c2) :: r2) =>
        (case Int.compare (e1, e2) of
           EQUAL =>
             (case IntInf.compare (c1, c2) of
                EQUAL => lpCompare (r1, r2)
              | ord => ord)
         | ord => ord)

  val laurent1Ctx : laurent_poly RC.ring_ctx = {
    name = "Z[t, t^-1]",
    isCommutative = true,
    characteristic = zeroI,
    zero = [],
    one = [(0, oneI)],
    isZero = List.null,
    equal = fn (a, b) => a = b,
    compare = lpCompare,
    toString = fn _ => "laurent_poly",
    add = lpAdd,
    sub = lpSub,
    neg = lpNeg,
    mul = lpMul,
    fromInt = fn k => if k = zeroI then [] else [(0, k)],
    invOpt = fn
        [(e, c)] =>
          if c = oneI orelse c = negOneI then SOME [(~e, c)] else NONE
      | _ => NONE
  }

  fun compareQT ((q1, t1), (q2, t2)) : order =
    case Int.compare (q1, q2) of
      EQUAL => Int.compare (t1, t2)
    | ord => ord

  fun lp2Add (xs : laurent2_poly, ys : laurent2_poly) : laurent2_poly =
    case (xs, ys) of
      ([], _) => ys
    | (_, []) => xs
    | ((q1, t1, c1) :: r1, (q2, t2, c2) :: r2) =>
        (case compareQT ((q1, t1), (q2, t2)) of
           LESS => (q1, t1, c1) :: lp2Add (r1, ys)
         | GREATER => (q2, t2, c2) :: lp2Add (xs, r2)
         | EQUAL =>
             let val s = IntInf.+ (c1, c2)
             in if s = zeroI then lp2Add (r1, r2) else (q1, t1, s) :: lp2Add (r1, r2) end)

  fun lp2Neg (xs : laurent2_poly) : laurent2_poly =
    List.map (fn (q, t, c) => (q, t, IntInf.~ c)) xs

  fun lp2Sub (xs : laurent2_poly, ys : laurent2_poly) : laurent2_poly =
    lp2Add (xs, lp2Neg ys)

  fun lp2ScaleTerm ((q, t, c), ys : laurent2_poly) : laurent2_poly =
    if c = zeroI then []
    else List.map (fn (qy, ty, cy) => (q + qy, t + ty, IntInf.* (c, cy))) ys

  fun lp2Mul (xs : laurent2_poly, ys : laurent2_poly) : laurent2_poly =
    case (xs, ys) of
      ([], _) => []
    | (_, []) => []
    | _ => List.foldl (fn (term, acc) => lp2Add (acc, lp2ScaleTerm (term, ys))) [] xs

  fun lp2Compare (xs : laurent2_poly, ys : laurent2_poly) : order =
    case (xs, ys) of
      ([], []) => EQUAL
    | ([], _ :: _) => LESS
    | (_ :: _, []) => GREATER
    | ((q1, t1, c1) :: r1, (q2, t2, c2) :: r2) =>
        (case compareQT ((q1, t1), (q2, t2)) of
           EQUAL =>
             (case IntInf.compare (c1, c2) of
                EQUAL => lp2Compare (r1, r2)
              | ord => ord)
         | ord => ord)

  val laurent2Ctx : laurent2_poly RC.ring_ctx = {
    name = "Z[q^+-1, t^+-1]",
    isCommutative = true,
    characteristic = zeroI,
    zero = [],
    one = [(0, 0, oneI)],
    isZero = List.null,
    equal = fn (a, b) => a = b,
    compare = lp2Compare,
    toString = fn _ => "laurent2_poly",
    add = lp2Add,
    sub = lp2Sub,
    neg = lp2Neg,
    mul = lp2Mul,
    fromInt = fn k => if k = zeroI then [] else [(0, 0, k)],
    invOpt = fn
        [(q, t, c)] =>
          if c = oneI orelse c = negOneI then SOME [(~q, ~t, c)] else NONE
      | _ => NONE
  }

  (* ---- Burau representation (unreduced n x n and reduced (n-1) x (n-1)) ---- *)

  fun burauEval (reduced : bool) (ctx : 'a RC.ring_ctx) (n : int, w : int vector, tVal : 'a, tInv : 'a) : 'a MatCtx.mat =
    let
      val zero = #zero ctx
      val one = #one ctx
      val add = #add ctx
      val sub = #sub ctx
      val neg = #neg ctx
      val mulR = #mul ctx
      val oneMinusT = sub (one, tVal)
      val oneMinusTInv = sub (one, tInv)
      val negT = neg tVal
      val negTInv = neg tInv

      val dim = if reduced then n - 1 else n
      val rows =
        Array.tabulate (dim, fn r =>
          Array.tabulate (dim, fn c => if r = c then one else zero))

      (* Sparse right-multiplication of every row by generator matrix sigma_k or sigma_k^-1 *)
      fun applyUnreduced (x : int) : unit =
        let
          val k = if x > 0 then x - 1 else (~x) - 1
          val isPos = x > 0
          fun doRow r =
            if r >= dim then ()
            else
              let
                val row = Array.sub (rows, r)
                val a = Array.sub (row, k)
                val b = Array.sub (row, k + 1)
                val (a', b') =
                  if isPos then
                    (* [a, b] * [[1-t, t], [1, 0]] = [a*(1-t) + b, a*t] *)
                    (add (mulR (a, oneMinusT), b), mulR (a, tVal))
                  else
                    (* [a, b] * [[0, 1], [t^-1, 1-t^-1]] = [b*t^-1, a + b*(1-t^-1)] *)
                    (mulR (b, tInv), add (a, mulR (b, oneMinusTInv)))
                val () = Array.update (row, k, a')
                val () = Array.update (row, k + 1, b')
              in
                doRow (r + 1)
              end
        in
          doRow 0
        end

      fun applyReduced (x : int) : unit =
        let
          val k = if x > 0 then x - 1 else (~x) - 1
          val isPos = x > 0
          fun doRow r =
            if r >= dim then ()
            else
              let
                val row = Array.sub (rows, r)
                val cur = Array.sub (row, k)
                val left = if k > 0 then Array.sub (row, k - 1) else zero
                val right = if k + 1 < dim then Array.sub (row, k + 1) else zero
                val newVal =
                  if isPos then
                    (* v_k -> -t v_k, v_{k-1} -> v_{k-1} + t v_k, v_{k+1} -> v_k + v_{k+1} *)
                    let
                      val s1 = mulR (cur, negT)
                      val s2 = if k > 0 then add (s1, mulR (left, tVal)) else s1
                      val s3 = if k + 1 < dim then add (s2, right) else s2
                    in
                      s3
                    end
                  else
                    (* v_k -> -t^-1 v_k, v_{k-1} -> v_{k-1} + v_k, v_{k+1} -> t^-1 v_k + v_{k+1} *)
                    let
                      val s1 = mulR (cur, negTInv)
                      val s2 = if k > 0 then add (s1, left) else s1
                      val s3 = if k + 1 < dim then add (s2, mulR (right, tInv)) else s2
                    in
                      s3
                    end
                val () = Array.update (row, k, newVal)
              in
                doRow (r + 1)
              end
        in
          doRow 0
        end

      val wLen = Vector.length w
      fun applyAll i =
        if i >= wLen then ()
        else
          let val x = Vector.sub (w, i)
          in
            (if reduced then applyReduced x else applyUnreduced x);
            applyAll (i + 1)
          end
      val () = applyAll 0
    in
      Vector.tabulate (dim, fn r =>
        let val row = Array.sub (rows, r)
        in Vector.tabulate (dim, fn c => Array.sub (row, c)) end)
    end

  fun burauLaurent {reduced : bool} (g : t, b : braid) : laurent_poly MatCtx.mat =
    let
      val () = checkBraid ("BraidGroup.burauLaurent", g, b)
      val w = toArtinWord (g, b)
      val tVar : laurent_poly = [(1, oneI)]
      val tInv : laurent_poly = [(~1, oneI)]
    in
      burauEval reduced laurent1Ctx (#strands g, w, tVar, tInv)
    end

  fun burauAt {reduced : bool} (ctx : 'a RC.ring_ctx) (g : t, b : braid, tVal : 'a) : 'a MatCtx.mat =
    let
      val () = checkBraid ("BraidGroup.burauAt", g, b)
      val tInv =
        case #invOpt ctx tVal of
          SOME ti => ti
        | NONE =>
            E.raiseError
              (E.DivByZero, "BraidGroup.burauAt",
               "specialization parameter t is not invertible in target ring")
      val w = toArtinWord (g, b)
    in
      burauEval reduced ctx (#strands g, w, tVal, tInv)
    end

  (* ---- Faithful Lawrence-Krammer representation (Krammer 2002, dim = n*(n-1)/2) ---- *)

  fun lkEval (ctx : 'a RC.ring_ctx) (n : int, w : int vector, qVal : 'a, qInv : 'a, tVal : 'a, tInv : 'a) : 'a MatCtx.mat =
    let
      val zero = #zero ctx
      val one = #one ctx
      val add = #add ctx
      val sub = #sub ctx
      val mulR = #mul ctx

      val dim = (n * (n - 1)) div 2

      (* Map 1 <= i < j <= n to 0-based basis index in 0..dim-1 *)
      fun pairIdx (i : int, j : int) : int =
        ((i - 1) * (2 * n - i)) div 2 + (j - i - 1)

      val pairs =
        let
          fun build (i, j, acc) =
            if i >= n then Vector.fromList (List.rev acc)
            else if j > n then build (i + 1, i + 2, acc)
            else build (i, j + 1, (i, j) :: acc)
        in
          build (1, 2, [])
        end

      (* Precomputed scalar combinations *)
      val q2 = mulR (qVal, qVal)
      val qInv2 = mulR (qInv, qInv)
      val tq2 = mulR (tVal, q2)
      val tInvQInv2 = mulR (tInv, qInv2)
      val oneMinusQ = sub (one, qVal)
      val qMinusOne = sub (qVal, one)
      val qQMinus1 = mulR (qVal, qMinusOne)
      val tqQMinus1 = mulR (tVal, qQMinus1)
      val oneMinusQInv = sub (one, qInv)
      val qInv2MinusQInv = sub (qInv2, qInv)
      val tInvQInv2MinusQInv = mulR (tInv, qInv2MinusQInv)

      val rows =
        Array.tabulate (dim, fn r =>
          Array.tabulate (dim, fn c => if r = c then one else zero))

      fun addAt (arr : 'a array, idx : int, v : 'a) : unit =
        if #isZero ctx v then ()
        else Array.update (arr, idx, add (Array.sub (arr, idx), v))

      (* Sparse right-action of sigma_k or sigma_k^-1 on every row of rows *)
      fun applyGen (x : int) : unit =
        let
          val k = if x > 0 then x else ~x
          val isPos = x > 0
          val diagIdx = pairIdx (k, k + 1)

          fun doRow r =
            if r >= dim then ()
            else
              let
                val oldRow = Array.sub (rows, r)
                val newRow = Array.array (dim, zero)

                fun doCol m =
                  if m >= dim then ()
                  else
                    let
                      val v = Array.sub (oldRow, m)
                    in
                      if #isZero ctx v then doCol (m + 1)
                      else
                        let
                          val (i, j) = Vector.sub (pairs, m)
                          val () =
                            if isPos then
                              if i = k andalso j = k + 1 then
                                (* x_{k,k+1} * s_k = t*q^2 * x_{k,k+1} *)
                                addAt (newRow, diagIdx, mulR (v, tq2))
                              else if i = k andalso j > k + 1 then
                                (* x_{k,j} * s_k = (1-q) x_{k,j} + q x_{k+1,j} + t*q*(q-1) x_{k,k+1} *)
                                (addAt (newRow, m, mulR (v, oneMinusQ));
                                 addAt (newRow, pairIdx (k + 1, j), mulR (v, qVal));
                                 addAt (newRow, diagIdx, mulR (v, tqQMinus1)))
                              else if i = k + 1 then
                                (* x_{k+1,j} * s_k = x_{k,j} *)
                                addAt (newRow, pairIdx (k, j), v)
                              else if j = k then
                                (* x_{i,k} * s_k = (1-q) x_{i,k} + q x_{i,k+1} + q*(q-1) x_{k,k+1} *)
                                (addAt (newRow, m, mulR (v, oneMinusQ));
                                 addAt (newRow, pairIdx (i, k + 1), mulR (v, qVal));
                                 addAt (newRow, diagIdx, mulR (v, qQMinus1)))
                              else if j = k + 1 then
                                (* x_{i,k+1} * s_k = x_{i,k} *)
                                addAt (newRow, pairIdx (i, k), v)
                              else
                                addAt (newRow, m, v)
                            else
                              if i = k andalso j = k + 1 then
                                (* x_{k,k+1} * s_k^-1 = t^-1 * q^-2 * x_{k,k+1} *)
                                addAt (newRow, diagIdx, mulR (v, tInvQInv2))
                              else if i = k andalso j > k + 1 then
                                (* x_{k,j} * s_k^-1 = x_{k+1,j} *)
                                addAt (newRow, pairIdx (k + 1, j), v)
                              else if i = k + 1 then
                                (* x_{k+1,j} * s_k^-1 = q^-1 x_{k,j} + (1-q^-1) x_{k+1,j} + (q^-2-q^-1) x_{k,k+1} *)
                                (addAt (newRow, pairIdx (k, j), mulR (v, qInv));
                                 addAt (newRow, m, mulR (v, oneMinusQInv));
                                 addAt (newRow, diagIdx, mulR (v, qInv2MinusQInv)))
                              else if j = k then
                                (* x_{i,k} * s_k^-1 = x_{i,k+1} *)
                                addAt (newRow, pairIdx (i, k + 1), v)
                              else if j = k + 1 then
                                (* x_{i,k+1} * s_k^-1 = q^-1 x_{i,k} + (1-q^-1) x_{i,k+1} + t^-1*(q^-2-q^-1) x_{k,k+1} *)
                                (addAt (newRow, pairIdx (i, k), mulR (v, qInv));
                                 addAt (newRow, m, mulR (v, oneMinusQInv));
                                 addAt (newRow, diagIdx, mulR (v, tInvQInv2MinusQInv)))
                              else
                                addAt (newRow, m, v)
                        in
                          doCol (m + 1)
                        end
                    end

                val () = doCol 0
                val () = Array.update (rows, r, newRow)
              in
                doRow (r + 1)
              end
        in
          doRow 0
        end

      val wLen = Vector.length w
      fun applyAll i =
        if i >= wLen then ()
        else (applyGen (Vector.sub (w, i)); applyAll (i + 1))
      val () = applyAll 0
    in
      Vector.tabulate (dim, fn r =>
        let val row = Array.sub (rows, r)
        in Vector.tabulate (dim, fn c => Array.sub (row, c)) end)
    end

  fun lawrenceKrammerLaurent (g : t, b : braid) : laurent2_poly MatCtx.mat =
    let
      val () = checkBraid ("BraidGroup.lawrenceKrammerLaurent", g, b)
      val w = toArtinWord (g, b)
      val qVar : laurent2_poly = [(1, 0, oneI)]
      val qInv : laurent2_poly = [(~1, 0, oneI)]
      val tVar : laurent2_poly = [(0, 1, oneI)]
      val tInv : laurent2_poly = [(0, ~1, oneI)]
    in
      lkEval laurent2Ctx (#strands g, w, qVar, qInv, tVar, tInv)
    end

  fun lawrenceKrammerAt (ctx : 'a RC.ring_ctx) (g : t, b : braid, qVal : 'a, tVal : 'a) : 'a MatCtx.mat =
    let
      val () = checkBraid ("BraidGroup.lawrenceKrammerAt", g, b)
      val qInv =
        case #invOpt ctx qVal of
          SOME qi => qi
        | NONE =>
            E.raiseError
              (E.DivByZero, "BraidGroup.lawrenceKrammerAt",
               "specialization parameter q is not invertible in target ring")
      val tInv =
        case #invOpt ctx tVal of
          SOME ti => ti
        | NONE =>
            E.raiseError
              (E.DivByZero, "BraidGroup.lawrenceKrammerAt",
               "specialization parameter t is not invertible in target ring")
      val w = toArtinWord (g, b)
    in
      lkEval ctx (#strands g, w, qVal, qInv, tVal, tInv)
    end
end
