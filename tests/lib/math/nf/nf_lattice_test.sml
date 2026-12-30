(* libraries: test/unit rational random math/algebra math/nt math/poly math/linalg math/realinf math/nf *)
(* Pillar 8 (P8.M2b) tests for NfLattice (Magma V2.30 Chapter H32):
   Kirschmer Hermitian and Quadratic Lattices over Dedekind Orders O_K. *)

structure NfLatticeTest =
struct
  structure R = Rational
  structure NL = NfLattice
  structure ME = MathError

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun descPoly (cs : int list) : IntPoly.t = IntPoly.fromDescCoeffs (List.map z cs)
  fun initNf (cs : int list) : Nf.t =
    Nf.init {poly = descPoly cs, prec = 128, partialMaxOrder = false}

  fun constNf (k : Nf.t, n : int) : Nf.elt =
    Nf.algToBasis (k, RatPoly.const (R.fromInt n))

  fun algNf (k : Nf.t, cs : int list) : Nf.elt =
    Nf.algToBasis (k, RatPoly.fromCoeffs (Vector.fromList (List.map R.fromInt cs)))

  fun matNf (rows : Nf.elt list list) : Nf.elt vector vector =
    Vector.fromList (List.map Vector.fromList rows)

  fun vecNf (xs : Nf.elt list) : Nf.elt vector = Vector.fromList xs

  fun diagNf (k : Nf.t, ds : Nf.elt list) : Nf.elt vector vector =
    let
      val n = List.length ds
      val z0 = constNf (k, 0)
    in
      Vector.tabulate (n, fn i =>
        Vector.tabulate (n, fn j => if i = j then List.nth (ds, i) else z0))
    end

  fun idGram (k : Nf.t, n : int) : Nf.elt vector vector =
    diagNf (k, List.tabulate (n, fn _ => constNf (k, 1)))

  (* Complex conjugation for quadratic field x^2 + b*x + c = 0: alpha |-> -b - alpha *)
  fun quadConj (k : Nf.t, b : int) : Nf.elt -> Nf.elt =
    let val bR = R.fromInt b in
      fn x =>
        let
          val p = Nf.basisToAlg (k, x)
          val c0 = RatPoly.coeff (p, 0)
          val c1 = RatPoly.coeff (p, 1)
          val pConj = RatPoly.fromCoeffs (Vector.fromList [R.- (c0, R.* (bR, c1)), R.~ c1])
        in
          Nf.algToBasis (k, pConj)
        end
    end

  fun massSum (reps : NL.t list) : R.t =
    List.foldl (fn (l, acc) =>
      R.+ (acc, R.make (z 1, NL.automorphismOrder l))) R.zero reps

  fun sortedAutoOrders (reps : NL.t list) : IntInf.int list =
    let
      fun insert (x, []) = [x]
        | insert (x, y :: ys) = if IntInf.<= (x, y) then x :: y :: ys else y :: insert (x, ys)
    in
      List.foldl (fn (l, acc) => insert (NL.automorphismOrder l, acc)) [] reps
    end

  fun intInfListStr (xs : IntInf.int list) : string =
    "[" ^ String.concatWith ", " (List.map IntInf.toString xs) ^ "]"

  fun isMathErr (kind : ME.kind) (exn : exn) : bool =
    case exn of
      ME.Error {kind = k, ...} => k = kind
    | _ => false

  fun verifyIsometry (conj : Nf.elt -> Nf.elt, l1 : NL.t, l2 : NL.t, u : Nf.elt vector vector) : bool =
    let
      val k = NL.baseField l1
      val n = NL.rank l1
      val g1 = NL.gramMatrix l1
      val g2 = NL.gramMatrix l2
      (* Check U * g2 * conj(U)^T = g1 *)
      fun matMul (a, b) =
        Vector.tabulate (n, fn i =>
          Vector.tabulate (n, fn j =>
            let
              fun loop (t, acc) =
                if t >= n then acc
                else loop (t + 1, Nf.eltAdd (k, acc,
                  Nf.eltMul (k, Vector.sub (Vector.sub (a, i), t), Vector.sub (Vector.sub (b, t), j))))
            in
              loop (0, Nf.zero k)
            end))
      val uStar = Vector.tabulate (n, fn i =>
        Vector.tabulate (n, fn j => conj (Vector.sub (Vector.sub (u, j), i))))
      val prod = matMul (matMul (u, g2), uStar)
      fun eqMat (i, j) =
        if i >= n then true
        else if j >= n then eqMat (i + 1, 0)
        else if Nf.toCoords (Vector.sub (Vector.sub (prod, i), j)) =
                Nf.toCoords (Vector.sub (Vector.sub (g1, i), j)) then
          eqMat (i, j + 1)
        else false
    in
      eqMat (0, 0)
    end

  (* ---- 1. Quadratic lattices over Q(sqrt(5)) (including Maass E_4) ---- *)

  fun testQuadraticSqrt5 () =
    let
      (* O_F = Z[phi], phi^2 - phi - 1 = 0 *)
      val k = initNf [1, ~1, ~1]
      val e0 = constNf (k, 0)
      val e1 = constNf (k, 1)
      val e2 = constNf (k, 2)
      val m1 = constNf (k, ~1)
      val phi = algNf (k, [0, 1])
      val mPhi = Nf.eltSub (k, e0, phi)
      val ok = Ideal.fromInt (k, z 1)
      val id2 = Ideal.fromInt (k, z 2)

      (* Rank-2 identity I_2 *)
      val i2 = NL.freeQuadraticLattice (k, idGram (k, 2))
      val () = Expect.eq Int.toString ("q5-i2-rank", 2, fn () => NL.rank i2)
      val () = Expect.that ("q5-i2-quadratic", NL.formKind i2 = NL.Quadratic)
      val () = Expect.that ("q5-i2-free", NL.isFree i2)
      val () = Expect.that ("q5-i2-definite", NL.isDefinite i2)
      val () = Expect.that ("q5-i2-integral", NL.isIntegral i2)
      val () = Expect.that ("q5-i2-modular", NL.isModular i2)
      val () = Expect.that ("q5-i2-unimodular", NL.isUnimodular i2)
      val () = Expect.that ("q5-i2-vol-ok", NL.volumeIdeal i2 = ok)
      val () = Expect.that ("q5-i2-scale-ok", NL.scaleIdeal i2 = ok)
      val () = Expect.that ("q5-i2-norm-ok", NL.normIdeal i2 = ok)
      val () = Expect.eq IntInf.toString ("q5-i2-aut", z 8, fn () => NL.automorphismOrder i2)
      val () = Expect.eq R.toString ("q5-i2-mass", R.make (z 1, z 8), fn () => NL.mass i2)

      (* Short vectors of I_2: trace(1) = 2; 2*4 = 8 half-space units? Check trace(1^2) = 2, trace(phi^2) = 3 *)
      val sv2 = NL.shortVectors {lattice = i2, bound = R.fromInt 2, maxVecs = NONE}
      (* Minimal trace norm 2 comes from (+-1, 0), (0, +-1) => 2 half-space vectors *)
      val () = Expect.eq Int.toString ("q5-i2-short-count", 2, fn () => List.length sv2)

      (* Scale, rescaleIdeal, directSum, dualLattice *)
      val s2 = NL.scale (i2, e2)
      val () = Expect.that ("q5-scale2-vol", NL.volumeIdeal s2 = Ideal.fromInt (k, z 4))
      val () = Expect.that ("q5-scale2-scale", NL.scaleIdeal s2 = id2)
      val () = Expect.that ("q5-scale2-norm", NL.normIdeal s2 = id2)
      val r2 = NL.rescaleIdeal (i2, id2)
      val () = Expect.that ("q5-rescale2-vol", NL.volumeIdeal r2 = Ideal.fromInt (k, z 16))
      val dI2 = NL.dualLattice i2
      val () = Expect.that ("q5-i2-selfdual", Option.isSome (NL.isIsometric (i2, dI2)))
      val ddS2 = NL.dualLattice (NL.dualLattice s2)
      val () = Expect.that ("q5-double-dual", Option.isSome (NL.isIsometric (s2, ddS2)))

      (* Rank-3 identity I_3 = I_2 (+) I_1 *)
      val i1 = NL.freeQuadraticLattice (k, idGram (k, 1))
      val i3 = NL.directSum (i2, i1)
      val () = Expect.eq Int.toString ("q5-i3-rank", 3, fn () => NL.rank i3)
      val () = Expect.eq IntInf.toString ("q5-i3-aut", z 48, fn () => NL.automorphismOrder i3)
      val () = Expect.eq R.toString ("q5-i3-mass", R.make (z 1, z 48), fn () => NL.mass i3)
      val () =
        case NL.genusRepresentatives NL.defaultNeighborOpts i3 of
          ME.Decided reps =>
            (Expect.eq Int.toString ("q5-i3-gen-count", 1, fn () => List.length reps);
             Expect.eq R.toString ("q5-i3-gen-mass", NL.mass i3, fn () => massSum reps))
        | ME.Undetermined _ => Expect.fail "q5-i3 genusRepresentatives should decide"

      (* Maass rank-4 even unimodular lattice E_4 (icosian / H_4 root lattice over Z[phi]):
         Gram = [[2, -phi, 0, 0], [-phi, 2, -1, 0], [0, -1, 2, -1], [0, 0, -1, 2]],
         det = 5 - 3*phi = phi^(-4) (totally positive unit square), |Aut(E_4)| = |W(H_4)| = 14400, mass = 1/14400! *)
      val e4Gram = matNf
        [[e2, mPhi, e0, e0],
         [mPhi, e2, m1, e0],
         [e0, m1, e2, m1],
         [e0, e0, m1, e2]]
      val e4 = NL.freeQuadraticLattice (k, e4Gram)
      val () = Expect.that ("q5-e4-definite", NL.isDefinite e4)
      val () = Expect.that ("q5-e4-unimodular", NL.isUnimodular e4)
      val () = Expect.that ("q5-e4-even-norm", NL.normIdeal e4 = id2)
      val () = Expect.that ("q5-e4-selfdual", Option.isSome (NL.isIsometric (e4, NL.dualLattice e4)))
      val e4Trace = NL.traceLattice e4
      val () = Expect.eq Int.toString ("q5-e4-trace-rank", 8, fn () => LatticeExt.rank e4Trace)
      val () = Expect.eq IntInf.toString ("q5-e4-aut", z 14400, fn () => NL.automorphismOrder e4)
      val () = Expect.eq R.toString ("q5-e4-mass", R.make (z 1, z 14400), fn () => NL.mass e4)
      val () =
        case NL.genusRepresentatives NL.defaultNeighborOpts e4 of
          ME.Decided reps =>
            (Expect.eq Int.toString ("q5-e4-gen-count", 1, fn () => List.length reps);
             Expect.eq R.toString ("q5-e4-gen-mass", R.make (z 1, z 14400), fn () => massSum reps))
        | ME.Undetermined _ => Expect.fail "q5-e4 genusRepresentatives should decide"

      (* I_4 over Q(sqrt(5)) has odd norm (not isometric to E_4, different genus!) *)
      val i4 = NL.freeQuadraticLattice (k, idGram (k, 4))
      val () = Expect.that ("q5-i4-not-same-genus-e4", not (NL.isSameGenus (i4, e4)))
      val () = Expect.that ("q5-i4-not-isom-e4", not (Option.isSome (NL.isIsometric (i4, e4))))
      val () = Expect.eq IntInf.toString ("q5-i4-aut", z 384, fn () => NL.automorphismOrder i4)
      val () =
        case NL.genusRepresentatives NL.defaultNeighborOpts i4 of
          ME.Decided reps =>
            (Expect.that ("q5-i4-gen-nonempty", List.length reps >= 1);
             Expect.eq R.toString ("q5-i4-gen-mass", NL.mass i4, fn () => massSum reps))
        | ME.Undetermined _ => Expect.fail "q5-i4 genusRepresentatives should decide"

      (* Local Jordan at prime above 2 (inert in Q(sqrt(5))) *)
      val pr2 = List.hd (Ideal.primeDec (k, z 2, NONE))
      val jbE4 = NL.localJordan (e4, pr2)
      val () = Expect.eq Int.toString ("q5-e4-jordan2-blocks", 1, fn () => List.length jbE4)
      val () = Expect.that ("q5-e4-jordan2-even", #isEven (List.hd jbE4))
      val () = Expect.that ("q5-e4-genus-self", NL.isSameGenus (e4, e4))
      val gE4 = NL.genus e4
      val () = Expect.eq Int.toString ("q5-e4-genus-rank", 4, fn () => #rank gE4)

      (* Indefinite quadratic form: phi has conjugates (1+sqrt(5))/2 > 0 and (1-sqrt(5))/2 < 0 *)
      val indef = NL.freeQuadraticLattice (k, diagNf (k, [e1, phi]))
      val () = Expect.that ("q5-indef-not-definite", not (NL.isDefinite indef))
    in
      ()
    end

  (* ---- 2. Quadratic lattices over Q(sqrt(2)) ---- *)

  fun testQuadraticSqrt2 () =
    let
      (* O_F = Z[sqrt(2)], x^2 - 2 = 0 *)
      val k = initNf [1, 0, ~2]
      val e2 = constNf (k, 2)
      val sq2 = algNf (k, [0, 1])
      val id2 = Ideal.fromInt (k, z 2)
      val pr2 = List.hd (Ideal.primeDec (k, z 2, NONE))
      val idPr2 = Ideal.fromPrime (k, pr2)

      (* I_2 over Z[sqrt(2)] *)
      val i2 = NL.freeQuadraticLattice (k, idGram (k, 2))
      val () = Expect.that ("q2-i2-definite", NL.isDefinite i2)
      val () = Expect.eq IntInf.toString ("q2-i2-aut", z 8, fn () => NL.automorphismOrder i2)
      val () = Expect.eq R.toString ("q2-i2-mass", R.make (z 1, z 8), fn () => NL.mass i2)

      (* Maximal even lattice M_2 = [[2, sqrt(2)], [sqrt(2), 2]], det = 2, |Aut| = 16 (D_8), mass = 1/16 *)
      val m2 = NL.freeQuadraticLattice (k, matNf [[e2, sq2], [sq2, e2]])
      val () = Expect.that ("q2-m2-definite", NL.isDefinite m2)
      val () = Expect.that ("q2-m2-vol-2", NL.volumeIdeal m2 = id2)
      val () = Expect.eq IntInf.toString ("q2-m2-aut", z 16, fn () => NL.automorphismOrder m2)
      val () = Expect.eq R.toString ("q2-m2-mass", R.make (z 1, z 16), fn () => NL.mass m2)
      val () =
        case NL.genusRepresentatives NL.defaultNeighborOpts m2 of
          ME.Decided reps =>
            (Expect.eq Int.toString ("q2-m2-gen-count", 1, fn () => List.length reps);
             Expect.eq R.toString ("q2-m2-gen-mass", R.make (z 1, z 16), fn () => massSum reps))
        | ME.Undetermined _ => Expect.fail "q2-m2 genusRepresentatives should decide"

      (* Non-trivial pseudobasis scaling by ramified prime pr2 = (sqrt(2)) and dual check *)
      val scaled = NL.rescaleIdeal (m2, idPr2)
      val () = Expect.that ("q2-scaled-vol", NL.volumeIdeal scaled = Ideal.fromInt (k, z 8))
      val () = Expect.that ("q2-scaled-double-dual",
        Option.isSome (NL.isIsometric (scaled, NL.dualLattice (NL.dualLattice scaled))))

      (* I_3 over Z[sqrt(2)] *)
      val i3 = NL.freeQuadraticLattice (k, idGram (k, 3))
      val () = Expect.eq IntInf.toString ("q2-i3-aut", z 48, fn () => NL.automorphismOrder i3)
      val () =
        case NL.genusRepresentatives NL.defaultNeighborOpts i3 of
          ME.Decided reps =>
            (Expect.that ("q2-i3-gen-nonempty", List.length reps >= 1);
             Expect.eq R.toString ("q2-i3-gen-mass", NL.mass i3, fn () => massSum reps))
        | ME.Undetermined _ => Expect.fail "q2-i3 genusRepresentatives should decide"
    in
      ()
    end

  (* ---- 3. Definite Hermitian lattices over Z[i] = O_{Q(sqrt(-1))} ---- *)

  fun testHermitianGaussian () =
    let
      val k = initNf [1, 0, 1]
      val conj = quadConj (k, 0)
      val e1 = constNf (k, 1)
      val e2 = constNf (k, 2)
      val e3 = constNf (k, 3)
      val e5 = constNf (k, 5)
      val onePlusI = algNf (k, [1, 1])
      val oneMinusI = algNf (k, [1, ~1])

      (* I_2 / Z[i]: |Aut| = 4^2 * 2! = 32, mass = 1/32 *)
      val i2 = NL.freeHermitianLattice (k, conj, idGram (k, 2))
      val () = Expect.that ("zi-i2-herm", NL.formKind i2 = NL.Hermitian)
      val () = Expect.that ("zi-i2-def", NL.isDefinite i2)
      val () = Expect.that ("zi-i2-unimod", NL.isUnimodular i2)
      val ag2 = NL.automorphismGroup i2
      val () = Expect.eq IntInf.toString ("zi-i2-aut", z 32, fn () => #order ag2)
      val () = Expect.that ("zi-i2-gens-valid",
        List.all (fn u => verifyIsometry (conj, i2, i2, u)) (#generators ag2))
      val () = Expect.eq R.toString ("zi-i2-mass", R.make (z 1, z 32), fn () => NL.mass i2)

      (* I_3 / Z[i]: |Aut| = 4^3 * 3! = 384, mass = 1/384 *)
      val i3 = NL.freeHermitianLattice (k, conj, idGram (k, 3))
      val () = Expect.eq IntInf.toString ("zi-i3-aut", z 384, fn () => NL.automorphismOrder i3)
      val () = Expect.eq R.toString ("zi-i3-mass", R.make (z 1, z 384), fn () => NL.mass i3)
      val () =
        case NL.genusRepresentatives NL.defaultNeighborOpts i3 of
          ME.Decided reps =>
            (Expect.eq Int.toString ("zi-i3-gen-count", 1, fn () => List.length reps);
             Expect.eq R.toString ("zi-i3-gen-mass", R.make (z 1, z 384), fn () => massSum reps))
        | ME.Undetermined _ => Expect.fail "zi-i3 genusRepresentatives should decide"

      (* diag(1, 3) / Z[i]: |Aut| = 16, mass = 1/16 (1 class) *)
      val d13 = NL.freeHermitianLattice (k, conj, diagNf (k, [e1, e3]))
      val () = Expect.eq IntInf.toString ("zi-d13-aut", z 16, fn () => NL.automorphismOrder d13)
      val () = Expect.eq R.toString ("zi-d13-mass", R.make (z 1, z 16), fn () => NL.mass d13)

      (* diag(1, 5) / Z[i]: 2-class Hermitian genus!
         Class 1: diag(1, 5) with |Aut| = 16; Class 2: [[2, 1], [1, 3]] with |Aut| = 8;
         mass = 1/16 + 1/8 = 3/16! *)
      val d15 = NL.freeHermitianLattice (k, conj, diagNf (k, [e1, e5]))
      val c2 = NL.freeHermitianLattice (k, conj, matNf [[e2, e1], [e1, e3]])
      val () = Expect.that ("zi-d15-same-genus", NL.isSameGenus (d15, c2))
      val () = Expect.that ("zi-d15-not-isom", not (Option.isSome (NL.isIsometric (d15, c2))))
      val () = Expect.eq IntInf.toString ("zi-d15-aut", z 16, fn () => NL.automorphismOrder d15)
      val () = Expect.eq IntInf.toString ("zi-c2-aut", z 8, fn () => NL.automorphismOrder c2)
      val () = Expect.eq R.toString ("zi-d15-mass", R.make (z 3, z 16), fn () => NL.mass d15)
      val () =
        case NL.genusRepresentatives NL.defaultNeighborOpts d15 of
          ME.Decided reps =>
            (Expect.eq Int.toString ("zi-d15-gen-count", 2, fn () => List.length reps);
             Expect.eq intInfListStr ("zi-d15-gen-auts", [z 8, z 16], fn () => sortedAutoOrders reps);
             Expect.eq R.toString ("zi-d15-gen-mass", R.make (z 3, z 16), fn () => massSum reps);
             Expect.that ("zi-d15-gen-contains-c2",
               List.exists (fn m => Option.isSome (NL.isIsometric (m, c2))) reps))
        | ME.Undetermined _ => Expect.fail "zi-d15 genusRepresentatives should decide"

      (* Direct pNeighbours test at good inert prime (3) on diag(1, 5) *)
      val pr3 = List.hd (Ideal.primeDec (k, z 3, NONE))
      val nbrs = NL.pNeighbours (d15, pr3)
      val () = Expect.that ("zi-d15-nbrs-nonempty", not (List.null nbrs))
      val () = Expect.that ("zi-d15-nbrs-same-genus",
        List.all (fn m => NL.isSameGenus (d15, m)) nbrs)

      (* Direct pNeighbours test at good split prime (2+i) above 5 on I_3 *)
      val pr5 = List.hd (Ideal.primeDec (k, z 5, NONE))
      val nbrs5 = NL.pNeighbours (i3, pr5)
      val () = Expect.that ("zi-i3-split-nbrs-nonempty", not (List.null nbrs5))
      val () = Expect.that ("zi-i3-split-nbrs-same-genus",
        List.all (fn m => NL.isSameGenus (i3, m)) nbrs5)

      (* Even Hermitian lattice [[2, 1+i], [1-i, 2]] of det 2 over Z[i]: |Aut| = 96, mass = 1/96 *)
      val ev2 = NL.freeHermitianLattice (k, conj, matNf [[e2, onePlusI], [oneMinusI, e2]])
      val () = Expect.eq IntInf.toString ("zi-ev2-aut", z 96, fn () => NL.automorphismOrder ev2)
      val () = Expect.eq R.toString ("zi-ev2-mass", R.make (z 1, z 96), fn () => NL.mass ev2)
    in
      ()
    end

  (* ---- 4. Definite Hermitian lattices over Z[omega] = O_{Q(sqrt(-3))} ---- *)

  fun testHermitianEisenstein () =
    let
      (* omega^2 + omega + 1 = 0 *)
      val k = initNf [1, 1, 1]
      val conj = quadConj (k, 1)
      val e1 = constNf (k, 1)
      val e2 = constNf (k, 2)

      (* I_2 / Z[omega]: |Aut| = 6^2 * 2! = 72, mass = 1/72 *)
      val i2 = NL.freeHermitianLattice (k, conj, idGram (k, 2))
      val () = Expect.that ("zw-i2-def", NL.isDefinite i2)
      val () = Expect.eq IntInf.toString ("zw-i2-aut", z 72, fn () => NL.automorphismOrder i2)
      val () = Expect.eq R.toString ("zw-i2-mass", R.make (z 1, z 72), fn () => NL.mass i2)

      (* I_3 / Z[omega]: |Aut| = 6^3 * 3! = 1296, mass = 1/1296 *)
      val i3 = NL.freeHermitianLattice (k, conj, idGram (k, 3))
      val () = Expect.eq IntInf.toString ("zw-i3-aut", z 1296, fn () => NL.automorphismOrder i3)
      val () = Expect.eq R.toString ("zw-i3-mass", R.make (z 1, z 1296), fn () => NL.mass i3)
      val () =
        case NL.genusRepresentatives NL.defaultNeighborOpts i3 of
          ME.Decided reps =>
            (Expect.eq Int.toString ("zw-i3-gen-count", 1, fn () => List.length reps);
             Expect.eq R.toString ("zw-i3-gen-mass", R.make (z 1, z 1296), fn () => massSum reps))
        | ME.Undetermined _ => Expect.fail "zw-i3 genusRepresentatives should decide"

      (* diag(1, 2) / Z[omega]: |Aut| = 6 * 6 = 36, mass = 1/36 *)
      val d12 = NL.freeHermitianLattice (k, conj, diagNf (k, [e1, e2]))
      val () = Expect.eq IntInf.toString ("zw-d12-aut", z 36, fn () => NL.automorphismOrder d12)
      val () = Expect.eq R.toString ("zw-d12-mass", R.make (z 1, z 36), fn () => NL.mass d12)
    in
      ()
    end

  (* ---- 5. Definite Hermitian lattices over Q(sqrt(-7)) (Klein-quartic unimodular genus!) ---- *)

  fun testHermitianSqrtNeg7 () =
    let
      (* O_E = Z[omega], omega^2 - omega + 2 = 0, omega = (1 + sqrt(-7))/2 *)
      val k = initNf [1, ~1, 2]
      val conj = quadConj (k, ~1)
      val e1 = constNf (k, 1)
      val e2 = constNf (k, 2)
      val w = algNf (k, [0, 1])
      val wBar = conj w

      (* I_2 / Q(sqrt(-7)): |Aut| = 2^2 * 2! = 8, mass = 1/8 *)
      val i2 = NL.freeHermitianLattice (k, conj, idGram (k, 2))
      val () = Expect.eq IntInf.toString ("qneg7-i2-aut", z 8, fn () => NL.automorphismOrder i2)
      val () = Expect.eq R.toString ("qneg7-i2-mass", R.make (z 1, z 8), fn () => NL.mass i2)

      (* Famous 2-class unimodular rank-3 genus over Q(sqrt(-7)):
         Class 1: I_3 with |Aut| = 48;
         Class 2: Klein-quartic lattice K_3 = [[2, 1, 1], [1, 2, w], [1, wBar, 2]] with |Aut| = 336 = 2 * |PSL_2(7)|;
         mass = 1/48 + 1/336 = 1/42! *)
      val i3 = NL.freeHermitianLattice (k, conj, idGram (k, 3))
      val k3 = NL.freeHermitianLattice (k, conj, matNf
        [[e2, e1, e1],
         [e1, e2, w],
         [e1, wBar, e2]])
      val () = Expect.that ("qneg7-k3-def", NL.isDefinite k3)
      val () = Expect.that ("qneg7-k3-unimod", NL.isUnimodular k3)
      val () = Expect.that ("qneg7-k3-same-genus", NL.isSameGenus (i3, k3))
      val () = Expect.that ("qneg7-k3-not-isom-i3", not (Option.isSome (NL.isIsometric (i3, k3))))
      val () = Expect.eq IntInf.toString ("qneg7-i3-aut", z 48, fn () => NL.automorphismOrder i3)
      val () = Expect.eq IntInf.toString ("qneg7-k3-aut", z 336, fn () => NL.automorphismOrder k3)
      val () = Expect.eq R.toString ("qneg7-i3-mass", R.make (z 1, z 42), fn () => NL.mass i3)
      val () = Expect.eq R.toString ("qneg7-k3-mass", R.make (z 1, z 42), fn () => NL.mass k3)
      val () =
        case NL.genusRepresentatives NL.defaultNeighborOpts i3 of
          ME.Decided reps =>
            (Expect.eq Int.toString ("qneg7-i3-gen-count", 2, fn () => List.length reps);
             Expect.eq intInfListStr ("qneg7-i3-gen-auts", [z 48, z 336], fn () => sortedAutoOrders reps);
             Expect.eq R.toString ("qneg7-i3-gen-mass", R.make (z 1, z 42), fn () => massSum reps);
             Expect.that ("qneg7-i3-gen-finds-k3",
               List.exists (fn m =>
                 case NL.isIsometric (m, k3) of
                   SOME u => verifyIsometry (conj, m, k3, u)
                 | NONE => false) reps))
        | ME.Undetermined _ => Expect.fail "qneg7-i3 genusRepresentatives should decide"
    in
      ()
    end

  (* ---- 6. Non-free Dedekind pseudobasis lattice & multi-class genus over Q(sqrt(-5)) ---- *)

  fun testNonFreeSqrtNeg5 () =
    let
      (* O_K = Z[sqrt(-5)], h = 2, P2 = (2, 1 + sqrt(-5)) is non-principal with P2 * conj(P2) = P2^2 = (2) *)
      val k = initNf [1, 0, 5]
      val conj = quadConj (k, 0)
      val pr2 = List.hd (Ideal.primeDec (k, z 2, NONE))
      val p2 = Ideal.fromPrime (k, pr2)
      val ok = Ideal.fromInt (k, z 1)
      val id2 = Ideal.fromInt (k, z 2)
      val e0 = constNf (k, 0)
      val e1 = constNf (k, 1)
      val e2 = constNf (k, 2)
      val sq5 = algNf (k, [0, 1])

      (* Non-free Hermitian lattice L = P2 * e_0 (+) O_K * e_1 with Gram = I_2 *)
      val lNonFree = NL.hermitianLattice {
        nf = k,
        involution = conj,
        gram = idGram (k, 2),
        pseudoBasis = SOME [(p2, vecNf [e1, e0]), (ok, vecNf [e0, e1])]
      }
      val () = Expect.eq Int.toString ("qneg5-nf-rank", 2, fn () => NL.rank lNonFree)
      val () = Expect.that ("qneg5-nf-isFree-false", not (NL.isFree lNonFree))
      val () = Expect.that ("qneg5-nf-steinitz-nonprinc",
        not (Option.isSome (#generator (Bnf.isPrincipal
          (Bnf.certify (Bnf.init {poly = descPoly [1, 0, 5], prec = 128, tech = NONE}),
           NL.steinitzClass lNonFree)))))
      val () = Expect.that ("qneg5-nf-vol-2", NL.volumeIdeal lNonFree = id2)
      val () = Expect.that ("qneg5-nf-integral", NL.isIntegral lNonFree)
      val () = Expect.that ("qneg5-nf-definite", NL.isDefinite lNonFree)
      val () = Expect.eq Int.toString ("qneg5-nf-trace-rank", 4,
        fn () => LatticeExt.rank (NL.traceLattice lNonFree))

      (* Dual lattice of L = P2 (+) O_K is P2^(-1) (+) O_K; double dual is isometric to L *)
      val dL = NL.dualLattice lNonFree
      val () = Expect.that ("qneg5-nf-dual-not-integral", not (NL.isIntegral dL))
      val () = Expect.that ("qneg5-nf-dual-nonfree", not (NL.isFree dL))
      val ddL = NL.dualLattice dL
      val () =
        case NL.isIsometric (lNonFree, ddL) of
          SOME u => Expect.that ("qneg5-nf-dd-isom-valid", verifyIsometry (conj, lNonFree, ddL, u))
        | NONE => Expect.fail "qneg5-nf double dual should be isometric"

      (* Permuted pseudobasis copy must be isometric with exact witness U *)
      val lPerm = NL.hermitianLattice {
        nf = k,
        involution = conj,
        gram = idGram (k, 2),
        pseudoBasis = SOME [(ok, vecNf [e0, e1]), (p2, vecNf [e1, e0])]
      }
      val () =
        case NL.isIsometric (lNonFree, lPerm) of
          SOME u => Expect.that ("qneg5-nf-perm-isom-valid", verifyIsometry (conj, lNonFree, lPerm, u))
        | NONE => Expect.fail "qneg5-nf permuted copy should be isometric"

      (* Automorphism group of P2 (+) O_K with I_2: only diagonal +-1 on each summand => |Aut| = 4 *)
      val agNF = NL.automorphismGroup lNonFree
      val () = Expect.eq IntInf.toString ("qneg5-nf-aut", z 4, fn () => #order agNF)
      val () = Expect.that ("qneg5-nf-gens-valid",
        List.all (fn u => verifyIsometry (conj, lNonFree, lNonFree, u)) (#generators agNF))

      (* Non-isometric free lattice diag(2, 1) of same volume (2) *)
      val lFree21 = NL.freeHermitianLattice (k, conj, diagNf (k, [e2, e1]))
      val () = Expect.that ("qneg5-free21-isFree", NL.isFree lFree21)
      val () = Expect.that ("qneg5-nf-not-isom-free21", not (Option.isSome (NL.isIsometric (lNonFree, lFree21))))

      (* Multi-class unimodular genus I_2 over Z[sqrt(-5)]:
         3 distinct classes, ALL with |Aut| = 8, mass = 1/8 + 1/8 + 1/8 = 3/8:
         Class 1: I_2 = O_K (+) O_K (min norm 1)
         Class 2: m2nd = [[2, sqrt(-5)], [-sqrt(-5), 3]] (indecomposable, min norm 2)
         Class 3: p2p2 = P_2 (+) P_2 with (1/2) I_2 (free since P_2^2 = (2), decomposable, min norm 2) *)
      val i2 = NL.freeHermitianLattice (k, conj, idGram (k, 2))
      val m2nd = NL.freeHermitianLattice (k, conj,
        matNf [[e2, sq5], [Nf.eltSub (k, e0, sq5), constNf (k, 3)]])
      val half = Nf.eltDiv (k, e1, e2)
      val p2p2 = NL.hermitianLattice {
        nf = k,
        involution = conj,
        gram = diagNf (k, [half, half]),
        pseudoBasis = SOME [(p2, vecNf [e1, e0]), (p2, vecNf [e0, e1])]
      }
      val () = Expect.that ("qneg5-p2p2-isFree", NL.isFree p2p2)
      val () = Expect.that ("qneg5-p2p2-unimod", NL.isUnimodular p2p2)
      val () = Expect.that ("qneg5-m2nd-same-genus", NL.isSameGenus (i2, m2nd))
      val () = Expect.that ("qneg5-p2p2-same-genus", NL.isSameGenus (i2, p2p2))
      val () = Expect.that ("qneg5-m2nd-not-isom-i2", not (Option.isSome (NL.isIsometric (i2, m2nd))))
      val () = Expect.that ("qneg5-p2p2-not-isom-i2", not (Option.isSome (NL.isIsometric (i2, p2p2))))
      val () = Expect.that ("qneg5-p2p2-not-isom-m2nd", not (Option.isSome (NL.isIsometric (p2p2, m2nd))))
      val () = Expect.eq IntInf.toString ("qneg5-i2-aut", z 8, fn () => NL.automorphismOrder i2)
      val () = Expect.eq IntInf.toString ("qneg5-m2nd-aut", z 8, fn () => NL.automorphismOrder m2nd)
      val () = Expect.eq IntInf.toString ("qneg5-p2p2-aut", z 8, fn () => NL.automorphismOrder p2p2)
      val () = Expect.eq R.toString ("qneg5-i2-mass", R.make (z 3, z 8), fn () => NL.mass i2)
      val () =
        case NL.genusRepresentatives NL.defaultNeighborOpts i2 of
          ME.Decided reps =>
            (Expect.eq Int.toString ("qneg5-i2-gen-count", 3, fn () => List.length reps);
             Expect.eq intInfListStr ("qneg5-i2-gen-auts", [z 8, z 8, z 8], fn () => sortedAutoOrders reps);
             Expect.eq R.toString ("qneg5-i2-gen-mass", R.make (z 3, z 8), fn () => massSum reps);
             Expect.that ("qneg5-i2-gen-finds-m2nd",
               List.exists (fn m =>
                 case NL.isIsometric (m, m2nd) of
                   SOME u => verifyIsometry (conj, m, m2nd, u)
                 | NONE => false) reps);
             Expect.that ("qneg5-i2-gen-finds-p2p2",
               List.exists (fn m =>
                 case NL.isIsometric (m, p2p2) of
                   SOME u => verifyIsometry (conj, m, p2p2, u)
                 | NONE => false) reps))
        | ME.Undetermined _ => Expect.fail "qneg5-i2 genusRepresentatives should decide"
    in
      ()
    end

  (* ---- 7. Dyadic ramified v_2(D)=3 Hermitian over Q(sqrt(-2)), rank-1, and non-free quadratic over Q(sqrt(10)) ---- *)

  fun testDyadicRamifiedAndNonFreeQuad () =
    let
      (* Hermitian over Q(sqrt(-2)), D = -8 (v_2(D) = 3) *)
      val kNeg2 = initNf [1, 0, 2]
      val conj2 = quadConj (kNeg2, 0)
      val e2 = constNf (kNeg2, 2)
      val m1mSq2 = algNf (kNeg2, [~1, ~1])
      val m1pSq2 = algNf (kNeg2, [~1, 1])

      val i2Neg2 = NL.freeHermitianLattice (kNeg2, conj2, idGram (kNeg2, 2))
      val () = Expect.eq IntInf.toString ("qneg2-i2-aut", z 8, fn () => NL.automorphismOrder i2Neg2)
      val () = Expect.eq R.toString ("qneg2-i2-mass", R.make (z 1, z 8), fn () => NL.mass i2Neg2)

      (* Even Hermitian lattice [[2, -1-sqrt(-2)], [-1+sqrt(-2), 2]], det = 4 - 3 = 1, |Aut| = 48, mass = 1/48 *)
      val evNeg2 = NL.freeHermitianLattice (kNeg2, conj2, matNf [[e2, m1mSq2], [m1pSq2, e2]])
      val () = Expect.that ("qneg2-ev-unimod", NL.isUnimodular evNeg2)
      val () = Expect.eq IntInf.toString ("qneg2-ev-aut", z 48, fn () => NL.automorphismOrder evNeg2)
      val () = Expect.eq R.toString ("qneg2-ev-mass", R.make (z 1, z 48), fn () => NL.mass evNeg2)

      (* Rank-3 I_3 over Q(sqrt(-2)): genusRepresentatives mass-certified *)
      val i3Neg2 = NL.freeHermitianLattice (kNeg2, conj2, idGram (kNeg2, 3))
      val () =
        case NL.genusRepresentatives NL.defaultNeighborOpts i3Neg2 of
          ME.Decided reps =>
            (Expect.that ("qneg2-i3-gen-nonempty", List.length reps >= 1);
             Expect.eq R.toString ("qneg2-i3-gen-mass", NL.mass i3Neg2, fn () => massSum reps))
        | ME.Undetermined _ => Expect.fail "qneg2-i3 genusRepresentatives should decide"

      (* Rank-1 lattices: quadratic over Q(sqrt(5)), Hermitian over Z[i] and Z[omega] *)
      val k5 = initNf [1, ~1, ~1]
      val q1 = NL.freeQuadraticLattice (k5, idGram (k5, 1))
      val () = Expect.eq IntInf.toString ("r1-q5-aut", z 2, fn () => NL.automorphismOrder q1)
      val () = Expect.eq R.toString ("r1-q5-mass", R.make (z 1, z 2), fn () => NL.mass q1)
      val kI = initNf [1, 0, 1]
      val h1I = NL.freeHermitianLattice (kI, quadConj (kI, 0), idGram (kI, 1))
      val () = Expect.eq IntInf.toString ("r1-zi-aut", z 4, fn () => NL.automorphismOrder h1I)
      val () = Expect.eq R.toString ("r1-zi-mass", R.make (z 1, z 4), fn () => NL.mass h1I)
      val kW = initNf [1, 1, 1]
      val h1W = NL.freeHermitianLattice (kW, quadConj (kW, 1), idGram (kW, 1))
      val () = Expect.eq IntInf.toString ("r1-zw-aut", z 6, fn () => NL.automorphismOrder h1W)
      val () = Expect.eq R.toString ("r1-zw-mass", R.make (z 1, z 6), fn () => NL.mass h1W)

      (* Non-free quadratic lattice over real quadratic Q(sqrt(10)) (h = 2, p2 = (2, sqrt(10))) *)
      val k10 = initNf [1, 0, ~10]
      val pr2 = List.hd (Ideal.primeDec (k10, z 2, NONE))
      val p2 = Ideal.fromPrime (k10, pr2)
      val ok10 = Ideal.fromInt (k10, z 1)
      val z10 = constNf (k10, 0)
      val o10 = constNf (k10, 1)
      val lQuadNF = NL.quadraticLattice {
        nf = k10,
        gram = idGram (k10, 2),
        pseudoBasis = SOME [(p2, vecNf [o10, z10]), (ok10, vecNf [z10, o10])]
      }
      val () = Expect.that ("q10-nf-not-free", not (NL.isFree lQuadNF))
      val () = Expect.that ("q10-nf-definite", NL.isDefinite lQuadNF)
      val () = Expect.that ("q10-nf-vol-2", NL.volumeIdeal lQuadNF = Ideal.fromInt (k10, z 2))
      val () = Expect.eq IntInf.toString ("q10-nf-aut", z 4, fn () => NL.automorphismOrder lQuadNF)
      val () = Expect.that ("q10-nf-double-dual",
        Option.isSome (NL.isIsometric (lQuadNF, NL.dualLattice (NL.dualLattice lQuadNF))))
    in
      ()
    end

  (* ---- 8. Budget exhaustion and input validation errors ---- *)

  fun testBudgetAndErrors () =
    let
      val kI = initNf [1, 0, 1]
      val conjI = quadConj (kI, 0)
      val e0 = constNf (kI, 0)
      val e1 = constNf (kI, 1)
      val e5 = constNf (kI, 5)
      val iElt = algNf (kI, [0, 1])

      (* Budget exhaustion on 2-class genus diag(1, 5) / Z[i] *)
      val d15 = NL.freeHermitianLattice (kI, conjI, diagNf (kI, [e1, e5]))
      val tinyOpts = {maxClasses = 1, maxNeighbors = 1, math = MathBudget.strict16MiB}
      val () =
        case NL.genusRepresentatives tinyOpts d15 of
          ME.Undetermined {partial, ...} =>
            Expect.eq Int.toString ("budget-partial-count", 1, fn () => List.length partial)
        | ME.Decided _ => Expect.fail "budget-exhaustion should return Undetermined"

      (* Asymmetric quadratic Gram *)
      val () = Expect.raises ("err-asymmetric-quad", isMathErr ME.Domain, fn () =>
        NL.freeQuadraticLattice (kI, matNf [[e1, e1], [e0, e1]]))

      (* Non-Hermitian Gram *)
      val () = Expect.raises ("err-non-hermitian", isMathErr ME.Domain, fn () =>
        NL.freeHermitianLattice (kI, conjI, matNf [[e1, iElt], [iElt, e1]]))

      (* Trivial involution for Hermitian *)
      val () = Expect.raises ("err-trivial-involution", isMathErr ME.Domain, fn () =>
        NL.freeHermitianLattice (kI, fn x => x, idGram (kI, 2)))

      (* Degenerate Gram *)
      val () = Expect.raises ("err-singular-gram", isMathErr ME.Singular, fn () =>
        NL.freeQuadraticLattice (kI, matNf [[e1, e1], [e1, e1]]))

      (* Non-definite lattice rejects traceLattice and mass *)
      val k5 = initNf [1, ~1, ~1]
      val phi = algNf (k5, [0, 1])
      val indef = NL.freeQuadraticLattice (k5, diagNf (k5, [constNf (k5, 1), phi]))
      val () = Expect.raises ("err-indef-trace", isMathErr ME.Domain, fn () => NL.traceLattice indef)
      val () = Expect.raises ("err-indef-mass", isMathErr ME.Domain, fn () => NL.mass indef)
    in
      ()
    end

  val tests =
    Test.describe "math/nf/nf_lattice"
      [Test.it "quadratic-sqrt5-and-maass-e4" testQuadraticSqrt5,
       Test.it "quadratic-sqrt2" testQuadraticSqrt2,
       Test.it "hermitian-gaussian-zi" testHermitianGaussian,
       Test.it "hermitian-eisenstein-zw" testHermitianEisenstein,
       Test.it "hermitian-sqrt-neg7-klein-k3" testHermitianSqrtNeg7,
       Test.it "nonfree-pseudobasis-sqrt-neg5" testNonFreeSqrtNeg5,
       Test.it "dyadic-ramified-rank1-nonfree-quad" testDyadicRamifiedAndNonFreeQuad,
       Test.it "budget-and-validation-errors" testBudgetAndErrors]
end

structure NfLatticeTestMain =
  Main (struct val name = "math/nf/nf_lattice" val tests = NfLatticeTest.tests end)
val () = NfLatticeTestMain.main ()
