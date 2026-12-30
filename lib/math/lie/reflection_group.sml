(* Real finite reflection groups and Shephard-Todd complex reflection groups
   (`H109`) over exact cyclotomic fields and `AlgClosure`.

   Covers the infinite imprimitive monomial family `G(m, p, n)`, all 34
   exceptional Shephard-Todd groups `G_4..G_37` with verified exact cyclotomic
   pseudo-reflection matrix generators, real Coxeter/Weyl reflection groups,
   arbitrary finite pseudo-reflection groups with Solomon fundamental degrees
   and Orlik-Solomon hyperplane-arrangement codegrees, reflection subgroups,
   Steinberg Poincare polynomials, `AlgClosure` embeddings, and `RingCtx`
   group contexts with zero `lib/math/nf` dependency and zero `ref` caches.

   Implements: REFLECTION_GROUP where type root_sys = RootSys.t and type coxeter_grp = CoxeterGroup.t *)
structure ReflectionGroup :>
  REFLECTION_GROUP
    where type root_sys = RootSys.t
    and type coxeter_grp = CoxeterGroup.t =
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

  type cyc_val = {
    conductor : int,
    coeffs : Rational.t vector
  }

  type root_sys = RootSys.t
  type coxeter_grp = CoxeterGroup.t

  datatype st_class =
      Imprimitive of {m : int, p : int, n : int}
    | Exceptional of int
    | RealCoxeter of string
    | Composite of st_class list
    | CustomReflection

  type pseudo_reflection = {
    root : cyc_val vector,
    coroot : cyc_val vector,
    order : int,
    eigenvalue : cyc_val,
    matrix : cyc_val MatCtx.mat
  }

  type t = {
    cls : st_class,
    dim : int,
    rank : int,
    isReal : bool,
    isCryst : bool,
    isIrred : bool,
    isWellGen : bool,
    order : IntInf.int,
    cond : int,
    genRefs : pseudo_reflection list,
    numRefls : int,
    numHyps : int,
    degrees : int list,
    codegrees : int list
  }

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  fun zi (n : int) : IntInf.int = IntInf.fromInt n

  (* ---- Persistent polymorphic AVL map (zero mutable refs) ---- *)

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

  (* ---- Exact cyclotomic field arithmetic Q(zeta_m) ---- *)

  fun gcdInt (a : int, b : int) : int =
    let fun lp (x, 0) = if x < 0 then ~x else x | lp (x, y) = lp (y, x mod y)
    in lp (if a < 0 then ~a else a, if b < 0 then ~b else b)
    end

  fun lcmInt (a : int, b : int) : int =
    if a = 0 orelse b = 0 then 0 else (a div gcdInt (a, b)) * b

  fun gcdExtInt (a : int, b : int) : int * int * int =
    if b = 0 then (a, 1, 0)
    else
      let val (g, x, y) = gcdExtInt (b, a mod b)
      in (g, y, x - (a div b) * y)
      end

  fun primeFactors (n : int) : int list =
    let
      fun go (m, d, acc) =
        if d * d > m then
          if m > 1 then List.rev (m :: acc) else List.rev acc
        else if m mod d = 0 then
          let fun divOut k = if k mod d = 0 then divOut (k div d) else k
          in go (divOut m, d + 1, d :: acc)
          end
        else go (m, if d = 2 then 3 else d + 2, acc)
    in
      go (n, 2, [])
    end

  fun phiPoly (m : int) : RatPoly.t = RatPoly.fromIntPoly (SpecialPoly.cyclo m)

  fun padCoeffs (p : RatPoly.t, deg : int) : Q.t vector =
    Vector.tabulate (deg, fn i => RatPoly.coeff (p, i))

  fun cycReduceRaw (m : int, p : RatPoly.t) : cyc_val =
    let
      val phi = phiPoly m
      val (_, rem) = RatPoly.divRem (p, phi)
    in
      {conductor = m, coeffs = padCoeffs (rem, RatPoly.degree phi)}
    end

  val cycZero : cyc_val = {conductor = 1, coeffs = Vector.fromList [Q.zero]}
  val cycOne : cyc_val = {conductor = 1, coeffs = Vector.fromList [Q.one]}
  fun cycFromRat (r : Q.t) : cyc_val = {conductor = 1, coeffs = Vector.fromList [r]}
  fun cycFromInt (n : int) : cyc_val = cycFromRat (Q.fromInt n)

  fun cycEmbedRaw (a : cyc_val, targetM : int) : cyc_val =
    if #conductor a = targetM then a
    else
      let
        val step = targetM div #conductor a
        val cs = #coeffs a
        val len = Vector.length cs
        val phiT = phiPoly targetM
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
        {conductor = targetM, coeffs = padCoeffs (rem, RatPoly.degree phiT)}
      end

  fun cycIsRat (a : cyc_val) : Q.t option =
    let
      val cs = #coeffs a
      val n = Vector.length cs
      fun allZeroRest i = if i >= n then true else Q.isZero (Vector.sub (cs, i)) andalso allZeroRest (i + 1)
    in
      if n = 0 then SOME Q.zero
      else if allZeroRest 1 then SOME (Vector.sub (cs, 0))
      else NONE
    end

  fun cycShrink (a : cyc_val) : cyc_val =
    case cycIsRat a of
      SOME r => cycFromRat r
    | NONE =>
        let
          fun tryShrink (cur : cyc_val) : cyc_val =
            let
              val m = #conductor cur
              val cs = #coeffs cur
              val len = Vector.length cs
            in
              if m = 1 then cur
              else if m mod 2 = 0 andalso (m div 2) mod 2 = 1 then
                let
                  val k = m div 2
                  val h = (k + 1) div 2
                  val phiK = phiPoly k
                  fun build (i, acc) =
                    if i >= len then acc
                    else
                      let val c = Vector.sub (cs, i)
                      in
                        if Q.isZero c then build (i + 1, acc)
                        else
                          let
                            val sgn = if i mod 2 = 1 then Q.~ c else c
                            val exp = (i * h) mod k
                          in
                            build (i + 1, RatPoly.add (acc, RatPoly.fromCoeffs
                              (Vector.tabulate (exp + 1, fn j => if j = exp then sgn else Q.zero))))
                          end
                      end
                  val (_, rem) = RatPoly.divRem (build (0, RatPoly.zero), phiK)
                in
                  tryShrink {conductor = k, coeffs = padCoeffs (rem, RatPoly.degree phiK)}
                end
              else
                let
                  fun tryPrimes [] = cur
                    | tryPrimes (p :: rest) =
                        let val d = m div p
                        in
                          if d mod p = 0 then
                            let
                              fun ok i =
                                if i >= len then true
                                else (i mod p = 0 orelse Q.isZero (Vector.sub (cs, i))) andalso ok (i + 1)
                            in
                              if ok 0 then
                                let
                                  val phiD = phiPoly d
                                  val dD = RatPoly.degree phiD
                                in
                                  tryShrink {conductor = d,
                                    coeffs = Vector.tabulate (dD, fn i => if i * p < len then Vector.sub (cs, i * p) else Q.zero)}
                                end
                              else tryPrimes rest
                            end
                          else if p = 2 then tryPrimes rest
                          else
                            let
                              val (_, u, v) = gcdExtInt (d, p)
                              val phiD = phiPoly d
                              val invPm1 = Q.make (z1, zi (p - 1))
                              val pm1Q = Q.fromInt (p - 1)
                              val m1Q = Q.fromInt ~1
                              fun build (r, acc) =
                                if r >= len then acc
                                else
                                  let val c = Vector.sub (cs, r)
                                  in
                                    if Q.isZero c then build (r + 1, acc)
                                    else
                                      let
                                        val tr = if (r * u) mod p = 0 then pm1Q else m1Q
                                        val coeff = Q.* (Q.* (c, tr), invPm1)
                                        val rawE = (r * v) mod d
                                        val exp = if rawE < 0 then rawE + d else rawE
                                      in
                                        build (r + 1, RatPoly.add (acc, RatPoly.fromCoeffs
                                          (Vector.tabulate (exp + 1, fn j => if j = exp then coeff else Q.zero))))
                                      end
                                  end
                              val (_, rem) = RatPoly.divRem (build (0, RatPoly.zero), phiD)
                              val cand = {conductor = d, coeffs = padCoeffs (rem, RatPoly.degree phiD)}
                            in
                              if #coeffs (cycEmbedRaw (cand, m)) = #coeffs cur then tryShrink cand
                              else tryPrimes rest
                            end
                        end
                in
                  tryPrimes (primeFactors m)
                end
            end
          val s = tryShrink a
        in
          case cycIsRat s of SOME r => cycFromRat r | NONE => s
        end

  fun cycRoot (m : int, k : int) : cyc_val =
    if m < 1 then E.raiseError (E.Domain, "ReflectionGroup.cycRoot", "conductor must be >= 1")
    else
      let
        val r0 = k mod m
        val r = if r0 < 0 then r0 + m else r0
        val g = gcdInt (m, r)
        val m' = m div g
        val r' = r div g
        val term = RatPoly.fromCoeffs (Vector.tabulate (r' + 1, fn j => if j = r' then Q.one else Q.zero))
      in
        cycShrink (cycReduceRaw (m', term))
      end

  fun cycIsZero (a : cyc_val) : bool =
    let
      val cs = #coeffs a
      val n = Vector.length cs
      fun lp i = if i >= n then true else Q.isZero (Vector.sub (cs, i)) andalso lp (i + 1)
    in
      lp 0
    end

  fun cycEqual (a : cyc_val, b : cyc_val) : bool =
    if #conductor a = #conductor b then #coeffs a = #coeffs b
    else
      let val m = lcmInt (#conductor a, #conductor b)
      in #coeffs (cycEmbedRaw (a, m)) = #coeffs (cycEmbedRaw (b, m))
      end

  fun cycCompare (a : cyc_val, b : cyc_val) : order =
    let
      val sa = cycShrink a
      val sb = cycShrink b
    in
      case Int.compare (#conductor sa, #conductor sb) of
        EQUAL =>
          let
            val ca = #coeffs sa
            val cb = #coeffs sb
            val n = Vector.length ca
            fun lp i =
              if i >= n then EQUAL
              else case Q.compare (Vector.sub (ca, i), Vector.sub (cb, i)) of
                     EQUAL => lp (i + 1)
                   | ord => ord
          in
            lp 0
          end
      | ord => ord
    end

  fun cycAdd (a : cyc_val, b : cyc_val) : cyc_val =
    let
      val m = lcmInt (#conductor a, #conductor b)
      val ea = #coeffs (cycEmbedRaw (a, m))
      val eb = #coeffs (cycEmbedRaw (b, m))
    in
      cycShrink {conductor = m, coeffs = Vector.tabulate (Vector.length ea, fn i => Q.+ (Vector.sub (ea, i), Vector.sub (eb, i)))}
    end

  fun cycNeg (a : cyc_val) : cyc_val =
    {conductor = #conductor a, coeffs = Vector.map Q.~ (#coeffs a)}

  fun cycSub (a : cyc_val, b : cyc_val) : cyc_val = cycAdd (a, cycNeg b)

  fun cycMul (a : cyc_val, b : cyc_val) : cyc_val =
    let
      val m = lcmInt (#conductor a, #conductor b)
      val ea = RatPoly.fromCoeffs (#coeffs (cycEmbedRaw (a, m)))
      val eb = RatPoly.fromCoeffs (#coeffs (cycEmbedRaw (b, m)))
    in
      cycShrink (cycReduceRaw (m, RatPoly.mul (ea, eb)))
    end

  fun cycConj (a : cyc_val) : cyc_val =
    let
      val s = cycShrink a
      val m = #conductor s
    in
      if m = 1 then s
      else
        let
          val cs = #coeffs s
          val len = Vector.length cs
          val phi = phiPoly m
          fun build (i, acc) =
            if i >= len then acc
            else
              let val c = Vector.sub (cs, i)
              in
                if Q.isZero c then build (i + 1, acc)
                else
                  let val exp = (m - (i mod m)) mod m
                  in build (i + 1, RatPoly.add (acc, RatPoly.fromCoeffs
                       (Vector.tabulate (exp + 1, fn j => if j = exp then c else Q.zero))))
                  end
              end
          val (_, rem) = RatPoly.divRem (build (0, RatPoly.zero), phi)
        in
          cycShrink {conductor = m, coeffs = padCoeffs (rem, RatPoly.degree phi)}
        end
    end

  fun cycInvOpt (a : cyc_val) : cyc_val option =
    if cycIsZero a then NONE
    else
      let
        val s = cycShrink a
        val m = #conductor s
        val pa = RatPoly.fromCoeffs (#coeffs s)
        val phi = phiPoly m
        val {g, u, ...} = RatPoly.gcdExt (pa, phi)
      in
        if RatPoly.degree g <> 0 then NONE
        else SOME (cycShrink (cycReduceRaw (m, RatPoly.scale (Q.inv (RatPoly.lead g), u))))
      end

  fun cycInv (a : cyc_val) : cyc_val =
    case cycInvOpt a of
      SOME v => v
    | NONE => E.raiseError (E.DivByZero, "ReflectionGroup.cycInv", "division by zero")

  fun cycDiv (a : cyc_val, b : cyc_val) : cyc_val = cycMul (a, cycInv b)

  fun cycToString (a : cyc_val) : string =
    let
      val s = cycShrink a
      val m = #conductor s
      val cs = #coeffs s
    in
      if m = 1 then Q.toString (Vector.sub (cs, 0))
      else "Cyc(" ^ Int.toString m ^ ",["
           ^ String.concatWith "," (Vector.foldr (fn (r, acc) => Q.toString r :: acc) [] cs) ^ "])"
    end

  val cycRingCtx : cyc_val RingCtx.ring_ctx = {
    name = "Q(zeta)",
    isCommutative = true,
    characteristic = z0,
    zero = cycZero,
    one = cycOne,
    isZero = cycIsZero,
    equal = cycEqual,
    compare = cycCompare,
    toString = cycToString,
    add = cycAdd,
    sub = cycSub,
    neg = cycNeg,
    mul = cycMul,
    fromInt = fn k => cycFromRat (Q.fromIntInf k),
    invOpt = cycInvOpt
  }

  val cycFieldCtx : cyc_val RingCtx.field_ctx = {
    ring = cycRingCtx,
    inv = cycInv,
    divF = cycDiv,
    fromRational = cycFromRat
  }

  (* Exact root-of-unity order test in Q(zeta_m): any root of unity in Q(zeta_m) has order dividing lcm(2, m) *)
  fun rootOfUnityOrderOpt (lam : cyc_val) : int option =
    let
      val s = cycShrink lam
      val maxOrd = lcmInt (2, #conductor s)
      fun lp (cur, k) =
        if k > maxOrd then NONE
        else if cycEqual (cur, cycOne) then SOME k
        else lp (cycMul (cur, s), k + 1)
    in
      if cycIsZero s orelse cycEqual (s, cycOne) then NONE
      else lp (s, 1)
    end

  (* ---- Cyclotomic vector & matrix helpers ---- *)

  fun cycIdMat (n : int) : cyc_val MatCtx.mat =
    Vector.tabulate (n, fn i => Vector.tabulate (n, fn j => if i = j then cycOne else cycZero))

  fun cycMatNormalize (m : cyc_val MatCtx.mat) : cyc_val MatCtx.mat =
    Vector.map (Vector.map cycShrink) m

  fun cycVecCompare (u : cyc_val vector, v : cyc_val vector) : order =
    let
      val lu = Vector.length u
      val lv = Vector.length v
    in
      case Int.compare (lu, lv) of
        EQUAL =>
          let
            fun lp i =
              if i >= lu then EQUAL
              else case cycCompare (Vector.sub (u, i), Vector.sub (v, i)) of
                     EQUAL => lp (i + 1)
                   | ord => ord
          in
            lp 0
          end
      | ord => ord
    end

  fun cycMatCompare (a : cyc_val MatCtx.mat, b : cyc_val MatCtx.mat) : order =
    let
      val ra = Vector.length a
      val rb = Vector.length b
    in
      case Int.compare (ra, rb) of
        EQUAL =>
          let
            fun lp i =
              if i >= ra then EQUAL
              else case cycVecCompare (Vector.sub (a, i), Vector.sub (b, i)) of
                     EQUAL => lp (i + 1)
                   | ord => ord
          in
            lp 0
          end
      | ord => ord
    end

  fun cycMatEqual (a : cyc_val MatCtx.mat, b : cyc_val MatCtx.mat) : bool =
    cycMatCompare (a, b) = EQUAL

  fun cycMatMul (a : cyc_val MatCtx.mat, b : cyc_val MatCtx.mat) : cyc_val MatCtx.mat =
    cycMatNormalize (MatCtx.mul cycRingCtx (a, b))

  fun cycMatPow (m : cyc_val MatCtx.mat, k : IntInf.int) : cyc_val MatCtx.mat =
    let
      val n = Vector.length m
      val (base, exp) =
        if IntInf.< (k, z0) then
          (case MatCtx.invOpt cycFieldCtx m of
             SOME inv => cycMatNormalize inv
           | NONE => E.raiseError (E.Singular, "ReflectionGroup.pow", "matrix is singular"),
           IntInf.~ k)
        else (m, k)
      fun lp (b, e, acc) =
        if e = z0 then acc
        else
          let
            val acc' = if IntInf.rem (e, zi 2) = z1 then cycMatMul (acc, b) else acc
            val e' = IntInf.quot (e, zi 2)
          in
            if e' = z0 then acc' else lp (cycMatMul (b, b), e', acc')
          end
    in
      lp (base, exp, cycIdMat n)
    end

  fun cycDot (u : cyc_val vector, v : cyc_val vector) : cyc_val =
    let
      val n = Vector.length u
      fun lp i acc =
        if i >= n then acc
        else lp (i + 1) (cycAdd (acc, cycMul (Vector.sub (u, i), Vector.sub (v, i))))
    in
      lp 0 cycZero
    end

  fun matsConductor (mats : cyc_val MatCtx.mat list) : int =
    List.foldl (fn (m, acc) =>
      Vector.foldl (fn (row, a1) =>
        Vector.foldl (fn (c, a2) => lcmInt (a2, #conductor (cycShrink c))) a1 row) acc m) 1 mats

  (* Normalize a nonzero vector to canonical projective representative (first nonzero entry = 1) *)
  fun normalizeLine (v : cyc_val vector) : cyc_val vector option =
    let
      val n = Vector.length v
      fun findFirst i =
        if i >= n then NONE
        else
          let val x = cycShrink (Vector.sub (v, i))
          in if cycIsZero x then findFirst (i + 1) else SOME x
          end
    in
      case findFirst 0 of
        NONE => NONE
      | SOME pivot =>
          let val invP = cycInv pivot
          in SOME (Vector.map (fn x => cycMul (x, invP)) v)
          end
    end

  (* ---- Pseudo-reflection construction and recognition ---- *)

  fun makePseudoReflection (root : cyc_val vector, coroot : cyc_val vector, ord : int) : pseudo_reflection =
    let
      val n = Vector.length root
      val () =
        if ord < 2 then
          E.raiseError (E.Domain, "ReflectionGroup.makePseudoReflection", "pseudo-reflection order must be >= 2")
        else if n = 0 orelse n <> Vector.length coroot then
          E.raiseError (E.DimensionMismatch, "ReflectionGroup.makePseudoReflection", "root and coroot dimensions invalid")
        else ()
      val rNorm = Vector.map cycShrink root
      val cRaw = Vector.map cycShrink coroot
      val pair = cycDot (rNorm, cRaw)
      val () =
        if cycIsZero pair then
          E.raiseError (E.Domain, "ReflectionGroup.makePseudoReflection", "root-coroot pairing cannot be zero for finite-order reflection")
        else ()
      val eig = cycRoot (ord, 1)
      val scale = cycDiv (cycSub (cycOne, eig), pair)
      val cNorm = Vector.map (fn x => cycMul (scale, x)) cRaw
      val mat =
        Vector.tabulate (n, fn k =>
          Vector.tabulate (n, fn j =>
            let val p = cycMul (Vector.sub (cNorm, k), Vector.sub (rNorm, j))
            in if k = j then cycSub (cycOne, p) else cycNeg p
            end))
    in
      {root = rNorm, coroot = cNorm, order = ord, eigenvalue = eig, matrix = cycMatNormalize mat}
    end

  fun unitaryRefl (rootList : cyc_val list, ord : int) : pseudo_reflection =
    let
      val r = Vector.fromList (List.map cycShrink rootList)
      val c = Vector.map cycConj r
    in
      makePseudoReflection (r, c, ord)
    end

  fun reflsFromCartan (rows : cyc_val list list, orders : int list) : pseudo_reflection list =
    let
      val n = List.length rows
      val cMat = Vector.fromList (List.map (fn row => Vector.fromList (List.map cycShrink row)) rows)
      val ordVec = Vector.fromList orders
    in
      List.tabulate (n, fn i =>
        let
          val ord = Vector.sub (ordVec, i)
          val eig = cycRoot (ord, 1)
          val r = Vector.tabulate (n, fn j => if j = i then cycOne else cycZero)
          val c = Vector.tabulate (n, fn k => Vector.sub (Vector.sub (cMat, k), i))
          val mat =
            Vector.tabulate (n, fn k =>
              Vector.tabulate (n, fn j =>
                let val p = cycMul (Vector.sub (c, k), Vector.sub (r, j))
                in if k = j then cycSub (cycOne, p) else cycNeg p
                end))
        in
          {root = r, coroot = c, order = ord, eigenvalue = eig, matrix = cycMatNormalize mat}
        end)
    end

  fun isPseudoReflection (mat : cyc_val MatCtx.mat) : pseudo_reflection option =
    let
      val n = Vector.length mat
    in
      if n = 0 then NONE
      else if not (Vector.foldl (fn (row, ok) => ok andalso Vector.length row = n) true mat) then NONE
      else
        let
          val diff = MatCtx.subMat cycRingCtx (cycIdMat n, mat)
          val rk = MatCtx.rank cycFieldCtx diff
        in
          if rk <> 1 then NONE
          else
            (* Find a nonzero row r of diff = c^T * r *)
            let
              fun findRow i =
                if i >= n then NONE
                else
                  let
                    val row = Vector.sub (diff, i)
                    fun findCol j =
                      if j >= n then NONE
                      else if not (cycIsZero (Vector.sub (row, j))) then SOME j
                      else findCol (j + 1)
                  in
                    case findCol 0 of
                      SOME j => SOME (i, j, row)
                    | NONE => findRow (i + 1)
                  end
            in
              case findRow 0 of
                NONE => NONE
              | SOME (_, j0, rVec) =>
                  let
                    val r0 = Vector.sub (rVec, j0)
                    val invR0 = cycInv r0
                    val cVec = Vector.tabulate (n, fn k => cycMul (Vector.sub (Vector.sub (diff, k), j0), invR0))
                    val eig = cycSub (cycOne, cycDot (rVec, cVec))
                  in
                    case rootOfUnityOrderOpt eig of
                      NONE => NONE
                    | SOME ord =>
                        SOME {
                          root = Vector.map cycShrink rVec,
                          coroot = Vector.map cycShrink cVec,
                          order = ord,
                          eigenvalue = cycShrink eig,
                          matrix = cycMatNormalize mat
                        }
                  end
            end
        end
    end

  (* ---- General finite reflection group analysis (Solomon degrees + Orlik-Solomon codegrees) ---- *)

  fun enumerateElements (limit : int, dim : int, genMats : cyc_val MatCtx.mat list)
      : (cyc_val MatCtx.mat list, cyc_val MatCtx.mat list) E.decision =
    if limit < 1 then
      E.Undetermined {reason = "maxWeylOrder budget < 1", partial = []}
    else
      let
        val idM = cycIdMat dim
        fun bfs ([], _, _, acc) = E.Decided (List.rev acc)
          | bfs (cur :: qs, seen, cnt, acc) =
              let
                fun step ([], qAcc, sAcc, cAcc, outAcc) = (false, qAcc, sAcc, cAcc, outAcc)
                  | step (g :: gs, qAcc, sAcc, cAcc, outAcc) =
                      let val nxt = cycMatMul (cur, g)
                      in
                        case avlFind cycMatCompare (sAcc, nxt) of
                          SOME _ => step (gs, qAcc, sAcc, cAcc, outAcc)
                        | NONE =>
                            if cAcc + 1 > limit then (true, qAcc, sAcc, cAcc, outAcc)
                            else step (gs, nxt :: qAcc, avlInsert cycMatCompare (sAcc, nxt, ()), cAcc + 1, nxt :: outAcc)
                      end
                val (exceeded, qs', seen', cnt', acc') = step (genMats, qs, seen, cnt, acc)
              in
                if exceeded then
                  E.Undetermined {reason = "reflection group size exceeds maxWeylOrder budget", partial = List.rev acc'}
                else bfs (qs', seen', cnt', acc')
              end
      in
        bfs ([idM], avlInsert cycMatCompare (Leaf, idM, ()), 1, [idM])
      end

  (* Extract positive integer roots of monic polynomial prod (x - e_i) = sum_{k=0}^r (-1)^k a_k x^{r-k} *)
  fun factorPositiveIntRoots (coeffsAsc : IntInf.int vector) : int list =
    let
      val p0 = IntPoly.fromCoeffs coeffsAsc
      fun loop (p, cand, acc) =
        if IntPoly.degree p <= 0 then ListSort.sort Int.compare acc
        else
          let
            val cI = zi cand
          in
            if IntPoly.eval (p, cI) = z0 then
              let
                val lin = IntPoly.fromCoeffs (Vector.fromList [IntInf.~ cI, z1])
                val q = valOf (IntPoly.exactDiv (p, lin))
              in
                loop (q, cand, cand :: acc)
              end
            else loop (p, cand + 1, acc)
          end
    in
      loop (p0, 1, [])
    end

  fun solomonDegreesFromElements (dim : int, rk : int, elts : cyc_val MatCtx.mat list) : int list =
    if rk = 0 then []
    else
      let
        val idM = cycIdMat dim
        fun bump (v, idx) = Vector.tabulate (rk + 1, fn i => if i = idx then IntInf.+ (Vector.sub (v, i), z1) else Vector.sub (v, i))
        val counts =
          List.foldl (fn (m, acc) =>
            let
              val d = MatCtx.subMat cycRingCtx (idM, m)
              val codim = MatCtx.rank cycFieldCtx d
            in
              if codim <= rk then bump (acc, codim) else acc
            end) (Vector.tabulate (rk + 1, fn _ => z0)) elts
        (* Q(x) = sum_{k=0}^rk (-1)^k a_k x^{rk - k} = prod (x - (d_i - 1)) *)
        val polyCoeffs =
          Vector.tabulate (rk + 1, fn j =>
            let
              val k = rk - j
              val ak = Vector.sub (counts, k)
            in
              if k mod 2 = 1 then IntInf.~ ak else ak
            end)
        val exps = factorPositiveIntRoots polyCoeffs
      in
        List.map (fn e => e + 1) exps
      end

  fun orlikSolomonCodegreesFromCoroots (dim : int, rk : int, corootLines : cyc_val vector list) : int list =
    if rk = 0 then []
    else
      let
        (* Build intersection lattice L(A) represented by canonical RREF row matrices of coroot spans *)
        val emptyRref : cyc_val MatCtx.mat = Vector.fromList []
        fun spanRref (mat : cyc_val MatCtx.mat, row : cyc_val vector) : cyc_val MatCtx.mat * int =
          let
            val aug = Vector.concat [mat, Vector.fromList [row]]
            val {echelon, rank = r, ...} = MatCtx.echelonForm cycFieldCtx aug
            val trimmed = Vector.tabulate (r, fn i => Vector.map cycShrink (Vector.sub (echelon, i)))
          in
            (trimmed, r)
          end
        (* Generate all flats grouped by codim = 0..rk *)
        val initFlat = (emptyRref, 0)
        fun bfsFlats ([], seen, allFlats) = allFlats
          | bfsFlats ((flat, codim) :: qs, seen, allFlats) =
              if codim >= rk then bfsFlats (qs, seen, allFlats)
              else
                let
                  fun addLines ([], qAcc, sAcc, fAcc) = (qAcc, sAcc, fAcc)
                    | addLines (ln :: lns, qAcc, sAcc, fAcc) =
                        let val (nxt, c') = spanRref (flat, ln)
                        in
                          if c' <= codim then addLines (lns, qAcc, sAcc, fAcc)
                          else
                            case avlFind cycMatCompare (sAcc, nxt) of
                              SOME _ => addLines (lns, qAcc, sAcc, fAcc)
                            | NONE => addLines (lns, (nxt, c') :: qAcc, avlInsert cycMatCompare (sAcc, nxt, ()), (nxt, c') :: fAcc)
                        end
                  val (qs', seen', flats') = addLines (corootLines, qs, seen, allFlats)
                in
                  bfsFlats (qs', seen', flats')
                end
        val flats =
          ListSort.sort (fn ((_, c1), (_, c2)) => Int.compare (c1, c2))
            (bfsFlats ([initFlat], avlInsert cycMatCompare (Leaf, emptyRref, ()), [initFlat]))
        (* Check rowSpace(Y) subseteq rowSpace(X) *)
        fun isSubFlat (y : cyc_val MatCtx.mat, x : cyc_val MatCtx.mat, rx : int) : bool =
          let
            val ry = Vector.length y
          in
            if ry = 0 then true
            else if ry >= rx then false
            else
              let
                val aug = Vector.concat [x, y]
              in
                MatCtx.rank cycFieldCtx aug = rx
              end
          end
        (* Compute Mobius function mu(V, X) in ascending codim order *)
        fun computeMu ([], acc) = acc
          | computeMu ((x, cx) :: rest, acc) =
              let
                val muVal =
                  if cx = 0 then z1
                  else
                    let
                      val sumBelow =
                        List.foldl (fn ((y, _, my), s) =>
                          if isSubFlat (y, x, cx) then IntInf.+ (s, my) else s) z0 acc
                    in
                      IntInf.~ sumBelow
                    end
              in
                computeMu (rest, (x, cx, muVal) :: acc)
              end
        val muList = computeMu (flats, [])
        (* Characteristic poly chi(A, t) = sum_X mu(V, X) t^{rk - codim(X)} = prod (t - (d_i^* + 1)) *)
        fun coeffAt j =
          let val targetCodim = rk - j
          in
            List.foldl (fn ((_, cx, muVal), s) =>
              if cx = targetCodim then IntInf.+ (s, muVal) else s) z0 muList
          end
        val chiCoeffs = Vector.tabulate (rk + 1, coeffAt)
        val rootsPlus1 = factorPositiveIntRoots chiCoeffs
      in
        List.map (fn v => v - 1) rootsPlus1
      end

  (* ---- Infinite imprimitive Shephard-Todd family G(m, p, n) ---- *)

  fun factInf (n : int) : IntInf.int =
    let fun lp (i, acc) = if i > n then acc else lp (i + 1, IntInf.* (acc, zi i))
    in lp (2, z1)
    end

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    let
      fun lp (base, exp, acc) =
        if exp <= 0 then acc
        else if exp mod 2 = 1 then lp (IntInf.* (base, base), exp div 2, IntInf.* (acc, base))
        else lp (IntInf.* (base, base), exp div 2, acc)
    in
      lp (b, e, z1)
    end

  fun swapRefl (n : int, i : int, j : int, phase : cyc_val) : pseudo_reflection =
    (* Reflection swapping e_i <-> phase * e_j (order 2): root = e_i - phase * e_j, coroot = e_i - conj(phase) * e_j *)
    let
      val r = Vector.tabulate (n, fn k =>
        if k = i then cycOne else if k = j then cycNeg phase else cycZero)
      val c = Vector.tabulate (n, fn k =>
        if k = i then cycOne else if k = j then cycNeg (cycConj phase) else cycZero)
    in
      makePseudoReflection (r, c, 2)
    end

  fun diagRefl (n : int, i : int, ord : int) : pseudo_reflection =
    let
      val r = Vector.tabulate (n, fn k => if k = i then cycOne else cycZero)
    in
      makePseudoReflection (r, r, ord)
    end

  fun shephardToddImprimitive (bdg : budget) ({m, p, n} : {m : int, p : int, n : int}) : t =
    let
      val () =
        if m < 1 orelse p < 1 orelse n < 1 orelse m mod p <> 0 then
          E.raiseError (E.Domain, "ReflectionGroup.shephardToddImprimitive",
            "G(m, p, n) requires m >= 1, p >= 1, n >= 1, and p | m")
        else ()
      val () = MathBudget.checkMatrixDim (#math bdg, "ReflectionGroup.shephardToddImprimitive", n, n)
      val q = m div p
      val ordG = IntInf.quot (IntInf.* (powInf (zi m, n), factInf n), zi p)
      val isTriv = (n = 1 andalso q = 1)
      val rk =
        if isTriv then 0
        else if m = 1 andalso p = 1 then n - 1
        else n
      val degs =
        if isTriv then []
        else if m = 1 andalso p = 1 then List.tabulate (n - 1, fn i => i + 2)
        else
          let val raw = List.tabulate (n - 1, fn i => (i + 1) * m) @ [n * q]
          in ListSort.sort Int.compare raw
          end
      val codegs =
        if isTriv then []
        else if m = 1 andalso p = 1 then List.tabulate (n - 1, fn i => i)
        else if p < m then List.tabulate (n, fn i => i * m)
        else
          let val raw = List.tabulate (n - 1, fn i => i * m) @ [(n - 1) * m - n]
          in ListSort.sort Int.compare raw
          end
      val nRefls = List.foldl (fn (d, a) => a + (d - 1)) 0 degs
      val nHyps = List.foldl (fn (c, a) => a + (c + 1)) 0 codegs
      val genRefs =
        if isTriv then []
        else if n = 1 then [diagRefl (1, 0, q)]
        else
          let
            val swaps = List.tabulate (n - 1, fn i => swapRefl (n, i, i + 1, cycOne))
          in
            if m = 1 then swaps
            else if p = 1 then diagRefl (n, 0, m) :: swaps
            else if p = m then swapRefl (n, 0, 1, cycRoot (m, 1)) :: swaps
            else diagRefl (n, 0, q) :: swapRefl (n, 0, 1, cycRoot (m, 1)) :: swaps
          end
      val isRealFlag = isTriv orelse m <= 2 orelse (n = 2 andalso p = m)
      val isCrystFlag =
        if isTriv then true
        else if n = 1 then (q = 1 orelse q = 2 orelse q = 3 orelse q = 4 orelse q = 6)
        else (m = 1 orelse m = 2 orelse m = 3 orelse m = 4 orelse m = 6)
      val isIrredFlag = (not isTriv) andalso not (m = 2 andalso p = 2 andalso n = 2)
      val isWellGenFlag = (p = 1) orelse (p = m) orelse (n = 1)
    in
      {
        cls = Imprimitive {m = m, p = p, n = n},
        dim = n,
        rank = rk,
        isReal = isRealFlag,
        isCryst = isCrystFlag,
        isIrred = isIrredFlag,
        isWellGen = isWellGenFlag,
        order = ordG,
        cond = matsConductor (List.map #matrix genRefs),
        genRefs = genRefs,
        numRefls = nRefls,
        numHyps = nHyps,
        degrees = degs,
        codegrees = codegs
      }
    end

  (* ---- Real reflection groups from RootSys and CoxeterGroup ---- *)

  fun fromRootSystem (bdg : budget) (rs : root_sys) : t =
    let
      val _ = bdg
      val c = RootSys.cartan rs
      val r = RootSys.rank rs
      val d = RootSys.dimension rs
      val degs = Cartan.fundamentalDegrees c
      val codegs = List.map (fn deg => deg - 2) degs
      val ordG = valOf (Cartan.weylOrderOpt c)
      val nRefls = List.foldl (fn (deg, acc) => acc + (deg - 1)) 0 degs
      val srCyc = RootSys.simpleRootsCyc rs
      val scrCyc = RootSys.simpleCorootsCyc rs
      val genRefs =
        List.tabulate (r, fn i =>
          makePseudoReflection (Vector.sub (srCyc, i), Vector.sub (scrCyc, i), 2))
      val cname = Cartan.formatName (Cartan.name c)
    in
      {
        cls = RealCoxeter cname,
        dim = d,
        rank = r,
        isReal = true,
        isCryst = RootSys.isCrystallographic rs,
        isIrred = RootSys.isIrreducible rs,
        isWellGen = true,
        order = ordG,
        cond = matsConductor (List.map #matrix genRefs),
        genRefs = genRefs,
        numRefls = nRefls,
        numHyps = nRefls,
        degrees = degs,
        codegrees = codegs
      }
    end

  fun fromCoxeterGroup (bdg : budget) (w : coxeter_grp) : t =
    if not (CoxeterGroup.isFinite w) then
      E.raiseError (E.Domain, "ReflectionGroup.fromCoxeterGroup", "reflection group requires a finite Coxeter group")
    else
      fromRootSystem bdg (RootSys.fromCartan bdg (CoxeterGroup.cartan w))

  (* ---- All 34 Exceptional Shephard-Todd Groups G_4 .. G_{37} ---- *)

  fun exceptionalMeta (k : int) :
      {rank : int, order : IntInf.int, degrees : int list, codegrees : int list,
       isReal : bool, isCryst : bool, isWellGen : bool} =
    case k of
      4  => {rank=2, order=zi 24,       degrees=[4,6],                   codegrees=[0,2],                   isReal=false, isCryst=true,  isWellGen=true}
    | 5  => {rank=2, order=zi 72,       degrees=[6,12],                  codegrees=[0,6],                   isReal=false, isCryst=true,  isWellGen=true}
    | 6  => {rank=2, order=zi 48,       degrees=[4,12],                  codegrees=[0,8],                   isReal=false, isCryst=false, isWellGen=true}
    | 7  => {rank=2, order=zi 144,      degrees=[12,12],                 codegrees=[0,12],                  isReal=false, isCryst=false, isWellGen=false}
    | 8  => {rank=2, order=zi 96,       degrees=[8,12],                  codegrees=[0,4],                   isReal=false, isCryst=true,  isWellGen=true}
    | 9  => {rank=2, order=zi 192,      degrees=[8,24],                  codegrees=[0,16],                  isReal=false, isCryst=false, isWellGen=true}
    | 10 => {rank=2, order=zi 288,      degrees=[12,24],                 codegrees=[0,12],                  isReal=false, isCryst=false, isWellGen=true}
    | 11 => {rank=2, order=zi 576,      degrees=[24,24],                 codegrees=[0,24],                  isReal=false, isCryst=false, isWellGen=false}
    | 12 => {rank=2, order=zi 48,       degrees=[6,8],                   codegrees=[0,10],                  isReal=false, isCryst=false, isWellGen=false}
    | 13 => {rank=2, order=zi 96,       degrees=[8,12],                  codegrees=[0,16],                  isReal=false, isCryst=false, isWellGen=false}
    | 14 => {rank=2, order=zi 144,      degrees=[6,24],                  codegrees=[0,18],                  isReal=false, isCryst=false, isWellGen=true}
    | 15 => {rank=2, order=zi 288,      degrees=[12,24],                 codegrees=[0,24],                  isReal=false, isCryst=false, isWellGen=false}
    | 16 => {rank=2, order=zi 600,      degrees=[20,30],                 codegrees=[0,10],                  isReal=false, isCryst=false, isWellGen=true}
    | 17 => {rank=2, order=zi 1200,     degrees=[20,60],                 codegrees=[0,40],                  isReal=false, isCryst=false, isWellGen=true}
    | 18 => {rank=2, order=zi 1800,     degrees=[30,60],                 codegrees=[0,30],                  isReal=false, isCryst=false, isWellGen=true}
    | 19 => {rank=2, order=zi 3600,     degrees=[60,60],                 codegrees=[0,60],                  isReal=false, isCryst=false, isWellGen=false}
    | 20 => {rank=2, order=zi 360,      degrees=[12,30],                 codegrees=[0,18],                  isReal=false, isCryst=false, isWellGen=true}
    | 21 => {rank=2, order=zi 720,      degrees=[12,60],                 codegrees=[0,48],                  isReal=false, isCryst=false, isWellGen=true}
    | 22 => {rank=2, order=zi 240,      degrees=[12,20],                 codegrees=[0,28],                  isReal=false, isCryst=false, isWellGen=false}
    | 23 => {rank=3, order=zi 120,      degrees=[2,6,10],                codegrees=[0,4,8],                 isReal=true,  isCryst=false, isWellGen=true}
    | 24 => {rank=3, order=zi 336,      degrees=[4,6,14],                codegrees=[0,8,10],                isReal=false, isCryst=false, isWellGen=true}
    | 25 => {rank=3, order=zi 648,      degrees=[6,9,12],                codegrees=[0,3,6],                 isReal=false, isCryst=true,  isWellGen=true}
    | 26 => {rank=3, order=zi 1296,     degrees=[6,12,18],               codegrees=[0,6,12],                isReal=false, isCryst=true,  isWellGen=true}
    | 27 => {rank=3, order=zi 2160,     degrees=[6,12,30],               codegrees=[0,18,24],               isReal=false, isCryst=false, isWellGen=true}
    | 28 => {rank=4, order=zi 1152,     degrees=[2,6,8,12],              codegrees=[0,4,6,10],              isReal=true,  isCryst=true,  isWellGen=true}
    | 29 => {rank=4, order=zi 7680,     degrees=[4,8,12,20],             codegrees=[0,8,12,16],             isReal=false, isCryst=true,  isWellGen=true}
    | 30 => {rank=4, order=zi 14400,    degrees=[2,12,20,30],            codegrees=[0,10,18,28],            isReal=true,  isCryst=false, isWellGen=true}
    | 31 => {rank=4, order=zi 46080,    degrees=[8,12,20,24],            codegrees=[0,12,16,28],            isReal=false, isCryst=true,  isWellGen=false}
    | 32 => {rank=4, order=zi 155520,   degrees=[12,18,24,30],           codegrees=[0,6,12,18],             isReal=false, isCryst=true,  isWellGen=true}
    | 33 => {rank=5, order=zi 51840,    degrees=[4,6,10,12,18],          codegrees=[0,6,8,12,14],           isReal=false, isCryst=true,  isWellGen=true}
    | 34 => {rank=6, order=zi 39191040, degrees=[6,12,18,24,30,42],      codegrees=[0,12,18,24,30,36],      isReal=false, isCryst=true,  isWellGen=true}
    | 35 => {rank=6, order=zi 51840,    degrees=[2,5,6,8,9,12],          codegrees=[0,3,4,6,7,10],          isReal=true,  isCryst=true,  isWellGen=true}
    | 36 => {rank=7, order=zi 2903040,  degrees=[2,6,8,10,12,14,18],     codegrees=[0,4,6,8,10,12,16],      isReal=true,  isCryst=true,  isWellGen=true}
    | 37 => {rank=8, order=zi 696729600,degrees=[2,8,12,14,18,20,24,30], codegrees=[0,6,10,12,16,18,22,28], isReal=true,  isCryst=true,  isWellGen=true}
    | _ => E.raiseError (E.Domain, "ReflectionGroup.shephardToddExceptional", "exceptional index must be in 4..37")

  fun mk2GenBmr (a : int, b : int, tau : cyc_val) : pseudo_reflection list =
    let
      val za = cycRoot (a, 1)
      val zb = cycRoot (b, 1)
    in
      reflsFromCartan
        ([[cycSub (cycOne, za), tau],
          [cycOne, cycSub (cycOne, zb)]],
         [a, b])
    end

  fun exceptionalGenerators (bdg : budget, k : int) : pseudo_reflection list =
    let
      val z0C = cycZero
      val z1C = cycOne
      val zm1C = cycFromInt ~1
      val z2C = cycFromInt 2
      val z3C = cycFromInt 3
      fun w3 () = cycRoot (3, 1)
      fun w3_2 () = cycRoot (3, 2)
      fun i4 () = cycRoot (4, 1)
      fun z5 () = cycRoot (5, 1)
      fun s2 () = cycAdd (cycRoot (8, 1), cycRoot (8, 7))
      fun s3 () = cycAdd (cycRoot (12, 1), cycRoot (12, 11))
      fun phi () = cycNeg (cycAdd (cycRoot (5, 2), cycRoot (5, 3)))
      fun sPhi2p1 () = cycMul (cycNeg (i4 ()), cycSub (cycRoot (5, 1), cycRoot (5, 4)))
      fun a7 () = cycAdd (cycAdd (cycRoot (7, 1), cycRoot (7, 2)), cycRoot (7, 4))
      fun coxGen name =
        let val g = fromRootSystem bdg (RootSys.fromName bdg name)
        in #genRefs g
        end
    in
      case k of
        4  => mk2GenBmr (3, 3, cycNeg (w3 ()))
      | 5  => mk2GenBmr (3, 3, cycMul (cycFromInt ~2, w3 ()))
      | 6  => mk2GenBmr (2, 3, cycAdd (cycSub (z1C, w3 ()), cycAdd (cycRoot (12, 1), cycRoot (12, 9))))
      | 7  =>
          let val i = i4 () val r3p1 = cycAdd (s3 (), z1C)
          in [unitaryRefl ([z1C, z0C], 2),
              unitaryRefl ([r3p1, cycAdd (z1C, i)], 3),
              unitaryRefl ([r3p1, cycSub (z1C, i)], 3)]
          end
      | 8  => mk2GenBmr (4, 4, cycNeg (i4 ()))
      | 9  => [unitaryRefl ([z1C, z0C], 4), unitaryRefl ([z1C, cycAdd (z1C, s2 ())], 2)]
      | 10 => mk2GenBmr (3, 4, cycSub (cycNeg (w3 ()), i4 ()))
      | 11 =>
          let val i = i4 () val r3p1 = cycAdd (s3 (), z1C)
          in [unitaryRefl ([s2 (), cycAdd (z1C, i)], 2),
              unitaryRefl ([r3p1, cycAdd (z1C, i)], 3),
              unitaryRefl ([z1C, z0C], 4)]
          end
      | 12 =>
          let val i = i4 () val r2 = s2 ()
          in [unitaryRefl ([cycSub (z1C, r2), zm1C], 2),
              unitaryRefl ([cycSub (z1C, r2), cycNeg i], 2),
              unitaryRefl ([r2, cycNeg (cycAdd (z1C, i))], 2)]
          end
      | 13 =>
          let val i = i4 () val r2 = s2 ()
          in [unitaryRefl ([cycSub (z1C, r2), zm1C], 2),
              unitaryRefl ([cycSub (z1C, r2), cycNeg i], 2),
              unitaryRefl ([z0C, z1C], 2)]
          end
      | 14 =>
          let val i = i4 () val r3p1 = cycAdd (s3 (), z1C)
          in [unitaryRefl ([s2 (), cycAdd (z1C, i)], 2),
              unitaryRefl ([r3p1, cycAdd (z1C, i)], 3)]
          end
      | 15 =>
          let val i = i4 () val r3p1 = cycAdd (s3 (), z1C)
          in [unitaryRefl ([z1C, z0C], 2),
              unitaryRefl ([s2 (), cycAdd (z1C, i)], 2),
              unitaryRefl ([r3p1, cycAdd (z1C, i)], 3)]
          end
      | 16 =>
          let val z5v = z5 ()
          in mk2GenBmr (5, 5, cycSub (cycSub (cycNeg (cycRoot (5, 3)), cycRoot (5, 4)), cycMul (z2C, z5v)))
          end
      | 17 => mk2GenBmr (2, 5, cycAdd (cycSub (z1C, z5 ()), cycAdd (cycRoot (20, 1), cycRoot (20, 13))))
      | 18 => mk2GenBmr (3, 5, cycSub (cycSub (cycAdd (cycRoot (15, 1), cycRoot (15, 7)), w3 ()), z5 ()))
      | 19 =>
          let val i = i4 () val r3p1 = cycAdd (s3 (), z1C)
          in [unitaryRefl ([z1C, z0C], 2),
              unitaryRefl ([r3p1, cycAdd (z1C, i)], 3),
              unitaryRefl ([cycAdd (sPhi2p1 (), phi ()), i], 5)]
          end
      | 20 => mk2GenBmr (3, 3, cycMul (cycNeg (w3 ()), cycAdd (phi (), z1C)))
      | 21 => mk2GenBmr (2, 3, cycAdd (cycSub (z1C, w3 ()), cycAdd (cycRoot (60, 1), cycRoot (60, 49))))
      | 22 =>
          let val i = i4 () val ph = phi ()
          in [unitaryRefl ([z1C, z0C], 2),
              unitaryRefl ([z1C, z1C], 2),
              unitaryRefl ([z3C, cycAdd (cycSub (ph, z1C), cycMul (i, ph))], 2)]
          end
      | 23 => coxGen "H3"
      | 24 =>
          let val a = a7 () val ab = cycConj a
          in reflsFromCartan
               ([[z2C, zm1C, cycNeg a],
                 [zm1C, z2C, zm1C],
                 [cycNeg ab, zm1C, z2C]],
                [2, 2, 2])
          end
      | 25 =>
          let val w = w3 () val d = cycSub (z1C, w) val mw = cycNeg w
          in reflsFromCartan
               ([[d, mw, z0C],
                 [z1C, d, mw],
                 [z0C, z1C, d]],
                [3, 3, 3])
          end
      | 26 =>
          [unitaryRefl ([z1C, zm1C, z0C], 2),
           unitaryRefl ([z1C, z0C, z0C], 3),
           unitaryRefl ([z1C, z1C, z1C], 3)]
      | 27 =>
          let val w = w3 () val w2 = w3_2 () val ph = phi ()
          in reflsFromCartan
               ([[z2C, zm1C, cycNeg (cycMul (w, ph))],
                 [zm1C, z2C, zm1C],
                 [cycNeg (cycMul (w2, ph)), zm1C, z2C]],
                [2, 2, 2])
          end
      | 28 => coxGen "F4"
      | 29 =>
          let val i = i4 ()
          in reflsFromCartan
               ([[z2C, zm1C, i, z0C],
                 [zm1C, z2C, zm1C, z0C],
                 [cycNeg i, zm1C, z2C, zm1C],
                 [z0C, z0C, zm1C, z2C]],
                [2, 2, 2, 2])
          end
      | 30 => coxGen "H4"
      | 31 =>
          let val i = i4 ()
          in [unitaryRefl ([z1C, z0C, z0C, z0C], 2),
              unitaryRefl ([z1C, zm1C, z0C, z0C], 2),
              unitaryRefl ([z0C, z1C, zm1C, z0C], 2),
              unitaryRefl ([z0C, z0C, z1C, zm1C], 2),
              unitaryRefl ([z1C, z1C, z1C, i], 2)]
          end
      | 32 =>
          let val w = w3 () val d = cycSub (z1C, w) val mw = cycNeg w
          in reflsFromCartan
               ([[d, mw, z0C, z0C],
                 [z1C, d, mw, z0C],
                 [z0C, z1C, d, mw],
                 [z0C, z0C, z1C, d]],
                [3, 3, 3, 3])
          end
      | 33 =>
          let val w = w3 () val w2 = w3_2 ()
          in reflsFromCartan
               ([[z2C, zm1C, cycNeg w, zm1C, z0C],
                 [zm1C, z2C, zm1C, z0C, z0C],
                 [cycNeg w2, zm1C, z2C, z0C, zm1C],
                 [zm1C, z0C, z0C, z2C, z0C],
                 [z0C, z0C, zm1C, z0C, z2C]],
                [2, 2, 2, 2, 2])
          end
      | 34 =>
          let val w = w3 () val w2 = w3_2 ()
          in reflsFromCartan
               ([[z2C, zm1C, cycNeg w, zm1C, z0C, z0C],
                 [zm1C, z2C, zm1C, z0C, z0C, z0C],
                 [cycNeg w2, zm1C, z2C, z0C, zm1C, z0C],
                 [zm1C, z0C, z0C, z2C, z0C, zm1C],
                 [z0C, z0C, zm1C, z0C, z2C, z0C],
                 [z0C, z0C, z0C, zm1C, z0C, z2C]],
                [2, 2, 2, 2, 2, 2])
          end
      | 35 => coxGen "E6"
      | 36 => coxGen "E7"
      | 37 => coxGen "E8"
      | _ => E.raiseError (E.Domain, "ReflectionGroup.shephardToddExceptional", "exceptional index must be in 4..37")
    end

  fun shephardToddExceptional (bdg : budget) (k : int) : t =
    let
      val meta = exceptionalMeta k
      val genRefs = exceptionalGenerators (bdg, k)
      val degs = #degrees meta
      val codegs = #codegrees meta
      val nRefls = List.foldl (fn (d, a) => a + (d - 1)) 0 degs
      val nHyps = List.foldl (fn (c, a) => a + (c + 1)) 0 codegs
    in
      {
        cls = Exceptional k,
        dim = #rank meta,
        rank = #rank meta,
        isReal = #isReal meta,
        isCryst = #isCryst meta,
        isIrred = true,
        isWellGen = #isWellGen meta,
        order = #order meta,
        cond = matsConductor (List.map #matrix genRefs),
        genRefs = genRefs,
        numRefls = nRefls,
        numHyps = nHyps,
        degrees = degs,
        codegrees = codegs
      }
    end

  (* ---- Custom pseudo-reflection groups, direct products, and reflection subgroups ---- *)

  fun dedupLines (vecs : cyc_val vector list) : cyc_val vector list =
    let
      fun loop ([], _, acc) = List.rev acc
        | loop (v :: vs, seen, acc) =
            case normalizeLine v of
              NONE => loop (vs, seen, acc)
            | SOME nv =>
                case avlFind cycVecCompare (seen, nv) of
                  SOME _ => loop (vs, seen, acc)
                | NONE => loop (vs, avlInsert cycVecCompare (seen, nv, ()), nv :: acc)
    in
      loop (vecs, Leaf, [])
    end

  fun fromPseudoReflections (bdg : budget) (dim : int, refs : pseudo_reflection list) : t =
    let
      val () =
        if dim < 0 then E.raiseError (E.Domain, "ReflectionGroup.fromPseudoReflections", "dimension must be >= 0")
        else MathBudget.checkMatrixDim (#math bdg, "ReflectionGroup.fromPseudoReflections", dim, dim)
      val () =
        List.app (fn pr =>
          if Vector.length (#root pr) <> dim orelse Vector.length (#coroot pr) <> dim
             orelse Vector.length (#matrix pr) <> dim then
            E.raiseError (E.DimensionMismatch, "ReflectionGroup.fromPseudoReflections", "pseudo-reflection dimension mismatch")
          else if #order pr < 2 then
            E.raiseError (E.Domain, "ReflectionGroup.fromPseudoReflections", "pseudo-reflection order must be >= 2")
          else ()) refs
    in
      if List.null refs then
        {
          cls = CustomReflection,
          dim = dim,
          rank = 0,
          isReal = true,
          isCryst = true,
          isIrred = false,
          isWellGen = true,
          order = z1,
          cond = 1,
          genRefs = [],
          numRefls = 0,
          numHyps = 0,
          degrees = [],
          codegrees = []
        }
      else
        let
          val genMats = List.map #matrix refs
          val rootMat = Vector.fromList (List.map #root refs)
          val rk = MatCtx.rank cycFieldCtx rootMat
          val elts =
            case enumerateElements (#maxWeylOrder bdg, dim, genMats) of
              E.Decided es => es
            | E.Undetermined _ =>
                E.raiseError (E.Budget, "ReflectionGroup.fromPseudoReflections",
                  "generated reflection group exceeds maxWeylOrder budget")
          val allRefls = List.mapPartial isPseudoReflection elts
          val hypLines = dedupLines (List.map #coroot allRefls)
          val degs = solomonDegreesFromElements (dim, rk, elts)
          val codegs = orlikSolomonCodegreesFromCoroots (dim, rk, hypLines)
          val allReal =
            List.all (fn pr =>
              #order pr = 2 andalso
              let
                val m = #matrix pr
                fun rowOk i =
                  if i >= dim then true
                  else
                    let
                      val row = Vector.sub (m, i)
                      fun colOk j =
                        if j >= dim then true
                        else
                          let val x = Vector.sub (row, j)
                          in cycEqual (x, cycConj x) andalso colOk (j + 1)
                          end
                    in colOk 0 andalso rowOk (i + 1)
                    end
              in rowOk 0
              end) allRefls
          val cond = matsConductor genMats
          val isCrystFlag = cond = 1 orelse cond = 3 orelse cond = 4 orelse cond = 6
          (* Irreducibility check on essential space: no proper subset of generating roots orthogonal to rest *)
          val isIrredFlag =
            rk > 0 andalso
            let
              val k = List.length refs
              val refVec = Vector.fromList refs
              fun connected (i, j) =
                not (cycIsZero (cycDot (#root (Vector.sub (refVec, i)), #coroot (Vector.sub (refVec, j)))))
                orelse not (cycIsZero (cycDot (#root (Vector.sub (refVec, j)), #coroot (Vector.sub (refVec, i)))))
              fun bfs ([], vis, cnt) = cnt = k
                | bfs (u :: qs, vis, cnt) =
                    let
                      fun scan (v, qAcc, vAcc, cAcc) =
                        if v >= k then (qAcc, vAcc, cAcc)
                        else if Vector.sub (vAcc, v) orelse not (connected (u, v)) then
                          scan (v + 1, qAcc, vAcc, cAcc)
                        else
                          scan (v + 1, v :: qAcc,
                                Vector.tabulate (k, fn idx => idx = v orelse Vector.sub (vAcc, idx)),
                                cAcc + 1)
                      val (qs', vis', cnt') = scan (0, qs, vis, cnt)
                    in
                      bfs (qs', vis', cnt')
                    end
            in
              bfs ([0], Vector.tabulate (k, fn idx => idx = 0), 1)
            end
          val isWellGenFlag = List.length refs <= rk
        in
          {
            cls = CustomReflection,
            dim = dim,
            rank = rk,
            isReal = allReal,
            isCryst = isCrystFlag,
            isIrred = isIrredFlag,
            isWellGen = isWellGenFlag,
            order = zi (List.length elts),
            cond = cond,
            genRefs = refs,
            numRefls = List.length allRefls,
            numHyps = List.length hypLines,
            degrees = degs,
            codegrees = codegs
          }
        end
    end

  fun fromRootCorootMatrices
        (bdg : budget)
        ({roots, coroots, orders} : {roots : cyc_val MatCtx.mat, coroots : cyc_val MatCtx.mat, orders : int vector}) : t =
    let
      val k = Vector.length roots
      val () =
        if k <> Vector.length coroots orelse k <> Vector.length orders then
          E.raiseError (E.DimensionMismatch, "ReflectionGroup.fromRootCorootMatrices", "roots, coroots, and orders length mismatch")
        else ()
      val dim = if k = 0 then 0 else Vector.length (Vector.sub (roots, 0))
      val refs = List.tabulate (k, fn i =>
        makePseudoReflection (Vector.sub (roots, i), Vector.sub (coroots, i), Vector.sub (orders, i)))
    in
      fromPseudoReflections bdg (dim, refs)
    end

  fun directProduct (g1 : t, g2 : t) : t =
    let
      val d1 = #dim g1
      val d2 = #dim g2
      val d = d1 + d2
      fun liftLeft (pr : pseudo_reflection) : pseudo_reflection =
        let
          val r = Vector.tabulate (d, fn i => if i < d1 then Vector.sub (#root pr, i) else cycZero)
          val c = Vector.tabulate (d, fn i => if i < d1 then Vector.sub (#coroot pr, i) else cycZero)
          val m = MatCtx.directSum cycRingCtx [#matrix pr, cycIdMat d2]
        in
          {root = r, coroot = c, order = #order pr, eigenvalue = #eigenvalue pr, matrix = m}
        end
      fun liftRight (pr : pseudo_reflection) : pseudo_reflection =
        let
          val r = Vector.tabulate (d, fn i => if i >= d1 then Vector.sub (#root pr, i - d1) else cycZero)
          val c = Vector.tabulate (d, fn i => if i >= d1 then Vector.sub (#coroot pr, i - d1) else cycZero)
          val m = MatCtx.directSum cycRingCtx [cycIdMat d1, #matrix pr]
        in
          {root = r, coroot = c, order = #order pr, eigenvalue = #eigenvalue pr, matrix = m}
        end
      fun flattenCls (Composite xs) = xs
        | flattenCls x = [x]
    in
      {
        cls = Composite (flattenCls (#cls g1) @ flattenCls (#cls g2)),
        dim = d,
        rank = #rank g1 + #rank g2,
        isReal = #isReal g1 andalso #isReal g2,
        isCryst = #isCryst g1 andalso #isCryst g2,
        isIrred = false,
        isWellGen = #isWellGen g1 andalso #isWellGen g2,
        order = IntInf.* (#order g1, #order g2),
        cond = lcmInt (#cond g1, #cond g2),
        genRefs = List.map liftLeft (#genRefs g1) @ List.map liftRight (#genRefs g2),
        numRefls = #numRefls g1 + #numRefls g2,
        numHyps = #numHyps g1 + #numHyps g2,
        degrees = ListSort.sort Int.compare (#degrees g1 @ #degrees g2),
        codegrees = ListSort.sort Int.compare (#codegrees g1 @ #codegrees g2)
      }
    end

  fun reflectionSubgroup (bdg : budget) (g : t, genIndices : int list) : t =
    let
      val gens = Vector.fromList (#genRefs g)
      val k = Vector.length gens
      val () =
        List.app (fn idx =>
          if idx < 1 orelse idx > k then
            E.raiseError (E.Domain, "ReflectionGroup.reflectionSubgroup", "generator index out of range: " ^ Int.toString idx)
          else ()) genIndices
      val uniq = ListSort.sortUnique Int.compare genIndices
      val subRefs = List.map (fn idx => Vector.sub (gens, idx - 1)) uniq
    in
      fromPseudoReflections bdg (#dim g, subRefs)
    end

  (* ---- Inspection, reflections, elements, AlgClosure, and RingCtx.group_ctx ---- *)

  fun classification (g : t) : st_class = #cls g
  fun dimension (g : t) : int = #dim g
  fun rank (g : t) : int = #rank g
  fun isReal (g : t) : bool = #isReal g
  fun isCrystallographic (g : t) : bool = #isCryst g
  fun isIrreducible (g : t) : bool = #isIrred g
  fun isWellGenerated (g : t) : bool = #isWellGen g
  fun order (g : t) : IntInf.int = #order g
  fun conductor (g : t) : int = #cond g
  fun generators (g : t) : cyc_val MatCtx.mat list = List.map #matrix (#genRefs g)
  fun generatingReflections (g : t) : pseudo_reflection list = #genRefs g

  fun roots (g : t) : cyc_val MatCtx.mat =
    Vector.fromList (List.map #root (#genRefs g))

  fun coroots (g : t) : cyc_val MatCtx.mat =
    Vector.fromList (List.map #coroot (#genRefs g))

  fun numReflections (g : t) : int = #numRefls g
  fun numHyperplanes (g : t) : int = #numHyps g
  fun fundamentalDegrees (g : t) : int list = #degrees g
  fun fundamentalCodegrees (g : t) : int list = #codegrees g

  fun steinbergPoincarePoly (g : t) : IntPoly.t =
    List.foldl (fn (d, acc) =>
      IntPoly.mul (acc, IntPoly.fromCoeffs (Vector.fromList [z1, zi (d - 1)])))
      IntPoly.one (#degrees g)

  fun elements (bdg : budget) (g : t) : (cyc_val MatCtx.mat list, cyc_val MatCtx.mat list) E.decision =
    enumerateElements (#maxWeylOrder bdg, #dim g, generators g)

  (* Enumerate all pseudo-reflections by conjugation closure of generator powers *)
  fun pseudoReflections (bdg : budget) (g : t) : (pseudo_reflection list, pseudo_reflection list) E.decision =
    let
      val limit = #maxWeylOrder bdg
      val genMats = generators g
      val genInvs = List.map (fn m => cycMatNormalize (valOf (MatCtx.invOpt cycFieldCtx m))) genMats
      val genPairs = ListPair.zip (genMats, genInvs)
      (* Seed with all nontrivial powers s_i^e (1 <= e < ord(s_i)) of generating reflections *)
      val seedMats =
        List.concat (List.map (fn pr =>
          let
            val m = #matrix pr
            val ord = #order pr
            fun pows (k, cur, acc) =
              if k >= ord then List.rev acc
              else pows (k + 1, cycMatMul (cur, m), cur :: acc)
          in
            pows (1, m, [])
          end) (#genRefs g))
      fun initFold ([], seen, cnt, acc) = (seen, cnt, acc)
        | initFold (m :: ms, seen, cnt, acc) =
            case avlFind cycMatCompare (seen, m) of
              SOME _ => initFold (ms, seen, cnt, acc)
            | NONE =>
                let val pr = valOf (isPseudoReflection m)
                in initFold (ms, avlInsert cycMatCompare (seen, m, pr), cnt + 1, pr :: acc)
                end
      val (initSeen, initCnt, initList) = initFold (seedMats, Leaf, 0, [])
    in
      if initCnt > limit then
        E.Undetermined {reason = "pseudo-reflection count exceeds maxWeylOrder budget", partial = List.take (initList, Int.max (0, limit))}
      else
        let
          fun bfs ([], _, _, acc) = E.Decided (List.rev acc)
            | bfs (cur :: qs, seen, cnt, acc) =
                let
                  val m = #matrix cur
                  fun conjAll ([], qAcc, sAcc, cAcc, outAcc) = (false, qAcc, sAcc, cAcc, outAcc)
                    | conjAll ((gm, ginv) :: gs, qAcc, sAcc, cAcc, outAcc) =
                        let val cMat = cycMatMul (cycMatMul (ginv, m), gm)
                        in
                          case avlFind cycMatCompare (sAcc, cMat) of
                            SOME _ => conjAll (gs, qAcc, sAcc, cAcc, outAcc)
                          | NONE =>
                              if cAcc + 1 > limit then (true, qAcc, sAcc, cAcc, outAcc)
                              else
                                let val pr = valOf (isPseudoReflection cMat)
                                in conjAll (gs, pr :: qAcc, avlInsert cycMatCompare (sAcc, cMat, pr), cAcc + 1, pr :: outAcc)
                                end
                        end
                  val (exceeded, qs', seen', cnt', acc') = conjAll (genPairs, qs, seen, cnt, acc)
                in
                  if exceeded then
                    E.Undetermined {reason = "pseudo-reflection count exceeds maxWeylOrder budget", partial = List.rev acc'}
                  else bfs (qs', seen', cnt', acc')
                end
        in
          case bfs (initList, initSeen, initCnt, initList) of
            E.Undetermined u => E.Undetermined u
          | E.Decided found =>
              if List.length found = #numRefls g then E.Decided found
              else
                (* Fallback to full element scan if non-conjugate reflection exists in custom group *)
                (case elements bdg g of
                   E.Undetermined {reason, partial} =>
                     E.Undetermined {reason = reason, partial = List.mapPartial isPseudoReflection partial}
                 | E.Decided es => E.Decided (List.mapPartial isPseudoReflection es))
        end
    end

  fun toAlgClosureMatrices (g : t) : Q.t AlgClosure.closure * Q.t AlgClosure.elt MatCtx.mat list =
    let
      val ac0 = AlgClosure.init (MathBudget.default, RingCtx.ratFieldCtx)
      val mats = generators g
      val lcmCond = matsConductor mats
      val (ac1, zetaOpt) =
        if lcmCond = 1 then (ac0, NONE)
        else
          let
            val phi = SpecialPoly.cyclo lcmCond
            val coeffs = Vector.map (fn c => AlgClosure.fromBase (ac0, Q.fromIntInf c)) (IntPoly.toCoeffs phi)
            val (ac', z) = AlgClosure.adjoinRoot (ac0, coeffs)
          in
            (ac', SOME z)
          end
      fun evalCyc (c : cyc_val) : Q.t AlgClosure.elt =
        case zetaOpt of
          NONE => AlgClosure.fromBase (ac1, Vector.sub (#coeffs (cycShrink c), 0))
        | SOME z =>
            let
              val emb = cycEmbedRaw (cycShrink c, lcmCond)
              val cs = #coeffs emb
              val n = Vector.length cs
              fun horner (k, acc) =
                if k < 0 then acc
                else
                  let val ck = AlgClosure.fromBase (ac1, Vector.sub (cs, k))
                  in horner (k - 1, AlgClosure.add (ac1, AlgClosure.mul (ac1, acc, z), ck))
                  end
            in
              horner (n - 1, AlgClosure.zero ac1)
            end
    in
      (ac1, List.map (fn m => Vector.map (Vector.map evalCyc) m) mats)
    end

  fun matToString (m : cyc_val MatCtx.mat) : string =
    "[" ^ String.concatWith "; "
      (Vector.foldr (fn (row, acc) =>
        ("[" ^ String.concatWith ", " (Vector.foldr (fn (c, a) => cycToString c :: a) [] row) ^ "]") :: acc) [] m)
    ^ "]"

  fun groupCtx (g : t) : cyc_val MatCtx.mat RingCtx.group_ctx =
    let
      val d = #dim g
      val idM = cycIdMat d
      val gens = generators g
      val isAb =
        let
          fun allPairs [] = true
            | allPairs (a :: rest) =
                List.all (fn b => cycMatEqual (cycMatMul (a, b), cycMatMul (b, a))) rest
                andalso allPairs rest
        in
          allPairs gens
        end
    in
      {
        name = "ReflectionGroup(dim=" ^ Int.toString d ^ ",ord=" ^ IntInf.toString (#order g) ^ ")",
        isAbelian = isAb,
        identity = idM,
        isIdentity = fn m => cycMatEqual (m, idM),
        equal = cycMatEqual,
        compare = cycMatCompare,
        toString = matToString,
        mul = cycMatMul,
        inv = fn m =>
          (case MatCtx.invOpt cycFieldCtx m of
             SOME inv => cycMatNormalize inv
           | NONE => E.raiseError (E.Singular, "ReflectionGroup.groupCtx.inv", "matrix is singular")),
        pow = cycMatPow,
        orderOpt = SOME (#order g),
        randomOpt = NONE
      }
    end
end
