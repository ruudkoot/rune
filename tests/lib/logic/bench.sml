(* libraries: test/unit unicode pretty random digest bdd logic rational math/algebra math/nt math/realinf math/poly *)
(* M15 performance benchmark suite for lib/logic
   (docs/plans/lib/logic.md).

   Default invocation (no --bench argument) runs a fast (< 2s) unit-test suite
   under Test.describe "logic/bench" + Main so `make test-lib` stays fast.
   Passing `--bench` runs the full -O2 benchmark workloads across all seven
   computational logic domains and prints a Markdown-ready results table
   suitable for `bin/runevm --count`. *)
structure LogicBench =
struct
  val check = Expect.that

  (* ---- Formatting and Timing Helpers ---- *)

  fun fmt (digits : int) (x : real) : string =
    if not (Real.isFinite x) then
      if x > 0.0 then "inf" else if x < 0.0 then "-inf" else "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME digits)) (~x)
    else Real.fmt (StringCvt.FIX (SOME digits)) x

  fun padR (width : int, s : string) : string =
    if String.size s >= width then s
    else s ^ CharVector.tabulate (width - String.size s, fn _ => #" ")

  fun padL (width : int, s : string) : string =
    if String.size s >= width then s
    else CharVector.tabulate (width - String.size s, fn _ => #" ") ^ s

  fun timeMs (f : unit -> 'a) : 'a * real =
    let
      val t0 = Timer.startRealTimer ()
      val res = f ()
      val ms = Time.toReal (Timer.checkRealTimer t0) * 1000.0
    in
      (res, ms)
    end

  fun ratePerSec (amount : real, ms : real) : real =
    if ms > 0.001 then amount / (ms / 1000.0) else 0.0

  fun fmtRate (opsPerSec : real, unitLabel : string) : string =
    if opsPerSec >= 1.0e6 then
      fmt 2 (opsPerSec / 1.0e6) ^ " M " ^ unitLabel ^ "/s"
    else if opsPerSec >= 1.0e3 then
      fmt 1 (opsPerSec / 1.0e3) ^ " k " ^ unitLabel ^ "/s"
    else
      fmt 1 opsPerSec ^ " " ^ unitLabel ^ "/s"

  fun printMdHeader () : unit = (
    print "Logic M15 Benchmark Suite\n\n";
    print ("| " ^ padR (44, "Workload") ^ " | " ^ padR (22, "Scope") ^ " | "
           ^ padL (10, "Time (ms)") ^ " | " ^ padL (18, "Throughput") ^ " | "
           ^ "Output / Details |\n");
    print ("|" ^ CharVector.tabulate (46, fn _ => #"-")
           ^ "|" ^ CharVector.tabulate (24, fn _ => #"-")
           ^ "|" ^ CharVector.tabulate (11, fn _ => #"-") ^ ":"
           ^ "|" ^ CharVector.tabulate (19, fn _ => #"-") ^ ":"
           ^ "|------------------|\n")
  )

  fun printMdRow (workload : string, scope : string, ms : real,
                  throughput : string, details : string) : unit =
    print ("| " ^ padR (44, workload) ^ " | " ^ padR (22, scope) ^ " | "
           ^ padL (10, fmt 1 ms) ^ " | " ^ padL (18, throughput) ^ " | "
           ^ details ^ " |\n")

  fun addSym (s, name, argSorts, resultSort, props, syntax) =
    Signature.addSymbol (s, {
      name = name,
      argSorts = argSorts,
      resultSort = resultSort,
      props = props,
      syntax = syntax
    })

  (* ---- Domain 1: General Mixfix Parsing & Pretty.doc Printing ---- *)

  fun buildCustomMixfixSig () : Signature.t * Signature.sort_id * Signature.sort_id =
    let
      val (s0, iSort) = Signature.addSort (Signature.empty, "i")
      val (s1, bSort) = Signature.addSort (s0, "bool")
      val (s2, _) = addSym (s1, "0", [], iSort, [], NONE)
      val (s3, _) = addSym (s2, "1", [], iSort, [], NONE)
      val (s4, _) = addSym (s3, "add", [iSort, iSort], iSort, [],
                            SOME (Signature.infixSpec ("+", 50, Signature.AssocLeft)))
      val (s5, _) = addSym (s4, "mul", [iSort, iSort], iSort, [],
                            SOME (Signature.infixSpec ("*", 60, Signature.AssocLeft)))
      val (s6, _) = addSym (s5, "pow", [iSort, iSort], iSort, [],
                            SOME (Signature.infixSpec ("^", 75, Signature.AssocRight)))
      val (s7, _) = addSym (s6, "eq", [iSort, iSort], bSort, [],
                            SOME (Signature.infixSpec ("==", 25, Signature.AssocNone)))
      val (s8, _) = addSym (s7, "prime", [iSort], iSort, [],
                            SOME (Signature.postfixSpec ("'", 80)))
      val (s9, _) = addSym (s8, "abs", [iSort], iSort, [],
                            SOME (Signature.outfixSpec ("|", "|")))
      val (s10, _) = addSym (s9, "idx", [iSort, iSort], iSort, [],
                             SOME {
                               parts = [Signature.Hole, Signature.Token "[",
                                        Signature.Hole, Signature.Token "]"],
                               precedence = 85, assoc = Signature.AssocNone, unicodeTokens = NONE
                             })
      val (s11, _) = addSym (s10, "ite", [bSort, iSort, iSort], iSort, [],
                             SOME {
                               parts = [Signature.Token "if", Signature.Hole,
                                        Signature.Token "then", Signature.Hole,
                                        Signature.Token "else", Signature.Hole],
                               precedence = 10, assoc = Signature.AssocNone, unicodeTokens = NONE
                             })
      val (s12, _) = addSym (s11, "box_a", [bSort], bSort, [],
                             SOME (Signature.prefixSpec ("[a]", 72)))
      val (s13, _) = addSym (s12, "and", [bSort, bSort], bSort, [],
                             SOME (Signature.infixSpec ("/\\", 40, Signature.AssocLeft)))
      val (s14, _) = addSym (s13, "imp", [bSort, bSort], bSort, [],
                             SOME (Signature.infixSpec ("->", 20, Signature.AssocRight)))
    in
      (s14, iSort, bSort)
    end

  fun runMixfixFoWork (nPasses : int) : int * int * int =
    let
      val propSig = #sign Theories.propFull
      val propSort = Signature.requireSort (propSig, "o")
      val propOpts : Mixfix.parse_options = {
        maxInputBytes = 65536, maxTokens = 8192, maxChartItems = 200000,
        defaultSort = SOME propSort, varEnv = []
      }
      val propSamples = [
        "if p /\\ q then (r (+) top) else (~ s -> (t <-> bot))",
        "((p -> q) -> p) -> p",
        "~ (p /\\ q) <-> (~ p \\/ ~ q)",
        "(p (+) q) <-> ((p \\/ q) /\\ ~ (p /\\ q))",
        "if (p <-> q) then (r /\\ s \\/ t) else (~ r -> q)",
        "(a /\\ b /\\ c) \\/ (~ a /\\ (b -> c)) -> (d <-> top)"
      ]

      val (custSig, iSort, bSort) = buildCustomMixfixSig ()
      val custOpts : Mixfix.parse_options = {
        maxInputBytes = 65536, maxTokens = 8192, maxChartItems = 200000,
        defaultSort = SOME iSort, varEnv = [("p", bSort), ("q", bSort), ("r", bSort)]
      }
      val custSamples = [
        "if a[i] == 0 then | b + c * d | else a[i + 1]' ^ 1",
        "| | a[0] | + b[j][k] * c' | + 1",
        "if [a] (p /\\ q -> r) then a + b * c ^ d else | x + 0 |",
        "if a + 1 == b * c then if p then a[0] else b[1] else c'"
      ]

      val asciiOpts = Mixfix.defaultPrintOptions
      val uniOpts : Mixfix.print_options = {mode = Mixfix.UnicodeMode, width = 80, showTypes = false}

      fun runOneFo (sig0, opts, useUni, inp) : int =
        let
          val tm = Mixfix.parseTermExn opts (sig0, inp)
          val docA = Mixfix.docTerm asciiOpts (sig0, tm)
          val strA = Pretty.render 80 docA
          val tmA = Mixfix.parseTermExn opts (sig0, strA)
          val ok1 = Term.equal (tm, tmA)
          val ok2 =
            if useUni then
              let
                val strU = Mixfix.printTerm uniOpts (sig0, tm)
                val tmU = Mixfix.parseTermExn opts (sig0, strU)
              in
                Term.equal (tm, tmU)
              end
            else true
        in
          if ok1 andalso ok2 then Term.size tm
          else raise Fail ("mixfix FO round-trip mismatch: " ^ inp)
        end

      fun loop (k, opsAcc, nodesAcc, okAcc) =
        if k >= nPasses then (opsAcc, nodesAcc, okAcc)
        else
          let
            val n1 = List.foldl (fn (s, a) => a + runOneFo (propSig, propOpts, true, s)) 0 propSamples
            val n2 = List.foldl (fn (s, a) => a + runOneFo (custSig, custOpts, false, s)) 0 custSamples
          in
            loop (k + 1, opsAcc + 10, nodesAcc + n1 + n2, okAcc + 10)
          end
    in
      loop (0, 0, 0, 0)
    end

  fun runMixfixHoWork (nPasses : int) : int * int =
    let
      val folHs = #hoSig Theories.folEq
      val folFo = HoTerm.foSig folHs
      val iSort = Signature.requireSort (folFo, "i")
      val oSort = Signature.requireSort (folFo, "o")
      val tyI = HoTerm.Base iSort
      val tyO = HoTerm.Base oSort
      val folOpts : Mixfix.ho_parse_options = {
        maxInputBytes = 65536, maxTokens = 8192, maxChartItems = 200000,
        defaultTy = NONE,
        freeEnv = [("P", HoTerm.Arrow (tyI, tyO)), ("Q", HoTerm.Arrow (tyI, tyO))],
        metaEnv = []
      }
      val samples = [
        "forall x : i. x = x",
        "forall x : i. forall y : i. x = y -> y = x",
        "forall x : i. exists y : i. (P x /\\ ~ Q y) -> (x = y \\/ y = x)",
        "forall x : i. forall y : i. forall z : i. (x = y /\\ y = z) -> x = z"
      ]
      val asciiTyped : Mixfix.print_options = {mode = Mixfix.AsciiMode, width = 80, showTypes = true}
      val uniTyped : Mixfix.print_options = {mode = Mixfix.UnicodeMode, width = 80, showTypes = true}

      fun runOne inp =
        let
          val tm = Mixfix.parseHoTermExn folOpts (folHs, inp)
          val strA = Pretty.render 80 (Mixfix.docHoTerm asciiTyped (folHs, tm))
          val strU = Mixfix.printHoTerm uniTyped (folHs, tm)
          val tmA = Mixfix.parseHoTermExn folOpts (folHs, strA)
          val tmU = Mixfix.parseHoTermExn folOpts (folHs, strU)
        in
          if HoTerm.alphaEqual (tm, tmA) andalso HoTerm.alphaEqual (tm, tmU) then 1
          else raise Fail ("mixfix HO round-trip mismatch: " ^ inp)
        end

      fun loop (k, opsAcc, okAcc) =
        if k >= nPasses then (opsAcc, okAcc)
        else
          let
            val c = List.foldl (fn (s, a) => a + runOne s) 0 samples
          in
            loop (k + 1, opsAcc + 4, okAcc + c)
          end
    in
      loop (0, 0, 0)
    end

  (* ---- Domain 2: Unification Suite (Syntactic, AC, Boolean Ring, Miller HO) ---- *)

  fun runSyntacticUnifyWork (nPasses : int) : int * int =
    let
      val (s0, i) = Signature.addSort (Signature.empty, "i")
      val (s1, aS) = addSym (s0, "a", [], i, [], NONE)
      val (s2, bS) = addSym (s1, "b", [], i, [], NONE)
      val (s3, cS) = addSym (s2, "c", [], i, [], NONE)
      val (s4, fS) = addSym (s3, "f", [i, i], i, [], NONE)
      val (s5, gS) = addSym (s4, "g", [i], i, [], NONE)
      val (s6, hS) = addSym (s5, "h", [i, i, i], i, [], NONE)

      val x = Term.Var (Term.mkVar ("x", i))
      val y = Term.Var (Term.mkVar ("y", i))
      val z = Term.Var (Term.mkVar ("z", i))
      val w = Term.Var (Term.mkVar ("w", i))
      val a = Term.mkConst aS
      val b = Term.mkConst bS
      val c = Term.mkConst cS
      fun f (u, v) = Term.App (fS, [u, v])
      fun g u = Term.App (gS, [u])
      fun h3 (u, v, t) = Term.App (hS, [u, v, t])

      val eq1 = (f (x, g y), f (g a, z))
      val eq2 = (h3 (f (x, y), g z, w), h3 (f (g b, a), g (f (x, c)), g y))
      val eqSys = [(f (x, y), f (g z, a)), (z, f (b, w)), (w, g c)]
      val eqOccurs = (f (x, g y), f (g y, g (f (x, a))))

      fun onePass () : int =
        let
          val ok1 =
            case Unify.unify (s6, #1 eq1, #2 eq1) of
              SOME mgu => Unify.verifySyntacticUnifier (s6, [eq1], mgu)
            | NONE => false
          val ok2 =
            case Unify.unify (s6, #1 eq2, #2 eq2) of
              SOME mgu => Unify.verifySyntacticUnifier (s6, [eq2], mgu)
            | NONE => false
          val ok3 =
            case Unify.unifyList (s6, eqSys) of
              SOME mgu => Unify.verifySyntacticUnifier (s6, eqSys, mgu)
            | NONE => false
          val ok4 = not (Option.isSome (Unify.unify (s6, #1 eqOccurs, #2 eqOccurs)))
          val ok5 =
            case Unify.matchTerm (s6, f (x, g y), f (g a, g (f (b, c)))) of
              SOME sub => Term.equal (Term.applySubst (sub, f (x, g y)), f (g a, g (f (b, c))))
            | NONE => false
          val (lgg, subL, subR) = Unify.antiUnify (s6, h3 (f (a, b), g a, b), h3 (f (c, b), g c, b))
          val ok6 =
            Term.equal (Term.applySubst (subL, lgg), h3 (f (a, b), g a, b))
            andalso Term.equal (Term.applySubst (subR, lgg), h3 (f (c, b), g c, b))
        in
          if ok1 andalso ok2 andalso ok3 andalso ok4 andalso ok5 andalso ok6 then 6
          else raise Fail "syntactic unification check failed"
        end

      fun loop (k, acc) =
        if k >= nPasses then (nPasses * 6, acc)
        else loop (k + 1, acc + onePass ())
    in
      loop (0, 0)
    end

  fun runAcUnifyWork (nSmall : int, nLarge : int) : {
    csu22 : int, csu32 : int, csuAc1 : int, totalVerified : int
  } =
    let
      val (s0, i) = Signature.addSort (Signature.empty, "i")
      val (s1, zS) = addSym (s0, "0", [], i, [], NONE)
      val (s2, pS) = addSym (s1, "+", [i, i], i,
                             [Signature.Associative, Signature.Commutative, Signature.Identity zS],
                             NONE)
      val x = Term.Var (Term.mkVar ("x", i))
      val y = Term.Var (Term.mkVar ("y", i))
      val z = Term.Var (Term.mkVar ("z", i))
      val u = Term.Var (Term.mkVar ("u", i))
      val v = Term.Var (Term.mkVar ("v", i))
      fun plus (a, b) = Term.App (pS, [a, b])

      val eq22 = (plus (x, y), plus (u, v))
      val eq32 = (plus (x, plus (y, z)), plus (u, v))

      fun runSmall (k, csu22, csuAc1, verified) =
        if k >= nSmall then (csu22, csuAc1, verified)
        else
          let
            val n22 =
              case Unify.unifyAc Unify.defaultBudget (s2, #1 eq22, #2 eq22) of
                Unify.Unifiers {unifiers, truncated = false} =>
                  if List.all (fn sub => Unify.verifyEUnifier (s2, Unify.TheoryAc, [eq22], sub)) unifiers then
                    List.length unifiers
                  else raise Fail "AC 2-2 unifier invalid"
              | _ => raise Fail "AC 2-2 unexpected result"
            val n1 =
              case Unify.unifyAc1 Unify.defaultBudget (s2, #1 eq22, #2 eq22) of
                Unify.Unifiers {unifiers, truncated = false} =>
                  if List.all (fn sub => Unify.verifyEUnifier (s2, Unify.TheoryAc1, [eq22], sub)) unifiers then
                    List.length unifiers
                  else raise Fail "AC1 2-2 unifier invalid"
              | _ => raise Fail "AC1 2-2 unexpected result"
          in
            runSmall (k + 1, n22, n1, verified + n22 + n1)
          end

      fun runLarge (k, csu32, verified) =
        if k >= nLarge then (csu32, verified)
        else
          let
            val n32 =
              case Unify.unifyAc Unify.defaultBudget (s2, #1 eq32, #2 eq32) of
                Unify.Unifiers {unifiers, truncated = false} =>
                  if List.all (fn sub => Unify.verifyEUnifier (s2, Unify.TheoryAc, [eq32], sub)) unifiers then
                    List.length unifiers
                  else raise Fail "AC 3-2 unifier invalid"
              | _ => raise Fail "AC 3-2 unexpected result"
          in
            runLarge (k + 1, n32, verified + n32)
          end

      val (csu22, csuAc1, verSmall) = runSmall (0, 0, 0, 0)
      val (csu32, verLarge) = runLarge (0, 0, 0)
    in
      {csu22 = csu22, csu32 = csu32, csuAc1 = csuAc1, totalVerified = verSmall + verLarge}
    end

  fun runBooleanRingUnifyWork (nPasses : int) : int * int =
    let
      val br = Theories.booleanRing
      val s0 = #sign br
      val bSort = Signature.requireSort (s0, "b")
      val (s1, aS) = addSym (s0, "a", [], bSort, [], NONE)
      val (s2, bS) = addSym (s1, "b", [], bSort, [], NONE)
      val spec = {
        xorSym = #xorSym br,
        andSym = #andSym br,
        zeroSym = #zeroSym br,
        oneSym = #oneSym br
      }
      val thBr = Unify.TheoryBooleanRing spec
      val x = Term.Var (Term.mkVar ("x", bSort))
      val y = Term.Var (Term.mkVar ("y", bSort))
      val z = Term.Var (Term.mkVar ("z", bSort))
      val w = Term.Var (Term.mkVar ("w", bSort))
      val zero = Term.mkConst (#zeroSym br)
      val one = Term.mkConst (#oneSym br)
      val ca = Term.mkConst aS
      val cb = Term.mkConst bS
      fun bxor (p, q) = Term.App (#xorSym br, [p, q])
      fun band (p, q) = Term.App (#andSym br, [p, q])

      val solvable = [
        (bxor (x, y), one),
        (band (x, y), zero),
        (bxor (bxor (x, y), z), one),
        (bxor (band (x, y), bxor (z, w)), one),
        (bxor (band (ca, x), band (ca, cb)), zero)
      ]
      val unsatEq = (bxor (x, bxor (x, one)), zero)

      fun onePass () : int =
        let
          val okPos =
            List.all (fn (l, r) =>
              case Unify.unifyBooleanRing spec (s2, l, r) of
                SOME mgu => Unify.verifyEUnifier (s2, thBr, [(l, r)], mgu)
              | NONE => false) solvable
          val okNeg = not (Option.isSome (Unify.unifyBooleanRing spec (s2, #1 unsatEq, #2 unsatEq)))
        in
          if okPos andalso okNeg then 6
          else raise Fail "BooleanRing SVE unification check failed"
        end

      fun loop (k, acc) =
        if k >= nPasses then (nPasses * 6, acc)
        else loop (k + 1, acc + onePass ())
    in
      loop (0, 0)
    end

  fun runMillerHoUnifyWork (nPasses : int) : int * int =
    let
      val (fo0, iSort) = Signature.addSort (Signature.empty, "i")
      val hs0 = HoTerm.fromFoSig fo0
      val ti = HoTerm.Base iSort
      val tii = HoTerm.Arrow (ti, ti)
      val tiii = HoTerm.mkArrow ([ti, ti], ti)
      val tiiii = HoTerm.mkArrow ([ti, ti, ti], ti)

      val (hs1, fSym) = HoTerm.addConst (hs0, {name = "f", ty = tiii, syntax = NONE, binder = NONE})
      val (hs2, gSym) = HoTerm.addConst (hs1, {name = "g", ty = tiii, syntax = NONE, binder = NONE})
      val (hs3, hSym) = HoTerm.addConst (hs2, {name = "h", ty = tii, syntax = NONE, binder = NONE})

      val fC = HoTerm.Const fSym
      val gC = HoTerm.Const gSym
      val hC = HoTerm.Const hSym
      val mF1 : HoTerm.meta_var = {name = "F1", index = 0, ty = tii}
      val mF2 : HoTerm.meta_var = {name = "F2", index = 0, ty = tiii}
      val mG2 : HoTerm.meta_var = {name = "G2", index = 0, ty = tiii}
      val mF3 : HoTerm.meta_var = {name = "F3", index = 0, ty = tiiii}
      val mG3 : HoTerm.meta_var = {name = "G3", index = 0, ty = tiiii}
      val mFcur : HoTerm.meta_var = {name = "Fcur", index = 0, ty = HoTerm.Arrow (ti, tii)}

      fun lam (n, ty, b) = HoTerm.Lam (n, ty, b)
      fun app2 (c, a, b) = HoTerm.App (HoTerm.App (c, a), b)
      fun app3 (c, a, b, d) = HoTerm.App (HoTerm.App (HoTerm.App (c, a), b), d)

      val eqs = [
        (* 1. Imitation *)
        (lam ("x", ti, HoTerm.App (HoTerm.Meta mF1, HoTerm.Bound 0)),
         lam ("x", ti, app2 (fC, HoTerm.Bound 0, HoTerm.Bound 0))),
        (* 2. Argument permutation *)
        (lam ("x", ti, lam ("y", ti, app2 (HoTerm.Meta mF2, HoTerm.Bound 0, HoTerm.Bound 1))),
         lam ("x", ti, lam ("y", ti, app2 (gC, HoTerm.Bound 1, HoTerm.Bound 0)))),
        (* 3. Flex-rigid pruning *)
        (lam ("x", ti, lam ("y", ti, HoTerm.App (HoTerm.Meta mF1, HoTerm.Bound 1))),
         lam ("x", ti, lam ("y", ti, HoTerm.App (hC, app2 (HoTerm.Meta mG2, HoTerm.Bound 1, HoTerm.Bound 0))))),
        (* 4. Flex-flex same-head partial match *)
        (lam ("x", ti, lam ("y", ti, lam ("z", ti, app3 (HoTerm.Meta mF3, HoTerm.Bound 2, HoTerm.Bound 1, HoTerm.Bound 0)))),
         lam ("x", ti, lam ("y", ti, lam ("z", ti, app3 (HoTerm.Meta mF3, HoTerm.Bound 2, HoTerm.Bound 0, HoTerm.Bound 1))))),
        (* 5. Flex-flex distinct-head intersection *)
        (lam ("x", ti, lam ("y", ti, lam ("z", ti, app2 (HoTerm.Meta mF2, HoTerm.Bound 2, HoTerm.Bound 1)))),
         lam ("x", ti, lam ("y", ti, lam ("z", ti, app2 (HoTerm.Meta mG2, HoTerm.Bound 1, HoTerm.Bound 0))))),
        (* 6. Nested-binder pruning *)
        (lam ("x", ti, lam ("y", ti, HoTerm.App (HoTerm.Meta mFcur, HoTerm.Bound 1))),
         lam ("x", ti, lam ("y", ti, lam ("z", ti,
           app2 (gC, app3 (HoTerm.Meta mG3, HoTerm.Bound 2, HoTerm.Bound 1, HoTerm.Bound 0), HoTerm.Bound 0)))))
      ]

      fun onePass () : int =
        let
          val ok =
            List.all (fn eq =>
              case Unify.unifyHoPattern (hs3, [eq]) of
                Unify.HoUnifiable {subst, residualFlexFlex = []} =>
                  Unify.verifyHoUnifier (hs3, [eq], subst)
              | _ => false) eqs
        in
          if ok then 6 else raise Fail "Miller L_lambda unification check failed"
        end

      fun loop (k, acc) =
        if k >= nPasses then (nPasses * 6, acc)
        else loop (k + 1, acc + onePass ())
    in
      loop (0, 0)
    end

  (* ---- Domain 3: Rewriting & Completion (Huet Group, Peterson-Stickel AC, TRS) ---- *)

  fun runHuetGroupWork (nIters : int) : Rewrite.rule list * int * int =
    let
      val grp = Theories.group
      val gSign = #sign grp
      val gOne = Signature.requireSymbol (gSign, "1")
      val gMul = Signature.requireSymbol (gSign, "*")
      val gInv = Signature.requireSymbol (gSign, "inv")
      val gOrd = TermOrder.Lpo [gInv, gMul, gOne]
      val gEqs = List.map #2 (#axioms grp)

      fun loop (k, lastRules, itersAcc) =
        if k >= nIters then (lastRules, List.length lastRules, itersAcc)
        else
          case Completion.huetCompletion Completion.defaultBudget (gSign, gOrd, gEqs) of
            Completion.Convergent {rules, unorientable = [], iterations} =>
              if List.length rules = 10 then
                loop (k + 1, rules, itersAcc + iterations)
              else raise Fail "Huet Group expected 10 rules"
          | _ => raise Fail "Huet Group did not converge"
      val (rules, nRules, totalIters) = loop (0, [], 0)
      val newman =
        Rewrite.checkConfluenceByNewman Rewrite.defaultBudget ({sign = gSign, rules = rules}, gOrd)
      val () = if #confluent newman then () else raise Fail "Huet Group not Newman confluent"
    in
      (rules, nRules, totalIters)
    end

  fun runPetersonStickelAcWork (nIters : int) : int * int =
    let
      val (s0, g) = Signature.addSort (Signature.empty, "g")
      val (s1, zS) = addSym (s0, "0", [], g, [], NONE)
      val (s2, negS) = addSym (s1, "-", [g], g, [], NONE)
      val (s3, plusS) = addSym (s2, "+", [g, g], g,
                                [Signature.Associative, Signature.Commutative], NONE)
      val x = Term.Var (Term.mkVar ("x", g))
      val y = Term.Var (Term.mkVar ("y", g))
      val z0 = Term.mkConst zS
      fun add (u, v) = Term.App (plusS, [u, v])
      fun inv u = Term.App (negS, [u])
      val mpoOrd = TermOrder.Mpo [negS, plusS, zS]
      val axioms = [(add (z0, x), x), (add (inv x, x), z0)]

      fun loop (k, lastRules, itersAcc) =
        if k >= nIters then (lastRules, itersAcc)
        else
          case Completion.petersonStickelAcCompletion Completion.defaultBudget (s3, mpoOrd, axioms) of
            Completion.Convergent {rules, unorientable = [], iterations} =>
              if List.length rules = 5 then loop (k + 1, rules, itersAcc + iterations)
              else raise Fail "Peterson-Stickel expected 5 rules"
          | _ => raise Fail "Peterson-Stickel did not converge"

      val (acRules, totalIters) = loop (0, [], 0)
      val goal = (add (inv (add (x, y)), add (y, x)), z0)
      val () =
        case Completion.proveEquational Completion.defaultBudget {
               sign = s3, order = mpoOrd, axioms = axioms, goal = goal,
               useOrdered = false, moduloAc = true
             } of
          SOME pf =>
            if Completion.verifyEqProof (s3, acRules, [], pf) then ()
            else raise Fail "Peterson-Stickel proof failed verification"
        | NONE => raise Fail "Peterson-Stickel goal not proved"
    in
      (List.length acRules, totalIters)
    end

  fun runTrsNormalizeWork (groupRules : Rewrite.rule list, nPasses : int) : int * int =
    let
      val gSign = #sign Theories.group
      val gSort = Signature.requireSort (gSign, "g")
      val gOne = Signature.requireSymbol (gSign, "1")
      val gMul = Signature.requireSymbol (gSign, "*")
      val gInv = Signature.requireSymbol (gSign, "inv")
      val gTrs : Rewrite.trs = {sign = gSign, rules = groupRules}
      val x = Term.Var (Term.mkVar ("x", gSort))
      val y = Term.Var (Term.mkVar ("y", gSort))
      val z = Term.Var (Term.mkVar ("z", gSort))
      val e = Term.mkConst gOne
      fun m (u, v) = Term.App (gMul, [u, v])
      fun iv u = Term.App (gInv, [u])

      val w1 = m (iv (m (m (x, y), z)), m (x, m (y, z)))
      val w2 = m (m (iv (iv x), m (e, iv x)), m (y, iv y))
      val w3 = iv (m (iv (m (x, y)), m (x, m (y, e))))
      val groupWords = [(w1, e), (w2, e), (w3, e)]

      val ski = Theories.skiCombinators
      val skiSign = #sign ski
      val skiTrs : Rewrite.trs = {
        sign = skiSign,
        rules = List.map (fn (nm, (l, r)) => {name = nm, lhs = l, rhs = r}) (#axioms ski)
      }
      val skiOpts : Mixfix.parse_options = {
        maxInputBytes = 65536, maxTokens = 8192, maxChartItems = 200000,
        defaultSort = SOME (Signature.requireSort (skiSign, "u")), varEnv = []
      }
      val skiTm = Mixfix.parseTermExn skiOpts (skiSign, "S @ (K @ I) @ (S @ K @ K) @ x")
      val skiExp = Term.Var (Term.mkVar ("x", Signature.requireSort (skiSign, "u")))

      fun onePass () : int =
        let
          val gSteps =
            List.foldl (fn ((tm, exp), acc) =>
              let
                val pfIn = Rewrite.normalize Rewrite.defaultBudget Rewrite.Innermost (gTrs, tm)
                val pfOut = Rewrite.normalize Rewrite.defaultBudget Rewrite.Outermost (gTrs, tm)
              in
                if Term.equal (#finish pfIn, exp)
                   andalso Term.equal (#finish pfOut, exp)
                   andalso Rewrite.verifyRewriteProof (gTrs, pfIn)
                   andalso Rewrite.verifyRewriteProof (gTrs, pfOut) then
                  acc + List.length (#steps pfIn) + List.length (#steps pfOut)
                else raise Fail "Group TRS normalization mismatch"
              end) 0 groupWords
          val skiPf = Rewrite.normalize Rewrite.defaultBudget Rewrite.Outermost (skiTrs, skiTm)
          val () =
            if Term.equal (#finish skiPf, skiExp) andalso Rewrite.verifyRewriteProof (skiTrs, skiPf) then ()
            else raise Fail "SKI normalization mismatch"
        in
          gSteps + List.length (#steps skiPf)
        end

      fun loop (k, stepsAcc) =
        if k >= nPasses then (nPasses * 7, stepsAcc)
        else loop (k + 1, stepsAcc + onePass ())
    in
      loop (0, 0)
    end

  (* ---- Domain 4: Propositional SAT & ROBDD (CDCL+RUP vs DPLL vs ROBDD) ---- *)

  fun mkCnf (nv : int, cls : int list list) : Sat.cnf =
    {numVars = nv, clauses = Vector.fromList (List.map Vector.fromList cls)}

  fun mkPhp (pigeons : int, holes : int) : Sat.cnf =
    let
      fun varId (p, h) = (p - 1) * holes + h
      fun alClauses p =
        if p > pigeons then []
        else
          let
            fun lits h = if h > holes then [] else varId (p, h) :: lits (h + 1)
          in
            lits 1 :: alClauses (p + 1)
          end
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
      mkCnf (pigeons * holes, alClauses 1 @ amClauses 1)
    end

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
        in
          [l1, l2, pick3 ()]
        end
      fun gen (0, acc) = acc
        | gen (k, acc) = gen (k - 1, mkDistinct3 () :: acc)
    in
      mkCnf (numVars, gen (numClauses, []))
    end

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

  fun countDpllProof (pf : Sat.dpll_proof) : {splits : int, units : int, conflicts : int} =
    case pf of
      Sat.DpllConflict _ => {splits = 0, units = 0, conflicts = 1}
    | Sat.DpllUnit (_, _, sub) =>
        let val r = countDpllProof sub
        in {splits = #splits r, units = #units r + 1, conflicts = #conflicts r} end
    | Sat.DpllSplit (_, tBr, fBr) =>
        let
          val rt = countDpllProof tBr
          val rf = countDpllProof fBr
        in
          {splits = #splits rt + #splits rf + 1,
           units = #units rt + #units rf,
           conflicts = #conflicts rt + #conflicts rf}
        end

  fun runSatPhpCdcl (pigeons : int, holes : int) : int =
    let
      val cnf = mkPhp (pigeons, holes)
    in
      case Sat.solveCdcl Sat.defaultBudget cnf of
        Sat.CdclUnsat pf =>
          if Sat.verifyRupProof (cnf, pf) then List.length (#lemmas pf)
          else raise Fail "PHP CDCL RUP proof failed"
      | _ => raise Fail "PHP CDCL expected UNSAT"
    end

  fun runSatPhpDpll (pigeons : int, holes : int) : {splits : int, units : int, conflicts : int} =
    let
      val cnf = mkPhp (pigeons, holes)
    in
      case Sat.solveDpll Sat.defaultBudget cnf of
        Sat.DpllUnsat pf =>
          if Sat.verifyDpllProof (cnf, pf) then countDpllProof pf
          else raise Fail "PHP DPLL proof failed"
      | _ => raise Fail "PHP DPLL expected UNSAT"
    end

  fun runSatPhpRobdd (pigeons : int, holes : int) : int =
    let
      val cnf = mkPhp (pigeons, holes)
      val mgr = Bdd.createWithLimit {maxNodes = 250000}
      val root = cnfToBdd (mgr, cnf)
      val vars = List.tabulate (#numVars cnf, fn i => i + 1)
    in
      if root = Bdd.zero mgr
         andalso Bdd.satCount (mgr, vars, root) = IntInf.fromInt 0 then
        Bdd.nodeCount mgr
      else raise Fail "PHP ROBDD expected False"
    end

  fun runSatRandom3Sat3Way (nInst : int, numVars : int, numClauses : int) : {
    satCnt : int, unsatCnt : int,
    cdclMs : real, dpllMs : real, bddMs : real,
    rupLemmas : int, dpllSplits : int, dpllConflicts : int,
    bddNodesTotal : int, bddNodesMax : int
  } =
    let
      val cnfs =
        List.tabulate (nInst, fn i =>
          mkRandom3Sat (202615 + i * 7919 + numVars * 37, numVars, numClauses))

      val ((cdclRes, satC, unsatC, rupSum), cdclMs) = timeMs (fn () =>
        List.foldl (fn (cnf, (verdicts, sc, uc, rSum)) =>
          case Sat.solveCdcl Sat.defaultBudget cnf of
            Sat.CdclSat m =>
              if Sat.verifyModel (cnf, m) then (true :: verdicts, sc + 1, uc, rSum)
              else raise Fail "random 3-SAT CDCL invalid model"
          | Sat.CdclUnsat pf =>
              if Sat.verifyRupProof (cnf, pf) then
                (false :: verdicts, sc, uc + 1, rSum + List.length (#lemmas pf))
              else raise Fail "random 3-SAT CDCL invalid RUP"
          | Sat.CdclUnknown _ => raise Fail "random 3-SAT CDCL unknown")
          ([], 0, 0, 0) cnfs)

      val ((dpllRes, dSplits, dConfs), dpllMs) = timeMs (fn () =>
        List.foldl (fn (cnf, (verdicts, sp, cf)) =>
          case Sat.solveDpll Sat.defaultBudget cnf of
            Sat.DpllSat m =>
              if Sat.verifyModel (cnf, m) then (true :: verdicts, sp, cf)
              else raise Fail "random 3-SAT DPLL invalid model"
          | Sat.DpllUnsat pf =>
              if Sat.verifyDpllProof (cnf, pf) then
                let val st = countDpllProof pf
                in (false :: verdicts, sp + #splits st, cf + #conflicts st) end
              else raise Fail "random 3-SAT DPLL invalid proof"
          | Sat.DpllUnknown _ => raise Fail "random 3-SAT DPLL unknown")
          ([], 0, 0) cnfs)

      val varList = List.tabulate (numVars, fn i => i + 1)
      val ((bddRes, bTot, bMax), bddMs) = timeMs (fn () =>
        List.foldl (fn (cnf, (verdicts, totN, maxN)) =>
          let
            val mgr = Bdd.createWithLimit {maxNodes = 100000}
            val b = cnfToBdd (mgr, cnf)
            val isSat = IntInf.> (Bdd.satCount (mgr, varList, b), IntInf.fromInt 0)
            val nc = Bdd.nodeCount mgr
          in
            (isSat :: verdicts, totN + nc, if nc > maxN then nc else maxN)
          end)
          ([], 0, 0) cnfs)

      val () =
        if cdclRes = dpllRes andalso cdclRes = bddRes then ()
        else raise Fail "random 3-SAT 3-way verdict mismatch"
    in
      {satCnt = satC, unsatCnt = unsatC,
       cdclMs = cdclMs, dpllMs = dpllMs, bddMs = bddMs,
       rupLemmas = rupSum, dpllSplits = dSplits, dpllConflicts = dConfs,
       bddNodesTotal = bTot, bddNodesMax = bMax}
    end

  fun runSatRandom3SatLargeCdcl (nInst : int) : int * int * int =
    let
      fun loop (i, sc, uc, rupSum) =
        if i >= nInst then (sc, uc, rupSum)
        else
          let
            val cnf = mkRandom3Sat (90001 + i * 3571, 45, 195)
          in
            case Sat.solveCdcl Sat.defaultBudget cnf of
              Sat.CdclSat m =>
                if Sat.verifyModel (cnf, m) then loop (i + 1, sc + 1, uc, rupSum)
                else raise Fail "large 3-SAT invalid model"
            | Sat.CdclUnsat pf =>
                if Sat.verifyRupProof (cnf, pf) then
                  loop (i + 1, sc, uc + 1, rupSum + List.length (#lemmas pf))
                else raise Fail "large 3-SAT invalid RUP"
            | Sat.CdclUnknown _ => raise Fail "large 3-SAT CDCL unknown"
          end
    in
      loop (0, 0, 0, 0)
    end

  (* ---- Domain 5: First-Order ATP (OrderedResolution & Superposition) ---- *)

  fun proveAndCountFol (label : string, sign : Signature.t, mode : Fol.prover_mode,
                        order : TermOrder.order_spec, axioms : Fol.formula list,
                        goal : Fol.formula) : int * int * int =
    let
      val cs = Fol.clausify (sign, axioms @ [Fol.FNot goal])
    in
      case Fol.proveEntailment Fol.defaultBudget {
             sign = sign, mode = mode, order = order, axioms = axioms, goal = goal
           } of
        Fol.Refuted pf =>
          if Fol.verifyRefutation (cs, pf) then
            let
              val steps = #steps pf
              val n = Vector.length steps
              fun cnt (i, supC, demC) =
                if i >= n then (n, supC, demC)
                else
                  case #why (Vector.sub (steps, i)) of
                    Fol.JSuperposition _ => cnt (i + 1, supC + 1, demC)
                  | Fol.JDemodulate _ => cnt (i + 1, supC, demC + 1)
                  | _ => cnt (i + 1, supC, demC)
            in
              cnt (0, 0, 0)
            end
          else raise Fail ("FOL refutation verification failed: " ^ label)
      | _ => raise Fail ("FOL expected Refuted: " ^ label)
    end

  fun runFolOrderedPelletierWork (fullSuite : bool, nPasses : int) : int * int =
    let
      val (s0, iSort) = Signature.addSort (Signature.empty, "i")
      val (s1, oSort) = Signature.addSort (s0, "o")
      val (s2, pSym) = addSym (s1, "P", [iSort], oSort, [], NONE)
      val (s3, qSym) = addSym (s2, "Q", [iSort], oSort, [], NONE)
      val (s4, rSym) = addSym (s3, "R", [iSort], oSort, [], NONE)
      val (s5, sSym) = addSym (s4, "S", [iSort], oSort, [], NONE)
      val (s6, fSym) = addSym (s5, "F", [iSort], oSort, [], NONE)
      val (s7, shavesSym) = addSym (s6, "Shaves", [iSort, iSort], oSort, [], NONE)
      val (s8, q2Sym) = addSym (s7, "Q2", [iSort, iSort], oSort, [], NONE)
      val (s9, f2Sym) = addSym (s8, "F2", [iSort, iSort], oSort, [], NONE)
      val (s10, p0Sym) = addSym (s9, "p0", [], oSort, [], NONE)
      val (s11, aSym) = addSym (s10, "a", [], iSort, [], NONE)
      val (s12, r2Sym) = addSym (s11, "R2", [iSort, iSort], oSort, [], NONE)

      val vx = Term.mkVar ("x", iSort)
      val vy = Term.mkVar ("y", iSort)
      val vz = Term.mkVar ("z", iSort)
      val vw = Term.mkVar ("w", iSort)
      val tx = Term.Var vx
      val ty = Term.Var vy
      val tz = Term.Var vz
      val tw = Term.Var vw
      val ta = Term.mkConst aSym
      fun P t = Fol.FAtom (Fol.Pred (pSym, [t]))
      fun Q t = Fol.FAtom (Fol.Pred (qSym, [t]))
      fun R t = Fol.FAtom (Fol.Pred (rSym, [t]))
      fun S t = Fol.FAtom (Fol.Pred (sSym, [t]))
      fun F t = Fol.FAtom (Fol.Pred (fSym, [t]))
      fun Shaves (u, v) = Fol.FAtom (Fol.Pred (shavesSym, [u, v]))
      fun Q2 (u, v) = Fol.FAtom (Fol.Pred (q2Sym, [u, v]))
      fun F2 (u, v) = Fol.FAtom (Fol.Pred (f2Sym, [u, v]))
      fun R2 (u, v) = Fol.FAtom (Fol.Pred (r2Sym, [u, v]))
      val p0 = Fol.FAtom (Fol.Pred (p0Sym, []))
      val kbo = TermOrder.defaultKbo s12

      val pel18 = Fol.FExists (vy, Fol.FForall (vx, Fol.FImpl (F ty, F tx)))
      val pel21 =
        Fol.FImpl
          (Fol.FAnd (Fol.FExists (vx, Fol.FImpl (p0, F tx)),
                     Fol.FExists (vx, Fol.FImpl (F tx, p0))),
           Fol.FExists (vx, Fol.FIff (p0, F tx)))
      val pel24Ax = [
        Fol.FNot (Fol.FExists (vx, Fol.FAnd (S tx, Q tx))),
        Fol.FForall (vx, Fol.FImpl (P tx, Fol.FOr (Q tx, R tx))),
        Fol.FImpl (Fol.FNot (Fol.FExists (vx, P tx)), Fol.FExists (vx, Q tx)),
        Fol.FForall (vx, Fol.FImpl (Fol.FOr (Q tx, R tx), S tx))
      ]
      val pel24Goal = Fol.FExists (vx, Fol.FAnd (P tx, R tx))
      val barber =
        Fol.FNot (Fol.FExists (vx, Fol.FForall (vy, Fol.FIff (Shaves (tx, ty), Fol.FNot (Shaves (ty, ty))))))
      val pel43Ax = [
        Fol.FForall (vx, Fol.FForall (vy,
          Fol.FIff (Q2 (tx, ty), Fol.FForall (vz, Fol.FIff (F2 (tz, tx), F2 (tz, ty))))))
      ]
      val pel43Goal = Fol.FForall (vx, Fol.FForall (vy, Fol.FImpl (Q2 (tx, ty), Q2 (ty, tx))))

      val lhs34 =
        Fol.FIff
          (Fol.FExists (vx, Fol.FForall (vy, Fol.FIff (P tx, P ty))),
           Fol.FIff (Fol.FExists (vx, Q tx), Fol.FForall (vy, Q ty)))
      val rhs34 =
        Fol.FIff
          (Fol.FExists (vx, Fol.FForall (vy, Fol.FIff (Q tx, Q ty))),
           Fol.FIff (Fol.FExists (vx, P tx), Fol.FForall (vy, P ty)))
      val pel34 = Fol.FIff (lhs34, rhs34)

      val exChain = Fol.FExists (vz, Fol.FExists (vw, Fol.FAnd (P tz, Fol.FAnd (R2 (tx, tw), R2 (tw, tz)))))
      val exStep = Fol.FExists (vy, Fol.FAnd (P ty, R2 (tx, ty)))
      val pel38L = Fol.FForall (vx, Fol.FImpl (Fol.FAnd (P ta, Fol.FImpl (P tx, exStep)), exChain))
      val pel38R =
        Fol.FForall (vx,
          Fol.FAnd (Fol.FOr (Fol.FNot (P ta), Fol.FOr (P tx, exChain)),
                    Fol.FOr (Fol.FNot (P ta), Fol.FOr (Fol.FNot exStep, exChain))))
      val pel38 = Fol.FIff (pel38L, pel38R)

      val steamrollerTptp =
        "fof(a1, axiom, ![X]: (wolf(X) => animal(X))).\n"
        ^ "fof(a2, axiom, ![X]: (fox(X) => animal(X))).\n"
        ^ "fof(a3, axiom, ![X]: (bird(X) => animal(X))).\n"
        ^ "fof(a4, axiom, ![X]: (caterpillar(X) => animal(X))).\n"
        ^ "fof(a5, axiom, ![X]: (snail(X) => animal(X))).\n"
        ^ "fof(a6, axiom, ?[X]: wolf(X)).\n"
        ^ "fof(a7, axiom, ?[X]: fox(X)).\n"
        ^ "fof(a8, axiom, ?[X]: bird(X)).\n"
        ^ "fof(a9, axiom, ?[X]: caterpillar(X)).\n"
        ^ "fof(a10, axiom, ?[X]: snail(X)).\n"
        ^ "fof(a11, axiom, ?[X]: grain(X)).\n"
        ^ "fof(a12, axiom, ![X]: (grain(X) => plant(X))).\n"
        ^ "fof(a13, axiom, ![X]: (animal(X) => ((![Y]: (plant(Y) => eats(X, Y))) | (![Y]: ((animal(Y) & smaller(Y, X) & (?[Z]: (plant(Z) & eats(Y, Z)))) => eats(X, Y)))))).\n"
        ^ "fof(a14, axiom, ![X, Y]: ((caterpillar(X) & bird(Y)) => smaller(X, Y))).\n"
        ^ "fof(a15, axiom, ![X, Y]: ((snail(X) & bird(Y)) => smaller(X, Y))).\n"
        ^ "fof(a16, axiom, ![X, Y]: ((bird(X) & fox(Y)) => smaller(X, Y))).\n"
        ^ "fof(a17, axiom, ![X, Y]: ((fox(X) & wolf(Y)) => smaller(X, Y))).\n"
        ^ "fof(a18, axiom, ![X, Y]: ((wolf(X) & fox(Y)) => ~eats(X, Y))).\n"
        ^ "fof(a19, axiom, ![X, Y]: ((wolf(X) & grain(Y)) => ~eats(X, Y))).\n"
        ^ "fof(a20, axiom, ![X, Y]: ((bird(X) & caterpillar(Y)) => eats(X, Y))).\n"
        ^ "fof(a21, axiom, ![X, Y]: ((bird(X) & snail(Y)) => ~eats(X, Y))).\n"
        ^ "fof(a22, axiom, ![X]: (caterpillar(X) => (?[Y]: (plant(Y) & eats(X, Y))))).\n"
        ^ "fof(a23, axiom, ![X]: (snail(X) => (?[Y]: (plant(Y) & eats(X, Y))))).\n"
        ^ "fof(goal, conjecture, ?[X, Y]: (animal(X) & animal(Y) & (?[Z]: (grain(Z) & eats(Y, Z) & eats(X, Y))))).\n"

      val coreProblems = [
        ("Pel18", [], pel18),
        ("Pel21", [], pel21),
        ("Pel24", pel24Ax, pel24Goal),
        ("Barber", [], barber),
        ("Pel43", pel43Ax, pel43Goal)
      ]
      val extraProblems = [
        ("Pel34", [], pel34),
        ("Pel38", [], pel38)
      ]
      val problems = if fullSuite then coreProblems @ extraProblems else coreProblems

      fun onePass () : int * int =
        let
          val (pCnt, sCnt) =
            List.foldl (fn ((lbl, ax, g), (pc, sc)) =>
              let val (st, _, _) = proveAndCountFol (lbl, s12, Fol.OrderedResolution, kbo, ax, g)
              in (pc + 1, sc + st) end)
              (0, 0) problems
        in
          if fullSuite then
            let
              val sr = Fol.parseTptp steamrollerTptp
              val srGoal = case #conjecture sr of SOME (_, g) => g | NONE => Fol.FFalse
              val (stSr, _, _) =
                proveAndCountFol ("Pel47", #sign sr, Fol.OrderedResolution,
                                  TermOrder.defaultKbo (#sign sr),
                                  List.map #2 (#axioms sr), srGoal)
            in
              (pCnt + 1, sCnt + stSr)
            end
          else (pCnt, sCnt)
        end

      fun loop (k, pAcc, sAcc) =
        if k >= nPasses then (pAcc, sAcc)
        else
          let val (p, s) = onePass ()
          in loop (k + 1, pAcc + p, sAcc + s) end
    in
      loop (0, 0, 0)
    end

  fun runFolSuperpositionWork (fullSuite : bool, nPasses : int) : int * int * int * int =
    let
      val (s0, iSort) = Signature.addSort (Signature.empty, "i")
      val (s1, eSym) = addSym (s0, "e", [], iSort, [], NONE)
      val (s2, invSym) = addSym (s1, "inv", [iSort], iSort, [], NONE)
      val (s3, mulSym) = addSym (s2, "mul", [iSort, iSort], iSort, [], NONE)
      val (s4, aSym) = addSym (s3, "a", [], iSort, [], NONE)
      val (s5, bSym) = addSym (s4, "b", [], iSort, [], NONE)
      val (s6, cSym) = addSym (s5, "c", [], iSort, [], NONE)
      val (s7, dSym) = addSym (s6, "d", [], iSort, [], NONE)

      val vx = Term.mkVar ("x", iSort)
      val vy = Term.mkVar ("y", iSort)
      val vz = Term.mkVar ("z", iSort)
      val tx = Term.Var vx
      val ty = Term.Var vy
      val tz = Term.Var vz
      val te = Term.mkConst eSym
      val ta = Term.mkConst aSym
      val tb = Term.mkConst bSym
      val tc = Term.mkConst cSym
      val td = Term.mkConst dSym
      fun inv t = Term.App (invSym, [t])
      fun mul (u, v) = Term.App (mulSym, [u, v])
      fun eq (u, v) = Fol.FAtom (Fol.Eq (u, v))
      val kbo = TermOrder.defaultKbo s7

      val groupAx = [
        Fol.FForall (vx, eq (mul (te, tx), tx)),
        Fol.FForall (vx, eq (mul (inv tx, tx), te)),
        Fol.FForall (vx, Fol.FForall (vy, Fol.FForall (vz, eq (mul (mul (tx, ty), tz), mul (tx, mul (ty, tz))))))
      ]
      val pel48 =
        Fol.FImpl
          (Fol.FAnd (Fol.FOr (eq (ta, tb), eq (tc, td)),
                     Fol.FOr (eq (ta, tc), eq (tb, td))),
           Fol.FOr (eq (ta, td), eq (tb, tc)))
      val exp2Ax = groupAx @ [Fol.FForall (vx, eq (mul (tx, tx), te))]

      val coreProblems = [
        ("Pel48", [], pel48),
        ("Grp-RInv", groupAx, Fol.FForall (vx, eq (mul (tx, inv tx), te))),
        ("Grp-RId", groupAx, Fol.FForall (vx, eq (mul (tx, te), tx)))
      ]
      val extraProblems = [
        ("Grp-DblInv", groupAx, Fol.FForall (vx, eq (inv (inv tx), tx))),
        ("Grp-Exp2Abelian", exp2Ax, Fol.FForall (vx, Fol.FForall (vy, eq (mul (tx, ty), mul (ty, tx)))))
      ]
      val problems = if fullSuite then coreProblems @ extraProblems else coreProblems

      fun loop (k, pAcc, stAcc, supAcc, demAcc) =
        if k >= nPasses then (pAcc, stAcc, supAcc, demAcc)
        else
          let
            val (p, st, sp, dm) =
              List.foldl (fn ((lbl, ax, g), (pa, sa, spa, dma)) =>
                let val (nSt, nSp, nDm) = proveAndCountFol (lbl, s7, Fol.Superposition, kbo, ax, g)
                in (pa + 1, sa + nSt, spa + nSp, dma + nDm) end)
                (0, 0, 0, 0) problems
          in
            loop (k + 1, pAcc + p, stAcc + st, supAcc + sp, demAcc + dm)
          end
    in
      loop (0, 0, 0, 0, 0)
    end

  (* ---- Domain 6: Modal Logic (Kripke Semantic Tableaux across K/T/S4/S5/K_n) ---- *)

  fun runModalTableauxWork (nPasses : int) : {
    totalSolved : int, validCnt : int, cmCnt : int, totalWorlds : int
  } =
    let
      val p = Modal.MVar "p"
      val q = Modal.MVar "q"
      fun box f = Modal.MBox ("", f)
      fun dia f = Modal.MDiamond ("", f)
      fun impl (a, b) = Modal.MImpl (a, b)

      val axK = impl (box (impl (p, q)), impl (box p, box q))
      val axT = impl (box p, p)
      val ax4 = impl (box p, box (box p))
      val ax5 = impl (dia p, box (dia p))
      val kuratowski = Modal.MIff (box (dia (box (dia p))), box (dia p))
      val mckinsey = impl (box (dia p), dia (box p))
      val s5Only = impl (box (impl (dia p, q)), impl (dia p, box q))
      val loopSat = Modal.MNot (Modal.MAnd (box (dia p), box (dia (Modal.MNot p))))
      val knK = impl (Modal.MBox ("a", impl (p, q)), impl (Modal.MBox ("a", p), Modal.MBox ("a", q)))
      val knNest =
        impl (Modal.MBox ("a", Modal.MBox ("b", impl (p, q))),
              impl (Modal.MBox ("a", Modal.MBox ("b", p)), Modal.MBox ("a", Modal.MBox ("b", q))))
      val knDiff = impl (Modal.MBox ("a", p), Modal.MBox ("b", p))
      val knComm = impl (Modal.MBox ("a", Modal.MBox ("b", p)), Modal.MBox ("b", Modal.MBox ("a", p)))

      val suite : (string * Modal.logic_system * Modal.formula * bool) list = [
        ("K:axK", Modal.SysK, axK, true),
        ("K:axT", Modal.SysK, axT, false),
        ("T:axT", Modal.SysT, axT, true),
        ("T:ax4", Modal.SysT, ax4, false),
        ("S4:ax4", Modal.SysS4, ax4, true),
        ("S4:kuratowski", Modal.SysS4, kuratowski, true),
        ("S4:ax5", Modal.SysS4, ax5, false),
        ("S4:mckinsey", Modal.SysS4, mckinsey, false),
        ("S4:loop-cm", Modal.SysS4, loopSat, false),
        ("S5:ax5", Modal.SysS5, ax5, true),
        ("S5:s5Only", Modal.SysS5, s5Only, true),
        ("S5:mckinsey", Modal.SysS5, mckinsey, false),
        ("Kn:axK_a", Modal.SysMultiK, knK, true),
        ("Kn:nested_ab", Modal.SysMultiK, knNest, true),
        ("Kn:diff_ab", Modal.SysMultiK, knDiff, false),
        ("Kn:comm_ab", Modal.SysMultiK, knComm, false)
      ]

      fun runOne ((lbl, sys, phi, expValid), (vc, cmc, worlds)) =
        case Modal.decide Modal.defaultBudget (sys, phi) of
          Modal.Valid pf =>
            if expValid andalso Modal.verifyTableauProof (sys, phi, pf) then
              (vc + 1, cmc, worlds)
            else raise Fail ("modal unexpected Valid: " ^ lbl)
        | Modal.Countermodel m =>
            if not expValid
               andalso Modal.verifyFrame (sys, m)
               andalso Modal.verifyCountermodel (sys, phi, m) then
              (vc, cmc + 1, worlds + List.length (#worlds m))
            else raise Fail ("modal unexpected Countermodel: " ^ lbl)
        | Modal.BudgetExhausted msg =>
            raise Fail ("modal budget exhausted on " ^ lbl ^ ": " ^ msg)

      fun loop (k, vc, cmc, worlds) =
        if k >= nPasses then
          {totalSolved = vc + cmc, validCnt = vc, cmCnt = cmc, totalWorlds = worlds}
        else
          let val (vc', cmc', worlds') = List.foldl runOne (vc, cmc, worlds) suite
          in loop (k + 1, vc', cmc', worlds') end
    in
      loop (0, 0, 0, 0)
    end

  (* ---- Domain 7: Buchberger Groebner Bases (RatGroebner & Gf2Groebner + GM Savings) ---- *)

  fun ratI (n : int) : MathAlg.RatField.t = MathAlg.RatField.fromInt (IntInf.fromInt n)
  fun rat (n : int, d : int) : MathAlg.RatField.t =
    MathAlg.RatField.divF (ratI n, ratI d)
  fun mkMono (exps : int list) : MPoly.mono = Vector.fromList exps
  fun mkSpec (vs : string list) : MPoly.ring_spec = {vars = Vector.fromList vs}

  fun gf2Var (r : Gf2Groebner.ring, i : int) : Gf2Groebner.poly =
    let val n = Vector.length (#vars (#spec r))
    in Gf2Groebner.fromTerms (r, [(MathAlg.Gf2Field.one, Vector.tabulate (n, fn k => if k = i then 1 else 0))]) end

  fun fmtGmSavings (sPolys : int, skipped : int) : string =
    let
      val total = sPolys + skipped
      val pct =
        if total > 0 then 100.0 * Real.fromInt skipped / Real.fromInt total
        else 0.0
    in
      "sPolys=" ^ Int.toString sPolys ^ ", gmSkipped=" ^ Int.toString skipped
      ^ " (" ^ fmt 1 pct ^ "% saved)"
    end

  fun runRatGroebnerClassicWork (nPasses : int) : {
    tcBasisLen : int, chBasisLen : int,
    sPolysPerPass : int, skippedPerPass : int
  } =
    let
      val rTcGrev : RatGroebner.ring = {spec = mkSpec ["x", "y", "z"], order = RatGroebner.GrevLex}
      val tcGrev = [
        RatGroebner.fromTerms (rTcGrev, [(ratI 1, mkMono [0, 1, 0]), (ratI (~1), mkMono [2, 0, 0])]),
        RatGroebner.fromTerms (rTcGrev, [(ratI 1, mkMono [0, 0, 1]), (ratI (~1), mkMono [3, 0, 0])])
      ]
      val rTcLex : RatGroebner.ring = {spec = mkSpec ["x", "y", "z"], order = RatGroebner.Lex}
      val tcLex = [
        RatGroebner.fromTerms (rTcLex, [(ratI 1, mkMono [0, 1, 0]), (ratI (~1), mkMono [2, 0, 0])]),
        RatGroebner.fromTerms (rTcLex, [(ratI 1, mkMono [0, 0, 1]), (ratI (~1), mkMono [3, 0, 0])])
      ]
      val rChLex : RatGroebner.ring = {spec = mkSpec ["x", "y"], order = RatGroebner.Lex}
      val chLex = [
        RatGroebner.fromTerms (rChLex, [(ratI 1, mkMono [2, 0]), (ratI 1, mkMono [0, 2]), (ratI (~1), mkMono [0, 0])]),
        RatGroebner.fromTerms (rChLex, [(ratI 1, mkMono [1, 1]), (rat (~1, 2), mkMono [0, 0])])
      ]
      val rChGrev : RatGroebner.ring = {spec = mkSpec ["x", "y"], order = RatGroebner.GrevLex}
      val chGrev = [
        RatGroebner.fromTerms (rChGrev, [(ratI 1, mkMono [2, 0]), (ratI 1, mkMono [0, 2]), (ratI (~1), mkMono [0, 0])]),
        RatGroebner.fromTerms (rChGrev, [(ratI 1, mkMono [1, 1]), (rat (~1, 2), mkMono [0, 0])])
      ]
      val tcMember =
        RatGroebner.fromTerms (rTcGrev, [(ratI 1, mkMono [0, 3, 0]), (ratI (~1), mkMono [0, 0, 2])])

      fun solveOne (r, gens, expLen) =
        case RatGroebner.groebnerWith RatGroebner.defaultBudget (r, gens) of
          RatGroebner.ReducedBasis {basis, sPolysReduced, pairsSkipped} =>
            if List.length basis = expLen then (basis, sPolysReduced, pairsSkipped)
            else raise Fail "RatGroebner classic unexpected basis length"
        | RatGroebner.BudgetExhausted _ => raise Fail "RatGroebner classic exhausted"

      fun loop (k, lastSp, lastSk, tcL, chL, tcBasisLast) =
        if k >= nPasses then
          (tcBasisLast, {tcBasisLen = tcL, chBasisLen = chL, sPolysPerPass = lastSp, skippedPerPass = lastSk})
        else
          let
            val (b1, sp1, sk1) = solveOne (rTcGrev, tcGrev, 3)
            val (_, sp2, sk2) = solveOne (rTcLex, tcLex, 4)
            val (b3, sp3, sk3) = solveOne (rChLex, chLex, 2)
            val (_, sp4, sk4) = solveOne (rChGrev, chGrev, 3)
          in
            loop (k + 1, sp1 + sp2 + sp3 + sp4, sk1 + sk2 + sk3 + sk4, List.length b1, List.length b3, b1)
          end

      val (tcBasis, res) = loop (0, 0, 0, 0, 0, [])
      val cert = RatGroebner.divMod (tcMember, tcBasis)
      val () =
        if RatGroebner.isMember (tcBasis, tcMember)
           andalso RatGroebner.verifyCofactor cert
           andalso RatGroebner.isZero (#remainder cert)
        then ()
        else raise Fail "twisted cubic cofactor cert invalid"
    in
      res
    end

  fun runRatGroebnerCyclic4Work (nPasses : int) : {
    basisLen : int, sPolysReduced : int, criteriaSkipped : int
  } =
    let
      val rC4 : RatGroebner.ring = {
        spec = mkSpec ["x", "y", "z", "w"],
        order = RatGroebner.GrevLex
      }
      val c4Gens = [
        RatGroebner.fromTerms (rC4, [(ratI 1, mkMono [1, 0, 0, 0]), (ratI 1, mkMono [0, 1, 0, 0]),
                                     (ratI 1, mkMono [0, 0, 1, 0]), (ratI 1, mkMono [0, 0, 0, 1])]),
        RatGroebner.fromTerms (rC4, [(ratI 1, mkMono [1, 1, 0, 0]), (ratI 1, mkMono [0, 1, 1, 0]),
                                     (ratI 1, mkMono [0, 0, 1, 1]), (ratI 1, mkMono [1, 0, 0, 1])]),
        RatGroebner.fromTerms (rC4, [(ratI 1, mkMono [1, 1, 1, 0]), (ratI 1, mkMono [0, 1, 1, 1]),
                                     (ratI 1, mkMono [1, 0, 1, 1]), (ratI 1, mkMono [1, 1, 0, 1])]),
        RatGroebner.fromTerms (rC4, [(ratI 1, mkMono [1, 1, 1, 1]), (ratI (~1), mkMono [0, 0, 0, 0])])
      ]
      fun loop (k, bLen, sp, sk) =
        if k >= nPasses then {basisLen = bLen, sPolysReduced = sp, criteriaSkipped = sk}
        else
          case RatGroebner.groebnerWith RatGroebner.defaultBudget (rC4, c4Gens) of
            RatGroebner.ReducedBasis {basis, sPolysReduced, pairsSkipped} =>
              if List.length basis = 7 andalso pairsSkipped > 0 then
                loop (k + 1, List.length basis, sPolysReduced, pairsSkipped)
              else raise Fail "Cyclic-4 unexpected reduced basis"
          | RatGroebner.BudgetExhausted _ => raise Fail "Cyclic-4 exhausted"
    in
      loop (0, 0, 0, 0)
    end

  fun runGf2GroebnerColorAndSatWork (nPasses : int) : {
    k3BasisLen : int, k4BasisLen : int, phpBasisLen : int,
    sPolysPerPass : int, skippedPerPass : int
  } =
    let
      fun bOne (r : Gf2Groebner.ring) = Gf2Groebner.one r
      fun bNot (r, p) = Gf2Groebner.add (p, bOne r)
      fun bAnd (p, q) = Gf2Groebner.mul (p, q)
      fun bOr (p, q) = Gf2Groebner.add (Gf2Groebner.add (p, q), Gf2Groebner.mul (p, q))
      fun fieldPolys (r : Gf2Groebner.ring, n : int) =
        List.tabulate (n, fn i =>
          let val xi = gf2Var (r, i)
          in Gf2Groebner.add (Gf2Groebner.mul (xi, xi), xi) end)

      (* Graph 3-coloring in F_2: 2 bits (a_v, b_v) per vertex; forbid (1,1) via a_v*b_v = 0;
         forbid equal colors on edge (u,v) via (1 + a_u + a_v)*(1 + b_u + b_v) = 0. *)
      fun build3ColorIdeal (nVerts : int, edges : (int * int) list)
          : Gf2Groebner.ring * Gf2Groebner.poly list =
        let
          val nVars = 2 * nVerts
          val r : Gf2Groebner.ring = {
            spec = {vars = Vector.tabulate (nVars, fn i =>
              (if i mod 2 = 0 then "a" else "b") ^ Int.toString (i div 2))},
            order = Gf2Groebner.GrevLex
          }
          fun va v = gf2Var (r, 2 * v)
          fun vb v = gf2Var (r, 2 * v + 1)
          val colorValid = List.tabulate (nVerts, fn v => bAnd (va v, vb v))
          val edgePolys =
            List.map (fn (u, v) =>
              bAnd (bNot (r, Gf2Groebner.add (va u, va v)),
                    bNot (r, Gf2Groebner.add (vb u, vb v)))) edges
        in
          (r, fieldPolys (r, nVars) @ colorValid @ edgePolys)
        end

      val (rK3, k3Ideal) = build3ColorIdeal (3, [(0, 1), (1, 2), (0, 2)])
      val (rK4, k4Ideal) = build3ColorIdeal (4, [(0, 1), (0, 2), (0, 3), (1, 2), (1, 3), (2, 3)])

      (* Boolean SAT in F_2: PHP(3,2) UNSAT (6 vars) *)
      val rPhp : Gf2Groebner.ring = {
        spec = mkSpec ["p00", "p01", "p10", "p11", "p20", "p21"],
        order = Gf2Groebner.GrevLex
      }
      val p00 = gf2Var (rPhp, 0)
      val p01 = gf2Var (rPhp, 1)
      val p10 = gf2Var (rPhp, 2)
      val p11 = gf2Var (rPhp, 3)
      val p20 = gf2Var (rPhp, 4)
      val p21 = gf2Var (rPhp, 5)
      val phpIdeal =
        fieldPolys (rPhp, 6)
        @ [bNot (rPhp, bOr (p00, p01)),
           bNot (rPhp, bOr (p10, p11)),
           bNot (rPhp, bOr (p20, p21)),
           bAnd (p00, p10), bAnd (p00, p20), bAnd (p10, p20),
           bAnd (p01, p11), bAnd (p01, p21), bAnd (p11, p21)]

      fun isUnitBasis (r, basis) =
        case basis of
          [b] => Gf2Groebner.toTerms b = Gf2Groebner.toTerms (bOne r)
        | _ => false

      fun loop (k, k3L, k4L, phpL, lastSp, lastSk, phpBasisLast) =
        if k >= nPasses then
          (phpBasisLast,
           {k3BasisLen = k3L, k4BasisLen = k4L, phpBasisLen = phpL,
            sPolysPerPass = lastSp, skippedPerPass = lastSk})
        else
          let
            val (l1, sp1, sk1) =
              case Gf2Groebner.groebnerWith Gf2Groebner.defaultBudget (rK3, k3Ideal) of
                Gf2Groebner.ReducedBasis {basis, sPolysReduced, pairsSkipped} =>
                  if not (isUnitBasis (rK3, basis)) then
                    (List.length basis, sPolysReduced, pairsSkipped)
                  else raise Fail "F2 K3 should be 3-colorable"
              | Gf2Groebner.BudgetExhausted _ => raise Fail "F2 K3 exhausted"
            val (l2, sp2, sk2) =
              case Gf2Groebner.groebnerWith Gf2Groebner.defaultBudget (rK4, k4Ideal) of
                Gf2Groebner.ReducedBasis {basis, sPolysReduced, pairsSkipped} =>
                  if isUnitBasis (rK4, basis) then
                    (List.length basis, sPolysReduced, pairsSkipped)
                  else raise Fail "F2 K4 should NOT be 3-colorable"
              | Gf2Groebner.BudgetExhausted _ => raise Fail "F2 K4 exhausted"
            val (b3, sp3, sk3) =
              case Gf2Groebner.groebnerWith Gf2Groebner.defaultBudget (rPhp, phpIdeal) of
                Gf2Groebner.ReducedBasis {basis, sPolysReduced, pairsSkipped} =>
                  if isUnitBasis (rPhp, basis) then
                    (basis, sPolysReduced, pairsSkipped)
                  else raise Fail "F2 PHP(3,2) should be UNSAT"
              | Gf2Groebner.BudgetExhausted _ => raise Fail "F2 PHP(3,2) exhausted"
          in
            loop (k + 1, l1, l2, List.length b3, sp1 + sp2 + sp3, sk1 + sk2 + sk3, b3)
          end

      val (phpBasis, res) = loop (0, 0, 0, 0, 0, 0, [])
      val cert = Gf2Groebner.divMod (bOne rPhp, phpBasis)
      val () =
        if Gf2Groebner.isMember (phpBasis, bOne rPhp)
           andalso Gf2Groebner.verifyCofactor cert
           andalso Gf2Groebner.isZero (#remainder cert)
        then ()
        else raise Fail "F2 PHP(3,2) cofactor cert invalid"
    in
      res
    end

  (* ---- Fast Smoke Tests (Default Mode for `make test-lib`, < 2s) ---- *)

  fun smokeMixfix () : unit =
    let
      val (foOps, foNodes, foOk) = runMixfixFoWork 1
      val (hoOps, hoOk) = runMixfixHoWork 1
    in
      check ("mixfix/FO+HO parse & Pretty.doc print round-trip smoke",
             foOps = 10 andalso foOk = 10 andalso foNodes > 0
             andalso hoOps = 4 andalso hoOk = 4)
    end

  fun smokeUnify () : unit =
    let
      val (synOps, synOk) = runSyntacticUnifyWork 3
      val ac = runAcUnifyWork (1, 1)
      val (brOps, brOk) = runBooleanRingUnifyWork 1
      val (hoOps, hoOk) = runMillerHoUnifyWork 1
    in
      check ("unify/syntactic + AC + BooleanRing + Miller HO smoke",
             synOps = 18 andalso synOk = 18
             andalso #csu22 ac = 7 andalso #csu32 ac > 7 andalso #csuAc1 ac = 1
             andalso brOps = 6 andalso brOk = 6
             andalso hoOps = 6 andalso hoOk = 6)
    end

  fun smokeRewriteAndCompletion () : unit =
    let
      val (gRules, nGroup, itersG) = runHuetGroupWork 1
      val (nAb, itersAb) = runPetersonStickelAcWork 1
      val (nNorms, nSteps) = runTrsNormalizeWork (gRules, 1)
    in
      check ("rewrite+completion/Huet 10-rule + Peterson-Stickel 5-rule + TRS smoke",
             nGroup = 10 andalso itersG > 0
             andalso nAb = 5 andalso itersAb > 0
             andalso nNorms = 7 andalso nSteps > 0)
    end

  fun smokeSatAndRobdd () : unit =
    let
      val rup54 = runSatPhpCdcl (5, 4)
      val dpll43 = runSatPhpDpll (4, 3)
      val bdd43 = runSatPhpRobdd (4, 3)
      val r3 = runSatRandom3Sat3Way (4, 12, 52)
    in
      check ("sat/CDCL+RUP + DPLL + ROBDD PHP & random 3-SAT smoke",
             rup54 > 0
             andalso #conflicts dpll43 > 0
             andalso bdd43 > 2
             andalso #satCnt r3 + #unsatCnt r3 = 4)
    end

  fun smokeFolAtp () : unit =
    let
      val (ordProofs, ordSteps) = runFolOrderedPelletierWork (false, 1)
      val (supProofs, supSteps, supInfs, demInfs) = runFolSuperpositionWork (false, 1)
    in
      check ("fol/OrderedResolution Pelletier + Superposition Group smoke",
             ordProofs = 5 andalso ordSteps > 0
             andalso supProofs = 3 andalso supSteps > 0
             andalso supInfs > 0 andalso demInfs > 0)
    end

  fun smokeModalTableaux () : unit =
    let
      val m = runModalTableauxWork 1
    in
      check ("modal/K-T-S4-S5-Kn tableaux valid proofs + finite countermodels smoke",
             #totalSolved m = 16 andalso #validCnt m = 8 andalso #cmCnt m = 8
             andalso #totalWorlds m >= 8)
    end

  fun smokeGroebner () : unit =
    let
      val ratC = runRatGroebnerClassicWork 1
      val cyc4 = runRatGroebnerCyclic4Work 1
      val f2 = runGf2GroebnerColorAndSatWork 1
    in
      check ("groebner/RatGroebner (cubic/circ-hyp/cyclic-4) + Gf2Groebner (3-col/SAT) + GM smoke",
             #tcBasisLen ratC = 3 andalso #chBasisLen ratC = 2
             andalso #basisLen cyc4 = 7 andalso #criteriaSkipped cyc4 > 0
             andalso #k3BasisLen f2 > 1 andalso #k4BasisLen f2 = 1 andalso #phpBasisLen f2 = 1
             andalso #skippedPerPass f2 > 0)
    end

  val tests =
    Test.describe "logic/bench"
      [Test.it "mixfix/fo-and-ho-parse-pretty" smokeMixfix,
       Test.it "unify/syntactic-ac-boolean-miller" smokeUnify,
       Test.it "rewrite-completion/huet-ps-trs" smokeRewriteAndCompletion,
       Test.it "sat/cdcl-dpll-robdd-php-3sat" smokeSatAndRobdd,
       Test.it "fol/ordered-resolution-and-superposition" smokeFolAtp,
       Test.it "modal/kripke-tableaux-k-t-s4-s5-kn" smokeModalTableaux,
       Test.it "groebner/rat-and-gf2-gebauer-moeller" smokeGroebner]

  (* ---- Full -O2 Benchmark Mode (`--bench`) ---- *)

  fun benchMixfix () : real =
    let
      val nFo = 30
      val nHo = 40
      val ((foOps, foNodes, _), foMs) = timeMs (fn () => runMixfixFoWork nFo)
      val ((hoOps, _), hoMs) = timeMs (fn () => runMixfixHoWork nHo)
    in
      printMdRow ("1a. mixfix/FO parse+Pretty.doc (prop+custom)",
                  Int.toString foOps ^ " round-trips",
                  foMs,
                  fmtRate (ratePerSec (Real.fromInt foOps, foMs), "rt"),
                  "ASCII+Unicode verified, " ^ Int.toString foNodes ^ " AST nodes");
      printMdRow ("1b. mixfix/HO parse+Pretty.doc (folEq)",
                  Int.toString hoOps ^ " round-trips",
                  hoMs,
                  fmtRate (ratePerSec (Real.fromInt hoOps, hoMs), "rt"),
                  "quantified binders, alpha-eq verified");
      foMs + hoMs
    end

  fun benchUnify () : real =
    let
      val nSyn = 800
      val nAcS = 25
      val nAcL = 3
      val nBr = 200
      val nHo = 250
      val ((synOps, _), synMs) = timeMs (fn () => runSyntacticUnifyWork nSyn)
      val (ac, acMs) = timeMs (fn () => runAcUnifyWork (nAcS, nAcL))
      val ((brOps, _), brMs) = timeMs (fn () => runBooleanRingUnifyWork nBr)
      val ((hoOps, _), hoMs) = timeMs (fn () => runMillerHoUnifyWork nHo)
    in
      printMdRow ("2a. unify/syntactic Martelli-Montanari+lgg",
                  Int.toString synOps ^ " problems",
                  synMs,
                  fmtRate (ratePerSec (Real.fromInt synOps, synMs), "prob"),
                  "unify/unifyList/match/antiUnify 100% verified");
      printMdRow ("2b. unify/AC Stickel-CD (x+y=u+v, x+y+z=u+v)",
                  Int.toString nAcS ^ "x2-2 + " ^ Int.toString nAcL ^ "x3-2",
                  acMs,
                  fmtRate (ratePerSec (Real.fromInt (#totalVerified ac), acMs), "unif"),
                  "CSU: 2-2=" ^ Int.toString (#csu22 ac)
                  ^ ", 3-2=" ^ Int.toString (#csu32 ac)
                  ^ ", AC1=" ^ Int.toString (#csuAc1 ac) ^ " (all verified)");
      printMdRow ("2c. unify/BooleanRing SVE (unitary MGU)",
                  Int.toString brOps ^ " problems",
                  brMs,
                  fmtRate (ratePerSec (Real.fromInt brOps, brMs), "prob"),
                  "Loewenheim/SVE 2-4 vars + free consts verified");
      printMdRow ("2d. unify/Miller L_lambda HO pattern",
                  Int.toString hoOps ^ " problems",
                  hoMs,
                  fmtRate (ratePerSec (Real.fromInt hoOps, hoMs), "prob"),
                  "imitation/perm/pruning/flex-flex verified");
      synMs + acMs + brMs + hoMs
    end

  fun benchRewriteAndCompletion () : real =
    let
      val nHuet = 20
      val nPs = 4
      val nNorm = 150
      val ((gRules, nG, itersG), huetMs) = timeMs (fn () => runHuetGroupWork nHuet)
      val ((nAb, itersAb), psMs) = timeMs (fn () => runPetersonStickelAcWork nPs)
      val ((nNorms, nSteps), normMs) = timeMs (fn () => runTrsNormalizeWork (gRules, nNorm))
    in
      printMdRow ("3a. completion/Huet (1981) Group 10-rule",
                  Int.toString nHuet ^ " completions",
                  huetMs,
                  fmtRate (ratePerSec (Real.fromInt nHuet, huetMs), "comp"),
                  Int.toString nG ^ " rules, " ^ Int.toString (itersG div nHuet)
                  ^ " iters/run, Newman confluent");
      printMdRow ("3b. completion/Peterson-Stickel AC Abelian",
                  Int.toString nPs ^ " completions",
                  psMs,
                  fmtRate (ratePerSec (Real.fromInt nPs, psMs), "comp"),
                  Int.toString nAb ^ " AC rules, " ^ Int.toString (itersAb div nPs)
                  ^ " iters/run, eqProof verified");
      printMdRow ("3c. rewrite/TRS normalize + verifyProof",
                  Int.toString nNorms ^ " chains",
                  normMs,
                  fmtRate (ratePerSec (Real.fromInt nSteps, normMs), "step"),
                  Int.toString nSteps ^ " verified steps (Group Inner/Outer + SKI)");
      huetMs + psMs + normMs
    end

  fun benchSatAndRobdd () : real =
    let
      val nPhp54 = 10
      val nPhp65 = 5
      val nDpll54 = 5
      val nBdd43 = 10
      fun repeatFn (0, last, _) = last
        | repeatFn (k, _, f) = repeatFn (k - 1, f (), f)
      val (rup54, cdcl54Ms) =
        timeMs (fn () => repeatFn (nPhp54, 0, fn () => runSatPhpCdcl (5, 4)))
      val (rup65, cdcl65Ms) =
        timeMs (fn () => repeatFn (nPhp65, 0, fn () => runSatPhpCdcl (6, 5)))
      val (dpll54, dpll54Ms) =
        timeMs (fn () =>
          repeatFn (nDpll54, {splits = 0, units = 0, conflicts = 0}, fn () => runSatPhpDpll (5, 4)))
      val (bdd43, bdd43Ms) =
        timeMs (fn () => repeatFn (nBdd43, 0, fn () => runSatPhpRobdd (4, 3)))
      val (bdd54, bdd54Ms) =
        timeMs (fn () => runSatPhpRobdd (5, 4))
      val nR3 = 32
      val r3 = runSatRandom3Sat3Way (nR3, 14, 62)
      val nLarge = 25
      val ((lSat, lUnsat, lRup), largeMs) = timeMs (fn () => runSatRandom3SatLargeCdcl nLarge)
    in
      printMdRow ("4a. sat/CDCL+RUP PHP(5,4)",
                  Int.toString nPhp54 ^ " x (20v, 45c)",
                  cdcl54Ms,
                  fmtRate (ratePerSec (Real.fromInt (nPhp54 * rup54), cdcl54Ms), "rup"),
                  "UNSAT, RUP=" ^ Int.toString rup54 ^ " lemmas/run (verified)");
      printMdRow ("4b. sat/CDCL+RUP PHP(6,5)",
                  Int.toString nPhp65 ^ " x (30v, 81c)",
                  cdcl65Ms,
                  fmtRate (ratePerSec (Real.fromInt (nPhp65 * rup65), cdcl65Ms), "rup"),
                  "UNSAT, RUP=" ^ Int.toString rup65 ^ " lemmas/run (verified)");
      printMdRow ("4c. sat/DPLL+proof PHP(5,4)",
                  Int.toString nDpll54 ^ " x (20v, 45c)",
                  dpll54Ms,
                  fmtRate (ratePerSec (Real.fromInt (nDpll54 * #conflicts dpll54), dpll54Ms), "conf"),
                  "UNSAT, splits=" ^ Int.toString (#splits dpll54)
                  ^ ", units=" ^ Int.toString (#units dpll54)
                  ^ ", conf=" ^ Int.toString (#conflicts dpll54) ^ "/run");
      printMdRow ("4d. sat/ROBDD PHP(4,3) & PHP(5,4)",
                  "10xPHP43 + 1xPHP54",
                  bdd43Ms + bdd54Ms,
                  fmtRate (ratePerSec (Real.fromInt (nBdd43 * bdd43 + bdd54), bdd43Ms + bdd54Ms), "node"),
                  "UNSAT (satCount=0), PHP43=" ^ Int.toString bdd43
                  ^ ", PHP54=" ^ Int.toString bdd54 ^ " nodes");
      printMdRow ("4e. sat/Random 3-SAT CDCL (14v/62c)",
                  Int.toString nR3 ^ " instances",
                  #cdclMs r3,
                  fmtRate (ratePerSec (Real.fromInt nR3, #cdclMs r3), "inst"),
                  "SAT=" ^ Int.toString (#satCnt r3) ^ "/UNSAT=" ^ Int.toString (#unsatCnt r3)
                  ^ ", RUP=" ^ Int.toString (#rupLemmas r3) ^ " lemmas");
      printMdRow ("4f. sat/Random 3-SAT DPLL (14v/62c)",
                  Int.toString nR3 ^ " instances",
                  #dpllMs r3,
                  fmtRate (ratePerSec (Real.fromInt nR3, #dpllMs r3), "inst"),
                  "100% agree, splits=" ^ Int.toString (#dpllSplits r3)
                  ^ ", conf=" ^ Int.toString (#dpllConflicts r3));
      printMdRow ("4g. sat/Random 3-SAT ROBDD (14v/62c)",
                  Int.toString nR3 ^ " instances",
                  #bddMs r3,
                  fmtRate (ratePerSec (Real.fromInt (#bddNodesTotal r3), #bddMs r3), "node"),
                  "100% agree, total=" ^ Int.toString (#bddNodesTotal r3)
                  ^ " nodes (max=" ^ Int.toString (#bddNodesMax r3) ^ ")");
      printMdRow ("4h. sat/Random 3-SAT CDCL+RUP (45v/195c)",
                  Int.toString nLarge ^ " phase-trans inst",
                  largeMs,
                  fmtRate (ratePerSec (Real.fromInt nLarge, largeMs), "inst"),
                  "SAT=" ^ Int.toString lSat ^ "/UNSAT=" ^ Int.toString lUnsat
                  ^ ", RUP=" ^ Int.toString lRup ^ " lemmas (verified)");
      cdcl54Ms + cdcl65Ms + dpll54Ms + bdd43Ms + bdd54Ms
      + #cdclMs r3 + #dpllMs r3 + #bddMs r3 + largeMs
    end

  fun benchFolAtp () : real =
    let
      val nOrd = 2
      val nSup = 3
      val ((ordP, ordSt), ordMs) = timeMs (fn () => runFolOrderedPelletierWork (true, nOrd))
      val ((supP, supSt, supInfs, demInfs), supMs) = timeMs (fn () => runFolSuperpositionWork (true, nSup))
    in
      printMdRow ("5a. fol/OrderedResolution (Pelletier+Sr)",
                  Int.toString nOrd ^ " x 8 theorems",
                  ordMs,
                  fmtRate (ratePerSec (Real.fromInt ordP, ordMs), "thm"),
                  Int.toString ordP ^ " verified proofs, " ^ Int.toString ordSt
                  ^ " DAG steps (incl. Pel34, Pel47)");
      printMdRow ("5b. fol/Superposition (Group eq + Pel48)",
                  Int.toString nSup ^ " x 5 theorems",
                  supMs,
                  fmtRate (ratePerSec (Real.fromInt supP, supMs), "thm"),
                  Int.toString supP ^ " verified proofs, " ^ Int.toString supSt
                  ^ " steps (sup=" ^ Int.toString supInfs ^ ", demod=" ^ Int.toString demInfs ^ ")");
      ordMs + supMs
    end

  fun benchModal () : real =
    let
      val nPasses = 40
      val (m, modMs) = timeMs (fn () => runModalTableauxWork nPasses)
    in
      printMdRow ("6.  modal/Tableaux K/T/S4/S5/K_n",
                  Int.toString (#totalSolved m) ^ " decisions",
                  modMs,
                  fmtRate (ratePerSec (Real.fromInt (#totalSolved m), modMs), "dec"),
                  Int.toString (#validCnt m) ^ " proofs + " ^ Int.toString (#cmCnt m)
                  ^ " countermodels (" ^ Int.toString (#totalWorlds m) ^ " worlds)");
      modMs
    end

  fun benchGroebner () : real =
    let
      val nRatC = 40
      val nCyc4 = 100
      val nF2 = 10
      val (ratC, ratCMs) = timeMs (fn () => runRatGroebnerClassicWork nRatC)
      val (cyc4, cyc4Ms) = timeMs (fn () => runRatGroebnerCyclic4Work nCyc4)
      val (f2, f2Ms) = timeMs (fn () => runGf2GroebnerColorAndSatWork nF2)
    in
      printMdRow ("7a. groebner/RatGroebner (cubic + circ-hyp)",
                  Int.toString nRatC ^ " x 4 bases",
                  ratCMs,
                  fmtRate (ratePerSec (Real.fromInt (nRatC * 4), ratCMs), "gb"),
                  "basis=3/4/2/3, " ^ fmtGmSavings (#sPolysPerPass ratC, #skippedPerPass ratC) ^ "/pass");
      printMdRow ("7b. groebner/RatGroebner Cyclic-4 (GrevLex)",
                  Int.toString nCyc4 ^ " x Cyclic-4/Q",
                  cyc4Ms,
                  fmtRate (ratePerSec (Real.fromInt nCyc4, cyc4Ms), "gb"),
                  "basis=" ^ Int.toString (#basisLen cyc4) ^ ", "
                  ^ fmtGmSavings (#sPolysReduced cyc4, #criteriaSkipped cyc4));
      printMdRow ("7c. groebner/Gf2Groebner (3-color+Bool SAT)",
                  Int.toString nF2 ^ " x (K3+K4+PHP32)",
                  f2Ms,
                  fmtRate (ratePerSec (Real.fromInt (nF2 * 3), f2Ms), "gb"),
                  "basis=" ^ Int.toString (#k3BasisLen f2) ^ "/" ^ Int.toString (#k4BasisLen f2)
                  ^ "/" ^ Int.toString (#phpBasisLen f2) ^ ", "
                  ^ fmtGmSavings (#sPolysPerPass f2, #skippedPerPass f2) ^ "/pass");
      ratCMs + cyc4Ms + f2Ms
    end

  fun runBench (args : string list) : unit =
    let
      fun has s = List.exists (fn a => a = s) args
      val wantCat =
        has "mixfix" orelse has "unify" orelse has "rewrite"
        orelse has "sat" orelse has "fol" orelse has "modal" orelse has "groebner"
      fun doCat c = not wantCat orelse has c
      val () = printMdHeader ()
      val t1 = if doCat "mixfix" then benchMixfix () else 0.0
      val t2 = if doCat "unify" then benchUnify () else 0.0
      val t3 = if doCat "rewrite" then benchRewriteAndCompletion () else 0.0
      val t4 = if doCat "sat" then benchSatAndRobdd () else 0.0
      val t5 = if doCat "fol" then benchFolAtp () else 0.0
      val t6 = if doCat "modal" then benchModal () else 0.0
      val t7 = if doCat "groebner" then benchGroebner () else 0.0
      val total = t1 + t2 + t3 + t4 + t5 + t6 + t7
    in
      printMdRow ("TOTAL (all selected workloads)", "M15 suite", total,
                  "-", "deterministic zero-graphics lib/logic")
    end
end

structure LogicBenchMain =
  Main (struct val name = "logic/bench" val tests = LogicBench.tests end)

val () =
  let
    val args = CommandLine.arguments ()
    val isBench = List.exists (fn a => a = "--bench") args
  in
    if isBench then LogicBench.runBench args
    else LogicBenchMain.main ()
  end
