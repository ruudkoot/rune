(* Local polynomial rings `K[x_1, ..., x_n]_{<x_1, ..., x_n>}` with local
   monomial orders (`NegGrevLex` / `NegLex`), Mora tangent-cone standard bases,
   local ideal operations (membership, unit, equality, intersection, colon),
   local Krull dimension, Samuel multiplicity, tangent cones, and isolated
   hypersurface singularity Milnor and Tjurina numbers with pure immutable state.

   Implements: LOCAL_POLY *)

structure LocalPoly :> LOCAL_POLY =
struct
  type budget = {
    math : MathBudget.t,
    maxSPolys : int,
    maxMatrixRows : int,
    maxMatrixCols : int,
    maxNnz : int,
    maxBasisSize : int,
    maxDegree : int,
    maxTerms : int
  }

  type 'a local_ring = {
    fctx : 'a RingCtx.field_ctx,
    ring : GroebnerCtx.ring
  }

  type 'a local_ideal = {
    lr : 'a local_ring,
    gens : 'a MPoly.mpoly list,
    sbOpt : 'a GroebnerCtx.poly list option
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1

  (* ---- Ring / Spec / Order Helpers ---- *)

  fun equalIntVec (a : int vector, b : int vector) : bool =
    let
      val n = Vector.length a
      fun go i = i >= n orelse (Vector.sub (a, i) = Vector.sub (b, i) andalso go (i + 1))
    in
      n = Vector.length b andalso go 0
    end

  fun equalInfVec (a : IntInf.int vector, b : IntInf.int vector) : bool =
    let
      val n = Vector.length a
      fun go i = i >= n orelse (Vector.sub (a, i) = Vector.sub (b, i) andalso go (i + 1))
    in
      n = Vector.length b andalso go 0
    end

  fun equalInfMat (a : IntInf.int vector vector, b : IntInf.int vector vector) : bool =
    let
      val m = Vector.length a
      fun go i = i >= m orelse (equalInfVec (Vector.sub (a, i), Vector.sub (b, i)) andalso go (i + 1))
    in
      m = Vector.length b andalso go 0
    end

  fun equalStringVec (a : string vector, b : string vector) : bool =
    let
      val n = Vector.length a
      fun go i = i >= n orelse (Vector.sub (a, i) = Vector.sub (b, i) andalso go (i + 1))
    in
      n = Vector.length b andalso go 0
    end

  fun equalOrder (GroebnerCtx.Lex, GroebnerCtx.Lex) = true
    | equalOrder (GroebnerCtx.GrLex, GroebnerCtx.GrLex) = true
    | equalOrder (GroebnerCtx.GrevLex, GroebnerCtx.GrevLex) = true
    | equalOrder (GroebnerCtx.NegLex, GroebnerCtx.NegLex) = true
    | equalOrder (GroebnerCtx.NegGrevLex, GroebnerCtx.NegGrevLex) = true
    | equalOrder (GroebnerCtx.Block (k1, a1, b1), GroebnerCtx.Block (k2, a2, b2)) =
        k1 = k2 andalso equalOrder (a1, a2) andalso equalOrder (b1, b2)
    | equalOrder (GroebnerCtx.ProductOrder bs1, GroebnerCtx.ProductOrder bs2) =
        let
          fun go ([], []) = true
            | go ((k1, o1) :: r1, (k2, o2) :: r2) =
                k1 = k2 andalso equalOrder (o1, o2) andalso go (r1, r2)
            | go _ = false
        in
          go (bs1, bs2)
        end
    | equalOrder (GroebnerCtx.Weighted (w1, t1), GroebnerCtx.Weighted (w2, t2)) =
        equalIntVec (w1, w2) andalso equalOrder (t1, t2)
    | equalOrder (GroebnerCtx.MatrixOrder m1, GroebnerCtx.MatrixOrder m2) = equalInfMat (m1, m2)
    | equalOrder _ = false

  fun equalSpec (s1 : MPoly.ring_spec, s2 : MPoly.ring_spec) : bool =
    equalStringVec (#vars s1, #vars s2)

  fun requireSameLocalRing (oper : string, r1 : 'a local_ring, r2 : 'a local_ring) : unit =
    if equalSpec (#spec (#ring r1), #spec (#ring r2))
       andalso equalOrder (#order (#ring r1), #order (#ring r2))
    then ()
    else MathError.raiseError (MathError.RingMismatch, "LocalPoly." ^ oper,
           "local ideals belong to different local rings")

  fun monoDeg (m : MPoly.mono) : int =
    let
      val n = Vector.length m
      fun go (i, acc) = if i >= n then acc else go (i + 1, acc + Vector.sub (m, i))
    in
      go (0, 0)
    end

  fun sbIsUnit (sb : 'a GroebnerCtx.poly list) : bool =
    List.exists (fn g =>
      case GroebnerCtx.leadMono g of
        SOME lm => monoDeg lm = 0
      | NONE => false) sb

  (* ---- Construction and inspection ---- *)

  fun init (fctx : 'a RingCtx.field_ctx, sp : MPoly.ring_spec, ord : GroebnerCtx.mono_order)
        : 'a local_ring =
    let
      val n = Vector.length (#vars sp)
      val r : GroebnerCtx.ring = {spec = sp, order = ord}
      val _ = GroebnerCtx.fromTerms (#ring fctx) (r, [])
      val () =
        if GroebnerCtx.isLocalOrder (n, ord) then ()
        else MathError.raiseError (MathError.Domain, "LocalPoly.init",
               "LocalPoly requires a local monomial order (e.g. NegGrevLex or NegLex)")
    in
      {fctx = fctx, ring = r}
    end

  fun spec (lr : 'a local_ring) : MPoly.ring_spec = #spec (#ring lr)

  fun order (lr : 'a local_ring) : GroebnerCtx.mono_order = #order (#ring lr)

  fun ideal (lr : 'a local_ring, gs : 'a MPoly.mpoly list) : 'a local_ideal =
    let
      val sp = spec lr
      val () =
        List.app (fn g =>
          if equalSpec (MPoly.spec g, sp) then ()
          else MathError.raiseError (MathError.RingMismatch, "LocalPoly.ideal",
                 "generator spec does not match local ring")) gs
      val nz = List.filter (fn g => not (MPoly.isZero g)) gs
    in
      {lr = lr, gens = nz, sbOpt = NONE}
    end

  fun gens (id : 'a local_ideal) : 'a MPoly.mpoly list = #gens id

  (* ---- Mora Standard Basis Engine ---- *)

  fun computeStandardBasisInOrder (bdg : budget) (fctx : 'a RingCtx.field_ctx)
        (r : GroebnerCtx.ring, gs : 'a MPoly.mpoly list)
        : ('a GroebnerCtx.poly list, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val rCtx = #ring fctx
      val gPolys = List.map (fn g => GroebnerCtx.fromMPoly rCtx (r, g)) gs
      val gBdg = CommAlgBudget.toGroebnerBudget bdg
    in
      if List.null gPolys then MathError.Decided []
      else
        case GroebnerCtx.groebnerField gBdg fctx (r, gPolys) of
          MathError.Undetermined {reason, partial} =>
            MathError.Undetermined {reason = reason, partial = #partialBasis partial}
        | MathError.Decided {basis, ...} =>
            if sbIsUnit basis then
              MathError.Decided [GroebnerCtx.one rCtx r]
            else
              MathError.Decided basis
    end

  fun standardBasis (bdg : budget) (id : 'a local_ideal)
        : ('a local_ideal * 'a GroebnerCtx.poly list, 'a GroebnerCtx.poly list) MathError.decision =
    case #sbOpt id of
      SOME sb => MathError.Decided (id, sb)
    | NONE =>
        let
          val lr = #lr id
        in
          case computeStandardBasisInOrder bdg (#fctx lr) (#ring lr, #gens id) of
            MathError.Undetermined u => MathError.Undetermined u
          | MathError.Decided sb =>
              let val id' : 'a local_ideal = {lr = lr, gens = #gens id, sbOpt = SOME sb} in
                MathError.Decided (id', sb)
              end
        end

  fun moraNormalForm (bdg : budget) (id : 'a local_ideal, f : 'a MPoly.mpoly)
        : ('a MPoly.mpoly, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val lr = #lr id
      val sp = spec lr
      val () =
        if equalSpec (MPoly.spec f, sp) then ()
        else MathError.raiseError (MathError.RingMismatch, "LocalPoly.moraNormalForm",
               "polynomial spec does not match local ideal ring")
      val fctx = #fctx lr
      val rCtx = #ring fctx
      val r = #ring lr
    in
      if MPoly.isZero f then MathError.Decided (MPoly.zero sp)
      else
        case standardBasis bdg id of
          MathError.Undetermined u => MathError.Undetermined u
        | MathError.Decided (_, sb) =>
            if List.null sb then MathError.Decided f
            else if sbIsUnit sb then MathError.Decided (MPoly.zero sp)
            else
              (let
                 val fp = GroebnerCtx.fromMPoly rCtx (r, f)
                 val rem = GroebnerCtx.normalFormField fctx (fp, sb)
               in
                 MathError.Decided (GroebnerCtx.toMPoly rCtx rem)
               end
               handle MathError.Error {kind = MathError.Budget, msg, ...} =>
                 MathError.Undetermined {reason = msg, partial = sb})
    end

  fun isMember (bdg : budget) (id : 'a local_ideal, f : 'a MPoly.mpoly) : bool =
    case moraNormalForm bdg (id, f) of
      MathError.Decided rem => MPoly.isZero rem
    | MathError.Undetermined {reason, ...} =>
        MathError.raiseError (MathError.Budget, "LocalPoly.isMember", reason)

  fun isUnit (bdg : budget) (id : 'a local_ideal) : bool =
    case standardBasis bdg id of
      MathError.Decided (_, sb) => sbIsUnit sb
    | MathError.Undetermined {reason, ...} =>
        MathError.raiseError (MathError.Budget, "LocalPoly.isUnit", reason)

  fun equal (bdg : budget) (i1 : 'a local_ideal, i2 : 'a local_ideal) : bool =
    let
      val () = requireSameLocalRing ("equal", #lr i1, #lr i2)
      val (id1, _) =
        case standardBasis bdg i1 of
          MathError.Decided x => x
        | MathError.Undetermined {reason, ...} =>
            MathError.raiseError (MathError.Budget, "LocalPoly.equal", reason)
      val (id2, _) =
        case standardBasis bdg i2 of
          MathError.Decided x => x
        | MathError.Undetermined {reason, ...} =>
            MathError.raiseError (MathError.Budget, "LocalPoly.equal", reason)
    in
      List.all (fn g => isMember bdg (id2, g)) (#gens id1)
      andalso List.all (fn g => isMember bdg (id1, g)) (#gens id2)
    end

  fun add (i1 : 'a local_ideal, i2 : 'a local_ideal) : 'a local_ideal =
    let
      val () = requireSameLocalRing ("add", #lr i1, #lr i2)
    in
      ideal (#lr i1, #gens i1 @ #gens i2)
    end

  fun mul (i1 : 'a local_ideal, i2 : 'a local_ideal) : 'a local_ideal =
    let
      val () = requireSameLocalRing ("mul", #lr i1, #lr i2)
      val rCtx = #ring (#fctx (#lr i1))
      val prods =
        List.concat (List.map (fn g1 =>
          List.map (fn g2 => MPoly.mul rCtx (g1, g2)) (#gens i2)) (#gens i1))
    in
      ideal (#lr i1, prods)
    end

  (* ---- Local Ideal Intersection & Colon via Lazard Homogenized Elimination ---- *)

  fun freshVar (vars : string vector, base : string) : string =
    let
      fun used nm = Vector.exists (fn v => v = nm) vars
      fun go k =
        let val cand = if k = 0 then base else base ^ Int.toString k in
          if used cand then go (k + 1) else cand
        end
    in
      go 0
    end

  (* Local order matrix M for local orders (used for Lazard global homogenization) *)
  fun localOrderRows (n : int, ord : GroebnerCtx.mono_order) : IntInf.int vector list =
    if n = 0 then []
    else
      case ord of
        GroebnerCtx.NegGrevLex =>
          let
            val negDeg = Vector.tabulate (n, fn _ => IntInf.~ oneI)
            val rest = List.tabulate (n, fn i =>
              let val idx = n - 1 - i in
                Vector.tabulate (n, fn j => if j = idx then IntInf.~ oneI else zeroI)
              end)
          in
            negDeg :: rest
          end
      | GroebnerCtx.NegLex =>
          List.tabulate (n, fn i =>
            Vector.tabulate (n, fn j => if i = j then IntInf.~ oneI else zeroI))
      | GroebnerCtx.MatrixOrder rows =>
          Vector.foldr (op ::) [] rows
      | GroebnerCtx.Weighted (w, tie) =>
          Vector.map IntInf.fromInt w :: localOrderRows (n, tie)
      | GroebnerCtx.Block (k, o1, o2) =>
          let
            fun padL l v r =
              Vector.tabulate (l + Vector.length v + r, fn i =>
                if i < l orelse i >= l + Vector.length v then zeroI else Vector.sub (v, i - l))
          in
            List.map (fn v => padL 0 v (n - k)) (localOrderRows (k, o1))
            @ List.map (fn v => padL k v 0) (localOrderRows (n - k, o2))
          end
      | GroebnerCtx.ProductOrder blocks =>
          let
            fun padL l v r =
              Vector.tabulate (l + Vector.length v + r, fn i =>
                if i < l orelse i >= l + Vector.length v then zeroI else Vector.sub (v, i - l))
            fun go ([], _) = []
              | go ((k, subOrd) :: rest, off) =
                  List.map (fn v => padL off v (n - off - k)) (localOrderRows (k, subOrd))
                  @ go (rest, off + k)
          in
            go (blocks, 0)
          end
      | _ =>
          (* Fallback to NegGrevLex rows *)
          localOrderRows (n, GroebnerCtx.NegGrevLex)

  (* Compute standard basis of mixed elimination ideal in K[t, x_0, ..., x_{n-1}]
     with order Block(1, Lex, localOrder) via Lazard homogenization with global s *)
  fun intersect (bdg : budget) (i1 : 'a local_ideal, i2 : 'a local_ideal)
        : ('a local_ideal, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = requireSameLocalRing ("intersect", #lr i1, #lr i2)
      val lr = #lr i1
      val fctx = #fctx lr
      val rCtx = #ring fctx
      val sp = spec lr
      val vars = #vars sp
      val n = Vector.length vars
    in
      if List.null (#gens i1) orelse List.null (#gens i2) then
        MathError.Decided (ideal (lr, []))
      else
        let
          val tName = freshVar (vars, "_t")
          val vars1 = Vector.tabulate (n + 1, fn i => if i = 0 then tName else Vector.sub (vars, i - 1))
          val sName = freshVar (vars1, "_s")
          val extVars = Vector.tabulate (n + 2, fn i =>
            if i = 0 then tName
            else if i <= n then Vector.sub (vars, i - 1)
            else sName)
          val extSpec : MPoly.ring_spec = {vars = extVars}
          (* Global Lazard homogenized order on (t, x_0..x_{n-1}, s):
             Row 0: total degree [1, 1, ..., 1, 1]  (global well-ordering!)
             Row 1: t elimination [1, 0, ..., 0, 0] (t > 1 > x_i)
             Remaining rows: localOrderRows(n, localOrder) on x_0..x_{n-1}, 0 on t and s *)
          val degRow = Vector.tabulate (n + 2, fn _ => oneI)
          val tRow = Vector.tabulate (n + 2, fn i => if i = 0 then oneI else zeroI)
          val locRows =
            List.map (fn row =>
              Vector.tabulate (n + 2, fn i =>
                if i = 0 orelse i = n + 1 then zeroI
                else Vector.sub (row, i - 1))) (localOrderRows (n, #order (#ring lr)))
          val homRing : GroebnerCtx.ring = {
            spec = extSpec,
            order = GroebnerCtx.MatrixOrder (Vector.fromList (degRow :: tRow :: locRows))
          }

          fun homogenizeTerms (terms : ('a * MPoly.mono) list) : 'a GroebnerCtx.poly =
            let
              val maxD = List.foldl (fn ((_, m), acc) => Int.max (acc, monoDeg m)) 0 terms
              val hTerms =
                List.map (fn (c, m) =>
                  let val pad = maxD - monoDeg m in
                    (c, Vector.tabulate (n + 2, fn i => if i <= n then Vector.sub (m, i) else pad))
                  end) terms
            in
              GroebnerCtx.fromTerms rCtx (homRing, hTerms)
            end

          (* t * g for g in i1 *)
          val tGens1 =
            List.map (fn g =>
              let
                val ts = List.map (fn (c, m) =>
                  (c, Vector.tabulate (n + 1, fn i => if i = 0 then 1 else Vector.sub (m, i - 1))))
                  (MPoly.toTerms g)
              in
                homogenizeTerms ts
              end) (#gens i1)

          (* (1 - t) * g = g - t * g for g in i2 *)
          val oneMinusTGens2 =
            List.map (fn g =>
              let
                val ts0 = List.map (fn (c, m) =>
                  (c, Vector.tabulate (n + 1, fn i => if i = 0 then 0 else Vector.sub (m, i - 1))))
                  (MPoly.toTerms g)
                val ts1 = List.map (fn (c, m) =>
                  (#neg rCtx c, Vector.tabulate (n + 1, fn i => if i = 0 then 1 else Vector.sub (m, i - 1))))
                  (MPoly.toTerms g)
              in
                homogenizeTerms (ts0 @ ts1)
              end) (#gens i2)

          val f4Opts : F4.options = {
            strategy = F4.Homogeneous,
            useModularQ = false,
            verifyModular = false,
            interReduce = true
          }
        in
          case F4.groebner bdg f4Opts fctx (homRing, tGens1 @ oneMinusTGens2) of
            MathError.Undetermined {reason, ...} =>
              MathError.Undetermined {reason = reason, partial = []}
          | MathError.Decided {basis, ...} =>
              let
                (* Dehomogenize (s = 1) and keep only polynomials free of t *)
                val elimPolys =
                  List.mapPartial (fn p =>
                    let
                      val ts = GroebnerCtx.toTerms p
                      val hasT = List.exists (fn (_, m) => Vector.sub (m, 0) > 0) ts
                    in
                      if hasT then NONE
                      else
                        let
                          val projTerms =
                            List.map (fn (c, m) =>
                              (c, Vector.tabulate (n, fn i => Vector.sub (m, i + 1)))) ts
                          val mp = MPoly.fromTerms rCtx (sp, projTerms)
                        in
                          if MPoly.isZero mp then NONE else SOME mp
                        end
                    end) basis
              in
                MathError.Decided (ideal (lr, elimPolys))
              end
        end
    end

  fun colon (bdg : budget) (i1 : 'a local_ideal, i2 : 'a local_ideal)
        : ('a local_ideal, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = requireSameLocalRing ("colon", #lr i1, #lr i2)
      val lr = #lr i1
      val fctx = #fctx lr
      val rCtx = #ring fctx
      val sp = spec lr
    in
      case #gens i2 of
        [] => MathError.Decided (ideal (lr, [MPoly.const rCtx (sp, #one rCtx)]))
      | g0 :: restG =>
          let
            fun colonSingle (g : 'a MPoly.mpoly)
                  : ('a local_ideal, 'a GroebnerCtx.poly list) MathError.decision =
              if MPoly.isZero g then
                MathError.Decided (ideal (lr, [MPoly.const rCtx (sp, #one rCtx)]))
              else
                case intersect bdg (i1, ideal (lr, [g])) of
                  MathError.Undetermined u => MathError.Undetermined u
                | MathError.Decided interId =>
                    let
                      (* For each h in I cap <g>, let d = gcd(h, g) in K[x].
                         Then h' = h / d generates (h/g) in K[x]_m up to the unit g/d! *)
                      val quotGens =
                        List.mapPartial (fn h =>
                          if MPoly.isZero h then NONE
                          else
                            let
                              val d = MPoly.gcdField fctx (h, g)
                            in
                              case MPoly.exactDivField fctx (h, d) of
                                SOME q => if MPoly.isZero q then NONE else SOME q
                              | NONE => SOME h
                            end) (#gens interId)
                    in
                      MathError.Decided (ideal (lr, quotGens))
                    end
            fun intersectAll ([], acc) = MathError.Decided acc
              | intersectAll (g :: gs, acc) =
                  (case colonSingle g of
                     MathError.Undetermined u => MathError.Undetermined u
                   | MathError.Decided ci =>
                       (case intersect bdg (acc, ci) of
                          MathError.Undetermined u => MathError.Undetermined u
                        | MathError.Decided nextAcc => intersectAll (gs, nextAcc)))
          in
            case colonSingle g0 of
              MathError.Undetermined u => MathError.Undetermined u
            | MathError.Decided c0 => intersectAll (restG, c0)
          end
    end

  (* ---- Singularity Invariants: Dimension, Multiplicity, Tangent Cone, Milnor & Tjurina ---- *)

  fun localDimension (bdg : budget) (id : 'a local_ideal)
        : (int, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val n = Vector.length (#vars (spec (#lr id)))
    in
      case standardBasis bdg id of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided (_, sb) =>
          if sbIsUnit sb then MathError.Decided ~1
          else
            let
              val lms = List.mapPartial GroebnerCtx.leadMono sb
              val hs = HilbertGb.monomialHilbertSeries (n, lms)
            in
              MathError.Decided (#denominatorExp hs)
            end
    end

  (* Degree-compatible local standard basis (NegGrevLex / ds) required for Samuel multiplicity & tangent cone *)
  fun standardBasisDs (bdg : budget) (id : 'a local_ideal)
        : ('a GroebnerCtx.poly list, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val lr = #lr id
    in
      case #order (#ring lr) of
        GroebnerCtx.NegGrevLex =>
          (case standardBasis bdg id of
             MathError.Undetermined u => MathError.Undetermined u
           | MathError.Decided (_, sb) => MathError.Decided sb)
      | _ =>
          let val rDs : GroebnerCtx.ring = {spec = spec lr, order = GroebnerCtx.NegGrevLex} in
            computeStandardBasisInOrder bdg (#fctx lr) (rDs, #gens id)
          end
    end

  fun localMultiplicity (bdg : budget) (id : 'a local_ideal)
        : (IntInf.int, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val n = Vector.length (#vars (spec (#lr id)))
    in
      case standardBasisDs bdg id of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided sb =>
          if sbIsUnit sb then MathError.Decided zeroI
          else
            let
              val lms = List.mapPartial GroebnerCtx.leadMono sb
              val hs = HilbertGb.monomialHilbertSeries (n, lms)
            in
              MathError.Decided (IntPoly.eval (#numerator hs, oneI))
            end
    end

  fun lowestDegForm (rCtx : 'a RingCtx.ring_ctx) (sp : MPoly.ring_spec, p : 'a GroebnerCtx.poly)
        : 'a MPoly.mpoly =
    case GroebnerCtx.toTerms p of
      [] => MPoly.zero sp
    | (t0 as (_, m0)) :: rest =>
        let
          val d0 = monoDeg m0
          fun scan ([], _, acc) = List.rev acc
            | scan ((t as (_, m)) :: ts, bestD, acc) =
                let val dm = monoDeg m in
                  if dm < bestD then scan (ts, dm, [t])
                  else if dm = bestD then scan (ts, bestD, t :: acc)
                  else scan (ts, bestD, acc)
                end
          val minTerms = scan (rest, d0, [t0])
        in
          MPoly.fromTerms rCtx (sp, minTerms)
        end

  fun tangentCone (bdg : budget) (id : 'a local_ideal)
        : ('a MPoly.mpoly list, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val lr = #lr id
      val rCtx = #ring (#fctx lr)
      val sp = spec lr
    in
      case standardBasisDs bdg id of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided sb =>
          if sbIsUnit sb then MathError.Decided [MPoly.const rCtx (sp, #one rCtx)]
          else
            let
              val inForms =
                List.filter (fn p => not (MPoly.isZero p))
                  (List.map (fn g => lowestDegForm rCtx (sp, g)) sb)
            in
              MathError.Decided inForms
            end
    end

  fun jacobianIdeal (lr : 'a local_ring, f : 'a MPoly.mpoly) : 'a local_ideal =
    let
      val sp = spec lr
      val () =
        if equalSpec (MPoly.spec f, sp) then ()
        else MathError.raiseError (MathError.RingMismatch, "LocalPoly.jacobianIdeal",
               "polynomial spec does not match local ring")
      val rCtx = #ring (#fctx lr)
      val n = Vector.length (#vars sp)
      val partials = List.tabulate (n, fn i => MPoly.deriv rCtx (f, i))
    in
      ideal (lr, partials)
    end

  fun localVdim (bdg : budget) (id : 'a local_ideal)
        : (int option, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val n = Vector.length (#vars (spec (#lr id)))
    in
      case standardBasis bdg id of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided (_, sb) =>
          if sbIsUnit sb then MathError.Decided (SOME 0)
          else
            let
              val lms = List.mapPartial GroebnerCtx.leadMono sb
              val hs = HilbertGb.monomialHilbertSeries (n, lms)
            in
              if #denominatorExp hs > 0 then MathError.Decided NONE
              else MathError.Decided (SOME (IntInf.toInt (IntPoly.eval (#numerator hs, oneI))))
            end
    end

  fun milnorNumber (bdg : budget) (lr : 'a local_ring, f : 'a MPoly.mpoly)
        : (int option, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val jId = jacobianIdeal (lr, f)
    in
      localVdim bdg jId
    end

  fun tjurinaNumber (bdg : budget) (lr : 'a local_ring, f : 'a MPoly.mpoly)
        : (int option, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val jId = jacobianIdeal (lr, f)
      val tjId = ideal (lr, f :: #gens jId)
    in
      localVdim bdg tjId
    end

  fun vanishesAtOrigin (lr : 'a local_ring, f : 'a MPoly.mpoly) : bool =
    let
      val rCtx = #ring (#fctx lr)
      val n = Vector.length (#vars (spec lr))
      val zeros = Vector.tabulate (n, fn _ => #zero rCtx)
    in
      #isZero rCtx (MPoly.eval rCtx (f, zeros))
    end

  fun isIsolatedSingularity (bdg : budget) (lr : 'a local_ring, f : 'a MPoly.mpoly) : bool =
    let
      val () =
        if equalSpec (MPoly.spec f, spec lr) then ()
        else MathError.raiseError (MathError.RingMismatch, "LocalPoly.isIsolatedSingularity",
               "polynomial spec does not match local ring")
    in
      if MPoly.isZero f orelse not (vanishesAtOrigin (lr, f)) then false
      else
        case milnorNumber bdg (lr, f) of
          MathError.Decided (SOME mu) => mu >= 1
        | MathError.Decided NONE => false
        | MathError.Undetermined {reason, ...} =>
            MathError.raiseError (MathError.Budget, "LocalPoly.isIsolatedSingularity", reason)
    end
end
