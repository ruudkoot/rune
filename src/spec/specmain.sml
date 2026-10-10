(* specmain.sml -- runespec SPEC.rs ... [PROG.sml] [--check-spec] [--derive static|dyn|both] [--latex N] [--count]
                                   [--trace] [--static-only] [--no-prelude] [--prelude FILE] [--oracle [ARGS...]]
                                   [--hol RULES --out DIR] [--parser spec|rune] [--parse-report] [--parse-compare]
   The command line of runespec (docs/spec.md, the sections Checking a specification and Running a program).  Every argument
   ending in .rs is a spec file; the sections of all of them accumulate (core.rs, then modules.rs and programs.rs, then
   an extension).  The prelude (spec/sml97/prelude.sml, SML source elaborated through the rules at every start) is read
   from the directory of the first spec file unless --prelude names it.  `--oracle` runs PROG.sml under the contract of
   tests/spec/README.md: the program's output on stdout, `FILE:LINE:COL: warning: MESSAGE` lines for Section 4.11, exit
   2 with a first `FILE:LINE:COL: error: MESSAGE` line for a rejected program, exit 1 with `runespec: uncaught exception
   NAME [PAYLOAD]` for a packet at top level; rules 187-189 run from their text under the reading of Chapter 8 in force
   (8.batch stops at the first failed topdec, 8.interactive reports it and goes on).  The words after --oracle are the
   program's arguments (unused by the Core programs).  `--layers` prints what each layer added and replaced (D12).
   The program and the prelude are parsed by the reference parser generated from the spec (specparse.sml; M6) unless
   `--parser rune` names Rune's parser with fromast.sml's conversion; `--parse-report` prints the parse trees of the
   program under the grammar and after each declared filter with the known ambiguities it exhibits; `--parse-compare`
   parses it both ways and compares the phrase terms (docs/spec.md, Running a program).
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
  val layersOnly = ref false           (* --layers: the layers and their table alone *)
  val oracle = ref false
  val allowPrim = ref false       (* --allow-prim: a program may use _prim "NAME" : ty (the prelude always may) *)
  val latexRules : int list ref = ref []
  val holRules = ref ""                (* --hol RULES: the HOL4 export of hol.sml, written under --out DIR *)
  val outDir = ref "spec/generated/hol"
  val preludePath = ref ""             (* --prelude FILE; "" is DIR/prelude.sml beside the first spec file *)
  val parser = ref "spec"              (* --parser spec|rune: the reference parser of the spec, or Rune's parser over fromast.sml *)
  val parseReport = ref false          (* --parse-report *)
  val parseCompare = ref false         (* --parse-compare *)

  fun eprint s = TextIO.output (TextIO.stdErr, s)
  (* an exit status beyond success and failure (2: rejected, 3: internal error), with both streams flushed first *)
  fun exitWith (code : Word8.word) = (TextIO.flushOut TextIO.stdOut; TextIO.flushOut TextIO.stdErr; Posix.Process.exit code)
  fun die (msg : string) = (eprint msg; TextIO.flushOut TextIO.stdOut; TextIO.flushOut TextIO.stdErr; OS.Process.exit OS.Process.failure)
  (* the directory part of a path, with its slash *)
  fun dirOf (path : string) : string =
    let fun go i = if i < 0 then "" else if String.sub (path, i) = #"/" then String.substring (path, 0, i + 1) else go (i - 1)
    in go (String.size path - 1) end

  (* ---- the end of a top-level declaration and the readings of Chapter 8, as the engine's hooks ---- *)
  (* Rules 87-89 and 184-189 run from their text: the driver solves s, B |- program => B', s' (programs.rs) for the whole
     program and supplies, at the engine's crossing into the static and dynamic semantics (engine.sml, the hooks), what the
     readings decide: E.default and 4.11.records at the end of a top-level declaration (settle), and 8.batch or
     8.interactive when a topdec fails to elaborate or raises (elaborationFailed, packetDelivered). *)
  exception Rejected of int * string      (* a failed topdec: the position (an offset into the current file) and the message *)
  exception Uncaught of term

  (* reading E.default and 4.11.records: default the overloaded variables; a row still open is an error (restriction 4.11.flexible) *)
  fun defaultVars (t : term) : string option =
    let val openRow = ref NONE
    in
      List.app (fn r =>
        case !r of
          Free {ovl = SOME (c :: _), ...} =>
            ignore (SpecUnify.bindVar (r, B.basic (case c of "int" => B.tInt | "word" => B.tWord | "real" => B.tReal | "char" => B.tChar | "string" => B.tString | _ => B.tInt)))
        | Free {sorts, ...} => if List.exists (fn s => s = "RowType") (SpecUnify.sortNames sorts) then (case !openRow of NONE => openRow := SOME r | _ => ()) else ()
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
  val phaseMark = ref 0.0                          (* the time the current topdec's phase began *)
  val attemptMark = ref 0
  val checkWarnings = ref true
  val batch = ref true                             (* reading 8.batch in force (else 8.interactive) *)
  val reportedError = ref false                    (* under 8.interactive: a topdec failed to elaborate, or raised *)
  val reportedUncaught = ref false
  val capped = ref false                           (* a dynamic derivation reached --derive-cap *)
  val derivs : (string * E.deriv) list ref = ref []   (* the derivations of the topdecs so far, for --derive on a program that stops *)
  val programDeriv : E.deriv option ref = ref NONE

  fun posOfPhrase (phrase : term) = (case posOf phrase of SOME p => p | NONE => 0)
  fun derivPhrase (E.D {phrase, ...}) = phrase

  (* the settle hook (engine.sml, settleHook): the strdec, sigdec or fundec of rules 87-89 has elaborated to E, G or F;
     the overloaded variables are defaulted and the rows closed (E.default, 4.11.records), the delayed side conditions
     resolved, the warnings of 4.11 computed over the derivation and printed; a rejection sets the engine's failure
     record and the elaboration of the topdec fails (rule 87's own `tyvars B'' = {}` then sees the settled E) *)
  fun settle (key : string, outs : term list, d : E.deriv) : bool =
    let
      val e = List.hd outs
      val openRow = defaultVars e
      val pendingFail = E.resolvePending ()
      fun reject reason = (E.lastFailure := SOME {pos = posOfPhrase (derivPhrase d), rule = 0, label = "", inst = 0, text = "", reason = reason, phrase = derivPhrase d}; false)
    in
      case (pendingFail, openRow) of
        (SOME (text, reason), _) => reject (reason ^ " (delayed side condition " ^ text ^ ")")
      | (NONE, SOME msg) => reject msg
      | _ => (if !checkWarnings then List.app (fn (pos, msg) => eprint (Errors.warningLine (pos, msg) ^ "\n")) (SpecExhaust.check d) else ();
              true)
    end

  (* the crossing hook: the first derivation of a |-STAT or |-DYN premise of rules 187-189: statistics and --derive *)
  fun crossed (key : string, outs : term list, d : E.deriv) : unit =
    let val (n, dp) = E.stats d
        val t = now ()
        val attempts = !E.attempts - !attemptMark
    in
      if String.isPrefix "static/" key then
        (staticNodes := !staticNodes + n; staticDepth := Int.max (!staticDepth, dp); staticMs := !staticMs + (t - !phaseMark);
         staticAttempts := !staticAttempts + attempts;
         if !deriveStatic then derivs := !derivs @ [(key, d)] else ())
      else
        (dynNodes := !dynNodes + n; dynDepth := Int.max (!dynDepth, dp); dynMs := !dynMs + (t - !phaseMark);
         dynAttempts := !dynAttempts + attempts;
         if !E.dynCapped then capped := true else ();
         if !deriveDyn then derivs := !derivs @ [(key, d)] else ());
      phaseMark := t; attemptMark := !E.attempts
    end

  (* reading 8.batch / 8.interactive: a topdec that did not elaborate (rule 187) or raised a packet (rule 188) *)
  fun failureLine () : int * string =
    (case !E.lastFailure of SOME f => (#pos f, Errors.wording f) | NONE => (0, "no rule applies"))
  fun elaborationFailed (_ : R.jcall) =
    let val (pos, msg) = failureLine ()
    in if !batch then raise Rejected (pos, msg) else (TextIO.flushOut TextIO.stdOut; eprint (Errors.errorLine (pos, msg) ^ "\n"); reportedError := true) end

  (* ---- the uncaught exception line: as runevm prints it (runtime/runtime.c, print_exn_payload) ---- *)
  fun payloadText (v : term) : string =
    case deref v of
      Int n => " " ^ (if IntInf.< (n, zero) then "-" ^ IntInf.toString (IntInf.~ n) else IntInf.toString n)
    | Con ("string", [Str s]) => " \"" ^ s ^ "\""
    | Con ("word", [Int w]) => " 0wx" ^ Basis.wordToString w
    | Con ("real", [Str r]) => " " ^ r
    | Con ("char", [Int c]) => " #\"" ^ String.str (Char.chr (IntInf.toInt c)) ^ "\""
    | Map ME => ""
    | _ => " <value>"
  fun uncaughtLine (pk : term) : string =
    "runespec: uncaught exception " ^
    (case deref pk of
       Con ("Pack", [e]) => (case deref e of Con ("tuple", [en, v]) => exNameName en ^ payloadText v | en => exNameName en)
     | _ => "<value>")
  fun packetDelivered (pk : term) =
    if !batch then raise Uncaught pk else (TextIO.flushOut TextIO.stdOut; eprint (uncaughtLine pk ^ "\n"); reportedUncaught := true)

  val () = (E.settleHook := settle; E.crossingHook := crossed; E.negatedHook := elaborationFailed; E.packetHook := packetDelivered;
            E.reduceHook := FromAst.reduce)

  (* ---- the program as the phrase of Chapter 8: topdec ; topdec ; ... ---- *)
  val none = Con ("<>", [])
  fun some x = Con ("<>", [x])
  fun topdecTerm (td : FromAst.topdec) : term =
    let fun wrap (inner, t) = withPos (posOfPhrase inner, t)
    in case td of
         FromAst.TopDec d => wrap (d, Con ("topdec/strdec <topdec>", [wrap (d, Con ("strdec/dec", [d])), none]))
       | FromAst.TopStrDec sd => wrap (sd, Con ("topdec/strdec <topdec>", [sd, none]))
       | FromAst.TopSigDec sg => wrap (sg, Con ("topdec/sigdec <topdec>", [sg, none]))
       | FromAst.TopFunBind f => wrap (f, Con ("topdec/fundec <topdec>", [wrap (f, Con ("fundec/functor funbind", [f])), none]))
    end
  (* a topdec the front end rejected (a restriction of 2.9 or 3.5 in fromast.sml, or a _prim the run does not allow):
     the engine fails its elaboration with the message (engine.sml, solve) *)
  fun rejectedTerm (pos : int, msg : string) : term = withPos (pos, Con ("topdec/rejected", [Int (IntInf.fromInt pos), Str msg]))
  fun programTerm (tds : term list) : term =
    case tds of
      [] => raise Fail "empty program"
    | [td] => Con ("program/topdec ; <program>", [td, none])
    | td :: rest => Con ("program/topdec ; <program>", [td, some (programTerm rest)])

  (* rules 187-189 from their text: s, (B_STAT, B_DYN) |- program => B', s'; NONE when the program has no derivation
     (under 8.batch the hooks have raised Rejected or Uncaught before that) *)
  fun program (bs : term, bd : term, s : term, tds : term list) : (term * term * term) option =
    case tds of
      [] => SOME (bs, bd, s)
    | _ =>
        (phaseMark := now (); attemptMark := !E.attempts; E.dynamicPhase := false;
         case E.solveFirst ("programs/program", [s, Con ("tuple", [bs, bd])], programTerm tds, NONE, 0, 0) of
           SOME ([b', s'], _, d) =>
             (programDeriv := SOME d;
              case deref b' of Con ("tuple", [bs', bd']) => SOME (bs', bd', s') | _ => raise E.EngineError "the program's basis is not a pair")
         | SOME _ => raise E.EngineError "the program's outputs"
         | NONE => NONE)

  (* --derive: the program's derivation, rules 187-189 as a spine with the topdecs' static and dynamic derivations as
     their kids (those of the semantics asked for); a program that stopped has no derivation, and the derivations of the
     topdecs that ran are printed instead *)
  fun printDerivations () =
    let fun admit (E.D {key, ...}) = E.isPrograms key orelse (String.isPrefix "static/" key andalso !deriveStatic) orelse (String.isPrefix "dynamic/" key andalso !deriveDyn)
    in
      (case !programDeriv of
         SOME d => Deriv.printTreeWith (print, admit, d)
       | NONE => List.app (fn (_, d) => Deriv.printTree (print, d)) (!derivs));
      if !capped then print ("(dynamic derivation capped at depth " ^ Int.toString (!E.dynDerivCap) ^ ": the judgements called in tail position below it are not shown; --derive-cap N)\n") else ()
    end

  (* ---- --layers: the layers, what each added and replaced (D12; the Deviations table of M10) ---- *)
  structure P = RsParse
  fun layersReport () =
    let
      fun line s = print (s ^ "\n")
      val ls = !P.layers
      fun cell s = String.translate (fn #"|" => "\\|" | c => String.str c) s
      val _ = line ("layers: " ^ Int.toString (List.length ls))
      val _ = List.app (fn l =>
                let val log = !(#log l)
                    fun cnt k = List.length (List.filter (fn (kind, _, _) => kind = k) log)
                in line ("  " ^ #name l ^ (if #base l = "" then " (base)" else " extends " ^ #base l) ^ ": " ^ String.concatWith " " (!(#files l)) ^
                         (if #base l = "" then "" else "; adds " ^ Int.toString (cnt "adds") ^ ", replaces " ^ Int.toString (cnt "reading") ^ " reading(s) and " ^ Int.toString (cnt "rule") ^ " rule(s)"))
                end) ls
      val rows = List.concat (List.map (fn l => List.map (fn (kind, old, new) => (#name l, kind, old, new)) (!(#log l))) ls)
    in
      if List.null rows then ()
      else (line "| Layer | Replaces | Reading or rule | With |"; line "|---|---|---|---|";
            List.app (fn (layer, kind, old, new) => line ("| " ^ layer ^ " | " ^ kind ^ " | " ^ cell old ^ " | " ^ cell new ^ " |")) rows)
    end

  (* ---- --check-spec: the census of what the loader read ---- *)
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
      val _ = layersReport ()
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
      val _ = line ("define bodies: " ^ Int.toString (!Defines.readClauses) ^ " clauses read, " ^ Int.toString (List.length (!Defines.runClauses)) ^ " run by the interpreter, " ^
                    Int.toString (List.length (!Defines.keptText)) ^ " kept as text")
      val _ = List.app (fn s => line ("  runs: " ^ s)) (Defines.summary ())
      val _ = List.app (fn (h, c) => line ("  text: " ^ h ^ " | " ^ c)) (!Defines.keptText)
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
      val _ = line ("readings: " ^ Int.toString (List.length (!P.readings)) ^ ": " ^
                    String.concatWith "; " (List.map (fn r => #name r ^ (if #engine r = "" then "" else " (engine " ^ #engine r ^ ")")) (!P.readings)))
      val _ = line ("restrictions: " ^ Int.toString (List.length (!P.restrictions)) ^ " (" ^ Int.toString (cnt #warning (!P.restrictions)) ^ " warnings): " ^
                    String.concatWith " " (List.map (fn r => #name r ^ (if #warning r then "(w)" else "")) (!P.restrictions)))
      val _ = line ("derived forms: " ^ Int.toString (List.length (!P.derived)) ^ "; fixity lines: " ^ Int.toString (List.length (!P.fixityLines)) ^
                    "; parsing lines: " ^ Int.toString (List.length (!P.parsing)))
      val _ = line ("parser: " ^ SpecGrammar.summary ())
      val bsems = List.foldl (fn (e, acc) => if List.exists (fn x => x = #sem e) acc then acc else acc @ [#sem e]) [] (!P.basis)
      val _ = line ("basis entries: " ^ Int.toString (List.length (!P.basis)) ^ ", parsed " ^ Int.toString (cnt (fn e => isSome (#value e)) (!P.basis)))
      val _ = List.app (fn s =>
                let val es = List.filter (fn e => #sem e = s) (!P.basis)
                    val kinds = List.foldl (fn (e, acc) => if List.exists (fn x => x = #kind e) acc then acc else acc @ [#kind e]) [] es
                in line ("  " ^ s ^ ": " ^ String.concatWith ", " (List.map (fn k => k ^ " " ^ Int.toString (cnt (fn e => #kind e = k) es)) kinds)) end) bsems
      val _ = List.app (fn e => if isSome (#value e) then () else line ("  unparsed basis entry (" ^ #sem e ^ "): " ^ #text e)) (!P.basis)
      val _ = line ("  initial basis: " ^ Basis.summary ())
      val undetermined = List.filter (fn r => not (List.null (#outFresh r))) rs
      val ws = List.rev (!P.warnings)
      val _ = line ("warnings: " ^ Int.toString (List.length ws) ^ " loader, " ^ Int.toString (List.length (!P.modeViolations)) ^ " mode, " ^
                    Int.toString (List.length undetermined) ^ " undetermined outputs")
      val _ = List.app (fn w => line ("  warning: " ^ w)) ws
      val _ = List.app (fn v => line ("  mode: " ^ v)) (List.rev (!P.modeViolations))
      val _ = List.app (fn r => line ("  undetermined output: rule " ^ #label r ^ "." ^ Int.toString (#inst r) ^ ": " ^ String.concatWith ", " (#outFresh r) ^ " (fresh variable, reading 2.instantiate)")) undetermined
      val _ = line ("engine: " ^ Int.toString B.count ^ " builtins (" ^ Int.toString B.markedCount ^ " marked in the text, " ^ Int.toString B.notationCount ^
                    " the notation of 4.2 and the bases of text-defined operations, " ^ Int.toString B.schemaCount ^ " engine schemas and readings), " ^
                    Int.toString Basis.applyCount ^ " APPLY cases (" ^ Int.toString Basis.primCount ^ " primitives)")
    in () end

  (* ---- the front end: the reference parser of the spec (--parser spec), or Rune's lexer and parser with fromast.sml's
     conversion (--parser rune); a file's topdecs come as thunks, each of which may raise FromAst.Rejected (a restriction
     of 2.9 or 3.5), and the fixity environment after the file carries to the next (the prelude's directives are in
     scope for the program); a lexical or syntax error rejects the whole file ---- *)
  datatype fixstate = RuneFix of Fixity.env | SpecFix of SpecParse.fixenv
  fun initialFix () = if !parser = "rune" then RuneFix Fixity.initial else SpecFix (SpecParse.initialFixity ())
  fun frontEnd (file : Source.file, fs : fixstate) : (unit -> term) list * fixstate =
    case fs of
      RuneFix fix =>
        let val (prog, fix') = Parser.parseTokensWith (Lexer.tokenize file, fix)
        in (List.map (fn d => fn () => topdecTerm (FromAst.topdec d)) prog, RuneFix fix') end
    | SpecFix fix =>
        let val (thunks, fix') = SpecParse.parseFile (file, fix)
        in (thunks, SpecFix fix') end

  (* ---- --parse-compare: the program through both parsers, the phrase terms compared without and with positions ---- *)
  datatype side = Terms of term list | Rejects of int * string
  fun sideOf (file : Source.file, fs : fixstate) : side =
    (FromAst.selCounter := 0; FromAst.scope := []; FromAst.sigTable := []; SpecParse.sigTable := [];
     let val (thunks, _) = frontEnd (file, fs)
     in Terms (List.map (fn th => th () handle FromAst.Rejected (p, m) => rejectedTerm (p, m)) thunks) end)
    handle Error.CompileError (sp, m) => Rejects (#start sp, m)
         | SpecParse.Syntax (p, m) => Rejects (p, m)
  (* the first difference of two terms: where (the path of constructors), and the two subterms *)
  fun diffTerms (a : term, b : term, ignorePos : bool) : string option =
    let
      fun show t = Pretty.cut (Pretty.phrase t, 70)
      fun posText t = (case posOf t of SOME p => Errors.position p | NONE => "no position")
      fun strip t = if ignorePos then (case t of Con ("@pos", [_, x]) => strip x | _ => t) else t
      fun go (path, a, b) =
        case (strip a, strip b) of
          (Con ("@pos", [Int p, x]), Con ("@pos", [Int q, y])) =>
            if p <> q then SOME (path ^ ": position " ^ posText a ^ " (rune) against " ^ posText b ^ " (spec) of " ^ show x) else go (path, x, y)
        | (Con (c, xs), Con (d, ys)) =>
            if c <> d then SOME (path ^ ": " ^ c ^ " (rune) against " ^ d ^ " (spec): " ^ show a ^ " | " ^ show b)
            else if List.length xs <> List.length ys then SOME (path ^ ": " ^ c ^ " with " ^ Int.toString (List.length xs) ^ " against " ^ Int.toString (List.length ys) ^ " parts")
            else goList (path ^ "/" ^ c, xs, ys, 0)
        | (x, y) => if Term.equal (x, y) then NONE else SOME (path ^ ": " ^ Term.toString x ^ " (rune) against " ^ Term.toString y ^ " (spec)")
      and goList (path, x :: xs, y :: ys, i) = (case go (path ^ "." ^ Int.toString i, x, y) of SOME r => SOME r | NONE => goList (path, xs, ys, i + 1))
        | goList (_, _, _, _) = NONE
    in go ("", a, b) end
  fun compareSides (name : string, rune : side, spec : side) : bool =
    let fun line s = print (name ^ ": " ^ s ^ "\n")
        fun both (f : bool) (ts : term list, us : term list) : string option =
          if List.length ts <> List.length us then SOME ("rune has " ^ Int.toString (List.length ts) ^ " topdecs, spec " ^ Int.toString (List.length us))
          else let fun go ([], [], _) = NONE
                     | go (t :: ts, u :: us, i) = (case diffTerms (t, u, f) of SOME d => SOME ("topdec " ^ Int.toString (i + 1) ^ d) | NONE => go (ts, us, i + 1))
                     | go _ = NONE
               in go (ts, us, 0) end
    in
      case (rune, spec) of
        (Terms ts, Terms us) =>
          (case both true (ts, us) of
             SOME d => (line ("differ: " ^ d); false)
           | NONE => (case both false (ts, us) of
                        SOME d => (line ("positions: " ^ d); false)
                      | NONE => (line "identical"; true)))
      | (Rejects (p, m), Rejects (q, m')) => (line ("both reject: rune " ^ Errors.position p ^ " " ^ m ^ "; spec " ^ Errors.position q ^ " " ^ m'); true)
      | (Rejects (p, m), Terms us) =>
          (* Rune's parser rejects at once what the spec's front end rejects as a topdec (a restriction of 2.9 over the parse) *)
          (case List.mapPartial (fn u => (case deref u of Con ("topdec/rejected", [Int q, Str m']) => SOME (IntInf.toInt q, m') | _ => NONE)) us of
             (q, m') :: _ => (line ("both reject: rune " ^ Errors.position p ^ " " ^ m ^ "; spec (topdec) " ^ Errors.position q ^ " " ^ m'); true)
           | [] => (line ("rune rejects, spec parses: " ^ Errors.position p ^ " " ^ m); false))
      | (Terms _, Rejects (q, m)) => (line ("spec rejects, rune parses: " ^ Errors.position q ^ " " ^ m); false)
    end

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
        | parse ("--trace-defines" :: r, acc, oa) = (Defines.debug := true; parse (r, acc, oa))
        | parse ("--trace" :: r, acc, oa) = (E.trace := true; parse (r, acc, oa))
        | parse ("--static-only" :: r, acc, oa) = (staticOnly := true; parse (r, acc, oa))
        | parse ("--no-prelude" :: r, acc, oa) = (noPrelude := true; parse (r, acc, oa))
        | parse ("--check-spec" :: r, acc, oa) = (checkSpec := true; parse (r, acc, oa))
        | parse ("--layers" :: r, acc, oa) = (layersOnly := true; parse (r, acc, oa))
        | parse ("--allow-prim" :: r, acc, oa) = (allowPrim := true; parse (r, acc, oa))
        | parse ("--parser" :: p :: r, acc, oa) = (if p = "spec" orelse p = "rune" then parser := p else die "runespec: --parser takes spec or rune\n"; parse (r, acc, oa))
        | parse ("--parse-report" :: r, acc, oa) = (parseReport := true; parse (r, acc, oa))
        | parse ("--parse-compare" :: r, acc, oa) = (parseCompare := true; parse (r, acc, oa))
        | parse ("--oracle" :: r, acc, oa) = (oracle := true; (List.rev acc, r))
        | parse (x :: r, acc, oa) = parse (r, x :: acc, oa)
      val (files, _) = parse (args, [], [])
      val (specPaths, progs) = List.partition (fn f => String.isSuffix ".rs" f) files
      val progPath = (case progs of [pp] => SOME pp | [] => NONE
                      | _ => die "usage: runespec SPEC.rs ... [PROG.sml] [--check-spec] [--layers] [--derive static|dyn|both] [--latex N] [--count] [--static-only] [--prelude FILE] [--hol RULES --out DIR] [--oracle [ARGS...]]\n")
      val _ = if List.null specPaths then die "usage: runespec SPEC.rs ... [PROG.sml] [options]\n" else ()
      val timer = Timer.startRealTimer ()
      fun ms () = Real.fmt (StringCvt.FIX (SOME 1)) (Time.toReal (Timer.checkRealTimer timer) * 1000.0)
      val () = RsParse.loadFiles specPaths handle RsParse.Parse m => die ("spec: " ^ m ^ "\n")
                                                | IO.Io {name, ...} => die ("runespec: cannot read " ^ name ^ "\n")
      (* the define bodies the interpreter runs (defines.sml) *)
      val () = Defines.install ()
      (* the initial basis from the basis sections (an entry the engine cannot build is a loader warning) *)
      val () = Basis.build ()
      (* the grammar of the reference parser from the loaded spec; what it cannot read is a loader warning *)
      val () = SpecGrammar.build ()
      val () = List.app RsParse.warn (List.rev (!SpecGrammar.warnings))
      val () = if !layersOnly then (layersReport (); TextIO.flushOut TextIO.stdOut; OS.Process.exit OS.Process.success) else ()
      val () = if !checkSpec then (checkSpecReport (); TextIO.flushOut TextIO.stdOut; OS.Process.exit OS.Process.success) else ()
      val () = if !holRules = "" then ()
               else (print (Hol.export (!holRules, !outDir) ^ "\n"); TextIO.flushOut TextIO.stdOut; OS.Process.exit OS.Process.success)
                    handle Hol.Export m => die (m ^ "\n")
      val quiet = !oracle orelse !parseReport orelse !parseCompare
      val () = if quiet then () else List.app (fn w => eprint ("spec-warning: " ^ w ^ "\n")) (List.rev (!RsParse.warnings))
      val () = if quiet orelse List.null (!RsParse.modeViolations) then () else List.app (fn v => eprint ("mode: " ^ v ^ "\n")) (List.rev (!RsParse.modeViolations))
      val () = List.app (fn n => List.app (fn r => if #number r = n andalso #inst r = 0 then print (Latex.rule r) else ()) (!RsParse.rules)) (List.rev (!latexRules))
      val () = E.keepDynDeriv := (!deriveDyn)
      (* the readings in force that the engine and the driver switch on (docs/spec.md, `reading`: the `engine` word):
         8.interactive / 8.batch, and 126.rebind's form *)
      val programBatch = (case RsParse.engineWord "8." of "continue" => false | _ => true)
      val () = E.rebind := (RsParse.engineWord "126.rebind" = "variable")
      val tLoad = ms ()
      (* the prelude is a file of SML source: spec/sml97/prelude.sml beside the first spec file, or --prelude FILE *)
      val preludePath = if !preludePath <> "" then !preludePath else dirOf (List.hd specPaths) ^ "prelude.sml"
      (* --parse-report and --parse-compare: the program's parse alone, the prelude parsed for its fixity directives *)
      val () =
        if !parseReport orelse !parseCompare then
          let
            val p = (case progPath of SOME p => p | NONE => die "runespec: --parse-report and --parse-compare need a program\n")
            fun preludeFix (fs : fixstate) : fixstate =
              if !noPrelude then fs
              else let val f = Source.load preludePath handle IO.Io _ => die ("runespec: cannot read the prelude " ^ preludePath ^ "\n")
                       val () = Errors.file := SOME f
                   in (case fs of
                         RuneFix fix => RuneFix (#2 (Parser.parseTokensWith (Lexer.tokenize f, fix)))
                       | SpecFix fix => SpecFix (#4 (SpecParse.parseTree (f, fix))))
                      handle Error.CompileError (sp, m) => die ("prelude: " ^ Error.format (sp, m) ^ "\n")
                           | SpecParse.Syntax (pos, m) => die ("prelude: " ^ Errors.errorLine (pos, m) ^ "\n")
                   end
            val file = Source.load p handle IO.Io _ => die ("runespec: cannot read " ^ p ^ "\n")
            val ok =
              if !parseReport then
                let val fs = preludeFix (SpecFix (SpecParse.initialFixity ()))
                    val () = Errors.file := SOME file
                in SpecParse.report (file, (case fs of SpecFix fix => fix | _ => SpecParse.initialFixity ()), print)
                   handle Error.CompileError (sp, m) => (print (Error.format (sp, m) ^ "\n"); false)
                end
              else
                let val runeFs = preludeFix (RuneFix Fixity.initial)
                    val specFs = preludeFix (SpecFix (SpecParse.initialFixity ()))
                    val () = Errors.file := SOME file
                in compareSides (p, sideOf (file, runeFs), sideOf (file, specFs)) end
          in TextIO.flushOut TextIO.stdOut; OS.Process.exit (if ok then OS.Process.success else OS.Process.failure) end
        else ()
      val bs = Basis.staticBasis ()
      val bd = Basis.dynBasis ()
      val s = Basis.initialState ()
      (* the prelude: parsed, converted (which names its primitives), then run through the rules without reports *)
      val (ds, dd) = (!deriveStatic, !deriveDyn)
      val () = (deriveStatic := false; deriveDyn := false; checkWarnings := false)
      val (bs, bd, s, fix, tPreludeStatic, tPreludeDyn) =
        if !noPrelude then (bs, bd, s, initialFix (), "0", "0")
        else
          let
            val preludeFile = Source.load preludePath handle IO.Io _ => die ("runespec: cannot read the prelude " ^ preludePath ^ " (--prelude FILE names another)\n")
            val () = Errors.file := SOME preludeFile
            val (thunks, fix) = frontEnd (preludeFile, initialFix ())
                                handle Error.CompileError (sp, m) => die ("prelude: " ^ Error.format (sp, m) ^ "\n")
                                     | SpecParse.Syntax (p, m) => die ("prelude: " ^ Errors.errorLine (p, m) ^ "\n")
            val tds = List.map (fn th => th ()) thunks
                      handle FromAst.Rejected (p, m) => die ("prelude: " ^ Errors.errorLine (p, m) ^ "\n")
            val prims = !FromAst.primsUsed
            val missing = List.filter (fn n => not (Basis.hasPrim n)) prims
            val () = if List.null missing then () else die ("prelude: primitives without an APPLY case: " ^ String.concatWith " " missing ^ "\n")
            val (bs, bd) = Basis.withPrims (bs, bd, prims)
            (* the prelude is the implementation's: a failure in it stops the run whatever the reading of Chapter 8 *)
            val () = (batch := true; E.keepProgDeriv := false)
            val (bs, bd, s) = (case program (bs, bd, s, tds) of
                                 SOME r => r
                               | NONE => die ("prelude: " ^ Errors.errorLine (failureLine ()) ^ "\n"))
                              handle Rejected (p, m) => die ("prelude: " ^ Errors.errorLine (p, m) ^ "\n")
                                   | Uncaught pk => die ("prelude: " ^ uncaughtLine pk ^ "\n")
            val fmt = Real.fmt (StringCvt.FIX (SOME 1))
          in (bs, bd, s, fix, fmt (!staticMs), fmt (!dynMs)) end
      val () = (deriveStatic := ds; deriveDyn := dd; checkWarnings := true; batch := programBatch; E.keepProgDeriv := (ds orelse dd); programDeriv := NONE; derivs := [])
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
                 val (thunks, _) = frontEnd (file, fix)
                 (* every topdec is converted (the restrictions of 2.9 and 3.5 are checked here: a rejected one becomes a
                    phrase whose elaboration fails with the message), the program is the phrase of Chapter 8, and rules
                    187-189 run it from their text under the reading in force (8.batch stops at the first failure) *)
                 val known = ref (!FromAst.primsUsed)
                 val newPrims = ref []
                 fun convert (th : unit -> term) : term =
                   (let val td = th ()
                        (* a program's primitives (Rune: --allow-prim) join the basis as the prelude's did *)
                        val new = List.filter (fn n => not (List.exists (fn k => k = n) (!known))) (!FromAst.primsUsed)
                    in if List.null new then td
                       else if not (!allowPrim) then rejectedTerm (posOfPhrase td, "_prim is only allowed when compiling with --allow-prim")
                       else (case List.filter (fn n => not (Basis.hasPrim n)) new of
                               [] => (known := new @ !known; newPrims := !newPrims @ new; td)
                             | m :: _ => rejectedTerm (posOfPhrase td, "unknown primitive '" ^ m ^ "'"))
                    end)
                   handle FromAst.Rejected (pos, m) => rejectedTerm (pos, m)
                 val tds = List.map convert thunks
                 val (bs, bd) = if List.null (!newPrims) then (bs, bd) else Basis.withPrims (bs, bd, !newPrims)
                 val result = program (bs, bd, s, tds)
                 val () = if ds orelse dd then printDerivations () else ()
               in
                 (* under 8.interactive the program ran on after a failure it reported; the oracle's status is still that of
                    a rejected program (2), or of one that raised (1), since the contract of tests/spec/README.md asks for it *)
                 case result of
                   SOME _ => if !reportedError then (if !oracle then exitWith 0w2 else OS.Process.failure)
                             else if !reportedUncaught then OS.Process.failure
                             else OS.Process.success
                 | NONE => rejected (Errors.errorLine (failureLine ()))
               end
               handle Error.CompileError (sp, m) => rejected (Error.format (sp, m))
                    | SpecParse.Syntax (pos, m) => rejected (Errors.errorLine (pos, m))
                    | FromAst.Rejected (pos, m) => rejected (Errors.errorLine (pos, m))
                    | Rejected (pos, m) => (if ds orelse dd then printDerivations () else (); rejected (Errors.errorLine (pos, m)))
                    | Uncaught pk => (if ds orelse dd then printDerivations () else (); uncaught pk)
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
