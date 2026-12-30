(* Coxeter groups (`H108`) with interoperable finitely presented (`FpCoxeter`),
   root-permutation (`PermCoxeter`), and Tits matrix reflection (`MatCoxeter`)
   realizations.

   Implements exact Tits shortlex-minimal reduced-word normal form and exchange
   reduction (for both finite and infinite Coxeter groups), length `l(w)`,
   left/right descents, strong Bruhat order via the Deodhar lifting property,
   Bruhat covers/descendants/intervals, parabolic subgroups and minimal coset /
   double-coset transversals, longest element `w_0`, Poincare polynomials,
   pure-functionally memoized Kazhdan-Lusztig `R`- and `P`-polynomials and
   `mu(x, y)` (zero `ref` caches), and links to `PermGroup`, `MatGroup`,
   `FpGroup`, and `BraidGroup`.

   Implements: COXETER_GROUP where type cartan_t = Cartan.t and type root_sys = RootSys.t and type root_datum = RootDatum.t and type perm_grp = PermGroup.t and type 'k mat_grp = 'k MatGroup.t and type fp_grp = FpGroup.t and type braid_grp = BraidGroup.t and type braid_elt = BraidGroup.braid *)
structure CoxeterGroup :>
  COXETER_GROUP
    where type cartan_t = Cartan.t
    and type root_sys = RootSys.t
    and type root_datum = RootDatum.t
    and type perm_grp = PermGroup.t
    and type 'k mat_grp = 'k MatGroup.t
    and type fp_grp = FpGroup.t
    and type braid_grp = BraidGroup.t
    and type braid_elt = BraidGroup.braid =
struct
  structure E = MathError
  structure Q = Rational

  type budget = {
    math : MathBudget.t,
    maxLieDim : int,
    maxRoots : int,
    maxWeylOrder : int,
    maxPbwDegree : int,
    maxWeightDim : int,
    maxKlLength : int,
    maxKmHeight : int
  }

  type cartan_t = Cartan.t
  type root_sys = RootSys.t
  type root_datum = RootDatum.t
  type perm_grp = PermGroup.t
  type 'k mat_grp = 'k MatGroup.t
  type fp_grp = FpGroup.t
  type braid_grp = BraidGroup.t
  type braid_elt = BraidGroup.braid

  type coxeter_word = int vector

  datatype realization =
      FpCoxeter
    | PermCoxeter
    | MatCoxeter

  (* Canonical element stored as shortlex-minimal reduced 1-based word *)
  type elt = int vector

  type cyc_val = RootSys.cyc_val

  (* Persistent AVL map for pure functional memoization and BFS sets *)
  datatype ('k, 'v) avl =
      Leaf
    | Node of int * 'k * 'v * ('k, 'v) avl * ('k, 'v) avl

  fun avlH Leaf = 0 | avlH (Node (h, _, _, _, _)) = h
  fun avlMk (k, v, l, r) =
    let val hl = avlH l val hr = avlH r
    in Node ((if hl > hr then hl else hr) + 1, k, v, l, r)
    end
  fun avlRotL (Node (_, k, v, l, Node (_, rk, rv, rl, rr))) = avlMk (rk, rv, avlMk (k, v, l, rl), rr)
    | avlRotL t = t
  fun avlRotR (Node (_, k, v, Node (_, lk, lv, ll, lr), r)) = avlMk (lk, lv, ll, avlMk (k, v, lr, r))
    | avlRotR t = t
  fun avlBal (k, v, l, r) =
    let val d = avlH l - avlH r
    in
      if d > 1 then
        case l of
          Node (_, _, _, ll, lr) =>
            if avlH ll >= avlH lr then avlRotR (avlMk (k, v, l, r))
            else avlRotR (avlMk (k, v, avlRotL l, r))
        | Leaf => avlMk (k, v, l, r)
      else if d < ~1 then
        case r of
          Node (_, _, _, rl, rr) =>
            if avlH rr >= avlH rl then avlRotL (avlMk (k, v, l, r))
            else avlRotL (avlMk (k, v, l, avlRotR r))
        | Leaf => avlMk (k, v, l, r)
      else avlMk (k, v, l, r)
    end
  fun avlFind _ (Leaf, _) = NONE
    | avlFind cmp (Node (_, k, v, l, r), key) =
        case cmp (key, k) of
          EQUAL => SOME v
        | LESS => avlFind cmp (l, key)
        | GREATER => avlFind cmp (r, key)
  fun avlInsert _ (Leaf, key, value) = Node (1, key, value, Leaf, Leaf)
    | avlInsert cmp (Node (_, k, v, l, r), key, value) =
        case cmp (key, k) of
          EQUAL => avlMk (key, value, l, r)
        | LESS => avlBal (k, v, avlInsert cmp (l, key, value), r)
        | GREATER => avlBal (k, v, l, avlInsert cmp (r, key, value))

  (* Minimal cyclotomic helper for infinite non-crystallographic Tits representations *)
  fun gcdInt (a : int, b : int) : int =
    let fun lp (x, 0) = if x < 0 then ~x else x | lp (x, y) = lp (y, x mod y)
    in lp (if a < 0 then ~a else a, if b < 0 then ~b else b)
    end
  fun lcmInt (a : int, b : int) : int =
    if a = 0 orelse b = 0 then 0 else (a div gcdInt (a, b)) * b
  fun phiPoly (m : int) : RatPoly.t = RatPoly.fromIntPoly (SpecialPoly.cyclo m)
  fun padCoeffs (p : RatPoly.t, deg : int) : Q.t vector =
    Vector.tabulate (deg, fn i => RatPoly.coeff (p, i))
  fun cycFromRat (r : Q.t) : cyc_val = {conductor = 1, coeffs = Vector.fromList [r]}
  val cycZero : cyc_val = cycFromRat Q.zero
  val cycOne : cyc_val = cycFromRat Q.one
  fun cycEmbed (a : cyc_val, targetM : int) : cyc_val =
    if #conductor a = targetM then a
    else
      let
        val step = targetM div #conductor a
        val cs = #coeffs a
        val len = Vector.length cs
        val phiT = phiPoly targetM
        val dT = RatPoly.degree phiT
        fun build (i, acc) =
          if i >= len then acc
          else
            let val c = Vector.sub (cs, i)
            in
              if Q.isZero c then build (i + 1, acc)
              else
                let val deg = i * step
                in build (i + 1, RatPoly.add (acc, RatPoly.fromCoeffs
                     (Vector.tabulate (deg + 1, fn k => if k = deg then c else Q.zero))))
                end
            end
        val (_, rem) = RatPoly.divRem (build (0, RatPoly.zero), phiT)
      in
        {conductor = targetM, coeffs = padCoeffs (rem, dT)}
      end
  fun cycIsZero (a : cyc_val) : bool =
    let
      val cs = #coeffs a
      val n = Vector.length cs
      fun lp i = if i >= n then true else Q.isZero (Vector.sub (cs, i)) andalso lp (i + 1)
    in
      lp 0
    end
  fun cycAdd (a : cyc_val, b : cyc_val) : cyc_val =
    let
      val m = lcmInt (#conductor a, #conductor b)
      val ea = #coeffs (cycEmbed (a, m))
      val eb = #coeffs (cycEmbed (b, m))
    in
      {conductor = m, coeffs = Vector.tabulate (Vector.length ea, fn i => Q.+ (Vector.sub (ea, i), Vector.sub (eb, i)))}
    end
  fun cycNeg (a : cyc_val) : cyc_val =
    {conductor = #conductor a, coeffs = Vector.map Q.~ (#coeffs a)}
  fun cycSub (a : cyc_val, b : cyc_val) : cyc_val = cycAdd (a, cycNeg b)
  fun cycMul (a : cyc_val, b : cyc_val) : cyc_val =
    let
      val m = lcmInt (#conductor a, #conductor b)
      val ea = RatPoly.fromCoeffs (#coeffs (cycEmbed (a, m)))
      val eb = RatPoly.fromCoeffs (#coeffs (cycEmbed (b, m)))
      val phi = phiPoly m
      val (_, rem) = RatPoly.divRem (RatPoly.mul (ea, eb), phi)
    in
      {conductor = m, coeffs = padCoeffs (rem, RatPoly.degree phi)}
    end
  fun cycRoot (m : int, k : int) : cyc_val =
    let
      val r0 = k mod m
      val r = if r0 < 0 then r0 + m else r0
      val g = gcdInt (m, r)
      val m' = m div g
      val r' = r div g
      val phi = phiPoly m'
      val p = RatPoly.fromCoeffs (Vector.tabulate (r' + 1, fn j => if j = r' then Q.one else Q.zero))
      val (_, rem) = RatPoly.divRem (p, phi)
    in
      {conductor = m', coeffs = padCoeffs (rem, RatPoly.degree phi)}
    end
  fun cycNegTwoCos (m : int) : cyc_val =
    if m = 0 then cycFromRat (Q.fromInt ~2)
    else if m = 1 then cycFromRat (Q.fromInt 2)
    else if m = 2 then cycZero
    else if m = 3 then cycFromRat (Q.fromInt ~1)
    else cycNeg (cycAdd (cycRoot (2 * m, 1), cycRoot (2 * m, 2 * m - 1)))
  fun cycRealSign (a : cyc_val) : int =
    if cycIsZero a then 0
    else
      let
        val m = Real.fromInt (#conductor a)
        val cs = #coeffs a
        val n = Vector.length cs
        val twoPiOverM = 6.283185307179586476925 / m
        fun lp i acc =
          if i >= n then acc
          else
            let
              val c = Q.toReal (Vector.sub (cs, i))
              val ang = twoPiOverM * Real.fromInt i
            in
              lp (i + 1) (acc + c * Math.cos ang)
            end
        val v = lp 0 0.0
      in
        if v > 0.0 then 1 else if v < 0.0 then ~1 else 0
      end

  fun cycMatMul (a : cyc_val MatCtx.mat, b : cyc_val MatCtx.mat) : cyc_val MatCtx.mat =
    let
      val n = Vector.length a
    in
      Vector.tabulate (n, fn i =>
        Vector.tabulate (n, fn j =>
          let
            fun lp k acc =
              if k >= n then acc
              else lp (k + 1) (cycAdd (acc, cycMul (Vector.sub (Vector.sub (a, i), k), Vector.sub (Vector.sub (b, k), j))))
          in
            lp 0 cycZero
          end))
    end

  fun cycMatId (n : int) : cyc_val MatCtx.mat =
    Vector.tabulate (n, fn i => Vector.tabulate (n, fn j => if i = j then cycOne else cycZero))

  (* Internal Coxeter group representation *)
  type t = {
    mode : realization,
    cartan : Cartan.t,
    rank : int,
    rootSysOpt : RootSys.t option,
    ratReflsOpt : RatMat.t vector option,   (* Tits reflection matrices S_i over Q when crystallographic *)
    cycReflsOpt : cyc_val MatCtx.mat vector option (* Fallback Tits reflection matrices over Q(zeta) *)
  }

  type parabolic_sub = {
    group : t,
    gens : int list,
    rank : int
  }

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  fun zi (n : int) : IntInf.int = IntInf.fromInt n

  fun cmpWord (a : elt, b : elt) : order =
    let
      val la = Vector.length a
      val lb = Vector.length b
    in
      case Int.compare (la, lb) of
        EQUAL =>
          let
            fun lp i =
              if i >= la then EQUAL
              else
                case Int.compare (Vector.sub (a, i), Vector.sub (b, i)) of
                  EQUAL => lp (i + 1)
                | ord => ord
          in
            lp 0
          end
      | ord => ord
    end

  fun cmpWordPair ((a1, b1), (a2, b2)) : order =
    case cmpWord (a1, a2) of
      EQUAL => cmpWord (b1, b2)
    | ord => ord

  (* ---- Tits reflection matrix builders ---- *)

  fun buildRatTitsRefls (cmat : IntMat.t) : RatMat.t vector =
    let
      val r = IntMat.rows cmat
    in
      Vector.tabulate (r, fn i =>
        RatMat.fromRows (Vector.tabulate (r, fn k =>
          Vector.tabulate (r, fn j =>
            if j = i then
              let val cki = Q.fromIntInf (IntMat.sub (cmat, k, i))
              in if k = i then Q.- (Q.one, cki) else Q.~ cki
              end
            else if k = j then Q.one
            else Q.zero))))
    end

  fun buildCycTitsRefls (cox : IntMat.t) : cyc_val MatCtx.mat vector =
    let
      val r = IntMat.rows cox
      val gram = Vector.tabulate (r, fn i =>
        Vector.tabulate (r, fn j => cycNegTwoCos (IntInf.toInt (IntMat.sub (cox, i, j)))))
    in
      Vector.tabulate (r, fn i =>
        Vector.tabulate (r, fn k =>
          Vector.tabulate (r, fn j =>
            if j = i then
              let val gki = Vector.sub (Vector.sub (gram, k), i)
              in if k = i then cycSub (cycOne, gki) else cycNeg gki
              end
            else if k = j then cycOne
            else cycZero)))
    end

  (* ---- Constructors and realization views ---- *)

  fun fromCartan (bdg : budget) (c : cartan_t, mode : realization) : t =
    let
      val fin = Cartan.isFinite c
      val () =
        if mode = PermCoxeter andalso not fin then
          E.raiseError (E.Domain, "CoxeterGroup.fromCartan", "PermCoxeter realization requires a finite Coxeter group")
        else ()
      val rsOpt =
        if fin then
          let
            val nPosOpt = Cartan.numPositiveRootsOpt c
            val fits =
              case nPosOpt of
                SOME nPos => 2 * nPos <= #maxRoots bdg
              | NONE => false
          in
            if mode = PermCoxeter orelse fits then SOME (RootSys.fromCartan bdg c)
            else NONE
          end
        else NONE
      val ratReflsOpt =
        case Cartan.cartanMatrixOpt c of
          SOME cm => SOME (buildRatTitsRefls cm)
        | NONE => NONE
      val cycReflsOpt =
        if Option.isSome rsOpt orelse Option.isSome ratReflsOpt then NONE
        else SOME (buildCycTitsRefls (Cartan.coxeterMatrix c))
    in
      {
        mode = mode,
        cartan = c,
        rank = Cartan.rank c,
        rootSysOpt = rsOpt,
        ratReflsOpt = ratReflsOpt,
        cycReflsOpt = cycReflsOpt
      }
    end

  fun fromName (bdg : budget) (text : string, mode : realization) : t =
    fromCartan bdg (Cartan.fromNameString text, mode)

  fun fromCoxeterMatrix (bdg : budget) (mat : IntMat.t, mode : realization) : t =
    fromCartan bdg (Cartan.fromCoxeterMatrix mat, mode)

  fun fromRootSystem (bdg : budget) (rs : root_sys, mode : realization) : t =
    let
      val c = RootSys.cartan rs
      val _ = bdg
      val ratReflsOpt =
        if RootSys.isCrystallographic rs then
          SOME (Vector.tabulate (RootSys.rank rs, fn i => RootSys.simpleReflectionMatrix (rs, i + 1)))
        else NONE
    in
      {
        mode = mode,
        cartan = c,
        rank = RootSys.rank rs,
        rootSysOpt = SOME rs,
        ratReflsOpt = ratReflsOpt,
        cycReflsOpt = NONE
      }
    end

  fun fromRootDatum (bdg : budget) (rd : root_datum, mode : realization) : t =
    fromRootSystem bdg (RootDatum.rootSystem rd, mode)

  fun realizationKind (w : t) : realization = #mode w

  fun asFpCoxeter (w : t) : t =
    {mode = FpCoxeter, cartan = #cartan w, rank = #rank w,
     rootSysOpt = #rootSysOpt w, ratReflsOpt = #ratReflsOpt w, cycReflsOpt = #cycReflsOpt w}

  fun asPermCoxeter (w : t) : t =
    if not (Cartan.isFinite (#cartan w)) then
      E.raiseError (E.Domain, "CoxeterGroup.asPermCoxeter", "infinite Coxeter group has no finite PermCoxeter realization")
    else
      let
        val rs =
          case #rootSysOpt w of
            SOME r => r
          | NONE => RootSys.fromCartan LieBudget.default (#cartan w)
      in
        {mode = PermCoxeter, cartan = #cartan w, rank = #rank w,
         rootSysOpt = SOME rs, ratReflsOpt = #ratReflsOpt w, cycReflsOpt = #cycReflsOpt w}
      end

  fun asMatCoxeter (w : t) : t =
    {mode = MatCoxeter, cartan = #cartan w, rank = #rank w,
     rootSysOpt = #rootSysOpt w, ratReflsOpt = #ratReflsOpt w, cycReflsOpt = #cycReflsOpt w}

  (* ---- Core Tits reduction engine (shortlex-minimal reduced word normal form) ---- *)

  fun checkGenIdx (oper : string, w : t, i : int) : unit =
    if i < 1 orelse i > #rank w then
      E.raiseError (E.Domain, oper, "generator index out of range: " ^ Int.toString i)
    else ()

  fun wordToPermRaw (rs : RootSys.t, word : coxeter_word) : Perm.t =
    let
      val nTot = RootSys.numRoots rs
      val sPerms = RootSys.simpleReflectionPerms rs
      val len = Vector.length word
      fun lp (i, acc) =
        if i >= len then acc
        else
          let val g = Vector.sub (word, i)
          in lp (i + 1, Perm.compose (acc, Vector.sub (sPerms, g - 1)))
          end
    in
      lp (0, Perm.identity nTot)
    end

  fun permToReducedWord (rs : RootSys.t, p0 : Perm.t) : elt =
    let
      val r = RootSys.rank rs
      val nPos = RootSys.numPosRoots rs
      val sPerms = RootSys.simpleReflectionPerms rs
      fun firstNeg (p, i) =
        if i > r then NONE
        else if Perm.apply (p, i) > nPos then SOME i
        else firstNeg (p, i + 1)
      fun lp (p, acc) =
        case firstNeg (p, 1) of
          NONE => Vector.fromList (List.rev acc)
        | SOME i => lp (Perm.compose (Vector.sub (sPerms, i - 1), p), i :: acc)
    in
      lp (p0, [])
    end

  fun ratRowIsNeg (m : RatMat.t, rowIdx : int) : bool =
    let
      val c = RatMat.cols m
      fun lp j =
        if j >= c then false
        else
          let val v = RatMat.sub (m, rowIdx, j)
          in
            if Q.isZero v then lp (j + 1)
            else Q.< (v, Q.zero)
          end
    in
      lp 0
    end

  fun wordToRatTits (refls : RatMat.t vector, r : int, word : coxeter_word) : RatMat.t =
    let
      val dim = if r = 0 then 0 else RatMat.rows (Vector.sub (refls, 0))
      val len = Vector.length word
      fun lp (i, acc) =
        if i >= len then acc
        else lp (i + 1, RatMat.mul (acc, Vector.sub (refls, Vector.sub (word, i) - 1)))
    in
      lp (0, RatMat.identity dim)
    end

  fun ratTitsToReduced (refls : RatMat.t vector, r : int, mat0 : RatMat.t) : elt =
    let
      fun firstNeg (m, i) =
        if i > r then NONE
        else if ratRowIsNeg (m, i - 1) then SOME i
        else firstNeg (m, i + 1)
      fun lp (m, acc) =
        case firstNeg (m, 1) of
          NONE => Vector.fromList (List.rev acc)
        | SOME i => lp (RatMat.mul (Vector.sub (refls, i - 1), m), i :: acc)
    in
      lp (mat0, [])
    end

  fun cycRowIsNeg (m : cyc_val MatCtx.mat, rowIdx : int) : bool =
    let
      val row = Vector.sub (m, rowIdx)
      val c = Vector.length row
      fun lp j =
        if j >= c then false
        else
          let val s = cycRealSign (Vector.sub (row, j))
          in
            if s = 0 then lp (j + 1)
            else s < 0
          end
    in
      lp 0
    end

  fun wordToCycTits (refls : cyc_val MatCtx.mat vector, r : int, word : coxeter_word) : cyc_val MatCtx.mat =
    let
      val len = Vector.length word
      fun lp (i, acc) =
        if i >= len then acc
        else lp (i + 1, cycMatMul (acc, Vector.sub (refls, Vector.sub (word, i) - 1)))
    in
      lp (0, cycMatId r)
    end

  fun cycTitsToReduced (refls : cyc_val MatCtx.mat vector, r : int, mat0 : cyc_val MatCtx.mat) : elt =
    let
      fun firstNeg (m, i) =
        if i > r then NONE
        else if cycRowIsNeg (m, i - 1) then SOME i
        else firstNeg (m, i + 1)
      fun lp (m, acc) =
        case firstNeg (m, 1) of
          NONE => Vector.fromList (List.rev acc)
        | SOME i => lp (cycMatMul (Vector.sub (refls, i - 1), m), i :: acc)
    in
      lp (mat0, [])
    end

  fun reduceWordUnchecked (w : t, word : coxeter_word) : elt =
    if #rank w = 0 orelse Vector.length word = 0 then Vector.fromList []
    else
      case #rootSysOpt w of
        SOME rs => permToReducedWord (rs, wordToPermRaw (rs, word))
      | NONE =>
          (case #ratReflsOpt w of
             SOME refls => ratTitsToReduced (refls, #rank w, wordToRatTits (refls, #rank w, word))
           | NONE =>
               let val refls = valOf (#cycReflsOpt w)
               in cycTitsToReduced (refls, #rank w, wordToCycTits (refls, #rank w, word))
               end)

  (* ---- Exports to PermGroup, MatGroup, FpGroup, BraidGroup ---- *)

  fun toPermGroupOpt (w : t) : perm_grp option =
    if not (Cartan.isFinite (#cartan w)) then NONE
    else
      let
        val rs =
          case #rootSysOpt w of
            SOME r => r
          | NONE => RootSys.fromCartan LieBudget.default (#cartan w)
        val nTot = RootSys.numRoots rs
      in
        if nTot = 0 then SOME (PermGroup.trivial 1)
        else
          let
            val gens = Vector.foldr op:: [] (RootSys.simpleReflectionPerms rs)
          in
            SOME (PermGroup.fromGens GroupBudget.default (nTot, gens))
          end
      end

  fun toMatGroupOpt (w : t) : Q.t mat_grp option =
    case #ratReflsOpt w of
      NONE => NONE
    | SOME refls =>
        let
          val dim =
            if Vector.length refls = 0 then 0
            else RatMat.rows (Vector.sub (refls, 0))
          val gens = Vector.foldr (fn (m, acc) => RatMat.toRows m :: acc) [] refls
        in
          SOME (MatGroup.fromGens (#ring RingCtx.ratFieldCtx, dim, gens))
        end

  fun toFpGroup (w : t) : fp_grp =
    let
      val r = #rank w
      val cox = Cartan.coxeterMatrix (#cartan w)
      val invols = List.tabulate (r, fn i => Vector.fromList [i + 1, i + 1])
      fun pairRels i acc =
        if i >= r then List.rev acc
        else
          let
            fun inner j a =
              if j >= r then a
              else
                let val m = IntInf.toInt (IntMat.sub (cox, i, j))
                in
                  if m = 0 then inner (j + 1) a
                  else
                    let
                      val rel = Vector.tabulate (2 * m, fn k =>
                        if k mod 2 = 0 then i + 1 else j + 1)
                    in
                      inner (j + 1) (rel :: a)
                    end
                end
          in
            pairRels (i + 1) (inner (i + 1) acc)
          end
    in
      FpGroup.fromRelators (r, invols @ pairRels 0 [])
    end

  fun isStandardTypeA (w : t) : int option =
    case Cartan.name (#cartan w) of
      [{family = Cartan.A, rank = n, twist = 1, isAffine = false, dihedralOrder = NONE}] =>
        let
          val cox = Cartan.coxeterMatrix (#cartan w)
          fun ok i =
            if i >= n - 1 then true
            else IntMat.sub (cox, i, i + 1) = zi 3 andalso ok (i + 1)
        in
          if n >= 1 andalso ok 0 then SOME n else NONE
        end
    | _ => NONE

  fun toBraidGroupOpt (w : t) : braid_grp option =
    Option.map (fn n => BraidGroup.make (n + 1, BraidGroup.Artin)) (isStandardTypeA w)

  fun liftToBraidOpt (w : t, x : elt) : braid_elt option =
    Option.map (fn bg => BraidGroup.fromArtinWord (bg, x)) (toBraidGroupOpt w)

  (* ---- Elements, arithmetic, length, and descents ---- *)

  fun rank (w : t) : int = #rank w
  fun cartan (w : t) : cartan_t = #cartan w
  fun coxeterMatrix (w : t) : IntMat.t = Cartan.coxeterMatrix (#cartan w)
  fun isFinite (w : t) : bool = Cartan.isFinite (#cartan w)
  fun isCrystallographic (w : t) : bool = Cartan.isCrystallographic (#cartan w)
  fun orderOpt (w : t) : IntInf.int option = Cartan.weylOrderOpt (#cartan w)

  fun identity (_ : t) : elt = Vector.fromList []

  fun generator (w : t, i : int) : elt =
    let val () = checkGenIdx ("CoxeterGroup.generator", w, i)
    in Vector.fromList [i]
    end

  fun generators (w : t) : elt list =
    List.tabulate (#rank w, fn i => Vector.fromList [i + 1])

  fun fromWord (w : t, word : coxeter_word) : elt =
    let
      val () = Vector.app (fn g => checkGenIdx ("CoxeterGroup.fromWord", w, g)) word
    in
      reduceWordUnchecked (w, word)
    end

  fun reducedWord (_ : t, x : elt) : coxeter_word = x

  fun toPermOpt (w : t, x : elt) : Perm.t option =
    if not (isFinite w) then NONE
    else
      let
        val rs =
          case #rootSysOpt w of
            SOME r => r
          | NONE => RootSys.fromCartan LieBudget.default (#cartan w)
      in
        SOME (wordToPermRaw (rs, x))
      end

  fun fromPermOpt (w : t, p : Perm.t) : elt option =
    if not (isFinite w) then NONE
    else
      let
        val rs =
          case #rootSysOpt w of
            SOME r => r
          | NONE => RootSys.fromCartan LieBudget.default (#cartan w)
        val nTot = RootSys.numRoots rs
        val nPos = RootSys.numPosRoots rs
        val r = #rank w
        val sPerms = RootSys.simpleReflectionPerms rs
      in
        if Perm.degree p <> nTot then NONE
        else
          let
            fun firstNeg (cur, i) =
              if i > r then NONE
              else if Perm.apply (cur, i) > nPos then SOME i
              else firstNeg (cur, i + 1)
            fun lp (cur, acc, steps) =
              if steps > nPos then NONE
              else
                case firstNeg (cur, 1) of
                  NONE =>
                    if Perm.isIdentity cur then SOME (Vector.fromList (List.rev acc))
                    else NONE
                | SOME i => lp (Perm.compose (Vector.sub (sPerms, i - 1), cur), i :: acc, steps + 1)
          in
            lp (p, [], 0)
          end
      end

  fun toMatrixOpt (w : t, x : elt) : RatMat.t option =
    Option.map (fn refls => wordToRatTits (refls, #rank w, x)) (#ratReflsOpt w)

  fun mul (w : t, x : elt, y : elt) : elt =
    if Vector.length x = 0 then y
    else if Vector.length y = 0 then x
    else reduceWordUnchecked (w, Vector.concat [x, y])

  fun revWord (x : elt) : elt =
    let val n = Vector.length x
    in Vector.tabulate (n, fn i => Vector.sub (x, n - 1 - i))
    end

  fun inv (w : t, x : elt) : elt =
    if Vector.length x <= 1 then x
    else reduceWordUnchecked (w, revWord x)

  fun pow (w : t, x : elt, k : IntInf.int) : elt =
    let
      val (base, exp) =
        if IntInf.< (k, z0) then (inv (w, x), IntInf.~ k)
        else (x, k)
      fun lp (b, e, acc) =
        if e = z0 then acc
        else
          let
            val acc' = if IntInf.rem (e, zi 2) = z1 then mul (w, acc, b) else acc
            val e' = IntInf.quot (e, zi 2)
          in
            if e' = z0 then acc'
            else lp (mul (w, b, b), e', acc')
          end
    in
      lp (base, exp, identity w)
    end

  fun conjugate (w : t, x : elt, y : elt) : elt =
    mul (w, mul (w, inv (w, y), x), y)

  fun length (_ : t, x : elt) : int = Vector.length x

  fun isLeftDescent (w : t, x : elt, i : int) : bool =
    let
      val () = checkGenIdx ("CoxeterGroup.isLeftDescent", w, i)
    in
      if Vector.length x = 0 then false
      else if Vector.sub (x, 0) = i then true
      else
        case #rootSysOpt w of
          SOME rs => Perm.apply (wordToPermRaw (rs, x), i) > RootSys.numPosRoots rs
        | NONE =>
            (case #ratReflsOpt w of
               SOME refls => ratRowIsNeg (wordToRatTits (refls, #rank w, x), i - 1)
             | NONE =>
                 let val refls = valOf (#cycReflsOpt w)
                 in cycRowIsNeg (wordToCycTits (refls, #rank w, x), i - 1)
                 end)
    end

  fun isRightDescent (w : t, x : elt, i : int) : bool =
    let
      val () = checkGenIdx ("CoxeterGroup.isRightDescent", w, i)
      val lx = Vector.length x
    in
      if lx = 0 then false
      else if Vector.sub (x, lx - 1) = i then true
      else
        case #rootSysOpt w of
          SOME rs => Perm.apply (Perm.inv (wordToPermRaw (rs, x)), i) > RootSys.numPosRoots rs
        | NONE => isLeftDescent (w, inv (w, x), i)
    end

  fun leftDescents (w : t, x : elt) : int list =
    let
      val r = #rank w
    in
      if Vector.length x = 0 then []
      else
        case #rootSysOpt w of
          SOME rs =>
            let
              val p = wordToPermRaw (rs, x)
              val nPos = RootSys.numPosRoots rs
              fun lp i acc =
                if i < 1 then acc
                else if Perm.apply (p, i) > nPos then lp (i - 1) (i :: acc)
                else lp (i - 1) acc
            in
              lp r []
            end
        | NONE =>
            let
              fun lp i acc =
                if i < 1 then acc
                else if isLeftDescent (w, x, i) then lp (i - 1) (i :: acc)
                else lp (i - 1) acc
            in
              lp r []
            end
    end

  fun rightDescents (w : t, x : elt) : int list =
    let
      val r = #rank w
    in
      if Vector.length x = 0 then []
      else
        case #rootSysOpt w of
          SOME rs =>
            let
              val pinv = Perm.inv (wordToPermRaw (rs, x))
              val nPos = RootSys.numPosRoots rs
              fun lp i acc =
                if i < 1 then acc
                else if Perm.apply (pinv, i) > nPos then lp (i - 1) (i :: acc)
                else lp (i - 1) acc
            in
              lp r []
            end
        | NONE => leftDescents (w, inv (w, x))
    end

  fun longestElementOpt (w : t) : elt option =
    if not (isFinite w) then NONE
    else
      let
        val rs =
          case #rootSysOpt w of
            SOME r => r
          | NONE => RootSys.fromCartan LieBudget.default (#cartan w)
        val r = #rank w
        val nPos = RootSys.numPosRoots rs
        val sPerms = RootSys.simpleReflectionPerms rs
        fun firstPos (p, i) =
          if i > r then NONE
          else if Perm.apply (p, i) <= nPos then SOME i
          else firstPos (p, i + 1)
        fun lp p =
          case firstPos (p, 1) of
            NONE => SOME (permToReducedWord (rs, p))
          | SOME i => lp (Perm.compose (Vector.sub (sPerms, i - 1), p))
      in
        lp (Perm.identity (2 * nPos))
      end

  fun elements (bdg : budget) (w : t) : (elt list, elt list) E.decision =
    let
      val limit = #maxWeylOrder bdg
      val r = #rank w
      val idE = identity w
      fun bfs ([], _, _, acc) = E.Decided (List.rev acc)
        | bfs (cur :: qs, seen, cnt, acc) =
            let
              fun step (i, qAcc, sAcc, cAcc, outAcc) =
                if i > r then (false, qAcc, sAcc, cAcc, outAcc)
                else
                  let val nxt = mul (w, cur, Vector.fromList [i])
                  in
                    case avlFind cmpWord (sAcc, nxt) of
                      SOME _ => step (i + 1, qAcc, sAcc, cAcc, outAcc)
                    | NONE =>
                        if cAcc + 1 > limit then (true, qAcc, sAcc, cAcc, outAcc)
                        else step (i + 1, nxt :: qAcc, avlInsert cmpWord (sAcc, nxt, ()), cAcc + 1, nxt :: outAcc)
                  end
              val (exceeded, qs', seen', cnt', acc') = step (1, qs, seen, cnt, acc)
            in
              if exceeded then
                E.Undetermined {reason = "Coxeter group size exceeds maxWeylOrder budget", partial = List.rev acc'}
              else bfs (qs', seen', cnt', acc')
            end
    in
      if limit < 1 then
        E.Undetermined {reason = "maxWeylOrder budget < 1", partial = []}
      else
        bfs ([idE], avlInsert cmpWord (Leaf, idE, ()), 1, [idE])
    end

  fun wordToString (x : elt) : string =
    if Vector.length x = 0 then "1"
    else String.concatWith "*" (Vector.foldr (fn (g, acc) => ("s" ^ Int.toString g) :: acc) [] x)

  fun groupCtx (w : t) : elt RingCtx.group_ctx =
    let
      val r = #rank w
      val cox = Cartan.coxeterMatrix (#cartan w)
      val isAb =
        let
          fun row i =
            if i >= r then true
            else
              let
                fun col j =
                  if j >= r then true
                  else (i = j orelse IntMat.sub (cox, i, j) = zi 2) andalso col (j + 1)
              in
                col 0 andalso row (i + 1)
              end
        in
          row 0
        end
    in
      {
        name = "W(" ^ Cartan.formatName (Cartan.name (#cartan w)) ^ ")",
        isAbelian = isAb,
        identity = identity w,
        isIdentity = fn x => Vector.length x = 0,
        equal = fn (a, b) => a = b,
        compare = cmpWord,
        toString = wordToString,
        mul = fn (a, b) => mul (w, a, b),
        inv = fn a => inv (w, a),
        pow = fn (a, k) => pow (w, a, k),
        orderOpt = orderOpt w,
        randomOpt = NONE
      }
    end

  (* ---- Strong Bruhat order (Deodhar lifting property), covers, descendants, intervals ---- *)

  fun bruhatLessOrEqual (w : t, x : elt, y : elt) : bool =
    let
      val lx = Vector.length x
      val ly = Vector.length y
    in
      if x = y then true
      else if lx >= ly then false
      else if lx = 0 then true
      else
        let
          (* Leading letter of canonical reduced word of y is always a left descent of y *)
          val s = Vector.sub (y, 0)
          val sy = Vector.tabulate (ly - 1, fn i => Vector.sub (y, i + 1))
        in
          if isLeftDescent (w, x, s) then
            bruhatLessOrEqual (w, mul (w, Vector.fromList [s], x), sy)
          else
            bruhatLessOrEqual (w, x, sy)
        end
    end

  fun bruhatCovers (w : t, x : elt) : elt list =
    let
      val lx = Vector.length x
    in
      if lx = 0 then []
      else
        let
          fun deletePos p =
            Vector.tabulate (lx - 1, fn i => if i < p then Vector.sub (x, i) else Vector.sub (x, i + 1))
          fun loop (p, seen, acc) =
            if p >= lx then ListSort.sort cmpWord acc
            else
              let val cand = reduceWordUnchecked (w, deletePos p)
              in
                if Vector.length cand = lx - 1 then
                  case avlFind cmpWord (seen, cand) of
                    SOME _ => loop (p + 1, seen, acc)
                  | NONE => loop (p + 1, avlInsert cmpWord (seen, cand, ()), cand :: acc)
                else loop (p + 1, seen, acc)
              end
        in
          loop (0, Leaf, [])
        end
    end

  fun bruhatDescendants (bdg : budget) (w : t, x : elt) : (elt list, elt list) E.decision =
    let
      val limit = #maxWeylOrder bdg
      fun bfs ([], _, _, acc) = E.Decided (ListSort.sort cmpWord acc)
        | bfs (cur :: qs, seen, cnt, acc) =
            let
              val covs = bruhatCovers (w, cur)
              fun addAll ([], qAcc, sAcc, cAcc, outAcc) = (false, qAcc, sAcc, cAcc, outAcc)
                | addAll (z :: zs, qAcc, sAcc, cAcc, outAcc) =
                    case avlFind cmpWord (sAcc, z) of
                      SOME _ => addAll (zs, qAcc, sAcc, cAcc, outAcc)
                    | NONE =>
                        if cAcc + 1 > limit then (true, qAcc, sAcc, cAcc, outAcc)
                        else addAll (zs, z :: qAcc, avlInsert cmpWord (sAcc, z, ()), cAcc + 1, z :: outAcc)
              val (exceeded, qs', seen', cnt', acc') = addAll (covs, qs, seen, cnt, acc)
            in
              if exceeded then
                E.Undetermined {reason = "Bruhat descendants exceed maxWeylOrder budget", partial = ListSort.sort cmpWord acc'}
              else bfs (qs', seen', cnt', acc')
            end
    in
      if limit < 1 then
        E.Undetermined {reason = "maxWeylOrder budget < 1", partial = []}
      else
        bfs ([x], avlInsert cmpWord (Leaf, x, ()), 1, [x])
    end

  fun bruhatInterval (bdg : budget) (w : t, x : elt, y : elt) : (elt list, elt list) E.decision =
    if not (bruhatLessOrEqual (w, x, y)) then E.Decided []
    else
      let
        val limit = #maxWeylOrder bdg
        fun bfs ([], _, _, acc) = E.Decided (ListSort.sort cmpWord acc)
          | bfs (cur :: qs, seen, cnt, acc) =
              let
                val covs = bruhatCovers (w, cur)
                fun addAll ([], qAcc, sAcc, cAcc, outAcc) = (false, qAcc, sAcc, cAcc, outAcc)
                  | addAll (z :: zs, qAcc, sAcc, cAcc, outAcc) =
                      if not (bruhatLessOrEqual (w, x, z)) then
                        addAll (zs, qAcc, sAcc, cAcc, outAcc)
                      else
                        case avlFind cmpWord (sAcc, z) of
                          SOME _ => addAll (zs, qAcc, sAcc, cAcc, outAcc)
                        | NONE =>
                            if cAcc + 1 > limit then (true, qAcc, sAcc, cAcc, outAcc)
                            else addAll (zs, z :: qAcc, avlInsert cmpWord (sAcc, z, ()), cAcc + 1, z :: outAcc)
                val (exceeded, qs', seen', cnt', acc') = addAll (covs, qs, seen, cnt, acc)
              in
                if exceeded then
                  E.Undetermined {reason = "Bruhat interval exceeds maxWeylOrder budget", partial = ListSort.sort cmpWord acc'}
                else bfs (qs', seen', cnt', acc')
              end
      in
        if limit < 1 then
          E.Undetermined {reason = "maxWeylOrder budget < 1", partial = []}
        else
          bfs ([y], avlInsert cmpWord (Leaf, y, ()), 1, [y])
      end

  (* ---- Parabolic subgroups and minimal coset / double-coset transversals ---- *)

  fun validateSubset (oper : string, w : t, gens : int list) : int list =
    let
      val () = List.app (fn g => checkGenIdx (oper, w, g)) gens
    in
      ListSort.sortUnique Int.compare gens
    end

  fun parabolicSubgroup (w : t, gens : int list) : parabolic_sub =
    let
      val gs = validateSubset ("CoxeterGroup.parabolicSubgroup", w, gens)
    in
      {group = w, gens = gs, rank = List.length gs}
    end

  fun parabolicCosetDecomp (w : t, gens : int list, x : elt) : {parabolic : elt, minimalRep : elt} =
    let
      val gs = validateSubset ("CoxeterGroup.parabolicCosetDecomp", w, gens)
      fun firstDescent v =
        List.find (fn j => isLeftDescent (w, v, j)) gs
      fun loop (u, v) =
        case firstDescent v of
          NONE => {parabolic = u, minimalRep = v}
        | SOME j =>
            let val sj = Vector.fromList [j]
            in loop (mul (w, u, sj), mul (w, sj, v))
            end
    in
      loop (identity w, x)
    end

  fun hasDescentIn (descents : int list, subset : int list) : bool =
    List.exists (fn j => List.exists (fn d => d = j) descents) subset

  fun minimalCosetReps (bdg : budget) (w : t, gens : int list) : (elt list, elt list) E.decision =
    let
      val gs = validateSubset ("CoxeterGroup.minimalCosetReps", w, gens)
      val r = #rank w
      val limit = #maxWeylOrder bdg
      val idE = identity w
      fun bfs ([], _, _, acc) = E.Decided (ListSort.sort cmpWord acc)
        | bfs (cur :: qs, seen, cnt, acc) =
            let
              val lcur = Vector.length cur
              fun step (i, qAcc, sAcc, cAcc, outAcc) =
                if i > r then (false, qAcc, sAcc, cAcc, outAcc)
                else
                  let val nxt = mul (w, cur, Vector.fromList [i])
                  in
                    if Vector.length nxt <= lcur then step (i + 1, qAcc, sAcc, cAcc, outAcc)
                    else if hasDescentIn (leftDescents (w, nxt), gs) then
                      step (i + 1, qAcc, sAcc, cAcc, outAcc)
                    else
                      case avlFind cmpWord (sAcc, nxt) of
                        SOME _ => step (i + 1, qAcc, sAcc, cAcc, outAcc)
                      | NONE =>
                          if cAcc + 1 > limit then (true, qAcc, sAcc, cAcc, outAcc)
                          else step (i + 1, nxt :: qAcc, avlInsert cmpWord (sAcc, nxt, ()), cAcc + 1, nxt :: outAcc)
                  end
              val (exceeded, qs', seen', cnt', acc') = step (1, qs, seen, cnt, acc)
            in
              if exceeded then
                E.Undetermined {reason = "minimal coset reps exceed maxWeylOrder budget", partial = ListSort.sort cmpWord acc'}
              else bfs (qs', seen', cnt', acc')
            end
    in
      if limit < 1 then
        E.Undetermined {reason = "maxWeylOrder budget < 1", partial = []}
      else
        bfs ([idE], avlInsert cmpWord (Leaf, idE, ()), 1, [idE])
    end

  fun doubleCosetReps (bdg : budget) (w : t, gensI : int list, gensJ : int list) : (elt list, elt list) E.decision =
    let
      val gsI = validateSubset ("CoxeterGroup.doubleCosetReps", w, gensI)
      val gsJ = validateSubset ("CoxeterGroup.doubleCosetReps", w, gensJ)
    in
      case minimalCosetReps bdg (w, gsI) of
        E.Undetermined {reason, partial} =>
          E.Undetermined {
            reason = reason,
            partial = List.filter (fn x => not (hasDescentIn (rightDescents (w, x), gsJ))) partial
          }
      | E.Decided reps =>
          E.Decided (List.filter (fn x => not (hasDescentIn (rightDescents (w, x), gsJ))) reps)
    end

  (* ---- Poincare, R-, and Kazhdan-Lusztig P-polynomials (pure functional memoization) ---- *)

  fun poincarePolynomial (w : t) : IntPoly.t option =
    if not (isFinite w) then NONE
    else
      let
        val degs = Cartan.fundamentalDegrees (#cartan w)
        fun qInt d = IntPoly.fromCoeffs (Vector.tabulate (d, fn _ => z1))
      in
        SOME (List.foldl (fn (d, acc) => IntPoly.mul (acc, qInt d)) IntPoly.one degs)
      end

  fun polyShift (k : int, p : IntPoly.t) : IntPoly.t =
    if IntPoly.isZero p orelse k <= 0 then p
    else
      let
        val cs = IntPoly.toCoeffs p
        val len = Vector.length cs
      in
        IntPoly.fromCoeffs (Vector.tabulate (k + len, fn i =>
          if i < k then z0 else Vector.sub (cs, i - k)))
      end

  val polyQMinus1 : IntPoly.t = IntPoly.fromCoeffs (Vector.fromList [IntInf.fromInt ~1, z1])

  fun rPolynomial (bdg : budget) (w : t, x : elt, y : elt) : (IntPoly.t, int) E.decision =
    if not (bruhatLessOrEqual (w, x, y)) then E.Decided IntPoly.zero
    else if x = y then E.Decided IntPoly.one
    else
      let
        val diff = Vector.length y - Vector.length x
        val maxLen = #maxKlLength bdg
        val maxMemo = Int.max (64, #maxWeylOrder bdg)
      in
        if diff > maxLen then
          E.Undetermined {reason = "length difference exceeds maxKlLength budget", partial = diff}
        else
          let
            fun eval (a : elt, b : elt, memo : ((elt * elt), IntPoly.t) avl, mSize : int)
                : (IntPoly.t * ((elt * elt), IntPoly.t) avl * int) option =
              if not (bruhatLessOrEqual (w, a, b)) then SOME (IntPoly.zero, memo, mSize)
              else if a = b then SOME (IntPoly.one, memo, mSize)
              else
                case avlFind cmpWordPair (memo, (a, b)) of
                  SOME p => SOME (p, memo, mSize)
                | NONE =>
                    if mSize >= maxMemo then NONE
                    else
                      let
                        val s = List.hd (rightDescents (w, b))
                        val ss = Vector.fromList [s]
                        val bs = mul (w, b, ss)
                        val aS = mul (w, a, ss)
                      in
                        if isRightDescent (w, a, s) then
                          (case eval (aS, bs, memo, mSize) of
                             NONE => NONE
                           | SOME (res, m1, sz1) =>
                               SOME (res, avlInsert cmpWordPair (m1, (a, b), res), sz1 + 1))
                        else
                          (case eval (aS, bs, memo, mSize) of
                             NONE => NONE
                           | SOME (p1, m1, sz1) =>
                               (case eval (a, bs, m1, sz1) of
                                  NONE => NONE
                                | SOME (p2, m2, sz2) =>
                                    let
                                      val res = IntPoly.add (polyShift (1, p1), IntPoly.mul (polyQMinus1, p2))
                                    in
                                      SOME (res, avlInsert cmpWordPair (m2, (a, b), res), sz2 + 1)
                                    end))
                      end
          in
            case eval (x, y, Leaf, 0) of
              SOME (p, _, _) => E.Decided p
            | NONE => E.Undetermined {reason = "R-polynomial memoization exceeded budget", partial = diff}
          end
      end

  fun kazhdanLusztigPolynomial (bdg : budget) (w : t, x : elt, y : elt) : (IntPoly.t, int) E.decision =
    if not (bruhatLessOrEqual (w, x, y)) then E.Decided IntPoly.zero
    else if x = y then E.Decided IntPoly.one
    else
      let
        val diff0 = Vector.length y - Vector.length x
        val maxLen = #maxKlLength bdg
        val maxMemo = Int.max (64, #maxWeylOrder bdg)
      in
        if diff0 > maxLen then
          E.Undetermined {reason = "length difference exceeds maxKlLength budget", partial = diff0}
        else
          let
            (* Push x upward using Bjorner-Brenti Prop. 5.1.8:
               P_{x, y} = P_{x s, y} for s in D_R(y) \ D_R(x), and P_{x, y} = P_{s x, y} for s in D_L(y) \ D_L(x) *)
            fun pushUp (a : elt, b : elt, drb : int list, dlb : int list) : elt =
              let
                fun findR [] = NONE
                  | findR (s :: rest) =
                      if not (isRightDescent (w, a, s)) then SOME s else findR rest
                fun findL [] = NONE
                  | findL (s :: rest) =
                      if not (isLeftDescent (w, a, s)) then SOME s else findL rest
              in
                if a = b then a
                else
                  case findR drb of
                    SOME s => pushUp (mul (w, a, Vector.fromList [s]), b, drb, dlb)
                  | NONE =>
                      (case findL dlb of
                         SOME s => pushUp (mul (w, Vector.fromList [s], a), b, drb, dlb)
                       | NONE => a)
              end

            fun evalP (a0 : elt, b : elt, memo : ((elt * elt), IntPoly.t) avl, mSize : int)
                : (IntPoly.t * ((elt * elt), IntPoly.t) avl * int) option =
              if not (bruhatLessOrEqual (w, a0, b)) then SOME (IntPoly.zero, memo, mSize)
              else if a0 = b then SOME (IntPoly.one, memo, mSize)
              else if Vector.length b - Vector.length a0 <= 2 then SOME (IntPoly.one, memo, mSize)
              else
                let
                  val drb = rightDescents (w, b)
                  val dlb = leftDescents (w, b)
                  val a = pushUp (a0, b, drb, dlb)
                in
                  if a = b orelse Vector.length b - Vector.length a <= 2 then
                    SOME (IntPoly.one, memo, mSize)
                  else
                    case avlFind cmpWordPair (memo, (a, b)) of
                      SOME p => SOME (p, memo, mSize)
                    | NONE =>
                        if mSize >= maxMemo then NONE
                        else
                          let
                            val s = List.hd drb
                            val ss = Vector.fromList [s]
                            val v = mul (w, b, ss)
                            val aS = mul (w, a, ss)
                            val lb = Vector.length b
                            val lv = lb - 1
                          in
                            (* Since a was pushed up, s in D_R(a) so c = 1:
                               P_{a, b} = P_{a s, v} + q * P_{a, v}
                                          - sum_{a <= z < v, z s < z, lv - lz odd} mu(z, v) * q^{(lb - lz)/2} * P_{a, z} *)
                            case evalP (aS, v, memo, mSize) of
                              NONE => NONE
                            | SOME (p1, m1, sz1) =>
                                (case evalP (a, v, m1, sz1) of
                                   NONE => NONE
                                 | SOME (p2, m2, sz2) =>
                                     let
                                       val base = IntPoly.add (p1, polyShift (1, p2))
                                     in
                                       case bruhatInterval bdg (w, a, v) of
                                         E.Undetermined _ => NONE
                                       | E.Decided interval =>
                                           let
                                             val cands =
                                               List.filter (fn z =>
                                                 let val lz = Vector.length z
                                                 in
                                                   lz < lv
                                                   andalso (lv - lz) mod 2 = 1
                                                   andalso isRightDescent (w, z, s)
                                                 end) interval
                                             fun foldSub ([], acc, curM, curSz) = SOME (acc, curM, curSz)
                                               | foldSub (z :: zs, acc, curM, curSz) =
                                                   (case evalP (z, v, curM, curSz) of
                                                      NONE => NONE
                                                    | SOME (pzv, mA, szA) =>
                                                        let
                                                          val lz = Vector.length z
                                                          val mu = IntPoly.coeff (pzv, (lv - lz - 1) div 2)
                                                        in
                                                          if mu = z0 then foldSub (zs, acc, mA, szA)
                                                          else
                                                            (case evalP (a, z, mA, szA) of
                                                               NONE => NONE
                                                             | SOME (paz, mB, szB) =>
                                                                 let
                                                                   val term = IntPoly.scale (mu, polyShift ((lb - lz) div 2, paz))
                                                                 in
                                                                   foldSub (zs, IntPoly.sub (acc, term), mB, szB)
                                                                 end)
                                                        end)
                                           in
                                             case foldSub (cands, base, m2, sz2) of
                                               NONE => NONE
                                             | SOME (res, mFin, szFin) =>
                                                 SOME (res, avlInsert cmpWordPair (mFin, (a, b), res), szFin + 1)
                                           end
                                     end)
                          end
                end
          in
            case evalP (x, y, Leaf, 0) of
              SOME (p, _, _) => E.Decided p
            | NONE => E.Undetermined {reason = "Kazhdan-Lusztig recursion exceeded budget", partial = diff0}
          end
      end

  fun klMu (bdg : budget) (w : t, x : elt, y : elt) : (IntInf.int, int) E.decision =
    if not (bruhatLessOrEqual (w, x, y)) then E.Decided z0
    else
      let val diff = Vector.length y - Vector.length x
      in
        if diff <= 0 orelse diff mod 2 = 0 then E.Decided z0
        else
          case kazhdanLusztigPolynomial bdg (w, x, y) of
            E.Decided p => E.Decided (IntPoly.coeff (p, (diff - 1) div 2))
          | E.Undetermined u => E.Undetermined u
      end

  fun braidRelation (w : t, i : int, j : int) : coxeter_word * coxeter_word =
    let
      val () = checkGenIdx ("CoxeterGroup.braidRelation", w, i)
      val () = checkGenIdx ("CoxeterGroup.braidRelation", w, j)
      val () =
        if i = j then
          E.raiseError (E.Domain, "CoxeterGroup.braidRelation", "generators must be distinct")
        else ()
      val m = IntInf.toInt (IntMat.sub (Cartan.coxeterMatrix (#cartan w), i - 1, j - 1))
      val () =
        if m = 0 then
          E.raiseError (E.Domain, "CoxeterGroup.braidRelation", "generators have infinite Coxeter order")
        else ()
      val w1 = Vector.tabulate (m, fn k => if k mod 2 = 0 then i else j)
      val w2 = Vector.tabulate (m, fn k => if k mod 2 = 0 then j else i)
    in
      (w1, w2)
    end
end
