(* Standalone Rune-only example: Knuth-Bendix & Huet (1981) Group completion,
   Ordered/Unfailing and Peterson-Stickel AC-Completion for Abelian Groups,
   Newman confluence checks, canonical reduced Groebner bases over Q (twisted
   cubic, circle-hyperbola, Katsura-3, Cyclic-3/4, graph 3-coloring) and F2
   (Boolean SAT / PHP(3,2) / Peirce's law) with verified cofactor certificates,
   Rocq .v and Graphviz DOT proof export, and a publication-grade 2x2 figure
   via lib/plot -> validated PNG / SVG 2 / PDF 2.0.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure CompletionRewritingAndGroebnerExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("completion_rewriting_and_groebner failed: " ^ msg)

  fun fmt2 (x : real) : string =
    if not (Real.isFinite x) then
      if x > 0.0 then "inf" else if x < 0.0 then "-inf" else "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 2)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 2)) x

  fun hasBytesPrefix (v : Word8Vector.vector, expected : Word8.word list) : bool =
    let
      fun lp (_, []) = true
        | lp (i, w :: rest) =
            i < Word8Vector.length v
            andalso Word8Vector.sub (v, i) = w
            andalso lp (i + 1, rest)
    in
      lp (0, expected)
    end

  fun hasAsciiPrefix (v : Word8Vector.vector, s : string) : bool =
    let
      val n = String.size s
      fun lp i =
        if i >= n then true
        else Word8.toInt (Word8Vector.sub (v, i)) = Char.ord (String.sub (s, i))
             andalso lp (i + 1)
    in
      Word8Vector.length v >= n andalso lp 0
    end

  fun imageLumaVariance (img : Image.t) : real =
    let
      val w = Image.width img
      val h = Image.height img
      val stepX = Int.max (1, w div 80)
      val stepY = Int.max (1, h div 60)
      fun scanY (y, n, s1, s2) =
        if y >= h then (n, s1, s2)
        else
          let
            fun scanX (x, cn, cs1, cs2) =
              if x >= w then (cn, cs1, cs2)
              else
                let
                  val (r, g, b, _) = Image.getRgba8 (img, x, y)
                  val luma =
                    0.299 * Real.fromInt (Word8.toInt r)
                    + 0.587 * Real.fromInt (Word8.toInt g)
                    + 0.114 * Real.fromInt (Word8.toInt b)
                in
                  scanX (x + stepX, cn + 1, cs1 + luma, cs2 + luma * luma)
                end
            val (n1, s1', s2') = scanX (0, n, s1, s2)
          in
            scanY (y + stepY, n1, s1', s2')
          end
      val (cnt, sum1, sum2) = scanY (0, 0, 0.0, 0.0)
    in
      if cnt < 2 then 0.0
      else
        let val mu = sum1 / Real.fromInt cnt
        in Real.max (0.0, sum2 / Real.fromInt cnt - mu * mu) end
    end

  fun readAllBytes (path : string) : Word8Vector.vector option =
    let
      val ins = BinIO.openIn path
      fun lp acc =
        let val chunk = BinIO.inputN (ins, 65536)
        in
          if Word8Vector.length chunk = 0 then Word8Vector.concat (List.rev acc)
          else lp (chunk :: acc)
        end
      val bytes = lp [] handle ex => (BinIO.closeIn ins; raise ex)
      val () = BinIO.closeIn ins
    in
      SOME bytes
    end
    handle IO.Io _ => NONE

  fun writeBytes (path : string, bytes : Word8Vector.vector) : unit =
    let
      val outs = BinIO.openOut path
      val () = (BinIO.output (outs, bytes); BinIO.closeOut outs)
               handle ex => (BinIO.closeOut outs; raise ex)
    in () end

  fun writeText (path : string, text : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, text); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

  fun withTempDir (f : string -> 'a) : 'a =
    let
      val base = OS.FileSys.tmpName ()
      val () = (OS.FileSys.remove base handle OS.SysErr _ => ())
      val () = OS.FileSys.mkDir base
      fun cleanup () =
        (let
           val ds = OS.FileSys.openDir base
           fun lp () =
             case OS.FileSys.readDir ds of
               NONE => ()
             | SOME nm =>
                 (if nm <> "." andalso nm <> ".." then
                    (OS.FileSys.remove (OS.Path.concat (base, nm))
                     handle OS.SysErr _ => ())
                  else ();
                  lp ())
           val () = (lp () handle ex => (OS.FileSys.closeDir ds; raise ex))
           val () = OS.FileSys.closeDir ds
         in
           OS.FileSys.rmDir base
         end)
        handle OS.SysErr _ => ()
    in
      (let val r = f base val () = cleanup () in r end)
      handle ex => (cleanup (); raise ex)
    end

  datatype cli_mode = Help | Run of string option

  fun parseArgs (args : string list) : cli_mode =
    let
      fun loop ([], outOpt) = Run outOpt
        | loop ("-h" :: _, _) = Help
        | loop ("--help" :: _, _) = Help
        | loop ("--out" :: dir :: rest, _) =
            if String.size dir = 0 then raise Fail "empty --out directory"
            else loop (rest, SOME dir)
        | loop (["--out"], _) = raise Fail "missing directory after --out"
        | loop (arg :: rest, outOpt) =
            if String.isPrefix "--out=" arg then
              let val dir = String.extract (arg, 6, NONE)
              in
                if String.size dir = 0 then raise Fail "empty --out directory"
                else loop (rest, SOME dir)
              end
            else raise Fail ("unknown argument: " ^ arg ^ " (use --out DIR or --help)")
    in
      loop (args, NONE)
    end

  fun ensureDir (dir : string) : unit =
    let
      val exists = (OS.FileSys.isDir dir handle OS.SysErr _ => false)
    in
      if exists then ()
      else
        let
          val parent = OS.Path.dir dir
          val () =
            if String.size parent > 0 andalso parent <> dir andalso parent <> "." andalso parent <> "/" then
              ensureDir parent
            else ()
        in
          OS.FileSys.mkDir dir
        end
    end

  fun withOutputDir (outOpt : string option, f : string -> 'a) : 'a =
    case outOpt of
      NONE => withTempDir f
    | SOME dir => (ensureDir dir; f dir)

  fun loadPublicationBook () : FontBook.t * bool =
    let
      val paths = [
        "/usr/share/texmf/fonts/opentype/public/lm/lmroman10-regular.otf"
      ]
      fun addIf (p, b) =
        case readAllBytes p of
          NONE => b
        | SOME bytes =>
            (FontBook.addFontBytes (b, bytes)
             handle OpenType.OpenTypeError _ => b)
      val book = List.foldl addIf (FontBook.default ()) paths
      val hasLm =
        List.exists (fn fi => String.isPrefix "Latin Modern" (#family fi)) (FontBook.faces book)
    in
      (book, hasLm)
    end

  fun memberInt (x : int, xs : int list) : bool =
    List.exists (fn y => y = x) xs

  fun uniqueSvgTagIds (sc : Draw.scene) : Draw.scene =
    let
      val seen : int list ref = ref []
      val nextFrag = ref 100000
      fun freshId (orig : int) : int =
        if not (memberInt (orig, !seen)) then
          (seen := orig :: !seen; orig)
        else
          let val k = !nextFrag in nextFrag := k + 1; k end
      fun walk (n : Draw.node) : Draw.node =
        case n of
          Draw.Tagged {id, role, child} =>
            Draw.Tagged {id = freshId id, role = role, child = walk child}
        | Draw.Group ns => Draw.Group (List.map walk ns)
        | Draw.Transform (m, c) => Draw.Transform (m, walk c)
        | Draw.Clip {contours, rule, child} =>
            Draw.Clip {contours = contours, rule = rule, child = walk child}
        | Draw.Mask {mode, mask, child} =>
            Draw.Mask {mode = mode, mask = walk mask, child = walk child}
        | Draw.Opacity (a, c) => Draw.Opacity (a, walk c)
        | Draw.Blend (bm, c) => Draw.Blend (bm, walk c)
        | Draw.DropShadow {dxPt, dyPt, blurRadiusPt, color, child} =>
            Draw.DropShadow {
              dxPt = dxPt, dyPt = dyPt, blurRadiusPt = blurRadiusPt,
              color = color, child = walk child
            }
        | leaf => leaf
    in
      {
        widthPt = #widthPt sc,
        heightPt = #heightPt sc,
        background = #background sc,
        root = walk (#root sc)
      }
    end

  (* ---- Rational & GF(2) Polynomial Helpers ---- *)

  fun ratI (n : int) : MathAlg.RatField.t =
    MathAlg.RatField.fromInt (IntInf.fromInt n)

  fun ratQ (n : int, d : int) : MathAlg.RatField.t =
    MathAlg.RatField.divF (ratI n, ratI d)

  fun mkMono (exps : int list) : MPoly.mono = Vector.fromList exps

  fun ratRing (vs : string list, ord : RatGroebner.mono_order) : RatGroebner.ring =
    {spec = {vars = Vector.fromList vs}, order = ord}

  fun ratVar (r : RatGroebner.ring, i : int) : RatGroebner.poly =
    let val n = Vector.length (#vars (#spec r))
    in RatGroebner.fromTerms (r, [(ratI 1, Vector.tabulate (n, fn k => if k = i then 1 else 0))]) end

  fun gf2Var (r : Gf2Groebner.ring, i : int) : Gf2Groebner.poly =
    let val n = Vector.length (#vars (#spec r))
    in Gf2Groebner.fromTerms (r, [(MathAlg.Gf2Field.one, Vector.tabulate (n, fn k => if k = i then 1 else 0))]) end

  fun eqRatPoly (a : RatGroebner.poly, b : RatGroebner.poly) : bool =
    RatGroebner.toTerms a = RatGroebner.toTerms b

  fun eqGf2Poly (a : Gf2Groebner.poly, b : Gf2Groebner.poly) : bool =
    Gf2Groebner.toTerms a = Gf2Groebner.toTerms b

  fun ratBasisTotalTerms (basis : RatGroebner.poly list) : int =
    List.foldl (fn (p, acc) => acc + List.length (RatGroebner.toTerms p)) 0 basis

  fun runRatGb (r : RatGroebner.ring, gens : RatGroebner.poly list, label : string)
               : {basis : RatGroebner.poly list, sPolys : int, skipped : int, terms : int} =
    case RatGroebner.groebnerWith RatGroebner.defaultBudget (r, gens) of
      RatGroebner.ReducedBasis {basis, sPolysReduced, pairsSkipped} =>
        {basis = basis, sPolys = sPolysReduced, skipped = pairsSkipped,
         terms = ratBasisTotalTerms basis}
    | RatGroebner.BudgetExhausted {reason, ...} =>
        raise Fail ("RatGroebner budget exhausted on " ^ label ^ ": " ^ reason)

  fun runGf2Gb (r : Gf2Groebner.ring, gens : Gf2Groebner.poly list, label : string)
               : {basis : Gf2Groebner.poly list, sPolys : int, skipped : int} =
    case Gf2Groebner.groebnerWith Gf2Groebner.defaultBudget (r, gens) of
      Gf2Groebner.ReducedBasis {basis, sPolysReduced, pairsSkipped} =>
        {basis = basis, sPolys = sPolysReduced, skipped = pairsSkipped}
    | Gf2Groebner.BudgetExhausted {reason, ...} =>
        raise Fail ("Gf2Groebner budget exhausted on " ^ label ^ ": " ^ reason)

  fun runExample (outOpt : string option) : unit =
    let
      (* ================================================================== *)
      (* 1. Group Theory Completion: Abstract KB Trace, Classic KB & Huet   *)
      (* ================================================================== *)
      val gSign = #sign Theories.group
      val gSort = Signature.requireSort (gSign, "g")
      val gOne = Signature.requireSymbol (gSign, "1")
      val gInv = Signature.requireSymbol (gSign, "inv")
      val gMul = Signature.requireSymbol (gSign, "*")
      val gx = Term.Var (Term.mkVar ("x", gSort))
      val gy = Term.Var (Term.mkVar ("y", gSort))
      val gz = Term.Var (Term.mkVar ("z", gSort))
      val g1 = Term.mkConst gOne
      fun gmul (a, b) = Term.App (gMul, [a, b])
      fun ginv a = Term.App (gInv, [a])

      val gOrd = TermOrder.Lpo [gInv, gMul, gOne]
      val gAxioms = List.map #2 (#axioms Theories.group)

      (* Step-by-step abstract Knuth-Bendix trace for Panel 1 *)
      val initKb : Completion.kb_state = {
        sign = gSign,
        order = gOrd,
        equations = gAxioms,
        rules = []
      }
      fun traceKb (st : Completion.kb_state, stepIdx : int, acc : (int * int * int) list)
                  : Completion.kb_state * (int * int * int) list =
        let
          val pt = (stepIdx, List.length (#rules st), List.length (#equations st))
        in
          if stepIdx >= 400 then (st, List.rev (pt :: acc))
          else
            case Completion.kbStep st of
              NONE => (st, List.rev (pt :: acc))
            | SOME (_, st') => traceKb (st', stepIdx + 1, pt :: acc)
        end
      val (kbFinalSt, kbTrace) = traceKb (initKb, 0, [])
      val kbTotalSteps = List.length kbTrace - 1
      val () = need (List.length (#rules kbFinalSt) = 10 andalso List.null (#equations kbFinalSt),
                     "abstract kbStep did not converge to 10-rule Group TRS")

      (* Classic Knuth-Bendix *)
      val (kbRules, kbIters) =
        case Completion.classicKnuthBendix Completion.defaultBudget (gSign, gOrd, gAxioms) of
          Completion.Convergent {rules, unorientable = [], iterations} => (rules, iterations)
        | _ => raise Fail "classicKnuthBendix did not converge on Group axioms"
      val kbNewman =
        Rewrite.checkConfluenceByNewman Rewrite.defaultBudget ({sign = gSign, rules = kbRules}, gOrd)
      val () = need (List.length kbRules = 10 andalso #confluent kbNewman,
                     "Classic KB Group TRS failed 10-rule or Newman confluence check")

      (* Huet's (1981) Fair Inter-Reducing Completion *)
      val (huetRules, huetIters) =
        case Completion.huetCompletion Completion.defaultBudget (gSign, gOrd, gAxioms) of
          Completion.Convergent {rules, unorientable = [], iterations} => (rules, iterations)
        | _ => raise Fail "huetCompletion did not converge on Group axioms"
      val huetTrs : Rewrite.trs = {sign = gSign, rules = huetRules}
      val huetNewman =
        Rewrite.checkConfluenceByNewman Rewrite.defaultBudget (huetTrs, gOrd)
      val () = need (List.length huetRules = 10 andalso #confluent huetNewman,
                     "Huet Group TRS failed 10-rule or Newman confluence check")

      (* Prove Group consequences and verify every eq_proof *)
      val gGoals = [
        ("right_inv", (gmul (gx, ginv gx), g1)),
        ("double_inv", (ginv (ginv gx), gx)),
        ("inv_antihom", (ginv (gmul (gx, gy)), gmul (ginv gy, ginv gx))),
        ("prod_cancel", (gmul (gmul (gx, gy), gmul (ginv gy, ginv gx)), g1))
      ]
      val gProofs =
        List.map (fn (nm, eq) =>
          case Completion.proveEquational Completion.defaultBudget {
                 sign = gSign, order = gOrd, axioms = gAxioms, goal = eq,
                 useOrdered = false, moduloAc = false
               } of
            SOME pf =>
              (need (Completion.verifyEqProof (gSign, huetRules, [], pf),
                     "Group eq_proof failed verifyEqProof for " ^ nm);
               (nm, pf))
          | NONE => raise Fail ("Group goal not proved: " ^ nm)) gGoals

      val antiHomPf = #2 (List.nth (gProofs, 2))
      val rocqGroupV =
        ProofExport.eqProofToRocq {
          theoremName = "group_inv_antihomomorphism",
          sign = gSign,
          rules = huetRules,
          unorientable = [],
          proof = antiHomPf
        }
      val () = need (String.isSubstring "Theorem group_inv_antihomomorphism" rocqGroupV
                     andalso String.isSubstring "Qed." rocqGroupV
                     andalso not (String.isSubstring "Require" rocqGroupV),
                     "eqProofToRocq output check failed")

      (* Normalize a complex Group term under the 10-rule TRS and export DOT *)
      val gSampleTerm =
        gmul (ginv (gmul (gmul (gx, gy), gz)),
              gmul (gmul (gx, gmul (g1, gy)), gz))
      val gRewIn = Rewrite.normalize Rewrite.defaultBudget Rewrite.Innermost (huetTrs, gSampleTerm)
      val gRewOut = Rewrite.normalize Rewrite.defaultBudget Rewrite.Outermost (huetTrs, gSampleTerm)
      val gRewKb = Rewrite.normalize Rewrite.defaultBudget Rewrite.Innermost ({sign = gSign, rules = kbRules}, gSampleTerm)
      val () = need (Term.equal (#finish gRewIn, g1)
                     andalso Term.equal (#finish gRewOut, g1)
                     andalso Term.equal (#finish gRewKb, g1)
                     andalso Rewrite.verifyRewriteProof (huetTrs, gRewIn)
                     andalso Rewrite.verifyRewriteProof (huetTrs, gRewOut),
                     "Group rewrite normalization to 1 failed")
      val groupRewriteDot = ProofExport.rewriteProofToDot (gSign, gRewIn)
      val () = need (String.isSubstring "digraph rewrite_proof" groupRewriteDot
                     andalso String.isSubstring "t0 -> t1" groupRewriteDot,
                     "rewriteProofToDot output check failed")

      (* ================================================================== *)
      (* 2. Abelian Group: Ordered/Unfailing & Peterson-Stickel AC          *)
      (* ================================================================== *)
      (* Confirm Classic KB / Huet cleanly reject unorientable commutativity *)
      val commUnorOk =
        case Completion.huetCompletion Completion.defaultBudget (gSign, gOrd, [(gmul (gx, gy), gmul (gy, gx))]) of
          Completion.FailedUnorientable _ => true
        | _ => false
      val () = need (commUnorOk, "Huet must return FailedUnorientable on commutativity")

      (* Ordered / Unfailing completion on Abelian Group (bounded) & Exp-2 Abelian Group (saturates) *)
      val abOrdAxioms = gAxioms @ [(gmul (gx, gy), gmul (gy, gx))]
      val abOrdBdg : Completion.budget = {
        maxIterations = 120,
        maxRules = 64,
        maxEquations = 256,
        maxTermNodes = 10000,
        rewriteSteps = 500
      }
      val (abOrdRules, abOrdUnor) =
        case Completion.orderedCompletion abOrdBdg (gSign, gOrd, abOrdAxioms) of
          Completion.Convergent {rules, unorientable, ...} => (rules, unorientable)
        | Completion.BudgetExhausted {rules, pendingEquations, ...} => (rules, pendingEquations)
        | Completion.FailedUnorientable _ =>
            raise Fail "orderedCompletion must not return FailedUnorientable on Abelian Group"

      val abOrdGoal = (gmul (gmul (gx, gy), gmul (ginv gx, ginv gy)), g1)
      val abOrdPf =
        case Completion.proveEquational abOrdBdg {
               sign = gSign, order = gOrd, axioms = abOrdAxioms, goal = abOrdGoal,
               useOrdered = true, moduloAc = false
             } of
          SOME pf => pf
        | NONE => raise Fail "Ordered completion failed to prove Abelian cancellation"
      val () = need (Completion.verifyEqProof (gSign, abOrdRules, abOrdUnor, abOrdPf),
                     "Ordered Abelian eq_proof failed verifyEqProof")
      val abOrdSteps =
        case abOrdPf of
          Completion.JoinProof {leftProof, rightProof, ...} =>
            List.length (#steps leftProof) + List.length (#steps rightProof)
        | Completion.OrderedChain {steps, ...} => List.length steps

      (* Exponent-2 Abelian group saturates completely under Ordered Completion *)
      val exp2Axioms = [
        (gmul (g1, gx), gx),
        (gmul (gx, gx), g1),
        (gmul (gmul (gx, gy), gz), gmul (gx, gmul (gy, gz))),
        (gmul (gx, gy), gmul (gy, gx))
      ]
      val (exp2Rules, exp2Unor) =
        case Completion.orderedCompletion Completion.defaultBudget (gSign, gOrd, exp2Axioms) of
          Completion.Convergent {rules, unorientable, ...} => (rules, unorientable)
        | _ => raise Fail "Ordered completion did not converge on Exp-2 Abelian group"
      val () = need (not (List.null exp2Unor), "Exp-2 Abelian group must retain unorientable equations")

      (* Peterson-Stickel AC-Completion on Theories.abelianGroup -> 5-rule AC-convergent TRS *)
      val agSign = #sign Theories.abelianGroup
      val agSort = Signature.requireSort (agSign, "g")
      val agZero = Signature.requireSymbol (agSign, "0")
      val agNeg = Signature.requireSymbol (agSign, "-")
      val agAdd = Signature.requireSymbol (agSign, "+")
      val ax = Term.Var (Term.mkVar ("x", agSort))
      val ay = Term.Var (Term.mkVar ("y", agSort))
      val az = Term.Var (Term.mkVar ("z", agSort))
      val a0 = Term.mkConst agZero
      fun aadd (u, v) = Term.App (agAdd, [u, v])
      fun aneg u = Term.App (agNeg, [u])

      val agOrd = TermOrder.Mpo [agNeg, agAdd, agZero]
      val agAxioms = List.map #2 (#axioms Theories.abelianGroup)
      val (acRules, acIters) =
        case Completion.petersonStickelAcCompletion Completion.defaultBudget (agSign, agOrd, agAxioms) of
          Completion.Convergent {rules, unorientable = [], iterations} => (rules, iterations)
        | _ => raise Fail "Peterson-Stickel AC-completion did not converge on Abelian Group"
      val () = need (List.length acRules = 5, "expected 5-rule AC-convergent Abelian Group TRS")

      val acTrs : Rewrite.trs = {sign = agSign, rules = acRules}
      val acCps = Rewrite.acCriticalPairs Unify.defaultBudget acTrs
      val acAllJoin =
        List.all (fn cp =>
          let
            val lp = Rewrite.normalizeAc Rewrite.defaultBudget (acTrs, #left cp)
            val rp = Rewrite.normalizeAc Rewrite.defaultBudget (acTrs, #right cp)
          in
            Unify.verifyEUnifier (agSign, Unify.TheoryAc, [(#finish lp, #finish rp)], Term.emptySubst)
          end) acCps
      val () = need (acAllJoin, "AC critical pairs of 5-rule Abelian TRS did not all join")

      val acSampleTerm =
        aadd (aneg (aadd (aadd (ax, ay), az)),
              aadd (az, aadd (ay, aadd (a0, ax))))
      val acRewPf = Rewrite.normalizeAc Rewrite.defaultBudget (acTrs, acSampleTerm)
      val () = need (Term.equal (#finish acRewPf, a0)
                     andalso Rewrite.verifyRewriteProof (acTrs, acRewPf),
                     "AC normalization of Abelian cancellation failed")

      val acGoalPf =
        case Completion.proveEquational Completion.defaultBudget {
               sign = agSign, order = agOrd, axioms = agAxioms,
               goal = (aadd (aneg (aadd (ax, ay)), aadd (ay, ax)), a0),
               useOrdered = false, moduloAc = true
             } of
          SOME pf => pf
        | NONE => raise Fail "AC equational proof failed"
      val () = need (Completion.verifyEqProof (agSign, acRules, [], acGoalPf),
                     "AC Abelian eq_proof verification failed")

      (* ================================================================== *)
      (* 3. Groebner Bases over Q (RatGroebner) & F2 (Gf2Groebner)          *)
      (* ================================================================== *)
      (* 3a. Twisted cubic <y - x^2, z - x^3> in Lex, GrLex, GrevLex *)
      fun twistedCubic (ord : RatGroebner.mono_order) =
        let
          val r = ratRing (["x", "y", "z"], ord)
          val g1p = RatGroebner.fromTerms (r, [(ratI 1, mkMono [0, 1, 0]), (ratI (~1), mkMono [2, 0, 0])])
          val g2p = RatGroebner.fromTerms (r, [(ratI 1, mkMono [0, 0, 1]), (ratI (~1), mkMono [3, 0, 0])])
        in (r, [g1p, g2p]) end

      val (rTcLex, tcLexG) = twistedCubic RatGroebner.Lex
      val (rTcGr, tcGrG) = twistedCubic RatGroebner.GrLex
      val (rTcGrev, tcGrevG) = twistedCubic RatGroebner.GrevLex
      val gbTcLex = runRatGb (rTcLex, tcLexG, "twisted-cubic-Lex")
      val gbTcGr = runRatGb (rTcGr, tcGrG, "twisted-cubic-GrLex")
      val gbTcGrev = runRatGb (rTcGrev, tcGrevG, "twisted-cubic-GrevLex")
      val () = need (List.length (#basis gbTcLex) = 4
                     andalso List.length (#basis gbTcGr) = 4
                     andalso List.length (#basis gbTcGrev) = 3,
                     "twisted cubic basis counts mismatch")

      (* Certified ideal membership: y^3 - z^2 in <y - x^2, z - x^3> *)
      val tcMemberPoly =
        RatGroebner.fromTerms (rTcGrev, [(ratI 1, mkMono [0, 3, 0]), (ratI (~1), mkMono [0, 0, 2])])
      val tcCert = RatGroebner.divMod (tcMemberPoly, #basis gbTcGrev)
      val () = need (RatGroebner.isMember (#basis gbTcGrev, tcMemberPoly)
                     andalso RatGroebner.verifyCofactor tcCert
                     andalso RatGroebner.isZero (#remainder tcCert),
                     "twisted cubic cofactor cert invalid")

      (* 3b. Circle-hyperbola <x^2 + y^2 - 1, x*y - 1/2> in Lex, GrLex, GrevLex *)
      fun circleHyp (ord : RatGroebner.mono_order) =
        let
          val r = ratRing (["x", "y"], ord)
          val c1 = RatGroebner.fromTerms (r, [(ratI 1, mkMono [2, 0]), (ratI 1, mkMono [0, 2]), (ratI (~1), mkMono [0, 0])])
          val c2 = RatGroebner.fromTerms (r, [(ratI 1, mkMono [1, 1]), (ratQ (~1, 2), mkMono [0, 0])])
        in (r, [c1, c2]) end

      val (rChLex, chLexG) = circleHyp RatGroebner.Lex
      val (rChGr, chGrG) = circleHyp RatGroebner.GrLex
      val (rChGrev, chGrevG) = circleHyp RatGroebner.GrevLex
      val gbChLex = runRatGb (rChLex, chLexG, "circle-hyp-Lex")
      val gbChGr = runRatGb (rChGr, chGrG, "circle-hyp-GrLex")
      val gbChGrev = runRatGb (rChGrev, chGrevG, "circle-hyp-GrevLex")
      val () = need (List.length (#basis gbChLex) = 2 andalso List.length (#basis gbChGrev) = 3,
                     "circle-hyperbola basis counts mismatch")

      (* 3c. Katsura-3 in Lex, GrLex, GrevLex *)
      fun katsura3 (ord : RatGroebner.mono_order) =
        let
          val r = ratRing (["x", "y", "z"], ord)
          val k1 = RatGroebner.fromTerms (r, [(ratI 1, mkMono [1, 0, 0]), (ratI 2, mkMono [0, 1, 0]),
                                              (ratI 2, mkMono [0, 0, 1]), (ratI (~1), mkMono [0, 0, 0])])
          val k2 = RatGroebner.fromTerms (r, [(ratI 1, mkMono [2, 0, 0]), (ratI 2, mkMono [0, 2, 0]),
                                              (ratI 2, mkMono [0, 0, 2]), (ratI (~1), mkMono [1, 0, 0])])
          val k3 = RatGroebner.fromTerms (r, [(ratI 2, mkMono [1, 1, 0]), (ratI 2, mkMono [0, 1, 1]),
                                              (ratI (~1), mkMono [0, 1, 0])])
        in (r, [k1, k2, k3]) end

      val gbK3Lex = runRatGb (let val (r, g) = katsura3 RatGroebner.Lex in (r, g, "katsura3-Lex") end)
      val gbK3Gr = runRatGb (let val (r, g) = katsura3 RatGroebner.GrLex in (r, g, "katsura3-GrLex") end)
      val gbK3Grev = runRatGb (let val (r, g) = katsura3 RatGroebner.GrevLex in (r, g, "katsura3-GrevLex") end)

      (* 3d. Cyclic-3 (Lex/GrLex/GrevLex) & Cyclic-4 (GrevLex) over Q *)
      fun cyclic3 (ord : RatGroebner.mono_order) =
        let
          val r = ratRing (["x", "y", "z"], ord)
          val p1 = RatGroebner.fromTerms (r, [(ratI 1, mkMono [1, 0, 0]), (ratI 1, mkMono [0, 1, 0]), (ratI 1, mkMono [0, 0, 1])])
          val p2 = RatGroebner.fromTerms (r, [(ratI 1, mkMono [1, 1, 0]), (ratI 1, mkMono [0, 1, 1]), (ratI 1, mkMono [1, 0, 1])])
          val p3 = RatGroebner.fromTerms (r, [(ratI 1, mkMono [1, 1, 1]), (ratI (~1), mkMono [0, 0, 0])])
        in (r, [p1, p2, p3]) end

      val gbC3Lex = runRatGb (let val (r, g) = cyclic3 RatGroebner.Lex in (r, g, "cyclic3-Lex") end)
      val gbC3Gr = runRatGb (let val (r, g) = cyclic3 RatGroebner.GrLex in (r, g, "cyclic3-GrLex") end)
      val gbC3Grev = runRatGb (let val (r, g) = cyclic3 RatGroebner.GrevLex in (r, g, "cyclic3-GrevLex") end)

      val rC4 = ratRing (["x", "y", "z", "w"], RatGroebner.GrevLex)
      val c4Gens = [
        RatGroebner.fromTerms (rC4, [(ratI 1, mkMono [1, 0, 0, 0]), (ratI 1, mkMono [0, 1, 0, 0]),
                                     (ratI 1, mkMono [0, 0, 1, 0]), (ratI 1, mkMono [0, 0, 0, 1])]),
        RatGroebner.fromTerms (rC4, [(ratI 1, mkMono [1, 1, 0, 0]), (ratI 1, mkMono [0, 1, 1, 0]),
                                     (ratI 1, mkMono [0, 0, 1, 1]), (ratI 1, mkMono [1, 0, 0, 1])]),
        RatGroebner.fromTerms (rC4, [(ratI 1, mkMono [1, 1, 1, 0]), (ratI 1, mkMono [0, 1, 1, 1]),
                                     (ratI 1, mkMono [1, 0, 1, 1]), (ratI 1, mkMono [1, 1, 0, 1])]),
        RatGroebner.fromTerms (rC4, [(ratI 1, mkMono [1, 1, 1, 1]), (ratI (~1), mkMono [0, 0, 0, 0])])
      ]
      val gbC4Grev = runRatGb (rC4, c4Gens, "cyclic4-GrevLex")
      val () = need (List.length (#basis gbC4Grev) = 7 andalso #skipped gbC4Grev > 0,
                     "Cyclic-4 GrevLex expected 7 basis polynomials with GM savings")

      (* 3e. Graph 3-Coloring over Q: K3 colorable vs K4 non-3-colorable with cofactor cert *)
      fun edgePoly (r : RatGroebner.ring, i : int, j : int) : RatGroebner.poly =
        let
          val vi = ratVar (r, i)
          val vj = ratVar (r, j)
        in
          RatGroebner.add
            (RatGroebner.add (RatGroebner.mul (vi, vi), RatGroebner.mul (vi, vj)),
             RatGroebner.mul (vj, vj))
        end
      fun vertexPoly (r : RatGroebner.ring, i : int) : RatGroebner.poly =
        let
          val vi = ratVar (r, i)
        in
          RatGroebner.sub (RatGroebner.mul (vi, RatGroebner.mul (vi, vi)),
                           RatGroebner.one r)
        end

      val rColK3 = ratRing (["x", "y", "z"], RatGroebner.GrevLex)
      val k3ColGens = [
        vertexPoly (rColK3, 0), vertexPoly (rColK3, 1), vertexPoly (rColK3, 2),
        edgePoly (rColK3, 0, 1), edgePoly (rColK3, 1, 2), edgePoly (rColK3, 0, 2)
      ]
      val gbK3Col = runRatGb (rColK3, k3ColGens, "K3-3col")
      val () = need (List.length (#basis gbK3Col) = 3, "K3 must be 3-colorable (GB <> [1])")

      val rColK4 = ratRing (["x", "y", "z", "w"], RatGroebner.GrevLex)
      val k4ColGens = [
        vertexPoly (rColK4, 0), vertexPoly (rColK4, 1), vertexPoly (rColK4, 2), vertexPoly (rColK4, 3),
        edgePoly (rColK4, 0, 1), edgePoly (rColK4, 0, 2), edgePoly (rColK4, 0, 3),
        edgePoly (rColK4, 1, 2), edgePoly (rColK4, 1, 3), edgePoly (rColK4, 2, 3)
      ]
      val gbK4Col = runRatGb (rColK4, k4ColGens, "K4-3col")
      val oneK4 = RatGroebner.one rColK4
      val () = need (List.length (#basis gbK4Col) = 1
                     andalso eqRatPoly (List.hd (#basis gbK4Col), oneK4),
                     "K4 must be non-3-colorable (GB = [1])")
      val k4Cert = RatGroebner.divMod (oneK4, #basis gbK4Col)
      val () = need (RatGroebner.isMember (#basis gbK4Col, oneK4)
                     andalso RatGroebner.verifyCofactor k4Cert
                     andalso RatGroebner.isZero (#remainder k4Cert),
                     "K4 non-3-colorability cofactor cert invalid")

      (* 3f. F2 Boolean-Ring SAT & Graph 3-Coloring via Gf2Groebner *)
      fun bOne (r : Gf2Groebner.ring) = Gf2Groebner.one r
      fun bNot (r : Gf2Groebner.ring, p : Gf2Groebner.poly) = Gf2Groebner.add (p, bOne r)
      fun bAnd (p, q) = Gf2Groebner.mul (p, q)
      fun bOr (p, q) = Gf2Groebner.add (Gf2Groebner.add (p, q), Gf2Groebner.mul (p, q))
      fun bImp (r, p, q) = Gf2Groebner.add (Gf2Groebner.add (Gf2Groebner.mul (p, q), p), bOne r)
      fun fieldPolys (r : Gf2Groebner.ring, n : int) =
        List.tabulate (n, fn i =>
          let val xi = gf2Var (r, i)
          in Gf2Groebner.add (Gf2Groebner.mul (xi, xi), xi) end)

      (* Peirce's law tautology over F2 with cofactor cert *)
      val rPeirce : Gf2Groebner.ring = {spec = {vars = Vector.fromList ["p", "q"]}, order = Gf2Groebner.GrevLex}
      val bp = gf2Var (rPeirce, 0)
      val bq = gf2Var (rPeirce, 1)
      val peirce = bImp (rPeirce, bImp (rPeirce, bImp (rPeirce, bp, bq), bp), bp)
      val gbPeirce = runGf2Gb (rPeirce, fieldPolys (rPeirce, 2), "F2-Peirce")
      val peirceNeg = bNot (rPeirce, peirce)
      val peirceCert = Gf2Groebner.divMod (peirceNeg, #basis gbPeirce)
      val () = need (Gf2Groebner.isMember (#basis gbPeirce, peirceNeg)
                     andalso Gf2Groebner.verifyCofactor peirceCert
                     andalso Gf2Groebner.isZero (#remainder peirceCert),
                     "Peirce F2 cofactor cert invalid")

      (* K3 3-coloring in F2 (2 bits per vertex, color (1,1) forbidden -> SAT, GB <> [1]) *)
      val rF2Col3 : Gf2Groebner.ring =
        {spec = {vars = Vector.fromList ["a0", "b0", "a1", "b1", "a2", "b2"]}, order = Gf2Groebner.GrevLex}
      fun f2ForbidSameColor (r, u, v) =
        let
          val au = gf2Var (r, 2 * u)
          val bu = gf2Var (r, 2 * u + 1)
          val av = gf2Var (r, 2 * v)
          val bv = gf2Var (r, 2 * v + 1)
          val eqA = bNot (r, Gf2Groebner.add (au, av))
          val eqB = bNot (r, Gf2Groebner.add (bu, bv))
        in
          bAnd (eqA, eqB)
        end
      val f2K3ColGens =
        fieldPolys (rF2Col3, 6)
        @ [bAnd (gf2Var (rF2Col3, 0), gf2Var (rF2Col3, 1)),
           bAnd (gf2Var (rF2Col3, 2), gf2Var (rF2Col3, 3)),
           bAnd (gf2Var (rF2Col3, 4), gf2Var (rF2Col3, 5)),
           f2ForbidSameColor (rF2Col3, 0, 1),
           f2ForbidSameColor (rF2Col3, 1, 2),
           f2ForbidSameColor (rF2Col3, 0, 2)]
      val gbF2K3Col = runGf2Gb (rF2Col3, f2K3ColGens, "F2-K3-3col")
      val () = need (not (List.length (#basis gbF2K3Col) = 1
                          andalso eqGf2Poly (List.hd (#basis gbF2K3Col), bOne rF2Col3)),
                     "F2 K3 3-coloring must be satisfiable (GB <> [1])")

      (* Pigeonhole PHP(3,2) UNSAT in F2 -> GB = [1] with verified cofactor cert! *)
      val rPhp : Gf2Groebner.ring =
        {spec = {vars = Vector.fromList ["p00", "p01", "p10", "p11", "p20", "p21"]}, order = Gf2Groebner.GrevLex}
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
      val gbPhp = runGf2Gb (rPhp, phpIdeal, "F2-PHP32")
      val () = need (List.length (#basis gbPhp) = 1
                     andalso eqGf2Poly (List.hd (#basis gbPhp), bOne rPhp),
                     "PHP(3,2) in F2 must give GB = [1]")
      val phpCert = Gf2Groebner.divMod (bOne rPhp, #basis gbPhp)
      val () = need (Gf2Groebner.isMember (#basis gbPhp, bOne rPhp)
                     andalso Gf2Groebner.verifyCofactor phpCert
                     andalso Gf2Groebner.isZero (#remainder phpCert),
                     "PHP(3,2) F2 cofactor cert invalid")

      (* ================================================================== *)
      (* 4. Publication-Grade 2x2 Figure via lib/plot                       *)
      (* ================================================================== *)
      val (book, hasLm) = loadPublicationBook ()
      val cBlue = Vector.sub (ColorPalette.okabeIto, 4)
      val cOrange = Vector.sub (ColorPalette.okabeIto, 0)
      val cGreen = Vector.sub (ColorPalette.okabeIto, 2)
      val cVerm = Vector.sub (ColorPalette.okabeIto, 5)
      val cPurple = Vector.sub (ColorPalette.okabeIto, 6)
      val cSky = Vector.sub (ColorPalette.okabeIto, 1)
      val crispPalette = Vector.fromList [cBlue, cOrange, cGreen, cVerm, cPurple, cSky]

      val baseTheme = PlotTheme.publication
      val base0 = #base baseTheme
      val customBase : VizTheme.t = {
        name = #name base0,
        background = #background base0,
        surface = #surface base0,
        foreground = #foreground base0,
        mutedForeground = #mutedForeground base0,
        borderColor = #borderColor base0,
        typeface = #typeface base0,
        titleSizePt = 10.0,
        subtitleSizePt = #subtitleSizePt base0,
        labelSizePt = #labelSizePt base0,
        smallSizePt = #smallSizePt base0,
        palette = crispPalette,
        colormap = #colormap base0,
        divergingColormap = #divergingColormap base0
      }
      val theme : PlotTheme.t = {
        base = customBase,
        widthPt = 445.0,
        heightPt = 252.0,
        panelBackground = #panelBackground baseTheme,
        gridColor = #gridColor baseTheme,
        minorGridColor = #minorGridColor baseTheme,
        showMajorGrid = true,
        showMinorGrid = false,
        showTopRightSpines = false,
        axisLabelSizePt = 8.4,
        tickLabelSizePt = 7.4,
        legendSizePt = 7.2,
        lineWidthPt = 1.5
      }

      (* Panel 1: Abstract KB Group Completion Trace (|R| vs |E| across steps) *)
      val traceRulePts =
        Vector.fromList (List.map (fn (st, nr, _) => (Real.fromInt st, Real.fromInt nr)) kbTrace)
      val traceEqPts =
        Vector.fromList (List.map (fn (st, _, ne) => (Real.fromInt st, Real.fromInt ne)) kbTrace)
      val maxTraceY =
        List.foldl (fn ((_, nr, ne), m) => Int.max (m, Int.max (nr, ne))) 12 kbTrace
      val panel1 =
        Plot.single (
          Plot.withTheme theme (
            Plot.withTitle "Group Completion Trace (Abstract KB)" (
              Plot.withSubtitle ("Converges in " ^ Int.toString kbTotalSteps ^ " steps to 10-rule TRS") (
                Plot.withXLabel "Completion Step" (
                  Plot.withYLabel "Count" (
                    Plot.withXLim (0.0, Real.fromInt kbTotalSteps) (
                      Plot.withYLim (0.0, Real.fromInt maxTraceY * 1.15) (
                        Plot.withLegend Plot.LegendOutsideRight (
                          Plot.plot2d [
                            Plot.withLabel "Active |R|" (
                              Plot.withColor cBlue (Plot.withLineWidth 1.9 (Plot.step traceRulePts))),
                            Plot.withLabel "Pending |E|" (
                              Plot.withColor cVerm (Plot.withLineWidth 1.6 (Plot.withDash [4.5, 2.5] (Plot.step traceEqPts)))),
                            Plot.withLabel "10-Rule Limit" (
                              Plot.withColor cGreen (Plot.withLineWidth 1.1 (Plot.withDash [2.0, 2.5] (Plot.hline 10.0))))
                          ])))))))))

      (* Panel 2: Rewrite & Completion Comparison across 4 Procedures *)
      val compGroups = [
        ("KB Grp", [("Rules", Real.fromInt (List.length kbRules)),
                    ("Rew. Steps", Real.fromInt (List.length (#steps gRewKb))),
                    ("Unor. Eqs", 0.0)]),
        ("Huet Grp", [("Rules", Real.fromInt (List.length huetRules)),
                      ("Rew. Steps", Real.fromInt (List.length (#steps gRewIn))),
                      ("Unor. Eqs", 0.0)]),
        ("Ord Ab2", [("Rules", Real.fromInt (List.length exp2Rules)),
                     ("Rew. Steps", Real.fromInt abOrdSteps),
                     ("Unor. Eqs", Real.fromInt (List.length exp2Unor))]),
        ("PS-AC Ab", [("Rules", Real.fromInt (List.length acRules)),
                      ("Rew. Steps", Real.fromInt (List.length (#steps acRewPf))),
                      ("Unor. Eqs", 0.0)])
      ]
      val maxCompY =
        Int.max (List.length kbRules,
          Int.max (List.length (#steps gRewIn),
            Int.max (List.length exp2Rules,
              Int.max (abOrdSteps, List.length (#steps acRewPf)))))
      val panel2 =
        Plot.single (
          Plot.withTheme theme (
            Plot.withTitle "Completion & Rewriting Comparison" (
              Plot.withSubtitle "Group (10-rule) vs. Abelian (Ordered / PS-AC 5-rule)" (
                Plot.withXLabel "Completion Procedure" (
                  Plot.withYLabel "Count" (
                    Plot.withYLim (0.0, Real.fromInt (Int.max (12, maxCompY)) * 1.18) (
                      Plot.withLegend Plot.LegendOutsideRight (
                        Plot.plot2d [Plot.groupedBar compGroups]))))))))

      (* Panel 3: Groebner S-Polynomial Reductions & Gebauer-Moeller Savings *)
      val gmGroups = [
        ("TwCubic", [("S-Polys Red.", Real.fromInt (#sPolys gbTcGrev)),
                     ("GM Skipped", Real.fromInt (#skipped gbTcGrev))]),
        ("Katsura3", [("S-Polys Red.", Real.fromInt (#sPolys gbK3Grev)),
                      ("GM Skipped", Real.fromInt (#skipped gbK3Grev))]),
        ("Cyclic4", [("S-Polys Red.", Real.fromInt (#sPolys gbC4Grev)),
                     ("GM Skipped", Real.fromInt (#skipped gbC4Grev))]),
        ("K4-3Col", [("S-Polys Red.", Real.fromInt (#sPolys gbK4Col)),
                     ("GM Skipped", Real.fromInt (#skipped gbK4Col))]),
        ("PHP32-F2", [("S-Polys Red.", Real.fromInt (#sPolys gbPhp)),
                      ("GM Skipped", Real.fromInt (#skipped gbPhp))])
      ]
      val maxGmY =
        List.foldl (fn ((_, ps), m) =>
          List.foldl (fn ((_, v), m2) => Real.max (m2, v)) m ps) 10.0 gmGroups
      val panel3 =
        Plot.single (
          Plot.withTheme theme (
            Plot.withTitle "Groebner S-Polys & GM Savings" (
              Plot.withSubtitle "GrevLex reductions vs. Gebauer-Moeller skips (sqrt Y)" (
                Plot.withXLabel "Polynomial Ideal Benchmark" (
                  Plot.withYLabel "Critical Pairs (sqrt)" (
                    Plot.withYScale VizScale.Sqrt (
                      Plot.withYLim (0.0, maxGmY * 1.18) (
                        Plot.withLegend Plot.LegendOutsideRight (
                          Plot.plot2d [Plot.groupedBar gmGroups])))))))))

      (* Panel 4: RatGroebner Monomial-Order Basis Complexity (Total Terms) *)
      val ordGroups = [
        ("TwCubic", [("Lex", Real.fromInt (#terms gbTcLex)),
                     ("GrLex", Real.fromInt (#terms gbTcGr)),
                     ("GrevLex", Real.fromInt (#terms gbTcGrev))]),
        ("CircHyp", [("Lex", Real.fromInt (#terms gbChLex)),
                     ("GrLex", Real.fromInt (#terms gbChGr)),
                     ("GrevLex", Real.fromInt (#terms gbChGrev))]),
        ("Cyclic3", [("Lex", Real.fromInt (#terms gbC3Lex)),
                     ("GrLex", Real.fromInt (#terms gbC3Gr)),
                     ("GrevLex", Real.fromInt (#terms gbC3Grev))]),
        ("Katsura3", [("Lex", Real.fromInt (#terms gbK3Lex)),
                      ("GrLex", Real.fromInt (#terms gbK3Gr)),
                      ("GrevLex", Real.fromInt (#terms gbK3Grev))])
      ]
      val maxOrdY =
        List.foldl (fn ((_, ps), m) =>
          List.foldl (fn ((_, v), m2) => Real.max (m2, v)) m ps) 8.0 ordGroups
      val panel4 =
        Plot.single (
          Plot.withTheme theme (
            Plot.withTitle "Monomial-Order Basis Complexity (Q)" (
              Plot.withSubtitle "Total terms in canonical reduced Groebner basis" (
                Plot.withXLabel "Algebraic Benchmark" (
                  Plot.withYLabel "Total Monomials" (
                    Plot.withYLim (0.0, maxOrdY * 1.18) (
                      Plot.withLegend Plot.LegendOutsideRight (
                        Plot.plot2d [Plot.groupedBar ordGroups]))))))))

      val figure = Plot.grid {rows = 2, cols = 2, gapPt = 16.0} [panel1, panel2, panel3, panel4]
      val cf = Plot.compile book figure
      val () = need (Vector.length (#panels2d cf) = 4, "expected 4 2D panels in compiled figure")

      (* ---- Validate PNG (signature + Png.decode + luma variance), SVG 2, PDF 2.0 ---- *)
      val drawScene = #scene cf
      val rasterOpts : DrawRaster.options = {
        dpi = 84.0,
        tolerancePx = 0.20,
        hintText = FontRaster.HintNone,
        lcdText = false,
        clipRectPx = NONE,
        limits = DrawRaster.defaultLimits
      }
      val rasterImg = DrawRaster.rasterize rasterOpts drawScene
      val pngBytes = Png.encode rasterImg
      val () = need (hasBytesPrefix (pngBytes, [0w137, 0w80, 0w78, 0w71, 0w13, 0w10, 0w26, 0w10]),
                     "invalid PNG magic signature")
      val pngHdr = Png.inspectHeader pngBytes
      val decodedImg = Png.decode pngBytes
      val imgW = Image.width decodedImg
      val imgH = Image.height decodedImg
      val lumaVar = imageLumaVariance decodedImg
      val () = need (#width pngHdr = imgW andalso #height pngHdr = imgH
                     andalso imgW > 800 andalso imgH > 500
                     andalso lumaVar > 50.0,
                     "PNG decode dimensions or non-blank pixel variance check failed")

      val svgDoc = SvgDraw.fromDraw (uniqueSvgTagIds drawScene)
      val svgDiags = SvgValidate.validate Svg.Svg2 svgDoc
      val () = need (SvgValidate.isValid Svg.Svg2 svgDoc andalso List.null svgDiags,
                     "SVG 2 validation failed")
      val svgText = Svg.toString svgDoc

      val pdfOpts : PdfDraw.options = {
        version = Pdf.Pdf2_0,
        title = SOME "Rune Logic: Completion, Rewriting & Groebner Bases",
        author = SOME "Rune Logic Example",
        embedOutlineFallback = false
      }
      val pdfBytes = PdfDraw.fromDrawBytes (book, pdfOpts) drawScene
      val () = need (hasAsciiPrefix (pdfBytes, "%PDF-2.0"), "missing %PDF-2.0 header")
      val pdfDoc = Pdf.parse pdfBytes
      val pdfDiags = PdfValidate.validate PdfValidate.ProfilePdf2_0 pdfDoc
      val () = need (Pdf.version pdfDoc = Pdf.Pdf2_0
                     andalso Pdf.pageCount pdfDoc = 1
                     andalso PdfValidate.isValid PdfValidate.ProfilePdf2_0 pdfDoc
                     andalso List.null pdfDiags,
                     "PDF 2.0 validation failed")

      val (pngSz, svgSz, pdfSz, rocqSz, dotSz) =
        withOutputDir (outOpt, fn dir =>
          let
            val pPng = OS.Path.concat (dir, "completion_rewriting_and_groebner.png")
            val pSvg = OS.Path.concat (dir, "completion_rewriting_and_groebner.svg")
            val pPdf = OS.Path.concat (dir, "completion_rewriting_and_groebner.pdf")
            val pRocq = OS.Path.concat (dir, "group_completion.v")
            val pDot = OS.Path.concat (dir, "group_rewrite.dot")
            val () = writeBytes (pPng, pngBytes)
            val () = writeText (pSvg, svgText)
            val () = writeBytes (pPdf, pdfBytes)
            val () = writeText (pRocq, rocqGroupV)
            val () = writeText (pDot, groupRewriteDot)
            val s1 = Position.toInt (OS.FileSys.fileSize pPng)
            val s2 = Position.toInt (OS.FileSys.fileSize pSvg)
            val s3 = Position.toInt (OS.FileSys.fileSize pPdf)
            val s4 = Position.toInt (OS.FileSys.fileSize pRocq)
            val s5 = Position.toInt (OS.FileSys.fileSize pDot)
            val () = need (s1 = Word8Vector.length pngBytes
                           andalso s2 = String.size svgText
                           andalso s3 = Word8Vector.length pdfBytes
                           andalso s4 = String.size rocqGroupV
                           andalso s5 = String.size groupRewriteDot,
                           "output artifact size mismatch")
          in (s1, s2, s3, s4, s5) end)
    in
      print "Logic Example 2: Completion, Rewriting & Groebner Bases\n";
      print ("  group: kbSteps=" ^ Int.toString kbTotalSteps
             ^ " classicKB=" ^ Int.toString (List.length kbRules) ^ "rules(" ^ Int.toString kbIters ^ "it)"
             ^ " huet=" ^ Int.toString (List.length huetRules) ^ "rules(" ^ Int.toString huetIters ^ "it)"
             ^ " newmanConfluent=true provedGoals=" ^ Int.toString (List.length gProofs) ^ "\n");
      print ("  abelian: orderedExp2=" ^ Int.toString (List.length exp2Rules) ^ "rules+"
             ^ Int.toString (List.length exp2Unor) ^ "unor"
             ^ " psAC=" ^ Int.toString (List.length acRules) ^ "rules(" ^ Int.toString acIters ^ "it,acCpsJoined="
             ^ Int.toString (List.length acCps) ^ ")"
             ^ " acNormSteps=" ^ Int.toString (List.length (#steps acRewPf)) ^ "\n");
      print ("  groebner-Q: twistedCubic(Lex=" ^ Int.toString (List.length (#basis gbTcLex))
             ^ ",Grev=" ^ Int.toString (List.length (#basis gbTcGrev)) ^ ")"
             ^ " circleHyp(Lex=" ^ Int.toString (List.length (#basis gbChLex))
             ^ ",Grev=" ^ Int.toString (List.length (#basis gbChGrev)) ^ ")"
             ^ " cyclic4(Grev=" ^ Int.toString (List.length (#basis gbC4Grev))
             ^ ",sPolys=" ^ Int.toString (#sPolys gbC4Grev)
             ^ ",gmSkip=" ^ Int.toString (#skipped gbC4Grev) ^ ")"
             ^ " K3col=SAT K4col=UNSAT(cert=ok)\n");
      print ("  groebner-F2: peirce=TAUT(cert=ok) K3-3col=SAT"
             ^ " PHP32=UNSAT(sPolys=" ^ Int.toString (#sPolys gbPhp)
             ^ ",gmSkip=" ^ Int.toString (#skipped gbPhp) ^ ",cert=ok)\n");
      print ("  artifacts: latinModern=" ^ Bool.toString hasLm
             ^ " png=" ^ Int.toString imgW ^ "x" ^ Int.toString imgH ^ "(" ^ Int.toString pngSz ^ "B,var=" ^ fmt2 lumaVar ^ ")"
             ^ " svg2=" ^ Int.toString svgSz ^ "B(diags=0)"
             ^ " pdf2=" ^ Int.toString pdfSz ^ "B(diags=0)"
             ^ " rocq=" ^ Int.toString rocqSz ^ "B dot=" ^ Int.toString dotSz ^ "B\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  saved: " ^ dir ^ " (completion_rewriting_and_groebner.{png,svg,pdf}, group_completion.v, group_rewrite.dot)\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: completion_rewriting_and_groebner [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = CompletionRewritingAndGroebnerExample.main ()
