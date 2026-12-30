(* Ordinary and Brauer character tables of finite groups (`H100`): exact
   cyclotomic arithmetic with minimal conductor reduction and `AlgClosure`
   lifting, Dixon-Schneider ordinary character table algorithm with full row/
   column orthogonality self-certification, character ring operations
   (including Murnaghan-Nakayama Schur-functor symmetrization, Newton-identity
   determinants, Frobenius-Schur indicators, induction/restriction/inflation),
   Brauer character tables via `MeatAxe` over Conway splitting fields with
   decomposition matrices, Cartan matrices, and `p`-blocks, Brauer-Witt Schur
   indices, and rational character tables.

   Pure SML '97 with zero `lib/math/nf` dependency, zero primitives, zero FFI,
   zero top-level open, and zero module-level mutable state.

   Implements: CHAR_TABLE *)

structure CharTable :> CHAR_TABLE =
struct
  (* ---- Types ---- *)

  type budget = {
    math : MathBudget.t,
    maxAlgDim : int,
    maxGbDegree : int,
    maxGbPolys : int,
    maxGbOverlaps : int,
    maxResolutionDeg : int,
    maxCliffordDim : int,
    maxGroupOrder : int
  }

  type cyc_val = {
    conductor : int,
    coeffs : Rational.t vector
  }

  type 'g class_info = {
    index : int,
    rep : 'g,
    elemOrder : IntInf.int,
    classSize : IntInf.int,
    centralizerOrder : IntInf.int,
    powerMap : (int * int) list
  }

  type char_elt = cyc_val vector

  type 'g t = {
    gCtx : 'g RingCtx.group_ctx,
    groupOrder : IntInf.int,
    exponent : IntInf.int,
    classes : 'g class_info vector,
    irreducibles : char_elt vector,
    classOfFn : 'g -> int,
    gens : 'g list,
    elementsOpt : {
      elts : 'g vector,
      elemClass : int vector,
      wordOf : int list vector,
      repElemIdx : int vector,
      permRepOpt : (int * ('g -> Perm.t)) option
    } option
  }

  type p_block = {
    blockId : int,
    defect : int,
    ordinaryIndices : int list,
    brauerIndices : int list
  }

  type 'g brauer_table = {
    prime : IntInf.int,
    pRegularClasses : int vector,
    irreducibles : char_elt vector,
    decompositionMatrix : IntMat.t,
    cartanMatrix : IntMat.t,
    blocks : p_block list
  }

  type schur_info = {
    index : int,
    localIndices : (IntInf.int * int) list,
    realIndex : int
  }

  type rational_char_table = {
    irreducibles : IntInf.int vector vector,
    schurIndices : int vector,
    galoisOrbitSizes : int vector
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  (* ---- Small integer helpers ---- *)

  fun gcdInt (a : int, b : int) : int =
    let
      fun go (x, y) = if y = 0 then x else go (y, x mod y)
    in
      go (Int.abs a, Int.abs b)
    end

  fun lcmInt (a : int, b : int) : int =
    if a = 0 orelse b = 0 then 0
    else (Int.abs a div gcdInt (a, b)) * Int.abs b

  fun intInfSqrt (n : IntInf.int) : IntInf.int =
    if IntInf.<= (n, zeroI) then zeroI
    else
      let
        fun newton x =
          let val x1 = IntInf.div (IntInf.+ (x, IntInf.div (n, x)), twoI) in
            if IntInf.>= (x1, x) then x else newton x1
          end
      in
        newton n
      end

  fun pValuation (p : IntInf.int, n : IntInf.int) : int =
    if n = zeroI then 0
    else
      let
        fun go (x, acc) =
          if IntInf.mod (x, p) = zeroI then go (IntInf.div (x, p), acc + 1)
          else acc
      in
        go (IntInf.abs n, 0)
      end

  fun pPrimePart (p : IntInf.int, n : IntInf.int) : IntInf.int =
    let
      fun go x =
        if IntInf.mod (x, p) = zeroI then go (IntInf.div (x, p))
        else x
    in
      go (IntInf.abs n)
    end

  fun distinctPrimeDivisorsInt (n : int) : int list =
    let
      val facs = #factors (FactorInt.factorInt (IntInf.fromInt n))
    in
      List.map (fn (p, _) => IntInf.toInt p) facs
    end

  fun primRootModOddPrime (p : int) : int =
    let
      val phi = p - 1
      val pFacs = distinctPrimeDivisorsInt phi
      fun powMod (b, e) =
        let
          fun go (base, k, acc) =
            if k <= 0 then acc
            else
              let
                val acc' = if k mod 2 = 1 then (acc * base) mod p else acc
              in
                go ((base * base) mod p, k div 2, acc')
              end
        in
          go (b mod p, e, 1)
        end
      fun tryG g =
        if g >= p then 1
        else if List.all (fn q => powMod (g, phi div q) <> 1) pFacs then g
        else tryG (g + 1)
    in
      tryG 2
    end

  (* Solve x = a (mod m1), x = b (mod m2) for coprime m1, m2 > 0 *)
  fun crtPair (a : int, m1 : int, b : int, m2 : int) : int =
    let
      val {u, ...} = FactorInt.gcdExt (IntInf.fromInt m1, IntInf.fromInt m2)
      val m12 = IntInf.* (IntInf.fromInt m1, IntInf.fromInt m2)
      val diff = IntInf.mod (IntInf.- (IntInf.fromInt b, IntInf.fromInt a), IntInf.fromInt m2)
      val t = IntInf.mod (IntInf.* (diff, u), IntInf.fromInt m2)
      val res = IntInf.mod (IntInf.+ (IntInf.fromInt a, IntInf.* (IntInf.fromInt m1, t)), m12)
    in
      IntInf.toInt res
    end

  fun posMod (a : int, m : int) : int =
    let val r = a mod m in
      if r < 0 then r + m else r
    end

  fun multOrderMod (a : IntInf.int, m : IntInf.int) : int =
    if m = oneI then 1
    else
      let
        val a0 = IntInf.mod (a, m)
        fun go (cur, k) =
          if cur = oneI then k
          else go (IntInf.mod (IntInf.* (cur, a0), m), k + 1)
      in
        go (a0, 1)
      end

  (* ---- Exact cyclotomic arithmetic (`cyc_val`) ---- *)

  val cycZero : cyc_val = {conductor = 1, coeffs = Vector.fromList [Rational.zero]}
  val cycOne : cyc_val = {conductor = 1, coeffs = Vector.fromList [Rational.one]}

  fun cycloPolyRat (m : int) : Rational.t vector =
    Vector.map Rational.fromIntInf (IntPoly.toCoeffs (SpecialPoly.cyclo m))

  (* Reduce rational polynomial `cs` modulo monic `Phi_m(x)` into exact length `phi(m)` vector *)
  fun reduceModCyclo (m : int, cs : Rational.t vector) : Rational.t vector =
    let
      val phiM = cycloPolyRat m
      val deg = Vector.length phiM - 1
      val len = Vector.length cs
      val work = Array.tabulate (Int.max (len, deg), fn i =>
        if i < len then Vector.sub (cs, i) else Rational.zero)
      fun reduceTop i =
        if i < deg then ()
        else
          let val ci = Array.sub (work, i) in
            if Rational.isZero ci then reduceTop (i - 1)
            else
              let
                val shift = i - deg
                fun subLoop j =
                  if j >= deg then ()
                  else
                    let val pj = Vector.sub (phiM, j) in
                      if not (Rational.isZero pj) then
                        Array.update (work, shift + j,
                          Rational.- (Array.sub (work, shift + j), Rational.* (ci, pj)))
                      else ();
                      subLoop (j + 1)
                    end
              in
                subLoop 0;
                Array.update (work, i, Rational.zero);
                reduceTop (i - 1)
              end
          end
      val () = reduceTop (Array.length work - 1)
    in
      Vector.tabulate (deg, fn i => Array.sub (work, i))
    end

  fun polyVecEqual (a : Rational.t vector, b : Rational.t vector) : bool =
    let val n = Vector.length a in
      n = Vector.length b andalso
      let
        fun go i =
          if i >= n then true
          else Vector.sub (a, i) = Vector.sub (b, i) andalso go (i + 1)
      in
        go 0
      end
    end

  fun isConstCoeffs (cs : Rational.t vector) : bool =
    let
      val n = Vector.length cs
      fun go i =
        if i >= n then true
        else Rational.isZero (Vector.sub (cs, i)) andalso go (i + 1)
    in
      go 1
    end

  (* Apply Galois automorphism zeta_m |-> zeta_m^k (gcd(k, m) = 1) without conductor minimization *)
  fun galoisRaw (m : int, cs : Rational.t vector, k : int) : Rational.t vector =
    let
      val k0 = posMod (k, m)
      val deg = Vector.length cs
      val acc = Array.array (m, Rational.zero)
      fun fill i =
        if i >= deg then ()
        else
          let val ci = Vector.sub (cs, i) in
            if not (Rational.isZero ci) then
              let val idx = (i * k0) mod m in
                Array.update (acc, idx, Rational.+ (Array.sub (acc, idx), ci))
              end
            else ();
            fill (i + 1)
          end
      val () = fill 0
    in
      reduceModCyclo (m, Array.vector acc)
    end

  (* Canonicalize to unique minimal conductor `c` (`c mod 4 <> 2`) and length `phi(c)` vector *)
  fun cycCanonicalize (m0 : int, cs0 : Rational.t vector) : cyc_val =
    let
      val () =
        if m0 < 1 then
          MathError.raiseError (MathError.Domain, "CharTable.cyc", "cyclotomic conductor must be >= 1")
        else ()
      fun minimize (m : int, cs : Rational.t vector) : cyc_val =
        if m = 1 then
          {conductor = 1, coeffs = Vector.fromList [if Vector.length cs = 0 then Rational.zero else Vector.sub (cs, 0)]}
        else if isConstCoeffs cs then
          {conductor = 1, coeffs = Vector.fromList [Vector.sub (cs, 0)]}
        else if m mod 4 = 2 then
          (* m = 2*d with d odd: zeta_{2d} = -zeta_d^{(d+1)/2} *)
          let
            val d = m div 2
            val step = (d + 1) div 2
            val len = Vector.length cs
            val acc = Array.array (d, Rational.zero)
            fun fill i =
              if i >= len then ()
              else
                let val ci = Vector.sub (cs, i) in
                  if not (Rational.isZero ci) then
                    let
                      val signedC = if i mod 2 = 1 then Rational.~ ci else ci
                      val idx = (i * step) mod d
                    in
                      Array.update (acc, idx, Rational.+ (Array.sub (acc, idx), signedC))
                    end
                  else ();
                  fill (i + 1)
                end
            val () = fill 0
          in
            minimize (d, reduceModCyclo (d, Array.vector acc))
          end
        else
          let
            val primes = distinctPrimeDivisorsInt m
            fun tryPrimes [] = {conductor = m, coeffs = cs}
              | tryPrimes (p :: ps) =
                  let val d = m div p in
                    if d mod p = 0 then
                      (* Phi_{p*d}(x) = Phi_d(x^p) => in Q(zeta_d) iff all non-multiples of p vanish *)
                      let
                        val len = Vector.length cs
                        fun allNonMultZero i =
                          if i >= len then true
                          else if i mod p <> 0 andalso not (Rational.isZero (Vector.sub (cs, i))) then false
                          else allNonMultZero (i + 1)
                      in
                        if allNonMultZero 0 then
                          let
                            val phiD = len div p
                            val subCs = Vector.tabulate (phiD, fn j => Vector.sub (cs, j * p))
                          in
                            minimize (d, subCs)
                          end
                        else tryPrimes ps
                      end
                    else
                      (* p is odd and gcd(p, d) = 1: check Galois generator of Gal(Q(zeta_m)/Q(zeta_d)) *)
                      let
                        val g = primRootModOddPrime p
                        val kGen = crtPair (1, d, g, p)
                        val img = galoisRaw (m, cs, kGen)
                      in
                        if not (polyVecEqual (img, cs)) then tryPrimes ps
                        else
                          (* Express cs in basis {zeta_d^j = zeta_m^{j*p} mod Phi_m : 0 <= j < phi(d)} *)
                          let
                            val phiD = IntInf.toInt (ArithFn.eulerPhi (IntInf.fromInt d))
                            val phiM = Vector.length cs
                            val basisMat =
                              Vector.tabulate (phiD, fn j =>
                                let
                                  val mono = Array.array (j * p + 1, Rational.zero)
                                  val () = Array.update (mono, j * p, Rational.one)
                                in
                                  reduceModCyclo (m, Array.vector mono)
                                end)
                            val target = Vector.fromList [cs]
                          in
                            case MatCtx.inverseImage RingCtx.ratFieldCtx (basisMat, target) of
                              NONE => tryPrimes ps
                            | SOME sol =>
                                let val subCs = Vector.sub (sol, 0) in
                                  if Vector.length subCs = phiD then
                                    minimize (d, subCs)
                                  else tryPrimes ps
                                end
                          end
                      end
                  end
          in
            tryPrimes primes
          end
    in
      minimize (m0, reduceModCyclo (m0, cs0))
    end

  fun cycNormalize (a : cyc_val) : cyc_val =
    cycCanonicalize (#conductor a, #coeffs a)

  fun cycFromRat (q : Rational.t) : cyc_val =
    {conductor = 1, coeffs = Vector.fromList [q]}

  fun cycRootOfUnity (m : int, k : int) : cyc_val =
    if m < 1 then
      MathError.raiseError (MathError.Domain, "CharTable.cycRootOfUnity", "order m must be >= 1")
    else
      let
        val k0 = posMod (k, m)
        val g = gcdInt (m, k0)
        val m' = m div g
        val k' = k0 div g
      in
        if m' = 1 then cycOne
        else if m' = 2 then cycFromRat (Rational.fromInt ~1)
        else
          let
            val arr = Array.array (k' + 1, Rational.zero)
            val () = Array.update (arr, k', Rational.one)
          in
            cycCanonicalize (m', Array.vector arr)
          end
      end

  fun liftToConductor (a : cyc_val, targetM : int) : Rational.t vector =
    let
      val m = #conductor a
      val cs = #coeffs a
    in
      if m = targetM then reduceModCyclo (targetM, cs)
      else
        let
          val ratio = targetM div m
          val len = Vector.length cs
          val acc = Array.array (targetM, Rational.zero)
          fun fill i =
            if i >= len then ()
            else
              let val ci = Vector.sub (cs, i) in
                if not (Rational.isZero ci) then
                  let val idx = (i * ratio) mod targetM in
                    Array.update (acc, idx, Rational.+ (Array.sub (acc, idx), ci))
                  end
                else ();
                fill (i + 1)
              end
          val () = fill 0
        in
          reduceModCyclo (targetM, Array.vector acc)
        end
    end

  fun cycAdd (a0 : cyc_val, b0 : cyc_val) : cyc_val =
    let
      val a = cycNormalize a0
      val b = cycNormalize b0
      val m1 = #conductor a
      val m2 = #conductor b
    in
      if m1 = 1 andalso m2 = 1 then
        cycFromRat (Rational.+ (Vector.sub (#coeffs a, 0), Vector.sub (#coeffs b, 0)))
      else
        let
          val L = lcmInt (m1, m2)
          val va = liftToConductor (a, L)
          val vb = liftToConductor (b, L)
          val n = Vector.length va
          val sumV = Vector.tabulate (n, fn i => Rational.+ (Vector.sub (va, i), Vector.sub (vb, i)))
        in
          cycCanonicalize (L, sumV)
        end
    end

  fun cycNeg (a0 : cyc_val) : cyc_val =
    let val a = cycNormalize a0 in
      {conductor = #conductor a, coeffs = Vector.map Rational.~ (#coeffs a)}
    end

  fun cycSub (a : cyc_val, b : cyc_val) : cyc_val =
    cycAdd (a, cycNeg b)

  fun cycScale (s : Rational.t, a0 : cyc_val) : cyc_val =
    if Rational.isZero s then cycZero
    else
      let val a = cycNormalize a0 in
        {conductor = #conductor a, coeffs = Vector.map (fn c => Rational.* (s, c)) (#coeffs a)}
      end

  fun cycMul (a0 : cyc_val, b0 : cyc_val) : cyc_val =
    let
      val a = cycNormalize a0
      val b = cycNormalize b0
      val m1 = #conductor a
      val m2 = #conductor b
    in
      if m1 = 1 then cycScale (Vector.sub (#coeffs a, 0), b)
      else if m2 = 1 then cycScale (Vector.sub (#coeffs b, 0), a)
      else
        let
          val L = lcmInt (m1, m2)
          val va = liftToConductor (a, L)
          val vb = liftToConductor (b, L)
          val na = Vector.length va
          val nb = Vector.length vb
          val prod = Array.array (na + nb - 1, Rational.zero)
          fun outer i =
            if i >= na then ()
            else
              let val ai = Vector.sub (va, i) in
                if Rational.isZero ai then outer (i + 1)
                else
                  let
                    fun inner j =
                      if j >= nb then ()
                      else
                        let val bj = Vector.sub (vb, j) in
                          if not (Rational.isZero bj) then
                            Array.update (prod, i + j,
                              Rational.+ (Array.sub (prod, i + j), Rational.* (ai, bj)))
                          else ();
                          inner (j + 1)
                        end
                  in
                    inner 0;
                    outer (i + 1)
                  end
              end
          val () = outer 0
        in
          cycCanonicalize (L, Array.vector prod)
        end
    end

  fun cycGalois (a0 : cyc_val, k : int) : cyc_val =
    let
      val mOrig = #conductor a0
      val () =
        if mOrig < 1 orelse gcdInt (k, mOrig) <> 1 then
          MathError.raiseError
            (MathError.Domain, "CharTable.cycGalois",
             "Galois exponent " ^ Int.toString k ^ " is not coprime to conductor " ^ Int.toString mOrig)
        else ()
      val a = cycNormalize a0
      val m = #conductor a
    in
      if m = 1 then a
      else cycCanonicalize (m, galoisRaw (m, #coeffs a, k))
    end

  fun cycConj (a0 : cyc_val) : cyc_val =
    let val a = cycNormalize a0 in
      if #conductor a = 1 then a
      else cycCanonicalize (#conductor a, galoisRaw (#conductor a, #coeffs a, #conductor a - 1))
    end

  fun cycEqual (a0 : cyc_val, b0 : cyc_val) : bool =
    let
      val a = cycNormalize a0
      val b = cycNormalize b0
    in
      #conductor a = #conductor b andalso polyVecEqual (#coeffs a, #coeffs b)
    end

  fun cycCompare (a0 : cyc_val, b0 : cyc_val) : order =
    let
      val a = cycNormalize a0
      val b = cycNormalize b0
    in
      case Int.compare (#conductor a, #conductor b) of
        EQUAL =>
          let
            val va = #coeffs a
            val vb = #coeffs b
            val n = Vector.length va
            fun go i =
              if i >= n then EQUAL
              else
                case Rational.compare (Vector.sub (va, i), Vector.sub (vb, i)) of
                  EQUAL => go (i + 1)
                | c => c
          in
            go 0
          end
      | c => c
    end

  fun cycToRatOpt (a0 : cyc_val) : Rational.t option =
    let val a = cycNormalize a0 in
      if #conductor a = 1 then SOME (Vector.sub (#coeffs a, 0))
      else NONE
    end

  fun cycInvOpt (a0 : cyc_val) : cyc_val option =
    let val a = cycNormalize a0 in
      if #conductor a = 1 then
        let val c = Vector.sub (#coeffs a, 0) in
          if Rational.isZero c then NONE
          else SOME (cycFromRat (Rational.inv c))
        end
      else
        let
          val m = #conductor a
          val pA = PolyCtx.normalize (#ring RingCtx.ratFieldCtx) (#coeffs a)
          val phiM = cycloPolyRat m
          val {g, u, ...} = PolyCtx.gcdExt RingCtx.ratFieldCtx (pA, phiM)
        in
          if PolyCtx.degree g <> 0 then NONE
          else
            let
              val g0 = Vector.sub (g, 0)
              val invG0 = Rational.inv g0
              val uScaled = Vector.map (fn c => Rational.* (c, invG0)) u
            in
              SOME (cycCanonicalize (m, uScaled))
            end
        end
    end

  fun cycInv (a : cyc_val) : cyc_val =
    case cycInvOpt a of
      SOME x => x
    | NONE => MathError.raiseError (MathError.DivByZero, "CharTable.cycInv", "division by zero in cyclotomic field")

  fun cycToString (a0 : cyc_val) : string =
    let
      val a = cycNormalize a0
      val m = #conductor a
      val cs = #coeffs a
    in
      if m = 1 then Rational.toString (Vector.sub (cs, 0))
      else
        let
          val n = Vector.length cs
          val zName = "z_" ^ Int.toString m
          fun termStr (i : int, c : Rational.t, isFirst : bool) : string =
            let
              val neg = Rational.sign c < 0
              val absC = Rational.abs c
              val prefix =
                if isFirst then (if neg then "-" else "")
                else (if neg then " - " else " + ")
              val varPart =
                if i = 0 then ""
                else if i = 1 then zName
                else zName ^ "^" ^ Int.toString i
              val body =
                if i = 0 then Rational.toString absC
                else if absC = Rational.one then varPart
                else Rational.toString absC ^ "*" ^ varPart
            in
              prefix ^ body
            end
          fun build (i, parts, isFirst) =
            if i >= n then
              case parts of
                [] => "0"
              | _ => String.concat (List.rev parts)
            else
              let val ci = Vector.sub (cs, i) in
                if Rational.isZero ci then build (i + 1, parts, isFirst)
                else build (i + 1, termStr (i, ci, isFirst) :: parts, false)
              end
        in
          build (0, [], true)
        end
    end

  fun cycToAlgClosure (ac : Rational.t AlgClosure.closure, a0 : cyc_val)
      : Rational.t AlgClosure.closure * Rational.t AlgClosure.elt =
    let
      val a = cycNormalize a0
      val m = #conductor a
      val cs = #coeffs a
    in
      if m = 1 then
        (ac, AlgClosure.fromBase (ac, Vector.sub (cs, 0)))
      else
        let
          val phiMInt = IntPoly.toCoeffs (SpecialPoly.cyclo m)
          val phiMAc = Vector.map (fn c => AlgClosure.fromBase (ac, Rational.fromIntInf c)) phiMInt
          val (ac1, zeta) = AlgClosure.adjoinRoot (ac, phiMAc)
          val n = Vector.length cs
          fun horner (i, acc) =
            if i < 0 then acc
            else
              let
                val ci = AlgClosure.fromBase (ac1, Vector.sub (cs, i))
                val acc' = AlgClosure.add (ac1, AlgClosure.mul (ac1, acc, zeta), ci)
              in
                horner (i - 1, acc')
              end
        in
          (ac1, horner (n - 1, AlgClosure.zero ac1))
        end
    end

  val cycRingCtx : cyc_val RingCtx.ring_ctx = {
    name = "Q(zeta)",
    isCommutative = true,
    characteristic = zeroI,
    zero = cycZero,
    one = cycOne,
    isZero = fn a => cycEqual (a, cycZero),
    equal = cycEqual,
    compare = cycCompare,
    toString = cycToString,
    add = cycAdd,
    sub = cycSub,
    neg = cycNeg,
    mul = cycMul,
    fromInt = fn n => cycFromRat (Rational.fromIntInf n),
    invOpt = cycInvOpt
  }

  val cycFieldCtx : cyc_val RingCtx.field_ctx = {
    ring = cycRingCtx,
    inv = cycInv,
    divF = fn (a, b) => cycMul (a, cycInv b),
    fromRational = cycFromRat
  }

  (* ---- Group enumeration, conjugacy classes, and class multiplication matrices ---- *)

  (* Enumerate finite group `<gens>` by BFS up to `maxOrder`, tracking parent words. *)
  fun enumerateGroup (maxOrder : int, oper : string)
      (gCtx : 'g RingCtx.group_ctx, gens : 'g list)
      : {elts : 'g vector, wordOf : int list vector, findIdx : 'g -> int option} =
    let
      val idG = #identity gCtx
      val mulG = #mul gCtx
      val cmpG = #compare gCtx
      val genVec = Vector.fromList gens
      val ng = Vector.length genVec
      (* Balanced BST map over `'g` using `#compare gCtx` without requiring functor instantiation *)
      datatype 'a tree =
          Empty
        | Node of 'a tree * ('g * 'a) * 'a tree * int
      fun height Empty = 0
        | height (Node (_, _, _, h)) = h
      fun mkNode (l, kv, r) = Node (l, kv, r, 1 + Int.max (height l, height r))
      fun balance (l, kv, r) =
        let val d = height l - height r in
          if d > 1 then
            (case l of
               Node (ll, lkv, lr, _) =>
                 if height ll >= height lr then mkNode (ll, lkv, mkNode (lr, kv, r))
                 else
                   (case lr of
                      Node (lrl, lrkv, lrr, _) =>
                        mkNode (mkNode (ll, lkv, lrl), lrkv, mkNode (lrr, kv, r))
                    | Empty => mkNode (l, kv, r))
             | Empty => mkNode (l, kv, r))
          else if d < ~1 then
            (case r of
               Node (rl, rkv, rr, _) =>
                 if height rr >= height rl then mkNode (mkNode (l, kv, rl), rkv, rr)
                 else
                   (case rl of
                      Node (rll, rlkv, rlr, _) =>
                        mkNode (mkNode (l, kv, rll), rlkv, mkNode (rlr, rkv, rr))
                    | Empty => mkNode (l, kv, r))
             | Empty => mkNode (l, kv, r))
          else mkNode (l, kv, r)
        end
      fun mapFind (Empty, _) = NONE
        | mapFind (Node (l, (k, v), r, _), x) =
            (case cmpG (x, k) of
               LESS => mapFind (l, x)
             | GREATER => mapFind (r, x)
             | EQUAL => SOME v)
      fun mapInsert (Empty, k, v) = Node (Empty, (k, v), Empty, 1)
        | mapInsert (Node (l, (k0, v0), r, _), k, v) =
            (case cmpG (k, k0) of
               LESS => balance (mapInsert (l, k, v), (k0, v0), r)
             | GREATER => balance (l, (k0, v0), mapInsert (r, k, v))
             | EQUAL => mkNode (l, (k, v), r))

      val initMap = mapInsert (Empty, idG, 0)
      fun bfs (front : (int * 'g * int list) list,
               back : (int * 'g * int list) list,
               mp : int tree,
               eltsRev : 'g list,
               wordsRev : int list list,
               cnt : int) =
        case (front, back) of
          ([], []) =>
            {elts = Vector.fromList (List.rev eltsRev),
             wordOf = Vector.fromList (List.rev wordsRev),
             findIdx = fn x => mapFind (mp, x)}
        | ([], _) => bfs (List.rev back, [], mp, eltsRev, wordsRev, cnt)
        | ((_, u, w) :: rest, _) =>
            let
              fun tryGen (gi, bk, mCur, eRev, wRev, cCur) =
                if gi >= ng then bfs (rest, bk, mCur, eRev, wRev, cCur)
                else
                  let val v = mulG (u, Vector.sub (genVec, gi)) in
                    case mapFind (mCur, v) of
                      SOME _ => tryGen (gi + 1, bk, mCur, eRev, wRev, cCur)
                    | NONE =>
                        if cCur >= maxOrder then
                          MathError.raiseError
                            (MathError.Budget, oper,
                             "group order exceeds maxGroupOrder budget " ^ Int.toString maxOrder)
                        else
                          let
                            val newW = gi :: w
                            val mNext = mapInsert (mCur, v, cCur)
                          in
                            tryGen (gi + 1, (cCur, v, newW) :: bk, mNext, v :: eRev, (List.rev newW) :: wRev, cCur + 1)
                          end
                  end
            in
              tryGen (0, back, mp, eltsRev, wordsRev, cnt)
            end
    in
      bfs ([(0, idG, [])], [], initMap, [idG], [[]], 1)
    end

  fun elemOrderInCtx (gCtx : 'g RingCtx.group_ctx) (x : 'g) : int =
    let
      fun go (cur, k) =
        if #isIdentity gCtx cur then k
        else go (#mul gCtx (cur, x), k + 1)
    in
      go (x, 1)
    end

  fun buildClassesAndMulMats (bdg : budget, oper : string)
      (gCtx : 'g RingCtx.group_ctx, gens : 'g list, permRepOpt : (int * ('g -> Perm.t)) option)
      : {
          groupOrder : IntInf.int,
          classes : 'g class_info vector,
          mulMats : IntInf.int MatCtx.mat vector,
          classOfFn : 'g -> int,
          elts : 'g vector,
          elemClass : int vector,
          wordOf : int list vector,
          repElemIdx : int vector
        } =
    let
      val maxOrd = #maxGroupOrder bdg
      val {elts, wordOf, findIdx} = enumerateGroup (maxOrd, oper) (gCtx, gens)
      val n = Vector.length elts
      val nInf = IntInf.fromInt n
      val mulG = #mul gCtx
      val invG = #inv gCtx
      val conjGens = gens @ List.map invG gens
      val conjGensVec = Vector.fromList conjGens
      val conjInvVec = Vector.map invG conjGensVec
      val nConj = Vector.length conjGensVec
      val visited = Array.array (n, false)
      (* Partition elements into conjugacy classes by generator conjugation BFS *)
      fun collectClasses (i : int, acc : (int * int list) list) : (int * int list) list =
        if i >= n then List.rev acc
        else if Array.sub (visited, i) then collectClasses (i + 1, acc)
        else
          let
            val () = Array.update (visited, i, true)
            fun bfs ([], [], members) = members
              | bfs ([], bk, members) = bfs (List.rev bk, [], members)
              | bfs (uIdx :: rest, bk, members) =
                  let
                    val u = Vector.sub (elts, uIdx)
                    fun applyC (ci, bkCur, memCur) =
                      if ci >= nConj then bfs (rest, bkCur, memCur)
                      else
                        let
                          val c = Vector.sub (conjGensVec, ci)
                          val cInv = Vector.sub (conjInvVec, ci)
                          val conj = mulG (mulG (cInv, u), c)
                        in
                          case findIdx conj of
                            NONE => applyC (ci + 1, bkCur, memCur)
                          | SOME vIdx =>
                              if Array.sub (visited, vIdx) then applyC (ci + 1, bkCur, memCur)
                              else
                                (Array.update (visited, vIdx, true);
                                 applyC (ci + 1, vIdx :: bkCur, vIdx :: memCur))
                        end
                  in
                    applyC (0, bk, members)
                  end
            val members = bfs ([i], [], [i])
          in
            collectClasses (i + 1, (i, members) :: acc)
          end
      val rawClasses = collectClasses (0, [])
      (* Sort classes so identity class (order 1) is 0, then by (elemOrder, classSize, repIdx) *)
      val annotated =
        List.map
          (fn (repIdx, mems) =>
            let
              val rep = Vector.sub (elts, repIdx)
              val ord = elemOrderInCtx gCtx rep
              val sz = List.length mems
            in
              (ord, sz, repIdx, rep, mems)
            end)
          rawClasses
      val sorted =
        ListSort.sort
          (fn ((o1, s1, r1, _, _), (o2, s2, r2, _, _)) =>
            case Int.compare (o1, o2) of
              EQUAL =>
                (case Int.compare (s1, s2) of
                   EQUAL => Int.compare (r1, r2)
                 | c => c)
            | c => c)
          annotated
      val r = List.length sorted
      val elemClassArr = Array.array (n, 0)
      val sortedVec = Vector.fromList sorted
      val () =
        let
          fun fillC cIdx =
            if cIdx >= r then ()
            else
              let val (_, _, _, _, mems) = Vector.sub (sortedVec, cIdx) in
                List.app (fn eIdx => Array.update (elemClassArr, eIdx, cIdx)) mems;
                fillC (cIdx + 1)
              end
        in
          fillC 0
        end
      val elemClassVec = Array.vector elemClassArr
      fun classOfElem (x : 'g) : int =
        case findIdx x of
          SOME idx => Vector.sub (elemClassVec, idx)
        | NONE =>
            MathError.raiseError
              (MathError.Domain, "CharTable.classOf",
               "element does not belong to group of character table")
      val repElemIdx = Vector.tabulate (r, fn cIdx => #3 (Vector.sub (sortedVec, cIdx)))
      val classesVec : 'g class_info vector =
        Vector.tabulate (r, fn cIdx =>
          let
            val (ord, sz, _, rep, _) = Vector.sub (sortedVec, cIdx)
            val szInf = IntInf.fromInt sz
            val centInf = IntInf.div (nInf, szInf)
            fun buildPows (k, cur, acc) =
              if k >= ord then List.rev acc
              else
                let val curIdx = classOfElem cur in
                  buildPows (k + 1, mulG (cur, rep), (k, curIdx) :: acc)
                end
            val pmap = if ord = 1 then [(1, 0)] else buildPows (1, rep, [])
          in
            {
              index = cIdx,
              rep = rep,
              elemOrder = IntInf.fromInt ord,
              classSize = szInf,
              centralizerOrder = centInf,
              powerMap = pmap
            }
          end)
      (* Class multiplication matrices M_i[j, k] = a_{i, j, k}:
         a_{i, j, k} = |{x in C_i : x^{-1} * g_k in C_j}| in O(r * |G|) total! *)
      val mulMats : IntInf.int MatCtx.mat vector =
        Vector.tabulate (r, fn i =>
          let
            val (_, _, _, _, memsI) = Vector.sub (sortedVec, i)
            val invMemsI = List.map (fn eIdx => invG (Vector.sub (elts, eIdx))) memsI
            val mat = Array.tabulate (r, fn _ => Array.array (r, zeroI))
            fun loopK k =
              if k >= r then ()
              else
                let
                  val gk = #rep (Vector.sub (classesVec, k))
                  val () =
                    List.app
                      (fn xInv =>
                        let
                          val y = mulG (xInv, gk)
                          val j = classOfElem y
                          val rowJ = Array.sub (mat, j)
                        in
                          Array.update (rowJ, k, IntInf.+ (Array.sub (rowJ, k), oneI))
                        end)
                      invMemsI
                in
                  loopK (k + 1)
                end
            val () = loopK 0
          in
            Vector.tabulate (r, fn j => Array.vector (Array.sub (mat, j)))
          end)
      val _ = permRepOpt
    in
      {
        groupOrder = nInf,
        classes = classesVec,
        mulMats = mulMats,
        classOfFn = classOfElem,
        elts = elts,
        elemClass = elemClassVec,
        wordOf = wordOf,
        repElemIdx = repElemIdx
      }
    end

  (* ---- Dixon-Schneider core solver ---- *)

  fun lookupPowerClass (classes : 'g class_info vector, gCtx : 'g RingCtx.group_ctx, classOfFn : 'g -> int)
      (cIdx : int, expK : int) : int =
    let
      val ci = Vector.sub (classes, cIdx)
      val ord = IntInf.toInt (#elemOrder ci)
      val k = posMod (expK, ord)
    in
      if k = 0 then 0
      else if k = 1 then cIdx
      else
        let
          fun find [] = classOfFn (#pow gCtx (#rep ci, IntInf.fromInt k))
            | find ((a, b) :: rest) = if a = k then b else find rest
        in
          find (#powerMap ci)
        end
    end

  fun compareChar (a : char_elt, b : char_elt) : order =
    let
      val n = Vector.length a
      (* Compare degrees first, then trivial first, then class values *)
      val degA =
        case cycToRatOpt (Vector.sub (a, 0)) of
          SOME r => r
        | NONE => Rational.zero
      val degB =
        case cycToRatOpt (Vector.sub (b, 0)) of
          SOME r => r
        | NONE => Rational.zero
    in
      case Rational.compare (degA, degB) of
        EQUAL =>
          let
            val isTrivA = Vector.all (fn x => cycEqual (x, cycOne)) a
            val isTrivB = Vector.all (fn x => cycEqual (x, cycOne)) b
          in
            if isTrivA andalso not isTrivB then LESS
            else if isTrivB andalso not isTrivA then GREATER
            else
              let
                fun go i =
                  if i >= n then EQUAL
                  else
                    case cycCompare (Vector.sub (a, i), Vector.sub (b, i)) of
                      EQUAL => go (i + 1)
                    | c => c
              in
                go 1
              end
          end
      | c => c
    end

  fun verifyOrthogonalityRaw (nInf : IntInf.int, classes : 'g class_info vector,
                              irrs : char_elt vector) : bool =
    let
      val r = Vector.length classes
      val nr = Vector.length irrs
      val nRat = Rational.fromIntInf nInf
    in
      r = nr andalso
      let
        (* 1. sum chi_i(1)^2 = |G| *)
        val sumDegSq =
          let
            fun go (i, acc) =
              if i >= r then acc
              else
                case cycToRatOpt (Vector.sub (Vector.sub (irrs, i), 0)) of
                  NONE => Rational.fromInt ~1
                | SOME d => go (i + 1, Rational.+ (acc, Rational.* (d, d)))
          in
            go (0, Rational.zero)
          end
        (* 2. Row orthogonality *)
        fun checkRow (i, j) =
          if i >= r then true
          else if j >= r then checkRow (i + 1, 0)
          else
            let
              val ci = Vector.sub (irrs, i)
              val cj = Vector.sub (irrs, j)
              fun sumC (c, acc) =
                if c >= r then acc
                else
                  let
                    val sz = Rational.fromIntInf (#classSize (Vector.sub (classes, c)))
                    val term = cycScale (sz, cycMul (Vector.sub (ci, c), cycConj (Vector.sub (cj, c))))
                  in
                    sumC (c + 1, cycAdd (acc, term))
                  end
              val expected = if i = j then cycFromRat nRat else cycZero
            in
              cycEqual (sumC (0, cycZero), expected) andalso checkRow (i, j + 1)
            end
        (* 3. Column orthogonality *)
        fun checkCol (a, b) =
          if a >= r then true
          else if b >= r then checkCol (a + 1, 0)
          else
            let
              fun sumI (i, acc) =
                if i >= r then acc
                else
                  let val chi = Vector.sub (irrs, i) in
                    sumI (i + 1, cycAdd (acc, cycMul (Vector.sub (chi, a), cycConj (Vector.sub (chi, b)))))
                  end
              val expected =
                if a = b then cycFromRat (Rational.fromIntInf (#centralizerOrder (Vector.sub (classes, a))))
                else cycZero
            in
              cycEqual (sumI (0, cycZero), expected) andalso checkCol (a, b + 1)
            end
      in
        sumDegSq = nRat andalso checkRow (0, 0) andalso checkCol (0, 0)
      end
    end

  fun solveDixonSchneider (bdg : budget, oper : string)
      (gCtx : 'g RingCtx.group_ctx,
       classes : 'g class_info vector,
       mulMats : IntInf.int MatCtx.mat vector,
       classOfFn : 'g -> int,
       gens : 'g list,
       elementsOpt : {
         elts : 'g vector,
         elemClass : int vector,
         wordOf : int list vector,
         repElemIdx : int vector,
         permRepOpt : (int * ('g -> Perm.t)) option
       } option) : 'g t =
    let
      val r = Vector.length classes
      val () =
        if r <= 0 then
          MathError.raiseError (MathError.Domain, oper, "conjugacy classes vector must be non-empty")
        else if Vector.length mulMats <> r then
          MathError.raiseError (MathError.DimensionMismatch, oper, "classMulMats count must match numClasses")
        else if #elemOrder (Vector.sub (classes, 0)) <> oneI orelse #classSize (Vector.sub (classes, 0)) <> oneI then
          MathError.raiseError (MathError.Domain, oper, "class 0 must be the identity class")
        else ()
      val groupOrd =
        Vector.foldl (fn (ci, acc) => IntInf.+ (acc, #classSize ci)) zeroI classes
      val () =
        if IntInf.> (groupOrd, IntInf.fromInt (#maxGroupOrder bdg)) then
          MathError.raiseError
            (MathError.Budget, oper,
             "group order " ^ IntInf.toString groupOrd ^ " exceeds maxGroupOrder")
        else ()
      val expG =
        Vector.foldl (fn (ci, acc) => FactorInt.lcm (acc, #elemOrder ci)) oneI classes
      (* Handle trivial group cleanly *)
      val irrs : char_elt vector =
        if r = 1 then
          Vector.fromList [Vector.fromList [cycOne]]
        else
          let
            (* Choose prime p > max(2*|G|, 5) with p = 1 (mod exp(G)) *)
            val minP = IntInf.max (IntInf.* (twoI, groupOrd), IntInf.fromInt 5)
            val startK = IntInf.+ (IntInf.div (minP, expG), oneI)
            fun findPrime k =
              let val cand = IntInf.+ (IntInf.* (k, expG), oneI) in
                if Prime.isPrime cand then cand else findPrime (IntInf.+ (k, oneI))
              end
            val p = findPrime startK
            val ffP = FiniteField.init (p, 1)
            val ffCtx = FiniteField.finiteFieldCtx ffP
            val fpCtx = #field ffCtx
            val fpR = #ring fpCtx
            fun toFp (x : IntInf.int) : FiniteField.elt = FiniteField.ofInt (ffP, x)
            fun liftFp (x : FiniteField.elt) : IntInf.int =
              let val cs = FiniteField.toCoeffs (ffP, x) in
                if Vector.length cs = 0 then zeroI else Vector.sub (cs, 0)
              end
            (* Convert M_i^T to F_p matrices (row eigenvectors u satisfy u * M_i^T = omega_i * u) *)
            val mTransFp : FiniteField.elt MatCtx.mat vector =
              Vector.tabulate (r, fn i =>
                let val mi = Vector.sub (mulMats, i) in
                  Vector.tabulate (r, fn col =>
                    Vector.tabulate (r, fn row => toFp (Vector.sub (Vector.sub (mi, row), col))))
                end)
            val idFp =
              Vector.tabulate (r, fn i =>
                Vector.tabulate (r, fn j => if i = j then #one fpR else #zero fpR))
            (* Restrict M_i^T to invariant RREF subspace (basis B of dim k with pivots pivs):
               A[a, c] = (B * M_i^T)[a, pivs[c]] *)
            fun splitSpace (basis : FiniteField.elt MatCtx.mat, pivs : int vector)
                : FiniteField.elt vector list =
              let val k = Vector.length basis in
                if k <= 1 then [Vector.sub (basis, 0)]
                else
                  let
                    fun tryMat i =
                      if i >= r then
                        MathError.raiseError
                          (MathError.Domain, oper,
                           "class multiplication matrices failed to split eigenspace over F_p")
                      else
                        let
                          val miT = Vector.sub (mTransFp, i)
                          val prod = MatCtx.mul fpR (basis, miT)
                          val matA =
                            Vector.tabulate (k, fn a =>
                              let val row = Vector.sub (prod, a) in
                                Vector.tabulate (k, fn c => Vector.sub (row, Vector.sub (pivs, c)))
                              end)
                          val cp = MatCtx.charPoly fpCtx matA
                          val roots = PolyCtx.rootsFiniteField ffCtx cp
                        in
                          if List.length roots <= 1 then tryMat (i + 1)
                          else
                            let
                              val idK =
                                Vector.tabulate (k, fn a =>
                                  Vector.tabulate (k, fn b => if a = b then #one fpR else #zero fpR))
                              fun splitForRoot (lam, _) =
                                let
                                  val lamId =
                                    Vector.map (fn row => Vector.map (fn x => #mul fpR (lam, x)) row) idK
                                  val diff = MatCtx.subMat fpR (matA, lamId)
                                  val kerRows = MatCtx.ker fpCtx diff
                                  val lifted = MatCtx.mul fpR (kerRows, basis)
                                  val {echelon, pivots = newPivs, rank = newRk, ...} =
                                    MatCtx.echelonForm fpCtx lifted
                                  val newBasis = Vector.tabulate (newRk, fn idx => Vector.sub (echelon, idx))
                                in
                                  splitSpace (newBasis, newPivs)
                                end
                            in
                              List.concat (List.map splitForRoot roots)
                            end
                        end
                  in
                    tryMat 1
                  end
              end
            val eigenVecs = splitSpace (idFp, Vector.tabulate (r, fn i => i))
            (* Precompute primitive e-th root of unity z in F_p^*, inverse classes, class sizes *)
            val primG = #gen (FiniteField.primRoot ffP)
            val zRoot = FiniteField.pow (ffP, primG, IntInf.div (IntInf.- (p, oneI), expG))
            val invClass =
              Vector.tabulate (r, fn j =>
                let val ord = IntInf.toInt (#elemOrder (Vector.sub (classes, j))) in
                  if ord <= 2 then j else lookupPowerClass (classes, gCtx, classOfFn) (j, ord - 1)
                end)
            val sizeInvFp =
              Vector.tabulate (r, fn j => #inv fpCtx (toFp (#classSize (Vector.sub (classes, j)))))
            val groupOrdFp = toFp groupOrd
            (* Lift each 1-dimensional eigenspace to an exact cyclotomic character *)
            fun liftEigenVec (uRaw : FiniteField.elt vector) : char_elt =
              let
                val u0 = Vector.sub (uRaw, 0)
                val u0Inv = #inv fpCtx u0
                val u = Vector.map (fn x => #mul fpR (x, u0Inv)) uRaw
                (* S_bar = sum_j u[j] * u[j*] / |C_j| = |G| / d^2 mod p *)
                fun sumNorm (j, acc) =
                  if j >= r then acc
                  else
                    let
                      val jStar = Vector.sub (invClass, j)
                      val term = #mul fpR (#mul fpR (Vector.sub (u, j), Vector.sub (u, jStar)),
                                           Vector.sub (sizeInvFp, j))
                    in
                      sumNorm (j + 1, #add fpR (acc, term))
                    end
                val sBar = sumNorm (0, #zero fpR)
                val dSqFp = #mul fpR (groupOrdFp, #inv fpCtx sBar)
                val dSqInt = liftFp dSqFp
                val dInt = intInfSqrt dSqInt
                val () =
                  if IntInf.* (dInt, dInt) <> dSqInt then
                    MathError.raiseError (MathError.Domain, oper, "Dixon-Schneider degree recovery failed")
                  else ()
                val dFp = toFp dInt
                (* chi_bar[j] = d * u[j] / |C_j| mod p *)
                val chiBar =
                  Vector.tabulate (r, fn j =>
                    #mul fpR (#mul fpR (dFp, Vector.sub (u, j)), Vector.sub (sizeInvFp, j)))
                (* Lift chi_bar[j] via Dixon Fourier inversion *)
                fun liftClass j : cyc_val =
                  let val m = IntInf.toInt (#elemOrder (Vector.sub (classes, j))) in
                    if m = 1 then cycFromRat (Rational.fromIntInf dInt)
                    else
                      let
                        val mInf = IntInf.fromInt m
                        val w = FiniteField.pow (ffP, zRoot, IntInf.div (expG, mInf))
                        val wInv = #inv fpCtx w
                        val mInv = #inv fpCtx (toFp mInf)
                        val powBar =
                          Vector.tabulate (m, fn k =>
                            Vector.sub (chiBar, lookupPowerClass (classes, gCtx, classOfFn) (j, k)))
                        val wInvPows =
                          let
                            val arr = Array.array (m, #one fpR)
                            fun fill k =
                              if k >= m then ()
                              else (Array.update (arr, k, #mul fpR (Array.sub (arr, k - 1), wInv)); fill (k + 1))
                            val () = fill 1
                          in
                            Array.vector arr
                          end
                        val coeffsArr = Array.array (m, Rational.zero)
                        fun loopS s =
                          if s >= m then ()
                          else
                            let
                              fun sumK (k, acc) =
                                if k >= m then acc
                                else
                                  let
                                    val wPow = Vector.sub (wInvPows, (k * s) mod m)
                                    val term = #mul fpR (Vector.sub (powBar, k), wPow)
                                  in
                                    sumK (k + 1, #add fpR (acc, term))
                                  end
                              val multFp = #mul fpR (mInv, sumK (0, #zero fpR))
                              val multInt = liftFp multFp
                            in
                              Array.update (coeffsArr, s, Rational.fromIntInf multInt);
                              loopS (s + 1)
                            end
                        val () = loopS 0
                      in
                        cycCanonicalize (m, Array.vector coeffsArr)
                      end
                  end
              in
                Vector.tabulate (r, liftClass)
              end
            val lifted = List.map liftEigenVec eigenVecs
            val sorted = ListSort.sort compareChar lifted
          in
            Vector.fromList sorted
          end
      val () =
        if not (verifyOrthogonalityRaw (groupOrd, classes, irrs)) then
          MathError.raiseError
            (MathError.Domain, oper,
             "Dixon-Schneider character table failed exact orthogonality self-certification")
        else ()
    in
      {
        gCtx = gCtx,
        groupOrder = groupOrd,
        exponent = expG,
        classes = classes,
        irreducibles = irrs,
        classOfFn = classOfFn,
        gens = gens,
        elementsOpt = elementsOpt
      }
    end

  (* ---- Public constructors and inspection ---- *)

  fun dixonSchneider (bdg : budget) (gCtx : 'g RingCtx.group_ctx, gens : 'g list) : 'g t =
    let
      val data = buildClassesAndMulMats (bdg, "CharTable.dixonSchneider") (gCtx, gens, NONE)
      val elemInfo = SOME {
        elts = #elts data,
        elemClass = #elemClass data,
        wordOf = #wordOf data,
        repElemIdx = #repElemIdx data,
        permRepOpt = NONE
      }
    in
      solveDixonSchneider (bdg, "CharTable.dixonSchneider")
        (gCtx, #classes data, #mulMats data, #classOfFn data, gens, elemInfo)
    end

  fun fromPermGroupGens (bdg : budget) (gens : Perm.t list) : Perm.t t =
    case gens of
      [] => MathError.raiseError (MathError.Domain, "CharTable.fromPermGroupGens", "generator list must be non-empty")
    | p0 :: rest =>
        let
          val deg = Perm.degree p0
          val () =
            List.app
              (fn p =>
                if Perm.degree p <> deg then
                  MathError.raiseError
                    (MathError.DimensionMismatch, "CharTable.fromPermGroupGens",
                     "permutation degrees do not match")
                else ())
              rest
          val gCtx = Perm.groupCtx deg
          val permInfo = SOME (deg, fn p => p)
          val data = buildClassesAndMulMats (bdg, "CharTable.fromPermGroupGens") (gCtx, gens, permInfo)
          val elemInfo = SOME {
            elts = #elts data,
            elemClass = #elemClass data,
            wordOf = #wordOf data,
            repElemIdx = #repElemIdx data,
            permRepOpt = permInfo
          }
        in
          solveDixonSchneider (bdg, "CharTable.fromPermGroupGens")
            (gCtx, #classes data, #mulMats data, #classOfFn data, gens, elemInfo)
        end

  fun fromClasses (bdg : budget)
      (gCtx : 'g RingCtx.group_ctx, classes : 'g class_info vector, classMulMats : IntInf.int MatCtx.mat vector)
      : 'g t =
    let
      val r = Vector.length classes
      val () =
        if r <= 0 then
          MathError.raiseError (MathError.Domain, "CharTable.fromClasses", "classes must be non-empty")
        else ()
      val reps = Vector.foldr (fn (ci, acc) => #rep ci :: acc) [] classes
      val groupOrd = Vector.foldl (fn (ci, acc) => IntInf.+ (acc, #classSize ci)) zeroI classes
      val () =
        if IntInf.> (groupOrd, IntInf.fromInt (#maxGroupOrder bdg)) then
          MathError.raiseError (MathError.Budget, "CharTable.fromClasses", "group order exceeds budget")
        else ()
      (* By Jordan's theorem, any set of conjugacy class representatives generates G *)
      val {elts, wordOf, findIdx} =
        enumerateGroup (#maxGroupOrder bdg, "CharTable.fromClasses") (gCtx, reps)
      val n = Vector.length elts
      val mulG = #mul gCtx
      val invG = #inv gCtx
      val conjGens = reps @ List.map invG reps
      val conjVec = Vector.fromList conjGens
      val conjInv = Vector.map invG conjVec
      val nConj = Vector.length conjVec
      val elemClassArr = Array.array (n, ~1)
      val repElemIdxArr = Array.array (r, 0)
      fun markClass cIdx =
        if cIdx >= r then ()
        else
          let
            val rep = #rep (Vector.sub (classes, cIdx))
            val rIdx =
              case findIdx rep of
                SOME idx => idx
              | NONE => MathError.raiseError (MathError.Domain, "CharTable.fromClasses", "class rep not in group")
            val () = Array.update (repElemIdxArr, cIdx, rIdx)
            val () = Array.update (elemClassArr, rIdx, cIdx)
            fun bfs ([], []) = ()
              | bfs ([], bk) = bfs (List.rev bk, [])
              | bfs (uIdx :: rest, bk) =
                  let
                    val u = Vector.sub (elts, uIdx)
                    fun applyC (ci, bkCur) =
                      if ci >= nConj then bfs (rest, bkCur)
                      else
                        let
                          val conj = mulG (mulG (Vector.sub (conjInv, ci), u), Vector.sub (conjVec, ci))
                        in
                          case findIdx conj of
                            NONE => applyC (ci + 1, bkCur)
                          | SOME vIdx =>
                              if Array.sub (elemClassArr, vIdx) >= 0 then applyC (ci + 1, bkCur)
                              else (Array.update (elemClassArr, vIdx, cIdx); applyC (ci + 1, vIdx :: bkCur))
                        end
                  in
                    applyC (0, bk)
                  end
            val () = bfs ([rIdx], [])
          in
            markClass (cIdx + 1)
          end
      val () = markClass 0
      val elemClassVec = Array.vector elemClassArr
      fun classOfFn x =
        case findIdx x of
          SOME idx =>
            let val c = Vector.sub (elemClassVec, idx) in
              if c >= 0 then c
              else MathError.raiseError (MathError.Domain, "CharTable.classOf", "element class not found")
            end
        | NONE => MathError.raiseError (MathError.Domain, "CharTable.classOf", "element not in group")
      val elemInfo = SOME {
        elts = elts,
        elemClass = elemClassVec,
        wordOf = wordOf,
        repElemIdx = Array.vector repElemIdxArr,
        permRepOpt = NONE
      }
    in
      solveDixonSchneider (bdg, "CharTable.fromClasses")
        (gCtx, classes, classMulMats, classOfFn, reps, elemInfo)
    end

  fun groupOrder (tbl : 'g t) : IntInf.int = #groupOrder tbl
  fun exponent (tbl : 'g t) : IntInf.int = #exponent tbl
  fun numClasses (tbl : 'g t) : int = Vector.length (#classes tbl)
  fun classes (tbl : 'g t) : 'g class_info vector = #classes tbl
  fun irreducibles (tbl : 'g t) : char_elt vector = #irreducibles tbl

  fun degrees (tbl : 'g t) : (int * int) list =
    let
      val irrs = #irreducibles tbl
      val degList =
        Vector.foldr
          (fn (chi, acc) =>
            case cycToRatOpt (Vector.sub (chi, 0)) of
              SOME q => IntInf.toInt (Rational.num q) :: acc
            | NONE => 0 :: acc)
          []
          irrs
      val sorted = ListSort.sort Int.compare degList
      fun group ([], acc) = List.rev acc
        | group (d :: ds, []) = group (ds, [(d, 1)])
        | group (d :: ds, (d0, c) :: rest) =
            if d = d0 then group (ds, (d0, c + 1) :: rest)
            else group (ds, (d, 1) :: (d0, c) :: rest)
    in
      group (sorted, [])
    end

  fun classOf (tbl : 'g t, g : 'g) : int = (#classOfFn tbl) g

  fun verifyOrthogonality (tbl : 'g t) : bool =
    verifyOrthogonalityRaw (#groupOrder tbl, #classes tbl, #irreducibles tbl)

  (* ---- Character ring operations ---- *)

  fun trivialChar (tbl : 'g t) : char_elt =
    Vector.tabulate (numClasses tbl, fn _ => cycOne)

  fun regularChar (tbl : 'g t) : char_elt =
    let val gOrd = cycFromRat (Rational.fromIntInf (#groupOrder tbl)) in
      Vector.tabulate (numClasses tbl, fn i => if i = 0 then gOrd else cycZero)
    end

  fun fromValues (tbl : 'g t, vals : cyc_val vector) : char_elt =
    if Vector.length vals <> numClasses tbl then
      MathError.raiseError
        (MathError.DimensionMismatch, "CharTable.fromValues",
         "value vector length does not match numClasses")
    else
      Vector.map cycNormalize vals

  fun values (chi : char_elt) : cyc_val vector = chi

  fun valueAtClass (chi : char_elt, idx : int) : cyc_val =
    if idx < 0 orelse idx >= Vector.length chi then
      MathError.raiseError (MathError.Domain, "CharTable.valueAtClass", "class index out of range")
    else
      Vector.sub (chi, idx)

  fun valueAtElt (tbl : 'g t, chi : char_elt, g : 'g) : cyc_val =
    valueAtClass (chi, classOf (tbl, g))

  fun degree (chi : char_elt) : Rational.t =
    if Vector.length chi = 0 then
      MathError.raiseError (MathError.Domain, "CharTable.degree", "empty character")
    else
      case cycToRatOpt (Vector.sub (chi, 0)) of
        SOME r => r
      | NONE => MathError.raiseError (MathError.Domain, "CharTable.degree", "character degree is not rational")

  fun checkSameLen (oper : string, a : char_elt, b : char_elt) : int =
    let val n = Vector.length a in
      if n <> Vector.length b then
        MathError.raiseError (MathError.DimensionMismatch, oper, "character lengths differ")
      else n
    end

  fun charAdd (a : char_elt, b : char_elt) : char_elt =
    let val n = checkSameLen ("CharTable.charAdd", a, b) in
      Vector.tabulate (n, fn i => cycAdd (Vector.sub (a, i), Vector.sub (b, i)))
    end

  fun charSub (a : char_elt, b : char_elt) : char_elt =
    let val n = checkSameLen ("CharTable.charSub", a, b) in
      Vector.tabulate (n, fn i => cycSub (Vector.sub (a, i), Vector.sub (b, i)))
    end

  fun charNeg (a : char_elt) : char_elt = Vector.map cycNeg a

  fun charScale (s : Rational.t, a : char_elt) : char_elt =
    Vector.map (fn x => cycScale (s, x)) a

  fun charConj (a : char_elt) : char_elt = Vector.map cycConj a

  fun charEqual (a : char_elt, b : char_elt) : bool =
    let val n = Vector.length a in
      n = Vector.length b andalso
      let
        fun go i =
          if i >= n then true
          else cycEqual (Vector.sub (a, i), Vector.sub (b, i)) andalso go (i + 1)
      in
        go 0
      end
    end

  fun innerProduct (tbl : 'g t, a : char_elt, b : char_elt) : cyc_val =
    let
      val r = numClasses tbl
      val () =
        if Vector.length a <> r orelse Vector.length b <> r then
          MathError.raiseError (MathError.DimensionMismatch, "CharTable.innerProduct", "character length mismatch")
        else ()
      val ccs = #classes tbl
      fun sumLoop (i, acc) =
        if i >= r then acc
        else
          let
            val sz = Rational.fromIntInf (#classSize (Vector.sub (ccs, i)))
            val prod = cycMul (Vector.sub (a, i), cycConj (Vector.sub (b, i)))
          in
            sumLoop (i + 1, cycAdd (acc, cycScale (sz, prod)))
          end
      val invOrd = Rational.make (oneI, #groupOrder tbl)
    in
      cycScale (invOrd, sumLoop (0, cycZero))
    end

  fun norm (tbl : 'g t, a : char_elt) : Rational.t =
    case cycToRatOpt (innerProduct (tbl, a, a)) of
      SOME q => q
    | NONE => MathError.raiseError (MathError.Domain, "CharTable.norm", "non-rational norm")

  fun irredMultsOpt (tbl : 'g t, a : char_elt) : IntInf.int list option =
    let
      val irrs = #irreducibles tbl
      val r = Vector.length irrs
      fun go (i, acc) =
        if i >= r then SOME (List.rev acc)
        else
          case cycToRatOpt (innerProduct (tbl, a, Vector.sub (irrs, i))) of
            NONE => NONE
          | SOME q =>
              if Rational.isInt q then go (i + 1, Rational.num q :: acc)
              else NONE
    in
      go (0, [])
    end

  fun isVirtualCharacter (tbl : 'g t, a : char_elt) : bool =
    Option.isSome (irredMultsOpt (tbl, a))

  fun isCharacter (tbl : 'g t, a : char_elt) : bool =
    case irredMultsOpt (tbl, a) of
      NONE => false
    | SOME ms =>
        List.all (fn m => IntInf.>= (m, zeroI)) ms andalso
        List.exists (fn m => IntInf.> (m, zeroI)) ms

  fun isIrreducible (tbl : 'g t, a : char_elt) : bool =
    isCharacter (tbl, a) andalso norm (tbl, a) = Rational.one

  fun isLinear (tbl : 'g t, a : char_elt) : bool =
    isIrreducible (tbl, a) andalso degree a = Rational.one

  fun decompose (tbl : 'g t, a : char_elt) : (int * IntInf.int) list =
    case irredMultsOpt (tbl, a) of
      NONE =>
        MathError.raiseError
          (MathError.Domain, "CharTable.decompose",
           "class function is not a virtual character")
    | SOME ms =>
        let
          fun collect ([], _, acc) = List.rev acc
            | collect (m :: rest, idx, acc) =
                if m = zeroI then collect (rest, idx + 1, acc)
                else collect (rest, idx + 1, (idx, m) :: acc)
        in
          collect (ms, 0, [])
        end

  fun tensorProduct (a : char_elt, b : char_elt) : char_elt =
    let val n = checkSameLen ("CharTable.tensorProduct", a, b) in
      Vector.tabulate (n, fn i => cycMul (Vector.sub (a, i), Vector.sub (b, i)))
    end

  (* ---- Murnaghan-Nakayama for Schur-functor symmetrization ---- *)

  fun trimPart (p : int list) : int list =
    List.filter (fn x => x > 0) p

  fun isValidPartition (p : int list) : bool =
    let
      fun chk [] = true
        | chk [x] = x > 0
        | chk (x :: y :: rest) = x > 0 andalso x >= y andalso chk (y :: rest)
    in
      chk p
    end

  (* Rim-hook removal via beta-numbers (first-column hook lengths):
     beta_i = lambda_i + m - 1 - i for i = 0 .. m - 1.
     Removing a rim hook of length r corresponds to replacing some beta_i by beta_i - r
     (>= 0 and not already present), with leg sign (-1)^(number of beta_j strictly between beta_i - r and beta_i). *)
  fun murnaghanNakayama (lambda : int list, mu : int list) : IntInf.int =
    let
      fun eval (lam : int list, cycles : int list) : IntInf.int =
        case (trimPart lam, cycles) of
          ([], []) => oneI
        | (_, []) => zeroI
        | ([], _) => zeroI
        | (l, r :: restCycles) =>
            let
              val m = List.length l
              val betas =
                let
                  fun mk ([], _, acc) = List.rev acc
                    | mk (x :: xs, i, acc) = mk (xs, i + 1, (x + m - 1 - i) :: acc)
                in
                  mk (l, 0, [])
                end
              fun contains (v, xs) = List.exists (fn y => y = v) xs
              fun tryBeta ([], acc) = acc
                | tryBeta (b :: bs, acc) =
                    let val bNew = b - r in
                      if bNew < 0 orelse contains (bNew, betas) then
                        tryBeta (bs, acc)
                      else
                        let
                          val between =
                            List.foldl (fn (x, c) => if x > bNew andalso x < b then c + 1 else c) 0 betas
                          val sign = if between mod 2 = 0 then oneI else IntInf.~ oneI
                          val newBetas =
                            ListSort.sort (fn (x, y) => Int.compare (y, x))
                              (List.map (fn x => if x = b then bNew else x) betas)
                          fun toPart ([], _, pAcc) = List.rev pAcc
                            | toPart (x :: xs, i, pAcc) = toPart (xs, i + 1, (x - (m - 1 - i)) :: pAcc)
                          val nextLam = trimPart (toPart (newBetas, 0, []))
                          val subVal = eval (nextLam, restCycles)
                        in
                          tryBeta (bs, IntInf.+ (acc, IntInf.* (sign, subVal)))
                        end
                    end
            in
              tryBeta (betas, zeroI)
            end
    in
      eval (lambda, mu)
    end

  fun cycleCentralizer (mu : int list) : IntInf.int =
    let
      fun countRuns ([], acc) = acc
        | countRuns (x :: xs, []) = countRuns (xs, [(x, 1)])
        | countRuns (x :: xs, (y, c) :: rest) =
            if x = y then countRuns (xs, (y, c + 1) :: rest)
            else countRuns (xs, (x, 1) :: (y, c) :: rest)
      val runs = countRuns (ListSort.sort Int.compare mu, [])
      fun powIntInf (b : IntInf.int, e : int) : IntInf.int =
        if e <= 0 then oneI else IntInf.* (b, powIntInf (b, e - 1))
    in
      List.foldl
        (fn ((len, mult), acc) =>
          IntInf.* (acc, IntInf.* (powIntInf (IntInf.fromInt len, mult), Comb.factorial mult)))
        oneI
        runs
    end

  fun symmetrization (tbl : 'g t, a : char_elt, partition : int list) : char_elt =
    let
      val r = numClasses tbl
      val () =
        if Vector.length a <> r then
          MathError.raiseError (MathError.DimensionMismatch, "CharTable.symmetrization", "character length mismatch")
        else if not (isValidPartition partition) then
          MathError.raiseError (MathError.Domain, "CharTable.symmetrization", "invalid partition")
        else ()
      val n = List.foldl op+ 0 partition
    in
      if n = 0 then trivialChar tbl
      else if n = 1 then a
      else
        let
          val ccs = #classes tbl
          val gCtx = #gCtx tbl
          val cFn = #classOfFn tbl
          val allMus =
            List.map (fn v => List.rev (Vector.foldr op:: [] v))
              (Comb.partitions Comb.unconstrainedPart n)
          val weightedMus =
            List.mapPartial
              (fn mu =>
                let val chiSn = murnaghanNakayama (partition, mu) in
                  if chiSn = zeroI then NONE
                  else SOME (mu, Rational.make (chiSn, cycleCentralizer mu))
                end)
              allMus
          fun evalClass cIdx =
            List.foldl
              (fn ((mu, weight), acc) =>
                let
                  val powerProd =
                    List.foldl
                      (fn (k, pAcc) =>
                        let val pkIdx = lookupPowerClass (ccs, gCtx, cFn) (cIdx, k) in
                          cycMul (pAcc, Vector.sub (a, pkIdx))
                        end)
                      cycOne
                      mu
                in
                  cycAdd (acc, cycScale (weight, powerProd))
                end)
              cycZero
              weightedMus
        in
          Vector.tabulate (r, evalClass)
        end
    end

  fun symmetricSquare (tbl : 'g t, a : char_elt) : char_elt =
    let
      val r = numClasses tbl
      val () =
        if Vector.length a <> r then
          MathError.raiseError (MathError.DimensionMismatch, "CharTable.symmetricSquare", "character length mismatch")
        else ()
      val half = Rational.make (oneI, twoI)
      val ccs = #classes tbl
      val gCtx = #gCtx tbl
      val cFn = #classOfFn tbl
    in
      Vector.tabulate (r, fn i =>
        let
          val ai = Vector.sub (a, i)
          val a2 = Vector.sub (a, lookupPowerClass (ccs, gCtx, cFn) (i, 2))
        in
          cycScale (half, cycAdd (cycMul (ai, ai), a2))
        end)
    end

  fun alternatingSquare (tbl : 'g t, a : char_elt) : char_elt =
    let
      val r = numClasses tbl
      val () =
        if Vector.length a <> r then
          MathError.raiseError (MathError.DimensionMismatch, "CharTable.alternatingSquare", "character length mismatch")
        else ()
      val half = Rational.make (oneI, twoI)
      val ccs = #classes tbl
      val gCtx = #gCtx tbl
      val cFn = #classOfFn tbl
    in
      Vector.tabulate (r, fn i =>
        let
          val ai = Vector.sub (a, i)
          val a2 = Vector.sub (a, lookupPowerClass (ccs, gCtx, cFn) (i, 2))
        in
          cycScale (half, cycSub (cycMul (ai, ai), a2))
        end)
    end

  fun frobeniusSchurIndicator (tbl : 'g t, a : char_elt) : int =
    let
      val r = numClasses tbl
      val () =
        if Vector.length a <> r then
          MathError.raiseError
            (MathError.DimensionMismatch, "CharTable.frobeniusSchurIndicator", "character length mismatch")
        else ()
      val ccs = #classes tbl
      val gCtx = #gCtx tbl
      val cFn = #classOfFn tbl
      fun sumLoop (i, acc) =
        if i >= r then acc
        else
          let
            val sz = Rational.fromIntInf (#classSize (Vector.sub (ccs, i)))
            val sqIdx = lookupPowerClass (ccs, gCtx, cFn) (i, 2)
          in
            sumLoop (i + 1, cycAdd (acc, cycScale (sz, Vector.sub (a, sqIdx))))
          end
      val avg = cycScale (Rational.make (oneI, #groupOrder tbl), sumLoop (0, cycZero))
    in
      case cycToRatOpt avg of
        SOME q =>
          if Rational.isInt q then IntInf.toInt (Rational.num q)
          else MathError.raiseError (MathError.Domain, "CharTable.frobeniusSchurIndicator", "non-integral indicator")
      | NONE => MathError.raiseError (MathError.Domain, "CharTable.frobeniusSchurIndicator", "irrational indicator")
    end

  fun kernel (tbl : 'g t, a : char_elt) : int list =
    let
      val r = numClasses tbl
      val () =
        if Vector.length a <> r then
          MathError.raiseError (MathError.DimensionMismatch, "CharTable.kernel", "character length mismatch")
        else ()
      val a0 = Vector.sub (a, 0)
      fun collect (i, acc) =
        if i < 0 then acc
        else if cycEqual (Vector.sub (a, i), a0) then collect (i - 1, i :: acc)
        else collect (i - 1, acc)
    in
      collect (r - 1, [])
    end

  fun center (tbl : 'g t, a : char_elt) : int list =
    let
      val r = numClasses tbl
      val () =
        if Vector.length a <> r then
          MathError.raiseError (MathError.DimensionMismatch, "CharTable.center", "character length mismatch")
        else ()
      val a0 = Vector.sub (a, 0)
      val norm0 = cycMul (a0, cycConj a0)
      fun collect (i, acc) =
        if i < 0 then acc
        else
          let val ai = Vector.sub (a, i) in
            if cycEqual (cycMul (ai, cycConj ai), norm0) then collect (i - 1, i :: acc)
            else collect (i - 1, acc)
          end
    in
      collect (r - 1, [])
    end

  (* Determinant character det(a) = Lambda^d(a) computed via Newton's identities in O(d^2) *)
  fun determinant (tbl : 'g t, a : char_elt) : char_elt =
    let
      val r = numClasses tbl
      val () =
        if Vector.length a <> r then
          MathError.raiseError (MathError.DimensionMismatch, "CharTable.determinant", "character length mismatch")
        else ()
      val dRat = degree a
      val () =
        if not (Rational.isInt dRat) orelse Rational.sign dRat < 0 then
          MathError.raiseError
            (MathError.Domain, "CharTable.determinant",
             "determinant requires non-negative integer degree")
        else ()
      val d = IntInf.toInt (Rational.num dRat)
      val ccs = #classes tbl
      val gCtx = #gCtx tbl
      val cFn = #classOfFn tbl
    in
      if d = 0 then trivialChar tbl
      else if d = 1 then a
      else
        Vector.tabulate (r, fn cIdx =>
          let
            val eArr = Array.array (d + 1, cycZero)
            val () = Array.update (eArr, 0, cycOne)
            val pVals =
              Vector.tabulate (d + 1, fn j =>
                if j = 0 then cycZero
                else Vector.sub (a, lookupPowerClass (ccs, gCtx, cFn) (cIdx, j)))
            fun fillK k =
              if k > d then ()
              else
                let
                  fun sumJ (j, acc) =
                    if j > k then acc
                    else
                      let
                        val term = cycMul (Array.sub (eArr, k - j), Vector.sub (pVals, j))
                        val acc' = if j mod 2 = 1 then cycAdd (acc, term) else cycSub (acc, term)
                      in
                        sumJ (j + 1, acc')
                      end
                  val ek = cycScale (Rational.make (oneI, IntInf.fromInt k), sumJ (1, cycZero))
                in
                  Array.update (eArr, k, ek);
                  fillK (k + 1)
                end
            val () = fillK 1
          in
            Array.sub (eArr, d)
          end)
    end

  fun galoisConjugate (tbl : 'g t, a : char_elt, k : int) : char_elt =
    let
      val expG = IntInf.toInt (#exponent tbl)
      val () =
        if gcdInt (k, expG) <> 1 then
          MathError.raiseError
            (MathError.Domain, "CharTable.galoisConjugate",
             "k = " ^ Int.toString k ^ " is not coprime to exponent " ^ Int.toString expG)
        else ()
    in
      Vector.map (fn x => cycGalois (x, k)) a
    end

  fun galoisConjugates (tbl : 'g t, a : char_elt) : char_elt list =
    let
      val _ = tbl
      val L =
        Vector.foldl (fn (x, acc) => lcmInt (acc, #conductor (cycNormalize x))) 1 a
      fun addIfNew (c, acc) =
        if List.exists (fn y => charEqual (c, y)) acc then acc else c :: acc
      fun loop (k, acc) =
        if k > L then List.rev acc
        else if gcdInt (k, L) <> 1 then loop (k + 1, acc)
        else
          let val conj = Vector.map (fn x => cycGalois (x, k)) a in
            loop (k + 1, addIfNew (conj, acc))
          end
    in
      loop (1, [a])
    end

  fun permCharacter (tbl : 'g t, fixedCount : 'g -> int) : char_elt =
    Vector.map (fn ci => cycFromRat (Rational.fromInt (fixedCount (#rep ci)))) (#classes tbl)

  fun induction (subTbl : 'h t, grpTbl : 'g t, embed : 'h -> 'g, chi : char_elt) : char_elt =
    let
      val rH = numClasses subTbl
      val rG = numClasses grpTbl
      val () =
        if Vector.length chi <> rH then
          MathError.raiseError (MathError.DimensionMismatch, "CharTable.induction", "character length mismatch")
        else ()
      val hOrd = #groupOrder subTbl
      val ccsH = #classes subTbl
      val ccsG = #classes grpTbl
      val sums = Array.array (rG, cycZero)
      fun accum j =
        if j >= rH then ()
        else
          let
            val cjH = Vector.sub (ccsH, j)
            val gIdx = classOf (grpTbl, embed (#rep cjH))
            val term = cycScale (Rational.fromIntInf (#classSize cjH), Vector.sub (chi, j))
          in
            Array.update (sums, gIdx, cycAdd (Array.sub (sums, gIdx), term));
            accum (j + 1)
          end
      val () = accum 0
    in
      Vector.tabulate (rG, fn i =>
        let
          val centG = #centralizerOrder (Vector.sub (ccsG, i))
          val factor = Rational.make (centG, hOrd)
        in
          cycScale (factor, Array.sub (sums, i))
        end)
    end

  fun restriction (grpTbl : 'g t, subTbl : 'h t, embed : 'h -> 'g, chi : char_elt) : char_elt =
    let
      val rG = numClasses grpTbl
      val () =
        if Vector.length chi <> rG then
          MathError.raiseError (MathError.DimensionMismatch, "CharTable.restriction", "character length mismatch")
        else ()
    in
      Vector.map (fn cjH => Vector.sub (chi, classOf (grpTbl, embed (#rep cjH)))) (#classes subTbl)
    end

  fun inflation (quotTbl : 'q t, grpTbl : 'g t, proj : 'g -> 'q, chi : char_elt) : char_elt =
    let
      val rQ = numClasses quotTbl
      val () =
        if Vector.length chi <> rQ then
          MathError.raiseError (MathError.DimensionMismatch, "CharTable.inflation", "character length mismatch")
        else ()
    in
      Vector.map (fn ciG => Vector.sub (chi, classOf (quotTbl, proj (#rep ciG)))) (#classes grpTbl)
    end

  fun tableToString (tbl : 'g t) : string =
    let
      val r = numClasses tbl
      val ccs = #classes tbl
      val irrs = #irreducibles tbl
      fun padRight (s, w) =
        if String.size s >= w then s
        else s ^ CharVector.tabulate (w - String.size s, fn _ => #" ")
      val hdrOrd = "ord:  " :: List.tabulate (r, fn i => IntInf.toString (#elemOrder (Vector.sub (ccs, i))))
      val hdrSz = "size: " :: List.tabulate (r, fn i => IntInf.toString (#classSize (Vector.sub (ccs, i))))
      val rows =
        List.tabulate (r, fn i =>
          ("X." ^ Int.toString (i + 1) ^ ": ") ::
          List.tabulate (r, fn j => cycToString (Vector.sub (Vector.sub (irrs, i), j))))
      val allRows = hdrOrd :: hdrSz :: rows
      val colWidths =
        List.tabulate (r + 1, fn col =>
          List.foldl (fn (row, w) => Int.max (w, String.size (List.nth (row, col)))) 2 allRows)
      fun fmtRow row =
        String.concatWith "  " (ListPair.map (fn (cell, w) => padRight (cell, w)) (row, colWidths))
    in
      "CharacterTable(|G|=" ^ IntInf.toString (#groupOrder tbl)
      ^ ", #cc=" ^ Int.toString r ^ ")\n"
      ^ String.concatWith "\n" (List.map fmtRow allRows)
    end

  (* ---- Brauer character tables, decomposition/Cartan matrices, and p-blocks ---- *)

  fun matMulMod (r : 'k RingCtx.ring_ctx) (a : 'k MatCtx.mat, b : 'k MatCtx.mat) : 'k MatCtx.mat =
    if Vector.length a = 0 then Vector.fromList []
    else MatCtx.mul r (a, b)

  fun idMatMod (r : 'k RingCtx.ring_ctx) (d : int) : 'k MatCtx.mat =
    Vector.tabulate (d, fn i =>
      Vector.tabulate (d, fn j => if i = j then #one r else #zero r))

  fun evalWordOnMod (m : 'k ModAlg.t, word : int list) : 'k MatCtx.mat =
    let
      val r = #ring (ModAlg.field m)
      val d = ModAlg.dim m
      val gVec = Vector.fromList (ModAlg.actionMatrices m)
    in
      List.foldl (fn (gi, acc) => matMulMod r (acc, Vector.sub (gVec, gi))) (idMatMod r d) word
    end

  fun buildBlocks (groupOrd : IntInf.int, p : IntInf.int,
                   irrs : char_elt vector, dMat : IntMat.t) : p_block list =
    let
      val r = IntMat.rows dMat
      val s = IntMat.cols dMat
      val vG = pValuation (p, groupOrd)
      val ordVis = Array.array (r, false)
      val brVis = Array.array (s, false)
      fun collectBlocks (startOrd, acc) =
        if startOrd >= r then List.rev acc
        else if Array.sub (ordVis, startOrd) then collectBlocks (startOrd + 1, acc)
        else
          let
            val () = Array.update (ordVis, startOrd, true)
            fun bfs (ordQ, brQ, ordAcc, brAcc) =
              case (ordQ, brQ) of
                ([], []) => (ListSort.sort Int.compare ordAcc, ListSort.sort Int.compare brAcc)
              | (oi :: oRest, _) =>
                  let
                    fun scanBr (j, bq, ba) =
                      if j >= s then (bq, ba)
                      else if not (Array.sub (brVis, j)) andalso IntMat.sub (dMat, oi, j) <> zeroI then
                        (Array.update (brVis, j, true); scanBr (j + 1, j :: bq, j :: ba))
                      else scanBr (j + 1, bq, ba)
                    val (brQ', brAcc') = scanBr (0, brQ, brAcc)
                  in
                    bfs (oRest, brQ', ordAcc, brAcc')
                  end
              | ([], bi :: bRest) =>
                  let
                    fun scanOrd (i, oq, oa) =
                      if i >= r then (oq, oa)
                      else if not (Array.sub (ordVis, i)) andalso IntMat.sub (dMat, i, bi) <> zeroI then
                        (Array.update (ordVis, i, true); scanOrd (i + 1, i :: oq, i :: oa))
                      else scanOrd (i + 1, oq, oa)
                    val (ordQ', ordAcc') = scanOrd (0, [], ordAcc)
                  in
                    bfs (ordQ', bRest, ordAcc', brAcc)
                  end
            val (oList, bList) = bfs ([startOrd], [], [startOrd], [])
            val defect =
              List.foldl
                (fn (oi, mx) =>
                  let
                    val dOrd =
                      case cycToRatOpt (Vector.sub (Vector.sub (irrs, oi), 0)) of
                        SOME q => Rational.num q
                      | NONE => oneI
                    val vD = pValuation (p, dOrd)
                  in
                    Int.max (mx, vG - vD)
                  end)
                0
                oList
          in
            collectBlocks (startOrd + 1, (oList, bList, defect) :: acc)
          end
      val raw = collectBlocks (0, [])
      fun assignIds ([], _, acc) = List.rev acc
        | assignIds ((os, bs, def) :: rest, bid, acc) =
            assignIds (rest, bid + 1,
              {blockId = bid, defect = def, ordinaryIndices = os, brauerIndices = bs} :: acc)
    in
      assignIds (raw, 0, [])
    end

  fun brauerCharacterTable (bdg : budget) (tbl : 'g t, p : IntInf.int, rng : Random.gen)
      : 'g brauer_table * Random.gen =
    let
      val () =
        if not (Prime.isPrime p) then
          MathError.raiseError
            (MathError.NotPrime, "CharTable.brauerCharacterTable",
             IntInf.toString p ^ " is not prime")
        else ()
      val r = numClasses tbl
      val ccs = #classes tbl
      val irrs = #irreducibles tbl
      val pRegList =
        let
          fun collect (i, acc) =
            if i < 0 then acc
            else if IntInf.mod (#elemOrder (Vector.sub (ccs, i)), p) <> zeroI then
              collect (i - 1, i :: acc)
            else collect (i - 1, acc)
        in
          collect (r - 1, [])
        end
      val pRegVec = Vector.fromList pRegList
      val s = Vector.length pRegVec
      val gOrd = #groupOrder tbl
    in
      if IntInf.mod (gOrd, p) <> zeroI then
        (* Semisimple case: p does not divide |G| *)
        let
          val dMat = IntMat.identity r
          val cMat = IntMat.identity r
          val blks = List.tabulate (r, fn i =>
            {blockId = i, defect = 0, ordinaryIndices = [i], brauerIndices = [i]})
        in
          ({
            prime = p,
            pRegularClasses = pRegVec,
            irreducibles = irrs,
            decompositionMatrix = dMat,
            cartanMatrix = cMat,
            blocks = blks
          }, rng)
        end
      else
        let
          val elemInfo =
            case #elementsOpt tbl of
              SOME info => info
            | NONE =>
                MathError.raiseError
                  (MathError.Domain, "CharTable.brauerCharacterTable",
                   "character table lacks group element data for Brauer computation")
          val ePrime = pPrimePart (p, #exponent tbl)
          val fDeg = multOrderMod (p, ePrime)
          val () =
            if fDeg > #maxDegree (#math bdg) then
              MathError.raiseError
                (MathError.Budget, "CharTable.brauerCharacterTable",
                 "splitting field degree " ^ Int.toString fDeg ^ " exceeds budget")
            else ()
          val fpField = FiniteField.init (p, 1)
          val fpFFCtx = FiniteField.finiteFieldCtx fpField
          val fpFCtx = #field fpFFCtx
          val fpR = #ring fpFCtx
          val splitField = FiniteField.init (p, fDeg)
          val splitFFCtx = FiniteField.finiteFieldCtx splitField
          val splitFCtx = #field splitFFCtx
          (* Conway-compatible primitive e'-th root of unity zF in splitField *)
          val primGen =
            if FiniteField.isConway splitField then FiniteField.gen splitField
            else #gen (FiniteField.primRoot splitField)
          val qSplit = FiniteField.order splitField
          val zF = FiniteField.pow (splitField, primGen, IntInf.div (IntInf.- (qSplit, oneI), ePrime))
          val ePrimeInt = IntInf.toInt ePrime
          (* Precompute zF^0 .. zF^{e'-1} for instant Brauer eigenvalue lifting *)
          val zFPows =
            let
              val arr = Array.array (ePrimeInt, FiniteField.one splitField)
              fun fill k =
                if k >= ePrimeInt then ()
                else
                  (Array.update (arr, k, FiniteField.mul (splitField, Array.sub (arr, k - 1), zF));
                   fill (k + 1))
              val () = fill 1
            in
              Array.vector arr
            end
          fun liftRootToCyc (lam : FiniteField.elt) : cyc_val =
            let
              fun find k =
                if k >= ePrimeInt then
                  MathError.raiseError
                    (MathError.Domain, "CharTable.brauerCharacterTable",
                     "eigenvalue is not an e'-th root of unity in splitting field")
                else if Vector.sub (zFPows, k) = lam then
                  cycRootOfUnity (ePrimeInt, k)
                else find (k + 1)
            in
              find 0
            end
          val pRegWords =
            Vector.tabulate (s, fn j =>
              let
                val cIdx = Vector.sub (pRegVec, j)
                val repIdx = Vector.sub (#repElemIdx elemInfo, cIdx)
              in
                Vector.sub (#wordOf elemInfo, repIdx)
              end)
          fun brauerCharOfMod (mSplit : FiniteField.elt ModAlg.t) : char_elt =
            Vector.tabulate (s, fn j =>
              if j = 0 then cycFromRat (Rational.fromInt (ModAlg.dim mSplit))
              else
                let
                  val mat = evalWordOnMod (mSplit, Vector.sub (pRegWords, j))
                  val cp = MatCtx.charPoly splitFCtx mat
                  val roots = PolyCtx.rootsFiniteField splitFFCtx cp
                in
                  List.foldl
                    (fn ((lam, mult), acc) =>
                      cycAdd (acc, cycScale (Rational.fromInt mult, liftRootToCyc lam)))
                    cycZero
                    roots
                end)
          fun embedFpElem (x : FiniteField.elt) : FiniteField.elt =
            let val cs = FiniteField.toCoeffs (fpField, x) in
              if Vector.length cs = 0 then FiniteField.zero splitField
              else FiniteField.ofInt (splitField, Vector.sub (cs, 0))
            end
          fun embedModToSplit (mFp : FiniteField.elt ModAlg.t) : FiniteField.elt ModAlg.t =
            let
              val mats =
                List.map (fn mat => Vector.map (fn row => Vector.map embedFpElem row) mat)
                  (ModAlg.actionMatrices mFp)
            in
              ModAlg.fromGroupActionMatrices (splitFCtx, ModAlg.dim mFp, mats)
            end
          val gCtx = #gCtx tbl
          val gens = #gens tbl
          val ng = List.length gens
          val trivBrauer = Vector.tabulate (s, fn _ => cycOne)
          val trivFp = ModAlg.trivialModule (fpFCtx, ng)
          (* Absorb an F_p[G]-module into (foundFp, foundBrauer) *)
          fun absorbFpMod (mFp : FiniteField.elt ModAlg.t,
                           foundFp : FiniteField.elt ModAlg.t list,
                           foundBr : char_elt list,
                           g : Random.gen)
              : FiniteField.elt ModAlg.t list * char_elt list * Random.gen =
            if List.length foundBr >= s orelse ModAlg.dim mFp = 0 then (foundFp, foundBr, g)
            else
              let
                val (consts, g1) = MeatAxe.constituents bdg fpFFCtx (g, mFp)
                fun addOne (c, fFp, fBr, gr) =
                  if List.length fBr >= s then (fFp, fBr, gr)
                  else
                    let
                      fun alreadyFp [] = false
                        | alreadyFp (u :: us) =
                            (ModAlg.dim u = ModAlg.dim c andalso
                             #dim (ModAlg.homSpace bdg (u, c)) > 0)
                            orelse alreadyFp us
                    in
                      if alreadyFp fFp then (fFp, fBr, gr)
                      else
                        let
                          val fFp' = c :: fFp
                          val ({splittingDeg, ...}, gr1) =
                            MeatAxe.isAbsolutelyIrreducible bdg fpFFCtx (gr, c)
                          val cSplit = embedModToSplit c
                          val (absMods, gr2) =
                            if splittingDeg = 1 then ([cSplit], gr1)
                            else MeatAxe.constituents bdg splitFFCtx (gr1, cSplit)
                          fun addBrauer (am, brAcc) =
                            let val phi = brauerCharOfMod am in
                              if List.exists (fn existing => charEqual (existing, phi)) brAcc then brAcc
                              else phi :: brAcc
                            end
                          val fBr' = List.foldl addBrauer fBr absMods
                        in
                          (fFp', fBr', gr2)
                        end
                    end
                fun foldC ([], fFp, fBr, gr) = (fFp, fBr, gr)
                  | foldC (c :: cs, fFp, fBr, gr) =
                      let val (fFp', fBr', gr') = addOne (c, fFp, fBr, gr) in
                        foldC (cs, fFp', fBr', gr')
                      end
              in
                foldC (consts, foundFp, foundBr, g1)
              end
          (* Build right regular F_p[G]-module *)
          fun buildRegularFpMod () : FiniteField.elt ModAlg.t =
            let
              val elts = #elts elemInfo
              val n = Vector.length elts
              val mulG = #mul gCtx
              val eqG = #equal gCtx
              fun idxOf x =
                let
                  fun scan i =
                    if i >= n then 0
                    else if eqG (Vector.sub (elts, i), x) then i
                    else scan (i + 1)
                in
                  scan 0
                end
              fun regMat g =
                Vector.tabulate (n, fn i =>
                  let val j = idxOf (mulG (Vector.sub (elts, i), g)) in
                    Vector.tabulate (n, fn c => if c = j then #one fpR else #zero fpR)
                  end)
            in
              ModAlg.fromGroupActionMatrices (fpFCtx, n, List.map regMat gens)
            end
          (* Build conjugation permutation F_p[G]-module on conjugacy class cIdx *)
          fun buildConjClassMod (cIdx : int) : FiniteField.elt ModAlg.t =
            let
              val elts = #elts elemInfo
              val eCls = #elemClass elemInfo
              val n = Vector.length elts
              fun collect (i, acc) =
                if i < 0 then Vector.fromList acc
                else if Vector.sub (eCls, i) = cIdx then collect (i - 1, Vector.sub (elts, i) :: acc)
                else collect (i - 1, acc)
              val clsElts = collect (n - 1, [])
              val m = Vector.length clsElts
              val mulG = #mul gCtx
              val invG = #inv gCtx
              val eqG = #equal gCtx
              fun findInCls x =
                let
                  fun go i =
                    if i >= m then 0
                    else if eqG (Vector.sub (clsElts, i), x) then i
                    else go (i + 1)
                in
                  go 0
                end
              fun conjMat g =
                let val gInv = invG g in
                  Vector.tabulate (m, fn i =>
                    let
                      val x = Vector.sub (clsElts, i)
                      val y = mulG (mulG (gInv, x), g)
                      val j = findInCls y
                    in
                      Vector.tabulate (m, fn c => if c = j then #one fpR else #zero fpR)
                    end)
                end
            in
              ModAlg.fromGroupActionMatrices (fpFCtx, m, List.map conjMat gens)
            end
          val dimCap = Int.min (#maxAlgDim bdg, 48)
          (* Stage 1: Small groups |G| <= 32 use regular module directly;
             larger groups use natural permutation / conjugation seeds + tensor closure *)
          val (foundFp1, foundBr1, rng1) =
            if IntInf.<= (gOrd, IntInf.fromInt 32) andalso IntInf.<= (gOrd, IntInf.fromInt (#maxAlgDim bdg)) then
              absorbFpMod (buildRegularFpMod (), [trivFp], [trivBrauer], rng)
            else
              let
                val (f0, b0, g0) =
                  case #permRepOpt elemInfo of
                    SOME (deg, toPerm) =>
                      let val natMod = ModAlg.permutationModule (fpFCtx, deg, List.map toPerm gens) in
                        absorbFpMod (natMod, [trivFp], [trivBrauer], rng)
                      end
                  | NONE => ([trivFp], [trivBrauer], rng)
                (* Add smallest nontrivial conjugacy class actions up to dimCap if needed *)
                val conjOrder =
                  ListSort.sort
                    (fn ((_, s1), (_, s2)) => IntInf.compare (s1, s2))
                    (List.tabulate (r - 1, fn i => (i + 1, #classSize (Vector.sub (ccs, i + 1)))))
                fun tryConj ([], fFp, fBr, g) = (fFp, fBr, g)
                  | tryConj ((cIdx, sz) :: rest, fFp, fBr, g) =
                      if List.length fBr >= s then (fFp, fBr, g)
                      else if IntInf.<= (sz, oneI) orelse IntInf.> (sz, IntInf.fromInt dimCap) then
                        tryConj (rest, fFp, fBr, g)
                      else
                        let val (fFp', fBr', g') = absorbFpMod (buildConjClassMod cIdx, fFp, fBr, g) in
                          tryConj (rest, fFp', fBr', g')
                        end
                val (f1, b1, g1) = tryConj (conjOrder, f0, b0, g0)
                (* Burnside-Brauer closure under Lambda^2, Sym^2, dual, and tensorProduct *)
                fun closureRound (round : int, fFp, fBr, g) =
                  if List.length fBr >= s orelse round >= 5 then (fFp, fBr, g)
                  else
                    let
                      val prevCnt = List.length fFp
                      val nonTrivs = List.filter (fn m => ModAlg.dim m > 1) fFp
                      fun tryUnary ([], fA, bA, gA) = (fA, bA, gA)
                        | tryUnary (u :: us, fA, bA, gA) =
                            if List.length bA >= s then (fA, bA, gA)
                            else
                              let
                                val du = ModAlg.dim u
                                val (f1', b1', g1') = absorbFpMod (ModAlg.dual u, fA, bA, gA)
                                val (f2', b2', g2') =
                                  if List.length b1' >= s orelse (du * (du - 1)) div 2 > dimCap then (f1', b1', g1')
                                  else absorbFpMod (ModAlg.exteriorPower bdg (u, 2), f1', b1', g1')
                                val (f3', b3', g3') =
                                  if List.length b2' >= s orelse (du * (du + 1)) div 2 > dimCap then (f2', b2', g2')
                                  else absorbFpMod (ModAlg.symmetricPower bdg (u, 2), f2', b2', g2')
                              in
                                tryUnary (us, f3', b3', g3')
                              end
                      val (fU, bU, gU) = tryUnary (nonTrivs, fFp, fBr, g)
                      (* Pairwise tensor products sorted by product dim *)
                      val pairs =
                        let
                          val vec = Vector.fromList fU
                          val nv = Vector.length vec
                          fun collect (i, j, acc) =
                            if i >= nv then acc
                            else if j >= nv then collect (i + 1, i + 1, acc)
                            else
                              let
                                val mi = Vector.sub (vec, i)
                                val mj = Vector.sub (vec, j)
                                val dProd = ModAlg.dim mi * ModAlg.dim mj
                              in
                                if ModAlg.dim mi <= 1 orelse ModAlg.dim mj <= 1 orelse dProd > dimCap then
                                  collect (i, j + 1, acc)
                                else collect (i, j + 1, (dProd, mi, mj) :: acc)
                              end
                        in
                          ListSort.sort (fn ((d1, _, _), (d2, _, _)) => Int.compare (d1, d2)) (collect (0, 0, []))
                        end
                      fun tryPairs ([], fA, bA, gA) = (fA, bA, gA)
                        | tryPairs ((_, u, v) :: ps, fA, bA, gA) =
                            if List.length bA >= s then (fA, bA, gA)
                            else
                              let val (fA', bA', gA') = absorbFpMod (ModAlg.tensorProduct (u, v), fA, bA, gA) in
                                tryPairs (ps, fA', bA', gA')
                              end
                      val (fP, bP, gP) = tryPairs (pairs, fU, bU, gU)
                    in
                      if List.length bP >= s orelse List.length fP = prevCnt then (fP, bP, gP)
                      else closureRound (round + 1, fP, bP, gP)
                    end
                val (f2, b2, g2) = closureRound (0, f1, b1, g1)
              in
                if List.length b2 < s andalso IntInf.<= (gOrd, IntInf.fromInt (#maxAlgDim bdg)) then
                  absorbFpMod (buildRegularFpMod (), f2, b2, g2)
                else (f2, b2, g2)
              end
          val _ = foundFp1
          val () =
            if List.length foundBr1 <> s then
              MathError.raiseError
                (MathError.Budget, "CharTable.brauerCharacterTable",
                 "found " ^ Int.toString (List.length foundBr1)
                 ^ " of " ^ Int.toString s ^ " Brauer irreducibles within budget")
            else ()
          val sortedBr = Vector.fromList (ListSort.sort compareChar foundBr1)
          (* Solve D * Phi = X_pReg over cycFieldCtx *)
          val phiMat : cyc_val MatCtx.mat =
            Vector.tabulate (s, fn a => Vector.sub (sortedBr, a))
          val xPReg : cyc_val MatCtx.mat =
            Vector.tabulate (r, fn i =>
              let val chi = Vector.sub (irrs, i) in
                Vector.tabulate (s, fn j => Vector.sub (chi, Vector.sub (pRegVec, j)))
              end)
          val dCycMat =
            case MatCtx.solveOpt cycFieldCtx (phiMat, xPReg) of
              SOME sol => sol
            | NONE =>
                MathError.raiseError
                  (MathError.Singular, "CharTable.brauerCharacterTable",
                   "Brauer character matrix is singular")
          val dRows =
            Vector.tabulate (r, fn i =>
              Vector.tabulate (s, fn j =>
                case cycToRatOpt (Vector.sub (Vector.sub (dCycMat, i), j)) of
                  SOME q =>
                    if Rational.isInt q andalso Rational.sign q >= 0 then Rational.num q
                    else
                      MathError.raiseError
                        (MathError.Domain, "CharTable.brauerCharacterTable",
                         "decomposition matrix entry is not a non-negative integer")
                | NONE =>
                    MathError.raiseError
                      (MathError.Domain, "CharTable.brauerCharacterTable",
                       "decomposition matrix entry is irrational")))
          val dMat = IntMat.fromRows dRows
          val cMat = IntMat.mul (IntMat.transpose dMat, dMat)
          val blks = buildBlocks (gOrd, p, irrs, dMat)
        in
          ({
            prime = p,
            pRegularClasses = pRegVec,
            irreducibles = sortedBr,
            decompositionMatrix = dMat,
            cartanMatrix = cMat,
            blocks = blks
          }, rng1)
        end
    end

  (* ---- Schur indices (Brauer-Witt + Frobenius-Schur + Roquette) & Rational table ---- *)

  (* Compute [Q_p(chi) : Q_p] and [Q_p(chi, zeta_m^k) : Q_p(chi)] via decomposition group D_p <= (Z/L Z)^* *)
  fun decompositionGroupGens (p : IntInf.int, L : int) : int list =
    let
      val pInt = IntInf.toInt p
      val vP = pValuation (p, IntInf.fromInt L)
      val pPow =
        let
          fun pw (0, acc) = acc
            | pw (k, acc) = pw (k - 1, acc * pInt)
        in
          pw (vP, 1)
        end
      val lPrime = L div pPow
      val frobGen =
        if lPrime <= 1 then []
        else if pPow <= 1 then [pInt mod L]
        else [crtPair (1, pPow, pInt mod lPrime, lPrime)]
      val inertiaGens =
        if pPow <= 1 then []
        else if pInt = 2 then
          let
            val g1 = if pPow >= 4 then [crtPair (pPow - 1, pPow, 1, lPrime)] else []
            val g2 = if pPow >= 8 then [crtPair (5, pPow, 1, lPrime)] else []
          in
            g1 @ g2
          end
        else
          let
            val pr = primRootModOddPrime pInt
            (* Find generator of (Z/p^a Z)^* *)
            fun powMod (b, e, m) =
              let
                fun go (base, k, acc) =
                  if k <= 0 then acc
                  else go ((base * base) mod m, k div 2, if k mod 2 = 1 then (acc * base) mod m else acc)
              in
                go (b mod m, e, 1)
              end
            val gUnit =
              if pPow = pInt then pr
              else if powMod (pr, pInt - 1, pInt * pInt) <> 1 then pr
              else pr + pInt
          in
            [if lPrime <= 1 then gUnit else crtPair (gUnit, pPow, 1, lPrime)]
          end
    in
      List.filter (fn k => gcdInt (k, L) = 1 andalso k mod L <> 1) (frobGen @ inertiaGens)
    end

  fun orbitSizeUnder (gens : int list, L : int, init : 'a, act : 'a * int -> 'a, eq : 'a * 'a -> bool) : int =
    let
      fun mem (x, xs) = List.exists (fn y => eq (x, y)) xs
      fun bfs ([], [], seen) = List.length seen
        | bfs ([], bk, seen) = bfs (List.rev bk, [], seen)
        | bfs (u :: rest, bk, seen) =
            let
              fun step ([], bkCur, sCur) = bfs (rest, bkCur, sCur)
                | step (k :: ks, bkCur, sCur) =
                    let val v = act (u, k) in
                      if mem (v, sCur) then step (ks, bkCur, sCur)
                      else step (ks, v :: bkCur, v :: sCur)
                    end
            in
              step (gens, bk, seen)
            end
    in
      if List.null gens orelse L <= 1 then 1
      else bfs ([init], [], [init])
    end

  fun schurIndex (bdg : budget) (tbl : 'g t, irredIdx : int) : schur_info =
    let
      val irrs = #irreducibles tbl
      val r = Vector.length irrs
      val () =
        if irredIdx < 0 orelse irredIdx >= r then
          MathError.raiseError (MathError.Domain, "CharTable.schurIndex", "irredIdx out of range")
        else ()
      val chi = Vector.sub (irrs, irredIdx)
      val d = IntInf.toInt (Rational.num (degree chi))
      val nu = frobeniusSchurIndicator (tbl, chi)
      val realIdx = if nu = ~1 then 2 else 1
    in
      if d <= 1 then
        {index = 1, localIndices = [], realIndex = 1}
      else
        let
          val ccs = #classes tbl
          val gCtx = #gCtx tbl
          val cFn = #classOfFn tbl
          val gOrd = #groupOrder tbl
          val isReal = charEqual (chi, charConj chi)
          val ub0 = if isReal then gcdInt (d, 2) else d
          (* Global upper bound from cyclic subgroup induction Ind_{<g_j>}^G(1) *)
          fun cyclicTrivUb (j, ubCur) =
            if j >= r orelse ubCur = 1 then ubCur
            else
              let
                val m = IntInf.toInt (#elemOrder (Vector.sub (ccs, j)))
                fun sumP (k, acc) =
                  if k >= m then acc
                  else sumP (k + 1, cycAdd (acc, Vector.sub (chi, lookupPowerClass (ccs, gCtx, cFn) (j, k))))
                val avg = cycScale (Rational.make (oneI, IntInf.fromInt m), sumP (0, cycZero))
              in
                case cycToRatOpt avg of
                  SOME q =>
                    if Rational.isInt q andalso Rational.sign q > 0 then
                      cyclicTrivUb (j + 1, gcdInt (ubCur, IntInf.toInt (Rational.num q)))
                    else cyclicTrivUb (j + 1, ubCur)
                | NONE => cyclicTrivUb (j + 1, ubCur)
              end
          val ub1 = cyclicTrivUb (0, ub0)
          (* Also tighten via centralizer permutation characters Ind_{C_G(g_j)}^G(1) *)
          val ub2 =
            if ub1 = 1 then 1
            else
              case #elementsOpt tbl of
                NONE => ub1
              | SOME info =>
                  let
                    val elts = #elts info
                    val eCls = #elemClass info
                    val n = Vector.length elts
                    val mulG = #mul gCtx
                    val eqG = #equal gCtx
                    fun tryCent (j, ubCur) =
                      if j >= r orelse ubCur = 1 then ubCur
                      else
                        let
                          val rep = #rep (Vector.sub (ccs, j))
                          fun sumCent (i, acc, cnt) =
                            if i >= n then (acc, cnt)
                            else
                              let val x = Vector.sub (elts, i) in
                                if eqG (mulG (x, rep), mulG (rep, x)) then
                                  sumCent (i + 1, cycAdd (acc, Vector.sub (chi, Vector.sub (eCls, i))), cnt + 1)
                                else sumCent (i + 1, acc, cnt)
                              end
                          val (sVal, cnt) = sumCent (0, cycZero, 0)
                          val avg = cycScale (Rational.make (oneI, IntInf.fromInt cnt), sVal)
                        in
                          case cycToRatOpt avg of
                            SOME q =>
                              if Rational.isInt q andalso Rational.sign q > 0 then
                                tryCent (j + 1, gcdInt (ubCur, IntInf.toInt (Rational.num q)))
                              else tryCent (j + 1, ubCur)
                          | NONE => tryCent (j + 1, ubCur)
                        end
                  in
                    tryCent (1, ub1)
                  end
        in
          if ub2 = 1 then
            {index = 1, localIndices = [], realIndex = 1}
          else
            let
              (* Compute local Schur indices m_p(chi) for each prime p | |G| *)
              val ordFacs = #factors (FactorInt.factorInt gOrd)
              val condChi =
                Vector.foldl (fn (x, acc) => lcmInt (acc, #conductor (cycNormalize x))) 1 chi
              val galOrbitSize = List.length (galoisConjugates (tbl, chi))
              (* Determine exact local upper bound at prime p *)
              fun localBoundAt (p : IntInf.int, vG : int) : int =
                let
                  val vD = pValuation (p, IntInf.fromInt d)
                in
                  if vD >= vG then 1
                  else
                    let
                      val yamadaBound =
                        if p = twoI then gcdInt (ub2, 2)
                        else gcdInt (ub2, IntInf.toInt (IntInf.- (p, oneI)))
                    in
                      if yamadaBound = 1 then 1
                      else
                        let
                          val dGens = decompositionGroupGens (p, condChi)
                          val localDeg =
                            orbitSizeUnder (dGens, condChi, chi,
                              fn (c, k) => Vector.map (fn x => cycGalois (x, k)) c,
                              charEqual)
                          (* Check eigenvalue multiplicities on cyclic subgroups over Q_p(chi) *)
                          fun refineCyclic (j, curUb) =
                            if j >= r orelse curUb = 1 then curUb
                            else
                              let
                                val m = IntInf.toInt (#elemOrder (Vector.sub (ccs, j)))
                                val L = lcmInt (condChi, m)
                                val dGensL = decompositionGroupGens (p, L)
                                (* Eigenvalue multiplicity of zeta_m^s in chi(g_j) *)
                                fun tryS (s, u) =
                                  if s >= m orelse u = 1 then u
                                  else
                                    let
                                      fun sumK (k, acc) =
                                        if k >= m then acc
                                        else
                                          let
                                            val v = Vector.sub (chi, lookupPowerClass (ccs, gCtx, cFn) (j, k))
                                            val z = cycRootOfUnity (m, (~k * s) mod m)
                                          in
                                            sumK (k + 1, cycAdd (acc, cycMul (v, z)))
                                          end
                                      val multCyc = cycScale (Rational.make (oneI, IntInf.fromInt m), sumK (0, cycZero))
                                    in
                                      case cycToRatOpt multCyc of
                                        SOME q =>
                                          if Rational.isInt q andalso Rational.sign q > 0 then
                                            let
                                              val mult = IntInf.toInt (Rational.num q)
                                              val root = cycRootOfUnity (m, s)
                                              val pairOrb =
                                                orbitSizeUnder (dGensL, L, (chi, root),
                                                  fn ((c, z), k) =>
                                                    (Vector.map (fn x => cycGalois (x, k)) c, cycGalois (z, k)),
                                                  fn ((c1, z1), (c2, z2)) => charEqual (c1, c2) andalso cycEqual (z1, z2))
                                              val relDeg = pairOrb div localDeg
                                            in
                                              tryS (s + 1, gcdInt (u, mult * relDeg))
                                            end
                                          else tryS (s + 1, u)
                                      | NONE => tryS (s + 1, u)
                                    end
                              in
                                refineCyclic (j + 1, tryS (0, curUb))
                              end
                          val b1 = refineCyclic (0, yamadaBound)
                        in
                          if b1 = 1 then 1
                          else if p = twoI then
                            (* Check 2-local index via Roquette's theorem on a Sylow 2-subgroup *)
                            case #elementsOpt tbl of
                              NONE => if realIdx = 2 then 2 else 1
                            | SOME info =>
                                let
                                  val elts = #elts info
                                  val n = Vector.length elts
                                  val sylOrder =
                                    let
                                      fun pw (0, acc) = acc
                                        | pw (k, acc) = pw (k - 1, acc * 2)
                                    in
                                      pw (vG, 1)
                                    end
                                  (* Find a Sylow 2-subgroup by greedy extension of 2-elements *)
                                  val twoElts =
                                    let
                                      fun collect (i, acc) =
                                        if i < 0 then acc
                                        else
                                          let
                                            val x = Vector.sub (elts, i)
                                            val ox = elemOrderInCtx gCtx x
                                          in
                                            if ox > 1 andalso pPrimePart (twoI, IntInf.fromInt ox) = oneI then
                                              collect (i - 1, x :: acc)
                                            else collect (i - 1, acc)
                                          end
                                    in
                                      collect (n - 1, [])
                                    end
                                  fun buildSylow (curGens, curOrd) =
                                    if curOrd >= sylOrder then curGens
                                    else
                                      let
                                        fun tryNext [] = curGens
                                          | tryNext (x :: xs) =
                                              let
                                                val cand = x :: curGens
                                                val {elts = subE, ...} =
                                                  enumerateGroup (sylOrder + 1, "CharTable.schurIndex") (gCtx, cand)
                                                val newOrd = Vector.length subE
                                              in
                                                if newOrd > curOrd andalso newOrd <= sylOrder
                                                   andalso sylOrder mod newOrd = 0 then
                                                  buildSylow (cand, newOrd)
                                                else tryNext xs
                                              end
                                              handle MathError.Error _ => tryNext xs
                                      in
                                        tryNext twoElts
                                      end
                                  val sylGens = buildSylow ([], 1)
                                  val sylTbl = dixonSchneider bdg (gCtx, sylGens)
                                  val resChi = restriction (tbl, sylTbl, fn x => x, chi)
                                  val decomp = decompose (sylTbl, resChi)
                                  val sylIrrs = irreducibles sylTbl
                                  (* By Roquette + Brauer-Witt, m_{Q_2}(chi) = 2 iff some constituent
                                     theta of chi|_P has nu_2(theta) = -1 and odd mult * [Q_2(chi,theta):Q_2(chi)] *)
                                  fun witnessQuat [] = false
                                    | witnessQuat ((ti, multInf) :: rest) =
                                        let
                                          val mult = IntInf.toInt multInf
                                          val theta = Vector.sub (sylIrrs, ti)
                                          val nuT = frobeniusSchurIndicator (sylTbl, theta)
                                        in
                                          if nuT = ~1 andalso mult mod 2 = 1 then
                                            let
                                              val condT =
                                                Vector.foldl (fn (x, acc) => lcmInt (acc, #conductor (cycNormalize x))) 1 theta
                                              val L = lcmInt (condChi, condT)
                                              val dGensL = decompositionGroupGens (twoI, L)
                                              val pairOrb =
                                                orbitSizeUnder (dGensL, L, (chi, theta),
                                                  fn ((c, th), k) =>
                                                    (Vector.map (fn x => cycGalois (x, k)) c,
                                                     Vector.map (fn x => cycGalois (x, k)) th),
                                                  fn ((c1, t1), (c2, t2)) => charEqual (c1, c2) andalso charEqual (t1, t2))
                                              val relDeg = pairOrb div localDeg
                                              (* Over Q_2(theta), algebra has index 2; over Q_2(chi,theta),
                                                 index is 2 / gcd(2, [Q_2(chi,theta) : Q_2(theta)])! *)
                                              val thetaLocalDeg =
                                                orbitSizeUnder (dGensL, L, theta,
                                                  fn (th, k) => Vector.map (fn x => cycGalois (x, k)) th,
                                                  charEqual)
                                              val degOverTheta = pairOrb div thetaLocalDeg
                                            in
                                              if degOverTheta mod 2 = 1 andalso relDeg mod 2 = 1 then true
                                              else witnessQuat rest
                                            end
                                          else witnessQuat rest
                                        end
                                in
                                  if witnessQuat decomp then 2 else 1
                                end
                          else
                            (* Odd prime p: by Brauer-Witt + Yamada, m_{Q_p}(chi) > 1 requires
                               a ramified cyclotomic section: a p-element x whose cyclic group <x>
                               is normalized without centralizing by some p'-element y in G. *)
                            case #elementsOpt tbl of
                              NONE => 1
                            | SOME info =>
                                let
                                  val elts = #elts info
                                  val n = Vector.length elts
                                  val mulG = #mul gCtx
                                  val invG = #inv gCtx
                                  val eqG = #equal gCtx
                                  fun inCyclic (x, target, ordX) =
                                    let
                                      fun go (cur, k) =
                                        if k >= ordX then false
                                        else if eqG (cur, target) then true
                                        else go (mulG (cur, x), k + 1)
                                    in
                                      go (x, 1)
                                    end
                                  val pPrimeElts =
                                    let
                                      fun collect (i, acc) =
                                        if i < 0 then acc
                                        else
                                          let
                                            val y = Vector.sub (elts, i)
                                            val oy = elemOrderInCtx gCtx y
                                          in
                                            if oy > 1 andalso IntInf.mod (IntInf.fromInt oy, p) <> zeroI then
                                              collect (i - 1, y :: acc)
                                            else collect (i - 1, acc)
                                          end
                                    in
                                      collect (n - 1, [])
                                    end
                                  val hasRamifiedSection =
                                    let
                                      fun checkCls j =
                                        if j >= r then false
                                        else
                                          let
                                            val cj = Vector.sub (ccs, j)
                                            val ordXInf = #elemOrder cj
                                            val ordX = IntInf.toInt ordXInf
                                          in
                                            if ordX <= 1 orelse pPrimePart (p, ordXInf) <> oneI then
                                              checkCls (j + 1)
                                            else
                                              let
                                                val x = #rep cj
                                                val found =
                                                  List.exists
                                                    (fn y =>
                                                      let val conj = mulG (mulG (invG y, x), y) in
                                                        not (eqG (conj, x)) andalso inCyclic (x, conj, ordX)
                                                      end)
                                                    pPrimeElts
                                              in
                                                found orelse checkCls (j + 1)
                                              end
                                          end
                                    in
                                      checkCls 1
                                    end
                                in
                                  if not hasRamifiedSection then 1
                                  else b1
                                end
                        end
                    end
                end
              val rawLocals =
                List.mapPartial
                  (fn (p, vG) =>
                    let val mp = localBoundAt (p, vG) in
                      if mp > 1 then SOME (p, mp) else NONE
                    end)
                  ordFacs
              (* Hilbert reciprocity check when realIdx = 2 and [Q(chi):Q] is odd:
                 if no finite local prime was flagged yet, check unique even prime 2. *)
              val locals =
                if realIdx = 2 andalso galOrbitSize mod 2 = 1 andalso List.null rawLocals then
                  [(twoI, 2)]
                else rawLocals
              val finalIdx =
                List.foldl (fn ((_, mp), acc) => lcmInt (acc, mp)) realIdx locals
            in
              {index = finalIdx, localIndices = locals, realIndex = realIdx}
            end
        end
    end

  fun rationalCharacterTable (bdg : budget) (tbl : 'g t) : rational_char_table =
    let
      val irrs = #irreducibles tbl
      val r = Vector.length irrs
      val used = Array.array (r, false)
      fun collect (i, charsRev, schursRev, orbsRev) =
        if i >= r then
          {
            irreducibles = Vector.fromList (List.rev charsRev),
            schurIndices = Vector.fromList (List.rev schursRev),
            galoisOrbitSizes = Vector.fromList (List.rev orbsRev)
          }
        else if Array.sub (used, i) then
          collect (i + 1, charsRev, schursRev, orbsRev)
        else
          let
            val chi = Vector.sub (irrs, i)
            val conjs = galoisConjugates (tbl, chi)
            val orbSize = List.length conjs
            (* Mark all indices in this Galois orbit *)
            val () =
              let
                fun mark j =
                  if j >= r then ()
                  else
                    (if List.exists (fn c => charEqual (c, Vector.sub (irrs, j))) conjs then
                       Array.update (used, j, true)
                     else ();
                     mark (j + 1))
              in
                mark i
              end
            val schur = #index (schurIndex bdg (tbl, i))
            val sumOrb =
              List.foldl (fn (c, acc) => charAdd (acc, c))
                (Vector.tabulate (r, fn _ => cycZero))
                conjs
            val scaled = charScale (Rational.fromInt schur, sumOrb)
            val intRow =
              Vector.map
                (fn x =>
                  case cycToRatOpt x of
                    SOME q => Rational.num q
                  | NONE =>
                      MathError.raiseError
                        (MathError.Domain, "CharTable.rationalCharacterTable",
                         "Galois orbit sum is not rational"))
                scaled
          in
            collect (i + 1, intRow :: charsRev, schur :: schursRev, orbSize :: orbsRev)
          end
    in
      collect (0, [], [], [])
    end
end
