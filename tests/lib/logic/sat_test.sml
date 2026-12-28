(* libraries: test/unit unicode digest bdd logic *)
(* Milestone M9 unit test suite: Sat (Tseitin CNF, DIMACS, DPLL, CDCL + RUP, ROBDD)
   (docs/plans/lib/logic.md, M9). *)
structure LogicSatTests =
struct
  val check = Expect.that

  fun raisesLogicError (f : unit -> 'a) : bool =
    (ignore (f ()); false) handle Signature.LogicError _ => true

  fun mkClause (lits : int list) : Sat.clause = Vector.fromList lits

  fun mkCnf (nv : int, cls : int list list) : Sat.cnf =
    {numVars = nv, clauses = Vector.fromList (List.map mkClause cls)}

  (* ---- Propositional Signature Fixtures ---- *)

  fun mkFullPropFixture () =
    let
      val (s, pSort) = Signature.addSort (Signature.empty, "prop")
      val (s, iSort) = Signature.addSort (s, "ind")
      val (s, topS) = Signature.addSymbol (s, {
        name = "top", argSorts = [], resultSort = pSort, props = [], syntax = NONE
      })
      val (s, botS) = Signature.addSymbol (s, {
        name = "bot", argSorts = [], resultSort = pSort, props = [], syntax = NONE
      })
      val (s, notS) = Signature.addSymbol (s, {
        name = "not", argSorts = [pSort], resultSort = pSort, props = [], syntax = NONE
      })
      val (s, andS) = Signature.addSymbol (s, {
        name = "and", argSorts = [pSort, pSort], resultSort = pSort, props = [], syntax = NONE
      })
      val (s, orS) = Signature.addSymbol (s, {
        name = "or", argSorts = [pSort, pSort], resultSort = pSort, props = [], syntax = NONE
      })
      val (s, xorS) = Signature.addSymbol (s, {
        name = "xor", argSorts = [pSort, pSort], resultSort = pSort, props = [], syntax = NONE
      })
      val (s, implS) = Signature.addSymbol (s, {
        name = "impl", argSorts = [pSort, pSort], resultSort = pSort, props = [], syntax = NONE
      })
      val (s, iffS) = Signature.addSymbol (s, {
        name = "iff", argSorts = [pSort, pSort], resultSort = pSort, props = [], syntax = NONE
      })
      val (s, extraS) = Signature.addSymbol (s, {
        name = "extra", argSorts = [pSort], resultSort = pSort, props = [], syntax = NONE
      })
      val enc : Sat.prop_encoding = {
        sign = s,
        propSort = pSort,
        topSym = SOME topS,
        botSym = SOME botS,
        notSym = notS,
        andSym = andS,
        orSym = orS,
        xorSym = SOME xorS,
        implSym = SOME implS,
        iffSym = SOME iffS
      }
      val minEnc : Sat.prop_encoding = {
        sign = s,
        propSort = pSort,
        topSym = NONE,
        botSym = NONE,
        notSym = notS,
        andSym = andS,
        orSym = orS,
        xorSym = NONE,
        implSym = NONE,
        iffSym = NONE
      }
    in
      {
        sign = s, pSort = pSort, iSort = iSort,
        topS = topS, botS = botS, notS = notS, andS = andS, orS = orS,
        xorS = xorS, implS = implS, iffS = iffS, extraS = extraS,
        enc = enc, minEnc = minEnc
      }
    end

  fun evalPropTerm (f, env : (Term.var * bool) list, tm : Term.t) : bool =
    case tm of
      Term.Var v =>
        let
          fun find [] = false
            | find ((u, b) :: rest) =
                if Term.compareVar (u, v) = EQUAL then b else find rest
        in
          find env
        end
    | Term.App (sym, args) =>
        if sym = #topS f then true
        else if sym = #botS f then false
        else if sym = #notS f then
          (case args of [a] => not (evalPropTerm (f, env, a)) | _ => false)
        else if sym = #andS f then
          (case args of [a, b] => evalPropTerm (f, env, a) andalso evalPropTerm (f, env, b) | _ => false)
        else if sym = #orS f then
          (case args of [a, b] => evalPropTerm (f, env, a) orelse evalPropTerm (f, env, b) | _ => false)
        else if sym = #xorS f then
          (case args of [a, b] => evalPropTerm (f, env, a) <> evalPropTerm (f, env, b) | _ => false)
        else if sym = #implS f then
          (case args of [a, b] => (not (evalPropTerm (f, env, a))) orelse evalPropTerm (f, env, b) | _ => false)
        else if sym = #iffS f then
          (case args of [a, b] => evalPropTerm (f, env, a) = evalPropTerm (f, env, b) | _ => false)
        else false

  (* Compile a CNF directly into an ROBDD for 3-way cross-verification. *)
  fun vars1To (n : int) : int list =
    List.tabulate (n, fn i => i + 1)

  fun raisesDomain (f : unit -> 'a) : bool =
    (ignore (f ()); false) handle Domain => true

  fun raisesNodeLimit (f : unit -> 'a) : bool =
    (ignore (f ()); false) handle Bdd.NodeLimit => true

  fun cnfToBdd (mgr : Bdd.manager, {numVars = _, clauses} : Sat.cnf) : Bdd.node =
    let
      val nCl = Vector.length clauses
      fun litBdd (l : Sat.lit) : Bdd.node =
        if l > 0 then Bdd.var (mgr, l)
        else Bdd.neg (mgr, Bdd.var (mgr, ~l))
      fun clauseBdd (cl : Sat.clause) : Bdd.node =
        let
          val m = Vector.length cl
          fun loop (j, acc) =
            if j >= m then acc
            else loop (j + 1, Bdd.disj (mgr, acc, litBdd (Vector.sub (cl, j))))
        in
          loop (0, Bdd.zero mgr)
        end
      fun allLoop (i, acc) =
        if i >= nCl then acc
        else allLoop (i + 1, Bdd.conj (mgr, acc, clauseBdd (Vector.sub (clauses, i))))
    in
      allLoop (0, Bdd.one mgr)
    end

  (* ---- Benchmark Generators: Pigeonhole Principle & N-Queens ---- *)

  (* PHP(pigeons, holes): pigeons = m, holes = n (UNSAT whenever m > n). *)
  fun mkPhp (pigeons : int, holes : int) : Sat.cnf =
    let
      fun varId (p, h) = (p - 1) * holes + h
      val numVars = pigeons * holes

      (* At least one hole per pigeon. *)
      fun alClauses p =
        if p > pigeons then []
        else
          let
            fun lits h = if h > holes then [] else varId (p, h) :: lits (h + 1)
          in
            lits 1 :: alClauses (p + 1)
          end

      (* At most one pigeon per hole. *)
      fun amClauses h =
        if h > holes then []
        else
          let
            fun pairsP1 p1 =
              if p1 > pigeons then []
              else
                let
                  fun pairsP2 p2 =
                    if p2 > pigeons then []
                    else [~(varId (p1, h)), ~(varId (p2, h))] :: pairsP2 (p2 + 1)
                in
                  pairsP2 (p1 + 1) @ pairsP1 (p1 + 1)
                end
          in
            pairsP1 1 @ amClauses (h + 1)
          end
    in
      mkCnf (numVars, alClauses 1 @ amClauses 1)
    end

  (* N-Queens CNF: x(r, c) for r, c in 1..n. *)
  fun mkNQueens (n : int) : Sat.cnf =
    let
      fun qVar (r, c) = (r - 1) * n + c
      val numVars = n * n

      fun atMostOne (vs : int list) : int list list =
        case vs of
          [] => []
        | x :: xs =>
            List.map (fn y => [~x, ~y]) xs @ atMostOne xs

      (* At least one queen per row, and at most one per row. *)
      fun rows r =
        if r > n then []
        else
          let
            fun cols c = if c > n then [] else qVar (r, c) :: cols (c + 1)
            val rVars = cols 1
          in
            (rVars :: atMostOne rVars) @ rows (r + 1)
          end

      (* At most one queen per column. *)
      fun colsAll c =
        if c > n then []
        else
          let
            fun rs r = if r > n then [] else qVar (r, c) :: rs (r + 1)
          in
            atMostOne (rs 1) @ colsAll (c + 1)
          end

      (* Diagonals: r - c = d for d in ~(n-1)..(n-1). *)
      fun diag1 d =
        if d > n - 1 then []
        else
          let
            fun collect r =
              if r > n then []
              else
                let val c = r - d
                in if c >= 1 andalso c <= n then qVar (r, c) :: collect (r + 1)
                   else collect (r + 1)
                end
          in
            atMostOne (collect 1) @ diag1 (d + 1)
          end

      (* Anti-diagonals: r + c = s for s in 2..(2*n). *)
      fun diag2 s =
        if s > 2 * n then []
        else
          let
            fun collect r =
              if r > n then []
              else
                let val c = s - r
                in if c >= 1 andalso c <= n then qVar (r, c) :: collect (r + 1)
                   else collect (r + 1)
                end
          in
            atMostOne (collect 1) @ diag2 (s + 1)
          end
    in
      mkCnf (numVars, rows 1 @ colsAll 1 @ diag1 (~(n - 1)) @ diag2 2)
    end

  (* Deterministic LCG random 3-SAT generator. *)
  fun mkRandom3Sat (seed0 : int, numVars : int, numClauses : int) : Sat.cnf =
    let
      val state : int ref = ref seed0
      fun nextRand () : int =
        let
          val next = (!state * 1103515245 + 12345) mod 2147483647
          val pos = if next < 0 then ~next else next
        in
          state := pos;
          pos
        end
      fun pickLit () : int =
        let
          val v = (nextRand () mod numVars) + 1
          val sign = nextRand () mod 2
        in
          if sign = 0 then v else ~v
        end
      fun mkDistinct3 () : int list =
        let
          val l1 = pickLit ()
          val v1 = if l1 < 0 then ~l1 else l1
          fun pick2 () =
            let
              val l = pickLit ()
              val v = if l < 0 then ~l else l
            in
              if v = v1 then pick2 () else (l, v)
            end
          val (l2, v2) = pick2 ()
          fun pick3 () =
            let
              val l = pickLit ()
              val v = if l < 0 then ~l else l
            in
              if v = v1 orelse v = v2 then pick3 () else l
            end
          val l3 = pick3 ()
        in
          [l1, l2, l3]
        end
      fun gen (0, acc) = acc
        | gen (k, acc) = gen (k - 1, mkDistinct3 () :: acc)
    in
      mkCnf (numVars, gen (numClauses, []))
    end

  fun eqCnf (a : Sat.cnf, b : Sat.cnf) : bool =
    #numVars a = #numVars b andalso
    Vector.length (#clauses a) = Vector.length (#clauses b) andalso
    let
      val n = Vector.length (#clauses a)
      fun eqCl (c1 : Sat.clause, c2 : Sat.clause) : bool =
        Vector.length c1 = Vector.length c2 andalso
        let
          val m = Vector.length c1
          fun loop j =
            if j >= m then true
            else Vector.sub (c1, j) = Vector.sub (c2, j) andalso loop (j + 1)
        in
          loop 0
        end
      fun loop i =
        if i >= n then true
        else eqCl (Vector.sub (#clauses a, i), Vector.sub (#clauses b, i)) andalso loop (i + 1)
    in
      loop 0
    end

  (* ---- 1. Validation & DIMACS Codec ---- *)

  fun testValidationAndDimacs () =
    let
      val () = check ("defaultBudget.maxConflicts = 100000",
                      #maxConflicts Sat.defaultBudget = 100000)
      val () = check ("defaultBudget.maxDecisions = 500000",
                      #maxDecisions Sat.defaultBudget = 500000)
      val () = check ("maxDimacsClauses = 1000000",
                      Sat.maxDimacsClauses = 1000000)

      (* Valid CNFs *)
      val emptyCnf = mkCnf (0, [])
      val emptyClauseCnf = mkCnf (0, [[]])
      val sampleCnf = mkCnf (3, [[1, ~2, 3], [~1, 2], [~3]])
      val () = Sat.validateCnf emptyCnf
      val () = Sat.validateCnf emptyClauseCnf
      val () = Sat.validateCnf sampleCnf

      (* Invalid CNFs rejected by validateCnf *)
      val () = check ("validateCnf negative numVars",
                      raisesLogicError (fn () => Sat.validateCnf (mkCnf (~1, []))))
      val () = check ("validateCnf zero literal",
                      raisesLogicError (fn () => Sat.validateCnf (mkCnf (2, [[1, 0]]))))
      val () = check ("validateCnf positive out of range",
                      raisesLogicError (fn () => Sat.validateCnf (mkCnf (2, [[3]]))))
      val () = check ("validateCnf negative out of range",
                      raisesLogicError (fn () => Sat.validateCnf (mkCnf (2, [[~3]]))))
      val () = check ("validateCnf huge numVars",
                      raisesLogicError (fn () => Sat.validateCnf (mkCnf (10000000, []))))

      (* Canonical toDimacs + parseDimacs round-trip *)
      val dimacsEmpty = Sat.toDimacs emptyCnf
      val () = check ("toDimacs empty", dimacsEmpty = "p cnf 0 0\n")
      val () = check ("parseDimacs empty roundtrip",
                      eqCnf (Sat.parseDimacs dimacsEmpty, emptyCnf))

      val dimacsEmptyCl = Sat.toDimacs emptyClauseCnf
      val () = check ("toDimacs empty clause", dimacsEmptyCl = "p cnf 0 1\n0\n")
      val () = check ("parseDimacs empty clause roundtrip",
                      eqCnf (Sat.parseDimacs dimacsEmptyCl, emptyClauseCnf))

      val dimacsSample = Sat.toDimacs sampleCnf
      val () = check ("toDimacs uses ASCII minus, not SML tilde",
                      dimacsSample = "p cnf 3 3\n1 -2 3 0\n-1 2 0\n-3 0\n")
      val () = check ("parseDimacs sample roundtrip",
                      eqCnf (Sat.parseDimacs dimacsSample, sampleCnf))

      (* Comments, multi-line clauses, multiple clauses per line, CRLF, trailing '%' EOF *)
      val messy =
        "c Leading comment\r\n" ^
        "c---banner-comment---\n" ^
        "c\n" ^
        "\n" ^
        "  p   cnf   3   3  \r\n" ^
        "c Mid-body comment\n" ^
        "c===section===\n" ^
        "1\n -2\t3 0  -1 2 0\n" ^
        "-3\n0\n" ^
        "%\n0\nignored garbage after percent\n"
      val () = check ("parseDimacs messy + comments + % EOF",
                      eqCnf (Sat.parseDimacs messy, sampleCnf))

      (* Malformed and bomb DIMACS inputs *)
      val () = check ("DIMACS bomb 100M x 100M rejected",
                      raisesLogicError (fn () => Sat.parseDimacs "p cnf 100000000 100000000\n"))
      val () = check ("DIMACS bomb huge clauses rejected",
                      raisesLogicError (fn () => Sat.parseDimacs "p cnf 10 2000000\n"))
      val () = check ("DIMACS bomb huge vars rejected",
                      raisesLogicError (fn () => Sat.parseDimacs "p cnf 2000000 1\n"))
      val () = check ("DIMACS overflow bomb rejected",
                      raisesLogicError (fn () => Sat.parseDimacs "p cnf 9999999999999999999999999 1\n"))
      val () = check ("DIMACS negative numVars rejected",
                      raisesLogicError (fn () => Sat.parseDimacs "p cnf -1 0\n"))
      val () = check ("DIMACS negative numClauses rejected",
                      raisesLogicError (fn () => Sat.parseDimacs "p cnf 1 -1\n"))
      val () = check ("DIMACS missing header rejected",
                      raisesLogicError (fn () => Sat.parseDimacs "1 2 0\n"))
      val () = check ("DIMACS wrong format rejected",
                      raisesLogicError (fn () => Sat.parseDimacs "p sat 2 1\n1 2 0\n"))
      val () = check ("DIMACS extra header token rejected",
                      raisesLogicError (fn () => Sat.parseDimacs "p cnf 2 1 99\n1 2 0\n"))
      val () = check ("DIMACS out-of-range positive lit rejected",
                      raisesLogicError (fn () => Sat.parseDimacs "p cnf 2 1\n3 0\n"))
      val () = check ("DIMACS out-of-range negative lit rejected",
                      raisesLogicError (fn () => Sat.parseDimacs "p cnf 2 1\n-3 0\n"))
      val () = check ("DIMACS -0 rejected",
                      raisesLogicError (fn () => Sat.parseDimacs "p cnf 2 1\n-0\n"))
      val () = check ("DIMACS unterminated clause at EOF rejected",
                      raisesLogicError (fn () => Sat.parseDimacs "p cnf 2 1\n1 2\n"))
      val () = check ("DIMACS unterminated clause before % rejected",
                      raisesLogicError (fn () => Sat.parseDimacs "p cnf 2 1\n1 2 %\n"))
      val () = check ("DIMACS clause count too few rejected",
                      raisesLogicError (fn () => Sat.parseDimacs "p cnf 2 2\n1 2 0\n"))
      val () = check ("DIMACS clause count too many rejected",
                      raisesLogicError (fn () => Sat.parseDimacs "p cnf 2 1\n1 0\n2 0\n"))
      val () = check ("Sat.maxDimacsBytes = 1048576", Sat.maxDimacsBytes = 1048576)
      val () = check ("DIMACS parseDimacsWithLimit enforces cap including comment lines",
                      raisesLogicError (fn () =>
                        Sat.parseDimacsWithLimit 128
                          ("c " ^ CharVector.tabulate (200, fn _ => #"a") ^ "\np cnf 1 1\n1 0\n")))
      val () = check ("DIMACS parseDimacsWithLimit accepts input within cap",
                      eqCnf (Sat.parseDimacsWithLimit 128 "c ok\np cnf 2 1\n1 2 0\n",
                             {numVars = 2, clauses = Vector.fromList [Vector.fromList [1, 2]]}))
    in
      ()
    end

  (* ---- 2. Tseitin Term <-> Cnf Bridge ---- *)

  fun testTseitinAndCnfToTerm () =
    let
      val f = mkFullPropFixture ()
      val enc = #enc f
      val minEnc = #minEnc f

      val vp = Term.mkVar ("p", #pSort f)
      val vq = Term.mkVar ("q", #pSort f)
      val vr = Term.mkVar ("r", #pSort f)
      val p = Term.Var vp
      val q = Term.Var vq
      val r = Term.Var vr
      val tTop = Term.mkConst (#topS f)
      val tBot = Term.mkConst (#botS f)

      fun tNot a = Term.App (#notS f, [a])
      fun tAnd (a, b) = Term.App (#andS f, [a, b])
      fun tOr (a, b) = Term.App (#orS f, [a, b])
      fun tXor (a, b) = Term.App (#xorS f, [a, b])
      fun tImpl (a, b) = Term.App (#implS f, [a, b])
      fun tIff (a, b) = Term.App (#iffS f, [a, b])

      (* Verify full 8-row truth-table equivalence between Term and Tseitin CNF *)
      fun checkTruthTable (label : string, tm : Term.t) : unit =
        let
          val (cnf0, varMap) = Sat.tseitinFromTerm (enc, tm)
          val () = Sat.validateCnf cnf0
          fun findVarIdx v =
            let
              fun loop [] = NONE
                | loop ((u, idx) :: rest) =
                    if Term.compareVar (u, v) = EQUAL then SOME idx else loop rest
            in
              loop varMap
            end
          val bools = [false, true]
          fun checkRow (bp, bq, br) =
            let
              val env = [(vp, bp), (vq, bq), (vr, br)]
              val expected = evalPropTerm (f, env, tm)
              fun assump (v, b) =
                case findVarIdx v of
                  NONE => []
                | SOME idx => [mkClause [if b then idx else ~idx]]
              val extra = assump (vp, bp) @ assump (vq, bq) @ assump (vr, br)
              val combined : Sat.cnf = {
                numVars = #numVars cnf0,
                clauses = Vector.concat [#clauses cnf0, Vector.fromList extra]
              }
              val satRes =
                case Sat.solveCdcl Sat.defaultBudget combined of
                  Sat.CdclSat m => (check (label ^ " row model valid", Sat.verifyModel (combined, m)); true)
                | Sat.CdclUnsat pf => (check (label ^ " row RUP valid", Sat.verifyRupProof (combined, pf)); false)
                | Sat.CdclUnknown _ => false
            in
              check (label ^ " truth table match", satRes = expected)
            end
        in
          List.app (fn bp =>
            List.app (fn bq =>
              List.app (fn br => checkRow (bp, bq, br)) bools) bools) bools
        end

      (* Test all connectives: NOT, AND, OR, XOR, IMPL, IFF, TOP, BOT *)
      val f1 = tXor (tAnd (p, q), tImpl (q, r))
      val f2 = tIff (tOr (p, tNot q), tXor (r, tTop))
      val f3 = tAnd (tOr (p, tBot), tImpl (tXor (p, q), tIff (q, r)))
      val () = checkTruthTable ("xor-and-impl", f1)
      val () = checkTruthTable ("iff-or-not-top", f2)
      val () = checkTruthTable ("and-bot-xor-iff", f3)

      (* Tautologies: negation must be UNSAT *)
      val deMorgan = tIff (tNot (tAnd (p, q)), tOr (tNot p, tNot q))
      val peirce = tImpl (tImpl (tImpl (p, q), p), p)
      val xorDef = tIff (tXor (p, q), tAnd (tOr (p, q), tNot (tAnd (p, q))))
      val contra = tIff (p, tNot p)

      fun checkUnsatTerm (label : string, tm : Term.t) : unit =
        let
          val (cnf0, _) = Sat.tseitinFromTerm (enc, tm)
        in
          case (Sat.solveDpll Sat.defaultBudget cnf0, Sat.solveCdcl Sat.defaultBudget cnf0) of
            (Sat.DpllUnsat dpf, Sat.CdclUnsat rpf) =>
              (check (label ^ " DPLL proof", Sat.verifyDpllProof (cnf0, dpf));
               check (label ^ " CDCL RUP proof", Sat.verifyRupProof (cnf0, rpf)))
          | _ => check (label ^ " expected UNSAT", false)
        end

      val () = checkUnsatTerm ("not deMorgan", tNot deMorgan)
      val () = checkUnsatTerm ("not peirce", tNot peirce)
      val () = checkUnsatTerm ("not xorDef", tNot xorDef)
      val () = checkUnsatTerm ("contradiction p <-> ~p", contra)
      val () = checkUnsatTerm ("bot constant", tBot)

      (* Top constant is SAT *)
      val (cnfTop, vmTop) = Sat.tseitinFromTerm (enc, tTop)
      val () = check ("top varMap empty", List.null vmTop)
      val () = check ("top SAT",
                      case Sat.solveCdcl Sat.defaultBudget cnfTop of
                        Sat.CdclSat m => Sat.verifyModel (cnfTop, m)
                      | _ => false)

      (* cnfToTerm round-trip with full and minimal prop_encoding *)
      val testCnf = mkCnf (3, [[1, ~2], [~1, 2, 3], [~3]])
      val revNames = [(1, vp), (2, vq), (3, vr)]
      val tmFull = Sat.cnfToTerm (enc, revNames, testCnf)
      val tmMin = Sat.cnfToTerm (minEnc, revNames, testCnf)
      val mgr = Bdd.createWithLimit {maxNodes = 4096}
      val (bFull, _) = Sat.bddFromTerm (mgr, enc, tmFull)
      val (bMin, _) = Sat.bddFromTerm (mgr, minEnc, tmMin)
      val bDirect = cnfToBdd (mgr, testCnf)
      val () = check ("cnfToTerm full == direct BDD", bFull = bDirect)
      val () = check ("cnfToTerm min == direct BDD", bMin = bDirect)

      (* Empty CNF and empty clause in cnfToTerm (with and without topSym/botSym) *)
      val tmEmptyFull = Sat.cnfToTerm (enc, revNames, mkCnf (0, []))
      val tmEmptyMin = Sat.cnfToTerm (minEnc, revNames, mkCnf (0, []))
      val tmBotFull = Sat.cnfToTerm (enc, revNames, mkCnf (0, [[]]))
      val tmBotMin = Sat.cnfToTerm (minEnc, revNames, mkCnf (0, [[]]))
      val (bEF, _) = Sat.bddFromTerm (mgr, enc, tmEmptyFull)
      val (bEM, _) = Sat.bddFromTerm (mgr, minEnc, tmEmptyMin)
      val (bBF, _) = Sat.bddFromTerm (mgr, enc, tmBotFull)
      val (bBM, _) = Sat.bddFromTerm (mgr, minEnc, tmBotMin)
      val () = check ("cnfToTerm empty full is True", bEF = Bdd.one mgr)
      val () = check ("cnfToTerm empty min is True", bEM = Bdd.one mgr)
      val () = check ("cnfToTerm empty clause full is False", bBF = Bdd.zero mgr)
      val () = check ("cnfToTerm empty clause min is False", bBM = Bdd.zero mgr)

      (* Error handling on wrong sort / unsupported symbol *)
      val wrongSortVar = Term.Var (Term.mkVar ("x", #iSort f))
      val unsupportedTerm = Term.App (#extraS f, [p])
      val () = check ("tseitin rejects wrong sort",
                      raisesLogicError (fn () => Sat.tseitinFromTerm (enc, wrongSortVar)))
      val () = check ("tseitin rejects unsupported symbol",
                      raisesLogicError (fn () => Sat.tseitinFromTerm (enc, unsupportedTerm)))
      val () = check ("tseitin rejects xor when xorSym = NONE",
                      raisesLogicError (fn () => Sat.tseitinFromTerm (minEnc, tXor (p, q))))
    in
      ()
    end

  (* ---- 3. Classic DPLL, Production CDCL & ROBDD on PHP, N-Queens & Edge Cases ---- *)

  fun testBenchmarksAndEdgeCases () =
    let
      (* Edge cases: empty CNF, empty clause, tautology-only, duplicates, pure literals, level-0 chain *)
      val edgeCases : (string * Sat.cnf * bool) list = [
        ("empty-cnf", mkCnf (0, []), true),
        ("vars-no-clauses", mkCnf (5, []), true),
        ("empty-clause", mkCnf (0, [[]]), false),
        ("sig-doc-example", mkCnf (1, [[1], [~1]]), false),
        ("tautology-only", mkCnf (2, [[1, ~1], [2, ~2, 1]]), true),
        ("duplicate-lits-unsat", mkCnf (1, [[1, 1], [~1, ~1]]), false),
        ("duplicate-lits-sat", mkCnf (2, [[1, 1, 2], [~2, ~2]]), true),
        ("pure-literals-sat", mkCnf (4, [[1, 2], [1, ~2], [3, 4], [3, ~4]]), true),
        ("pure-literal-plus-unsat-core", mkCnf (3, [[3, 1], [3, 2], [1, 2], [1, ~2], [~1, 2], [~1, ~2]]), false),
        ("level0-unit-chain-unsat", mkCnf (4, [[1], [~1, 2], [~2, 3], [~3, 4], [~4]]), false),
        ("level0-unit-chain-sat", mkCnf (4, [[1], [~1, 2], [~2, 3], [~3, 4]]), true)
      ]

      fun checkEdge (label, cnf0, expSat) =
        let
          val mgr = Bdd.createWithLimit {maxNodes = 4096}
          val b = cnfToBdd (mgr, cnf0)
          val bSat = not (b = Bdd.zero mgr)
          val () = check (label ^ " BDD agrees", bSat = expSat)
          val () =
            case Sat.solveDpll Sat.defaultBudget cnf0 of
              Sat.DpllSat m =>
                (check (label ^ " DPLL expects SAT", expSat);
                 check (label ^ " DPLL model valid", Sat.verifyModel (cnf0, m)))
            | Sat.DpllUnsat pf =>
                (check (label ^ " DPLL expects UNSAT", not expSat);
                 check (label ^ " DPLL proof valid", Sat.verifyDpllProof (cnf0, pf)))
            | Sat.DpllUnknown _ => check (label ^ " DPLL unknown", false)
          val () =
            case Sat.solveCdcl Sat.defaultBudget cnf0 of
              Sat.CdclSat m =>
                (check (label ^ " CDCL expects SAT", expSat);
                 check (label ^ " CDCL model valid", Sat.verifyModel (cnf0, m)))
            | Sat.CdclUnsat pf =>
                (check (label ^ " CDCL expects UNSAT", not expSat);
                 check (label ^ " CDCL RUP valid", Sat.verifyRupProof (cnf0, pf)))
            | Sat.CdclUnknown _ => check (label ^ " CDCL unknown", false)
        in
          ()
        end

      val () = List.app checkEdge edgeCases

      (* Pigeonhole Principle: PHP(3,2), PHP(4,3), PHP(5,4) *)
      val php32 = mkPhp (3, 2)
      val php43 = mkPhp (4, 3)
      val php54 = mkPhp (5, 4)

      val () = checkEdge ("PHP(3,2)", php32, false)
      val () = checkEdge ("PHP(4,3)", php43, false)

      (* PHP(5,4): CDCL + RUP + DPLL + DPLL proof *)
      val () =
        case Sat.solveCdcl Sat.defaultBudget php54 of
          Sat.CdclUnsat pf =>
            (check ("PHP(5,4) CDCL RUP non-empty", not (List.null (#lemmas pf)));
             check ("PHP(5,4) CDCL RUP verified", Sat.verifyRupProof (php54, pf)))
        | _ => check ("PHP(5,4) CDCL expected UNSAT", false)

      val () =
        case Sat.solveDpll Sat.defaultBudget php54 of
          Sat.DpllUnsat pf =>
            check ("PHP(5,4) DPLL proof verified", Sat.verifyDpllProof (php54, pf))
        | _ => check ("PHP(5,4) DPLL expected UNSAT", false)

      (* PHP(6,5): CDCL + RUP verification *)
      val php65 = mkPhp (6, 5)
      val () =
        case Sat.solveCdcl Sat.defaultBudget php65 of
          Sat.CdclUnsat pf =>
            check ("PHP(6,5) CDCL RUP verified", Sat.verifyRupProof (php65, pf))
        | _ => check ("PHP(6,5) CDCL expected UNSAT", false)

      (* N-Queens: N=3 (0 solns), N=4 (2 solns), N=5 (10 solns), N=6 (4 solns) *)
      fun checkQueens (n : int, expectedCount : int) =
        let
          val qCnf = mkNQueens n
          val expSat = expectedCount > 0
          val lbl = Int.toString n ^ "-Queens"
          val () =
            case Sat.solveDpll Sat.defaultBudget qCnf of
              Sat.DpllSat m =>
                (check (lbl ^ " DPLL SAT", expSat);
                 check (lbl ^ " DPLL model valid", Sat.verifyModel (qCnf, m)))
            | Sat.DpllUnsat pf =>
                (check (lbl ^ " DPLL UNSAT", not expSat);
                 check (lbl ^ " DPLL proof valid", Sat.verifyDpllProof (qCnf, pf)))
            | Sat.DpllUnknown _ => check (lbl ^ " DPLL unknown", false)
          val () =
            case Sat.solveCdcl Sat.defaultBudget qCnf of
              Sat.CdclSat m =>
                (check (lbl ^ " CDCL SAT", expSat);
                 check (lbl ^ " CDCL model valid", Sat.verifyModel (qCnf, m)))
            | Sat.CdclUnsat pf =>
                (check (lbl ^ " CDCL UNSAT", not expSat);
                 check (lbl ^ " CDCL RUP valid", Sat.verifyRupProof (qCnf, pf)))
            | Sat.CdclUnknown _ => check (lbl ^ " CDCL unknown", false)
          val mgr = Bdd.createWithLimit {maxNodes = 50000}
          val b = cnfToBdd (mgr, qCnf)
          val cnt = Bdd.satCount (mgr, vars1To (#numVars qCnf), b)
          val () = check (lbl ^ " BDD exact solution count",
                          cnt = IntInf.fromInt expectedCount)
        in
          ()
        end

      val () = checkQueens (3, 0)
      val () = checkQueens (4, 2)
      val () = checkQueens (5, 10)
      val () = checkQueens (6, 4)

      (* Solver budget enforcement *)
      val tinyBudget : Sat.solver_budget = {maxConflicts = 1, maxDecisions = 1000}
      val () = check ("DPLL respects maxConflicts budget",
                      case Sat.solveDpll tinyBudget php43 of
                        Sat.DpllUnknown _ => true
                      | _ => false)
      val () = check ("CDCL respects maxConflicts budget",
                      case Sat.solveCdcl tinyBudget php54 of
                        Sat.CdclUnknown _ => true
                      | _ => false)
      val tinyDec : Sat.solver_budget = {maxConflicts = 1000, maxDecisions = 1}
      val () = check ("DPLL respects maxDecisions budget",
                      case Sat.solveDpll tinyDec php43 of
                        Sat.DpllUnknown _ => true
                      | _ => false)
      val () = check ("CDCL respects maxDecisions budget",
                      case Sat.solveCdcl tinyDec php54 of
                        Sat.CdclUnknown _ => true
                      | _ => false)
      val () = check ("negative budget raises LogicError (DPLL)",
                      raisesLogicError (fn () =>
                        Sat.solveDpll {maxConflicts = ~1, maxDecisions = 10} php32))
      val () = check ("negative budget raises LogicError (CDCL)",
                      raisesLogicError (fn () =>
                        Sat.solveCdcl {maxConflicts = 10, maxDecisions = ~1} php32))
    in
      ()
    end

  (* ---- 4. Random 3-SAT 3-Way Differential Cross-Verification ---- *)

  fun testRandom3Sat () =
    let
      val satCount : int ref = ref 0
      val unsatCount : int ref = ref 0

      fun runBatch (i : int, total : int, numVars : int, numClauses : int, withBdd : bool) =
        if i >= total then ()
        else
          let
            val seed = 1009 + i * 7919 + numVars * 31 + numClauses * 17
            val cnf0 = mkRandom3Sat (seed, numVars, numClauses)
            val lbl = "r3sat(" ^ Int.toString numVars ^ "," ^ Int.toString numClauses ^ ")#" ^ Int.toString i
            val cdclRes = Sat.solveCdcl Sat.defaultBudget cnf0
            val dpllRes = Sat.solveDpll Sat.defaultBudget cnf0
            val isSatCdcl =
              case cdclRes of
                Sat.CdclSat m =>
                  (check (lbl ^ " CDCL model valid", Sat.verifyModel (cnf0, m)); true)
              | Sat.CdclUnsat pf =>
                  (check (lbl ^ " CDCL RUP valid", Sat.verifyRupProof (cnf0, pf)); false)
              | Sat.CdclUnknown _ =>
                  (check (lbl ^ " CDCL unexpected Unknown", false); false)
            val isSatDpll =
              case dpllRes of
                Sat.DpllSat m =>
                  (check (lbl ^ " DPLL model valid", Sat.verifyModel (cnf0, m)); true)
              | Sat.DpllUnsat pf =>
                  (check (lbl ^ " DPLL proof valid", Sat.verifyDpllProof (cnf0, pf)); false)
              | Sat.DpllUnknown _ =>
                  (check (lbl ^ " DPLL unexpected Unknown", false); false)
            val () = check (lbl ^ " DPLL == CDCL", isSatDpll = isSatCdcl)
            val () =
              if isSatCdcl then satCount := !satCount + 1
              else unsatCount := !unsatCount + 1
            val () =
              if withBdd then
                let
                  val mgr = Bdd.createWithLimit {maxNodes = 40000}
                  val b = cnfToBdd (mgr, cnf0)
                  val cnt = Bdd.satCount (mgr, vars1To numVars, b)
                  val isSatBdd = IntInf.> (cnt, IntInf.fromInt 0)
                in
                  check (lbl ^ " BDD == CDCL", isSatBdd = isSatCdcl);
                  check (lbl ^ " Bdd.satOne agrees",
                         Option.isSome (Bdd.satOne (mgr, b)) = isSatCdcl)
                end
              else
                ()
          in
            runBatch (i + 1, total, numVars, numClauses, withBdd)
          end

      (* 15 under-constrained / transition instances (12 vars, 45 clauses) + BDD *)
      val () = runBatch (0, 15, 12, 45, true)
      (* 15 phase-transition instances (12 vars, 55 clauses) + BDD *)
      val () = runBatch (0, 15, 12, 55, true)
      (* 10 over-constrained mostly UNSAT instances (12 vars, 70 clauses) + BDD *)
      val () = runBatch (0, 10, 12, 70, true)

      (* Larger 45-variable phase-transition instances exercising CDCL restarts + VSIDS *)
      fun runCdclLarge (i : int) =
        if i >= 10 then ()
        else
          let
            val cnf0 = mkRandom3Sat (50000 + i * 3571, 45, 195)
            val lbl = "r3sat-large#" ^ Int.toString i
          in
            (case Sat.solveCdcl Sat.defaultBudget cnf0 of
               Sat.CdclSat m =>
                 (satCount := !satCount + 1;
                  check (lbl ^ " CDCL model valid", Sat.verifyModel (cnf0, m)))
             | Sat.CdclUnsat pf =>
                 (unsatCount := !unsatCount + 1;
                  check (lbl ^ " CDCL RUP valid", Sat.verifyRupProof (cnf0, pf)))
             | Sat.CdclUnknown _ =>
                 check (lbl ^ " CDCL unexpected Unknown", false));
            runCdclLarge (i + 1)
          end
      val () = runCdclLarge 0

      val () = check ("random 3-SAT covered SAT instances", !satCount >= 10)
      val () = check ("random 3-SAT covered UNSAT instances", !unsatCount >= 10)
    in
      ()
    end

  (* ---- 5. Tamper Tests for Model, DPLL Proof, and RUP Proof Verifiers ---- *)

  fun testTamperRejection () =
    let
      val satCnf = mkCnf (2, [[1, 2], [~1, 2]])
      val unsatCnf = mkCnf (2, [[1, 2], [1, ~2], [~1, 2], [~1, ~2]])

      (* Model tampering *)
      val () = check ("verifyModel valid", Sat.verifyModel (satCnf, [(1, false), (2, true)]))
      val () = check ("verifyModel rejects wrong assignment",
                      not (Sat.verifyModel (satCnf, [(1, true), (2, false)])))
      val () = check ("verifyModel rejects empty model",
                      not (Sat.verifyModel (satCnf, [])))
      val () = check ("verifyModel rejects conflicting duplicate var",
                      not (Sat.verifyModel (satCnf, [(1, true), (1, false), (2, true)])))
      val () = check ("verifyModel rejects out-of-range var 0",
                      not (Sat.verifyModel (satCnf, [(0, true), (1, true), (2, true)])))
      val () = check ("verifyModel rejects out-of-range var 3",
                      not (Sat.verifyModel (satCnf, [(1, true), (2, true), (3, true)])))
      val () = check ("verifyModel rejects invalid CNF",
                      not (Sat.verifyModel (mkCnf (1, [[2]]), [(1, true)])))

      (* DPLL proof tampering *)
      val validDpllPf =
        Sat.DpllSplit (1,
          Sat.DpllUnit (2, 2, Sat.DpllConflict 3),
          Sat.DpllUnit (2, 0, Sat.DpllConflict 1))
      val () = check ("verifyDpllProof accepts valid proof",
                      Sat.verifyDpllProof (unsatCnf, validDpllPf))
      val () = check ("verifyDpllProof rejects wrong conflict index",
                      not (Sat.verifyDpllProof (unsatCnf,
                        Sat.DpllSplit (1,
                          Sat.DpllUnit (2, 2, Sat.DpllConflict 0),
                          Sat.DpllUnit (2, 0, Sat.DpllConflict 1)))))
      val () = check ("verifyDpllProof rejects out-of-bounds conflict index",
                      not (Sat.verifyDpllProof (unsatCnf, Sat.DpllConflict 99)))
      val () = check ("verifyDpllProof rejects unfalsified root conflict",
                      not (Sat.verifyDpllProof (unsatCnf, Sat.DpllConflict 0)))
      val () = check ("verifyDpllProof rejects non-unit DpllUnit",
                      not (Sat.verifyDpllProof (unsatCnf, Sat.DpllUnit (1, 0, Sat.DpllConflict 3))))
      val () = check ("verifyDpllProof rejects duplicate split variable",
                      not (Sat.verifyDpllProof (unsatCnf,
                        Sat.DpllSplit (1,
                          Sat.DpllSplit (1, Sat.DpllConflict 2, Sat.DpllConflict 3),
                          Sat.DpllUnit (2, 0, Sat.DpllConflict 1)))))
      val () = check ("verifyDpllProof rejects out-of-range split var",
                      not (Sat.verifyDpllProof (unsatCnf,
                        Sat.DpllSplit (5, Sat.DpllConflict 0, Sat.DpllConflict 1))))
      val () = check ("verifyDpllProof rejects wrong unit literal",
                      not (Sat.verifyDpllProof (unsatCnf,
                        Sat.DpllSplit (1,
                          Sat.DpllUnit (~2, 2, Sat.DpllConflict 3),
                          Sat.DpllUnit (2, 0, Sat.DpllConflict 1)))))

      (* RUP proof tampering *)
      val validRup : Sat.rup_proof = {lemmas = [mkClause [1], mkClause []]}
      val () = check ("verifyRupProof accepts valid RUP",
                      Sat.verifyRupProof (unsatCnf, validRup))
      val () = check ("verifyRupProof rejects empty lemma list",
                      not (Sat.verifyRupProof (unsatCnf, {lemmas = []})))
      val () = check ("verifyRupProof rejects missing empty clause",
                      not (Sat.verifyRupProof (unsatCnf, {lemmas = [mkClause [1]]})))
      val () = check ("verifyRupProof rejects direct empty clause without intermediate lemma",
                      not (Sat.verifyRupProof (unsatCnf, {lemmas = [mkClause []]})))
      val () = check ("verifyRupProof rejects non-RUP lemma on SAT formula",
                      not (Sat.verifyRupProof (satCnf, {lemmas = [mkClause [~2], mkClause []]})))
      val () = check ("verifyRupProof rejects out-of-range literal in lemma",
                      not (Sat.verifyRupProof (unsatCnf, {lemmas = [mkClause [99], mkClause []]})))
      val () = check ("verifyRupProof rejects zero literal in lemma",
                      not (Sat.verifyRupProof (unsatCnf, {lemmas = [mkClause [0], mkClause []]})))

      (* Tamper with a real PHP(4,3) RUP proof by dropping a lemma *)
      val php43 = mkPhp (4, 3)
      val () =
        case Sat.solveCdcl Sat.defaultBudget php43 of
          Sat.CdclUnsat {lemmas} =>
            (check ("PHP(4,3) original RUP valid", Sat.verifyRupProof (php43, {lemmas = lemmas}));
             check ("PHP(4,3) truncated RUP rejected",
                    not (Sat.verifyRupProof (php43, {lemmas = [mkClause []]})));
             check ("PHP(4,3) corrupted lemma rejected",
                    not (Sat.verifyRupProof (php43, {lemmas = mkClause [1] :: lemmas}))))
        | _ => check ("PHP(4,3) expected UNSAT", false)
    in
      ()
    end

  (* ---- 6. Canonical Hash-Consed ROBDDs & maxNodes Bomb Guard ---- *)

  fun testRobdd () =
    let
      (* Manager validation *)
      val () = check ("createWithLimit rejects maxNodes = 0",
                      raisesDomain (fn () => Bdd.createWithLimit {maxNodes = 0}))
      val () = check ("createWithLimit rejects maxNodes = 1",
                      raisesDomain (fn () => Bdd.createWithLimit {maxNodes = 1}))

      val mgr = Bdd.createWithLimit {maxNodes = 10000}
      val () = check ("initial nodeCount = 2", Bdd.nodeCount mgr = 2)
      val bF = Bdd.zero mgr
      val bT = Bdd.one mgr
      val () = check ("zero <> one", bF <> bT)
      val () = check ("neg zero = one", Bdd.neg (mgr, bF) = bT)
      val () = check ("neg one = zero", Bdd.neg (mgr, bT) = bF)

      (* Exhaustive truth table check on all 5 binary operations over terminals *)
      val pairs = [(false, false), (false, true), (true, false), (true, true)]
      fun toB true = bT | toB false = bF
      fun checkOp (name, oper, sem) =
        List.app (fn (a, b) =>
          check ("terminal " ^ name,
                 oper (mgr, toB a, toB b) = toB (sem (a, b))))
          pairs
      val () = checkOp ("conj", Bdd.conj, fn (a, b) => a andalso b)
      val () = checkOp ("disj", Bdd.disj, fn (a, b) => a orelse b)
      val () = checkOp ("xor", Bdd.xor, fn (a, b) => a <> b)
      val () = checkOp ("imp", Bdd.imp, fn (a, b) => (not a) orelse b)
      val () = checkOp ("iff", Bdd.iff, fn (a, b) => a = b)

      (* Algebraic identities & hash-consing canonical identity *)
      val x1 = Bdd.var (mgr, 1)
      val x2 = Bdd.var (mgr, 2)
      val x3 = Bdd.var (mgr, 3)
      val nBefore = Bdd.nodeCount mgr
      val x1Again = Bdd.var (mgr, 1)
      val () = check ("hash-consing reuses x1", x1 = x1Again)
      val () = check ("hash-consing adds 0 nodes", Bdd.nodeCount mgr = nBefore)
      val () = check ("double negation canonical",
                      Bdd.neg (mgr, Bdd.neg (mgr, x1)) = x1)
      val () = check ("and commutativity",
                      Bdd.conj (mgr, x1, x2) = Bdd.conj (mgr, x2, x1))
      val () = check ("or associativity",
                      Bdd.disj (mgr, Bdd.disj (mgr, x1, x2), x3)
                      = Bdd.disj (mgr, x1, Bdd.disj (mgr, x2, x3)))
      val () = check ("distributivity",
                      Bdd.conj (mgr, x1, Bdd.disj (mgr, x2, x3))
                      = Bdd.disj (mgr, Bdd.conj (mgr, x1, x2), Bdd.conj (mgr, x1, x3)))
      val () = check ("De Morgan",
                      Bdd.neg (mgr, Bdd.conj (mgr, x1, x2))
                      = Bdd.disj (mgr, Bdd.neg (mgr, x1), Bdd.neg (mgr, x2)))
      val () = check ("imp == ~a \\/ b",
                      Bdd.imp (mgr, x1, x2) = Bdd.disj (mgr, Bdd.neg (mgr, x1), x2))
      val () = check ("iff == ~(a (+) b)",
                      Bdd.iff (mgr, x1, x2) = Bdd.neg (mgr, Bdd.xor (mgr, x1, x2)))
      val () = check ("xor self == False", Bdd.xor (mgr, x1, x1) = bF)
      val () = check ("iff self == True", Bdd.iff (mgr, x1, x1) = bT)

      (* Restrict / Shannon expansion *)
      val formula =
        Bdd.xor (mgr, Bdd.conj (mgr, x1, x2), Bdd.imp (mgr, x2, x3))
      val fLo = Bdd.restrict (mgr, formula, 2, false)
      val fHi = Bdd.restrict (mgr, formula, 2, true)
      val shannon =
        Bdd.disj (mgr,
          Bdd.conj (mgr, x2, fHi),
          Bdd.conj (mgr, Bdd.neg (mgr, x2), fLo))
      val () = check ("Shannon expansion identity", formula = shannon)
      val () = check ("restrict absent var is no-op",
                      Bdd.restrict (mgr, formula, 5, true) = formula)

      (* Existential & universal quantifier elimination *)
      val () = check ("exists x1. (x1 /\\ x2) == x2",
                      Bdd.exists (mgr, [1], Bdd.conj (mgr, x1, x2)) = x2)
      val () = check ("forall x1. (x1 \\/ x2) == x2",
                      Bdd.forall (mgr, [1], Bdd.disj (mgr, x1, x2)) = x2)
      val () = check ("exists x1. (x1 (+) x2) == True",
                      Bdd.exists (mgr, [1], Bdd.xor (mgr, x1, x2)) = bT)
      val () = check ("forall x1. (x1 (+) x2) == False",
                      Bdd.forall (mgr, [1], Bdd.xor (mgr, x1, x2)) = bF)
      val () = check ("quantifier duality forall == ~exists~",
                      Bdd.forall (mgr, [2], formula)
                      = Bdd.neg (mgr, Bdd.exists (mgr, [2], Bdd.neg (mgr, formula))))

      (* Exact IntInf satCount: 2^50, 2^49, 2^48, parity 2^19 *)
      fun pow2 (0, acc) = acc
        | pow2 (k, acc) = pow2 (k - 1, IntInf.* (acc, IntInf.fromInt 2))
      val p50 = pow2 (50, IntInf.fromInt 1)
      val p49 = pow2 (49, IntInf.fromInt 1)
      val p48 = pow2 (48, IntInf.fromInt 1)
      val vars50 = vars1To 50
      val () = check ("satCount True 50 vars = 2^50",
                      Bdd.satCount (mgr, vars50, bT) = p50)
      val () = check ("satCount False 50 vars = 0",
                      Bdd.satCount (mgr, vars50, bF) = IntInf.fromInt 0)
      val () = check ("satCount x1 50 vars = 2^49",
                      Bdd.satCount (mgr, vars50, x1) = p49)
      val x25 = Bdd.var (mgr, 25)
      val x50 = Bdd.var (mgr, 50)
      val x25and50 = Bdd.conj (mgr, x25, x50)
      val () = check ("satCount (x25 /\\ x50) 50 vars = 2^48",
                      Bdd.satCount (mgr, vars50, x25and50) = p48)

      (* 20-variable XOR parity chain: exact 2^19 models, tiny linear BDD! *)
      fun mkParity (i, n, acc) =
        if i > n then acc
        else mkParity (i + 1, n, Bdd.xor (mgr, acc, Bdd.var (mgr, i)))
      val parity20 = mkParity (1, 20, bF)
      val () = check ("satCount 20-var parity = 2^19",
                      Bdd.satCount (mgr, vars1To 20, parity20) = pow2 (19, IntInf.fromInt 1))
      val () = check ("satCount rejects negative var",
                      raisesDomain (fn () => Bdd.satCount (mgr, [~1], x25)))

      (* satOne verification *)
      val () = check ("satOne False = NONE", not (Option.isSome (Bdd.satOne (mgr, bF))))
      val () = check ("satOne True = SOME []",
                      case Bdd.satOne (mgr, bT) of SOME [] => true | _ => false)
      val () =
        case Bdd.satOne (mgr, formula) of
          NONE => check ("satOne formula expected SOME", false)
        | SOME assign =>
            let
              fun applyModel (u, []) = u
                | applyModel (u, (v, b) :: rest) =
                    applyModel (Bdd.restrict (mgr, u, v, b), rest)
            in
              check ("satOne satisfies formula",
                     applyModel (formula, assign) = bT)
            end

      (* bddFromTerm / bddToTerm round-trip *)
      val fx = mkFullPropFixture ()
      val vp = Term.mkVar ("p", #pSort fx)
      val vq = Term.mkVar ("q", #pSort fx)
      val vr = Term.mkVar ("r", #pSort fx)
      val tp = Term.Var vp
      val tq = Term.Var vq
      val tr = Term.Var vr
      val richTerm =
        Term.App (#iffS fx, [
          Term.App (#xorS fx, [tp, tq]),
          Term.App (#implS fx, [tq, Term.App (#notS fx, [tr])])
        ])
      val (b1, vm1) = Sat.bddFromTerm (mgr, #enc fx, richTerm)
      val revVm1 = List.map (fn (v, i) => (i, v)) vm1
      val rtTermFull = Sat.bddToTerm (mgr, #enc fx, revVm1, b1)
      val rtTermMin = Sat.bddToTerm (mgr, #minEnc fx, revVm1, b1)
      val (b2, _) = Sat.bddFromTerm (mgr, #enc fx, rtTermFull)
      val (b3, _) = Sat.bddFromTerm (mgr, #minEnc fx, rtTermMin)
      val () = check ("bddFromTerm/bddToTerm full roundtrip", b1 = b2)
      val () = check ("bddFromTerm/bddToTerm min roundtrip", b1 = b3)

      (* bddToTerm on terminals and with missing varMap entries *)
      val (bTtFull, _) = Sat.bddFromTerm (mgr, #enc fx, Sat.bddToTerm (mgr, #enc fx, [], bT))
      val (bTfFull, _) = Sat.bddFromTerm (mgr, #enc fx, Sat.bddToTerm (mgr, #enc fx, [], bF))
      val (bTtMin, _) = Sat.bddFromTerm (mgr, #minEnc fx, Sat.bddToTerm (mgr, #minEnc fx, [], bT))
      val (bTfMin, _) = Sat.bddFromTerm (mgr, #minEnc fx, Sat.bddToTerm (mgr, #minEnc fx, [], bF))
      val () = check ("bddToTerm True full", bTtFull = bT)
      val () = check ("bddToTerm False full", bTfFull = bF)
      val () = check ("bddToTerm True min", bTtMin = bT)
      val () = check ("bddToTerm False min", bTfMin = bF)
      val (bSyn, _) = Sat.bddFromTerm (mgr, #enc fx, Sat.bddToTerm (mgr, #enc fx, [], x1))
      val () = check ("bddToTerm fallback var synth", bSyn = x1)

      (* Invalid var index / foreign node checks *)
      val () = check ("Bdd.var 0 valid", Bdd.isValid (mgr, Bdd.var (mgr, 0)))
      val () = check ("Bdd.var ~1 raises Domain", raisesDomain (fn () => Bdd.var (mgr, ~1)))
      val () = check ("Bdd.restrict var ~1 raises Domain",
                      raisesDomain (fn () => Bdd.restrict (mgr, x1, ~1, true)))
      val otherMgr = Bdd.create ()
      val foreignNode = Bdd.var (otherMgr, 1)
      val () = check ("bddToTerm rejects foreign node",
                      raisesLogicError (fn () => Sat.bddToTerm (mgr, #enc fx, [], foreignNode)))

      (* maxNodes DoS bomb guard: interleaved (x_i <-> x_{i+k}) blows up as 2^k *)
      val smallMgr = Bdd.createWithLimit {maxNodes = 250}
      fun buildInterleavedBomb (k : int) : Bdd.node =
        let
          fun loop (i, acc) =
            if i > k then acc
            else
              let
                val eqi = Bdd.iff (smallMgr,
                            Bdd.var (smallMgr, i),
                            Bdd.var (smallMgr, i + k))
              in
                loop (i + 1, Bdd.conj (smallMgr, acc, eqi))
              end
        in
          loop (1, Bdd.one smallMgr)
        end
      val () = check ("ROBDD maxNodes bomb guard triggers Bdd.NodeLimit cleanly",
                      raisesNodeLimit (fn () => buildInterleavedBomb 14))
      val () = check ("ROBDD node count never exceeds maxNodes",
                      Bdd.nodeCount smallMgr <= 250)
    in
      ()
    end

  (* ---- 7. Audit Regressions: Long Clauses, Overflow-Safe DIMACS, Diamond Minimization ---- *)

  fun testAuditRegressions () =
    let
      (* Long clauses with duplicates and tautologies (O(k log k) dedupClauseCodes) *)
      val nLong = 600
      val longLits =
        List.tabulate (nLong, fn i => i + 1)
        @ List.tabulate (nLong, fn i => nLong - i)
      val longUnits = List.tabulate (nLong, fn i => [~(i + 1)])
      val longUnsat = mkCnf (nLong, longLits :: longUnits)
      val () =
        case Sat.solveCdcl Sat.defaultBudget longUnsat of
          Sat.CdclUnsat pf =>
            check ("long duplicate clause CDCL RUP verified", Sat.verifyRupProof (longUnsat, pf))
        | _ => check ("long duplicate clause CDCL expected UNSAT", false)
      val () =
        case Sat.solveDpll Sat.defaultBudget longUnsat of
          Sat.DpllUnsat pf =>
            check ("long duplicate clause DPLL proof verified", Sat.verifyDpllProof (longUnsat, pf))
        | _ => check ("long duplicate clause DPLL expected UNSAT", false)

      val longTaut = mkCnf (nLong, [List.tabulate (nLong, fn i => i + 1) @ [~300], [1]])
      val () =
        case Sat.solveCdcl Sat.defaultBudget longTaut of
          Sat.CdclSat m => check ("long tautology CDCL model valid", Sat.verifyModel (longTaut, m))
        | _ => check ("long tautology CDCL expected SAT", false)
      val () =
        case Sat.solveDpll Sat.defaultBudget longTaut of
          Sat.DpllSat m => check ("long tautology DPLL model valid", Sat.verifyModel (longTaut, m))
        | _ => check ("long tautology DPLL expected SAT", false)

      (* DIMACS overflow-safe literal & clause count parsing *)
      val () = check ("DIMACS huge positive literal raises LogicError",
                      raisesLogicError (fn () =>
                        Sat.parseDimacs "p cnf 2 1\n999999999999999999999999999999 0\n"))
      val () = check ("DIMACS huge negative literal raises LogicError",
                      raisesLogicError (fn () =>
                        Sat.parseDimacs "p cnf 2 1\n-999999999999999999999999999999 0\n"))
      val () = check ("DIMACS huge clause count raises LogicError",
                      raisesLogicError (fn () =>
                        Sat.parseDimacs "p cnf 1 999999999999999999999999999999\n"))

      (* 18-diamond implication DAG exercising 3-state memoized CDCL clause minimization *)
      val nDiamonds = 18
      val topRoot = 1
      val botRoot = 3 * nDiamonds + 1
      val p1 = botRoot + 1
      val p2 = botRoot + 2
      val p3 = botRoot + 3
      val p4 = botRoot + 4
      val topClauses = [
        [p1, p2, topRoot], [~p1, p2, topRoot],
        [p1, ~p2, topRoot], [~p1, ~p2, topRoot]
      ]
      val diamondClauses =
        List.concat
          (List.tabulate (nDiamonds, fn k =>
             let
               val a = 3 * k + 1
               val b = 3 * k + 2
               val c = 3 * k + 3
               val nextA = 3 * (k + 1) + 1
             in
               [[~a, b], [~a, c], [~b, ~c, nextA]]
             end))
      val botClauses = [
        [~botRoot, p3, p4], [~botRoot, ~p3, p4],
        [~botRoot, p3, ~p4], [~botRoot, ~p3, ~p4]
      ]
      val diamondCnf = mkCnf (p4, topClauses @ diamondClauses @ botClauses)
      val () =
        case Sat.solveCdcl Sat.defaultBudget diamondCnf of
          Sat.CdclUnsat pf =>
            check ("18-diamond DAG CDCL RUP verified", Sat.verifyRupProof (diamondCnf, pf))
        | _ => check ("18-diamond DAG CDCL expected UNSAT", false)
    in
      ()
    end

  val tests =
    Test.describe "logic/sat"
      [Test.it "validation-and-dimacs-codec" testValidationAndDimacs,
       Test.it "tseitin-and-cnf-to-term-bridge" testTseitinAndCnfToTerm,
       Test.it "dpll-cdcl-bdd-benchmarks-and-edge-cases" testBenchmarksAndEdgeCases,
       Test.it "random-3sat-differential-cross-check" testRandom3Sat,
       Test.it "model-dpll-rup-tamper-rejection" testTamperRejection,
       Test.it "robdd-operations-satcount-and-bomb-guard" testRobdd,
       Test.it "audit-regressions" testAuditRegressions]
end

structure LogicSatTestsMain =
  Main (struct val name = "logic/sat" val tests = LogicSatTests.tests end)
val () = LogicSatTestsMain.main ()
