(* main.sml -- runespec-proto SPEC.rs ... [PROG.sml] [--check-spec] [--derive static|dyn|both] [--latex N] [--count] [--trace] [--static-only] [--no-prelude]
   Every argument ending in .rs is a spec file; the sections of all of them accumulate (core.rs, then modules.rs and programs.rs, then an extension). *)
structure Main =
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
  val latexRules : int list ref = ref []

  fun eprint s = TextIO.output (TextIO.stdErr, s)

  (* ---- the top-level loop (rules 87-89 and reading E.default as engine schemas) ---- *)
  exception Stop of string

  fun cOf b = case b of Con ("Basis", [t, _, _, e]) => Con ("Context", [t, emptySet, e]) | _ => raise Fail "basis"
  fun eOfB b = case b of Con ("Basis", [_, _, _, e]) => e | _ => raise Fail "basis"

  (* reading E.default and 4.11.records: default the overloaded variables, close the row variables *)
  fun defaultVars (t : term) =
    List.app (fn r =>
      case !r of
        Free {ovl = SOME (c :: _), ...} =>
          ignore (Unify.bindVar (r, B.basic (case c of "int" => B.tInt | "word" => B.tWord | "real" => B.tReal | "char" => B.tChar | "string" => B.tString | _ => B.tInt)))
      | Free {sorts, ...} => if List.exists (fn s => s = "RowType") sorts then ignore (Unify.bindVar (r, Con ("closed", []))) else ()
      | _ => ()) (Unify.freeVars t)

  val staticNodes = ref 0 val staticDepth = ref 0 val dynNodes = ref 0 val dynDepth = ref 0
  val staticAttempts = ref 0 val dynAttempts = ref 0

  fun runStatic (b : term, key : string, phrase : term) : term option =
    let
      val result = ref NONE
      val t0 = !E.attempts
      val ok = E.solve (key, [if key = "static/dec" then cOf b else b], phrase, NONE, 0, fn (outs, _, d) =>
                 let val e = List.hd outs
                     val _ = defaultVars e
                     val okPending = E.resolvePending ()
                     val free = B.tyvarsOf e
                     val (n, dp) = E.stats d
                 in
                   staticNodes := !staticNodes + n; staticDepth := Int.max (!staticDepth, dp);
                   if !deriveStatic then Deriv.printTree (print, d) else ();
                   if not okPending then raise Stop "a delayed side condition failed at the end of the top-level declaration"
                   else if not (List.null free) then raise Stop ("the declaration contains a type variable that cannot be generalised (rule 87: tyvars B'' = {}): " ^ String.concatWith ", " (List.map toString free))
                   else (result := SOME (Unify.resolve e); true)
                 end)
      val _ = staticAttempts := !staticAttempts + (!E.attempts - t0)
    in if ok then !result else NONE end

  fun runDynamic (b : term, s : term, key : string, phrase : term) : (term * term) option =
    let
      val result = ref NONE
      val t0 = !E.attempts
      val ok = E.solve (key, [if key = "dynamic/dec" then eOfB b else b], phrase, SOME s, 0, fn (outs, sOut, d) =>
                 let val (n, dp) = E.stats d
                 in dynNodes := !dynNodes + n; dynDepth := Int.max (!dynDepth, dp);
                    if !deriveDyn then Deriv.printTree (print, d) else ();
                    result := SOME (List.hd outs, case sOut of SOME s' => s' | NONE => s); true end)
      val _ = dynAttempts := !dynAttempts + (!E.attempts - t0)
    in if ok then !result else NONE end

  fun basisPlus (b, e) = B.plus (b, e)
  fun basisOplus (b, e) = B.oplus (b, e)

  (* run one top-level declaration statically and dynamically; returns the new bases and state *)
  fun topdec (bs : term, bd : term, s : term, td : FromAst.topdec) : term * term * term =
    let
      val (skey, dkey, phrase) =
        (case td of
           FromAst.TopDec d => ("static/dec", "dynamic/dec", d)
         | FromAst.TopStrDec d => ("static/strdec", "dynamic/strdec", d)
         | FromAst.TopFunBind f => ("static/funbind", "dynamic/funbind", f))
      val e = (case runStatic (bs, skey, phrase) of SOME e => e | NONE => raise Stop ("elaboration failed: " ^ Pretty.cut (Pretty.phrase phrase, 100)))
      val bs' = (case td of FromAst.TopFunBind _ => basisOplus (bs, Map (B.mapOfT e)) | _ => basisOplus (bs, e))
      val _ = Unify.commit ()
    in
      if !staticOnly then (bs', bd, s)
      else
        let val (v, s') = (case runDynamic (bd, s, dkey, FromAst.reduce phrase) of SOME r => r | NONE => raise Stop "evaluation failed: no rule applies")
            val _ = Unify.commit ()
        in
          if isPack v then raise Stop ("uncaught exception " ^ toString v)
          else (bs', basisPlus (bd, v), s')
        end
    end

  fun program (bs, bd, s, tds : FromAst.topdec list) =
    List.foldl (fn (td, (bs, bd, s)) => topdec (bs, bd, s, td)) (bs, bd, s) tds

  fun parseProgram (file : Source.file) : FromAst.topdec list =
    let val (prog, _) = Parser.parseTokensWith (Lexer.tokenize file, Fixity.initial)
    in List.map FromAst.topdec prog end

  fun aliases (bs, bd) =
    (* List.foldl, List.length: copies of the prelude's bindings (the basis library's structures are outside N) *)
    List.foldl (fn ((strid, names), (bs, bd)) =>
      let fun pick (b, static) =
            let val (_, _, ve) = B.envParts (eOfB b)
            in B.envOf (Map [], Map [], Map (List.mapPartial (fn n => case mapFind (B.mapOfT ve, Str n) of SOME x => SOME (Str n, x) | NONE => NONE) names)) end
          fun add (b, e) = B.plus (b, Map [(Str strid, e)])
      in (add (bs, pick (bs, true)), add (bd, pick (bd, false))) end) (bs, bd) Basis.preludeAliases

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
      (* the rules, one line per instance: label.inst, judgement, premises with their kinds, outputs *)
      fun premLine p = (case p of
                          R.PJ {call, recursive, after, ...} => "J:" ^ #key call ^ (if #neg call then " negated" else "") ^ (case recursive of SOME (v, pol) => " recursive " ^ v ^ (if pol = "" then "" else " " ^ pol) | NONE => "") ^ (if after then " after" else "")
                        | R.PFam {call, ...} => "F:" ^ #key call
                        | R.PS {cond, kind, after, ...} => R.kindName kind ^ (if after then ",after" else "") ^ "[" ^ Term.toString cond ^ "]")
      val _ = List.app (fn r => line ("  rule " ^ #label r ^ "." ^ Int.toString (#inst r) ^ " " ^ #key (#concl r) ^ ": " ^ String.concatWith "  " (List.map premLine (#prems r)) ^
                                      "  => " ^ String.concatWith ", " (List.map Term.toString (#outs (#concl r))) ^
                                      (case #st (#concl r) of SOME (a, b) => " [state " ^ Term.toString a ^ " -> " ^ Term.toString b ^ "]" | NONE => ""))) rs
      (* every number of the book once: the five ranges of rules, each reported when any of its numbers is present *)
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
      (* premise kinds *)
      val prems = List.concat (List.map #prems rs)
      fun kindOf p = (case p of R.PJ {recursive = SOME _, ...} => "judgement(recursive)" | R.PJ _ => "judgement" | R.PFam _ => "family"
                               | R.PS {kind, after, ...} => R.kindName kind ^ (if after then ", after" else ""))
      val kinds = List.foldl (fn (p, acc) => let val k = kindOf p in if List.exists (fn x => x = k) acc then acc else acc @ [k] end) [] prems
      val _ = line ("premises (over all instances): " ^ Int.toString (List.length prems))
      val _ = List.app (fn k => line ("  " ^ k ^ ": " ^ Int.toString (cnt (fn p => kindOf p = k) prems))) kinds
      val _ = line ("execution: " ^ Int.toString (List.length (!P.modes)) ^ " mode lines, " ^ Int.toString (List.length (!P.premTable)) ^ " premise entries, " ^
                    Int.toString (List.length (!P.recursiveTable)) ^ " recursive")
      val _ = line ("conventions: " ^ Int.toString (List.length (!P.conventions)) ^ (if List.null (!P.exempt) then "" else "; exempt rules " ^ String.concatWith " " (List.map Int.toString (!P.exempt))))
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
      (* warnings *)
      val undetermined = List.filter (fn r => not (List.null (#outFresh r))) rs
      val ws = List.rev (!P.warnings)
      val _ = line ("warnings: " ^ Int.toString (List.length ws) ^ " loader, " ^ Int.toString (List.length (!P.modeViolations)) ^ " mode, " ^
                    Int.toString (List.length undetermined) ^ " undetermined outputs")
      val _ = List.app (fn w => line ("  warning: " ^ w)) ws
      val _ = List.app (fn v => line ("  mode: " ^ v)) (List.rev (!P.modeViolations))
      val _ = List.app (fn r => line ("  undetermined output: rule " ^ #label r ^ "." ^ Int.toString (#inst r) ^ ": " ^ String.concatWith ", " (#outFresh r) ^ " (fresh variable, reading 2.instantiate)")) undetermined
    in () end

  fun main (args : string list) =
    let
      fun parse ([], acc) = List.rev acc
        | parse ("--derive" :: "static" :: r, acc) = (deriveStatic := true; parse (r, acc))
        | parse ("--derive" :: "dyn" :: r, acc) = (deriveDyn := true; parse (r, acc))
        | parse ("--derive" :: "both" :: r, acc) = (deriveStatic := true; deriveDyn := true; parse (r, acc))
        | parse ("--latex" :: n :: r, acc) = (latexRules := valOf (Int.fromString n) :: !latexRules; parse (r, acc))
        | parse ("--count" :: r, acc) = (count := true; parse (r, acc))
        | parse ("--trace" :: r, acc) = (E.trace := true; parse (r, acc))
        | parse ("--static-only" :: r, acc) = (staticOnly := true; parse (r, acc))
        | parse ("--no-prelude" :: r, acc) = (noPrelude := true; parse (r, acc))
        | parse ("--check-spec" :: r, acc) = (checkSpec := true; parse (r, acc))
        | parse (x :: r, acc) = parse (r, x :: acc)
      val files = parse (args, [])
      val (specPaths, progs) = List.partition (fn f => String.isSuffix ".rs" f) files
      val progPath = (case progs of [pp] => SOME pp | [] => NONE
                      | _ => (eprint "usage: runespec-proto SPEC.rs ... [PROG.sml] [--check-spec] [--derive static|dyn|both] [--latex N] [--count] [--static-only]\n"; OS.Process.exit OS.Process.failure))
      val _ = if List.null specPaths then (eprint "usage: runespec-proto SPEC.rs ... [PROG.sml] [options]\n"; OS.Process.exit OS.Process.failure) else ()
      val timer = Timer.startRealTimer ()
      fun ms () = Real.fmt (StringCvt.FIX (SOME 1)) (Time.toReal (Timer.checkRealTimer timer) * 1000.0)
      val () = RsParse.loadFiles specPaths handle RsParse.Parse m => (eprint ("spec: " ^ m ^ "\n"); OS.Process.exit OS.Process.failure)
      val () = if !checkSpec then (checkSpecReport (); OS.Process.exit OS.Process.success) else ()
      val () = List.app (fn w => eprint ("spec-warning: " ^ w ^ "\n")) (List.rev (!RsParse.warnings))
      val () = if List.null (!RsParse.modeViolations) then () else List.app (fn v => eprint ("mode: " ^ v ^ "\n")) (List.rev (!RsParse.modeViolations))
      val () = List.app (fn n => List.app (fn r => if #number r = n andalso #inst r = 0 then print (Latex.rule r) else ()) (!RsParse.rules)) (List.rev (!latexRules))
      val tLoad = ms ()
      val bs = Basis.staticBasis ()
      val bd = Basis.dynBasis ()
      val s = Basis.initialState ()
      (* the prelude *)
      val (ds, dd) = (!deriveStatic, !deriveDyn)
      val () = (deriveStatic := false; deriveDyn := false)
      val (bs, bd, s) = if !noPrelude then (bs, bd, s) else program (bs, bd, s, parseProgram (Source.fromString ("<prelude>", Basis.prelude)))
                        handle Stop m => (eprint ("prelude: " ^ m ^ "\n"); OS.Process.exit OS.Process.failure)
      val (bs, bd) = aliases (bs, bd)
      val () = (deriveStatic := ds; deriveDyn := dd)
      val () = (staticNodes := 0; staticDepth := 0; dynNodes := 0; dynDepth := 0; staticAttempts := 0; dynAttempts := 0)
      val tPrelude = ms ()
      val status =
        (case progPath of
           NONE => OS.Process.success
         | SOME p =>
             let val tds = parseProgram (Source.load p)
                           handle Error.CompileError (sp, m) => (eprint ("parse error: " ^ Source.describe sp ^ ": " ^ m ^ "\n"); OS.Process.exit OS.Process.failure)
                                | FromAst.Unsupported m => (eprint ("outside the fragment: " ^ m ^ "\n"); OS.Process.exit OS.Process.failure)
             in (program (bs, bd, s, tds); OS.Process.success)
                handle Stop m => (eprint ("error: " ^ m ^ "\n"); OS.Process.failure)
                     | E.EngineError m => (eprint ("engine: " ^ m ^ "\n"); OS.Process.failure)
             end)
      val tEnd = ms ()
      val () = if !count then
                 eprint ("count: static-nodes=" ^ Int.toString (!staticNodes) ^ " static-depth=" ^ Int.toString (!staticDepth) ^
                         " dyn-nodes=" ^ Int.toString (!dynNodes) ^ " dyn-depth=" ^ Int.toString (!dynDepth) ^
                         " static-attempts=" ^ Int.toString (!staticAttempts) ^ " dyn-attempts=" ^ Int.toString (!dynAttempts) ^
                         " unifications=" ^ Int.toString (!Unify.unifications) ^
                         " rules=" ^ Int.toString (List.length (!RsParse.rules)) ^ " builtins=" ^ Int.toString B.count ^
                         " ms-load=" ^ tLoad ^ " ms-prelude=" ^ tPrelude ^ " ms-total=" ^ tEnd ^ "\n")
               else ()
    in OS.Process.exit status end
end
