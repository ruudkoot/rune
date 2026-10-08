(* specmain.sml -- runespec SPEC.rs ... [PROG.sml] [--check-spec] [--derive static|dyn|both] [--latex N] [--count]
                                   [--trace] [--static-only] [--no-prelude] [--prelude FILE] [--oracle [ARGS...]]
                                   [--hol RULES --out DIR]
   The command line of runespec (docs/spec.md, the sections Checking a specification and Running a program).  Every argument
   ending in .rs is a spec file; the sections of all of them accumulate (core.rs, then modules.rs and programs.rs, then
   an extension).  The prelude (spec/sml97/prelude.sml, SML source elaborated through the rules at every start) is read
   from the directory of the first spec file unless --prelude names it.  `--oracle` runs PROG.sml under the contract of
   tests/spec/README.md: the program's output on stdout, `FILE:LINE:COL: warning: MESSAGE` lines for Section 4.11, exit
   2 with a first `FILE:LINE:COL: error: MESSAGE` line for a rejected program, exit 1 with `runespec: uncaught exception
   NAME [PAYLOAD]` for a packet at top level; rules 187-189 under reading 8.batch (stop at the first failed topdec)
   drive the loop.  The words after --oracle are the program's arguments (unused by the Core programs).
   `main` is what the entry points of src/main/runespec-*-main.sml call, as DocMain.main is runedoc's. *)
structure SpecMain =
struct
  open Term
  structure B = Builtins
  structure E = Engine
  structure R = Rules

  val deriveStatic = ref false
  val deriveDyn = ref false
  val count = ref false
  val staticOnly = ref false
  val noPrelude = ref false
  val checkSpec = ref false
  val oracle = ref false
  val allowPrim = ref false       (* --allow-prim: a program may use _prim "NAME" : ty (the prelude always may) *)
  val latexRules : int list ref = ref []
  val holRules = ref ""                (* --hol RULES: the HOL4 export of hol.sml, written under --out DIR *)
  val outDir = ref "spec/generated/hol"
  val preludePath = ref ""             (* --prelude FILE; "" is DIR/prelude.sml beside the first spec file *)

  fun eprint s = TextIO.output (TextIO.stdErr, s)
  (* an exit status beyond success and failure (2: rejected, 3: internal error), with both streams flushed first *)
  fun exitWith (code : Word8.word) = (TextIO.flushOut TextIO.stdOut; TextIO.flushOut TextIO.stdErr; Posix.Process.exit code)
  fun die (msg : string) = (eprint msg; TextIO.flushOut TextIO.stdOut; TextIO.flushOut TextIO.stdErr; OS.Process.exit OS.Process.failure)
  (* the directory part of a path, with its slash *)
  fun dirOf (path : string) : string =
    let fun go i = if i < 0 then "" else if String.sub (path, i) = #"/" then String.substring (path, 0, i + 1) else go (i - 1)
    in go (String.size path - 1) end

  (* ---- the top-level loop (rules 87-89, 187-189 and reading E.default as engine schemas) ---- *)
  (* a failed topdec: the position (an offset into the current file) and the message; Rejected is static, Uncaught dynamic *)
  exception Rejected of int * string
  exception Uncaught of term

  fun cOf b = case b of Con ("Basis", [t, _, _, e]) => Con ("Context", [t, emptySet, e]) | _ => raise Fail "basis"
  fun eOfB b = case b of Con ("Basis", [_, _, _, e]) => e | _ => raise Fail "basis"

  (* reading E.default and 4.11.records: default the overloaded variables; a row still open is an error (restriction 4.11.flexible) *)
  fun defaultVars (t : term) : string option =
    let val openRow = ref NONE
    in
      List.app (fn r =>
        case !r of
          Free {ovl = SOME (c :: _), ...} =>
            ignore (SpecUnify.bindVar (r, B.basic (case c of "int" => B.tInt | "word" => B.tWord | "real" => B.tReal | "char" => B.tChar | "string" => B.tString | _ => B.tInt)))
        | Free {sorts, ...} => if List.exists (fn s => s = "RowType") sorts then (case !openRow of NONE => openRow := SOME r | _ => ()) else ()
        | _ => ()) (SpecUnify.freeVars t);
      case !openRow of
        SOME _ => SOME "unresolved flexible record: the declaration does not determine the fields (restriction 4.11.flexible)"
      | NONE => NONE
    end

  val staticNodes = ref 0 val staticDepth = ref 0 val dynNodes = ref 0 val dynDepth = ref 0
  val staticAttempts = ref 0 val dynAttempts = ref 0
  val staticMs = ref 0.0 val dynMs = ref 0.0      (* wall time in the static and the dynamic semantics *)
  val clock = Timer.startRealTimer ()
  fun now () = Time.toReal (Timer.checkRealTimer clock) * 1000.0
  val warnings : (int * string) list ref = ref []      (* of the topdec being elaborated, Section 4.11 *)
  val checkWarnings = ref true

  fun posOfPhrase (phrase : term) = (case posOf phrase of SOME p => p | NONE => 0)

  fun runStatic (b : term, key : string, phrase : term) : term =
    let
      val result = ref NONE
      val t0 = !E.attempts
      val _ = E.lastFailure := NONE
      val _ = E.dynamicPhase := false
      val ok = E.solve (key, [if key = "static/dec" then cOf b else b], phrase, NONE, 0, posOfPhrase phrase, E.K (fn (outs, _, d) =>
                 let val e = List.hd outs
                     val openRow = defaultVars e
                     val pendingFail = E.resolvePending ()
                     val free = B.tyvarsOf e
                     val (n, dp) = E.stats d
                 in
                   staticNodes := !staticNodes + n; staticDepth := Int.max (!staticDepth, dp);
                   if !deriveStatic then Deriv.printTree (print, d) else ();
                   case (pendingFail, openRow) of
                     (SOME (text, reason), _) => raise Rejected (posOfPhrase phrase, reason ^ " (delayed side condition " ^ text ^ ")")
                   | (NONE, SOME msg) => raise Rejected (posOfPhrase phrase, msg)
                   | _ =>
                     if not (List.null free) then
                       raise Rejected (posOfPhrase phrase, "the declaration contains a type variable that cannot be generalised (rule 87: tyvars B'' = {}): " ^ String.concatWith ", " (List.map toString free))
                     else (if !checkWarnings then warnings := SpecExhaust.check d else ();
                           result := SOME (SpecUnify.resolve e); true)
                 end))
      val _ = staticAttempts := !staticAttempts + (!E.attempts - t0)
    in
      if ok then valOf (!result)
      else (case !E.lastFailure of
              SOME f => raise Rejected (#pos f, Errors.wording f)
            | NONE => raise Rejected (posOfPhrase phrase, "no rule applies"))
    end

  fun runDynamic (b : term, s : term, key : string, phrase : term) : term * term =
    let
      val t0 = !E.attempts
      val _ = E.dynamicPhase := true
      val _ = E.dynCapped := false
      (* rule 156's E of B, rule 185's Inter B *)
      val r = E.solveFirst (key, [if key = "dynamic/dec" then eOfB b else if key = "dynamic/sigdec" then B.call ("Inter", [b]) else b], phrase, SOME s, 0, posOfPhrase phrase)
      val _ = E.dynamicPhase := false
      val _ = dynAttempts := !dynAttempts + (!E.attempts - t0)
    in
      case r of
        SOME (outs, sOut, d) =>
          let val (n, dp) = E.stats d
          in dynNodes := !dynNodes + n; dynDepth := Int.max (!dynDepth, dp);
             if !deriveDyn then (Deriv.printTree (print, d);
                                 if !E.dynCapped then print ("(dynamic derivation capped at depth " ^ Int.toString (!E.dynDerivCap) ^ ": the judgements called in tail position below it are not shown; --derive-cap N)\n") else ())
             else ();
             (List.hd outs, case sOut of SOME s' => s' | NONE => s)
          end
      | NONE => raise Rejected (posOfPhrase phrase, "evaluation failed: no dynamic rule applies")
    end

  (* run one top-level declaration statically and dynamically; returns the new bases and state *)
  fun topdec (bs : term, bd : term, s : term, td : FromAst.topdec) : term * term * term =
    let
      val (skey, dkey, phrase) =
        (case td of
           FromAst.TopDec d => ("static/dec", "dynamic/dec", d)
         | FromAst.TopStrDec d => ("static/strdec", "dynamic/strdec", d)
         | FromAst.TopSigDec d => ("static/sigdec", "dynamic/sigdec", d)
         | FromAst.TopFunBind f => ("static/funbind", "dynamic/funbind", f))
      val t0 = now ()
      val e = runStatic (bs, skey, phrase) handle ex => (staticMs := !staticMs + (now () - t0); raise ex)
      (* rules 87-89: B (+) E, B (+) G, B (+) F *)
      val bs' = (case td of
                   FromAst.TopFunBind _ => B.oplus (bs, Map (B.mapOfT e))
                 | FromAst.TopSigDec _ => B.plus (bs, Con ("Basis", [setOf (B.tynamesOf e), Map [], e, B.emptyEnv]))
                 | _ => B.oplus (bs, e))
      val _ = SpecUnify.commit ()
      val t1 = now ()
      val _ = staticMs := !staticMs + (t1 - t0)
    in
      if !staticOnly then (bs', bd, s)
      else
        let val (v, s') = runDynamic (bd, s, dkey, FromAst.reduce phrase) handle ex => (dynMs := !dynMs + (now () - t1); raise ex)
            val _ = SpecUnify.commit ()
            val _ = dynMs := !dynMs + (now () - t1)
        in
          if isPack v then raise Uncaught v
          else (bs', (case td of FromAst.TopSigDec _ => B.plus (bd, Con ("Basis", [emptySet, Map [], v, B.emptyEnv]))     (* rule 185: G in Basis *)
                              | _ => B.plus (bd, v)), s')
        end
    end

  fun program (bs, bd, s, tds : FromAst.topdec list) =
    List.foldl (fn (td, (bs, bd, s)) => topdec (bs, bd, s, td)) (bs, bd, s) tds

  (* ---- the uncaught exception line: as runevm prints it (runtime/runtime.c, print_exn_payload) ---- *)
  fun payloadText (v : term) : string =
    case deref v of
      Int n => " " ^ (if IntInf.< (n, zero) then "-" ^ IntInf.toString (IntInf.~ n) else IntInf.toString n)
    | Con ("string", [Str s]) => " \"" ^ s ^ "\""
    | Con ("word", [Int w]) => " 0wx" ^ Basis.wordToString w
    | Con ("real", [Str r]) => " " ^ r
    | Con ("char", [Int c]) => " #\"" ^ String.str (Char.chr (IntInf.toInt c)) ^ "\""
    | Map [] => ""
    | _ => " <value>"
  fun uncaughtLine (pk : term) : string =
    "runespec: uncaught exception " ^
    (case deref pk of
       Con ("Pack", [e]) => (case deref e of Con ("tuple", [en, v]) => exNameName en ^ payloadText v | en => exNameName en)
     | _ => "<value>")

  (* ---- --check-spec: the census of what the loader read ---- *)
  structure P = RsParse
  fun checkSpecReport () =
    let
      fun line s = print (s ^ "\n")
      fun cnt f l = List.length (List.filter f l)
      val rs = !P.rules
      val texts = List.filter (fn r => #inst r = 0) rs
      fun sem s = List.filter (fn r => #sem r = s) texts
      val sems = List.foldl (fn (r, acc) => if List.exists (fn x => x = #sem r) acc then acc else acc @ [#sem r]) [] texts
      val _ = line ("files: " ^ String.concatWith " " (!P.files))
      val _ = line ("specs: " ^ String.concatWith "; " (!P.specNames))
      val _ = line ("rules: " ^ Int.toString (List.length texts) ^ " texts, " ^ Int.toString (List.length rs) ^ " instances; " ^
                    String.concatWith ", " (List.map (fn sm => sm ^ " " ^ Int.toString (List.length (sem sm)) ^ " texts, " ^ Int.toString (cnt (fn r => #sem r = sm) rs) ^ " instances") sems) ^
                    (if !P.droppedRules > 0 then "; DROPPED " ^ Int.toString (!P.droppedRules) else ""))
      val _ = List.app (fn f => line ("  " ^ f ^ ": " ^ Int.toString (cnt (fn r => #file r = f) texts) ^ " texts, " ^ Int.toString (cnt (fn r => #file r = f) rs) ^ " instances: " ^
                                      String.concatWith " " (List.map #label (List.filter (fn r => #file r = f) texts)))) (!P.files)
      fun premLine p = (case p of
                          R.PJ {call, recursive, after, ...} => "J:" ^ #key call ^ (if #neg call then " negated" else "") ^ (case recursive of SOME (v, pol) => " recursive " ^ v ^ (if pol = "" then "" else " " ^ pol) | NONE => "") ^ (if after then " after" else "")
                        | R.PFam {call, ...} => "F:" ^ #key call
                        | R.PS {cond, kind, after, ...} => R.kindName kind ^ (if after then ",after" else "") ^ "[" ^ Term.toString cond ^ "]")
      val _ = List.app (fn r => line ("  rule " ^ #label r ^ "." ^ Int.toString (#inst r) ^ " " ^ #key (#concl r) ^ " [" ^ Term.toString (#phrase (#concl r)) ^ "]: " ^ String.concatWith "  " (List.map premLine (#prems r)) ^
                                      "  => " ^ String.concatWith ", " (List.map Term.toString (#outs (#concl r))) ^
                                      (case #st (#concl r) of SOME (a, b) => " [state " ^ Term.toString a ^ " -> " ^ Term.toString b ^ "]" | NONE => ""))) rs
      val numbers = List.map #number texts
      fun occurs n = cnt (fn m => m = n) numbers
      fun range (name, lo, hi) =
        let val nums = List.tabulate (hi - lo + 1, fn i => i + lo)
            val missing = List.filter (fn n => occurs n = 0) nums
            val dups = List.filter (fn n => occurs n > 1) nums
        in if List.length missing = List.length nums then ()
           else line (name ^ " " ^ Int.toString lo ^ "-" ^ Int.toString hi ^ ": " ^ Int.toString (List.length nums - List.length missing) ^ " of " ^ Int.toString (List.length nums) ^ " present" ^
                      (if List.null missing then "" else "; MISSING: " ^ String.concatWith " " (List.map Int.toString missing)) ^
                      (if List.null dups then "" else "; DUPLICATED: " ^ String.concatWith " " (List.map Int.toString dups)))
        end
      val _ = List.app range [("static Core", 1, 49), ("static Modules", 50, 89), ("dynamic Core", 90, 149), ("dynamic Modules", 150, 186), ("Programs", 187, 189)]
      val _ = line ("judgements: " ^ Int.toString (List.length (!P.judgs)))
      val _ = List.app (fn j => line ("  " ^ #key j ^ (if #state j then " [state]" else "") ^ (if #packets j then " [packets]" else "") ^
                                      (if #title j = "" then "" else " \"" ^ #title j ^ "\"") ^ "  rules: " ^ Int.toString (cnt (fn r => #key (#concl r) = #key j) texts))) (!P.judgs)
      val _ = line ("grammar: " ^ Int.toString (List.length (!P.phraseClasses)) ^ " phrase classes, " ^ Int.toString (List.length (!P.prods)) ^ " productions, " ^
                    Int.toString (cnt (fn pr => #title pr <> "") (!P.prods)) ^ " named")
      val builtins = List.filter #builtin (!P.defines)
      val _ = line ("defines: " ^ Int.toString (List.length (!P.defines)) ^ ", builtin " ^ Int.toString (List.length builtins))
      val _ = List.app (fn d => line ("  builtin: " ^ #head d)) builtins
      val prems = List.concat (List.map #prems rs)
      fun kindOf p = (case p of R.PJ {recursive = SOME _, ...} => "judgement(recursive)" | R.PJ _ => "judgement" | R.PFam _ => "family"
                               | R.PS {kind, after, ...} => R.kindName kind ^ (if after then ", after" else ""))
      val kinds = List.foldl (fn (p, acc) => let val k = kindOf p in if List.exists (fn x => x = k) acc then acc else acc @ [k] end) [] prems
      val _ = line ("premises (over all instances): " ^ Int.toString (List.length prems))
      val _ = List.app (fn k => line ("  " ^ k ^ ": " ^ Int.toString (cnt (fn p => kindOf p = k) prems))) kinds
      val _ = line ("execution: " ^ Int.toString (List.length (!P.modes)) ^ " mode lines, " ^ Int.toString (List.length (!P.premTable)) ^ " premise entries, " ^
                    Int.toString (List.length (!P.recursiveTable)) ^ " recursive")
      val _ = line ("conventions: " ^ Int.toString (List.length (!P.conventions)) ^ (if List.null (!P.exempt) then "" else "; exempt rules " ^ String.concatWith " " (!P.exempt)))
      (* the tail-call schema: the rules the text declares against the rules of the shape, by label (93, or 54a and L3) *)
      val declared = !P.tailDeclared
      val shaped = List.filter P.tailShapeOf rs
      val shapedLabels = List.foldl (fn (r, acc) => if List.exists (fn l => l = #label r) acc then acc else acc @ [#label r]) [] shaped
      val notShaped = List.filter (fn l => not (List.exists (fn m => m = l) shapedLabels)) declared
      val notDeclared = List.filter (fn l => not (List.exists (fn m => m = l) declared)) shapedLabels
      val _ = line ("tail calls (execution `tail rule`): " ^ Int.toString (List.length declared) ^ " rules declared, " ^
                    Int.toString (cnt #tail rs) ^ " instances run under the schema; the shape (a last judgement premise whose outputs and state are the conclusion's) fits " ^
                    Int.toString (List.length shapedLabels) ^ " dynamic rules, " ^ Int.toString (List.length shaped) ^ " instances: " ^ String.concatWith " " shapedLabels)
      val _ = if List.null notShaped then () else line ("  WARNING: declared tail but not of the shape (not run as tail calls): " ^ String.concatWith " " notShaped)
      val _ = if List.null notDeclared then () else line ("  of the shape but not declared: " ^ String.concatWith " " notDeclared)
      val _ = line ("readings: " ^ Int.toString (List.length (!P.readings)) ^ ": " ^ String.concatWith "; " (List.map #name (!P.readings)))
      val _ = line ("restrictions: " ^ Int.toString (List.length (!P.restrictions)) ^ " (" ^ Int.toString (cnt #warning (!P.restrictions)) ^ " warnings): " ^
                    String.concatWith " " (List.map (fn r => #name r ^ (if #warning r then "(w)" else "")) (!P.restrictions)))
      val _ = line ("derived forms: " ^ Int.toString (List.length (!P.derived)) ^ "; fixity lines: " ^ Int.toString (List.length (!P.fixityLines)))
      val bsems = List.foldl (fn (e, acc) => if List.exists (fn x => x = #sem e) acc then acc else acc @ [#sem e]) [] (!P.basis)
      val _ = line ("basis entries: " ^ Int.toString (List.length (!P.basis)) ^ ", parsed " ^ Int.toString (cnt (fn e => isSome (#value e)) (!P.basis)))
      val _ = List.app (fn s =>
                let val es = List.filter (fn e => #sem e = s) (!P.basis)
                    val kinds = List.foldl (fn (e, acc) => if List.exists (fn x => x = #kind e) acc then acc else acc @ [#kind e]) [] es
                in line ("  " ^ s ^ ": " ^ String.concatWith ", " (List.map (fn k => k ^ " " ^ Int.toString (cnt (fn e => #kind e = k) es)) kinds)) end) bsems
      val _ = List.app (fn e => if isSome (#value e) then () else line ("  unparsed basis entry (" ^ #sem e ^ "): " ^ #text e)) (!P.basis)
      val undetermined = List.filter (fn r => not (List.null (#outFresh r))) rs
      val ws = List.rev (!P.warnings)
      val _ = line ("warnings: " ^ Int.toString (List.length ws) ^ " loader, " ^ Int.toString (List.length (!P.modeViolations)) ^ " mode, " ^
                    Int.toString (List.length undetermined) ^ " undetermined outputs")
      val _ = List.app (fn w => line ("  warning: " ^ w)) ws
      val _ = List.app (fn v => line ("  mode: " ^ v)) (List.rev (!P.modeViolations))
      val _ = List.app (fn r => line ("  undetermined output: rule " ^ #label r ^ "." ^ Int.toString (#inst r) ^ ": " ^ String.concatWith ", " (#outFresh r) ^ " (fresh variable, reading 2.instantiate)")) undetermined
      val _ = line ("engine: " ^ Int.toString B.count ^ " builtins, " ^ Int.toString Basis.applyCount ^ " APPLY cases (" ^ Int.toString Basis.primCount ^ " primitives)")
    in () end

  (* ---- parsing: Rune's lexer and parser; their errors are rejections with Rune's wording ---- *)
  fun parseProgram (file : Source.file, fix : Fixity.env) : Ast.program * Fixity.env =
    Parser.parseTokensWith (Lexer.tokenize file, fix)

  fun main (_ : string, args : string list) : OS.Process.status =
    let
      fun parse ([], acc, oargs) = (List.rev acc, List.rev oargs)
        | parse ("--derive" :: "static" :: r, acc, oa) = (deriveStatic := true; parse (r, acc, oa))
        | parse ("--derive" :: "dyn" :: r, acc, oa) = (deriveDyn := true; parse (r, acc, oa))
        | parse ("--derive" :: "both" :: r, acc, oa) = (deriveStatic := true; deriveDyn := true; parse (r, acc, oa))
        | parse ("--latex" :: n :: r, acc, oa) = (latexRules := valOf (Int.fromString n) :: !latexRules; parse (r, acc, oa))
        | parse ("--hol" :: rs :: r, acc, oa) = (holRules := rs; parse (r, acc, oa))
        | parse ("--out" :: d :: r, acc, oa) = (outDir := d; parse (r, acc, oa))
        | parse ("--prelude" :: f :: r, acc, oa) = (preludePath := f; parse (r, acc, oa))
        | parse ("--derive-cap" :: n :: r, acc, oa) = (E.dynDerivCap := valOf (Int.fromString n); parse (r, acc, oa))
        | parse ("--count" :: r, acc, oa) = (count := true; parse (r, acc, oa))
        | parse ("--trace" :: r, acc, oa) = (E.trace := true; parse (r, acc, oa))
        | parse ("--static-only" :: r, acc, oa) = (staticOnly := true; parse (r, acc, oa))
        | parse ("--no-prelude" :: r, acc, oa) = (noPrelude := true; parse (r, acc, oa))
        | parse ("--check-spec" :: r, acc, oa) = (checkSpec := true; parse (r, acc, oa))
        | parse ("--allow-prim" :: r, acc, oa) = (allowPrim := true; parse (r, acc, oa))
        | parse ("--oracle" :: r, acc, oa) = (oracle := true; (List.rev acc, r))
        | parse (x :: r, acc, oa) = parse (r, x :: acc, oa)
      val (files, _) = parse (args, [], [])
      val (specPaths, progs) = List.partition (fn f => String.isSuffix ".rs" f) files
      val progPath = (case progs of [pp] => SOME pp | [] => NONE
                      | _ => die "usage: runespec SPEC.rs ... [PROG.sml] [--check-spec] [--derive static|dyn|both] [--latex N] [--count] [--static-only] [--prelude FILE] [--hol RULES --out DIR] [--oracle [ARGS...]]\n")
      val _ = if List.null specPaths then die "usage: runespec SPEC.rs ... [PROG.sml] [options]\n" else ()
      val timer = Timer.startRealTimer ()
      fun ms () = Real.fmt (StringCvt.FIX (SOME 1)) (Time.toReal (Timer.checkRealTimer timer) * 1000.0)
      val () = RsParse.loadFiles specPaths handle RsParse.Parse m => die ("spec: " ^ m ^ "\n")
                                                | IO.Io {name, ...} => die ("runespec: cannot read " ^ name ^ "\n")
      val () = if !checkSpec then (checkSpecReport (); TextIO.flushOut TextIO.stdOut; OS.Process.exit OS.Process.success) else ()
      val () = if !holRules = "" then ()
               else (print (Hol.export (!holRules, !outDir) ^ "\n"); TextIO.flushOut TextIO.stdOut; OS.Process.exit OS.Process.success)
                    handle Hol.Export m => die (m ^ "\n")
      val () = if !oracle then () else List.app (fn w => eprint ("spec-warning: " ^ w ^ "\n")) (List.rev (!RsParse.warnings))
      val () = if !oracle orelse List.null (!RsParse.modeViolations) then () else List.app (fn v => eprint ("mode: " ^ v ^ "\n")) (List.rev (!RsParse.modeViolations))
      val () = List.app (fn n => List.app (fn r => if #number r = n andalso #inst r = 0 then print (Latex.rule r) else ()) (!RsParse.rules)) (List.rev (!latexRules))
      val () = E.keepDynDeriv := (!deriveDyn)
      val tLoad = ms ()
      val bs = Basis.staticBasis ()
      val bd = Basis.dynBasis ()
      val s = Basis.initialState ()
      (* the prelude: parsed, converted (which names its primitives), then run through the rules without reports *)
      val (ds, dd) = (!deriveStatic, !deriveDyn)
      val () = (deriveStatic := false; deriveDyn := false; checkWarnings := false)
      (* the prelude is a file of SML source: spec/sml97/prelude.sml beside the first spec file, or --prelude FILE *)
      val preludePath = if !preludePath <> "" then !preludePath else dirOf (List.hd specPaths) ^ "prelude.sml"
      val (bs, bd, s, fix, tPreludeStatic, tPreludeDyn) =
        if !noPrelude then (bs, bd, s, Fixity.initial, "0", "0")
        else
          let
            val preludeFile = Source.load preludePath handle IO.Io _ => die ("runespec: cannot read the prelude " ^ preludePath ^ " (--prelude FILE names another)\n")
            val () = Errors.file := SOME preludeFile
            val (prog, fix) = parseProgram (preludeFile, Fixity.initial)
                              handle Error.CompileError (sp, m) => die ("prelude: " ^ Error.format (sp, m) ^ "\n")
            val tds = List.map FromAst.topdec prog
                      handle FromAst.Rejected (p, m) => die ("prelude: " ^ Errors.errorLine (p, m) ^ "\n")
            val prims = !FromAst.primsUsed
            val missing = List.filter (fn n => not (Basis.hasPrim n)) prims
            val () = if List.null missing then () else die ("prelude: primitives without an APPLY case: " ^ String.concatWith " " missing ^ "\n")
            val (bs, bd) = Basis.withPrims (bs, bd, prims)
            val (bs, bd, s) = program (bs, bd, s, tds)
                              handle Rejected (p, m) => die ("prelude: " ^ Errors.errorLine (p, m) ^ "\n")
                                   | Uncaught pk => die ("prelude: " ^ uncaughtLine pk ^ "\n")
            val fmt = Real.fmt (StringCvt.FIX (SOME 1))
          in (bs, bd, s, fix, fmt (!staticMs), fmt (!dynMs)) end
      val () = (deriveStatic := ds; deriveDyn := dd; checkWarnings := true)
      val () = (staticNodes := 0; staticDepth := 0; dynNodes := 0; dynDepth := 0; staticAttempts := 0; dynAttempts := 0; staticMs := 0.0; dynMs := 0.0)
      val tPrelude = ms ()
      val status =
        (case progPath of
           NONE => OS.Process.success
         | SOME p =>
             let
               val file = Source.load p
               val () = Errors.file := SOME file
               fun rejected line = (TextIO.flushOut TextIO.stdOut; eprint (line ^ "\n"); if !oracle then exitWith 0w2 else OS.Process.failure)
               fun uncaught pk = (TextIO.flushOut TextIO.stdOut; eprint (uncaughtLine pk ^ "\n"); OS.Process.failure)
             in
               let
                 val (prog, _) = parseProgram (file, fix)
                 (* rules 187-189, reading 8.batch: each topdec is converted, elaborated and evaluated in turn; the first failure ends the program *)
                 val known = ref (!FromAst.primsUsed)
                 fun loop ([], _) = OS.Process.success
                   | loop (d :: rest, (bs, bd, s)) =
                       let val td = FromAst.topdec d
                           (* a program's primitives (Rune: --allow-prim) join the basis as the prelude's did *)
                           val new = List.filter (fn n => not (List.exists (fn k => k = n) (!known))) (!FromAst.primsUsed)
                           val (bs, bd) = if List.null new then (bs, bd)
                                          else if not (!allowPrim) then raise Rejected (posOfPhrase (case td of FromAst.TopDec t => t | FromAst.TopStrDec t => t | FromAst.TopSigDec t => t | FromAst.TopFunBind t => t), "_prim is only allowed when compiling with --allow-prim")
                                          else (case List.filter (fn n => not (Basis.hasPrim n)) new of
                                                  [] => (known := new @ !known; Basis.withPrims (bs, bd, new))
                                                | m :: _ => raise Rejected (posOfPhrase (case td of FromAst.TopDec t => t | FromAst.TopStrDec t => t | FromAst.TopSigDec t => t | FromAst.TopFunBind t => t), "unknown primitive '" ^ m ^ "'"))
                           val (bs', bd', s') = topdec (bs, bd, s, td)
                           val () = List.app (fn (pos, msg) => eprint (Errors.warningLine (pos, msg) ^ "\n")) (!warnings)
                           val () = warnings := []
                       in loop (rest, (bs', bd', s')) end
               in loop (prog, (bs, bd, s)) end
               handle Error.CompileError (sp, m) => rejected (Error.format (sp, m))
                    | FromAst.Rejected (pos, m) => rejected (Errors.errorLine (pos, m))
                    | Rejected (pos, m) => rejected (Errors.errorLine (pos, m))
                    | Uncaught pk => uncaught pk
                    | E.EngineError m => (eprint ("runespec: internal error: " ^ m ^ "\n"); exitWith 0w3)
                    | IO.Io {name, ...} => die ("runespec: cannot read " ^ name ^ "\n")
             end)
      val tEnd = ms ()
      val () = if !count then
                 eprint ("count: static-nodes=" ^ Int.toString (!staticNodes) ^ " static-depth=" ^ Int.toString (!staticDepth) ^
                         " dyn-nodes=" ^ Int.toString (!dynNodes) ^ " dyn-depth=" ^ Int.toString (!dynDepth) ^
                         " static-attempts=" ^ Int.toString (!staticAttempts) ^ " dyn-attempts=" ^ Int.toString (!dynAttempts) ^
                         " unifications=" ^ Int.toString (!SpecUnify.unifications) ^ " trail-max=" ^ Int.toString (!SpecUnify.trailMax) ^
                         " tail-calls=" ^ Int.toString (!E.tailCalls) ^ " frames=" ^ Int.toString (!E.framesPushed) ^ " stripped=" ^ Int.toString (!E.framesStripped) ^
                         " rules=" ^ Int.toString (List.length (!RsParse.rules)) ^ " builtins=" ^ Int.toString B.count ^ " apply=" ^ Int.toString Basis.applyCount ^
                         " ms-load=" ^ tLoad ^ " ms-prelude=" ^ tPrelude ^ " (static " ^ tPreludeStatic ^ ", dynamic " ^ tPreludeDyn ^ ")" ^
                         " ms-static=" ^ Real.fmt (StringCvt.FIX (SOME 1)) (!staticMs) ^ " ms-dynamic=" ^ Real.fmt (StringCvt.FIX (SOME 1)) (!dynMs) ^ " ms-total=" ^ tEnd ^ "\n")
               else ()
    in TextIO.flushOut TextIO.stdOut; TextIO.flushOut TextIO.stdErr; status end
end
