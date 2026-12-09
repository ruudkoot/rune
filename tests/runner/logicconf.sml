(* Pure-SML Computational Logic, Universal Algebra, Unification, Term Rewriting,
   Equational Completion, SAT/ROBDD, FOL Superposition, Modal Tableaux,
   Groebner Bases, and Rocq Proof Export Differential Conformance Runner
   (docs/plans/lib/logic.md, M14).

   Verifies 12 differential conformance cases comparing live Rune lib/logic
   execution against live host Z3, MiniSat, E Prover (when functional),
   SWI-Prolog, Python 3 + SymPy, and The Rocq Prover (coqc), plus pure-SML
   offline independent proof-checker self-checks (--no-oracle):
     1.  unify-syntactic-swipl
     2.  unify-e-and-ho-verifiers
     3.  sat-cdcl-dpll-bdd-vs-sympy-clpb
     4.  groebner-rat-vs-sympy
     5.  groebner-gfp-and-gf2-vs-sympy
     6.  completion-group-and-abelian-check
     7.  fol-resolution-superposition-check
     8.  modal-tableaux-vs-fol-translation
     9.  rocq-birkhoff-and-completion-proofs
     10. rocq-sat-rup-proofs
     11. rocq-ho-beta-eta-proofs
     12. mixfix-and-ualg-self-checks *)

structure LogicConfGF5 = PrimeFieldFn (val modulus = IntInf.fromInt 5)
structure LogicConfGF17 = PrimeFieldFn (val modulus = IntInf.fromInt 17)
structure LogicConfGF101 = PrimeFieldFn (val modulus = IntInf.fromInt 101)
structure LogicConfG5 = GroebnerFn (structure F = LogicConfGF5)
structure LogicConfG17 = GroebnerFn (structure F = LogicConfGF17)
structure LogicConfG101 = GroebnerFn (structure F = LogicConfGF101)

structure LogicConf : sig val run : string list -> unit end =
struct
  val tmpSeq : int ref = ref 0

  val allCaseNames : string list = [
    "unify-syntactic-swipl",
    "unify-e-and-ho-verifiers",
    "sat-cdcl-dpll-bdd-vs-sympy-clpb",
    "groebner-rat-vs-sympy",
    "groebner-gfp-and-gf2-vs-sympy",
    "completion-group-and-abelian-check",
    "fol-resolution-superposition-check",
    "modal-tableaux-vs-fol-translation",
    "rocq-birkhoff-and-completion-proofs",
    "rocq-sat-rup-proofs",
    "rocq-ho-beta-eta-proofs",
    "mixfix-and-ualg-self-checks"
  ]

  (* ---- Shell, Temp-Dir, File & Formatting Helpers ---- *)

  fun shQuote (s : string) : string =
    "'" ^ String.translate (fn #"'" => "'\\''" | c => String.str c) s ^ "'"

  fun trim (s : string) : string =
    let
      val n = String.size s
      fun lo i = if i < n andalso Char.isSpace (String.sub (s, i)) then lo (i + 1) else i
      fun hi i = if i > 0 andalso Char.isSpace (String.sub (s, i - 1)) then hi (i - 1) else i
      val a = lo 0
      val b = hi n
    in
      if a >= b then "" else String.substring (s, a, b - a)
    end

  fun firstLine (s : string) : string =
    case String.fields (fn c => c = #"\n") s of
      [] => ""
    | h :: _ => trim h

  fun isDir (path : string) : bool =
    OS.FileSys.isDir path handle OS.SysErr _ => false

  fun isReadable (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_READ]) handle OS.SysErr _ => false

  fun isExec (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_EXEC]) handle OS.SysErr _ => false

  fun joinPath (dir : string, name : string) : string =
    if String.size dir > 0 andalso String.sub (dir, String.size dir - 1) = #"/" then dir ^ name
    else dir ^ "/" ^ name

  fun writeTextFile (path : string, content : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, content); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

  fun readTextFile (path : string) : string =
    let
      val ins = TextIO.openIn path
      val s = TextIO.inputAll ins handle ex => (TextIO.closeIn ins; raise ex)
      val () = TextIO.closeIn ins
    in s end

  fun mkTempDir (tag : string) : string =
    let
      val pid = SysWord.toString (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
      fun tryNext () =
        let
          val () = tmpSeq := !tmpSeq + 1
          val path = "/tmp/" ^ tag ^ "-" ^ pid ^ "-" ^ Int.toString (!tmpSeq)
        in
          (OS.FileSys.mkDir path; path)
          handle OS.SysErr _ => tryNext ()
        end
    in tryNext () end

  fun rmTree (path : string) : unit =
    (if isDir path then
       let
         val ds = OS.FileSys.openDir path
         fun loop () =
           case OS.FileSys.readDir ds of
             NONE => ()
           | SOME "." => loop ()
           | SOME ".." => loop ()
           | SOME name => (rmTree (joinPath (path, name)); loop ())
         val () = loop () handle ex => (OS.FileSys.closeDir ds; raise ex)
         val () = OS.FileSys.closeDir ds
       in
         OS.FileSys.rmDir path
       end
     else
       OS.FileSys.remove path)
    handle OS.SysErr _ => ()

  fun withTempDir (tag : string) (f : string -> 'a) : 'a =
    let
      val dir = mkTempDir tag
    in
      let val res = f dir
      in rmTree dir; res end
      handle ex => (rmTree dir; raise ex)
    end

  fun runShellCapture (dir : string, tag : string, cmd : string) : int * string * string =
    let
      val outPath = joinPath (dir, tag ^ ".out")
      val errPath = joinPath (dir, tag ^ ".err")
      val rcPath = joinPath (dir, tag ^ ".rc")
      val full =
        "sh -c " ^ shQuote (cmd ^ " >" ^ shQuote outPath ^ " 2>" ^ shQuote errPath) ^ " >/dev/null 2>&1; echo $? >" ^ shQuote rcPath
      val _ = OS.Process.system full
      val outTxt = if isReadable outPath then readTextFile outPath else ""
      val errTxt = if isReadable errPath then readTextFile errPath else ""
      val rc =
        if isReadable rcPath then
          case Int.fromString (trim (readTextFile rcPath)) of
            SOME n => n
          | NONE => 255
        else 255
    in
      (rc, outTxt, errTxt)
    end

  fun intToAscii (n : int) : string =
    if n < 0 then "-" ^ Int.toString (~n) else Int.toString n

  fun addSym (s, name, argSorts, resultSort, props) =
    Signature.addSymbol
      (s, {name = name, argSorts = argSorts, resultSort = resultSort, props = props, syntax = NONE})

  (* ---- Live Host Oracle Probing ---- *)

  type oracle_probe = {
    available : bool,
    binPath : string,
    version : string,
    note : string
  }

  type oracles = {
    z3 : oracle_probe,
    minisat : oracle_probe,
    eprover : oracle_probe,
    swipl : oracle_probe,
    sympy : oracle_probe,
    coqc : oracle_probe
  }

  val offlineProbe : oracle_probe = {
    available = false, binPath = "", version = "disabled (--no-oracle)", note = ""
  }

  val offlineOracles : oracles = {
    z3 = offlineProbe, minisat = offlineProbe, eprover = offlineProbe,
    swipl = offlineProbe, sympy = offlineProbe, coqc = offlineProbe
  }

  fun locateCoqc (dir : string) : string option =
    let
      val (rc, outTxt, _) = runShellCapture (dir, "which_coqc", "command -v coqc")
      val fromPath = if rc = 0 then trim outTxt else ""
    in
      if fromPath <> "" andalso isExec fromPath then SOME fromPath
      else
        let
          val homeFallback =
            case OS.Process.getEnv "HOME" of
              SOME h => joinPath (h, ".local/bin/coqc")
            | NONE => "/home/ruud/.local/bin/coqc"
        in
          if isExec homeFallback then SOME homeFallback
          else if isExec "/home/ruud/.local/bin/coqc" then SOME "/home/ruud/.local/bin/coqc"
          else NONE
        end
    end

  fun probeAllOracles () : oracles =
    withTempDir "logicconf-probe" (fn dir =>
      let
        (* 1. Z3 *)
        val z3Probe =
          if not (isExec "/usr/bin/z3") then
            {available = false, binPath = "/usr/bin/z3", version = "missing", note = "not found"}
          else
            let
              val (_, verOut, _) = runShellCapture (dir, "z3ver", "/usr/bin/z3 --version")
              val smtFile = joinPath (dir, "smoke.smt2")
              val () = writeTextFile (smtFile, "(declare-const p Bool)\n(assert p)\n(check-sat)\n")
              val (rc, out, err) = runShellCapture (dir, "z3smk", "/usr/bin/z3 -T:2 " ^ shQuote smtFile)
              val ok = rc = 0 andalso trim out = "sat"
            in
              {available = ok, binPath = "/usr/bin/z3", version = firstLine verOut,
               note = if ok then "LIVE" else "smoke failed: " ^ firstLine (out ^ " " ^ err)}
            end

        (* 2. MiniSat *)
        val minisatProbe =
          if not (isExec "/usr/bin/minisat") then
            {available = false, binPath = "/usr/bin/minisat", version = "missing", note = "not found"}
          else
            let
              val cnfU = joinPath (dir, "u.cnf")
              val outU = joinPath (dir, "u.out")
              val cnfS = joinPath (dir, "s.cnf")
              val outS = joinPath (dir, "s.out")
              val () = writeTextFile (cnfU, "p cnf 1 2\n1 0\n-1 0\n")
              val () = writeTextFile (cnfS, "p cnf 1 1\n1 0\n")
              val (rcU, _, _) = runShellCapture (dir, "msu", "/usr/bin/minisat " ^ shQuote cnfU ^ " " ^ shQuote outU)
              val (rcS, _, _) = runShellCapture (dir, "mss", "/usr/bin/minisat " ^ shQuote cnfS ^ " " ^ shQuote outS)
              val ok = rcU = 20 andalso rcS = 10
            in
              {available = ok, binPath = "/usr/bin/minisat", version = "MiniSat (/usr/bin/minisat)",
               note = if ok then "LIVE (exit 10=SAT, 20=UNSAT)" else "smoke rc=" ^ Int.toString rcS ^ "/" ^ Int.toString rcU}
            end

        (* 3. E Prover *)
        val eproverProbe =
          if not (isExec "/usr/bin/eprover") then
            {available = false, binPath = "/usr/bin/eprover", version = "missing", note = "not found"}
          else
            let
              val (_, verOut, _) = runShellCapture (dir, "ever", "/usr/bin/eprover --version")
              val pFile = joinPath (dir, "smoke.p")
              val () = writeTextFile (pFile, "fof(a, axiom, p(a)).\nfof(c, conjecture, p(a)).\n")
              val (rc, out, err) =
                runShellCapture (dir, "esmk", "/usr/bin/eprover --auto --tptp3-format " ^ shQuote pFile)
              val ok = rc = 0 andalso String.isSubstring "SZS status Theorem" out
              val diag =
                if ok then "LIVE"
                else if String.isSubstring "sat_solver_init" err then
                  "HOST-BUG: upstream libpicosat sat_solver_init abort (rc=" ^ Int.toString rc ^ "); FOL/Modal verified via Z3+SWI-Prolog"
                else
                  "smoke failed (rc=" ^ Int.toString rc ^ "): " ^ firstLine err
            in
              {available = ok, binPath = "/usr/bin/eprover", version = firstLine verOut, note = diag}
            end

        (* 4. SWI-Prolog *)
        val swiplProbe =
          if not (isExec "/usr/bin/swipl") then
            {available = false, binPath = "/usr/bin/swipl", version = "missing", note = "not found"}
          else
            let
              val (_, verOut, _) = runShellCapture (dir, "sver", "/usr/bin/swipl --version")
              val plFile = joinPath (dir, "smoke.pl")
              val () = writeTextFile (plFile,
                ":- use_module(library(clpb)).\n"
                ^ "main :- (unify_with_occurs_check(f(A, a), f(b, B)), sat(P =:= ~Q) -> writeln(ok) ; writeln(bad)), halt.\n")
              val (rc, out, err) =
                runShellCapture (dir, "ssmk", "/usr/bin/swipl -q -s " ^ shQuote plFile ^ " -g main")
              val ok = rc = 0 andalso trim out = "ok"
            in
              {available = ok, binPath = "/usr/bin/swipl", version = firstLine verOut,
               note = if ok then "LIVE (unify_with_occurs_check + clpb)" else "smoke failed: " ^ firstLine err}
            end

        (* 5. Python 3 + SymPy *)
        val sympyProbe =
          if not (isExec "/usr/bin/python3") then
            {available = false, binPath = "/usr/bin/python3", version = "missing", note = "not found"}
          else
            let
              val pyCmd =
                "/usr/bin/python3 -c 'import sys, sympy; from sympy.unify.core import unify; from sympy.logic.inference import satisfiable; print(\"Python \" + sys.version.split()[0] + \" + SymPy \" + sympy.__version__)'"
              val (rc, out, err) = runShellCapture (dir, "pyver", pyCmd)
              val ok = rc = 0 andalso String.isSubstring "SymPy" out
            in
              {available = ok, binPath = "/usr/bin/python3",
               version = if ok then firstLine out else "python3/sympy error",
               note = if ok then "LIVE" else firstLine err}
            end

        (* 6. The Rocq Prover (coqc) *)
        val coqcProbe =
          case locateCoqc dir of
            NONE =>
              {available = false, binPath = "coqc", version = "missing", note = "not found in PATH or ~/.local/bin/coqc"}
          | SOME coqcBin =>
              let
                val (_, verOut, _) = runShellCapture (dir, "cver", shQuote coqcBin ^ " --version")
                val vFile = joinPath (dir, "smoke.v")
                val () = writeTextFile (vFile, "Theorem smoke : forall (A : Type) (x : A), x = x.\nProof. intros A x. exact eq_refl. Qed.\n")
                val (rc, _, err) = runShellCapture (dir, "csmk", shQuote coqcBin ^ " " ^ shQuote vFile)
                val ok = rc = 0
              in
                {available = ok, binPath = coqcBin, version = firstLine verOut,
                 note = if ok then "LIVE (" ^ coqcBin ^ ")" else "coqc compile failed: " ^ firstLine err}
              end
      in
        {z3 = z3Probe, minisat = minisatProbe, eprover = eproverProbe,
         swipl = swiplProbe, sympy = sympyProbe, coqc = coqcProbe}
      end)

  (* ---- Context & Result Recording ---- *)

  type ctx = {
    oracleEnabled : bool,
    strictOracle : bool,
    oracles : oracles,
    verbose : bool,
    onlyName : string option,
    filter : string option,
    passN : int ref,
    failN : int ref,
    skipN : int ref,
    failuresRev : string list ref
  }

  fun wantCheck (c : ctx, name : string) : bool =
    let
      val okOnly =
        case #onlyName c of
          NONE => true
        | SOME target => name = target
      val okFilter =
        case #filter c of
          NONE => true
        | SOME sub => String.isSubstring sub name
    in
      okOnly andalso okFilter
    end

  fun recordPass (c : ctx, name : string, detail : string) : unit =
    (#passN c := !(#passN c) + 1;
     print ("PASS logicconf [" ^ name ^ "]: " ^ detail ^ "\n"))

  fun recordFail (c : ctx, name : string, detail : string) : unit =
    (#failN c := !(#failN c) + 1;
     #failuresRev c := ("[" ^ name ^ "] " ^ detail) :: !(#failuresRev c);
     print ("FAIL logicconf [" ^ name ^ "]: " ^ detail ^ "\n"))

  fun recordSkip (c : ctx, name : string, detail : string) : unit =
    (#skipN c := !(#skipN c) + 1;
     print ("SKIP logicconf [" ^ name ^ "]: " ^ detail ^ "\n"))

  fun recordBool (c : ctx, name : string, ok : bool, detail : string) : unit =
    if ok then recordPass (c, name, detail)
    else recordFail (c, name, detail)

  fun finishCase (
      c : ctx,
      name : string,
      offlineOk : bool,
      offlineNote : string,
      requiredProbes : (string * oracle_probe) list,
      runLive : unit -> bool * string
    ) : unit =
    if not offlineOk then
      recordFail (c, name, "offline self-check failed: " ^ offlineNote)
    else if not (#oracleEnabled c) then
      recordPass (c, name, "offline self-check: " ^ offlineNote)
    else
      let
        val missing =
          List.filter (fn (_, p) => not (#available p)) requiredProbes
      in
        case missing of
          (oName, p) :: _ =>
            let val msg = "oracle " ^ oName ^ " unavailable (" ^ #note p ^ ")"
            in
              if #strictOracle c then recordFail (c, name, msg ^ " [--oracle-check]")
              else recordSkip (c, name, msg)
            end
        | [] =>
            let val (liveOk, liveNote) = runLive ()
            in
              recordBool (c, name, liveOk, offlineNote ^ "; " ^ liveNote)
            end
      end

  (* ---- Shared Generic SMT-LIB2 Emitter for Fol.formula & Ground Terms ---- *)

  fun indexOf (eq : 'a * 'a -> bool) (xs : 'a list, x : 'a) : int =
    let
      fun go (_, []) = ~1
        | go (i, y :: ys) = if eq (x, y) then i else go (i + 1, ys)
    in
      go (0, xs)
    end

  fun folProblemToSmt2 (sig0 : Signature.t, axioms : Fol.formula list, goalOpt : Fol.formula option) : string =
    let
      val allSorts = Signature.sorts sig0
      val allSyms = Signature.symbols sig0
      fun isPropSort sid = Signature.sortName (sig0, sid) = "o"
      fun sortSmt sid =
        if isPropSort sid then "Bool"
        else "S_" ^ Int.toString (indexOf (op =) (allSorts, sid))
      fun symSmt sym = "f_" ^ Int.toString (indexOf (op =) (allSyms, sym))
      fun varSmt (v : Term.var) =
        "v_" ^ String.translate (fn c => if Char.isAlphaNum c orelse c = #"_" then String.str c else "_") (#name v)
        ^ "_" ^ Int.toString (#index v)
        ^ "_" ^ Int.toString (indexOf (op =) (allSorts, #sort v))

      val sortDecls =
        List.mapPartial
          (fn sid => if isPropSort sid then NONE else SOME ("(declare-sort " ^ sortSmt sid ^ " 0)"))
          allSorts
      val symDecls =
        List.map
          (fn sym =>
             let
               val info = Signature.symbolInfo (sig0, sym)
               val args = String.concatWith " " (List.map sortSmt (#argSorts info))
             in
               "(declare-fun " ^ symSmt sym ^ " (" ^ args ^ ") " ^ sortSmt (#resultSort info) ^ ")"
             end)
          allSyms

      fun termSmt (Term.Var v) = varSmt v
        | termSmt (Term.App (sym, [])) = symSmt sym
        | termSmt (Term.App (sym, args)) =
            "(" ^ symSmt sym ^ " " ^ String.concatWith " " (List.map termSmt args) ^ ")"

      fun atomSmt (Fol.Pred (sym, [])) = symSmt sym
        | atomSmt (Fol.Pred (sym, args)) =
            "(" ^ symSmt sym ^ " " ^ String.concatWith " " (List.map termSmt args) ^ ")"
        | atomSmt (Fol.Eq (a, b)) = "(= " ^ termSmt a ^ " " ^ termSmt b ^ ")"

      fun formSmt f =
        case f of
          Fol.FTrue => "true"
        | Fol.FFalse => "false"
        | Fol.FAtom a => atomSmt a
        | Fol.FNot a => "(not " ^ formSmt a ^ ")"
        | Fol.FAnd (a, b) => "(and " ^ formSmt a ^ " " ^ formSmt b ^ ")"
        | Fol.FOr (a, b) => "(or " ^ formSmt a ^ " " ^ formSmt b ^ ")"
        | Fol.FImpl (a, b) => "(=> " ^ formSmt a ^ " " ^ formSmt b ^ ")"
        | Fol.FIff (a, b) => "(= " ^ formSmt a ^ " " ^ formSmt b ^ ")"
        | Fol.FForall (v, body) =>
            "(forall ((" ^ varSmt v ^ " " ^ sortSmt (#sort v) ^ ")) " ^ formSmt body ^ ")"
        | Fol.FExists (v, body) =>
            "(exists ((" ^ varSmt v ^ " " ^ sortSmt (#sort v) ^ ")) " ^ formSmt body ^ ")"

      val axLines = List.map (fn ax => "(assert " ^ formSmt ax ^ ")") axioms
      val goalLines =
        case goalOpt of
          NONE => []
        | SOME g => ["(assert (not " ^ formSmt g ^ "))"]
    in
      String.concatWith "\n" (sortDecls @ symDecls @ axLines @ goalLines @ ["(check-sat)"]) ^ "\n"
    end

  fun runZ3Check (dir : string, tag : string, smtText : string) : string =
    let
      val path = joinPath (dir, tag ^ ".smt2")
      val () = writeTextFile (path, smtText)
      val (rc, out, err) = runShellCapture (dir, tag ^ "_z3", "/usr/bin/z3 -T:3 " ^ shQuote path)
    in
      if rc = 0 then firstLine out else "error(" ^ Int.toString rc ^ "): " ^ firstLine (out ^ " " ^ err)
    end

  fun runEProverCheck (dir : string, tag : string, tptpText : string) : string =
    let
      val path = joinPath (dir, tag ^ ".p")
      val () = writeTextFile (path, tptpText)
      val (_, out, _) =
        runShellCapture (dir, tag ^ "_ep", "/usr/bin/eprover --auto --cpu-limit=3 --tptp3-format " ^ shQuote path)
    in
      if String.isSubstring "SZS status Theorem" out
         orelse String.isSubstring "SZS status Unsatisfiable" out then "unsat"
      else if String.isSubstring "SZS status CounterSatisfiable" out
              orelse String.isSubstring "SZS status Satisfiable" out then "sat"
      else "unknown"
    end

  fun runMiniSatCheck (dir : string, tag : string, cnf : Sat.cnf) : string =
    let
      val cnfPath = joinPath (dir, tag ^ ".cnf")
      val outPath = joinPath (dir, tag ^ ".msout")
      val () = writeTextFile (cnfPath, Sat.toDimacs cnf)
      val (rc, _, _) =
        runShellCapture (dir, tag ^ "_ms", "/usr/bin/minisat " ^ shQuote cnfPath ^ " " ^ shQuote outPath)
    in
      if rc = 10 then "sat"
      else if rc = 20 then "unsat"
      else "error(" ^ Int.toString rc ^ ")"
    end

  (* ---- Case 1: unify-syntactic-swipl ---- *)

  fun case1UnifySyntacticSwipl (c : ctx) : unit =
    if not (wantCheck (c, "unify-syntactic-swipl")) then ()
    else
      let
        val (s, iSort) = Signature.addSort (Signature.empty, "i")
        val (s, aS) = addSym (s, "a", [], iSort, [])
        val (s, bS) = addSym (s, "b", [], iSort, [])
        val (s, cS) = addSym (s, "c", [], iSort, [])
        val (s, gS) = addSym (s, "g", [iSort], iSort, [])
        val (s, hS) = addSym (s, "h", [iSort], iSort, [])
        val (s, fS) = addSym (s, "f", [iSort, iSort], iSort, [])
        val (s, pS) = addSym (s, "p", [iSort, iSort], iSort, [])
        val (s, kS) = addSym (s, "k", [iSort, iSort, iSort], iSort, [])

        val a = Term.mkConst aS
        val b = Term.mkConst bS
        val cc = Term.mkConst cS
        fun g x = Term.App (gS, [x])
        fun h x = Term.App (hS, [x])
        fun f (x, y) = Term.App (fS, [x, y])
        fun p (x, y) = Term.App (pS, [x, y])
        fun k (x, y, z) = Term.App (kS, [x, y, z])

        val vx = Term.Var (Term.mkVar ("X", iSort))
        val vy = Term.Var (Term.mkVar ("Y", iSort))
        val vz = Term.Var (Term.mkVar ("Z", iSort))
        val vu = Term.Var (Term.mkVar ("U", iSort))
        val vv = Term.Var (Term.mkVar ("V", iSort))
        val vw = Term.Var (Term.mkVar ("W", iSort))

        (* 56 diverse syntactic unification test cases: positive, nested, triangular,
           occurs-check cycles, and constructor clashes *)
        val pairs : (Term.t * Term.t * bool) list = [
          (* 1..15: Basic & variable binding *)
          (vx, vx, true),
          (vx, vy, true),
          (vx, a, true),
          (a, vx, true),
          (a, a, true),
          (a, b, false),
          (g a, g a, true),
          (g a, g b, false),
          (g a, h a, false),
          (g vx, g a, true),
          (g vx, h a, false),
          (f (vx, a), f (b, vy), true),
          (f (vx, vx), f (a, a), true),
          (f (vx, vx), f (a, b), false),
          (f (vx, vy), f (vy, a), true),
          (* 16..30: Deep & shared-variable nesting *)
          (f (g vx, vy), f (vy, g a), true),
          (f (g vx, h vy), f (g (h vz), h (g a)), true),
          (k (vx, vy, vz), k (g vy, g vz, a), true),
          (k (vx, vy, vz), k (f (vy, a), g vz, h b), true),
          (f (p (vx, vy), p (vy, vz)), f (p (a, vz), p (vu, vu)), true),
          (f (g (f (vx, a)), h vy), f (g (f (b, vz)), h (f (vx, vz))), true),
          (k (f (vx, vy), f (vy, vz), f (vz, vu)), k (f (a, b), f (b, cc), f (cc, a)), true),
          (k (f (vx, vy), f (vy, vz), f (vz, vu)), k (f (a, b), f (cc, a), f (a, b)), false),
          (f (vx, f (vy, f (vz, vu))), f (f (vw, a), f (vw, f (g vw, h vw))), true),
          (p (k (vx, vy, vz), k (vz, vy, vx)), p (k (a, g vu, b), k (b, g (h vw), a)), true),
          (p (k (vx, vy, vz), k (vz, vy, vx)), p (k (a, g vu, b), k (a, g (h vw), b)), false),
          (f (g (g vx), h (h vy)), f (g (g (h vz)), h (h (g vu))), true),
          (f (vx, p (vy, vx)), f (g vz, p (vz, g a)), true),
          (f (vx, p (vz, vx)), f (g vz, p (a, g b)), false),
          (k (g vx, h vy, f (vx, vy)), k (g (f (a, vz)), h (g vz), f (f (a, b), g b)), true),
          (* 31..42: Occurs-check failures (direct, nested, 2-cycle, 3-cycle, 4-cycle) *)
          (vx, g vx, false),
          (g vx, vx, false),
          (vx, f (a, vx), false),
          (vx, f (g vx, b), false),
          (f (vx, vy), f (g vy, g vx), false),
          (f (vx, vy), f (vy, g vx), false),
          (k (vx, vy, vz), k (g vy, g vz, g vx), false),
          (k (vx, vy, vz), k (f (a, vy), f (b, vz), f (cc, vx)), false),
          (p (f (vx, vy), f (vz, vu)), p (f (g vy, g vz), f (g vu, g vx)), false),
          (f (vx, vx), f (g vy, h vy), false),
          (f (vx, vy), f (f (vy, vy), f (vx, vx)), false),
          (k (vx, g vy, h vz), k (g (h vz), g vx, h (g vy)), false),
          (* 43..56: Subtle aliasing, diamond substitutions, and clashes *)
          (f (vx, f (vy, vz)), f (g vy, f (g vz, a)), true),
          (f (vx, f (vy, vz)), f (g vy, f (g vz, vx)), false),
          (k (vx, vy, f (vx, vy)), k (a, b, f (a, b)), true),
          (k (vx, vy, f (vx, vy)), k (a, b, f (b, a)), false),
          (p (f (vx, a), g vy), p (f (vy, vz), g (h vu)), true),
          (p (f (vx, a), g vy), p (f (vy, b), g (h vu)), false),
          (f (k (vx, vy, a), k (b, vz, vu)), f (k (vz, vu, vv), k (vw, vx, vy)), true),
          (f (p (vx, vy), p (vz, vu)), f (p (vy, vz), p (vu, a)), true),
          (f (p (vx, vy), p (vz, vu)), f (p (vy, vz), p (vu, g vx)), false),
          (k (g (f (vx, vy)), h (p (vy, vz)), f (vz, vu)),
           k (g (f (a, g vw)), h (p (g b, h a)), f (h a, cc)), true),
          (k (g (f (vx, vy)), h (p (vy, vz)), f (vz, vu)),
           k (g (f (a, g vw)), h (p (h b, h a)), f (h a, cc)), false),
          (f (g (h vx), h (g vy)), f (g (h vy), h (g (f (a, b)))), true),
          (p (f (vx, g vy), f (vy, g vz)), p (f (g vz, g vu), f (vu, g a)), true),
          (p (f (vx, g vy), f (vy, g vz)), p (f (g vz, g vu), f (vu, h a)), false)
        ]

        fun termToProlog (Term.Var v) = #name v ^ "_" ^ Int.toString (#index v)
          | termToProlog (Term.App (sym, [])) = #name (Signature.symbolInfo (s, sym))
          | termToProlog (Term.App (sym, args)) =
              #name (Signature.symbolInfo (s, sym))
              ^ "(" ^ String.concatWith ", " (List.map termToProlog args) ^ ")"

        fun termToPy (Term.Var v) = "V('" ^ #name v ^ "_" ^ Int.toString (#index v) ^ "')"
          | termToPy (Term.App (sym, [])) = "'" ^ #name (Signature.symbolInfo (s, sym)) ^ "'"
          | termToPy (Term.App (sym, args)) =
              "C('" ^ #name (Signature.symbolInfo (s, sym)) ^ "', ("
              ^ String.concatWith ", " (List.map termToPy args)
              ^ (if List.length args = 1 then ",))" else "))")

        val results =
          List.map
            (fn (l, r, expOk) =>
               case Unify.unify (s, l, r) of
                 NONE => (l, r, expOk, NONE, not expOk)
               | SOME mgu =>
                   let
                     val sound = Unify.verifySyntacticUnifier (s, [(l, r)], mgu)
                     val idemp = Term.equal (Term.applySubst (mgu, Term.applySubst (mgu, l)),
                                             Term.applySubst (mgu, l))
                   in
                     (l, r, expOk, SOME (Term.applySubst (mgu, l)), expOk andalso sound andalso idemp)
                   end)
            pairs

        val offlineOk = List.all #5 results
        val nCases = List.length pairs
        val offlineNote = Int.toString nCases ^ " syntactic unify cases verified (sound+idempotent+occurs)"

        fun runLive () =
          withTempDir "logicconf-case1" (fn dir =>
            let
              (* 1. SWI-Prolog: unify_with_occurs_check/2 + variant =@= check against Rune MGU! *)
              fun mkPlClause (idx, (l, r, _, runeResOpt, _)) =
                let
                  val lP = termToProlog l
                  val rP = termToProlog r
                in
                  case runeResOpt of
                    NONE =>
                      "chk(" ^ Int.toString idx ^ ") :- (unify_with_occurs_check(" ^ lP ^ ", " ^ rP
                      ^ ") -> fail ; true).\n"
                  | SOME uTm =>
                      "chk(" ^ Int.toString idx ^ ") :- unify_with_occurs_check(" ^ lP ^ ", " ^ rP
                      ^ "), L_u = " ^ lP ^ ", R_u = " ^ termToProlog uTm ^ ", L_u =@= R_u.\n"
                end
              val indexed = ListPair.zip (List.tabulate (nCases, fn i => i + 1), results)
              val plText =
                String.concat (List.map mkPlClause indexed)
                ^ "run_all(N) :- (N > " ^ Int.toString nCases ^ " -> writeln('OK_SWIPL') ; "
                ^ "(chk(N) -> N1 is N + 1, run_all(N1) ; write('FAIL_SWIPL '), writeln(N))).\n"
                ^ "main :- run_all(1), halt.\n"
              val plPath = joinPath (dir, "unify.pl")
              val () = writeTextFile (plPath, plText)
              val (rcPl, outPl, errPl) =
                runShellCapture (dir, "swipl", "/usr/bin/swipl -q -s " ^ shQuote plPath ^ " -g main")
              val swiplOk = rcPl = 0 andalso trim outPl = "OK_SWIPL"

              (* 2. Python SymPy: sympy.unify.core.unify *)
              val pyPairs =
                String.concatWith ",\n  "
                  (List.map
                     (fn (idx, (l, r, _, runeResOpt, _)) =>
                        "(" ^ Int.toString idx ^ ", " ^ termToPy l ^ ", " ^ termToPy r ^ ", "
                        ^ (if Option.isSome runeResOpt then "True" else "False") ^ ")")
                     indexed)
              val pyText = String.concatWith "\n" [
                "import sys",
                "from sympy.unify.core import unify, Variable as V, Compound as C",
                "cases = [",
                "  " ^ pyPairs,
                "]",
                "def resolve_finite(sub):",
                "  parent = {}",
                "  def find(v):",
                "    while v in parent and parent[v] != v:",
                "      v = parent[v]",
                "    return v",
                "  def union(a, b):",
                "    ra, rb = find(a), find(b)",
                "    if ra != rb: parent[ra] = rb",
                "  for k, val in sub.items():",
                "    if isinstance(val, V): union(k, val)",
                "  terms = {}",
                "  for k, val in sub.items():",
                "    if not isinstance(val, V):",
                "      r = find(k)",
                "      if r not in terms: terms[r] = val",
                "  def fvs(t):",
                "    if isinstance(t, V): return {find(t)}",
                "    if isinstance(t, C): return set().union(*(fvs(a) for a in t.args))",
                "    return set()",
                "  visited = set()",
                "  def acyclic(r, stack):",
                "    if r in stack: return False",
                "    if r in visited: return True",
                "    if r not in terms: return True",
                "    stack.add(r)",
                "    for u in fvs(terms[r]):",
                "      if not acyclic(u, stack): return False",
                "    stack.remove(r)",
                "    visited.add(r)",
                "    return True",
                "  if not all(acyclic(r, set()) for r in terms): return None",
                "  def apply_t(t):",
                "    if isinstance(t, V):",
                "      r = find(t)",
                "      return apply_t(terms[r]) if r in terms else r",
                "    if isinstance(t, C):",
                "      return C(t.op, tuple(apply_t(a) for a in t.args))",
                "    return t",
                "  return apply_t",
                "for idx, l, r, exp in cases:",
                "  ok = False",
                "  for s in unify(l, r):",
                "    ap = resolve_finite(s)",
                "    if ap is not None and ap(l) == ap(r):",
                "      ok = True; break",
                "  if ok != exp:",
                "    print(f'FAIL_SYMPY {idx} got={ok} exp={exp}')",
                "    sys.exit(1)",
                "print('OK_SYMPY')"
              ] ^ "\n"
              val pyPath = joinPath (dir, "unify_sympy.py")
              val () = writeTextFile (pyPath, pyText)
              val (rcPy, outPy, errPy) =
                runShellCapture (dir, "sympy", "/usr/bin/python3 " ^ shQuote pyPath)
              val sympyOk = rcPy = 0 andalso trim outPy = "OK_SYMPY"
            in
              (swiplOk andalso sympyOk,
               "SWI-Prolog unify_with_occurs_check+variant(" ^ Int.toString nCases ^ "/" ^ Int.toString nCases
               ^ ")=" ^ (if swiplOk then "OK" else "FAIL:" ^ firstLine (outPl ^ " " ^ errPl))
               ^ ", SymPy unify=" ^ (if sympyOk then "OK" else "FAIL:" ^ firstLine (outPy ^ " " ^ errPy)))
            end)
      in
        finishCase (c, "unify-syntactic-swipl", offlineOk, offlineNote,
          [("swipl", #swipl (#oracles c)), ("sympy", #sympy (#oracles c))], runLive)
      end
      handle ex => recordFail (c, "unify-syntactic-swipl", "exception: " ^ General.exnMessage ex)

  (* ---- Case 2: unify-e-and-ho-verifiers ---- *)

  fun case2UnifyEAndHoVerifiers (c : ctx) : unit =
    if not (wantCheck (c, "unify-e-and-ho-verifiers")) then ()
    else
      let
        (* 2a. C / AC / AC1 / Baader-Schulz *)
        val (s, iSort) = Signature.addSort (Signature.empty, "i")
        val (s, zSym) = addSym (s, "0", [], iSort, [])
        val (s, aSym) = addSym (s, "a", [], iSort, [])
        val (s, bSym) = addSym (s, "b", [], iSort, [])
        val (s, pSym) = addSym (s, "+", [iSort, iSort], iSort,
          [Signature.Associative, Signature.Commutative, Signature.Identity zSym])
        val (s, cSym) = addSym (s, "com", [iSort, iSort], iSort, [Signature.Commutative])
        val (s, fSym) = addSym (s, "f", [iSort, iSort], iSort, [])
        val (s, gSym) = addSym (s, "g", [iSort], iSort, [])

        val x = Term.Var (Term.mkVar ("x", iSort))
        val y = Term.Var (Term.mkVar ("y", iSort))
        val z = Term.Var (Term.mkVar ("z", iSort))
        val u = Term.Var (Term.mkVar ("u", iSort))
        val v = Term.Var (Term.mkVar ("v", iSort))
        val a = Term.mkConst aSym
        val b = Term.mkConst bSym
        fun plus (p, q) = Term.App (pSym, [p, q])
        fun com (p, q) = Term.App (cSym, [p, q])
        fun f (p, q) = Term.App (fSym, [p, q])
        fun g p = Term.App (gSym, [p])

        fun chkCount (th, eqs, expN) =
          case Unify.unifyModulo Unify.defaultBudget (s, th, eqs) of
            Unify.Unifiers {unifiers, truncated = false} =>
              List.length unifiers = expN
              andalso List.all (fn sub => Unify.verifyEUnifier (s, th, eqs, sub)) unifiers
          | _ => false

        val cOk =
          chkCount (Unify.TheoryC, [(com (x, y), com (a, b))], 2)
          andalso chkCount (Unify.TheoryC, [(com (x, a), com (b, y))], 1)
          andalso chkCount (Unify.TheoryC, [(com (x, y), com (u, v))], 2)
        val acOk =
          (* Stickel/Fages exact minimal CSU cardinalities *)
          chkCount (Unify.TheoryAc, [(plus (x, y), plus (u, v))], 7)
          andalso chkCount (Unify.TheoryAc, [(plus (x, a), plus (y, b))], 2)
          andalso chkCount (Unify.TheoryAc, [(plus (x, x), plus (y, z))], 5)
          andalso chkCount (Unify.TheoryAc, [(plus (x, y), plus (a, b))], 2)
          andalso (case Unify.unifyAc Unify.defaultBudget (s, plus (x, a), a) of
                     Unify.NotUnifiable => true | _ => false)
        val ac1Ok =
          chkCount (Unify.TheoryAc1, [(plus (x, y), plus (a, b))], 4)
          andalso chkCount (Unify.TheoryAc1, [(plus (x, y), plus (u, v))], 1)
          andalso chkCount (Unify.TheoryAc1, [(plus (x, a), a)], 1)
        val bsOk =
          chkCount (Unify.TheoryAc, [(f (plus (x, y), z), f (plus (a, b), x))], 2)
          andalso chkCount (Unify.CombinedTheory [Unify.TheoryAc, Unify.TheoryC],
                            [(com (plus (x, a), y), com (b, plus (z, a)))], 1)
          andalso (case Unify.unifyModulo Unify.defaultBudget (s, Unify.TheoryAc, [(x, g y), (y, plus (x, a))]) of
                     Unify.NotUnifiable => true | _ => false)

        (* 2b. Unitary Boolean Ring unification (SVE / Loewenheim) *)
        val br = Theories.booleanRing
        val brSign = #sign br
        val bSort = Signature.requireSort (brSign, "b")
        val (brSign, paSym) = addSym (brSign, "pa", [], bSort, [])
        val (brSign, pbSym) = addSym (brSign, "pb", [], bSort, [])
        val brSpec = {xorSym = #xorSym br, andSym = #andSym br, zeroSym = #zeroSym br, oneSym = #oneSym br}
        val thBr = Unify.TheoryBooleanRing brSpec
        val bx = Term.Var (Term.mkVar ("x", bSort))
        val by = Term.Var (Term.mkVar ("y", bSort))
        val bz = Term.Var (Term.mkVar ("z", bSort))
        val b0 = Term.mkConst (#zeroSym br)
        val b1 = Term.mkConst (#oneSym br)
        val pa = Term.mkConst paSym
        val pb = Term.mkConst pbSym
        fun bxor (p, q) = Term.App (#xorSym br, [p, q])
        fun band (p, q) = Term.App (#andSym br, [p, q])

        val brCases : (string * Term.t * Term.t * bool) list = [
          ("x_xor_y_eq_1", bxor (bx, by), b1, true),
          ("x_and_y_eq_0", band (bx, by), b0, true),
          ("x_or_y_eq_1", bxor (bxor (bx, by), band (bx, by)), b1, true),
          ("x_xor_y_xor_z_eq_1", bxor (bxor (bx, by), bz), b1, true),
          ("pa_x_xor_pa_pb_eq_0", bxor (band (pa, bx), band (pa, pb)), b0, true),
          ("x_xor_pa_eq_y_xor_pb", bxor (bx, pa), bxor (by, pb), true),
          ("unsat_x_xor_x_xor_1", bxor (bx, bxor (bx, b1)), b0, false),
          ("unsat_x_and_notx_eq_1", band (bx, bxor (bx, b1)), b1, false)
        ]

        val brSolved =
          List.map
            (fn (lbl, l, r, expSol) =>
               case Unify.unifyBooleanRing brSpec (brSign, l, r) of
                 NONE => (lbl, l, r, expSol, NONE, not expSol)
               | SOME mgu =>
                   let
                     val ok = expSol andalso Unify.verifyEUnifier (brSign, thBr, [(l, r)], mgu)
                   in
                     (lbl, l, r, expSol, SOME mgu, ok)
                   end)
            brCases
        val brOk = List.all #6 brSolved

        (* 2c. Miller L_lambda Higher-Order Pattern Unification *)
        val (fo0, hI) = Signature.addSort (Signature.empty, "i")
        val hs0 = HoTerm.fromFoSig fo0
        val ti = HoTerm.Base hI
        val tii = HoTerm.Arrow (ti, ti)
        val tiii = HoTerm.mkArrow ([ti, ti], ti)
        val (hs, hfSym) = HoTerm.addConst (hs0, {name = "f", ty = tiii, syntax = NONE, binder = NONE})
        val (hs, hhSym) = HoTerm.addConst (hs, {name = "h", ty = tii, syntax = NONE, binder = NONE})
        val hfC = HoTerm.Const hfSym
        val hhC = HoTerm.Const hhSym
        val mF : HoTerm.meta_var = {name = "F", index = 0, ty = tiii}
        val mG : HoTerm.meta_var = {name = "G", index = 0, ty = tii}
        (* \x y. F x y = \x y. f (h y) x *)
        val hoEq1 =
          (HoTerm.Lam ("x", ti, HoTerm.Lam ("y", ti,
             HoTerm.mkApp (HoTerm.Meta mF, [HoTerm.Bound 1, HoTerm.Bound 0]))),
           HoTerm.Lam ("x", ti, HoTerm.Lam ("y", ti,
             HoTerm.mkApp (hfC, [HoTerm.App (hhC, HoTerm.Bound 0), HoTerm.Bound 1]))))
        (* \x. G x = \x. h (G x) -> occurs-check failure *)
        val hoEqFail =
          (HoTerm.Lam ("x", ti, HoTerm.App (HoTerm.Meta mG, HoTerm.Bound 0)),
           HoTerm.Lam ("x", ti, HoTerm.App (hhC, HoTerm.App (HoTerm.Meta mG, HoTerm.Bound 0))))
        val hoOk =
          (case Unify.unifyHoPattern (hs, [hoEq1]) of
             Unify.HoUnifiable {subst, residualFlexFlex = []} =>
               Unify.verifyHoUnifier (hs, [hoEq1], subst)
           | _ => false)
          andalso
          (case Unify.unifyHoPattern (hs, [hoEqFail]) of
             Unify.HoNotUnifiable => true
           | _ => false)

        val offlineOk = cOk andalso acOk andalso ac1Ok andalso bsOk andalso brOk andalso hoOk
        val offlineNote = "C/AC(7,2,5,2)/AC1(4,1,1)/Baader-Schulz/BooleanRing(8)/Miller L_lambda verified"

        (* Translate Boolean ring term to SWI-Prolog clpb and Z3 SMT-LIB2 *)
        fun brToClpb (Term.Var v) = "V_" ^ #name v ^ "_" ^ Int.toString (#index v)
          | brToClpb (Term.App (sym, [])) =
              if sym = #zeroSym br then "0"
              else if sym = #oneSym br then "1"
              else if sym = paSym then "PA"
              else "PB"
          | brToClpb (Term.App (sym, [p, q])) =
              if sym = #xorSym br then "(" ^ brToClpb p ^ " # " ^ brToClpb q ^ ")"
              else "(" ^ brToClpb p ^ " * " ^ brToClpb q ^ ")"
          | brToClpb _ = "0"

        fun brToSmt (Term.Var v) = "v_" ^ #name v ^ "_" ^ Int.toString (#index v)
          | brToSmt (Term.App (sym, [])) =
              if sym = #zeroSym br then "false"
              else if sym = #oneSym br then "true"
              else if sym = paSym then "pa"
              else "pb"
          | brToSmt (Term.App (sym, [p, q])) =
              if sym = #xorSym br then "(xor " ^ brToSmt p ^ " " ^ brToSmt q ^ ")"
              else "(and " ^ brToSmt p ^ " " ^ brToSmt q ^ ")"
          | brToSmt _ = "false"

        fun collectBrVars (tm : Term.t) : string list =
          List.map (fn v => "v_" ^ #name v ^ "_" ^ Int.toString (#index v)) (Term.vars tm)

        fun dedupStr [] = []
          | dedupStr (x :: xs) =
              if List.exists (fn y => y = x) xs then dedupStr xs else x :: dedupStr xs

        fun runLive () =
          withTempDir "logicconf-case2" (fn dir =>
            let
              (* 1. SWI-Prolog library(clpb) check on all 8 Boolean ring cases *)
              fun mkClpbGoal (idx, (_, l, r, _, mguOpt, _)) =
                case mguOpt of
                  SOME mgu =>
                    let
                      val lSub = Term.applySubst (mgu, l)
                      val rSub = Term.applySubst (mgu, r)
                    in
                      "chk(" ^ Int.toString idx ^ ") :- taut(" ^ brToClpb lSub ^ " =:= " ^ brToClpb rSub ^ ", 1).\n"
                    end
                | NONE =>
                    "chk(" ^ Int.toString idx ^ ") :- taut(" ^ brToClpb l ^ " =:= " ^ brToClpb r ^ ", 0).\n"
              val idxBr = ListPair.zip (List.tabulate (List.length brSolved, fn i => i + 1), brSolved)
              val plText =
                ":- use_module(library(clpb)).\n"
                ^ String.concat (List.map mkClpbGoal idxBr)
                ^ "run_all(N) :- (N > " ^ Int.toString (List.length brSolved)
                ^ " -> writeln('OK_CLPB') ; (chk(N) -> N1 is N + 1, run_all(N1) ; write('FAIL_CLPB '), writeln(N))).\n"
                ^ "main :- run_all(1), halt.\n"
              val plPath = joinPath (dir, "br_clpb.pl")
              val () = writeTextFile (plPath, plText)
              val (rcPl, outPl, errPl) =
                runShellCapture (dir, "clpb", "/usr/bin/swipl -q -s " ^ shQuote plPath ^ " -g main")
              val clpbOk = rcPl = 0 andalso trim outPl = "OK_CLPB"

              (* 2. Z3 SMT-LIB2 check on all 8 Boolean ring unifiers *)
              val z3Ok =
                List.all
                  (fn (lbl, l, r, _, mguOpt, _) =>
                     case mguOpt of
                       SOME mgu =>
                         let
                           val lSub = Term.applySubst (mgu, l)
                           val rSub = Term.applySubst (mgu, r)
                           val vs = dedupStr ("pa" :: "pb" :: collectBrVars lSub @ collectBrVars rSub)
                           val decls = List.map (fn vn => "(declare-const " ^ vn ^ " Bool)") vs
                           val smt =
                             String.concatWith "\n"
                               (decls @ ["(assert (not (= " ^ brToSmt lSub ^ " " ^ brToSmt rSub ^ ")))", "(check-sat)"])
                             ^ "\n"
                         in
                           runZ3Check (dir, "br_" ^ lbl, smt) = "unsat"
                         end
                     | NONE =>
                         let
                           val vs = dedupStr ("pa" :: "pb" :: collectBrVars l @ collectBrVars r)
                           val decls = List.map (fn vn => "(declare-const " ^ vn ^ " Bool)") vs
                           val smt =
                             String.concatWith "\n"
                               (decls @ ["(assert (= " ^ brToSmt l ^ " " ^ brToSmt r ^ "))", "(check-sat)"])
                             ^ "\n"
                         in
                           runZ3Check (dir, "br_" ^ lbl, smt) = "unsat"
                         end)
                  brSolved
            in
              (clpbOk andalso z3Ok,
               "SWI-Prolog clpb(8/8)=" ^ (if clpbOk then "OK" else "FAIL:" ^ firstLine (outPl ^ " " ^ errPl))
               ^ ", Z3 BooleanRing(8/8)=" ^ (if z3Ok then "OK" else "FAIL"))
            end)
      in
        finishCase (c, "unify-e-and-ho-verifiers", offlineOk, offlineNote,
          [("swipl", #swipl (#oracles c)), ("z3", #z3 (#oracles c))], runLive)
      end
      handle ex => recordFail (c, "unify-e-and-ho-verifiers", "exception: " ^ General.exnMessage ex)

  (* ---- Case 3: sat-cdcl-dpll-bdd-vs-sympy-clpb ---- *)

  fun mkPhpCnf (pigeons : int, holes : int) : Sat.cnf =
    let
      fun v (p, h) = p * holes + h + 1
      val al =
        List.tabulate (pigeons, fn p =>
          Vector.fromList (List.tabulate (holes, fn h => v (p, h))))
      val am =
        List.concat
          (List.tabulate (holes, fn h =>
            List.concat
              (List.tabulate (pigeons, fn p1 =>
                List.tabulate (pigeons - p1 - 1, fn d =>
                  Vector.fromList [~(v (p1, h)), ~(v (p1 + 1 + d, h))])))))
    in
      {numVars = pigeons * holes, clauses = Vector.fromList (al @ am)}
    end

  fun mkQueensCnf (n : int) : Sat.cnf =
    let
      fun qv (r, col) = (r - 1) * n + col
      fun amo [] = []
        | amo (x :: xs) = List.map (fn y => Vector.fromList [~x, ~y]) xs @ amo xs
      val rows =
        List.concat (List.tabulate (n, fn r0 =>
          let val vs = List.tabulate (n, fn c0 => qv (r0 + 1, c0 + 1))
          in Vector.fromList vs :: amo vs end))
      val cols =
        List.concat (List.tabulate (n, fn c0 =>
          amo (List.tabulate (n, fn r0 => qv (r0 + 1, c0 + 1)))))
      val d1 =
        List.concat (List.tabulate (2 * n - 1, fn dIdx =>
          let
            val d = dIdx - (n - 1)
            val vs =
              List.mapPartial
                (fn r0 => let val r = r0 + 1 val col = r - d in if col >= 1 andalso col <= n then SOME (qv (r, col)) else NONE end)
                (List.tabulate (n, fn x => x))
          in amo vs end))
      val d2 =
        List.concat (List.tabulate (2 * n - 1, fn sIdx =>
          let
            val s = sIdx + 2
            val vs =
              List.mapPartial
                (fn r0 => let val r = r0 + 1 val col = s - r in if col >= 1 andalso col <= n then SOME (qv (r, col)) else NONE end)
                (List.tabulate (n, fn x => x))
          in amo vs end))
    in
      {numVars = n * n, clauses = Vector.fromList (rows @ cols @ d1 @ d2)}
    end

  fun mkRand3Sat (seed : Word64.word, nv : int, nc : int) : Sat.cnf =
    let
      fun go (0, acc, _) = {numVars = nv, clauses = Vector.fromList acc}
        | go (k, acc, g) =
            let
              fun lit r =
                let val (v, r1) = Random.int (1, nv) r
                    val (pos, r2) = Random.bool r1
                in (if pos then v else ~v, r2) end
              val (l1, g1) = lit g
              val (l2, g2) = lit g1
              val (l3, g3) = lit g2
            in
              go (k - 1, Vector.fromList [l1, l2, l3] :: acc, g3)
            end
    in
      go (nc, [], Random.fromSeed seed)
    end

  fun cnfToBddNode (mgr : Sat.bdd_mgr, cnf : Sat.cnf) : Sat.bdd_node =
    let
      fun litN l = if l > 0 then Sat.bddVar (mgr, l) else Sat.bddNot (mgr, Sat.bddVar (mgr, ~l))
      fun clN cl = Vector.foldl (fn (l, acc) => Sat.bddApply (mgr, Sat.BddOr, acc, litN l)) (Sat.bddFalse mgr) cl
    in
      Vector.foldl (fn (cl, acc) => Sat.bddApply (mgr, Sat.BddAnd, acc, clN cl)) (Sat.bddTrue mgr) (#clauses cnf)
    end

  fun cnfToSmt2 (cnf : Sat.cnf) : string =
    let
      val decls = List.tabulate (#numVars cnf, fn i => "(declare-const x" ^ Int.toString (i + 1) ^ " Bool)")
      fun litS l = if l > 0 then "x" ^ Int.toString l else "(not x" ^ Int.toString (~l) ^ ")"
      fun clS cl =
        let val ls = Vector.foldr (fn (l, a) => litS l :: a) [] cl
        in
          case ls of
            [] => "(assert false)"
          | [s] => "(assert " ^ s ^ ")"
          | _ => "(assert (or " ^ String.concatWith " " ls ^ "))"
        end
      val asserts = Vector.foldr (fn (cl, a) => clS cl :: a) [] (#clauses cnf)
    in
      String.concatWith "\n" (decls @ asserts @ ["(check-sat)"]) ^ "\n"
    end

  fun case3SatCdclDpllBddVsSympyClpb (c : ctx) : unit =
    if not (wantCheck (c, "sat-cdcl-dpll-bdd-vs-sympy-clpb")) then ()
    else
      let
        (* Build Tseitin CNF instances *)
        val pfSign = #sign Theories.propFull
        val pfEnc = #encoding Theories.propFull
        val pfOpts : Mixfix.parse_options = {
          maxInputBytes = 65536, maxTokens = 8192, maxChartItems = 200000,
          defaultSort = SOME (#propSort pfEnc), varEnv = []
        }
        val (tautNegCnf, _) =
          Sat.tseitinFromTerm (pfEnc, Mixfix.parseTermExn pfOpts (pfSign, "~ (((p -> q) -> p) -> p)"))
        val (deMorganNegCnf, _) =
          Sat.tseitinFromTerm (pfEnc, Mixfix.parseTermExn pfOpts (pfSign, "~ ((~ (p /\\ q)) <-> (~ p \\/ ~ q))"))
        val (satFormCnf, _) =
          Sat.tseitinFromTerm (pfEnc, Mixfix.parseTermExn pfOpts (pfSign, "(p -> q) /\\ (q -> r) /\\ ~ (p /\\ r)"))

        val instances : (string * Sat.cnf * bool) list = [
          ("rand3sat_1", mkRand3Sat (0w101, 6, 18), true),
          ("rand3sat_2", mkRand3Sat (0w102, 6, 30), true),
          ("rand3sat_3", mkRand3Sat (0w103, 6, 34), true),
          ("rand3sat_4", mkRand3Sat (0w104, 7, 25), true),
          ("rand3sat_5", mkRand3Sat (0w105, 7, 36), true),
          ("rand3sat_6", mkRand3Sat (0w106, 8, 28), true),
          ("rand3sat_7", mkRand3Sat (0w107, 8, 42), true),
          ("rand3sat_8", mkRand3Sat (0w108, 9, 32), true),
          ("rand3sat_9", mkRand3Sat (0w109, 10, 42), false),
          ("rand3sat_10", mkRand3Sat (0w110, 10, 52), false),
          ("php_3_2", mkPhpCnf (3, 2), true),
          ("php_3_3", mkPhpCnf (3, 3), true),
          ("php_4_3", mkPhpCnf (4, 3), false),
          ("queens_3", mkQueensCnf 3, true),
          ("queens_4", mkQueensCnf 4, false),
          ("tseitin_peirce_neg", tautNegCnf, true),
          ("tseitin_demorgan_neg", deMorganNegCnf, true),
          ("tseitin_sat_chain", satFormCnf, true)
        ]

        val evaluated =
          List.map
            (fn (nm, cnf, smallForCount) =>
               let
                 val rtCnf = Sat.parseDimacs (Sat.toDimacs cnf)
                 val (cdclSat, cdclOk) =
                   case Sat.solveCdcl Sat.defaultBudget rtCnf of
                     Sat.CdclSat m => (true, Sat.verifyModel (rtCnf, m))
                   | Sat.CdclUnsat pf => (false, Sat.verifyRupProof (rtCnf, pf))
                   | Sat.CdclUnknown _ => (false, false)
                 val (dpllSat, dpllOk) =
                   case Sat.solveDpll Sat.defaultBudget rtCnf of
                     Sat.DpllSat m => (true, Sat.verifyModel (rtCnf, m))
                   | Sat.DpllUnsat pf => (false, Sat.verifyDpllProof (rtCnf, pf))
                   | Sat.DpllUnknown _ => (false, false)
                 val (bddOk, bddCntOpt) =
                   if #numVars rtCnf <= 12 then
                     let
                       val mgr = Sat.newBddMgr {maxNodes = 16384}
                       val node = cnfToBddNode (mgr, rtCnf)
                       val cnt = Sat.bddSatCount (mgr, node, #numVars rtCnf)
                       val bSat = IntInf.> (cnt, IntInf.fromInt 0)
                     in
                       (bSat = cdclSat, SOME cnt)
                     end
                   else (true, NONE)
               in
                 (nm, rtCnf, smallForCount, cdclSat, bddCntOpt,
                  cdclOk andalso dpllOk andalso bddOk andalso cdclSat = dpllSat)
               end)
            instances

        val offlineOk = List.all #6 evaluated
        val nInst = List.length instances
        val nSat = List.length (List.filter #4 evaluated)
        val nUnsat = nInst - nSat
        val offlineNote =
          Int.toString nInst ^ " SAT instances (" ^ Int.toString nSat ^ " SAT, "
          ^ Int.toString nUnsat ^ " UNSAT): CDCL+RUP==DPLL==ROBDD==DIMACS"

        fun runLive () =
          withTempDir "logicconf-case3" (fn dir =>
            let
              (* 1. MiniSat on all 18 instances *)
              val msOk =
                List.all
                  (fn (nm, cnf, _, runeSat, _, _) =>
                     runMiniSatCheck (dir, nm, cnf) = (if runeSat then "sat" else "unsat"))
                  evaluated

              (* 2. Z3 on all 18 instances *)
              val z3Ok =
                List.all
                  (fn (nm, cnf, _, runeSat, _, _) =>
                     runZ3Check (dir, "sat_" ^ nm, cnfToSmt2 cnf) = (if runeSat then "sat" else "unsat"))
                  evaluated

              (* 3. Python SymPy satisfiable on all small instances *)
              val smallInsts = List.filter #3 evaluated
              fun cnfToPyClauses (cnf : Sat.cnf) : string =
                "[" ^ String.concatWith ","
                  (Vector.foldr
                     (fn (cl, acc) =>
                        ("[" ^ String.concatWith "," (Vector.foldr (fn (l, a) => intToAscii l :: a) [] cl) ^ "]") :: acc)
                     [] (#clauses cnf)) ^ "]"
              val pyRows =
                String.concatWith ",\n  "
                  (List.map
                     (fn (nm, cnf, _, runeSat, _, _) =>
                        "('" ^ nm ^ "', " ^ Int.toString (#numVars cnf) ^ ", "
                        ^ cnfToPyClauses cnf ^ ", " ^ (if runeSat then "True" else "False") ^ ")")
                     smallInsts)
              val pyScript = String.concatWith "\n" [
                "import sys",
                "from sympy import symbols, Or, And, Not",
                "from sympy.logic.inference import satisfiable",
                "cases = [",
                "  " ^ pyRows,
                "]",
                "for nm, nv, cls, exp in cases:",
                "  vs = {i: symbols(f'x{i}') for i in range(1, nv + 1)}",
                "  exprs = []",
                "  for cl in cls:",
                "    lits = [vs[l] if l > 0 else Not(vs[-l]) for l in cl]",
                "    exprs.append(Or(*lits) if lits else False)",
                "  res = satisfiable(And(*exprs))",
                "  got = (res is not False)",
                "  if got != exp:",
                "    print(f'FAIL_SYMPY {nm} got={got} exp={exp}')",
                "    sys.exit(1)",
                "print('OK_SYMPY')"
              ] ^ "\n"
              val pyPath = joinPath (dir, "sat_sympy.py")
              val () = writeTextFile (pyPath, pyScript)
              val (rcPy, outPy, errPy) =
                runShellCapture (dir, "sat_sympy", "/usr/bin/python3 " ^ shQuote pyPath)
              val sympyOk = rcPy = 0 andalso trim outPy = "OK_SYMPY"

              (* 4. SWI-Prolog library(clpb) sat/1 + sat_count/2 == Sat.bddSatCount on <= 9-var instances *)
              val clpbInsts = List.filter (fn (_, cnf, sm, _, _, _) => sm andalso #numVars cnf <= 9) evaluated
              fun cnfToClpbExpr (cnf : Sat.cnf) : string =
                let
                  fun litE l = if l > 0 then "X" ^ Int.toString l else "~X" ^ Int.toString (~l)
                  fun clE cl =
                    let val ls = Vector.foldr (fn (l, a) => litE l :: a) [] cl
                    in "(" ^ String.concatWith " + " ls ^ ")" end
                  val cs = Vector.foldr (fn (cl, a) => clE cl :: a) [] (#clauses cnf)
                in
                  String.concatWith " * " cs
                end
              fun mkClpbClause (idx, (_, cnf, _, runeSat, bddCntOpt, _)) =
                let
                  val expr = cnfToClpbExpr cnf
                  val varList = "[" ^ String.concatWith "," (List.tabulate (#numVars cnf, fn i => "X" ^ Int.toString (i + 1))) ^ "]"
                  val cntGoal =
                    case bddCntOpt of
                      SOME cnt =>
                        "sat_count(+(" ^ expr ^ "), C0), "
                        ^ "sat_count(" ^ varList ^ " = " ^ varList ^ ", _), "
                        ^ "sat_count(" ^ expr ^ ", C), C =:= " ^ IntInf.toString cnt
                    | NONE => (if runeSat then "sat(" ^ expr ^ ")" else "\\+ sat(" ^ expr ^ ")")
                  val _ = cntGoal
                  (* Simpler exact clpb sat_count over declared variables *)
                  val exactGoal =
                    case bddCntOpt of
                      SOME cnt =>
                        "sat_count(" ^ expr ^ ", _), "
                        ^ "Vs = " ^ varList ^ ", "
                        ^ "sat_count((+(Vs) + ~(+(Vs))) * (" ^ expr ^ "), C), C =:= " ^ IntInf.toString cnt
                    | NONE =>
                        if runeSat then "sat(" ^ expr ^ ")" else "\\+ sat(" ^ expr ^ ")"
                in
                  "chk(" ^ Int.toString idx ^ ") :- " ^ exactGoal ^ ".\n"
                end
              val idxClpb = ListPair.zip (List.tabulate (List.length clpbInsts, fn i => i + 1), clpbInsts)
              val plText =
                ":- use_module(library(clpb)).\n"
                ^ String.concat (List.map mkClpbClause idxClpb)
                ^ "run_all(N) :- (N > " ^ Int.toString (List.length clpbInsts)
                ^ " -> writeln('OK_CLPB') ; (chk(N) -> N1 is N + 1, run_all(N1) ; write('FAIL_CLPB '), writeln(N))).\n"
                ^ "main :- run_all(1), halt.\n"
              val plPath = joinPath (dir, "sat_clpb.pl")
              val () = writeTextFile (plPath, plText)
              val (rcPl, outPl, errPl) =
                runShellCapture (dir, "sat_clpb", "/usr/bin/swipl -q -s " ^ shQuote plPath ^ " -g main")
              val clpbOk = rcPl = 0 andalso trim outPl = "OK_CLPB"
            in
              (msOk andalso z3Ok andalso sympyOk andalso clpbOk,
               "MiniSat(" ^ Int.toString nInst ^ "/" ^ Int.toString nInst ^ ")=" ^ (if msOk then "OK" else "FAIL")
               ^ ", Z3(" ^ Int.toString nInst ^ "/" ^ Int.toString nInst ^ ")=" ^ (if z3Ok then "OK" else "FAIL")
               ^ ", SymPy(" ^ Int.toString (List.length smallInsts) ^ ")="
               ^ (if sympyOk then "OK" else "FAIL:" ^ firstLine (outPy ^ " " ^ errPy))
               ^ ", SWI-Prolog clpb sat_count(" ^ Int.toString (List.length clpbInsts) ^ ")="
               ^ (if clpbOk then "OK" else "FAIL:" ^ firstLine (outPl ^ " " ^ errPl)))
            end)
      in
        finishCase (c, "sat-cdcl-dpll-bdd-vs-sympy-clpb", offlineOk, offlineNote,
          [("minisat", #minisat (#oracles c)), ("z3", #z3 (#oracles c)),
           ("sympy", #sympy (#oracles c)), ("swipl", #swipl (#oracles c))], runLive)
      end
      handle ex => recordFail (c, "sat-cdcl-dpll-bdd-vs-sympy-clpb", "exception: " ^ General.exnMessage ex)

  (* ---- Case 4: groebner-rat-vs-sympy ---- *)

  fun monoToPy (m : int vector) : string =
    "(" ^ String.concatWith "," (Vector.foldr (fn (e, a) => Int.toString e :: a) [] m)
    ^ (if Vector.length m = 1 then ",)" else ")")

  fun ratPolyToPy (p : RatGroebner.poly) : string =
    "[" ^ String.concatWith ","
      (List.map (fn (coeff, m) => "('" ^ RatField.toString coeff ^ "'," ^ monoToPy m ^ ")")
                (RatGroebner.toTerms p)) ^ "]"

  fun ratBasisToPy (ps : RatGroebner.poly list) : string =
    "[" ^ String.concatWith "," (List.map ratPolyToPy ps) ^ "]"

  fun verifyReducedRatBasis (basis : RatGroebner.poly list) : bool =
    let
      fun monoDiv (a : int vector, b : int vector) =
        let
          val n = Vector.length a
          fun go i = if i >= n then true else Vector.sub (a, i) <= Vector.sub (b, i) andalso go (i + 1)
        in n = Vector.length b andalso go 0 end
      val allMonic =
        List.all (fn g => case RatGroebner.leadingTerm g of SOME (lc, _) => lc = RatField.one | NONE => false) basis
      val idx = ListPair.zip (List.tabulate (List.length basis, fn i => i), basis)
      val interRed =
        List.all (fn (i, gi) =>
          List.all (fn (j, gj) =>
            if i = j then true
            else case RatGroebner.leadingTerm gj of
              NONE => false
            | SOME (_, lmJ) => List.all (fn (_, m) => not (monoDiv (lmJ, m))) (RatGroebner.toTerms gi)) idx) idx
      val spZero =
        List.all (fn (i, gi) =>
          List.all (fn (j, gj) =>
            if j <= i then true
            else
              let val cert = RatGroebner.divmodWithCofactors (RatGroebner.sPolynomial (gi, gj), basis)
              in RatGroebner.verifyCofactorCert cert andalso RatGroebner.isZeroPoly (#remainder cert) end) idx) idx
    in
      allMonic andalso interRed andalso spZero
    end

  fun case4GroebnerRatVsSympy (c : ctx) : unit =
    if not (wantCheck (c, "groebner-rat-vs-sympy")) then ()
    else
      let
        fun rat (n, d) = RatField.divF (RatField.fromInt (IntInf.fromInt n), RatField.fromInt (IntInf.fromInt d))
        fun ratI n = RatField.fromInt (IntInf.fromInt n)
        fun mkM xs = Vector.fromList xs
        fun mkR (vs, ord) : RatGroebner.ring = {vars = Vector.fromList vs, order = ord}
        fun ordStr RatGroebner.Lex = "lex"
          | ordStr RatGroebner.GrLex = "grlex"
          | ordStr RatGroebner.GrevLex = "grevlex"
          | ordStr _ = "grevlex"

        fun makeTwisted ord =
          let val r = mkR (["x", "y", "z"], ord)
          in (r, [RatGroebner.fromTerms (r, [(ratI 1, mkM [0, 1, 0]), (ratI (~1), mkM [2, 0, 0])]),
                  RatGroebner.fromTerms (r, [(ratI 1, mkM [0, 0, 1]), (ratI (~1), mkM [3, 0, 0])])]) end
        fun makeCircleHyp ord =
          let val r = mkR (["x", "y"], ord)
          in (r, [RatGroebner.fromTerms (r, [(ratI 1, mkM [2, 0]), (ratI 1, mkM [0, 2]), (ratI (~1), mkM [0, 0])]),
                  RatGroebner.fromTerms (r, [(ratI 1, mkM [1, 1]), (rat (~1, 2), mkM [0, 0])])]) end
        fun makeKatsura3 ord =
          let val r = mkR (["x", "y", "z"], ord)
          in (r, [RatGroebner.fromTerms (r, [(ratI 1, mkM [1, 0, 0]), (ratI 2, mkM [0, 1, 0]),
                                             (ratI 2, mkM [0, 0, 1]), (ratI (~1), mkM [0, 0, 0])]),
                  RatGroebner.fromTerms (r, [(ratI 1, mkM [2, 0, 0]), (ratI 2, mkM [0, 2, 0]),
                                             (ratI 2, mkM [0, 0, 2]), (ratI (~1), mkM [1, 0, 0])]),
                  RatGroebner.fromTerms (r, [(ratI 2, mkM [1, 1, 0]), (ratI 2, mkM [0, 1, 1]),
                                             (ratI (~1), mkM [0, 1, 0])])]) end
        fun makeCyclic4 ord =
          let val r = mkR (["x", "y", "z", "w"], ord)
          in (r, [RatGroebner.fromTerms (r, [(ratI 1, mkM [1, 0, 0, 0]), (ratI 1, mkM [0, 1, 0, 0]),
                                             (ratI 1, mkM [0, 0, 1, 0]), (ratI 1, mkM [0, 0, 0, 1])]),
                  RatGroebner.fromTerms (r, [(ratI 1, mkM [1, 1, 0, 0]), (ratI 1, mkM [0, 1, 1, 0]),
                                             (ratI 1, mkM [0, 0, 1, 1]), (ratI 1, mkM [1, 0, 0, 1])]),
                  RatGroebner.fromTerms (r, [(ratI 1, mkM [1, 1, 1, 0]), (ratI 1, mkM [0, 1, 1, 1]),
                                             (ratI 1, mkM [1, 0, 1, 1]), (ratI 1, mkM [1, 1, 0, 1])]),
                  RatGroebner.fromTerms (r, [(ratI 1, mkM [1, 1, 1, 1]), (ratI (~1), mkM [0, 0, 0, 0])])]) end
        (* Circle implicitization elimination ideal (Lex t > x > y) *)
        val rCirc = mkR (["t", "x", "y"], RatGroebner.Lex)
        val circGens = [
          RatGroebner.fromTerms (rCirc, [(ratI 1, mkM [2, 1, 0]), (ratI 1, mkM [0, 1, 0]),
                                         (ratI 1, mkM [2, 0, 0]), (ratI (~1), mkM [0, 0, 0])]),
          RatGroebner.fromTerms (rCirc, [(ratI 1, mkM [2, 0, 1]), (ratI 1, mkM [0, 0, 1]),
                                         (ratI (~2), mkM [1, 0, 0])])
        ]

        val problems : (string * RatGroebner.ring * RatGroebner.poly list) list = [
          ("twisted_lex", #1 (makeTwisted RatGroebner.Lex), #2 (makeTwisted RatGroebner.Lex)),
          ("twisted_grlex", #1 (makeTwisted RatGroebner.GrLex), #2 (makeTwisted RatGroebner.GrLex)),
          ("twisted_grevlex", #1 (makeTwisted RatGroebner.GrevLex), #2 (makeTwisted RatGroebner.GrevLex)),
          ("circle_hyp_lex", #1 (makeCircleHyp RatGroebner.Lex), #2 (makeCircleHyp RatGroebner.Lex)),
          ("circle_hyp_grlex", #1 (makeCircleHyp RatGroebner.GrLex), #2 (makeCircleHyp RatGroebner.GrLex)),
          ("circle_hyp_grevlex", #1 (makeCircleHyp RatGroebner.GrevLex), #2 (makeCircleHyp RatGroebner.GrevLex)),
          ("katsura3_grevlex", #1 (makeKatsura3 RatGroebner.GrevLex), #2 (makeKatsura3 RatGroebner.GrevLex)),
          ("katsura3_grlex", #1 (makeKatsura3 RatGroebner.GrLex), #2 (makeKatsura3 RatGroebner.GrLex)),
          ("cyclic4_grevlex", #1 (makeCyclic4 RatGroebner.GrevLex), #2 (makeCyclic4 RatGroebner.GrevLex)),
          ("circle_param_lex", rCirc, circGens)
        ]

        val solved =
          List.map
            (fn (nm, r, gens) =>
               case RatGroebner.groebnerBasis RatGroebner.defaultBudget (r, gens) of
                 RatGroebner.ReducedBasis {basis, ...} =>
                   let
                     val invOk = verifyReducedRatBasis basis
                     val certOk =
                       List.all
                         (fn g =>
                            let val cert = RatGroebner.divmodWithCofactors (g, basis)
                            in RatGroebner.verifyCofactorCert cert andalso RatGroebner.isZeroPoly (#remainder cert) end)
                         gens
                   in
                     (nm, r, gens, basis, invOk andalso certOk)
                   end
               | RatGroebner.BasisBudgetExhausted _ => (nm, r, gens, [], false))
            problems

        (* Elimination ideal check on circle parameterization *)
        val elimOk =
          case RatGroebner.eliminationIdeal RatGroebner.defaultBudget (rCirc, 1, circGens) of
            RatGroebner.ReducedBasis {basis = [b], ...} =>
              RatGroebner.equalPoly (b,
                RatGroebner.fromTerms (rCirc, [(ratI 1, mkM [0, 2, 0]), (ratI 1, mkM [0, 0, 2]), (ratI (~1), mkM [0, 0, 0])]))
          | _ => false

        val offlineOk = List.all #5 solved andalso elimOk
        val offlineNote = Int.toString (List.length problems) ^ " Q reduced GBs + circle elimination + cofactor certs"

        fun runLive () =
          withTempDir "logicconf-case4" (fn dir =>
            let
              val pyRows =
                String.concatWith ",\n  "
                  (List.map
                     (fn (nm, r, gens, basis, _) =>
                        let
                          val vs = "[" ^ String.concatWith "," (Vector.foldr (fn (v, a) => ("'" ^ v ^ "'") :: a) [] (#vars r)) ^ "]"
                        in
                          "('" ^ nm ^ "', " ^ vs ^ ", '" ^ ordStr (#order r) ^ "', "
                          ^ ratBasisToPy gens ^ ", " ^ ratBasisToPy basis ^ ")"
                        end)
                     solved)
              val pyScript = String.concatWith "\n" [
                "import sys",
                "from fractions import Fraction",
                "from sympy import symbols, Poly, groebner, QQ, Rational",
                "cases = [",
                "  " ^ pyRows,
                "]",
                "def build_expr(vs, terms):",
                "  e = 0",
                "  for c_str, exps in terms:",
                "    c = Rational(c_str)",
                "    m = c",
                "    for v, k in zip(vs, exps):",
                "      if k: m = m * (v ** k)",
                "    e += m",
                "  return e",
                "def poly_sig(p, vs, order):",
                "  poly = Poly(p, *vs, domain=QQ)",
                "  terms = []",
                "  for mon, coeff in poly.terms(order=order):",
                "    f = Fraction(int(coeff.numerator), int(coeff.denominator))",
                "    terms.append((f, tuple(int(x) for x in mon)))",
                "  return terms",
                "for nm, vnames, order, gens_t, rune_b in cases:",
                "  vs = symbols(' '.join(vnames))",
                "  if not isinstance(vs, tuple): vs = (vs,)",
                "  gens = [build_expr(vs, g) for g in gens_t]",
                "  gb = groebner(gens, *vs, domain=QQ, order=order)",
                "  sympy_sigs = sorted([poly_sig(p, vs, order) for p in gb.polys])",
                "  rune_sigs = sorted([[(Fraction(c), m) for c, m in p] for p in rune_b])",
                "  if sympy_sigs != rune_sigs:",
                "    print(f'FAIL_SYMPY_Q {nm}\\n  sympy={sympy_sigs}\\n  rune ={rune_sigs}')",
                "    sys.exit(1)",
                "print('OK_SYMPY_Q')"
              ] ^ "\n"
              val pyPath = joinPath (dir, "gb_rat.py")
              val () = writeTextFile (pyPath, pyScript)
              val (rc, out, err) = runShellCapture (dir, "gb_rat", "/usr/bin/python3 " ^ shQuote pyPath)
              val ok = rc = 0 andalso trim out = "OK_SYMPY_Q"
            in
              (ok,
               "SymPy groebner(domain=QQ) bit-for-bit(" ^ Int.toString (List.length problems) ^ "/"
               ^ Int.toString (List.length problems) ^ ")="
               ^ (if ok then "OK" else "FAIL:" ^ firstLine (out ^ " " ^ err)))
            end)
      in
        finishCase (c, "groebner-rat-vs-sympy", offlineOk, offlineNote,
          [("sympy", #sympy (#oracles c))], runLive)
      end
      handle ex => recordFail (c, "groebner-rat-vs-sympy", "exception: " ^ General.exnMessage ex)

  (* ---- Case 5: groebner-gfp-and-gf2-vs-sympy ---- *)

  fun case5GroebnerGfpAndGf2VsSympy (c : ctx) : unit =
    if not (wantCheck (c, "groebner-gfp-and-gf2-vs-sympy")) then ()
    else
      let
        fun mkM xs = Vector.fromList xs
        fun f5 n = LogicConfGF5.fromInt (IntInf.fromInt n)
        fun f17 n = LogicConfGF17.fromInt (IntInf.fromInt n)
        fun f101 n = LogicConfGF101.fromInt (IntInf.fromInt n)
        fun f2 n = Gf2Field.fromInt (IntInf.fromInt n)

        fun g5PolyPy p =
          "[" ^ String.concatWith "," (List.map (fn (cf, m) => "(" ^ LogicConfGF5.toString cf ^ "," ^ monoToPy m ^ ")") (LogicConfG5.toTerms p)) ^ "]"
        fun g17PolyPy p =
          "[" ^ String.concatWith "," (List.map (fn (cf, m) => "(" ^ LogicConfGF17.toString cf ^ "," ^ monoToPy m ^ ")") (LogicConfG17.toTerms p)) ^ "]"
        fun g101PolyPy p =
          "[" ^ String.concatWith "," (List.map (fn (cf, m) => "(" ^ LogicConfGF101.toString cf ^ "," ^ monoToPy m ^ ")") (LogicConfG101.toTerms p)) ^ "]"
        fun gf2PolyPy p =
          "[" ^ String.concatWith "," (List.map (fn (cf, m) => "(" ^ Gf2Field.toString cf ^ "," ^ monoToPy m ^ ")") (Gf2Groebner.toTerms p)) ^ "]"

        (* 1. Cyclic-3 over GF(5) GrevLex *)
        val rC3_5 : LogicConfG5.ring = {vars = Vector.fromList ["x", "y", "z"], order = LogicConfG5.GrevLex}
        val gC3_5 = [
          LogicConfG5.fromTerms (rC3_5, [(f5 1, mkM [1,0,0]), (f5 1, mkM [0,1,0]), (f5 1, mkM [0,0,1])]),
          LogicConfG5.fromTerms (rC3_5, [(f5 1, mkM [1,1,0]), (f5 1, mkM [0,1,1]), (f5 1, mkM [1,0,1])]),
          LogicConfG5.fromTerms (rC3_5, [(f5 1, mkM [1,1,1]), (f5 (~1), mkM [0,0,0])])
        ]
        val bC3_5 =
          case LogicConfG5.groebnerBasis LogicConfG5.defaultBudget (rC3_5, gC3_5) of
            LogicConfG5.ReducedBasis {basis, ...} => SOME basis | _ => NONE

        (* 2. Twisted cubic over GF(5) Lex *)
        val rTc_5 : LogicConfG5.ring = {vars = Vector.fromList ["x", "y", "z"], order = LogicConfG5.Lex}
        val gTc_5 = [
          LogicConfG5.fromTerms (rTc_5, [(f5 1, mkM [0,1,0]), (f5 (~1), mkM [2,0,0])]),
          LogicConfG5.fromTerms (rTc_5, [(f5 1, mkM [0,0,1]), (f5 (~1), mkM [3,0,0])])
        ]
        val bTc_5 =
          case LogicConfG5.groebnerBasis LogicConfG5.defaultBudget (rTc_5, gTc_5) of
            LogicConfG5.ReducedBasis {basis, ...} => SOME basis | _ => NONE

        (* 3. Katsura-3 over GF(17) GrevLex *)
        val rK3_17 : LogicConfG17.ring = {vars = Vector.fromList ["x", "y", "z"], order = LogicConfG17.GrevLex}
        val gK3_17 = [
          LogicConfG17.fromTerms (rK3_17, [(f17 1, mkM [1,0,0]), (f17 2, mkM [0,1,0]), (f17 2, mkM [0,0,1]), (f17 (~1), mkM [0,0,0])]),
          LogicConfG17.fromTerms (rK3_17, [(f17 1, mkM [2,0,0]), (f17 2, mkM [0,2,0]), (f17 2, mkM [0,0,2]), (f17 (~1), mkM [1,0,0])]),
          LogicConfG17.fromTerms (rK3_17, [(f17 2, mkM [1,1,0]), (f17 2, mkM [0,1,1]), (f17 (~1), mkM [0,1,0])])
        ]
        val bK3_17 =
          case LogicConfG17.groebnerBasis LogicConfG17.defaultBudget (rK3_17, gK3_17) of
            LogicConfG17.ReducedBasis {basis, ...} => SOME basis | _ => NONE

        (* 4. Cyclic-4 over GF(101) GrevLex *)
        val rC4_101 : LogicConfG101.ring = {vars = Vector.fromList ["x", "y", "z", "w"], order = LogicConfG101.GrevLex}
        val gC4_101 = [
          LogicConfG101.fromTerms (rC4_101, [(f101 1, mkM [1,0,0,0]), (f101 1, mkM [0,1,0,0]), (f101 1, mkM [0,0,1,0]), (f101 1, mkM [0,0,0,1])]),
          LogicConfG101.fromTerms (rC4_101, [(f101 1, mkM [1,1,0,0]), (f101 1, mkM [0,1,1,0]), (f101 1, mkM [0,0,1,1]), (f101 1, mkM [1,0,0,1])]),
          LogicConfG101.fromTerms (rC4_101, [(f101 1, mkM [1,1,1,0]), (f101 1, mkM [0,1,1,1]), (f101 1, mkM [1,0,1,1]), (f101 1, mkM [1,1,0,1])]),
          LogicConfG101.fromTerms (rC4_101, [(f101 1, mkM [1,1,1,1]), (f101 (~1), mkM [0,0,0,0])])
        ]
        val bC4_101 =
          case LogicConfG101.groebnerBasis LogicConfG101.defaultBudget (rC4_101, gC4_101) of
            LogicConfG101.ReducedBasis {basis, ...} => SOME basis | _ => NONE

        (* 5. GF(2) reduced basis + elimination ideal *)
        val rGf2 : Gf2Groebner.ring = {vars = Vector.fromList ["x", "y", "z"], order = Gf2Groebner.Lex}
        val gGf2 = [
          Gf2Groebner.fromTerms (rGf2, [(f2 1, mkM [2,0,0]), (f2 1, mkM [1,0,0])]),
          Gf2Groebner.fromTerms (rGf2, [(f2 1, mkM [0,2,0]), (f2 1, mkM [0,1,0])]),
          Gf2Groebner.fromTerms (rGf2, [(f2 1, mkM [0,0,2]), (f2 1, mkM [0,0,1])]),
          Gf2Groebner.fromTerms (rGf2, [(f2 1, mkM [1,0,0]), (f2 1, mkM [0,1,0]), (f2 1, mkM [0,0,1]), (f2 1, mkM [0,0,0])]),
          Gf2Groebner.fromTerms (rGf2, [(f2 1, mkM [1,1,0]), (f2 1, mkM [0,0,1])])
        ]
        val bGf2 =
          case Gf2Groebner.groebnerBasis Gf2Groebner.defaultBudget (rGf2, gGf2) of
            Gf2Groebner.ReducedBasis {basis, ...} => SOME basis | _ => NONE

        (* 6. F2 Boolean-ring SAT equivalence vs Sat.solveCdcl *)
        fun cnfSatGf2 (cnf : Sat.cnf) : bool * bool =
          let
            val nv = #numVars cnf
            val r : Gf2Groebner.ring = {
              vars = Vector.tabulate (nv, fn i => "x" ^ Int.toString (i + 1)),
              order = Gf2Groebner.GrevLex
            }
            val oneP = Gf2Groebner.constPoly (r, Gf2Field.one)
            val fp = List.tabulate (nv, fn i =>
              let val xi = Gf2Groebner.varPoly (r, i)
              in Gf2Groebner.addPoly (Gf2Groebner.mulPoly (xi, xi), xi) end)
            fun litF l =
              if l > 0 then Gf2Groebner.addPoly (Gf2Groebner.varPoly (r, l - 1), oneP)
              else Gf2Groebner.varPoly (r, (~l) - 1)
            val cp = List.tabulate (Vector.length (#clauses cnf), fn i =>
              Vector.foldl (fn (l, acc) => Gf2Groebner.mulPoly (acc, litF l)) oneP (Vector.sub (#clauses cnf, i)))
            val gens = fp @ cp
          in
            case Gf2Groebner.groebnerBasis Gf2Groebner.defaultBudget (r, gens) of
              Gf2Groebner.ReducedBasis {basis, ...} =>
                let
                  val isU = (case basis of [b] => Gf2Groebner.equalPoly (b, oneP) | _ => false)
                  val certOk =
                    if isU then
                      case Gf2Groebner.idealMembership Gf2Groebner.defaultBudget (r, gens, oneP) of
                        (true, SOME ct) => Gf2Groebner.verifyCofactorCert ct andalso Gf2Groebner.isZeroPoly (#remainder ct)
                      | _ => false
                    else true
                in (not isU, certOk) end
            | _ => (false, false)
          end

        val f2SatCnfs : (string * Sat.cnf) list = [
          ("f2_php32", mkPhpCnf (3, 2)),
          ("f2_r1", mkRand3Sat (0w501, 4, 8)),
          ("f2_r2", mkRand3Sat (0w502, 4, 18)),
          ("f2_r3", mkRand3Sat (0w503, 5, 12)),
          ("f2_r4", mkRand3Sat (0w504, 5, 24)),
          ("f2_r5", mkRand3Sat (0w505, 4, 14))
        ]
        val f2SatChecked =
          List.map
            (fn (nm, cnf) =>
               let
                 val (gSat, cOk) = cnfSatGf2 cnf
                 val cdclSat =
                   case Sat.solveCdcl Sat.defaultBudget cnf of
                     Sat.CdclSat m => Sat.verifyModel (cnf, m)
                   | Sat.CdclUnsat pf => if Sat.verifyRupProof (cnf, pf) then false else not gSat
                   | Sat.CdclUnknown _ => not gSat
               in (nm, cnf, gSat, cOk andalso gSat = cdclSat) end)
            f2SatCnfs

        val offlineOk =
          Option.isSome bC3_5 andalso Option.isSome bTc_5 andalso Option.isSome bK3_17
          andalso Option.isSome bC4_101 andalso Option.isSome bGf2
          andalso List.all #4 f2SatChecked
        val offlineNote = "GF(5), GF(17), GF(101), GF(2) GBs + 6 F2-SAT==CDCL checks"

        fun runLive () =
          withTempDir "logicconf-case5" (fn dir =>
            let
              fun mkList f xs = "[" ^ String.concatWith "," (List.map f xs) ^ "]"
              val pyRows = String.concatWith ",\n  " [
                "('cyclic3_gf5', 5, ['x','y','z'], 'grevlex', " ^ mkList g5PolyPy gC3_5 ^ ", " ^ mkList g5PolyPy (Option.valOf bC3_5) ^ ")",
                "('twisted_gf5', 5, ['x','y','z'], 'lex', " ^ mkList g5PolyPy gTc_5 ^ ", " ^ mkList g5PolyPy (Option.valOf bTc_5) ^ ")",
                "('katsura3_gf17', 17, ['x','y','z'], 'grevlex', " ^ mkList g17PolyPy gK3_17 ^ ", " ^ mkList g17PolyPy (Option.valOf bK3_17) ^ ")",
                "('cyclic4_gf101', 101, ['x','y','z','w'], 'grevlex', " ^ mkList g101PolyPy gC4_101 ^ ", " ^ mkList g101PolyPy (Option.valOf bC4_101) ^ ")",
                "('bool_gf2', 2, ['x','y','z'], 'lex', " ^ mkList gf2PolyPy gGf2 ^ ", " ^ mkList gf2PolyPy (Option.valOf bGf2) ^ ")"
              ]
              val pyScript = String.concatWith "\n" [
                "import sys",
                "from sympy import symbols, Poly, groebner, GF",
                "cases = [",
                "  " ^ pyRows,
                "]",
                "def build_expr(vs, terms):",
                "  e = 0",
                "  for c, exps in terms:",
                "    m = int(c)",
                "    for v, k in zip(vs, exps):",
                "      if k: m = m * (v ** k)",
                "    e += m",
                "  return e",
                "def poly_sig(p, vs, mod, order):",
                "  poly = Poly(p, *vs, domain=GF(mod, symmetric=False))",
                "  terms = [(int(coeff) % mod, tuple(int(x) for x in mon)) for mon, coeff in poly.terms(order=order)]",
                "  if terms and terms[0][0] != 1:",
                "    inv = pow(terms[0][0], -1, mod)",
                "    terms = [((c * inv) % mod, m) for c, m in terms]",
                "  return terms",
                "for nm, mod, vnames, order, gens_t, rune_b in cases:",
                "  vs = symbols(' '.join(vnames))",
                "  gens = [build_expr(vs, g) for g in gens_t]",
                "  gb = groebner(gens, *vs, modulus=mod, order=order)",
                "  sympy_sigs = sorted([poly_sig(p, vs, mod, order) for p in gb.polys])",
                "  rune_sigs = sorted([[(int(c) % mod, m) for c, m in p] for p in rune_b])",
                "  if sympy_sigs != rune_sigs:",
                "    print(f'FAIL_SYMPY_GFP {nm}\\n  sympy={sympy_sigs}\\n  rune ={rune_sigs}')",
                "    sys.exit(1)",
                "print('OK_SYMPY_GFP')"
              ] ^ "\n"
              val pyPath = joinPath (dir, "gb_gfp.py")
              val () = writeTextFile (pyPath, pyScript)
              val (rcPy, outPy, errPy) = runShellCapture (dir, "gb_gfp", "/usr/bin/python3 " ^ shQuote pyPath)
              val sympyOk = rcPy = 0 andalso trim outPy = "OK_SYMPY_GFP"
              val msOk =
                List.all (fn (nm, cnf, gSat, _) =>
                  runMiniSatCheck (dir, nm, cnf) = (if gSat then "sat" else "unsat")) f2SatChecked
            in
              (sympyOk andalso msOk,
               "SymPy groebner(modulus=2,5,17,101) bit-for-bit(5/5)="
               ^ (if sympyOk then "OK" else "FAIL:" ^ firstLine (outPy ^ " " ^ errPy))
               ^ ", MiniSat F2-SAT(6/6)=" ^ (if msOk then "OK" else "FAIL"))
            end)
      in
        finishCase (c, "groebner-gfp-and-gf2-vs-sympy", offlineOk, offlineNote,
          [("sympy", #sympy (#oracles c)), ("minisat", #minisat (#oracles c))], runLive)
      end
      handle ex => recordFail (c, "groebner-gfp-and-gf2-vs-sympy", "exception: " ^ General.exnMessage ex)

  (* ---- Case 6: completion-group-and-abelian-check ---- *)

  fun case6CompletionGroupAndAbelianCheck (c : ctx) : unit =
    if not (wantCheck (c, "completion-group-and-abelian-check")) then ()
    else
      let
        val gSign = #sign Theories.group
        val gSort = Signature.requireSort (gSign, "g")
        val gOne = Signature.requireSymbol (gSign, "1")
        val gInv = Signature.requireSymbol (gSign, "inv")
        val gMul = Signature.requireSymbol (gSign, "*")
        val gOrd = TermOrder.Lpo [gInv, gMul, gOne]
        val gAxioms = List.map #2 (#axioms Theories.group)
        val x = Term.Var (Term.mkVar ("x", gSort))
        val y = Term.Var (Term.mkVar ("y", gSort))
        val c1 = Term.mkConst gOne
        fun m (a, b) = Term.App (gMul, [a, b])
        fun iv a = Term.App (gInv, [a])

        (* Classic KB & Huet on Group axioms *)
        val classicOk =
          case Completion.classicKnuthBendix Completion.defaultBudget (gSign, gOrd, gAxioms) of
            Completion.Convergent {rules, unorientable = [], ...} =>
              List.length rules = 10
              andalso #confluent (Rewrite.checkConfluenceByNewman Rewrite.defaultBudget ({sign = gSign, rules = rules}, gOrd))
          | _ => false

        val (huetOk, huetRules) =
          case Completion.huetCompletion Completion.defaultBudget (gSign, gOrd, gAxioms) of
            Completion.Convergent {rules, unorientable = [], ...} =>
              (List.length rules = 10
               andalso #confluent (Rewrite.checkConfluenceByNewman Rewrite.defaultBudget ({sign = gSign, rules = rules}, gOrd)),
               rules)
          | _ => (false, [])

        val groupGoals = [
          (m (x, iv x), c1),
          (iv (iv x), x),
          (iv (m (x, y)), m (iv y, iv x)),
          (m (x, c1), x),
          (iv c1, c1),
          (m (m (x, y), m (iv y, iv x)), c1)
        ]
        val groupGoalsOk =
          List.all
            (fn gEq =>
               case Completion.proveEquational Completion.defaultBudget {
                      sign = gSign, order = gOrd, axioms = gAxioms, goal = gEq,
                      useOrdered = false, moduloAc = false
                    } of
                 SOME pf => Completion.verifyEqProof (gSign, huetRules, [], pf)
               | NONE => false)
            groupGoals

        (* Ordered Completion on Commutative Monoid *)
        val cmAxioms = [
          (m (c1, x), x),
          (m (m (x, y), Term.Var (Term.mkVar ("z", gSort))), m (x, m (y, Term.Var (Term.mkVar ("z", gSort))))),
          (m (x, y), m (y, x))
        ]
        val (ordOk, cmRules, cmUnor) =
          case Completion.orderedCompletion Completion.defaultBudget (gSign, gOrd, cmAxioms) of
            Completion.Convergent {rules, unorientable, ...} => (not (List.null unorientable), rules, unorientable)
          | _ => (false, [], [])
        val ordGoalOk =
          case Completion.proveEquational Completion.defaultBudget {
                 sign = gSign, order = gOrd, axioms = cmAxioms,
                 goal = (m (x, m (y, c1)), m (y, x)),
                 useOrdered = true, moduloAc = false
               } of
            SOME pf => Completion.verifyEqProof (gSign, cmRules, cmUnor, pf)
          | NONE => false

        (* Peterson-Stickel AC-Completion on Abelian Group *)
        val agSign = #sign Theories.abelianGroup
        val agSort = Signature.requireSort (agSign, "g")
        val agZero = Signature.requireSymbol (agSign, "0")
        val agNeg = Signature.requireSymbol (agSign, "-")
        val agAdd = Signature.requireSymbol (agSign, "+")
        val agOrd = TermOrder.Mpo [agNeg, agAdd, agZero]
        val agAxioms = List.map #2 (#axioms Theories.abelianGroup)
        val ax = Term.Var (Term.mkVar ("x", agSort))
        val ay = Term.Var (Term.mkVar ("y", agSort))
        val az = Term.mkConst agZero
        fun add (a, b) = Term.App (agAdd, [a, b])
        fun neg a = Term.App (agNeg, [a])

        val (psOk, psRules) =
          case Completion.petersonStickelAcCompletion Completion.defaultBudget (agSign, agOrd, agAxioms) of
            Completion.Convergent {rules, unorientable = [], ...} => (List.length rules = 5, rules)
          | _ => (false, [])
        val psGoalsOk =
          List.all
            (fn gEq =>
               case Completion.proveEquational Completion.defaultBudget {
                      sign = agSign, order = agOrd, axioms = agAxioms, goal = gEq,
                      useOrdered = false, moduloAc = true
                    } of
                 SOME pf => Completion.verifyEqProof (agSign, psRules, [], pf)
               | NONE => false)
            [(add (neg (add (ax, ay)), add (ay, ax)), az),
             (add (neg (add (ax, ay)), ay), neg ax),
             (add (add (ax, az), ay), add (ay, ax))]

        val offlineOk = classicOk andalso huetOk andalso groupGoalsOk andalso ordOk andalso ordGoalOk andalso psOk andalso psGoalsOk
        val offlineNote = "ClassicKB(10) + Huet(10,Newman) + OrderedCM + Peterson-Stickel AC(5) + verifyEqProof"

        (* Live Z3 verification of derived rules over Z/nZ and Abelian group (QF_LIA / Int) + Group S3 model check *)
        fun runLive () =
          withTempDir "logicconf-case6" (fn dir =>
            let
              (* Verify every Peterson-Stickel Abelian-group derived rule holds universally over (Int, +, -, 0) in Z3! *)
              fun agTermToInt (Term.Var v) = "v_" ^ #name v ^ "_" ^ Int.toString (#index v)
                | agTermToInt (Term.App (sym, [])) = if sym = agZero then "0" else "0"
                | agTermToInt (Term.App (sym, [a])) = if sym = agNeg then "(- " ^ agTermToInt a ^ ")" else agTermToInt a
                | agTermToInt (Term.App (sym, [a, b])) = "(+ " ^ agTermToInt a ^ " " ^ agTermToInt b ^ ")"
                | agTermToInt _ = "0"
              val psZ3Ok =
                List.all
                  (fn r =>
                     let
                       val vs = Term.vars (#lhs r) @ Term.vars (#rhs r)
                       val vNames =
                         List.foldl (fn (v, acc) =>
                           let val nm = "v_" ^ #name v ^ "_" ^ Int.toString (#index v)
                           in if List.exists (fn s0 => s0 = nm) acc then acc else nm :: acc end) [] vs
                       val decls = List.map (fn nm => "(declare-const " ^ nm ^ " Int)") vNames
                       val smt =
                         String.concatWith "\n"
                           (decls @ ["(assert (not (= " ^ agTermToInt (#lhs r) ^ " " ^ agTermToInt (#rhs r) ^ ")))", "(check-sat)"])
                         ^ "\n"
                     in
                       runZ3Check (dir, "ps_" ^ #name r, smt) = "unsat"
                     end)
                  psRules

              (* Verify every Huet 10-rule Group TRS identity holds over non-Abelian GL(2, R) / 2x2 invertible matrices
                 encoded cleanly over Z3 QF_NRA? Even cleaner and faster: verify on non-Abelian S3 finite theory in Z3
                 AND prove commutativity is SAT-refuted in Z3 finite group of order 6! *)
              val s3Mul = [
                [0,1,2,3,4,5], [1,2,0,4,5,3], [2,0,1,5,3,4],
                [3,5,4,0,2,1], [4,3,5,1,0,2], [5,4,3,2,1,0]
              ]
              val s3Inv = [0, 2, 1, 3, 4, 5]
              val mulDef =
                "(define-fun mul ((a Int) (b Int)) Int "
                ^ String.concat (List.tabulate (6, fn i =>
                    String.concat (List.tabulate (6, fn j =>
                      "(ite (and (= a " ^ Int.toString i ^ ") (= b " ^ Int.toString j ^ ")) "
                      ^ Int.toString (List.nth (List.nth (s3Mul, i), j)) ^ " "))))
                ^ "0" ^ String.concat (List.tabulate (36, fn _ => ")")) ^ ")"
              val invDef =
                "(define-fun inv ((a Int)) Int "
                ^ String.concat (List.tabulate (6, fn i =>
                    "(ite (= a " ^ Int.toString i ^ ") " ^ Int.toString (List.nth (s3Inv, i)) ^ " "))
                ^ "0" ^ String.concat (List.tabulate (6, fn _ => ")")) ^ ")"
              fun gTermToS3 (Term.Var v) = "v_" ^ #name v ^ "_" ^ Int.toString (#index v)
                | gTermToS3 (Term.App (sym, [])) = if sym = gOne then "0" else "0"
                | gTermToS3 (Term.App (sym, [a])) = "(inv " ^ gTermToS3 a ^ ")"
                | gTermToS3 (Term.App (sym, [a, b])) = "(mul " ^ gTermToS3 a ^ " " ^ gTermToS3 b ^ ")"
                | gTermToS3 _ = "0"
              val huetZ3Ok =
                List.all
                  (fn r =>
                     let
                       val vs = Term.vars (#lhs r) @ Term.vars (#rhs r)
                       val vNames =
                         List.foldl (fn (v, acc) =>
                           let val nm = "v_" ^ #name v ^ "_" ^ Int.toString (#index v)
                           in if List.exists (fn s0 => s0 = nm) acc then acc else nm :: acc end) [] vs
                       val decls =
                         List.concat (List.map (fn nm =>
                           ["(declare-const " ^ nm ^ " Int)",
                            "(assert (and (<= 0 " ^ nm ^ ") (< " ^ nm ^ " 6)))"]) vNames)
                       val smt =
                         String.concatWith "\n"
                           ([mulDef, invDef] @ decls
                            @ ["(assert (not (= " ^ gTermToS3 (#lhs r) ^ " " ^ gTermToS3 (#rhs r) ^ ")))", "(check-sat)"])
                         ^ "\n"
                     in
                       runZ3Check (dir, "huet_" ^ #name r, smt) = "unsat"
                     end)
                  huetRules
              val commRefuteZ3 =
                runZ3Check (dir, "s3_comm",
                  String.concatWith "\n" [
                    mulDef,
                    "(declare-const x Int) (declare-const y Int)",
                    "(assert (and (<= 0 x) (< x 6) (<= 0 y) (< y 6)))",
                    "(assert (not (= (mul x y) (mul y x))))",
                    "(check-sat)"
                  ] ^ "\n") = "sat"
            in
              (psZ3Ok andalso huetZ3Ok andalso commRefuteZ3,
               "Z3 Abelian(5/5)=" ^ (if psZ3Ok then "OK" else "FAIL")
               ^ ", Z3 S3 Huet(10/10)=" ^ (if huetZ3Ok then "OK" else "FAIL")
               ^ ", Z3 non-Abelian refute=" ^ (if commRefuteZ3 then "OK" else "FAIL"))
            end)
      in
        finishCase (c, "completion-group-and-abelian-check", offlineOk, offlineNote,
          [("z3", #z3 (#oracles c))], runLive)
      end
      handle ex => recordFail (c, "completion-group-and-abelian-check", "exception: " ^ General.exnMessage ex)

  (* ---- Case 7: fol-resolution-superposition-check ---- *)

  fun case7FolResolutionSuperpositionCheck (c : ctx) : unit =
    if not (wantCheck (c, "fol-resolution-superposition-check")) then ()
    else
      let
        (* 1. Pelletier 18: exists y. forall x. F(y) -> F(x) *)
        val (s1, i1) = Signature.addSort (Signature.empty, "i")
        val (s1, o1) = Signature.addSort (s1, "o")
        val (s1, f1) = addSym (s1, "F", [i1], o1, [])
        val vx1 = Term.mkVar ("x", i1)
        val vy1 = Term.mkVar ("y", i1)
        val pel18Goal =
          Fol.FExists (vy1, Fol.FForall (vx1, Fol.FImpl (Fol.FAtom (Fol.Pred (f1, [Term.Var vy1])),
                                                         Fol.FAtom (Fol.Pred (f1, [Term.Var vx1])))))

        (* 2. Pelletier 21: (exists x. p -> F(x)) /\ (exists x. F(x) -> p) |- exists x. p <-> F(x) *)
        val (s2, q2) = addSym (s1, "q", [], o1, [])
        val fQ2 = Fol.FAtom (Fol.Pred (q2, []))
        val pel21Ax = [
          Fol.FExists (vx1, Fol.FImpl (fQ2, Fol.FAtom (Fol.Pred (f1, [Term.Var vx1])))),
          Fol.FExists (vx1, Fol.FImpl (Fol.FAtom (Fol.Pred (f1, [Term.Var vx1])), fQ2))
        ]
        val pel21Goal = Fol.FExists (vx1, Fol.FIff (fQ2, Fol.FAtom (Fol.Pred (f1, [Term.Var vx1]))))

        (* 3. Syllogism + Transitive reachability (Horn fragment) *)
        val (sh, ih) = Signature.addSort (Signature.empty, "i")
        val (sh, oh) = Signature.addSort (sh, "o")
        val (sh, edgeS) = addSym (sh, "edge", [ih, ih], oh, [])
        val (sh, pathS) = addSym (sh, "path", [ih, ih], oh, [])
        val (sh, n1) = addSym (sh, "n1", [], ih, [])
        val (sh, n2) = addSym (sh, "n2", [], ih, [])
        val (sh, n3) = addSym (sh, "n3", [], ih, [])
        val (sh, n4) = addSym (sh, "n4", [], ih, [])
        val hx = Term.mkVar ("x", ih)
        val hy = Term.mkVar ("y", ih)
        val hz = Term.mkVar ("z", ih)
        fun edge (a, b) = Fol.FAtom (Fol.Pred (edgeS, [a, b]))
        fun path (a, b) = Fol.FAtom (Fol.Pred (pathS, [a, b]))
        val hornAx = [
          edge (Term.mkConst n1, Term.mkConst n2),
          edge (Term.mkConst n2, Term.mkConst n3),
          edge (Term.mkConst n3, Term.mkConst n4),
          Fol.FForall (hx, Fol.FForall (hy, Fol.FImpl (edge (Term.Var hx, Term.Var hy), path (Term.Var hx, Term.Var hy)))),
          Fol.FForall (hx, Fol.FForall (hy, Fol.FForall (hz,
            Fol.FImpl (Fol.FAnd (edge (Term.Var hx, Term.Var hy), path (Term.Var hy, Term.Var hz)),
                       path (Term.Var hx, Term.Var hz)))))
        ]
        val hornGoalValid = path (Term.mkConst n1, Term.mkConst n4)
        val hornGoalInvalid = path (Term.mkConst n4, Term.mkConst n1)

        (* 4. Group equality lemma via Superposition: right-inverse x * inv(x) = 1 *)
        val gSign = #sign Theories.group
        val gSort = Signature.requireSort (gSign, "g")
        val gOne = Signature.requireSymbol (gSign, "1")
        val gInv = Signature.requireSymbol (gSign, "inv")
        val gMul = Signature.requireSymbol (gSign, "*")
        val gx = Term.mkVar ("x", gSort)
        val gy = Term.mkVar ("y", gSort)
        val gz = Term.mkVar ("z", gSort)
        val t1 = Term.mkConst gOne
        fun gM (a, b) = Term.App (gMul, [a, b])
        fun gI a = Term.App (gInv, [a])
        val gFolAx = [
          Fol.FForall (gx, Fol.FAtom (Fol.Eq (gM (t1, Term.Var gx), Term.Var gx))),
          Fol.FForall (gx, Fol.FAtom (Fol.Eq (gM (gI (Term.Var gx), Term.Var gx), t1))),
          Fol.FForall (gx, Fol.FForall (gy, Fol.FForall (gz,
            Fol.FAtom (Fol.Eq (gM (gM (Term.Var gx, Term.Var gy), Term.Var gz),
                               gM (Term.Var gx, gM (Term.Var gy, Term.Var gz)))))))
        ]
        val gFolGoal = Fol.FForall (gx, Fol.FAtom (Fol.Eq (gM (Term.Var gx, gI (Term.Var gx)), t1)))

        fun checkProve (sign, mode, ax, goal, expRefuted) =
          let
            val cs = Fol.clausify (sign, ax @ [Fol.FNot goal])
            val res = Fol.proveEntailment Fol.defaultBudget {
              sign = sign, mode = mode, order = TermOrder.defaultKbo sign, axioms = ax, goal = goal
            }
          in
            case res of
              Fol.Refuted pf => expRefuted andalso Fol.verifyRefutation (cs, pf)
            | Fol.Saturated _ => not expRefuted
            | Fol.BudgetExhausted _ => false
          end

        val p18Pure = checkProve (s1, Fol.PureBinaryResolution, [], pel18Goal, true)
        val p18Ord = checkProve (s1, Fol.OrderedResolution, [], pel18Goal, true)
        val p21Ord = checkProve (s2, Fol.OrderedResolution, pel21Ax, pel21Goal, true)
        val hornValOk = checkProve (sh, Fol.OrderedResolution, hornAx, hornGoalValid, true)
        val hornInvOk = checkProve (sh, Fol.OrderedResolution, hornAx, hornGoalInvalid, false)
        val grpSupOk = checkProve (gSign, Fol.Superposition, gFolAx, gFolGoal, true)

        (* 5. TPTP round-trip check *)
        val tptpHorn =
          Fol.toTptp {
            sign = sh,
            axioms = ListPair.zip (["e12", "e23", "e34", "base", "step"], hornAx),
            conjecture = SOME ("reach14", hornGoalValid)
          }
        val parsedHorn = Fol.parseTptp tptpHorn
        val tptpRtOk =
          case #conjecture parsedHorn of
            SOME (_, gRt) =>
              checkProve (#sign parsedHorn, Fol.OrderedResolution, List.map #2 (#axioms parsedHorn), gRt, true)
          | NONE => false

        val offlineOk =
          p18Pure andalso p18Ord andalso p21Ord andalso hornValOk andalso hornInvOk
          andalso grpSupOk andalso tptpRtOk
        val offlineNote =
          "PureBinary/Ordered/Superposition (Pelletier18/21, Horn, Group right-inv, TPTP round-trip) + verifyRefutation"

        fun runLive () =
          withTempDir "logicconf-case7" (fn dir =>
            let
              (* 1. Z3 FOL parity on Pelletier 18, Pelletier 21, Horn valid, Horn invalid *)
              val z3P18 = runZ3Check (dir, "p18", folProblemToSmt2 (s1, [], SOME pel18Goal)) = "unsat"
              val z3P21 = runZ3Check (dir, "p21", folProblemToSmt2 (s2, pel21Ax, SOME pel21Goal)) = "unsat"
              val z3HV = runZ3Check (dir, "hv", folProblemToSmt2 (sh, hornAx, SOME hornGoalValid)) = "unsat"
              val z3HI = runZ3Check (dir, "hi", folProblemToSmt2 (sh, hornAx, SOME hornGoalInvalid)) = "sat"
              val z3Ok = z3P18 andalso z3P21 andalso z3HV andalso z3HI

              (* 2. SWI-Prolog Horn clause cross-check *)
              val plText = String.concatWith "\n" [
                "edge(n1, n2).",
                "edge(n2, n3).",
                "edge(n3, n4).",
                "path(X, Y) :- edge(X, Y).",
                "path(X, Z) :- edge(X, Y), path(Y, Z).",
                "main :- (path(n1, n4), \\+ path(n4, n1) -> writeln('OK_HORN') ; writeln('FAIL_HORN')), halt."
              ] ^ "\n"
              val plPath = joinPath (dir, "horn.pl")
              val () = writeTextFile (plPath, plText)
              val (rcPl, outPl, errPl) =
                runShellCapture (dir, "horn", "/usr/bin/swipl -q -s " ^ shQuote plPath ^ " -g main")
              val swiplOk = rcPl = 0 andalso trim outPl = "OK_HORN"

              (* 3. E Prover TPTP-3 parity when functional *)
              val (epOk, epNote) =
                if #available (#eprover (#oracles c)) then
                  let
                    val epV = runEProverCheck (dir, "horn_v", tptpHorn) = "unsat"
                    val tptpInv =
                      Fol.toTptp {
                        sign = sh,
                        axioms = ListPair.zip (["e12", "e23", "e34", "base", "step"], hornAx),
                        conjecture = SOME ("reach41", hornGoalInvalid)
                      }
                    val epI = runEProverCheck (dir, "horn_i", tptpInv) = "sat"
                  in
                    (epV andalso epI, "EProver(2/2)=" ^ (if epV andalso epI then "OK" else "FAIL"))
                  end
                else
                  (true, "EProver=unavailable(" ^ #note (#eprover (#oracles c)) ^ ")")
            in
              (z3Ok andalso swiplOk andalso epOk,
               "Z3 FOL(4/4)=" ^ (if z3Ok then "OK" else "FAIL")
               ^ ", SWI-Prolog Horn=" ^ (if swiplOk then "OK" else "FAIL:" ^ firstLine (outPl ^ " " ^ errPl))
               ^ ", " ^ epNote)
            end)
      in
        finishCase (c, "fol-resolution-superposition-check", offlineOk, offlineNote,
          [("z3", #z3 (#oracles c)), ("swipl", #swipl (#oracles c))], runLive)
      end
      handle ex => recordFail (c, "fol-resolution-superposition-check", "exception: " ^ General.exnMessage ex)

  (* ---- Case 8: modal-tableaux-vs-fol-translation ---- *)

  fun case8ModalTableauxVsFolTranslation (c : ctx) : unit =
    if not (wantCheck (c, "modal-tableaux-vs-fol-translation")) then ()
    else
      let
        val p = Modal.MVar "p"
        val q = Modal.MVar "q"
        fun box f = Modal.MBox ("", f)
        fun dia f = Modal.MDiamond ("", f)
        fun imp (a, b) = Modal.MImpl (a, b)

        val axK = imp (box (imp (p, q)), imp (box p, box q))
        val axT = imp (box p, p)
        val axD = imp (box p, dia p)
        val axB = imp (p, box (dia p))
        val ax4 = imp (box p, box (box p))
        val ax5 = imp (dia p, box (dia p))
        val lobGl = imp (box (imp (box p, p)), box p)
        val kuratowski = Modal.MIff (box (dia (box (dia p))), box (dia p))
        val multiK = imp (Modal.MBox ("a", imp (p, q)), imp (Modal.MBox ("a", p), Modal.MBox ("a", q)))
        val multiBad = imp (Modal.MBox ("a", p), Modal.MBox ("b", p))

        (* All 8 modal systems K, T, D, B, K4, S4, S5, K_n *)
        val modalMatrix : (string * Modal.logic_system * Modal.formula * bool * bool) list = [
          ("K_axK", Modal.SysK, axK, true, true),
          ("K_axT", Modal.SysK, axT, false, true),
          ("K_axD", Modal.SysK, axD, false, true),
          ("T_axT", Modal.SysT, axT, true, true),
          ("T_axD", Modal.SysT, axD, true, true),
          ("T_ax4", Modal.SysT, ax4, false, true),
          ("T_axB", Modal.SysT, axB, false, true),
          ("D_axD", Modal.SysD, axD, true, true),
          ("D_axT", Modal.SysD, axT, false, true),
          ("B_axB", Modal.SysB, axB, true, true),
          ("B_axT", Modal.SysB, axT, true, true),
          ("B_ax4", Modal.SysB, ax4, false, true),
          ("K4_ax4", Modal.SysK4, ax4, true, true),
          ("K4_axT", Modal.SysK4, axT, false, true),
          ("K4_GL", Modal.SysK4, lobGl, false, false),
          ("S4_ax4", Modal.SysS4, ax4, true, true),
          ("S4_axT", Modal.SysS4, axT, true, true),
          ("S4_axB", Modal.SysS4, axB, false, true),
          ("S4_ax5", Modal.SysS4, ax5, false, true),
          ("S4_Kuratowski", Modal.SysS4, kuratowski, true, false),
          ("S5_ax5", Modal.SysS5, ax5, true, true),
          ("S5_axB", Modal.SysS5, axB, true, true),
          ("S5_ax4", Modal.SysS5, ax4, true, true),
          ("Kn_axKa", Modal.SysMultiK, multiK, true, true),
          ("Kn_badab", Modal.SysMultiK, multiBad, false, true)
        ]

        fun checkModalRow (_, sys, phi, expValid, checkFolRefute) =
          let
            val tabOk =
              case Modal.decide Modal.defaultBudget (sys, phi) of
                Modal.Valid pf => expValid andalso Modal.verifyTableauProof (sys, phi, pf)
              | Modal.Countermodel m =>
                  not expValid
                  andalso Modal.verifyFrame (sys, m)
                  andalso Modal.verifyCountermodel (sys, phi, m)
              | Modal.BudgetExhausted _ => false
            val stFolOk =
              if not checkFolRefute then true
              else
                let
                  val {sign, frameAxioms, translatedGoal} = Modal.standardTranslation (sys, phi)
                  val cs = Fol.clausify (sign, frameAxioms @ [Fol.FNot translatedGoal])
                  val res = Fol.proveEntailment
                    {maxGivenClauses = 600, maxClauses = 6000, maxClauseLiterals = 32, maxTermNodes = 25000}
                    {sign = sign, mode = Fol.OrderedResolution, order = TermOrder.defaultKbo sign,
                     axioms = frameAxioms, goal = translatedGoal}
                in
                  if expValid then
                    case res of Fol.Refuted pf => Fol.verifyRefutation (cs, pf) | _ => false
                  else
                    case res of Fol.Refuted _ => false | _ => true
                end
          in
            tabOk andalso stFolOk
          end

        val offlineOk = List.all checkModalRow modalMatrix
        val nRows = List.length modalMatrix
        val offlineNote =
          Int.toString nRows ^ " modal checks across all 8 systems (K/T/D/B/K4/S4/S5/K_n) + StandardTranslation+FOL"

        fun runLive () =
          withTempDir "logicconf-case8" (fn dir =>
            let
              (* Z3 on Standard Translation across all 8 modal systems (both Valid=unsat and Invalid=sat!) *)
              val z3Rows = List.filter #5 modalMatrix
              val z3Ok =
                List.all
                  (fn (lbl, sys, phi, expValid, _) =>
                     let
                       val {sign, frameAxioms, translatedGoal} = Modal.standardTranslation (sys, phi)
                       val smt = folProblemToSmt2 (sign, frameAxioms, SOME translatedGoal)
                       val res = runZ3Check (dir, "mod_" ^ lbl, smt)
                     in
                       res = (if expValid then "unsat" else "sat")
                     end)
                  z3Rows

              val (epOk, epNote) =
                if #available (#eprover (#oracles c)) then
                  let
                    val epRows = List.take (z3Rows, 8)
                    val ok =
                      List.all
                        (fn (lbl, sys, phi, expValid, _) =>
                           let
                             val {sign, frameAxioms, translatedGoal} = Modal.standardTranslation (sys, phi)
                             val axNamed = ListPair.zip (List.tabulate (List.length frameAxioms, fn i => "f" ^ Int.toString i), frameAxioms)
                             val tptp = Fol.toTptp {sign = sign, axioms = axNamed, conjecture = SOME ("goal", translatedGoal)}
                           in
                             runEProverCheck (dir, "mod_" ^ lbl, tptp) = (if expValid then "unsat" else "sat")
                           end)
                        epRows
                  in
                    (ok, "EProver(8/8)=" ^ (if ok then "OK" else "FAIL"))
                  end
                else
                  (true, "EProver=unavailable(" ^ #note (#eprover (#oracles c)) ^ ")")
            in
              (z3Ok andalso epOk,
               "Z3 StandardTranslation(" ^ Int.toString (List.length z3Rows) ^ "/"
               ^ Int.toString (List.length z3Rows) ^ ")=" ^ (if z3Ok then "OK" else "FAIL")
               ^ ", " ^ epNote)
            end)
      in
        finishCase (c, "modal-tableaux-vs-fol-translation", offlineOk, offlineNote,
          [("z3", #z3 (#oracles c))], runLive)
      end
      handle ex => recordFail (c, "modal-tableaux-vs-fol-translation", "exception: " ^ General.exnMessage ex)

  (* ---- Shared Rocq Compilation Helper for Cases 9, 10, 11 ---- *)

  fun compileRocqFiles (c : ctx, dir : string, files : (string * string) list) : bool * string =
    let
      val coqcBin = #binPath (#coqc (#oracles c))
      fun runOne (nm, vText) =
        let
          val vPath = joinPath (dir, nm ^ ".v")
          val () = writeTextFile (vPath, vText)
          val (rc, _, err) = runShellCapture (dir, "coqc_" ^ nm, shQuote coqcBin ^ " " ^ shQuote vPath)
        in
          (nm, rc = 0, firstLine err)
        end
      val rs = List.map runOne files
      val fails = List.filter (fn (_, ok, _) => not ok) rs
    in
      case fails of
        [] =>
          (true, "Rocq coqc compiled " ^ Int.toString (List.length files) ^ "/" ^ Int.toString (List.length files) ^ " .v proofs (exit 0)")
      | (nm, _, err) :: _ =>
          (false, "coqc failed on " ^ nm ^ ".v: " ^ err)
    end

  (* ---- Case 9: rocq-birkhoff-and-completion-proofs ---- *)

  fun case9RocqBirkhoffAndCompletionProofs (c : ctx) : unit =
    if not (wantCheck (c, "rocq-birkhoff-and-completion-proofs")) then ()
    else
      let
        val gSign = #sign Theories.group
        val gSort = Signature.requireSort (gSign, "g")
        val gOne = Signature.requireSymbol (gSign, "1")
        val gInv = Signature.requireSymbol (gSign, "inv")
        val gMul = Signature.requireSymbol (gSign, "*")
        val vx = Term.mkVar ("x", gSort)
        val vy = Term.mkVar ("y", gSort)
        val vz = Term.mkVar ("z", gSort)
        val x = Term.Var vx
        val y = Term.Var vy
        val z = Term.Var vz
        val c1 = Term.mkConst gOne
        fun m (a, b) = Term.App (gMul, [a, b])
        fun iv a = Term.App (gInv, [a])

        (* 1. birkhoffToRocq: ((inv x * x) * y) = y *)
        val axLeftId = ("left_id", (m (c1, x), x))
        val axLeftInv = ("left_inv", (m (iv x, x), c1))
        val axAssoc = ("assoc", (m (m (x, y), z), m (x, m (y, z))))
        val bPf =
          UniversalAlgebra.BTrans
            (UniversalAlgebra.BCong (gMul, [UniversalAlgebra.BAxiom axLeftInv, UniversalAlgebra.BRefl y]),
             UniversalAlgebra.BSubst (Term.singletonSubst (vx, y), UniversalAlgebra.BAxiom axLeftId))
        val _ = UniversalAlgebra.verifyBirkhoffProof (gSign, [axAssoc, axLeftId, axLeftInv], bPf)
        val vBirk = ProofExport.birkhoffToRocq {
          theoremName = "group_cancel_left", sign = gSign,
          axioms = [axAssoc, axLeftId, axLeftInv], proof = bPf
        }

        (* 2. rewriteToRocq (standard Group TRS) *)
        val gOrd = TermOrder.Lpo [gInv, gMul, gOne]
        val gRules =
          case Completion.huetCompletion Completion.defaultBudget (gSign, gOrd, List.map #2 (#axioms Theories.group)) of
            Completion.Convergent {rules, ...} => rules
          | _ => raise Signature.LogicError "expected convergent group TRS"
        val gTrs : Rewrite.trs = {sign = gSign, rules = gRules}
        val gRewPf = Rewrite.normalize Rewrite.defaultBudget Rewrite.Innermost (gTrs, m (iv (m (x, y)), m (x, y)))
        val rewOk = Rewrite.verifyRewriteProof (gTrs, gRewPf)
        val vRew = ProofExport.rewriteToRocq {
          theoremName = "group_inv_prod_cancel", trs = gTrs, proof = gRewPf
        }

        (* 3. rewriteToRocq (AC-modulo Abelian Group) *)
        val agSign = #sign Theories.abelianGroup
        val agSort = Signature.requireSort (agSign, "g")
        val agZero = Signature.requireSymbol (agSign, "0")
        val agNeg = Signature.requireSymbol (agSign, "-")
        val agAdd = Signature.requireSymbol (agSign, "+")
        val agRules =
          case Completion.petersonStickelAcCompletion
                 Completion.defaultBudget (agSign, TermOrder.Mpo [agNeg, agAdd, agZero],
                                           List.map #2 (#axioms Theories.abelianGroup)) of
            Completion.Convergent {rules, ...} => rules
          | _ => raise Signature.LogicError "expected convergent AC abelian group TRS"
        val agTrs : Rewrite.trs = {sign = agSign, rules = agRules}
        val ax = Term.Var (Term.mkVar ("x", agSort))
        val ay = Term.Var (Term.mkVar ("y", agSort))
        val az = Term.Var (Term.mkVar ("z", agSort))
        val agTerm = Term.App (agAdd, [Term.App (agAdd, [ax, ay]), Term.App (agAdd, [Term.App (agNeg, [ax]), az])])
        val agRewPf = Rewrite.normalizeAc Rewrite.defaultBudget (agTrs, agTerm)
        val rewAcOk = Rewrite.verifyRewriteProof (agTrs, agRewPf)
        val vRewAc = ProofExport.rewriteToRocq {
          theoremName = "abelian_ac_cancel", trs = agTrs, proof = agRewPf
        }

        (* 4. eqProofToRocq (JoinProof from Huet completion) *)
        val gEqPf =
          case Completion.proveEquational Completion.defaultBudget {
                 sign = gSign, order = gOrd, axioms = List.map #2 (#axioms Theories.group),
                 goal = (iv (m (x, y)), m (iv y, iv x)),
                 useOrdered = false, moduloAc = false
               } of
            SOME pf => pf
          | NONE => raise Signature.LogicError "expected group anti-hom proof"
        val eqJoinOk = Completion.verifyEqProof (gSign, gRules, [], gEqPf)
        val vEqJoin = ProofExport.eqProofToRocq {
          theoremName = "group_inv_antihom", sign = gSign, rules = gRules, unorientable = [], proof = gEqPf
        }

        (* 5. eqProofToRocq (OrderedChain with unorientable commutativity) *)
        val (cs0, cSort) = Signature.addSort (Signature.empty, "c")
        val (cs1, cMul) = addSym (cs0, "f", [cSort, cSort], cSort, [])
        val cx = Term.Var (Term.mkVar ("x", cSort))
        val cy = Term.Var (Term.mkVar ("y", cSort))
        val cz = Term.Var (Term.mkVar ("z", cSort))
        val cComm = (Term.App (cMul, [cx, cy]), Term.App (cMul, [cy, cx]))
        val ordChainPf =
          Completion.OrderedChain {
            lhs = Term.App (cMul, [Term.App (cMul, [cx, cy]), cz]),
            rhs = Term.App (cMul, [cz, Term.App (cMul, [cy, cx])]),
            steps = [
              (Term.App (cMul, [Term.App (cMul, [cx, cy]), cz]),
               "U1", true, [0],
               Term.substFromList [(Term.mkVar ("x", cSort), cx), (Term.mkVar ("y", cSort), cy)],
               Term.App (cMul, [Term.App (cMul, [cy, cx]), cz])),
              (Term.App (cMul, [Term.App (cMul, [cy, cx]), cz]),
               "U1", true, [],
               Term.substFromList [(Term.mkVar ("x", cSort), Term.App (cMul, [cy, cx])),
                                   (Term.mkVar ("y", cSort), cz)],
               Term.App (cMul, [cz, Term.App (cMul, [cy, cx])]))
            ]
          }
        val ordChainOk = Completion.verifyEqProof (cs1, [], [cComm], ordChainPf)
        val vEqOrd = ProofExport.eqProofToRocq {
          theoremName = "ordered_comm_chain", sign = cs1, rules = [], unorientable = [cComm], proof = ordChainPf
        }

        val vFiles = [
          ("birkhoff_group", vBirk),
          ("rewrite_group", vRew),
          ("rewrite_abelian_ac", vRewAc),
          ("eqproof_huet_join", vEqJoin),
          ("eqproof_ordered_chain", vEqOrd)
        ]
        val syntaxOk =
          List.all (fn (_, txt) =>
            String.isSubstring "Theorem " txt andalso String.isSubstring "Qed." txt
            andalso not (String.isSubstring "Require" txt)) vFiles
        val offlineOk = rewOk andalso rewAcOk andalso eqJoinOk andalso ordChainOk andalso syntaxOk
        val offlineNote = "5 self-contained equational/completion .v proofs verified offline"

        fun runLive () =
          withTempDir "logicconf-case9" (fn dir => compileRocqFiles (c, dir, vFiles))
      in
        finishCase (c, "rocq-birkhoff-and-completion-proofs", offlineOk, offlineNote,
          [("coqc", #coqc (#oracles c))], runLive)
      end
      handle ex => recordFail (c, "rocq-birkhoff-and-completion-proofs", "exception: " ^ General.exnMessage ex)

  (* ---- Case 10: rocq-sat-rup-proofs ---- *)

  fun case10RocqSatRupProofs (c : ctx) : unit =
    if not (wantCheck (c, "rocq-sat-rup-proofs")) then ()
    else
      let
        val smallUnsat : Sat.cnf = {
          numVars = 2,
          clauses = Vector.fromList [
            Vector.fromList [1, 2], Vector.fromList [~1, 2],
            Vector.fromList [1, ~2], Vector.fromList [~1, ~2]
          ]
        }
        val php32 = mkPhpCnf (3, 2)
        val php43 = mkPhpCnf (4, 3)

        fun buildRup (nm, thm, cnf) =
          case Sat.solveCdcl Sat.defaultBudget cnf of
            Sat.CdclUnsat pf =>
              let
                val rupOk = Sat.verifyRupProof (cnf, pf)
                val vTxt = ProofExport.satRupToRocq {theoremName = thm, cnf = cnf, proof = pf}
                val synOk = String.isSubstring ("Theorem " ^ thm) vTxt andalso String.isSubstring "Qed." vTxt
              in (nm, cnf, vTxt, rupOk andalso synOk) end
          | _ => (nm, cnf, "", false)

        val built = [
          buildRup ("sat_small", "sat_small_unsat", smallUnsat),
          buildRup ("sat_php32", "sat_php_3_2_unsat", php32),
          buildRup ("sat_php43", "sat_php_4_3_unsat", php43)
        ]
        val offlineOk = List.all #4 built
        val offlineNote = "3 CDCL RUP proofs (2-var, PHP(3,2), PHP(4,3)) verified & exported to Rocq .v"

        fun runLive () =
          withTempDir "logicconf-case10" (fn dir =>
            let
              val (coqOk, coqNote) =
                compileRocqFiles (c, dir, List.map (fn (nm, _, txt, _) => (nm, txt)) built)
              val msOk =
                List.all (fn (nm, cnf, _, _) => runMiniSatCheck (dir, nm, cnf) = "unsat") built
            in
              (coqOk andalso msOk, coqNote ^ "; MiniSat UNSAT(3/3)=" ^ (if msOk then "OK" else "FAIL"))
            end)
      in
        finishCase (c, "rocq-sat-rup-proofs", offlineOk, offlineNote,
          [("coqc", #coqc (#oracles c)), ("minisat", #minisat (#oracles c))], runLive)
      end
      handle ex => recordFail (c, "rocq-sat-rup-proofs", "exception: " ^ General.exnMessage ex)

  (* ---- Case 11: rocq-ho-beta-eta-proofs ---- *)

  fun case11RocqHoBetaEtaProofs (c : ctx) : unit =
    if not (wantCheck (c, "rocq-ho-beta-eta-proofs")) then ()
    else
      let
        val stHs = #hoSig Theories.simplyTypedLambda
        val stA = HoTerm.Base (#sortA Theories.simplyTypedLambda)
        val stB = HoTerm.Base (#sortB Theories.simplyTypedLambda)
        val stOpts : Mixfix.ho_parse_options = {
          maxInputBytes = 65536, maxTokens = 8192, maxChartItems = 200000,
          defaultTy = NONE,
          freeEnv = [("f", HoTerm.Arrow (stA, stB)), ("x0", stA)],
          metaEnv = []
        }

        val c2 = "(\\f : a -> a. \\x : a. f (f x))"
        val c3 = "(\\f : a -> a. \\x : a. f (f (f x)))"
        val c4 = "(\\f : a -> a. \\x : a. f (f (f (f x))))"
        val c6 = "(\\f : a -> a. \\x : a. f (f (f (f (f (f x))))))"
        val cAdd = "(\\m : (a -> a) -> a -> a. \\n : (a -> a) -> a -> a. \\f : a -> a. \\x : a. m f (n f x))"
        val cMul = "(\\m : (a -> a) -> a -> a. \\n : (a -> a) -> a -> a. \\f : a -> a. m (n f))"

        val pairs = [
          ("ho_eta", "eta_conv", "\\x : a. f x", "f"),
          ("ho_church_add", "church_two_plus_two", cAdd ^ " " ^ c2 ^ " " ^ c2, c4),
          ("ho_church_mul", "church_two_times_three", cMul ^ " " ^ c2 ^ " " ^ c3, c6),
          ("ho_skk_id", "skk_identity",
           "(\\x : a -> a -> a. \\y : a -> a. \\z : a. x z (y z)) (\\p : a. \\q : a. p) (\\r : a. r) x0",
           "x0")
        ]

        val built =
          List.map
            (fn (nm, thm, lhsStr, rhsStr) =>
               let
                 val lhs = Mixfix.parseHoTermExn stOpts (stHs, lhsStr)
                 val rhs = Mixfix.parseHoTermExn stOpts (stHs, rhsStr)
                 val nL = HoTerm.betaEtaNormalize {maxSteps = 1000} (stHs, lhs)
                 val nR = HoTerm.betaEtaNormalize {maxSteps = 1000} (stHs, rhs)
                 val eqOk = HoTerm.alphaEqual (nL, nR)
                 val vTxt = ProofExport.hoBetaEtaToRocq {
                   theoremName = thm, hoSig = stHs, lhs = lhs, rhs = rhs
                 }
                 val synOk = String.isSubstring ("Theorem " ^ thm) vTxt andalso String.isSubstring "Qed." vTxt
               in
                 (nm, vTxt, eqOk andalso synOk)
               end)
            pairs

        val offlineOk = List.all #3 built
        val offlineNote = "4 STLC/Church beta-eta equalities verified & exported to Rocq .v"

        fun runLive () =
          withTempDir "logicconf-case11" (fn dir =>
            compileRocqFiles (c, dir, List.map (fn (nm, txt, _) => (nm, txt)) built))
      in
        finishCase (c, "rocq-ho-beta-eta-proofs", offlineOk, offlineNote,
          [("coqc", #coqc (#oracles c))], runLive)
      end
      handle ex => recordFail (c, "rocq-ho-beta-eta-proofs", "exception: " ^ General.exnMessage ex)

  (* ---- Case 12: mixfix-and-ualg-self-checks ---- *)

  fun case12MixfixAndUalgSelfChecks (c : ctx) : unit =
    if not (wantCheck (c, "mixfix-and-ualg-self-checks")) then ()
    else
      let
        val asciiOpts : Mixfix.print_options = {mode = Mixfix.AsciiMode, width = 100, showTypes = false}
        val uniOpts : Mixfix.print_options = {mode = Mixfix.UnicodeMode, width = 100, showTypes = false}

        fun rtFo (s, sortNm, expr) =
          let
            val opts : Mixfix.parse_options = {
              maxInputBytes = 65536, maxTokens = 8192, maxChartItems = 200000,
              defaultSort = SOME (Signature.requireSort (s, sortNm)), varEnv = []
            }
            val tm = Mixfix.parseTermExn opts (s, expr)
            val tmA = Mixfix.parseTermExn opts (s, Mixfix.printTerm asciiOpts (s, tm))
            val tmU = Mixfix.parseTermExn opts (s, Mixfix.printTerm uniOpts (s, tm))
          in
            Term.equal (tm, tmA) andalso Term.equal (tm, tmU)
          end

        (* 1. ASCII + Unicode round-trips across Theories signatures *)
        val theoriesRtOk =
          rtFo (#sign Theories.propMinimal, "o", "~ (p /\\ q) \\/ r")
          andalso rtFo (#sign Theories.propFull, "o", "if p /\\ q then (r (+) top) else (~ s -> (t <-> bot))")
          andalso rtFo (#sign Theories.modalMono, "o", "[] (p -> <> q) /\\ ~ [] r")
          andalso rtFo (#sign (Theories.modalMulti ["a", "b"]), "o", "[a] (p -> <b> q)")
          andalso rtFo (#sign Theories.skiCombinators, "u", "S @ K @ K @ x")
          andalso rtFo (#sign Theories.semigroup, "g", "(x * y) * z")
          andalso rtFo (#sign Theories.monoid, "g", "1 * x * y")
          andalso rtFo (#sign Theories.group, "g", "(x * y)' * x * 1")
          andalso rtFo (#sign Theories.group, "g", "inv(x * y) * 1")
          andalso rtFo (#sign Theories.abelianGroup, "g", "(- x) + y + 0")
          andalso rtFo (#sign Theories.ring, "r", "(- x) * y + 1 + 0")
          andalso rtFo (#sign Theories.commutativeRing, "r", "x * y + (- z) + 1")
          andalso rtFo (#sign Theories.booleanRing, "b", "(x + y) * 1 + 0")
          andalso rtFo (#sign Theories.lattice, "l", "(x /\\ y) \\/ (0 /\\ 1)")
          andalso rtFo (#sign Theories.heytingAlgebra, "h", "(x /\\ (x -> y)) \\/ (y -> 0)")
          andalso rtFo (#sign Theories.booleanAlgebra, "b", "~ (x /\\ y) \\/ (~ x \\/ 0) /\\ 1")
          andalso rtFo (#sign Theories.field, "k", "(- x) * x' + 1 + 0")

        (* 2. Ambiguity detection *)
        val (sa, aSort) = Signature.addSort (Signature.empty, "i")
        val (sa, _) = Signature.addSymbol (sa, {
          name = "plus", argSorts = [aSort, aSort], resultSort = aSort, props = [],
          syntax = SOME (Signature.infixSpec ("+", 50, Signature.AssocLeft))
        })
        val (sa, _) = Signature.addSymbol (sa, {
          name = "times", argSorts = [aSort, aSort], resultSort = aSort, props = [],
          syntax = SOME (Signature.infixSpec ("*", 50, Signature.AssocRight))
        })
        val ambOk =
          case Mixfix.parseTerm
                 {maxInputBytes = 4096, maxTokens = 512, maxChartItems = 10000,
                  defaultSort = SOME aSort, varEnv = []} (sa, "a * b + c") of
            Mixfix.ParseFailed (Mixfix.AmbiguousParse {readings, ...}) => List.length readings = 2
          | _ => false

        (* 3. Finite countermodels: S3 refutes group commutativity, H3 refutes LEM,
              plus findCountermodel discovers non-Abelian group of order 6 from 3 axioms! *)
        val gSign = #sign Theories.group
        val gSort = Signature.requireSort (gSign, "g")
        val gMul = Signature.requireSymbol (gSign, "*")
        val gx = Term.Var (Term.mkVar ("x", gSort))
        val gy = Term.Var (Term.mkVar ("y", gSort))
        val gComm = (Term.App (gMul, [gx, gy]), Term.App (gMul, [gy, gx]))
        val s3Ok =
          List.all (fn (_, eq) => not (Option.isSome (UniversalAlgebra.checkEquationFinite (Theories.symmetricGroupS3, eq))))
                   (#axioms Theories.group)
          andalso Option.isSome (UniversalAlgebra.checkEquationFinite (Theories.symmetricGroupS3, gComm))
        val foundS3Ok =
          case UniversalAlgebra.findCountermodel {
                 sign = gSign,
                 axioms = List.map #2 (#axioms Theories.group),
                 goal = gComm,
                 maxDomainSize = 6,
                 maxStates = 10000
               } of
            SOME ce =>
              UniversalAlgebra.carrierSize (#algebra ce, gSort) = 6
              andalso List.all (fn (_, eq) => not (Option.isSome (UniversalAlgebra.checkEquationFinite (#algebra ce, eq))))
                               (#axioms Theories.group)
          | NONE => false

        val hSign = #sign Theories.heytingAlgebra
        val hSort = Signature.requireSort (hSign, "h")
        val hZero = Signature.requireSymbol (hSign, "0")
        val hOne = Signature.requireSymbol (hSign, "1")
        val hJoin = Signature.requireSymbol (hSign, "\\/")
        val hImpl = Signature.requireSymbol (hSign, "->")
        val hx = Term.Var (Term.mkVar ("x", hSort))
        val hLem = (Term.App (hJoin, [hx, Term.App (hImpl, [hx, Term.mkConst hZero])]), Term.mkConst hOne)
        val h3Ok =
          List.all (fn (_, eq) => not (Option.isSome (UniversalAlgebra.checkEquationFinite (Theories.heytingChain3, eq))))
                   (#axioms Theories.heytingAlgebra)
          andalso Option.isSome (UniversalAlgebra.checkEquationFinite (Theories.heytingChain3, hLem))

        (* 4. Explainable Congruence Closure (classic gcd(3,5)=1 f^3(a)=a, f^5(a)=a => f(a)=a + multi-arg g) *)
        val (sc, ci) = Signature.addSort (Signature.empty, "i")
        val (sc, ca) = addSym (sc, "a", [], ci, [])
        val (sc, cb) = addSym (sc, "b", [], ci, [])
        val (sc, cc) = addSym (sc, "c", [], ci, [])
        val (sc, cd) = addSym (sc, "d", [], ci, [])
        val (sc, cf) = addSym (sc, "f", [ci], ci, [])
        val (sc, cg) = addSym (sc, "g", [ci, ci], ci, [])
        val ta = Term.mkConst ca
        val tb = Term.mkConst cb
        val tc = Term.mkConst cc
        val td = Term.mkConst cd
        fun cfA x = Term.App (cf, [x])
        fun cgA (x, y) = Term.App (cg, [x, y])

        val ccEqs = [
          (cfA (cfA (cfA ta)), ta),
          (cfA (cfA (cfA (cfA (cfA ta)))), ta),
          (tb, tc),
          (cgA (ta, tc), td)
        ]
        val ccInputs = Vector.fromList ccEqs
        val ccSt =
          List.foldl (fn ((l, r), st) => UniversalAlgebra.ccAssert (st, l, r))
                     (UniversalAlgebra.ccEmpty sc) ccEqs
        val ccQueries : (string * Term.t * Term.t * bool) list = [
          ("gcd35_fa_eq_a", cfA ta, ta, true),
          ("cong_g_fa_b_eq_d", cgA (cfA ta, tb), td, true),
          ("cong_f_g_eq_f_d", cfA (cgA (cfA (cfA ta), tb)), cfA td, true),
          ("non_eq_a_d", ta, td, false),
          ("non_eq_fb_b", cfA tb, tb, false),
          ("non_eq_g_ab_g_ba", cgA (ta, tb), cgA (tb, ta), false)
        ]
        val ccOk =
          List.all
            (fn (_, l, r, expEq) =>
               let
                 val got = UniversalAlgebra.ccAreEqual (ccSt, l, r)
                 val pfOk =
                   case UniversalAlgebra.ccExplain (ccSt, l, r) of
                     SOME pf =>
                       if not expEq then false
                       else
                         let val (pl, pr) = UniversalAlgebra.verifyCcProof (sc, ccInputs, pf)
                         in Term.equal (pl, l) andalso Term.equal (pr, r) end
                   | NONE => not expEq
               in
                 got = expEq andalso pfOk
               end)
            ccQueries

        val offlineOk = theoriesRtOk andalso ambOk andalso s3Ok andalso foundS3Ok andalso h3Ok andalso ccOk
        val offlineNote = "16 Theories mixfix round-trips + ambiguity + S3/H3/findCountermodel + CC(gcd35)+verifyCcProof"

        (* Live Z3 QF_UF cross-check on all 6 congruence closure queries *)
        fun runLive () =
          withTempDir "logicconf-case12" (fn dir =>
            let
              val ccAxFol = List.map (fn (l, r) => Fol.FAtom (Fol.Eq (l, r))) ccEqs
              val z3Ok =
                List.all
                  (fn (lbl, l, r, expEq) =>
                     let
                       val smt =
                         "(set-logic QF_UF)\n"
                         ^ folProblemToSmt2 (sc, ccAxFol, SOME (Fol.FAtom (Fol.Eq (l, r))))
                     in
                       runZ3Check (dir, "cc_" ^ lbl, smt) = (if expEq then "unsat" else "sat")
                     end)
                  ccQueries
            in
              (z3Ok, "Z3 QF_UF CC parity(6/6)=" ^ (if z3Ok then "OK" else "FAIL"))
            end)
      in
        finishCase (c, "mixfix-and-ualg-self-checks", offlineOk, offlineNote,
          [("z3", #z3 (#oracles c))], runLive)
      end
      handle ex => recordFail (c, "mixfix-and-ualg-self-checks", "exception: " ^ General.exnMessage ex)

  (* ---- CLI Entry Point ---- *)

  fun printOracleBanner (orcs : oracles) : unit =
    let
      fun show (nm, p : oracle_probe) =
        print ("  oracle " ^ nm ^ ": " ^ #version p ^ " [" ^ #note p ^ "]\n")
    in
      print "Oracles:\n";
      show ("z3", #z3 orcs);
      show ("minisat", #minisat orcs);
      show ("eprover", #eprover orcs);
      show ("swipl", #swipl orcs);
      show ("sympy", #sympy orcs);
      show ("coqc", #coqc orcs)
    end

  fun run (args : string list) : unit =
    let
      val oracleRef : bool ref = ref true
      val strictOracleRef : bool ref = ref false
      val verboseRef : bool ref = ref false
      val listRef : bool ref = ref false
      val onlyRef : string option ref = ref NONE
      val filterRef : string option ref = ref NONE
      val maxPrintRef : int ref = ref 40
      val helpRef : bool ref = ref false
      fun parse [] = ()
        | parse ("--help" :: _) = helpRef := true
        | parse ("-h" :: _) = helpRef := true
        | parse ("--list" :: rest) = (listRef := true; parse rest)
        | parse ("--oracle-check" :: rest) = (oracleRef := true; strictOracleRef := true; parse rest)
        | parse ("--no-oracle" :: rest) = (oracleRef := false; strictOracleRef := false; parse rest)
        | parse ("-v" :: rest) = (verboseRef := true; parse rest)
        | parse ("--verbose" :: rest) = (verboseRef := true; parse rest)
        | parse ("--only" :: nm :: rest) = (onlyRef := SOME nm; parse rest)
        | parse ("--filter" :: f :: rest) = (filterRef := SOME f; parse rest)
        | parse ("--max-failures" :: m :: rest) =
            (case Int.fromString m of SOME n => maxPrintRef := n | NONE => (); parse rest)
        | parse ("--max-print" :: m :: rest) =
            (case Int.fromString m of SOME n => maxPrintRef := n | NONE => (); parse rest)
        | parse (_ :: rest) = parse rest
      val () = parse args
    in
      if !helpRef then
        print "Usage: bin/rune-external logicconf [--oracle-check|--no-oracle] [--list] [--only NAME] [--filter SUBSTR] [-v|--verbose]\n"
      else if !listRef then
        List.app (fn nm => print (nm ^ "\n")) allCaseNames
      else
        let
          val orcs = if !oracleRef then probeAllOracles () else offlineOracles
          val () = if !oracleRef then printOracleBanner orcs else ()
          val c : ctx = {
            oracleEnabled = !oracleRef,
            strictOracle = !strictOracleRef,
            oracles = orcs,
            verbose = !verboseRef,
            onlyName = !onlyRef,
            filter = !filterRef,
            passN = ref 0,
            failN = ref 0,
            skipN = ref 0,
            failuresRev = ref ([] : string list)
          }
          val () = case1UnifySyntacticSwipl c
          val () = case2UnifyEAndHoVerifiers c
          val () = case3SatCdclDpllBddVsSympyClpb c
          val () = case4GroebnerRatVsSympy c
          val () = case5GroebnerGfpAndGf2VsSympy c
          val () = case6CompletionGroupAndAbelianCheck c
          val () = case7FolResolutionSuperpositionCheck c
          val () = case8ModalTableauxVsFolTranslation c
          val () = case9RocqBirkhoffAndCompletionProofs c
          val () = case10RocqSatRupProofs c
          val () = case11RocqHoBetaEtaProofs c
          val () = case12MixfixAndUalgSelfChecks c

          val failures = List.rev (!(#failuresRev c))
          val shown =
            if List.length failures > !maxPrintRef then List.take (failures, !maxPrintRef)
            else failures
          val () =
            if not (List.null shown) then
              (print "Failures:\n";
               List.app (fn m => print ("  FAIL " ^ m ^ "\n")) shown)
            else ()
          val passN = !(#passN c)
          val failN = !(#failN c)
          val skipN = !(#skipN c)
          val total = passN + failN + skipN
          val okExit =
            failN = 0 andalso (not (!strictOracleRef) orelse skipN = 0)
            andalso (total > 0)
          val status = if okExit then "PASS" else "FAIL"
        in
          print ("SUMMARY logicconf: " ^ Int.toString passN ^ " pass, "
                 ^ Int.toString failN ^ " fail, "
                 ^ Int.toString skipN ^ " skipped ("
                 ^ Int.toString total ^ " total)\n");
          print (status ^ " logicconf: " ^ Int.toString passN ^ " pass, "
                 ^ Int.toString failN ^ " fail, "
                 ^ Int.toString skipN ^ " skipped ("
                 ^ Int.toString total ^ " total)\n");
          if okExit then () else Posix.Process.exit 0w1
        end
    end
end
