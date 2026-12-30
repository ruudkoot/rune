(* Linear algebraic reductive groups over arbitrary exact fields (`H76`, new in
   Magma V2.29).

   Covers general/special linear (`GL_n`, `SL_n`), symplectic (`Sp_{2n}`),
   orthogonal and special orthogonal (`O(V, Q)`, `SO(V, Q)` with exact Witt
   index, signed discriminant / Arf invariant, inner vs outer forms, and
   connected component `G^0`), unitary and special unitary (`U(V, H)`,
   `SU(V, H)` outer forms `2A_{n-1}`), quaternion inner forms `SL_n(D)` of
   type `1A_{2n-1}` (with exact rational Hilbert symbol and Wedderburn
   finite-field splitting tests), tori, general root-datum reductive groups,
   and algebraic direct products.

   Pure SML '97 with zero primitives, zero mutable refs, zero top-level `open`, zero
   non-ASCII bytes, and zero `io`.

   Implements: REDUCTIVE_GROUP where type cartan_name = Cartan.cartan_name and type root_datum = RootDatum.t and type 'k lie_alg = 'k LieAlg.t and type 'k grp_lie = 'k GroupOfLieType.t *)
structure ReductiveGroup :>
  REDUCTIVE_GROUP
    where type cartan_name = Cartan.cartan_name
    and type root_datum = RootDatum.t
    and type 'k lie_alg = 'k LieAlg.t
    and type 'k grp_lie = 'k GroupOfLieType.t =
struct
  structure E = MathError
  structure Q = Rational
  structure RC = RingCtx
  structure AG = AbelianGroup
  structure PS = PolarSpace

  (* ---- Public types ---- *)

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

  type cartan_name = Cartan.cartan_name
  type root_datum = RootDatum.t
  type 'k lie_alg = 'k LieAlg.t
  type 'k grp_lie = 'k GroupOfLieType.t

  datatype form_family =
      GeneralLinear
    | SpecialLinear
    | Symplectic
    | Orthogonal
    | SpecialOrthogonal
    | Unitary
    | SpecialUnitary
    | Torus
    | ExceptionalForm of string
    | CustomReductive

  datatype form_twist =
      SplitForm
    | InnerForm
    | OuterForm

  type 'k torus = {
    rank : int,
    isSplit : bool,
    basisMatrices : 'k MatCtx.mat list,
    splittingPolyOpt : 'k PolyCtx.poly option
  }

  type 'k splitting_field_info = {
    degree : int,
    definingPoly : 'k PolyCtx.poly,
    isAlreadySplit : bool,
    galoisOrder : int
  }

  type tits_index = {
    anisotropicRank : int,
    relativeRank : int,
    distinguishedOrbits : int list list
  }

  type 'k inner_form_class = {
    twist : form_twist,
    quaternionInvariants : ('k * 'k) list,
    titsIndex : tits_index,
    brauerOrder : int
  }

  (* ---- Internal representation ---- *)

  datatype 'k group_kind =
      KGeneralLinear of int
    | KSpecialLinear of int
    | KSymplectic of {
        dim : int,
        psOpt : 'k PS.t option,
        gram : 'k MatCtx.mat
      }
    | KOrthogonal of {
        ps : 'k PS.t,
        special : bool,
        witt : 'k PS.witt_decomp,
        wittIdx : int,
        anisoDim : int,
        anisoDiag : 'k list,
        signedDiscOpt : 'k option,
        discIsSquare : bool,
        quatInvs : ('k * 'k) list,
        splitPoly : 'k PolyCtx.poly,
        splitDeg : int,
        brauerOrder : int
      }
    | KUnitary of {
        ps : 'k PS.t,
        special : bool,
        sigma : 'k -> 'k,
        witt : 'k PS.witt_decomp,
        wittIdx : int,
        anisoDim : int,
        nonFixedOpt : 'k option,
        splitPoly : 'k PolyCtx.poly
      }
    | KQuaternionSL of {
        a : 'k,
        b : 'k,
        n : int,
        isSplitQuat : bool,
        splitPoly : 'k PolyCtx.poly
      }
    | KTorus of {
        rank : int
      }
    | KRootDatum of {
        rd : RootDatum.t,
        matDeg : int
      }
    | KProduct of 'k t * 'k t

  withtype 'k t = {
    field : 'k RC.field_ctx,
    kind : 'k group_kind
  }

  (* ---- Integer and rational utilities ---- *)

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  val z2 : IntInf.int = IntInf.fromInt 2
  val z3 : IntInf.int = IntInf.fromInt 3
  val zm1 : IntInf.int = IntInf.fromInt ~1
  fun zi (n : int) : IntInf.int = IntInf.fromInt n

  fun powIntInf (base : IntInf.int, exp : int) : IntInf.int =
    let
      fun lp (b, e, acc) =
        if e <= 0 then acc
        else if e mod 2 = 1 then lp (IntInf.* (b, b), e div 2, IntInf.* (acc, b))
        else lp (IntInf.* (b, b), e div 2, acc)
    in
      lp (base, exp, z1)
    end

  fun isqrtIntInf (n : IntInf.int) : IntInf.int =
    if n <= z0 then z0
    else if n = z1 then z1
    else
      let
        fun refine x =
          let val x' = IntInf.quot (IntInf.+ (x, IntInf.quot (n, x)), z2) in
            if x' >= x then x else refine x'
          end
      in
        refine n
      end

  fun isPerfectSquareIntInf (n : IntInf.int) : bool =
    if n < z0 then false
    else
      let val s = isqrtIntInf n in
        IntInf.* (s, s) = n
      end

  fun isRatSquare (q : Q.t) : bool =
    if Q.isZero q then true
    else if Q.sign q < 0 then false
    else isPerfectSquareIntInf (Q.num q) andalso isPerfectSquareIntInf (Q.den q)

  fun ratSqrtOpt (q : Q.t) : Q.t option =
    if Q.isZero q then SOME Q.zero
    else if Q.sign q < 0 then NONE
    else
      let
        val a = Q.num q
        val b = Q.den q
        val sa = isqrtIntInf a
        val sb = isqrtIntInf b
      in
        if IntInf.* (sa, sa) = a andalso IntInf.* (sb, sb) = b then
          SOME (Q.make (sa, sb))
        else NONE
      end

  fun squareFreeRatToIntInf (q : Q.t) : IntInf.int =
    if Q.isZero q then z0
    else
      let
        val prod = IntInf.* (Q.num q, Q.den q)
        val fac = FactorInt.factorInt prod
        val body =
          List.foldl (fn ((p, e), acc) =>
            if e mod 2 = 1 then IntInf.* (acc, p) else acc) z1 (#factors fac)
      in
        if #sign fac < 0 then IntInf.~ body else body
      end

  fun isRatQuatSplit (aQ : Q.t, bQ : Q.t) : bool =
    if Q.isZero aQ orelse Q.isZero bQ then false
    else if ArithFn.hilbert (aQ, bQ, NONE) <> 1 then false
    else if ArithFn.hilbert (aQ, bQ, SOME z2) <> 1 then false
    else
      let
        val fa = FactorInt.factorRational FactorInt.defaultOpts aQ
        val fb = FactorInt.factorRational FactorInt.defaultOpts bQ
        fun oddPrimes ps =
          List.mapPartial (fn (p, _) => if p = z2 then NONE else SOME p) ps
        val allP = ListSort.sort IntInf.compare (oddPrimes (#factors fa) @ oddPrimes (#factors fb))
        fun dedup [] = []
          | dedup [x] = [x]
          | dedup (x :: (ys as y :: _)) = if x = y then dedup ys else x :: dedup ys
      in
        List.all (fn p => ArithFn.hilbert (aQ, bQ, SOME p) = 1) (dedup allP)
      end

  (* ---- Field introspection and parsing (pure, verified by RingCtx) ---- *)

  fun checkSameField (oper : string, c1 : 'k RC.field_ctx, c2 : 'k RC.field_ctx) : unit =
    let
      val r1 = #ring c1
      val r2 = #ring c2
    in
      if #characteristic r1 <> #characteristic r2 orelse #name r1 <> #name r2 then
        E.raiseError (E.RingMismatch, oper,
          "incompatible base fields " ^ #name r1 ^ " and " ^ #name r2)
      else ()
    end

  fun isRatField (ctx : 'k RC.field_ctx) : bool =
    let val r = #ring ctx in
      #characteristic r = z0 andalso #name r = "Q"
    end

  fun parseIntInfStrict (s : string) : IntInf.int option =
    let
      val n = String.size s
      fun isDig c = c >= #"0" andalso c <= #"9"
      fun skipWS i =
        if i < n andalso (String.sub (s, i) = #" " orelse String.sub (s, i) = #"\t") then
          skipWS (i + 1)
        else i
      val i0 = skipWS 0
    in
      if i0 >= n then NONE
      else
        let
          val (neg, i1) =
            case String.sub (s, i0) of
              #"-" => (true, i0 + 1)
            | #"~" => (true, i0 + 1)
            | #"+" => (false, i0 + 1)
            | _ => (false, i0)
          fun readDigs (i, acc, cnt) =
            if i < n andalso isDig (String.sub (s, i)) then
              let val d = IntInf.fromInt (Char.ord (String.sub (s, i)) - Char.ord #"0") in
                readDigs (i + 1, IntInf.+ (IntInf.* (acc, IntInf.fromInt 10), d), cnt + 1)
              end
            else (acc, cnt, i)
          val (mag, cnt, i2) = readDigs (i1, z0, 0)
          val i3 = skipWS i2
        in
          if cnt = 0 orelse i3 <> n then NONE
          else SOME (if neg then IntInf.~ mag else mag)
        end
    end

  fun parseRatString (s : string) : Q.t option =
    let
      val n = String.size s
      fun findSlash i =
        if i >= n then NONE
        else if String.sub (s, i) = #"/" then SOME i
        else findSlash (i + 1)
    in
      case findSlash 0 of
        NONE =>
          (case parseIntInfStrict s of
             SOME a => SOME (Q.fromIntInf a)
           | NONE => NONE)
      | SOME idx =>
          let
            val sNum = String.substring (s, 0, idx)
            val sDen = String.substring (s, idx + 1, n - idx - 1)
          in
            case (parseIntInfStrict sNum, parseIntInfStrict sDen) of
              (SOME a, SOME b) => if b = z0 then NONE else SOME (Q.make (a, b))
            | _ => NONE
          end
    end

  fun tryToRat (ctx : 'k RC.field_ctx, x : 'k) : Q.t option =
    let val r = #ring ctx in
      if #characteristic r <> z0 then NONE
      else
        case parseRatString (#toString r x) of
          NONE => NONE
        | SOME q =>
            if #equal r (#fromRational ctx q, x) then SOME q else NONE
    end

  fun tryMatToRatMat (ctx : 'k RC.field_ctx, m : 'k MatCtx.mat) : RatMat.t option =
    let
      val nr = Vector.length m
      fun goRow (i, acc) =
        if i >= nr then SOME (RatMat.fromRows (Vector.fromList (List.rev acc)))
        else
          let
            val row = Vector.sub (m, i)
            val nc = Vector.length row
            fun goCol (j, rAcc) =
              if j >= nc then SOME (Vector.fromList (List.rev rAcc))
              else
                case tryToRat (ctx, Vector.sub (row, j)) of
                  NONE => NONE
                | SOME q => goCol (j + 1, q :: rAcc)
          in
            case goCol (0, []) of
              NONE => NONE
            | SOME rVec => goRow (i + 1, rVec :: acc)
          end
    in
      goRow (0, [])
    end

  (* Recognize finite fields F_2, F_{p^d}, Z/pZ, F_p from RingCtx.field_ctx. *)
  fun parseFiniteFieldOrder (ctx : 'k RC.field_ctx) : (IntInf.int * int * IntInf.int) option =
    let
      val r = #ring ctx
      val p = #characteristic r
      val nm = #name r
      val len = String.size nm
    in
      if p <= z0 then NONE
      else if nm = "F_2" andalso p = z2 then SOME (z2, 1, z2)
      else if len >= 6 andalso String.substring (nm, 0, 3) = "F_{" andalso String.sub (nm, len - 1) = #"}" then
        let
          val inner = String.substring (nm, 3, len - 4)
          val iLen = String.size inner
          fun findCaret i =
            if i >= iLen then NONE
            else if String.sub (inner, i) = #"^" then SOME i
            else findCaret (i + 1)
        in
          case findCaret 0 of
            NONE => NONE
          | SOME k =>
              let
                val sP = String.substring (inner, 0, k)
                val sD = String.substring (inner, k + 1, iLen - k - 1)
              in
                case (parseIntInfStrict sP, parseIntInfStrict sD) of
                  (SOME p', SOME d') =>
                    if p' = p andalso d' >= z1 andalso d' <= zi 1024 then
                      let val d = IntInf.toInt d' in
                        SOME (p, d, powIntInf (p, d))
                      end
                    else NONE
                | _ => NONE
              end
        end
      else if len >= 4 andalso String.substring (nm, 0, 2) = "Z/" andalso String.sub (nm, len - 1) = #"Z" then
        let val sP = String.substring (nm, 2, len - 3) in
          case parseIntInfStrict sP of
            SOME p' => if p' = p then SOME (p, 1, p) else NONE
          | NONE => NONE
        end
      else if len >= 3 andalso String.substring (nm, 0, 2) = "F_" then
        let val sP = String.substring (nm, 2, len - 2) in
          case parseIntInfStrict sP of
            SOME p' => if p' = p then SOME (p, 1, p) else NONE
          | NONE => NONE
        end
      else NONE
    end

  fun isSquareInField (ctx : 'k RC.field_ctx, x : 'k) : bool option =
    let val r = #ring ctx in
      if #isZero r x then SOME true
      else if #equal r (x, #one r) then SOME true
      else if isRatField ctx then
        Option.map isRatSquare (tryToRat (ctx, x))
      else
        case parseFiniteFieldOrder ctx of
          SOME (p, _, q) =>
            if p = z2 then SOME true
            else
              let val leg = RC.pow r (x, IntInf.quot (IntInf.- (q, z1), z2)) in
                SOME (#equal r (leg, #one r))
              end
        | NONE =>
            if #characteristic r = z0 then
              (case tryToRat (ctx, x) of
                 SOME q => if isRatSquare q then SOME true else NONE
               | NONE => NONE)
            else NONE
    end

  fun squareFreeRep (ctx : 'k RC.field_ctx, x : 'k) : 'k =
    if isRatField ctx then
      case tryToRat (ctx, x) of
        SOME q =>
          if Q.isZero q then x
          else #fromInt (#ring ctx) (squareFreeRatToIntInf q)
      | NONE => x
    else x

  (* ---- Linear algebra and polynomial helpers ---- *)

  fun zeroMat (ctx : 'k RC.field_ctx, nr : int, nc : int) : 'k MatCtx.mat =
    let val z = #zero (#ring ctx) in
      Vector.tabulate (nr, fn _ => Vector.tabulate (nc, fn _ => z))
    end

  fun idMat (ctx : 'k RC.field_ctx, n : int) : 'k MatCtx.mat =
    let
      val r = #ring ctx
      val z = #zero r
      val o1 = #one r
    in
      Vector.tabulate (n, fn i => Vector.tabulate (n, fn j => if i = j then o1 else z))
    end

  fun elemMat (ctx : 'k RC.field_ctx, n : int, row : int, col : int, v : 'k) : 'k MatCtx.mat =
    let val z = #zero (#ring ctx) in
      Vector.tabulate (n, fn i =>
        Vector.tabulate (n, fn j => if i = row andalso j = col then v else z))
    end

  fun isSquareMat (m : 'k MatCtx.mat, n : int) : bool =
    Vector.length m = n andalso
    (n = 0 orelse Vector.all (fn row => Vector.length row = n) m)

  fun matEqual (ctx : 'k RC.field_ctx, a : 'k MatCtx.mat, b : 'k MatCtx.mat) : bool =
    let
      val eq = #equal (#ring ctx)
      val nr = Vector.length a
    in
      nr = Vector.length b andalso
      let
        fun chkR i =
          if i >= nr then true
          else
            let
              val ra = Vector.sub (a, i)
              val rb = Vector.sub (b, i)
              val nc = Vector.length ra
              fun chkC j =
                if j >= nc then true
                else if eq (Vector.sub (ra, j), Vector.sub (rb, j)) then chkC (j + 1)
                else false
            in
              nc = Vector.length rb andalso chkC 0 andalso chkR (i + 1)
            end
      in
        chkR 0
      end
    end

  fun matScale (ctx : 'k RC.field_ctx, c : 'k, m : 'k MatCtx.mat) : 'k MatCtx.mat =
    let val mulK = #mul (#ring ctx) in
      Vector.map (Vector.map (fn x => mulK (c, x))) m
    end

  fun matTrace (ctx : 'k RC.field_ctx, m : 'k MatCtx.mat) : 'k =
    let
      val r = #ring ctx
      val n = Vector.length m
      fun lp (i, acc) =
        if i >= n then acc
        else lp (i + 1, #add r (acc, Vector.sub (Vector.sub (m, i), i)))
    in
      lp (0, #zero r)
    end

  fun polyX (ctx : 'k RC.field_ctx) : 'k PolyCtx.poly =
    let val r = #ring ctx in
      Vector.fromList [#zero r, #one r]
    end

  fun polyX2Minus (ctx : 'k RC.field_ctx, d : 'k) : 'k PolyCtx.poly =
    let val r = #ring ctx in
      Vector.fromList [#neg r d, #zero r, #one r]
    end

  fun polyEqual (ctx : 'k RC.field_ctx, p : 'k PolyCtx.poly, q : 'k PolyCtx.poly) : bool =
    let
      val eq = #equal (#ring ctx)
      val np = Vector.length p
    in
      np = Vector.length q andalso
      let
        fun lp i =
          if i >= np then true
          else if eq (Vector.sub (p, i), Vector.sub (q, i)) then lp (i + 1)
          else false
      in
        lp 0
      end
    end

  fun standardSympMatrix (ctx : 'k RC.field_ctx, twoN : int) : 'k MatCtx.mat =
    let
      val r = #ring ctx
      val z = #zero r
      val o1 = #one r
      val m1 = #neg r o1
      val n = twoN div 2
    in
      Vector.tabulate (twoN, fn i =>
        Vector.tabulate (twoN, fn j =>
          if i < n andalso j = i + n then o1
          else if i >= n andalso j = i - n then m1
          else z))
    end

  (* ---- Standard Lie algebra construction for matrix spaces ---- *)

  (* Construct Lie(so(V, B)) = {X : X*B + B*X^T = 0} in char <> 2 or even-dim char 2
     via the exact isomorphism S = X * B (alternating). *)
  fun buildOrthogonalLieInvB (bdg : budget, ctx : 'k RC.field_ctx, bMat : 'k MatCtx.mat, bInv : 'k MatCtx.mat) : 'k lie_alg =
    let
      val n = Vector.length bMat
      val d = (n * (n - 1)) div 2
      val () = LieBudget.checkLieDim (bdg, "ReductiveGroup.lieAlgebra", d)
    in
      if d = 0 then LieAlg.abelian (ctx, 0)
      else
        let
          val r = #ring ctx
          val o1 = #one r
          val m1 = #neg r o1
          val z = #zero r
          fun collectPairs (i, j, acc) =
            if i >= n then Vector.fromList (List.rev acc)
            else if j >= n then collectPairs (i + 1, i + 2, acc)
            else collectPairs (i, j + 1, (i, j) :: acc)
          val pairs = collectPairs (0, 1, [])
          (* X_a = (E_{i,j} - E_{j,i}) * B^{-1} *)
          val basisMats =
            Vector.tabulate (d, fn a =>
              let val (p, q) = Vector.sub (pairs, a) in
                Vector.tabulate (n, fn row =>
                  if row = p then Vector.sub (bInv, q)
                  else if row = q then Vector.map (#neg r) (Vector.sub (bInv, p))
                  else Vector.tabulate (n, fn _ => z))
              end)
          fun bracketFn (a, b) =
            if a = b then Vector.tabulate (d, fn _ => z)
            else
              let
                val xa = Vector.sub (basisMats, a)
                val xb = Vector.sub (basisMats, b)
                val comm = MatCtx.subMat r (MatCtx.mul r (xa, xb), MatCtx.mul r (xb, xa))
                val prodB = MatCtx.mul r (comm, bMat)
              in
                Vector.tabulate (d, fn k =>
                  let val (p, q) = Vector.sub (pairs, k) in
                    Vector.sub (Vector.sub (prodB, p), q)
                  end)
              end
          val _ = (o1, m1)
        in
          LieAlg.fromBasisBracket bdg (ctx, d, bracketFn)
        end
    end

  (* Odd-dimensional char-2 orthogonal Lie algebra via exact linear constraint kernel. *)
  fun buildOrthogonalLieChar2Odd (bdg : budget, ctx : 'k RC.field_ctx, ps : 'k PS.t) : 'k lie_alg =
    let
      val n = PS.dimension ps
      val d = (n * (n - 1)) div 2
      val () = LieBudget.checkLieDim (bdg, "ReductiveGroup.lieAlgebra", d)
    in
      if d = 0 then LieAlg.abelian (ctx, 0)
      else
        let
          val r = #ring ctx
          val z = #zero r
          val bMat = PS.gramMatrix ps
          val radB = VecSpace.basis (PS.bilinearRadical ps)
          val n2 = n * n
          (* Constraints on X (flattened row-major into length n^2):
             1. (X*B + B*X^T)_{i,j} = 0 for 0 <= i < j < n
             2. (X*B)_{i,i} = 0 for 0 <= i < n
             3. (radVec * X)_j = 0 for each radVec in Rad(B) and 0 <= j < n *)
          fun mkSymEq (i, j) =
            Vector.tabulate (n2, fn idx =>
              let
                val rr = idx div n
                val cc = idx mod n
                val t1 = if rr = i then Vector.sub (Vector.sub (bMat, cc), j) else z
                val t2 = if rr = j then Vector.sub (Vector.sub (bMat, i), cc) else z
              in
                #add r (t1, t2)
              end)
          fun mkDiagEq i =
            Vector.tabulate (n2, fn idx =>
              let val rr = idx div n val cc = idx mod n in
                if rr = i then Vector.sub (Vector.sub (bMat, cc), i) else z
              end)
          fun mkRadEq (rv, j) =
            Vector.tabulate (n2, fn idx =>
              let val rr = idx div n val cc = idx mod n in
                if cc = j then Vector.sub (rv, rr) else z
              end)
          fun symRows (i, j, acc) =
            if i >= n then List.rev acc
            else if j >= n then symRows (i + 1, i + 2, acc)
            else symRows (i, j + 1, mkSymEq (i, j) :: acc)
          val diagRows = List.tabulate (n, mkDiagEq)
          val radRows =
            List.concat (List.tabulate (Vector.length radB, fn k =>
              let val rv = Vector.sub (radB, k) in
                List.tabulate (n, fn j => mkRadEq (rv, j))
              end))
          val eqMat = Vector.fromList (symRows (0, 1, []) @ diagRows @ radRows)
          val kerCols = MatCtx.rightKer ctx eqMat
          val kerRows = MatCtx.transpose kerCols
          val basisMats =
            List.tabulate (Vector.length kerRows, fn k =>
              let val v = Vector.sub (kerRows, k) in
                Vector.tabulate (n, fn i => Vector.tabulate (n, fn j => Vector.sub (v, i * n + j)))
              end)
        in
          LieAlg.fromMatrixGenerators bdg (ctx, n, basisMats)
        end
    end

  (* Symplectic Lie algebra sp(V, J) = {X : X*J + J*X^T = 0} via S = X*J symmetric. *)
  fun buildSymplecticLie (bdg : budget, ctx : 'k RC.field_ctx, jMat : 'k MatCtx.mat) : 'k lie_alg =
    let
      val twoN = Vector.length jMat
      val n = twoN div 2
      val d = n * (2 * n + 1)
      val () = LieBudget.checkLieDim (bdg, "ReductiveGroup.lieAlgebra", d)
      val jInv =
        case MatCtx.invOpt ctx jMat of
          SOME inv => inv
        | NONE => E.raiseError (E.Singular, "ReductiveGroup.lieAlgebra", "symplectic Gram matrix is singular")
      val r = #ring ctx
      val z = #zero r
      fun collectPairs (i, j, acc) =
        if i >= twoN then Vector.fromList (List.rev acc)
        else if j >= twoN then collectPairs (i + 1, i + 1, acc)
        else collectPairs (i, j + 1, (i, j) :: acc)
      val pairs = collectPairs (0, 0, [])
      (* S_{i,i} = E_{i,i}, S_{i,j} = E_{i,j} + E_{j,i} (i < j); X_a = S_a * J^{-1} *)
      val basisMats =
        Vector.tabulate (d, fn a =>
          let val (p, q) = Vector.sub (pairs, a) in
            if p = q then
              Vector.tabulate (twoN, fn row =>
                if row = p then Vector.sub (jInv, p)
                else Vector.tabulate (twoN, fn _ => z))
            else
              Vector.tabulate (twoN, fn row =>
                if row = p then Vector.sub (jInv, q)
                else if row = q then Vector.sub (jInv, p)
                else Vector.tabulate (twoN, fn _ => z))
          end)
      fun bracketFn (a, b) =
        if a = b then Vector.tabulate (d, fn _ => z)
        else
          let
            val xa = Vector.sub (basisMats, a)
            val xb = Vector.sub (basisMats, b)
            val comm = MatCtx.subMat r (MatCtx.mul r (xa, xb), MatCtx.mul r (xb, xa))
            val prodJ = MatCtx.mul r (comm, jMat)
          in
            Vector.tabulate (d, fn k =>
              let val (p, q) = Vector.sub (pairs, k) in
                Vector.sub (Vector.sub (prodJ, p), q)
              end)
          end
    in
      LieAlg.fromBasisBracket bdg (ctx, d, bracketFn)
    end

  (* ---- Unitary involution recovery & Witt/splitting helpers ---- *)

  fun recoverSigma (ctx : 'k RC.field_ctx, ps : 'k PS.t) : 'k -> 'k =
    let
      val n = PS.dimension ps
      val g = PS.gramMatrix ps
      val r = #ring ctx
      val z = #zero r
      val o1 = #one r
      fun findNz (i, j) =
        if i >= n then NONE
        else if j >= n then findNz (i + 1, 0)
        else
          let val cij = Vector.sub (Vector.sub (g, i), j) in
            if not (#isZero r cij) then SOME (i, j, cij)
            else findNz (i, j + 1)
          end
    in
      case findNz (0, 0) of
        NONE => (fn x => x)
      | SOME (i0, j0, gij) =>
          let
            val ei = Vector.tabulate (n, fn k => if k = i0 then o1 else z)
            val invGij = #inv ctx gij
          in
            fn x =>
              let
                val xej = Vector.tabulate (n, fn k => if k = j0 then x else z)
              in
                #mul r (PS.evalBilinear (ps, ei, xej), invGij)
              end
          end
    end

  fun findNonFixedFromWitt
        (ctx : 'k RC.field_ctx,
         sigma : 'k -> 'k,
         gram : 'k MatCtx.mat,
         witt : 'k PS.witt_decomp) : 'k option =
    let
      val eq = #equal (#ring ctx)
      fun checkVec v =
        let
          val n = Vector.length v
          fun lp i =
            if i >= n then NONE
            else
              let val x = Vector.sub (v, i) in
                if not (eq (x, sigma x)) then SOME x else lp (i + 1)
              end
        in
          lp 0
        end
      fun checkVecList [] = NONE
        | checkVecList (v :: vs) =
            (case checkVec v of
               SOME x => SOME x
             | NONE => checkVecList vs)
      val gramRows = List.tabulate (Vector.length gram, fn i => Vector.sub (gram, i))
      val hypVecs = List.concat (List.map (fn (e, f) => [e, f]) (#hyperbolicPairs witt))
      val anisoVecs = List.tabulate (Vector.length (#anisotropic witt), fn i => Vector.sub (#anisotropic witt, i))
    in
      checkVecList (hypVecs @ anisoVecs @ gramRows)
    end

  fun buildQuadraticPolyFallback (ctx : 'k RC.field_ctx) : 'k PolyCtx.poly =
    let
      val r = #ring ctx
      val p = #characteristic r
      val o1 = #one r
      val z = #zero r
    in
      if p = z0 then
        (* x^2 + 1 irreducible over Q *)
        Vector.fromList [o1, z, o1]
      else if p = z2 then
        (* x^2 + x + 1 irreducible over F_2 *)
        Vector.fromList [o1, o1, o1]
      else
        (* Find smallest quadratic non-residue c mod p; x^2 - c is irreducible over F_p *)
        let
          val exp = IntInf.quot (IntInf.- (p, z1), z2)
          fun findNR c =
            if c >= p then #neg r o1
            else
              let
                val cf = #fromInt r c
                val leg = RC.pow r (cf, exp)
              in
                if not (#equal r (leg, o1)) then cf
                else findNR (IntInf.+ (c, z1))
              end
          val nr =
            if IntInf.mod (p, IntInf.fromInt 4) = z3 then #neg r o1
            else findNR z2
        in
          polyX2Minus (ctx, nr)
        end
    end

  (* ---- Orthogonal Witt refinement over Q and finite fields ---- *)

  fun liftRatVec (ctx : 'k RC.field_ctx, v : Q.t vector) : 'k vector =
    Vector.map (#fromRational ctx) v

  fun diagonalEntriesOnSpace (ctx : 'k RC.field_ctx, ps : 'k PS.t, vecs : 'k vector vector) : 'k list =
    let
      val r = #ring ctx
      val k = Vector.length vecs
      val n = PS.dimension ps
      fun vecAdd (u, v) = Vector.tabulate (n, fn i => #add r (Vector.sub (u, i), Vector.sub (v, i)))
      fun vecSub (u, v) = Vector.tabulate (n, fn i => #sub r (Vector.sub (u, i), Vector.sub (v, i)))
      fun vecScale (c, v) = Vector.map (fn x => #mul r (c, x)) v
      fun loop [] acc = List.rev acc
        | loop (vs : 'k vector list) acc =
            let
              fun findNz ([], _) = NONE
                | findNz (v :: rest, seen) =
                    let val d = PS.evalBilinear (ps, v, v) in
                      if not (#isZero r d) then SOME (v, d, List.rev seen @ rest)
                      else findNz (rest, v :: seen)
                    end
            in
              case findNz (vs, []) of
                SOME (u, du, rest) =>
                  let
                    val invD = #inv ctx du
                    fun proj w =
                      let val bwu = PS.evalBilinear (ps, w, u) in
                        if #isZero r bwu then w
                        else vecSub (w, vecScale (#mul r (bwu, invD), u))
                      end
                  in
                    loop (List.map proj rest) (du :: acc)
                  end
              | NONE =>
                  (* Off-diagonal nonzero pair *)
                  let
                    fun findPair [] = NONE
                      | findPair (v :: rest) =
                          let
                            fun scan [] = NONE
                              | scan (w :: ws) =
                                  let val c = PS.evalBilinear (ps, v, w) in
                                    if not (#isZero r c) then SOME (v, w) else scan ws
                                  end
                          in
                            case scan rest of SOME pr => SOME pr | NONE => findPair rest
                          end
                  in
                    case findPair vs of
                      NONE => List.rev acc
                    | SOME (v, w) =>
                        let
                          val u = vecAdd (v, w)
                          val du = PS.evalBilinear (ps, u, u)
                          val invD = #inv ctx du
                          fun dropFirst [] = []
                            | dropFirst (_ :: tl) = tl
                          fun proj z =
                            let val bzu = PS.evalBilinear (ps, z, u) in
                              if #isZero r bzu then z
                              else vecSub (z, vecScale (#mul r (bzu, invD), u))
                            end
                        in
                          loop (List.map proj (dropFirst vs)) (du :: acc)
                        end
                  end
            end
    in
      if k = 0 orelse #characteristic r = z2 then []
      else loop (List.tabulate (k, fn i => Vector.sub (vecs, i))) []
    end

  (* Orthogonalize a vector list into (v, B(v,v)) pairs over char <> 2 *)
  fun orthogonalizeVecs (ctx : 'k RC.field_ctx, ps : 'k PS.t, vecs : 'k vector list) : ('k vector * 'k) list =
    let
      val r = #ring ctx
      val n = PS.dimension ps
      fun vecAdd (u, v) = Vector.tabulate (n, fn i => #add r (Vector.sub (u, i), Vector.sub (v, i)))
      fun vecSub (u, v) = Vector.tabulate (n, fn i => #sub r (Vector.sub (u, i), Vector.sub (v, i)))
      fun vecScale (c, v) = Vector.map (fn x => #mul r (c, x)) v
      fun loop [] acc = List.rev acc
        | loop vs acc =
            let
              fun findNz ([], _) = NONE
                | findNz (v :: rest, seen) =
                    let val d = PS.evalBilinear (ps, v, v) in
                      if not (#isZero r d) then SOME (v, d, List.rev seen @ rest)
                      else findNz (rest, v :: seen)
                    end
            in
              case findNz (vs, []) of
                SOME (u, du, rest) =>
                  let
                    val invD = #inv ctx du
                    fun proj w =
                      let val bwu = PS.evalBilinear (ps, w, u) in
                        if #isZero r bwu then w
                        else vecSub (w, vecScale (#mul r (bwu, invD), u))
                      end
                  in
                    loop (List.map proj rest) ((u, du) :: acc)
                  end
              | NONE =>
                  let
                    fun findPair [] = NONE
                      | findPair (v :: rest) =
                          let
                            fun scan [] = NONE
                              | scan (w :: ws) =
                                  if not (#isZero r (PS.evalBilinear (ps, v, w))) then SOME (v, w)
                                  else scan ws
                          in
                            case scan rest of SOME pr => SOME pr | NONE => findPair rest
                          end
                  in
                    case findPair vs of
                      NONE => List.rev acc
                    | SOME (v, w) =>
                        let
                          val u = vecAdd (v, w)
                          val du = PS.evalBilinear (ps, u, u)
                          val invD = #inv ctx du
                          fun dropFirst [] = [] | dropFirst (_ :: tl) = tl
                          fun proj z =
                            let val bzu = PS.evalBilinear (ps, z, u) in
                              if #isZero r bzu then z
                              else vecSub (z, vecScale (#mul r (bzu, invD), u))
                            end
                        in
                          loop (List.map proj (dropFirst vs)) ((u, du) :: acc)
                        end
                  end
            end
    in
      loop vecs []
    end

  (* Tonelli-Shanks square root in an odd finite field F_q given a known quadratic non-residue `nr`. *)
  fun sqrtOddFiniteWithNR (ctx : 'k RC.field_ctx, q : IntInf.int, nr : 'k, a : 'k) : 'k option =
    let
      val r = #ring ctx
    in
      if #isZero r a then SOME (#zero r)
      else
        let
          val qm1 = IntInf.- (q, z1)
          val leg = RC.pow r (a, IntInf.quot (qm1, z2))
        in
          if not (#equal r (leg, #one r)) then NONE
          else
            let
              fun splitTwos (t, s) =
                if IntInf.rem (t, z2) = z0 then splitTwos (IntInf.quot (t, z2), s + 1)
                else (t, s)
              val (t, s) = splitTwos (qm1, 0)
            in
              if s = 1 then
                SOME (RC.pow r (a, IntInf.quot (IntInf.+ (q, z1), IntInf.fromInt 4)))
              else
                let
                  val c0 = RC.pow r (nr, t)
                  val r0 = RC.pow r (a, IntInf.quot (IntInf.+ (t, z1), z2))
                  val u0 = RC.pow r (a, t)
                  fun loop (m, c, rv, u) =
                    if #equal r (u, #one r) then SOME rv
                    else
                      let
                        fun findI (i, sq) =
                          if i >= m then m
                          else if #equal r (sq, #one r) then i
                          else findI (i + 1, #mul r (sq, sq))
                        val i = findI (1, #mul r (u, u))
                        val exp2 = IntInf.<< (z1, Word.fromInt (m - i - 1))
                        val b = RC.pow r (c, exp2)
                        val b2 = #mul r (b, b)
                      in
                        loop (i, b2, #mul r (rv, b), #mul r (u, b2))
                      end
                in
                  loop (s, c0, r0, u0)
                end
            end
        end
    end

  fun findOddFiniteNR (ctx : 'k RC.field_ctx, p : IntInf.int, q : IntInf.int, hints : 'k list) : 'k option =
    let
      val r = #ring ctx
      val half = IntInf.quot (IntInf.- (q, z1), z2)
      fun isNR x =
        not (#isZero r x) andalso not (#equal r (RC.pow r (x, half), #one r))
      fun scanHints [] = NONE
        | scanHints (x :: xs) = if isNR x then SOME x else scanHints xs
    in
      case scanHints hints of
        SOME nr => SOME nr
      | NONE =>
          let
            val lim = if p < IntInf.fromInt 256 then p else IntInf.fromInt 256
            fun scanInt c =
              if c >= lim then NONE
              else
                let val x = #fromInt r c in
                  if isNR x then SOME x else scanInt (IntInf.+ (c, z1))
                end
          in
            scanInt z2
          end
    end

  (* Refine an orthogonal Witt decomposition over an odd finite field F_q when `ps`
     was built via generic `orthogonalSym` (without `ffOpt`). *)
  fun refineOddFiniteWitt
        (ctx : 'k RC.field_ctx,
         p : IntInf.int,
         q : IntInf.int,
         ps : 'k PS.t,
         wd : 'k PS.witt_decomp) : 'k PS.witt_decomp =
    let
      val r = #ring ctx
      val n = PS.dimension ps
      val twoF = #fromInt r z2
      val aniso0 = List.tabulate (Vector.length (#anisotropic wd), fn i => Vector.sub (#anisotropic wd, i))
      val diag0 = orthogonalizeVecs (ctx, ps, aniso0)
      fun vecAdd (u, v) = Vector.tabulate (n, fn i => #add r (Vector.sub (u, i), Vector.sub (v, i)))
      fun vecSub (u, v) = Vector.tabulate (n, fn i => #sub r (Vector.sub (u, i), Vector.sub (v, i)))
      fun vecScale (c, v) = Vector.map (fn x => #mul r (c, x)) v
      val nrOpt = findOddFiniteNR (ctx, p, q, List.map #2 diag0)
      fun sqrtOpt x =
        case nrOpt of
          SOME nr => sqrtOddFiniteWithNR (ctx, q, nr, x)
        | NONE =>
            if IntInf.mod (q, IntInf.fromInt 4) = z3 then
              let
                val s = RC.pow r (x, IntInf.quot (IntInf.+ (q, z1), IntInf.fromInt 4))
              in
                if #equal r (#mul r (s, s), x) then SOME s else NONE
              end
            else NONE
      fun makeHypPair (e, wRef, dRef) =
        let
          val c = PS.evalBilinear (ps, e, wRef)
          val invC = #inv ctx c
          val coeff = #divF ctx (dRef, #mul r (twoF, #mul r (c, c)))
          val f = vecSub (vecScale (invC, wRef), vecScale (coeff, e))
        in
          (e, f)
        end
      fun splitDiag (xs : ('k vector * 'k) list, hypsRev : ('k vector * 'k vector) list)
          : ('k vector * 'k vector) list * ('k vector * 'k) list =
        let
          (* Try pairing two entries (w0, d0), (wj, dj) where -d0/dj is a square *)
          fun findTwo [] = NONE
            | findTwo ((w0, d0) :: rest) =
                let
                  fun scan ([], _) = NONE
                    | scan ((wj, dj) :: ys, seen) =
                        let val ratio = #neg r (#divF ctx (d0, dj)) in
                          case sqrtOpt ratio of
                            SOME s => SOME ((w0, d0), (wj, dj), s, List.rev seen @ ys)
                          | NONE => scan (ys, (wj, dj) :: seen)
                        end
                in
                  case scan (rest, []) of
                    SOME res => SOME (res, [])
                  | NONE =>
                      (case findTwo rest of
                         NONE => NONE
                       | SOME (res, kept) => SOME (res, (w0, d0) :: kept))
                end
        in
          case findTwo xs of
            SOME (((w0, d0), (w1, _), s, rem), prefix) =>
              let
                val e = vecAdd (w0, vecScale (s, w1))
                val (e', f') = makeHypPair (e, w0, d0)
              in
                splitDiag (prefix @ rem, (e', f') :: hypsRev)
              end
          | NONE =>
              (* If >= 3 entries remain, solve d0*x^2 + d1*y^2 + d2 = 0 *)
              (case xs of
                 (w0, d0) :: (w1, d1) :: (w2, d2) :: rest =>
                   let
                     val lim = if p < IntInf.fromInt 512 then p else IntInf.fromInt 512
                     fun findXY c =
                       if c >= lim then NONE
                       else
                         let
                           val xv = #fromInt r c
                           val rhs = #divF ctx (#neg r (#add r (d2, #mul r (d0, #mul r (xv, xv)))), d1)
                         in
                           case sqrtOpt rhs of
                             SOME yv => SOME (xv, yv)
                           | NONE => findXY (IntInf.+ (c, z1))
                         end
                   in
                     case findXY z0 of
                       NONE => (List.rev hypsRev, xs)
                     | SOME (xv, yv) =>
                         let
                           val e = vecAdd (vecAdd (vecScale (xv, w0), vecScale (yv, w1)), w2)
                           val (e', f') = makeHypPair (e, w2, d2)
                           (* Orthogonal complement of <e', f'> inside <w0, w1, w2> *)
                           val u =
                             vecSub (vecAdd (vecScale (#mul r (yv, d1), w0),
                                             vecScale (#neg r (#mul r (xv, d0)), w1)),
                                     Vector.tabulate (n, fn _ => #zero r))
                           val buF = PS.evalBilinear (ps, u, f')
                           val buE = PS.evalBilinear (ps, u, e')
                           val u' = vecSub (vecSub (u, vecScale (buF, e')), vecScale (buE, f'))
                           val du' = PS.evalBilinear (ps, u', u')
                           val rem' =
                             if #isZero r du' then rest else (u', du') :: rest
                         in
                           splitDiag (rem', (e', f') :: hypsRev)
                         end
                   end
               | _ => (List.rev hypsRev, xs))
        end
      val (newHyps, remAniso) = splitDiag (diag0, [])
    in
      {
        radical = #radical wd,
        hyperbolicPairs = #hyperbolicPairs wd @ newHyps,
        anisotropic = Vector.fromList (List.map #1 remAniso)
      }
    end

  fun computeExactOrthogonalWitt (ctx : 'k RC.field_ctx, ps : 'k PS.t) : 'k PS.witt_decomp =
    if isRatField ctx then
      case tryMatToRatMat (ctx, PS.gramMatrix ps) of
        SOME ratGram =>
          let
            val wdRat = QuadFormExt.wittDecompositionRat ratGram
          in
            {
              radical = Vector.map (fn v => liftRatVec (ctx, v)) (#radical wdRat),
              hyperbolicPairs = List.map (fn (e, f) => (liftRatVec (ctx, e), liftRatVec (ctx, f)))
                                         (#hyperbolicPairs wdRat),
              anisotropic = Vector.map (fn v => liftRatVec (ctx, v)) (#anisotropic wdRat)
            }
          end
      | NONE => PS.wittDecomposition ps
    else
      let
        val wd0 = PS.wittDecomposition ps
      in
        case parseFiniteFieldOrder ctx of
          SOME (p, _, q) =>
            if p <> z2 andalso Vector.length (#anisotropic wd0) >= 2 then
              refineOddFiniteWitt (ctx, p, q, ps, wd0)
            else wd0
        | NONE => wd0
      end

  (* ---- Quaternion algebra (a, b)_K helpers ---- *)

  (* Left-regular 4x4 matrix L_q of q = (x0, x1, x2, x3) in (a, b)_K (char <> 2):
     i^2 = a, j^2 = b, ij = k = -ji, ik = aj, jk = -bi, ki = -aj, kj = bi, k^2 = -ab.
     Column c is q * e_c:
       col 0 (q*1): [x0,    x1,    x2,    x3]
       col 1 (q*i): [a*x1,  x0,   -a*x3,  x2]
       col 2 (q*j): [b*x2,  b*x3,  x0,   -x1]
       col 3 (q*k): [-ab*x3, -b*x2, a*x1, x0] *)
  fun quatLeftRegMat (ctx : 'k RC.field_ctx, a : 'k, b : 'k) (x0 : 'k, x1 : 'k, x2 : 'k, x3 : 'k) : 'k MatCtx.mat =
    let
      val r = #ring ctx
      val mulK = #mul r
      val negK = #neg r
      val ab = mulK (a, b)
    in
      Vector.fromList [
        Vector.fromList [x0, mulK (a, x1), mulK (b, x2), negK (mulK (ab, x3))],
        Vector.fromList [x1, x0, mulK (b, x3), negK (mulK (b, x2))],
        Vector.fromList [x2, negK (mulK (a, x3)), x0, mulK (a, x1)],
        Vector.fromList [x3, x2, negK x1, x0]
      ]
    end

  fun quatMul (ctx : 'k RC.field_ctx, a : 'k, b : 'k)
      ((x0, x1, x2, x3) : 'k * 'k * 'k * 'k,
       (y0, y1, y2, y3) : 'k * 'k * 'k * 'k) : 'k * 'k * 'k * 'k =
    let
      val r = #ring ctx
      val addK = #add r
      val subK = #sub r
      val mulK = #mul r
      val ab = mulK (a, b)
      val c0 = subK (addK (addK (mulK (x0, y0), mulK (a, mulK (x1, y1))),
                           mulK (b, mulK (x2, y2))),
                     mulK (ab, mulK (x3, y3)))
      val c1 = subK (addK (addK (mulK (x0, y1), mulK (x1, y0)),
                           mulK (b, mulK (x3, y2))),
                     mulK (b, mulK (x2, y3)))
      val c2 = subK (addK (addK (mulK (x0, y2), mulK (x2, y0)),
                           mulK (a, mulK (x1, y3))),
                     mulK (a, mulK (x3, y1)))
      val c3 = subK (addK (addK (mulK (x0, y3), mulK (x3, y0)),
                           mulK (x1, y2)),
                     mulK (x2, y1))
    in
      (c0, c1, c2, c3)
    end

  fun quatNrd (ctx : 'k RC.field_ctx, a : 'k, b : 'k) (x0 : 'k, x1 : 'k, x2 : 'k, x3 : 'k) : 'k =
    let
      val r = #ring ctx
      val addK = #add r
      val subK = #sub r
      val mulK = #mul r
      val ab = mulK (a, b)
    in
      addK (subK (subK (mulK (x0, x0), mulK (a, mulK (x1, x1))),
                  mulK (b, mulK (x2, x2))),
            mulK (ab, mulK (x3, x3)))
    end

  fun isQuatSplitInField (ctx : 'k RC.field_ctx, a : 'k, b : 'k) : bool =
    let
      val r = #ring ctx
      val o1 = #one r
    in
      if #equal r (a, o1) orelse #equal r (b, o1) then true
      else if #isZero r (#add r (a, b)) then true
      else if #equal r (#add r (a, b), o1) then true
      else
        case parseFiniteFieldOrder ctx of
          SOME _ => true (* Wedderburn's Little Theorem: every quaternion algebra over F_q splits *)
        | NONE =>
            if isRatField ctx then
              (case (tryToRat (ctx, a), tryToRat (ctx, b)) of
                 (SOME aQ, SOME bQ) => isRatQuatSplit (aQ, bQ)
               | _ => false)
            else
              (case (isSquareInField (ctx, a), isSquareInField (ctx, b)) of
                 (SOME true, _) => true
               | (_, SOME true) => true
               | _ =>
                   if #characteristic r = z0 then
                     (case (tryToRat (ctx, a), tryToRat (ctx, b)) of
                        (SOME aQ, SOME bQ) => isRatQuatSplit (aQ, bQ)
                      | _ => false)
                   else false)
    end

  (* Find a pure quaternion h0 = u*i + v*j + w*k with h0^2 = 1 in a split quaternion algebra (a, b)_K *)
  fun findSplitQuatCartan (ctx : 'k RC.field_ctx, a : 'k, b : 'k) : ('k * 'k * 'k * 'k) option =
    let
      val r = #ring ctx
      val z = #zero r
      val o1 = #one r
      val twoF = #fromInt r z2
      fun checkTriple (u, v, w) =
        let
          val sq = quatNrd (ctx, a, b) (z, u, v, w) (* = -(a u^2 + b v^2 - ab w^2) *)
        in
          if #equal r (#neg r sq, o1) then SOME (z, u, v, w) else NONE
        end
    in
      if #characteristic r = z2 then NONE
      else if #equal r (a, o1) then SOME (z, o1, z, z)
      else if #equal r (b, o1) then SOME (z, z, o1, z)
      else if #equal r (#add r (a, b), o1) then SOME (z, o1, o1, z)
      else if #isZero r (#add r (a, b)) then
        let
          val twoA = #mul r (twoF, a)
          val u = #divF ctx (#add r (o1, a), twoA)
          val v = #divF ctx (#sub r (o1, a), twoA)
        in
          SOME (z, u, v, z)
        end
      else if isRatField ctx then
        (case (tryToRat (ctx, a), tryToRat (ctx, b)) of
           (SOME aQ, SOME bQ) =>
             (case ratSqrtOpt aQ of
                SOME s => SOME (z, #fromRational ctx (Q.inv s), z, z)
              | NONE =>
                  (case ratSqrtOpt bQ of
                     SOME s => SOME (z, z, #fromRational ctx (Q.inv s), z)
                   | NONE =>
                       let
                         val abQ = Q.* (aQ, bQ)
                         val mat = RatMat.fromRows (Vector.fromList [
                           Vector.fromList [aQ, Q.zero, Q.zero, Q.zero],
                           Vector.fromList [Q.zero, bQ, Q.zero, Q.zero],
                           Vector.fromList [Q.zero, Q.zero, Q.~ abQ, Q.zero],
                           Vector.fromList [Q.zero, Q.zero, Q.zero, Q.~ Q.one]
                         ])
                         val (iMat, _) = RatMat.clearDenom mat
                       in
                         case QuadForm.solve iMat of
                           QuadForm.LocalObstruction _ => NONE
                         | QuadForm.Isotropic sol =>
                             let
                               val u0 = #fromInt r (Vector.sub (sol, 0))
                               val v0 = #fromInt r (Vector.sub (sol, 1))
                               val w0 = #fromInt r (Vector.sub (sol, 2))
                               val t0 = #fromInt r (Vector.sub (sol, 3))
                             in
                               if not (#isZero r t0) then
                                 let val invT = #inv ctx t0 in
                                   checkTriple (#mul r (u0, invT), #mul r (v0, invT), #mul r (w0, invT))
                                 end
                               else
                                 (* e = u0*i + v0*j + w0*k has e^2 = 0; complete via f in {i, j, k} *)
                                 let
                                   val eQ = (z, u0, v0, w0)
                                   fun tryF fQ =
                                     let
                                       val (s0, _, _, _) = quatMul (ctx, a, b) (eQ, fQ)
                                       val (s1, _, _, _) = quatMul (ctx, a, b) (fQ, eQ)
                                       val c = #add r (s0, s1)
                                     in
                                       if #isZero r c then NONE
                                       else
                                         let
                                           val (f2, _, _, _) = quatMul (ctx, a, b) (fQ, fQ)
                                           val lam = #divF ctx (#sub r (o1, f2), c)
                                           val (_, fu, fv, fw) = fQ
                                         in
                                           checkTriple (#add r (fu, #mul r (lam, u0)),
                                                        #add r (fv, #mul r (lam, v0)),
                                                        #add r (fw, #mul r (lam, w0)))
                                         end
                                     end
                                 in
                                   case tryF (z, o1, z, z) of
                                     SOME h => SOME h
                                   | NONE =>
                                       (case tryF (z, z, o1, z) of
                                          SOME h => SOME h
                                        | NONE => tryF (z, z, z, o1))
                                 end
                             end
                       end))
         | _ => NONE)
      else
        case parseFiniteFieldOrder ctx of
          SOME (p, _, q) =>
            if p = z2 then NONE
            else
              let
                val nrOpt = findOddFiniteNR (ctx, p, q, [a, b, #neg r a, #neg r b])
                fun sOpt x =
                  case nrOpt of
                    SOME nr => sqrtOddFiniteWithNR (ctx, q, nr, x)
                  | NONE =>
                      if IntInf.mod (q, IntInf.fromInt 4) = z3 then
                        let val s = RC.pow r (x, IntInf.quot (IntInf.+ (q, z1), IntInf.fromInt 4)) in
                          if #equal r (#mul r (s, s), x) then SOME s else NONE
                        end
                      else NONE
              in
                case sOpt a of
                  SOME s => SOME (z, #inv ctx s, z, z)
                | NONE =>
                    (case sOpt b of
                       SOME s => SOME (z, z, #inv ctx s, z)
                     | NONE =>
                         let
                           val lim = if p < IntInf.fromInt 512 then p else IntInf.fromInt 512
                           fun scan c =
                             if c >= lim then NONE
                             else
                               let
                                 val u = #fromInt r c
                                 val rhs = #divF ctx (#sub r (o1, #mul r (a, #mul r (u, u))), b)
                               in
                                 case sOpt rhs of
                                   SOME v => SOME (z, u, v, z)
                                 | NONE => scan (IntInf.+ (c, z1))
                               end
                         in
                           scan z0
                         end)
              end
        | NONE => NONE
    end

  (* Exact reduced norm Nrd(Q) of an n x n matrix Q over quaternion algebra (a, b)_K
     via embedding D -> M_2(K[t]/(t^2 - a)) (with exact fallback if a = s^2 in K). *)
  fun quatMatrixNrd (ctx : 'k RC.field_ctx, a : 'k, b : 'k, qMat : ('k * 'k * 'k * 'k) vector vector) : 'k =
    let
      val n = Vector.length qMat
      val r = #ring ctx
      val addK = #add r
      val subK = #sub r
      val mulK = #mul r
      val negK = #neg r
      val z = #zero r
      val o1 = #one r
    in
      if n = 0 then o1
      else if n = 1 then
        quatNrd (ctx, a, b) (Vector.sub (Vector.sub (qMat, 0), 0))
      else
        let
          (* Evaluate embedding at t = s in K (when s^2 = a) *)
          fun detAtSqrt (s : 'k) : 'k =
            let
              val m2 =
                Vector.tabulate (2 * n, fn i =>
                  let
                    val br = i div 2
                    val sr = i mod 2
                    val qRow = Vector.sub (qMat, br)
                  in
                    Vector.tabulate (2 * n, fn j =>
                      let
                        val bc = j div 2
                        val sc = j mod 2
                        val (x0, x1, x2, x3) = Vector.sub (qRow, bc)
                      in
                        case (sr, sc) of
                          (0, 0) => addK (x0, mulK (x1, s))
                        | (0, 1) => mulK (b, addK (x2, mulK (x3, s)))
                        | (1, 0) => subK (x2, mulK (x3, s))
                        | _      => subK (x0, mulK (x1, s))
                      end)
                  end)
            in
              MatCtx.det ctx m2
            end

          (* Gaussian elimination over the 2D K-algebra R = K[t]/(t^2 - a), where elements are (u, v) = u + v*t.
             If a nonzero non-unit (u, v) with u^2 - a*v^2 = 0 is encountered, then s = u/v satisfies s^2 = a! *)
          fun extAdd ((u1, v1), (u2, v2)) = (addK (u1, u2), addK (v1, v2))
          fun extSub ((u1, v1), (u2, v2)) = (subK (u1, u2), subK (v1, v2))
          fun extNeg (u, v) = (negK u, negK v)
          fun extMul ((u1, v1), (u2, v2)) =
            (addK (mulK (u1, u2), mulK (a, mulK (v1, v2))),
             addK (mulK (u1, v2), mulK (v1, u2)))
          fun extIsZero (u, v) = #isZero r u andalso #isZero r v
          datatype inv_res =
              InvOk of 'k * 'k
            | FoundSqrt of 'k
          fun extInv (u, v) =
            let val norm = subK (mulK (u, u), mulK (a, mulK (v, v))) in
              if #isZero r norm then
                if #isZero r v then FoundSqrt z
                else FoundSqrt (#divF ctx (u, v))
              else
                let val invN = #inv ctx norm in
                  InvOk (mulK (u, invN), negK (mulK (v, invN)))
                end
            end

          val m2Ext =
            Vector.tabulate (2 * n, fn i =>
              let
                val br = i div 2
                val sr = i mod 2
                val qRow = Vector.sub (qMat, br)
              in
                Vector.tabulate (2 * n, fn j =>
                  let
                    val bc = j div 2
                    val sc = j mod 2
                    val (x0, x1, x2, x3) = Vector.sub (qRow, bc)
                  in
                    case (sr, sc) of
                      (0, 0) => (x0, x1)
                    | (0, 1) => (mulK (b, x2), mulK (b, x3))
                    | (1, 0) => (x2, negK x3)
                    | _      => (x0, negK x1)
                  end)
              end)

          val dim2 = 2 * n
          fun elim (col : int, rows : ('k * 'k) vector list, detAcc : 'k * 'k) : 'k =
            if col >= dim2 then #1 detAcc
            else
              let
                fun findPiv ([], _) = NONE
                  | findPiv (row :: rest, seen) =
                      if not (extIsZero (Vector.sub (row, col))) then
                        SOME (row, List.rev seen, rest)
                      else findPiv (rest, row :: seen)
              in
                case findPiv (rows, []) of
                  NONE => z
                | SOME (pivRow, beforeRows, afterRows) =>
                    let
                      val piv = Vector.sub (pivRow, col)
                      val signFlip = (List.length beforeRows) mod 2 = 1
                      val detAcc' =
                        let val d1 = extMul (detAcc, piv) in
                          if signFlip then extNeg d1 else d1
                        end
                    in
                      case extInv piv of
                        FoundSqrt s => detAtSqrt s
                      | InvOk pivInv =>
                          let
                            val remRows = beforeRows @ afterRows
                            val nextRows =
                              List.map (fn row =>
                                let val factor = Vector.sub (row, col) in
                                  if extIsZero factor then row
                                  else
                                    let val mult = extMul (factor, pivInv) in
                                      Vector.tabulate (dim2, fn j =>
                                        if j < col then (z, z)
                                        else extSub (Vector.sub (row, j), extMul (mult, Vector.sub (pivRow, j))))
                                    end
                                end) remRows
                          in
                            elim (col + 1, nextRows, detAcc')
                          end
                    end
              end
          val initRows = List.tabulate (dim2, fn i => Vector.sub (m2Ext, i))
        in
          elim (0, initRows, (o1, z))
        end
    end

  (* ---- Root datum helpers ---- *)

  (* Standard GL_n root datum: simpleRoots = simpleCoroots = [e_i - e_{i+1}] in Z^n *)
  fun glRootDatum (bdg : budget, n : int) : RootDatum.t =
    if n = 1 then RootDatum.toral 1
    else
      let
        val m = IntMat.tabulate (n - 1, n, fn (i, j) =>
          if j = i then z1 else if j = i + 1 then zm1 else z0)
      in
        RootDatum.fromRootsAndCoroots bdg {simpleRoots = m, simpleCoroots = m}
      end

  (* Intermediate CustomIsogeny matrix M for SO_{2m} (m >= 2):
     index 2 inside P(D_m) / P(A1 + A1), stable under the order-2 outer automorphism. *)
  fun soEvenIsogenyMat (m : int) : IntMat.t =
    if m = 2 then
      IntMat.fromRows (Vector.fromList [
        Vector.fromList [z1, z1],
        Vector.fromList [z0, z2]
      ])
    else
      IntMat.tabulate (m, m, fn (i, j) =>
        if i < m - 2 then (if i = j then z1 else z0)
        else if i = m - 2 then (if j = m - 2 orelse j = m - 1 then z1 else z0)
        else (if j = m - 1 then z2 else z0))

  fun untwistDatum (bdg : budget, rd : RootDatum.t) : RootDatum.t =
    if RootDatum.isSplit rd then rd
    else if RootDatum.rank rd = 0 then RootDatum.toral (RootDatum.dimension rd)
    else
      RootDatum.fromRootsAndCoroots bdg {
        simpleRoots = RootDatum.simpleRoots rd,
        simpleCoroots = RootDatum.simpleCoroots rd
      }

  fun stripToralFromDatum (bdg : budget, rd : RootDatum.t) : RootDatum.t =
    let
      val r = RootDatum.rank rd
      val d = RootDatum.dimension rd
    in
      if r = 0 then RootDatum.toral 0
      else if r = d then rd
      else
        let
          val cnameSS = List.filter (fn cp => #family cp <> Cartan.T) (RootDatum.cartanName rd)
          val txt = Cartan.formatName cnameSS
          val isog =
            case RootDatum.isogenyType rd of
              RootDatum.Adjoint => RootDatum.Adjoint
            | RootDatum.SC => RootDatum.SC
            | RootDatum.CustomIsogeny _ =>
                if RootDatum.isSimplyConnected rd then RootDatum.SC
                else if RootDatum.isAdjoint rd then RootDatum.Adjoint
                else RootDatum.SC
        in
          case RootDatum.twistSpec rd of
            RootDatum.Split => RootDatum.fromName bdg (txt, isog)
          | tw => RootDatum.twisted bdg (txt, isog, tw)
        end
    end

  (* ---- Public constructors ---- *)

  fun generalLinear (ctx : 'k RC.field_ctx, n : int) : 'k t =
    if n < 1 then
      E.raiseError (E.Domain, "ReductiveGroup.generalLinear", "degree n must be >= 1")
    else
      {field = ctx, kind = KGeneralLinear n}

  fun specialLinear (ctx : 'k RC.field_ctx, n : int) : 'k t =
    if n < 2 then
      E.raiseError (E.Domain, "ReductiveGroup.specialLinear", "degree n must be >= 2")
    else
      {field = ctx, kind = KSpecialLinear n}

  fun symplectic (ctx : 'k RC.field_ctx, twoN : int) : 'k t =
    if twoN < 2 orelse twoN mod 2 <> 0 then
      E.raiseError (E.Domain, "ReductiveGroup.symplectic", "symplectic degree must be even and >= 2")
    else
      {field = ctx, kind = KSymplectic {dim = twoN, psOpt = NONE, gram = standardSympMatrix (ctx, twoN)}}

  fun buildOrthogonal (oper : string, ctx : 'k RC.field_ctx, ps : 'k PS.t, special : bool) : 'k t =
    let
      val () = checkSameField (oper, ctx, PS.field ps)
      val () =
        case PS.kind ps of
          PS.OrthogonalSym => ()
        | PS.OrthogonalQuad => ()
        | _ => E.raiseError (E.Domain, oper, "polar space must be orthogonal")
      val n = PS.dimension ps
      val r = #ring ctx
      val isChar2 = (#characteristic r = z2)
      val () =
        if n < 1 then
          E.raiseError (E.Domain, oper, "orthogonal polar space dimension must be >= 1")
        else if PS.isSingular ps then
          E.raiseError (E.Domain, oper, "orthogonal polar space must be non-degenerate / non-singular")
        else if not isChar2 andalso not (PS.isNondegenerate ps) then
          E.raiseError (E.Domain, oper, "orthogonal polar space must be non-degenerate")
        else if isChar2 andalso n mod 2 = 0 andalso not (PS.isNondegenerate ps) then
          E.raiseError (E.Domain, oper, "even-dimensional orthogonal polar space must be non-degenerate")
        else ()

      val witt = computeExactOrthogonalWitt (ctx, ps)
      val wittIdx = List.length (#hyperbolicPairs witt)
      val anisoDim = n - 2 * wittIdx
      val m = n div 2
      val isEven = (n mod 2 = 0)
      val anisoDiag = diagonalEntriesOnSpace (ctx, ps, #anisotropic witt)

      (* Signed discriminant (-1)^m * det(gram) for even n in char <> 2 *)
      val signedDiscOpt =
        if isEven andalso not isChar2 then
          let
            val detG = MatCtx.det ctx (PS.gramMatrix ps)
            val sgnDet = if m mod 2 = 1 then #neg r detG else detG
          in
            SOME sgnDet
          end
        else NONE

      val discIsSquare =
        if not isEven then true
        else if anisoDim = 0 then true
        else if isChar2 then
          (case PS.arfInvariantOpt ps of
             SOME 0 => true
           | SOME 1 => false
           | _ => anisoDim = 0)
        else
          (case signedDiscOpt of
             NONE => true
           | SOME sdisc =>
               if anisoDim = 2 then false
               else
                 (case isSquareInField (ctx, sdisc) of
                    SOME b => b
                  | NONE => false))

      val isSplitFlag = if isEven then anisoDim = 0 else anisoDim <= 1
      val isQuasiSplitFlag =
        if isSplitFlag then true
        else if not isEven then false
        else if n = 2 then true
        else (not discIsSquare) andalso anisoDim = 2

      (* Quaternion algebra / Clifford invariants for non-quasi-split orthogonal kernels *)
      val (quatInvs, brauerOrd) =
        if isQuasiSplitFlag orelse isChar2 then ([], 1)
        else
          case anisoDiag of
            d0 :: d1 :: d2 :: _ =>
              let
                val inv0 = #inv ctx d0
                val c1 = #mul r (d1, inv0)
                val c2 = #mul r (d2, inv0)
                val qa = #neg r c1
                val qb = #neg r c2
                val qPair = (squareFreeRep (ctx, qa), squareFreeRep (ctx, qb))
                val isSp = isQuatSplitInField (ctx, #1 qPair, #2 qPair)
              in
                if anisoDim <= 4 then
                  ([qPair], 2)
                else if not isSp then
                  ([qPair], 2)
                else if isRatField ctx then
                  (case tryMatToRatMat (ctx, PS.gramMatrix ps) of
                     SOME ratG =>
                       let
                         val ram = QuadFormExt.ramifiedPrimes ratG
                         val wInf = QuadFormExt.wittInvariant (ratG, NONE)
                       in
                         if not (List.null ram) orelse wInf = ~1 then ([qPair], 2)
                         else ([], 1)
                       end
                   | NONE => ([qPair], 2))
                else ([qPair], 2)
              end
          | _ => ([], 1)

      (* Minimal splitting polynomial descriptor *)
      val (splitDeg, splitPoly) =
        if isSplitFlag then
          (1, polyX ctx)
        else if isEven andalso not discIsSquare then
          if isChar2 then
            (* 2D char-2 anisotropic core: x^2 + x + a*b *)
            let
              val anisoV = #anisotropic witt
              val cConst =
                if Vector.length anisoV >= 2 then
                  let
                    val u0 = Vector.sub (anisoV, 0)
                    val u1 = Vector.sub (anisoV, 1)
                    val qa = PS.evalQuad (ps, u0)
                    val qb = PS.evalQuad (ps, u1)
                    val b01 = PS.evalBilinear (ps, u0, u1)
                  in
                    if #isZero r b01 then #one r
                    else #divF ctx (#mul r (qa, qb), #mul r (b01, b01))
                  end
                else #one r
            in
              (2, Vector.fromList [cConst, #one r, #one r])
            end
          else
            let
              val dRep =
                case signedDiscOpt of
                  SOME sd => squareFreeRep (ctx, sd)
                | NONE => #neg r (#one r)
            in
              (2, polyX2Minus (ctx, dRep))
            end
        else
          (* Inner form anisotropic kernel: first anisotropic 2D pair <d0, d1> splits over x^2 + d0*d1 *)
          let
            val rVal =
              case anisoDiag of
                d0 :: d1 :: _ => squareFreeRep (ctx, #neg r (#mul r (d0, d1)))
              | _ => #neg r (#one r)
          in
            (2, polyX2Minus (ctx, rVal))
          end
    in
      {
        field = ctx,
        kind = KOrthogonal {
          ps = ps,
          special = special,
          witt = witt,
          wittIdx = wittIdx,
          anisoDim = anisoDim,
          anisoDiag = anisoDiag,
          signedDiscOpt = signedDiscOpt,
          discIsSquare = discIsSquare,
          quatInvs = quatInvs,
          splitPoly = splitPoly,
          splitDeg = splitDeg,
          brauerOrder = brauerOrd
        }
      }
    end

  fun orthogonal (ctx : 'k RC.field_ctx, ps : 'k PS.t) : 'k t =
    buildOrthogonal ("ReductiveGroup.orthogonal", ctx, ps, false)

  fun specialOrthogonal (ctx : 'k RC.field_ctx, ps : 'k PS.t) : 'k t =
    buildOrthogonal ("ReductiveGroup.specialOrthogonal", ctx, ps, true)

  fun buildUnitary (oper : string, ctx : 'k RC.field_ctx, ps : 'k PS.t, special : bool) : 'k t =
    let
      val () = checkSameField (oper, ctx, PS.field ps)
      val () =
        case PS.kind ps of
          PS.Unitary => ()
        | _ => E.raiseError (E.Domain, oper, "polar space must be unitary (Hermitian)")
      val n = PS.dimension ps
      val () =
        if n < 1 then
          E.raiseError (E.Domain, oper, "unitary polar space dimension must be >= 1")
        else if not (PS.isNondegenerate ps) then
          E.raiseError (E.Domain, oper, "unitary polar space must be non-degenerate")
        else ()
      val sigma = recoverSigma (ctx, ps)
      val witt = PS.wittDecomposition ps
      val wittIdx = List.length (#hyperbolicPairs witt)
      val anisoDim = n - 2 * wittIdx
      val nonFixedOpt = findNonFixedFromWitt (ctx, sigma, PS.gramMatrix ps, witt)
      val r = #ring ctx
      val splitPoly =
        case nonFixedOpt of
          SOME alpha =>
            let
              val sa = sigma alpha
              val tr = #add r (alpha, sa)
              val nm = #mul r (alpha, sa)
            in
              Vector.fromList [nm, #neg r tr, #one r]
            end
        | NONE => buildQuadraticPolyFallback ctx
    in
      {
        field = ctx,
        kind = KUnitary {
          ps = ps,
          special = special,
          sigma = sigma,
          witt = witt,
          wittIdx = wittIdx,
          anisoDim = anisoDim,
          nonFixedOpt = nonFixedOpt,
          splitPoly = splitPoly
        }
      }
    end

  fun unitary (ctx : 'k RC.field_ctx, ps : 'k PS.t) : 'k t =
    buildUnitary ("ReductiveGroup.unitary", ctx, ps, false)

  fun specialUnitary (ctx : 'k RC.field_ctx, ps : 'k PS.t) : 'k t =
    buildUnitary ("ReductiveGroup.specialUnitary", ctx, ps, true)

  fun fromPolarForm (ps : 'k PS.t, {special} : {special : bool}) : 'k t =
    let
      val ctx = PS.field ps
      val n = PS.dimension ps
    in
      case PS.kind ps of
        PS.Symplectic =>
          if n < 2 orelse n mod 2 <> 0 orelse not (PS.isNondegenerate ps) then
            E.raiseError (E.Domain, "ReductiveGroup.fromPolarForm",
              "symplectic polar space must be non-degenerate of positive even dimension")
          else
            {field = ctx, kind = KSymplectic {dim = n, psOpt = SOME ps, gram = PS.gramMatrix ps}}
      | PS.OrthogonalSym =>
          buildOrthogonal ("ReductiveGroup.fromPolarForm", ctx, ps, special)
      | PS.OrthogonalQuad =>
          buildOrthogonal ("ReductiveGroup.fromPolarForm", ctx, ps, special)
      | PS.Unitary =>
          buildUnitary ("ReductiveGroup.fromPolarForm", ctx, ps, special)
    end

  fun fromRootDatum (bdg : budget) (ctx : 'k RC.field_ctx, rd : root_datum) : 'k t =
    if not (RootDatum.isReduced rd) then
      E.raiseError (E.Domain, "ReductiveGroup.fromRootDatum",
        "reductive algebraic group requires a reduced root datum")
    else
      let
        val nPos = RootDatum.numPosRoots rd
        val d = RootDatum.dimension rd
        val dimG = 2 * nPos + d
        val () = LieBudget.checkRoots (bdg, "ReductiveGroup.fromRootDatum", 2 * nPos)
        val () = LieBudget.checkLieDim (bdg, "ReductiveGroup.fromRootDatum", dimG)
        val matDeg = if RootDatum.rank rd = 0 then d else dimG
      in
        {field = ctx, kind = KRootDatum {rd = rd, matDeg = matDeg}}
      end

  fun fromQuaternionInnerForm (bdg : budget) (ctx : 'k RC.field_ctx, (a, b) : 'k * 'k, n : int) : 'k t =
    let
      val r = #ring ctx
      val () =
        if n < 1 then
          E.raiseError (E.Domain, "ReductiveGroup.fromQuaternionInnerForm", "degree n must be >= 1")
        else if #isZero r a orelse #isZero r b then
          E.raiseError (E.Domain, "ReductiveGroup.fromQuaternionInnerForm",
            "quaternion algebra parameters (a, b) must both be nonzero")
        else ()
      val dimG = 4 * n * n - 1
      val () = LieBudget.checkLieDim (bdg, "ReductiveGroup.fromQuaternionInnerForm", dimG)
      val isSplitQ = isQuatSplitInField (ctx, a, b)
      val splitPoly =
        if isSplitQ then polyX ctx
        else
          let val aRep = squareFreeRep (ctx, a) in
            polyX2Minus (ctx, aRep)
          end
    in
      {
        field = ctx,
        kind = KQuaternionSL {
          a = a,
          b = b,
          n = n,
          isSplitQuat = isSplitQ,
          splitPoly = splitPoly
        }
      }
    end

  fun torus (ctx : 'k RC.field_ctx, r : int) : 'k t =
    if r < 0 then
      E.raiseError (E.Domain, "ReductiveGroup.torus", "torus rank must be >= 0")
    else
      {field = ctx, kind = KTorus {rank = r}}

  fun directProduct (g1 : 'k t, g2 : 'k t) : 'k t =
    let
      val () = checkSameField ("ReductiveGroup.directProduct", #field g1, #field g2)
    in
      {field = #field g1, kind = KProduct (g1, g2)}
    end

  (* ---- Basic structural invariants ---- *)

  fun field (g : 'k t) : 'k RC.field_ctx = #field g

  fun family (g : 'k t) : form_family =
    case #kind g of
      KGeneralLinear _ => GeneralLinear
    | KSpecialLinear _ => SpecialLinear
    | KSymplectic _ => Symplectic
    | KOrthogonal {special, ...} => if special then SpecialOrthogonal else Orthogonal
    | KUnitary {special, ...} => if special then SpecialUnitary else Unitary
    | KQuaternionSL _ => SpecialLinear
    | KTorus _ => Torus
    | KRootDatum {rd, ...} =>
        if RootDatum.rank rd = 0 then Torus
        else
          (case RootDatum.cartanName rd of
             [cp] =>
               (case #family cp of
                  Cartan.G => ExceptionalForm (Cartan.formatName [cp])
                | Cartan.F => ExceptionalForm (Cartan.formatName [cp])
                | Cartan.E => ExceptionalForm (Cartan.formatName [cp])
                | _ => CustomReductive)
           | _ => CustomReductive)
    | KProduct _ => CustomReductive

  fun degree (g : 'k t) : int =
    case #kind g of
      KGeneralLinear n => n
    | KSpecialLinear n => n
    | KSymplectic {dim, ...} => dim
    | KOrthogonal {ps, ...} => PS.dimension ps
    | KUnitary {ps, ...} => PS.dimension ps
    | KQuaternionSL {n, ...} => 4 * n
    | KTorus {rank} => rank
    | KRootDatum {matDeg, ...} => matDeg
    | KProduct (g1, g2) => degree g1 + degree g2

  fun dimension (g : 'k t) : int =
    case #kind g of
      KGeneralLinear n => n * n
    | KSpecialLinear n => n * n - 1
    | KSymplectic {dim, ...} =>
        let val n = dim div 2 in n * (2 * n + 1) end
    | KOrthogonal {ps, ...} =>
        let val n = PS.dimension ps in (n * (n - 1)) div 2 end
    | KUnitary {ps, special, ...} =>
        let val n = PS.dimension ps in
          if special then n * n - 1 else n * n
        end
    | KQuaternionSL {n, ...} => 4 * n * n - 1
    | KTorus {rank} => rank
    | KRootDatum {rd, ...} => 2 * RootDatum.numPosRoots rd + RootDatum.dimension rd
    | KProduct (g1, g2) => dimension g1 + dimension g2

  fun rank (g : 'k t) : int =
    case #kind g of
      KGeneralLinear n => n
    | KSpecialLinear n => n - 1
    | KSymplectic {dim, ...} => dim div 2
    | KOrthogonal {ps, ...} => PS.dimension ps div 2
    | KUnitary {ps, special, ...} =>
        let val n = PS.dimension ps in
          if special then n - 1 else n
        end
    | KQuaternionSL {n, ...} => 2 * n - 1
    | KTorus {rank = r} => r
    | KRootDatum {rd, ...} => RootDatum.dimension rd
    | KProduct (g1, g2) => rank g1 + rank g2

  fun semisimpleRank (g : 'k t) : int =
    case #kind g of
      KGeneralLinear n => n - 1
    | KSpecialLinear n => n - 1
    | KSymplectic {dim, ...} => dim div 2
    | KOrthogonal {ps, ...} =>
        let val n = PS.dimension ps in
          if n <= 2 then 0 else n div 2
        end
    | KUnitary {ps, ...} => PS.dimension ps - 1
    | KQuaternionSL {n, ...} => 2 * n - 1
    | KTorus _ => 0
    | KRootDatum {rd, ...} => RootDatum.rank rd
    | KProduct (g1, g2) => semisimpleRank g1 + semisimpleRank g2

  fun relativeRank (g : 'k t) : int =
    case #kind g of
      KGeneralLinear n => n
    | KSpecialLinear n => n - 1
    | KSymplectic {dim, ...} => dim div 2
    | KOrthogonal {wittIdx, ...} => wittIdx
    | KUnitary {wittIdx, ...} => wittIdx
    | KQuaternionSL {n, isSplitQuat, ...} =>
        if isSplitQuat then 2 * n - 1 else n - 1
    | KTorus {rank = r} => r
    | KRootDatum {rd, ...} =>
        if RootDatum.isSplit rd then RootDatum.dimension rd
        else RootDatum.twistedRank rd + RootDatum.toralRank rd
    | KProduct (g1, g2) => relativeRank g1 + relativeRank g2

  fun isConnected (g : 'k t) : bool =
    case #kind g of
      KOrthogonal {ps, special, ...} =>
        if special then true
        else PS.dimension ps = 1 andalso #characteristic (#ring (#field g)) = z2
    | KProduct (g1, g2) => isConnected g1 andalso isConnected g2
    | _ => true

  fun componentGroup (g : 'k t) : AG.t =
    case #kind g of
      KOrthogonal {ps, special, ...} =>
        if special then AG.fromInvariants (0, [])
        else if PS.dimension ps = 1 andalso #characteristic (#ring (#field g)) = z2 then
          AG.fromInvariants (0, [])
        else AG.fromInvariants (0, [z2])
    | KProduct (g1, g2) => AG.directSum (componentGroup g1, componentGroup g2)
    | _ => AG.fromInvariants (0, [])

  fun connectedComponent (g : 'k t) : 'k t =
    case #kind g of
      KOrthogonal (info as {special, ...}) =>
        if special then g
        else
          {
            field = #field g,
            kind = KOrthogonal {
              ps = #ps info,
              special = true,
              witt = #witt info,
              wittIdx = #wittIdx info,
              anisoDim = #anisoDim info,
              anisoDiag = #anisoDiag info,
              signedDiscOpt = #signedDiscOpt info,
              discIsSquare = #discIsSquare info,
              quatInvs = #quatInvs info,
              splitPoly = #splitPoly info,
              splitDeg = #splitDeg info,
              brauerOrder = #brauerOrder info
            }
          }
    | KProduct (g1, g2) => directProduct (connectedComponent g1, connectedComponent g2)
    | _ => g

  fun isReductive (_ : 'k t) : bool = true

  fun isSemisimple (g : 'k t) : bool =
    rank g = semisimpleRank g

  fun isSimple (g : 'k t) : bool =
    case #kind g of
      KGeneralLinear _ => false
    | KSpecialLinear _ => true
    | KSymplectic _ => true
    | KOrthogonal {ps, ...} =>
        let val n = PS.dimension ps in
          n = 3 orelse n >= 5
        end
    | KUnitary {ps, special, ...} =>
        special andalso PS.dimension ps >= 2
    | KQuaternionSL _ => true
    | KTorus _ => false
    | KRootDatum {rd, ...} =>
        RootDatum.isSemisimple rd andalso RootDatum.isIrreducible rd
    | KProduct (g1, g2) =>
        (isSimple g1 andalso dimension g2 = 0)
        orelse (isSimple g2 andalso dimension g1 = 0)

  fun isSplit (g : 'k t) : bool =
    case #kind g of
      KGeneralLinear _ => true
    | KSpecialLinear _ => true
    | KSymplectic _ => true
    | KOrthogonal {ps, anisoDim, ...} =>
        let val n = PS.dimension ps in
          if n mod 2 = 0 then anisoDim = 0 else anisoDim <= 1
        end
    | KUnitary {ps, special, wittIdx, ...} =>
        let val n = PS.dimension ps in
          if n = 1 then special
          else if n = 2 andalso special then wittIdx = 1
          else false
        end
    | KQuaternionSL {isSplitQuat, ...} => isSplitQuat
    | KTorus _ => true
    | KRootDatum {rd, ...} => RootDatum.isSplit rd
    | KProduct (g1, g2) => isSplit g1 andalso isSplit g2

  fun isQuasiSplit (g : 'k t) : bool =
    case #kind g of
      KGeneralLinear _ => true
    | KSpecialLinear _ => true
    | KSymplectic _ => true
    | KOrthogonal {ps, anisoDim, discIsSquare, ...} =>
        let val n = PS.dimension ps in
          if n <= 2 then true
          else if n mod 2 = 1 then anisoDim <= 1
          else if anisoDim = 0 then true
          else (not discIsSquare) andalso anisoDim = 2
        end
    | KUnitary {ps, wittIdx, ...} =>
        wittIdx = PS.dimension ps div 2
    | KQuaternionSL {isSplitQuat, ...} => isSplitQuat
    | KTorus _ => true
    | KRootDatum _ => true
    | KProduct (g1, g2) => isQuasiSplit g1 andalso isQuasiSplit g2

  fun formTwist (g : 'k t) : form_twist =
    case #kind g of
      KGeneralLinear _ => SplitForm
    | KSpecialLinear _ => SplitForm
    | KSymplectic _ => SplitForm
    | KOrthogonal {ps, anisoDim, discIsSquare, ...} =>
        let val n = PS.dimension ps in
          if n mod 2 = 1 then
            if anisoDim <= 1 then SplitForm else InnerForm
          else if anisoDim = 0 then SplitForm
          else if not discIsSquare then OuterForm
          else InnerForm
        end
    | KUnitary {ps, special, wittIdx, ...} =>
        let val n = PS.dimension ps in
          if n = 1 then (if special then SplitForm else OuterForm)
          else if n = 2 andalso special then (if wittIdx = 1 then SplitForm else InnerForm)
          else OuterForm
        end
    | KQuaternionSL {isSplitQuat, ...} =>
        if isSplitQuat then SplitForm else InnerForm
    | KTorus _ => SplitForm
    | KRootDatum {rd, ...} =>
        if RootDatum.isSplit rd then SplitForm else OuterForm
    | KProduct (g1, g2) =>
        (case (formTwist g1, formTwist g2) of
           (SplitForm, SplitForm) => SplitForm
         | (OuterForm, _) => OuterForm
         | (_, OuterForm) => OuterForm
         | _ => InnerForm)

  (* ---- Root datum and Cartan name ---- *)

  fun rootDatum (bdg : budget) (g : 'k t) : root_datum =
    case #kind g of
      KGeneralLinear n => glRootDatum (bdg, n)
    | KSpecialLinear n => RootDatum.fromName bdg ("A" ^ Int.toString (n - 1), RootDatum.SC)
    | KSymplectic {dim, ...} =>
        let val n = dim div 2 in
          if n = 1 then RootDatum.fromName bdg ("A1", RootDatum.SC)
          else RootDatum.fromName bdg ("C" ^ Int.toString n, RootDatum.SC)
        end
    | KOrthogonal {ps, discIsSquare, ...} =>
        let val n = PS.dimension ps in
          if n = 1 then RootDatum.toral 0
          else if n = 2 then RootDatum.toral 1
          else if n mod 2 = 1 then
            RootDatum.fromName bdg ("B" ^ Int.toString (n div 2), RootDatum.Adjoint)
          else
            let
              val m = n div 2
              val isoMat = soEvenIsogenyMat m
            in
              if m = 2 then
                if discIsSquare then
                  RootDatum.fromName bdg ("A1 A1", RootDatum.CustomIsogeny isoMat)
                else
                  let val swap = Perm.fromImages (Vector.fromList [2, 1]) in
                    RootDatum.twisted bdg ("A1 A1", RootDatum.CustomIsogeny isoMat,
                                           RootDatum.Twisted {order = 2, perm = swap})
                  end
              else
                let val prefix = if discIsSquare then "D" else "2D" in
                  RootDatum.fromName bdg (prefix ^ Int.toString m, RootDatum.CustomIsogeny isoMat)
                end
            end
        end
    | KUnitary {ps, special, ...} =>
        let val n = PS.dimension ps in
          if n = 1 then
            if special then RootDatum.toral 0 else RootDatum.toral 1
          else if n = 2 then
            let val base = RootDatum.fromName bdg ("A1", RootDatum.SC) in
              if special then base else RootDatum.extended bdg (base, 1)
            end
          else
            let val base = RootDatum.fromName bdg ("2A" ^ Int.toString (n - 1), RootDatum.SC) in
              if special then base else RootDatum.extended bdg (base, 1)
            end
        end
    | KQuaternionSL {n, ...} =>
        RootDatum.fromName bdg ("A" ^ Int.toString (2 * n - 1), RootDatum.SC)
    | KTorus {rank = r} => RootDatum.toral r
    | KRootDatum {rd, ...} => rd
    | KProduct (g1, g2) => RootDatum.directSum (rootDatum bdg g1, rootDatum bdg g2)

  fun cartanName (bdg : budget) (g : 'k t) : cartan_name =
    RootDatum.cartanName (rootDatum bdg g)

  (* ---- Splitting field, tori, and Tits / inner-form classification ---- *)

  fun splittingField (bdg : budget) (g : 'k t) : 'k splitting_field_info =
    let val ctx = #field g in
      case #kind g of
        KGeneralLinear _ =>
          {degree = 1, definingPoly = polyX ctx, isAlreadySplit = true, galoisOrder = 1}
      | KSpecialLinear _ =>
          {degree = 1, definingPoly = polyX ctx, isAlreadySplit = true, galoisOrder = 1}
      | KSymplectic _ =>
          {degree = 1, definingPoly = polyX ctx, isAlreadySplit = true, galoisOrder = 1}
      | KOrthogonal {splitDeg, splitPoly, ...} =>
          let val sp = isSplit g in
            {
              degree = if sp then 1 else splitDeg,
              definingPoly = if sp then polyX ctx else splitPoly,
              isAlreadySplit = sp,
              galoisOrder = if sp then 1 else splitDeg
            }
          end
      | KUnitary {splitPoly, ...} =>
          if isSplit g then
            {degree = 1, definingPoly = polyX ctx, isAlreadySplit = true, galoisOrder = 1}
          else
            {degree = 2, definingPoly = splitPoly, isAlreadySplit = false, galoisOrder = 2}
      | KQuaternionSL {isSplitQuat, splitPoly, ...} =>
          if isSplitQuat then
            {degree = 1, definingPoly = polyX ctx, isAlreadySplit = true, galoisOrder = 1}
          else
            {degree = 2, definingPoly = splitPoly, isAlreadySplit = false, galoisOrder = 2}
      | KTorus _ =>
          {degree = 1, definingPoly = polyX ctx, isAlreadySplit = true, galoisOrder = 1}
      | KRootDatum {rd, ...} =>
          if RootDatum.isSplit rd then
            {degree = 1, definingPoly = polyX ctx, isAlreadySplit = true, galoisOrder = 1}
          else
            let
              val ord = RootDatum.twistOrder rd
              val r = #ring ctx
              val poly =
                if ord = 2 then buildQuadraticPolyFallback ctx
                else
                  (* Degree-3 polynomial x^3 - 2 (or x^3 + x + 1 in char 2) *)
                  if #characteristic r = z2 then Vector.fromList [#one r, #one r, #zero r, #one r]
                  else Vector.fromList [#neg r (#fromInt r z2), #zero r, #zero r, #one r]
            in
              {degree = ord, definingPoly = poly, isAlreadySplit = false, galoisOrder = ord}
            end
      | KProduct (g1, g2) =>
          let
            val s1 = splittingField bdg g1
            val s2 = splittingField bdg g2
          in
            if #isAlreadySplit s1 then s2
            else if #isAlreadySplit s2 then s1
            else if polyEqual (ctx, #definingPoly s1, #definingPoly s2) then s1
            else
              (* Biquadratic composite if both are x^2 - r1 and x^2 - r2 *)
              let
                val r = #ring ctx
                val p1 = #definingPoly s1
                val p2 = #definingPoly s2
              in
                if #degree s1 = 2 andalso #degree s2 = 2
                   andalso #isZero r (Vector.sub (p1, 1)) andalso #isZero r (Vector.sub (p2, 1))
                then
                  let
                    val r1 = #neg r (Vector.sub (p1, 0))
                    val r2 = #neg r (Vector.sub (p2, 0))
                  in
                    case isSquareInField (ctx, #mul r (r1, r2)) of
                      SOME true => s1
                    | _ =>
                        (* Minimal poly of sqrt(r1) + sqrt(r2): x^4 - 2*(r1+r2)*x^2 + (r1-r2)^2 *)
                        let
                          val sum12 = #add r (r1, r2)
                          val diff12 = #sub r (r1, r2)
                          val c2 = #neg r (#mul r (#fromInt r z2, sum12))
                          val c0 = #mul r (diff12, diff12)
                        in
                          {
                            degree = 4,
                            definingPoly = Vector.fromList [c0, #zero r, c2, #zero r, #one r],
                            isAlreadySplit = false,
                            galoisOrder = 4
                          }
                        end
                  end
                else
                  let val d = #degree s1 * #degree s2 in
                    {
                      degree = d,
                      definingPoly = PolyCtx.mul r (p1, p2),
                      isAlreadySplit = false,
                      galoisOrder = #galoisOrder s1 * #galoisOrder s2
                    }
                  end
              end
          end
    end

  fun padBlockDiag (ctx : 'k RC.field_ctx, m1 : 'k MatCtx.mat, d2 : int) : 'k MatCtx.mat =
    MatCtx.directSum (#ring ctx) [m1, zeroMat (ctx, d2, d2)]

  fun padBlockDiagRight (ctx : 'k RC.field_ctx, d1 : int, m2 : 'k MatCtx.mat) : 'k MatCtx.mat =
    MatCtx.directSum (#ring ctx) [zeroMat (ctx, d1, d1), m2]

  fun conjugateMat (ctx : 'k RC.field_ctx, pInv : 'k MatCtx.mat, a : 'k MatCtx.mat, p : 'k MatCtx.mat) : 'k MatCtx.mat =
    let val r = #ring ctx in
      MatCtx.mul r (MatCtx.mul r (pInv, a), p)
    end

  fun buildOrthogonalTori (ctx : 'k RC.field_ctx, ps : 'k PS.t, witt : 'k PS.witt_decomp, splitPoly : 'k PolyCtx.poly)
      : 'k torus * 'k torus =
    let
      val r = #ring ctx
      val z = #zero r
      val o1 = #one r
      val m1 = #neg r o1
      val n = PS.dimension ps
      val hyps = #hyperbolicPairs witt
      val nu = List.length hyps
      val anisoRaw = List.tabulate (Vector.length (#anisotropic witt), fn i => Vector.sub (#anisotropic witt, i))
      val isChar2 = (#characteristic r = z2)
      val anisoPairs =
        if isChar2 then List.map (fn v => (v, o1)) anisoRaw
        else orthogonalizeVecs (ctx, ps, anisoRaw)
      val hypRows = List.concat (List.map (fn (e, f) => [e, f]) hyps)
      val anisoRows = List.map #1 anisoPairs
      val pMat = Vector.fromList (hypRows @ anisoRows)
      val pInv =
        case MatCtx.invOpt ctx pMat of
          SOME inv => inv
        | NONE => idMat (ctx, n)
      val pUse = if Option.isSome (MatCtx.invOpt ctx pMat) then pMat else idMat (ctx, n)
      (* Split generators on hyperbolic pairs: E_{2k,2k} - E_{2k+1,2k+1} *)
      val splitMats =
        List.tabulate (nu, fn k =>
          let
            val mWitt =
              MatCtx.subMat r (elemMat (ctx, n, 2 * k, 2 * k, o1),
                               elemMat (ctx, n, 2 * k + 1, 2 * k + 1, o1))
          in
            conjugateMat (ctx, pInv, mWitt, pUse)
          end)
      (* Anisotropic rotation generators on orthogonal pairs (a_{2j}, a_{2j+1}) *)
      val anisoVec = Vector.fromList anisoPairs
      val numRot = Vector.length anisoVec div 2
      val anisoMats =
        List.tabulate (numRot, fn j =>
          let
            val idx = 2 * nu + 2 * j
            val (_, d0) = Vector.sub (anisoVec, 2 * j)
            val (_, d1) = Vector.sub (anisoVec, 2 * j + 1)
            val mWitt =
              if isChar2 then
                MatCtx.add r (elemMat (ctx, n, idx, idx, o1),
                              elemMat (ctx, n, idx + 1, idx + 1, o1))
              else
                MatCtx.add r (elemMat (ctx, n, idx, idx + 1, d0),
                              elemMat (ctx, n, idx + 1, idx, #neg r d1))
          in
            conjugateMat (ctx, pInv, mWitt, pUse)
          end)
      val allMats = splitMats @ anisoMats
      val isSp = (numRot = 0)
      val maxT = {
        rank = n div 2,
        isSplit = isSp,
        basisMatrices = allMats,
        splittingPolyOpt = if isSp then NONE else SOME splitPoly
      }
      val maxSplitT = {
        rank = nu,
        isSplit = true,
        basisMatrices = splitMats,
        splittingPolyOpt = NONE
      }
      val _ = (z, m1)
    in
      (maxT, maxSplitT)
    end

  fun buildUnitaryTori
        (ctx : 'k RC.field_ctx,
         ps : 'k PS.t,
         special : bool,
         sigma : 'k -> 'k,
         witt : 'k PS.witt_decomp,
         nonFixedOpt : 'k option,
         splitPoly : 'k PolyCtx.poly) : 'k torus * 'k torus =
    let
      val r = #ring ctx
      val o1 = #one r
      val n = PS.dimension ps
      val hyps = #hyperbolicPairs witt
      val nu = List.length hyps
      val anisoList = List.tabulate (Vector.length (#anisotropic witt), fn i => Vector.sub (#anisotropic witt, i))
      val aDim = List.length anisoList
      val hypRows = List.concat (List.map (fn (e, f) => [e, f]) hyps)
      val pMat = Vector.fromList (hypRows @ anisoList)
      val (pUse, pInv) =
        case MatCtx.invOpt ctx pMat of
          SOME inv => (pMat, inv)
        | NONE => (idMat (ctx, n), idMat (ctx, n))
      val delta =
        if #characteristic r = z2 then o1
        else
          case nonFixedOpt of
            SOME alpha =>
              let val d = #sub r (alpha, sigma alpha) in
                if #isZero r d then o1 else d
              end
          | NONE => o1
      (* Split generators S_k = E_{2k,2k} - E_{2k+1,2k+1} (traceless) *)
      val splitWitt =
        List.tabulate (nu, fn k =>
          MatCtx.subMat r (elemMat (ctx, n, 2 * k, 2 * k, o1),
                           elemMat (ctx, n, 2 * k + 1, 2 * k + 1, o1)))
      val splitMats = List.map (fn m => conjugateMat (ctx, pInv, m, pUse)) splitWitt
      (* Anisotropic generators A_k = delta*(E_{2k,2k} + E_{2k+1,2k+1}), B_j = delta*E_{2*nu+j, 2*nu+j} *)
      val aWitt =
        List.tabulate (nu, fn k =>
          MatCtx.add r (elemMat (ctx, n, 2 * k, 2 * k, delta),
                        elemMat (ctx, n, 2 * k + 1, 2 * k + 1, delta)))
      val bWitt =
        List.tabulate (aDim, fn j =>
          elemMat (ctx, n, 2 * nu + j, 2 * nu + j, delta))
      val anisoMats =
        if not special then
          List.map (fn m => conjugateMat (ctx, pInv, m, pUse)) (aWitt @ bWitt)
        else
          let
            val twoF = #fromInt r z2
            val tracelessWitt =
              case bWitt of
                b0 :: bRest =>
                  let
                    val aAdj = List.map (fn ak => MatCtx.subMat r (ak, matScale (ctx, twoF, b0))) aWitt
                    val bAdj = List.map (fn bj => MatCtx.subMat r (bj, b0)) bRest
                  in
                    aAdj @ bAdj
                  end
              | [] =>
                  (case aWitt of
                     [] => []
                   | a0 :: aRest => List.map (fn ak => MatCtx.subMat r (ak, a0)) aRest)
          in
            List.map (fn m => conjugateMat (ctx, pInv, m, pUse)) tracelessWitt
          end
      val rk = if special then n - 1 else n
      val isSp = (rk = nu)
      val maxT = {
        rank = rk,
        isSplit = isSp,
        basisMatrices = splitMats @ anisoMats,
        splittingPolyOpt = if isSp then NONE else SOME splitPoly
      }
      val maxSplitT = {
        rank = nu,
        isSplit = true,
        basisMatrices = splitMats,
        splittingPolyOpt = NONE
      }
    in
      (maxT, maxSplitT)
    end

  fun buildRootDatumTori (ctx : 'k RC.field_ctx, rd : RootDatum.t, splitPoly : 'k PolyCtx.poly)
      : 'k torus * 'k torus =
    let
      val r = #ring ctx
      val rk = RootDatum.rank rd
      val d = RootDatum.dimension rd
      val nPos = RootDatum.numPosRoots rd
      val z = #zero r
      val o1 = #one r
    in
      if rk = 0 then
        let
          val mats = List.tabulate (d, fn i => elemMat (ctx, d, i, i, o1))
          val t = {rank = d, isSplit = true, basisMatrices = mats, splittingPolyOpt = NONE}
        in
          (t, t)
        end
      else
        let
          val dimG = 2 * nPos + d
          val roots = RootDatum.roots rd
          (* Adjoint action of h_k (k = 0..d-1) on Lie(G) basis [f_0..f_{N-1}, h_0..h_{d-1}, e_0..e_{N-1}] *)
          fun adH k =
            Vector.tabulate (dimG, fn i =>
              Vector.tabulate (dimG, fn j =>
                if i <> j then z
                else if i < nPos then
                  #fromInt r (IntInf.~ (Vector.sub (Vector.sub (roots, i), k)))
                else if i < nPos + d then z
                else
                  #fromInt r (Vector.sub (Vector.sub (roots, i - nPos - d), k))))
          val fullMats = List.tabulate (d, adH)
        in
          if RootDatum.isSplit rd then
            let val t = {rank = d, isSplit = true, basisMatrices = fullMats, splittingPolyOpt = NONE} in
              (t, t)
            end
          else
            let
              val orbs = RootDatum.twistedOrbits rd
              val tRank = RootDatum.toralRank rd
              val orbMats =
                List.map (fn orb =>
                  List.foldl (fn (idx1, acc) => MatCtx.add r (acc, adH (idx1 - 1)))
                             (zeroMat (ctx, dimG, dimG)) orb) orbs
              val torMats = List.tabulate (tRank, fn j => adH (rk + j))
              val spMats = orbMats @ torMats
              val maxT = {
                rank = d,
                isSplit = false,
                basisMatrices = fullMats,
                splittingPolyOpt = SOME splitPoly
              }
              val maxSplitT = {
                rank = List.length spMats,
                isSplit = true,
                basisMatrices = spMats,
                splittingPolyOpt = NONE
              }
            in
              (maxT, maxSplitT)
            end
        end
    end

  fun blockUnit (ctx : 'k RC.field_ctx, n : int, blkIdx : int, blk : 'k MatCtx.mat) : 'k MatCtx.mat =
    let
      val z4 = zeroMat (ctx, 4, 4)
      val blks = List.tabulate (n, fn i => if i = blkIdx then blk else z4)
    in
      MatCtx.directSum (#ring ctx) blks
    end

  fun buildQuatTori (ctx : 'k RC.field_ctx, a : 'k, b : 'k, n : int, isSplitQuat : bool, splitPoly : 'k PolyCtx.poly)
      : 'k torus * 'k torus =
    let
      val r = #ring ctx
      val z = #zero r
      val o1 = #one r
      val i4 = idMat (ctx, 4)
      val interMats =
        List.tabulate (n - 1, fn k =>
          MatCtx.subMat r (blockUnit (ctx, n, k, i4), blockUnit (ctx, n, k + 1, i4)))
      val li = quatLeftRegMat (ctx, a, b) (z, o1, z, z)
    in
      if isSplitQuat then
        let
          val h0Mat =
            case findSplitQuatCartan (ctx, a, b) of
              SOME q => quatLeftRegMat (ctx, a, b) q
            | NONE => li
          val intraMats = List.tabulate (n, fn k => blockUnit (ctx, n, k, h0Mat))
          val t = {
            rank = 2 * n - 1,
            isSplit = true,
            basisMatrices = interMats @ intraMats,
            splittingPolyOpt = NONE
          }
        in
          (t, t)
        end
      else
        let
          val intraMats = List.tabulate (n, fn k => blockUnit (ctx, n, k, li))
          val maxT = {
            rank = 2 * n - 1,
            isSplit = false,
            basisMatrices = interMats @ intraMats,
            splittingPolyOpt = SOME splitPoly
          }
          val maxSplitT = {
            rank = n - 1,
            isSplit = true,
            basisMatrices = interMats,
            splittingPolyOpt = NONE
          }
        in
          (maxT, maxSplitT)
        end
    end

  fun maximalTorus (bdg : budget) (g : 'k t) : 'k torus =
    let
      val ctx = #field g
      val r = #ring ctx
      val o1 = #one r
    in
      case #kind g of
        KGeneralLinear n =>
          {
            rank = n,
            isSplit = true,
            basisMatrices = List.tabulate (n, fn i => elemMat (ctx, n, i, i, o1)),
            splittingPolyOpt = NONE
          }
      | KSpecialLinear n =>
          {
            rank = n - 1,
            isSplit = true,
            basisMatrices =
              List.tabulate (n - 1, fn i =>
                MatCtx.subMat r (elemMat (ctx, n, i, i, o1), elemMat (ctx, n, i + 1, i + 1, o1))),
            splittingPolyOpt = NONE
          }
      | KSymplectic {dim, psOpt, ...} =>
          let
            val n = dim div 2
            val stdMats =
              List.tabulate (n, fn i =>
                MatCtx.subMat r (elemMat (ctx, dim, i, i, o1), elemMat (ctx, dim, n + i, n + i, o1)))
            val mats =
              case psOpt of
                NONE => stdMats
              | SOME ps =>
                  let
                    val hyps = PS.hyperbolicBasis ps
                    val pMat = Vector.fromList (List.map #1 hyps @ List.map #2 hyps)
                  in
                    case MatCtx.invOpt ctx pMat of
                      SOME pInv => List.map (fn m => conjugateMat (ctx, pInv, m, pMat)) stdMats
                    | NONE => stdMats
                  end
          in
            {rank = n, isSplit = true, basisMatrices = mats, splittingPolyOpt = NONE}
          end
      | KOrthogonal {ps, witt, splitPoly, ...} =>
          #1 (buildOrthogonalTori (ctx, ps, witt, splitPoly))
      | KUnitary {ps, special, sigma, witt, nonFixedOpt, splitPoly, ...} =>
          #1 (buildUnitaryTori (ctx, ps, special, sigma, witt, nonFixedOpt, splitPoly))
      | KQuaternionSL {a, b, n, isSplitQuat, splitPoly} =>
          #1 (buildQuatTori (ctx, a, b, n, isSplitQuat, splitPoly))
      | KTorus {rank = rk} =>
          {
            rank = rk,
            isSplit = true,
            basisMatrices = List.tabulate (rk, fn i => elemMat (ctx, rk, i, i, o1)),
            splittingPolyOpt = NONE
          }
      | KRootDatum {rd, ...} =>
          #1 (buildRootDatumTori (ctx, rd, #definingPoly (splittingField bdg g)))
      | KProduct (g1, g2) =>
          let
            val t1 = maximalTorus bdg g1
            val t2 = maximalTorus bdg g2
            val d1 = degree g1
            val d2 = degree g2
            val mats1 = List.map (fn m => padBlockDiag (ctx, m, d2)) (#basisMatrices t1)
            val mats2 = List.map (fn m => padBlockDiagRight (ctx, d1, m)) (#basisMatrices t2)
            val isSp = #isSplit t1 andalso #isSplit t2
            val sf = splittingField bdg g
          in
            {
              rank = #rank t1 + #rank t2,
              isSplit = isSp,
              basisMatrices = mats1 @ mats2,
              splittingPolyOpt = if isSp then NONE else SOME (#definingPoly sf)
            }
          end
    end

  fun maximalSplitTorus (bdg : budget) (g : 'k t) : 'k torus =
    let val ctx = #field g in
      case #kind g of
        KGeneralLinear _ => maximalTorus bdg g
      | KSpecialLinear _ => maximalTorus bdg g
      | KSymplectic _ => maximalTorus bdg g
      | KOrthogonal {ps, witt, splitPoly, ...} =>
          #2 (buildOrthogonalTori (ctx, ps, witt, splitPoly))
      | KUnitary {ps, special, sigma, witt, nonFixedOpt, splitPoly, ...} =>
          #2 (buildUnitaryTori (ctx, ps, special, sigma, witt, nonFixedOpt, splitPoly))
      | KQuaternionSL {a, b, n, isSplitQuat, splitPoly} =>
          #2 (buildQuatTori (ctx, a, b, n, isSplitQuat, splitPoly))
      | KTorus _ => maximalTorus bdg g
      | KRootDatum {rd, ...} =>
          #2 (buildRootDatumTori (ctx, rd, #definingPoly (splittingField bdg g)))
      | KProduct (g1, g2) =>
          let
            val t1 = maximalSplitTorus bdg g1
            val t2 = maximalSplitTorus bdg g2
            val d1 = degree g1
            val d2 = degree g2
            val mats1 = List.map (fn m => padBlockDiag (ctx, m, d2)) (#basisMatrices t1)
            val mats2 = List.map (fn m => padBlockDiagRight (ctx, d1, m)) (#basisMatrices t2)
          in
            {
              rank = #rank t1 + #rank t2,
              isSplit = true,
              basisMatrices = mats1 @ mats2,
              splittingPolyOpt = NONE
            }
          end
    end

  fun innerFormClass (bdg : budget) (g : 'k t) : 'k inner_form_class =
    case #kind g of
      KGeneralLinear n =>
        {
          twist = SplitForm,
          quaternionInvariants = [],
          titsIndex = {
            anisotropicRank = 0,
            relativeRank = n,
            distinguishedOrbits = List.tabulate (n - 1, fn i => [i + 1])
          },
          brauerOrder = 1
        }
    | KSpecialLinear n =>
        {
          twist = SplitForm,
          quaternionInvariants = [],
          titsIndex = {
            anisotropicRank = 0,
            relativeRank = n - 1,
            distinguishedOrbits = List.tabulate (n - 1, fn i => [i + 1])
          },
          brauerOrder = 1
        }
    | KSymplectic {dim, ...} =>
        let val n = dim div 2 in
          {
            twist = SplitForm,
            quaternionInvariants = [],
            titsIndex = {
              anisotropicRank = 0,
              relativeRank = n,
              distinguishedOrbits = List.tabulate (n, fn i => [i + 1])
            },
            brauerOrder = 1
          }
        end
    | KOrthogonal {ps, wittIdx, anisoDim, discIsSquare, quatInvs, brauerOrder, ...} =>
        let
          val n = PS.dimension ps
          val m = n div 2
          val ssRk = if n <= 2 then 0 else m
          val orbits =
            if n <= 2 then []
            else if n mod 2 = 1 then
              List.tabulate (wittIdx, fn i => [i + 1])
            else if discIsSquare then
              List.tabulate (wittIdx, fn i => [i + 1])
            else if anisoDim = 2 then
              (* Quasi-split outer form 2D_m: first m-2 nodes singletons, last pair {m-1, m} *)
              List.tabulate (m - 2, fn i => [i + 1]) @ [[m - 1, m]]
            else
              List.tabulate (wittIdx, fn i => [i + 1])
          val circledCount = List.foldl (fn (orb, acc) => acc + List.length orb) 0 orbits
          val anisoRk =
            if n = 2 then (if wittIdx = 1 then 0 else 1)
            else ssRk - circledCount
        in
          {
            twist = formTwist g,
            quaternionInvariants = quatInvs,
            titsIndex = {
              anisotropicRank = anisoRk,
              relativeRank = wittIdx,
              distinguishedOrbits = orbits
            },
            brauerOrder = brauerOrder
          }
        end
    | KUnitary {ps, wittIdx, ...} =>
        let
          val n = PS.dimension ps
          val ssRk = n - 1
          val orbits =
            if n <= 1 then []
            else if n = 2 then
              (if wittIdx = 1 then [[1]] else [])
            else
              (* Type 2A_{n-1}: simple roots 1..n-1 paired as {i, n-i} for i = 1..wittIdx *)
              List.tabulate (wittIdx, fn k =>
                let val i = k + 1 val j = n - i in
                  if i = j then [i] else [i, j]
                end)
          val circledCount = List.foldl (fn (orb, acc) => acc + List.length orb) 0 orbits
          val anisoRk = ssRk - circledCount
        in
          {
            twist = formTwist g,
            quaternionInvariants = [],
            titsIndex = {
              anisotropicRank = anisoRk,
              relativeRank = wittIdx,
              distinguishedOrbits = orbits
            },
            brauerOrder = 1
          }
        end
    | KQuaternionSL {a, b, n, isSplitQuat, ...} =>
        if isSplitQuat then
          {
            twist = SplitForm,
            quaternionInvariants = [],
            titsIndex = {
              anisotropicRank = 0,
              relativeRank = 2 * n - 1,
              distinguishedOrbits = List.tabulate (2 * n - 1, fn i => [i + 1])
            },
            brauerOrder = 1
          }
        else
          {
            twist = InnerForm,
            quaternionInvariants = [(a, b)],
            titsIndex = {
              anisotropicRank = n,
              relativeRank = n - 1,
              distinguishedOrbits = List.tabulate (n - 1, fn k => [2 * (k + 1)])
            },
            brauerOrder = 2
          }
    | KTorus {rank = rk} =>
        {
          twist = SplitForm,
          quaternionInvariants = [],
          titsIndex = {anisotropicRank = 0, relativeRank = rk, distinguishedOrbits = []},
          brauerOrder = 1
        }
    | KRootDatum {rd, ...} =>
        let
          val r = RootDatum.rank rd
        in
          if RootDatum.isSplit rd then
            {
              twist = SplitForm,
              quaternionInvariants = [],
              titsIndex = {
                anisotropicRank = 0,
                relativeRank = RootDatum.dimension rd,
                distinguishedOrbits = List.tabulate (r, fn i => [i + 1])
              },
              brauerOrder = 1
            }
          else
            {
              twist = OuterForm,
              quaternionInvariants = [],
              titsIndex = {
                anisotropicRank = 0,
                relativeRank = RootDatum.twistedRank rd + RootDatum.toralRank rd,
                distinguishedOrbits = RootDatum.twistedOrbits rd
              },
              brauerOrder = 1
            }
        end
    | KProduct (g1, g2) =>
        let
          val c1 = innerFormClass bdg g1
          val c2 = innerFormClass bdg g2
          val shift = semisimpleRank g1
          val ti1 = #titsIndex c1
          val ti2 = #titsIndex c2
          val shifted2 = List.map (List.map (fn v => v + shift)) (#distinguishedOrbits ti2)
          val bOrd = IntInf.toInt (FactorInt.lcm (zi (#brauerOrder c1), zi (#brauerOrder c2)))
        in
          {
            twist = formTwist g,
            quaternionInvariants = #quaternionInvariants c1 @ #quaternionInvariants c2,
            titsIndex = {
              anisotropicRank = #anisotropicRank ti1 + #anisotropicRank ti2,
              relativeRank = #relativeRank ti1 + #relativeRank ti2,
              distinguishedOrbits = #distinguishedOrbits ti1 @ shifted2
            },
            brauerOrder = bOrd
          }
        end

  (* ---- Radical torus and derived subgroup ---- *)

  fun radicalTorus (g : 'k t) : 'k t =
    let val ctx = #field g in
      case #kind g of
        KGeneralLinear _ => torus (ctx, 1)
      | KSpecialLinear _ => torus (ctx, 0)
      | KSymplectic _ => torus (ctx, 0)
      | KOrthogonal {ps, ...} =>
          if PS.dimension ps = 2 then connectedComponent g
          else torus (ctx, 0)
      | KUnitary {ps, special, sigma, ...} =>
          if special then torus (ctx, 0)
          else if PS.dimension ps = 1 then g
          else
            (* 1D non-split central norm-1 torus U_1(H = [1]) with the same involution sigma *)
            let
              val h1 = Vector.fromList [Vector.fromList [#one (#ring ctx)]]
              val ps1 = PS.unitary (ctx, sigma, h1)
            in
              unitary (ctx, ps1)
            end
      | KQuaternionSL _ => torus (ctx, 0)
      | KTorus _ => g
      | KRootDatum {rd, ...} => torus (ctx, RootDatum.toralRank rd)
      | KProduct (g1, g2) =>
          let
            val r1 = radicalTorus g1
            val r2 = radicalTorus g2
          in
            if rank r1 = 0 then r2
            else if rank r2 = 0 then r1
            else directProduct (r1, r2)
          end
    end

  fun derivedSubgroup (bdg : budget) (g : 'k t) : 'k t =
    let val ctx = #field g in
      case #kind g of
        KGeneralLinear n =>
          if n = 1 then torus (ctx, 0) else specialLinear (ctx, n)
      | KSpecialLinear _ => g
      | KSymplectic _ => g
      | KOrthogonal {ps, ...} =>
          if PS.dimension ps <= 2 then torus (ctx, 0)
          else connectedComponent g
      | KUnitary {ps, special, ...} =>
          if PS.dimension ps <= 1 then torus (ctx, 0)
          else if special then g
          else specialUnitary (ctx, ps)
      | KQuaternionSL _ => g
      | KTorus _ => torus (ctx, 0)
      | KRootDatum {rd, ...} =>
          if RootDatum.rank rd = 0 then torus (ctx, 0)
          else if RootDatum.isSemisimple rd then g
          else fromRootDatum bdg (ctx, stripToralFromDatum (bdg, rd))
      | KProduct (g1, g2) =>
          let
            val d1 = derivedSubgroup bdg g1
            val d2 = derivedSubgroup bdg g2
          in
            if dimension d1 = 0 then d2
            else if dimension d2 = 0 then d1
            else directProduct (d1, d2)
          end
    end

  (* ---- Tangent Lie algebra Lie(G) ---- *)

  fun buildUnitaryLie
        (bdg : budget,
         ctx : 'k RC.field_ctx,
         ps : 'k PS.t,
         special : bool,
         sigma : 'k -> 'k,
         nonFixedOpt : 'k option) : 'k lie_alg =
    let
      val n = PS.dimension ps
      val d = if special then n * n - 1 else n * n
      val () = LieBudget.checkLieDim (bdg, "ReductiveGroup.lieAlgebra", d)
    in
      if d = 0 then LieAlg.abelian (ctx, 0)
      else if d = 1 then LieAlg.abelian (ctx, 1)
      else
        case nonFixedOpt of
          NONE =>
            (* Base-changed tangent Lie algebra over L = field g *)
            if special then LieAlg.sl bdg (ctx, n) else LieAlg.gl bdg (ctx, n)
        | SOME alpha =>
            let
              val r = #ring ctx
              val z = #zero r
              val o1 = #one r
              val hMat = PS.gramMatrix ps
              val hInv =
                case MatCtx.invOpt ctx hMat of
                  SOME inv => inv
                | NONE => E.raiseError (E.Singular, "ReductiveGroup.lieAlgebra", "Hermitian Gram matrix is singular")
              val isChar2 = (#characteristic r = z2)
            in
              if not isChar2 then
                let
                  (* Skew-invariant delta = alpha - sigma(alpha) <> 0 with sigma(delta) = -delta *)
                  val delta = #sub r (alpha, sigma alpha)
                  val twoF = #fromInt r z2
                  val twoDelta = #mul r (twoF, delta)
                  (* Basis of skew-Hermitian matrices S (dim n^2 over K = L^sigma):
                     0 .. m-1        : E_{i,j} - E_{j,i} (i < j)
                     m .. 2m-1       : delta * (E_{i,j} + E_{j,i}) (i < j)
                     2m .. 2m + n - 1: delta * E_{i,i} *)
                  val m = (n * (n - 1)) div 2
                  fun collectPairs (i, j, acc) =
                    if i >= n then Vector.fromList (List.rev acc)
                    else if j >= n then collectPairs (i + 1, i + 2, acc)
                    else collectPairs (i, j + 1, (i, j) :: acc)
                  val pairs = collectPairs (0, 1, [])
                  val uBasisMats =
                    Vector.tabulate (n * n, fn idx =>
                      if idx < m then
                        let val (p, q) = Vector.sub (pairs, idx) in
                          Vector.tabulate (n, fn row =>
                            if row = p then Vector.sub (hInv, q)
                            else if row = q then Vector.map (#neg r) (Vector.sub (hInv, p))
                            else Vector.tabulate (n, fn _ => z))
                        end
                      else if idx < 2 * m then
                        let val (p, q) = Vector.sub (pairs, idx - m) in
                          Vector.tabulate (n, fn row =>
                            if row = p then Vector.map (fn x => #mul r (delta, x)) (Vector.sub (hInv, q))
                            else if row = q then Vector.map (fn x => #mul r (delta, x)) (Vector.sub (hInv, p))
                            else Vector.tabulate (n, fn _ => z))
                        end
                      else
                        let val p = idx - 2 * m in
                          Vector.tabulate (n, fn row =>
                            if row = p then Vector.map (fn x => #mul r (delta, x)) (Vector.sub (hInv, p))
                            else Vector.tabulate (n, fn _ => z))
                        end)
                  fun coordsOfSkewHerm (sMat : 'k MatCtx.mat) : 'k vector =
                    Vector.tabulate (n * n, fn k =>
                      if k < m then
                        let
                          val (p, q) = Vector.sub (pairs, k)
                          val entry = Vector.sub (Vector.sub (sMat, p), q)
                        in
                          #divF ctx (#add r (entry, sigma entry), twoF)
                        end
                      else if k < 2 * m then
                        let
                          val (p, q) = Vector.sub (pairs, k - m)
                          val entry = Vector.sub (Vector.sub (sMat, p), q)
                        in
                          #divF ctx (#sub r (entry, sigma entry), twoDelta)
                        end
                      else
                        let
                          val p = k - 2 * m
                          val entry = Vector.sub (Vector.sub (sMat, p), p)
                        in
                          #divF ctx (entry, delta)
                        end)
                  fun uBracket (a, b) =
                    if a = b then Vector.tabulate (n * n, fn _ => z)
                    else
                      let
                        val xa = Vector.sub (uBasisMats, a)
                        val xb = Vector.sub (uBasisMats, b)
                        val comm = MatCtx.subMat r (MatCtx.mul r (xa, xb), MatCtx.mul r (xb, xa))
                      in
                        coordsOfSkewHerm (MatCtx.mul r (comm, hMat))
                      end
                in
                  if not special then
                    LieAlg.fromBasisBracket bdg (ctx, n * n, uBracket)
                  else
                    (* Special unitary su(V, H) = ker(trace) inside u(V, H):
                       trace(X_k) = c_k * delta with c_k in K = L^sigma! *)
                    let
                      val trCoeffs =
                        Vector.tabulate (n * n, fn k =>
                          #divF ctx (matTrace (ctx, Vector.sub (uBasisMats, k)), delta))
                      fun findPiv i =
                        if i >= n * n then ~1
                        else if not (#isZero r (Vector.sub (trCoeffs, i))) then i
                        else findPiv (i + 1)
                      val piv = findPiv 0
                    in
                      if piv < 0 then LieAlg.sl bdg (ctx, n)
                      else
                        let
                          val cPiv = Vector.sub (trCoeffs, piv)
                          val invPiv = #inv ctx cPiv
                          val xPiv = Vector.sub (uBasisMats, piv)
                          val nonPivIdxs =
                            Vector.fromList (List.filter (fn k => k <> piv) (List.tabulate (n * n, fn k => k)))
                          val suMats =
                            Vector.tabulate (d, fn idx =>
                              let
                                val k = Vector.sub (nonPivIdxs, idx)
                                val ck = Vector.sub (trCoeffs, k)
                                val xk = Vector.sub (uBasisMats, k)
                              in
                                if #isZero r ck then xk
                                else MatCtx.subMat r (xk, matScale (ctx, #mul r (ck, invPiv), xPiv))
                              end)
                          fun suBracket (a, b) =
                            if a = b then Vector.tabulate (d, fn _ => z)
                            else
                              let
                                val xa = Vector.sub (suMats, a)
                                val xb = Vector.sub (suMats, b)
                                val comm = MatCtx.subMat r (MatCtx.mul r (xa, xb), MatCtx.mul r (xb, xa))
                                val uCoords = coordsOfSkewHerm (MatCtx.mul r (comm, hMat))
                              in
                                Vector.tabulate (d, fn idx => Vector.sub (uCoords, Vector.sub (nonPivIdxs, idx)))
                              end
                        in
                          LieAlg.fromBasisBracket bdg (ctx, d, suBracket)
                        end
                    end
                end
              else
                (* Char 2: Hermitian = skew-Hermitian, decompose z = u + v*alpha with t = alpha + sigma(alpha) *)
                let
                  val sa = sigma alpha
                  val trA = #add r (alpha, sa)
                  val m = (n * (n - 1)) div 2
                  fun collectPairs (i, j, acc) =
                    if i >= n then Vector.fromList (List.rev acc)
                    else if j >= n then collectPairs (i + 1, i + 2, acc)
                    else collectPairs (i, j + 1, (i, j) :: acc)
                  val pairs = collectPairs (0, 1, [])
                  val uBasisMats =
                    Vector.tabulate (n * n, fn idx =>
                      if idx < m then
                        let val (p, q) = Vector.sub (pairs, idx) in
                          Vector.tabulate (n, fn row =>
                            if row = p then Vector.sub (hInv, q)
                            else if row = q then Vector.sub (hInv, p)
                            else Vector.tabulate (n, fn _ => z))
                        end
                      else if idx < 2 * m then
                        let val (p, q) = Vector.sub (pairs, idx - m) in
                          Vector.tabulate (n, fn row =>
                            if row = p then Vector.map (fn x => #mul r (alpha, x)) (Vector.sub (hInv, q))
                            else if row = q then Vector.map (fn x => #mul r (sa, x)) (Vector.sub (hInv, p))
                            else Vector.tabulate (n, fn _ => z))
                        end
                      else
                        let val p = idx - 2 * m in
                          Vector.tabulate (n, fn row =>
                            if row = p then Vector.sub (hInv, p)
                            else Vector.tabulate (n, fn _ => z))
                        end)
                  fun coordsOfHerm (sMat : 'k MatCtx.mat) : 'k vector =
                    Vector.tabulate (n * n, fn k =>
                      if k < m then
                        let
                          val (p, q) = Vector.sub (pairs, k)
                          val entry = Vector.sub (Vector.sub (sMat, p), q)
                          val v = #divF ctx (#add r (entry, sigma entry), trA)
                        in
                          #add r (entry, #mul r (v, alpha))
                        end
                      else if k < 2 * m then
                        let
                          val (p, q) = Vector.sub (pairs, k - m)
                          val entry = Vector.sub (Vector.sub (sMat, p), q)
                        in
                          #divF ctx (#add r (entry, sigma entry), trA)
                        end
                      else
                        let val p = k - 2 * m in
                          Vector.sub (Vector.sub (sMat, p), p)
                        end)
                  fun uBracket (a, b) =
                    if a = b then Vector.tabulate (n * n, fn _ => z)
                    else
                      let
                        val xa = Vector.sub (uBasisMats, a)
                        val xb = Vector.sub (uBasisMats, b)
                        val comm = MatCtx.subMat r (MatCtx.mul r (xa, xb), MatCtx.mul r (xb, xa))
                      in
                        coordsOfHerm (MatCtx.mul r (comm, hMat))
                      end
                in
                  if not special then
                    LieAlg.fromBasisBracket bdg (ctx, n * n, uBracket)
                  else
                    let
                      val trCoeffs =
                        Vector.tabulate (n * n, fn k => matTrace (ctx, Vector.sub (uBasisMats, k)))
                      fun findPiv i =
                        if i >= n * n then ~1
                        else if not (#isZero r (Vector.sub (trCoeffs, i))) then i
                        else findPiv (i + 1)
                      val piv = findPiv 0
                    in
                      if piv < 0 then LieAlg.sl bdg (ctx, n)
                      else
                        let
                          val invPiv = #inv ctx (Vector.sub (trCoeffs, piv))
                          val xPiv = Vector.sub (uBasisMats, piv)
                          val nonPivIdxs =
                            Vector.fromList (List.filter (fn k => k <> piv) (List.tabulate (n * n, fn k => k)))
                          val suMats =
                            Vector.tabulate (d, fn idx =>
                              let
                                val k = Vector.sub (nonPivIdxs, idx)
                                val ck = Vector.sub (trCoeffs, k)
                                val xk = Vector.sub (uBasisMats, k)
                              in
                                if #isZero r ck then xk
                                else MatCtx.subMat r (xk, matScale (ctx, #mul r (ck, invPiv), xPiv))
                              end)
                          fun suBracket (a, b) =
                            if a = b then Vector.tabulate (d, fn _ => z)
                            else
                              let
                                val xa = Vector.sub (suMats, a)
                                val xb = Vector.sub (suMats, b)
                                val comm = MatCtx.subMat r (MatCtx.mul r (xa, xb), MatCtx.mul r (xb, xa))
                                val uCoords = coordsOfHerm (MatCtx.mul r (comm, hMat))
                              in
                                Vector.tabulate (d, fn idx => Vector.sub (uCoords, Vector.sub (nonPivIdxs, idx)))
                              end
                        in
                          LieAlg.fromBasisBracket bdg (ctx, d, suBracket)
                        end
                    end
                end
            end
    end

  (* Exact Lie algebra sl_n(D) = {M in M_n(D) : Trd(M) = 0} of dim 4*n^2 - 1 *)
  fun buildQuatSLLie (bdg : budget, ctx : 'k RC.field_ctx, a : 'k, b : 'k, n : int) : 'k lie_alg =
    let
      val d = 4 * n * n - 1
      val () = LieBudget.checkLieDim (bdg, "ReductiveGroup.lieAlgebra", d)
      val r = #ring ctx
      val z = #zero r
      val o1 = #one r
      val m1 = #neg r o1
      (* Basis elements of sl_n(D) represented as sparse lists of (row, col, quat):
         - For each off-diagonal (i, j) (i <> j) and unit u in {0, 1, 2, 3}: E_{i,j} (x) e_u
         - For each diagonal (i, i) and pure unit u in {1, 2, 3}: E_{i,i} (x) e_u
         - For i = 0..n-2: (E_{i,i} - E_{i+1,i+1}) (x) 1 *)
      fun unitQuat u =
        case u of
          0 => (o1, z, z, z)
        | 1 => (z, o1, z, z)
        | 2 => (z, z, o1, z)
        | _ => (z, z, z, o1)
      fun quatAdd ((x0, x1, x2, x3), (y0, y1, y2, y3)) =
        (#add r (x0, y0), #add r (x1, y1), #add r (x2, y2), #add r (x3, y3))
      fun quatSub ((x0, x1, x2, x3), (y0, y1, y2, y3)) =
        (#sub r (x0, y0), #sub r (x1, y1), #sub r (x2, y2), #sub r (x3, y3))
      fun quatNeg (x0, x1, x2, x3) = (#neg r x0, #neg r x1, #neg r x2, #neg r x3)
      val qZero = (z, z, z, z)
      fun qCoord ((x0, x1, x2, x3), u) =
        case u of 0 => x0 | 1 => x1 | 2 => x2 | _ => x3

      val offDiagList =
        let
          fun lp (i, j, u, acc) =
            if i >= n then List.rev acc
            else if j >= n then lp (i + 1, 0, 0, acc)
            else if i = j then lp (i, j + 1, 0, acc)
            else if u >= 4 then lp (i, j + 1, 0, acc)
            else lp (i, j, u + 1, (i, j, u) :: acc)
        in
          lp (0, 0, 0, [])
        end
      val numOff = List.length offDiagList (* 4 * n * (n - 1) *)
      val diagPureList =
        let
          fun lp (i, u, acc) =
            if i >= n then List.rev acc
            else if u >= 4 then lp (i + 1, 1, acc)
            else lp (i, u + 1, (i, u) :: acc)
        in
          lp (0, 1, [])
        end
      val numPure = List.length diagPureList (* 3 * n *)
      val offVec = Vector.fromList offDiagList
      val pureVec = Vector.fromList diagPureList

      fun basisSparse (idx : int) : (int * int * ('k * 'k * 'k * 'k)) list =
        if idx < numOff then
          let val (i, j, u) = Vector.sub (offVec, idx) in
            [(i, j, unitQuat u)]
          end
        else if idx < numOff + numPure then
          let val (i, u) = Vector.sub (pureVec, idx - numOff) in
            [(i, i, unitQuat u)]
          end
        else
          let val i = idx - numOff - numPure in
            [(i, i, (o1, z, z, z)), (i + 1, i + 1, (m1, z, z, z))]
          end

      (* Compute sparse commutator [A, B] in M_n(D) as an n x n quaternion entry lookup *)
      fun commQuatMat (spA, spB) : ('k * 'k * 'k * 'k) vector vector =
        let
          fun addTerm (terms, i, j, q) = (i, j, q) :: terms
          val posTerms =
            List.foldl (fn ((i1, j1, q1), acc) =>
              List.foldl (fn ((i2, j2, q2), acc2) =>
                if j1 = i2 then addTerm (acc2, i1, j2, quatMul (ctx, a, b) (q1, q2))
                else acc2) acc spB) [] spA
          val allTerms =
            List.foldl (fn ((i1, j1, q1), acc) =>
              List.foldl (fn ((i2, j2, q2), acc2) =>
                if j1 = i2 then addTerm (acc2, i1, j2, quatNeg (quatMul (ctx, a, b) (q1, q2)))
                else acc2) acc spA) posTerms spB
          fun entryAt (rr, cc) =
            List.foldl (fn ((i, j, q), acc) =>
              if i = rr andalso j = cc then quatAdd (acc, q) else acc) qZero allTerms
        in
          Vector.tabulate (n, fn i => Vector.tabulate (n, fn j => entryAt (i, j)))
        end

      (* Extract sl_n(D) coordinates from a trace-zero M_n(D) matrix M:
         Notice for diagonal scalar part [s_0, ..., s_{n-1}] with sum s_i = 0:
         sum_{k=0}^{n-2} c_k (e_k - e_{k+1}) = (s_0, ..., s_{n-1})
         => c_k = s_0 + s_1 + ... + s_k (partial sums!)! *)
      fun coordsOfQuatMat (qm : ('k * 'k * 'k * 'k) vector vector) : 'k vector =
        let
          val diagScalars = Vector.tabulate (n, fn i => #1 (Vector.sub (Vector.sub (qm, i), i)))
          val partialSums =
            let
              fun lp (k, running, acc) =
                if k >= n - 1 then Vector.fromList (List.rev acc)
                else
                  let val next = #add r (running, Vector.sub (diagScalars, k)) in
                    lp (k + 1, next, next :: acc)
                  end
            in
              lp (0, z, [])
            end
        in
          Vector.tabulate (d, fn idx =>
            if idx < numOff then
              let val (i, j, u) = Vector.sub (offVec, idx) in
                qCoord (Vector.sub (Vector.sub (qm, i), j), u)
              end
            else if idx < numOff + numPure then
              let val (i, u) = Vector.sub (pureVec, idx - numOff) in
                qCoord (Vector.sub (Vector.sub (qm, i), i), u)
              end
            else
              Vector.sub (partialSums, idx - numOff - numPure))
        end

      fun bracketFn (idxA, idxB) =
        if idxA = idxB then Vector.tabulate (d, fn _ => z)
        else coordsOfQuatMat (commQuatMat (basisSparse idxA, basisSparse idxB))
      val _ = quatSub
    in
      LieAlg.fromBasisBracket bdg (ctx, d, bracketFn)
    end

  fun lieAlgebra (bdg : budget) (g : 'k t) : 'k lie_alg =
    let val ctx = #field g in
      case #kind g of
        KGeneralLinear n => LieAlg.gl bdg (ctx, n)
      | KSpecialLinear n => LieAlg.sl bdg (ctx, n)
      | KSymplectic {dim, psOpt, gram} =>
          (case psOpt of
             NONE => LieAlg.sp bdg (ctx, dim)
           | SOME _ => buildSymplecticLie (bdg, ctx, gram))
      | KOrthogonal {ps, ...} =>
          let
            val n = PS.dimension ps
            val isChar2 = (#characteristic (#ring ctx) = z2)
          in
            if n <= 1 then LieAlg.abelian (ctx, 0)
            else if n = 2 then LieAlg.abelian (ctx, 1)
            else if isChar2 andalso n mod 2 = 1 then
              buildOrthogonalLieChar2Odd (bdg, ctx, ps)
            else
              let val bMat = PS.gramMatrix ps in
                case MatCtx.invOpt ctx bMat of
                  SOME bInv => buildOrthogonalLieInvB (bdg, ctx, bMat, bInv)
                | NONE => E.raiseError (E.Singular, "ReductiveGroup.lieAlgebra", "orthogonal Gram matrix is singular")
              end
          end
      | KUnitary {ps, special, sigma, nonFixedOpt, ...} =>
          buildUnitaryLie (bdg, ctx, ps, special, sigma, nonFixedOpt)
      | KQuaternionSL {a, b, n, ...} =>
          buildQuatSLLie (bdg, ctx, a, b, n)
      | KTorus {rank = rk} =>
          LieAlg.chevalley bdg (ctx, RootDatum.toral rk)
      | KRootDatum {rd, ...} =>
          if RootDatum.isSplit rd then LieAlg.chevalley bdg (ctx, rd)
          else LieAlg.chevalley bdg (ctx, untwistDatum (bdg, rd))
      | KProduct (g1, g2) =>
          LieAlg.directSum (lieAlgebra bdg g1, lieAlgebra bdg g2)
    end

  (* ---- Bridge to GroupOfLieType ---- *)

  fun tryTwistedOverFinite (bdg : budget, ctx : 'k RC.field_ctx, rd : RootDatum.t) : 'k grp_lie option =
    case parseFiniteFieldOrder ctx of
      NONE => NONE
    | SOME (p, deg, _) =>
        let
          val ord = RootDatum.twistOrder rd
          val r = #ring ctx
          val isVery =
            case RootDatum.cartanName rd of
              [cp] =>
                (#family cp = Cartan.B andalso #rank cp = 2 andalso #twist cp = 2)
                orelse (#family cp = Cartan.G andalso #rank cp = 2 andalso #twist cp = 2)
                orelse (#family cp = Cartan.F andalso #rank cp = 4 andalso #twist cp = 2)
            | _ => false
        in
          if isVery then
            let
              val needP =
                case RootDatum.cartanName rd of
                  [cp] => if #family cp = Cartan.G then z3 else z2
                | _ => z2
            in
              if p <> needP orelse deg mod 2 <> 1 then NONE
              else
                let
                  val exp = powIntInf (p, (deg - 1) div 2 + 1)
                  fun tau x = RC.pow r (x, exp)
                in
                  SOME (GroupOfLieType.twisted bdg {
                    datum = rd,
                    field = ctx,
                    fieldAuto = tau,
                    autoOrder = ord
                  })
                end
            end
          else if deg mod ord <> 0 then NONE
          else
            let
              val exp = powIntInf (p, deg div ord)
              fun sigma x = RC.pow r (x, exp)
            in
              SOME (GroupOfLieType.twisted bdg {
                datum = rd,
                field = ctx,
                fieldAuto = sigma,
                autoOrder = ord
              })
            end
        end

  fun toGroupOfLieTypeOpt (bdg : budget) (g : 'k t) : 'k grp_lie option =
    if not (isConnected g) orelse not (isQuasiSplit g) then NONE
    else
      let val ctx = #field g in
        case #kind g of
          KGeneralLinear _ => SOME (GroupOfLieType.make bdg (rootDatum bdg g, ctx))
        | KSpecialLinear _ => SOME (GroupOfLieType.make bdg (rootDatum bdg g, ctx))
        | KSymplectic _ => SOME (GroupOfLieType.make bdg (rootDatum bdg g, ctx))
        | KOrthogonal {ps, ...} =>
            if isSplit g then
              SOME (GroupOfLieType.make bdg (rootDatum bdg g, ctx))
            else if PS.dimension ps = 2 then NONE
            else tryTwistedOverFinite (bdg, ctx, rootDatum bdg g)
        | KUnitary {ps, special, sigma, ...} =>
            let val n = PS.dimension ps in
              if n = 1 then
                if special then SOME (GroupOfLieType.make bdg (RootDatum.toral 0, ctx))
                else NONE
              else if n = 2 then
                if special andalso isSplit g then
                  SOME (GroupOfLieType.make bdg (rootDatum bdg g, ctx))
                else NONE
              else
                SOME (GroupOfLieType.twisted bdg {
                  datum = rootDatum bdg g,
                  field = ctx,
                  fieldAuto = sigma,
                  autoOrder = 2
                })
            end
        | KQuaternionSL {isSplitQuat, ...} =>
            if isSplitQuat then
              SOME (GroupOfLieType.make bdg (rootDatum bdg g, ctx))
            else NONE
        | KTorus _ => SOME (GroupOfLieType.make bdg (rootDatum bdg g, ctx))
        | KRootDatum {rd, ...} =>
            if RootDatum.isSplit rd then
              SOME (GroupOfLieType.make bdg (rd, ctx))
            else
              tryTwistedOverFinite (bdg, ctx, rd)
        | KProduct (g1, g2) =>
            if isSplit g then
              SOME (GroupOfLieType.make bdg (rootDatum bdg g, ctx))
            else
              (case (toGroupOfLieTypeOpt bdg g1, toGroupOfLieTypeOpt bdg g2) of
                 (SOME _, SOME _) => tryTwistedOverFinite (bdg, ctx, rootDatum bdg g)
               | _ => NONE)
      end

  (* ---- Exact matrix group membership `isElement` ---- *)

  fun extractSubMat (m : 'k MatCtx.mat, r0 : int, c0 : int, nr : int, nc : int) : 'k MatCtx.mat =
    Vector.tabulate (nr, fn i =>
      let val row = Vector.sub (m, r0 + i) in
        Vector.tabulate (nc, fn j => Vector.sub (row, c0 + j))
      end)

  fun isZeroBlock (ctx : 'k RC.field_ctx, m : 'k MatCtx.mat, r0 : int, c0 : int, nr : int, nc : int) : bool =
    let
      val isZ = #isZero (#ring ctx)
      fun chkI i =
        if i >= nr then true
        else
          let
            val row = Vector.sub (m, r0 + i)
            fun chkJ j =
              if j >= nc then true
              else if isZ (Vector.sub (row, c0 + j)) then chkJ (j + 1)
              else false
          in
            chkJ 0 andalso chkI (i + 1)
          end
    in
      chkI 0
    end

  fun vecMulMat (ctx : 'k RC.field_ctx, v : 'k vector, m : 'k MatCtx.mat) : 'k vector =
    let
      val r = #ring ctx
      val nr = Vector.length m
      val nc = if nr = 0 then 0 else Vector.length (Vector.sub (m, 0))
    in
      Vector.tabulate (nc, fn j =>
        let
          fun lp (i, acc) =
            if i >= nr then acc
            else lp (i + 1, #add r (acc, #mul r (Vector.sub (v, i), Vector.sub (Vector.sub (m, i), j))))
        in
          lp (0, #zero r)
        end)
    end

  fun isLieAuto (ctx : 'k RC.field_ctx, l : 'k lie_alg, mat : 'k MatCtx.mat) : bool =
    let
      val d = LieAlg.dim l
      fun checkPair (i, j) =
        if i >= d then true
        else if j >= d then checkPair (i + 1, i + 2)
        else
          let
            val ei = Vector.sub (mat, i)
            val ej = Vector.sub (mat, j)
            val lhs = LieAlg.bracket (l, ei, ej)
            val brIJ = LieAlg.bracket (l, Vector.sub (LieAlg.basis l, i), Vector.sub (LieAlg.basis l, j))
            val rhs = vecMulMat (ctx, brIJ, mat)
          in
            LieAlg.equal (l, lhs, rhs) andalso checkPair (i, j + 1)
          end
    in
      checkPair (0, 1)
    end

  fun isElement (g : 'k t, mat : 'k MatCtx.mat) : bool =
    let
      val ctx = #field g
      val r = #ring ctx
      val eq = #equal r
      val isZ = #isZero r
      val o1 = #one r
    in
      case #kind g of
        KGeneralLinear n =>
          isSquareMat (mat, n) andalso not (isZ (MatCtx.det ctx mat))
      | KSpecialLinear n =>
          isSquareMat (mat, n) andalso eq (MatCtx.det ctx mat, o1)
      | KSymplectic {dim, gram, ...} =>
          isSquareMat (mat, dim) andalso
          not (isZ (MatCtx.det ctx mat)) andalso
          let
            val pulled = MatCtx.mul r (MatCtx.mul r (mat, gram), MatCtx.transpose mat)
          in
            matEqual (ctx, pulled, gram)
          end
      | KOrthogonal {ps, special, ...} =>
          let val n = PS.dimension ps in
            isSquareMat (mat, n) andalso
            PS.isIsometry (ps, mat) andalso
            (if not special then true
             else if #characteristic r <> z2 then
               eq (MatCtx.det ctx mat, o1)
             else if n mod 2 = 1 then true
             else
               (* Char 2 even orthogonal: Dickson invariant rank(mat - I) mod 2 = 0 *)
               let val diff = MatCtx.subMat r (mat, idMat (ctx, n)) in
                 MatCtx.rank ctx diff mod 2 = 0
               end)
          end
      | KUnitary {ps, special, ...} =>
          let val n = PS.dimension ps in
            isSquareMat (mat, n) andalso
            PS.isIsometry (ps, mat) andalso
            (not special orelse eq (MatCtx.det ctx mat, o1))
          end
      | KQuaternionSL {a, b, n, ...} =>
          isSquareMat (mat, 4 * n) andalso
          let
            (* Verify every 4x4 block is a left-regular quaternion matrix L_q, extract qMat, check Nrd(qMat) = 1 *)
            fun extractBlocks () =
              let
                fun rowLp (i, accR) =
                  if i >= n then SOME (Vector.fromList (List.rev accR))
                  else
                    let
                      fun colLp (j, accC) =
                        if j >= n then SOME (Vector.fromList (List.rev accC))
                        else
                          let
                            val blk = extractSubMat (mat, 4 * i, 4 * j, 4, 4)
                            val x0 = Vector.sub (Vector.sub (blk, 0), 0)
                            val x1 = Vector.sub (Vector.sub (blk, 1), 0)
                            val x2 = Vector.sub (Vector.sub (blk, 2), 0)
                            val x3 = Vector.sub (Vector.sub (blk, 3), 0)
                            val expected = quatLeftRegMat (ctx, a, b) (x0, x1, x2, x3)
                          in
                            if matEqual (ctx, blk, expected) then
                              colLp (j + 1, (x0, x1, x2, x3) :: accC)
                            else NONE
                          end
                    in
                      case colLp (0, []) of
                        NONE => NONE
                      | SOME rVec => rowLp (i + 1, rVec :: accR)
                    end
              in
                rowLp (0, [])
              end
          in
            case extractBlocks () of
              NONE => false
            | SOME qMat => eq (quatMatrixNrd (ctx, a, b, qMat), o1)
          end
      | KTorus {rank = rk} =>
          isSquareMat (mat, rk) andalso
          let
            fun chk (i, j) =
              if i >= rk then true
              else if j >= rk then chk (i + 1, 0)
              else
                let val e = Vector.sub (Vector.sub (mat, i), j) in
                  if i = j then (not (isZ e)) andalso chk (i, j + 1)
                  else isZ e andalso chk (i, j + 1)
                end
          in
            chk (0, 0)
          end
      | KRootDatum {rd, matDeg} =>
          if not (isSquareMat (mat, matDeg)) then false
          else if RootDatum.rank rd = 0 then
            isElement (torus (ctx, matDeg), mat)
          else if isZ (MatCtx.det ctx mat) then false
          else
            let
              val bdg = {
                math = MathBudget.default,
                maxLieDim = Int.max (512, matDeg + 16),
                maxRoots = Int.max (2048, RootDatum.numRoots rd + 16),
                maxWeylOrder = 200000,
                maxPbwDegree = 64,
                maxWeightDim = 100000,
                maxKlLength = 64,
                maxKmHeight = 128
              }
              val l = lieAlgebra bdg g
            in
              isLieAuto (ctx, l, mat)
            end
      | KProduct (g1, g2) =>
          let
            val d1 = degree g1
            val d2 = degree g2
          in
            isSquareMat (mat, d1 + d2) andalso
            isZeroBlock (ctx, mat, 0, d1, d1, d2) andalso
            isZeroBlock (ctx, mat, d1, 0, d2, d1) andalso
            isElement (g1, extractSubMat (mat, 0, 0, d1, d1)) andalso
            isElement (g2, extractSubMat (mat, d1, d1, d2, d2))
          end
    end
end
