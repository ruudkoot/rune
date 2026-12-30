(* Quotient engines for finitely presented groups (`H80`): exact abelianization,
   Havas-Newman `p`-quotient (`pQuotient`), Nickel nilpotent quotient
   (`nilpotentQuotient`), Plesken-Bruckner / Niemeyer soluble quotient
   (`solubleQuotient`), and exact epimorphism searches (`gQuotients`,
   `simpleQuotients`).

   Zero hidden `ref` caches, 100% pure SML '97, global right-action convention.

   Implements: FP_QUOTIENTS
     where type fp_group = FpGroup.t
       and type word = FreeGroup.word
       and type pc_group = PcGroup.t
       and type pc_elt = PcGroup.elt
       and type gpc_group = GpcGroup.t
       and type gpc_elt = GpcGroup.elt
       and type perm_group = PermGroup.t *)
structure FpQuotients :>
  FP_QUOTIENTS
    where type fp_group = FpGroup.t
      and type word = FreeGroup.word
      and type pc_group = PcGroup.t
      and type pc_elt = PcGroup.elt
      and type gpc_group = GpcGroup.t
      and type gpc_elt = GpcGroup.elt
      and type perm_group = PermGroup.t =
struct
  structure E = MathError
  structure MM = MathMap
  structure FG = FreeGroup
  structure AG = AbelianGroup
  structure PG = PermGroup
  structure PS = PermSubgroups
  structure PB = PermBacktrack
  structure PC = PcGroup
  structure PCC = PcCollector
  structure GPC = GpcGroup
  structure AS = AlmostSimple

  type budget = {
    math : MathBudget.t,
    maxCosets : int,
    maxBacktrackNodes : int,
    maxRewriteRules : int,
    maxFsaStates : int,
    maxSubgroups : int,
    maxCompTreeDepth : int
  }

  type fp_group = FpGroup.t
  type word = FG.word
  type pc_group = PC.t
  type pc_elt = PC.elt
  type gpc_group = GPC.t
  type gpc_elt = GPC.elt
  type perm_group = PG.t

  type pq_opts = {
    prime : IntInf.int,
    pClass : int,
    exponentBound : IntInf.int option
  }

  type pq_result = {
    quot : pc_group,
    hom : (word, pc_elt) MM.hom,
    pClass : int,
    classRanks : int list
  }

  type nq_result = {
    quot : gpc_group,
    hom : (word, gpc_elt) MM.hom,
    nilpClass : int
  }

  type sq_opts = {
    orderBound : IntInf.int option,
    primes : IntInf.int list option
  }

  type gq_result = {
    target : perm_group,
    hom : (word, Perm.t) MM.hom,
    genImages : Perm.t vector
  }

  type simple_quot_result = {
    name : string,
    quot : perm_group,
    hom : (word, Perm.t) MM.hom
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val threeI : IntInf.int = IntInf.fromInt 3

  (* ---- Small utilities ---- *)

  fun modPos (x : IntInf.int, m : IntInf.int) : IntInf.int =
    let val r = IntInf.rem (x, m) in
      if IntInf.< (r, zeroI) then IntInf.+ (r, m) else r
    end

  fun modPosInt (x : int, p : int) : int =
    let val r = x mod p in
      if r < 0 then r + p else r
    end

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    let
      fun go (base, exp, acc) =
        if exp <= 0 then acc
        else if exp mod 2 = 1 then go (IntInf.* (base, base), exp div 2, IntInf.* (acc, base))
        else go (IntInf.* (base, base), exp div 2, acc)
    in
      go (b, e, oneI)
    end

  fun invModInt (a : int, p : int) : int =
    let
      val a0 = modPosInt (a, p)
      val {u, ...} = FactorInt.gcdExt (IntInf.fromInt a0, IntInf.fromInt p)
    in
      IntInf.toInt (modPos (u, IntInf.fromInt p))
    end

  fun invUnimodularIntMat (m : IntMat.t) : IntMat.t =
    let val n = IntMat.rows m in
      if n = 0 then m
      else
        case RatMat.invOpt (RatMat.fromIntMat m) of
          SOME iv =>
            let val (im, den) = RatMat.clearDenom iv in
              if den = oneI then im
              else E.raiseError (E.Domain, "FpQuotients.invUnimodular", "matrix is not unimodular")
            end
        | NONE => E.raiseError (E.Singular, "FpQuotients.invUnimodular", "matrix is singular")
    end

  fun dedupSortIntInf (xs : IntInf.int list) : IntInf.int list =
    let
      fun ins (x, []) = [x]
        | ins (x, y :: ys) =
            (case IntInf.compare (x, y) of
               EQUAL => y :: ys
             | LESS => x :: y :: ys
             | GREATER => y :: ins (x, ys))
    in
      List.foldl ins [] xs
    end

  (* ---- Compact SLP DAG for tracking exact defining words W_m in F_d ---- *)

  datatype slp_instr =
      InId
    | InGen of int               (* 0-based FP generator index i -> x_{i+1} *)
    | InMul of int * int         (* node a * node b *)
    | InInv of int               (* (node a)^-1 *)
    | InPow of int * IntInf.int  (* (node a)^k *)

  (* Local single-slot mutable cell backed by a 1-element Array (used strictly inside
     local function scopes, never in module state or exported types). *)
  type 'a cell = 'a array
  fun mkCell (x : 'a) : 'a cell = Array.array (1, x)
  fun getCell (c : 'a cell) : 'a = Array.sub (c, 0)
  fun setCell (c : 'a cell, x : 'a) : unit = Array.update (c, 0, x)

  (* Local SLP DAG builder *)
  type slp_builder = {
    nodes : slp_instr list cell,
    count : int cell
  }

  fun mkSlpBuilder (init : slp_instr vector) : slp_builder =
    {
      nodes = mkCell (List.rev (Vector.foldr op:: [] init)),
      count = mkCell (Vector.length init)
    }

  fun slpEmit (b : slp_builder, instr : slp_instr) : int =
    let val id = getCell (#count b) in
      setCell (#nodes b, instr :: getCell (#nodes b));
      setCell (#count b, id + 1);
      id
    end

  fun slpFreeze (b : slp_builder) : slp_instr vector =
    Vector.fromList (List.rev (getCell (#nodes b)))

  fun slpMul (b : slp_builder, x : int, y : int) : int =
    slpEmit (b, InMul (x, y))

  fun slpInv (b : slp_builder, x : int) : int =
    slpEmit (b, InInv x)

  fun slpPow (b : slp_builder, x : int, k : IntInf.int) : int =
    if k = zeroI then slpEmit (b, InId)
    else if k = oneI then x
    else if k = IntInf.fromInt ~1 then slpInv (b, x)
    else slpEmit (b, InPow (x, k))

  fun slpProdTerms (b : slp_builder, terms : (int * IntInf.int) list) : int =
    let
      fun go ([], NONE) = slpEmit (b, InId)
        | go ([], SOME acc) = acc
        | go ((nd, e) :: rest, accOpt) =
            if e = zeroI then go (rest, accOpt)
            else
              let val term = slpPow (b, nd, e) in
                case accOpt of
                  NONE => go (rest, SOME term)
                | SOME acc => go (rest, SOME (slpMul (b, acc, term)))
              end
    in
      go (terms, NONE)
    end

  fun slpEvalDag
      (ops : {id : 'a, mul : 'a * 'a -> 'a, inv : 'a -> 'a, pow : 'a * IntInf.int -> 'a})
      (dag : slp_instr vector, genVals : 'a vector) : 'a vector =
    let
      val len = Vector.length dag
      val vals = Array.array (len, #id ops)
      fun go i =
        if i >= len then Array.vector vals
        else
          let
            val v =
              case Vector.sub (dag, i) of
                InId => #id ops
              | InGen g => Vector.sub (genVals, g)
              | InMul (a, b) => #mul ops (Array.sub (vals, a), Array.sub (vals, b))
              | InInv a => #inv ops (Array.sub (vals, a))
              | InPow (a, k) => #pow ops (Array.sub (vals, a), k)
          in
            Array.update (vals, i, v);
            go (i + 1)
          end
    in
      go 0
    end

  (* ---- Dense RREF over F_p (for small/medium int prime p) ---- *)

  (* Returns {rref, pivots, nonPivots, rank} where rows are reduced modulo p. *)
  fun rrefModP (p : int, numCols : int, rows : int vector list)
      : {rref : int vector vector, pivots : int vector, nonPivots : int vector, rank : int} =
    let
      val m = List.length rows
      val mat =
        Array.tabulate (m, fn i =>
          let val r = List.nth (rows, i) in
            Array.tabulate (numCols, fn j => modPosInt (Vector.sub (r, j), p))
          end)
      fun elim (r : int, c : int, pivAcc : int list) =
        if r >= m orelse c >= numCols then (r, List.rev pivAcc)
        else
          let
            fun findPiv i =
              if i >= m then NONE
              else if Array.sub (Array.sub (mat, i), c) <> 0 then SOME i
              else findPiv (i + 1)
          in
            case findPiv r of
              NONE => elim (r, c + 1, pivAcc)
            | SOME pr =>
                let
                  val () =
                    if pr <> r then
                      let val tmp = Array.sub (mat, r) in
                        Array.update (mat, r, Array.sub (mat, pr));
                        Array.update (mat, pr, tmp)
                      end
                    else ()
                  val pRow = Array.sub (mat, r)
                  val invV = invModInt (Array.sub (pRow, c), p)
                  fun scaleJ j =
                    if j >= numCols then ()
                    else
                      (Array.update (pRow, j, modPosInt (Array.sub (pRow, j) * invV, p));
                       scaleJ (j + 1))
                  val () = scaleJ c
                  fun elimAll i =
                    if i >= m then ()
                    else if i = r then elimAll (i + 1)
                    else
                      let
                        val rw = Array.sub (mat, i)
                        val f = Array.sub (rw, c)
                      in
                        if f = 0 then elimAll (i + 1)
                        else
                          let
                            fun subJ j =
                              if j >= numCols then ()
                              else
                                (Array.update (rw, j, modPosInt (Array.sub (rw, j) - f * Array.sub (pRow, j), p));
                                 subJ (j + 1))
                          in
                            subJ c;
                            elimAll (i + 1)
                          end
                      end
                  val () = elimAll 0
                in
                  elim (r + 1, c + 1, c :: pivAcc)
                end
          end
      val (rank, pivList) = elim (0, 0, [])
      val isPiv = Array.array (numCols, false)
      val () = List.app (fn c => Array.update (isPiv, c, true)) pivList
      val nonPivList =
        let
          fun go (c, acc) =
            if c >= numCols then List.rev acc
            else if Array.sub (isPiv, c) then go (c + 1, acc)
            else go (c + 1, c :: acc)
        in
          go (0, [])
        end
      val rrefVec = Vector.tabulate (rank, fn i => Array.vector (Array.sub (mat, i)))
    in
      {
        rref = rrefVec,
        pivots = Vector.fromList pivList,
        nonPivots = Vector.fromList nonPivList,
        rank = rank
      }
    end

  (* Right nullspace {x in F_p^numCols : M * x^T = 0} from RREF!
     Each basis vector corresponds to setting one non-pivot column to 1 and pivot columns to -rref[r, np]. *)
  fun nullspaceModP (p : int, numCols : int, rows : int vector list) : int vector list =
    let
      val {rref, pivots, nonPivots, rank} = rrefModP (p, numCols, rows)
      val nFree = Vector.length nonPivots
    in
      List.tabulate (nFree, fn k =>
        let
          val np = Vector.sub (nonPivots, k)
          val arr = Array.array (numCols, 0)
          val () = Array.update (arr, np, 1)
          fun fill r =
            if r >= rank then ()
            else
              let
                val pc = Vector.sub (pivots, r)
                val v = Vector.sub (Vector.sub (rref, r), np)
              in
                Array.update (arr, pc, modPosInt (~v, p));
                fill (r + 1)
              end
          val () = fill 0
        in
          Array.vector arr
        end)
    end

  (* Substitution matrix S (numCols x nFree) over F_p such that under equations rows * t = 0,
     each variable t_alpha = sum_{k=0}^{nFree-1} S[alpha, k] * z_k (mod p),
     where z_k = t_{nonPivots[k]} are the surviving free variables! *)
  fun quotientSubstitutionModP (p : int, numCols : int, rows : int vector list)
      : {freeCols : int vector, subst : int vector vector} =
    let
      val {rref, pivots, nonPivots, rank} = rrefModP (p, numCols, rows)
      val nFree = Vector.length nonPivots
      val substArr = Array.tabulate (numCols, fn _ => Array.array (nFree, 0))
      val () =
        Vector.appi (fn (k, np) => Array.update (Array.sub (substArr, np), k, 1)) nonPivots
      val () =
        Vector.appi (fn (r, pc) =>
          let val row = Vector.sub (rref, r) in
            Vector.appi (fn (k, np) =>
              Array.update (Array.sub (substArr, pc), k, modPosInt (~(Vector.sub (row, np)), p))) nonPivots
          end) pivots
    in
      {
        freeCols = nonPivots,
        subst = Vector.tabulate (numCols, fn i => Array.vector (Array.sub (substArr, i)))
      }
    end

  (* ---- 1. Exact Abelianization (`abelianQuotient`) ---- *)

  fun wordFromExps (fg : FG.t, exps : IntInf.int vector) : word =
    let
      val n = Vector.length exps
      fun go (i, acc) =
        if i >= n then acc
        else
          let val e = Vector.sub (exps, i) in
            if e = zeroI then go (i + 1, acc)
            else go (i + 1, FG.mul (acc, FG.pow (FG.generator (fg, i + 1), e)))
          end
    in
      go (0, FG.identity fg)
    end

  fun abelianQuotient (g : fp_group) : {quot : AG.t, hom : (word, AG.elt) MM.hom} =
    let
      val fg = FpGroup.freeGroup g
      val n = FpGroup.numGenerators g
      val rels = FpGroup.relators g
      val relRows =
        Vector.fromList
          (List.map (fn r => Vector.tabulate (n, fn j => FG.exponentSum (r, j + 1))) rels)
      val {group = ab, project, lift} = AG.fromRelations (n, relRows)
      fun applyW (w : word) : AG.elt =
        let
          val _ = FG.fromRaw (fg, FG.toRaw w)
          val v = Vector.tabulate (n, fn j => FG.exponentSum (w, j + 1))
        in
          project v
        end
      val genImgs = List.map applyW (FpGroup.generators g)
      val hMap =
        MM.totalMap {
          domainName = FpGroup.toString g,
          codomainName = "AbelianGroup",
          apply = applyW,
          preimageOpt = SOME (fn elt => SOME (wordFromExps (fg, lift elt)))
        }
      val hom =
        MM.makeHom {
          kind = MM.GroupHom,
          map = hMap,
          isInjectiveOpt = NONE,
          isSurjectiveOpt = SOME true,
          kernelGensOpt = NONE,
          imageGensOpt = SOME genImgs
        }
    in
      {quot = ab, hom = hom}
    end

  (* ---- 2. Havas-Newman p-Quotient Algorithm (`pQuotient`) ---- *)

  fun expVecToPcWord (v : int vector) : PCC.word =
    let
      val n = Vector.length v
      fun go (i, acc) =
        if i < 0 then acc
        else
          let val e = Vector.sub (v, i) in
            if e = 0 then go (i - 1, acc)
            else go (i - 1, (i, e) :: acc)
          end
    in
      go (n - 1, [])
    end

  fun makeTrivialPcResult (bdg : budget, g : fp_group) : pq_result =
    let
      val fg = FpGroup.freeGroup g
      val triv = PC.fromPresentation bdg {
        relOrders = Vector.fromList [],
        powers = Vector.fromList [],
        conjugates = []
      }
      val idPc = PC.identity triv
      val genImgs = Vector.tabulate (FpGroup.numGenerators g, fn _ => idPc)
      val hom =
        MM.makeHom {
          kind = MM.GroupHom,
          map = MM.totalMap {
            domainName = FpGroup.toString g,
            codomainName = "PcGroup(order=1)",
            apply = fn w => (ignore (FG.fromRaw (fg, FG.toRaw w)); idPc),
            preimageOpt = SOME (fn _ => SOME (FG.identity fg))
          },
          isInjectiveOpt = NONE,
          isSurjectiveOpt = SOME true,
          kernelGensOpt = NONE,
          imageGensOpt = SOME (Vector.foldr op:: [] genImgs)
        }
    in
      {quot = triv, hom = hom, pClass = 0, classRanks = []}
    end

  fun pQuotient (bdg : budget) (opts : pq_opts) (g : fp_group) : pq_result =
    let
      val pInf = #prime opts
      val maxC = #pClass opts
      val expOpt = #exponentBound opts
      val () =
        if not (Prime.isPrime pInf) then
          E.raiseError (E.NotPrime, "FpQuotients.pQuotient", "prime must be prime: " ^ IntInf.toString pInf)
        else ()
      val () =
        if maxC < 1 then
          E.raiseError (E.Domain, "FpQuotients.pQuotient", "pClass must be >= 1")
        else ()
      val () =
        case expOpt of
          NONE => ()
        | SOME e =>
            if IntInf.<= (e, zeroI) then
              E.raiseError (E.Domain, "FpQuotients.pQuotient", "exponentBound must be positive")
            else ()
      val () =
        if IntInf.> (pInf, IntInf.fromInt 100000) then
          E.raiseError (E.Budget, "FpQuotients.pQuotient", "prime exceeds PC collector int bound")
        else ()
      val p = IntInf.toInt pInf

      (* Extract exact p-part p^expPow of exponentBound if present *)
      val expPowOpt : int option =
        case expOpt of
          NONE => NONE
        | SOME e =>
            let
              fun strip (x, k) =
                if IntInf.rem (x, pInf) = zeroI then strip (IntInf.quot (x, pInf), k + 1)
                else k
            in
              SOME (strip (e, 0))
            end

      val fg = FpGroup.freeGroup g
      val d = FpGroup.numGenerators g
      val rels = FpGroup.relators g
      val maxSteps = #maxIters (#math bdg)
    in
      if d = 0 orelse expPowOpt = SOME 0 then
        makeTrivialPcResult (bdg, g)
      else
        let
          (* ---- Class 1: G / ([G, G] G^p) via RREF over F_p ---- *)
          val relRows1 =
            List.map (fn r =>
              Vector.tabulate (d, fn j => IntInf.toInt (modPos (FG.exponentSum (r, j + 1), pInf)))) rels
          val {freeCols = free1, subst = subst1} = quotientSubstitutionModP (p, d, relRows1)
          val d1 = Vector.length free1
        in
          if d1 = 0 then
            makeTrivialPcResult (bdg, g)
          else
            let
              (* State of consistent weighted class-c p-group presentation *)
              type pq_state = {
                n : int,
                weights : int vector,
                powers : PCC.word vector,                  (* length n *)
                conjs : PCC.word vector vector,            (* conjs[j][i] = a_j^{a_i} for 0 <= i < j < n *)
                genImgs : int vector vector,               (* length d, each is exp vec of length n *)
                dag : slp_instr vector,
                genSlps : int vector,                      (* length n: SLP node in dag for each a_m *)
                classRanksRev : int list,
                curClass : int
              }

              val initDag = Vector.tabulate (d1, fn k => InGen (Vector.sub (free1, k)))
              val initGenSlps = Vector.tabulate (d1, fn k => k)
              val initState : pq_state = {
                n = d1,
                weights = Vector.tabulate (d1, fn _ => 1),
                powers = Vector.tabulate (d1, fn _ => []),
                conjs = Vector.tabulate (d1, fn j => Vector.tabulate (j, fn _ => [(j, 1)])),
                genImgs = subst1,
                dag = initDag,
                genSlps = initGenSlps,
                classRanksRev = [d1],
                curClass = 1
              }

              (* One Havas-Newman covering-group extension step: c -> c + 1 *)
              fun extendStep (st : pq_state) : pq_state option =
                let
                  val n = #n st
                  val nextC = #curClass st + 1
                  val wts = #weights st
                  val pows = #powers st
                  val conjs = #conjs st
                  val gImgs = #genImgs st

                  (* Allocate central F_p-tail indices:
                     1. powTail[j] for every j = 0..n-1
                     2. conjTail[j][i] = SOME idx for 0 <= i < j < n with wts[j] + wts[i] <= nextC
                     3. genTail[i] for every original FP generator i = 0..d-1 *)
                  val powTailArr = Array.array (n, ~1)
                  val conjTailArr = Array.tabulate (n, fn j => Array.array (j, ~1))
                  val genTailArr = Array.array (d, ~1)
                  val slpB = mkSlpBuilder (#dag st)
                  val gSlps = #genSlps st

                  fun wordToSlp (w : PCC.word) : int =
                    slpProdTerms (slpB, List.map (fn (idx, e) => (Vector.sub (gSlps, idx), IntInf.fromInt e)) w)

                  fun expVecToSlp (ev : int vector) : int =
                    wordToSlp (expVecToPcWord ev)

                  val tailSlpsRev : int list cell = mkCell []
                  val numTailsCell = mkCell 0

                  fun allocTail (slpNode : int) : int =
                    let val id = getCell numTailsCell in
                      setCell (tailSlpsRev, slpNode :: getCell tailSlpsRev);
                      setCell (numTailsCell, id + 1);
                      id
                    end

                  (* 1. Power tails: a_j^p = u_j * t => t = u_j^-1 * a_j^p *)
                  val () =
                    let
                      fun go j =
                        if j >= n then ()
                        else
                          let
                            val uSlp = wordToSlp (Vector.sub (pows, j))
                            val lhsSlp = slpPow (slpB, Vector.sub (gSlps, j), pInf)
                            val tSlp = slpMul (slpB, slpInv (slpB, uSlp), lhsSlp)
                            val tid = allocTail tSlp
                          in
                            Array.update (powTailArr, j, tid);
                            go (j + 1)
                          end
                    in
                      go 0
                    end

                  (* 2. Conjugate tails: a_j^{a_i} = v_{j,i} * t => t = v_{j,i}^-1 * a_i^-1 * a_j * a_i *)
                  val () =
                    let
                      fun go (j, i) =
                        if j >= n then ()
                        else if i >= j then go (j + 1, 0)
                        else if Vector.sub (wts, j) + Vector.sub (wts, i) <= nextC then
                          let
                            val vSlp = wordToSlp (Vector.sub (Vector.sub (conjs, j), i))
                            val aiSlp = Vector.sub (gSlps, i)
                            val ajSlp = Vector.sub (gSlps, j)
                            val conjSlp = slpMul (slpB, slpMul (slpB, slpInv (slpB, aiSlp), ajSlp), aiSlp)
                            val tSlp = slpMul (slpB, slpInv (slpB, vSlp), conjSlp)
                            val tid = allocTail tSlp
                          in
                            Array.update (Array.sub (conjTailArr, j), i, tid);
                            go (j, i + 1)
                          end
                        else go (j, i + 1)
                    in
                      go (1, 0)
                    end

                  (* 3. FP generator lift tails: x_i = w_i * t => t = w_i^-1 * x_i *)
                  val () =
                    let
                      fun go i =
                        if i >= d then ()
                        else
                          let
                            val wSlp = expVecToSlp (Vector.sub (gImgs, i))
                            val xSlp = slpEmit (slpB, InGen i)
                            val tSlp = slpMul (slpB, slpInv (slpB, wSlp), xSlp)
                            val tid = allocTail tSlp
                          in
                            Array.update (genTailArr, i, tid);
                            go (i + 1)
                          end
                    in
                      go 0
                    end

                  val numTails = getCell numTailsCell
                  val tailSlps = Vector.fromList (List.rev (getCell tailSlpsRev))
                  val powTail = Array.vector powTailArr
                  val conjTail = Vector.tabulate (n, fn j => Array.vector (Array.sub (conjTailArr, j)))
                  val genTail = Array.vector genTailArr

                  val zeroTail = Vector.tabulate (numTails, fn _ => 0)
                  fun unitTail (idx : int) : int vector =
                    Vector.tabulate (numTails, fn k => if k = idx then 1 else 0)
                  fun addTails (u : int vector, v : int vector) : int vector =
                    Vector.tabulate (numTails, fn k => modPosInt (Vector.sub (u, k) + Vector.sub (v, k), p))
                  fun subTails (u : int vector, v : int vector) : int vector =
                    Vector.tabulate (numTails, fn k => modPosInt (Vector.sub (u, k) - Vector.sub (v, k), p))
                  fun negTail (u : int vector) : int vector =
                    Vector.map (fn x => modPosInt (~x, p)) u
                  fun isZeroTail (u : int vector) : bool =
                    Vector.all (fn x => x = 0) u

                  (* CFTL collector in the central F_p-tail covering group G_c^* *)
                  type ext_elt = int vector * int vector

                  fun collectExt (initEv : int vector option, initT : int vector, w : PCC.word) : ext_elt =
                    let
                      val ev =
                        case initEv of
                          NONE => Array.array (n, 0)
                        | SOME v => Array.tabulate (n, fn i => Vector.sub (v, i))
                      val tl = Array.tabulate (numTails, fn i => Vector.sub (initT, i))

                      fun addTailIdx (tid : int, mult : int) =
                        if tid < 0 orelse mult = 0 then ()
                        else Array.update (tl, tid, modPosInt (Array.sub (tl, tid) + mult, p))

                      fun allZeroAfter gIdx =
                        let
                          fun go j =
                            if j >= n then true
                            else Array.sub (ev, j) = 0 andalso go (j + 1)
                        in
                          go (gIdx + 1)
                        end

                      fun pushTail (gIdx : int, stk : (PCC.word * int) list) : (PCC.word * int) list =
                        let
                          fun go (j, acc) =
                            if j <= gIdx then acc
                            else
                              let val ej = Array.sub (ev, j) in
                                if ej = 0 then go (j - 1, acc)
                                else
                                  let
                                    val () = Array.update (ev, j, 0)
                                    val wjg = Vector.sub (Vector.sub (conjs, j), gIdx)
                                    val tid = Vector.sub (Vector.sub (conjTail, j), gIdx)
                                    val () = addTailIdx (tid, ej)
                                  in
                                    if List.null wjg then go (j - 1, acc)
                                    else go (j - 1, (wjg, ej) :: acc)
                                  end
                              end
                        in
                          go (n - 1, stk)
                        end

                      fun loop (steps : int, stack : (PCC.word * int) list) : ext_elt =
                        if steps > maxSteps then
                          E.raiseError (E.Budget, "FpQuotients.pQuotient", "covering collector exceeded step budget")
                        else
                          case stack of
                            [] => (Array.vector ev, Array.vector tl)
                          | ([], _) :: rest => loop (steps, rest)
                          | (_, 0) :: rest => loop (steps, rest)
                          | (cw, rep) :: rest =>
                              if rep > 1 then loop (steps, (cw, 1) :: (cw, rep - 1) :: rest)
                              else
                                case cw of
                                  [] => loop (steps, rest)
                                | (gIdx, e) :: wRest =>
                                    if e <= 0 then loop (steps, (wRest, 1) :: rest)
                                    else
                                      let
                                        val nextStk = if List.null wRest then rest else (wRest, 1) :: rest
                                        val cur = Array.sub (ev, gIdx)
                                      in
                                        if allZeroAfter gIdx then
                                          let val tot = cur + e in
                                            if tot < p then
                                              (Array.update (ev, gIdx, tot);
                                               loop (steps + 1, nextStk))
                                            else
                                              let
                                                val q = tot div p
                                                val rem = tot mod p
                                                val () = Array.update (ev, gIdx, rem)
                                                val () = addTailIdx (Vector.sub (powTail, gIdx), q)
                                                val pw = Vector.sub (pows, gIdx)
                                                val stk' = if List.null pw then nextStk else (pw, q) :: nextStk
                                              in
                                                loop (steps + 1, stk')
                                              end
                                          end
                                        else
                                          let
                                            val stk1 = if e > 1 then ([(gIdx, e - 1)], 1) :: nextStk else nextStk
                                            val stk2 = pushTail (gIdx, stk1)
                                            val nxt = cur + 1
                                          in
                                            if nxt < p then
                                              (Array.update (ev, gIdx, nxt);
                                               loop (steps + 1, stk2))
                                            else
                                              let
                                                val () = Array.update (ev, gIdx, 0)
                                                val () = addTailIdx (Vector.sub (powTail, gIdx), 1)
                                                val pw = Vector.sub (pows, gIdx)
                                                val stk3 = if List.null pw then stk2 else (pw, 1) :: stk2
                                              in
                                                loop (steps + 1, stk3)
                                              end
                                          end
                                      end
                    in
                      loop (0, if List.null w then [] else [(w, 1)])
                    end

                  val idExt : ext_elt = (Vector.tabulate (n, fn _ => 0), zeroTail)

                  fun extMul ((e1, t1) : ext_elt, (e2, t2) : ext_elt) : ext_elt =
                    collectExt (SOME e1, addTails (t1, t2), expVecToPcWord e2)

                  fun extInv ((e, t) : ext_elt) : ext_elt =
                    let
                      (* Top-down inversion in G_c, then cancel central tail *)
                      fun go (k : int, curE : int vector, acc : PCC.word) : int vector =
                        if k >= n then #1 (collectExt (NONE, zeroTail, acc))
                        else
                          let val ek = Vector.sub (curE, k) in
                            if ek = 0 then go (k + 1, curE, acc)
                            else
                              let
                                val df = p - ek
                                val (nxtE, _) = collectExt (NONE, zeroTail, (k, df) :: expVecToPcWord curE)
                              in
                                go (k + 1, nxtE, (k, df) :: acc)
                              end
                          end
                      val invE = go (0, e, [])
                      val (_, prodT) = collectExt (SOME invE, t, expVecToPcWord e)
                    in
                      (invE, negTail prodT)
                    end

                  fun extPow (x : ext_elt, k : IntInf.int) : ext_elt =
                    let
                      fun go (base, exp, acc) =
                        if exp = zeroI then acc
                        else
                          let
                            val (q, r) = IntInf.quotRem (exp, twoI)
                            val acc' = if r = oneI then extMul (acc, base) else acc
                          in
                            if q = zeroI then acc'
                            else go (extMul (base, base), q, acc')
                          end
                    in
                      if k = zeroI then idExt
                      else if IntInf.< (k, zeroI) then go (extInv x, IntInf.~ k, idExt)
                      else go (x, k, idExt)
                    end

                  fun genExt (i : int) : ext_elt =
                    (Vector.tabulate (n, fn k => if k = i then 1 else 0), zeroTail)

                  fun powRhsExt (j : int) : ext_elt =
                    collectExt (NONE, unitTail (Vector.sub (powTail, j)), Vector.sub (pows, j))

                  val eqnsRev : int vector list cell = mkCell []
                  fun addEqn (v : int vector) =
                    if isZeroTail v then () else setCell (eqnsRev, v :: getCell eqnsRev)

                  (* 1. Newman-Vaughan-Lee consistency equations on G_c^* *)
                  (* 1a. (a_k * a_j) * a_i = a_k * (a_j * a_i) for 0 <= i < j < k < n *)
                  val () =
                    let
                      fun goI i =
                        if i >= n - 2 then ()
                        else
                          let
                            val gi = genExt i
                            fun goJ j =
                              if j >= n - 1 then goI (i + 1)
                              else
                                let
                                  val gj = genExt j
                                  val gji = extMul (gj, gi)
                                  fun goK k =
                                    if k >= n then goJ (j + 1)
                                    else
                                      let
                                        val gk = genExt k
                                        val (_, tlL) = extMul (extMul (gk, gj), gi)
                                        val (_, tlR) = extMul (gk, gji)
                                      in
                                        addEqn (subTails (tlL, tlR));
                                        goK (k + 1)
                                      end
                                in
                                  goK (j + 1)
                                end
                          in
                            goJ (i + 1)
                          end
                    in
                      goI 0
                    end

                  (* 1b. (a_j^p) * a_i = a_j^{p-1} * (a_j * a_i) and
                     1c. a_j * (a_i^p) = (a_j * a_i) * a_i^{p-1} for 0 <= i < j < n *)
                  val () =
                    let
                      val pm1 = IntInf.fromInt (p - 1)
                      fun goI i =
                        if i >= n - 1 then ()
                        else
                          let
                            val gi = genExt i
                            val giP = powRhsExt i
                            val giPm1 = extPow (gi, pm1)
                            fun goJ j =
                              if j >= n then goI (i + 1)
                              else
                                let
                                  val gj = genExt j
                                  val gjP = powRhsExt j
                                  val gjPm1 = extPow (gj, pm1)
                                  val gji = extMul (gj, gi)
                                  val (_, l1) = extMul (gjP, gi)
                                  val (_, r1) = extMul (gjPm1, gji)
                                  val (_, l2) = extMul (gj, giP)
                                  val (_, r2) = extMul (gji, giPm1)
                                in
                                  addEqn (subTails (l1, r1));
                                  addEqn (subTails (l2, r2));
                                  goJ (j + 1)
                                end
                          in
                            goJ (i + 1)
                          end
                    in
                      goI 0
                    end

                  (* 1d. a_i * (a_i^p) = (a_i^p) * a_i for 0 <= i < n *)
                  val () =
                    let
                      fun goI i =
                        if i >= n then ()
                        else
                          let
                            val gi = genExt i
                            val giP = powRhsExt i
                            val (_, l) = extMul (gi, giP)
                            val (_, r) = extMul (giP, gi)
                          in
                            addEqn (subTails (l, r));
                            goI (i + 1)
                          end
                    in
                      goI 0
                    end

                  (* 2. FP generator lifted images & FP relators *)
                  val liftedGens : ext_elt vector =
                    Vector.tabulate (d, fn i => (Vector.sub (gImgs, i), unitTail (Vector.sub (genTail, i))))

                  val liftedInvs : ext_elt vector =
                    Vector.map extInv liftedGens

                  fun evalFpWordExt (w : word) : ext_elt =
                    let
                      val raw = FG.toRaw w
                      val len = Vector.length raw
                      fun go (k, acc) =
                        if k >= len then acc
                        else
                          let
                            val lit = Vector.sub (raw, k)
                            val term =
                              if lit > 0 then Vector.sub (liftedGens, lit - 1)
                              else Vector.sub (liftedInvs, (~lit) - 1)
                          in
                            go (k + 1, extMul (acc, term))
                          end
                    in
                      go (0, idExt)
                    end

                  val () =
                    List.app (fn r =>
                      let val (_, tVec) = evalFpWordExt r in
                        addEqn tVec
                      end) rels

                  (* 3. SLP definition equations: evalDag(W_m) = (a_m, 0) for m = 0..n-1 *)
                  val () =
                    let
                      val dagVals =
                        slpEvalDag
                          {id = idExt, mul = extMul, inv = extInv, pow = extPow}
                          (#dag st, liftedGens)
                    in
                      Vector.appi (fn (_, slpIdx) =>
                        let val (_, tVec) = Vector.sub (dagVals, slpIdx) in
                          addEqn tVec
                        end) gSlps
                    end

                  (* 4. Optional exponentBound p^k enforcement on G_c^* *)
                  val () =
                    case expPowOpt of
                      NONE => ()
                    | SOME expK =>
                        let
                          val eVal = powInf (pInf, expK)
                          val grpOrd = powInf (pInf, n)
                          fun enforceOnEv (ev : int vector) =
                            let val (_, tVec) = extPow ((ev, zeroTail), eVal) in
                              addEqn tVec
                            end
                        in
                          if IntInf.<= (grpOrd, IntInf.fromInt 512) then
                            (* Exact enumeration of all elements of G_c *)
                            let
                              val curArr = Array.array (n, 0)
                              fun enum idx =
                                if idx >= n then enforceOnEv (Array.vector curArr)
                                else
                                  let
                                    fun loopV v =
                                      if v >= p then ()
                                      else (Array.update (curArr, idx, v); enum (idx + 1); loopV (v + 1))
                                  in
                                    loopV 0
                                  end
                            in
                              enum 0
                            end
                          else
                            (* Test all 1-, 2-, and 3-generator combinations + deterministic samples *)
                            let
                              fun mkEv pairs =
                                let val arr = Array.array (n, 0) in
                                  List.app (fn (i, v) => Array.update (arr, i, v)) pairs;
                                  Array.vector arr
                                end
                              fun do1 i =
                                if i >= n then ()
                                else (enforceOnEv (mkEv [(i, 1)]); do1 (i + 1))
                              fun do2 (i, j) =
                                if i >= n then ()
                                else if j >= n then do2 (i + 1, i + 2)
                                else
                                  let
                                    fun loopV v =
                                      if v >= p then ()
                                      else (enforceOnEv (mkEv [(i, 1), (j, v)]); loopV (v + 1))
                                  in
                                    loopV 1;
                                    do2 (i, j + 1)
                                  end
                              fun doRand (k, rng) =
                                if k <= 0 then ()
                                else
                                  let
                                    fun mk (i, r, acc) =
                                      if i >= n then (Vector.fromList (List.rev acc), r)
                                      else
                                        let val (v, r') = Random.int (0, p - 1) r in
                                          mk (i + 1, r', v :: acc)
                                        end
                                    val (ev, rng') = mk (0, rng, [])
                                  in
                                    enforceOnEv ev;
                                    doRand (k - 1, rng')
                                  end
                            in
                              do1 0;
                              do2 (0, 1);
                              doRand (128, Random.fromSeed 0wx517CC1B727220A95)
                            end
                        end

                  (* 5. Solve over F_p and substitute surviving tails! *)
                  val {freeCols, subst} = quotientSubstitutionModP (p, numTails, getCell eqnsRev)
                  val rNew = Vector.length freeCols
                in
                  if rNew = 0 then NONE
                  else
                    let
                      val nNew = n + rNew
                      fun substTailWord (tid : int) : PCC.word =
                        if tid < 0 then []
                        else
                          let
                            val row = Vector.sub (subst, tid)
                            fun go (k, acc) =
                              if k < 0 then acc
                              else
                                let val e = Vector.sub (row, k) in
                                  if e = 0 then go (k - 1, acc)
                                  else go (k - 1, (n + k, e) :: acc)
                                end
                          in
                            go (rNew - 1, [])
                          end
                      val newWeights =
                        Vector.tabulate (nNew, fn i =>
                          if i < n then Vector.sub (wts, i) else nextC)
                      val newPowers =
                        Vector.tabulate (nNew, fn j =>
                          if j < n then Vector.sub (pows, j) @ substTailWord (Vector.sub (powTail, j))
                          else [])
                      val newConjs =
                        Vector.tabulate (nNew, fn j =>
                          Vector.tabulate (j, fn i =>
                            if j < n then
                              Vector.sub (Vector.sub (conjs, j), i)
                              @ substTailWord (Vector.sub (Vector.sub (conjTail, j), i))
                            else [(j, 1)]))
                      val newGenImgs =
                        Vector.tabulate (d, fn i =>
                          let
                            val oldEv = Vector.sub (gImgs, i)
                            val row = Vector.sub (subst, Vector.sub (genTail, i))
                          in
                            Vector.tabulate (nNew, fn k =>
                              if k < n then Vector.sub (oldEv, k)
                              else Vector.sub (row, k - n))
                          end)
                      val newGenSlps =
                        Vector.tabulate (nNew, fn i =>
                          if i < n then Vector.sub (gSlps, i)
                          else Vector.sub (tailSlps, Vector.sub (freeCols, i - n)))
                    in
                      SOME {
                        n = nNew,
                        weights = newWeights,
                        powers = newPowers,
                        conjs = newConjs,
                        genImgs = newGenImgs,
                        dag = slpFreeze slpB,
                        genSlps = newGenSlps,
                        classRanksRev = rNew :: #classRanksRev st,
                        curClass = nextC
                      }
                    end
                end

              fun runClasses (st : pq_state) : pq_state =
                if #curClass st >= maxC then st
                else
                  case extendStep st of
                    NONE => st
                  | SOME st' => runClasses st'

              val finalSt = runClasses initState
              val nF = #n finalSt
              val conjsList =
                let
                  fun go (j, i, acc) =
                    if j >= nF then List.rev acc
                    else if i >= j then go (j + 1, 0, acc)
                    else
                      let val w = Vector.sub (Vector.sub (#conjs finalSt, j), i) in
                        case w of
                          [(g0, 1)] => if g0 = j then go (j, i + 1, acc) else go (j, i + 1, (j, i, w) :: acc)
                        | _ => go (j, i + 1, (j, i, w) :: acc)
                      end
                in
                  go (1, 0, [])
                end
              val pres : PC.presentation = {
                relOrders = Vector.tabulate (nF, fn _ => p),
                powers = #powers finalSt,
                conjugates = conjsList
              }
              val quotPc = PC.fromPresentation bdg pres
              val pcCtx = PC.groupCtx quotPc
              val pcGenImgs = Vector.map (fn ev => PC.fromExponents (quotPc, ev)) (#genImgs finalSt)
              val hom =
                MM.makeHom {
                  kind = MM.GroupHom,
                  map = MM.totalMap {
                    domainName = FpGroup.toString g,
                    codomainName = "PcGroup(order=" ^ IntInf.toString (PC.order quotPc) ^ ")",
                    apply = fn w => FG.evalIn pcCtx (w, pcGenImgs),
                    preimageOpt = NONE
                  },
                  isInjectiveOpt = NONE,
                  isSurjectiveOpt = SOME true,
                  kernelGensOpt = NONE,
                  imageGensOpt = SOME (Vector.foldr op:: [] pcGenImgs)
                }
            in
              {
                quot = quotPc,
                hom = hom,
                pClass = #curClass finalSt,
                classRanks = List.rev (#classRanksRev finalSt)
              }
            end
        end
    end

  (* ---- 3. Nickel Nilpotent Quotient Algorithm (`nilpotentQuotient`) ---- *)

  fun makeTrivialGpcResult (bdg : budget, g : fp_group) : nq_result =
    let
      val fg = FpGroup.freeGroup g
      val triv = GPC.fromPresentation bdg {
        relOrders = Vector.fromList [],
        powers = [],
        conjugates = [],
        invConjugates = []
      }
      val idGpc = GPC.identity triv
      val genImgs = Vector.tabulate (FpGroup.numGenerators g, fn _ => idGpc)
      val hom =
        MM.makeHom {
          kind = MM.GroupHom,
          map = MM.totalMap {
            domainName = FpGroup.toString g,
            codomainName = "GpcGroup(order=1)",
            apply = fn w => (ignore (FG.fromRaw (fg, FG.toRaw w)); idGpc),
            preimageOpt = SOME (fn _ => SOME (FG.identity fg))
          },
          isInjectiveOpt = NONE,
          isSurjectiveOpt = SOME true,
          kernelGensOpt = NONE,
          imageGensOpt = SOME (Vector.foldr op:: [] genImgs)
        }
    in
      {quot = triv, hom = hom, nilpClass = 0}
    end

  fun expVecToGpcWord (v : IntInf.int vector) : GPC.word =
    let
      val n = Vector.length v
      fun go (i, acc) =
        if i < 0 then acc
        else
          let val e = Vector.sub (v, i) in
            if e = zeroI then go (i - 1, acc)
            else go (i - 1, (i, e) :: acc)
          end
    in
      go (n - 1, [])
    end

  fun divModEuc (a : IntInf.int, m : IntInf.int) : IntInf.int * IntInf.int =
    let val (q, r) = IntInf.quotRem (a, m) in
      if IntInf.< (r, zeroI) then (IntInf.- (q, oneI), IntInf.+ (r, m))
      else (q, r)
    end

  fun nilpotentQuotient (bdg : budget) ({nilpClass = maxC} : {nilpClass : int}) (g : fp_group) : nq_result =
    let
      val () =
        if maxC < 0 then
          E.raiseError (E.Domain, "FpQuotients.nilpotentQuotient", "nilpClass must be >= 0")
        else ()
      val fg = FpGroup.freeGroup g
      val d = FpGroup.numGenerators g
      val rels = FpGroup.relators g
    in
      if maxC = 0 orelse d = 0 then
        makeTrivialGpcResult (bdg, g)
      else
        let
          (* ---- Class 1: G / [G, G] via exact IntMat.snfWithTransforms ---- *)
          val (n1, relOrds1, genImgs1, initDag, initGenSlps) =
            if List.null rels then
              let
                val ro = Vector.tabulate (d, fn _ => NONE)
                val gImgs = Vector.tabulate (d, fn i => Vector.tabulate (d, fn j => if i = j then oneI else zeroI))
                val dg = Vector.tabulate (d, fn i => InGen i)
                val gs = Vector.tabulate (d, fn i => i)
              in
                (d, ro, gImgs, dg, gs)
              end
            else
              let
                val relMat =
                  IntMat.fromRows
                    (Vector.fromList
                      (List.map (fn r => Vector.tabulate (d, fn j => FG.exponentSum (r, j + 1))) rels))
                val {v = vMat, d = snfD, ...} = IntMat.snfWithTransforms relMat
                val vInv = invUnimodularIntMat vMat
                val nD = Vector.length snfD
                (* Surviving columns j: snfD[j] <> 1 *)
                fun findSurv (j, acc) =
                  if j >= d then List.rev acc
                  else
                    let val dj = if j < nD then Vector.sub (snfD, j) else zeroI in
                      if dj = oneI then findSurv (j + 1, acc)
                      else if dj = zeroI then findSurv (j + 1, (j, NONE) :: acc)
                      else findSurv (j + 1, (j, SOME dj) :: acc)
                    end
                val surv = findSurv (0, [])
                val nS = List.length surv
                val survVec = Vector.fromList surv
                val ro = Vector.map #2 survVec
                (* x_i = sum_k V[i, j_k] * a_k (mod ro[k]) *)
                val gImgs =
                  Vector.tabulate (d, fn i =>
                    Vector.tabulate (nS, fn k =>
                      let
                        val (jk, rOpt) = Vector.sub (survVec, k)
                        val v = IntMat.sub (vMat, i, jk)
                      in
                        case rOpt of
                          NONE => v
                        | SOME r => modPos (v, r)
                      end))
                (* SLP for a_k = prod_i x_i^{V^-1[j_k, i]} *)
                val slpB = mkSlpBuilder (Vector.fromList [])
                val xNodes = Vector.tabulate (d, fn i => slpEmit (slpB, InGen i))
                val gSlps =
                  Vector.tabulate (nS, fn k =>
                    let
                      val (jk, _) = Vector.sub (survVec, k)
                      val terms = List.tabulate (d, fn i => (Vector.sub (xNodes, i), IntMat.sub (vInv, jk, i)))
                    in
                      slpProdTerms (slpB, terms)
                    end)
              in
                (nS, ro, gImgs, slpFreeze slpB, gSlps)
              end
        in
          if n1 = 0 then
            makeTrivialGpcResult (bdg, g)
          else
            let
              (* State of consistent weighted class-c nilpotent polycyclic quotient *)
              type nq_state = {
                n : int,
                relOrders : IntInf.int option vector,
                weights : int vector,
                powVecs : IntInf.int vector vector,      (* length n; canonical elt in G_{i+1} for a_i^{r_i} *)
                conjVecs : IntInf.int vector vector vector, (* conjVecs[i][k] = a_{i+1+k}^{a_i} in G_{i+1} *)
                genImgs : IntInf.int vector vector,      (* length d *)
                dag : slp_instr vector,
                genSlps : int vector,
                curClass : int
              }

              val id1 = Vector.tabulate (n1, fn _ => zeroI)
              val initState : nq_state = {
                n = n1,
                relOrders = relOrds1,
                weights = Vector.tabulate (n1, fn _ => 1),
                powVecs = Vector.tabulate (n1, fn _ => id1),
                conjVecs = Vector.tabulate (n1, fn i =>
                  Vector.tabulate (n1 - 1 - i, fn k =>
                    Vector.tabulate (n1, fn c => if c = i + 1 + k then oneI else zeroI))),
                genImgs = genImgs1,
                dag = initDag,
                genSlps = initGenSlps,
                curClass = 1
              }

              (* One Nickel central Z-extension step: c -> c + 1 *)
              fun extendStep (st : nq_state) : nq_state option =
                let
                  val n = #n st
                  val nextC = #curClass st + 1
                  val ros = #relOrders st
                  val wts = #weights st
                  val pVecs = #powVecs st
                  val cVecs = #conjVecs st
                  val gImgs = #genImgs st

                  val slpB = mkSlpBuilder (#dag st)
                  val gSlps = #genSlps st

                  fun expVecToSlp (ev : IntInf.int vector) : int =
                    let
                      val terms = List.tabulate (n, fn k => (Vector.sub (gSlps, k), Vector.sub (ev, k)))
                    in
                      slpProdTerms (slpB, terms)
                    end

                  val powTailArr = Array.array (n, ~1)
                  val conjTailArr = Array.tabulate (n, fn i => Array.array (n - 1 - i, ~1))
                  val genTailArr = Array.array (d, ~1)
                  val tailSlpsRev : int list cell = mkCell []
                  val numTailsCell = mkCell 0

                  fun allocTail (slpNode : int) : int =
                    let val id = getCell numTailsCell in
                      setCell (tailSlpsRev, slpNode :: getCell tailSlpsRev);
                      setCell (numTailsCell, id + 1);
                      id
                    end

                  (* 1. Power tails (ONLY for finite relative order SOME r_j) *)
                  val () =
                    let
                      fun go j =
                        if j >= n then ()
                        else
                          (case Vector.sub (ros, j) of
                             NONE => go (j + 1)
                           | SOME rj =>
                               let
                                 val uSlp = expVecToSlp (Vector.sub (pVecs, j))
                                 val lhsSlp = slpPow (slpB, Vector.sub (gSlps, j), rj)
                                 val tSlp = slpMul (slpB, slpInv (slpB, uSlp), lhsSlp)
                               in
                                 Array.update (powTailArr, j, allocTail tSlp);
                                 go (j + 1)
                               end)
                    in
                      go 0
                    end

                  (* 2. Conjugate tails for i < j with wts[j] + wts[i] <= nextC *)
                  val () =
                    let
                      fun go (i, k) =
                        if i >= n - 1 then ()
                        else if k >= n - 1 - i then go (i + 1, 0)
                        else
                          let val j = i + 1 + k in
                            if Vector.sub (wts, j) + Vector.sub (wts, i) <= nextC then
                              let
                                val vSlp = expVecToSlp (Vector.sub (Vector.sub (cVecs, i), k))
                                val aiSlp = Vector.sub (gSlps, i)
                                val ajSlp = Vector.sub (gSlps, j)
                                val conjSlp = slpMul (slpB, slpMul (slpB, slpInv (slpB, aiSlp), ajSlp), aiSlp)
                                val tSlp = slpMul (slpB, slpInv (slpB, vSlp), conjSlp)
                              in
                                Array.update (Array.sub (conjTailArr, i), k, allocTail tSlp);
                                go (i, k + 1)
                              end
                            else go (i, k + 1)
                          end
                    in
                      go (0, 0)
                    end

                  (* 3. FP generator lift tails *)
                  val () =
                    let
                      fun go i =
                        if i >= d then ()
                        else
                          let
                            val wSlp = expVecToSlp (Vector.sub (gImgs, i))
                            val xSlp = slpEmit (slpB, InGen i)
                            val tSlp = slpMul (slpB, slpInv (slpB, wSlp), xSlp)
                          in
                            Array.update (genTailArr, i, allocTail tSlp);
                            go (i + 1)
                          end
                    in
                      go 0
                    end

                  val numTails = getCell numTailsCell
                  val tailSlps = Vector.fromList (List.rev (getCell tailSlpsRev))
                  val powTail = Array.vector powTailArr
                  val conjTail = Vector.tabulate (n, fn i => Array.vector (Array.sub (conjTailArr, i)))
                  val genTail = Array.vector genTailArr

                  (* Central Z^numTails arithmetic *)
                  val zeroBase = Vector.tabulate (n, fn _ => zeroI)
                  val zeroTail = Vector.tabulate (numTails, fn _ => zeroI)
                  fun unitTail (idx : int) : IntInf.int vector =
                    if idx < 0 then zeroTail
                    else Vector.tabulate (numTails, fn k => if k = idx then oneI else zeroI)
                  fun addT (u, v) = Vector.tabulate (numTails, fn k => IntInf.+ (Vector.sub (u, k), Vector.sub (v, k)))
                  fun subT (u, v) = Vector.tabulate (numTails, fn k => IntInf.- (Vector.sub (u, k), Vector.sub (v, k)))
                  fun negT u = Vector.map IntInf.~ u
                  fun isZeroBase v = Vector.all (fn x => x = zeroI) v
                  fun isZeroT v = Vector.all (fn x => x = zeroI) v

                  type zext = IntInf.int vector * IntInf.int vector

                  val idExt : zext = (zeroBase, zeroTail)
                  fun genExt (i : int) : zext =
                    (Vector.tabulate (n, fn k => if k = i then oneI else zeroI), zeroTail)

                  (* Build inductive automorphism-extension collector for N_c^* bottom-up! *)
                  val powExtArr : zext array = Array.array (n, idExt)
                  val powInvExtArr : zext array = Array.array (n, idExt)
                  val phiExtArr : zext vector array =
                    Array.tabulate (n, fn i => Vector.tabulate (n - 1 - i, fn k => genExt (i + 1 + k)))
                  val psiExtArr : zext vector array =
                    Array.tabulate (n, fn i => Vector.tabulate (n - 1 - i, fn k => genExt (i + 1 + k)))
                  val trivArr : bool array = Array.array (n, true)

                  fun zeroHead (v : IntInf.int vector, i : int) : IntInf.int vector =
                    Vector.tabulate (n, fn k => if k <= i then zeroI else Vector.sub (v, k))
                  fun withHead (i : int, e : IntInf.int, tail : IntInf.int vector) : IntInf.int vector =
                    Vector.tabulate (n, fn k => if k = i then e else Vector.sub (tail, k))

                  fun mulFrom (start : int, (a, ta) : zext, (b, tb) : zext) : zext =
                    if start >= n then (a, addT (ta, tb))
                    else if isZeroBase b then (a, addT (ta, tb))
                    else if isZeroBase a then (b, addT (ta, tb))
                    else
                      let
                        val ai = Vector.sub (a, start)
                        val bi = Vector.sub (b, start)
                        val aTail = zeroHead (a, start)
                        val bTail = zeroHead (b, start)
                        val (conjATail, conjT) =
                          if bi = zeroI orelse isZeroBase aTail orelse Array.sub (trivArr, start) then
                            (aTail, zeroTail)
                          else
                            applyPhiPower (start, bi, (aTail, zeroTail))
                        val (tailProd, tailT) = mulFrom (start + 1, (conjATail, conjT), (bTail, zeroTail))
                        val sumI = IntInf.+ (ai, bi)
                        val baseT = addT (addT (ta, tb), tailT)
                      in
                        case Vector.sub (ros, start) of
                          NONE => (withHead (start, sumI, tailProd), baseT)
                        | SOME r =>
                            let
                              val (q, rem) = divModEuc (sumI, r)
                            in
                              if q = zeroI then (withHead (start, rem, tailProd), baseT)
                              else
                                let
                                  val pw =
                                    if IntInf.> (q, zeroI) then
                                      powFrom (start + 1, Array.sub (powExtArr, start), q)
                                    else
                                      powFrom (start + 1, Array.sub (powInvExtArr, start), IntInf.~ q)
                                  val (finTail, finT) = mulFrom (start + 1, pw, (tailProd, zeroTail))
                                in
                                  (withHead (start, rem, finTail), addT (baseT, finT))
                                end
                            end
                      end

                  and invFrom (start : int, (a, ta) : zext) : zext =
                    if start >= n then (a, negT ta)
                    else if isZeroBase a then (a, negT ta)
                    else
                      let
                        val ai = Vector.sub (a, start)
                        val aTail = zeroHead (a, start)
                        val (tInv, tInvT) = invFrom (start + 1, (aTail, zeroTail))
                        val negAi = IntInf.~ ai
                        val (conjTI, conjTIT) =
                          if ai = zeroI orelse isZeroBase tInv orelse Array.sub (trivArr, start) then
                            (tInv, tInvT)
                          else
                            applyPhiPower (start, negAi, (tInv, tInvT))
                      in
                        case Vector.sub (ros, start) of
                          NONE => (withHead (start, negAi, conjTI), subT (conjTIT, ta))
                        | SOME r =>
                            if ai = zeroI then (conjTI, subT (conjTIT, ta))
                            else
                              let
                                val rem = IntInf.- (r, ai)
                                val (finT, finTT) = mulFrom (start + 1, Array.sub (powInvExtArr, start), (conjTI, zeroTail))
                              in
                                (withHead (start, rem, finT), subT (addT (conjTIT, finTT), ta))
                              end
                      end

                  and powFrom (start : int, x : zext, k : IntInf.int) : zext =
                    let
                      fun go (base, exp, acc) =
                        if exp = zeroI then acc
                        else
                          let
                            val (q, rem) = IntInf.quotRem (exp, twoI)
                            val acc' = if rem = oneI then mulFrom (start, acc, base) else acc
                          in
                            if q = zeroI then acc'
                            else go (mulFrom (start, base, base), q, acc')
                          end
                    in
                      if k = zeroI then idExt
                      else if IntInf.< (k, zeroI) then go (invFrom (start, x), IntInf.~ k, idExt)
                      else go (x, k, idExt)
                    end

                  and applyAutoVec (i : int, phi : zext vector, (x, tx) : zext) : zext =
                    let
                      val m = n - 1 - i
                      fun go (k, acc) =
                        if k >= m then acc
                        else
                          let val ek = Vector.sub (x, i + 1 + k) in
                            if ek = zeroI then go (k + 1, acc)
                            else
                              let val term = powFrom (i + 1, Vector.sub (phi, k), ek) in
                                go (k + 1, mulFrom (i + 1, acc, term))
                              end
                          end
                      val (resB, resT) = go (0, idExt)
                    in
                      (resB, addT (resT, tx))
                    end

                  and composeAutoVec (i : int, f : zext vector, g : zext vector) : zext vector =
                    Vector.map (fn x => applyAutoVec (i, g, x)) f

                  and applyPhiPower (i : int, e : IntInf.int, x : zext) : zext =
                    if e = zeroI then x
                    else
                      let
                        val baseAuto =
                          if IntInf.> (e, zeroI) then Array.sub (phiExtArr, i)
                          else Array.sub (psiExtArr, i)
                        val absE = IntInf.abs e
                        fun powA (curA, exp, accOpt) =
                          if exp = zeroI then
                            (case accOpt of NONE => x | SOME a => applyAutoVec (i, a, x))
                          else
                            let
                              val (q, rem) = IntInf.quotRem (exp, twoI)
                              val acc' =
                                if rem = oneI then
                                  (case accOpt of NONE => SOME curA | SOME a => SOME (composeAutoVec (i, a, curA)))
                                else accOpt
                            in
                              if q = zeroI then
                                (case acc' of NONE => x | SOME a => applyAutoVec (i, a, x))
                              else
                                powA (composeAutoVec (i, curA, curA), q, acc')
                            end
                      in
                        powA (baseAuto, absE, NONE)
                      end

                  (* Populate levels i = n - 1 down to 0, computing exact unitriangular inverse psi_i! *)
                  val () =
                    let
                      fun buildLvl i =
                        if i < 0 then ()
                        else
                          let
                            val m = n - 1 - i
                            (* 1. Power relation *)
                            val (pw, pwInv) =
                              case Vector.sub (ros, i) of
                                NONE => (idExt, idExt)
                              | SOME _ =>
                                  let
                                    val v = (Vector.sub (pVecs, i), unitTail (Vector.sub (powTail, i)))
                                    val vi = invFrom (i + 1, v)
                                  in
                                    (v, vi)
                                  end
                            val () = Array.update (powExtArr, i, pw)
                            val () = Array.update (powInvExtArr, i, pwInv)
                            (* 2. Forward conjugate automorphism phi_i *)
                            val phiV =
                              Vector.tabulate (m, fn k =>
                                (Vector.sub (Vector.sub (cVecs, i), k),
                                 unitTail (Vector.sub (Vector.sub (conjTail, i), k))))
                            val () = Array.update (phiExtArr, i, phiV)
                            val isTriv =
                              let
                                fun chk k =
                                  if k >= m then true
                                  else Vector.sub (phiV, k) = genExt (i + 1 + k) andalso chk (k + 1)
                              in
                                chk 0
                              end
                            val () = Array.update (trivArr, i, isTriv)
                            (* 3. Exact bottom-up unitriangular inverse psi_i = phi_i^-1!
                               Since phi_i(a_j) = a_j * c_j * t_j with c_j in G_{j+1}:
                               psi_i(a_j) = a_j * t_j^-1 * psi_i(c_j)^-1! *)
                            val psiV =
                              if isTriv then phiV
                              else
                                let
                                  val out = Array.array (m, idExt)
                                  fun invK k =
                                    if k < 0 then Vector.tabulate (m, fn idx => Array.sub (out, idx))
                                    else
                                      let
                                        val j = i + 1 + k
                                        val (vBase, vTail) = Vector.sub (phiV, k)
                                        val cBase = zeroHead (vBase, j)
                                        (* Apply already-computed psi_i on G_{j+1} to cBase *)
                                        fun evalPsiTail (idx, acc) =
                                          if idx >= m then acc
                                          else
                                            let val e = Vector.sub (cBase, i + 1 + idx) in
                                              if e = zeroI then evalPsiTail (idx + 1, acc)
                                              else
                                                let val term = powFrom (i + 1, Array.sub (out, idx), e) in
                                                  evalPsiTail (idx + 1, mulFrom (i + 1, acc, term))
                                                end
                                            end
                                        val psiC = evalPsiTail (k + 1, idExt)
                                        val psiCInv = invFrom (i + 1, psiC)
                                        val res = mulFrom (i + 1, (Vector.tabulate (n, fn c => if c = j then oneI else zeroI), negT vTail), psiCInv)
                                      in
                                        Array.update (out, k, res);
                                        invK (k - 1)
                                      end
                                in
                                  invK (m - 1)
                                end
                            val () = Array.update (psiExtArr, i, psiV)
                          in
                            buildLvl (i - 1)
                          end
                    in
                      buildLvl (n - 1)
                    end

                  fun extMul (a, b) = mulFrom (0, a, b)
                  fun extInv a = invFrom (0, a)
                  fun extPow (a, k) = powFrom (0, a, k)

                  val eqnsRev : IntInf.int vector list cell = mkCell []
                  fun addEqn (v : IntInf.int vector) =
                    if isZeroT v then () else setCell (eqnsRev, v :: getCell eqnsRev)

                  (* 1. Sims cyclic-extension consistency equations on N_c^*! *)
                  val () =
                    let
                      fun checkLevel i =
                        if i < 0 then ()
                        else
                          let
                            val phi = Array.sub (phiExtArr, i)
                            fun img j = Vector.sub (phi, j - i - 1)
                            (* 1a. phi_i preserves power relations of G_{i+1} *)
                            fun chkPows j =
                              if j >= n then ()
                              else
                                (case Vector.sub (ros, j) of
                                   NONE => chkPows (j + 1)
                                 | SOME rj =>
                                     let
                                       val (_, tlL) = powFrom (i + 1, img j, rj)
                                       val (_, tlR) = applyAutoVec (i, phi, Array.sub (powExtArr, j))
                                     in
                                       addEqn (subT (tlL, tlR));
                                       chkPows (j + 1)
                                     end)
                            (* 1b. phi_i preserves conjugate relations of G_{i+1} *)
                            fun chkConjs (j, k) =
                              if j >= n - 1 then ()
                              else if k >= n then chkConjs (j + 1, j + 2)
                              else
                                let
                                  val ij = img j
                                  val ik = img k
                                  val (_, tlL) = mulFrom (i + 1, mulFrom (i + 1, invFrom (i + 1, ij), ik), ij)
                                  val origConj = Vector.sub (Array.sub (phiExtArr, j), k - j - 1)
                                  val (_, tlR) = applyAutoVec (i, phi, origConj)
                                in
                                  addEqn (subT (tlL, tlR));
                                  chkConjs (j, k + 1)
                                end
                            (* 1c. If relOrders[i] = SOME ri: phi_i(pow[i]) = pow[i] and phi_i^{ri} = inn(pow[i]) *)
                            val () =
                              case Vector.sub (ros, i) of
                                NONE => ()
                              | SOME ri =>
                                  let
                                    val wi = Array.sub (powExtArr, i)
                                    val wiInv = Array.sub (powInvExtArr, i)
                                    val (_, fixL) = applyAutoVec (i, phi, wi)
                                    val (_, fixR) = wi
                                    val () = addEqn (subT (fixL, fixR))
                                    fun chkInner j =
                                      if j >= n then ()
                                      else
                                        let
                                          val gj = genExt j
                                          val (_, tlL) = applyPhiPower (i, ri, gj)
                                          val (_, tlR) = mulFrom (i + 1, mulFrom (i + 1, wiInv, gj), wi)
                                        in
                                          addEqn (subT (tlL, tlR));
                                          chkInner (j + 1)
                                        end
                                  in
                                    chkInner (i + 1)
                                  end
                          in
                            chkPows (i + 1);
                            chkConjs (i + 1, i + 2);
                            checkLevel (i - 1)
                          end
                    in
                      checkLevel (n - 1)
                    end

                  (* 2. FP relator equations in N_c^* *)
                  val liftedGens : zext vector =
                    Vector.tabulate (d, fn i => (Vector.sub (gImgs, i), unitTail (Vector.sub (genTail, i))))
                  val liftedInvs : zext vector = Vector.map extInv liftedGens

                  fun evalFpWordExt (w : word) : zext =
                    let
                      val raw = FG.toRaw w
                      val len = Vector.length raw
                      fun go (k, acc) =
                        if k >= len then acc
                        else
                          let
                            val lit = Vector.sub (raw, k)
                            val term =
                              if lit > 0 then Vector.sub (liftedGens, lit - 1)
                              else Vector.sub (liftedInvs, (~lit) - 1)
                          in
                            go (k + 1, extMul (acc, term))
                          end
                    in
                      go (0, idExt)
                    end

                  val () =
                    List.app (fn r =>
                      let val (_, tVec) = evalFpWordExt r in
                        addEqn tVec
                      end) rels

                  (* 3. SLP definition equations: evalDag(W_m) = (a_m, 0) for m = 0..n-1 *)
                  val () =
                    let
                      val dagVals =
                        slpEvalDag
                          {id = idExt, mul = extMul, inv = extInv, pow = extPow}
                          (#dag st, liftedGens)
                    in
                      Vector.appi (fn (_, slpIdx) =>
                        let val (_, tVec) = Vector.sub (dagVals, slpIdx) in
                          addEqn tVec
                        end) gSlps
                    end

                  (* 4. Solve integer relations over Z via IntMat.snfWithTransforms! *)
                  val eqns = getCell eqnsRev
                  val (vMat, vInv, survCols) =
                    if List.null eqns then
                      let
                        val idM = IntMat.identity numTails
                      in
                        (idM, idM, List.tabulate (numTails, fn j => (j, NONE)))
                      end
                    else
                      let
                        val eqMat = IntMat.fromRows (Vector.fromList eqns)
                        val {v, d = snfD, ...} = IntMat.snfWithTransforms eqMat
                        val vi = invUnimodularIntMat v
                        val nD = Vector.length snfD
                        fun collect (j, acc) =
                          if j >= numTails then List.rev acc
                          else
                            let val dj = if j < nD then Vector.sub (snfD, j) else zeroI in
                              if dj = oneI then collect (j + 1, acc)
                              else if dj = zeroI then collect (j + 1, (j, NONE) :: acc)
                              else collect (j + 1, (j, SOME dj) :: acc)
                            end
                      in
                        (v, vi, collect (0, []))
                      end
                  val rNew = List.length survCols
                in
                  if rNew = 0 then NONE
                  else
                    let
                      val survVec = Vector.fromList survCols
                      val nNew = n + rNew
                      fun substTail (tid : int) : IntInf.int vector =
                        if tid < 0 then Vector.tabulate (rNew, fn _ => zeroI)
                        else
                          Vector.tabulate (rNew, fn k =>
                            let
                              val (jk, rOpt) = Vector.sub (survVec, k)
                              val v = IntMat.sub (vMat, tid, jk)
                            in
                              case rOpt of
                                NONE => v
                              | SOME r => modPos (v, r)
                            end)
                      fun appendVec (base : IntInf.int vector, tail : IntInf.int vector) : IntInf.int vector =
                        Vector.tabulate (nNew, fn idx =>
                          if idx < n then Vector.sub (base, idx)
                          else Vector.sub (tail, idx - n))
                      val newRelOrders =
                        Vector.tabulate (nNew, fn i =>
                          if i < n then Vector.sub (ros, i)
                          else #2 (Vector.sub (survVec, i - n)))
                      val newWeights =
                        Vector.tabulate (nNew, fn i =>
                          if i < n then Vector.sub (wts, i) else nextC)
                      val zeroNew = Vector.tabulate (nNew, fn _ => zeroI)
                      val newPowVecs =
                        Vector.tabulate (nNew, fn i =>
                          if i < n then
                            (case Vector.sub (ros, i) of
                               NONE => zeroNew
                             | SOME _ => appendVec (Vector.sub (pVecs, i), substTail (Vector.sub (powTail, i))))
                          else zeroNew)
                      val newConjVecs =
                        Vector.tabulate (nNew, fn i =>
                          Vector.tabulate (nNew - 1 - i, fn k =>
                            let val j = i + 1 + k in
                              if j < n then
                                appendVec (Vector.sub (Vector.sub (cVecs, i), k),
                                           substTail (Vector.sub (Vector.sub (conjTail, i), k)))
                              else
                                Vector.tabulate (nNew, fn c => if c = j then oneI else zeroI)
                            end))
                      val newGenImgs =
                        Vector.tabulate (d, fn i =>
                          appendVec (Vector.sub (gImgs, i), substTail (Vector.sub (genTail, i))))
                      (* Build SLPs for each surviving new generator using rows of V^-1! *)
                      val newTailSlps =
                        Vector.tabulate (rNew, fn k =>
                          let
                            val (jk, _) = Vector.sub (survVec, k)
                            val terms =
                              List.tabulate (numTails, fn alpha =>
                                (Vector.sub (tailSlps, alpha), IntMat.sub (vInv, jk, alpha)))
                          in
                            slpProdTerms (slpB, terms)
                          end)
                      val newGenSlps =
                        Vector.tabulate (nNew, fn i =>
                          if i < n then Vector.sub (gSlps, i)
                          else Vector.sub (newTailSlps, i - n))
                    in
                      SOME {
                        n = nNew,
                        relOrders = newRelOrders,
                        weights = newWeights,
                        powVecs = newPowVecs,
                        conjVecs = newConjVecs,
                        genImgs = newGenImgs,
                        dag = slpFreeze slpB,
                        genSlps = newGenSlps,
                        curClass = nextC
                      }
                    end
                end

              fun runClasses (st : nq_state) : nq_state =
                if #curClass st >= maxC then st
                else
                  case extendStep st of
                    NONE => st
                  | SOME st' => runClasses st'

              val finalSt = runClasses initState
              val nF = #n finalSt
              val rosF = #relOrders finalSt
              val powersList =
                let
                  fun go (i, acc) =
                    if i >= nF then List.rev acc
                    else
                      case Vector.sub (rosF, i) of
                        NONE => go (i + 1, acc)
                      | SOME _ =>
                          let val w = expVecToGpcWord (Vector.sub (#powVecs finalSt, i)) in
                            if List.null w then go (i + 1, acc)
                            else go (i + 1, (i, w) :: acc)
                          end
                in
                  go (0, [])
                end
              val conjsList =
                let
                  fun go (i, k, acc) =
                    if i >= nF - 1 then List.rev acc
                    else if k >= nF - 1 - i then go (i + 1, 0, acc)
                    else
                      let
                        val j = i + 1 + k
                        val w = expVecToGpcWord (Vector.sub (Vector.sub (#conjVecs finalSt, i), k))
                      in
                        case w of
                          [(g0, e0)] =>
                            if g0 = j andalso e0 = oneI then go (i, k + 1, acc)
                            else go (i, k + 1, (j, i, w) :: acc)
                        | _ => go (i, k + 1, (j, i, w) :: acc)
                      end
                in
                  go (0, 0, [])
                end
              val pres : GPC.presentation = {
                relOrders = rosF,
                powers = powersList,
                conjugates = conjsList,
                invConjugates = []
              }
              val quotGpc = GPC.fromPresentation bdg pres
              val gpcCtx = GPC.groupCtx bdg quotGpc
              val gpcGenImgs = Vector.map (fn ev => GPC.fromExponents (quotGpc, ev)) (#genImgs finalSt)
              val hom =
                MM.makeHom {
                  kind = MM.GroupHom,
                  map = MM.totalMap {
                    domainName = FpGroup.toString g,
                    codomainName = "GpcGroup(hirsch=" ^ Int.toString (GPC.hirschNumber quotGpc) ^ ")",
                    apply = fn w => FG.evalIn gpcCtx (w, gpcGenImgs),
                    preimageOpt = NONE
                  },
                  isInjectiveOpt = NONE,
                  isSurjectiveOpt = SOME true,
                  kernelGensOpt = NONE,
                  imageGensOpt = SOME (Vector.foldr op:: [] gpcGenImgs)
                }
            in
              {
                quot = quotGpc,
                hom = hom,
                nilpClass = #curClass finalSt
              }
            end
        end
    end

  (* ---- 4. Plesken-Bruckner / Niemeyer Soluble Quotient Algorithm (`solubleQuotient`) ---- *)

  (* Extract prime divisors of positive n *)
  fun primeDivisors (n : IntInf.int) : IntInf.int list =
    if IntInf.<= (n, oneI) then []
    else List.map #1 (#factors (FactorInt.factorInt n))

  (* Compute O_p(Q) and Q / O_p(Q) for a finite PcGroup Q *)
  fun pCoreQuotient (bdg : budget, q : PC.t, pInf : IntInf.int)
      : {qBar : PC.t, proj : (PC.elt, PC.elt) MM.hom} =
    if PC.order q = oneI then
      {qBar = q, proj = MM.identityHom (MM.GroupHom, "PcGroup")}
    else
      let
        val {group = pg, iso = pcToPerm} = PC.toPermGroup bdg q
        val opPerm = PS.pCore bdg (pg, pInf)
        val opGens = List.map (fn x => MM.applyHom (#backward pcToPerm, x)) (PG.generators opPerm)
        val opPc = PC.subgroup (q, opGens)
        val {quot = qBar, hom = proj} = PC.quotient (q, opPc)
      in
        {qBar = qBar, proj = proj}
      end

  (* Find irreducible F_p[Q]-modules (represented as vectors of k x k matrices over F_p for each PC gen of Q)
     whose dimension k satisfies |Q| * p^k <= maxOrder! *)
  fun findIrreducibleModules (bdg : budget, q : PC.t, pInf : IntInf.int, maxDim : int)
      : int vector vector vector list =
    let
      val p = IntInf.toInt pInf
      val n = PC.numPcGens q
      val pcGens = PC.pcGens q
      val ff = FiniteField.init (pInf, 1)
      val ffCtx = FiniteField.finiteFieldCtx ff
      fun ffToInt (x : FiniteField.elt) : int =
        let val cs = FiniteField.toCoeffs (ff, x) in
          if Vector.length cs = 0 then 0 else IntInf.toInt (Vector.sub (cs, 0))
        end
      fun intMatFromFF (m : FiniteField.elt MatCtx.mat) : int vector vector =
        Vector.map (fn row => Vector.map ffToInt row) m
      (* Always include the 1D trivial module *)
      val trivMod : int vector vector vector =
        Vector.tabulate (n, fn _ => Vector.fromList [Vector.fromList [1]])
    in
      if maxDim < 1 then []
      else if n = 0 then [trivMod]
      else
        let
          val {qBar, proj} = pCoreQuotient (bdg, q, pInf)
          val ordBar = PC.order qBar
        in
          if ordBar = oneI then [trivMod]
          else
            let
              val imgGens = List.map (fn g => MM.applyHom (proj, g)) pcGens
              (* Build faithful / regular representation of qBar (or quotient if large) over F_p,
                 then extract ALL irreducible composition factors via Holt-Rees MeatAxe (SpinBasis)! *)
              val regActions : FiniteField.elt SpinBasis.module_action list =
                if IntInf.<= (ordBar, IntInf.fromInt 64) then
                  let
                    val elts = Vector.fromList (PC.elements bdg qBar)
                    val sz = Vector.length elts
                    fun idxOf x =
                      let
                        fun go i =
                          if i >= sz then 0
                          else if Vector.sub (elts, i) = x then i
                          else go (i + 1)
                      in
                        go 0
                      end
                    fun permMat (g : PC.elt) : FiniteField.elt MatCtx.mat =
                      Vector.tabulate (sz, fn r =>
                        let val c = idxOf (PC.mul (qBar, Vector.sub (elts, r), g)) in
                          Vector.tabulate (sz, fn j =>
                            if j = c then FiniteField.one ff else FiniteField.zero ff)
                        end)
                  in
                    [{dim = sz, gens = List.map permMat imgGens}]
                  end
                else
                  (* Larger qBar: use abelian quotient 1D reps + small-index normal quotients *)
                  let
                    val norms = PC.normalSubgroups bdg qBar
                    val smallQuots =
                      List.filter (fn sc =>
                        let val idx = IntInf.quot (ordBar, #order sc) in
                          IntInf.> (idx, oneI) andalso IntInf.<= (idx, IntInf.fromInt 48)
                        end) norms
                    fun buildQuotAct (sc : PC.subgroup_class) : FiniteField.elt SpinBasis.module_action =
                      let
                        val {quot = qq, hom = qh} = PC.quotient (qBar, #subgroup sc)
                        val elts = Vector.fromList (PC.elements bdg qq)
                        val sz = Vector.length elts
                        fun idxOf x =
                          let
                            fun go i =
                              if i >= sz then 0
                              else if Vector.sub (elts, i) = x then i
                              else go (i + 1)
                          in
                            go 0
                          end
                        fun permMat (g : PC.elt) : FiniteField.elt MatCtx.mat =
                          let val gg = MM.applyHom (qh, g) in
                            Vector.tabulate (sz, fn r =>
                              let val c = idxOf (PC.mul (qq, Vector.sub (elts, r), gg)) in
                                Vector.tabulate (sz, fn j =>
                                  if j = c then FiniteField.one ff else FiniteField.zero ff)
                              end)
                          end
                      in
                        {dim = sz, gens = List.map permMat imgGens}
                      end
                  in
                    List.map buildQuotAct smallQuots
                  end

              val rng0 = Random.fromSeed 0wxA5A5A5A512345678
              fun extractAll ([], _, acc) = acc
                | extractAll (act :: rest, rng, acc) =
                    let
                      val (cfs, rng') = SpinBasis.compositionFactors bdg ffCtx (rng, act)
                      val mods =
                        List.foldr (fn (cf, a) =>
                          let val actF = #action cf in
                            if #dim actF <= maxDim then
                              Vector.fromList (List.map intMatFromFF (#gens actF)) :: a
                            else a
                          end) acc cfs
                    in
                      extractAll (rest, rng', mods)
                    end
              val rawMods = extractAll (regActions, rng0, [trivMod])
              (* Deduplicate modules with identical generator matrix lists, sorted by ascending dimension *)
              fun dedup ([], acc) = List.rev acc
                | dedup (m :: ms, acc) =
                    if List.exists (fn x => x = m) acc then dedup (ms, acc)
                    else dedup (ms, m :: acc)
              val uniqueMods = dedup (rawMods, [])
              (* Insertion sort by dimension (try 1D modules first, then 2D, etc.) *)
              fun dimOf (m : int vector vector vector) : int =
                if Vector.length m = 0 then 1 else Vector.length (Vector.sub (m, 0))
              fun sortMods [] = []
                | sortMods (x :: xs) =
                    let
                      fun ins (v, []) = [v]
                        | ins (v, y :: ys) = if dimOf v <= dimOf y then v :: y :: ys else y :: ins (v, ys)
                    in
                      ins (x, sortMods xs)
                    end
              val _ = p
            in
              sortMods uniqueMods
            end
        end
    end

  (* Attempt ONE irreducible F_p[Q]-module extension of finite soluble quotient Q of G!
     Uses exact symbolic CFTL collection in Q |x M^L + consistency + FP relators + SLP definitions! *)
  type sq_state = {
    n : int,
    relOrders : int vector,
    powers : PCC.word vector,
    conjs : PCC.word vector vector,
    genImgs : int vector vector,
    dag : slp_instr vector,
    genSlps : int vector,
    pcGroup : PC.t
  }

  fun trySolubleModuleExtension
      (bdg : budget,
       g : fp_group,
       st : sq_state,
       pInf : IntInf.int,
       rho : int vector vector vector) (* rho[i] is k x k matrix over F_p for PC gen a_i *)
      : sq_state option =
    let
      val p = IntInf.toInt pInf
      val n = #n st
      val ros = #relOrders st
      val pows = #powers st
      val conjs = #conjs st
      val gImgs = #genImgs st
      val d = FpGroup.numGenerators g
      val rels = FpGroup.relators g
      val k = if Vector.length rho = 0 then 1 else Vector.length (Vector.sub (rho, 0))
      val maxSteps = #maxIters (#math bdg)

      val slpB = mkSlpBuilder (#dag st)
      val gSlps = #genSlps st

      fun wordToSlp (w : PCC.word) : int =
        slpProdTerms (slpB, List.map (fn (idx, e) => (Vector.sub (gSlps, idx), IntInf.fromInt e)) w)

      fun expVecToSlp (ev : int vector) : int =
        wordToSlp (expVecToPcWord ev)

      (* Allocate L symbolic module-vector unknowns t_0, ..., t_{L-1} in F_p^k! *)
      val powTailArr = Array.array (n, ~1)
      val conjTailArr = Array.tabulate (n, fn j => Array.array (j, ~1))
      val genTailArr = Array.array (d, ~1)
      val tailSlpsRev : int list cell = mkCell []
      val numVecsCell = mkCell 0

      fun allocVec (slpNode : int) : int =
        let val id = getCell numVecsCell in
          setCell (tailSlpsRev, slpNode :: getCell tailSlpsRev);
          setCell (numVecsCell, id + 1);
          id
        end

      val () =
        let
          fun go j =
            if j >= n then ()
            else
              let
                val rj = IntInf.fromInt (Vector.sub (ros, j))
                val uSlp = wordToSlp (Vector.sub (pows, j))
                val lhsSlp = slpPow (slpB, Vector.sub (gSlps, j), rj)
                val tSlp = slpMul (slpB, slpInv (slpB, uSlp), lhsSlp)
              in
                Array.update (powTailArr, j, allocVec tSlp);
                go (j + 1)
              end
        in
          go 0
        end

      val () =
        let
          fun go (j, i) =
            if j >= n then ()
            else if i >= j then go (j + 1, 0)
            else
              let
                val vSlp = wordToSlp (Vector.sub (Vector.sub (conjs, j), i))
                val aiSlp = Vector.sub (gSlps, i)
                val ajSlp = Vector.sub (gSlps, j)
                val conjSlp = slpMul (slpB, slpMul (slpB, slpInv (slpB, aiSlp), ajSlp), aiSlp)
                val tSlp = slpMul (slpB, slpInv (slpB, vSlp), conjSlp)
              in
                Array.update (Array.sub (conjTailArr, j), i, allocVec tSlp);
                go (j, i + 1)
              end
        in
          go (1, 0)
        end

      val () =
        let
          fun go i =
            if i >= d then ()
            else
              let
                val wSlp = expVecToSlp (Vector.sub (gImgs, i))
                val xSlp = slpEmit (slpB, InGen i)
                val tSlp = slpMul (slpB, slpInv (slpB, wSlp), xSlp)
              in
                Array.update (genTailArr, i, allocVec tSlp);
                go (i + 1)
              end
        in
          go 0
        end

      val numVecs = getCell numVecsCell
      val numVars = numVecs * k
      val tailSlps = Vector.fromList (List.rev (getCell tailSlpsRev))
      val powTail = Array.vector powTailArr
      val conjTail = Vector.tabulate (n, fn j => Array.vector (Array.sub (conjTailArr, j)))
      val genTail = Array.vector genTailArr

      (* Precompute transposes rhoT[i] = rho[i]^T so W_new = rhoT[i] * W matches row-action m |-> m * rho[i]! *)
      val rhoT : int vector vector vector =
        Vector.tabulate (n, fn i =>
          let val mat = Vector.sub (rho, i) in
            Vector.tabulate (k, fn r => Vector.tabulate (k, fn c => Vector.sub (Vector.sub (mat, c), r)))
          end)

      (* Symbolic module element: k rows of length numVars over F_p *)
      type sym_mod = int vector vector

      val zeroMod : sym_mod = Vector.tabulate (k, fn _ => Vector.tabulate (numVars, fn _ => 0))

      fun unitMod (vecIdx : int) : sym_mod =
        Vector.tabulate (k, fn r =>
          Vector.tabulate (numVars, fn u => if u = vecIdx * k + r then 1 else 0))

      fun isZeroMod (m : sym_mod) : bool =
        Vector.all (fn row => Vector.all (fn x => x = 0) row) m

      fun addMod (a : sym_mod, b : sym_mod) : sym_mod =
        if isZeroMod a then b
        else if isZeroMod b then a
        else
          Vector.tabulate (k, fn r =>
            let val ra = Vector.sub (a, r) val rb = Vector.sub (b, r) in
              Vector.tabulate (numVars, fn u => modPosInt (Vector.sub (ra, u) + Vector.sub (rb, u), p))
            end)

      fun subMod (a : sym_mod, b : sym_mod) : sym_mod =
        Vector.tabulate (k, fn r =>
          let val ra = Vector.sub (a, r) val rb = Vector.sub (b, r) in
            Vector.tabulate (numVars, fn u => modPosInt (Vector.sub (ra, u) - Vector.sub (rb, u), p))
          end)

      fun negMod (a : sym_mod) : sym_mod =
        Vector.map (fn row => Vector.map (fn x => modPosInt (~x, p)) row) a

      (* Conjugate symbolic module element a by PC generator gIdx: a_new = rhoT[gIdx] * a *)
      fun conjModByGen (gIdx : int, a : sym_mod) : sym_mod =
        if isZeroMod a then a
        else
          let val rt = Vector.sub (rhoT, gIdx) in
            Vector.tabulate (k, fn r =>
              let val rtRow = Vector.sub (rt, r) in
                Vector.tabulate (numVars, fn u =>
                  let
                    fun dot (c, acc) =
                      if c >= k then modPosInt (acc, p)
                      else
                        let val rc = Vector.sub (rtRow, c) in
                          if rc = 0 then dot (c + 1, acc)
                          else dot (c + 1, acc + rc * Vector.sub (Vector.sub (a, c), u))
                        end
                  in
                    dot (0, 0)
                  end)
              end)
          end

      (* Exact symbolic CFTL collector with non-trivial F_p[Q]-module action! *)
      datatype sym_item =
          GenItem of int
        | ModItem of sym_mod

      type sym_elt = int vector * sym_mod

      fun wordToItems (w : PCC.word) : sym_item list =
        List.foldr (fn ((gIdx, e), acc) =>
          let
            fun rep (0, a) = a
              | rep (m, a) = rep (m - 1, GenItem gIdx :: a)
          in
            rep (e, acc)
          end) [] w

      fun collectSym (initEv : int vector option, initItems : sym_item list) : sym_elt =
        let
          val ev =
            case initEv of
              NONE => Array.array (n, 0)
            | SOME v => Array.tabulate (n, fn i => Vector.sub (v, i))

          fun allZeroAfter gIdx =
            let
              fun go j =
                if j >= n then true
                else Array.sub (ev, j) = 0 andalso go (j + 1)
            in
              go (gIdx + 1)
            end

          fun pushTailItems (gIdx : int, tailStk : sym_item list) : sym_item list =
            let
              fun go (j, acc) =
                if j <= gIdx then acc
                else
                  let val ej = Array.sub (ev, j) in
                    if ej = 0 then go (j - 1, acc)
                    else
                      let
                        val () = Array.update (ev, j, 0)
                        val wjg = Vector.sub (Vector.sub (conjs, j), gIdx)
                        val tid = Vector.sub (Vector.sub (conjTail, j), gIdx)
                        val oneCopy = wordToItems wjg @ [ModItem (unitMod tid)]
                        fun rep (0, a) = a
                          | rep (m, a) = rep (m - 1, oneCopy @ a)
                      in
                        go (j - 1, rep (ej, acc))
                      end
                  end
            in
              go (n - 1, tailStk)
            end

          fun loop (steps : int, curMod : sym_mod, stk : sym_item list) : sym_elt =
            if steps > maxSteps then
              E.raiseError (E.Budget, "FpQuotients.solubleQuotient", "symbolic module collector exceeded budget")
            else
              case stk of
                [] => (Array.vector ev, curMod)
              | ModItem vm :: rest =>
                  loop (steps, addMod (curMod, vm), rest)
              | GenItem gIdx :: rest =>
                  let
                    (* (ev * curMod) * a_g = ev * a_g * curMod^{a_g}: save curMod^{a_g} on stack! *)
                    val rest' =
                      if isZeroMod curMod then rest
                      else ModItem (conjModByGen (gIdx, curMod)) :: rest
                    val rg = Vector.sub (ros, gIdx)
                  in
                    if allZeroAfter gIdx then
                      let val nxt = Array.sub (ev, gIdx) + 1 in
                        if nxt < rg then
                          (Array.update (ev, gIdx, nxt);
                           loop (steps + 1, zeroMod, rest'))
                        else
                          let
                            val () = Array.update (ev, gIdx, 0)
                            val pw = Vector.sub (pows, gIdx)
                            val tid = Vector.sub (powTail, gIdx)
                            val stk' = wordToItems pw @ (ModItem (unitMod tid) :: rest')
                          in
                            loop (steps + 1, zeroMod, stk')
                          end
                      end
                    else
                      let
                        val stkAfter = pushTailItems (gIdx, rest')
                        val nxt = Array.sub (ev, gIdx) + 1
                      in
                        if nxt < rg then
                          (Array.update (ev, gIdx, nxt);
                           loop (steps + 1, zeroMod, stkAfter))
                        else
                          let
                            val () = Array.update (ev, gIdx, 0)
                            val pw = Vector.sub (pows, gIdx)
                            val tid = Vector.sub (powTail, gIdx)
                            val stk' = wordToItems pw @ (ModItem (unitMod tid) :: stkAfter)
                          in
                            loop (steps + 1, zeroMod, stk')
                          end
                      end
                  end
        in
          loop (0, zeroMod, initItems)
        end

      val idSym : sym_elt = (Vector.tabulate (n, fn _ => 0), zeroMod)

      fun symMul ((e1, m1) : sym_elt, (e2, m2) : sym_elt) : sym_elt =
        let
          val items =
            (if isZeroMod m1 then [] else [ModItem m1])
            @ wordToItems (expVecToPcWord e2)
            @ (if isZeroMod m2 then [] else [ModItem m2])
        in
          collectSym (SOME e1, items)
        end

      fun symInv ((e, m) : sym_elt) : sym_elt =
        let
          (* Find inverse e^-1 in Q, then compute (e^-1, 0) * (e, m) = (0, remM), so inverse is (e^-1, -remM^{e^-1})!
             Wait: check! (e^-1, v) * (e, m) = (1, v^e + m) = (1, 0) => v^e = -m!
             Easier: compute (e^-1, 0) * (e, m) = (1, w); since (e, m) * (e^-1, v) = (1, w_right + v),
             literally let (1, wR) = (e, m) * (e^-1, 0) => (e, m) * (e^-1, -wR) = (1, 0)!! *)
          val invE = PC.exponents (PC.inv (#pcGroup st, PC.fromExponents (#pcGroup st, e)))
          val (_, wR) = symMul ((e, m), (invE, zeroMod))
        in
          (invE, negMod wR)
        end

      fun symPow (x : sym_elt, exp : IntInf.int) : sym_elt =
        let
          fun go (base, ex, acc) =
            if ex = zeroI then acc
            else
              let
                val (q, rem) = IntInf.quotRem (ex, twoI)
                val acc' = if rem = oneI then symMul (acc, base) else acc
              in
                if q = zeroI then acc'
                else go (symMul (base, base), q, acc')
              end
        in
          if exp = zeroI then idSym
          else if IntInf.< (exp, zeroI) then go (symInv x, IntInf.~ exp, idSym)
          else go (x, exp, idSym)
        end

      fun genSym (i : int) : sym_elt =
        (Vector.tabulate (n, fn idx => if idx = i then 1 else 0), zeroMod)

      fun powRhsSym (j : int) : sym_elt =
        collectSym (NONE, wordToItems (Vector.sub (pows, j)) @ [ModItem (unitMod (Vector.sub (powTail, j)))])

      val eqnsRev : int vector list cell = mkCell []
      fun addModEqn (m : sym_mod) =
        Vector.app (fn row =>
          if Vector.all (fn x => x = 0) row then ()
          else setCell (eqnsRev, row :: getCell eqnsRev)) m

      (* 1. Consistency equations of Q with module action rho *)
      val () =
        let
          fun goI i =
            if i >= n - 2 then ()
            else
              let
                val gi = genSym i
                fun goJ j =
                  if j >= n - 1 then goI (i + 1)
                  else
                    let
                      val gj = genSym j
                      val gji = symMul (gj, gi)
                      fun goK k =
                        if k >= n then goJ (j + 1)
                        else
                          let
                            val gk = genSym k
                            val (_, ml) = symMul (symMul (gk, gj), gi)
                            val (_, mr) = symMul (gk, gji)
                          in
                            addModEqn (subMod (ml, mr));
                            goK (k + 1)
                          end
                    in
                      goK (j + 1)
                    end
              in
                goJ (i + 1)
              end
        in
          goI 0
        end

      val () =
        let
          fun goI i =
            if i >= n - 1 then ()
            else
              let
                val ri = Vector.sub (ros, i)
                val gi = genSym i
                val giP = powRhsSym i
                val giRm1 = symPow (gi, IntInf.fromInt (ri - 1))
                fun goJ j =
                  if j >= n then goI (i + 1)
                  else
                    let
                      val rj = Vector.sub (ros, j)
                      val gj = genSym j
                      val gjP = powRhsSym j
                      val gjRm1 = symPow (gj, IntInf.fromInt (rj - 1))
                      val gji = symMul (gj, gi)
                      val (_, l1) = symMul (gjP, gi)
                      val (_, r1) = symMul (gjRm1, gji)
                      val (_, l2) = symMul (gj, giP)
                      val (_, r2) = symMul (gji, giRm1)
                    in
                      addModEqn (subMod (l1, r1));
                      addModEqn (subMod (l2, r2));
                      goJ (j + 1)
                    end
              in
                goJ (i + 1)
              end
        in
          goI 0
        end

      val () =
        let
          fun goI i =
            if i >= n then ()
            else
              let
                val gi = genSym i
                val giP = powRhsSym i
                val (_, l) = symMul (gi, giP)
                val (_, r) = symMul (giP, gi)
              in
                addModEqn (subMod (l, r));
                goI (i + 1)
              end
        in
          goI 0
        end

      (* 2. FP relators *)
      val liftedGens : sym_elt vector =
        Vector.tabulate (d, fn i => (Vector.sub (gImgs, i), unitMod (Vector.sub (genTail, i))))
      val liftedInvs : sym_elt vector = Vector.map symInv liftedGens

      fun evalFpWordSym (w : word) : sym_elt =
        let
          val raw = FG.toRaw w
          val len = Vector.length raw
          fun go (idx, acc) =
            if idx >= len then acc
            else
              let
                val lit = Vector.sub (raw, idx)
                val term =
                  if lit > 0 then Vector.sub (liftedGens, lit - 1)
                  else Vector.sub (liftedInvs, (~lit) - 1)
              in
                go (idx + 1, symMul (acc, term))
              end
        in
          go (0, idSym)
        end

      val () =
        List.app (fn r =>
          let val (_, m) = evalFpWordSym r in
            addModEqn m
          end) rels

      (* 3. SLP definition equations: evalDag(W_m) = (a_m, 0) *)
      val () =
        let
          val dagVals =
            slpEvalDag
              {id = idSym, mul = symMul, inv = symInv, pow = symPow}
              (#dag st, liftedGens)
        in
          Vector.appi (fn (_, slpIdx) =>
            let val (_, m) = Vector.sub (dagVals, slpIdx) in
              addModEqn m
            end) gSlps
        end

      (* 4. Solve homogeneous linear system over F_p *)
      val nullBasis = nullspaceModP (p, numVars, getCell eqnsRev)
    in
      case nullBasis of
        [] => NONE
      | sol :: _ =>
          let
            fun sliceVec (vecIdx : int) : int vector =
              Vector.tabulate (k, fn r => Vector.sub (sol, vecIdx * k + r))
            fun vecToTailWord (v : int vector) : PCC.word =
              let
                fun go (r, acc) =
                  if r < 0 then acc
                  else
                    let val e = Vector.sub (v, r) in
                      if e = 0 then go (r - 1, acc)
                      else go (r - 1, (n + r, e) :: acc)
                    end
              in
                go (k - 1, [])
              end
            val nNew = n + k
            val newRos = Vector.tabulate (nNew, fn i => if i < n then Vector.sub (ros, i) else p)
            val newPows =
              Vector.tabulate (nNew, fn j =>
                if j < n then Vector.sub (pows, j) @ vecToTailWord (sliceVec (Vector.sub (powTail, j)))
                else [])
            val newConjs =
              Vector.tabulate (nNew, fn j =>
                Vector.tabulate (j, fn i =>
                  if j < n then
                    Vector.sub (Vector.sub (conjs, j), i)
                    @ vecToTailWord (sliceVec (Vector.sub (Vector.sub (conjTail, j), i)))
                  else if i < n then
                    let
                      val rIdx = j - n
                      val matI = Vector.sub (rho, i)
                      val rowR = Vector.sub (matI, rIdx)
                    in
                      vecToTailWord rowR
                    end
                  else [(j, 1)]))
            val newGenImgs =
              Vector.tabulate (d, fn i =>
                let
                  val oldEv = Vector.sub (gImgs, i)
                  val v = sliceVec (Vector.sub (genTail, i))
                in
                  Vector.tabulate (nNew, fn idx =>
                    if idx < n then Vector.sub (oldEv, idx)
                    else Vector.sub (v, idx - n))
                end)
            val conjsList =
              let
                fun go (j, i, acc) =
                  if j >= nNew then List.rev acc
                  else if i >= j then go (j + 1, 0, acc)
                  else
                    let val w = Vector.sub (Vector.sub (newConjs, j), i) in
                      case w of
                        [(g0, 1)] => if g0 = j then go (j, i + 1, acc) else go (j, i + 1, (j, i, w) :: acc)
                      | _ => go (j, i + 1, (j, i, w) :: acc)
                    end
              in
                go (1, 0, [])
              end
            val presNew : PC.presentation = {
              relOrders = newRos,
              powers = newPows,
              conjugates = conjsList
            }
            val pcNew = PC.fromPresentation bdg presNew
            (* Verify surjectivity and spin SLPs for the k new basis vectors m_0 .. m_{k-1}! *)
            val seedIdxOpt =
              let
                fun go a =
                  if a >= numVecs then NONE
                  else if Vector.exists (fn x => x <> 0) (sliceVec a) then SOME a
                  else go (a + 1)
              in
                go 0
              end
          in
            case seedIdxOpt of
              NONE => NONE
            | SOME seedIdx =>
                let
                  (* Spin seed vector under Q-conjugation to span F_p^k with exact SLPs! *)
                  fun mulVecMat (v : int vector, mat : int vector vector) : int vector =
                    Vector.tabulate (k, fn c =>
                      let
                        fun dot (r, acc) =
                          if r >= k then modPosInt (acc, p)
                          else dot (r + 1, acc + Vector.sub (v, r) * Vector.sub (Vector.sub (mat, r), c))
                      in
                        dot (0, 0)
                      end)
                  fun tryAdd (pivs : (int * int vector) list, v : int vector) : (int * int vector) option =
                    let
                      fun red (cur, []) =
                            let
                              fun nz c =
                                if c >= k then NONE
                                else if Vector.sub (cur, c) <> 0 then SOME c
                                else nz (c + 1)
                            in
                              case nz 0 of
                                NONE => NONE
                              | SOME pc =>
                                  let val iv = invModInt (Vector.sub (cur, pc), p) in
                                    SOME (pc, Vector.map (fn x => modPosInt (x * iv, p)) cur)
                                  end
                            end
                        | red (cur, (pc, pr) :: rest) =
                            let val f = Vector.sub (cur, pc) in
                              if f = 0 then red (cur, rest)
                              else
                                red (Vector.tabulate (k, fn c =>
                                  modPosInt (Vector.sub (cur, c) - f * Vector.sub (pr, c), p)), rest)
                            end
                    in
                      red (v, pivs)
                    end
                  val seedV = sliceVec seedIdx
                  val seedSlp = Vector.sub (tailSlps, seedIdx)
                  val initPiv = case tryAdd ([], seedV) of SOME pe => [pe] | NONE => []
                  fun spin ([], _, basisRev) = List.rev basisRev
                    | spin ((curV, curS) :: q, pivs, basisRev) =
                        if List.length basisRev >= k then List.rev basisRev
                        else
                          let
                            fun step (i, q2, pv2, br2) =
                              if i >= n orelse List.length br2 >= k then spin (q2, pv2, br2)
                              else
                                let val nxtV = mulVecMat (curV, Vector.sub (rho, i)) in
                                  case tryAdd (pv2, nxtV) of
                                    NONE => step (i + 1, q2, pv2, br2)
                                  | SOME pe =>
                                      let
                                        val aiS = Vector.sub (gSlps, i)
                                        val nxtS = slpMul (slpB, slpMul (slpB, slpInv (slpB, aiS), curS), aiS)
                                      in
                                        step (i + 1, q2 @ [(nxtV, nxtS)], pv2 @ [pe], (nxtV, nxtS) :: br2)
                                      end
                                end
                          in
                            step (0, q, pivs, basisRev)
                          end
                  val spun = spin ([(seedV, seedSlp)], initPiv, [(seedV, seedSlp)])
                in
                  if List.length spun < k then NONE
                  else
                    let
                      (* Invert k x k matrix [w_0; ...; w_{k-1}] over F_p to get exact SLPs for e_0 .. e_{k-1} *)
                      val spunVec = Vector.fromList spun
                      val aug =
                        Array.tabulate (k, fn r =>
                          let val vr = #1 (Vector.sub (spunVec, r)) in
                            Array.tabulate (2 * k, fn c =>
                              if c < k then Vector.sub (vr, c)
                              else if c - k = r then 1
                              else 0)
                          end)
                      fun invert col =
                        if col >= k then true
                        else
                          let
                            fun findP r =
                              if r >= k then NONE
                              else if Array.sub (Array.sub (aug, r), col) <> 0 then SOME r
                              else findP (r + 1)
                          in
                            case findP col of
                              NONE => false
                            | SOME pr =>
                                let
                                  val () =
                                    if pr <> col then
                                      let val tmp = Array.sub (aug, col) in
                                        Array.update (aug, col, Array.sub (aug, pr));
                                        Array.update (aug, pr, tmp)
                                      end
                                    else ()
                                  val pRow = Array.sub (aug, col)
                                  val iv = invModInt (Array.sub (pRow, col), p)
                                  fun sc c =
                                    if c >= 2 * k then ()
                                    else (Array.update (pRow, c, modPosInt (Array.sub (pRow, c) * iv, p)); sc (c + 1))
                                  val () = sc col
                                  fun el r =
                                    if r >= k then ()
                                    else if r = col then el (r + 1)
                                    else
                                      let
                                        val rw = Array.sub (aug, r)
                                        val f = Array.sub (rw, col)
                                        fun subC c =
                                          if c >= 2 * k then ()
                                          else
                                            (Array.update (rw, c, modPosInt (Array.sub (rw, c) - f * Array.sub (pRow, c), p));
                                             subC (c + 1))
                                      in
                                        if f <> 0 then subC col else ();
                                        el (r + 1)
                                      end
                                in
                                  el 0;
                                  invert (col + 1)
                                end
                          end
                    in
                      if not (invert 0) then NONE
                      else
                        let
                          val newMSlps =
                            Vector.tabulate (k, fn r =>
                              let
                                val rw = Array.sub (aug, r)
                                val terms =
                                  List.tabulate (k, fn s =>
                                    (#2 (Vector.sub (spunVec, s)), IntInf.fromInt (Array.sub (rw, k + s))))
                              in
                                slpProdTerms (slpB, terms)
                              end)
                          val newGenSlps =
                            Vector.tabulate (nNew, fn i =>
                              if i < n then Vector.sub (gSlps, i)
                              else Vector.sub (newMSlps, i - n))
                        in
                          SOME {
                            n = nNew,
                            relOrders = newRos,
                            powers = newPows,
                            conjs = newConjs,
                            genImgs = newGenImgs,
                            dag = slpFreeze slpB,
                            genSlps = newGenSlps,
                            pcGroup = pcNew
                          }
                        end
                    end
                end
          end
    end

  fun solubleQuotient (bdg : budget) (opts : sq_opts) (g : fp_group)
      : ({quot : pc_group, hom : (word, pc_elt) MM.hom}, string) E.decision =
    let
      val () =
        case #orderBound opts of
          NONE => ()
        | SOME b =>
            if IntInf.< (b, oneI) then
              E.raiseError (E.Domain, "FpQuotients.solubleQuotient", "orderBound must be >= 1")
            else ()
      val () =
        case #primes opts of
          NONE => ()
        | SOME ps =>
            List.app (fn p =>
              if not (Prime.isPrime p) then
                E.raiseError (E.NotPrime, "FpQuotients.solubleQuotient", "non-prime in primes list: " ^ IntInf.toString p)
              else ()) ps

      val fg = FpGroup.freeGroup g
      val d = FpGroup.numGenerators g
      val rels = FpGroup.relators g
      val {quot = ab, ...} = abelianQuotient g

      fun buildHom (st : sq_state) : {quot : pc_group, hom : (word, pc_elt) MM.hom} =
        let
          val q = #pcGroup st
          val ctx = PC.groupCtx q
          val imgs = Vector.map (fn ev => PC.fromExponents (q, ev)) (#genImgs st)
          val hom =
            MM.makeHom {
              kind = MM.GroupHom,
              map = MM.totalMap {
                domainName = FpGroup.toString g,
                codomainName = "PcGroup(order=" ^ IntInf.toString (PC.order q) ^ ")",
                apply = fn w => FG.evalIn ctx (w, imgs),
                preimageOpt = NONE
              },
              isInjectiveOpt = NONE,
              isSurjectiveOpt = SOME true,
              kernelGensOpt = NONE,
              imageGensOpt = SOME (Vector.foldr op:: [] imgs)
            }
        in
          {quot = q, hom = hom}
        end

      val trivPc = PC.fromPresentation bdg {
        relOrders = Vector.fromList [],
        powers = Vector.fromList [],
        conjugates = []
      }
      val initSt : sq_state = {
        n = 0,
        relOrders = Vector.fromList [],
        powers = Vector.fromList [],
        conjs = Vector.fromList [],
        genImgs = Vector.tabulate (d, fn _ => Vector.fromList []),
        dag = Vector.fromList [],
        genSlps = Vector.fromList [],
        pcGroup = trivPc
      }
    in
      if d = 0 orelse (AG.freeRank ab = 0 andalso List.null (AG.invariants ab)) then
        (* Perfect / trivial abelianization => ONLY trivial soluble quotient! *)
        E.Decided (buildHom initSt)
      else
        let
          (* Determine candidate primes *)
          val candPrimes : IntInf.int list =
            case #primes opts of
              SOME ps => dedupSortIntInf ps
            | NONE =>
                let
                  val invPrimes = List.concat (List.map primeDivisors (AG.invariants ab))
                  (* Also extract prime divisors of relator lengths / exponent sums *)
                  val relPrimes =
                    List.concat
                      (List.map (fn r =>
                        let val len = FG.length r in
                          if len >= 2 then primeDivisors (IntInf.fromInt len) else []
                        end) rels)
                in
                  dedupSortIntInf ([twoI, threeI, IntInf.fromInt 5, IntInf.fromInt 7] @ invPrimes @ relPrimes)
                end

          val hasExplicitBound = Option.isSome (#orderBound opts)
          val maxOrder : IntInf.int =
            case #orderBound opts of
              SOME b => b
            | NONE => IntInf.min (IntInf.fromInt (#maxCosets bdg), IntInf.fromInt 4096)

          fun maxDimFor (curOrd : IntInf.int, p : IntInf.int) : int =
            let
              fun go (pk, k) =
                let val nxt = IntInf.* (pk, p) in
                  if IntInf.> (IntInf.* (curOrd, nxt), maxOrder) then k
                  else go (nxt, k + 1)
                end
            in
              go (oneI, 0)
            end

          val maxRounds = Int.min (24, #maxSubgroups bdg)

          fun grow (st : sq_state, rounds : int, hitBudget : bool)
              : ({quot : pc_group, hom : (word, pc_elt) MM.hom}, string) E.decision =
            if rounds >= maxRounds then
              if hasExplicitBound then E.Decided (buildHom st)
              else E.Undetermined {reason = "soluble quotient reached round limit", partial = "order=" ^ IntInf.toString (PC.order (#pcGroup st))}
            else
              let
                val curOrd = PC.order (#pcGroup st)
                fun tryPrimes ([], hitB) =
                      if hitB andalso not hasExplicitBound then
                        E.Undetermined {reason = "soluble quotient reached implicit order bound", partial = "order=" ^ IntInf.toString curOrd}
                      else E.Decided (buildHom st)
                  | tryPrimes (pInf :: ps, hitB) =
                      let val mDim = maxDimFor (curOrd, pInf) in
                        if mDim < 1 then tryPrimes (ps, true)
                        else
                          let
                            val mods = findIrreducibleModules (bdg, #pcGroup st, pInf, Int.min (mDim, 4))
                            fun tryMods [] = tryPrimes (ps, hitB)
                              | tryMods (rho :: ms) =
                                  let
                                    val dimM = if Vector.length rho = 0 then 1 else Vector.length (Vector.sub (rho, 0))
                                    val nxtOrd = IntInf.* (curOrd, powInf (pInf, dimM))
                                  in
                                    if IntInf.> (nxtOrd, maxOrder) then tryMods ms
                                    else
                                      case trySolubleModuleExtension (bdg, g, st, pInf, rho) of
                                        NONE => tryMods ms
                                      | SOME st' => grow (st', rounds + 1, hitB)
                                  end
                          in
                            tryMods mods
                          end
                      end
              in
                tryPrimes (candPrimes, hitBudget)
              end
          val _ = fg
        in
          grow (initSt, 0, false)
        end
    end

  (* ---- 5. Exact Epimorphism Search up to Aut(target) (`gQuotients`) ---- *)

  (* Extract single-generator power bounds x_i^k = 1 from relators R *)
  fun extractGenOrderBounds (d : int, rels : word list) : IntInf.int vector =
    let
      val arr = Array.array (d, zeroI)
      fun checkRel (r : word) =
        let
          val {reduced, ...} = FG.cyclicallyReduce r
          val raw = FG.toRaw reduced
          val len = Vector.length raw
        in
          if len = 0 then ()
          else
            let
              val first = Vector.sub (raw, 0)
              val genIdx = (if first > 0 then first else ~first) - 1
              fun allSame i =
                if i >= len then true
                else Vector.sub (raw, i) = first andalso allSame (i + 1)
            in
              if allSame 1 then
                let
                  val cur = Array.sub (arr, genIdx)
                  val k = IntInf.fromInt len
                  val nxt = if cur = zeroI then k else FactorInt.gcd (cur, k)
                in
                  Array.update (arr, genIdx, nxt)
                end
              else ()
            end
        end
      val () = List.app checkRel rels
    in
      Array.vector arr
    end

  (* Check abelianization obstruction: can G / G' surject onto T / T'? *)
  fun canAbelianSurject (bdg : budget, g : fp_group, target : perm_group) : bool =
    let
      val {quot = abG, ...} = abelianQuotient g
      val {quot = abT, ...} = PS.abelianQuotient bdg target
      val invT = AG.invariants abT
    in
      if List.null invT then true
      else
        let
          val freeG = AG.freeRank abG
          val invG = AG.invariants abG
          val maxT = List.last invT
          val ps = primeDivisors maxT
          fun pRank (freeR : int, invs : IntInf.int list, p : IntInf.int) : int =
            freeR + List.length (List.filter (fn m => IntInf.rem (m, p) = zeroI) invs)
          fun pMaxExp (freeR : int, invs : IntInf.int list, p : IntInf.int) : int option =
            if freeR > 0 then NONE
            else
              let
                fun vP (x, acc) =
                  if x = zeroI orelse IntInf.rem (x, p) <> zeroI then acc
                  else vP (IntInf.quot (x, p), acc + 1)
                val mx = List.foldl (fn (m, best) => Int.max (best, vP (m, 0))) 0 invs
              in
                SOME mx
              end
          val ranksOk = List.all (fn p => pRank (freeG, invG, p) >= pRank (0, invT, p)) ps
          val expsOk =
            List.all (fn p =>
              case (pMaxExp (freeG, invG, p), pMaxExp (0, invT, p)) of
                (NONE, _) => true
              | (SOME eg, SOME et) => eg >= et
              | _ => true) ps
        in
          ranksOk andalso expsOk
        end
    end

  (* Orbit representatives of a list of permutations under conjugation by a subgroup C <= S_n! *)
  fun conjOrbitReps (cGens : Perm.t list, cands : Perm.t list) : Perm.t list =
    if List.null cGens orelse List.length cands <= 1 then cands
    else
      let
        fun cmpPerm (a, b) =
          let val va = Perm.toImages a val vb = Perm.toImages b val len = Vector.length va in
            let
              fun go i =
                if i >= len then EQUAL
                else
                  case Int.compare (Vector.sub (va, i), Vector.sub (vb, i)) of
                    EQUAL => go (i + 1)
                  | c => c
            in
              go 0
            end
          end
        (* Persistent AVL set of visited permutations *)
        datatype pset = Leaf | Node of int * Perm.t * pset * pset
        fun ht Leaf = 0 | ht (Node (h, _, _, _)) = h
        fun mk (k, l, r) = Node (1 + Int.max (ht l, ht r), k, l, r)
        fun rR (Node (_, k, Node (_, lk, ll, lr), r)) = mk (lk, ll, mk (k, lr, r)) | rR t = t
        fun rL (Node (_, k, l, Node (_, rk, rl, rr))) = mk (rk, mk (k, l, rl), rr) | rL t = t
        fun bal (k, l, r) =
          let val hl = ht l val hr = ht r in
            if hl > hr + 1 then
              (case l of Node (_, _, ll, lr) => if ht ll >= ht lr then rR (mk (k, l, r)) else rR (mk (k, rL l, r)) | Leaf => mk (k, l, r))
            else if hr > hl + 1 then
              (case r of Node (_, _, rl, rr) => if ht rr >= ht rl then rL (mk (k, l, r)) else rL (mk (k, l, rR r)) | Leaf => mk (k, l, r))
            else mk (k, l, r)
          end
        fun has (Leaf, _) = false
          | has (Node (_, k, l, r), x) =
              (case cmpPerm (x, k) of EQUAL => true | LESS => has (l, x) | GREATER => has (r, x))
        fun ins (Leaf, x) = Node (1, x, Leaf, Leaf)
          | ins (Node (_, k, l, r), x) =
              (case cmpPerm (x, k) of EQUAL => mk (k, l, r) | LESS => bal (k, ins (l, x), r) | GREATER => bal (k, l, ins (r, x)))

        val acts = List.foldr (fn (g, acc) => g :: Perm.inv g :: acc) [] cGens
        fun markOrbit (seed : Perm.t, seen : pset) : pset =
          let
            fun bfs ([], [], s) = s
              | bfs ([], bk, s) = bfs (List.rev bk, [], s)
              | bfs (u :: rest, bk, s) =
                  let
                    fun step ([], b2, s2) = bfs (rest, b2, s2)
                      | step (g :: gs, b2, s2) =
                          let val v = Perm.conjugate (u, g) in
                            if has (s2, v) then step (gs, b2, s2)
                            else step (gs, v :: b2, ins (s2, v))
                          end
                  in
                    step (acts, bk, s)
                  end
          in
            bfs ([seed], [], ins (seen, seed))
          end

        fun go ([], _, repsRev) = List.rev repsRev
          | go (x :: xs, seen, repsRev) =
              if has (seen, x) then go (xs, seen, repsRev)
              else go (xs, markOrbit (x, seen), x :: repsRev)
      in
        go (cands, Leaf, [])
      end

  fun gQuotients (bdg : budget) (g : fp_group, target : perm_group) : gq_result list =
    let
      val fg = FpGroup.freeGroup g
      val d = FpGroup.numGenerators g
      val rels = FpGroup.relators g
      val deg = PG.degree target
      val tOrd = PG.order target
      val idP = Perm.identity deg
      val tCtx = PG.groupCtx target
    in
      if tOrd = oneI then
        let
          val genImgs = Vector.tabulate (d, fn _ => idP)
          val hom =
            MM.makeHom {
              kind = MM.GroupHom,
              map = MM.totalMap {
                domainName = FpGroup.toString g,
                codomainName = "PermGroup(order=1)",
                apply = fn w => (ignore (FG.fromRaw (fg, FG.toRaw w)); idP),
                preimageOpt = NONE
              },
              isInjectiveOpt = NONE,
              isSurjectiveOpt = SOME true,
              kernelGensOpt = NONE,
              imageGensOpt = SOME (Vector.foldr op:: [] genImgs)
            }
        in
          [{target = target, hom = hom, genImages = genImgs}]
        end
      else if d = 0 orelse not (canAbelianSurject (bdg, g, target)) then []
      else
        let
          val expBounds = extractGenOrderBounds (d, rels)
          val allElts = PG.elements bdg target
          val ccs = PS.conjugacyClasses bdg target

          (* Candidate lists per generator respecting expBounds[i] *)
          fun candsForGen (i : int) : Perm.t list =
            let val eb = Vector.sub (expBounds, i) in
              if eb = zeroI then allElts
              else List.filter (fn x => IntInf.rem (eb, Perm.order x) = zeroI) allElts
            end

          fun classCandsForGen (i : int) : PS.conj_class list =
            let val eb = Vector.sub (expBounds, i) in
              if eb = zeroI then ccs
              else List.filter (fn cc => IntInf.rem (eb, #order cc) = zeroI) ccs
            end

          (* Order generators by smallest candidate set first for maximum pruning! *)
          val genOrder : int vector =
            let
              val pairs = List.tabulate (d, fn i => (i, List.length (candsForGen i)))
              fun sortP [] = []
                | sortP (x :: xs) =
                    let
                      fun ins (v, []) = [v]
                        | ins (v, y :: ys) = if #2 v <= #2 y then v :: y :: ys else y :: ins (v, ys)
                    in
                      ins (x, sortP xs)
                    end
            in
              Vector.fromList (List.map #1 (sortP pairs))
            end

          (* Position in search order for each 0-based FP generator *)
          val posOfGen : int vector =
            let
              val arr = Array.array (d, 0)
              val () = Vector.appi (fn (pos, gi) => Array.update (arr, gi, pos)) genOrder
            in
              Array.vector arr
            end

          (* Bucket each relator at the LAST search depth of any generator appearing in it! *)
          val relsAtDepth : word list vector =
            let
              val arr = Array.array (d, [])
              fun place (r : word) =
                let
                  val raw = FG.toRaw r
                  val maxPos =
                    Vector.foldl (fn (lit, mx) =>
                      let val gi = (if lit > 0 then lit else ~lit) - 1 in
                        Int.max (mx, Vector.sub (posOfGen, gi))
                      end) ~1 raw
                in
                  if maxPos >= 0 then Array.update (arr, maxPos, r :: Array.sub (arr, maxPos))
                  else ()
                end
              val () = List.app place rels
            in
              Array.vector arr
            end

          val allCandsByGen : Perm.t list vector = Vector.tabulate (d, candsForGen)
          val maxNodes = #maxBacktrackNodes bdg
          val nodeCount = mkCell 0
          val assignArr = Array.array (d, idP)
          val foundRev : (Perm.t vector * PG.t) list cell = mkCell []

          fun relatorsOkAt (depth : int) : bool =
            let
              val curVec = Array.vector assignArr
              fun chk [] = true
                | chk (r :: rs) =
                    Perm.isIdentity (FG.evalIn tCtx (r, curVec)) andalso chk rs
            in
              chk (Vector.sub (relsAtDepth, depth))
            end

          fun search (depth : int, curCent : PG.t) : unit =
            if depth >= d then
              let
                val imgsVec = Array.vector assignArr
                val imgsList = Vector.foldr op:: [] imgsVec
                val subG = PG.fromGens bdg (deg, imgsList)
              in
                if PG.order subG = tOrd then
                  setCell (foundRev, (imgsVec, subG) :: getCell foundRev)
                else ()
              end
            else
              let
                val gi = Vector.sub (genOrder, depth)
              in
                if depth = 0 then
                  (* Break full inner-automorphism symmetry using conjugacy class representatives! *)
                  let val cls = classCandsForGen gi in
                    List.app (fn cc =>
                      let
                        val nc = getCell nodeCount + 1
                        val () = setCell (nodeCount, nc)
                        val () = GroupBudget.checkBacktrackNodes (bdg, "FpQuotients.gQuotients", nc)
                        val () = Array.update (assignArr, gi, #rep cc)
                      in
                        if relatorsOkAt 0 then search (1, #centralizer cc) else ()
                      end) cls
                  end
                else
                  let
                    val baseCands = Vector.sub (allCandsByGen, gi)
                    val orbitCands =
                      if PG.order curCent = oneI then baseCands
                      else conjOrbitReps (PG.generators curCent, baseCands)
                  in
                    List.app (fn cand =>
                      let
                        val nc = getCell nodeCount + 1
                        val () = setCell (nodeCount, nc)
                        val () = GroupBudget.checkBacktrackNodes (bdg, "FpQuotients.gQuotients", nc)
                        val () = Array.update (assignArr, gi, cand)
                      in
                        if relatorsOkAt depth then
                          let
                            val nextCent =
                              if depth + 1 >= d orelse PG.order curCent = oneI then curCent
                              else PB.centralizerElem bdg (curCent, cand)
                          in
                            search (depth + 1, nextCent)
                          end
                        else ()
                      end) orbitCands
                  end
              end

          val () =
            if maxNodes < 0 then
              E.raiseError (E.Budget, "FpQuotients.gQuotients", "negative maxBacktrackNodes")
            else search (0, target)

          (* Deduplicate surjective tuples modulo FULL Aut(target) using exact Shadow-BSGS homFromImages! *)
          type tuple_fp = IntInf.int list * IntInf.int list * IntInf.int list

          fun fingerprint (v : Perm.t vector) : tuple_fp =
            let
              val ords = List.tabulate (d, fn i => Perm.order (Vector.sub (v, i)))
              fun pairs (i, j, pAcc, cAcc) =
                if i >= d then (List.rev pAcc, List.rev cAcc)
                else if j >= d then pairs (i + 1, i + 2, pAcc, cAcc)
                else
                  let
                    val a = Vector.sub (v, i)
                    val b = Vector.sub (v, j)
                  in
                    pairs (i, j + 1,
                           Perm.order (Perm.compose (a, b)) :: pAcc,
                           Perm.order (Perm.commutator (a, b)) :: cAcc)
                  end
              val (pOrds, cOrds) = pairs (0, 1, [], [])
            in
              (ords, pOrds, cOrds)
            end

          fun autEquiv ((v1, g1, fp1) : Perm.t vector * PG.t * tuple_fp,
                        (v2, _, fp2) : Perm.t vector * PG.t * tuple_fp) : bool =
            if fp1 <> fp2 then false
            else
              let
                fun eqPattern (i, j) =
                  if i >= d then true
                  else if j >= d then eqPattern (i + 1, i + 2)
                  else
                    ((Vector.sub (v1, i) = Vector.sub (v1, j)) = (Vector.sub (v2, i) = Vector.sub (v2, j)))
                    andalso eqPattern (i, j + 1)
              in
                if not (eqPattern (0, 1)) then false
                else
                  let val imgs2 = Vector.foldr op:: [] v2 in
                    (ignore (PG.homFromImages bdg (g1, tCtx, imgs2)); true)
                    handle E.Error _ => false
                  end
              end

          val candidates = List.map (fn (v, sg) => (v, sg, fingerprint v)) (List.rev (getCell foundRev))
          fun dedupAut ([], acc) = List.rev acc
            | dedupAut (c :: cs, acc) =
                if List.exists (fn kept => autEquiv (kept, c)) acc then dedupAut (cs, acc)
                else dedupAut (cs, c :: acc)
          val uniqueReps = dedupAut (candidates, [])

          fun toResult ((imgsVec, _, _) : Perm.t vector * PG.t * tuple_fp) : gq_result =
            let
              val hom =
                MM.makeHom {
                  kind = MM.GroupHom,
                  map = MM.totalMap {
                    domainName = FpGroup.toString g,
                    codomainName = "PermGroup(order=" ^ IntInf.toString tOrd ^ ")",
                    apply = fn w => FG.evalIn tCtx (w, imgsVec),
                    preimageOpt = NONE
                  },
                  isInjectiveOpt = NONE,
                  isSurjectiveOpt = SOME true,
                  kernelGensOpt = NONE,
                  imageGensOpt = SOME (Vector.foldr op:: [] imgsVec)
                }
            in
              {target = target, hom = hom, genImages = imgsVec}
            end
        in
          List.map toResult uniqueReps
        end
    end

  (* ---- 6. Non-Abelian Finite Simple Quotients (`simpleQuotients`) ---- *)

  (* Enumerate all canonical non-abelian finite simple groups with exact order in [minOrder, maxOrder]
     that can be realized via AlmostSimple.standardGenerators!
     Avoids exceptional isomorphism duplicates (A5=PSL(2,4)=PSL(2,5), PSL(2,7)=PSL(3,2),
     A6=PSL(2,9), A8=PSL(4,2), PSp(4,3)=PSU(4,2)). *)
  fun enumerateNonAbelianSimple (minOrder : IntInf.int, maxOrder : IntInf.int)
      : (IntInf.int * AS.simple_name) list =
    let
      val acc : (IntInf.int * AS.simple_name) list cell = mkCell []
      fun consider (s : AS.simple_name) =
        let val ord = AS.simpleGroupOrder s in
          if IntInf.>= (ord, minOrder) andalso IntInf.<= (ord, maxOrder) then
            setCell (acc, (ord, s) :: getCell acc)
          else ()
        end

      (* 1. Alternating groups A_n (n >= 5) *)
      val () =
        let
          fun go n =
            let val s = AS.Alternating n val ord = AS.simpleGroupOrder s in
              if IntInf.> (ord, maxOrder) then ()
              else (consider s; go (n + 1))
            end
        in
          go 5
        end

      (* 2. PSL(2, q) for prime powers q >= 7, q <> 9 (since PSL(2,4)=PSL(2,5)=A5, PSL(2,9)=A6) *)
      val () =
        let
          fun go q =
            (* Lower bound on |PSL(2, q)| = q*(q^2 - 1)/gcd(2, q-1) >= q*(q^2 - 1)/2 *)
            let val lb = IntInf.quot (IntInf.* (q, IntInf.- (IntInf.* (q, q), oneI)), twoI) in
              if IntInf.> (lb, maxOrder) then ()
              else
                let
                  val () =
                    if q <> IntInf.fromInt 9 then
                      (case Prime.isPrimePower q of
                         SOME _ => consider (AS.LieSimple {family = AS.FamA, rank = 1, fieldOrder = q})
                       | NONE => ())
                    else ()
                in
                  go (IntInf.+ (q, oneI))
                end
            end
        in
          if IntInf.>= (maxOrder, IntInf.fromInt 168) then go (IntInf.fromInt 7) else ()
        end

      (* 3. PSL(3, q) for prime powers q >= 3 (q=2 is PSL(2,7)) *)
      val () =
        let
          fun go q =
            let val lb = IntInf.quot (powInf (q, 8), IntInf.fromInt 6) in
              if IntInf.> (lb, maxOrder) then ()
              else
                let
                  val () =
                    case Prime.isPrimePower q of
                      SOME _ => consider (AS.LieSimple {family = AS.FamA, rank = 2, fieldOrder = q})
                    | NONE => ()
                in
                  go (IntInf.+ (q, oneI))
                end
            end
        in
          if IntInf.>= (maxOrder, IntInf.fromInt 5616) then go threeI else ()
        end

      (* 4. PSU(3, q) for prime powers q >= 3 *)
      val () =
        let
          fun go q =
            let val lb = IntInf.quot (powInf (q, 8), IntInf.fromInt 6) in
              if IntInf.> (lb, maxOrder) then ()
              else
                let
                  val () =
                    case Prime.isPrimePower q of
                      SOME _ => consider (AS.LieSimple {family = AS.Fam2A, rank = 2, fieldOrder = q})
                    | NONE => ()
                in
                  go (IntInf.+ (q, oneI))
                end
            end
        in
          if IntInf.>= (maxOrder, IntInf.fromInt 6048) then go threeI else ()
        end

      (* 5. PSp(4, q) for prime powers q >= 3 *)
      val () =
        let
          fun go q =
            let val lb = IntInf.quot (powInf (q, 10), IntInf.fromInt 4) in
              if IntInf.> (lb, maxOrder) then ()
              else
                let
                  val () =
                    case Prime.isPrimePower q of
                      SOME _ => consider (AS.LieSimple {family = AS.FamC, rank = 2, fieldOrder = q})
                    | NONE => ()
                in
                  go (IntInf.+ (q, oneI))
                end
            end
        in
          if IntInf.>= (maxOrder, IntInf.fromInt 25920) then go threeI else ()
        end

      (* 6. Sporadic groups with standard generators in AlmostSimple *)
      val () =
        List.app (fn nm => consider (AS.Sporadic nm)) ["M11", "M12", "M22", "M23", "M24"]

      (* Sort by ascending order, then name, and deduplicate by canonical name *)
      fun cmpEntry ((o1, s1), (o2, s2)) =
        case IntInf.compare (o1, o2) of
          EQUAL => String.compare (AS.formatName s1, AS.formatName s2)
        | c => c
      fun ins (x, []) = [x]
        | ins (x, y :: ys) =
            (case cmpEntry (x, y) of
               EQUAL => y :: ys
             | LESS => x :: y :: ys
             | GREATER => y :: ins (x, ys))
    in
      List.foldl ins [] (getCell acc)
    end

  fun simpleQuotients (bdg : budget) ({minOrder, maxOrder} : {minOrder : IntInf.int, maxOrder : IntInf.int}) (g : fp_group)
      : simple_quot_result list =
    let
      val () =
        if IntInf.< (minOrder, twoI) orelse IntInf.< (maxOrder, minOrder) then
          E.raiseError
            (E.Domain, "FpQuotients.simpleQuotients",
             "require 2 <= minOrder <= maxOrder")
        else ()
      val d = FpGroup.numGenerators g
    in
      if d < 2 orelse IntInf.< (maxOrder, IntInf.fromInt 60) then []
      else
        let
          val simples = enumerateNonAbelianSimple (minOrder, maxOrder)
          fun collect ([], acc) = List.rev acc
            | collect ((_, sName) :: rest, acc) =
                (case AS.standardGenerators bdg sName of
                   NONE => collect (rest, acc)
                 | SOME {permGroup = pg, ...} =>
                     let
                       val nm = AS.formatName sName
                       val gqs = gQuotients bdg (g, pg)
                       val mapped =
                         List.map (fn gq => {name = nm, quot = #target gq, hom = #hom gq}) gqs
                     in
                       collect (rest, List.revAppend (mapped, acc))
                     end)
        in
          collect (simples, [])
        end
    end
end
