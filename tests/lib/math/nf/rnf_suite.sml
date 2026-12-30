(* libraries: test/unit rational random math/algebra math/nt math/poly math/linalg math/realinf math/nf *)
(* M18 black-box acceptance tests for lib/math/nf Part 4: Rnf. *)

structure RnfSuiteTest =
struct
  structure R = Rational

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun q (n : int, d : int) : R.t = R.make (z n, z d)

  fun vecToList (v : 'a vector) : 'a list =
    List.tabulate (Vector.length v, fn i => Vector.sub (v, i))

  fun intPoly (cs : int list) : IntPoly.t =
    IntPoly.fromCoeffs (Vector.fromList (List.map z cs))

  fun ratPoly (cs : R.t list) : RatPoly.t =
    RatPoly.fromCoeffs (Vector.fromList cs)

  fun ratPolyInt (cs : int list) : RatPoly.t =
    ratPoly (List.map R.fromInt cs)

  fun algInt (k : Nf.t, cs : int list) : Nf.elt =
    Nf.algToBasis (k, ratPolyInt cs)

  fun algRat (k : Nf.t, cs : R.t list) : Nf.elt =
    Nf.algToBasis (k, ratPoly cs)

  fun constNf (k : Nf.t, n : int) : Nf.elt =
    Nf.algToBasis (k, ratPoly [R.fromInt n])

  fun relPolyElts (k : Nf.t, cs : Nf.elt list) : Nf.elt PolyCtx.poly =
    PolyCtx.normalize (#ring (Nf.fieldCtx k)) (Vector.fromList cs)

  fun relPolyInts (k : Nf.t, cs : int list) : Nf.elt PolyCtx.poly =
    relPolyElts (k, List.map (fn c => constNf (k, c)) cs)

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
    (ignore (f ()); Expect.that (label ^ ": did not raise", false))
    handle MathError.Error {kind, msg, ...} =>
      if kind = expected then Expect.that (label, true)
      else Expect.that (label ^ ": expected " ^ mathErrorKindStr expected ^
        ", got " ^ mathErrorKindStr kind ^ " (" ^ msg ^ ")", false)

  fun expectAnyMathError (label : string, kinds : MathError.kind list, f : unit -> 'a) : unit =
    (ignore (f ()); Expect.that (label ^ ": did not raise", false))
    handle MathError.Error {kind, msg, ...} =>
      if List.exists (fn k => k = kind) kinds then Expect.that (label, true)
      else Expect.that (label ^ ": unexpected " ^ mathErrorKindStr kind ^ " (" ^ msg ^ ")", false)

  fun isIntegralElt (x : Nf.elt) : bool =
    List.all (fn c => R.den c = z 1) (vecToList (Nf.toCoords x))

  fun isIntegralIdeal (k : Nf.t, idl : Ideal.t) : bool =
    let
      val (_, den) = Ideal.numDen (k, idl)
    in
      den = Ideal.fromInt (k, z 1)
    end

  (* True iff dSmall | dBig as ideals of O_K, i.e., dBig subset dSmall. *)
  fun idealDivides (k : Nf.t, dSmall : Ideal.t, dBig : Ideal.t) : bool =
    Ideal.add (k, dSmall, dBig) = dSmall andalso
    isIntegralIdeal (k, Ideal.divI (k, dBig, dSmall))

  fun idealProd (k : Nf.t, idls : Ideal.t list) : Ideal.t =
    List.foldl (fn (i, acc) => Ideal.mul (k, acc, i)) (Ideal.fromInt (k, z 1)) idls

  fun idealSum (k : Nf.t, idls : Ideal.t list) : Ideal.t =
    case idls of
      [] => Ideal.fromInt (k, z 0)
    | x :: xs => List.foldl (fn (i, acc) => Ideal.add (k, acc, i)) x xs

  (* Exact determinant of an n x n matrix over K via Gaussian elimination. *)
  fun detNf (k : Nf.t, mat : Nf.elt vector vector) : Nf.elt =
    let
      val n = Vector.length mat
      val a = Array.tabulate (n, fn i =>
        Array.tabulate (n, fn j => Vector.sub (Vector.sub (mat, i), j)))
      fun findPivot (col : int, row : int) : int option =
        if row >= n then NONE
        else if Array.sub (Array.sub (a, row), col) <> Nf.zero k then SOME row
        else findPivot (col, row + 1)
      fun swapRows (r1 : int, r2 : int) : unit =
        let
          val tmp = Array.sub (a, r1)
        in
          Array.update (a, r1, Array.sub (a, r2));
          Array.update (a, r2, tmp)
        end
      fun elim (col : int, sign : int) : Nf.elt =
        if col >= n then
          let
            fun prodDiag (i : int, acc : Nf.elt) : Nf.elt =
              if i >= n then acc
              else prodDiag (i + 1, Nf.eltMul (k, acc, Array.sub (Array.sub (a, i), i)))
            val raw = prodDiag (0, Nf.one k)
          in
            if sign < 0 then Nf.eltSub (k, Nf.zero k, raw) else raw
          end
        else
          case findPivot (col, col) of
            NONE => Nf.zero k
          | SOME p =>
              let
                val s = if p <> col then (swapRows (col, p); ~sign) else sign
                val piv = Array.sub (Array.sub (a, col), col)
                fun elimRow (r : int) : unit =
                  if r >= n then ()
                  else
                    let
                      val factor = Nf.eltDiv (k, Array.sub (Array.sub (a, r), col), piv)
                      fun updCol (c : int) : unit =
                        if c >= n then ()
                        else
                          let
                            val cur = Array.sub (Array.sub (a, r), c)
                            val pval = Array.sub (Array.sub (a, col), c)
                          in
                            Array.update (Array.sub (a, r), c,
                              Nf.eltSub (k, cur, Nf.eltMul (k, factor, pval)));
                            updCol (c + 1)
                          end
                    in
                      updCol col;
                      elimRow (r + 1)
                    end
              in
                elimRow (col + 1);
                elim (col + 1, s)
              end
    in
      elim (0, 1)
    end

  fun pmDetSquare (k : Nf.t, pm : Rnf.pseudo_mat) : Ideal.t =
    let
      val d = detNf (k, #mat pm)
      val idlD = Ideal.hnf (k, [d])
      val prodI = idealProd (k, vecToList (#ideals pm))
    in
      Ideal.mul (k, idlD, prodI)
    end

  fun pmDims (pm : Rnf.pseudo_mat) : int * int * int =
    let
      val rows = Vector.length (#mat pm)
      val cols = if rows = 0 then 0 else Vector.length (Vector.sub (#mat pm, 0))
      val nIdls = Vector.length (#ideals pm)
    in
      (rows, cols, nIdls)
    end

  fun pmIsUpperTriangular (k : Nf.t, pm : Rnf.pseudo_mat) : bool =
    let
      val (rows, cols, nIdls) = pmDims pm
      val zK = Nf.zero k
      fun checkRow i =
        if i >= rows then true
        else
          let
            val row = Vector.sub (#mat pm, i)
            fun checkCol j =
              if j >= i then true
              else Vector.sub (row, j) = zK andalso checkCol (j + 1)
          in
            Vector.length row = cols andalso checkCol 0 andalso checkRow (i + 1)
          end
    in
      rows = cols andalso cols = nIdls andalso checkRow 0
    end

  fun evalRelPolyInAbs (r : Rnf.t, p : Nf.elt PolyCtx.poly, alpha : Rnf.rel_elt) : Nf.elt =
    let
      val absL = Rnf.absNf r
      val alphaAbs = Rnf.eltRelToAbs (r, alpha)
      val d = PolyCtx.degree p
      fun go (i : int, acc : Nf.elt) : Nf.elt =
        if i < 0 then acc
        else
          let
            val ci = Rnf.eltRelToAbs (r, Rnf.eltUp (r, Vector.sub (p, i)))
          in
            go (i - 1, Nf.eltAdd (absL, Nf.eltMul (absL, acc, alphaAbs), ci))
          end
    in
      go (d, Nf.zero absL)
    end

  fun powIntInf (b : IntInf.int, e : int) : IntInf.int =
    IntInf.pow (b, e)

  fun absIntInf (x : IntInf.int) : IntInf.int =
    if x < z 0 then IntInf.~ x else x

  (* Check that SNF ideals form a valid divisibility chain (ascending or descending)
     and preserve the determinant ideal. *)
  fun checkSnfInvariants (label : string, k : Nf.t, pm : Rnf.pseudo_mat,
                          snf : Ideal.t list, expectedDet : Ideal.t) : unit =
    let
      fun allDivideAsc [] = true
        | allDivideAsc [_] = true
        | allDivideAsc (a :: b :: rest) =
            idealDivides (k, a, b) andalso allDivideAsc (b :: rest)
      fun allDivideDesc [] = true
        | allDivideDesc [_] = true
        | allDivideDesc (a :: b :: rest) =
            idealDivides (k, b, a) andalso allDivideDesc (b :: rest)
      val rows = Vector.length (#mat pm)
      val prod = idealProd (k, snf)
    in
      Expect.that (label ^ "-len", List.length snf = rows);
      Expect.that (label ^ "-chain", allDivideAsc snf orelse allDivideDesc snf);
      Expect.that (label ^ "-det-preserved", prod = expectedDet)
    end

  (* ---- Canonical base number fields ---- *)
  val pQ = intPoly [~1, 1]         (* x - 1, d=1, Cl=C_1 *)
  val pQ5 = intPoly [5, 0, 1]       (* x^2 + 5, d=-20, Cl=C_2 *)
  val pQ23 = intPoly [23, 0, 1]     (* x^2 + 23, d=-23, Cl=C_3 *)
  val pQ10 = intPoly [~10, 0, 1]    (* x^2 - 10, d=40, Cl=C_2 *)
  val pQ2 = intPoly [~2, 0, 1]      (* x^2 - 2, d=8, Cl=C_1 *)
  val pQi = intPoly [1, 0, 1]       (* x^2 + 1, d=-4, Cl=C_1 *)
  val pQm3 = intPoly [3, 0, 1]      (* x^2 + 3, d=-3, Cl=C_1 *)

  (* ---- 1. Dedekind pseudo-matrices: nfHnf, nfHnfMod, nfDetInt, nfSnf ---- *)
  fun testPseudoMatrices () =
    let
      val k5 = Nf.init {poly = pQ5, prec = 128, partialMaxOrder = false}
      val k23 = Nf.init {poly = pQ23, prec = 128, partialMaxOrder = false}
      val k10 = Nf.init {poly = pQ10, prec = 128, partialMaxOrder = false}

      val id1_5 = Ideal.fromInt (k5, z 1)
      val id2_5 = Ideal.fromInt (k5, z 2)
      val id3_5 = Ideal.fromInt (k5, z 3)
      val id6_5 = Ideal.fromInt (k5, z 6)

      (* Non-principal prime ideals in Q(sqrt(-5)) *)
      val pr2_5 = List.hd (Ideal.primeDec (k5, z 2, NONE))
      val p2Idl = Ideal.fromPrime (k5, pr2_5)
      val prs3_5 = Ideal.primeDec (k5, z 3, NONE)
      val p3Idl = Ideal.fromPrime (k5, List.hd prs3_5)

      val zero5 = Nf.zero k5
      val one5 = Nf.one k5
      val two5 = constNf (k5, 2)
      val three5 = constNf (k5, 3)
      val six5 = constNf (k5, 6)
      val w5 = algInt (k5, [0, 1])      (* sqrt(-5) *)
      val onePlusW5 = algInt (k5, [1, 1])

      (* 1a. 2x2 pseudo-matrix with non-principal ideals *)
      val pm2a : Rnf.pseudo_mat = {
        mat = Vector.fromList [
          Vector.fromList [two5, onePlusW5],
          Vector.fromList [w5, three5]
        ],
        ideals = Vector.fromList [p2Idl, p3Idl]
      }
      val det2a = pmDetSquare (k5, pm2a)
      val h2a = Rnf.nfHnf (k5, pm2a)
      val h2aIdem = Rnf.nfHnf (k5, h2a)
      val detInt2a = Rnf.nfDetInt (k5, pm2a)
      val hmod2aA = Rnf.nfHnfMod (k5, pm2a, detInt2a)
      val hmod2aB = Rnf.nfHnfMod (k5, pm2a, Ideal.mul (k5, det2a, id6_5))
      val snf2a = Rnf.nfSnf (k5, pm2a)

      (* 1b. 2x3 non-square pseudo-matrix over Q(sqrt(-5)) *)
      val col0 = [two5, one5]
      val col1 = [w5, onePlusW5]
      val col2 = [one5, three5]
      val pm23 : Rnf.pseudo_mat = {
        mat = Vector.fromList [
          Vector.fromList [two5, w5, one5],
          Vector.fromList [one5, onePlusW5, three5]
        ],
        ideals = Vector.fromList [p2Idl, p3Idl, id1_5]
      }
      fun minor2 (cA : Nf.elt list, iA : Ideal.t, cB : Nf.elt list, iB : Ideal.t) : Ideal.t =
        let
          val m = Vector.fromList [
            Vector.fromList [List.nth (cA, 0), List.nth (cB, 0)],
            Vector.fromList [List.nth (cA, 1), List.nth (cB, 1)]
          ]
          val d = Ideal.hnf (k5, [detNf (k5, m)])
        in
          Ideal.mul (k5, d, Ideal.mul (k5, iA, iB))
        end
      val expectedDet23 = idealSum (k5, [
        minor2 (col0, p2Idl, col1, p3Idl),
        minor2 (col0, p2Idl, col2, id1_5),
        minor2 (col1, p3Idl, col2, id1_5)
      ])
      val h23 = Rnf.nfHnf (k5, pm23)
      val detInt23 = Rnf.nfDetInt (k5, pm23)
      val hmod23 = Rnf.nfHnfMod (k5, pm23, detInt23)
      val snf23 = Rnf.nfSnf (k5, pm23)

      (* 1c. Diagonal SNF check diag(2, 6) over Q(sqrt(-5)) *)
      val pmDiag : Rnf.pseudo_mat = {
        mat = Vector.fromList [
          Vector.fromList [two5, zero5],
          Vector.fromList [zero5, six5]
        ],
        ideals = Vector.fromList [id1_5, id1_5]
      }
      val snfDiag = Rnf.nfSnf (k5, pmDiag)

      (* 1d. Unimodular transformation preserves HNF and SNF *)
      (* Multiply columns of pmDiag by [[1, 1+sqrt(-5)], [0, 1]] on the right?
         Row ops preserve HNF/SNF? Column ops over O_K preserve module:
         multiply col1 by (1+sqrt(-5)) and add to col0 -> still generates same module. *)
      val pmSkew : Rnf.pseudo_mat = {
        mat = Vector.fromList [
          Vector.fromList [Nf.eltAdd (k5, two5, Nf.eltMul (k5, zero5, onePlusW5)), zero5],
          Vector.fromList [Nf.eltMul (k5, six5, onePlusW5), six5]
        ],
        ideals = Vector.fromList [id1_5, id1_5]
      }
      val hDiag = Rnf.nfHnf (k5, pmDiag)
      val hSkew = Rnf.nfHnf (k5, pmSkew)
      val snfSkew = Rnf.nfSnf (k5, pmSkew)

      (* 1e. 3x3 pseudo-matrix over Q(sqrt(-23)) (Cl = C_3) *)
      val pr2_23 = List.hd (Ideal.primeDec (k23, z 2, NONE))
      val p2_23 = Ideal.fromPrime (k23, pr2_23)
      val id1_23 = Ideal.fromInt (k23, z 1)
      val w23 = algInt (k23, [0, 1])
      val pm3x3 : Rnf.pseudo_mat = {
        mat = Vector.fromList [
          Vector.fromList [constNf (k23, 2), Nf.one k23, w23],
          Vector.fromList [Nf.zero k23, constNf (k23, 3), Nf.one k23],
          Vector.fromList [Nf.one k23, Nf.zero k23, constNf (k23, 2)]
        ],
        ideals = Vector.fromList [p2_23, id1_23, Ideal.pow (k23, p2_23, z 2)]
      }
      val det3x3 = pmDetSquare (k23, pm3x3)
      val h3x3 = Rnf.nfHnf (k23, pm3x3)
      val detInt3x3 = Rnf.nfDetInt (k23, pm3x3)
      val hmod3x3 = Rnf.nfHnfMod (k23, pm3x3, detInt3x3)
      val snf3x3 = Rnf.nfSnf (k23, pm3x3)

      (* 1f. 2x2 over real quadratic Q(sqrt(10)) (Cl = C_2) *)
      val pr2_10 = List.hd (Ideal.primeDec (k10, z 2, NONE))
      val p2_10 = Ideal.fromPrime (k10, pr2_10)
      val w10 = algInt (k10, [0, 1])
      val pm10 : Rnf.pseudo_mat = {
        mat = Vector.fromList [
          Vector.fromList [w10, Nf.one k10],
          Vector.fromList [constNf (k10, 3), w10]
        ],
        ideals = Vector.fromList [p2_10, Ideal.fromInt (k10, z 1)]
      }
      val det10 = pmDetSquare (k10, pm10)
      val h10 = Rnf.nfHnf (k10, pm10)
      val snf10 = Rnf.nfSnf (k10, pm10)
      (* 1g. Tall rectangular and rank-deficient SNF over Q and Q(sqrt(-23)) *)
      val kQ = Nf.init {poly = pQ, prec = 128, partialMaxOrder = false}
      fun checkTallAndDefSnf (label : string, k : Nf.t) =
        let
          val id0 = Ideal.fromInt (k, z 0)
          val id1 = Ideal.fromInt (k, z 1)
          val pmTall : Rnf.pseudo_mat = {
            mat = Vector.fromList [
              Vector.fromList [Nf.one k, Nf.zero k],
              Vector.fromList [Nf.zero k, Nf.one k],
              Vector.fromList [Nf.zero k, constNf (k, 2)]
            ],
            ideals = Vector.fromList [id1, id1]
          }
          val pmDef : Rnf.pseudo_mat = {
            mat = Vector.fromList [
              Vector.fromList [Nf.one k, constNf (k, 2)],
              Vector.fromList [constNf (k, 2), constNf (k, 4)]
            ],
            ideals = Vector.fromList [id1, id1]
          }
        in
          Expect.that (label ^ "-tall", Rnf.nfSnf (k, pmTall) = [id0, id1, id1]);
          Expect.that (label ^ "-def", Rnf.nfSnf (k, pmDef) = [id0, id1])
        end
    in
      Expect.that ("pm2a-upper-tri", pmIsUpperTriangular (k5, h2a));
      Expect.that ("pm2a-det-eq", pmDetSquare (k5, h2a) = det2a);
      Expect.that ("pm2a-hnf-idemp", h2aIdem = h2a);
      Expect.that ("pm2a-detint-integral", isIntegralIdeal (k5, detInt2a));
      Expect.that ("pm2a-detint-div", idealDivides (k5, det2a, detInt2a));
      Expect.that ("pm2a-hnfmod-a", Rnf.nfHnf (k5, hmod2aA) = h2a);
      Expect.that ("pm2a-hnfmod-b", Rnf.nfHnf (k5, hmod2aB) = h2a);
      checkSnfInvariants ("pm2a-snf", k5, pm2a, snf2a, det2a);

      Expect.that ("pm23-upper-tri", pmIsUpperTriangular (k5, h23));
      Expect.that ("pm23-det-eq", pmDetSquare (k5, h23) = expectedDet23);
      Expect.that ("pm23-detint-div", idealDivides (k5, expectedDet23, detInt23));
      Expect.that ("pm23-hnfmod", Rnf.nfHnf (k5, hmod23) = h23);
      checkSnfInvariants ("pm23-snf", k5, pm23, snf23, expectedDet23);

      Expect.that ("pmdiag-snf-set",
        snfDiag = [id2_5, id6_5] orelse snfDiag = [id6_5, id2_5]);
      Expect.that ("pmskew-hnf-eq", hSkew = hDiag);
      Expect.that ("pmskew-snf-eq", snfSkew = snfDiag);

      Expect.that ("pm3x3-upper-tri", pmIsUpperTriangular (k23, h3x3));
      Expect.that ("pm3x3-det-eq", pmDetSquare (k23, h3x3) = det3x3);
      Expect.that ("pm3x3-detint-div", idealDivides (k23, det3x3, detInt3x3));
      Expect.that ("pm3x3-hnfmod", Rnf.nfHnf (k23, hmod3x3) = h3x3);
      checkSnfInvariants ("pm3x3-snf", k23, pm3x3, snf3x3, det3x3);

      Expect.that ("pm10-upper-tri", pmIsUpperTriangular (k10, h10));
      Expect.that ("pm10-det-eq", pmDetSquare (k10, h10) = det10);
      checkSnfInvariants ("pm10-snf", k10, pm10, snf10, det10);
      checkTallAndDefSnf ("snf-q", kQ);
      checkTallAndDefSnf ("snf-k23", k23)
    end

  (* ---- 2. Relative extensions, Steinitz classes, discriminants, Dedekind ---- *)
  fun testRelativeExtensions () =
    let
      val bnf5 = Bnf.certify (Bnf.init {poly = pQ5, prec = 128, tech = NONE})
      val k5 = Bnf.nf bnf5
      val bnf23 = Bnf.certify (Bnf.init {poly = pQ23, prec = 128, tech = NONE})
      val k23 = Bnf.nf bnf23
      val bnf10 = Bnf.certify (Bnf.init {poly = pQ10, prec = 128, tech = NONE})
      val k10 = Bnf.nf bnf10
      val bnf2 = Bnf.certify (Bnf.init {poly = pQ2, prec = 128, tech = NONE})
      val k2 = Bnf.nf bnf2
      val k3 = Nf.init {poly = pQm3, prec = 128, partialMaxOrder = false}
      val kI = Nf.init {poly = pQi, prec = 128, partialMaxOrder = false}

      fun checkTowerDisc (label : string, r : Rnf.t, relPoly : Nf.elt PolyCtx.poly) =
        let
          val k = Rnf.baseNf r
          val absL = Rnf.absNf r
          val degK = Nf.degree k
          val degRel = PolyCtx.degree relPoly
          val (relDiscIdl, relDiscElt) = Rnf.disc (k, relPoly)
          val nRelDisc = Ideal.norm (k, relDiscIdl)
          val dK = absIntInf (Nf.fieldDisc k)
          val dL = absIntInf (Nf.fieldDisc absL)
          val expectedAbsDisc = IntInf.* (R.num nRelDisc, powIntInf (dK, degRel))
          val eq = Rnf.equation (k, relPoly)
          val nfEq = Nf.init {poly = #absPoly eq, prec = 128, partialMaxOrder = false}
          val pb = Rnf.pseudoBasis r
          val (pbRows, pbCols, pbIdls) = pmDims pb
          val detOrd = Rnf.det (k, relPoly)
        in
          Expect.that (label ^ "-abs-deg", Nf.degree absL = degK * degRel);
          Expect.that (label ^ "-rel-disc-int-norm", R.den nRelDisc = z 1);
          Expect.that (label ^ "-tower-disc", dL = expectedAbsDisc);
          Expect.that (label ^ "-disc-elt-nonzero", relDiscElt <> Nf.zero k);
          Expect.that (label ^ "-eq-deg", IntPoly.degree (#absPoly eq) = degK * degRel);
          Expect.that (label ^ "-eq-isom", not (List.null (Nf.isIsom (absL, nfEq))));
          Expect.that (label ^ "-pb-dims", pbRows = degRel andalso pbCols = degRel andalso pbIdls = degRel);
          Expect.that (label ^ "-pb-det-ideal",
            idealDivides (k, detOrd, Ideal.fromInt (k, z 1)) orelse isIntegralIdeal (k, detOrd));
          Expect.that (label ^ "-pb-upper-tri", pmIsUpperTriangular (k, pb))
        end

      (* 2a. Q(sqrt(-5)) deg-2 HCF: x^2 + 1 (free!) *)
      val pH2 = relPolyInts (k5, [1, 0, 1])
      val rH2 = Rnf.init (k5, pH2)
      val (discH2, _) = Rnf.disc (k5, pH2)
      val (pbH2, stH2) = Rnf.steinitz (bnf5, pH2)
      val basH2 = Rnf.basis (bnf5, pH2)
      val hnfBasH2 = Rnf.hnfBasis (bnf5, pH2)

      (* 2b. Q(sqrt(-5)) / (x^2 - 2): non-free O_L over O_K! *)
      val pNonFree2 = relPolyInts (k5, [~2, 0, 1])
      val rNonFree2 = Rnf.init (k5, pNonFree2)
      val (discNF2, _) = Rnf.disc (k5, pNonFree2)
      val (pbNF2, stNF2) = Rnf.steinitz (bnf5, pNonFree2)
      val isPrincStNF2 = Bnf.isPrincipal (bnf5, stNF2)
      val basNF2 = Rnf.basis (bnf5, pNonFree2)
      val hnfBasNF2 = Rnf.hnfBasis (bnf5, pNonFree2)

      (* 2c. Q(sqrt(-5)) / (x^2 - (2 + y)): also non-free! *)
      val pNonFreeY = relPolyElts (k5, [Nf.eltSub (k5, Nf.zero k5, algInt (k5, [2, 1])), Nf.zero k5, Nf.one k5])
      val rNonFreeY = Rnf.init (k5, pNonFreeY)
      val (_, stNFY) = Rnf.steinitz (bnf5, pNonFreeY)

      (* 2d. Q(sqrt(-23)) deg-3 HCF: x^3 - 3x + y *)
      val y23 = algInt (k23, [0, 1])
      val pH23 = relPolyElts (k23, [y23, constNf (k23, ~3), Nf.zero k23, Nf.one k23])
      val rH23 = Rnf.init (k23, pH23)
      val (discH23, _) = Rnf.disc (k23, pH23)

      (* 2e. Q(sqrt(10)) deg-2 HCF: x^2 - (2y + 7) *)
      val w10 = algInt (k10, [0, 1])
      val twoW10Plus7 = Nf.eltAdd (k10, Nf.eltMul (k10, constNf (k10, 2), w10), constNf (k10, 7))
      val pH10 = relPolyElts (k10, [Nf.eltSub (k10, Nf.zero k10, twoW10Plus7), Nf.zero k10, Nf.one k10])
      val rH10 = Rnf.init (k10, pH10)
      val (discH10, _) = Rnf.disc (k10, pH10)

      (* 2f. Biquadratic Q(sqrt(2), sqrt(3)) / Q(sqrt(2)) *)
      val pBiq = relPolyInts (k2, [~3, 0, 1])
      val rBiq = Rnf.init (k2, pBiq)
      val (discBiq, _) = Rnf.disc (k2, pBiq)

      (* 2g. Quartic tower Q(2^(1/4)) / Q(sqrt(2)): x^2 - y *)
      val w2 = algInt (k2, [0, 1])
      val pQ4 = relPolyElts (k2, [Nf.eltSub (k2, Nf.zero k2, w2), Nf.zero k2, Nf.one k2])
      val rQ4 = Rnf.init (k2, pQ4)

      (* 2h. Cubic over Q(sqrt(-3)): x^3 - 2 *)
      val pCub3 = relPolyInts (k3, [~2, 0, 0, 1])
      val rCub3 = Rnf.init (k3, pCub3)

      (* 2i. Relative Dedekind criterion over Q(sqrt(-5)) *)
      val pr2_5 = List.hd (Ideal.primeDec (k5, z 2, NONE))
      val pr3_5 = List.hd (Ideal.primeDec (k5, z 3, NONE))
      val dedX2M2_P2 = Rnf.dedekind (k5, pNonFree2, pr2_5)
      val dedX2M2_P3 = Rnf.dedekind (k5, pNonFree2, pr3_5)
      val pX2M8 = relPolyInts (k5, [~8, 0, 1])
      val dedX2M8_P2 = Rnf.dedekind (k5, pX2M8, pr2_5)
      val pX2M18 = relPolyInts (k5, [~18, 0, 1])
      val dedX2M18_P3 = Rnf.dedekind (k5, pX2M18, pr3_5)

      (* 2j. Q(i) / (x^2 - 2): relDiscElem square-class regression (8 -> 2, not 4) *)
      val pQiX2M2 = relPolyInts (kI, [~2, 0, 1])
      val rQiX2M2 = Rnf.init (kI, pQiX2M2)
      val (discQiX2M2Idl, discQiX2M2Elem) = Rnf.disc (kI, pQiX2M2)
    in
      Expect.that ("baseNf-disc", Nf.fieldDisc (Rnf.baseNf rH2) = z ~20);
      checkTowerDisc ("k5-hcf", rH2, pH2);
      Expect.that ("k5-hcf-disc1", discH2 = Ideal.fromInt (k5, z 1));
      Expect.that ("k5-hcf-isfree", Rnf.isFree (bnf5, pH2));
      Expect.that ("k5-hcf-steinitz-princ",
        Option.isSome (#generator (Bnf.isPrincipal (bnf5, stH2))));
      Expect.that ("k5-hcf-pb-len", Vector.length (#ideals pbH2) = 2);
      Expect.that ("k5-hcf-basis-some",
        case basH2 of SOME v => Vector.length v = 2 | NONE => false);
      Expect.that ("k5-hcf-hnfbasis-some",
        case hnfBasH2 of SOME v => Vector.length v = 2 | NONE => false);

      checkTowerDisc ("k5-nonfree2", rNonFree2, pNonFree2);
      Expect.that ("k5-nonfree2-disc4", discNF2 = Ideal.fromInt (k5, z 4));
      Expect.that ("k5-nonfree2-notfree", not (Rnf.isFree (bnf5, pNonFree2)));
      Expect.that ("k5-nonfree2-steinitz-nonprinc",
        not (Option.isSome (#generator isPrincStNF2)));
      Expect.that ("k5-nonfree2-pb-steinitz-match",
        not (Option.isSome (#generator (Bnf.isPrincipal (bnf5,
          Ideal.divI (k5, idealProd (k5, vecToList (#ideals pbNF2)),
            Ideal.fromInt (k5, z 1)))))));
      Expect.that ("k5-nonfree2-basis-none", not (Option.isSome basNF2));
      Expect.that ("k5-nonfree2-hnfbasis-none", not (Option.isSome hnfBasNF2));

      checkTowerDisc ("k5-nonfreeY", rNonFreeY, pNonFreeY);
      Expect.that ("k5-nonfreeY-notfree", not (Rnf.isFree (bnf5, pNonFreeY)));
      Expect.that ("k5-nonfreeY-steinitz-nonprinc",
        not (Option.isSome (#generator (Bnf.isPrincipal (bnf5, stNFY)))));

      checkTowerDisc ("k23-hcf", rH23, pH23);
      Expect.that ("k23-hcf-disc1", discH23 = Ideal.fromInt (k23, z 1));
      Expect.that ("k23-hcf-isfree", Rnf.isFree (bnf23, pH23));

      checkTowerDisc ("k10-hcf", rH10, pH10);
      Expect.that ("k10-hcf-disc1", discH10 = Ideal.fromInt (k10, z 1));

      checkTowerDisc ("biq-2-3", rBiq, pBiq);
      Expect.that ("biq-disc-norm36", Ideal.norm (k2, discBiq) = R.fromInt 36);
      Expect.that ("biq-isfree", Rnf.isFree (bnf2, pBiq));

      checkTowerDisc ("q4-2", rQ4, pQ4);
      Expect.that ("q4-abs-disc", absIntInf (Nf.fieldDisc (Rnf.absNf rQ4)) = z 2048);

      checkTowerDisc ("cub-qm3", rCub3, pCub3);

      Expect.that ("ded-x2m2-P2-notmax", not (#isMaximal dedX2M2_P2));
      Expect.that ("ded-x2m2-P2-val4", #valDisc dedX2M2_P2 = 4);
      Expect.that ("ded-x2m2-P3-max", #isMaximal dedX2M2_P3);
      Expect.that ("ded-x2m2-P3-val0", #valDisc dedX2M2_P3 = 0);
      Expect.that ("ded-x2m8-P2-notmax", not (#isMaximal dedX2M8_P2));
      Expect.that ("ded-x2m8-P2-val4", #valDisc dedX2M8_P2 = 4);
      Expect.that ("ded-x2m18-P3-notmax", not (#isMaximal dedX2M18_P3));
      Expect.that ("ded-x2m18-P3-val0", #valDisc dedX2M18_P3 = 0);

      checkTowerDisc ("qi-x2m2", rQiX2M2, pQiX2M2);
      Expect.that ("qi-x2m2-disc-norm16", Ideal.norm (kI, discQiX2M2Idl) = R.fromInt 16);
      Expect.that ("qi-x2m2-disc-elem-2", discQiX2M2Elem = constNf (kI, 2));
      Expect.that ("qi-x2m2-disc-elem-alg-2",
        Nf.basisToAlg (kI, discQiX2M2Elem) = ratPolyInt [2]);
      Expect.that ("qi-x2m2-disc-elem-coords-2",
        vecToList (Nf.toCoords discQiX2M2Elem) = [R.fromInt 2, R.fromInt 0])
    end

  (* ---- 3. Relative elements and ideals: conversions, norms, primeDec, factor ---- *)
  fun testElementsAndIdeals () =
    let
      val k2 = Nf.init {poly = pQ2, prec = 128, partialMaxOrder = false}
      val pBiq = relPolyInts (k2, [~3, 0, 1])
      val rBiq = Rnf.init (k2, pBiq)
      val absBiq = Rnf.absNf rBiq

      val k5 = Nf.init {poly = pQ5, prec = 128, partialMaxOrder = false}
      val pNF = relPolyInts (k5, [~2, 0, 1])
      val rNF = Rnf.init (k5, pNF)
      val absNF = Rnf.absNf rNF

      val k23 = Nf.init {poly = pQ23, prec = 128, partialMaxOrder = false}
      val pH23 = relPolyElts (k23, [algInt (k23, [0, 1]), constNf (k23, ~3), Nf.zero k23, Nf.one k23])
      val rH23 = Rnf.init (k23, pH23)
      val absH23 = Rnf.absNf rH23

      (* Element roundtrips and norm/trace multiplicativity *)
      fun checkElemRoundtrips (label : string, r : Rnf.t, relP : Nf.elt PolyCtx.poly,
                               xAbs : Nf.elt, aBase : Nf.elt) =
        let
          val k = Rnf.baseNf r
          val absL = Rnf.absNf r
          val degRel = PolyCtx.degree relP
          val xRel = Rnf.eltAbsToRel (r, xAbs)
          val xBack = Rnf.eltRelToAbs (r, xRel)
          val xPoly = Rnf.basisToAlg (r, xRel)
          val xRel2 = Rnf.algToBasis (r, xPoly)

          val aUp = Rnf.eltUp (r, aBase)
          val aDown = Rnf.eltDown (r, aUp)
          val nRel = Rnf.eltNorm (r, xRel)
          val tRel = Rnf.eltTrace (r, xRel)
          val nAbsFromRel = Nf.eltNorm (k, nRel)
          val nAbsDirect = Nf.eltNorm (absL, xAbs)
          val tAbsFromRel = Nf.eltTrace (k, tRel)
          val tAbsDirect = Nf.eltTrace (absL, xAbs)

          val cp = Rnf.charPoly (k, relP, xPoly)
          val evalCp = evalRelPolyInAbs (r, cp, xRel)
          val constTerm = Vector.sub (cp, 0)
          val expectedConst =
            if degRel mod 2 = 0 then nRel else Nf.eltSub (k, Nf.zero k, nRel)
          val subLeadTerm = Vector.sub (cp, degRel - 1)
          val expectedSubLead = Nf.eltSub (k, Nf.zero k, tRel)
        in
          Expect.that (label ^ "-abs-rel-abs", xBack = xAbs);
          Expect.that (label ^ "-alg-basis-alg", xRel2 = xRel);
          Expect.that (label ^ "-up-down", aDown = SOME aBase);
          Expect.that (label ^ "-norm-mult", nAbsFromRel = nAbsDirect);
          Expect.that (label ^ "-trace-add", tAbsFromRel = tAbsDirect);
          Expect.that (label ^ "-up-norm",
            Rnf.eltNorm (r, aUp) = Nf.eltPow (k, aBase, z degRel));
          Expect.that (label ^ "-up-trace",
            Rnf.eltTrace (r, aUp) = Nf.eltMul (k, constNf (k, degRel), aBase));
          Expect.that (label ^ "-charpoly-deg", PolyCtx.degree cp = degRel);
          Expect.that (label ^ "-charpoly-monic", Vector.sub (cp, degRel) = Nf.one k);
          Expect.that (label ^ "-charpoly-const", constTerm = expectedConst);
          Expect.that (label ^ "-charpoly-trace", subLeadTerm = expectedSubLead);
          Expect.that (label ^ "-charpoly-annihilates", evalCp = Nf.zero absL)
        end

      val xBiq = Nf.eltAdd (absBiq, Nf.one absBiq, algInt (absBiq, [0, 1, 1]))
      val a2 = algInt (k2, [1, 2])
      val xNF = algRat (absNF, [q (1, 2), q (1, 3), q (0, 1), q (1, 5)])
      val a5 = algInt (k5, [2, ~1])
      val xH23 = algInt (absH23, [1, ~1, 2, 0, 1])
      val a23 = algInt (k23, [3, 1])

      (* eltDown on element outside K must return NONE *)
      val yGenRel = Rnf.algToBasis (rBiq, relPolyInts (k2, [0, 1]))

      (* Ideal conversions, norm multiplicativity, primeDec, factor, twoElt *)
      fun checkIdealSuite (label : string, r : Rnf.t, degRel : int,
                           absIdl1 : Ideal.t, absIdl2 : Ideal.t,
                           baseIdl : Ideal.t, prK : Nf.prime_ideal) =
        let
          val k = Rnf.baseNf r
          val absL = Rnf.absNf r
          val rIdl1 = Rnf.idealAbsToRel (r, absIdl1)
          val rIdl2 = Rnf.idealAbsToRel (r, absIdl2)
          val back1 = Rnf.idealRelToAbs (r, rIdl1)
          val rHnf1 = Rnf.idealHnf (r, rIdl1)

          val rUp = Rnf.idealUp (r, baseIdl)
          val downUp = Rnf.idealDown (r, rUp)
          val normRelUp = Rnf.idealNormRel (r, rUp)

          val rProd = Rnf.idealMul (r, rIdl1, rIdl2)
          val absProdExpected = Ideal.mul (absL, absIdl1, absIdl2)

          val nAbs1 = Rnf.idealNormAbs (r, rIdl1)
          val nRel1 = Rnf.idealNormRel (r, rIdl1)
          val nKofRel = Ideal.norm (k, nRel1)

          val pdec = Rnf.idealPrimeDec (r, prK)
          val efSum = List.foldl (fn ((_, e, f), acc) => acc + e * f) 0 pdec
          val prKUpAbs = Rnf.idealRelToAbs (r, Rnf.idealUp (r, Ideal.fromPrime (k, prK)))
          val prKProd = List.foldl (fn ((prL, e, _), acc) =>
            Ideal.mul (absL, acc, Ideal.pow (absL, Ideal.fromPrime (absL, prL), z e)))
            (Ideal.fromInt (absL, z 1)) pdec

          val fac1 = Rnf.idealFactor (r, rIdl1)
          val facBack1 = List.foldl (fn ((prL, e), acc) =>
            Ideal.mul (absL, acc, Ideal.pow (absL, Ideal.fromPrime (absL, prL), z e)))
            (Ideal.fromInt (absL, z 1)) fac1

          val (g1, g2) = Rnf.idealTwoElt (r, rIdl1)
          val twoEltIdl = Ideal.fromTwoElt (absL, Rnf.eltRelToAbs (r, g1), Rnf.eltRelToAbs (r, g2))
        in
          Expect.that (label ^ "-idl-abs-rel-abs", back1 = absIdl1);
          Expect.that (label ^ "-idl-hnf-idemp", Rnf.idealHnf (r, rHnf1) = rHnf1);
          Expect.that (label ^ "-idl-hnf-abs", Rnf.idealRelToAbs (r, rHnf1) = absIdl1);
          Expect.that (label ^ "-idl-up-down", downUp = baseIdl);
          Expect.that (label ^ "-idl-up-normrel",
            normRelUp = Ideal.pow (k, baseIdl, z degRel));
          Expect.that (label ^ "-idl-mul", Rnf.idealRelToAbs (r, rProd) = absProdExpected);
          Expect.that (label ^ "-idl-normabs", nAbs1 = Ideal.norm (absL, absIdl1));
          Expect.that (label ^ "-idl-norm-mult", nAbs1 = nKofRel);
          Expect.that (label ^ "-primedec-ef", efSum = degRel);
          Expect.that (label ^ "-primedec-prod", prKProd = prKUpAbs);
          Expect.that (label ^ "-factor-prod", facBack1 = absIdl1);
          Expect.that (label ^ "-twoelt", twoEltIdl = absIdl1)
        end

      val pr2_K2 = List.hd (Ideal.primeDec (k2, z 2, NONE))
      val pr3_K2 = List.hd (Ideal.primeDec (k2, z 3, NONE))
      val pr7_K2 = List.hd (Ideal.primeDec (k2, z 7, NONE))
      val absI1Biq = Ideal.fromPrime (absBiq, List.hd (Ideal.primeDec (absBiq, z 5, NONE)))
      val absI2Biq = Ideal.fromPrime (absBiq, List.hd (Ideal.primeDec (absBiq, z 7, NONE)))

      val pr2_K5 = List.hd (Ideal.primeDec (k5, z 2, NONE))
      val pr3_K5 = List.hd (Ideal.primeDec (k5, z 3, NONE))
      val absI1NF = Ideal.fromPrime (absNF, List.hd (Ideal.primeDec (absNF, z 3, NONE)))
      val absI2NF = Ideal.fromPrime (absNF, List.hd (Ideal.primeDec (absNF, z 5, NONE)))

      val pdecBiq2 = Rnf.idealPrimeDec (rBiq, pr2_K2)
      val pdecBiq3 = Rnf.idealPrimeDec (rBiq, pr3_K2)
      val pdecBiq7 = Rnf.idealPrimeDec (rBiq, pr7_K2)
    in
      checkElemRoundtrips ("elem-biq", rBiq, pBiq, xBiq, a2);
      checkElemRoundtrips ("elem-nonfree", rNF, pNF, xNF, a5);
      checkElemRoundtrips ("elem-h23", rH23, pH23, xH23, a23);
      Expect.that ("elem-down-none", not (Option.isSome (Rnf.eltDown (rBiq, yGenRel))));

      checkIdealSuite ("idl-biq", rBiq, 2, absI1Biq, absI2Biq,
        Ideal.fromPrime (k2, pr7_K2), pr3_K2);
      checkIdealSuite ("idl-nonfree", rNF, 2, absI1NF, absI2NF,
        Ideal.fromPrime (k5, pr2_K5), pr3_K5);
      Expect.that ("primedec-biq-2-ram",
        List.length pdecBiq2 = 1 andalso #2 (List.hd pdecBiq2) = 2);
      Expect.that ("primedec-biq-3-ram",
        List.length pdecBiq3 = 1 andalso #2 (List.hd pdecBiq3) = 2);
      Expect.that ("primedec-biq-7-inert",
        List.length pdecBiq7 = 1 andalso #3 (List.hd pdecBiq7) = 2)
    end

  (* ---- 4. Class field theory, Kummer, norm equations, and reduction ---- *)
  fun testClassFieldGaloisAndReduction () =
    let
      val bnf5 = Bnf.certify (Bnf.init {poly = pQ5, prec = 128, tech = NONE})
      val k5 = Bnf.nf bnf5
      val bnf23 = Bnf.certify (Bnf.init {poly = pQ23, prec = 128, tech = NONE})
      val k23 = Bnf.nf bnf23
      val bnf10 = Bnf.certify (Bnf.init {poly = pQ10, prec = 128, tech = NONE})
      val k10 = Bnf.nf bnf10
      val k2 = Nf.init {poly = pQ2, prec = 128, partialMaxOrder = false}
      val ki = Nf.init {poly = pQi, prec = 128, partialMaxOrder = false}
      val k3 = Nf.init {poly = pQm3, prec = 128, partialMaxOrder = false}
      val kI = Nf.init {poly = pQi, prec = 128, partialMaxOrder = false}

      (* Abelianity tests *)
      val pH2 = relPolyInts (k5, [1, 0, 1])
      val pCyc3 = relPolyInts (k5, [~1, ~3, 0, 1])         (* x^3 - 3x - 1: cyclic over Q & K5 *)
      val pNonAbCub = relPolyInts (k5, [~2, 0, 0, 1])      (* x^3 - 2 over Q(sqrt(-5)): S_3 *)
      val pNonAbCub2 = relPolyInts (k5, [1, 1, 0, 1])      (* x^3 + x + 1 over Q(sqrt(-5)): S_3 *)
      val pK3Cub = relPolyInts (k3, [~2, 0, 0, 1])         (* x^3 - 2 over Q(sqrt(-3)): C_3 *)

      (* Kummer: Q(sqrt(-5)) deg-2 Hilbert class field *)
      val mod1_5 : Ideal.modulus = (Ideal.fromInt (k5, z 1), Vector.fromList [])
      val cl5 = #group (Bnf.classGroup bnf5)
      val subgs5 = AbelianGroup.subgroupList {bound = SOME (z 2), exactIndex = true} cl5
      val subg5 = List.hd subgs5
      val kumPoly5 = Rnf.kummer (bnf5, mod1_5, subg5)
      val rKum5 = Rnf.init (k5, kumPoly5)
      val rH2 = Rnf.init (k5, pH2)
      val condH2 = Rnf.conductor (bnf5, pH2)
      val ngH2 = Rnf.normGroup (bnf5, mod1_5, pH2)

      (* Kummer: Q(sqrt(-23)) deg-3 Hilbert class field *)
      val mod1_23 : Ideal.modulus = (Ideal.fromInt (k23, z 1), Vector.fromList [])
      val cl23 = #group (Bnf.classGroup bnf23)
      val subgs23 = AbelianGroup.subgroupList {bound = SOME (z 3), exactIndex = true} cl23
      val subg23 = List.hd subgs23
      val kumPoly23 = Rnf.kummer (bnf23, mod1_23, subg23)
      val rKum23 = Rnf.init (k23, kumPoly23)
      val pH23 = relPolyElts (k23, [algInt (k23, [0, 1]), constNf (k23, ~3), Nf.zero k23, Nf.one k23])
      val rH23 = Rnf.init (k23, pH23)
      val condKum23 = Rnf.conductor (bnf23, kumPoly23)
      val ngH23 = Rnf.normGroup (bnf23, mod1_23, pH23)

      (* Kummer: Q(sqrt(10)) deg-2 Hilbert class field (real quadratic, false arch mask) *)
      val mod1_10 : Ideal.modulus = (Ideal.fromInt (k10, z 1), Vector.fromList [false, false])
      val cl10 = #group (Bnf.classGroup bnf10)
      val subgs10 = AbelianGroup.subgroupList {bound = SOME (z 2), exactIndex = true} cl10
      val subg10 = List.hd subgs10
      val kumPoly10 = Rnf.kummer (bnf10, mod1_10, subg10)
      val rKum10 = Rnf.init (k10, kumPoly10)
      val condKum10 = Rnf.conductor (bnf10, kumPoly10)

      (* Ray class field conductor + Kummer roundtrip: x^3 - 3x - 1 over Q(sqrt(-5)) *)
      val condCyc3 = Rnf.conductor (bnf5, pCyc3)

      (* isLocalCyclo: Q(zeta_8)/Q(i) is locally cyclotomic; Q(i,sqrt(3))/Q(i) is not *)
      val rZ8 = Rnf.init (ki, relPolyInts (ki, [~2, 0, 1]))
      val rI3 = Rnf.init (ki, relPolyInts (ki, [~3, 0, 1]))

      (* Relative norm equations over Q(zeta_8) / Q(i) *)
      val nCtxProve = Rnf.isNormInit (ki, relPolyInts (ki, [~2, 0, 1]), true)
      val nCtxFast = Rnf.isNormInit (ki, relPolyInts (ki, [~2, 0, 1]), false)
      val x1 = algInt (ki, [1, 1])      (* 1 + i: norm *)
      val x2 = constNf (ki, 2)         (* 2: norm *)
      val x3 = constNf (ki, 3)         (* 3: norm *)
      val xBad = algInt (ki, [1, 2])    (* 1 + 2i: NOT a norm *)

      fun checkNormSol (label : string, ctx : Rnf.norm_ctx, x : Nf.elt, expectNorm : bool) =
        let
          val (sol, obs) = Rnf.isNorm (ctx, x)
          val prod = Nf.eltMul (ki, Rnf.eltNorm (rZ8, sol), obs)
        in
          Expect.that (label ^ "-eq", prod = x);
          if expectNorm then
            Expect.that (label ^ "-obs-one", obs = Nf.one ki)
          else
            Expect.that (label ^ "-obs-nonone", obs <> Nf.one ki)
        end

      (* Polynomial reduction: shifted (y + sqrt(2) + 1)^2 - 3 over Q(sqrt(2)) *)
      val w2 = algInt (k2, [0, 1])
      val s = Nf.eltAdd (k2, Nf.one k2, w2)
      val twoS = Nf.eltMul (k2, constNf (k2, 2), s)
      val pBiq = relPolyInts (k2, [~3, 0, 1])
      val rBiq = Rnf.init (k2, pBiq)
      val pShifted = relPolyElts (k2, [
        Nf.eltSub (k2, Nf.eltMul (k2, s, s), constNf (k2, 3)),
        twoS,
        Nf.one k2
      ])
      val rShifted = Rnf.init (k2, pShifted)
      val redList = Rnf.polRed (k2, pShifted)
      val redAbs = Rnf.polRedAbs (k2, pShifted)
      val redBest = Rnf.polRedBest (k2, pShifted)
      val rRedAbs = Rnf.init (k2, redAbs)
      val rRedBest = Rnf.init (k2, redBest)

      (* lllGram on T_2 matrix and identity *)
      val t2Biq = Nf.t2Matrix (Rnf.absNf rBiq)
      val pmLllT2 = Rnf.lllGram (k2, pBiq, t2Biq)
      val pmLllId = Rnf.lllGram (k2, pBiq, BallLinAlg.realIdentity 4)

      (* Regression: index-divisor normGroup/conductor and Kummer over Q *)
      val bnfQ = Bnf.certify (Bnf.init {poly = pQ, prec = 128, tech = NONE})
      val kQ = Bnf.nf bnfQ
      val pQm3Rel = relPolyInts (kQ, [3, 0, 1])
      val pQ5Rel = relPolyInts (kQ, [~5, 0, 1])
      val mod3True : Ideal.modulus = (Ideal.fromInt (kQ, z 3), Vector.fromList [true])
      val mod15False : Ideal.modulus = (Ideal.fromInt (kQ, z 15), Vector.fromList [false])
      val ngQm3 = Rnf.normGroup (bnfQ, mod3True, pQm3Rel)
      val condQm3 = Rnf.conductor (bnfQ, pQm3Rel)
      val ngQ5 = Rnf.normGroup (bnfQ, mod15False, pQ5Rel)
      val condQ5 = Rnf.conductor (bnfQ, pQ5Rel)

      val mod7False : Ideal.modulus = (Ideal.fromInt (kQ, z 7), Vector.fromList [false])
      val grp7 = Ideal.bidGroup (Ideal.star (kQ, mod7False))
      val sub3Q = List.hd (AbelianGroup.subgroupList {bound = SOME (z 3), exactIndex = true} grp7)
      val kum7 = Rnf.kummer (bnfQ, mod7False, sub3Q)
      val rKum7 = Rnf.init (kQ, kum7)
      val nfCos7 = Nf.init {poly = intPoly [~1, ~2, 1, 1], prec = 128, partialMaxOrder = false}
    in
      Expect.that ("isab-h2", Rnf.isAbelian (k5, pH2));
      Expect.that ("isab-cyc3", Rnf.isAbelian (k5, pCyc3));
      Expect.that ("isab-k3cub", Rnf.isAbelian (k3, pK3Cub));
      Expect.that ("isab-nonab1", not (Rnf.isAbelian (k5, pNonAbCub)));
      Expect.that ("isab-nonab2", not (Rnf.isAbelian (k5, pNonAbCub2)));
      Expect.that ("cond-nonab-none", not (Option.isSome (Rnf.conductor (bnf5, pNonAbCub))));

      Expect.that ("kum5-deg", PolyCtx.degree kumPoly5 = 2);
      Expect.that ("kum5-disc1", #1 (Rnf.disc (k5, kumPoly5)) = Ideal.fromInt (k5, z 1));
      Expect.that ("kum5-isom-h2", not (List.null (Nf.isIsom (Rnf.absNf rKum5, Rnf.absNf rH2))));
      Expect.that ("cond-h2-some",
        case condH2 of
          SOME {modulus = (m, _), normSubgroup} =>
            Ideal.norm (k5, m) = R.fromInt 1 andalso #index normSubgroup = SOME (z 2)
        | NONE => false);
      Expect.that ("ng-h2-idx2", #index ngH2 = SOME (z 2));

      Expect.that ("kum23-deg", PolyCtx.degree kumPoly23 = 3);
      Expect.that ("kum23-disc1", #1 (Rnf.disc (k23, kumPoly23)) = Ideal.fromInt (k23, z 1));
      Expect.that ("kum23-isom-h23",
        not (List.null (Nf.isIsom (Rnf.absNf rKum23, Rnf.absNf rH23))));
      Expect.that ("kum23-cond",
        case condKum23 of
          SOME {modulus = (m, _), normSubgroup} =>
            Ideal.norm (k23, m) = R.fromInt 1 andalso #index normSubgroup = SOME (z 3)
        | NONE => false);
      Expect.that ("ng-h23-idx3", #index ngH23 = SOME (z 3));

      Expect.that ("kum10-deg", PolyCtx.degree kumPoly10 = 2);
      Expect.that ("kum10-disc1", #1 (Rnf.disc (k10, kumPoly10)) = Ideal.fromInt (k10, z 1));
      Expect.that ("kum10-cond",
        case condKum10 of
          SOME {modulus = (m, _), normSubgroup} =>
            Ideal.norm (k10, m) = R.fromInt 1 andalso #index normSubgroup = SOME (z 2)
        | NONE => false);

      Expect.that ("cond-cyc3-roundtrip",
        case condCyc3 of
          SOME {modulus, normSubgroup} =>
            let
              val kp = Rnf.kummer (bnf5, modulus, normSubgroup)
              val rKp = Rnf.init (k5, kp)
            in
              PolyCtx.degree kp = 3 andalso
              not (List.null (Nf.isIsom (Rnf.absNf rKp, Rnf.absNf (Rnf.init (k5, pCyc3)))))
            end
        | NONE => false);

      Expect.that ("localcyclo-z8", Rnf.isLocalCyclo rZ8);
      Expect.that ("localcyclo-i3", not (Rnf.isLocalCyclo rI3));
      Expect.that ("localcyclo-h2", not (Rnf.isLocalCyclo rH2));

      checkNormSol ("norm-prove-1pi", nCtxProve, x1, true);
      checkNormSol ("norm-prove-2", nCtxProve, x2, true);
      checkNormSol ("norm-prove-3", nCtxProve, x3, true);
      checkNormSol ("norm-prove-bad", nCtxProve, xBad, false);
      checkNormSol ("norm-fast-1pi", nCtxFast, x1, true);
      checkNormSol ("norm-fast-bad", nCtxFast, xBad, false);

      Expect.that ("polred-nonempty", not (List.null redList));
      Expect.that ("polredabs-deg", PolyCtx.degree redAbs = 2);
      Expect.that ("polredabs-isom",
        not (List.null (Nf.isIsom (Rnf.absNf rRedAbs, Rnf.absNf rShifted))));
      Expect.that ("polredbest-deg", PolyCtx.degree redBest = 2);
      Expect.that ("polredbest-isom",
        not (List.null (Nf.isIsom (Rnf.absNf rRedBest, Rnf.absNf rShifted))));
      Expect.that ("shifted-isom-biq",
        not (List.null (Nf.isIsom (Rnf.absNf rShifted, Rnf.absNf rBiq))));

      Expect.that ("lllgram-t2-dims", pmDims pmLllT2 = (2, 2, 2));
      Expect.that ("lllgram-id-dims", pmDims pmLllId = (2, 2, 2));

      Expect.that ("ng-q-m3-idx2", #index ngQm3 = SOME (z 2));
      Expect.that ("cond-q-m3",
        case condQm3 of
          SOME {modulus = (m, mask), normSubgroup} =>
            m = Ideal.fromInt (kQ, z 3) andalso
            vecToList mask = [true] andalso
            #index normSubgroup = SOME (z 2)
        | NONE => false);
      Expect.that ("ng-q-5-idx2", #index ngQ5 = SOME (z 2));
      Expect.that ("cond-q-5",
        case condQ5 of
          SOME {modulus = (m, mask), normSubgroup} =>
            m = Ideal.fromInt (kQ, z 5) andalso
            vecToList mask = [false] andalso
            #index normSubgroup = SOME (z 2)
        | NONE => false);
      Expect.that ("kum7-deg3", PolyCtx.degree kum7 = 3);
      Expect.that ("kum7-integral", List.all isIntegralElt (vecToList kum7));
      Expect.that ("kum7-disc49", Nf.fieldDisc (Rnf.absNf rKum7) = z 49);
      Expect.that ("kum7-isom-cos2pi7",
        not (List.null (Nf.isIsom (Rnf.absNf rKum7, nfCos7))))
    end

  (* ---- 5. Domain and boundary error tests ---- *)
  fun testErrors () =
    let
      val bnf5 = Bnf.certify (Bnf.init {poly = pQ5, prec = 128, tech = NONE})
      val k5 = Bnf.nf bnf5
      val k2 = Nf.init {poly = pQ2, prec = 128, partialMaxOrder = false}
      val id1 = Ideal.fromInt (k5, z 1)

      val pmMismatch : Rnf.pseudo_mat = {
        mat = Vector.fromList [Vector.fromList [Nf.one k5, Nf.zero k5]],
        ideals = Vector.fromList [id1]
      }
      val pmRagged : Rnf.pseudo_mat = {
        mat = Vector.fromList [
          Vector.fromList [Nf.one k5, Nf.zero k5],
          Vector.fromList [Nf.zero k5]
        ],
        ideals = Vector.fromList [id1, id1]
      }
      val badMod : Ideal.modulus = (id1, Vector.fromList [false])
      val trivialSubg : AbelianGroup.subgroup = {
        index = SOME (z 1),
        hnfRows = Vector.fromList [Vector.fromList [z 1]]
      }
    in
      expectAnyMathError ("err-init-deg0", [MathError.Domain, MathError.NotIrreducible],
        fn () => Rnf.init (k2, relPolyInts (k2, [5])));
      expectAnyMathError ("err-init-reducible", [MathError.Domain, MathError.NotIrreducible],
        fn () => Rnf.init (k2, relPolyInts (k2, [~2, 0, 1])));
      expectAnyMathError ("err-hnf-mismatch", [MathError.DimensionMismatch, MathError.Domain],
        fn () => Rnf.nfHnf (k5, pmMismatch));
      expectAnyMathError ("err-hnfmod-mismatch", [MathError.DimensionMismatch, MathError.Domain],
        fn () => Rnf.nfHnfMod (k5, pmMismatch, id1));
      expectAnyMathError ("err-detint-mismatch", [MathError.DimensionMismatch, MathError.Domain],
        fn () => Rnf.nfDetInt (k5, pmMismatch));
      expectAnyMathError ("err-snf-mismatch", [MathError.DimensionMismatch, MathError.Domain],
        fn () => Rnf.nfSnf (k5, pmMismatch));
      expectAnyMathError ("err-hnf-ragged", [MathError.DimensionMismatch, MathError.Domain],
        fn () => Rnf.nfHnf (k5, pmRagged));
      expectAnyMathError ("err-kummer-badmod", [MathError.DimensionMismatch, MathError.Domain],
        fn () => Rnf.kummer (bnf5, badMod, trivialSubg));
      expectAnyMathError ("err-kummer-nonprime-idx", [MathError.Domain],
        fn () => Rnf.kummer (bnf5, (id1, Vector.fromList []), trivialSubg))
    end

  (* ---- 6. Audit regression tests (dedekind, nfHnfMod, equation, idealMul, normGroup, isNorm) ---- *)
  fun testAuditRegressions () =
    let
      val kQ = Nf.init {poly = intPoly [0, 1], prec = 128, partialMaxOrder = false}
      val bnfQ = Bnf.certify (Bnf.init {poly = intPoly [0, 1], prec = 128, tech = NONE})
      val k2 = Nf.init {poly = intPoly [~2, 0, 1], prec = 128, partialMaxOrder = false}
      val k5 = Nf.init {poly = intPoly [5, 0, 1], prec = 128, partialMaxOrder = false}
      val kI = Nf.init {poly = intPoly [1, 0, 1], prec = 128, partialMaxOrder = false}

      (* 6A. Rnf.dedekind on ramified maximal & non-maximal equation orders *)
      val prQ2 = List.hd (Ideal.primeDec (kQ, z 2, NONE))
      val dQMax = Rnf.dedekind (kQ, relPolyInts (kQ, [~2, 0, 1]), prQ2)
      val dQNonMax = Rnf.dedekind (kQ, relPolyInts (kQ, [~8, 0, 1]), prQ2)
      val pr2_2 = List.hd (Ideal.primeDec (k2, z 2, NONE))
      val sqrt2 = algInt (k2, [0, 1])
      val negSqrt2 = Nf.eltSub (k2, Nf.zero k2, sqrt2)
      val neg2Sqrt2 = Nf.eltMul (k2, constNf (k2, ~2), sqrt2)
      val dK2Max = Rnf.dedekind (k2, relPolyElts (k2, [negSqrt2, Nf.zero k2, Nf.one k2]), pr2_2)
      val dK2NonMax = Rnf.dedekind (k2, relPolyElts (k2, [neg2Sqrt2, Nf.zero k2, Nf.one k2]), pr2_2)
      val pr5_3 = List.hd (Ideal.primeDec (k5, z 3, NONE))
      val dK5Max = Rnf.dedekind (k5, relPolyInts (k5, [~3, 0, 1]), pr5_3)

      (* 6B. Rnf.nfHnfMod batching regression when m > r + 4 *)
      val id5_1 = Ideal.fromInt (k5, z 1)
      val c2 = constNf (k5, 2)
      val c3 = constNf (k5, 3)
      val pmBatch : Rnf.pseudo_mat = {
        mat = Vector.fromList [Vector.fromList [c2, c2, c2, c2, c2, c2, c3]],
        ideals = Vector.tabulate (7, fn _ => id5_1)
      }
      val hBatch = Rnf.nfHnfMod (k5, pmBatch, id5_1)

      (* 6C. Rnf.idealMul on un-normalized 1-column relative ideal *)
      val rBiq = Rnf.init (k2, relPolyInts (k2, [~3, 0, 1]))
      val oneCol2 : Rnf.rel_ideal = {
        mat = Vector.fromList [
          Vector.fromList [constNf (k2, 2)],
          Vector.fromList [Nf.zero k2]
        ],
        ideals = Vector.fromList [Ideal.fromInt (k2, z 1)]
      }
      val mulOneCol = Rnf.idealMul (rBiq, oneCol2, oneCol2)
      val expUp4 = Rnf.idealUp (rBiq, Ideal.fromInt (k2, z 4))

      (* 6D. Rnf.conductor on fractional relPoly whose denominator 3 cancels from disc = 5 *)
      val pFrac = relPolyElts (kQ, [
        algRat (kQ, [q (~11, 9)]),
        algRat (kQ, [q (1, 3)]),
        Nf.one kQ
      ])
      val condFrac = Rnf.conductor (bnfQ, pFrac)

      (* 6E. Rnf.isNorm on (1+2i)/(1-2i) whose Q-norm is 1 (split primes above 5 cancel in norm;
             prove = false ensures 5 is not in basePrimes, directly exercising Ideal.numDen extraction) *)
      val xSplit = Nf.eltDiv (kI, algInt (kI, [1, 2]), algInt (kI, [1, ~2]))
      val pI6 = relPolyInts (kI, [~6, 0, 1])
      val pI2 = relPolyInts (kI, [~2, 0, 1])
      val rI6 = Rnf.init (kI, pI6)
      val rI2 = Rnf.init (kI, pI2)
      val ctxI6 = Rnf.isNormInit (kI, pI6, false)
      val ctxI2 = Rnf.isNormInit (kI, pI2, false)
      val (yI6, qI6) = Rnf.isNorm (ctxI6, xSplit)
      val (yI2, qI2) = Rnf.isNorm (ctxI2, xSplit)
    in
      Expect.that ("audit-dedekind-Q-x2-2-maximal", #isMaximal dQMax);
      Expect.that ("audit-dedekind-Q-x2-8-nonmaximal", not (#isMaximal dQNonMax));
      Expect.that ("audit-dedekind-Qsqrt2-eisenstein-maximal", #isMaximal dK2Max);
      Expect.that ("audit-dedekind-Qsqrt2-2sqrt2-nonmaximal", not (#isMaximal dK2NonMax));
      Expect.that ("audit-dedekind-Qsqrt-5-split3-maximal", #isMaximal dK5Max);

      Expect.that ("audit-nfHnfMod-batch-preserves-gcd1",
        Vector.length (#ideals hBatch) = 1 andalso
        Vector.sub (#ideals hBatch, 0) = id5_1);

      Expect.that ("audit-idealMul-1col-closes-under-OL",
        Vector.length (#ideals mulOneCol) = 2 andalso
        #ideals mulOneCol = #ideals expUp4);

      Expect.that ("audit-conductor-frac-poly-den3",
        case condFrac of
          SOME {modulus = (m, mask), normSubgroup} =>
            m = Ideal.fromInt (kQ, z 5) andalso
            vecToList mask = [false] andalso
            #index normSubgroup = SOME (z 2)
        | NONE => false);

      Expect.that ("audit-isNorm-split-cancel-is-norm",
        qI6 = Nf.one kI andalso Rnf.eltNorm (rI6, yI6) = xSplit);
      Expect.that ("audit-isNorm-split-cancel-non-norm-identity",
        qI2 <> Nf.one kI andalso
        Nf.eltMul (kI, Rnf.eltNorm (rI2, yI2), qI2) = xSplit);

      expectMathError ("audit-err-eq-reducible-over-Q", MathError.NotIrreducible,
        fn () => Rnf.equation (kQ, relPolyInts (kQ, [~1, 0, 1])));
      expectAnyMathError ("audit-err-eq-nonsquarefree", [MathError.NotIrreducible, MathError.Domain],
        fn () => Rnf.equation (k2, relPolyInts (k2, [1, ~2, 1])));
      expectMathError ("audit-err-eq-deg0", MathError.Domain,
        fn () => Rnf.equation (k2, relPolyInts (k2, [5])));
      expectMathError ("audit-err-isNorm-wrong-field", MathError.DimensionMismatch,
        fn () => Rnf.isNorm (ctxI6, Nf.one kQ))
    end

  val tests =
    Test.describe "math/nf/rnf_suite"
      [Test.it "pseudo-matrices" testPseudoMatrices,
       Test.it "relative-extensions" testRelativeExtensions,
       Test.it "elements-and-ideals" testElementsAndIdeals,
       Test.it "class-field-galois-reduction" testClassFieldGaloisAndReduction,
       Test.it "errors" testErrors,
       Test.it "audit-regressions" testAuditRegressions]
end

structure RnfSuiteTestMain =
  Main (struct val name = "math/nf/rnf_suite" val tests = RnfSuiteTest.tests end)
val () = RnfSuiteTestMain.main ()
