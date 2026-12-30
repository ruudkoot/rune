(* Split, twisted, extended, and non-reduced crystallographic root data
   (`H107`) with explicit isogeny lattices, fundamental groups, duality, and
   `MathMap` morphisms.

   Supports adjoint, simply connected, and arbitrary custom intermediate
   sublattice isogenies, twisted diagram automorphisms (`2A_n`, `2D_n`, `3D_4`,
   `2E_6`, `2B_2`, `2G_2`, `2F_4`), toral extensions (`GL_n`), non-reduced
   `BC_n` root data, exact `AbelianGroup.t` fundamental/isogeny/coisogeny
   groups via `IntMat.snf`, and isomorphism/isogeny decision procedures.

   Implements: ROOT_DATUM where type cartan_t = Cartan.t and type cartan_name = Cartan.cartan_name and type root_sys = RootSys.t *)
structure RootDatum :>
  ROOT_DATUM
    where type cartan_t = Cartan.t
    and type cartan_name = Cartan.cartan_name
    and type root_sys = RootSys.t =
struct
  structure E = MathError
  structure Q = Rational
  structure MM = MathMap
  structure AG = AbelianGroup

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
  type cartan_name = Cartan.cartan_name
  type root_sys = RootSys.t

  datatype isogeny_type =
      Adjoint
    | SC
    | CustomIsogeny of IntMat.t

  datatype twist_spec =
      Split
    | Twisted of {order : int, perm : Perm.t}

  type t = {
    rank : int,
    dim : int,
    cartan : Cartan.t,
    cartanName : Cartan.cartan_name,
    rootSys : RootSys.t,
    simpleRoots : IntMat.t,    (* r x d *)
    simpleCoroots : IntMat.t,  (* r x d *)
    roots : IntInf.int vector vector,
    coroots : IntInf.int vector vector,
    isog : isogeny_type,
    twist : twist_spec,
    reduced : bool
  }

  type datum_hom = {
    domain : t,
    codomain : t,
    weightMap : (IntInf.int vector, IntInf.int vector) MathMap.hom,
    coweightMap : (IntInf.int vector, IntInf.int vector) MathMap.hom,
    matrix : IntMat.t,
    isIsogeny : bool
  }

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  val zm1 : IntInf.int = IntInf.fromInt ~1
  fun zi (n : int) : IntInf.int = IntInf.fromInt n

  (* ---- Integer vector / matrix helpers ---- *)

  fun intRowMulMat (v : IntInf.int vector, m : IntMat.t) : IntInf.int vector =
    let
      val r = IntMat.rows m
      val c = IntMat.cols m
    in
      Vector.tabulate (c, fn j =>
        let
          fun lp i acc =
            if i >= r then acc
            else lp (i + 1) (IntInf.+ (acc, IntInf.* (Vector.sub (v, i), IntMat.sub (m, i, j))))
        in
          lp 0 z0
        end)
    end

  fun ratVecToIntOpt (v : Q.t vector) : IntInf.int vector option =
    let
      val n = Vector.length v
      fun lp i acc =
        if i >= n then SOME (Vector.fromList (List.rev acc))
        else
          let val q = Vector.sub (v, i)
          in if Q.isInt q then lp (i + 1) (Q.num q :: acc) else NONE
          end
    in
      lp 0 []
    end

  fun ratMatToIntOpt (m : RatMat.t) : IntMat.t option =
    let
      val r = RatMat.rows m
      val c = RatMat.cols m
      fun checkRow i acc =
        if i >= r then SOME (IntMat.fromRows (Vector.fromList (List.rev acc)))
        else
          let
            fun checkCol j rowAcc =
              if j >= c then SOME (Vector.fromList (List.rev rowAcc))
              else
                let val q = RatMat.sub (m, i, j)
                in if Q.isInt q then checkCol (j + 1) (Q.num q :: rowAcc) else NONE
                end
          in
            case checkCol 0 [] of
              NONE => NONE
            | SOME row => checkRow (i + 1) (row :: acc)
          end
    in
      checkRow 0 []
    end

  fun padColsRight (m : IntMat.t, extra : int) : IntMat.t =
    if extra = 0 then m
    else
      let
        val r = IntMat.rows m
        val c = IntMat.cols m
      in
        IntMat.tabulate (r, c + extra, fn (i, j) =>
          if j < c then IntMat.sub (m, i, j) else z0)
      end

  fun permMatrix (p : Perm.t) : IntMat.t =
    let
      val n = Perm.degree p
    in
      IntMat.tabulate (n, n, fn (i, j) =>
        if Perm.apply (p, i + 1) = j + 1 then z1 else z0)
    end

  (* ---- Canonical twist permutations for standard twisted Cartan types ---- *)

  fun canonicalComponentTwist (cp : Cartan.component) : int list =
    let
      val r = if #family cp = Cartan.T then 0 else #rank cp
      val tw = #twist cp
    in
      if tw = 1 then List.tabulate (r, fn i => i + 1)
      else
        case (#family cp, r, tw) of
          (Cartan.A, n, 2) => List.tabulate (n, fn i => n - i)
        | (Cartan.D, n, 2) =>
            List.tabulate (n, fn i =>
              if i = n - 2 then n else if i = n - 1 then n - 1 else i + 1)
        | (Cartan.D, 4, 3) => [3, 2, 4, 1] (* cycle (1 3 4), fixes 2 *)
        | (Cartan.E, 6, 2) => [6, 2, 5, 4, 3, 1] (* (1 6)(3 5), fixes 2, 4 *)
        | (Cartan.B, 2, 2) => [2, 1]
        | (Cartan.G, 2, 2) => [2, 1]
        | (Cartan.F, 4, 2) => [4, 3, 2, 1] (* (1 4)(2 3) *)
        | _ => E.raiseError (E.Domain, "RootDatum.twisted", "unsupported twisted Cartan component")
    end

  fun canonicalNameTwist (cs : Cartan.cartan_name) : twist_spec =
    let
      fun build ([], _, acc) = List.rev acc
        | build (cp :: rest, off, acc) =
            let
              val imgs = canonicalComponentTwist cp
              val shifted = List.map (fn x => x + off) imgs
            in
              build (rest, off + List.length imgs, List.revAppend (shifted, acc))
            end
      val allImgs = build (cs, 0, [])
      val p = Perm.fromImages (Vector.fromList allImgs)
      val ord = IntInf.toInt (Perm.order p)
    in
      if ord = 1 then Split
      else Twisted {order = ord, perm = p}
    end

  fun untwistComponent (cp : Cartan.component) : Cartan.component =
    {
      family = #family cp,
      rank = #rank cp,
      twist = 1,
      isAffine = #isAffine cp,
      dihedralOrder = #dihedralOrder cp
    }

  fun validateTwist (oper : string, cmat : IntMat.t, simpleR : IntMat.t, simpleCR : IntMat.t, twist : twist_spec) : unit =
    case twist of
      Split => ()
    | Twisted {order, perm} =>
        let
          val r = IntMat.rows cmat
          val () =
            if (order <> 2 andalso order <> 3) then
              E.raiseError (E.Domain, oper, "twist order must be 2 or 3")
            else if Perm.degree perm <> r then
              E.raiseError (E.Domain, oper, "twist permutation degree does not match rank")
            else if Perm.order perm <> zi order then
              E.raiseError (E.Domain, oper, "twist permutation order does not match declared twist order")
            else ()
          fun preservesC () =
            let
              fun row i =
                if i >= r then true
                else
                  let
                    val pi = Perm.apply (perm, i + 1) - 1
                    fun col j =
                      if j >= r then true
                      else
                        let val pj = Perm.apply (perm, j + 1) - 1
                        in IntMat.sub (cmat, pi, pj) = IntMat.sub (cmat, i, j) andalso col (j + 1)
                        end
                  in
                    col 0 andalso row (i + 1)
                  end
            in
              row 0
            end
          fun transposesC () =
            order = 2 andalso
            let
              fun row i =
                if i >= r then true
                else
                  let
                    val pi = Perm.apply (perm, i + 1) - 1
                    fun col j =
                      if j >= r then true
                      else
                        let val pj = Perm.apply (perm, j + 1) - 1
                        in IntMat.sub (cmat, pi, pj) = IntMat.sub (cmat, j, i) andalso col (j + 1)
                        end
                  in
                    col 0 andalso row (i + 1)
                  end
            in
              row 0
            end
          val isOrdinary = preservesC ()
          val isVeryTwisted = (not isOrdinary) andalso transposesC ()
          val () =
            if not isOrdinary andalso not isVeryTwisted then
              E.raiseError (E.Domain, oper, "twist permutation does not preserve Cartan structure")
            else ()
          (* For ordinary twists on semisimple data, verify the isogeny lattice X is tau-stable *)
          val () =
            if isOrdinary andalso r > 0 andalso r = IntMat.cols simpleR then
              let
                val aRat = RatMat.fromIntMat simpleR
                val pRat = RatMat.fromIntMat (permMatrix perm)
                val aInv = valOf (RatMat.invOpt aRat)
                val act = RatMat.mul (RatMat.mul (aInv, pRat), aRat)
              in
                case ratMatToIntOpt act of
                  SOME _ => ()
                | NONE => E.raiseError (E.Domain, oper, "twist automorphism does not preserve the isogeny lattice")
              end
            else
              let val _ = simpleCR in () end
        in
          ()
        end

  (* ---- Core datum assembly ---- *)

  fun extractIntRoots (rs : RootSys.t) : IntInf.int vector vector * IntInf.int vector vector =
    let
      val rVec = RootSys.roots rs
      val crVec = RootSys.coroots rs
      fun convVec (v, label) =
        case ratVecToIntOpt v of
          SOME iv => iv
        | NONE => E.raiseError (E.Domain, "RootDatum", label ^ " coordinate is not integral")
    in
      (Vector.map (fn v => convVec (v, "root")) rVec,
       Vector.map (fn v => convVec (v, "coroot")) crVec)
    end

  fun inferIsogeny (r : int, d : int, simpleR : IntMat.t, simpleCR : IntMat.t, reduced : bool) : isogeny_type =
    if r = 0 orelse not reduced then Adjoint
    else
      let
        val fg = AG.fromRelations (r, IntMat.toRows (IntMat.transpose simpleCR))
        val ig = AG.fromRelations (d, IntMat.toRows simpleR)
        val isSC = List.null (AG.invariants (#group fg))
        val isAdj = List.null (AG.invariants (#group ig))
      in
        if isAdj then Adjoint
        else if isSC then SC
        else if r = d then CustomIsogeny (IntMat.transpose simpleCR)
        else CustomIsogeny simpleCR
      end

  fun buildDatum
        (bdg : budget,
         c : Cartan.t,
         cName : Cartan.cartan_name,
         simpleR : IntMat.t,
         simpleCR : IntMat.t,
         isog : isogeny_type,
         twist : twist_spec,
         reduced : bool) : t =
    let
      val r = IntMat.rows simpleR
      val d = IntMat.cols simpleR
      val cmat = Cartan.cartanMatrix c
      val () = validateTwist ("RootDatum", cmat, simpleR, simpleCR, twist)
      val rs =
        if not reduced then
          let
            val rs0 = RootSys.fromCartan bdg c
          in
            rs0
          end
        else if r = 0 then
          RootSys.fromCartan bdg (Cartan.fromName [])
        else
          RootSys.fromRootsAndCoroots bdg {
            simpleRoots = RatMat.fromIntMat simpleR,
            simpleCoroots = RatMat.fromIntMat simpleCR
          }
      val (intRoots, intCoroots) =
        if r = 0 then (Vector.fromList [], Vector.fromList [])
        else if not reduced andalso d > r then
          (* Pad BC_n roots/coroots with trailing zeros for toral coordinates *)
          let
            val (rs0, crs0) = extractIntRoots rs
            val pad = fn v => Vector.tabulate (d, fn j => if j < r then Vector.sub (v, j) else z0)
          in
            (Vector.map pad rs0, Vector.map pad crs0)
          end
        else extractIntRoots rs
    in
      {
        rank = r,
        dim = d,
        cartan = c,
        cartanName = cName,
        rootSys = rs,
        simpleRoots = simpleR,
        simpleCoroots = simpleCR,
        roots = intRoots,
        coroots = intCoroots,
        isog = isog,
        twist = twist,
        reduced = reduced
      }
    end

  fun matricesForIsogeny (oper : string, cmat : IntMat.t, isog : isogeny_type, reduced : bool) : IntMat.t * IntMat.t * isogeny_type =
    let
      val r = IntMat.rows cmat
    in
      if r = 0 then (IntMat.zero (0, 0), IntMat.zero (0, 0), isog)
      else if not reduced then
        (* Non-reduced BC_n has unique integral lattice Q = P = Z^n *)
        (IntMat.identity r, IntMat.transpose cmat, isog)
      else
        case isog of
          Adjoint => (IntMat.identity r, IntMat.transpose cmat, Adjoint)
        | SC => (cmat, IntMat.identity r, SC)
        | CustomIsogeny m =>
            let
              val () =
                if IntMat.rows m <> r orelse IntMat.cols m <> r then
                  E.raiseError (E.DimensionMismatch, oper, "CustomIsogeny matrix must be rank x rank")
                else ()
              val mRat = RatMat.fromIntMat m
              val mInv =
                case RatMat.invOpt mRat of
                  SOME inv => inv
                | NONE => E.raiseError (E.Domain, oper, "CustomIsogeny matrix is singular")
              val aRat = RatMat.mul (RatMat.fromIntMat cmat, mInv)
              val aInt =
                case ratMatToIntOpt aRat of
                  SOME im => im
                | NONE => E.raiseError (E.Domain, oper, "CustomIsogeny lattice does not contain the root lattice Q")
            in
              (aInt, IntMat.transpose m, CustomIsogeny m)
            end
    end

  (* ---- Public constructors and transforms ---- *)

  fun toral (d : int) : t =
    if d < 0 then E.raiseError (E.Domain, "RootDatum.toral", "toral dimension must be >= 0")
    else
      let
        val cname = [{family = Cartan.T, rank = d, twist = 1, isAffine = false, dihedralOrder = NONE}]
        val c = Cartan.fromName cname
        val rs = RootSys.fromCartan LieBudget.default (Cartan.fromName [])
      in
        {
          rank = 0,
          dim = d,
          cartan = c,
          cartanName = cname,
          rootSys = rs,
          simpleRoots = IntMat.zero (0, d),
          simpleCoroots = IntMat.zero (0, d),
          roots = Vector.fromList [],
          coroots = Vector.fromList [],
          isog = Adjoint,
          twist = Split,
          reduced = true
        }
      end

  fun extended (bdg : budget) (rd : t, toralDim : int) : t =
    if toralDim < 0 then E.raiseError (E.Domain, "RootDatum.extended", "toral dimension must be >= 0")
    else if toralDim = 0 then rd
    else
      let
        val a' = padColsRight (#simpleRoots rd, toralDim)
        val b' = padColsRight (#simpleCoroots rd, toralDim)
        val tComp = {family = Cartan.T, rank = toralDim, twist = 1, isAffine = false, dihedralOrder = NONE}
        val cName' =
          if #rank rd = 0 then [{family = Cartan.T, rank = #dim rd + toralDim, twist = 1, isAffine = false, dihedralOrder = NONE}]
          else #cartanName rd @ [tComp]
      in
        buildDatum (bdg, #cartan rd, cName', a', b', #isog rd, #twist rd, #reduced rd)
      end

  fun fromCartan (bdg : budget) (c : cartan_t, isog : isogeny_type) : t =
    if not (Cartan.isFinite c) orelse not (Cartan.isCrystallographic c) then
      E.raiseError (E.Domain, "RootDatum.fromCartan", "root datum requires a finite crystallographic Cartan type")
    else
      let
        val cs = Cartan.name c
        val toralDim =
          List.foldl (fn (cp, acc) => if #family cp = Cartan.T then acc + #rank cp else acc) 0 cs
        val reduced = Cartan.isReduced c
        val r = Cartan.rank c
        val cmat = Cartan.cartanMatrix c
        val (a0, b0, isog') = matricesForIsogeny ("RootDatum.fromCartan", cmat, isog, reduced)
        val a = padColsRight (a0, toralDim)
        val b = padColsRight (b0, toralDim)
        val twist = canonicalNameTwist cs
      in
        if r = 0 then toral toralDim
        else buildDatum (bdg, c, cs, a, b, isog', twist, reduced)
      end

  fun fromName (bdg : budget) (text : string, isog : isogeny_type) : t =
    let
      val cs = Cartan.parseName text
      val c = Cartan.fromName cs
    in
      fromCartan bdg (c, isog)
    end

  fun fromCartanMatrix (bdg : budget) (mat : IntMat.t, isog : isogeny_type) : t =
    fromCartan bdg (Cartan.fromCartanMatrix mat, isog)

  fun fromRootsAndCoroots (bdg : budget) ({simpleRoots, simpleCoroots} : {simpleRoots : IntMat.t, simpleCoroots : IntMat.t}) : t =
    let
      val r1 = IntMat.rows simpleRoots
      val d1 = IntMat.cols simpleRoots
      val r2 = IntMat.rows simpleCoroots
      val d2 = IntMat.cols simpleCoroots
      val () =
        if r1 <> r2 orelse d1 <> d2 then
          E.raiseError (E.DimensionMismatch, "RootDatum.fromRootsAndCoroots", "simpleRoots and simpleCoroots dimensions differ")
        else if r1 > d1 then
          E.raiseError (E.Domain, "RootDatum.fromRootsAndCoroots", "rank exceeds ambient dimension")
        else ()
    in
      if r1 = 0 then toral d1
      else
        let
          val cmat = IntMat.mul (simpleRoots, IntMat.transpose simpleCoroots)
          val c = Cartan.fromCartanMatrix cmat
          val () =
            if not (Cartan.isFinite c) then
              E.raiseError (E.Domain, "RootDatum.fromRootsAndCoroots", "pairing does not define a finite Cartan matrix")
            else ()
          val toralDim = d1 - r1
          val cName =
            if toralDim = 0 then Cartan.name c
            else Cartan.name c @ [{family = Cartan.T, rank = toralDim, twist = 1, isAffine = false, dihedralOrder = NONE}]
          val isog = inferIsogeny (r1, d1, simpleRoots, simpleCoroots, true)
        in
          buildDatum (bdg, c, cName, simpleRoots, simpleCoroots, isog, Split, true)
        end
    end

  fun twisted (bdg : budget) (text : string, isog : isogeny_type, twist : twist_spec) : t =
    let
      val cs0 = Cartan.parseName text
      val csUntwisted = List.map untwistComponent cs0
      val c = Cartan.fromName csUntwisted
      val () =
        if not (Cartan.isFinite c) orelse not (Cartan.isCrystallographic c) then
          E.raiseError (E.Domain, "RootDatum.twisted", "twisted root datum requires finite crystallographic type")
        else ()
      val toralDim =
        List.foldl (fn (cp, acc) => if #family cp = Cartan.T then acc + #rank cp else acc) 0 cs0
      val reduced = Cartan.isReduced c
      val cmat = Cartan.cartanMatrix c
      val (a0, b0, isog') = matricesForIsogeny ("RootDatum.twisted", cmat, isog, reduced)
      val a = padColsRight (a0, toralDim)
      val b = padColsRight (b0, toralDim)
      val cNameFinal =
        case twist of
          Split => csUntwisted
        | Twisted {order, ...} =>
            (case csUntwisted of
               [cp] =>
                 [{family = #family cp, rank = #rank cp, twist = order,
                   isAffine = false, dihedralOrder = #dihedralOrder cp}]
             | _ => cs0)
    in
      buildDatum (bdg, c, cNameFinal, a, b, isog', twist, reduced)
    end

  fun nonReducedBC (bdg : budget) (n : int, isog : isogeny_type) : t =
    if n < 1 then E.raiseError (E.Domain, "RootDatum.nonReducedBC", "BC_n requires n >= 1")
    else
      let
        val cname = [{family = Cartan.BC, rank = n, twist = 1, isAffine = false, dihedralOrder = NONE}]
        val c = Cartan.fromName cname
        val cmat = Cartan.cartanMatrix c
        val a = IntMat.identity n
        val b = IntMat.transpose cmat
      in
        buildDatum (bdg, c, cname, a, b, isog, Split, false)
      end

  fun directSum (rd1 : t, rd2 : t) : t =
    let
      val a = IntMat.directSum [#simpleRoots rd1, #simpleRoots rd2]
      val b = IntMat.directSum [#simpleCoroots rd1, #simpleCoroots rd2]
      val c = Cartan.directSum (#cartan rd1, #cartan rd2)
      val cName = #cartanName rd1 @ #cartanName rd2
      val reduced = #reduced rd1 andalso #reduced rd2
      val twist =
        case (#twist rd1, #twist rd2) of
          (Split, Split) => Split
        | _ =>
            let
              val r1 = #rank rd1
              val r2 = #rank rd2
              val p1 = case #twist rd1 of Split => Perm.identity r1 | Twisted {perm, ...} => perm
              val p2 = case #twist rd2 of Split => Perm.identity r2 | Twisted {perm, ...} => perm
              val imgs = Vector.tabulate (r1 + r2, fn i =>
                if i < r1 then Perm.apply (p1, i + 1)
                else r1 + Perm.apply (p2, i - r1 + 1))
              val p = Perm.fromImages imgs
              val ord = IntInf.toInt (Perm.order p)
            in
              if ord = 1 then Split else Twisted {order = ord, perm = p}
            end
      val isog =
        case (#isog rd1, #isog rd2) of
          (Adjoint, Adjoint) => Adjoint
        | (SC, SC) => SC
        | _ => inferIsogeny (#rank rd1 + #rank rd2, #dim rd1 + #dim rd2, a, b, reduced)
      val bdg = {
        math = MathBudget.default,
        maxLieDim = 100000,
        maxRoots = Int.max (4096, RootSys.numRoots (#rootSys rd1) + RootSys.numRoots (#rootSys rd2) + 16),
        maxWeylOrder = 200000,
        maxPbwDegree = 64,
        maxWeightDim = 100000,
        maxKlLength = 64,
        maxKmHeight = 128
      }
    in
      if #rank rd1 + #rank rd2 = 0 then toral (#dim rd1 + #dim rd2)
      else buildDatum (bdg, c, cName, a, b, isog, twist, reduced)
    end

  fun dual (rd : t) : t =
    if #rank rd = 0 then rd
    else if not (#reduced rd) then rd
    else
      let
        val cDual = Cartan.dual (#cartan rd)
        val cNameDual =
          List.map (fn cp =>
            case #family cp of
              Cartan.B => {family = Cartan.C, rank = #rank cp, twist = #twist cp, isAffine = false, dihedralOrder = NONE}
            | Cartan.C => {family = Cartan.B, rank = #rank cp, twist = #twist cp, isAffine = false, dihedralOrder = NONE}
            | _ => cp) (#cartanName rd)
        val isogDual =
          case #isog rd of
            Adjoint => SC
          | SC => Adjoint
          | CustomIsogeny _ => inferIsogeny (#rank rd, #dim rd, #simpleCoroots rd, #simpleRoots rd, true)
        val bdg = {
          math = MathBudget.default,
          maxLieDim = 100000,
          maxRoots = Int.max (4096, RootSys.numRoots (#rootSys rd) + 16),
          maxWeylOrder = 200000,
          maxPbwDegree = 64,
          maxWeightDim = 100000,
          maxKlLength = 64,
          maxKmHeight = 128
        }
      in
        buildDatum (bdg, cDual, cNameDual, #simpleCoroots rd, #simpleRoots rd, isogDual, #twist rd, true)
      end

  fun toAdjoint (rd : t) : t =
    if #rank rd = 0 then rd
    else
      let
        val r = #rank rd
        val toralDim = #dim rd - r
        val cmat = Cartan.cartanMatrix (#cartan rd)
        val a = padColsRight (IntMat.identity r, toralDim)
        val b = padColsRight (IntMat.transpose cmat, toralDim)
        val bdg = {
          math = MathBudget.default,
          maxLieDim = 100000,
          maxRoots = Int.max (4096, RootSys.numRoots (#rootSys rd) + 16),
          maxWeylOrder = 200000,
          maxPbwDegree = 64,
          maxWeightDim = 100000,
          maxKlLength = 64,
          maxKmHeight = 128
        }
      in
        buildDatum (bdg, #cartan rd, #cartanName rd, a, b, Adjoint, #twist rd, #reduced rd)
      end

  fun toSimplyConnected (rd : t) : t =
    if #rank rd = 0 orelse not (#reduced rd) then rd
    else
      let
        val r = #rank rd
        val toralDim = #dim rd - r
        val cmat = Cartan.cartanMatrix (#cartan rd)
        val a = padColsRight (cmat, toralDim)
        val b = padColsRight (IntMat.identity r, toralDim)
        val bdg = {
          math = MathBudget.default,
          maxLieDim = 100000,
          maxRoots = Int.max (4096, RootSys.numRoots (#rootSys rd) + 16),
          maxWeylOrder = 200000,
          maxPbwDegree = 64,
          maxWeightDim = 100000,
          maxKlLength = 64,
          maxKmHeight = 128
        }
      in
        buildDatum (bdg, #cartan rd, #cartanName rd, a, b, SC, #twist rd, true)
      end

  fun subDatum (bdg : budget) (rd : t, rootIndices : int list) : t =
    if List.null rootIndices then toral (#dim rd)
    else
      let
        val subRs = RootSys.subSystem bdg (#rootSys rd, rootIndices)
      in
        if RootSys.rank subRs = 0 then toral (#dim rd)
        else
          let
            val srInt =
              case ratMatToIntOpt (RootSys.simpleRoots subRs) of
                SOME m => padColsRight (m, #dim rd - IntMat.cols m)
              | NONE => E.raiseError (E.Domain, "RootDatum.subDatum", "subsystem roots are not integral")
            val scrInt =
              case ratMatToIntOpt (RootSys.simpleCoroots subRs) of
                SOME m => padColsRight (m, #dim rd - IntMat.cols m)
              | NONE => E.raiseError (E.Domain, "RootDatum.subDatum", "subsystem coroots are not integral")
          in
            fromRootsAndCoroots bdg {simpleRoots = srInt, simpleCoroots = scrInt}
          end
      end

  (* ---- Inspection, lattices, fundamental/isogeny/coisogeny groups ---- *)

  fun rank (rd : t) : int = #rank rd
  fun dimension (rd : t) : int = #dim rd
  fun toralRank (rd : t) : int = #dim rd - #rank rd
  fun cartan (rd : t) : cartan_t = #cartan rd
  fun cartanName (rd : t) : cartan_name = #cartanName rd
  fun cartanMatrix (rd : t) : IntMat.t =
    if #rank rd = 0 then IntMat.zero (0, 0)
    else Cartan.cartanMatrix (#cartan rd)
  fun rootSystem (rd : t) : root_sys = #rootSys rd
  fun isogenyType (rd : t) : isogeny_type = #isog rd

  fun fundamentalGroup (rd : t) : AG.t =
    if #rank rd = 0 orelse not (#reduced rd) then
      AG.fromInvariants (0, [])
    else
      #group (AG.fromRelations (#rank rd, IntMat.toRows (IntMat.transpose (#simpleCoroots rd))))

  fun isogenyGroup (rd : t) : AG.t =
    if #dim rd = 0 then AG.fromInvariants (0, [])
    else if #rank rd = 0 then AG.freeAbelian (#dim rd)
    else #group (AG.fromRelations (#dim rd, IntMat.toRows (#simpleRoots rd)))

  fun coisogenyGroup (rd : t) : AG.t =
    if #dim rd = 0 then AG.fromInvariants (0, [])
    else if #rank rd = 0 then AG.freeAbelian (#dim rd)
    else if not (#reduced rd) then
      (* In BC_n, Z*Phi^v = Z^r inside Z^d *)
      AG.freeAbelian (#dim rd - #rank rd)
    else #group (AG.fromRelations (#dim rd, IntMat.toRows (#simpleCoroots rd)))

  fun isAdjoint (rd : t) : bool =
    List.null (AG.invariants (isogenyGroup rd))

  fun isSimplyConnected (rd : t) : bool =
    List.null (AG.invariants (fundamentalGroup rd))

  fun isSemisimple (rd : t) : bool = #rank rd = #dim rd
  fun isIrreducible (rd : t) : bool = #rank rd > 0 andalso Cartan.isIrreducible (#cartan rd)
  fun isReduced (rd : t) : bool = #reduced rd
  fun isSplit (rd : t) : bool = case #twist rd of Split => true | Twisted _ => false
  fun isTwisted (rd : t) : bool = not (isSplit rd)
  fun twistSpec (rd : t) : twist_spec = #twist rd
  fun twistOrder (rd : t) : int = case #twist rd of Split => 1 | Twisted {order, ...} => order

  fun twistedOrbits (rd : t) : int list list =
    let
      val r = #rank rd
    in
      case #twist rd of
        Split => List.tabulate (r, fn i => [i + 1])
      | Twisted {perm, ...} =>
          let
            val cycs = List.map (ListSort.sort Int.compare) (Perm.cycles perm)
          in
            ListSort.sort (fn (a, b) => Int.compare (List.hd a, List.hd b)) cycs
          end
    end

  fun twistedRank (rd : t) : int = List.length (twistedOrbits rd)

  fun simpleRoots (rd : t) : IntMat.t = #simpleRoots rd
  fun simpleCoroots (rd : t) : IntMat.t = #simpleCoroots rd
  fun numPosRoots (rd : t) : int = RootSys.numPosRoots (#rootSys rd)
  fun numRoots (rd : t) : int = RootSys.numRoots (#rootSys rd)
  fun roots (rd : t) : IntInf.int vector vector = #roots rd
  fun coroots (rd : t) : IntInf.int vector vector = #coroots rd

  fun lieConstantN (rd : t, i : int, j : int) : IntInf.int =
    RootSys.lieConstantN (#rootSys rd, i, j)

  fun chevalleySign (rd : t, i : int, j : int) : int =
    RootSys.extraspecialSign (#rootSys rd, i, j)

  (* ---- Morphisms, isomorphisms, and isogenies (`MathMap`) ---- *)

  fun buildHomUnchecked (src : t, dst : t, mat : IntMat.t, isIsog : bool) : datum_hom =
    let
      val d1 = #dim src
      val d2 = #dim dst
      val matT = IntMat.transpose mat
      val matRat = RatMat.fromIntMat mat
      val matTRat = RatMat.fromIntMat matT
      val rankMat = IntMat.rank mat
      val detOpt = if d1 = d2 then SOME (IntMat.det mat) else NONE
      val isInj = SOME (rankMat = d1)
      val isSurj =
        if d1 = d2 then SOME (case detOpt of SOME dt => IntInf.abs dt = z1 | NONE => false)
        else NONE
      fun preWeight (y : IntInf.int vector) : IntInf.int vector option =
        if Vector.length y <> d2 then NONE
        else if d1 = 0 then
          if Vector.foldl (fn (v, ok) => ok andalso v = z0) true y then SOME (Vector.fromList [])
          else NONE
        else
          let
            val yMat = RatMat.fromRows (Vector.fromList [Vector.map Q.fromIntInf y])
          in
            case RatMat.inverseImage (matRat, yMat) of
              NONE => NONE
            | SOME sol => ratVecToIntOpt (Vector.sub (RatMat.toRows sol, 0))
          end
      fun preCoweight (x : IntInf.int vector) : IntInf.int vector option =
        if Vector.length x <> d1 then NONE
        else if d2 = 0 then
          if Vector.foldl (fn (v, ok) => ok andalso v = z0) true x then SOME (Vector.fromList [])
          else NONE
        else
          let
            val xMat = RatMat.fromRows (Vector.fromList [Vector.map Q.fromIntInf x])
          in
            case RatMat.inverseImage (matTRat, xMat) of
              NONE => NONE
            | SOME sol => ratVecToIntOpt (Vector.sub (RatMat.toRows sol, 0))
          end
      val wMap = MM.totalMap {
        domainName = "X(" ^ Cartan.formatName (#cartanName src) ^ ")",
        codomainName = "X(" ^ Cartan.formatName (#cartanName dst) ^ ")",
        apply = fn x =>
          if Vector.length x <> d1 then
            E.raiseError (E.DimensionMismatch, "RootDatum.weightMap", "vector dimension mismatch")
          else intRowMulMat (x, mat),
        preimageOpt = SOME preWeight
      }
      val cwMap = MM.totalMap {
        domainName = "Y(" ^ Cartan.formatName (#cartanName dst) ^ ")",
        codomainName = "Y(" ^ Cartan.formatName (#cartanName src) ^ ")",
        apply = fn y =>
          if Vector.length y <> d2 then
            E.raiseError (E.DimensionMismatch, "RootDatum.coweightMap", "vector dimension mismatch")
          else intRowMulMat (y, matT),
        preimageOpt = SOME preCoweight
      }
      val wHom = MM.makeHom {
        kind = MM.GroupHom,
        map = wMap,
        isInjectiveOpt = isInj,
        isSurjectiveOpt = isSurj,
        kernelGensOpt = NONE,
        imageGensOpt = NONE
      }
      val cwHom = MM.makeHom {
        kind = MM.GroupHom,
        map = cwMap,
        isInjectiveOpt = SOME (rankMat = d2),
        isSurjectiveOpt = isSurj,
        kernelGensOpt = NONE,
        imageGensOpt = NONE
      }
    in
      {
        domain = src,
        codomain = dst,
        weightMap = wHom,
        coweightMap = cwHom,
        matrix = mat,
        isIsogeny = isIsog
      }
    end

  fun findRootIndex (rd : t, v : IntInf.int vector) : int option =
    let
      val rs = #roots rd
      val n = Vector.length rs
      fun lp i =
        if i >= n then NONE
        else if Vector.sub (rs, i) = v then SOME i
        else lp (i + 1)
    in
      lp 0
    end

  fun homFromMatrix (src : t, dst : t, mat : IntMat.t) : datum_hom =
    let
      val d1 = #dim src
      val d2 = #dim dst
      val () =
        if IntMat.rows mat <> d1 orelse IntMat.cols mat <> d2 then
          E.raiseError (E.DimensionMismatch, "RootDatum.homFromMatrix", "matrix dimensions do not match root data")
        else ()
      val matT = IntMat.transpose mat
      val r1 = #rank src
      val n1 = Vector.length (#roots src)
      (* Verify every root of src maps to a root of dst with dual coroot pulling back *)
      fun checkAll i =
        if i >= n1 then true
        else
          let
            val a = Vector.sub (#roots src, i)
            val av = Vector.sub (#coroots src, i)
            val img = intRowMulMat (a, mat)
          in
            case findRootIndex (dst, img) of
              NONE => false
            | SOME j =>
                let val bv = Vector.sub (#coroots dst, j)
                in intRowMulMat (bv, matT) = av andalso checkAll (i + 1)
                end
          end
      val () =
        if not (checkAll 0) then
          E.raiseError (E.Domain, "RootDatum.homFromMatrix", "matrix does not preserve roots and coroots")
        else ()
      val isIsog =
        d1 = d2 andalso r1 = #rank dst andalso n1 = Vector.length (#roots dst)
        andalso (d1 = 0 orelse IntMat.det mat <> z0)
    in
      buildHomUnchecked (src, dst, mat, isIsog)
    end

  fun identityHom (rd : t) : datum_hom =
    buildHomUnchecked (rd, rd, IntMat.identity (#dim rd), true)

  fun sameDatum (a : t, b : t) : bool =
    #rank a = #rank b
    andalso #dim a = #dim b
    andalso #reduced a = #reduced b
    andalso #simpleRoots a = #simpleRoots b
    andalso #simpleCoroots a = #simpleCoroots b
    andalso #twist a = #twist b

  fun composeHom (h1 : datum_hom, h2 : datum_hom) : datum_hom =
    if not (sameDatum (#codomain h1, #domain h2)) then
      E.raiseError (E.Domain, "RootDatum.composeHom", "codomain of first morphism differs from domain of second")
    else
      let
        val m = IntMat.mul (#matrix h1, #matrix h2)
      in
        buildHomUnchecked (#domain h1, #codomain h2, m, #isIsogeny h1 andalso #isIsogeny h2)
      end

  (* Find all diagram isomorphisms pi : {0..r-1} -> {0..r-1} with C1[i,j] = C2[pi(i), pi(j)] *)
  fun cartanIsomorphisms (c1 : IntMat.t, c2 : IntMat.t) : Perm.t list =
    let
      val r = IntMat.rows c1
    in
      if r <> IntMat.rows c2 then []
      else if r = 0 then [Perm.identity 0]
      else
        let
          fun vSig (mat, i) =
            let
              val pairs =
                List.tabulate (r, fn j =>
                  (IntInf.toInt (IntMat.sub (mat, i, j)),
                   IntInf.toInt (IntMat.sub (mat, j, i))))
              fun cmpP ((a1, b1), (a2, b2)) =
                case Int.compare (a1, a2) of EQUAL => Int.compare (b1, b2) | ord => ord
            in
              ListSort.sort cmpP pairs
            end
          val s1 = Vector.tabulate (r, fn i => vSig (c1, i))
          val s2 = Vector.tabulate (r, fn i => vSig (c2, i))
          fun search (pos, assigned, used, acc) =
            if pos >= r then
              Perm.fromImages (Vector.fromList (List.map (fn x => x + 1) (List.rev assigned))) :: acc
            else
              let
                val aVec = Vector.fromList (List.rev assigned)
                val targetSig = Vector.sub (s1, pos)
                fun fits cand =
                  not (Vector.sub (used, cand))
                  andalso Vector.sub (s2, cand) = targetSig
                  andalso
                    let
                      fun chk k =
                        if k >= pos then true
                        else
                          let val prevImg = Vector.sub (aVec, k)
                          in
                            IntMat.sub (c2, prevImg, cand) = IntMat.sub (c1, k, pos)
                            andalso IntMat.sub (c2, cand, prevImg) = IntMat.sub (c1, pos, k)
                            andalso chk (k + 1)
                          end
                    in
                      chk 0
                    end
                fun tryCand (cand, curAcc) =
                  if cand >= r then curAcc
                  else if fits cand then
                    let
                      val used' = Vector.tabulate (r, fn k => k = cand orelse Vector.sub (used, k))
                    in
                      tryCand (cand + 1, search (pos + 1, cand :: assigned, used', curAcc))
                    end
                  else tryCand (cand + 1, curAcc)
              in
                tryCand (0, acc)
              end
        in
          List.rev (search (0, [], Vector.tabulate (r, fn _ => false), []))
        end
    end

  fun twistCompatible (rd1 : t, rd2 : t, pi : Perm.t) : bool =
    case (#twist rd1, #twist rd2) of
      (Split, Split) => true
    | (Twisted {order = o1, perm = t1}, Twisted {order = o2, perm = t2}) =>
        o1 = o2 andalso Perm.compose (t1, pi) = Perm.compose (pi, t2)
    | _ => false

  fun solveIsomorphismForPi (rd1 : t, rd2 : t, pi : Perm.t, requireUnimodular : bool) : IntMat.t option =
    let
      val r = #rank rd1
      val d = #dim rd1
      val a1 = #simpleRoots rd1
      val b1 = #simpleCoroots rd1
      val a2 = #simpleRoots rd2
      val b2 = #simpleCoroots rd2
      val pMat = permMatrix pi
      val pa2 = IntMat.mul (pMat, a2)
    in
      if r = 0 then
        SOME (IntMat.identity d)
      else if r = d then
        let
          val mRat = RatMat.mul (valOf (RatMat.invOpt (RatMat.fromIntMat a1)), RatMat.fromIntMat pa2)
        in
          if requireUnimodular then
            (case ratMatToIntOpt mRat of
               SOME m => if IntInf.abs (IntMat.det m) = z1 then SOME m else NONE
             | NONE => NONE)
          else
            (case ratMatToIntOpt mRat of
               SOME m => if IntMat.det m <> z0 then SOME m else NONE
             | NONE =>
                 let val (mInt, _) = RatMat.clearDenom mRat
                 in if IntMat.det mInt <> z0 then SOME mInt else NONE
                 end)
        end
      else
        (* Non-semisimple case d > r: extend A1 with ker(B1^T), A2 with ker(B2^T) *)
        let
          val k1 = IntMat.kerInt (IntMat.transpose b1)
          val k2 = IntMat.kerInt (IntMat.transpose b2)
          val m1 = IntMat.fromRows (Vector.concat [IntMat.toRows a1, IntMat.toRows k1])
          val m2 = IntMat.fromRows (Vector.concat [IntMat.toRows pa2, IntMat.toRows k2])
          val mRat = RatMat.mul (valOf (RatMat.invOpt (RatMat.fromIntMat m1)), RatMat.fromIntMat m2)
        in
          if requireUnimodular then
            (case ratMatToIntOpt mRat of
               SOME m => if IntInf.abs (IntMat.det m) = z1 then SOME m else NONE
             | NONE => NONE)
          else
            (case ratMatToIntOpt mRat of
               SOME m => if IntMat.det m <> z0 then SOME m else NONE
             | NONE =>
                 let val (mInt, _) = RatMat.clearDenom mRat
                 in if IntMat.det mInt <> z0 then SOME mInt else NONE
                 end)
        end
    end

  fun isIsomorphic (rd1 : t, rd2 : t) : datum_hom option =
    if #rank rd1 <> #rank rd2 orelse #dim rd1 <> #dim rd2
       orelse #reduced rd1 <> #reduced rd2 orelse twistOrder rd1 <> twistOrder rd2 then
      NONE
    else if #rank rd1 = 0 then
      SOME (buildHomUnchecked (rd1, rd2, IntMat.identity (#dim rd1), true))
    else
      let
        val isos = cartanIsomorphisms (cartanMatrix rd1, cartanMatrix rd2)
        fun tryPis [] = NONE
          | tryPis (pi :: rest) =
              if not (twistCompatible (rd1, rd2, pi)) then tryPis rest
              else
                case solveIsomorphismForPi (rd1, rd2, pi, true) of
                  SOME m => SOME (buildHomUnchecked (rd1, rd2, m, true))
                | NONE => tryPis rest
      in
        tryPis isos
      end

  fun isIsogenous (rd1 : t, rd2 : t) : datum_hom option =
    if #rank rd1 <> #rank rd2 orelse #dim rd1 <> #dim rd2
       orelse #reduced rd1 <> #reduced rd2 orelse twistOrder rd1 <> twistOrder rd2 then
      NONE
    else if #rank rd1 = 0 then
      SOME (buildHomUnchecked (rd1, rd2, IntMat.identity (#dim rd1), true))
    else
      let
        val isos = cartanIsomorphisms (cartanMatrix rd1, cartanMatrix rd2)
        fun tryPis [] = NONE
          | tryPis (pi :: rest) =
              if not (twistCompatible (rd1, rd2, pi)) then tryPis rest
              else
                case solveIsomorphismForPi (rd1, rd2, pi, false) of
                  SOME m => SOME (buildHomUnchecked (rd1, rd2, m, true))
                | NONE => tryPis rest
      in
        tryPis isos
      end
end
