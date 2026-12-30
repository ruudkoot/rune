(* Non-associative algebras (`H98`): Cayley-Dickson composition and octonion
   algebras, split Zorn vector-matrix octonions (valid in all characteristics),
   Moufang triality triples, special and spin-factor Jordan algebras, and the
   27-dimensional exceptional Albert algebra `H_3(O, Gamma)` with Freudenthal
   adjoint `x#`, cubic norm `N(x)`, generic minimal polynomial, Peirce
   decomposition, and sparse exact derivation algebra (`F_4` of dimension 52).

   Implements: NON_ASSOC_ALG *)
structure NonAssocAlg :> NON_ASSOC_ALG =
struct
  structure E = MathError
  structure RC = RingCtx
  structure IMap = IntMap

  (* ---- Public types ---- *)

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

  datatype non_assoc_kind =
      CayleyDicksonAlg
    | OctonionAlg
    | SpecialJordanAlg
    | SpinFactorAlg
    | AlbertAlg
    | GenericNonAssoc

  type 'k elt = 'k vector

  datatype 'k comp_repr =
      CDRepr of 'k list         (* Cayley-Dickson parameters, length 0..3 *)
    | ZornSplitRepr             (* 8-dim split Zorn vector-matrix octonions *)

  type 'k composition_alg = {
    ctx : 'k RC.field_ctx,
    dim : int,
    repr : 'k comp_repr,
    normDiagOpt : 'k vector option
  }

  datatype 'k jordan_repr =
      SpecialRepr of {
        assocTables : 'k MatCtx.mat vector,
        one : 'k elt,
        genericDeg : int
      }
    | SpinRepr of {
        gram : 'k MatCtx.mat
      }
    | AlbertRepr of {
        oct : 'k composition_alg,
        g1 : 'k,
        g2 : 'k,
        g3 : 'k,
        mu1 : 'k,    (* g2 / g3 *)
        mu2 : 'k,    (* g3 / g1 *)
        mu3 : 'k,    (* g1 / g2 *)
        invMu1 : 'k, (* g3 / g2 *)
        invMu2 : 'k, (* g1 / g3 *)
        invMu3 : 'k  (* g2 / g1 *)
      }

  type 'k jordan_alg = {
    ctx : 'k RC.field_ctx,
    dim : int,
    kind : non_assoc_kind,
    repr : 'k jordan_repr
  }

  type 'k t = {
    ctx : 'k RC.field_ctx,
    dim : int,
    kind : non_assoc_kind,
    oneOpt : 'k elt option,
    isAssoc : bool,
    isComm : bool,
    mulFn : 'k elt * 'k elt -> 'k elt
  }

  type 'k generic_min_poly = {
    degree : int,
    poly : 'k PolyCtx.poly,
    trace : 'k,
    quadTraceOpt : 'k option,
    cubicNormOpt : 'k option
  }

  type 'k jordan_peirce = {
    idempotent : 'k elt,
    j0 : 'k VecSpace.t,
    jHalf : 'k VecSpace.t,
    j1 : 'k VecSpace.t
  }

  type 'k triality_triple = {
    g1 : 'k MatCtx.mat,
    g2 : 'k MatCtx.mat,
    g3 : 'k MatCtx.mat
  }

  (* ---- Field and vector helpers ---- *)

  fun isChar2 (ctx : 'k RC.field_ctx) : bool =
    let val r = #ring ctx
    in #isZero r (#add r (#one r, #one r)) end

  fun halfScalar (ctx : 'k RC.field_ctx) : 'k =
    let val r = #ring ctx
    in #inv ctx (#add r (#one r, #one r)) end

  fun vecZero (ctx : 'k RC.field_ctx, d : int) : 'k vector =
    Vector.tabulate (d, fn _ => #zero (#ring ctx))

  fun vecBasis (ctx : 'k RC.field_ctx, d : int, i : int) : 'k vector =
    let val r = #ring ctx
    in Vector.tabulate (d, fn k => if k = i then #one r else #zero r) end

  fun vecAdd (ctx : 'k RC.field_ctx, a : 'k vector, b : 'k vector) : 'k vector =
    let val addK = #add (#ring ctx)
    in Vector.tabulate (Vector.length a, fn i => addK (Vector.sub (a, i), Vector.sub (b, i))) end

  fun vecSub (ctx : 'k RC.field_ctx, a : 'k vector, b : 'k vector) : 'k vector =
    let val subK = #sub (#ring ctx)
    in Vector.tabulate (Vector.length a, fn i => subK (Vector.sub (a, i), Vector.sub (b, i))) end

  fun vecNeg (ctx : 'k RC.field_ctx, a : 'k vector) : 'k vector =
    Vector.map (#neg (#ring ctx)) a

  fun vecScale (ctx : 'k RC.field_ctx, c : 'k, a : 'k vector) : 'k vector =
    let val mulK = #mul (#ring ctx)
    in Vector.map (fn x => mulK (c, x)) a end

  fun vecEqual (ctx : 'k RC.field_ctx, a : 'k vector, b : 'k vector) : bool =
    let
      val eqK = #equal (#ring ctx)
      val n = Vector.length a
      fun go i =
        if i >= n then true
        else eqK (Vector.sub (a, i), Vector.sub (b, i)) andalso go (i + 1)
    in
      n = Vector.length b andalso go 0
    end

  fun vecIsZero (ctx : 'k RC.field_ctx, a : 'k vector) : bool =
    Vector.all (#isZero (#ring ctx)) a

  fun vecSlice (v : 'k vector, start : int, len : int) : 'k vector =
    Vector.tabulate (len, fn i => Vector.sub (v, start + i))

  fun vecConcat (a : 'k vector, b : 'k vector) : 'k vector =
    let val la = Vector.length a
    in
      Vector.tabulate (la + Vector.length b, fn i =>
        if i < la then Vector.sub (a, i) else Vector.sub (b, i - la))
    end

  fun vecMatMul (ctx : 'k RC.field_ctx, v : 'k vector, m : 'k MatCtx.mat) : 'k vector =
    let
      val r = #ring ctx
      val addK = #add r
      val mulK = #mul r
      val zeroK = #zero r
      val rows = Vector.length m
      val cols = if rows = 0 then 0 else Vector.length (Vector.sub (m, 0))
    in
      Vector.tabulate (cols, fn j =>
        let
          fun dot (i, acc) =
            if i >= rows then acc
            else dot (i + 1, addK (acc, mulK (Vector.sub (v, i), Vector.sub (Vector.sub (m, i), j))))
        in
          dot (0, zeroK)
        end)
    end

  fun checkLen (oper : string, d : int, v : 'k vector) : unit =
    if Vector.length v <> d then
      E.raiseError (E.DimensionMismatch, oper,
        "expected vector of length " ^ Int.toString d ^ ", got " ^ Int.toString (Vector.length v))
    else ()

  fun checkSquareMat (oper : string, m : 'k MatCtx.mat) : int =
    let val n = Vector.length m
    in
      Vector.app (fn row =>
        if Vector.length row <> n then
          E.raiseError (E.DimensionMismatch, oper, "matrix must be square")
        else ()) m;
      n
    end

  (* ---- Part A: Cayley-Dickson composition algebras and octonions ---- *)

  fun cdConj (ctx : 'k RC.field_ctx, params : 'k list, x : 'k vector) : 'k vector =
    case params of
      [] => x
    | _ =>
        let
          val negK = #neg (#ring ctx)
          val d = Vector.length x
        in
          Vector.tabulate (d, fn i => if i = 0 then Vector.sub (x, 0) else negK (Vector.sub (x, i)))
        end

  (* Cayley-Dickson doubling:
     `(x1, y1) * (x2, y2) = (x1*x2 + g * conj(y2)*y1, y2*x1 + y1*conj(x2))`
     Wait: `params` are applied in order `[g1, g2, g3]`, so the outermost doubling
     uses the LAST parameter in `params`! *)
  fun cdMulRev (ctx : 'k RC.field_ctx, revParams : 'k list, a : 'k vector, b : 'k vector) : 'k vector =
    case revParams of
      [] =>
        let val mulK = #mul (#ring ctx)
        in Vector.fromList [mulK (Vector.sub (a, 0), Vector.sub (b, 0))] end
    | g :: innerRev =>
        let
          val h = Vector.length a div 2
          val x1 = vecSlice (a, 0, h)
          val y1 = vecSlice (a, h, h)
          val x2 = vecSlice (b, 0, h)
          val y2 = vecSlice (b, h, h)
          val cx2 = cdConj (ctx, innerRev, x2)
          val cy2 = cdConj (ctx, innerRev, y2)
          val leftPart =
            vecAdd (ctx,
              cdMulRev (ctx, innerRev, x1, x2),
              vecScale (ctx, g, cdMulRev (ctx, innerRev, cy2, y1)))
          val rightPart =
            vecAdd (ctx,
              cdMulRev (ctx, innerRev, y2, x1),
              cdMulRev (ctx, innerRev, y1, cx2))
        in
          vecConcat (leftPart, rightPart)
        end

  fun cdNormDiag (ctx : 'k RC.field_ctx, params : 'k list) : 'k vector =
    let
      val r = #ring ctx
      val mulK = #mul r
      val negK = #neg r
      fun step (g, ds) =
        let val negG = negK g
        in ds @ List.map (fn d => mulK (negG, d)) ds end
    in
      Vector.fromList (List.foldl step [#one r] params)
    end

  (* Zorn split octonion layout: `#[a, u1, u2, u3, v1, v2, v3, d]`. *)
  fun zornMul (ctx : 'k RC.field_ctx, x : 'k vector, y : 'k vector) : 'k vector =
    let
      val r = #ring ctx
      val addK = #add r
      val subK = #sub r
      val mulK = #mul r
      val a1 = Vector.sub (x, 0)
      val u11 = Vector.sub (x, 1) val u12 = Vector.sub (x, 2) val u13 = Vector.sub (x, 3)
      val v11 = Vector.sub (x, 4) val v12 = Vector.sub (x, 5) val v13 = Vector.sub (x, 6)
      val d1 = Vector.sub (x, 7)

      val a2 = Vector.sub (y, 0)
      val u21 = Vector.sub (y, 1) val u22 = Vector.sub (y, 2) val u23 = Vector.sub (y, 3)
      val v21 = Vector.sub (y, 4) val v22 = Vector.sub (y, 5) val v23 = Vector.sub (y, 6)
      val d2 = Vector.sub (y, 7)

      fun dot3 (p1, p2, p3, q1, q2, q3) =
        addK (addK (mulK (p1, q1), mulK (p2, q2)), mulK (p3, q3))

      (* cross(p, q) = (p2*q3 - p3*q2, p3*q1 - p1*q3, p1*q2 - p2*q1) *)
      val vv1 = subK (mulK (v12, v23), mulK (v13, v22))
      val vv2 = subK (mulK (v13, v21), mulK (v11, v23))
      val vv3 = subK (mulK (v11, v22), mulK (v12, v21))

      val uu1 = subK (mulK (u12, u23), mulK (u13, u22))
      val uu2 = subK (mulK (u13, u21), mulK (u11, u23))
      val uu3 = subK (mulK (u11, u22), mulK (u12, u21))

      val resA = addK (mulK (a1, a2), dot3 (u11, u12, u13, v21, v22, v23))
      val resU1 = subK (addK (mulK (a1, u21), mulK (d2, u11)), vv1)
      val resU2 = subK (addK (mulK (a1, u22), mulK (d2, u12)), vv2)
      val resU3 = subK (addK (mulK (a1, u23), mulK (d2, u13)), vv3)
      val resV1 = addK (addK (mulK (a2, v11), mulK (d1, v21)), uu1)
      val resV2 = addK (addK (mulK (a2, v12), mulK (d1, v22)), uu2)
      val resV3 = addK (addK (mulK (a2, v13), mulK (d1, v23)), uu3)
      val resD = addK (mulK (d1, d2), dot3 (v11, v12, v13, u21, u22, u23))
    in
      Vector.fromList [resA, resU1, resU2, resU3, resV1, resV2, resV3, resD]
    end

  fun zornConj (ctx : 'k RC.field_ctx, x : 'k vector) : 'k vector =
    let val negK = #neg (#ring ctx)
    in
      Vector.fromList [
        Vector.sub (x, 7),
        negK (Vector.sub (x, 1)), negK (Vector.sub (x, 2)), negK (Vector.sub (x, 3)),
        negK (Vector.sub (x, 4)), negK (Vector.sub (x, 5)), negK (Vector.sub (x, 6)),
        Vector.sub (x, 0)
      ]
    end

  fun zornNorm (ctx : 'k RC.field_ctx, x : 'k vector) : 'k =
    let
      val r = #ring ctx
      val addK = #add r
      val subK = #sub r
      val mulK = #mul r
      val ad = mulK (Vector.sub (x, 0), Vector.sub (x, 7))
      val uv =
        addK (addK (mulK (Vector.sub (x, 1), Vector.sub (x, 4)),
                    mulK (Vector.sub (x, 2), Vector.sub (x, 5))),
              mulK (Vector.sub (x, 3), Vector.sub (x, 6)))
    in
      subK (ad, uv)
    end

  fun cayleyDickson (ctx : 'k RC.field_ctx, params : 'k list) : 'k composition_alg =
    let
      val k = List.length params
      val isZeroK = #isZero (#ring ctx)
      val () =
        if k > 3 then
          E.raiseError (E.Domain, "NonAssocAlg.cayleyDickson",
            "Cayley-Dickson composition algebras require length params <= 3")
        else if List.exists isZeroK params then
          E.raiseError (E.Domain, "NonAssocAlg.cayleyDickson",
            "Cayley-Dickson doubling parameters must be nonzero")
        else ()
      val diag = cdNormDiag (ctx, params)
    in
      {ctx = ctx, dim = Vector.length diag, repr = CDRepr params, normDiagOpt = SOME diag}
    end

  fun octonionAlgebra (ctx : 'k RC.field_ctx, (a, b, c) : 'k * 'k * 'k) : 'k composition_alg =
    cayleyDickson (ctx, [a, b, c])

  fun splitOctonionAlgebra (ctx : 'k RC.field_ctx) : 'k composition_alg =
    {ctx = ctx, dim = 8, repr = ZornSplitRepr, normDiagOpt = NONE}

  fun compField (alg : 'k composition_alg) : 'k RC.field_ctx = #ctx alg
  fun compDim (alg : 'k composition_alg) : int = #dim alg

  fun compOne (alg : 'k composition_alg) : 'k elt =
    let val r = #ring (#ctx alg)
    in
      case #repr alg of
        CDRepr _ => vecBasis (#ctx alg, #dim alg, 0)
      | ZornSplitRepr =>
          let val z = #zero r val u = #one r
          in Vector.fromList [u, z, z, z, z, z, z, u] end
    end

  fun compMul (alg : 'k composition_alg, x : 'k elt, y : 'k elt) : 'k elt =
    let
      val d = #dim alg
      val () = checkLen ("NonAssocAlg.compMul", d, x)
      val () = checkLen ("NonAssocAlg.compMul", d, y)
    in
      case #repr alg of
        CDRepr ps => cdMulRev (#ctx alg, List.rev ps, x, y)
      | ZornSplitRepr => zornMul (#ctx alg, x, y)
    end

  fun compConj (alg : 'k composition_alg, x : 'k elt) : 'k elt =
    let val () = checkLen ("NonAssocAlg.compConj", #dim alg, x)
    in
      case #repr alg of
        CDRepr ps => cdConj (#ctx alg, ps, x)
      | ZornSplitRepr => zornConj (#ctx alg, x)
    end

  fun compNorm (alg : 'k composition_alg, x : 'k elt) : 'k =
    let
      val () = checkLen ("NonAssocAlg.compNorm", #dim alg, x)
      val ctx = #ctx alg
      val r = #ring ctx
    in
      case #normDiagOpt alg of
        SOME diag =>
          let
            val addK = #add r
            val mulK = #mul r
            fun go (i, acc) =
              if i >= #dim alg then acc
              else
                let val xi = Vector.sub (x, i)
                in go (i + 1, addK (acc, mulK (Vector.sub (diag, i), mulK (xi, xi)))) end
          in
            go (0, #zero r)
          end
      | NONE => zornNorm (ctx, x)
    end

  fun compBilinearNorm (alg : 'k composition_alg, x : 'k elt, y : 'k elt) : 'k =
    let
      val ctx = #ctx alg
      val subK = #sub (#ring ctx)
      val nx = compNorm (alg, x)
      val ny = compNorm (alg, y)
      val nxy = compNorm (alg, vecAdd (ctx, x, y))
    in
      subK (subK (nxy, nx), ny)
    end

  fun compTrace (alg : 'k composition_alg, x : 'k elt) : 'k =
    compBilinearNorm (alg, x, compOne alg)

  fun compInvOpt (alg : 'k composition_alg, x : 'k elt) : 'k elt option =
    let
      val ctx = #ctx alg
      val n = compNorm (alg, x)
    in
      if #isZero (#ring ctx) n then NONE
      else SOME (vecScale (ctx, #inv ctx n, compConj (alg, x)))
    end

  fun compNormMatrix (alg : 'k composition_alg) : 'k MatCtx.mat =
    let
      val ctx = #ctx alg
      val r = #ring ctx
      val zeroK = #zero r
      val oneK = #one r
      val negOneK = #neg r oneK
    in
      case #normDiagOpt alg of
        SOME diag =>
          Vector.tabulate (#dim alg, fn i =>
            Vector.tabulate (#dim alg, fn j => if i = j then Vector.sub (diag, i) else zeroK))
      | NONE =>
          (* Upper-triangular matrix A for N(x) = a*d - u1*v1 - u2*v2 - u3*v3 *)
          Vector.tabulate (8, fn i =>
            Vector.tabulate (8, fn j =>
              if i = 0 andalso j = 7 then oneK
              else if (i = 1 andalso j = 4) orelse (i = 2 andalso j = 5) orelse (i = 3 andalso j = 6) then negOneK
              else zeroK))
    end

  fun compIsSplit (alg : 'k composition_alg) : bool =
    case #repr alg of
      ZornSplitRepr => true
    | CDRepr _ =>
        let
          val ctx = #ctx alg
          val r = #ring ctx
          val charP = #characteristic r
          val d = #dim alg
        in
          if d <= 1 then false
          else if IntInf.> (charP, IntInf.fromInt 0) andalso d >= 3 then true
          else
            let
              val diag = Option.valOf (#normDiagOpt alg)
              val addK = #add r
              val mulK = #mul r
              val isZeroK = #isZero r
              (* Quick exact isotropic check on pairs `(i, j)` with small rational combinations *)
              fun pairCheck i =
                if i >= d then false
                else
                  let
                    val di = Vector.sub (diag, i)
                    fun inner j =
                      if j >= d then false
                      else
                        let
                          val dj = Vector.sub (diag, j)
                          fun trySmall c =
                            if c > 4 then false
                            else
                              let val kc = #fromInt r (IntInf.fromInt c)
                              in
                                isZeroK (addK (di, mulK (dj, mulK (kc, kc))))
                                orelse isZeroK (addK (dj, mulK (di, mulK (kc, kc))))
                                orelse trySmall (c + 1)
                              end
                        in
                          isZeroK (addK (di, dj)) orelse trySmall 1 orelse inner (j + 1)
                        end
                  in
                    isZeroK di orelse inner (i + 1) orelse pairCheck (i + 1)
                  end
            in
              if pairCheck 0 then true
              else PolarSpace.isIsotropic (PolarSpace.orthogonalQuad (ctx, compNormMatrix alg))
            end
        end

  fun compToMulTables (alg : 'k composition_alg) : 'k MatCtx.mat vector =
    let
      val ctx = #ctx alg
      val d = #dim alg
    in
      Vector.tabulate (d, fn j =>
        let val ej = vecBasis (ctx, d, j)
        in Vector.tabulate (d, fn i => compMul (alg, vecBasis (ctx, d, i), ej)) end)
    end

  fun verifyCompositionIdentity (alg : 'k composition_alg, x : 'k elt, y : 'k elt) : bool =
    let
      val r = #ring (#ctx alg)
      val lhs = compNorm (alg, compMul (alg, x, y))
      val rhs = #mul r (compNorm (alg, x), compNorm (alg, y))
    in
      #equal r (lhs, rhs)
    end

  fun verifyMoufangIdentities (alg : 'k composition_alg, x : 'k elt, y : 'k elt, z : 'k elt) : bool =
    let
      val ctx = #ctx alg
      fun m (a, b) = compMul (alg, a, b)
      val xy = m (x, y)
      val yz = m (y, z)
      val zx = m (z, x)
      val yx = m (y, x)
      val xz = m (x, z)
      val leftOk = vecEqual (ctx, m (m (xy, x), z), m (x, m (y, xz)))
      val rightOk = vecEqual (ctx, m (z, m (x, yx)), m (m (zx, y), x))
      val midOk = vecEqual (ctx, m (xy, zx), m (x, m (yz, x)))
    in
      leftOk andalso rightOk andalso midOk
    end

  fun isNormOrthogonal (oct : 'k composition_alg, g : 'k MatCtx.mat) : bool =
    let
      val ctx = #ctx oct
      val eqK = #equal (#ring ctx)
      val () =
        if checkSquareMat ("NonAssocAlg.trialityCheck", g) <> 8 then
          E.raiseError (E.DimensionMismatch, "NonAssocAlg.trialityCheck", "triality matrices must be 8x8")
        else ()
      fun checkI i =
        if i >= 8 then true
        else
          let
            val ei = vecBasis (ctx, 8, i)
            val gi = Vector.sub (g, i)
            fun checkJ j =
              if j >= 8 then true
              else
                let
                  val ej = vecBasis (ctx, 8, j)
                  val gj = Vector.sub (g, j)
                in
                  eqK (compBilinearNorm (oct, gi, gj), compBilinearNorm (oct, ei, ej))
                  andalso checkJ (j + 1)
                end
          in
            eqK (compNorm (oct, gi), compNorm (oct, ei)) andalso checkJ (i + 1) andalso checkI (i + 1)
          end
    in
      Option.isSome (MatCtx.invOpt ctx g) andalso checkI 0
    end

  fun trialityCheck (oct : 'k composition_alg, {g1, g2, g3} : 'k triality_triple) : bool =
    if #dim oct <> 8 then
      E.raiseError (E.Domain, "NonAssocAlg.trialityCheck", "triality requires an 8-dimensional octonion algebra")
    else if not (isNormOrthogonal (oct, g1) andalso isNormOrthogonal (oct, g2) andalso isNormOrthogonal (oct, g3)) then
      false
    else
      let
        val ctx = #ctx oct
        fun checkI i =
          if i >= 8 then true
          else
            let
              val ei = vecBasis (ctx, 8, i)
              val gi1 = Vector.sub (g1, i)
              fun checkJ j =
                if j >= 8 then true
                else
                  let
                    val ej = vecBasis (ctx, 8, j)
                    val gj2 = Vector.sub (g2, j)
                    val lhs = compMul (oct, gi1, gj2)
                    val rhs = vecMatMul (ctx, compMul (oct, ei, ej), g3)
                  in
                    vecEqual (ctx, lhs, rhs) andalso checkJ (j + 1)
                  end
            in
              checkJ 0 andalso checkI (i + 1)
            end
      in
        checkI 0
      end

  fun trialityFromUnit (oct : 'k composition_alg, u : 'k elt) : 'k triality_triple =
    let
      val ctx = #ctx oct
      val r = #ring ctx
      val () =
        if #dim oct <> 8 then
          E.raiseError (E.Domain, "NonAssocAlg.trialityFromUnit", "requires an 8-dimensional octonion algebra")
        else checkLen ("NonAssocAlg.trialityFromUnit", 8, u)
      val () =
        if not (#equal r (compNorm (oct, u), #one r)) then
          E.raiseError (E.Domain, "NonAssocAlg.trialityFromUnit", "unit octonion must satisfy N(u) = 1")
        else ()
      (* Canonical Moufang triality triple: `(u*x) * (y*u) = u * (x*y) * u` *)
      val g1 = Vector.tabulate (8, fn i => compMul (oct, u, vecBasis (ctx, 8, i)))
      val g2 = Vector.tabulate (8, fn i => compMul (oct, vecBasis (ctx, 8, i), u))
      val g3 = Vector.tabulate (8, fn i => compMul (oct, u, compMul (oct, vecBasis (ctx, 8, i), u)))
    in
      {g1 = g1, g2 = g2, g3 = g3}
    end

  (* ---- Part B: Jordan algebras and 27-dimensional exceptional Albert algebras ---- *)

  fun assocMul (ctx : 'k RC.field_ctx, tables : 'k MatCtx.mat vector, x : 'k elt, y : 'k elt) : 'k elt =
    let
      val d = Vector.length tables
      val r = #ring ctx
      val isZeroK = #isZero r
      fun loop (j, acc) =
        if j >= d then acc
        else
          let val yj = Vector.sub (y, j)
          in
            if isZeroK yj then loop (j + 1, acc)
            else loop (j + 1, vecAdd (ctx, acc, vecScale (ctx, yj, vecMatMul (ctx, x, Vector.sub (tables, j)))))
          end
    in
      loop (0, vecZero (ctx, d))
    end

  fun findTwoSidedOneOpt (ctx : 'k RC.field_ctx, tables : 'k MatCtx.mat vector) : 'k elt option =
    let
      val d = Vector.length tables
      val r = #ring ctx
      val isZeroK = #isZero r
      val zeroK = #zero r
      val oneK = #one r
    in
      if d = 0 then SOME (Vector.fromList [])
      else
        (* Solve `u * R_{e_j} = e_j` for all j, i.e., stack columns of R_{e_j} *)
        let
          val eqMat =
            Vector.tabulate (d, fn i =>
              Vector.tabulate (d * d, fn idx =>
                let val j = idx div d val k = idx mod d
                in Vector.sub (Vector.sub (Vector.sub (tables, j), i), k) end))
          val rhs =
            Vector.fromList [
              Vector.tabulate (d * d, fn idx =>
                let val j = idx div d val k = idx mod d
                in if j = k then oneK else zeroK end)
            ]
        in
          case MatCtx.inverseImage ctx (eqMat, rhs) of
            NONE => NONE
          | SOME sol =>
              let
                val u = Vector.sub (sol, 0)
                fun chk i =
                  if i >= d then true
                  else
                    let val ei = vecBasis (ctx, d, i)
                    in
                      vecEqual (ctx, assocMul (ctx, tables, u, ei), ei)
                      andalso vecEqual (ctx, assocMul (ctx, tables, ei, u), ei)
                      andalso chk (i + 1)
                    end
              in
                if chk 0 andalso not (Vector.all isZeroK u) then SOME u else NONE
              end
        end
    end

  fun specialJordan (ctx : 'k RC.field_ctx, assocMulTables : 'k MatCtx.mat vector) : 'k jordan_alg =
    let
      val () =
        if isChar2 ctx then
          E.raiseError (E.Domain, "NonAssocAlg.specialJordan", "special Jordan algebra A^+ requires char(K) <> 2")
        else ()
      val d = Vector.length assocMulTables
      val () =
        if d < 1 then
          E.raiseError (E.Domain, "NonAssocAlg.specialJordan", "algebra dimension must be positive")
        else
          Vector.app (fn m =>
            if checkSquareMat ("NonAssocAlg.specialJordan", m) <> d then
              E.raiseError (E.DimensionMismatch, "NonAssocAlg.specialJordan", "table size mismatch")
            else ()) assocMulTables
      val oneElt =
        case findTwoSidedOneOpt (ctx, assocMulTables) of
          SOME u => u
        | NONE =>
            E.raiseError (E.Domain, "NonAssocAlg.specialJordan", "associative algebra must be unital")
      (* Estimate generic degree from basis combinations *)
      fun minPolyDegOf (x : 'k elt) : int =
        let
          val rx = Vector.tabulate (d, fn i => assocMul (ctx, assocMulTables, vecBasis (ctx, d, i), x))
        in
          PolyCtx.degree (MatCtx.minPoly ctx rx)
        end
      val maxBasisDeg =
        let
          val r = #ring ctx
          fun loop (i, best) =
            if i >= d then best
            else loop (i + 1, Int.max (best, minPolyDegOf (vecBasis (ctx, d, i))))
          val b0 = loop (0, 1)
          (* Also try linear combination sum (i+1) * e_i *)
          val probe = Vector.tabulate (d, fn i => #fromInt r (IntInf.fromInt (i + 1)))
        in
          Int.max (b0, minPolyDegOf probe)
        end
    in
      {
        ctx = ctx,
        dim = d,
        kind = SpecialJordanAlg,
        repr = SpecialRepr {assocTables = assocMulTables, one = oneElt, genericDeg = maxBasisDeg}
      }
    end

  fun spinFactor (ctx : 'k RC.field_ctx, gramMat : 'k MatCtx.mat) : 'k jordan_alg =
    let
      val n = checkSquareMat ("NonAssocAlg.spinFactor", gramMat)
      val eqK = #equal (#ring ctx)
      fun checkSym i =
        if i >= n then ()
        else
          let
            fun inner j =
              if j >= n then ()
              else if eqK (Vector.sub (Vector.sub (gramMat, i), j),
                           Vector.sub (Vector.sub (gramMat, j), i)) then inner (j + 1)
              else E.raiseError (E.Domain, "NonAssocAlg.spinFactor", "Gram matrix must be symmetric")
          in
            inner (i + 1); checkSym (i + 1)
          end
      val () = checkSym 0
    in
      {ctx = ctx, dim = 1 + n, kind = SpinFactorAlg, repr = SpinRepr {gram = gramMat}}
    end

  fun albertAlgebra (oct : 'k composition_alg, (g1, g2, g3) : 'k * 'k * 'k) : 'k jordan_alg =
    let
      val ctx = #ctx oct
      val isZeroK = #isZero (#ring ctx)
      val () =
        if #dim oct <> 8 then
          E.raiseError (E.Domain, "NonAssocAlg.albertAlgebra", "Albert algebra requires an 8-dim octonion algebra")
        else if isChar2 ctx then
          E.raiseError (E.Domain, "NonAssocAlg.albertAlgebra", "Albert algebra H_3(O) requires char(K) <> 2")
        else if isZeroK g1 orelse isZeroK g2 orelse isZeroK g3 then
          E.raiseError (E.Domain, "NonAssocAlg.albertAlgebra", "Albert algebra weights g1, g2, g3 must be nonzero")
        else ()
      val divF = #divF ctx
      val mu1 = divF (g2, g3)
      val mu2 = divF (g3, g1)
      val mu3 = divF (g1, g2)
    in
      {
        ctx = ctx,
        dim = 27,
        kind = AlbertAlg,
        repr = AlbertRepr {
          oct = oct,
          g1 = g1, g2 = g2, g3 = g3,
          mu1 = mu1, mu2 = mu2, mu3 = mu3,
          invMu1 = #inv ctx mu1,
          invMu2 = #inv ctx mu2,
          invMu3 = #inv ctx mu3
        }
      }
    end

  fun splitAlbertAlgebra (ctx : 'k RC.field_ctx) : 'k jordan_alg =
    let val u = #one (#ring ctx)
    in albertAlgebra (splitOctonionAlgebra ctx, (u, u, u)) end

  fun jordanField (j : 'k jordan_alg) : 'k RC.field_ctx = #ctx j
  fun jordanDim (j : 'k jordan_alg) : int = #dim j
  fun jordanKind (j : 'k jordan_alg) : non_assoc_kind = #kind j

  fun jordanOne (j : 'k jordan_alg) : 'k elt =
    let val r = #ring (#ctx j)
    in
      case #repr j of
        SpecialRepr {one, ...} => one
      | SpinRepr _ => vecBasis (#ctx j, #dim j, 0)
      | AlbertRepr _ =>
          let val u = #one r val z = #zero r
          in Vector.tabulate (27, fn i => if i < 3 then u else z) end
    end

  (* Unpack / pack 27-dimensional Albert algebra element `((a1, a2, a3), (x1, x2, x3))`. *)
  fun unpackAlbert (v : 'k elt) : ('k * 'k * 'k) * ('k elt * 'k elt * 'k elt) =
    (
      (Vector.sub (v, 0), Vector.sub (v, 1), Vector.sub (v, 2)),
      (vecSlice (v, 3, 8), vecSlice (v, 11, 8), vecSlice (v, 19, 8))
    )

  fun packAlbert ((a1, a2, a3) : 'k * 'k * 'k, (x1, x2, x3) : 'k elt * 'k elt * 'k elt) : 'k elt =
    Vector.tabulate (27, fn i =>
      if i = 0 then a1
      else if i = 1 then a2
      else if i = 2 then a3
      else if i < 11 then Vector.sub (x1, i - 3)
      else if i < 19 then Vector.sub (x2, i - 11)
      else Vector.sub (x3, i - 19))

  fun jordanMul (j : 'k jordan_alg, x : 'k elt, y : 'k elt) : 'k elt =
    let
      val ctx = #ctx j
      val r = #ring ctx
      val d = #dim j
      val () = checkLen ("NonAssocAlg.jordanMul", d, x)
      val () = checkLen ("NonAssocAlg.jordanMul", d, y)
    in
      case #repr j of
        SpecialRepr {assocTables, ...} =>
          let
            val half = halfScalar ctx
            val xy = assocMul (ctx, assocTables, x, y)
            val yx = assocMul (ctx, assocTables, y, x)
          in
            vecScale (ctx, half, vecAdd (ctx, xy, yx))
          end
      | SpinRepr {gram} =>
          let
            val addK = #add r
            val mulK = #mul r
            val a = Vector.sub (x, 0)
            val b = Vector.sub (y, 0)
            val n = d - 1
            val u = vecSlice (x, 1, n)
            val v = vecSlice (y, 1, n)
            val uG = vecMatMul (ctx, u, gram)
            fun dot (i, acc) =
              if i >= n then acc
              else dot (i + 1, addK (acc, mulK (Vector.sub (uG, i), Vector.sub (v, i))))
            val c0 = addK (mulK (a, b), dot (0, #zero r))
            val vecPart = vecAdd (ctx, vecScale (ctx, a, v), vecScale (ctx, b, u))
          in
            vecConcat (Vector.fromList [c0], vecPart)
          end
      | AlbertRepr {oct, mu1, mu2, mu3, invMu1, invMu2, invMu3, ...} =>
          let
            val addK = #add r
            val mulK = #mul r
            val half = halfScalar ctx
            val ((a1, a2, a3), (x1, x2, x3)) = unpackAlbert x
            val ((b1, b2, b3), (y1, y2, y3)) = unpackAlbert y
            val b11 = compBilinearNorm (oct, x1, y1)
            val b22 = compBilinearNorm (oct, x2, y2)
            val b33 = compBilinearNorm (oct, x3, y3)
            val t1 = mulK (half, mulK (mu1, b11))
            val t2 = mulK (half, mulK (mu2, b22))
            val t3 = mulK (half, mulK (mu3, b33))
            val c1 = addK (addK (mulK (a1, b1), t3), t2)
            val c2 = addK (addK (mulK (a2, b2), t1), t3)
            val c3 = addK (addK (mulK (a3, b3), t2), t1)

            val cx1 = compConj (oct, x1) val cx2 = compConj (oct, x2) val cx3 = compConj (oct, x3)
            val cy1 = compConj (oct, y1) val cy2 = compConj (oct, y2) val cy3 = compConj (oct, y3)

            fun offDiag (sA, sB, xi, yi, invMu, cp1, cq1, cp2, cq2) =
              let
                val p1 = vecScale (ctx, mulK (half, sA), yi)
                val p2 = vecScale (ctx, mulK (half, sB), xi)
                val cross = vecAdd (ctx, compMul (oct, cp1, cq1), compMul (oct, cp2, cq2))
                val p3 = vecScale (ctx, mulK (half, invMu), cross)
              in
                vecAdd (ctx, vecAdd (ctx, p1, p2), p3)
              end

            val z1 = offDiag (addK (a2, a3), addK (b2, b3), x1, y1, invMu1, cx3, cy2, cy3, cx2)
            val z2 = offDiag (addK (a3, a1), addK (b3, b1), x2, y2, invMu2, cx1, cy3, cy1, cx3)
            val z3 = offDiag (addK (a1, a2), addK (b1, b2), x3, y3, invMu3, cx2, cy1, cy2, cx1)
          in
            packAlbert ((c1, c2, c3), (z1, z2, z3))
          end
    end

  fun jordanUOp (j : 'k jordan_alg, x : 'k elt, y : 'k elt) : 'k elt =
    let
      val ctx = #ctx j
      val r = #ring ctx
      val two = #add r (#one r, #one r)
      val xy = jordanMul (j, x, y)
      val xxy = jordanMul (j, x, xy)
      val x2 = jordanMul (j, x, x)
      val x2y = jordanMul (j, x2, y)
    in
      vecSub (ctx, vecScale (ctx, two, xxy), x2y)
    end

  fun jordanSharp (j : 'k jordan_alg, x : 'k elt) : 'k elt =
    case #repr j of
      AlbertRepr {oct, mu1, mu2, mu3, invMu1, invMu2, invMu3, ...} =>
        let
          val ctx = #ctx j
          val r = #ring ctx
          val subK = #sub r
          val mulK = #mul r
          val () = checkLen ("NonAssocAlg.jordanSharp", 27, x)
          val ((a1, a2, a3), (x1, x2, x3)) = unpackAlbert x
          val s1 = subK (mulK (a2, a3), mulK (mu1, compNorm (oct, x1)))
          val s2 = subK (mulK (a3, a1), mulK (mu2, compNorm (oct, x2)))
          val s3 = subK (mulK (a1, a2), mulK (mu3, compNorm (oct, x3)))
          val cx1 = compConj (oct, x1)
          val cx2 = compConj (oct, x2)
          val cx3 = compConj (oct, x3)
          val y1 = vecSub (ctx, vecScale (ctx, invMu1, compMul (oct, cx3, cx2)), vecScale (ctx, a1, x1))
          val y2 = vecSub (ctx, vecScale (ctx, invMu2, compMul (oct, cx1, cx3)), vecScale (ctx, a2, x2))
          val y3 = vecSub (ctx, vecScale (ctx, invMu3, compMul (oct, cx2, cx1)), vecScale (ctx, a3, x3))
        in
          packAlbert ((s1, s2, s3), (y1, y2, y3))
        end
    | _ =>
        E.raiseError (E.Domain, "NonAssocAlg.jordanSharp",
          "Freudenthal quadratic adjoint x# is defined on degree-3 Albert algebras")

  fun jordanCubicNorm (j : 'k jordan_alg, x : 'k elt) : 'k =
    case #repr j of
      AlbertRepr {oct, mu1, mu2, mu3, ...} =>
        let
          val r = #ring (#ctx j)
          val addK = #add r
          val subK = #sub r
          val mulK = #mul r
          val () = checkLen ("NonAssocAlg.jordanCubicNorm", 27, x)
          val ((a1, a2, a3), (x1, x2, x3)) = unpackAlbert x
          val term0 = mulK (mulK (a1, a2), a3)
          val term1 = mulK (a1, mulK (mu1, compNorm (oct, x1)))
          val term2 = mulK (a2, mulK (mu2, compNorm (oct, x2)))
          val term3 = mulK (a3, mulK (mu3, compNorm (oct, x3)))
          val trTriple = compTrace (oct, compMul (oct, compMul (oct, x1, x2), x3))
        in
          addK (subK (subK (subK (term0, term1), term2), term3), trTriple)
        end
    | _ =>
        E.raiseError (E.Domain, "NonAssocAlg.jordanCubicNorm",
          "cubic norm N(x) is defined on degree-3 Albert algebras")

  (* Exact monic `k`-th root of monic polynomial `p` of degree `m * k` when char does not divide `k`. *)
  fun polyExactRootOpt (ctx : 'k RC.field_ctx, p : 'k PolyCtx.poly, k : int) : 'k PolyCtx.poly option =
    let
      val r = #ring ctx
      val degP = PolyCtx.degree p
    in
      if k <= 1 then SOME p
      else if degP <= 0 orelse degP mod k <> 0 then NONE
      else
        let
          val m = degP div k
          val kScalar = #fromInt r (IntInf.fromInt k)
        in
          if #isZero r kScalar then NONE
          else
            (* Compute coefficients of q(t) = t^m + q_{m-1} t^{m-1} + ... + q_0 from top down *)
            let
              val invK = #inv ctx kScalar
              val zeroK = #zero r
              val oneK = #one r
              val addK = #add r
              val subK = #sub r
              val mulK = #mul r
              (* Power series of q(t) = sum_{j=0}^m a_j * t^{m-j} with a_0 = 1:
                 Given a_0..a_{j-1}, the coeff of t^{m*k - j} in q^k is k * a_j + rest. *)
              fun polyPow (base, e) =
                let
                  fun go (b, ex, acc) =
                    if ex = 0 then acc
                    else
                      let
                        val acc' = if ex mod 2 = 1 then PolyCtx.mul r (acc, b) else acc
                        val ex' = ex div 2
                      in
                        if ex' = 0 then acc' else go (PolyCtx.mul r (b, b), ex', acc')
                      end
                in
                  go (base, e, Vector.fromList [oneK])
                end
              fun solveStep (j, topCoeffsRev) =
                if j > m then
                  let
                    val q = Vector.fromList topCoeffsRev (* ascending: a_m .. a_0 = 1 *)
                    val qk = polyPow (q, k)
                  in
                    if Vector.length qk = Vector.length p andalso
                       vecEqual (ctx, qk, p) then SOME q
                    else NONE
                  end
                else
                  let
                    (* Build current partial polynomial with a_j = 0 *)
                    val zerosPad = List.tabulate (m - j + 1, fn _ => zeroK)
                    val qTrial = Vector.fromList (zerosPad @ topCoeffsRev)
                    val qTrialPow = polyPow (qTrial, k)
                    val targetIdx = degP - j
                    val targetC = if targetIdx < Vector.length p then Vector.sub (p, targetIdx) else zeroK
                    val curC = if targetIdx < Vector.length qTrialPow then Vector.sub (qTrialPow, targetIdx) else zeroK
                    val aj = mulK (subK (targetC, curC), invK)
                  in
                    solveStep (j + 1, aj :: topCoeffsRev)
                  end
            in
              solveStep (1, [oneK])
            end
        end
    end

  fun jordanGenericMinPoly (j : 'k jordan_alg, x : 'k elt) : 'k generic_min_poly =
    let
      val ctx = #ctx j
      val r = #ring ctx
      val oneK = #one r
      val negK = #neg r
      val addK = #add r
      val subK = #sub r
      val mulK = #mul r
      val () = checkLen ("NonAssocAlg.jordanGenericMinPoly", #dim j, x)
    in
      case #repr j of
        SpinRepr {gram} =>
          let
            val n = #dim j - 1
            val a = Vector.sub (x, 0)
            val v = vecSlice (x, 1, n)
            val vG = vecMatMul (ctx, v, gram)
            fun dot (i, acc) =
              if i >= n then acc
              else dot (i + 1, addK (acc, mulK (Vector.sub (vG, i), Vector.sub (v, i))))
            val tr = addK (a, a)
            val qTr = subK (mulK (a, a), dot (0, #zero r))
            val poly = Vector.fromList [qTr, negK tr, oneK]
          in
            {degree = 2, poly = poly, trace = tr, quadTraceOpt = SOME qTr, cubicNormOpt = NONE}
          end
      | AlbertRepr {oct, mu1, mu2, mu3, ...} =>
          let
            val ((a1, a2, a3), (x1, x2, x3)) = unpackAlbert x
            val tr = addK (addK (a1, a2), a3)
            val s =
              subK (subK (subK (addK (addK (mulK (a2, a3), mulK (a3, a1)), mulK (a1, a2)),
                                mulK (mu1, compNorm (oct, x1))),
                          mulK (mu2, compNorm (oct, x2))),
                    mulK (mu3, compNorm (oct, x3)))
            val nrm = jordanCubicNorm (j, x)
            (* t^3 - T(x)*t^2 + S(x)*t - N(x) *)
            val poly = Vector.fromList [negK nrm, s, negK tr, oneK]
          in
            {degree = 3, poly = poly, trace = tr, quadTraceOpt = SOME s, cubicNormOpt = SOME nrm}
          end
      | SpecialRepr {assocTables, genericDeg, ...} =>
          let
            val d = #dim j
            val rx = Vector.tabulate (d, fn i => assocMul (ctx, assocTables, vecBasis (ctx, d, i), x))
            val cp = MatCtx.charPoly ctx rx
            val gp =
              if genericDeg > 0 andalso d mod genericDeg = 0 then
                (case polyExactRootOpt (ctx, cp, d div genericDeg) of
                   SOME rootP => rootP
                 | NONE => MatCtx.minPoly ctx rx)
              else MatCtx.minPoly ctx rx
            val deg = PolyCtx.degree gp
            val tr = if deg >= 1 then negK (Vector.sub (gp, deg - 1)) else #zero r
            val qOpt = if deg >= 2 then SOME (Vector.sub (gp, deg - 2)) else NONE
            val cOpt = if deg = 3 then SOME (negK (Vector.sub (gp, 0))) else NONE
          in
            {degree = deg, poly = gp, trace = tr, quadTraceOpt = qOpt, cubicNormOpt = cOpt}
          end
    end

  fun jordanTrace (j : 'k jordan_alg, x : 'k elt) : 'k =
    #trace (jordanGenericMinPoly (j, x))

  fun jordanQuadTrace (j : 'k jordan_alg, x : 'k elt) : 'k =
    case #quadTraceOpt (jordanGenericMinPoly (j, x)) of
      SOME q => q
    | NONE => #zero (#ring (#ctx j))

  fun jordanInvOpt (j : 'k jordan_alg, x : 'k elt) : 'k elt option =
    let
      val ctx = #ctx j
      val r = #ring ctx
      val () = checkLen ("NonAssocAlg.jordanInvOpt", #dim j, x)
    in
      case #repr j of
        AlbertRepr _ =>
          let val nrm = jordanCubicNorm (j, x)
          in
            if #isZero r nrm then NONE
            else SOME (vecScale (ctx, #inv ctx nrm, jordanSharp (j, x)))
          end
      | SpinRepr _ =>
          let
            val gmp = jordanGenericMinPoly (j, x)
            val qTr = Option.valOf (#quadTraceOpt gmp)
          in
            if #isZero r qTr then NONE
            else
              let
                val invQ = #inv ctx qTr
                val negK = #neg r
                val conjX = Vector.tabulate (#dim j, fn i =>
                  if i = 0 then Vector.sub (x, 0) else negK (Vector.sub (x, i)))
              in
                SOME (vecScale (ctx, invQ, conjX))
              end
          end
      | SpecialRepr {assocTables, one, ...} =>
          let
            val d = #dim j
            val rx = Vector.tabulate (d, fn i => assocMul (ctx, assocTables, vecBasis (ctx, d, i), x))
            val rhs = Vector.fromList [one]
          in
            case MatCtx.solveOpt ctx (rx, rhs) of
              NONE => NONE
            | SOME sol => SOME (Vector.sub (sol, 0))
          end
    end

  fun verifyJordanIdentity (j : 'k jordan_alg, x : 'k elt, y : 'k elt) : bool =
    let
      val x2 = jordanMul (j, x, x)
      val lhs = jordanMul (j, jordanMul (j, x2, y), x)
      val rhs = jordanMul (j, x2, jordanMul (j, y, x))
    in
      vecEqual (#ctx j, lhs, rhs)
    end

  fun jordanToMulTables (j : 'k jordan_alg) : 'k MatCtx.mat vector =
    let
      val ctx = #ctx j
      val d = #dim j
    in
      Vector.tabulate (d, fn b =>
        let val eb = vecBasis (ctx, d, b)
        in Vector.tabulate (d, fn a => jordanMul (j, vecBasis (ctx, d, a), eb)) end)
    end

  fun jordanPeirceDecomposition (j : 'k jordan_alg, e : 'k elt) : 'k jordan_peirce =
    let
      val ctx = #ctx j
      val r = #ring ctx
      val d = #dim j
      val () = checkLen ("NonAssocAlg.jordanPeirceDecomposition", d, e)
      val () =
        if isChar2 ctx then
          E.raiseError (E.Domain, "NonAssocAlg.jordanPeirceDecomposition",
            "Peirce decomposition J_0 (+) J_{1/2} (+) J_1 requires char(K) <> 2")
        else if not (vecEqual (ctx, jordanMul (j, e, e), e)) then
          E.raiseError (E.Domain, "NonAssocAlg.jordanPeirceDecomposition",
            "element is not an idempotent (e o e <> e)")
        else ()
      val le = Vector.tabulate (d, fn i => jordanMul (j, vecBasis (ctx, d, i), e))
      val oneK = #one r
      val zeroK = #zero r
      val twoK = #add r (oneK, oneK)
      val idM = Vector.tabulate (d, fn i => Vector.tabulate (d, fn k => if i = k then oneK else zeroK))
      val twoLe = Vector.map (fn row => Vector.map (fn v => #mul r (twoK, v)) row) le
      fun kerSpace (m : 'k MatCtx.mat) : 'k VecSpace.t =
        let
          val kMat = MatCtx.ker ctx m
          val rows = Vector.foldr op:: [] kMat
        in
          VecSpace.fromGenerators (ctx, d, rows)
        end
    in
      {
        idempotent = e,
        j0 = kerSpace le,
        jHalf = kerSpace (MatCtx.subMat r (twoLe, idM)),
        j1 = kerSpace (MatCtx.subMat r (le, idM))
      }
    end

  (* ---- Pure functional incremental sparse row-echelon nullspace solver (for Der(J)) ---- *)

  fun sparseCombine (r : 'k RC.ring_ctx, scaleB : 'k, rowA : (int * 'k) list, rowB : (int * 'k) list)
      : (int * 'k) list =
    (* Computes `rowA + scaleB * rowB` on strictly ascending column-indexed sparse lists. *)
    let
      val addK = #add r
      val mulK = #mul r
      val isZeroK = #isZero r
      fun merge ([], bs, acc) =
            let
              val tail =
                List.mapPartial (fn (c, v) =>
                  let val sv = mulK (scaleB, v)
                  in if isZeroK sv then NONE else SOME (c, sv) end) bs
            in
              List.revAppend (acc, tail)
            end
        | merge (aS, [], acc) = List.revAppend (acc, aS)
        | merge (aS as (ca, va) :: ta, bS as (cb, vb) :: tb, acc) =
            if ca < cb then merge (ta, bS, (ca, va) :: acc)
            else if cb < ca then
              let val sv = mulK (scaleB, vb)
              in
                if isZeroK sv then merge (aS, tb, acc)
                else merge (aS, tb, (cb, sv) :: acc)
              end
            else
              let val s = addK (va, mulK (scaleB, vb))
              in
                if isZeroK s then merge (ta, tb, acc)
                else merge (ta, tb, (ca, s) :: acc)
              end
    in
      merge (rowA, rowB, [])
    end

  fun insertSparsePivot (ctx : 'k RC.field_ctx, pivots : (int * 'k) list IMap.map,
                         row : (int * 'k) list) : (int * 'k) list IMap.map =
    let
      val r = #ring ctx
      val negK = #neg r
      val mulK = #mul r
      val invK = #inv ctx
      fun reduce cur =
        case cur of
          [] => pivots
        | (col, v) :: _ =>
            (case IMap.find (pivots, col) of
               SOME prow => reduce (sparseCombine (r, negK v, cur, prow))
             | NONE =>
                 let
                   val invV = invK v
                   val normRow = List.map (fn (c, x) => (c, mulK (invV, x))) cur
                 in
                   IMap.insert (pivots, col, normRow)
                 end)
    in
      reduce row
    end

  fun nullspaceFromPivots (ctx : 'k RC.field_ctx, numVars : int,
                           pivots : (int * 'k) list IMap.map) : 'k vector list =
    let
      val r = #ring ctx
      val zeroK = #zero r
      val oneK = #one r
      val addK = #add r
      val mulK = #mul r
      val negK = #neg r
      val isZeroK = #isZero r
      fun collectFree (c, acc) =
        if c >= numVars then List.rev acc
        else if IMap.member (pivots, c) then collectFree (c + 1, acc)
        else collectFree (c + 1, c :: acc)
      val freeCols = collectFree (0, [])
      fun solveForFree (fCol : int) : 'k vector =
        let
          val initMap = IMap.singleton (fCol, oneK)
          (* Back-substitute descending over pivot columns *)
          val solvedMap =
            IMap.foldri (fn (pCol, prow, xMap) =>
              case prow of
                [] => xMap
              | _ :: tail =>
                  let
                    val sumVal =
                      List.foldl (fn ((j, a), acc) =>
                        case IMap.find (xMap, j) of
                          NONE => acc
                        | SOME xj => addK (acc, mulK (a, xj))) zeroK tail
                  in
                    if isZeroK sumVal then xMap
                    else IMap.insert (xMap, pCol, negK sumVal)
                  end) initMap pivots
        in
          Vector.tabulate (numVars, fn c => Option.getOpt (IMap.find (solvedMap, c), zeroK))
        end
    in
      List.map solveForFree freeCols
    end

  fun jordanDerivations (bdg : budget) (j : 'k jordan_alg) : 'k MatCtx.mat list =
    let
      val ctx = #ctx j
      val r = #ring ctx
      val d = #dim j
      val () =
        if d > #maxAlgDim bdg then
          E.raiseError (E.Budget, "NonAssocAlg.jordanDerivations",
            "Jordan algebra dimension " ^ Int.toString d ^ " exceeds maxAlgDim")
        else ()
      val addK = #add r
      val negK = #neg r
      val isZeroK = #isZero r
      val zeroK = #zero r
      val numVars = d * d
      (* Precompute sparse product table: `prod[i][j]` as `(k, coeff)` list *)
      val tables = jordanToMulTables j
      fun addEntry (mp, col, v) =
        if isZeroK v then mp
        else
          case IMap.find (mp, col) of
            NONE => IMap.insert (mp, col, v)
          | SOME prev =>
              let val s = addK (prev, v)
              in if isZeroK s then IMap.remove (mp, col) else IMap.insert (mp, col, s) end
      (* Insert derivation equations for `(i, j)` across all output coords `k`:
         `sum_r p[r] D[r, k] - sum_c M_j[c, k] D[i, c] - sum_c M_i[c, k] D[j, c] = 0`. *)
      fun insertPair (i, jIdx, pivs) =
        let
          val mI = Vector.sub (tables, i)
          val mJ = Vector.sub (tables, jIdx)
          val pVec = Vector.sub (mJ, i) (* e_i o e_j *)
          val pNz =
            Vector.foldli (fn (idx, v, acc) => if isZeroK v then acc else (idx, v) :: acc) [] pVec
          fun loopK (k, pv) =
            if k >= d then pv
            else
              let
                val mp1 =
                  List.foldl (fn ((rr, v), mp) => addEntry (mp, rr * d + k, v)) IMap.empty pNz
                fun addCol (mat, rowIdx, mp) =
                  let
                    fun go (c, m) =
                      if c >= d then m
                      else
                        let val v = Vector.sub (Vector.sub (mat, c), k)
                        in
                          if isZeroK v then go (c + 1, m)
                          else go (c + 1, addEntry (m, rowIdx * d + c, negK v))
                        end
                  in
                    go (0, mp)
                  end
                val mp2 = addCol (mJ, i, mp1)
                val mp3 = addCol (mI, jIdx, mp2)
                val row = IMap.toList mp3
              in
                loopK (k + 1, insertSparsePivot (ctx, pv, row))
              end
        in
          loopK (0, pivs)
        end
      fun loopI (i, pv) =
        if i >= d then pv
        else
          let
            fun loopJ (jIdx, pv2) =
              if jIdx >= d then pv2
              else loopJ (jIdx + 1, insertPair (i, jIdx, pv2))
          in
            loopI (i + 1, loopJ (i, pv))
          end
      val finalPivs = loopI (0, IMap.empty)
      val nullVecs = nullspaceFromPivots (ctx, numVars, finalPivs)
      fun unflatten (v : 'k vector) : 'k MatCtx.mat =
        Vector.tabulate (d, fn row => Vector.tabulate (d, fn col => Vector.sub (v, row * d + col)))
    in
      List.map unflatten nullVecs
    end

  (* ---- Part C: Unified non-associative wrapper ---- *)

  fun fromComposition (alg : 'k composition_alg) : 'k t =
    let val d = #dim alg
    in
      {
        ctx = #ctx alg,
        dim = d,
        kind = if d = 8 then OctonionAlg else CayleyDicksonAlg,
        oneOpt = SOME (compOne alg),
        isAssoc = d <= 4,
        isComm = d <= 2,
        mulFn = fn (x, y) => compMul (alg, x, y)
      }
    end

  fun fromJordan (j : 'k jordan_alg) : 'k t =
    let
      val ctx = #ctx j
      val d = #dim j
      val isAssoc =
        case #repr j of
          SpinRepr _ => d <= 2
        | AlbertRepr _ => false
        | SpecialRepr _ =>
            (* Check associativity on basis *)
            let
              fun chkI i =
                if i >= d then true
                else
                  let
                    val ei = vecBasis (ctx, d, i)
                    fun chkJ jIdx =
                      if jIdx >= d then true
                      else
                        let
                          val ej = vecBasis (ctx, d, jIdx)
                          val eij = jordanMul (j, ei, ej)
                          fun chkK k =
                            if k >= d then true
                            else
                              let val ek = vecBasis (ctx, d, k)
                              in
                                vecEqual (ctx, jordanMul (j, eij, ek),
                                          jordanMul (j, ei, jordanMul (j, ej, ek)))
                                andalso chkK (k + 1)
                              end
                        in
                          chkK 0 andalso chkJ (jIdx + 1)
                        end
                  in
                    chkJ 0 andalso chkI (i + 1)
                  end
            in
              chkI 0
            end
    in
      {
        ctx = ctx,
        dim = d,
        kind = #kind j,
        oneOpt = SOME (jordanOne j),
        isAssoc = isAssoc,
        isComm = true,
        mulFn = fn (x, y) => jordanMul (j, x, y)
      }
    end

  fun fromMulTables (ctx : 'k RC.field_ctx, mulTables : 'k MatCtx.mat vector) : 'k t =
    let
      val d = Vector.length mulTables
      val () =
        Vector.app (fn m =>
          if checkSquareMat ("NonAssocAlg.fromMulTables", m) <> d then
            E.raiseError (E.DimensionMismatch, "NonAssocAlg.fromMulTables", "multiplication table size mismatch")
          else ()) mulTables
      fun mFn (x, y) =
        let
          val () = checkLen ("NonAssocAlg.mul", d, x)
          val () = checkLen ("NonAssocAlg.mul", d, y)
        in
          assocMul (ctx, mulTables, x, y)
        end
      val isComm =
        let
          fun chkI i =
            if i >= d then true
            else
              let
                fun chkJ j =
                  if j >= d then true
                  else
                    vecEqual (ctx,
                      Vector.sub (Vector.sub (mulTables, j), i),
                      Vector.sub (Vector.sub (mulTables, i), j))
                    andalso chkJ (j + 1)
              in
                chkJ (i + 1) andalso chkI (i + 1)
              end
        in
          chkI 0
        end
      val isAssoc =
        let
          fun chkI i =
            if i >= d then true
            else
              let
                val ei = vecBasis (ctx, d, i)
                fun chkJ j =
                  if j >= d then true
                  else
                    let
                      val ej = vecBasis (ctx, d, j)
                      val eij = mFn (ei, ej)
                      fun chkK k =
                        if k >= d then true
                        else
                          let val ek = vecBasis (ctx, d, k)
                          in
                            vecEqual (ctx, mFn (eij, ek), mFn (ei, mFn (ej, ek)))
                            andalso chkK (k + 1)
                          end
                    in
                      chkK 0 andalso chkJ (j + 1)
                    end
              in
                chkJ 0 andalso chkI (i + 1)
              end
        in
          chkI 0
        end
    in
      {
        ctx = ctx,
        dim = d,
        kind = GenericNonAssoc,
        oneOpt = findTwoSidedOneOpt (ctx, mulTables),
        isAssoc = isAssoc,
        isComm = isComm,
        mulFn = mFn
      }
    end

  fun kind (alg : 'k t) : non_assoc_kind = #kind alg
  fun dim (alg : 'k t) : int = #dim alg
  fun mul (alg : 'k t, x : 'k elt, y : 'k elt) : 'k elt = #mulFn alg (x, y)

  fun algebraCtx (alg : 'k t) : ('k, 'k elt) RC.algebra_ctx =
    let
      val ctx = #ctx alg
      val r = #ring ctx
      val d = #dim alg
      fun cmpVec (a : 'k elt, b : 'k elt) : order =
        let
          fun go i =
            if i >= d then EQUAL
            else
              case #compare r (Vector.sub (a, i), Vector.sub (b, i)) of
                EQUAL => go (i + 1)
              | ord => ord
        in
          go 0
        end
      fun vecToStr (v : 'k elt) : string =
        "[" ^ String.concatWith ", " (Vector.foldr (fn (x, acc) => #toString r x :: acc) [] v) ^ "]"
      val modCtx : ('k, 'k elt) RC.module_ctx = {
        name = "NonAssocAlg(" ^ Int.toString d ^ ")",
        ring = r,
        zero = vecZero (ctx, d),
        isZero = fn x => vecIsZero (ctx, x),
        equal = fn (x, y) => vecEqual (ctx, x, y),
        compare = cmpVec,
        toString = vecToStr,
        add = fn (x, y) => vecAdd (ctx, x, y),
        sub = fn (x, y) => vecSub (ctx, x, y),
        neg = fn x => vecNeg (ctx, x),
        scale = fn (c, x) => vecScale (ctx, c, x),
        isFree = true,
        rankOpt = SOME d
      }
    in
      {
        moduleCtx = modCtx,
        oneOpt = #oneOpt alg,
        mul = #mulFn alg,
        isAssociative = #isAssoc alg,
        isCommutative = #isComm alg,
        dimOpt = SOME d
      }
    end
end
