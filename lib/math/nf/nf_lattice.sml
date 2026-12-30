(* Quadratic and Hermitian lattices over maximal orders `O_K` of algebraic
   number fields following Markus Kirschmer's algorithms and Magma V2.30
   Chapter `H32`.

   Implements: NF_LATTICE *)

structure NfLattice :> NF_LATTICE =
struct
  structure R = Rational
  structure E = MathError
  structure MD = ModDed

  (* ---- Public types ---- *)

  datatype form_kind =
      Quadratic
    | Hermitian

  datatype prime_split =
      QuadraticPrime
    | Split
    | Inert
    | Ramified

  type local_jordan_block = {
    scale : int,
    dim : int,
    sign : int,
    normVal : int,
    weightVal : int option,
    isEven : bool
  }

  type local_jordan = {
    prime : Nf.prime_ideal,
    split : prime_split,
    blocks : local_jordan_block list
  }

  type genus_symbol = {
    kind : form_kind,
    rank : int,
    volumeIdeal : Ideal.t,
    scaleIdeal : Ideal.t,
    normIdeal : Ideal.t,
    isDefinite : bool,
    localSymbols : local_jordan list
  }

  type auto_group = {
    order : IntInf.int,
    generators : Nf.elt vector vector list
  }

  type neighbor_opts = {
    maxClasses : int,
    maxNeighbors : int,
    math : MathBudget.t
  }

  val defaultNeighborOpts : neighbor_opts = {
    maxClasses = 64,
    maxNeighbors = 2048,
    math = MathBudget.default
  }

  datatype t = Lat of {
    nf : Nf.t,
    kind : form_kind,
    invMat : IntMat.t option,
    gram : Nf.elt vector vector,
    pbasis : (Ideal.t * Nf.elt vector) list
  }

  type nf_lattice = t

  (* ---- Integer and rational helpers ---- *)

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val threeI : IntInf.int = IntInf.fromInt 3
  val fourI : IntInf.int = IntInf.fromInt 4
  val eightI : IntInf.int = IntInf.fromInt 8

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    let
      fun go (base, k, acc) =
        if k <= 0 then acc
        else
          let val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc in
            if k = 1 then acc' else go (IntInf.* (base, base), k div 2, acc')
          end
    in
      go (b, e, oneI)
    end

  fun powRat (r : R.t, e : int) : R.t =
    if e = 0 then R.one
    else if e < 0 then R.inv (powRat (r, ~e))
    else
      let
        fun go (base, k, acc) =
          if k <= 0 then acc
          else
            let val acc' = if k mod 2 = 1 then R.* (acc, base) else acc in
              if k = 1 then acc' else go (R.* (base, base), k div 2, acc')
            end
      in
        go (r, e, R.one)
      end

  fun gcdInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    let
      fun go (x, y) = if y = zeroI then x else go (y, IntInf.rem (x, y))
    in
      go (IntInf.abs a, IntInf.abs b)
    end

  fun lcmInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    if a = zeroI orelse b = zeroI then zeroI
    else IntInf.* (IntInf.quot (IntInf.abs a, gcdInf (a, b)), IntInf.abs b)

  (* ---- Number field element, involution, and matrix helpers ---- *)

  fun isZeroElt (x : Nf.elt) : bool =
    Vector.all R.isZero (Nf.toCoords x)

  fun isIntegralElt (x : Nf.elt) : bool =
    Vector.all R.isInt (Nf.toCoords x)

  fun isZeroIdeal (idl : Ideal.t) : bool =
    let val (h, _) = Ideal.toMatrix idl in
      IntMat.rows h = 0 orelse IntMat.sub (h, 0, 0) = zeroI
    end

  fun isIntegralIdeal (idl : Ideal.t) : bool =
    let val (_, den) = Ideal.toMatrix idl in
      den = oneI
    end

  fun basisElt (k : Nf.t, idx : int) : Nf.elt =
    Nf.fromCoords (Vector.tabulate (Nf.degree k, fn i =>
      if i = idx then R.one else R.zero))

  fun fromIntElt (k : Nf.t, n : IntInf.int) : Nf.elt =
    Nf.fromCoords (Vector.tabulate (Nf.degree k, fn i =>
      if i = 0 then R.fromIntInf n else R.zero))

  fun fromRatElt (k : Nf.t, q : R.t) : Nf.elt =
    Nf.fromCoords (Vector.tabulate (Nf.degree k, fn i =>
      if i = 0 then q else R.zero))

  fun eltNeg (k : Nf.t, x : Nf.elt) : Nf.elt =
    Nf.eltSub (k, Nf.zero k, x)

  fun applyInvMat (invMatOpt : IntMat.t option, x : Nf.elt) : Nf.elt =
    case invMatOpt of
      NONE => x
    | SOME m =>
        let
          val cs = Nf.toCoords x
          val d = Vector.length cs
        in
          Nf.fromCoords (Vector.tabulate (d, fn i =>
            let
              fun dot (j, acc) =
                if j >= d then acc
                else dot (j + 1, R.+ (acc, R.* (R.fromIntInf (IntMat.sub (m, i, j)), Vector.sub (cs, j))))
            in
              dot (0, R.zero)
            end))
        end

  fun validateAndBuildInvMat (oper : string, k : Nf.t, invFn : Nf.elt -> Nf.elt) : IntMat.t =
    let
      val d = Nf.degree k
      val () =
        if d < 2 then
          E.raiseError (E.Domain, oper, "Hermitian involution requires field degree >= 2")
        else ()
      val imgs = Vector.tabulate (d, fn j => invFn (basisElt (k, j)))
      val () =
        Vector.app (fn y =>
          if Vector.length (Nf.toCoords y) <> d then
            E.raiseError (E.DimensionMismatch, oper, "involution image has wrong dimension")
          else if not (isIntegralElt y) then
            E.raiseError (E.Domain, oper, "involution must preserve the maximal order O_K")
          else ()) imgs
      val () =
        if Vector.sub (imgs, 0) <> Nf.one k then
          E.raiseError (E.Domain, oper, "involution must fix 1")
        else ()
      val m = IntMat.tabulate (d, d, fn (i, j) =>
        R.num (Vector.sub (Nf.toCoords (Vector.sub (imgs, j)), i)))
      val () =
        if m = IntMat.identity d then
          E.raiseError (E.Domain, oper, "Hermitian involution must be nontrivial")
        else if IntMat.mul (m, m) <> IntMat.identity d then
          E.raiseError (E.Domain, oper, "involution must satisfy sigma(sigma(x)) = x on O_K")
        else ()
      fun checkMul (i, j) =
        if i >= d then ()
        else if j >= d then checkMul (i + 1, i + 1)
        else
          let
            val prod = Nf.eltMul (k, basisElt (k, i), basisElt (k, j))
            val lhs = applyInvMat (SOME m, prod)
            val rhs = Nf.eltMul (k, Vector.sub (imgs, i), Vector.sub (imgs, j))
          in
            if lhs <> rhs then
              E.raiseError (E.Domain, oper, "involution is not a ring homomorphism on O_K")
            else checkMul (i, j + 1)
          end
      val () = checkMul (0, 0)
    in
      m
    end

  fun idealZBasis (idl : Ideal.t) : Nf.elt vector =
    let
      val (h, den) = Ideal.toMatrix idl
      val d = IntMat.rows h
    in
      Vector.tabulate (d, fn col =>
        Nf.fromCoords (Vector.tabulate (d, fn row =>
          R.make (IntMat.sub (h, row, col), den))))
    end

  fun conjIdeal (k : Nf.t, invMatOpt : IntMat.t option, idl : Ideal.t) : Ideal.t =
    case invMatOpt of
      NONE => idl
    | SOME _ =>
        if isZeroIdeal idl then idl
        else
          let
            val gens = idealZBasis idl
            val conjGens = List.tabulate (Vector.length gens, fn i =>
              applyInvMat (invMatOpt, Vector.sub (gens, i)))
          in
            Ideal.hnf (k, conjGens)
          end

  fun traceIdealEOverF (k : Nf.t, invMatOpt : IntMat.t option, idl : Ideal.t) : Ideal.t =
    if isZeroIdeal idl then idl
    else
      case invMatOpt of
        NONE => Ideal.mul (k, Ideal.fromInt (k, twoI), idl)
      | SOME _ =>
          let
            val gens = idealZBasis idl
            val trGens = List.tabulate (Vector.length gens, fn i =>
              let val g = Vector.sub (gens, i) in
                Nf.eltAdd (k, g, applyInvMat (invMatOpt, g))
              end)
          in
            Ideal.hnf (k, trGens)
          end

  fun relativeDiffIdeal (k : Nf.t, invMatOpt : IntMat.t option) : Ideal.t =
    case invMatOpt of
      NONE => Ideal.fromInt (k, oneI)
    | SOME _ =>
        let
          val d = Nf.degree k
          val diffs = List.tabulate (d, fn i =>
            let val wi = basisElt (k, i) in
              Nf.eltSub (k, wi, applyInvMat (invMatOpt, wi))
            end)
        in
          Ideal.hnf (k, diffs)
        end

  fun matDims (oper : string, m : Nf.elt vector vector) : int * int =
    let val r = Vector.length m in
      if r = 0 then (0, 0)
      else
        let
          val c = Vector.length (Vector.sub (m, 0))
          fun chk i =
            if i >= r then (r, c)
            else if Vector.length (Vector.sub (m, i)) <> c then
              E.raiseError (E.DimensionMismatch, oper, "matrix has ragged rows")
            else chk (i + 1)
        in
          chk 1
        end
    end

  fun matConjTrans (invMatOpt : IntMat.t option, m : Nf.elt vector vector) : Nf.elt vector vector =
    let
      val r = Vector.length m
    in
      if r = 0 then m
      else
        let val c = Vector.length (Vector.sub (m, 0)) in
          Vector.tabulate (c, fn i =>
            Vector.tabulate (r, fn j => applyInvMat (invMatOpt, Vector.sub (Vector.sub (m, j), i))))
        end
    end

  fun matMulK (k : Nf.t, a : Nf.elt vector vector, b : Nf.elt vector vector) : Nf.elt vector vector =
    let
      val ra = Vector.length a
    in
      if ra = 0 then a
      else
        let
          val ca = Vector.length (Vector.sub (a, 0))
          val cb = if Vector.length b = 0 then 0 else Vector.length (Vector.sub (b, 0))
        in
          Vector.tabulate (ra, fn i =>
            let val rowA = Vector.sub (a, i) in
              Vector.tabulate (cb, fn j =>
                let
                  fun dot (t, acc) =
                    if t >= ca then acc
                    else
                      let val x = Vector.sub (rowA, t) in
                        if isZeroElt x then dot (t + 1, acc)
                        else
                          let val y = Vector.sub (Vector.sub (b, t), j) in
                            if isZeroElt y then dot (t + 1, acc)
                            else dot (t + 1, Nf.eltAdd (k, acc, Nf.eltMul (k, x, y)))
                          end
                      end
                in
                  dot (0, Nf.zero k)
                end)
            end)
        end
    end

  fun matDetK (k : Nf.t, m : Nf.elt vector vector) : Nf.elt =
    let
      val n = Vector.length m
    in
      if n = 0 then Nf.one k
      else if n = 1 then Vector.sub (Vector.sub (m, 0), 0)
      else
        let
          val arr = Array.tabulate (n, fn i =>
            Array.tabulate (n, fn j => Vector.sub (Vector.sub (m, i), j)))
          fun gauss (col : int, sgn : int, acc : Nf.elt) : Nf.elt =
            if col >= n then
              if sgn < 0 then eltNeg (k, acc) else acc
            else
              let
                fun findPiv r =
                  if r >= n then NONE
                  else if not (isZeroElt (Array.sub (Array.sub (arr, r), col))) then SOME r
                  else findPiv (r + 1)
              in
                case findPiv col of
                  NONE => Nf.zero k
                | SOME piv =>
                    let
                      val sgn' =
                        if piv = col then sgn
                        else
                          let
                            val tmp = Array.sub (arr, col)
                          in
                            Array.update (arr, col, Array.sub (arr, piv));
                            Array.update (arr, piv, tmp);
                            ~sgn
                          end
                      val pRow = Array.sub (arr, col)
                      val pVal = Array.sub (pRow, col)
                      fun elimRow r =
                        if r >= n then ()
                        else
                          let
                            val oRow = Array.sub (arr, r)
                            val f = Array.sub (oRow, col)
                          in
                            if not (isZeroElt f) then
                              let
                                val ratio = Nf.eltDiv (k, f, pVal)
                                fun upd j =
                                  if j >= n then ()
                                  else
                                    (Array.update (oRow, j,
                                       Nf.eltSub (k, Array.sub (oRow, j),
                                         Nf.eltMul (k, ratio, Array.sub (pRow, j))));
                                     upd (j + 1))
                              in
                                upd (col + 1);
                                Array.update (oRow, col, Nf.zero k)
                              end
                            else ();
                            elimRow (r + 1)
                          end
                    in
                      elimRow (col + 1);
                      gauss (col + 1, sgn', Nf.eltMul (k, acc, pVal))
                    end
              end
        in
          gauss (0, 1, Nf.one k)
        end
    end

  fun matInvOptK (k : Nf.t, m : Nf.elt vector vector) : Nf.elt vector vector option =
    let
      val n = Vector.length m
    in
      if n = 0 then SOME m
      else
        let
          val aug = Array.tabulate (n, fn i =>
            Array.tabulate (2 * n, fn j =>
              if j < n then Vector.sub (Vector.sub (m, i), j)
              else if j - n = i then Nf.one k
              else Nf.zero k))
          fun gauss col =
            if col >= n then true
            else
              let
                fun findPiv r =
                  if r >= n then NONE
                  else if not (isZeroElt (Array.sub (Array.sub (aug, r), col))) then SOME r
                  else findPiv (r + 1)
              in
                case findPiv col of
                  NONE => false
                | SOME piv =>
                    let
                      val () =
                        if piv <> col then
                          let val tmp = Array.sub (aug, col) in
                            Array.update (aug, col, Array.sub (aug, piv));
                            Array.update (aug, piv, tmp)
                          end
                        else ()
                      val pRow = Array.sub (aug, col)
                      val pVal = Array.sub (pRow, col)
                      fun scaleP j =
                        if j >= 2 * n then ()
                        else (Array.update (pRow, j, Nf.eltDiv (k, Array.sub (pRow, j), pVal));
                              scaleP (j + 1))
                      val () = scaleP col
                      fun elim r =
                        if r >= n then ()
                        else if r = col then elim (r + 1)
                        else
                          let
                            val oRow = Array.sub (aug, r)
                            val f = Array.sub (oRow, col)
                          in
                            if not (isZeroElt f) then
                              let
                                fun upd j =
                                  if j >= 2 * n then ()
                                  else
                                    (Array.update (oRow, j,
                                       Nf.eltSub (k, Array.sub (oRow, j),
                                         Nf.eltMul (k, f, Array.sub (pRow, j))));
                                     upd (j + 1))
                              in
                                upd col
                              end
                            else ();
                            elim (r + 1)
                          end
                    in
                      elim 0;
                      gauss (col + 1)
                    end
              end
        in
          if gauss 0 then
            SOME (Vector.tabulate (n, fn i =>
              let val row = Array.sub (aug, i) in
                Vector.tabulate (n, fn j => Array.sub (row, n + j))
              end))
          else NONE
        end
    end

  fun evalFormK (k : Nf.t, invMatOpt : IntMat.t option, gram : Nf.elt vector vector,
                 u : Nf.elt vector, v : Nf.elt vector) : Nf.elt =
    let
      val n = Vector.length u
      val vConj = Vector.map (fn x => applyInvMat (invMatOpt, x)) v
      fun loopI (i, acc) =
        if i >= n then acc
        else
          let val ui = Vector.sub (u, i) in
            if isZeroElt ui then loopI (i + 1, acc)
            else
              let
                val gRow = Vector.sub (gram, i)
                fun loopJ (j, rowAcc) =
                  if j >= n then rowAcc
                  else
                    let val vj = Vector.sub (vConj, j) in
                      if isZeroElt vj then loopJ (j + 1, rowAcc)
                      else
                        let val gij = Vector.sub (gRow, j) in
                          if isZeroElt gij then loopJ (j + 1, rowAcc)
                          else loopJ (j + 1, Nf.eltAdd (k, rowAcc, Nf.eltMul (k, gij, vj)))
                        end
                    end
                val inner = loopJ (0, Nf.zero k)
              in
                loopI (i + 1, Nf.eltAdd (k, acc, Nf.eltMul (k, ui, inner)))
              end
          end
    in
      loopI (0, Nf.zero k)
    end

  fun basisGramK (k : Nf.t, invMatOpt : IntMat.t option, gram : Nf.elt vector vector,
                  rows : Nf.elt vector vector) : Nf.elt vector vector =
    let
      val bGram = matMulK (k, rows, gram)
    in
      matMulK (k, bGram, matConjTrans (invMatOpt, rows))
    end

  fun vecScaleK (k : Nf.t, c : Nf.elt, v : Nf.elt vector) : Nf.elt vector =
    Vector.map (fn x => Nf.eltMul (k, c, x)) v

  fun vecAddK (k : Nf.t, u : Nf.elt vector, v : Nf.elt vector) : Nf.elt vector =
    Vector.tabulate (Vector.length u, fn i => Nf.eltAdd (k, Vector.sub (u, i), Vector.sub (v, i)))

  fun vecSubK (k : Nf.t, u : Nf.elt vector, v : Nf.elt vector) : Nf.elt vector =
    Vector.tabulate (Vector.length u, fn i => Nf.eltSub (k, Vector.sub (u, i), Vector.sub (v, i)))

  fun vecMatMulK (k : Nf.t, v : Nf.elt vector, m : Nf.elt vector vector) : Nf.elt vector =
    let
      val r = Vector.length v
      val c = if Vector.length m = 0 then 0 else Vector.length (Vector.sub (m, 0))
    in
      Vector.tabulate (c, fn j =>
        let
          fun dot (i, acc) =
            if i >= r then acc
            else
              let val vi = Vector.sub (v, i) in
                if isZeroElt vi then dot (i + 1, acc)
                else dot (i + 1, Nf.eltAdd (k, acc, Nf.eltMul (k, vi, Vector.sub (Vector.sub (m, i), j))))
              end
        in
          dot (0, Nf.zero k)
        end)
    end

  fun sameBaseField (k1 : Nf.t, k2 : Nf.t) : bool =
    Nf.degree k1 = Nf.degree k2 andalso Nf.pol k1 = Nf.pol k2

  fun sameInvOpt (i1 : IntMat.t option, i2 : IntMat.t option) : bool =
    case (i1, i2) of
      (NONE, NONE) => true
    | (SOME m1, SOME m2) => m1 = m2
    | _ => false

  (* ---- Construction and pseudobasis operations ---- *)

  fun buildLattice (oper : string, k : Nf.t, kind : form_kind, invMatOpt : IntMat.t option,
                    gram : Nf.elt vector vector, pbOpt : (Ideal.t * Nf.elt vector) list option) : t =
    let
      val (r, c) = matDims (oper, gram)
      val () =
        if r <> c then
          E.raiseError (E.DimensionMismatch, oper, "Gram matrix must be square")
        else ()
      val n = r
      val d = Nf.degree k
      fun checkGram (i, j) =
        if i >= n then ()
        else if j >= n then checkGram (i + 1, i)
        else
          let
            val gij = Vector.sub (Vector.sub (gram, i), j)
            val gji = Vector.sub (Vector.sub (gram, j), i)
            val () =
              if Vector.length (Nf.toCoords gij) <> d orelse Vector.length (Nf.toCoords gji) <> d then
                E.raiseError (E.DimensionMismatch, oper, "Gram entry length does not match field degree")
              else ()
          in
            if gij <> applyInvMat (invMatOpt, gji) then
              E.raiseError (E.Domain, oper,
                case kind of
                  Quadratic => "quadratic Gram matrix must be symmetric"
                | Hermitian => "Hermitian Gram matrix must satisfy Phi = sigma(Phi)^T")
            else checkGram (i, j + 1)
          end
      val () = checkGram (0, 0)
      val () =
        if n > 0 andalso isZeroElt (matDetK (k, gram)) then
          E.raiseError (E.Singular, oper, "Gram matrix must be non-degenerate")
        else ()
      val okIdl = Ideal.fromInt (k, oneI)
      val pbasis =
        case pbOpt of
          NONE =>
            List.tabulate (n, fn i =>
              (okIdl, Vector.tabulate (n, fn j => if i = j then Nf.one k else Nf.zero k)))
        | SOME pb =>
            let
              val () =
                List.app (fn (idl, v) =>
                  let
                    val (hm, _) = Ideal.toMatrix idl
                  in
                    if IntMat.rows hm <> d orelse IntMat.cols hm <> d then
                      E.raiseError (E.DimensionMismatch, oper, "pseudobasis ideal dimension mismatch")
                    else if isZeroIdeal idl then
                      E.raiseError (E.Domain, oper, "pseudobasis coefficient ideal must be nonzero")
                    else if Vector.length v <> n then
                      E.raiseError (E.DimensionMismatch, oper, "pseudobasis vector length must match Gram dimension")
                    else
                      Vector.app (fn x =>
                        if Vector.length (Nf.toCoords x) <> d then
                          E.raiseError (E.DimensionMismatch, oper, "pseudobasis entry field degree mismatch")
                        else ()) v
                  end) pb
              val len = List.length pb
            in
              if n = 0 then
                if len = 0 then []
                else E.raiseError (E.DimensionMismatch, oper, "rank-0 lattice requires empty pseudobasis")
              else if len < n then
                E.raiseError (E.Singular, oper, "pseudobasis has fewer generators than ambient dimension")
              else if len = n then
                let
                  val rows = Vector.fromList (List.map #2 pb)
                in
                  if isZeroElt (matDetK (k, rows)) then
                    E.raiseError (E.Singular, oper, "pseudobasis vectors are linearly dependent")
                  else pb
                end
              else
                let
                  val dom = MD.nfDomain k
                  val pm = {
                    rows = Vector.fromList (List.map #2 pb),
                    ideals = Vector.fromList (List.map #1 pb)
                  }
                  val h = MD.pseudoHnf (dom, pm)
                  val hr = Vector.length (#rows h)
                in
                  if hr <> n then
                    E.raiseError (E.Singular, oper, "pseudobasis does not span full ambient space")
                  else
                    List.tabulate (n, fn i => (Vector.sub (#ideals h, i), Vector.sub (#rows h, i)))
                end
            end
    in
      Lat {nf = k, kind = kind, invMat = invMatOpt, gram = gram, pbasis = pbasis}
    end

  fun quadraticLattice {nf, gram, pseudoBasis} =
    buildLattice ("NfLattice.quadraticLattice", nf, Quadratic, NONE, gram, pseudoBasis)

  fun hermitianLattice {nf, involution, gram, pseudoBasis} =
    let
      val m = validateAndBuildInvMat ("NfLattice.hermitianLattice", nf, involution)
    in
      buildLattice ("NfLattice.hermitianLattice", nf, Hermitian, SOME m, gram, pseudoBasis)
    end

  fun freeQuadraticLattice (nf, gram) =
    quadraticLattice {nf = nf, gram = gram, pseudoBasis = NONE}

  fun freeHermitianLattice (nf, involution, gram) =
    hermitianLattice {nf = nf, involution = involution, gram = gram, pseudoBasis = NONE}

  fun rank (Lat {gram, ...}) = Vector.length gram
  fun baseField (Lat {nf, ...}) = nf
  fun formKind (Lat {kind, ...}) = kind
  fun gramMatrix (Lat {gram, ...}) = gram
  fun pseudoBasis (Lat {pbasis, ...}) = pbasis

  fun steinitzClass (Lat {nf, pbasis, ...}) =
    List.foldl (fn ((a, _), acc) => Ideal.mul (nf, acc, a)) (Ideal.fromInt (nf, oneI)) pbasis

  fun isPrincipalExact (k : Nf.t, idl : Ideal.t) : bool =
    let
      val oneIdl = Ideal.fromInt (k, oneI)
    in
      if isZeroIdeal idl then true
      else if idl = oneIdl then true
      else if Nf.degree k = 1 then true
      else
        let
          val (redIdl, _) = Ideal.red (k, idl, NONE)
        in
          if redIdl = oneIdl then true
          else
            let
              val cand = Ideal.min (k, redIdl, NONE)
            in
              if Ideal.hnf (k, [cand]) = redIdl then true
              else
                let
                  val b = Bnf.init {poly = Nf.pol k, prec = 128, tech = NONE}
                in
                  Option.isSome (#generator (Bnf.isPrincipal (b, idl)))
                end
            end
        end
    end

  fun isFree (l as Lat {nf, pbasis, ...}) =
    if List.null pbasis then true
    else isPrincipalExact (nf, steinitzClass l)

  fun volumeIdeal (Lat {nf, invMat, gram, pbasis, ...}) =
    let
      val n = Vector.length gram
      val okIdl = Ideal.fromInt (nf, oneI)
    in
      if n = 0 then okIdl
      else
        let
          val rows = Vector.fromList (List.map #2 pbasis)
          val gB = basisGramK (nf, invMat, gram, rows)
          val detGB = matDetK (nf, gB)
          val detIdl = Ideal.hnf (nf, [detGB])
        in
          List.foldl (fn ((a, _), acc) =>
            let val aBar = conjIdeal (nf, invMat, a) in
              Ideal.mul (nf, acc, Ideal.mul (nf, a, aBar))
            end) detIdl pbasis
        end
    end

  fun scaleIdeal (Lat {nf, invMat, gram, pbasis, ...}) =
    let
      val n = Vector.length gram
      val zeroIdl = Ideal.fromInt (nf, zeroI)
    in
      if n = 0 then zeroIdl
      else
        let
          val pbVec = Vector.fromList pbasis
          val rows = Vector.map #2 pbVec
          val gB = basisGramK (nf, invMat, gram, rows)
          val aConj = Vector.map (fn (a, _) => conjIdeal (nf, invMat, a)) pbVec
          fun loop (i, j, acc) =
            if i >= n then acc
            else if j >= n then loop (i + 1, 0, acc)
            else
              let val gij = Vector.sub (Vector.sub (gB, i), j) in
                if isZeroElt gij then loop (i, j + 1, acc)
                else
                  let
                    val ai = #1 (Vector.sub (pbVec, i))
                    val ajBar = Vector.sub (aConj, j)
                    val term = Ideal.mul (nf, Ideal.mul (nf, ai, ajBar), Ideal.hnf (nf, [gij]))
                    val acc' = if isZeroIdeal acc then term else Ideal.add (nf, acc, term)
                  in
                    loop (i, j + 1, acc')
                  end
              end
        in
          loop (0, 0, zeroIdl)
        end
    end

  fun normIdeal (l as Lat {nf, invMat, gram, pbasis, ...}) =
    let
      val n = Vector.length gram
      val zeroIdl = Ideal.fromInt (nf, zeroI)
    in
      if n = 0 then zeroIdl
      else
        let
          val sIdl = scaleIdeal l
          val trS = traceIdealEOverF (nf, invMat, sIdl)
          val pbVec = Vector.fromList pbasis
          fun loop (i, acc) =
            if i >= n then acc
            else
              let
                val (ai, vi) = Vector.sub (pbVec, i)
                val qii = evalFormK (nf, invMat, gram, vi, vi)
              in
                if isZeroElt qii then loop (i + 1, acc)
                else
                  let
                    val aiBar = conjIdeal (nf, invMat, ai)
                    val term = Ideal.mul (nf, Ideal.mul (nf, ai, aiBar), Ideal.hnf (nf, [qii]))
                    val acc' = if isZeroIdeal acc then term else Ideal.add (nf, acc, term)
                  in
                    loop (i + 1, acc')
                  end
              end
        in
          loop (0, trS)
        end
    end

  fun isIntegral (l as Lat {gram, ...}) =
    if Vector.length gram = 0 then true
    else isIntegralIdeal (scaleIdeal l)

  fun isModular (l as Lat {nf, gram, ...}) =
    let val n = Vector.length gram in
      if n = 0 then true
      else
        let
          val s = scaleIdeal l
          val v = volumeIdeal l
        in
          v = Ideal.pow (nf, s, IntInf.fromInt n)
        end
    end

  fun isUnimodular (l as Lat {nf, gram, ...}) =
    if Vector.length gram = 0 then true
    else isIntegral l andalso volumeIdeal l = Ideal.fromInt (nf, oneI)

  fun dualLattice (Lat {nf, kind, invMat, gram, pbasis}) =
    let val n = Vector.length gram in
      if n = 0 then
        Lat {nf = nf, kind = kind, invMat = invMat, gram = gram, pbasis = []}
      else
        let
          val bMat = Vector.fromList (List.map #2 pbasis)
          val phiBStar = matMulK (nf, gram, matConjTrans (invMat, bMat))
          val wMat =
            case matInvOptK (nf, phiBStar) of
              SOME invM => invM
            | NONE => E.raiseError (E.Singular, "NfLattice.dualLattice", "singular basis Gram matrix")
          val dualPb =
            List.tabulate (n, fn i =>
              let
                val (ai, _) = List.nth (pbasis, i)
                val aiConjInv = Ideal.inv (nf, conjIdeal (nf, invMat, ai))
              in
                (aiConjInv, Vector.sub (wMat, i))
              end)
        in
          Lat {nf = nf, kind = kind, invMat = invMat, gram = gram, pbasis = dualPb}
        end
    end

  fun directSum (Lat l1, Lat l2) =
    if not (sameBaseField (#nf l1, #nf l2)) orelse #kind l1 <> #kind l2
       orelse not (sameInvOpt (#invMat l1, #invMat l2)) then
      E.raiseError (E.RingMismatch, "NfLattice.directSum",
        "lattices must share base field, form kind, and involution")
    else
      let
        val k = #nf l1
        val n1 = Vector.length (#gram l1)
        val n2 = Vector.length (#gram l2)
        val n = n1 + n2
        val z = Nf.zero k
        val gNew = Vector.tabulate (n, fn i =>
          Vector.tabulate (n, fn j =>
            if i < n1 andalso j < n1 then Vector.sub (Vector.sub (#gram l1, i), j)
            else if i >= n1 andalso j >= n1 then Vector.sub (Vector.sub (#gram l2, i - n1), j - n1)
            else z))
        val pb1 = List.map (fn (a, v) =>
          (a, Vector.tabulate (n, fn j => if j < n1 then Vector.sub (v, j) else z))) (#pbasis l1)
        val pb2 = List.map (fn (a, v) =>
          (a, Vector.tabulate (n, fn j => if j >= n1 then Vector.sub (v, j - n1) else z))) (#pbasis l2)
      in
        Lat {nf = k, kind = #kind l1, invMat = #invMat l1, gram = gNew, pbasis = pb1 @ pb2}
      end

  fun scale (Lat {nf, kind, invMat, gram, pbasis}, alpha : Nf.elt) =
    if Vector.length (Nf.toCoords alpha) <> Nf.degree nf then
      E.raiseError (E.DimensionMismatch, "NfLattice.scale", "scalar field degree mismatch")
    else if isZeroElt alpha then
      E.raiseError (E.Domain, "NfLattice.scale", "scaling factor must be nonzero")
    else if applyInvMat (invMat, alpha) <> alpha then
      E.raiseError (E.Domain, "NfLattice.scale", "Hermitian scaling factor must be fixed by involution")
    else
      let
        val gNew = Vector.map (Vector.map (fn x => Nf.eltMul (nf, alpha, x))) gram
      in
        Lat {nf = nf, kind = kind, invMat = invMat, gram = gNew, pbasis = pbasis}
      end

  fun rescaleIdeal (Lat {nf, kind, invMat, gram, pbasis}, a : Ideal.t) =
    let val (hm, _) = Ideal.toMatrix a in
      if IntMat.rows hm <> Nf.degree nf orelse IntMat.cols hm <> Nf.degree nf then
        E.raiseError (E.DimensionMismatch, "NfLattice.rescaleIdeal", "ideal dimension mismatch")
      else if isZeroIdeal a then
        E.raiseError (E.Domain, "NfLattice.rescaleIdeal", "scaling ideal must be nonzero")
      else
        let
          val pbNew = List.map (fn (ai, vi) => (Ideal.mul (nf, a, ai), vi)) pbasis
        in
          Lat {nf = nf, kind = kind, invMat = invMat, gram = gram, pbasis = pbNew}
        end
    end

  (* ---- Definiteness certification via RealBall / ComplexBall ---- *)

  fun isComplexConjugation (k : Nf.t, invMat : IntMat.t) : bool =
    let
      val (r1, r2) = Nf.sign k
    in
      if r1 <> 0 orelse r2 = 0 then false
      else
        let
          val theta = Nf.algToBasis (k, RatPoly.fromCoeffs (Vector.fromList [R.zero, R.one]))
          val sTheta = applyInvMat (SOME invMat, theta)
          fun tryPrec (curK : Nf.t, prec : int) : bool =
            let
              val rts = Nf.roots curK
              val imgs = Nf.eltEmbed prec (curK, sTheta)
              fun checkJ j =
                if j >= r2 then SOME true
                else
                  let
                    val imgJ = Vector.sub (imgs, j)
                    val target = ComplexBall.conj (Vector.sub (rts, j))
                  in
                    if not (ComplexBall.overlaps (imgJ, target)) then SOME false
                    else
                      let
                        fun overlapsOther i =
                          if i >= r2 then false
                          else if ComplexBall.overlaps (imgJ, Vector.sub (rts, i)) then true
                          else if i <> j andalso ComplexBall.overlaps (imgJ, ComplexBall.conj (Vector.sub (rts, i))) then true
                          else overlapsOther (i + 1)
                      in
                        if overlapsOther 0 then NONE
                        else checkJ (j + 1)
                      end
                  end
            in
              case checkJ 0 of
                SOME ans => ans
              | NONE =>
                  if prec >= 4096 then false
                  else tryPrec (Nf.newPrec (curK, prec * 2), prec * 2)
            end
        in
          tryPrec (k, 128)
        end
    end

  fun allEmbeddingsPositiveReal (k : Nf.t, x : Nf.elt) : bool =
    if isZeroElt x then false
    else
      let
        val (r1, r2) = Nf.sign k
      in
        if r2 = 0 then
          Vector.all (fn s => s = 1) (Nf.eltSign (k, x))
        else
          let
            val count = r1 + r2
            fun tryPrec (curK : Nf.t, prec : int) : bool =
              let
                val embs = Nf.eltEmbed prec (curK, x)
                fun scan (i, undec) =
                  if i >= count then
                    if undec then NONE else SOME true
                  else
                    let val reB = ComplexBall.re (Vector.sub (embs, i)) in
                      if RealBall.isNegative reB then SOME false
                      else if RealBall.isPositive reB then scan (i + 1, undec)
                      else scan (i + 1, true)
                    end
              in
                case scan (0, false) of
                  SOME ans => ans
                | NONE =>
                    if prec >= 4096 then
                      E.raiseError (E.Precision, "NfLattice.isDefinite",
                        "failed to certify sign of leading principal minor")
                    else tryPrec (Nf.newPrec (curK, prec * 2), prec * 2)
              end
          in
            tryPrec (k, 128)
          end
      end

  fun leadingMinors (k : Nf.t, m : Nf.elt vector vector) : Nf.elt list =
    let
      val n = Vector.length m
    in
      List.tabulate (n, fn r =>
        let
          val sub = Vector.tabulate (r + 1, fn i =>
            Vector.tabulate (r + 1, fn j => Vector.sub (Vector.sub (m, i), j)))
        in
          matDetK (k, sub)
        end)
    end

  fun isDefinite (Lat {nf, kind, invMat, gram, ...}) : bool =
    let
      val n = Vector.length gram
      val (_, r2) = Nf.sign nf
    in
      case kind of
        Quadratic =>
          if r2 <> 0 then false
          else if n = 0 then true
          else List.all (fn detR => allEmbeddingsPositiveReal (nf, detR)) (leadingMinors (nf, gram))
      | Hermitian =>
          (case invMat of
             NONE => false
           | SOME m =>
               if not (isComplexConjugation (nf, m)) then false
               else if n = 0 then true
               else List.all (fn detR => allEmbeddingsPositiveReal (nf, detR)) (leadingMinors (nf, gram)))
    end

  (* ---- Trace lattice, short vectors, automorphisms, and Plesken-Souvignier isometry ---- *)

  fun zBasisVectors (Lat {nf, pbasis, ...}) : Nf.elt vector vector =
    let
      val d = Nf.degree nf
      val n = List.length pbasis
      val pbVec = Vector.fromList pbasis
      val idlBases = Vector.map (fn (a, _) => idealZBasis a) pbVec
    in
      Vector.tabulate (n * d, fn idx =>
        let
          val i = idx div d
          val c = idx mod d
          val alpha = Vector.sub (Vector.sub (idlBases, i), c)
          val vi = #2 (Vector.sub (pbVec, i))
        in
          vecScaleK (nf, alpha, vi)
        end)
    end

  fun traceFormsRat (l as Lat {nf, invMat, gram, ...}) : Nf.elt vector vector * RatMat.t list =
    let
      val d = Nf.degree nf
      val uVecs = zBasisVectors l
      val m = Vector.length uVecs
      val pairArr = Array.tabulate (m, fn _ => Array.array (m, Nf.zero nf))
      fun fillP (p, q) =
        if p >= m then ()
        else if q >= m then fillP (p + 1, p + 1)
        else
          let
            val v = evalFormK (nf, invMat, gram, Vector.sub (uVecs, p), Vector.sub (uVecs, q))
          in
            Array.update (Array.sub (pairArr, p), q, v);
            if p <> q then Array.update (Array.sub (pairArr, q), p, applyInvMat (invMat, v)) else ();
            fillP (p, q + 1)
          end
      val () = fillP (0, 0)
      val forms =
        List.tabulate (d, fn t =>
          let val wt = basisElt (nf, t) in
            RatMat.fromRows (Vector.tabulate (m, fn p =>
              Vector.tabulate (m, fn q =>
                let val v = Array.sub (Array.sub (pairArr, p), q) in
                  if t = 0 then Nf.eltTrace (nf, v)
                  else Nf.eltTrace (nf, Nf.eltMul (nf, wt, v))
                end)))
          end)
    in
      (uVecs, forms)
    end

  fun traceLattice (l as Lat {gram, ...}) : LatticeExt.t =
    if not (isDefinite l) then
      E.raiseError (E.Domain, "NfLattice.traceLattice", "lattice must be totally positive definite")
    else if Vector.length gram = 0 then
      LatticeExt.standardLattice 0
    else
      let
        val (_, forms) = traceFormsRat l
      in
        LatticeExt.fromRatGram (List.hd forms)
      end

  fun shortVectors {lattice = l as Lat {nf, gram, ...}, bound : R.t, maxVecs : int option}
        : (Nf.elt vector * R.t) list =
    if not (isDefinite l) then
      E.raiseError (E.Domain, "NfLattice.shortVectors", "lattice must be totally positive definite")
    else if R.< (bound, R.zero) then
      E.raiseError (E.Domain, "NfLattice.shortVectors", "norm bound must be non-negative")
    else if Vector.length gram = 0 orelse R.isZero bound then []
    else
      let
        val n = Vector.length gram
        val (uVecs, forms) = traceFormsRat l
        val gRat = List.hd forms
        val (gInt, den) = RatMat.clearDenom gRat
        val scaledBound = R.floor (R.* (bound, R.fromIntInf den))
      in
        if IntInf.<= (scaledBound, zeroI) then []
        else
          let
            val m = Vector.length uVecs
            val {vectors, ...} =
              Lattice.qfMinim {gram = gInt, boundOpt = SOME scaledBound, maxVecsOpt = maxVecs}
            fun evalQuadInt (v : IntInf.int vector) : IntInf.int =
              let
                fun loopI (i, acc) =
                  if i >= m then acc
                  else
                    let val vi = Vector.sub (v, i) in
                      if vi = zeroI then loopI (i + 1, acc)
                      else
                        let
                          fun loopJ (j, rowAcc) =
                            if j >= m then rowAcc
                            else
                              let val vj = Vector.sub (v, j) in
                                if vj = zeroI then loopJ (j + 1, rowAcc)
                                else loopJ (j + 1, IntInf.+ (rowAcc, IntInf.* (IntMat.sub (gInt, i, j), vj)))
                              end
                        in
                          loopI (i + 1, IntInf.+ (acc, IntInf.* (vi, loopJ (0, zeroI))))
                        end
                    end
              in
                loopI (0, zeroI)
              end
            fun liftVec (c : IntInf.int vector) : Nf.elt vector =
              let
                val zRow = Vector.tabulate (n, fn _ => Nf.zero nf)
                fun sumI (i, acc) =
                  if i >= m then acc
                  else
                    let val ci = Vector.sub (c, i) in
                      if ci = zeroI then sumI (i + 1, acc)
                      else sumI (i + 1, vecAddK (nf, acc, vecScaleK (nf, fromIntElt (nf, ci), Vector.sub (uVecs, i))))
                    end
              in
                sumI (0, zRow)
              end
          in
            List.map (fn c => (liftVec c, R.make (evalQuadInt c, den))) vectors
          end
      end

  fun liftZMapToK (k : Nf.t, d : int, n : int,
                   u1 : Nf.elt vector vector, u2 : Nf.elt vector vector,
                   mMat : IntMat.t) : Nf.elt vector vector option =
    let
      val m = n * d
      val pRows = Vector.tabulate (n, fn i => Vector.sub (u1, i * d))
      fun imgRow (p : int) : Nf.elt vector =
        let
          val zRow = Vector.tabulate (n, fn _ => Nf.zero k)
          fun sumQ (q, acc) =
            if q >= m then acc
            else
              let val c = IntMat.sub (mMat, p, q) in
                if c = zeroI then sumQ (q + 1, acc)
                else sumQ (q + 1, vecAddK (k, acc, vecScaleK (k, fromIntElt (k, c), Vector.sub (u2, q))))
              end
        in
          sumQ (0, zRow)
        end
      val qRows = Vector.tabulate (n, fn i => imgRow (i * d))
    in
      case matInvOptK (k, pRows) of
        NONE => NONE
      | SOME pInv =>
          let
            val uK = matMulK (k, pInv, qRows)
            fun verifyAll p =
              if p >= m then true
              else vecMatMulK (k, Vector.sub (u1, p), uK) = imgRow p andalso verifyAll (p + 1)
          in
            if verifyAll 0 then SOME uK else NONE
          end
    end

  fun automorphismGroup (l as Lat {nf, invMat, gram, ...}) : auto_group =
    if not (isDefinite l) then
      E.raiseError (E.Domain, "NfLattice.automorphismGroup", "lattice must be totally positive definite")
    else
      let val n = Vector.length gram in
        if n = 0 then {order = oneI, generators = []}
        else
          let
            val d = Nf.degree nf
            val (uVecs, forms) = traceFormsRat l
            val intForms = List.map (fn rm => #1 (RatMat.clearDenom rm)) forms
            val primary = List.hd intForms
            val extras = List.tl intForms
            val {order, generators} = Lattice.qfAuto (primary, extras)
            val kGens =
              List.map (fn uZ =>
                case liftZMapToK (nf, d, n, uVecs, uVecs, uZ) of
                  SOME uK =>
                    let
                      val checkGram = matMulK (nf, matMulK (nf, uK, gram), matConjTrans (invMat, uK))
                    in
                      if checkGram = gram then uK
                      else E.raiseError (E.Domain, "NfLattice.automorphismGroup", "internal isometry check failed")
                    end
                | NONE => E.raiseError (E.Domain, "NfLattice.automorphismGroup", "failed to lift Z-automorphism to O_K"))
                generators
          in
            {order = order, generators = kGens}
          end
      end

  fun automorphismOrder (l : t) : IntInf.int =
    #order (automorphismGroup l)

  (* ---- Pure functional Plesken-Souvignier isometry with auxiliary forms ---- *)

  local
    fun evalBilinInt (g : IntMat.t, u : IntInf.int vector, v : IntInf.int vector) : IntInf.int =
      let
        val m = Vector.length u
        fun loopI (i, acc) =
          if i >= m then acc
          else
            let val ui = Vector.sub (u, i) in
              if ui = zeroI then loopI (i + 1, acc)
              else
                let
                  fun loopJ (j, rowAcc) =
                    if j >= m then rowAcc
                    else
                      let val vj = Vector.sub (v, j) in
                        if vj = zeroI then loopJ (j + 1, rowAcc)
                        else loopJ (j + 1, IntInf.+ (rowAcc, IntInf.* (IntMat.sub (g, i, j), vj)))
                      end
                in
                  loopI (i + 1, IntInf.+ (acc, IntInf.* (ui, loopJ (0, zeroI))))
                end
            end
      in
        loopI (0, zeroI)
      end

    fun negIntVec (v : IntInf.int vector) : IntInf.int vector = Vector.map IntInf.~ v

    fun invUnimodular (u : IntMat.t) : IntMat.t =
      case RatMat.invOpt (RatMat.fromIntMat u) of
        SOME invR =>
          let val (numM, den) = RatMat.clearDenom invR in
            if den = oneI then numM
            else IntMat.tabulate (IntMat.rows numM, IntMat.cols numM, fn (i, j) =>
              IntInf.quot (IntMat.sub (numM, i, j), den))
          end
      | NONE => E.raiseError (E.Singular, "NfLattice.isIsometric", "non-unimodular LLL matrix")

    fun cmpIntList ([], []) = EQUAL
      | cmpIntList ([], _) = LESS
      | cmpIntList (_, []) = GREATER
      | cmpIntList (a :: al, b :: bl) =
          case IntInf.compare (a, b) of
            EQUAL => cmpIntList (al, bl)
          | ord => ord

    type fp_item = IntInf.int * IntInf.int * IntInf.int list

    fun cmpFpItem ((a1, b1, c1) : fp_item, (a2, b2, c2) : fp_item) : order =
      case IntInf.compare (a1, a2) of
        EQUAL =>
          (case IntInf.compare (b1, b2) of
             EQUAL => cmpIntList (c1, c2)
           | ord => ord)
      | ord => ord

    fun msortCmp (cmp : 'a * 'a -> order) (xs : 'a list) : 'a list =
      let
        fun merge ([], ys) = ys
          | merge (xs0, []) = xs0
          | merge (a :: al, b :: bl) =
              if cmp (a, b) <> GREATER then a :: merge (al, b :: bl)
              else b :: merge (a :: al, bl)
        fun split ([], a, b) = (a, b)
          | split ([x], a, b) = (x :: a, b)
          | split (x :: y :: r, a, b) = split (r, x :: a, y :: b)
        fun sort [] = []
          | sort [x] = [x]
          | sort ys = let val (l, r) = split (ys, [], []) in merge (sort l, sort r) end
      in
        sort xs
      end

    fun buildHist (items : fp_item list) : (fp_item * int) list =
      let
        val sorted = msortCmp cmpFpItem items
        fun run ([], acc) = List.rev acc
          | run (x :: xs, []) = run (xs, [(x, 1)])
          | run (x :: xs, (y, c) :: rest) =
              if x = y then run (xs, (y, c + 1) :: rest)
              else run (xs, (x, 1) :: (y, c) :: rest)
      in
        run (sorted, [])
      end

    fun cmpHist ([], []) = EQUAL
      | cmpHist ([], _) = LESS
      | cmpHist (_, []) = GREATER
      | cmpHist ((k1, c1) :: r1, (k2, c2) :: r2) =
          case cmpFpItem (k1, k2) of
            EQUAL =>
              (case Int.compare (c1, c2) of
                 EQUAL => cmpHist (r1, r2)
               | ord => ord)
          | ord => ord

    fun collectSpanning (gRed : IntMat.t) : IntInf.int vector list * IntInf.int =
      let
        val m = IntMat.rows gRed
        fun maxDiag (i, cur) =
          if i >= m then cur
          else
            let val d = IntMat.sub (gRed, i, i) in
              maxDiag (i + 1, if IntInf.> (d, cur) then d else cur)
            end
        val initB = maxDiag (1, IntMat.sub (gRed, 0, 0))
        fun tryBound b =
          let
            val {vectors = half, ...} = Lattice.qfMinim {gram = gRed, boundOpt = SOME b, maxVecsOpt = NONE}
            val full = List.foldr (fn (v, acc) => v :: negIntVec v :: acc) [] half
          in
            if List.length full >= m andalso IntMat.rank (IntMat.fromRows (Vector.fromList full)) = m then
              (full, b)
            else tryBound (IntInf.* (twoI, b))
          end
      in
        tryBound initB
      end

    fun pickBasisFromVecs (m : int, vecArr : IntInf.int vector vector, gRed : IntMat.t)
          : int vector * IntMat.t * IntInf.int =
      let
        val numV = Vector.length vecArr
        val pairs = List.tabulate (numV, fn i => (i, evalBilinInt (gRed, Vector.sub (vecArr, i), Vector.sub (vecArr, i))))
        val sorted = msortCmp (fn ((_, n1), (_, n2)) => IntInf.compare (n1, n2)) pairs
        fun greedy ([], chosen) = List.rev chosen
          | greedy ((idx, _) :: rest, chosen) =
              if List.length chosen = m then List.rev chosen
              else
                let
                  val mat = IntMat.fromRows (Vector.fromList (List.map (fn k => Vector.sub (vecArr, k)) (chosen @ [idx])))
                in
                  if IntMat.rank mat > List.length chosen then greedy (rest, idx :: chosen)
                  else greedy (rest, chosen)
                end
        val chosen = greedy (sorted, [])
        val bMat = IntMat.fromRows (Vector.fromList (List.map (fn k => Vector.sub (vecArr, k)) chosen))
      in
        (Vector.fromList chosen, IntMat.adjoint bMat, IntMat.det bMat)
      end

    fun qfIsomWithExtra (g1 : IntMat.t, extras1 : IntMat.t list,
                         g2 : IntMat.t, extras2 : IntMat.t list) : IntMat.t option =
      let
        val m = IntMat.rows g1
      in
        if IntMat.rows g2 <> m then NONE
        else if m = 0 then SOME (IntMat.zero (0, 0))
        else if IntMat.det g1 <> IntMat.det g2 then NONE
        else if IntMat.snf g1 <> IntMat.snf g2 then NONE
        else
          let
            val delta = R.make (IntInf.fromInt 99, IntInf.fromInt 100)
            val t1 = Lattice.lllGram {delta = delta} g1
            val t2 = Lattice.lllGram {delta = delta} g2
            val t1T = IntMat.transpose t1
            val t2T = IntMat.transpose t2
            val g1Red = IntMat.mul (t1, IntMat.mul (g1, t1T))
            val g2Red = IntMat.mul (t2, IntMat.mul (g2, t2T))
            val f1Red = List.map (fn e => IntMat.mul (t1, IntMat.mul (e, t1T))) extras1
            val f2Red = List.map (fn e => IntMat.mul (t2, IntMat.mul (e, t2T))) extras2
            val (allVecs1, maxN) = collectSpanning g1Red
            val {vectors = half2, ...} = Lattice.qfMinim {gram = g2Red, boundOpt = SOME maxN, maxVecsOpt = NONE}
            val allVecs2 = List.foldr (fn (v, acc) => v :: negIntVec v :: acc) [] half2
            val numV = List.length allVecs1
          in
            if List.length allVecs2 <> numV then NONE
            else
              let
                val vArr1 = Vector.fromList allVecs1
                val vArr2 = Vector.fromList allVecs2
                fun buildTables (vArr, gR, fRs) =
                  let
                    val gp = Vector.tabulate (numV, fn i =>
                      Vector.tabulate (numV, fn j => evalBilinInt (gR, Vector.sub (vArr, i), Vector.sub (vArr, j))))
                    val fpsE = List.map (fn fr =>
                      Vector.tabulate (numV, fn i =>
                        Vector.tabulate (numV, fn j => evalBilinInt (fr, Vector.sub (vArr, i), Vector.sub (vArr, j))))) fRs
                    val hists = Vector.tabulate (numV, fn i =>
                      buildHist (List.tabulate (numV, fn j =>
                        (Vector.sub (Vector.sub (gp, j), j),
                         Vector.sub (Vector.sub (gp, i), j),
                         List.map (fn ep => Vector.sub (Vector.sub (ep, i), j)) fpsE))))
                  in
                    (gp, fpsE, hists)
                  end
                val (gp1, ep1, hists1) = buildTables (vArr1, g1Red, f1Red)
                val (gp2, ep2, hists2) = buildTables (vArr2, g2Red, f2Red)
                val s1 = msortCmp cmpHist (List.tabulate (numV, fn i => Vector.sub (hists1, i)))
                val s2 = msortCmp cmpHist (List.tabulate (numV, fn i => Vector.sub (hists2, i)))
              in
                if s1 <> s2 then NONE
                else
                  let
                    val (baseIdx, adjBase, detBase) = pickBasisFromVecs (m, vArr1, g1Red)
                    val t1Inv = invUnimodular t1
                    val initCands = Vector.tabulate (m, fn k =>
                      let
                        val targetH = Vector.sub (hists1, Vector.sub (baseIdx, k))
                        fun collect (x, acc) =
                          if x < 0 then acc
                          else if Vector.sub (hists2, x) = targetH then collect (x - 1, x :: acc)
                          else collect (x - 1, acc)
                      in
                        collect (numV - 1, [])
                      end)

                    fun extrasMatch (b1, b2, u1, u2) =
                      let
                        fun loop ([], []) = true
                          | loop (e1 :: r1, e2 :: r2) =
                              Vector.sub (Vector.sub (e1, b1), b2) = Vector.sub (Vector.sub (e2, u1), u2) andalso
                              Vector.sub (Vector.sub (e1, b2), b1) = Vector.sub (Vector.sub (e2, u2), u1) andalso
                              loop (r1, r2)
                          | loop _ = false
                      in
                        loop (ep1, ep2)
                      end

                    fun filterAbove (k : int, uk : int, curCands : int list vector) : int list vector option =
                      let
                        val bk = Vector.sub (baseIdx, k)
                        fun go (j, acc) =
                          if j >= m then SOME (Vector.fromList (List.rev acc))
                          else if j <= k then go (j + 1, [] :: acc)
                          else
                            let
                              val bj = Vector.sub (baseIdx, j)
                              val reqG = Vector.sub (Vector.sub (gp1, bj), bk)
                              val filtered = List.filter (fn x =>
                                Vector.sub (Vector.sub (gp2, x), uk) = reqG andalso
                                extrasMatch (bj, bk, x, uk)) (Vector.sub (curCands, j))
                            in
                              case filtered of
                                [] => NONE
                              | _ => go (j + 1, filtered :: acc)
                            end
                      in
                        go (0, [])
                      end

                    fun checkLeaf (chosenRev : int list) : IntMat.t option =
                      let
                        val chosen = Vector.fromList (List.rev chosenRev)
                        val wMat = IntMat.fromRows (Vector.tabulate (m, fn i => Vector.sub (vArr2, Vector.sub (chosen, i))))
                        val numMat = IntMat.mul (adjBase, wMat)
                        fun allDiv (i, j) =
                          if i >= m then true
                          else if j >= m then allDiv (i + 1, 0)
                          else if IntInf.rem (IntMat.sub (numMat, i, j), detBase) <> zeroI then false
                          else allDiv (i, j + 1)
                      in
                        if not (allDiv (0, 0)) then NONE
                        else
                          let
                            val mPrime = IntMat.tabulate (m, m, fn (i, j) =>
                              IntInf.quot (IntMat.sub (numMat, i, j), detBase))
                            val detM = IntMat.det mPrime
                          in
                            if IntInf.abs detM <> oneI then NONE
                            else
                              let
                                val mPT = IntMat.transpose mPrime
                                val okG = IntMat.mul (mPrime, IntMat.mul (g2Red, mPT)) = g1Red
                                val okE = ListPair.all (fn (e1, e2) =>
                                  IntMat.mul (mPrime, IntMat.mul (e2, mPT)) = e1) (f1Red, f2Red)
                              in
                                if okG andalso okE then
                                  let
                                    val mOrig = IntMat.mul (t1Inv, IntMat.mul (mPrime, t2))
                                    val mOT = IntMat.transpose mOrig
                                  in
                                    if IntMat.mul (mOrig, IntMat.mul (g2, mOT)) = g1 andalso
                                       ListPair.all (fn (e1, e2) =>
                                         IntMat.mul (mOrig, IntMat.mul (e2, mOT)) = e1) (extras1, extras2)
                                    then SOME mOrig
                                    else NONE
                                  end
                                else NONE
                              end
                          end
                      end

                    fun search (k : int, chosenRev : int list, curCands : int list vector) : IntMat.t option =
                      if k >= m then checkLeaf chosenRev
                      else
                        let
                          fun tryList [] = NONE
                            | tryList (u :: us) =
                                case filterAbove (k, u, curCands) of
                                  NONE => tryList us
                                | SOME nxt =>
                                    case search (k + 1, u :: chosenRev, nxt) of
                                      SOME res => SOME res
                                    | NONE => tryList us
                        in
                          tryList (Vector.sub (curCands, k))
                        end
                  in
                    search (0, [], initCands)
                  end
              end
          end
      end

    fun clearCommonPair (m1 : RatMat.t, m2 : RatMat.t) : IntMat.t * IntMat.t =
      let
        val (i1, d1) = RatMat.clearDenom m1
        val (i2, d2) = RatMat.clearDenom m2
        val d = lcmInf (d1, d2)
        val s1 = IntInf.quot (d, d1)
        val s2 = IntInf.quot (d, d2)
      in
        (if s1 = oneI then i1 else IntMat.scale (s1, i1),
         if s2 = oneI then i2 else IntMat.scale (s2, i2))
      end
  in
    fun isIsometric (l1 as Lat r1, l2 as Lat r2) : Nf.elt vector vector option =
      if not (isDefinite l1) orelse not (isDefinite l2) then
        E.raiseError (E.Domain, "NfLattice.isIsometric", "both lattices must be totally positive definite")
      else if #kind r1 <> #kind r2 orelse not (sameBaseField (#nf r1, #nf r2))
              orelse not (sameInvOpt (#invMat r1, #invMat r2)) then NONE
      else if Vector.length (#gram r1) <> Vector.length (#gram r2) then NONE
      else if Vector.length (#gram r1) = 0 then SOME (Vector.fromList [])
      else if volumeIdeal l1 <> volumeIdeal l2 orelse scaleIdeal l1 <> scaleIdeal l2
              orelse normIdeal l1 <> normIdeal l2 then NONE
      else
        let
          val k = #nf r1
          val d = Nf.degree k
          val n = Vector.length (#gram r1)
          val (u1, forms1) = traceFormsRat l1
          val (u2, forms2) = traceFormsRat l2
          val paired = ListPair.map clearCommonPair (forms1, forms2)
          val intForms1 = List.map #1 paired
          val intForms2 = List.map #2 paired
        in
          case qfIsomWithExtra (List.hd intForms1, List.tl intForms1,
                                List.hd intForms2, List.tl intForms2) of
            NONE => NONE
          | SOME mZ =>
              case liftZMapToK (k, d, n, u1, u2, mZ) of
                NONE => NONE
              | SOME uK =>
                  let
                    val checkG = matMulK (k, matMulK (k, uK, #gram r2), matConjTrans (#invMat r1, uK))
                  in
                    if checkG = #gram r1 then SOME uK else NONE
                  end
        end
  end

  (* ---- Local pr-adic Jordan decompositions, local isometry, and genus ---- *)

  fun canonicalPrime (k : Nf.t, pr : Nf.prime_ideal) : Nf.prime_ideal =
    let
      val prIdl = Ideal.fromPrime (k, pr)
      val prs = Ideal.primeDec (k, #p pr, NONE)
    in
      case List.find (fn q => Ideal.fromPrime (k, q) = prIdl) prs of
        SOME q => q
      | NONE => E.raiseError (E.Domain, "NfLattice.canonicalPrime", "prime ideal does not belong to field")
    end

  fun canonicalUniformizer (k : Nf.t, pr : Nf.prime_ideal) : Nf.elt =
    let
      val prCan = canonicalPrime (k, pr)
    in
      Ideal.appr (k, Ideal.fromPrime (k, prCan))
    end

  fun classifyPrimeSplit (k : Nf.t, kind : form_kind, invMatOpt : IntMat.t option, pr : Nf.prime_ideal)
        : prime_split * Nf.prime_ideal option =
    case kind of
      Quadratic => (QuadraticPrime, NONE)
    | Hermitian =>
        let
          val prIdl = Ideal.fromPrime (k, pr)
          val prBarIdl = conjIdeal (k, invMatOpt, prIdl)
        in
          if prBarIdl <> prIdl then
            let
              val prs = Ideal.primeDec (k, #p pr, NONE)
              val prBarOpt = List.find (fn q => Ideal.fromPrime (k, q) = prBarIdl) prs
            in
              (Split, prBarOpt)
            end
          else
            let
              val mp = Nf.modPrInit (k, pr)
              val d = Nf.degree k
              fun hasNonTriv i =
                if i >= d then false
                else
                  let
                    val wi = basisElt (k, i)
                    val swi = applyInvMat (invMatOpt, wi)
                  in
                    Nf.modPr (k, wi, mp) <> Nf.modPr (k, swi, mp) orelse hasNonTriv (i + 1)
                  end
            in
              if hasNonTriv 0 then (Inert, NONE) else (Ramified, NONE)
            end
        end

  fun eltValInt (k : Nf.t, x : Nf.elt, pr : Nf.prime_ideal) : int option =
    Nf.eltVal (k, x, pr)

  fun localGramAtPrime (Lat {nf, kind, invMat, gram, pbasis}, pr : Nf.prime_ideal)
        : Nf.elt vector vector * prime_split * Nf.elt =
    let
      val prCan = canonicalPrime (nf, pr)
      val (split, prBarOpt) = classifyPrimeSplit (nf, kind, invMat, prCan)
      val n = Vector.length gram
      val pbVec = Vector.fromList pbasis
    in
      case (split, prBarOpt) of
        (Split, SOME prBar) =>
          let
            val pi1 = Ideal.chinese (nf, [(prCan, 2, canonicalUniformizer (nf, prCan)),
                                          (prBar, 1, Nf.one nf)], NONE)
            val pi1Bar = applyInvMat (invMat, pi1)
            val rows = Vector.tabulate (n, fn i =>
              let
                val (ai, vi) = Vector.sub (pbVec, i)
                val v1 = Ideal.valAt (nf, ai, prCan)
                val v2 = Ideal.valAt (nf, ai, prBar)
                val sc = Nf.eltMul (nf, Nf.eltPow (nf, pi1, IntInf.fromInt v1),
                                        Nf.eltPow (nf, pi1Bar, IntInf.fromInt v2))
              in
                vecScaleK (nf, sc, vi)
              end)
          in
            (basisGramK (nf, invMat, gram, rows), Split, pi1)
          end
      | _ =>
          let
            val pi = canonicalUniformizer (nf, prCan)
            val rows = Vector.tabulate (n, fn i =>
              let
                val (ai, vi) = Vector.sub (pbVec, i)
                val va = Ideal.valAt (nf, ai, prCan)
                val sc = Nf.eltPow (nf, pi, IntInf.fromInt va)
              in
                vecScaleK (nf, sc, vi)
              end)
          in
            (basisGramK (nf, invMat, gram, rows), split, pi)
          end
    end

  fun residueLegendre (k : Nf.t, pr : Nf.prime_ideal, mp : Nf.modpr, u : Nf.elt) : int =
    let
      val p = #p pr
      val f = #f pr
      val q = powInf (p, f)
      val halfQm1 = IntInf.quot (IntInf.- (q, oneI), twoI)
      val r = Nf.eltPowModPr (k, u, halfQm1, mp)
    in
      if Nf.modPr (k, r, mp) = Nf.modPr (k, Nf.one k, mp) then 1 else ~1
    end

  (* Exact valuation of quadratic defect d(u) for pr-unit u at dyadic prime pr | 2:
     returns NONE if u is a square in K_pr (defect = 0), or SOME k in [1, 2*e] (defect = pr^k). *)
  fun dyadicUnitDefect (k : Nf.t, pr : Nf.prime_ideal, pi : Nf.elt, mp : Nf.modpr, uIn : Nf.elt) : int option =
    let
      val e = #e pr
      val f = #f pr
      val sqRootExp = powInf (twoI, f - 1)
      fun sqrtModPr (a : Nf.elt) : Nf.elt =
        Nf.eltPowModPr (k, a, sqRootExp, mp)
      val piPows = Vector.tabulate (2 * e + 2, fn j => Nf.eltPow (k, pi, IntInf.fromInt j))
      val s0 = sqrtModPr uIn
      val u0 = Nf.eltDiv (k, uIn, Nf.eltMul (k, s0, s0))
      fun step (cur : Nf.elt) : int option =
        let
          val df = Nf.eltSub (k, cur, Nf.one k)
        in
          case eltValInt (k, df, pr) of
            NONE => NONE
          | SOME v =>
              if v > 2 * e then NONE
              else if v = 2 * e then
                if Nf.isLocalPower (k, pr, cur, 2) then NONE else SOME (2 * e)
              else if v mod 2 = 1 then SOME v
              else
                let
                  val m = v div 2
                  val c = Nf.eltDiv (k, df, Vector.sub (piPows, v))
                  val r = sqrtModPr c
                  val sq = Nf.eltAdd (k, Nf.one k, Nf.eltMul (k, r, Vector.sub (piPows, m)))
                  val nxt = Nf.eltDiv (k, cur, Nf.eltMul (k, sq, sq))
                in
                  step nxt
                end
        end
    in
      step u0
    end

  fun dyadicDefectVal (k : Nf.t, pr : Nf.prime_ideal, pi : Nf.elt, mp : Nf.modpr, a : Nf.elt) : int option =
    case eltValInt (k, a, pr) of
      NONE => NONE
    | SOME va =>
        if va mod 2 <> 0 then SOME va
        else
          let val u = if va = 0 then a else Nf.eltDiv (k, a, Nf.eltPow (k, pi, IntInf.fromInt va)) in
            case dyadicUnitDefect (k, pr, pi, mp, u) of
              NONE => NONE
            | SOME d => SOME (va + d)
          end

  (* Orthogonal diagonalization over K (returning list of nonzero diagonal entries) *)
  fun diagOverK (k : Nf.t, m : Nf.elt vector vector) : Nf.elt list =
    let
      fun loop (mat : Nf.elt vector vector, acc : Nf.elt list) : Nf.elt list =
        let val n = Vector.length mat in
          if n = 0 then List.rev acc
          else
            let
              fun findDiag i =
                if i >= n then NONE
                else if not (isZeroElt (Vector.sub (Vector.sub (mat, i), i))) then SOME i
                else findDiag (i + 1)
              val (mat1, pivIdx) =
                case findDiag 0 of
                  SOME i => (mat, i)
                | NONE =>
                    let
                      fun findOff (i, j) =
                        if i >= n then E.raiseError (E.Singular, "NfLattice.diagOverK", "zero matrix")
                        else if j >= n then findOff (i + 1, i + 2)
                        else if not (isZeroElt (Vector.sub (Vector.sub (mat, i), j))) then (i, j)
                        else findOff (i, j + 1)
                      val (bi, bj) = findOff (0, 1)
                      val sheared = Vector.tabulate (n, fn i =>
                        Vector.tabulate (n, fn j =>
                          let
                            val base = Vector.sub (Vector.sub (mat, i), j)
                            val r1 = if i = bi then Nf.eltAdd (k, base, Vector.sub (Vector.sub (mat, bj), j)) else base
                            val r2 =
                              if j = bi then
                                let
                                  val cAdd =
                                    if i = bi then Nf.eltAdd (k, Vector.sub (Vector.sub (mat, bi), bj),
                                                                 Vector.sub (Vector.sub (mat, bj), bj))
                                    else Vector.sub (Vector.sub (mat, i), bj)
                                in Nf.eltAdd (k, r1, cAdd) end
                              else r1
                          in r2 end))
                    in
                      (sheared, bi)
                    end
              fun swapIdx x = if x = 0 then pivIdx else if x = pivIdx then 0 else x
              val mat2 = Vector.tabulate (n, fn i =>
                let val ri = Vector.sub (mat1, swapIdx i) in
                  Vector.tabulate (n, fn j => Vector.sub (ri, swapIdx j))
                end)
              val piv = Vector.sub (Vector.sub (mat2, 0), 0)
            in
              if n = 1 then List.rev (piv :: acc)
              else
                let
                  val mNext = Vector.tabulate (n - 1, fn i =>
                    let val fac = Nf.eltDiv (k, Vector.sub (Vector.sub (mat2, i + 1), 0), piv) in
                      Vector.tabulate (n - 1, fn j =>
                        Nf.eltSub (k, Vector.sub (Vector.sub (mat2, i + 1), j + 1),
                                      Nf.eltMul (k, fac, Vector.sub (Vector.sub (mat2, 0), j + 1))))
                    end)
                in
                  loop (mNext, piv :: acc)
                end
            end
        end
    in
      loop (m, [])
    end

  fun hasseWittAtPr (k : Nf.t, pr : Nf.prime_ideal, m : Nf.elt vector vector) : int =
    let
      val ds = Vector.fromList (diagOverK (k, m))
      val n = Vector.length ds
      fun loop (i, j, acc) =
        if i >= n then acc
        else if j >= n then loop (i + 1, i + 2, acc)
        else loop (i, j + 1, acc * Nf.hilbert (k, Vector.sub (ds, i), Vector.sub (ds, j), SOME pr))
    in
      loop (0, 1, 1)
    end

  (* Internal rich Jordan splitting preserving block matrices for exact local isometry *)
  type raw_jordan_comp = {
    scale : int,
    dim : int,
    gram : Nf.elt vector vector,
    sign : int,
    normVal : int,
    weightVal : int option,
    isEven : bool,
    normGen : Nf.elt option
  }

  fun blockDirectSum (k : Nf.t, m1 : Nf.elt vector vector, m2 : Nf.elt vector vector) : Nf.elt vector vector =
    let
      val n1 = Vector.length m1
      val n2 = Vector.length m2
      val z = Nf.zero k
    in
      Vector.tabulate (n1 + n2, fn i =>
        Vector.tabulate (n1 + n2, fn j =>
          if i < n1 andalso j < n1 then Vector.sub (Vector.sub (m1, i), j)
          else if i >= n1 andalso j >= n1 then Vector.sub (Vector.sub (m2, i - n1), j - n1)
          else z))
    end

  fun sortByScale (xs : (int * 'a) list) : (int * 'a) list =
    let
      fun ins (p as (s, _), []) = [p]
        | ins (p as (s, _), q as (s0, _) :: rest) =
            if s < s0 then p :: q else (s0, #2 (hd q)) :: ins (p, rest)
    in
      List.foldl ins [] xs
    end

  fun groupScaleBlocks (k : Nf.t, pieces : (int * Nf.elt vector vector) list)
        : (int * Nf.elt vector vector) list =
    let
      fun addPiece ((s, blk), []) = [(s, blk)]
        | addPiece ((s, blk), (s0, b0) :: rest) =
            if s = s0 then (s0, blockDirectSum (k, b0, blk)) :: rest
            else if s < s0 then (s, blk) :: (s0, b0) :: rest
            else (s0, b0) :: addPiece ((s, blk), rest)
    in
      List.foldl addPiece [] pieces
    end

  fun minValEntry (k : Nf.t, pr : Nf.prime_ideal, m : Nf.elt vector vector) : int * int * int =
    let
      val n = Vector.length m
      fun scan (i, j, best) =
        if i >= n then Option.valOf best
        else if j >= n then scan (i + 1, i + 1, best)
        else
          case eltValInt (k, Vector.sub (Vector.sub (m, i), j), pr) of
            NONE => scan (i, j + 1, best)
          | SOME v =>
              (case best of
                 NONE => scan (i, j + 1, SOME (v, i, j))
               | SOME (bv, _, _) =>
                   if v < bv then scan (i, j + 1, SOME (v, i, j))
                   else scan (i, j + 1, best))
    in
      scan (0, 0, NONE)
    end

  fun splitPiecesSymmetricOrHerm (k : Nf.t, pr : Nf.prime_ideal, invMatOpt : IntMat.t option,
                                  allowShear : bool, gLoc : Nf.elt vector vector)
        : (int * Nf.elt vector vector) list =
    let
      val mpOpt = if allowShear andalso Option.isSome invMatOpt then SOME (Nf.modPrInit (k, pr)) else NONE
      val d = Nf.degree k
      fun findTraceUnitShear (offVal : Nf.elt, s : int, pi : Nf.elt) : Nf.elt option =
        let
          val scaledOff = if s = 0 then offVal else Nf.eltDiv (k, offVal, Nf.eltPow (k, pi, IntInf.fromInt s))
          fun tryIdx i =
            if i >= d then NONE
            else
              let
                val wi = basisElt (k, i)
                val prod = Nf.eltMul (k, wi, scaledOff)
                val tr = Nf.eltAdd (k, prod, applyInvMat (invMatOpt, prod))
              in
                case eltValInt (k, tr, pr) of
                  SOME 0 => SOME wi
                | _ => tryIdx (i + 1)
              end
        in
          tryIdx 0
        end
      val pi = canonicalUniformizer (k, pr)

      fun loop (m : Nf.elt vector vector, acc : (int * Nf.elt vector vector) list) =
        let val n = Vector.length m in
          if n = 0 then groupScaleBlocks (k, acc)
          else
            let
              val (q, bi, bj) = minValEntry (k, pr, m)
              fun findDiag i =
                if i >= n then NONE
                else
                  case eltValInt (k, Vector.sub (Vector.sub (m, i), i), pr) of
                    SOME v => if v = q then SOME i else findDiag (i + 1)
                  | NONE => findDiag (i + 1)
              val diagOpt = findDiag 0
              val shearRes =
                case diagOpt of
                  SOME di => SOME (m, di)
                | NONE =>
                    if not allowShear then NONE
                    else
                      let
                        val coeffOpt =
                          case invMatOpt of
                            NONE => SOME (Nf.one k)
                          | SOME _ =>
                              let val _ = mpOpt in
                                findTraceUnitShear (Vector.sub (Vector.sub (m, bi), bj), q, pi)
                              end
                      in
                        case coeffOpt of
                          NONE => NONE
                        | SOME lam =>
                            let
                              val lamBar = applyInvMat (invMatOpt, lam)
                              val mSh = Vector.tabulate (n, fn i =>
                                Vector.tabulate (n, fn j =>
                                  let
                                    val base = Vector.sub (Vector.sub (m, i), j)
                                    val r1 =
                                      if i = bi then
                                        Nf.eltAdd (k, base, Nf.eltMul (k, lam, Vector.sub (Vector.sub (m, bj), j)))
                                      else base
                                    val r2 =
                                      if j = bi then
                                        let
                                          val colTerm =
                                            if i = bi then
                                              Nf.eltAdd (k, Vector.sub (Vector.sub (m, bi), bj),
                                                            Nf.eltMul (k, lam, Vector.sub (Vector.sub (m, bj), bj)))
                                            else Vector.sub (Vector.sub (m, i), bj)
                                        in
                                          Nf.eltAdd (k, r1, Nf.eltMul (k, lamBar, colTerm))
                                        end
                                      else r1
                                  in r2 end))
                            in
                              SOME (mSh, bi)
                            end
                      end
            in
              case shearRes of
                SOME (m1, di) =>
                  let
                    fun idxMap x = if x = 0 then di else if x = di then 0 else x
                    val m2 = Vector.tabulate (n, fn i =>
                      let val ri = Vector.sub (m1, idxMap i) in
                        Vector.tabulate (n, fn j => Vector.sub (ri, idxMap j))
                      end)
                    val piv = Vector.sub (Vector.sub (m2, 0), 0)
                    val blk1 = Vector.fromList [Vector.fromList [piv]]
                  in
                    if n = 1 then groupScaleBlocks (k, (q, blk1) :: acc)
                    else
                      let
                        val mNext = Vector.tabulate (n - 1, fn i =>
                          let val fac = Nf.eltDiv (k, Vector.sub (Vector.sub (m2, i + 1), 0), piv) in
                            Vector.tabulate (n - 1, fn j =>
                              Nf.eltSub (k, Vector.sub (Vector.sub (m2, i + 1), j + 1),
                                            Nf.eltMul (k, fac, Vector.sub (Vector.sub (m2, 0), j + 1))))
                          end)
                      in
                        loop (mNext, (q, blk1) :: acc)
                      end
                  end
              | NONE =>
                  (* Split 2x2 modular block at (bi, bj) *)
                  let
                    val (p0, p1) = if bi < bj then (bi, bj) else (bj, bi)
                    val rest = List.filter (fn x => x <> p0 andalso x <> p1) (List.tabulate (n, fn x => x))
                    val perm = Vector.fromList (p0 :: p1 :: rest)
                    val m1 = Vector.tabulate (n, fn i =>
                      let val ri = Vector.sub (m, Vector.sub (perm, i)) in
                        Vector.tabulate (n, fn j => Vector.sub (ri, Vector.sub (perm, j)))
                      end)
                    val aa = Vector.sub (Vector.sub (m1, 0), 0)
                    val ab = Vector.sub (Vector.sub (m1, 0), 1)
                    val ba = Vector.sub (Vector.sub (m1, 1), 0)
                    val bb = Vector.sub (Vector.sub (m1, 1), 1)
                    val blk2 = Vector.fromList [Vector.fromList [aa, ab], Vector.fromList [ba, bb]]
                  in
                    if n = 2 then groupScaleBlocks (k, (q, blk2) :: acc)
                    else
                      let
                        val det2 = Nf.eltSub (k, Nf.eltMul (k, aa, bb), Nf.eltMul (k, ab, ba))
                        val inv00 = Nf.eltDiv (k, bb, det2)
                        val inv01 = Nf.eltDiv (k, eltNeg (k, ab), det2)
                        val inv10 = Nf.eltDiv (k, eltNeg (k, ba), det2)
                        val inv11 = Nf.eltDiv (k, aa, det2)
                        val mNext = Vector.tabulate (n - 2, fn i =>
                          let
                            val c0 = Vector.sub (Vector.sub (m1, i + 2), 0)
                            val c1 = Vector.sub (Vector.sub (m1, i + 2), 1)
                            val cb0 = Nf.eltAdd (k, Nf.eltMul (k, c0, inv00), Nf.eltMul (k, c1, inv10))
                            val cb1 = Nf.eltAdd (k, Nf.eltMul (k, c0, inv01), Nf.eltMul (k, c1, inv11))
                          in
                            Vector.tabulate (n - 2, fn j =>
                              let
                                val sub = Nf.eltAdd (k, Nf.eltMul (k, cb0, Vector.sub (Vector.sub (m1, 0), j + 2)),
                                                        Nf.eltMul (k, cb1, Vector.sub (Vector.sub (m1, 1), j + 2)))
                              in
                                Nf.eltSub (k, Vector.sub (Vector.sub (m1, i + 2), j + 2), sub)
                              end)
                          end)
                      in
                        loop (mNext, (q, blk2) :: acc)
                      end
                  end
            end
        end
    in
      loop (gLoc, [])
    end

  (* Split Hermitian prime: pr-adic Smith elementary divisors *)
  fun splitHermScales (k : Nf.t, pr : Nf.prime_ideal, gLoc : Nf.elt vector vector) : (int * int) list =
    let
      val n0 = Vector.length gLoc
      fun loop (m : Nf.elt vector vector, scales : int list) : int list =
        let val n = Vector.length m in
          if n = 0 then scales
          else
            let
              fun findMin (i, j, best) =
                if i >= n then Option.valOf best
                else if j >= n then findMin (i + 1, 0, best)
                else
                  case eltValInt (k, Vector.sub (Vector.sub (m, i), j), pr) of
                    NONE => findMin (i, j + 1, best)
                  | SOME v =>
                      (case best of
                         NONE => findMin (i, j + 1, SOME (v, i, j))
                       | SOME (bv, _, _) => if v < bv then findMin (i, j + 1, SOME (v, i, j)) else findMin (i, j + 1, best))
              val (q, bi, bj) = findMin (0, 0, NONE)
              fun swapR x = if x = 0 then bi else if x = bi then 0 else x
              fun swapC x = if x = 0 then bj else if x = bj then 0 else x
              val m1 = Vector.tabulate (n, fn i =>
                let val ri = Vector.sub (m, swapR i) in
                  Vector.tabulate (n, fn j => Vector.sub (ri, swapC j))
                end)
              val piv = Vector.sub (Vector.sub (m1, 0), 0)
            in
              if n = 1 then q :: scales
              else
                let
                  val mNext = Vector.tabulate (n - 1, fn i =>
                    let val fac = Nf.eltDiv (k, Vector.sub (Vector.sub (m1, i + 1), 0), piv) in
                      Vector.tabulate (n - 1, fn j =>
                        Nf.eltSub (k, Vector.sub (Vector.sub (m1, i + 1), j + 1),
                                      Nf.eltMul (k, fac, Vector.sub (Vector.sub (m1, 0), j + 1))))
                    end)
                in
                  loop (mNext, q :: scales)
                end
            end
        end
      val _ = n0
      val raw = loop (gLoc, [])
      fun addSc (s, []) = [(s, 1)]
        | addSc (s, (s0, d0) :: rest) =
            if s = s0 then (s0, d0 + 1) :: rest
            else if s < s0 then (s, 1) :: (s0, d0) :: rest
            else (s0, d0) :: addSc (s, rest)
    in
      List.foldl addSc [] raw
    end

  fun computeRawJordan (l as Lat {nf, kind, invMat, ...}, pr : Nf.prime_ideal)
        : prime_split * Nf.prime_ideal * Nf.elt * raw_jordan_comp list =
    let
      val prCan = canonicalPrime (nf, pr)
      val (gLoc, split, pi) = localGramAtPrime (l, prCan)
      val p = #p prCan
      val e = #e prCan
    in
      case split of
        Split =>
          let
            val scs = splitHermScales (nf, prCan, gLoc)
            val comps = List.map (fn (s, dim) => {
              scale = s, dim = dim, gram = Vector.fromList [], sign = 1,
              normVal = s, weightVal = NONE, isEven = false, normGen = NONE
            }) scs
          in
            (Split, prCan, pi, comps)
          end
      | Inert =>
          let
            val pieces = splitPiecesSymmetricOrHerm (nf, prCan, invMat, true, gLoc)
            val comps = List.map (fn (s, blk) => {
              scale = s, dim = Vector.length blk, gram = blk, sign = 1,
              normVal = s, weightVal = NONE, isEven = false, normGen = NONE
            }) pieces
          in
            (Inert, prCan, pi, comps)
          end
      | QuadraticPrime =>
          if p <> twoI then
            let
              val mp = Nf.modPrInit (nf, prCan)
              val pieces = splitPiecesSymmetricOrHerm (nf, prCan, NONE, true, gLoc)
              val comps = List.map (fn (s, blk) =>
                let
                  val dim = Vector.length blk
                  val detB = matDetK (nf, blk)
                  val detUnit =
                    if s * dim = 0 then detB
                    else Nf.eltDiv (nf, detB, Nf.eltPow (nf, pi, IntInf.fromInt (s * dim)))
                  val sgn = residueLegendre (nf, prCan, mp, detUnit)
                in
                  {scale = s, dim = dim, gram = blk, sign = sgn,
                   normVal = s, weightVal = NONE, isEven = false, normGen = NONE}
                end) pieces
            in
              (QuadraticPrime, prCan, pi, comps)
            end
          else
            (* Dyadic quadratic pr | 2 *)
            let
              val mp = Nf.modPrInit (nf, prCan)
              val pieces = splitPiecesSymmetricOrHerm (nf, prCan, NONE, false, gLoc)
              val comps = List.map (fn (s, blk) =>
                let
                  val dim = Vector.length blk
                  val maxNorm = s + e
                  fun scanDiag (i, bestU, bestGen) =
                    if i >= dim then (bestU, bestGen)
                    else
                      let val di = Vector.sub (Vector.sub (blk, i), i) in
                        case eltValInt (nf, di, prCan) of
                          NONE => scanDiag (i + 1, bestU, bestGen)
                        | SOME v =>
                            if v < bestU then scanDiag (i + 1, v, SOME di)
                            else scanDiag (i + 1, bestU, bestGen)
                      end
                  val (uVal, nGen) = scanDiag (0, maxNorm, NONE)
                  val isEv = (uVal >= maxNorm)
                  val wVal =
                    if isEv then maxNorm
                    else
                      let
                        val a0 = Option.valOf nGen
                        fun scanW (i, bestW) =
                          if i >= dim then bestW
                          else
                            let val di = Vector.sub (Vector.sub (blk, i), i) in
                              if isZeroElt di then scanW (i + 1, bestW)
                              else
                                let
                                  val sumD = Nf.eltAdd (nf, a0, di)
                                  val d1 =
                                    case dyadicDefectVal (nf, prCan, pi, mp, di) of
                                      NONE => maxNorm
                                    | SOME dv => dv
                                  val d2 =
                                    case dyadicDefectVal (nf, prCan, pi, mp, sumD) of
                                      NONE => maxNorm
                                    | SOME dv => dv
                                in
                                  scanW (i + 1, Int.min (bestW, Int.min (d1, d2)))
                                end
                            end
                      in
                        scanW (0, maxNorm)
                      end
                  val detB = matDetK (nf, blk)
                  val sgn =
                    if isEv andalso dim mod 2 = 0 then
                      let
                        val m = dim div 2
                        val signedDet = if m mod 2 = 1 then eltNeg (nf, detB) else detB
                      in
                        if Nf.isLocalPower (nf, prCan, signedDet, 2) then 1 else ~1
                      end
                    else 1
                in
                  {scale = s, dim = dim, gram = blk, sign = sgn,
                   normVal = uVal, weightVal = SOME wVal, isEven = isEv, normGen = nGen}
                end) pieces
            in
              (QuadraticPrime, prCan, pi, comps)
            end
      | Ramified =>
          if p <> twoI then
            let
              val mp = Nf.modPrInit (nf, prCan)
              val piAnti = Nf.eltSub (nf, pi, applyInvMat (invMat, pi))
              val piNorm = Nf.eltMul (nf, piAnti, applyInvMat (invMat, piAnti))
              val pieces = splitPiecesSymmetricOrHerm (nf, prCan, invMat, true, gLoc)
              val comps = List.map (fn (s, blk) =>
                let
                  val dim = Vector.length blk
                  val isOddScale = (s mod 2 <> 0)
                  val nVal = if isOddScale then s + 1 else s
                  val sgn =
                    if isOddScale then 1
                    else
                      let
                        val r = s div 2
                        val detB = matDetK (nf, blk)
                        val detUnit =
                          if r * dim = 0 then detB
                          else Nf.eltDiv (nf, detB, Nf.eltPow (nf, piNorm, IntInf.fromInt (r * dim)))
                      in
                        residueLegendre (nf, prCan, mp, detUnit)
                      end
                in
                  {scale = s, dim = dim, gram = blk, sign = sgn,
                   normVal = nVal, weightVal = NONE, isEven = isOddScale, normGen = NONE}
                end) pieces
            in
              (Ramified, prCan, piAnti, comps)
            end
          else
            (* Dyadic ramified Hermitian pr | 2 *)
            let
              val eDiff = Ideal.valAt (nf, relativeDiffIdeal (nf, invMat), prCan)
              val pieces = splitPiecesSymmetricOrHerm (nf, prCan, invMat, false, gLoc)
              val comps = List.map (fn (s, blk) =>
                let
                  val dim = Vector.length blk
                  val maxN = 2 * ((s + eDiff) div 2)
                  fun scanDiag (i, bestU) =
                    if i >= dim then bestU
                    else
                      case eltValInt (nf, Vector.sub (Vector.sub (blk, i), i), prCan) of
                        NONE => scanDiag (i + 1, bestU)
                      | SOME v => scanDiag (i + 1, Int.min (bestU, v))
                  val uVal = scanDiag (0, maxN)
                  val isEv = (uVal > s)
                in
                  {scale = s, dim = dim, gram = blk, sign = 1,
                   normVal = uVal, weightVal = NONE, isEven = isEv, normGen = NONE}
                end) pieces
            in
              (Ramified, prCan, pi, comps)
            end
    end

  fun rawToPublicBlock (c : raw_jordan_comp) : local_jordan_block = {
    scale = #scale c,
    dim = #dim c,
    sign = #sign c,
    normVal = #normVal c,
    weightVal = #weightVal c,
    isEven = #isEven c
  }

  fun localJordan (l : t, pr : Nf.prime_ideal) : local_jordan_block list =
    let
      val (_, _, _, comps) = computeRawJordan (l, pr)
    in
      List.map rawToPublicBlock comps
    end

  (* Test whether x in F = E^sigma is a local norm from E_pr^* (for ramified pr of E/Q or general E/F) *)
  fun isLocalNormRamified (k : Nf.t, invMat : IntMat.t, pr : Nf.prime_ideal, x : Nf.elt) : bool =
    let
      val d = Nf.degree k
    in
      if d = 2 then
        let
          val xQ = Vector.sub (Nf.toCoords x, 0)
          val discE = R.fromIntInf (Nf.fieldDisc k)
        in
          ArithFn.hilbert (xQ, discE, SOME (#p pr)) = 1
        end
      else
        (* General CM E/F: check whether x = N(y) locally via Hilbert symbol on fixed element *)
        let
          fun findAnti i =
            if i >= d then E.raiseError (E.Domain, "NfLattice.isLocalNormRamified", "missing anti-invariant element")
            else
              let
                val wi = basisElt (k, i)
                val diff = Nf.eltSub (k, wi, applyInvMat (SOME invMat, wi))
              in
                if not (isZeroElt diff) then diff else findAnti (i + 1)
              end
          val alpha = findAnti 0
          val delta = Nf.eltMul (k, alpha, alpha)
        in
          Nf.hilbert (k, x, delta, SOME pr) = 1
        end
    end

  (* Local isometry test at a single prime ideal pr (exact for all split/inert/ramified/dyadic cases!) *)
  fun isLocallyIsometricRaw (k : Nf.t, kind : form_kind, invMatOpt : IntMat.t option,
                             pr : Nf.prime_ideal, split : prime_split, pi : Nf.elt,
                             g1 : Nf.elt vector vector, c1 : raw_jordan_comp list,
                             g2 : Nf.elt vector vector, c2 : raw_jordan_comp list) : bool =
    let
      val p = #p pr
      val e = #e pr
      val r = List.length c1
      fun sameShape ([], []) = true
        | sameShape (a :: al, b :: bl) =
            #scale a = #scale b andalso #dim a = #dim b andalso sameShape (al, bl)
        | sameShape _ = false
    in
      if r <> List.length c2 orelse not (sameShape (c1, c2)) then false
      else if r = 0 then true
      else
        case split of
          Split => true
        | Inert => true
        | Ramified =>
            if p <> twoI then
              ListPair.all (fn (a, b) => #sign a = #sign b) (c1, c2)
            else
              (* Jacobowitz Theorem 11.4 for dyadic ramified Hermitian lattices *)
              let
                val invMat = Option.valOf invMatOpt
                val det1 = matDetK (k, g1)
                val det2 = matDetK (k, g2)
                val detRatio = Nf.eltDiv (k, det1, det2)
              in
                if not (isLocalNormRamified (k, invMat, pr, detRatio)) then false
                else
                  let
                    val eDiff = Ideal.valAt (nfOf (k), relativeDiffIdeal (k, invMatOpt), pr)
                    val v1 = Vector.fromList c1
                    val v2 = Vector.fromList c2
                    (* Canonical F-norm valuations u_i = min_j (u(L_j) + max(0, s_i - s_j)) *)
                    fun canonU (v : raw_jordan_comp vector, i : int) : int =
                      let
                        val si = #scale (Vector.sub (v, i))
                        fun go (j, best) =
                          if j >= r then best
                          else
                            let
                              val cj = Vector.sub (v, j)
                              val uj = #normVal cj div 2
                              val cand = uj + Int.max (0, si - #scale cj)
                            in
                              go (j + 1, Int.min (best, cand))
                            end
                      in
                        go (0, 1000000)
                      end
                    val u1Vec = Vector.tabulate (r, fn i => canonU (v1, i))
                    val u2Vec = Vector.tabulate (r, fn i => canonU (v2, i))
                  in
                    if u1Vec <> u2Vec then false
                    else
                      let
                        fun checkPartials (i, pDet1, pDet2) =
                          if i >= r - 1 then true
                          else
                            let
                              val b1 = Vector.sub (v1, i)
                              val b2 = Vector.sub (v2, i)
                              val d1' = Nf.eltMul (k, pDet1, matDetK (k, #gram b1))
                              val d2' = Nf.eltMul (k, pDet2, matDetK (k, #gram b2))
                              val ki = Vector.sub (u1Vec, i) + Vector.sub (u1Vec, i + 1) - #scale b1
                            in
                              if ki >= eDiff andalso
                                 not (isLocalNormRamified (k, invMat, pr, Nf.eltDiv (k, d1', d2'))) then
                                false
                              else checkPartials (i + 1, d1', d2')
                            end
                      in
                        checkPartials (0, Nf.one k, Nf.one k)
                      end
                  end
              end
        | QuadraticPrime =>
            if p <> twoI then
              ListPair.all (fn (a, b) => #sign a = #sign b) (c1, c2)
            else
              (* Dyadic quadratic: exact Conway-Sloane for Q_2 (e=1, f=1), O'Meara 93:28 for general dyadic *)
              if Nf.degree k = 1 then
                let
                  val g1R = RatMat.fromRows (Vector.tabulate (Vector.length g1, fn i =>
                    Vector.tabulate (Vector.length g1, fn j =>
                      Vector.sub (Nf.toCoords (Vector.sub (Vector.sub (g1, i), j)), 0))))
                  val g2R = RatMat.fromRows (Vector.tabulate (Vector.length g2, fn i =>
                    Vector.tabulate (Vector.length g2, fn j =>
                      Vector.sub (Nf.toCoords (Vector.sub (Vector.sub (g2, i), j)), 0))))
                  val (_, d1) = RatMat.clearDenom g1R
                  val (_, d2) = RatMat.clearDenom g2R
                  val d = lcmInf (d1, d2)
                  val (i1, _) = RatMat.clearDenom (RatMat.scale (R.fromIntInf d, g1R))
                  val (i2, _) = RatMat.clearDenom (RatMat.scale (R.fromIntInf d, g2R))
                  val s1 = LatticeExt.genusSymbol (LatticeExt.fromGram (IntMat.tabulate (IntMat.rows i1, IntMat.cols i1, fn (a, b) => IntMat.sub (i1, a, b))))
                  val s2 = LatticeExt.genusSymbol (LatticeExt.fromGram (IntMat.tabulate (IntMat.rows i2, IntMat.cols i2, fn (a, b) => IntMat.sub (i2, a, b))))
                  fun sameTwo (a, b) =
                    List.length a = List.length b andalso
                    ListPair.all (fn (x, y) => #scale x = #scale y andalso #dim x = #dim y andalso #isTypeII x = #isTypeII y) (a, b)
                in
                  sameTwo (#twoAdicBlocks s1, #twoAdicBlocks s2) andalso #twoAdicTrains s1 = #twoAdicTrains s2
                end
                handle E.Error _ =>
                  (* Indefinite Q_2 fallback via O'Meara 93:28 below *)
                  omeraDyadicLocalIsom (k, pr, pi, e, g1, c1, g2, c2)
              else
                omeraDyadicLocalIsom (k, pr, pi, e, g1, c1, g2, c2)
    end
  and nfOf (k : Nf.t) = k
  and omeraDyadicLocalIsom (k : Nf.t, pr : Nf.prime_ideal, pi : Nf.elt, e : int,
                            g1 : Nf.elt vector vector, c1 : raw_jordan_comp list,
                            g2 : Nf.elt vector vector, c2 : raw_jordan_comp list) : bool =
    let
      val r = List.length c1
      val det1 = matDetK (k, g1)
      val det2 = matDetK (k, g2)
    in
      if not (Nf.isLocalPower (k, pr, Nf.eltDiv (k, det1, det2), 2)) then false
      else if hasseWittAtPr (k, pr, g1) <> hasseWittAtPr (k, pr, g2) then false
      else
        let
          val mp = Nf.modPrInit (k, pr)
          val v1 = Vector.fromList c1
          val v2 = Vector.fromList c2
          fun canonUW (v : raw_jordan_comp vector, i : int) : int * int * Nf.elt option =
            let
              val si = #scale (Vector.sub (v, i))
              val maxW = si + e
              fun go (j, bestU, bestW, bestG) =
                if j >= r then (bestU, bestW, bestG)
                else
                  let
                    val cj = Vector.sub (v, j)
                    val shift = 2 * Int.max (0, si - #scale cj)
                    val candU = #normVal cj + shift
                    val candW = Option.getOpt (#weightVal cj, #scale cj + e) + shift
                    val (u', g') =
                      if candU < bestU then
                        (candU,
                         case #normGen cj of
                           NONE => NONE
                         | SOME a =>
                             if shift = 0 then SOME a
                             else SOME (Nf.eltMul (k, a, Nf.eltPow (k, pi, IntInf.fromInt shift))))
                      else (bestU, bestG)
                  in
                    go (j + 1, u', Int.min (bestW, candW), g')
                  end
            in
              go (0, maxW, maxW, NONE)
            end
          val uw1 = Vector.tabulate (r, fn i => canonUW (v1, i))
          val uw2 = Vector.tabulate (r, fn i => canonUW (v2, i))
          fun checkUW i =
            if i >= r then true
            else
              let
                val (u1, w1, g1Opt) = Vector.sub (uw1, i)
                val (u2, w2, g2Opt) = Vector.sub (uw2, i)
              in
                if u1 <> u2 orelse w1 <> w2 then false
                else if w1 > u1 then
                  case (g1Opt, g2Opt) of
                    (SOME a1, SOME a2) =>
                      let val ratio = Nf.eltDiv (k, a1, a2) in
                        case dyadicUnitDefect (k, pr, pi, mp, ratio) of
                          NONE => checkUW (i + 1)
                        | SOME dv => dv >= w1 - u1 andalso checkUW (i + 1)
                      end
                  | _ => checkUW (i + 1)
                else checkUW (i + 1)
              end
        in
          if not (checkUW 0) then false
          else
            let
              fun checkPartials (i : int, m1Acc : Nf.elt vector vector, m2Acc : Nf.elt vector vector) : bool =
                if i >= r - 1 then true
                else
                  let
                    val b1 = Vector.sub (v1, i)
                    val b2 = Vector.sub (v2, i)
                    val m1' = if i = 0 then #gram b1 else blockDirectSum (k, m1Acc, #gram b1)
                    val m2' = if i = 0 then #gram b2 else blockDirectSum (k, m2Acc, #gram b2)
                    val d1 = matDetK (k, m1')
                    val d2 = matDetK (k, m2')
                    val ratio = Nf.eltDiv (k, d1, d2)
                    val (ui, _, _) = Vector.sub (uw1, i)
                    val (ui1, _, gNextOpt) = Vector.sub (uw1, i + 1)
                    val gap = ui + ui1 - 2 * #scale b1
                    val reqDef = Int.min (2 * e + 1, gap)
                    val defOk =
                      if reqDef <= 0 then true
                      else
                        case dyadicUnitDefect (k, pr, pi, mp, ratio) of
                          NONE => true
                        | SOME dv => dv >= reqDef
                  in
                    if not defOk then false
                    else if gap > 2 * e then
                      hasseWittAtPr (k, pr, m1') = hasseWittAtPr (k, pr, m2') andalso
                      checkPartials (i + 1, m1', m2')
                    else if gap = 2 * e then
                      let
                        val aNext =
                          case gNextOpt of
                            SOME a => a
                          | NONE => Nf.eltPow (k, pi, IntInf.fromInt ui1)
                        val s1 = hasseWittAtPr (k, pr, m1')
                        val s2 = hasseWittAtPr (k, pr, m2')
                        val h1 = Nf.hilbert (k, ratio, aNext, SOME pr)
                        val h2 = Nf.hilbert (k, d2, ratio, SOME pr)
                      in
                        s1 * s2 * h1 * h2 = 1 andalso checkPartials (i + 1, m1', m2')
                      end
                    else checkPartials (i + 1, m1', m2')
                  end
            in
              checkPartials (0, Vector.fromList [], Vector.fromList [])
            end
        end
    end

  fun badPrimesForLattice (l as Lat {nf, kind, invMat, ...}) : Nf.prime_ideal list =
    let
      val vol = volumeIdeal l
      val sc = scaleIdeal l
      val (vNum, vDen) = Ideal.numDen (nf, vol)
      val (sNum, sDen) = Ideal.numDen (nf, sc)
      val n1 = R.num (Ideal.norm (nf, vNum))
      val n2 = R.num (Ideal.norm (nf, vDen))
      val n3 = R.num (Ideal.norm (nf, sNum))
      val n4 = R.num (Ideal.norm (nf, sDen))
      val prod = IntInf.* (IntInf.* (twoI, IntInf.abs (Nf.fieldDisc nf)),
                           IntInf.* (IntInf.* (n1, n2), IntInf.* (n3, n4)))
      val {factors, ...} = FactorInt.factorInt prod
      val ratPrimes = List.map #1 factors
      val allPrs = List.concat (List.map (fn p => Ideal.primeDec (nf, p, NONE)) ratPrimes)
      (* For Hermitian split pairs {pr, prBar}, keep canonical representative once *)
      fun dedup ([], seenIdls, acc) = List.rev acc
        | dedup (pr :: rest, seenIdls, acc) =
            let val idl = Ideal.fromPrime (nf, pr) in
              if List.exists (fn s => s = idl) seenIdls then dedup (rest, seenIdls, acc)
              else
                case kind of
                  Quadratic => dedup (rest, idl :: seenIdls, pr :: acc)
                | Hermitian =>
                    let val idlBar = conjIdeal (nf, invMat, idl) in
                      dedup (rest, idl :: idlBar :: seenIdls, pr :: acc)
                    end
            end
    in
      dedup (allPrs, [], [])
    end

  fun genus (l as Lat {gram, ...}) : genus_symbol =
    let
      val prs = badPrimesForLattice l
      val syms = List.map (fn pr =>
        let val (sp, prCan, _, comps) = computeRawJordan (l, pr) in
          {prime = prCan, split = sp, blocks = List.map rawToPublicBlock comps}
        end) prs
    in
      {
        kind = formKind l,
        rank = Vector.length gram,
        volumeIdeal = volumeIdeal l,
        scaleIdeal = scaleIdeal l,
        normIdeal = normIdeal l,
        isDefinite = isDefinite l,
        localSymbols = syms
      }
    end

  fun isSameGenus (l1 as Lat r1, l2 as Lat r2) : bool =
    if #kind r1 <> #kind r2 orelse not (sameBaseField (#nf r1, #nf r2))
       orelse not (sameInvOpt (#invMat r1, #invMat r2)) then false
    else if Vector.length (#gram r1) <> Vector.length (#gram r2) then false
    else if Vector.length (#gram r1) = 0 then true
    else if isDefinite l1 <> isDefinite l2 then false
    else if volumeIdeal l1 <> volumeIdeal l2 orelse scaleIdeal l1 <> scaleIdeal l2
            orelse normIdeal l1 <> normIdeal l2 then false
    else
      let
        val k = #nf r1
        val prs = badPrimesForLattice l1
      in
        List.all (fn pr =>
          let
            val (sp1, prCan, pi, c1) = computeRawJordan (l1, pr)
            val (g1, _, _) = localGramAtPrime (l1, prCan)
            val (_, _, _, c2) = computeRawJordan (l2, prCan)
            val (g2, _, _) = localGramAtPrime (l2, prCan)
          in
            isLocallyIsometricRaw (k, #kind r1, #invMat r1, prCan, sp1, pi, g1, c1, g2, c2)
          end) prs
      end

  (* ---- Finite residue field projective enumeration helpers ---- *)

  (* Enumerate lifts of all elements of O_K / pr from its free F_p-basis *)
  fun allFFElems (k : Nf.t, pr : Nf.prime_ideal, _ : Nf.modpr) : Nf.elt list =
    let
      val p = #p pr
      val f = #f pr
      val pInt = IntInf.toInt p
      val prHnf = #1 (Ideal.toMatrix (Ideal.fromPrime (k, pr)))
      val deg = Nf.degree k
      fun findFree (j, acc) =
        if j >= deg then List.rev acc
        else if IntMat.sub (prHnf, j, j) = p then findFree (j + 1, j :: acc)
        else findFree (j + 1, acc)
      val freeCols = Vector.fromList (findFree (0, []))
      fun recCoords (pos : int, cur : IntInf.int list) : Nf.elt list =
        if pos >= f then
          let
            val arr = Array.array (deg, R.zero)
            fun fill (_, []) = ()
              | fill (i, c :: cs) =
                  (Array.update (arr, Vector.sub (freeCols, i), R.fromIntInf c);
                   fill (i + 1, cs))
            val () = fill (0, List.rev cur)
          in
            [Nf.fromCoords (Array.vector arr)]
          end
        else
          List.concat (List.tabulate (pInt, fn dVal =>
            recCoords (pos + 1, IntInf.fromInt dVal :: cur)))
    in
      recCoords (0, [])
    end

  fun foldProjectiveVectors (k : Nf.t, pr : Nf.prime_ideal, mp : Nf.modpr, n : int,
                             init : 'a, f : Nf.elt vector * 'a -> 'a * bool) : 'a =
    let
      val elems = allFFElems (k, pr, mp)
      val z = Nf.zero k
      val one = Nf.one k
      fun loopLead (lead : int, acc : 'a) : 'a =
        if lead >= n then acc
        else
          let
            val tailLen = n - lead - 1
            fun recTail (pos : int, revTail : Nf.elt list, curAcc : 'a) : 'a * bool =
              if pos >= tailLen then
                let
                  val tail = List.rev revTail
                  val v = Vector.tabulate (n, fn i =>
                    if i < lead then z
                    else if i = lead then one
                    else List.nth (tail, i - lead - 1))
                in
                  f (v, curAcc)
                end
              else
                let
                  fun loopE ([], a0) = (a0, false)
                    | loopE (c :: cs, a0) =
                        let val (a1, stop) = recTail (pos + 1, c :: revTail, a0) in
                          if stop then (a1, true) else loopE (cs, a1)
                        end
                in
                  loopE (elems, curAcc)
                end
            val (acc', stopped) = recTail (0, [], acc)
          in
            if stopped then acc' else loopLead (lead + 1, acc')
          end
    in
      loopLead (0, init)
    end

  fun projectiveVectors (k : Nf.t, pr : Nf.prime_ideal, mp : Nf.modpr, n : int, maxLines : int)
        : Nf.elt vector list =
    let
      val q = powInf (#p pr, #f pr)
      val est = IntInf.quot (IntInf.- (powInf (q, n), oneI), IntInf.- (q, oneI))
      val () =
        if IntInf.> (est, IntInf.fromInt maxLines) then
          E.raiseError (E.Budget, "NfLattice.projectiveVectors",
            "projective space P^{n-1}(F_q) exceeds budget")
        else ()
    in
      List.rev (foldProjectiveVectors (k, pr, mp, n, [], fn (v, acc) => (v :: acc, false)))
    end

  (* ---- Exact special values of zeta_F(1 - k) and L(1 - k, chi) ---- *)

  local
    (* Exact rational |L(1 - k, chi_d0)| for fundamental discriminant d0 <> 1 with sign(d0) = (-1)^k *)
    fun absDirichletLNeg (k : int, d0 : IntInf.int) : R.t =
      if k = 1 then
        let
          val h = Qfb.classNo d0
          val w =
            if d0 = IntInf.fromInt ~3 then IntInf.fromInt 6
            else if d0 = IntInf.fromInt ~4 then fourI
            else twoI
        in
          R.make (IntInf.* (twoI, h), w)
        end
      else
        let
          val f = IntInf.abs d0
          val cap = IntInf.fromInt (#maxIters MathBudget.default)
          val () =
            if IntInf.> (f, cap) then
              E.raiseError (E.Budget, "NfLattice.mass",
                "Dirichlet conductor exceeds exact Bernoulli evaluation budget")
            else ()
          val fInt = IntInf.toInt f
          val sums = Array.array (k + 1, zeroI)
          fun loopA a =
            if a >= fInt then ()
            else
              let
                val aInf = IntInf.fromInt a
                val chi = ArithFn.kronecker (d0, aInf)
              in
                if chi <> 0 then
                  let
                    val chiInf = IntInf.fromInt chi
                    fun updR (r, pwr) =
                      if r > k then ()
                      else
                        (Array.update (sums, r, IntInf.+ (Array.sub (sums, r), IntInf.* (chiInf, pwr)));
                         updR (r + 1, IntInf.* (pwr, aInf)))
                  in
                    updR (0, oneI)
                  end
                else ();
                loopA (a + 1)
              end
          val () = loopA 1
          val kInf = IntInf.fromInt k
          fun sumJ (j, acc) =
            if j > k then acc
            else
              let val bj = Comb.bernFrac j in
                if R.isZero bj then sumJ (j + 1, acc)
                else
                  let
                    val bin = R.fromIntInf (Comb.binomial (kInf, j))
                    val fPow = powRat (R.fromIntInf f, j - 1)
                    val sr = R.fromIntInf (Array.sub (sums, k - j))
                  in
                    sumJ (j + 1, R.+ (acc, R.* (R.* (bin, bj), R.* (fPow, sr))))
                  end
              end
          val bkChi = R.abs (sumJ (0, R.zero))
        in
          R./ (bkChi, R.fromInt k)
        end

    fun absRiemannZetaNeg (k : int) : R.t =
      (* |zeta(1 - k)| = |B_k| / k for even k >= 2 *)
      R./ (R.abs (Comb.bernFrac k), R.fromInt k)

    fun absDedekindZetaNeg (fField : Nf.t, k : int) : R.t =
      let val d = Nf.degree fField in
        if d = 1 then absRiemannZetaNeg k
        else if d = 2 then
          let val df = Nf.fieldDisc fField in
            R.* (absRiemannZetaNeg k, absDirichletLNeg (k, df))
          end
        else
          E.raiseError (E.Unsupported, "NfLattice.mass",
            "exact Dedekind zeta values at negative integers currently implemented for degree <= 2 totally real fields")
      end

    (* Check if delta in real quadratic F has delta = c * s^2 with c in Q^x *)
    fun extractRatSquareClassQuad (fField : Nf.t, delta : Nf.elt) : IntInf.int option =
      let
        val nrm = Nf.eltNorm (fField, delta)
        val sn = MathBits.isSquare (R.num nrm)
        val sd = MathBits.isSquare (R.den nrm)
      in
        case (sn, sd) of
          (SOME rn, SOME rd) =>
            let
              val r = R.make (rn, rd)
              val tr = Nf.eltTrace (fField, delta)
              val c1 = R.+ (tr, R.* (R.fromInt 2, r))
              val c = if not (R.isZero c1) then c1 else R.- (tr, R.* (R.fromInt 2, r))
              val cInt = IntInf.* (R.num c, R.den c)
            in
              SOME (#1 (ArithFn.coreDisc cInt))
            end
        | _ => NONE
      end

    fun absQuadHeckeLNeg (fField : Nf.t, m : int, delta : Nf.elt) : R.t =
      let val d = Nf.degree fField in
        if d = 1 then
          let
            val qVal = Vector.sub (Nf.toCoords delta, 0)
            val d0 = #1 (ArithFn.coreDisc (IntInf.* (R.num qVal, R.den qVal)))
          in
            if d0 = oneI then absRiemannZetaNeg m
            else absDirichletLNeg (m, d0)
          end
        else if d = 2 then
          if Option.isSome (Nf.eltIsSquare (fField, delta)) then
            absDedekindZetaNeg (fField, m)
          else
            case extractRatSquareClassQuad (fField, delta) of
              SOME d1 =>
                let
                  val df = Nf.fieldDisc fField
                  val d2 = #1 (ArithFn.coreDisc (IntInf.* (df, d1)))
                  val l1 = if d1 = oneI then absRiemannZetaNeg m else absDirichletLNeg (m, d1)
                  val l2 = if d2 = oneI then absRiemannZetaNeg m else absDirichletLNeg (m, d2)
                in
                  R.* (l1, l2)
                end
            | NONE =>
                E.raiseError (E.Unsupported, "NfLattice.mass",
                  "non-biquadratic even-rank discriminant extension over real quadratic field requires Shintani L-values")
        else
          E.raiseError (E.Unsupported, "NfLattice.mass",
            "even-rank quadratic mass over degree >= 3 totally real fields is not supported")
      end

    (* ---- Exact local mass ratio for dyadic primes via Kirschmer maximal-lattice chain ---- *)

    (* Construct Gram of index-pr overlattice M' = A + O_pr * (v / pi) where v has lead entry 1 at leadIdx *)
    fun overlatticeGram (k : Nf.t, invMatOpt : IntMat.t option, pi : Nf.elt,
                         gA : Nf.elt vector vector, v : Nf.elt vector) : Nf.elt vector vector =
      let
        val n = Vector.length gA
        fun findLead i =
          if i >= n then E.raiseError (E.Domain, "NfLattice.overlatticeGram", "zero projective vector")
          else if not (isZeroElt (Vector.sub (v, i))) then i
          else findLead (i + 1)
        val lead = findLead 0
        val invPi = Nf.eltDiv (k, Nf.one k, pi)
        val bMat = Vector.tabulate (n, fn i =>
          if i = lead then vecScaleK (k, invPi, v)
          else Vector.tabulate (n, fn j => if i = j then Nf.one k else Nf.zero k))
      in
        basisGramK (k, invMatOpt, gA, bMat)
      end

    (* Construct Gram of index-pr sublattice A' = {x in B : sum c_i x_i in pr} where c has lead entry 1 at leadIdx *)
    fun sublatticeGram (k : Nf.t, invMatOpt : IntMat.t option, pi : Nf.elt,
                        gB : Nf.elt vector vector, c : Nf.elt vector) : Nf.elt vector vector =
      let
        val n = Vector.length gB
        fun findLead i =
          if i >= n then E.raiseError (E.Domain, "NfLattice.sublatticeGram", "zero functional")
          else if not (isZeroElt (Vector.sub (c, i))) then i
          else findLead (i + 1)
        val lead = findLead 0
        val z = Nf.zero k
        val one = Nf.one k
        val bMat = Vector.tabulate (n, fn i =>
          if i = lead then
            Vector.tabulate (n, fn j => if j = lead then pi else z)
          else
            let val negCi = eltNeg (k, Vector.sub (c, i)) in
              Vector.tabulate (n, fn j =>
                if j = i then one else if j = lead then negCi else z)
            end)
      in
        basisGramK (k, invMatOpt, gB, bMat)
      end

    (* Check if a local Gram matrix satisfies the maximal-lattice integrality condition:
       - Quadratic: Phi(x, x) in 2 * O_pr (v_pr(diag) >= e) and Phi(x, y) in O_pr (v_pr(off) >= 0)
       - Hermitian: Phi(x, x) in O_{F,p} (v_pr(diag) >= 0) and Phi(x, y) in D_{E/F}^-1 (v_pr(off) >= -eDiff) *)
    fun isAdmissibleLocalGram (k : Nf.t, kind : form_kind, pr : Nf.prime_ideal, eDiff : int,
                               g : Nf.elt vector vector) : bool =
      let
        val n = Vector.length g
        val (minDiag, minOff) =
          case kind of
            Quadratic => (#e pr, 0)
          | Hermitian => (0, ~eDiff)
        fun chk (i, j) =
          if i >= n then true
          else if j >= n then chk (i + 1, i)
          else
            let val req = if i = j then minDiag else minOff in
              case eltValInt (k, Vector.sub (Vector.sub (g, i), j), pr) of
                NONE => chk (i, j + 1)
              | SOME v => v >= req andalso chk (i, j + 1)
            end
      in
        chk (0, 0)
      end

    (* Compute raw Jordan directly from a local Gram matrix gLoc *)
    fun rawJordanFromGram (k : Nf.t, kind : form_kind, invMatOpt : IntMat.t option,
                           pr : Nf.prime_ideal, split : prime_split, pi : Nf.elt,
                           gLoc : Nf.elt vector vector) : raw_jordan_comp list =
      let
        val n = Vector.length gLoc
        val ok = Ideal.fromInt (k, oneI)
        val latTmp = Lat {
          nf = k, kind = kind, invMat = invMatOpt, gram = gLoc,
          pbasis = List.tabulate (n, fn i =>
            (ok, Vector.tabulate (n, fn j => if i = j then Nf.one k else Nf.zero k)))
        }
        val (_, _, _, comps) = computeRawJordan (latTmp, pr)
        val _ = (split, pi)
      in
        comps
      end

    (* Compute exact mass(L_pr) / mass(M_max_pr) by walking index-pr overlattices up to M_max_pr *)
    fun dyadicChainRatioToMaximal (k : Nf.t, kind : form_kind, invMatOpt : IntMat.t option,
                                   pr : Nf.prime_ideal, split : prime_split, pi : Nf.elt,
                                   gStart : Nf.elt vector vector) : R.t =
      let
        val n = Vector.length gStart
        val e = #e pr
        val eDiff = case kind of Quadratic => 0 | Hermitian => Ideal.valAt (k, relativeDiffIdeal (k, invMatOpt), pr)
        val mp = Nf.modPrInit (k, pr)
        val pVecs = projectiveVectors (k, pr, mp, n, #maxIters MathBudget.default)
        (* Shift gStart by a square of uniformizer (for quad) or pi_F (for herm) so it is admissible *)
        val (minDiagReq, minOffReq) =
          case kind of
            Quadratic => (e, 0)
          | Hermitian => (0, ~eDiff)
        fun minDeficit (i, j, worst) =
          if i >= n then worst
          else if j >= n then minDeficit (i + 1, i, worst)
          else
            let val req = if i = j then minDiagReq else minOffReq in
              case eltValInt (k, Vector.sub (Vector.sub (gStart, i), j), pr) of
                NONE => minDeficit (i, j + 1, worst)
              | SOME v => minDeficit (i, j + 1, Int.max (worst, req - v))
            end
        val def = minDeficit (0, 0, 0)
        val gInit =
          if def <= 0 then gStart
          else
            let
              val shiftScale =
                case kind of
                  Quadratic =>
                    let val r = (def + 1) div 2 in
                      Nf.eltPow (k, pi, IntInf.fromInt (2 * r))
                    end
                | Hermitian =>
                    let
                      val r = (def + 1) div 2
                      val piNorm = Nf.eltMul (k, pi, applyInvMat (invMatOpt, pi))
                    in
                      Nf.eltPow (k, piNorm, IntInf.fromInt r)
                    end
            in
              Vector.map (Vector.map (fn x => Nf.eltMul (k, shiftScale, x))) gStart
            end

        fun walkUp (gCur : Nf.elt vector vector, cCur : raw_jordan_comp list, ratioAcc : R.t) : R.t =
          let
            val admOvers =
              List.mapPartial (fn v =>
                let val gOver = overlatticeGram (k, invMatOpt, pi, gCur, v) in
                  if isAdmissibleLocalGram (k, kind, pr, eDiff, gOver) then SOME gOver else NONE
                end) pVecs
          in
            case admOvers of
              [] => ratioAcc
            | gNext :: restOvers =>
                let
                  val cNext = rawJordanFromGram (k, kind, invMatOpt, pr, split, pi, gNext)
                  (* Denominator: how many admissible overlattices of gCur are locally isometric to gNext *)
                  val denCount =
                    1 + List.foldl (fn (go, cnt) =>
                      let val co = rawJordanFromGram (k, kind, invMatOpt, pr, split, pi, go) in
                        if isLocallyIsometricRaw (k, kind, invMatOpt, pr, split, pi, gNext, cNext, go, co)
                        then cnt + 1 else cnt
                      end) 0 restOvers
                  (* Numerator: how many index-pr sublattices of gNext are locally isometric to gCur *)
                  val numCount =
                    List.foldl (fn (c, cnt) =>
                      let
                        val gSub = sublatticeGram (k, invMatOpt, pi, gNext, c)
                        val cSub = rawJordanFromGram (k, kind, invMatOpt, pr, split, pi, gSub)
                      in
                        if isLocallyIsometricRaw (k, kind, invMatOpt, pr, split, pi, gCur, cCur, gSub, cSub)
                        then cnt + 1 else cnt
                      end) 0 pVecs
                  val stepRatio = R.make (IntInf.fromInt numCount, IntInf.fromInt denCount)
                in
                  walkUp (gNext, cNext, R.* (ratioAcc, stepRatio))
                end
          end

        val cInit = rawJordanFromGram (k, kind, invMatOpt, pr, split, pi, gInit)
      in
        walkUp (gInit, cInit, R.one)
      end

    (* ---- Hermitian mass over imaginary quadratic E = Q(sqrt(D)) ---- *)

    fun massHermitian (l as Lat {nf, invMat, gram, ...}) : R.t =
      let
        val d = Nf.degree nf
        val n = Vector.length gram
      in
        if d <> 2 then
          E.raiseError (E.Unsupported, "NfLattice.mass",
            "exact Hermitian mass formula is currently implemented for imaginary quadratic fields")
        else
          let
            val discE = Nf.fieldDisc nf
            (* P(n, D) = 2^(1 - n) * prod_{j=1}^n |L(1 - j, chi_D^j)| *)
            fun prodL (j, acc) =
              if j > n then acc
              else
                let
                  val term =
                    if j mod 2 = 0 then absRiemannZetaNeg j
                    else absDirichletLNeg (j, discE)
                in
                  prodL (j + 1, R.* (acc, term))
                end
            val pBase = R.* (powRat (R.fromInt 2, 1 - n), prodL (1, R.one))
            val detPhiQ = Vector.sub (Nf.toCoords (matDetK (nf, gram)), 0)
            val prs = badPrimesForLattice l

            fun hermLocalFactor (pr : Nf.prime_ideal) : R.t =
              let
                val (sp, prCan, pi, comps) = computeRawJordan (l, pr)
                val p = #p prCan
                val pQ = R.fromIntInf p
                val cVec = Vector.fromList comps
                val nb = Vector.length cVec
                fun crossSum (i, j, acc) =
                  if i >= nb then acc
                  else if j >= nb then crossSum (i + 1, i + 2, acc)
                  else
                    let
                      val ci = Vector.sub (cVec, i)
                      val cj = Vector.sub (cVec, j)
                    in
                      crossSum (i, j + 1, acc + (#scale cj - #scale ci) * (#dim ci) * (#dim cj))
                    end
              in
                case sp of
                  Split =>
                    let
                      val cr = crossSum (0, 1, 0)
                      fun prodEuler (k, lim, acc) =
                        if k > lim then acc
                        else prodEuler (k + 1, lim, R.* (acc, R.- (R.one, powRat (pQ, ~k))))
                      val num = prodEuler (1, n, R.one)
                      val den = List.foldl (fn (c, acc) => prodEuler (1, #dim c, acc)) R.one comps
                    in
                      R.* (powRat (pQ, cr), R./ (num, den))
                    end
                | Inert =>
                    let
                      val cr = crossSum (0, 1, 0)
                      fun prodEuler (k, lim, acc) =
                        if k > lim then acc
                        else
                          let val sgn = if k mod 2 = 1 then ~1 else 1 in
                            prodEuler (k + 1, lim, R.* (acc, R.- (R.one, R.* (R.fromInt sgn, powRat (pQ, ~k)))))
                          end
                      val num = prodEuler (1, n, R.one)
                      val den = List.foldl (fn (c, acc) => prodEuler (1, #dim c, acc)) R.one comps
                    in
                      R.* (powRat (pQ, cr), R./ (num, den))
                    end
                | Ramified =>
                    if p <> twoI then
                      let
                        val cr = crossSum (0, 1, 0)
                        val oddRankSum = List.foldl (fn (c, acc) =>
                          if #scale c mod 2 <> 0 then acc + #dim c else acc) 0 comps
                        val qExp = (cr - oddRankSum) div 2 + (if n mod 2 = 0 then n div 2 else 0)
                        fun prodEven (k, lim, acc) =
                          if k > lim then acc
                          else prodEven (k + 1, lim, R.* (acc, R.- (R.one, powRat (pQ, ~(2 * k)))))
                        val num = prodEven (1, n div 2, R.one)
                        val neg1Leg = if IntInf.mod (p, fourI) = threeI then ~1 else 1
                        fun blockP (c : raw_jordan_comp) : R.t =
                          let val ni = #dim c in
                            if #scale c mod 2 <> 0 then
                              prodEven (1, ni div 2, R.one)
                            else if ni mod 2 = 1 then
                              R.* (R.fromInt 2, prodEven (1, (ni - 1) div 2, R.one))
                            else
                              let
                                val m = ni div 2
                                val negPow = if m mod 2 = 1 then neg1Leg else 1
                                val eps = #sign c * negPow
                              in
                                R.* (R.* (R.fromInt 2, R.- (R.one, R.* (R.fromInt eps, powRat (pQ, ~m)))),
                                     prodEven (1, m - 1, R.one))
                              end
                          end
                        val den = List.foldl (fn (c, acc) => R.* (acc, blockP c)) R.one comps
                      in
                        R.* (powRat (pQ, qExp), R./ (num, den))
                      end
                    else
                      (* Dyadic ramified p = 2 | D_E: Gan-Hanke-Yu maximal lambda_2 * Kirschmer chain ratio *)
                      let
                        val lamMax =
                          if n mod 2 = 1 then R.make (oneI, twoI)
                          else
                            let
                              val m = n div 2
                              val signedDet = if m mod 2 = 1 then R.~ detPhiQ else detPhiQ
                              val eps = ArithFn.hilbert (signedDet, R.fromIntInf discE, SOME twoI)
                            in
                              if eps = 1 then R.one
                              else R.make (IntInf.- (powInf (twoI, m), oneI), twoI)
                            end
                        val (gLoc, _, _) = localGramAtPrime (l, prCan)
                        val chain = dyadicChainRatioToMaximal (nf, Hermitian, invMat, prCan, Ramified, pi, gLoc)
                      in
                        R.* (lamMax, chain)
                      end
                | QuadraticPrime => R.one
              end
          in
            List.foldl (fn (pr, acc) => R.* (acc, hermLocalFactor pr)) pBase prs
          end
      end

    (* ---- Quadratic mass over totally real number field F ---- *)

    fun oddQuadMassFactor (n : int, q : IntInf.int, chiVal : int, ramInE : bool,
                           comps : raw_jordan_comp list) : R.t =
      let
        val qQ = R.fromIntInf q
        fun prodEven (k, lim, acc) =
          if k > lim then acc
          else prodEven (k + 1, lim, R./ (acc, R.- (R.one, powRat (qQ, ~(2 * k)))))
        val stdP =
          if n mod 2 = 1 then prodEven (1, (n - 1) div 2, R.one)
          else
            let
              val m = n div 2
              val lFac =
                if chiVal = 0 then R.one
                else R./ (R.one, R.- (R.one, R.* (R.fromInt chiVal, powRat (qQ, ~m))))
            in
              prodEven (1, m - 1, lFac)
            end
        val neg1Leg = if IntInf.mod (q, fourI) = threeI then ~1 else 1
        val diagM =
          List.foldl (fn (c, acc) =>
            let
              val ni = #dim c
              val s = ni div 2
              val fac =
                if ni mod 2 = 1 then
                  prodEven (1, s, R.make (oneI, twoI))
                else
                  let
                    val negPow = if s mod 2 = 1 then neg1Leg else 1
                    val sigma = #sign c * negPow
                    val base = R./ (R.one, R.* (R.fromInt 2, R.- (R.one, R.* (R.fromInt sigma, powRat (qQ, ~s)))))
                  in
                    prodEven (1, s - 1, base)
                  end
            in
              R.* (acc, fac)
            end) R.one comps
        val cVec = Vector.fromList comps
        val nb = Vector.length cVec
        fun crossSum (i, j, acc) =
          if i >= nb then acc
          else if j >= nb then crossSum (i + 1, i + 2, acc)
          else
            let
              val ci = Vector.sub (cVec, i)
              val cj = Vector.sub (cVec, j)
            in
              crossSum (i, j + 1, acc + (#scale cj - #scale ci) * (#dim ci) * (#dim cj))
            end
        val cross2 = crossSum (0, 1, 0)
        val expQ = (cross2 div 2) - (if ramInE andalso n mod 2 = 0 then (n div 2) - 1 else 0)
      in
        R./ (R.* (R.fromInt 2, R.* (diagM, powRat (qQ, expQ))), stdP)
      end

    (* Local split/inert/ramified type of F(sqrt(delta)) at finite prime pr of F *)
    fun discExtSplitAtPr (fField : Nf.t, pr : Nf.prime_ideal, delta : Nf.elt) : int =
      if Nf.isLocalPower (fField, pr, delta, 2) then 1
      else
        let
          val v = Option.valOf (eltValInt (fField, delta, pr))
        in
          if v mod 2 <> 0 then 0
          else if #p pr <> twoI then ~1
          else
            let
              val pi = canonicalUniformizer (fField, pr)
              val mp = Nf.modPrInit (fField, pr)
              val u = if v = 0 then delta else Nf.eltDiv (fField, delta, Nf.eltPow (fField, pi, IntInf.fromInt v))
            in
              case dyadicUnitDefect (fField, pr, pi, mp, u) of
                NONE => 1
              | SOME dv => if dv = 2 * #e pr then ~1 else 0
            end
        end

    (* Local splitness w_pr(V) in {1, ~1} for maximal even lattice in (V, Phi) at prime pr *)
    fun localWittSplitness (fField : Nf.t, pr : Nf.prime_ideal, gram : Nf.elt vector vector,
                            n : int, chiPr : int) : int =
      let
        val sV = hasseWittAtPr (fField, pr, gram)
        val detV = matDetK (fField, gram)
        val negOne = eltNeg (fField, Nf.one fField)
        val m = n div 2
        val hNegNeg = Nf.hilbert (fField, negOne, negOne, SOME pr)
        fun powSgn (s, k) = if k mod 2 = 0 then 1 else s
      in
        if n mod 2 = 1 then
          (* Split space H^m (+) <(-1)^m det V> has S = (-1,-1)^{C(m+1, 2)} * ((-1)^m, det V) *)
          let
            val cM1 = ((m + 1) * m) div 2
            val hDet = if m mod 2 = 0 then 1 else Nf.hilbert (fField, negOne, detV, SOME pr)
            val sSplit = powSgn (hNegNeg, cM1) * hDet
          in
            if sV = sSplit then 1 else ~1
          end
        else if chiPr = 1 then
          (* Split even space H^m has S = (-1,-1)^{C(m, 2)} *)
          let
            val cM = (m * (m - 1)) div 2
            val sSplit = powSgn (hNegNeg, cM)
          in
            if sV = sSplit then 1 else ~1
          end
        else if chiPr = ~1 then
          (* Quasi-split even space H^{m-1} (+) <1, -u> (u unramified unit norm) has S(H^{m-1} (+) <1,-u>) *)
          let
            val delta = if m mod 2 = 1 then eltNeg (fField, detV) else detV
            (* <1, -delta> has S = (1, -delta) = 1 and det = -delta;
               H^{m-1} (+) <1, -delta> has S = (-1,-1)^{C(m-1, 2)} * ((-1)^{m-1}, -delta) *)
            val cM1 = ((m - 1) * (m - 2)) div 2
            val negDelta = eltNeg (fField, delta)
            val hTerm = if (m - 1) mod 2 = 0 then 1 else Nf.hilbert (fField, negOne, negDelta, SOME pr)
            val sQuasi = powSgn (hNegNeg, cM1) * hTerm
          in
            if sV = sQuasi then 1 else ~1
          end
        else 1
      end

    fun massQuadratic (l as Lat {nf, gram, ...}) : R.t =
      let
        val n = Vector.length gram
        val d = Nf.degree nf
      in
        if n = 1 then R.make (oneI, twoI)
        else if d = 1 then
          LatticeExt.mass (traceLattice l)
        else
          let
            (* Rescale to canonical even-integral form without changing mass:
               - Odd rank n = 2m + 1: Phi -> 2 * det(Phi) * Phi so Q = Phi/2 has det(Q) in (F^x)^2!
               - Even rank n = 2m: if not already even integral (n(L) <= 2*O_F and s(L) <= O_F), scale by 2! *)
            val twoIdl = Ideal.fromInt (nf, twoI)
            val alreadyEvenInt =
              isIntegral l andalso Ideal.add (nf, twoIdl, normIdeal l) = twoIdl
            val lUse =
              if n mod 2 = 1 then
                scale (l, Nf.eltMul (nf, fromIntElt (nf, twoI), matDetK (nf, gram)))
              else if alreadyEvenInt then l
              else scale (l, fromIntElt (nf, twoI))
            val Lat {gram = gUse, ...} = lUse
            val m = n div 2
            val detV = matDetK (nf, gUse)
            val delta =
              if n mod 2 = 1 then Nf.one nf
              else if m mod 2 = 1 then eltNeg (nf, detV)
              else detV
            (* Global maximal-lattice base: 2^(-d*m) * prod_{k=1}^{...} |zeta_F(1-2k)| * |L(1-m, chi)| *)
            fun prodZeta (k, lim, acc) =
              if k > lim then acc
              else prodZeta (k + 1, lim, R.* (acc, absDedekindZetaNeg (nf, 2 * k)))
            val globalBase =
              if n mod 2 = 1 then
                R.* (powRat (R.fromInt 2, ~(d * m)), prodZeta (1, m, R.one))
              else
                R.* (R.* (powRat (R.fromInt 2, ~(d * m)), prodZeta (1, m - 1, R.one)),
                     absQuadHeckeLNeg (nf, m, delta))
            val prs = badPrimesForLattice lUse

            fun quadLocalFactor (pr : Nf.prime_ideal) : R.t =
              let
                val (_, prCan, pi, comps) = computeRawJordan (lUse, pr)
                val p = #p prCan
                val q = powInf (p, #f prCan)
                val chiPr = if n mod 2 = 1 then 1 else discExtSplitAtPr (nf, prCan, delta)
              in
                if p <> twoI then
                  oddQuadMassFactor (n, q, chiPr, chiPr = 0, comps)
                else
                  (* Dyadic prime pr | 2: Gan-Hanke-Yu maximal lambda_pr * Kirschmer chain ratio *)
                  let
                    val wPr = localWittSplitness (nf, prCan, gUse, n, chiPr)
                    val lamMax =
                      if n mod 2 = 1 then
                        if wPr = 1 then R.one
                        else R.make (IntInf.- (powInf (q, m), oneI), twoI)
                      else if chiPr = 0 then
                        R.make (oneI, twoI)
                      else if wPr = 1 then R.one
                      else if chiPr = 1 then
                        R.make (IntInf.* (IntInf.- (powInf (q, m), oneI),
                                          IntInf.- (powInf (q, m - 1), oneI)),
                                IntInf.* (twoI, IntInf.+ (q, oneI)))
                      else
                        R.make (IntInf.* (IntInf.+ (powInf (q, m), oneI),
                                          IntInf.+ (powInf (q, m - 1), oneI)),
                                IntInf.* (twoI, IntInf.+ (q, oneI)))
                    val (gLoc, _, _) = localGramAtPrime (lUse, prCan)
                    val chain = dyadicChainRatioToMaximal (nf, Quadratic, NONE, prCan, QuadraticPrime, pi, gLoc)
                  in
                    R.* (lamMax, chain)
                  end
              end
          in
            List.foldl (fn (pr, acc) => R.* (acc, quadLocalFactor pr)) globalBase prs
          end
      end
  in
    fun mass (l as Lat {kind, gram, ...}) : R.t =
      if Vector.length gram = 0 then
        E.raiseError (E.Domain, "NfLattice.mass", "mass requires rank >= 1")
      else if not (isDefinite l) then
        E.raiseError (E.Domain, "NfLattice.mass", "mass requires a totally positive definite lattice")
      else
        case kind of
          Quadratic => massQuadratic l
        | Hermitian => massHermitian l
  end

  (* ---- Kneser pr-neighbors and mass-certified genus enumeration ---- *)

  local
    fun findGlobalLocalBasis (k : Nf.t, pbasis : (Ideal.t * Nf.elt vector) list, prIdl : Ideal.t)
          : Nf.elt vector vector =
      let
        val okIdl = Ideal.fromInt (k, oneI)
        val pbVec = Vector.fromList pbasis
      in
        Vector.tabulate (Vector.length pbVec, fn i =>
          let
            val (ai, vi) = Vector.sub (pbVec, i)
            val bi =
              if ai = okIdl then Nf.one k
              else Ideal.coprime (k, Ideal.inv (k, ai), prIdl)
          in
            vecScaleK (k, bi, vi)
          end)
      end

    fun buildNeighborFromGenerators (l as Lat {nf, kind, invMat, gram, ...},
                                     gens : (Ideal.t * Nf.elt vector) list) : t =
      let
        val n = Vector.length gram
        val dom = MD.nfDomain nf
        val pm = {
          rows = Vector.fromList (List.map #2 gens),
          ideals = Vector.fromList (List.map #1 gens)
        }
        val h = MD.pseudoHnf (dom, pm)
        val hr = Vector.length (#rows h)
        val () =
          if hr <> n then
            E.raiseError (E.Singular, "NfLattice.pNeighbours", "neighbor pseudobasis rank collapse")
          else ()
        val newPb = List.tabulate (n, fn i => (Vector.sub (#ideals h, i), Vector.sub (#rows h, i)))
      in
        Lat {nf = nf, kind = kind, invMat = invMat, gram = gram, pbasis = newPb}
      end

    (* Construct L(pr, x) = pr^-1 * x + pr * L + sum_{i <> j} O_K * (w_i - lam_i * w_j) for quadratic / inert Hermitian *)
    fun buildQuadraticOrInertNeighbor (l as Lat {nf, kind, invMat, gram, pbasis},
                                       pr : Nf.prime_ideal, mp : Nf.modpr, pi : Nf.elt,
                                       wVecs : Nf.elt vector vector, cLine : Nf.elt vector) : t =
      let
        val n = Vector.length gram
        val prIdl = Ideal.fromPrime (nf, pr)
        val prInv = Ideal.inv (nf, prIdl)
        val okIdl = Ideal.fromInt (nf, oneI)
        fun linComb (cs : Nf.elt vector) : Nf.elt vector =
          let
            val zRow = Vector.tabulate (n, fn _ => Nf.zero nf)
            fun go (i, acc) =
              if i >= n then acc
              else
                let val ci = Vector.sub (cs, i) in
                  if isZeroElt ci then go (i + 1, acc)
                  else go (i + 1, vecAddK (nf, acc, vecScaleK (nf, ci, Vector.sub (wVecs, i))))
                end
          in
            go (0, zRow)
          end
        val x0 = linComb cLine
        val rVec = Vector.tabulate (n, fn j => evalFormK (nf, invMat, gram, x0, Vector.sub (wVecs, j)))
        fun findNonZeroJ j =
          if j >= n then E.raiseError (E.Singular, "NfLattice.pNeighbours", "degenerate form mod pr")
          else if not (FiniteField.isZero (Nf.modPr (nf, Vector.sub (rVec, j), mp))) then j
          else findNonZeroJ (j + 1)
        val j0 = findNonZeroJ 0
        val rj = Vector.sub (rVec, j0)
        val qx0 = evalFormK (nf, invMat, gram, x0, x0)
        val qDivPi = Nf.eltDiv (nf, qx0, pi)
        val twoElt = fromIntElt (nf, twoI)
        val denom =
          case kind of
            Quadratic => Nf.eltMul (nf, twoElt, rj)
          | Hermitian => Nf.eltMul (nf, twoElt, applyInvMat (invMat, rj))
        val tLift = Nf.eltDivModPr (nf, eltNeg (nf, qDivPi), denom, mp)
        val x = vecAddK (nf, x0, vecScaleK (nf, Nf.eltMul (nf, tLift, pi), Vector.sub (wVecs, j0)))
        val rNew = Vector.tabulate (n, fn i => evalFormK (nf, invMat, gram, Vector.sub (wVecs, i), x))
        val rjNew = Vector.sub (rNew, j0)
        val uGens =
          List.mapPartial (fn i =>
            if i = j0 then NONE
            else
              let
                val lam = Nf.eltDivModPr (nf, Vector.sub (rNew, i), rjNew, mp)
                val ui = vecSubK (nf, Vector.sub (wVecs, i), vecScaleK (nf, lam, Vector.sub (wVecs, j0)))
              in
                SOME (okIdl, ui)
              end) (List.tabulate (n, fn i => i))
        val prLGens = List.map (fn (ai, vi) => (Ideal.mul (nf, prIdl, ai), vi)) pbasis
      in
        buildNeighborFromGenerators (l, (prInv, x) :: (uGens @ prLGens))
      end

    (* Construct split Hermitian neighbor L(P, x) = P^-1 * x + Pbar * L + sum_{i <> j} O_E * u_i *)
    fun buildSplitHermNeighbor (l as Lat {nf, invMat, gram, pbasis, ...},
                                pr : Nf.prime_ideal, prBar : Nf.prime_ideal,
                                mpBar : Nf.modpr,
                                w1Vecs : Nf.elt vector vector, w2Vecs : Nf.elt vector vector,
                                x1 : Nf.elt vector, x2 : Nf.elt vector) : t =
      let
        val n = Vector.length gram
        val prIdl = Ideal.fromPrime (nf, pr)
        val prBarIdl = Ideal.fromPrime (nf, prBar)
        val prInv = Ideal.inv (nf, prIdl)
        val okIdl = Ideal.fromInt (nf, oneI)
        val _ = w1Vecs
        (* Combine x1 mod pr and x2 mod prBar via CRT idempotents e1 + e2 = 1 *)
        val (e1, e2) =
          case Ideal.addToOne (nf, [prBarIdl, prIdl]) of
            [a, b] => (a, b)
          | _ => E.raiseError (E.Domain, "NfLattice.pNeighbours", "split primes are not coprime")
        (* e1 in prBarIdl => e1 == 1 mod pr, 0 mod prBar; e2 in prIdl => e2 == 0 mod pr, 1 mod prBar *)
        val x = vecAddK (nf, vecScaleK (nf, e1, x1), vecScaleK (nf, e2, x2))
        val rVec = Vector.tabulate (n, fn i => evalFormK (nf, invMat, gram, Vector.sub (w2Vecs, i), x))
        fun findJ j =
          if j >= n then E.raiseError (E.Singular, "NfLattice.pNeighbours", "degenerate split pairing mod prBar")
          else if not (FiniteField.isZero (Nf.modPr (nf, Vector.sub (rVec, j), mpBar))) then j
          else findJ (j + 1)
        val j0 = findJ 0
        val rj = Vector.sub (rVec, j0)
        val uGens =
          List.mapPartial (fn i =>
            if i = j0 then NONE
            else
              let
                val lam = Nf.eltDivModPr (nf, Vector.sub (rVec, i), rj, mpBar)
                val ui = vecSubK (nf, Vector.sub (w2Vecs, i), vecScaleK (nf, lam, Vector.sub (w2Vecs, j0)))
              in
                SOME (okIdl, ui)
              end) (List.tabulate (n, fn i => i))
        val prBarLGens = List.map (fn (ai, vi) => (Ideal.mul (nf, prBarIdl, ai), vi)) pbasis
      in
        buildNeighborFromGenerators (l, (prInv, x) :: (uGens @ prBarLGens))
      end

    type rep_entry = {
      lat : t,
      minNorm : R.t,
      kissing : IntInf.int,
      autOrder : IntInf.int
    }

    fun traceMinFingerprint (l : t) : R.t * IntInf.int =
      let
        val (_, forms) = traceFormsRat l
        val (gInt, den) = RatMat.clearDenom (List.hd forms)
        val mr = Lattice.qfMinim {gram = gInt, boundOpt = NONE, maxVecsOpt = SOME 0}
      in
        (R./ (#maxNorm mr, R.fromIntInf den), #count mr)
      end

    fun makeRepEntry (l : t) : rep_entry =
      let
        val (mn, ks) = traceMinFingerprint l
        val aut = automorphismOrder l
      in
        {lat = l, minNorm = mn, kissing = ks, autOrder = aut}
      end

    fun isKnownRep (reps : rep_entry list, cand : t, candMin : R.t, candKiss : IntInf.int) : bool =
      List.exists (fn r =>
        #minNorm r = candMin andalso #kissing r = candKiss andalso
        Option.isSome (isIsometric (#lat r, cand))) reps

    (* Generate raw neighbor candidates for a single good prime pr with an upper step cap *)
    fun foldNeighborsAtPrime (l as Lat {nf, kind, invMat, gram, pbasis}, pr : Nf.prime_ideal,
                              maxSteps : int, init : 'a, f : t * 'a -> 'a * bool) : 'a =
      let
        val prCan = canonicalPrime (nf, pr)
        val (sp, prBarOpt) = classifyPrimeSplit (nf, kind, invMat, prCan)
        val n = Vector.length gram
      in
        case (sp, prBarOpt) of
          (Split, SOME prBar) =>
            let
              val prIdl = Ideal.fromPrime (nf, prCan)
              val prBarIdl = Ideal.fromPrime (nf, prBar)
              val mp1 = Nf.modPrInit (nf, prCan)
              val mp2 = Nf.modPrInit (nf, prBar)
              val w1Vecs = findGlobalLocalBasis (nf, pbasis, prIdl)
              val w2Vecs = findGlobalLocalBasis (nf, pbasis, prBarIdl)
              fun linComb (wVecs, cs) =
                let
                  val zRow = Vector.tabulate (n, fn _ => Nf.zero nf)
                  fun go (i, acc) =
                    if i >= n then acc
                    else
                      let val ci = Vector.sub (cs, i) in
                        if isZeroElt ci then go (i + 1, acc)
                        else go (i + 1, vecAddK (nf, acc, vecScaleK (nf, ci, Vector.sub (wVecs, i))))
                      end
                in
                  go (0, zRow)
                end
              val (_, finalAcc, _) =
                foldProjectiveVectors (nf, prCan, mp1, n, (0, init, false),
                  fn (c1, (st1, a1, stopped1)) =>
                    if stopped1 orelse st1 >= maxSteps then ((st1, a1, true), true)
                    else
                      let
                        val x1 = linComb (w1Vecs, c1)
                        val (st2, a2, stopped2) =
                          foldProjectiveVectors (nf, prBar, mp2, n, (st1, a1, false),
                            fn (c2, (st, a0, stop0)) =>
                              if stop0 orelse st >= maxSteps then ((st, a0, true), true)
                              else
                                let
                                  val x2 = linComb (w2Vecs, c2)
                                  val ip = evalFormK (nf, invMat, gram, x1, x2)
                                in
                                  if FiniteField.isZero (Nf.modPr (nf, ip, mp1)) then
                                    let
                                      val nb = buildSplitHermNeighbor (l, prCan, prBar, mp2, w1Vecs, w2Vecs, x1, x2)
                                      val (aNext, stopNow) = f (nb, a0)
                                    in
                                      ((st + 1, aNext, stopNow), stopNow orelse (st + 1 >= maxSteps))
                                    end
                                  else ((st, a0, false), false)
                                end)
                      in
                        ((st2, a2, stopped2), stopped2 orelse (st2 >= maxSteps))
                      end)
            in
              finalAcc
            end
        | _ =>
            let
              val prIdl = Ideal.fromPrime (nf, prCan)
              val mp = Nf.modPrInit (nf, prCan)
              val pi =
                case sp of
                  Inert => fromIntElt (nf, #p prCan)
                | _ => canonicalUniformizer (nf, prCan)
              val wVecs = findGlobalLocalBasis (nf, pbasis, prIdl)
              fun linComb cs =
                let
                  val zRow = Vector.tabulate (n, fn _ => Nf.zero nf)
                  fun go (i, acc) =
                    if i >= n then acc
                    else
                      let val ci = Vector.sub (cs, i) in
                        if isZeroElt ci then go (i + 1, acc)
                        else go (i + 1, vecAddK (nf, acc, vecScaleK (nf, ci, Vector.sub (wVecs, i))))
                      end
                in
                  go (0, zRow)
                end
              val (_, finalAcc) =
                foldProjectiveVectors (nf, prCan, mp, n, (0, init),
                  fn (c, (st, a0)) =>
                    if st >= maxSteps then ((st, a0), true)
                    else
                      let
                        val x0 = linComb c
                        val qx0 = evalFormK (nf, invMat, gram, x0, x0)
                      in
                        if FiniteField.isZero (Nf.modPr (nf, qx0, mp)) then
                          let
                            val nb = buildQuadraticOrInertNeighbor (l, prCan, mp, pi, wVecs, c)
                            val (a1, stopNow) = f (nb, a0)
                          in
                            ((st + 1, a1), stopNow orelse (st + 1 >= maxSteps))
                          end
                        else ((st, a0), false)
                      end)
            in
              finalAcc
            end
      end

    fun checkGoodNeighborPrime (oper : string, l as Lat {nf, kind, invMat, gram, ...}, pr : Nf.prime_ideal)
          : Nf.prime_ideal =
      if not (isIntegral l) then
        E.raiseError (E.Domain, oper, "p-neighbors require an integral lattice")
      else if not (isDefinite l) then
        E.raiseError (E.Domain, oper, "p-neighbors require a definite lattice")
      else if Vector.length gram < 2 then
        E.raiseError (E.Domain, oper, "p-neighbors require lattice rank >= 2")
      else
        let
          val prCan = canonicalPrime (nf, pr)
          val (sp, _) = classifyPrimeSplit (nf, kind, invMat, prCan)
          val volV = Ideal.valAt (nf, volumeIdeal l, prCan)
        in
          if volV <> 0 then
            E.raiseError (E.Domain, oper, "prime ideal must not divide volume ideal")
          else
            case sp of
              QuadraticPrime =>
                if #p prCan = twoI then
                  E.raiseError (E.Domain, oper, "quadratic p-neighbors require an odd prime ideal")
                else prCan
            | Inert =>
                if #p prCan = twoI then
                  E.raiseError (E.Domain, oper, "inert Hermitian p-neighbors require an odd prime ideal")
                else prCan
            | Split => prCan
            | Ramified =>
                E.raiseError (E.Domain, oper, "Hermitian p-neighbors require an unramified prime ideal")
        end

    (* Rank-1 Hermitian genus enumeration via Cl(E)^2 *)
    fun genusRepsRank1Herm (opts : neighbor_opts, l as Lat {nf, kind, invMat, gram, pbasis})
          : (t list, t list) E.decision =
      let
        val targetMass = mass l
        val e0 = makeRepEntry l
        val initM = R.make (oneI, #autOrder e0)
      in
        if initM = targetMass then E.Decided [l]
        else
          let
            val bnf = Bnf.init {poly = Nf.pol nf, prec = 128, tech = NONE}
            val {group, gens} = Bnf.classGroup bnf
            val invs = AbelianGroup.invariants group
            val ok = Ideal.fromInt (nf, oneI)
            (* Enumerate all exponent tuples over Cl(E) and square each ideal *)
            fun enumExps ([], [], curIdl, reps, curMass) = (reps, curMass)
              | enumExps (inv :: rInv, g :: rGen, curIdl, reps, curMass) =
                  let
                    val ord = IntInf.toInt inv
                    fun loopE (e, idlPow, rs, cm) =
                      if e >= ord orelse cm = targetMass orelse List.length rs >= #maxClasses opts then (rs, cm)
                      else
                        let
                          val (rs', cm') = enumExps (rInv, rGen, Ideal.mul (nf, curIdl, idlPow), rs, cm)
                        in
                          loopE (e + 1, Ideal.mul (nf, idlPow, g), rs', cm')
                        end
                  in
                    loopE (0, ok, reps, curMass)
                  end
              | enumExps (_, _, curIdl, reps, curMass) =
                  let
                    val sqIdl = Ideal.mul (nf, curIdl, curIdl)
                    val nrm = Ideal.norm (nf, sqIdl)
                    val sc = fromRatElt (nf, R.inv nrm)
                    val cand = rescaleIdeal (scale (l, sc), sqIdl)
                    val (mn, ks) = traceMinFingerprint cand
                  in
                    if isKnownRep (reps, cand, mn, ks) then (reps, curMass)
                    else
                      let
                        val aut = automorphismOrder cand
                        val ent = {lat = cand, minNorm = mn, kissing = ks, autOrder = aut}
                      in
                        (ent :: reps, R.+ (curMass, R.make (oneI, aut)))
                      end
                  end
            val (finalReps, finalMass) = enumExps (invs, gens, ok, [e0], initM)
            val lats = List.rev (List.map #lat finalReps)
            val _ = (kind, invMat, gram, pbasis)
          in
            if finalMass = targetMass then E.Decided lats
            else E.Undetermined {
              reason = "rank-1 Hermitian genus budget reached before mass " ^ R.toString targetMass,
              partial = lats
            }
          end
      end
  in
    fun pNeighbours (l : t, pr : Nf.prime_ideal) : t list =
      let
        val prCan = checkGoodNeighborPrime ("NfLattice.pNeighbours", l, pr)
        val cap = #maxIters MathBudget.default
        val reps =
          foldNeighborsAtPrime (l, prCan, cap, [], fn (nb, accReps) =>
            let val (mn, ks) = traceMinFingerprint nb in
              if isKnownRep (accReps, nb, mn, ks) then (accReps, false)
              else
                ({lat = nb, minNorm = mn, kissing = ks, autOrder = oneI} :: accReps, false)
            end)
      in
        List.rev (List.map #lat reps)
      end

    fun genusRepresentatives (opts : neighbor_opts) (l as Lat {nf, kind, invMat, gram, ...})
          : (t list, t list) E.decision =
      if not (isDefinite l) then
        E.raiseError (E.Domain, "NfLattice.genusRepresentatives", "requires a totally positive definite lattice")
      else if not (isIntegral l) then
        E.raiseError (E.Domain, "NfLattice.genusRepresentatives", "requires an integral lattice")
      else if Vector.length gram = 0 then
        E.raiseError (E.Domain, "NfLattice.genusRepresentatives", "requires rank >= 1")
      else if #maxClasses opts < 1 orelse #maxNeighbors opts < 0 then
        E.raiseError (E.Domain, "NfLattice.genusRepresentatives", "invalid neighbor budget options")
      else if Vector.length gram = 1 then
        case kind of
          Quadratic => E.Decided [l]
        | Hermitian => genusRepsRank1Herm (opts, l)
      else
        let
          val targetMass = mass l
          val firstEntry = makeRepEntry l
          val initMass = R.make (oneI, #autOrder firstEntry)
        in
          if initMass = targetMass then E.Decided [l]
          else if #maxClasses opts <= 1 orelse #maxNeighbors opts = 0 then
            E.Undetermined {
              reason = "genus enumeration budget exhausted before reaching exact mass " ^ R.toString targetMass
                       ^ " (covered " ^ R.toString initMass ^ ")",
              partial = [l]
            }
          else
            let
              val maxClasses = #maxClasses opts
              val maxSteps = Int.min (#maxNeighbors opts, #maxIters (#math opts))
              val vol = volumeIdeal l

              fun usablePrimesAbove (p : IntInf.int) : Nf.prime_ideal list =
                let
                  val prs = Ideal.primeDec (nf, p, NONE)
                  fun filt ([], seen, acc) = List.rev acc
                    | filt (pr :: rest, seen, acc) =
                        let val prIdl = Ideal.fromPrime (nf, pr) in
                          if List.exists (fn s => s = prIdl) seen then filt (rest, seen, acc)
                          else if Ideal.valAt (nf, vol, pr) <> 0 then filt (rest, prIdl :: seen, acc)
                          else
                            let val (sp, _) = classifyPrimeSplit (nf, kind, invMat, pr) in
                              case sp of
                                QuadraticPrime =>
                                  if p = twoI then filt (rest, prIdl :: seen, acc)
                                  else filt (rest, prIdl :: seen, pr :: acc)
                              | Inert =>
                                  if p = twoI then filt (rest, prIdl :: seen, acc)
                                  else filt (rest, prIdl :: seen, pr :: acc)
                              | Split =>
                                  let val prBarIdl = conjIdeal (nf, invMat, prIdl) in
                                    filt (rest, prIdl :: prBarIdl :: seen, pr :: acc)
                                  end
                              | Ramified => filt (rest, prIdl :: seen, acc)
                            end
                        end
                in
                  filt (prs, [], [])
                end

              fun explorePrime (pr : Nf.prime_ideal, reps : rep_entry list, curMass : R.t, steps : int)
                    : rep_entry list * R.t * int * bool =
                let
                  fun bfs (queue : rep_entry list, allReps : rep_entry list, mCur : R.t, st : int) =
                    if mCur = targetMass then (allReps, mCur, st, true)
                    else if st >= maxSteps orelse List.length allReps >= maxClasses then (allReps, mCur, st, false)
                    else
                      case queue of
                        [] => (allReps, mCur, st, false)
                      | cur :: restQ =>
                          let
                            val remSteps = maxSteps - st
                            val (allReps', newQRev, mCur', st', done) =
                              foldNeighborsAtPrime (#lat cur, pr, remSteps, (allReps, [], mCur, st, false),
                                fn (nb, (rs, nq, m0, s0, _)) =>
                                  if m0 = targetMass then ((rs, nq, m0, s0, true), true)
                                  else if s0 >= maxSteps orelse List.length rs >= maxClasses then
                                    ((rs, nq, m0, s0, false), true)
                                  else
                                    let val (mn, ks) = traceMinFingerprint nb in
                                      if isKnownRep (rs, nb, mn, ks) then
                                        ((rs, nq, m0, s0 + 1, false), false)
                                      else
                                        let
                                          val aut = automorphismOrder nb
                                          val ent = {lat = nb, minNorm = mn, kissing = ks, autOrder = aut}
                                          val m1 = R.+ (m0, R.make (oneI, aut))
                                          val reached = (m1 = targetMass)
                                          val stopNow = reached orelse (List.length rs + 1 >= maxClasses)
                                        in
                                          ((ent :: rs, ent :: nq, m1, s0 + 1, reached), stopNow)
                                        end
                                    end)
                          in
                            if done then (allReps', mCur', st', true)
                            else bfs (restQ @ List.rev newQRev, allReps', mCur', st')
                          end
                in
                  bfs (List.rev reps, reps, curMass, steps)
                end

              val maxRatPrime = IntInf.fromInt 101
              fun loopPrimes (pCand : IntInf.int, pendingPrs : Nf.prime_ideal list,
                              reps : rep_entry list, curMass : R.t, steps : int) =
                if curMass = targetMass then
                  E.Decided (List.rev (List.map #lat reps))
                else if steps >= maxSteps orelse List.length reps >= maxClasses then
                  E.Undetermined {
                    reason = "genus enumeration budget exhausted before reaching exact mass " ^ R.toString targetMass
                             ^ " (covered " ^ R.toString curMass ^ ")",
                    partial = List.rev (List.map #lat reps)
                  }
                else
                  case pendingPrs of
                    pr :: restPrs =>
                      let
                        val (reps', curMass', steps', done) = explorePrime (pr, reps, curMass, steps)
                      in
                        if done orelse curMass' = targetMass then
                          E.Decided (List.rev (List.map #lat reps'))
                        else
                          loopPrimes (pCand, restPrs, reps', curMass', steps')
                      end
                  | [] =>
                      if IntInf.> (pCand, maxRatPrime) then
                        E.Undetermined {
                          reason = "genus enumeration prime limit reached before reaching exact mass "
                                   ^ R.toString targetMass ^ " (covered " ^ R.toString curMass ^ ")",
                          partial = List.rev (List.map #lat reps)
                        }
                      else
                        let
                          val nextPrs = usablePrimesAbove pCand
                          val nextP = Prime.nextPrime (IntInf.+ (pCand, oneI))
                        in
                          loopPrimes (nextP, nextPrs, reps, curMass, steps)
                        end
            in
              loopPrimes (twoI, [], [firstEntry], initMass, 0)
            end
        end
  end
end
