(* Standalone Rune-only example: Custom many-sorted mixfix signatures
   (if _ then _ else _, _ [ _ ], | _ |, multi-modal [a] _), ambiguity
   detection and disambiguation, ASCII/Unicode Pretty.doc printing with
   lossless print-parse round-trips, and all unification families: syntactic,
   Plotkin anti-unification, C, AC (Stickel 7-unifier benchmark), AC1,
   unitary BooleanRing (SVE/Loewenheim), Baader-Schulz combined theories,
   and Miller L_lambda higher-order pattern unification with independent
   verification of every unifier.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure SignaturesMixfixAndUnificationExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("signatures_mixfix_and_unification failed: " ^ msg)

  (* Unicode operator tokens constructed via Utf8.encode to keep source 7-bit ASCII. *)
  val uNot : string = Utf8.encode 0x00AC
  val uAnd : string = Utf8.encode 0x2227
  val uOr : string = Utf8.encode 0x2228
  val uImp : string = Utf8.encode 0x2192
  val uBox : string = Utf8.encode 0x25A1
  val uDia : string = Utf8.encode 0x25C7
  val uMul : string = Utf8.encode 0x22C5
  val uForall : string = Utf8.encode 0x2200
  val uExists : string = Utf8.encode 0x2203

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

  fun addSym (s, name, argSorts, resultSort, props, syntax) =
    Signature.addSymbol
      (s, {name = name, argSorts = argSorts, resultSort = resultSort,
           props = props, syntax = syntax})

  fun fmtVar (v : Term.var) : string =
    if #index v = 0 then #name v
    else #name v ^ "_" ^ Int.toString (#index v)

  fun fmtSubst (sig0 : Signature.t, sub : Term.subst) : string =
    let
      val bs = Term.substToList sub
      val opts = Mixfix.defaultPrintOptions
    in
      if List.null bs then "{}"
      else
        "{ "
        ^ String.concatWith ", "
            (List.map (fn (v, tm) => fmtVar v ^ " |-> " ^ Mixfix.printTerm opts (sig0, tm)) bs)
        ^ " }"
    end

  fun fmtHoSubst (hs : HoTerm.ho_sig, sub : HoTerm.meta_subst) : string =
    let
      val bs = HoTerm.metaSubstToList sub
      val opts : Mixfix.print_options = {mode = Mixfix.AsciiMode, width = 80, showTypes = false}
    in
      if List.null bs then "{}"
      else
        "{ "
        ^ String.concatWith ", "
            (List.map (fn (mv, tm) =>
               "?" ^ #name mv
               ^ (if #index mv = 0 then "" else "#" ^ Int.toString (#index mv))
               ^ " |-> " ^ Mixfix.printHoTerm opts (hs, tm)) bs)
        ^ " }"
    end

  fun allDistinct ([] : string list) : bool = true
    | allDistinct (x :: xs) =
        not (List.exists (fn y => y = x) xs) andalso allDistinct xs

  fun runExample (outOpt : string option) : unit =
    let
      val reportLines : string list ref = ref []
      fun emit (s : string) : unit = reportLines := s :: !reportLines

      val () = emit "# Signatures, Custom Mixfix Syntax, and Unification Theory Showcase\n"

      (* ================================================================== *)
      (* 1. Custom Many-Sorted Mixfix Signature & Print-Parse Round-Trips   *)
      (* ================================================================== *)
      val (s0, valSort) = Signature.addSort (Signature.empty, "val")
      val (s1, propSort) = Signature.addSort (s0, "prop")

      val (s2, _) = addSym (s1, "0", [], valSort, [], NONE)
      val (s3, _) = addSym (s2, "1", [], valSort, [], NONE)
      val (s4, _) =
        addSym (s3, "add", [valSort, valSort], valSort, [],
                SOME (Signature.infixSpec ("+", 50, Signature.AssocLeft)))
      val (s5, _) =
        addSym (s4, "mul", [valSort, valSort], valSort, [],
                SOME (Signature.withUnicode
                        (Signature.infixSpec ("*", 60, Signature.AssocLeft), [uMul])))
      val (s6, _) =
        addSym (s5, "pow", [valSort, valSort], valSort, [],
                SOME (Signature.infixSpec ("^", 75, Signature.AssocRight)))
      val (s7, _) =
        addSym (s6, "abs", [valSort], valSort, [],
                SOME (Signature.outfixSpec ("|", "|")))
      val (s8, _) =
        addSym (s7, "idx", [valSort, valSort], valSort, [],
                SOME {
                  parts = [Signature.Hole, Signature.Token "[", Signature.Hole, Signature.Token "]"],
                  precedence = 85,
                  assoc = Signature.AssocNone,
                  unicodeTokens = NONE
                })
      val (s9, _) =
        addSym (s8, "ite", [propSort, valSort, valSort], valSort, [],
                SOME {
                  parts = [
                    Signature.Token "if", Signature.Hole,
                    Signature.Token "then", Signature.Hole,
                    Signature.Token "else", Signature.Hole
                  ],
                  precedence = 10,
                  assoc = Signature.AssocNone,
                  unicodeTokens = NONE
                })
      val (s10, _) =
        addSym (s9, "not", [propSort], propSort, [],
                SOME (Signature.withUnicode (Signature.prefixSpec ("~", 70), [uNot])))
      val (s11, _) =
        addSym (s10, "and", [propSort, propSort], propSort, [],
                SOME (Signature.withUnicode
                        (Signature.infixSpec ("/\\", 45, Signature.AssocLeft), [uAnd])))
      val (s12, _) =
        addSym (s11, "or", [propSort, propSort], propSort, [],
                SOME (Signature.withUnicode
                        (Signature.infixSpec ("\\/", 40, Signature.AssocLeft), [uOr])))
      val (s13, _) =
        addSym (s12, "impl", [propSort, propSort], propSort, [],
                SOME (Signature.withUnicode
                        (Signature.infixSpec ("->", 30, Signature.AssocRight), [uImp])))
      val (s14, _) =
        addSym (s13, "box_a", [propSort], propSort, [],
                SOME (Signature.withUnicode
                        (Signature.prefixSpec ("[a]", 72), [uBox ^ "_a"])))
      val (s15, _) =
        addSym (s14, "box_b", [propSort], propSort, [],
                SOME (Signature.withUnicode
                        (Signature.prefixSpec ("[b]", 72), [uBox ^ "_b"])))
      val (customSig, _) =
        addSym (s15, "dia_a", [propSort], propSort, [],
                SOME (Signature.withUnicode
                        (Signature.prefixSpec ("<a>", 72), [uDia ^ "_a"])))

      val sigFp = Signature.fingerprint customSig
      val () = need (String.size sigFp = 64, "expected 64-hex SHA-256 signature fingerprint")

      val parseOpts : Mixfix.parse_options = {
        maxInputBytes = 65536,
        maxTokens = 8192,
        maxChartItems = 200000,
        defaultSort = SOME valSort,
        varEnv = [("p", propSort), ("q", propSort), ("r", propSort)]
      }
      val asciiOpts : Mixfix.print_options = Mixfix.defaultPrintOptions
      val uniOpts : Mixfix.print_options = {mode = Mixfix.UnicodeMode, width = 80, showTypes = false}

      val sampleInputs = [
        ("conditional + modal + index + norm",
         "if [a] (p /\\ ~q) -> [b] q then |arr[i + 1]| else arr[0] * k ^ n"),
        ("nested outfix delimiters",
         "| |x| + |y| |"),
        ("chained postfix array indexing",
         "mat[i][j + 1] * v[0]"),
        ("multi-modal epistemic formula",
         "[a] [b] (p /\\ q -> <a> (p \\/ ~r))")
      ]

      val () = emit "\n## 1. Custom Mixfix Signature & ASCII/Unicode Pretty.doc Round-Trips\n"
      val () = emit ("Signature fingerprint (SHA-256): " ^ sigFp ^ "\n")

      fun verifySample (label : string, src : string) : unit =
        let
          val tm = Mixfix.parseTermExn parseOpts (customSig, src)
          val () = Term.validate (customSig, tm)
          val docA = Mixfix.docTerm asciiOpts (customSig, tm)
          val docU = Mixfix.docTerm uniOpts (customSig, tm)
          val asciiStr = Pretty.render 80 docA
          val asciiFlat = Pretty.flat docA
          val uniStr = Pretty.render 80 docU
          val narrowStr = Pretty.render 28 docA
          val tmBackA = Mixfix.parseTermExn parseOpts (customSig, asciiStr)
          val tmBackU = Mixfix.parseTermExn parseOpts (customSig, uniStr)
          val tmBackN = Mixfix.parseTermExn parseOpts (customSig, narrowStr)
          val () = need (Term.equal (tm, tmBackA)
                         andalso Term.equal (tm, tmBackU)
                         andalso Term.equal (tm, tmBackN)
                         andalso asciiFlat = Mixfix.printTerm asciiOpts (customSig, tm),
                         "mixfix round-trip failed for " ^ label)
        in
          emit ("- " ^ label ^ ":\n");
          emit ("    input   : " ^ src ^ "\n");
          emit ("    ASCII   : " ^ asciiStr ^ "\n");
          emit ("    Unicode : " ^ uniStr ^ "\n");
          emit ("    round-trip (ASCII, Unicode, width=28): PASS\n")
        end
      val () = List.app verifySample sampleInputs

      (* Also round-trip a custom equation and a quantified Theories.folEq formula *)
      val eqParsed =
        case Mixfix.parseEquation parseOpts (customSig, "|arr[i + 1]| = arr[i] + 1") of
          Mixfix.Parsed eq => eq
        | Mixfix.ParseFailed err => raise Fail ("equation parse failed: " ^ Mixfix.formatError err)
      val eqPrinted = Mixfix.printEquation asciiOpts (customSig, eqParsed)
      val () =
        case Mixfix.parseEquation parseOpts (customSig, eqPrinted) of
          Mixfix.Parsed (l2, r2) =>
            need (Term.equal (#1 eqParsed, l2) andalso Term.equal (#2 eqParsed, r2),
                  "equation round-trip mismatch")
        | Mixfix.ParseFailed err => raise Fail ("equation re-parse failed: " ^ Mixfix.formatError err)

      val folHs = #hoSig Theories.folEq
      val folISort = Signature.requireSort (HoTerm.foSig folHs, "i")
      val folHoOpts : Mixfix.ho_parse_options = {
        maxInputBytes = 65536, maxTokens = 8192, maxChartItems = 200000,
        defaultTy = SOME (HoTerm.Base folISort), freeEnv = [], metaEnv = []
      }
      val hoTm = Mixfix.parseHoTermExn folHoOpts (folHs, "forall x : i. exists y : i. x = y")
      val hoAscii = Mixfix.printHoTerm {mode = Mixfix.AsciiMode, width = 80, showTypes = true} (folHs, hoTm)
      val hoUni = Mixfix.printHoTerm {mode = Mixfix.UnicodeMode, width = 80, showTypes = true} (folHs, hoTm)
      val () = need (String.isSubstring uForall hoUni andalso String.isSubstring uExists hoUni,
                     "HO Unicode printing missing quantifiers")
      val () = need (HoTerm.alphaEqual (hoTm, Mixfix.parseHoTermExn folHoOpts (folHs, hoAscii))
                     andalso HoTerm.alphaEqual (hoTm, Mixfix.parseHoTermExn folHoOpts (folHs, hoUni)),
                     "HO FOL print-parse round-trip failed")
      val () = emit ("- Higher-Order FOL formula:\n    ASCII   : " ^ hoAscii
                     ^ "\n    Unicode : " ^ hoUni ^ "\n")

      (* ================================================================== *)
      (* 2. Ambiguity Detection (AmbiguousParse) & Disambiguation           *)
      (* ================================================================== *)
      val (a0, ambSort) = Signature.addSort (Signature.empty, "i")
      val (a1, _) =
        addSym (a0, "plus", [ambSort, ambSort], ambSort, [],
                SOME (Signature.infixSpec ("+", 50, Signature.AssocLeft)))
      val (a2, ambMulId) =
        addSym (a1, "times", [ambSort, ambSort], ambSort, [],
                SOME (Signature.infixSpec ("*", 50, Signature.AssocRight)))
      val (a3, _) =
        addSym (a2, "neg", [ambSort], ambSort, [],
                SOME (Signature.prefixSpec ("-", 70)))
      val (a4, _) =
        addSym (a3, "tick", [ambSort], ambSort, [],
                SOME (Signature.postfixSpec ("'", 70)))
      val (a5, _) =
        addSym (a4, "if1", [ambSort, ambSort], ambSort, [],
                SOME {
                  parts = [Signature.Token "if", Signature.Hole, Signature.Token "then", Signature.Hole],
                  precedence = 10, assoc = Signature.AssocNone, unicodeTokens = NONE
                })
      val (ambSig, _) =
        addSym (a5, "if2", [ambSort, ambSort, ambSort], ambSort, [],
                SOME {
                  parts = [Signature.Token "if", Signature.Hole, Signature.Token "then", Signature.Hole,
                           Signature.Token "else", Signature.Hole],
                  precedence = 10, assoc = Signature.AssocNone, unicodeTokens = NONE
                })
      val ambOpts : Mixfix.parse_options = {
        maxInputBytes = 65536, maxTokens = 8192, maxChartItems = 200000,
        defaultSort = SOME ambSort, varEnv = []
      }

      fun checkAmbiguous (label : string, expr : string, disambig : string) : int =
        let
          val count =
            case Mixfix.parseTerm ambOpts (ambSig, expr) of
              Mixfix.ParseFailed (err as Mixfix.AmbiguousParse {readings, ...}) =>
                let
                  val n = List.length readings
                  val () = need (n = 2 andalso allDistinct readings,
                                 "expected 2 distinct ambiguous readings for " ^ label)
                  val msg = Mixfix.formatError err
                  val () = need (String.isSubstring "ambiguous" msg,
                                 "formatError missing ambiguous keyword")
                  val () = emit ("- " ^ label ^ ": \"" ^ expr ^ "\" -> AmbiguousParse ("
                                 ^ Int.toString n ^ " readings)\n")
                  val () = List.app (fn r => emit ("    reading : " ^ r ^ "\n")) readings
                in n end
            | _ => raise Fail ("expected AmbiguousParse for " ^ label)
          val disTm = Mixfix.parseTermExn ambOpts (ambSig, disambig)
          val () = emit ("    disambig: \"" ^ disambig ^ "\" -> "
                         ^ Mixfix.printTerm asciiOpts (ambSig, disTm) ^ "\n")
        in count end

      val () = emit "\n## 2. Mixfix Ambiguity Detection & Disambiguation\n"
      val amb1 = checkAmbiguous ("Mixed Left/Right at prec 50", "a * b + c", "(a * b) + c")
      val amb2 = checkAmbiguous ("Prefix/Postfix at prec 70", "- x '", "(- x) '")
      val amb3 = checkAmbiguous ("Dangling Else at prec 10",
                                 "if p then if q then a else b",
                                 "if p then (if q then a else b)")
      (* Also disambiguate via Signature.setSyntax raising * to precedence 60 *)
      val fixedSig = Signature.setSyntax (ambSig, ambMulId, Signature.infixSpec ("*", 60, Signature.AssocLeft))
      val fixedTm = Mixfix.parseTermExn ambOpts (fixedSig, "a * b + c")
      val () = emit ("- Precedence repair via setSyntax(* -> prec 60): \"a * b + c\" -> "
                     ^ Mixfix.printTerm asciiOpts (fixedSig, fixedTm) ^ "\n")

      (* ================================================================== *)
      (* 3. All Unification Families with Independent Verification          *)
      (* ================================================================== *)
      val () = emit "\n## 3. Unification Families (Every Unifier Independently Verified)\n"

      val (u0, uSort) = Signature.addSort (Signature.empty, "i")
      val (u1, uZero) = addSym (u0, "0", [], uSort, [], NONE)
      val (u2, uA) = addSym (u1, "a", [], uSort, [], NONE)
      val (u3, uB) = addSym (u2, "b", [], uSort, [], NONE)
      val (u4, uC) = addSym (u3, "c", [], uSort, [], NONE)
      val (u5, uPlus) =
        addSym (u4, "+", [uSort, uSort], uSort,
                [Signature.Associative, Signature.Commutative, Signature.Identity uZero],
                SOME (Signature.infixSpec ("+", 50, Signature.AssocLeft)))
      val (u6, uCom) =
        addSym (u5, "com", [uSort, uSort], uSort, [Signature.Commutative], NONE)
      val (u7, uF) = addSym (u6, "f", [uSort, uSort], uSort, [], NONE)
      val (u8, uG) = addSym (u7, "g", [uSort], uSort, [], NONE)
      val (uSig, uH) = addSym (u8, "h", [uSort, uSort], uSort, [], NONE)

      fun uv nm = Term.Var (Term.mkVar (nm, uSort))
      val vx = uv "x"
      val vy = uv "y"
      val vz = uv "z"
      val vu = uv "u"
      val vv = uv "v"
      val vw = uv "w"
      val ca = Term.mkConst uA
      val cb = Term.mkConst uB
      val cc = Term.mkConst uC
      fun plus (p, q) = Term.App (uPlus, [p, q])
      fun com (p, q) = Term.App (uCom, [p, q])
      fun f2 (p, q) = Term.App (uF, [p, q])
      fun g1 p = Term.App (uG, [p])
      fun h2 (p, q) = Term.App (uH, [p, q])

      (* 3a. Syntactic Robinson / Martelli-Montanari Unification & Occurs Check *)
      val synEq = (f2 (vx, h2 (vy, ca)), f2 (h2 (vz, vz), h2 (cb, vw)))
      val synMgu =
        case Unify.unify (uSig, #1 synEq, #2 synEq) of
          SOME m => m
        | NONE => raise Fail "syntactic unification failed unexpectedly"
      val () = need (Unify.verifySyntacticUnifier (uSig, [synEq], synMgu),
                     "syntactic MGU failed verification")
      val occursRejected =
        not (Option.isSome (Unify.unify (uSig, vx, h2 (vx, ca))))
      val () = need (occursRejected, "occurs check must reject x = h(x, a)")
      val () = emit ("- Syntactic MGU: f(x, h(y, a)) = f(h(z, z), h(b, w)) => "
                     ^ fmtSubst (uSig, synMgu) ^ " [verified]\n")
      val () = emit "  Occurs check: x = h(x, a) => NotUnifiable [verified]\n"

      (* 3b. Plotkin Anti-Unification (Least General Generalization) *)
      val auS = f2 (h2 (ca, cb), h2 (ca, cc))
      val auT = f2 (h2 (cb, ca), h2 (cb, cc))
      val (lgg, subS, subT) = Unify.antiUnify (uSig, auS, auT)
      val () = need (Term.equal (Term.applySubst (subS, lgg), auS)
                     andalso Term.equal (Term.applySubst (subT, lgg), auT)
                     andalso List.length (Term.vars lgg) = 2,
                     "Plotkin anti-unification invariant failed")
      val () = emit ("- Plotkin Anti-Unification:\n    s   = "
                     ^ Mixfix.printTerm asciiOpts (uSig, auS)
                     ^ "\n    t   = " ^ Mixfix.printTerm asciiOpts (uSig, auT)
                     ^ "\n    lgg = " ^ Mixfix.printTerm asciiOpts (uSig, lgg)
                     ^ " (2 shared vars)\n    subS = " ^ fmtSubst (uSig, subS)
                     ^ "\n    subT = " ^ fmtSubst (uSig, subT) ^ " [verified]\n")

      (* 3c. Commutative (C) Unification *)
      val cEq = (com (vx, vy), com (ca, cb))
      val cUnifiers =
        case Unify.unifyC Unify.defaultBudget (uSig, #1 cEq, #2 cEq) of
          Unify.Unifiers {unifiers, truncated = false} => unifiers
        | _ => raise Fail "C-unification failed"
      val () = need (List.length cUnifiers = 2
                     andalso List.all (fn s => Unify.verifyEUnifier (uSig, Unify.TheoryC, [cEq], s)) cUnifiers,
                     "C-unification count or verification failed")
      val () = emit ("- C-Unification: com(x, y) =_C com(a, b) => "
                     ^ Int.toString (List.length cUnifiers) ^ " minimal unifiers [all verified]\n")
      val () = List.app (fn s => emit ("    " ^ fmtSubst (uSig, s) ^ "\n")) cUnifiers

      (* 3d. Associative-Commutative (AC) Unification: Stickel 7-unifier benchmark *)
      val acEq = (plus (vx, vy), plus (vu, vv))
      val acUnifiers =
        case Unify.unifyAc Unify.defaultBudget (uSig, #1 acEq, #2 acEq) of
          Unify.Unifiers {unifiers, truncated = false} => unifiers
        | _ => raise Fail "AC-unification failed"
      val () = need (List.length acUnifiers = 7
                     andalso List.all (fn s => Unify.verifyEUnifier (uSig, Unify.TheoryAc, [acEq], s)) acUnifiers,
                     "Stickel AC x+y = u+v must produce 7 verified minimal unifiers")
      val () = emit ("- AC-Unification (Stickel): x + y =_AC u + v => "
                     ^ Int.toString (List.length acUnifiers) ^ " minimal unifiers [all verified]\n")
      val () = List.app (fn s => emit ("    " ^ fmtSubst (uSig, s) ^ "\n")) acUnifiers

      (* Bonus AC-matching: 6 non-empty partitions of a + b + c *)
      val acMatchTarget = plus (ca, plus (cb, cc))
      val acMatchers =
        case Unify.matchModulo Unify.defaultBudget (uSig, Unify.TheoryAc, plus (vx, vy), acMatchTarget) of
          Unify.Unifiers {unifiers, truncated = false} => unifiers
        | _ => raise Fail "AC-matching failed"
      val () = need (List.length acMatchers = 6
                     andalso List.all (fn m =>
                       Unify.verifyEUnifier
                         (uSig, Unify.TheoryAc, [(Term.applySubst (m, plus (vx, vy)), acMatchTarget)], Term.emptySubst))
                       acMatchers,
                     "AC-matching x+y -> a+b+c must yield 6 verified partitions")

      (* 3e. AC1 (Associative-Commutative with Identity 0) Unification *)
      val ac1Unitary =
        case Unify.unifyAc1 Unify.defaultBudget (uSig, plus (vx, vy), plus (vu, vv)) of
          Unify.Unifiers {unifiers, truncated = false} => unifiers
        | _ => raise Fail "AC1 unitary unification failed"
      val () = need (List.length ac1Unitary = 1
                     andalso List.all (fn s => Unify.verifyEUnifier (uSig, Unify.TheoryAc1, [acEq], s)) ac1Unitary,
                     "AC1 x+y = u+v must be unitary (1 verified unifier)")
      val ac1ConstEq = (plus (ca, ca), plus (vx, vy))
      val ac1ConstUnifiers =
        case Unify.unifyAc1 Unify.defaultBudget (uSig, #1 ac1ConstEq, #2 ac1ConstEq) of
          Unify.Unifiers {unifiers, truncated = false} => unifiers
        | _ => raise Fail "AC1 constant unification failed"
      val () = need (List.length ac1ConstUnifiers = 3
                     andalso List.all (fn s => Unify.verifyEUnifier (uSig, Unify.TheoryAc1, [ac1ConstEq], s)) ac1ConstUnifiers,
                     "AC1 a+a = x+y must yield 3 verified minimal unifiers")
      val () = emit ("- AC1-Unification: x + y =_AC1 u + v => "
                     ^ Int.toString (List.length ac1Unitary) ^ " unitary unifier; a + a =_AC1 x + y => "
                     ^ Int.toString (List.length ac1ConstUnifiers) ^ " minimal unifiers [all verified]\n")

      (* 3f. Unitary Boolean Ring Unification (SVE / Loewenheim) *)
      val brBase = Theories.booleanRing
      val bSort = Signature.requireSort (#sign brBase, "b")
      val (brS1, brA) = addSym (#sign brBase, "a", [], bSort, [], NONE)
      val (brS2, brB) = addSym (brS1, "b", [], bSort, [], NONE)
      val (brSig, brF) = addSym (brS2, "f", [bSort], bSort, [], NONE)
      val brSpec = {
        xorSym = #xorSym brBase,
        andSym = #andSym brBase,
        zeroSym = #zeroSym brBase,
        oneSym = #oneSym brBase
      }
      val thBr = Unify.TheoryBooleanRing brSpec
      val bx = Term.Var (Term.mkVar ("x", bSort))
      val by = Term.Var (Term.mkVar ("y", bSort))
      val ba = Term.mkConst brA
      val bb = Term.mkConst brB
      val b0 = Term.mkConst (#zeroSym brBase)
      val b1 = Term.mkConst (#oneSym brBase)
      fun bxor (p, q) = Term.App (#xorSym brBase, [p, q])
      fun band (p, q) = Term.App (#andSym brBase, [p, q])
      fun bf p = Term.App (brF, [p])

      val brEq1 = (bxor (bx, by), b1)
      val brEq2 = (bxor (band (ba, bx), band (ba, bb)), b0)
      val brMgu1 =
        case Unify.unifyBooleanRing brSpec (brSig, #1 brEq1, #2 brEq1) of
          SOME m => m
        | NONE => raise Fail "BooleanRing x + y = 1 failed"
      val brMgu2 =
        case Unify.unifyBooleanRing brSpec (brSig, #1 brEq2, #2 brEq2) of
          SOME m => m
        | NONE => raise Fail "BooleanRing a*x + a*b = 0 failed"
      val () = need (Unify.verifyEUnifier (brSig, thBr, [brEq1], brMgu1)
                     andalso Unify.verifyEUnifier (brSig, thBr, [brEq2], brMgu2),
                     "BooleanRing MGU verification failed")
      val brUnsatOk =
        not (Option.isSome (Unify.unifyBooleanRing brSpec (brSig, bxor (band (ba, bx), bb), b0)))
      val () = need (brUnsatOk, "a*x + b = 0 over free constants must be unsolvable")
      val () = emit ("- BooleanRing (SVE/Loewenheim, unitary):\n"
                     ^ "    x + y = 1       => " ^ fmtSubst (brSig, brMgu1) ^ " [verified]\n"
                     ^ "    a*x + a*b = 0   => " ^ fmtSubst (brSig, brMgu2) ^ " [verified]\n"
                     ^ "    a*x + b = 0     => NotUnifiable [verified]\n")

      (* 3g. Baader-Schulz Combined Theories (AC+C, AC+Free, BooleanRing+Free) *)
      val combAcC = Unify.CombinedTheory [Unify.TheoryAc, Unify.TheoryC]
      val combEq1 = (com (plus (vx, ca), vy), com (cb, plus (vz, ca)))
      val combRes1 =
        case Unify.unifyModulo Unify.defaultBudget (uSig, combAcC, [combEq1]) of
          Unify.Unifiers {unifiers, truncated = false} => unifiers
        | _ => raise Fail "Baader-Schulz AC+C failed"
      val () = need (List.length combRes1 = 1
                     andalso List.all (fn s => Unify.verifyEUnifier (uSig, combAcC, [combEq1], s)) combRes1,
                     "Baader-Schulz AC+C verification failed")

      val combEq2 = (f2 (plus (vx, vy), vz), f2 (plus (ca, cb), vx))
      val combRes2 =
        case Unify.unifyModulo Unify.defaultBudget (uSig, Unify.TheoryAc, [combEq2]) of
          Unify.Unifiers {unifiers, truncated = false} => unifiers
        | _ => raise Fail "Baader-Schulz AC+Free failed"
      val () = need (List.length combRes2 = 2
                     andalso List.all (fn s => Unify.verifyEUnifier (uSig, Unify.TheoryAc, [combEq2], s)) combRes2,
                     "Baader-Schulz AC+Free verification failed")

      val combEq3 = (bxor (bf bx, bf by), bxor (bf ba, bf bb))
      val combRes3 =
        case Unify.unifyModulo Unify.defaultBudget (brSig, thBr, [combEq3]) of
          Unify.Unifiers {unifiers, truncated = false} => unifiers
        | _ => raise Fail "Baader-Schulz BooleanRing+Free failed"
      val () = need (List.length combRes3 = 2
                     andalso List.all (fn s => Unify.verifyEUnifier (brSig, thBr, [combEq3], s)) combRes3,
                     "Baader-Schulz BooleanRing+Free verification failed")

      val cycleRejected =
        case Unify.unifyModulo Unify.defaultBudget (uSig, Unify.TheoryAc, [(vx, g1 vy), (vy, plus (vx, ca))]) of
          Unify.NotUnifiable => true
        | _ => false
      val () = need (cycleRejected, "cross-theory occurs cycle must be rejected")
      val () = emit ("- Baader-Schulz Combined Theories:\n"
                     ^ "    AC+C   com(x+a, y) = com(b, z+a)       => "
                     ^ Int.toString (List.length combRes1) ^ " unifier [verified]\n"
                     ^ "    AC+F   f(x+y, z) = f(a+b, x)           => "
                     ^ Int.toString (List.length combRes2) ^ " unifiers [all verified]\n"
                     ^ "    BR+F   f(x) + f(y) = f(a) + f(b)       => "
                     ^ Int.toString (List.length combRes3) ^ " unifiers [all verified]\n"
                     ^ "    Cycle  x = g(y), y = x + a             => NotUnifiable [verified]\n")

      (* 3h. Miller L_lambda Higher-Order Pattern Unification *)
      val (hoFo, hiSort) = Signature.addSort (Signature.empty, "i")
      val hs0 = HoTerm.fromFoSig hoFo
      val ti = HoTerm.Base hiSort
      val tii = HoTerm.Arrow (ti, ti)
      val tiii = HoTerm.mkArrow ([ti, ti], ti)
      val (hs1, hfSym) = HoTerm.addConst (hs0, {name = "f", ty = tiii, syntax = NONE, binder = NONE})
      val (hs2, hgSym) = HoTerm.addConst (hs1, {name = "g", ty = tiii, syntax = NONE, binder = NONE})
      val (hs, hhSym) = HoTerm.addConst (hs2, {name = "h", ty = tii, syntax = NONE, binder = NONE})
      val hfC = HoTerm.Const hfSym
      val hgC = HoTerm.Const hgSym
      val hhC = HoTerm.Const hhSym

      val mF1 : HoTerm.meta_var = {name = "F", index = 0, ty = tii}
      val mF2 : HoTerm.meta_var = {name = "F2", index = 0, ty = tiii}
      val mG2 : HoTerm.meta_var = {name = "G2", index = 0, ty = tiii}
      fun lam (n, ty, b) = HoTerm.Lam (n, ty, b)
      fun app2 (c, p, q) = HoTerm.App (HoTerm.App (c, p), q)

      (* Case 1: Flex-rigid copying: \x. ?F x = \x. f x x *)
      val hoEq1 = (lam ("x", ti, HoTerm.App (HoTerm.Meta mF1, HoTerm.Bound 0)),
                   lam ("x", ti, app2 (hfC, HoTerm.Bound 0, HoTerm.Bound 0)))
      val hoSub1 =
        case Unify.unifyHoPattern (hs, [hoEq1]) of
          Unify.HoUnifiable {subst, residualFlexFlex = []} => subst
        | _ => raise Fail "HO pattern eq1 failed"
      val () = need (Unify.verifyHoUnifier (hs, [hoEq1], hoSub1), "HO eq1 failed verifyHoUnifier")

      (* Case 2: Argument permutation: \x y. ?F2 y x = \x y. g x y *)
      val hoEq2 = (lam ("x", ti, lam ("y", ti, app2 (HoTerm.Meta mF2, HoTerm.Bound 0, HoTerm.Bound 1))),
                   lam ("x", ti, lam ("y", ti, app2 (hgC, HoTerm.Bound 1, HoTerm.Bound 0))))
      val hoSub2 =
        case Unify.unifyHoPattern (hs, [hoEq2]) of
          Unify.HoUnifiable {subst, residualFlexFlex = []} => subst
        | _ => raise Fail "HO pattern eq2 failed"
      val () = need (Unify.verifyHoUnifier (hs, [hoEq2], hoSub2), "HO eq2 failed verifyHoUnifier")

      (* Case 3: Flex-rigid pruning: \x y. ?F x = \x y. h (?G2 x y) *)
      val hoEq3 = (lam ("x", ti, lam ("y", ti, HoTerm.App (HoTerm.Meta mF1, HoTerm.Bound 1))),
                   lam ("x", ti, lam ("y", ti, HoTerm.App (hhC, app2 (HoTerm.Meta mG2, HoTerm.Bound 1, HoTerm.Bound 0)))))
      val hoSub3 =
        case Unify.unifyHoPattern (hs, [hoEq3]) of
          Unify.HoUnifiable {subst, residualFlexFlex = []} => subst
        | _ => raise Fail "HO pattern eq3 failed"
      val () = need (Unify.verifyHoUnifier (hs, [hoEq3], hoSub3), "HO eq3 failed verifyHoUnifier")

      (* Case 4: Flex-flex distinct heads intersection: \x y z. ?F2 x y = \x y z. ?G2 y z *)
      val hoEq4 = (lam ("x", ti, lam ("y", ti, lam ("z", ti, app2 (HoTerm.Meta mF2, HoTerm.Bound 2, HoTerm.Bound 1)))),
                   lam ("x", ti, lam ("y", ti, lam ("z", ti, app2 (HoTerm.Meta mG2, HoTerm.Bound 1, HoTerm.Bound 0)))))
      val hoSub4 =
        case Unify.unifyHoPattern (hs, [hoEq4]) of
          Unify.HoUnifiable {subst, residualFlexFlex = []} => subst
        | _ => raise Fail "HO pattern eq4 failed"
      val () = need (Unify.verifyHoUnifier (hs, [hoEq4], hoSub4), "HO eq4 failed verifyHoUnifier")

      (* Case 5: Escaping bound variable rejected: \x y. ?F x = \x y. g x y *)
      val hoEscRejected =
        case Unify.unifyHoPattern
               (hs, [(lam ("x", ti, lam ("y", ti, HoTerm.App (HoTerm.Meta mF1, HoTerm.Bound 1))),
                      lam ("x", ti, lam ("y", ti, app2 (hgC, HoTerm.Bound 1, HoTerm.Bound 0))))]) of
          Unify.HoNotUnifiable => true
        | _ => false
      val () = need (hoEscRejected, "HO escaping bound var must be rejected")

      (* Case 6: Non-pattern pair deferred into residualFlexFlex: \x. ?F2 x x = \x. ?F x *)
      val hoDeferredCount =
        case Unify.unifyHoPattern
               (hs, [(lam ("x", ti, app2 (HoTerm.Meta mF2, HoTerm.Bound 0, HoTerm.Bound 0)),
                      lam ("x", ti, HoTerm.App (HoTerm.Meta mF1, HoTerm.Bound 0)))]) of
          Unify.HoUnifiable {residualFlexFlex, ...} => List.length residualFlexFlex
        | Unify.HoNotUnifiable => raise Fail "HO non-pattern should defer, not fail"
      val () = need (hoDeferredCount = 1, "expected 1 deferred flex-flex residual pair")

      val () = emit ("- Miller L_lambda Higher-Order Pattern Unification:\n"
                     ^ "    \\x. ?F x = \\x. f x x          => " ^ fmtHoSubst (hs, hoSub1) ^ " [verified]\n"
                     ^ "    \\x y. ?F2 y x = \\x y. g x y  => " ^ fmtHoSubst (hs, hoSub2) ^ " [verified]\n"
                     ^ "    \\x y. ?F x = \\x y. h(?G2 x y)=> " ^ fmtHoSubst (hs, hoSub3) ^ " [pruned, verified]\n"
                     ^ "    \\x y z. ?F2 x y = ?G2 y z    => " ^ fmtHoSubst (hs, hoSub4) ^ " [flex-flex, verified]\n"
                     ^ "    \\x y. ?F x = \\x y. g x y    => HoNotUnifiable (scope escape) [verified]\n"
                     ^ "    \\x. ?F2 x x = \\x. ?F x      => deferred residualFlexFlex="
                     ^ Int.toString hoDeferredCount ^ " [verified]\n")

      val reportText = String.concat (List.rev (!reportLines))

      val reportBytes =
        withOutputDir (outOpt, fn dir =>
          let
            val pTxt = OS.Path.concat (dir, "signatures_mixfix_and_unification.txt")
            val () = writeText (pTxt, reportText)
            val sz = Position.toInt (OS.FileSys.fileSize pTxt)
            val () = need (sz = String.size reportText andalso sz > 0, "report file size mismatch")
          in sz end)
    in
      print "Logic Example 1: Signatures, Mixfix Syntax & Unification Theory\n";
      print ("  mixfix: sigFp=" ^ String.substring (sigFp, 0, 12) ^ "..."
             ^ " roundTrips=" ^ Int.toString (List.length sampleInputs + 2)
             ^ " ambiguities=(" ^ Int.toString amb1 ^ "," ^ Int.toString amb2 ^ "," ^ Int.toString amb3 ^ " readings)\n");
      print ("  unify: syntactic=1(occursCheck=ok) antiUnify=2vars"
             ^ " C=" ^ Int.toString (List.length cUnifiers)
             ^ " AC(x+y=u+v)=" ^ Int.toString (List.length acUnifiers)
             ^ " AC-match=" ^ Int.toString (List.length acMatchers)
             ^ " AC1=(1," ^ Int.toString (List.length ac1ConstUnifiers) ^ ")"
             ^ " BoolRing=unitary(SVE)\n");
      print ("  combined+ho: AC+C=" ^ Int.toString (List.length combRes1)
             ^ " AC+Free=" ^ Int.toString (List.length combRes2)
             ^ " BR+Free=" ^ Int.toString (List.length combRes3)
             ^ " cycleRejected=true"
             ^ " millerHo=(4 solved+verified, escapeRejected=true, deferred="
             ^ Int.toString hoDeferredCount ^ ")\n");
      print ("  report: signatures_mixfix_and_unification.txt (" ^ Int.toString reportBytes ^ "B)\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  saved: " ^ dir ^ " (signatures_mixfix_and_unification.txt)\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: signatures_mixfix_and_unification [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = SignaturesMixfixAndUnificationExample.main ()
