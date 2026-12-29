(* libraries: test/unit rational random math/algebra math/nt math/poly math/linalg math/ncalg *)
(* M21 / P0.M5 black-box acceptance tests for lib/math/ncalg: AssocAlg. *)

structure AssocAlgTest =
struct
  structure R = Rational

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun q (n : int, d : int) : R.t = R.make (z n, z d)

  fun ratVec (xs : R.t list) : R.t vector = Vector.fromList xs

  fun intVec (xs : int list) : R.t vector =
    Vector.fromList (List.map R.fromInt xs)

  fun vecToList (v : 'a vector) : 'a list =
    List.tabulate (Vector.length v, fn i => Vector.sub (v, i))

  fun ratMat (rows : int list list) : RatMat.t =
    RatMat.fromRows (Vector.fromList (List.map intVec rows))

  fun ratMatQ (rows : R.t list list) : RatMat.t =
    RatMat.fromRows (Vector.fromList (List.map ratVec rows))

  fun ratPolyInt (cs : int list) : RatPoly.t =
    RatPoly.fromCoeffs (intVec cs)

  fun eltInt (xs : int list) : AssocAlg.elt =
    AssocAlg.fromCoords (intVec xs)

  fun eltQ (xs : R.t list) : AssocAlg.elt =
    AssocAlg.fromCoords (ratVec xs)

  fun zeroElt (al : AssocAlg.t) : AssocAlg.elt =
    AssocAlg.fromCoords (Vector.tabulate (AssocAlg.dim al, fn _ => R.zero))

  fun oneElt (al : AssocAlg.t) : AssocAlg.elt =
    AssocAlg.polEval (al, RatPoly.one, zeroElt al)

  fun basisElt (al : AssocAlg.t, i : int) : AssocAlg.elt =
    AssocAlg.fromCoords (Vector.tabulate (AssocAlg.dim al, fn j => if j = i then R.one else R.zero))

  fun allBasisElts (al : AssocAlg.t) : AssocAlg.elt list =
    List.tabulate (AssocAlg.dim al, fn i => basisElt (al, i))

  fun modPos (a : IntInf.int, p : IntInf.int) : IntInf.int =
    let
      val r = IntInf.rem (a, p)
    in
      if IntInf.< (r, z 0) then IntInf.+ (r, p) else r
    end

  fun eltEq (al : AssocAlg.t, x : AssocAlg.elt, y : AssocAlg.elt) : bool =
    let
      val p = AssocAlg.char al
      val vx = AssocAlg.toCoords x
      val vy = AssocAlg.toCoords y
      val d = AssocAlg.dim al
    in
      if Vector.length vx <> d orelse Vector.length vy <> d then false
      else if p = z 0 then vx = vy
      else
        let
          fun ratMod (r : R.t) : IntInf.int =
            let
              val num = modPos (R.num r, p)
              val den = modPos (R.den r, p)
              fun invP (a : IntInf.int) : IntInf.int =
                IntInf.pow (a, IntInf.toInt (IntInf.- (p, z 2)))
            in
              if den = z 1 then num
              else modPos (IntInf.* (num, invP den), p)
            end
          fun go i =
            if i >= d then true
            else if ratMod (Vector.sub (vx, i)) = ratMod (Vector.sub (vy, i)) then go (i + 1)
            else false
        in
          go 0
        end
    end

  fun eltIsZero (al : AssocAlg.t, x : AssocAlg.elt) : bool =
    eltEq (al, x, zeroElt al)

  fun eltToString (x : AssocAlg.elt) : string =
    "[" ^ String.concatWith ", " (List.map R.toString (vecToList (AssocAlg.toCoords x))) ^ "]"

  fun checkEltEq (label : string, al : AssocAlg.t, expected : AssocAlg.elt, actual : AssocAlg.elt) : unit =
    Expect.equal (fn (a, b) => eltEq (al, a, b), eltToString) (label, expected, fn () => actual)

  fun mathErrorKindStr (k : MathError.kind) : string =
    case k of
      MathError.Domain => "Domain"
    | MathError.DivByZero => "DivByZero"
    | MathError.Singular => "Singular"
    | MathError.NotPrime => "NotPrime"
    | MathError.NotIrreducible => "NotIrreducible"
    | MathError.DimensionMismatch => "DimensionMismatch"
    | MathError.RingMismatch => "RingMismatch"
    | MathError.Precision => "Precision"
    | MathError.Budget => "Budget"
    | MathError.DataMissing => "DataMissing"
    | MathError.Unsupported => "Unsupported"

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    (ignore (f ()); Expect.that (label ^ ": expected MathError." ^ mathErrorKindStr expected ^ ", succeeded", false))
    handle MathError.Error {kind, msg, ...} =>
      if kind = expected then Expect.that (label, true)
      else Expect.that (label ^ ": expected " ^ mathErrorKindStr expected ^ ", got " ^ mathErrorKindStr kind ^ " (" ^ msg ^ ")", false)

  fun expectAnyMathError (label : string, kinds : MathError.kind list, f : unit -> 'a) : unit =
    (ignore (f ()); Expect.that (label ^ ": expected MathError, succeeded", false))
    handle MathError.Error {kind, msg, ...} =>
      if List.exists (fn k => k = kind) kinds then Expect.that (label, true)
      else Expect.that (label ^ ": unexpected " ^ mathErrorKindStr kind ^ " (" ^ msg ^ ")", false)

  (* Multiply RatMat by AssocAlg.elt coordinates *)
  fun applyMatToElt (alOut : AssocAlg.t, m : RatMat.t, x : AssocAlg.elt) : AssocAlg.elt =
    let
      val rows = RatMat.rows m
      val cols = RatMat.cols m
      val vx = AssocAlg.toCoords x
      val () = if cols <> Vector.length vx then raise Fail "applyMatToElt: dim mismatch" else ()
      val out = Vector.tabulate (rows, fn i =>
        let
          fun loop (j, acc) =
            if j >= cols then acc
            else loop (j + 1, R.+ (acc, R.* (RatMat.sub (m, i, j), Vector.sub (vx, j))))
        in
          loop (0, R.zero)
        end)
      val p = AssocAlg.char alOut
    in
      if p = z 0 then AssocAlg.fromCoords out
      else AssocAlg.add (alOut, AssocAlg.fromCoords out, zeroElt alOut)
    end

  (* Matrix rank over al's base field (Q or F_p) *)
  fun matRankOverChar (p : IntInf.int, m : RatMat.t) : int =
    if RatMat.rows m = 0 orelse RatMat.cols m = 0 then 0
    else if p = z 0 then RatMat.rank m
    else
      let
        val fctx : IntInf.int RingCtx.field_ctx =
          let
            fun invP a =
              let
                fun ext (r0, r1, s0, s1) =
                  if r1 = z 0 then modPos (s0, p)
                  else
                    let val (q0, r2) = IntInf.quotRem (r0, r1) in
                      ext (r1, r2, s1, IntInf.- (s0, IntInf.* (q0, s1)))
                    end
              in
                ext (modPos (a, p), p, z 1, z 0)
              end
            val ring : IntInf.int RingCtx.ring_ctx = {
              name = "F_" ^ IntInf.toString p,
              isCommutative = true,
              characteristic = p,
              zero = z 0,
              one = z 1,
              isZero = fn x => modPos (x, p) = z 0,
              equal = fn (a, b) => modPos (IntInf.- (a, b), p) = z 0,
              compare = fn (a, b) => IntInf.compare (modPos (a, p), modPos (b, p)),
              toString = IntInf.toString,
              add = fn (a, b) => modPos (IntInf.+ (a, b), p),
              sub = fn (a, b) => modPos (IntInf.- (a, b), p),
              neg = fn a => modPos (IntInf.~ a, p),
              mul = fn (a, b) => modPos (IntInf.* (a, b), p),
              fromInt = fn a => modPos (a, p),
              invOpt = fn a => if modPos (a, p) = z 0 then NONE else SOME (invP a)
            }
          in
            {
              ring = ring,
              inv = invP,
              divF = fn (a, b) => modPos (IntInf.* (a, invP b), p),
              fromRational = fn r => modPos (IntInf.* (R.num r, invP (R.den r)), p)
            }
          end
        val rows = Vector.tabulate (RatMat.rows m, fn i =>
          Vector.tabulate (RatMat.cols m, fn j => #fromRational fctx (RatMat.sub (m, i, j))))
      in
        MatCtx.rank fctx rows
      end

  fun matRowsAsElts (m : RatMat.t) : AssocAlg.elt list =
    List.tabulate (RatMat.rows m, fn i =>
      AssocAlg.fromCoords (Vector.tabulate (RatMat.cols m, fn j => RatMat.sub (m, i, j))))

  fun inRowSpan (p : IntInf.int, basis : RatMat.t, v : AssocAlg.elt) : bool =
    let
      val r = RatMat.rows basis
      val c = RatMat.cols basis
      val vv = AssocAlg.toCoords v
      val aug = RatMat.fromRows (Vector.tabulate (r + 1, fn i =>
        if i < r then Vector.tabulate (c, fn j => RatMat.sub (basis, i, j))
        else Vector.tabulate (c, fn j => Vector.sub (vv, j))))
    in
      matRankOverChar (p, aug) = matRankOverChar (p, basis)
    end

  fun ratMatModEq (p : IntInf.int, a : RatMat.t, b : RatMat.t) : bool =
    if RatMat.rows a <> RatMat.rows b orelse RatMat.cols a <> RatMat.cols b then false
    else if p = z 0 then a = b
    else
      let
        val r = RatMat.rows a
        val c = RatMat.cols a
        fun go (i, j) =
          if i >= r then true
          else if j >= c then go (i + 1, 0)
          else
            let
              val diff = R.- (RatMat.sub (a, i, j), RatMat.sub (b, i, j))
            in
              if modPos (R.num diff, p) = z 0 then go (i, j + 1) else false
            end
      in
        go (0, 0)
      end

  (* Verify an algebra homomorphism matrix M : al1 -> al2 *)
  fun verifyAlgHom (label : string, al1 : AssocAlg.t, al2 : AssocAlg.t, m : RatMat.t) : unit =
    let
      val d1 = AssocAlg.dim al1
      val d2 = AssocAlg.dim al2
      val () = Expect.eq Int.toString (label ^ ": hom rows", d2, fn () => RatMat.rows m)
      val () = Expect.eq Int.toString (label ^ ": hom cols", d1, fn () => RatMat.cols m)
      val b1 = allBasisElts al1
      val phi1 = applyMatToElt (al2, m, oneElt al1)
      val () = checkEltEq (label ^ ": phi(1)=1", al2, oneElt al2, phi1)
      val () =
        List.app (fn ei =>
          List.app (fn ej =>
            let
              val lhs = applyMatToElt (al2, m, AssocAlg.mul (al1, ei, ej))
              val rhs = AssocAlg.mul (al2, applyMatToElt (al2, m, ei), applyMatToElt (al2, m, ej))
            in
              if not (eltEq (al2, lhs, rhs)) then
                Expect.fail (label ^ ": phi(ei*ej) <> phi(ei)*phi(ej)")
              else ()
            end) b1) b1
    in
      Expect.that (label ^ ": multiplicative homomorphism", true)
    end

  fun verifyIsom (label : string, al1 : AssocAlg.t, al2 : AssocAlg.t, isoOpt : RatMat.t option) : unit =
    case isoOpt of
      NONE => Expect.fail (label ^ ": expected SOME isomorphism, got NONE")
    | SOME m =>
        let
          val d = AssocAlg.dim al1
          val p = AssocAlg.char al1
        in
          Expect.eq Int.toString (label ^ ": dim match", d, fn () => AssocAlg.dim al2);
          Expect.eq IntInf.toString (label ^ ": char match", p, fn () => AssocAlg.char al2);
          Expect.eq Int.toString (label ^ ": full rank", d, fn () => matRankOverChar (p, m));
          verifyAlgHom (label, al1, al2, m)
        end

  (* ---- Standard Algebra Builders ---- *)

  (* Quaternion algebra (a, b)_K in basis [1, i, j, k] with i^2=a, j^2=b, ij=k=-ji *)
  fun quatTables (a : int, b : int) : RatMat.t vector =
    let
      val m1 = ratMat [[1,0,0,0], [0,1,0,0], [0,0,1,0], [0,0,0,1]]
      val mi = ratMat [[0,a,0,0], [1,0,0,0], [0,0,0,a], [0,0,1,0]]
      val mj = ratMat [[0,0,b,0], [0,0,0,~b], [1,0,0,0], [0,~1,0,0]]
      val mk = ratMat [[0,0,0,~a*b], [0,0,b,0], [0,~a,0,0], [1,0,0,0]]
    in
      Vector.fromList [m1, mi, mj, mk]
    end

  (* M_2(K) in basis [E11, E12, E21, E22] (non-standard 1 = E11 + E22) *)
  fun mat2NonStdTables () : RatMat.t vector =
    let
      val e11 = ratMat [[1,1,0,0], [0,0,0,0], [0,0,0,0], [0,0,0,0]]
      val e12 = ratMat [[0,0,0,0], [0,0,1,1], [0,0,0,0], [0,0,0,0]] (* wait: E12*E21=E11, E12*E22=E12 *)
      (* Let's write carefully: basis is (0:E11, 1:E12, 2:E21, 3:E22) *)
      val m0 = ratMat [[1,0,0,0], [0,1,0,0], [0,0,0,0], [0,0,0,0]]
      val m1 = ratMat [[0,0,1,0], [0,0,0,1], [0,0,0,0], [0,0,0,0]]
      val m2 = ratMat [[0,0,0,0], [0,0,0,0], [1,0,0,0], [0,1,0,0]]
      val m3 = ratMat [[0,0,0,0], [0,0,0,0], [0,0,1,0], [0,0,0,1]]
      val _ = (e11, e12)
    in
      Vector.fromList [m0, m1, m2, m3]
    end

  (* M_2(K) in standard-identity basis [I, E12, E21, E22] *)
  fun mat2StdTables () : RatMat.t vector =
    let
      (* Basis: b0 = I, b1 = E12, b2 = E21, b3 = E22 (note E11 = b0 - b3) *)
      (* b0 * bj = bj *)
      val m0 = ratMat [[1,0,0,0], [0,1,0,0], [0,0,1,0], [0,0,0,1]]
      (* b1 * b0 = b1; b1*b1 = 0; b1*b2 = E11 = b0 - b3; b1*b3 = E12 = b1 *)
      val m1 = ratMat [[0,0,1,0], [1,0,0,1], [0,0,0,0], [0,0,~1,0]]
      (* b2 * b0 = b2; b2*b1 = E22 = b3; b2*b2 = 0; b2*b3 = 0 *)
      val m2 = ratMat [[0,0,0,0], [0,0,0,0], [1,0,0,0], [0,1,0,0]]
      (* b3 * b0 = b3; b3*b1 = 0; b3*b2 = E21 = b2; b3*b3 = E22 = b3 *)
      val m3 = ratMat [[0,0,0,0], [0,0,0,0], [0,0,1,0], [1,0,0,1]]
    in
      Vector.fromList [m0, m1, m2, m3]
    end

  (* Companion matrix algebra K[x]/(f(x)) in basis [1, x, ..., x^{d-1}], f monic *)
  fun polyQuotTables (fCoeffs : int list) : RatMat.t vector =
    let
      val d = List.length fCoeffs - 1
      val cVec = Vector.fromList fCoeffs
      (* Build multiplication by x: x * x^j = x^{j+1} for j < d-1, else -sum c_k x^k *)
      val mx = RatMat.fromRows (Vector.tabulate (d, fn k =>
        Vector.tabulate (d, fn j =>
          if j < d - 1 then (if k = j + 1 then R.one else R.zero)
          else R.fromInt (~ (Vector.sub (cVec, k))))))
      fun powMat (m : RatMat.t, k : int) : RatMat.t =
        if k = 0 then RatMat.identity d
        else RatMat.mul (m, powMat (m, k - 1))
    in
      Vector.tabulate (d, fn i => powMat (mx, i))
    end

  (* Upper triangular T_2(K) in basis [I, E12, E22] *)
  fun upperTri2Tables () : RatMat.t vector =
    let
      (* b0 = I, b1 = E12, b2 = E22; b1*b1=0, b1*b2=b1, b2*b1=0, b2*b2=b2 *)
      val m0 = ratMat [[1,0,0], [0,1,0], [0,0,1]]
      val m1 = ratMat [[0,0,0], [1,0,1], [0,0,0]]
      val m2 = ratMat [[0,0,0], [0,0,0], [1,0,1]]
    in
      Vector.fromList [m0, m1, m2]
    end

  (* Upper triangular T_3(K) in basis [E11, E22, E33, E12, E23, E13] *)
  fun upperTri3Tables () : RatMat.t vector =
    let
      val pairs = Vector.fromList [(0,0), (1,1), (2,2), (0,1), (1,2), (0,2)]
      fun idxOf (r, c) =
        let
          fun go k =
            if k >= 6 then NONE
            else if Vector.sub (pairs, k) = (r, c) then SOME k
            else go (k + 1)
        in
          go 0
        end
    in
      Vector.tabulate (6, fn i =>
        let val (ri, ci) = Vector.sub (pairs, i) in
          RatMat.fromRows (Vector.tabulate (6, fn k =>
            Vector.tabulate (6, fn j =>
              let val (rj, cj) = Vector.sub (pairs, j) in
                if ci = rj then
                  case idxOf (ri, cj) of
                    SOME p => if p = k then R.one else R.zero
                  | NONE => R.zero
                else R.zero
              end)))
        end)
    end

  (* Direct product of two multiplication-table algebras *)
  fun directProdTables (t1 : RatMat.t vector, t2 : RatMat.t vector) : RatMat.t vector =
    let
      val d1 = Vector.length t1
      val d2 = Vector.length t2
      val d = d1 + d2
      fun block1 m =
        RatMat.fromRows (Vector.tabulate (d, fn i =>
          Vector.tabulate (d, fn j =>
            if i < d1 andalso j < d1 then RatMat.sub (m, i, j) else R.zero)))
      fun block2 m =
        RatMat.fromRows (Vector.tabulate (d, fn i =>
          Vector.tabulate (d, fn j =>
            if i >= d1 andalso j >= d1 then RatMat.sub (m, i - d1, j - d1) else R.zero)))
    in
      Vector.concat [Vector.map block1 t1, Vector.map block2 t2]
    end

  (* Canonical permutation groups *)
  fun perm (xs : int list) : Perm.t = Perm.fromImages (Vector.fromList xs)

  val gensS3 = [perm [2,1,3], perm [2,3,1]]
  val gensD4 = [perm [2,3,4,1], perm [2,1,4,3]]
  val gensS4 = [perm [2,1,3,4], perm [2,3,4,1]]
  (* Q_8 inside S_8 via left regular representation of {1, -1, i, -i, j, -j, k, -k} *)
  val gensQ8 = [
    perm [3,4,2,1,7,8,6,5], (* left mul by i: 1->i, -1->-i, i->-1, -i->1, j->k, -j->-k, k->-j, -k->j *)
    perm [5,6,8,7,2,1,4,3]  (* left mul by j: 1->j, -1->-j, i->-k, -i->k, j->-1, -j->1, k->i, -k->-i *)
  ]

  (* ---- Test 1: Multiplication-table construction, inspection, non-associativity ---- *)
  fun testTableInitAndAssociativity () =
    let
      val aQ = AssocAlg.tableInit (polyQuotTables [~1, 1], NONE)
      val aSqrt2 = AssocAlg.tableInit (polyQuotTables [~2, 0, 1], NONE)
      val aM2Q = AssocAlg.tableInit (mat2NonStdTables (), NONE)
      val aM2F3 = AssocAlg.tableInit (mat2StdTables (), SOME (z 3))
      val aH = AssocAlg.tableInit (quatTables (~1, ~1), NONE)
      val aF7Cube = AssocAlg.tableInit (polyQuotTables [~2, 0, 0, 1], SOME (z 7))

      (* Non-associative 3-dim unital algebra: e0=1, e1^2=e2, e1*e2=e1, e2*e1=e2, e2^2=e1 *)
      (* Check associativity: (e1*e1)*e1 = e2*e1 = e2, whereas e1*(e1*e1) = e1*e2 = e1 *)
      val nonAssoc3 = Vector.fromList [
        ratMat [[1,0,0], [0,1,0], [0,0,1]],
        ratMat [[0,0,0], [1,0,1], [0,1,0]],
        ratMat [[0,0,0], [0,0,1], [1,1,0]]
      ]

      (* 3-dim Lie algebra sl_2(Q): [h,e]=2e, [h,f]=-2f, [e,f]=h (non-unital & non-associative) *)
      val sl2Lie = Vector.fromList [
        ratMat [[0,0,0], [0,2,0], [0,0,~2]],
        ratMat [[0,0,1], [~2,0,0], [0,0,0]],
        ratMat [[0,~1,0], [0,0,0], [2,0,0]]
      ]

      (* 8-dim Octonions over Q: basis 1, e1..e7 with Fano oriented triples
         (1,2,3), (1,4,5), (1,7,6), (2,4,6), (2,5,7), (3,4,7), (3,6,5) *)
      val octTables =
        let
          val triples = [(1,2,3), (1,4,5), (1,7,6), (2,4,6), (2,5,7), (3,4,7), (3,6,5)]
          val arr = Array2.array (8, 8, (0, 1))
          fun setProd (a, b, c, s) =
            (Array2.update (arr, a, b, (c, s));
             Array2.update (arr, b, a, (c, ~s)))
          val () =
            let fun loop i = if i >= 8 then () else
              (Array2.update (arr, 0, i, (i, 1));
               Array2.update (arr, i, 0, (i, 1));
               if i > 0 then Array2.update (arr, i, i, (0, ~1)) else ();
               loop (i + 1))
            in loop 0 end
          val () = List.app (fn (a, b, c) =>
            (setProd (a, b, c, 1); setProd (b, c, a, 1); setProd (c, a, b, 1))) triples
        in
          Vector.tabulate (8, fn i =>
            RatMat.fromRows (Vector.tabulate (8, fn k =>
              Vector.tabulate (8, fn j =>
                let val (c, s) = Array2.sub (arr, i, j) in
                  if c = k then R.fromInt s else R.zero
                end))))
        end
    in
      Expect.eq Int.toString ("dim Q", 1, fn () => AssocAlg.dim aQ);
      Expect.eq IntInf.toString ("char Q", z 0, fn () => AssocAlg.char aQ);
      Expect.that ("algType TableAlg", AssocAlg.algType aQ = AssocAlg.TableAlg);
      Expect.eq Int.toString ("dim Q(sqrt2)", 2, fn () => AssocAlg.dim aSqrt2);
      Expect.eq Int.toString ("dim M2(Q)", 4, fn () => AssocAlg.dim aM2Q);
      Expect.eq Int.toString ("dim M2(F3)", 4, fn () => AssocAlg.dim aM2F3);
      Expect.eq IntInf.toString ("char M2(F3)", z 3, fn () => AssocAlg.char aM2F3);
      Expect.eq Int.toString ("dim H", 4, fn () => AssocAlg.dim aH);
      Expect.eq Int.toString ("dim F7[x]/(x^3-2)", 3, fn () => AssocAlg.dim aF7Cube);
      Expect.eq Int.toString ("mulTable length", 4, fn () => Vector.length (AssocAlg.mulTable aH));
      (* Non-standard identity in M2(Q): 1 = e0 + e3 = [1,0,0,1] *)
      checkEltEq ("M2 non-std identity", aM2Q, eltInt [1, 0, 0, 1], oneElt aM2Q);
      (* Associativity checks *)
      Expect.that ("isAssociative M2(Q) std", AssocAlg.isAssociative (mat2StdTables (), NONE));
      Expect.that ("isAssociative M2(F3)", AssocAlg.isAssociative (mat2StdTables (), SOME (z 3)));
      Expect.that ("isAssociative H", AssocAlg.isAssociative (quatTables (~1, ~1), NONE));
      Expect.that ("isAssociative nonAssoc3 = false (Q)", not (AssocAlg.isAssociative (nonAssoc3, NONE)));
      Expect.that ("isAssociative nonAssoc3 = false (F5)", not (AssocAlg.isAssociative (nonAssoc3, SOME (z 5))));
      Expect.that ("isAssociative sl2 = false", not (AssocAlg.isAssociative (sl2Lie, NONE)));
      Expect.that ("isAssociative octonions = false (Q)", not (AssocAlg.isAssociative (octTables, NONE)));
      Expect.that ("isAssociative octonions = false (F3)", not (AssocAlg.isAssociative (octTables, SOME (z 3))))
    end

  (* ---- Test 2: Element ops, matrices, Cayley-Hamilton, invol, random, ringCtx ---- *)
  fun testElementOpsAndLaws () =
    let
      val aH = AssocAlg.tableInit (quatTables (~1, ~1), NONE)
      val aM2Q = AssocAlg.tableInit (mat2NonStdTables (), NONE)
      val aM2F5 = AssocAlg.tableInit (mat2StdTables (), SOME (z 5))
      val aF3 = AssocAlg.tableInit (polyQuotTables [1, 0, 1], SOME (z 3)) (* F_9 = F_3[x]/(x^2+1) *)
      val s3 = AssocAlg.groupAlg (gensS3, NONE)
      val s3F5 = AssocAlg.groupAlg (gensS3, SOME (z 5))

      (* PARI-checked H(-1,-1)_Q element x = 1 + 2i - j + 3k *)
      val xH = eltInt [1, 2, ~1, 3]
      val yH = eltInt [2, ~1, 4, 1]
      val cpH = AssocAlg.charPoly (aH, xH)
      (* PARI: x^4 - 4*x^3 + 34*x^2 - 60*x + 225, norm = 225, trace = 4 *)
      val expectedCpH = ratPolyInt [225, ~60, 34, ~4, 1]

      (* M2(Q) element y = [[2, 3], [-1, 5]] *)
      val yM = eltInt [2, 3, ~1, 5]
      val singularM = eltInt [1, 2, 2, 4] (* det=0, row2 = 2*row1 *)
      val rightSameRow = eltInt [3, 1, 6, 2] (* [3,1; 6,2] = [1,2; 2,4] * [1,?; 1,?] -> in left ideal! *)
      val notInLeftIdeal = eltInt [1, 0, 0, 1]

      (* M2(F5) elements in basis [I, E12, E21, E22] (both invertible mod 5) *)
      (* xM5 = [[2,1],[1,2]] = 2*I + E12 + E21 (det = 3 <> 0 mod 5) *)
      (* yM5 = [[1,2],[1,3]] = I + 2*E12 + E21 + 2*E22 (det = 1 <> 0 mod 5) *)
      val xM5 = eltInt [2, 1, 1, 0]
      val yM5 = eltInt [1, 2, 1, 2]

      (* Regular matrix representation laws *)
      fun checkMatrices (label : string, al : AssocAlg.t, a : AssocAlg.elt, b : AssocAlg.elt) : unit =
        let
          val p = AssocAlg.char al
          val la = AssocAlg.toMatrix (al, a, false)
          val lb = AssocAlg.toMatrix (al, b, false)
          val lab = AssocAlg.toMatrix (al, AssocAlg.mul (al, a, b), false)
          val ra = AssocAlg.toMatrix (al, a, true)
          val rb = AssocAlg.toMatrix (al, b, true)
          val rab = AssocAlg.toMatrix (al, AssocAlg.mul (al, a, b), true)
          val cpA = AssocAlg.charPoly (al, a)
          val evalCp = AssocAlg.polEval (al, cpA, a)
          val normA = AssocAlg.norm (al, a)
          val normB = AssocAlg.norm (al, b)
          val normAB = AssocAlg.norm (al, AssocAlg.mul (al, a, b))
          val trAB = AssocAlg.trace (al, AssocAlg.mul (al, a, b))
          val trBA = AssocAlg.trace (al, AssocAlg.mul (al, b, a))
          val d = AssocAlg.dim al
          val cpConst = RatPoly.coeff (cpA, 0)
          val signNorm = if d mod 2 = 0 then cpConst else R.~ cpConst
          val cpSubLead = R.~ (RatPoly.coeff (cpA, d - 1))
          fun normF r = if p = z 0 then r else R.fromIntInf (modPos (R.num r, p))
        in
          Expect.that (label ^ ": L_{ab} = L_a L_b", ratMatModEq (p, lab, RatMat.mul (la, lb)));
          Expect.that (label ^ ": R_{ab} = R_b R_a", ratMatModEq (p, rab, RatMat.mul (rb, ra)));
          Expect.that (label ^ ": L_a R_b = R_b L_a", ratMatModEq (p, RatMat.mul (la, rb), RatMat.mul (rb, la)));
          checkEltEq (label ^ ": L_a * b = a * b", al, AssocAlg.mul (al, a, b), applyMatToElt (al, la, b));
          checkEltEq (label ^ ": R_b * a = a * b", al, AssocAlg.mul (al, a, b), applyMatToElt (al, rb, a));
          checkEltEq (label ^ ": Cayley-Hamilton charPoly(a)=0", al, zeroElt al, evalCp);
          Expect.eq R.toString (label ^ ": norm(ab) = norm(a)*norm(b)", normF (R.* (normA, normB)), fn () => normAB);
          Expect.eq R.toString (label ^ ": norm vs charPoly constant", normF signNorm, fn () => normA);
          Expect.eq R.toString (label ^ ": trace(ab) = trace(ba)", trBA, fn () => trAB);
          Expect.eq R.toString (label ^ ": trace vs charPoly coeff", normF cpSubLead, fn () => AssocAlg.trace (al, a))
        end

      (* Involution laws *)
      fun checkInvolLaws (label : string, al : AssocAlg.t, a : AssocAlg.elt, b : AssocAlg.elt) : unit =
        let
          val ia = AssocAlg.invol (al, a)
          val ib = AssocAlg.invol (al, b)
          val iab = AssocAlg.invol (al, AssocAlg.mul (al, a, b))
          val ibia = AssocAlg.mul (al, ib, ia)
        in
          checkEltEq (label ^ ": invol(1)=1", al, oneElt al, AssocAlg.invol (al, oneElt al));
          checkEltEq (label ^ ": invol(invol(a))=a", al, a, AssocAlg.invol (al, ia));
          checkEltEq (label ^ ": invol(a+b)=invol(a)+invol(b)", al,
            AssocAlg.add (al, ia, ib), AssocAlg.invol (al, AssocAlg.add (al, a, b)));
          checkEltEq (label ^ ": invol(a*b)=invol(b)*invol(a)", al, ibia, iab)
        end

      (* Random boundedness & determinism *)
      val rng0 = Random.fromSeed 0w20261220
      val (rQ1, rng1) = AssocAlg.random (rng0, aH, z 5)
      val (rQ2, _) = AssocAlg.random (rng0, aH, z 5)
      val (rQ3, rng2) = AssocAlg.random (rng1, aH, z 5)
      val (rF5, _) = AssocAlg.random (rng2, aM2F5, z 100)
      val () =
        (checkEltEq ("random deterministic", aH, rQ1, rQ2);
         Expect.that ("random advances state", not (eltEq (aH, rQ1, rQ3)));
         Expect.that ("random Q within [-5, 5]",
           List.all (fn c => R.den c = z 1 andalso IntInf.<= (IntInf.abs (R.num c), z 5))
             (vecToList (AssocAlg.toCoords rQ1)));
         Expect.that ("random F5 in [0, 4]",
           List.all (fn c => R.den c = z 1 andalso IntInf.>= (R.num c, z 0) andalso IntInf.< (R.num c, z 5))
             (vecToList (AssocAlg.toCoords rF5))))

      (* RingCtx tests *)
      val ctxH = AssocAlg.ringCtx aH
      val ctxS3 = AssocAlg.ringCtx s3F5
    in
      (* Basic arithmetic & coord roundtrip *)
      Expect.eq Int.toString ("toCoords len", 4, fn () => Vector.length (AssocAlg.toCoords xH));
      checkEltEq ("add/sub roundtrip", aH, xH, AssocAlg.sub (aH, AssocAlg.add (aH, xH, yH), yH));
      checkEltEq ("add(x, neg x)=0", aH, zeroElt aH, AssocAlg.add (aH, xH, AssocAlg.neg (aH, xH)));
      checkEltEq ("sqr = mul(x,x)", aH, AssocAlg.mul (aH, xH, xH), AssocAlg.sqr (aH, xH));
      checkEltEq ("pow 0 = 1", aH, oneElt aH, AssocAlg.pow (aH, xH, z 0));
      checkEltEq ("pow 3", aH, AssocAlg.mul (aH, AssocAlg.sqr (aH, xH), xH), AssocAlg.pow (aH, xH, z 3));
      (case AssocAlg.isInv (aH, xH) of
        NONE => Expect.fail "xH should be invertible in H"
      | SOME xi =>
          (checkEltEq ("x * inv(x) = 1", aH, oneElt aH, AssocAlg.mul (aH, xH, xi));
           checkEltEq ("inv(x) * x = 1", aH, oneElt aH, AssocAlg.mul (aH, xi, xH));
           checkEltEq ("pow -2 = inv(x)^2", aH, AssocAlg.sqr (aH, xi), AssocAlg.pow (aH, xH, z ~2))));

      (* PARI-checked H charPoly, norm, trace *)
      Expect.that ("PARI H charPoly", cpH = expectedCpH);
      Expect.eq R.toString ("PARI H norm", R.fromInt 225, fn () => AssocAlg.norm (aH, xH));
      Expect.eq R.toString ("PARI H trace", R.fromInt 4, fn () => AssocAlg.trace (aH, xH));

      (* M2(Q) PARI-checked trace/norm/divL/divR *)
      Expect.eq R.toString ("M2(Q) norm([[2,3],[-1,5]]) = 13^2 = 169", R.fromInt 169, fn () => AssocAlg.norm (aM2Q, yM));
      Expect.eq R.toString ("M2(Q) trace([[2,3],[-1,5]]) = 2*7 = 14", R.fromInt 14, fn () => AssocAlg.trace (aM2Q, yM));
      Expect.that ("M2 singular isInv = NONE", not (isSome (AssocAlg.isInv (aM2Q, singularM))));
      (case AssocAlg.isDivL (aM2Q, singularM, rightSameRow) of
        NONE => Expect.fail "singularM * Z = rightSameRow should have a solution"
      | SOME zSol => checkEltEq ("isDivL check x*z=y", aM2Q, rightSameRow, AssocAlg.mul (aM2Q, singularM, zSol)));
      Expect.that ("isDivL unsolvable", not (isSome (AssocAlg.isDivL (aM2Q, singularM, notInLeftIdeal))));
      (case AssocAlg.divR (aM2Q, yM, xH) of (* Note: xH coords [1,2,-1,3] in M2(Q) have det = 3+2 = 5 <> 0! *)
        NONE => Expect.fail "divR by invertible matrix should succeed"
      | SOME zR => checkEltEq ("divR check z*y=x", aM2Q, yM, AssocAlg.mul (aM2Q, zR, xH)));
      Expect.that ("divR unsolvable", not (isSome (AssocAlg.divR (aM2Q, notInLeftIdeal, singularM))));

      (* F5 divL/divR *)
      (case AssocAlg.isDivL (aM2F5, xM5, yM5) of
        NONE => Expect.fail "M2(F5) inv divL"
      | SOME z5 => checkEltEq ("M2(F5) x*z=y", aM2F5, yM5, AssocAlg.mul (aM2F5, xM5, z5)));
      (case AssocAlg.divR (aM2F5, xM5, yM5) of
        NONE => Expect.fail "M2(F5) inv divR"
      | SOME z5 => checkEltEq ("M2(F5) z*y=x", aM2F5, xM5, AssocAlg.mul (aM2F5, z5, yM5)));

      (* Regular representations and Cayley-Hamilton *)
      checkMatrices ("H", aH, xH, yH);
      checkMatrices ("M2(Q)", aM2Q, yM, eltInt [1, ~2, 3, 4]);
      checkMatrices ("M2(F5)", aM2F5, xM5, yM5);
      checkMatrices ("F9", aF3, eltInt [1, 2], eltInt [2, 1]);

      (* Involution and Frobenius laws *)
      checkInvolLaws ("invol H", aH, xH, yH);
      checkInvolLaws ("invol M2(Q)", aM2Q, yM, eltInt [1, ~2, 3, 4]);
      checkInvolLaws ("invol M2(F5)", aM2F5, xM5, yM5);
      checkInvolLaws ("invol Q[S3]", s3, eltInt [1, 2, ~1, 0, 3, 1], eltInt [0, 1, 2, ~1, 1, ~2]);
      checkInvolLaws ("invol F5[S3]", s3F5, eltInt [1, 2, 3, 4, 0, 1], eltInt [2, 0, 1, 3, 4, 2]);
      checkInvolLaws ("invol F9", aF3, eltInt [1, 2], eltInt [2, 1]);
      (* Symplectic identity on H: x * invol(x) = N_red(x) * 1 *)
      checkEltEq ("H norm identity x*bar(x)=15", aH, eltInt [15, 0, 0, 0],
        AssocAlg.mul (aH, xH, AssocAlg.invol (aH, xH)));
      (* Frobenius endomorphism in F_9 = F_3[x]/(x^2+1): (a+b)^3 = a^3 + b^3, (ab)^3 = a^3 b^3, a^9 = a *)
      let
        val fA = eltInt [1, 2]
        val fB = eltInt [2, 1]
        val fSum = AssocAlg.add (aF3, fA, fB)
        val fProd = AssocAlg.mul (aF3, fA, fB)
      in
        checkEltEq ("F9 Frob additive", aF3,
          AssocAlg.add (aF3, AssocAlg.pow (aF3, fA, z 3), AssocAlg.pow (aF3, fB, z 3)),
          AssocAlg.pow (aF3, fSum, z 3));
        checkEltEq ("F9 Frob mult", aF3,
          AssocAlg.mul (aF3, AssocAlg.pow (aF3, fA, z 3), AssocAlg.pow (aF3, fB, z 3)),
          AssocAlg.pow (aF3, fProd, z 3));
        checkEltEq ("F9 Frob^2 = id", aF3, fA, AssocAlg.pow (aF3, fA, z 9))
      end;

      (* RingCtx laws *)
      Expect.that ("ringCtx H non-commutative", not (#isCommutative ctxH));
      Expect.eq IntInf.toString ("ringCtx H char=0", z 0, fn () => #characteristic ctxH);
      Expect.eq IntInf.toString ("ringCtx F5[S3] char=5", z 5, fn () => #characteristic ctxS3);
      checkEltEq ("RingCtx.pow H x^-1", aH, AssocAlg.pow (aH, xH, z ~1), RingCtx.pow ctxH (xH, z ~1));
      checkEltEq ("RingCtx.sum H", aH, AssocAlg.add (aH, xH, yH), RingCtx.sum ctxH [xH, yH]);
      checkEltEq ("RingCtx.prod H", aH, AssocAlg.mul (aH, xH, yH), RingCtx.prod ctxH [xH, yH]);
      checkEltEq ("ringCtx fromInt", s3F5, AssocAlg.polEval (s3F5, ratPolyInt [7], zeroElt s3F5), #fromInt ctxS3 (z 7))
    end

  (* ---- Test 3: Group algebras & Maschke's theorem ---- *)
  fun testGroupAlgebrasAndMaschke () =
    let
      val qS3 = AssocAlg.groupAlg (gensS3, NONE)
      val zQS3 = AssocAlg.groupCenter (gensS3, NONE)
      val f2S3 = AssocAlg.groupAlg (gensS3, SOME (z 2))
      val zF2S3 = AssocAlg.groupCenter (gensS3, SOME (z 2))
      val f3S3 = AssocAlg.groupAlg (gensS3, SOME (z 3))
      val zF3S3 = AssocAlg.groupCenter (gensS3, SOME (z 3))
      val qD4 = AssocAlg.groupAlg (gensD4, NONE)
      val zQD4 = AssocAlg.groupCenter (gensD4, NONE)
      val f2D4 = AssocAlg.groupAlg (gensD4, SOME (z 2))
      val zF2D4 = AssocAlg.groupCenter (gensD4, SOME (z 2))
      val f5S4 = AssocAlg.groupAlg (gensS4, SOME (z 5))
      val zF5S4 = AssocAlg.groupCenter (gensS4, SOME (z 5))

      fun sortedDims (facs : (AssocAlg.t * RatMat.t) list) : int list =
        let
          val ds = List.map (fn (f, _) => AssocAlg.dim f) facs
          fun insert (x, []) = [x]
            | insert (x, y :: ys) = if x <= y then x :: y :: ys else y :: insert (x, ys)
        in
          List.foldl insert [] ds
        end

      val (radQS3, decQS3) = AssocAlg.simpleDec qS3
      val (radF2S3, decF2S3) = AssocAlg.simpleDec f2S3
      val (radF3S3, decF3S3) = AssocAlg.simpleDec f3S3
      val (radQD4, decQD4) = AssocAlg.simpleDec qD4
      val (radF2D4, decF2D4) = AssocAlg.simpleDec f2D4
      val (radF5S4, decF5S4) = AssocAlg.simpleDec f5S4
    in
      (* Dimensions & conjugacy class counts *)
      Expect.eq Int.toString ("dim Q[S3]", 6, fn () => AssocAlg.dim qS3);
      Expect.eq Int.toString ("dim Z(Q[S3])", 3, fn () => AssocAlg.dim zQS3);
      Expect.eq Int.toString ("dim Z(F2[S3])", 3, fn () => AssocAlg.dim zF2S3);
      Expect.eq Int.toString ("dim Z(F3[S3])", 3, fn () => AssocAlg.dim zF3S3);
      Expect.eq Int.toString ("dim Q[D4]", 8, fn () => AssocAlg.dim qD4);
      Expect.eq Int.toString ("dim Z(Q[D4])", 5, fn () => AssocAlg.dim zQD4);
      Expect.eq Int.toString ("dim Z(F2[D4])", 5, fn () => AssocAlg.dim zF2D4);
      Expect.eq Int.toString ("dim F5[S4]", 24, fn () => AssocAlg.dim f5S4);
      Expect.eq Int.toString ("dim Z(F5[S4])", 5, fn () => AssocAlg.dim zF5S4);

      (* Maschke's theorem *)
      Expect.that ("Q[S3] semisimple", AssocAlg.isSemisimple qS3);
      Expect.that ("F2[S3] not semisimple (2|6)", not (AssocAlg.isSemisimple f2S3));
      Expect.that ("F3[S3] not semisimple (3|6)", not (AssocAlg.isSemisimple f3S3));
      Expect.that ("Q[D4] semisimple", AssocAlg.isSemisimple qD4);
      Expect.that ("F2[D4] not semisimple (2|8)", not (AssocAlg.isSemisimple f2D4));
      Expect.that ("F5[S4] semisimple (5 nmid 24)", AssocAlg.isSemisimple f5S4);

      (* Non-commutativity *)
      Expect.that ("Q[S3] non-comm", not (AssocAlg.isCommutative qS3));
      Expect.that ("Z(Q[S3]) comm", AssocAlg.isCommutative zQS3);
      Expect.that ("Z(F5[S4]) comm", AssocAlg.isCommutative zF5S4);

      (* PARI-checked radical & simple decomposition dimensions *)
      Expect.eq Int.toString ("rad Q[S3]", 0, fn () => RatMat.rows radQS3);
      Expect.that ("Q[S3] factor dims = [1,1,4]", sortedDims decQS3 = [1, 1, 4]);
      Expect.eq Int.toString ("rad F2[S3]", 1, fn () => RatMat.rows radF2S3);
      Expect.that ("F2[S3] factor dims = [1,4]", sortedDims decF2S3 = [1, 4]);
      Expect.eq Int.toString ("rad F3[S3]", 4, fn () => RatMat.rows radF3S3);
      Expect.that ("F3[S3] factor dims = [1,1]", sortedDims decF3S3 = [1, 1]);
      Expect.eq Int.toString ("rad Q[D4]", 0, fn () => RatMat.rows radQD4);
      Expect.that ("Q[D4] factor dims = [1,1,1,1,4]", sortedDims decQD4 = [1, 1, 1, 1, 4]);
      Expect.eq Int.toString ("rad F2[D4]", 7, fn () => RatMat.rows radF2D4);
      Expect.that ("F2[D4] factor dims = [1]", sortedDims decF2D4 = [1]);
      Expect.eq Int.toString ("rad F5[S4]", 0, fn () => RatMat.rows radF5S4);
      Expect.that ("F5[S4] factor dims = [1,1,4,9,9]", sortedDims decF5S4 = [1, 1, 4, 9, 9]);

      (* groupCenter isomorphic to #1 (center (groupAlg)) *)
      verifyIsom ("groupCenter ~= center(Q[S3])", zQS3, #1 (AssocAlg.center qS3),
        AssocAlg.isIsom (zQS3, #1 (AssocAlg.center qS3)));
      verifyIsom ("groupCenter ~= center(Q[D4])", zQD4, #1 (AssocAlg.center qD4),
        AssocAlg.isIsom (zQD4, #1 (AssocAlg.center qD4)))
    end

  (* ---- Test 4: Structural decomposition, radical, center, subAlg, quotient, tensor, primeSubAlg, isIsom ---- *)
  fun testStructuralAndIsom () =
    let
      val aQ = AssocAlg.tableInit (polyQuotTables [~1, 1], NONE)
      val aSqrt2 = AssocAlg.tableInit (polyQuotTables [~2, 0, 1], NONE)
      val aSqrt8 = AssocAlg.tableInit (polyQuotTables [~8, 0, 1], NONE)
      val aSqrt3 = AssocAlg.tableInit (polyQuotTables [~3, 0, 1], NONE)
      val aSplit2 = AssocAlg.tableInit (polyQuotTables [~1, 0, 1], NONE) (* Q[x]/(x^2-1) ~= Q x Q *)
      val aX2 = AssocAlg.tableInit (polyQuotTables [0, 0, 1], NONE) (* Q[x]/(x^2) *)
      val aX3 = AssocAlg.tableInit (polyQuotTables [0, 0, 0, 1], NONE) (* Q[x]/(x^3) *)
      val aYMinus1Cube = AssocAlg.tableInit (polyQuotTables [~1, 3, ~3, 1], NONE) (* Q[y]/((y-1)^3) *)
      val aF3X3 = AssocAlg.tableInit (polyQuotTables [0, 0, 0, 1], SOME (z 3)) (* F_3[x]/(x^3) *)
      val aDual2 = AssocAlg.tableInit (Vector.fromList [
        ratMat [[1,0,0], [0,1,0], [0,0,1]],
        ratMat [[0,0,0], [1,0,0], [0,0,0]],
        ratMat [[0,0,0], [0,0,0], [1,0,0]]
      ], NONE) (* Q[x,y]/(x^2, xy, y^2) *)

      val aH11 = AssocAlg.tableInit (quatTables (1, 1), NONE)
      val aHm1m1 = AssocAlg.tableInit (quatTables (~1, ~1), NONE)
      val aHm2m2 = AssocAlg.tableInit (quatTables (~2, ~2), NONE)
      val aHm1m3 = AssocAlg.tableInit (quatTables (~1, ~3), NONE)
      val aM2Q = AssocAlg.tableInit (mat2StdTables (), NONE)
      val aM2F2 = AssocAlg.tableInit (mat2StdTables (), SOME (z 2))
      val aM2F5 = AssocAlg.tableInit (mat2StdTables (), SOME (z 5))

      val aT2Q = AssocAlg.tableInit (upperTri2Tables (), NONE)
      val aT3Q = AssocAlg.tableInit (upperTri3Tables (), NONE)
      val aT3F5 = AssocAlg.tableInit (upperTri3Tables (), SOME (z 5))

      val qS3 = AssocAlg.groupAlg (gensS3, NONE)
      val f2S3 = AssocAlg.groupAlg (gensS3, SOME (z 2))
      val f3S3 = AssocAlg.groupAlg (gensS3, SOME (z 3))
      val qD4 = AssocAlg.groupAlg (gensD4, NONE)
      val f2D4 = AssocAlg.groupAlg (gensD4, SOME (z 2))
      val qQ8 = AssocAlg.groupAlg (gensQ8, NONE)

      (* Predicates: isSimple, isSemisimple, isDivision *)
      val () =
        (Expect.that ("Q simple/semisimple/div",
           AssocAlg.isSimple aQ andalso AssocAlg.isSemisimple aQ andalso AssocAlg.isDivision aQ);
         Expect.that ("Q(sqrt2) simple/semisimple/div",
           AssocAlg.isSimple aSqrt2 andalso AssocAlg.isSemisimple aSqrt2 andalso AssocAlg.isDivision aSqrt2);
         Expect.that ("Q[x]/(x^2-1) semisimple, not simple, not div",
           not (AssocAlg.isSimple aSplit2) andalso AssocAlg.isSemisimple aSplit2 andalso not (AssocAlg.isDivision aSplit2));
         Expect.that ("Q[x]/(x^2) not semisimple",
           not (AssocAlg.isSimple aX2) andalso not (AssocAlg.isSemisimple aX2) andalso not (AssocAlg.isDivision aX2));
         Expect.that ("H(-1,-1) simple/semisimple/div",
           AssocAlg.isSimple aHm1m1 andalso AssocAlg.isSemisimple aHm1m1 andalso AssocAlg.isDivision aHm1m1);
         Expect.that ("H(1,1) simple/semisimple, NOT div",
           AssocAlg.isSimple aH11 andalso AssocAlg.isSemisimple aH11 andalso not (AssocAlg.isDivision aH11));
         Expect.that ("M2(Q) simple/semisimple, NOT div",
           AssocAlg.isSimple aM2Q andalso AssocAlg.isSemisimple aM2Q andalso not (AssocAlg.isDivision aM2Q));
         Expect.that ("M2(F5) simple/semisimple, NOT div",
           AssocAlg.isSimple aM2F5 andalso AssocAlg.isSemisimple aM2F5 andalso not (AssocAlg.isDivision aM2F5)))

      (* Radical verification helper *)
      fun verifyRadical (label : string, al : AssocAlg.t, expectedDim : int) : unit =
        let
          val rad = AssocAlg.radical al
          val rDim = RatMat.rows rad
          val p = AssocAlg.char al
          val d = AssocAlg.dim al
          val radElts = matRowsAsElts rad
          val basis = allBasisElts al
        in
          Expect.eq Int.toString (label ^ ": rad dim", expectedDim, fn () => rDim);
          Expect.eq Int.toString (label ^ ": rad cols = dim", d, fn () => RatMat.cols rad);
          Expect.eq Int.toString (label ^ ": rad rank", expectedDim, fn () => matRankOverChar (p, rad));
          List.app (fn r =>
            (if not (eltIsZero (al, AssocAlg.pow (al, r, IntInf.fromInt (d + 1)))) then
               Expect.fail (label ^ ": radical elt not nilpotent")
             else ();
             List.app (fn e =>
               (if not (inRowSpan (p, rad, AssocAlg.mul (al, e, r))) orelse
                   not (inRowSpan (p, rad, AssocAlg.mul (al, r, e))) then
                  Expect.fail (label ^ ": radical not two-sided ideal")
                else ())) basis)) radElts;
          if rDim > 0 andalso rDim < d then
            let val (qAlg, proj) = AssocAlg.quotient (al, rad) in
              Expect.that (label ^ ": A/rad is semisimple", AssocAlg.isSemisimple qAlg);
              verifyAlgHom (label ^ ": proj A->A/rad", al, qAlg, proj)
            end
          else ()
        end

      (* Center verification helper *)
      fun verifyCenter (label : string, al : AssocAlg.t, expectedDim : int) : unit =
        let
          val (zAlg, inc) = AssocAlg.center al
          val p = AssocAlg.char al
          val basis = allBasisElts al
          val zBasis = allBasisElts zAlg
        in
          Expect.eq Int.toString (label ^ ": center dim", expectedDim, fn () => AssocAlg.dim zAlg);
          Expect.that (label ^ ": center commutative", AssocAlg.isCommutative zAlg);
          Expect.eq Int.toString (label ^ ": center inc rank", expectedDim, fn () => matRankOverChar (p, inc));
          verifyAlgHom (label ^ ": center inc", zAlg, al, inc);
          List.app (fn zb =>
            let val zInAl = applyMatToElt (al, inc, zb) in
              List.app (fn e =>
                if not (eltEq (al, AssocAlg.mul (al, zInAl, e), AssocAlg.mul (al, e, zInAl))) then
                  Expect.fail (label ^ ": center element does not commute")
                else ()) basis
            end) zBasis
        end

      (* SimpleDec verification helper *)
      fun verifySimpleDec (label : string, al : AssocAlg.t, expectedRadDim : int, expectedFactorDims : int list) : unit =
        let
          val (rad, facs) = AssocAlg.simpleDec al
          val radElts = matRowsAsElts rad
          val sumFac = List.foldl (fn ((f, _), acc) => acc + AssocAlg.dim f) 0 facs
        in
          Expect.eq Int.toString (label ^ ": rad dim", expectedRadDim, fn () => RatMat.rows rad);
          Expect.eq Int.toString (label ^ ": Wedderburn-Malcev dim sum",
            AssocAlg.dim al, fn () => RatMat.rows rad + sumFac);
          Expect.eq Int.toString (label ^ ": num simple factors",
            List.length expectedFactorDims, fn () => List.length facs);
          List.app (fn (f, proj) =>
            (Expect.that (label ^ ": factor simple", AssocAlg.isSimple f);
             verifyAlgHom (label ^ ": factor proj", al, f, proj);
             List.app (fn r =>
               if not (eltIsZero (f, applyMatToElt (f, proj, r))) then
                 Expect.fail (label ^ ": simpleDec proj does not kill radical")
               else ()) radElts)) facs
        end
    in
      verifyRadical ("T2(Q)", aT2Q, 1);
      verifyRadical ("T3(Q)", aT3Q, 3);
      verifyRadical ("T3(F5)", aT3F5, 3);
      verifyRadical ("Q[x]/(x^3)", aX3, 2);
      verifyRadical ("F3[x]/(x^3)", aF3X3, 2);
      verifyRadical ("F2[D4]", f2D4, 7);
      verifyRadical ("F3[S3]", f3S3, 4);

      verifyCenter ("M2(Q)", aM2Q, 1);
      verifyCenter ("T3(Q)", aT3Q, 1);
      verifyCenter ("Q[S3]", qS3, 3);
      verifyCenter ("F2[S3]", f2S3, 3);
      verifyCenter ("F3[S3]", f3S3, 3);
      verifyCenter ("Q x Q[x]/(x^2)", AssocAlg.tableInit (directProdTables (polyQuotTables [~1, 1], polyQuotTables [0, 0, 1]), NONE), 3);

      verifySimpleDec ("T2(Q)", aT2Q, 1, [1, 1]);
      verifySimpleDec ("T3(Q)", aT3Q, 3, [1, 1, 1]);
      verifySimpleDec ("Q[S3]", qS3, 0, [1, 1, 4]);
      verifySimpleDec ("F2[S3]", f2S3, 1, [1, 4]);

      (* centralProj on Q[x]/(x^2-1): idempotents (1+x)/2, (1-x)/2, and 0 (ignored) *)
      let
        val e1 = eltQ [q (1, 2), q (1, 2)]
        val e2 = eltQ [q (1, 2), q (~1, 2)]
        val projs = AssocAlg.centralProj (aSplit2, [e1, zeroElt aSplit2, e2])
      in
        Expect.eq Int.toString ("centralProj count (zero skipped)", 2, fn () => List.length projs);
        List.app (fn (fac, pMat) =>
          (Expect.eq Int.toString ("centralProj factor dim", 1, fn () => AssocAlg.dim fac);
           verifyAlgHom ("centralProj", aSplit2, fac, pMat))) projs
      end;

      (* subAlg: subalgebra generated by row vectors (diag(1,2) in M2(Q), 1+i in H) *)
      let
        val genM = ratMat [[1, 0, 0, 2]] (* in [I, E12, E21, E22]: I + 2*E22 = diag(1, 3) *)
        val (subM, incM) = AssocAlg.subAlg (aM2Q, genM)
        val (subH, incH) = AssocAlg.subAlg (aHm1m1, ratMat [[1, 1, 0, 0]])
      in
        Expect.eq Int.toString ("subAlg diag in M2(Q) dim", 2, fn () => AssocAlg.dim subM);
        Expect.that ("subAlg diag commutative", AssocAlg.isCommutative subM);
        verifyAlgHom ("subAlg M2", subM, aM2Q, incM);
        Expect.eq Int.toString ("subAlg Q(i) in H dim", 2, fn () => AssocAlg.dim subH);
        verifyIsom ("subAlg Q(i) ~= Q[x]/(x^2+1)", subH,
          AssocAlg.tableInit (polyQuotTables [1, 0, 1], NONE),
          AssocAlg.isIsom (subH, AssocAlg.tableInit (polyQuotTables [1, 0, 1], NONE)));
        verifyAlgHom ("subAlg H", subH, aHm1m1, incH)
      end;

      (* quotient: Q[x]/(x^3 - x) mod (x^2 + x) ~= Q[x]/(x^2 + x), and mod (x - 1) ~= Q *)
      let
        val qx3mx = AssocAlg.tableInit (polyQuotTables [0, ~1, 0, 1], NONE)
        val idealGen2 = ratMat [[0, 1, 1]] (* x^2 + x as row vector *)
        val (qAlg2, proj2) = AssocAlg.quotient (qx3mx, idealGen2)
        val expectedQ2 = AssocAlg.tableInit (polyQuotTables [0, 1, 1], NONE)
        val idealGen1 = ratMat [[~1, 1, 0]] (* x - 1 as row vector *)
        val (qAlg1, proj1) = AssocAlg.quotient (qx3mx, idealGen1)
      in
        Expect.eq Int.toString ("quotient dim 2", 2, fn () => AssocAlg.dim qAlg2);
        verifyAlgHom ("quotient hom 2", qx3mx, qAlg2, proj2);
        checkEltEq ("quotient kills x^2+x", qAlg2, zeroElt qAlg2, applyMatToElt (qAlg2, proj2, eltInt [0, 1, 1]));
        verifyIsom ("quotient ~= Q[x]/(x^2+x)", qAlg2, expectedQ2, AssocAlg.isIsom (qAlg2, expectedQ2));
        Expect.eq Int.toString ("quotient dim 1", 1, fn () => AssocAlg.dim qAlg1);
        verifyAlgHom ("quotient hom 1", qx3mx, qAlg1, proj1);
        checkEltEq ("quotient kills x-1", qAlg1, zeroElt qAlg1, applyMatToElt (qAlg1, proj1, eltInt [~1, 1, 0]))
      end;

      (* tensor products *)
      let
        val t23 = AssocAlg.tensor (aSqrt2, aSqrt3)
        val t22 = AssocAlg.tensor (aSqrt2, aSqrt2)
        val tHH = AssocAlg.tensor (aHm1m1, aHm1m1)
        val aF3I = AssocAlg.tableInit (polyQuotTables [1, 0, 1], SOME (z 3))
        val tM2F3I = AssocAlg.tensor (AssocAlg.tableInit (mat2StdTables (), SOME (z 3)), aF3I)
      in
        Expect.eq Int.toString ("tensor Q(sqrt2)(x)Q(sqrt3) dim", 4, fn () => AssocAlg.dim t23);
        Expect.that ("tensor Q(sqrt2)(x)Q(sqrt3) is field (simple+div)",
          AssocAlg.isSimple t23 andalso AssocAlg.isDivision t23);
        Expect.that ("tensor Q(sqrt2)(x)Q(sqrt2) semisimple not simple",
          AssocAlg.isSemisimple t22 andalso not (AssocAlg.isSimple t22));
        Expect.eq Int.toString ("tensor H(x)H dim", 16, fn () => AssocAlg.dim tHH);
        Expect.that ("tensor H(x)H simple & split (not div)",
          AssocAlg.isSimple tHH andalso not (AssocAlg.isDivision tHH));
        Expect.eq Int.toString ("tensor M2(F3)(x)F9 dim", 8, fn () => AssocAlg.dim tM2F3I);
        Expect.that ("tensor M2(F3)(x)F9 simple", AssocAlg.isSimple tM2F3I)
      end;

      (* primeSubAlg over F_p and Q *)
      let
        val aF27 = AssocAlg.tableInit (polyQuotTables [1, 2, 0, 1], SOME (z 3)) (* x^3 + 2x + 1 irr over F3 *)
        val (pF27, incF27) = AssocAlg.primeSubAlg aF27
        val aF5Prod = AssocAlg.tableInit (polyQuotTables [0, ~1, 0, 1], SOME (z 5)) (* F5[x]/(x^3-x) = F5^3 *)
        val (pF5Prod, incF5Prod) = AssocAlg.primeSubAlg aF5Prod
        val aQProd = AssocAlg.tableInit (directProdTables (polyQuotTables [~2, 0, 1], polyQuotTables [~3, 0, 1]), NONE)
        val (pQProd, incQProd) = AssocAlg.primeSubAlg aQProd
        val (pX3, incX3) = AssocAlg.primeSubAlg aX3
      in
        Expect.eq Int.toString ("primeSubAlg(F27) dim = 1", 1, fn () => AssocAlg.dim pF27);
        verifyAlgHom ("primeSubAlg(F27) inc", pF27, aF27, incF27);
        Expect.eq Int.toString ("primeSubAlg(F5^3) dim = 3", 3, fn () => AssocAlg.dim pF5Prod);
        verifyAlgHom ("primeSubAlg(F5^3) inc", pF5Prod, aF5Prod, incF5Prod);
        List.app (fn b =>
          let val x = applyMatToElt (aF5Prod, incF5Prod, b) in
            checkEltEq ("primeSubAlg F5 fixed by x^5=x", aF5Prod, x, AssocAlg.pow (aF5Prod, x, z 5))
          end) (allBasisElts pF5Prod);
        Expect.eq Int.toString ("primeSubAlg(Q(sqrt2)xQ(sqrt3)) dim = 2", 2, fn () => AssocAlg.dim pQProd);
        verifyAlgHom ("primeSubAlg(Qprod) inc", pQProd, aQProd, incQProd);
        Expect.eq Int.toString ("primeSubAlg(Q[x]/(x^3)) dim = 1", 1, fn () => AssocAlg.dim pX3);
        verifyAlgHom ("primeSubAlg(Q[x]/(x^3)) inc", pX3, aX3, incX3)
      end;

      (* isIsom positive pairs *)
      verifyIsom ("H(1,1) ~= M2(Q)", aH11, aM2Q, AssocAlg.isIsom (aH11, aM2Q));
      let val aM2NonStd = AssocAlg.tableInit (mat2NonStdTables (), NONE) in
        verifyIsom ("M2(Q) std ~= M2(Q) non-std", aM2Q, aM2NonStd, AssocAlg.isIsom (aM2Q, aM2NonStd))
      end;
      verifyIsom ("H(-1,-1) ~= H(-2,-2)", aHm1m1, aHm2m2, AssocAlg.isIsom (aHm1m1, aHm2m2));
      verifyIsom ("Q(sqrt2) ~= Q(sqrt8)", aSqrt2, aSqrt8, AssocAlg.isIsom (aSqrt2, aSqrt8));
      verifyIsom ("Q[x]/(x^3) ~= Q[y]/((y-1)^3)", aX3, aYMinus1Cube, AssocAlg.isIsom (aX3, aYMinus1Cube));
      let
        val (_, facsF2S3) = AssocAlg.simpleDec f2S3
        val block4 = #1 (List.nth (facsF2S3, 1))
        val f25a = AssocAlg.tableInit (polyQuotTables [~2, 0, 1], SOME (z 5))
        val f25b = AssocAlg.tableInit (polyQuotTables [~3, 0, 1], SOME (z 5))
      in
        verifyIsom ("M2(F2) ~= 4-dim block of F2[S3]", aM2F2, block4, AssocAlg.isIsom (aM2F2, block4));
        verifyIsom ("F5[x]/(x^2-2) ~= F5[x]/(x^2-3)", f25a, f25b, AssocAlg.isIsom (f25a, f25b))
      end;

      (* isIsom negative pairs *)
      Expect.that ("H(-1,-1) !~= M2(Q)", not (isSome (AssocAlg.isIsom (aHm1m1, aM2Q))));
      Expect.that ("H(-1,-1) !~= H(-1,-3)", not (isSome (AssocAlg.isIsom (aHm1m1, aHm1m3))));
      Expect.that ("Q(sqrt2) !~= Q(sqrt3)", not (isSome (AssocAlg.isIsom (aSqrt2, aSqrt3))));
      Expect.that ("Q[x]/(x^2) !~= Q[x]/(x^2-1)", not (isSome (AssocAlg.isIsom (aX2, aSplit2))));
      Expect.that ("Q[x]/(x^3) !~= Q[x,y]/(x^2,xy,y^2)", not (isSome (AssocAlg.isIsom (aX3, aDual2))));
      Expect.that ("Q[D4] !~= Q[Q8]", not (isSome (AssocAlg.isIsom (qD4, qQ8))));
      Expect.that ("M2(F2) !~= M2(F5)", not (isSome (AssocAlg.isIsom (aM2F2, aM2F5))));
      Expect.that ("Q !~= Q(sqrt2)", not (isSome (AssocAlg.isIsom (aQ, aSqrt2))))
    end

  (* ---- Test 5: Edge cases & domain errors ---- *)
  fun testErrorsAndEdgeCases () =
    let
      val aM2Q = AssocAlg.tableInit (mat2StdTables (), NONE)
      val aM2F5 = AssocAlg.tableInit (mat2StdTables (), SOME (z 5))
      val aT2Q = AssocAlg.tableInit (upperTri2Tables (), NONE)
      val rng = Random.fromSeed 0w42
    in
      (* tableInit errors *)
      expectMathError ("tableInit empty", MathError.Domain,
        fn () => AssocAlg.tableInit (Vector.fromList [], NONE));
      expectMathError ("tableInit non-square", MathError.DimensionMismatch,
        fn () => AssocAlg.tableInit (Vector.fromList [ratMat [[1,0],[0,1],[0,0]]], NONE));
      expectMathError ("tableInit count <> dim", MathError.DimensionMismatch,
        fn () => AssocAlg.tableInit (Vector.fromList [ratMat [[1,0],[0,1]]], NONE));
      expectMathError ("tableInit non-unital zero", MathError.Domain,
        fn () => AssocAlg.tableInit (Vector.fromList [ratMat [[0]]], NONE));
      expectMathError ("tableInit prime < 2", MathError.Domain,
        fn () => AssocAlg.tableInit (Vector.fromList [ratMat [[1]]], SOME (z 1)));
      expectMathError ("tableInit prime <= 0", MathError.Domain,
        fn () => AssocAlg.tableInit (Vector.fromList [ratMat [[1]]], SOME (z ~3)));
      expectMathError ("tableInit composite modulus", MathError.NotPrime,
        fn () => AssocAlg.tableInit (Vector.fromList [ratMat [[1]]], SOME (z 9)));
      expectMathError ("tableInit denom div by p", MathError.DivByZero,
        fn () => AssocAlg.tableInit (Vector.fromList [ratMatQ [[q (1, 5)]]], SOME (z 5)));

      (* groupAlg / groupCenter errors *)
      expectMathError ("groupAlg empty", MathError.Domain,
        fn () => AssocAlg.groupAlg ([], NONE));
      expectMathError ("groupAlg degree mismatch", MathError.DimensionMismatch,
        fn () => AssocAlg.groupAlg ([perm [1,2], perm [1,2,3]], NONE));
      expectMathError ("groupCenter composite", MathError.NotPrime,
        fn () => AssocAlg.groupCenter (gensS3, SOME (z 6)));

      (* Element arithmetic errors *)
      expectMathError ("add dim mismatch", MathError.DimensionMismatch,
        fn () => AssocAlg.add (aM2Q, eltInt [1, 0], eltInt [1, 0, 0, 0]));
      expectMathError ("F5 denom div by 5", MathError.DivByZero,
        fn () => AssocAlg.add (aM2F5, eltQ [q (1, 5), R.zero, R.zero, R.zero], zeroElt aM2F5));
      expectMathError ("pow zero ^ -1", MathError.DivByZero,
        fn () => AssocAlg.pow (aM2Q, zeroElt aM2Q, z ~1));
      expectMathError ("pow zero-divisor ^ -2", MathError.DivByZero,
        fn () => AssocAlg.pow (aM2Q, eltInt [0, 1, 0, 0], z ~2));

      (* Non-invertible options *)
      Expect.that ("isInv zero = NONE", not (isSome (AssocAlg.isInv (aM2Q, zeroElt aM2Q))));
      Expect.that ("isDivL(0, 1) = NONE", not (isSome (AssocAlg.isDivL (aM2Q, zeroElt aM2Q, oneElt aM2Q))));
      Expect.that ("divR(1, 0) = NONE", not (isSome (AssocAlg.divR (aM2Q, oneElt aM2Q, zeroElt aM2Q))));

      (* Structural errors *)
      expectMathError ("quotient by ideal containing 1", MathError.Domain,
        fn () => AssocAlg.quotient (aM2Q, ratMat [[1, 0, 0, 0]]));
      expectMathError ("quotient by non-ideal generating 1 in M2(Q)", MathError.Domain,
        fn () => AssocAlg.quotient (aM2Q, ratMat [[0, 1, 0, 0]])); (* E12 generates M2(Q) as 2-sided ideal! *)
      expectMathError ("quotient col mismatch", MathError.DimensionMismatch,
        fn () => AssocAlg.quotient (aM2Q, ratMat [[1, 0]]));
      expectMathError ("subAlg col mismatch", MathError.DimensionMismatch,
        fn () => AssocAlg.subAlg (aM2Q, ratMat [[1, 0]]));
      expectMathError ("centralProj non-idempotent", MathError.Domain,
        fn () => AssocAlg.centralProj (aM2Q, [eltInt [0, 1, 0, 0]]));
      expectMathError ("centralProj non-central idempotent", MathError.Domain,
        fn () => AssocAlg.centralProj (aM2Q, [eltInt [0, 0, 0, 1]])); (* E22 is idempotent, not central *)
      expectMathError ("centralProj non-orthogonal", MathError.Domain,
        fn () => AssocAlg.centralProj (aM2Q, [oneElt aM2Q, oneElt aM2Q]));
      expectMathError ("tensor char mismatch", MathError.RingMismatch,
        fn () => AssocAlg.tensor (aM2Q, aM2F5));
      expectMathError ("random negative bound", MathError.Domain,
        fn () => AssocAlg.random (rng, aM2Q, z ~1));
      expectAnyMathError ("invol unsupported on T2(Q)", [MathError.Unsupported],
        fn () => AssocAlg.invol (aT2Q, oneElt aT2Q))
    end

  (* ---- Test 6: Gate 2 Regressions (dim>4 simple isIsom, deterministic isDivision, non-monogenic/rad<>0 isIsom) ---- *)

  fun matNTables (n : int) : RatMat.t vector =
    let val d = n * n in
      Vector.tabulate (d, fn idx =>
        let
          val r1 = idx div n
          val c1 = idx mod n
        in
          RatMat.fromRows (Vector.tabulate (d, fn k =>
            let
              val rk = k div n
              val ck = k mod n
            in
              Vector.tabulate (d, fn j =>
                let
                  val r2 = j div n
                  val c2 = j mod n
                in
                  if c1 = r2 andalso rk = r1 andalso ck = c2 then R.one else R.zero
                end)
            end))
        end)
    end

  (* Change of basis for multiplication tables: new basis b'_j = P * e_j, with P invertible over base field *)
  fun scrambleTables (al : AssocAlg.t, pMat : RatMat.t) : RatMat.t vector =
    let
      val d = AssocAlg.dim al
      val p = AssocAlg.char al
      val pInv =
        if p = z 0 then
          case RatMat.invOpt pMat of
            SOME m => m
          | NONE => raise Fail "scrambleTables: singular P"
        else
          let
            fun invP a =
              let
                fun ext (r0, r1, s0, s1) =
                  if r1 = z 0 then modPos (s0, p)
                  else
                    let val (q0, r2) = IntInf.quotRem (r0, r1) in
                      ext (r1, r2, s1, IntInf.- (s0, IntInf.* (q0, s1)))
                    end
              in ext (modPos (a, p), p, z 1, z 0) end
            val fctx : IntInf.int RingCtx.field_ctx = {
              ring = {
                name = "Fp", isCommutative = true, characteristic = p,
                zero = z 0, one = z 1,
                isZero = fn x => modPos (x, p) = z 0,
                equal = fn (a, b) => modPos (IntInf.- (a, b), p) = z 0,
                compare = fn (a, b) => IntInf.compare (modPos (a, p), modPos (b, p)),
                toString = IntInf.toString,
                add = fn (a, b) => modPos (IntInf.+ (a, b), p),
                sub = fn (a, b) => modPos (IntInf.- (a, b), p),
                neg = fn a => modPos (IntInf.~ a, p),
                mul = fn (a, b) => modPos (IntInf.* (a, b), p),
                fromInt = fn a => modPos (a, p),
                invOpt = fn a => if modPos (a, p) = z 0 then NONE else SOME (invP a)
              },
              inv = invP,
              divF = fn (a, b) => modPos (IntInf.* (a, invP b), p),
              fromRational = fn r => modPos (IntInf.* (R.num r, invP (R.den r)), p)
            }
            val pmFp = Vector.tabulate (d, fn i =>
              Vector.tabulate (d, fn j => #fromRational fctx (RatMat.sub (pMat, i, j))))
          in
            case MatCtx.invOpt fctx pmFp of
              NONE => raise Fail "scrambleTables: singular P mod p"
            | SOME invFp =>
                RatMat.fromRows (Vector.map (Vector.map R.fromIntInf) invFp)
          end
      fun mulMod m1 m2 =
        let val prod = RatMat.mul (m1, m2) in
          if p = z 0 then prod
          else RatMat.fromRows (Vector.tabulate (d, fn i =>
            Vector.tabulate (d, fn j =>
              R.fromIntInf (modPos (R.num (RatMat.sub (prod, i, j)), p)))))
        end
    in
      Vector.tabulate (d, fn j =>
        let
          val colJ = AssocAlg.fromCoords (Vector.tabulate (d, fn i => RatMat.sub (pMat, i, j)))
          val lColJ = AssocAlg.toMatrix (al, colJ, false)
        in
          mulMod (mulMod pInv lColJ) pMat
        end)
    end

  (* Build unimodular scramble matrix of size d x d using deterministic shear steps *)
  fun unimodularScramble (d : int, seed : int) : RatMat.t =
    let
      val arr = Array2.tabulate Array2.RowMajor (d, d, fn (i, j) => if i = j then R.one else R.zero)
      fun addRow (dst, src, k) =
        let fun c j = if j >= d then () else
          (Array2.update (arr, dst, j, R.+ (Array2.sub (arr, dst, j), R.* (R.fromInt k, Array2.sub (arr, src, j)))); c (j + 1))
        in c 0 end
      fun loop step =
        if step >= 2 * d then ()
        else
          let
            val i = (step * 3 + seed) mod d
            val j = (step * 5 + seed + 1) mod d
          in
            if i <> j then addRow (i, j, if step mod 2 = 0 then 1 else ~1) else ();
            loop (step + 1)
          end
      val () = loop 0
    in
      RatMat.fromRows (Vector.tabulate (d, fn i =>
        Vector.tabulate (d, fn j => Array2.sub (arr, i, j))))
    end

  (* Cyclic division algebra (Q(zeta_7)^+/Q, sigma, 2) of degree 3 (dim 9) *)
  fun cyclicDeg9DivTables () : RatMat.t vector =
    let
      (* L = Q[a]/(a^3 + a^2 - 2a - 1), sigma(a) = a^2 - 2, sigma^2(a) = -a^2 - a + 1 *)
      val aL = AssocAlg.tableInit (polyQuotTables [~1, ~2, 1, 1], NONE)
      val eOne = AssocAlg.fromCoords (intVec [1, 0, 0])
      val eA = AssocAlg.fromCoords (intVec [0, 1, 0])
      val sigA = AssocAlg.fromCoords (intVec [~2, 0, 1])
      val sig2A = AssocAlg.fromCoords (intVec [1, ~1, ~1])
      fun sigPow (k, x) =
        let
          val cs = AssocAlg.toCoords x
          val c0 = Vector.sub (cs, 0)
          val c1 = Vector.sub (cs, 1)
          val c2 = Vector.sub (cs, 2)
          val sA = if k mod 3 = 0 then eA else if k mod 3 = 1 then sigA else sig2A
          val sA2 = AssocAlg.sqr (aL, sA)
          fun sc (c : R.t) = AssocAlg.polEval (aL, RatPoly.const c, zeroElt aL)
          val t0 = sc c0
          val t1 = AssocAlg.mul (aL, sc c1, sA)
          val t2 = AssocAlg.mul (aL, sc c2, sA2)
        in
          AssocAlg.add (aL, AssocAlg.add (aL, t0, t1), t2)
        end
      val aPows = Vector.fromList [eOne, eA, AssocAlg.sqr (aL, eA)]
    in
      Vector.tabulate (9, fn idx1 =>
        let
          val i1 = idx1 mod 3
          val j1 = idx1 div 3
          val a1 = Vector.sub (aPows, i1)
        in
          RatMat.fromRows (Vector.tabulate (9, fn k =>
            let
              val rk = k mod 3
              val ck = k div 3
            in
              Vector.tabulate (9, fn idx2 =>
                let
                  val i2 = idx2 mod 3
                  val j2 = idx2 div 3
                  val jSum = j1 + j2
                  val jRes = jSum mod 3
                in
                  if ck <> jRes then R.zero
                  else
                    let
                      val a2Sig = sigPow (j1, Vector.sub (aPows, i2))
                      val prod = AssocAlg.mul (aL, a1, a2Sig)
                      val coeff = Vector.sub (AssocAlg.toCoords prod, rk)
                    in
                      if jSum >= 3 then R.* (R.fromInt 2, coeff) else coeff
                    end
                end)
            end))
        end)
    end

  fun testGate2Regressions () =
    let
      (* 1. Non-commutative simple Q-algebras with dim > 4 *)
      val aM3Q = AssocAlg.tableInit (matNTables 3, NONE)
      val aM3QScrambled = AssocAlg.tableInit (scrambleTables (aM3Q, unimodularScramble (9, 7)), NONE)
      val aM4Q = AssocAlg.tableInit (matNTables 4, NONE)
      val aHm1m1 = AssocAlg.tableInit (quatTables (~1, ~1), NONE)
      val tHH = AssocAlg.tensor (aHm1m1, aHm1m1)
      val aQS4 = AssocAlg.groupAlg (gensS4, NONE)
      val p24 =
        let val m23 = unimodularScramble (23, 3) in
          RatMat.fromRows (Vector.tabulate (24, fn i => Vector.tabulate (24, fn j =>
            if i = 0 andalso j = 0 then R.one
            else if i = 0 orelse j = 0 then R.zero
            else RatMat.sub (m23, i - 1, j - 1))))
        end
      val aQS4Scrambled = AssocAlg.tableInit (scrambleTables (aQS4, p24), NONE)
      val aSqrt2 = AssocAlg.tableInit (polyQuotTables [~2, 0, 1], NONE)
      val aSqrt8 = AssocAlg.tableInit (polyQuotTables [~8, 0, 1], NONE)
      val aM2Q = AssocAlg.tableInit (mat2StdTables (), NONE)
      val qSqrt2H11 = AssocAlg.tensor (aSqrt2, aHm1m1)
      val qSqrt2M2 = AssocAlg.tensor (aSqrt2, aM2Q)
      val qSqrt8M2 = AssocAlg.tensor (aSqrt8, aM2Q)

      (* 2. Deterministic isDivision on dim > 4 simple Q-algebras *)
      (* Construct 9 linearly independent invertible 3x3 matrices with irreducible charpoly t^3 - 2 or shifts *)
      val irredBasisM3 =
        let
          (* Companion matrix C of t^3 - 2: C^3 = 2I, irreducible charpoly t^3 - 2 *)
          (* Conjugate C by various invertible 3x3 matrices and shift by k*I -> charpoly (t-k)^3 - 2 is irreducible! *)
          fun mat3Mul (a, b) = RatMat.mul (a, b)
          fun mat3Add (a, b) = RatMat.add (a, b)
          val id3 = RatMat.identity 3
          val c0 = ratMat [[0,0,2],[1,0,0],[0,1,0]]
          fun conj (p, m) =
            case RatMat.invOpt p of
              SOME pi => mat3Mul (mat3Mul (p, m), pi)
            | NONE => raise Fail "irredBasisM3: singular"
          val p1 = ratMat [[1,1,0],[0,1,0],[0,0,1]]
          val p2 = ratMat [[1,0,1],[0,1,0],[0,0,1]]
          val p3 = ratMat [[1,0,0],[0,1,1],[0,0,1]]
          val p4 = ratMat [[1,0,0],[1,1,0],[0,0,1]]
          val p5 = ratMat [[1,0,0],[0,1,0],[1,0,1]]
          val p6 = ratMat [[1,0,0],[0,1,0],[0,1,1]]
          val p7 = ratMat [[1,1,1],[0,1,1],[0,0,1]]
          val cT = RatMat.transpose c0
          val mats = [
            c0,
            mat3Add (conj (p1, c0), id3),
            mat3Add (conj (p2, c0), RatMat.scale (R.fromInt 2, id3)),
            conj (p3, c0),
            conj (p4, cT),
            mat3Add (conj (p5, cT), id3),
            conj (p6, cT),
            conj (p7, c0),
            mat3Add (conj (p1, cT), RatMat.scale (R.fromInt ~1, id3))
          ]
          val cols = Vector.fromList (List.map (fn m =>
            Vector.tabulate (9, fn idx => RatMat.sub (m, idx div 3, idx mod 3))) mats)
          val pMat = RatMat.fromRows (Vector.tabulate (9, fn i =>
            Vector.tabulate (9, fn j => Vector.sub (Vector.sub (cols, j), i))))
        in
          pMat
        end
      val () = Expect.eq Int.toString ("irredBasisM3 rank = 9", 9, fn () => RatMat.rank irredBasisM3)
      val aM3IrredBasis = AssocAlg.tableInit (scrambleTables (aM3Q, irredBasisM3), NONE)
      val aCyc9 = AssocAlg.tableInit (cyclicDeg9DivTables (), NONE)

      (* 3. Non-monogenic & non-commutative non-semisimple isIsom *)
      val aT2Q = AssocAlg.tableInit (upperTri2Tables (), NONE)
      val aT2QScrambled = AssocAlg.tableInit (scrambleTables (aT2Q, unimodularScramble (3, 1)), NONE)
      val aT3Q = AssocAlg.tableInit (upperTri3Tables (), NONE)
      val aT3QScrambled = AssocAlg.tableInit (scrambleTables (aT3Q, unimodularScramble (6, 2)), NONE)
      val aDual2 = AssocAlg.tableInit (Vector.fromList [
        ratMat [[1,0,0], [0,1,0], [0,0,1]],
        ratMat [[0,0,0], [1,0,0], [0,0,0]],
        ratMat [[0,0,0], [0,0,0], [1,0,0]]
      ], NONE)
      val aDual2Scrambled = AssocAlg.tableInit (scrambleTables (aDual2, unimodularScramble (3, 5)), NONE)
      (* Q[x,y]/(x^2, y^2) in basis [1, x, y, xy] *)
      val aQX2Y2Fixed = AssocAlg.tableInit (Vector.fromList [
        ratMat [[1,0,0,0],[0,1,0,0],[0,0,1,0],[0,0,0,1]],
        ratMat [[0,0,0,0],[1,0,0,0],[0,0,0,0],[0,0,1,0]],
        ratMat [[0,0,0,0],[0,0,0,0],[1,0,0,0],[0,1,0,0]],
        ratMat [[0,0,0,0],[0,0,0,0],[0,0,0,0],[1,0,0,0]]
      ], NONE)
      val aQX2Y2Scrambled = AssocAlg.tableInit (scrambleTables (aQX2Y2Fixed, unimodularScramble (4, 3)), NONE)
      val aX3 = AssocAlg.tableInit (polyQuotTables [0, 0, 0, 1], NONE)

      val f2S3 = AssocAlg.groupAlg (gensS3, SOME (z 2))
      val f2S3Scrambled = AssocAlg.tableInit (scrambleTables (f2S3, unimodularScramble (6, 4)), SOME (z 2))
      val f3S3 = AssocAlg.groupAlg (gensS3, SOME (z 3))
      val f3S3Scrambled = AssocAlg.tableInit (scrambleTables (f3S3, unimodularScramble (6, 5)), SOME (z 3))
      val f2D4 = AssocAlg.groupAlg (gensD4, SOME (z 2))
      val f2D4Scrambled = AssocAlg.tableInit (scrambleTables (f2D4, unimodularScramble (8, 2)), SOME (z 2))
      val f2C6 = AssocAlg.groupAlg ([perm [2,3,4,5,6,1]], SOME (z 2))

      (* 4. M_2(H(-1,-1)) and H(-1,-1) (x) Q[x]/(x^k) *)
      val aM2H = AssocAlg.tensor (aM2Q, aHm1m1)
      val aM2HScrambled = AssocAlg.tableInit (scrambleTables (aM2H, unimodularScramble (16, 5)), NONE)
      val aX2 = AssocAlg.tableInit (polyQuotTables [0, 0, 1], NONE)
      val aHx2 = AssocAlg.tensor (aHm1m1, aX2)
      val aHx2Scrambled = AssocAlg.tableInit (scrambleTables (aHx2, unimodularScramble (8, 6)), NONE)
      val aM2x2 = AssocAlg.tensor (aM2Q, aX2)
      val aHx3 = AssocAlg.tensor (aHm1m1, aX3)
      val aHx3Scrambled = AssocAlg.tableInit (scrambleTables (aHx3, unimodularScramble (12, 7)), NONE)
      val aM2x3 = AssocAlg.tensor (aM2Q, aX3)
    in
      (* 1. Simple Q-algebras dim > 4 *)
      verifyIsom ("M3(Q) ~= scrambled M3(Q)", aM3Q, aM3QScrambled, AssocAlg.isIsom (aM3Q, aM3QScrambled));
      verifyIsom ("H(-1,-1)(x)H(-1,-1) ~= M4(Q)", tHH, aM4Q, AssocAlg.isIsom (tHH, aM4Q));
      verifyIsom ("Q[S4] ~= scrambled Q[S4]", aQS4, aQS4Scrambled, AssocAlg.isIsom (aQS4, aQS4Scrambled));
      verifyIsom ("Q(sqrt2)(x)M2(Q) ~= Q(sqrt8)(x)M2(Q)", qSqrt2M2, qSqrt8M2, AssocAlg.isIsom (qSqrt2M2, qSqrt8M2));
      Expect.that ("Q(sqrt2)(x)H(-1,-1) !~= Q(sqrt2)(x)M2(Q)", not (isSome (AssocAlg.isIsom (qSqrt2H11, qSqrt2M2))));

      (* 2. Deterministic isDivision *)
      Expect.that ("isDivision M3(Q) irred-basis = false", not (AssocAlg.isDivision aM3IrredBasis));
      Expect.that ("isDivision Q(sqrt2)(x)H(-1,-1) = true", AssocAlg.isDivision qSqrt2H11);
      Expect.that ("isDivision Q(sqrt2)(x)M2(Q) = false", not (AssocAlg.isDivision qSqrt2M2));
      Expect.that ("cyc9 associative", AssocAlg.isAssociative (cyclicDeg9DivTables (), NONE));
      Expect.that ("isDivision cyc9 (Q(zeta_7)^+/Q, sig, 2) = true", AssocAlg.isDivision aCyc9);

      (* 3. Non-monogenic & non-semisimple isIsom *)
      verifyIsom ("T2(Q) ~= scrambled T2(Q)", aT2Q, aT2QScrambled, AssocAlg.isIsom (aT2Q, aT2QScrambled));
      verifyIsom ("T3(Q) ~= scrambled T3(Q)", aT3Q, aT3QScrambled, AssocAlg.isIsom (aT3Q, aT3QScrambled));
      verifyIsom ("dual2 ~= scrambled dual2", aDual2, aDual2Scrambled, AssocAlg.isIsom (aDual2, aDual2Scrambled));
      verifyIsom ("Q[x,y]/(x^2,y^2) ~= scrambled", aQX2Y2Fixed, aQX2Y2Scrambled, AssocAlg.isIsom (aQX2Y2Fixed, aQX2Y2Scrambled));
      verifyIsom ("F2[S3] ~= scrambled F2[S3]", f2S3, f2S3Scrambled, AssocAlg.isIsom (f2S3, f2S3Scrambled));
      verifyIsom ("F3[S3] ~= scrambled F3[S3]", f3S3, f3S3Scrambled, AssocAlg.isIsom (f3S3, f3S3Scrambled));
      verifyIsom ("F2[D4] ~= scrambled F2[D4]", f2D4, f2D4Scrambled, AssocAlg.isIsom (f2D4, f2D4Scrambled));
      Expect.that ("F2[S3] !~= F2[C6]", not (isSome (AssocAlg.isIsom (f2S3, f2C6))));
      Expect.that ("dual2 !~= Q[x]/(x^3)", not (isSome (AssocAlg.isIsom (aDual2, aX3))));

      (* 4. M_2(H(-1,-1)) and H(-1,-1) (x) Q[x]/(x^k) *)
      Expect.that ("M2(H(-1,-1)) simple", AssocAlg.isSimple aM2H);
      Expect.that ("M2(H(-1,-1)) not division", not (AssocAlg.isDivision aM2H));
      verifyIsom ("M2(H(-1,-1)) ~= scrambled M2(H(-1,-1))", aM2H, aM2HScrambled,
        AssocAlg.isIsom (aM2H, aM2HScrambled));
      verifyIsom ("H(-1,-1)(x)Q[x]/(x^2) ~= scrambled", aHx2, aHx2Scrambled,
        AssocAlg.isIsom (aHx2, aHx2Scrambled));
      verifyIsom ("H(-1,-1)(x)Q[x]/(x^3) ~= scrambled", aHx3, aHx3Scrambled,
        AssocAlg.isIsom (aHx3, aHx3Scrambled));
      Expect.that ("H(-1,-1)(x)Q[x]/(x^2) !~= M2(Q)(x)Q[x]/(x^2)",
        not (isSome (AssocAlg.isIsom (aHx2, aM2x2))));
      Expect.that ("H(-1,-1)(x)Q[x]/(x^3) !~= M2(Q)(x)Q[x]/(x^3)",
        not (isSome (AssocAlg.isIsom (aHx3, aM2x3))))
    end

  (* ---- Test 7: Audit Hardening Regressions ---- *)
  fun testAuditRegressions () =
    let
      (* 1. isAssociative on non-standard identity & non-unital associative tables *)
      val nilp1 = Vector.fromList [ratMat [[0]]]
      val nilp2 = Vector.fromList [
        ratMat [[0, 0], [0, 0]],
        ratMat [[0, 0], [0, 0]]
      ]
      val () =
        (Expect.that ("isAssociative M2 non-std (Q)", AssocAlg.isAssociative (mat2NonStdTables (), NONE));
         Expect.that ("isAssociative M2 non-std (F2)", AssocAlg.isAssociative (mat2NonStdTables (), SOME (z 2)));
         Expect.that ("isAssociative M2 non-std (F5)", AssocAlg.isAssociative (mat2NonStdTables (), SOME (z 5)));
         Expect.that ("isAssociative M3 non-std (Q)", AssocAlg.isAssociative (matNTables 3, NONE));
         Expect.that ("isAssociative nilpotent dim 1", AssocAlg.isAssociative (nilp1, NONE));
         Expect.that ("isAssociative nilpotent dim 2", AssocAlg.isAssociative (nilp2, NONE)))

      (* 2. tableInit with non-standard identity of dim = 25 (25^2 = 625 > 512 budget) *)
      val aM5Q = AssocAlg.tableInit (matNTables 5, NONE)
      val aM5F2 = AssocAlg.tableInit (matNTables 5, SOME (z 2))
      val expOneM5 = AssocAlg.fromCoords (Vector.tabulate (25, fn idx =>
        if idx mod 6 = 0 then R.one else R.zero))
      val () =
        (Expect.eq Int.toString ("dim M5(Q) non-std", 25, fn () => AssocAlg.dim aM5Q);
         checkEltEq ("one M5(Q) non-std", aM5Q, expOneM5, oneElt aM5Q);
         Expect.eq Int.toString ("dim M5(F2) non-std", 25, fn () => AssocAlg.dim aM5F2);
         checkEltEq ("one M5(F2) non-std", aM5F2, expOneM5, oneElt aM5F2))

      (* 3. groupAlg budget cap (> 512) & groupCenter larger group (S_5, order 120) *)
      val gensS6 = [perm [2,1,3,4,5,6], perm [2,3,4,5,6,1]]
      val gensS5 = [perm [2,1,3,4,5], perm [2,3,4,5,1]]
      val zQS5 = AssocAlg.groupCenter (gensS5, NONE)
      val () =
        (expectMathError ("groupAlg S6 exceeds budget", MathError.Budget,
           fn () => AssocAlg.groupAlg (gensS6, NONE));
         Expect.eq Int.toString ("dim Z(Q[S5]) = 7 conjugacy classes", 7, fn () => AssocAlg.dim zQS5))

      (* 4. invol in char 2 (M2(F2), M2(F4)/F2) and relative quaternion over Q(sqrt2) *)
      fun verifyInvolLaws (label : string, al : AssocAlg.t, xs : AssocAlg.elt list) : unit =
        let
          val eOne = oneElt al
          val basis = allBasisElts al
        in
          checkEltEq (label ^ ": invol(1) = 1", al, eOne, AssocAlg.invol (al, eOne));
          List.app (fn x =>
            let
              val ix = AssocAlg.invol (al, x)
              val iix = AssocAlg.invol (al, ix)
              val nrm = AssocAlg.mul (al, x, ix)
            in
              checkEltEq (label ^ ": invol(invol(x)) = x", al, x, iix);
              List.app (fn b =>
                checkEltEq (label ^ ": x*invol(x) central", al,
                  AssocAlg.mul (al, nrm, b), AssocAlg.mul (al, b, nrm))) basis
            end) xs;
          List.app (fn x =>
            List.app (fn y =>
              checkEltEq (label ^ ": invol(x*y) = invol(y)*invol(x)", al,
                AssocAlg.mul (al, AssocAlg.invol (al, y), AssocAlg.invol (al, x)),
                AssocAlg.invol (al, AssocAlg.mul (al, x, y)))) xs) xs
        end
      val aM2F2 = AssocAlg.tableInit (mat2NonStdTables (), SOME (z 2))
      val aF4 = AssocAlg.tableInit (polyQuotTables [1, 1, 1], SOME (z 2))
      val aM2F4 = AssocAlg.tensor (aF4, aM2F2)
      val aSqrt2 = AssocAlg.tableInit (polyQuotTables [~2, 0, 1], NONE)
      val aHm1m1 = AssocAlg.tableInit (quatTables (~1, ~1), NONE)
      val qSqrt2H11 = AssocAlg.tensor (aSqrt2, aHm1m1)
      val () =
        (verifyInvolLaws ("M2(F2)", aM2F2, [eltInt [1, 1, 0, 0], eltInt [0, 1, 1, 0], eltInt [1, 1, 1, 0]]);
         (* Explicit adjugate check in M2(F2): [[a,b],[c,d]] -> [[d,b],[c,a]] *)
         checkEltEq ("M2(F2) invol([[1,1],[0,0]]) = [[0,1],[0,1]]", aM2F2,
           eltInt [0, 1, 0, 1], AssocAlg.invol (aM2F2, eltInt [1, 1, 0, 0]));
         verifyInvolLaws ("M2(F4)/F2", aM2F4,
           [basisElt (aM2F4, 0), basisElt (aM2F4, 1), basisElt (aM2F4, 4),
            AssocAlg.add (aM2F4, basisElt (aM2F4, 1), basisElt (aM2F4, 5))]);
         verifyInvolLaws ("Q(sqrt2)(x)H(-1,-1)", qSqrt2H11,
           [basisElt (qSqrt2H11, 1), basisElt (qSqrt2H11, 4),
            AssocAlg.add (qSqrt2H11, basisElt (qSqrt2H11, 2), basisElt (qSqrt2H11, 7))]))

      (* 5. isIsom regressions: d=1 non-std identity, Q(sqrt2)(x)H(-1,-1) ~= Q(sqrt2)(x)H(-5,-5), self-isom cyc9 *)
      val aDim1StdQ = AssocAlg.tableInit (Vector.fromList [ratMat [[1]]], NONE)
      val aDim1TwoQ = AssocAlg.tableInit (Vector.fromList [ratMat [[2]]], NONE)
      val aDim1StdF5 = AssocAlg.tableInit (Vector.fromList [ratMat [[1]]], SOME (z 5))
      val aDim1TwoF5 = AssocAlg.tableInit (Vector.fromList [ratMat [[2]]], SOME (z 5))
      val aCyc9 = AssocAlg.tableInit (cyclicDeg9DivTables (), NONE)
      val () =
        (verifyIsom ("dim1 [[2]] ~= [[1]] over Q", aDim1TwoQ, aDim1StdQ,
           AssocAlg.isIsom (aDim1TwoQ, aDim1StdQ));
         verifyIsom ("dim1 [[2]] ~= [[1]] over F5", aDim1TwoF5, aDim1StdF5,
           AssocAlg.isIsom (aDim1TwoF5, aDim1StdF5));
         verifyIsom ("cyc9 ~= cyc9 (self-isom)", aCyc9, aCyc9,
           AssocAlg.isIsom (aCyc9, aCyc9)))

      (* 6. random with large IntInf bounds >= 2^64 (tests topBits = 64 & w64Max boundary) *)
      val rng0 = Random.fromSeed 0w20261228
      val b63m1 = IntInf.- (IntInf.pow (z 2, 63), z 1)
      val b64 = IntInf.pow (z 2, 64)
      val b127m1 = IntInf.- (IntInf.pow (z 2, 127), z 1)
      val (r1, rng1) = AssocAlg.random (rng0, aHm1m1, b63m1)
      val (r2, rng2) = AssocAlg.random (rng1, aHm1m1, b64)
      val (r3, _) = AssocAlg.random (rng2, aHm1m1, b127m1)
      fun checkBound (label, elt, bnd) =
        Expect.that (label,
          List.all (fn c => R.den c = z 1 andalso IntInf.<= (IntInf.abs (R.num c), bnd))
            (vecToList (AssocAlg.toCoords elt)))
    in
      checkBound ("random Q bound 2^63-1", r1, b63m1);
      checkBound ("random Q bound 2^64", r2, b64);
      checkBound ("random Q bound 2^127-1 (topBits=64)", r3, b127m1)
    end

  (* ---- Test 8: Generic runtime-field algebras (`genInit`, `genMul`, `genAlgebraCtx`) & hooks ---- *)
  fun testGenAlgAndHooks () =
    let
      (* 1. Over GF(5): M_2(GF(5)) with non-standard identity, GF(5)[x]/(x^2), and non-unital nilpotent *)
      val gf5 = FiniteField.init (z 5, 1)
      val gf5Ctx = FiniteField.fieldCtx gf5
      fun f5 n = FiniteField.ofInt (gf5, z n)
      fun f5Mat (rows : int list list) : FiniteField.elt MatCtx.mat =
        Vector.fromList (List.map (fn r => Vector.fromList (List.map f5 r)) rows)
      fun f5Vec (xs : int list) : FiniteField.elt vector =
        Vector.fromList (List.map f5 xs)

      val m2Gf5Tables = Vector.fromList [
        f5Mat [[1,0,0,0], [0,1,0,0], [0,0,0,0], [0,0,0,0]],
        f5Mat [[0,0,1,0], [0,0,0,1], [0,0,0,0], [0,0,0,0]],
        f5Mat [[0,0,0,0], [0,0,0,0], [1,0,0,0], [0,1,0,0]],
        f5Mat [[0,0,0,0], [0,0,0,0], [0,0,1,0], [0,0,0,1]]
      ]
      val gM2F5 = AssocAlg.genInit (gf5Ctx, m2Gf5Tables)
      val ctxM2F5 = AssocAlg.genAlgebraCtx gM2F5
      val modM2F5 = #moduleCtx ctxM2F5
      val oneM2F5 = f5Vec [1, 0, 0, 1]
      val x5 = f5Vec [2, 1, 3, 4]
      val y5 = f5Vec [1, 2, 0, 3]
      val z5 = f5Vec [4, 1, 2, 1]

      (* Commutative dual numbers GF(5)[x]/(x^2) *)
      val dualGf5Tables = Vector.fromList [
        f5Mat [[1, 0], [0, 1]],
        f5Mat [[0, 0], [1, 0]]
      ]
      val gDualF5 = AssocAlg.genInit (gf5Ctx, dualGf5Tables)
      val ctxDualF5 = AssocAlg.genAlgebraCtx gDualF5

      (* Non-unital associative 2-dim algebra over GF(5): e0*e0 = e1, all other products 0 *)
      val nonUnitalF5Tables = Vector.fromList [
        f5Mat [[0, 0], [1, 0]],
        f5Mat [[0, 0], [0, 0]]
      ]
      val gNonUnitF5 = AssocAlg.genInit (gf5Ctx, nonUnitalF5Tables)
      val ctxNonUnitF5 = AssocAlg.genAlgebraCtx gNonUnitF5

      (* 2. Over non-prime finite field GF(9) = F_{3^2}: GF(9)[y]/(y^2 - alpha) *)
      val gf9 = FiniteField.init (z 3, 2)
      val gf9Ctx = FiniteField.fieldCtx gf9
      val z9 = FiniteField.zero gf9
      val o9 = FiniteField.one gf9
      val alpha9 = FiniteField.gen gf9
      val gf9AlgTables = Vector.fromList [
        Vector.fromList [Vector.fromList [o9, z9], Vector.fromList [z9, o9]],
        Vector.fromList [Vector.fromList [z9, alpha9], Vector.fromList [o9, z9]]
      ]
      val gGf9 = AssocAlg.genInit (gf9Ctx, gf9AlgTables)
      val ctxGf9 = AssocAlg.genAlgebraCtx gGf9
      val yGf9 = Vector.fromList [z9, o9]

      (* 3. Over Q: Hurwitz quaternions H(-1,-1)_Q and non-standard M_2(Q) *)
      val qCtx = RingCtx.ratFieldCtx
      fun qMat (rows : int list list) : R.t MatCtx.mat =
        Vector.fromList (List.map (fn r => Vector.fromList (List.map R.fromInt r)) rows)
      val quatQTables = Vector.fromList [
        qMat [[1,0,0,0], [0,1,0,0], [0,0,1,0], [0,0,0,1]],
        qMat [[0,~1,0,0], [1,0,0,0], [0,0,0,~1], [0,0,1,0]],
        qMat [[0,0,~1,0], [0,0,0,1], [1,0,0,0], [0,~1,0,0]],
        qMat [[0,0,0,~1], [0,0,~1,0], [0,1,0,0], [1,0,0,0]]
      ]
      val gQuatQ = AssocAlg.genInit (qCtx, quatQTables)
      val ctxQuatQ = AssocAlg.genAlgebraCtx gQuatQ
      val modQuatQ = #moduleCtx ctxQuatQ
      val qi = intVec [0, 1, 0, 0]
      val qj = intVec [0, 0, 1, 0]
      val qk = intVec [0, 0, 0, 1]
      val qx = intVec [1, 2, ~1, 3]
      val qy = intVec [2, ~1, 4, 1]
      val qz = intVec [~1, 3, 2, ~2]

      val m2QNonStd = Vector.fromList [
        qMat [[1,0,0,0], [0,1,0,0], [0,0,0,0], [0,0,0,0]],
        qMat [[0,0,1,0], [0,0,0,1], [0,0,0,0], [0,0,0,0]],
        qMat [[0,0,0,0], [0,0,0,0], [1,0,0,0], [0,1,0,0]],
        qMat [[0,0,0,0], [0,0,0,0], [0,0,1,0], [0,0,0,1]]
      ]
      val gM2Q = AssocAlg.genInit (qCtx, m2QNonStd)

      (* Non-associative 3-dim tables over GF(5) and Q *)
      val nonAssocF5 = Vector.fromList [
        f5Mat [[1,0,0], [0,1,0], [0,0,1]],
        f5Mat [[0,0,0], [1,0,1], [0,1,0]],
        f5Mat [[0,0,0], [0,0,1], [1,1,0]]
      ]
      val nonAssocQ = Vector.fromList [
        qMat [[1,0,0], [0,1,0], [0,0,1]],
        qMat [[0,0,0], [1,0,1], [0,1,0]],
        qMat [[0,0,0], [0,0,1], [1,1,0]]
      ]

      (* 4. Hook dispatch checks on relative quaternion algebra over Q(sqrt2) *)
      val aSqrt2 = AssocAlg.tableInit (polyQuotTables [~2, 0, 1], NONE)
      val aHm1m1 = AssocAlg.tableInit (quatTables (~1, ~1), NONE)
      val aM2Q = AssocAlg.tableInit (mat2StdTables (), NONE)
      val qSqrt2H11 = AssocAlg.tensor (aSqrt2, aHm1m1)
      val qSqrt2M2 = AssocAlg.tensor (aSqrt2, aM2Q)
      val dummyHookFalse : AssocAlg.rel_quat_hook = {
        isDivision = fn _ => SOME false,
        isIsom = fn _ => NONE
      }
      val dummyHookId : AssocAlg.rel_quat_hook = {
        isDivision = fn _ => SOME true,
        isIsom = fn (a, _) => SOME (RatMat.identity (AssocAlg.dim a))
      }
    in
      (* GF(5) M_2 checks *)
      Expect.eq Int.toString ("genInit M2(GF5) dim", 4, fn () => #dim gM2F5);
      Expect.that ("genInit M2(GF5) non-std oneOpt",
        case #oneOpt gM2F5 of SOME u => #equal modM2F5 (u, oneM2F5) | NONE => false);
      Expect.that ("genAlgebraCtx M2(GF5) assoc & non-comm",
        #isAssociative ctxM2F5 andalso not (#isCommutative ctxM2F5) andalso #dimOpt ctxM2F5 = SOME 4);
      Expect.that ("genMul M2(GF5) 1*x = x", #equal modM2F5 (AssocAlg.genMul (gM2F5, oneM2F5, x5), x5));
      Expect.that ("genMul M2(GF5) x*1 = x", #equal modM2F5 (AssocAlg.genMul (gM2F5, x5, oneM2F5), x5));
      Expect.that ("genMul M2(GF5) associative",
        #equal modM2F5 (AssocAlg.genMul (gM2F5, AssocAlg.genMul (gM2F5, x5, y5), z5),
                        AssocAlg.genMul (gM2F5, x5, AssocAlg.genMul (gM2F5, y5, z5))));
      Expect.that ("genMul M2(GF5) non-commutative",
        not (#equal modM2F5 (AssocAlg.genMul (gM2F5, x5, y5), AssocAlg.genMul (gM2F5, y5, x5))));
      Expect.that ("genAlgebraCtx moduleCtx add/sub/scale",
        #equal modM2F5 (#sub modM2F5 (#add modM2F5 (x5, y5), y5), x5) andalso
        #isZero modM2F5 (#add modM2F5 (x5, #neg modM2F5 x5)) andalso
        #equal modM2F5 (#scale modM2F5 (f5 3, x5), #add modM2F5 (#add modM2F5 (x5, x5), x5)));

      (* GF(5) dual & non-unital checks *)
      Expect.that ("genAlgebraCtx dual GF(5) comm & unital",
        #isCommutative ctxDualF5 andalso Option.isSome (#oneOpt ctxDualF5));
      Expect.that ("genMul dual GF(5) x^2 = 0",
        #isZero (#moduleCtx ctxDualF5) (AssocAlg.genMul (gDualF5, f5Vec [0, 1], f5Vec [0, 1])));
      Expect.that ("genInit non-unital GF(5) oneOpt = NONE", not (Option.isSome (#oneOpt gNonUnitF5)));
      Expect.that ("genAlgebraCtx non-unital GF(5) assoc & comm",
        #isAssociative ctxNonUnitF5 andalso #isCommutative ctxNonUnitF5);
      Expect.that ("genMul non-unital GF(5) e0*e0 = e1",
        #equal (#moduleCtx ctxNonUnitF5) (AssocAlg.genMul (gNonUnitF5, f5Vec [1, 0], f5Vec [1, 0]), f5Vec [0, 1]));

      (* GF(9) checks *)
      Expect.that ("genAlgebraCtx GF(9)[y]/(y^2-a) comm & unital",
        #isCommutative ctxGf9 andalso Option.isSome (#oneOpt ctxGf9));
      Expect.that ("genMul GF(9) y^2 = alpha",
        #equal (#moduleCtx ctxGf9) (AssocAlg.genMul (gGf9, yGf9, yGf9), Vector.fromList [alpha9, z9]));

      (* Q Hurwitz quaternion & M_2(Q) checks *)
      Expect.eq Int.toString ("genInit H(Q) dim", 4, fn () => #dim gQuatQ);
      Expect.that ("genInit H(Q) oneOpt",
        case #oneOpt gQuatQ of SOME u => #equal modQuatQ (u, intVec [1, 0, 0, 0]) | NONE => false);
      Expect.that ("genAlgebraCtx H(Q) non-comm",
        #isAssociative ctxQuatQ andalso not (#isCommutative ctxQuatQ));
      Expect.that ("genMul H(Q) i*j = k", #equal modQuatQ (AssocAlg.genMul (gQuatQ, qi, qj), qk));
      Expect.that ("genMul H(Q) j*i = -k", #equal modQuatQ (AssocAlg.genMul (gQuatQ, qj, qi), #neg modQuatQ qk));
      Expect.that ("genMul H(Q) associative",
        #equal modQuatQ (AssocAlg.genMul (gQuatQ, AssocAlg.genMul (gQuatQ, qx, qy), qz),
                         AssocAlg.genMul (gQuatQ, qx, AssocAlg.genMul (gQuatQ, qy, qz))));
      Expect.that ("genInit M2(Q) non-std oneOpt",
        case #oneOpt gM2Q of SOME u => u = intVec [1, 0, 0, 1] | NONE => false);

      (* genInit / genMul errors *)
      expectMathError ("genInit empty", MathError.Domain,
        fn () => AssocAlg.genInit (gf5Ctx, Vector.fromList []));
      expectMathError ("genInit bad dims", MathError.DimensionMismatch,
        fn () => AssocAlg.genInit (gf5Ctx, Vector.fromList [f5Mat [[1, 0]]]));
      expectMathError ("genInit non-associative GF(5)", MathError.Domain,
        fn () => AssocAlg.genInit (gf5Ctx, nonAssocF5));
      expectMathError ("genInit non-associative Q", MathError.Domain,
        fn () => AssocAlg.genInit (qCtx, nonAssocQ));
      expectMathError ("genMul dim mismatch", MathError.DimensionMismatch,
        fn () => AssocAlg.genMul (gM2F5, f5Vec [1, 0], f5Vec [1, 0, 0, 0]));

      (* Hook invocation tests *)
      Expect.that ("isDivisionWithHook invokes hook on rel quat",
        not (AssocAlg.isDivisionWithHook dummyHookFalse qSqrt2H11));
      Expect.that ("isDivisionWithHook ignores hook on dim=4 over Q",
        AssocAlg.isDivisionWithHook dummyHookFalse aHm1m1);
      Expect.that ("isIsomWithHook invokes hook on rel quat",
        Option.isSome (AssocAlg.isIsomWithHook dummyHookId (qSqrt2H11, qSqrt2M2)))
    end

  val tests =
    Test.describe "math/ncalg/assoc_alg"
      [Test.it "table-init-and-associativity" testTableInitAndAssociativity,
       Test.it "element-ops-matrices-invol-ringctx" testElementOpsAndLaws,
       Test.it "group-algebras-and-maschke" testGroupAlgebrasAndMaschke,
       Test.it "structural-decomposition-and-isom" testStructuralAndIsom,
       Test.it "errors-and-edge-cases" testErrorsAndEdgeCases,
       Test.it "gate2-regressions" testGate2Regressions,
       Test.it "audit-regressions" testAuditRegressions,
       Test.it "gen-alg-and-hooks" testGenAlgAndHooks]
end

structure AssocAlgTestMain =
  Main (struct val name = "math/ncalg/assoc_alg" val tests = AssocAlgTest.tests end)
val () = AssocAlgTestMain.main ()
