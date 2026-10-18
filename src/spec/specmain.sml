(* specmain.sml -- runespec SPEC.rs ... [PROG.sml] [--check-spec] [--derive static|dyn|both] [--count]
                                   [--trace] [--static-only] [--basis DIR] [--image FILE] [--write-image FILE]
                                   [--prelude FILE] [--allow-prim] [--oracle [ARGS...]]
                                   [--hol | --rocq | --lean | --isabelle [--rules RULES] --out DIR] [--replay hol --out DIR]
                                   [--gen-apply CENSUS]
                                   [--latex --out DIR [--book-sources DIR] [--book-prose] [--errata] [--names FILE]] [--parser spec|rune] [--parse-report] [--parse-compare]
   The command line of runespec (docs/spec.md, the sections Checking a specification and Running a program).  Every argument
   ending in .rs is a spec file; the sections of all of them accumulate (core.rs, then modules.rs and programs.rs, then
   an extension).  The basis a program starts from is the book's B0 as the basis sections build it, with the Basis
   Library of lib/basis on top when `--basis DIR` names it: every file of DIR/MANIFEST in order (the always and demand
   files, then the seals; the final file runs after the program), each parsed with Rune's parser and run through the
   rules with `_prim` allowed and `_overload` extending the overloading classes (reading E.classes); `--write-image
   FILE` then writes the two bases and the state as an image (image.sml), which `--image FILE` loads instead, so that
   the library is elaborated once (`make spec-basis`).  `--prelude FILE` runs one file of SML the same way.  `--oracle`
   runs PROG.sml under the contract of tests/spec/README.md: the program's output on stdout, `FILE:LINE:COL: warning:
   MESSAGE` lines for Section 4.11, exit 2 with a first `FILE:LINE:COL: error: MESSAGE` line for a rejected program
   (or for a primitive the oracle does not have: `oracle gap`), exit 1 with `runespec: uncaught exception NAME
   [PAYLOAD]` for a packet at top level; rules 187-189 run from their text under the reading of Chapter 8 in force
   (8.batch stops at the first failed topdec, 8.interactive reports it and goes on).  The words after --oracle are the
   program's arguments (CommandLine.arguments).  `--layers` prints what each layer added and replaced (D12);
   `--gen-apply CENSUS` prints the APPLY table of the primitives (genapply.sml).  The program is parsed by the reference
   parser generated from the spec (specparse.sml; M6) unless `--parser rune` names Rune's parser with fromast.sml's
   conversion; the library's files are Rune's parser's in either case (they use `_overload`, Rune's form), and the
   program's parse starts from the fixity environment the library left; `--parse-report` prints the parse trees of the
   program under the grammar and after each declared filter with the known ambiguities it exhibits; `--parse-compare`
   parses it both ways and compares the phrase terms (docs/spec.md, Running a program).  `main` is what the entry
   points of src/main/runespec-*-main.sml call, as DocMain.main is runedoc's. *)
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
  val prover = ref ""                  (* --hol | --rocq | --lean | --isabelle: the prover backend (prover.sml), written under --out DIR *)
  val ruleSet = ref ""                 (* --rules RULES: the rules the backend exports (`1-15,17,20`); every rule when absent *)
  val replay = ref ""                  (* --replay hol: PROG.sml's static derivation as a HOL4 proof script under --out DIR (replay.sml) *)
  val parser = ref "spec"              (* --parser spec|rune: the reference parser of the spec, or Rune's parser over fromast.sml *)
  val parseReport = ref false          (* --parse-report *)
  val parseCompare = ref false         (* --parse-compare *)
  val selfParse : string list option ref = ref NONE   (* --self-parse FILE.rs ...: the files read by the parser generated from the self-specification (M12, selfparse.sml) *)
  val latexDoc = ref false             (* --latex: the document of latex.sml, written under --out DIR (default spec/generated/doc) *)
  val bookSources = ref ""             (* --book-sources DIR: the book's LaTeX sources, read by path; else $RUNESPEC_BOOK_SOURCES *)
  val bookProse = ref false            (* --book-prose: the book's comment paragraphs, pulled from the sources (never committed) *)
  val errata = ref false               (* --errata: Rossberg's errata as marked changes *)
  val namesPath = ref ""               (* --names FILE: the name map; "" is spec/doc/names.txt beside the spec files *)
  val outDir = ref ""                  (* --out DIR; "" is the backend's default (spec/generated/<prover>, spec/generated/doc, spec/generated/replay) *)
  val preludePath = ref ""             (* --prelude FILE: one file of SML run before the program *)
  val basisDir = ref ""                (* --basis DIR: the Basis Library, DIR/MANIFEST's files in order *)
  val imagePath = ref ""               (* --image FILE: the bases after the library, loaded instead *)
  val writeImage = ref ""              (* --write-image FILE: write the bases after the library and stop *)
  val genApply = ref ""                (* --gen-apply CENSUS: print the APPLY table and stop *)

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

  (* reading E.default (or E.topdec): default the overloaded variables still undetermined; reading 4.11.records: a row
     still open is an error (restriction 4.11.flexible), where 4.11.program (the Rune layer) leaves it to the end of the
     program (openRowsSeen, below) *)
  fun defaultVars (t : term) : string option =
    let val openRow = ref NONE
    in
      List.app (fn r =>
        case !r of
          Free {ovl = SOME _, ...} => B.defaultVar r
        | Free {sorts, ...} => if List.exists (fn s => s = "RowType") (SpecUnify.sortNames sorts) then (case !openRow of NONE => openRow := SOME r | _ => ()) else ()
        | _ => ()) (SpecUnify.freeVars t);
      case !openRow of
        SOME _ => if !SpecUnify.rowsSharedRef then NONE
                  else SOME "unresolved flexible record: the declaration does not determine the fields (restriction 4.11.flexible)"
      | NONE => NONE
    end
  (* reading 4.11.program: the rows rule 38 left open, collected at every settle and checked once the whole program has
     elaborated: a row still open then, or a generalised one no use has closed (its group has no label set), is the
     error Rune reports at the pattern row *)
  val openRowsSeen : (int * term) list ref = ref []
  fun unresolvedRow (rho : term) : bool =
    let val (_, tail) = SpecUnify.rowOf rho
    in case deref tail of
         Var _ => true
       | Con ("tyvar", [Str n]) =>
           if String.isPrefix "'row#" n then
             (case Int.fromString (String.extract (n, 5, NONE)) of
                SOME g => not (isSome (SpecUnify.groupLabels (SpecUnify.groupVar g)))
              | NONE => true)
           else false
       | _ => false
    end
  fun checkOpenRows () : (int * string) option =
    (case List.find (fn (_, rho) => unresolvedRow rho) (!openRowsSeen) of
       SOME (pos, _) => SOME (pos, "unresolved flexible record: cannot determine the full set of fields")
     | NONE => NONE)

  (* ---- reading E.classes: the constants of the types in the overloading classes ----
     The form of a type's constants: `bits N` (a constant of the kind is checked against N bits: int and word 63, Int64.int
     and Word64.word 64, char and string 8, the library's types what their `_overload` says) or `via LONGVID` (the
     library's function reads the constant's text where it is evaluated).  The constants typed in a top-level
     declaration (Builtins.sconRecords) are checked at its end (settle) and, for the via form, rewritten when the
     declaration crosses into the dynamic semantics (crossing): the constant's value is the function's result. *)
  val literalForms : (string * string) list ref = ref []
  fun literalForm (key : string) : string option = (case List.find (fn (k, _) => k = key) (!literalForms) of SOME (_, f) => SOME f | NONE => NONE)
  fun setLiteralForm (key : string, form : string) = literalForms := (key, form) :: List.filter (fn (k, _) => k <> key) (!literalForms)
  (* the meaning of the overloaded identifiers of Figure 27 at the types the library added (reading E.classes): the key of
     a type |-> {vid |-> v}, the structure's own values (Rune's compiler binds + at Int8.int to Int8.+); for Int64.int and
     Word64.word the basic values of their primitives, as Rune's compiler has them (src/elab/overload.sml) *)
  val opsTable : term ref = ref (Map ME)
  fun opsOf (key : string) : term option = (case deref (!opsTable) of Map m => mapFind (m, Str key) | _ => NONE)
  fun setOps (key : string, ops : (string * term) list) =
    opsTable := Map (mapInsert ((case deref (!opsTable) of Map m => m | _ => ME), Str key, mapOf (List.map (fn (v, t) => (Str v, t)) ops)))
  (* the operators of a kind a registered type must implement (Overload.operators) *)
  val comparisons = ["<", "<=", ">", ">="]
  fun operators "int" = ["+", "-", "*", "div", "mod", "~", "abs"] @ comparisons
    | operators "word" = ["+", "-", "*", "div", "mod", "~"] @ comparisons
    | operators "real" = ["+", "-", "*", "/", "~", "abs"] @ comparisons
    | operators _ = comparisons
  val primOps = [("+", "add"), ("-", "sub"), ("*", "mul"), ("div", "div"), ("mod", "mod"), ("~", "neg"), ("abs", "abs"), ("<", "lt"), ("<=", "le"), (">", "gt"), (">=", "ge")]
  (* the forms of the types the basis sections declare: the book's types, and int64 and word64 when a layer's class names them *)
  fun initLiteralForms () =
    (List.app setLiteralForm [("int", "bits 63"), ("word", "bits 63"), ("char", "bits 8"), ("string", "bits 8")];
     List.app (fn cls => List.app (fn k => case (keyName k, literalForm k) of
                                              ("int64", NONE) => (setLiteralForm (k, "bits 64");
                                                                  setOps (k, List.map (fn (v, suffix) => (v, Con ("BasVal", [Str ("int64_" ^ suffix)]))) (List.filter (fn (v, _) => List.exists (fn o' => o' = v) (operators "int")) primOps)))
                                            | ("word64", NONE) => (setLiteralForm (k, "bits 64");
                                                                   setOps (k, List.map (fn (v, suffix) => (v, Con ("BasVal", [Str ("word64_" ^ suffix)]))) (List.filter (fn (v, _) => List.exists (fn o' => o' = v) (operators "word")) primOps)))
                                            | _ => ()) (B.classMembers cls)) ["Int", "Word"])
  val classesExtend = ref false          (* reading E.classes in force: the library may extend a class *)
  val settledScons : (int * term * term) list ref = ref []     (* the constants of the declaration just settled: position, constant, type *)
  val settledOvls : (int * string * term) list ref = ref []    (* the overloaded identifiers of the declaration just settled: position, identifier, type *)
  fun sconText (sc : term) : string =       (* the text a via function reads: Rune's (src/core/matchcomp.sml, sconExp) *)
    let fun digits (i : IntInf.int) = if IntInf.< (i, zero) then "~" ^ IntInf.toString (IntInf.~ i) else IntInf.toString i
    in case deref sc of
         Con ("scon", [Str "int", Int i]) => digits i
       | Con ("scon", [Str "word", Int w]) => digits w
       | Con ("scon", [Str "real", Str r]) => r
       | Con ("scon", [Str "string", Str s]) => Scon.text (List.map Char.ord (String.explode s))
       | Con ("scon", [Str "wstring", Con ("codes", cs)]) => Scon.text (List.map (fn c => case deref c of Int n => IntInf.toInt n | _ => 0) cs)
       | Con ("scon", [Str "char", Int c]) => Scon.escape (IntInf.toInt c)
       | Con ("scon", [Str "wchar", Int c]) => Scon.escape (IntInf.toInt c)
       | _ => ""
    end
  fun sconShown (sc : term) : string =      (* Rune's wording of the constant (src/frontend/ast.sml, sconToString) *)
    case deref sc of
      Con ("scon", [Str "int", Int i]) => IntInf.toString i
    | Con ("scon", [Str "word", Int w]) => "0w" ^ IntInf.toString w
    | Con ("scon", [Str "real", Str r]) => r
    | Con ("scon", [Str "string", Str s]) => "\"" ^ String.toString s ^ "\""
    | Con ("scon", [Str "wstring", _]) => "\"" ^ sconText sc ^ "\""
    | Con ("scon", [Str _, Int c]) => "#\"" ^ Scon.escape (IntInf.toInt c) ^ "\""
    | _ => Pretty.scon sc
  fun power2 (n : int) : IntInf.int = IntInf.pow (IntInf.fromInt 2, n)
  (* the check of a constant against the type it resolved to: NONE, or the message of Rune's elaborator *)
  fun checkLiteral (sc : term, ty : term) : string option =
    case deref ty of
      Con ("con", [_, tn]) =>
        (case (deref sc, Option.map (String.tokens Char.isSpace) (literalForm (tyNameKey tn))) of
           (Con ("scon", [Str k, v]), SOME ["bits", n]) =>
             let val n = valOf (Int.fromString n)
                 val tname = tyNameName tn
                 fun out what = SOME (what ^ " constant " ^ sconShown sc ^ " is out of range for the type " ^ tname)
                 fun check (what, x : IntInf.int, lo, hi) = if IntInf.< (x, lo) orelse IntInf.> (x, hi) then out what else NONE
             in case (k, deref v) of
                  ("int", Int i) => check ("integer", i, IntInf.~ (power2 (n - 1)), IntInf.- (power2 (n - 1), one))
                | ("word", Int w) => check ("word", w, zero, IntInf.- (power2 n, one))
                | ("char", Int c) => check ("character", c, zero, IntInf.- (power2 n, one))
                | ("wchar", Int c) => check ("character", c, zero, IntInf.- (power2 n, one))
                | ("wstring", Con ("codes", cs)) => List.foldl (fn (c, acc) => case acc of SOME _ => acc | NONE => check ("string", (case deref c of Int x => x | _ => zero), zero, IntInf.- (power2 n, one))) NONE cs
                | _ => NONE
             end
         | _ => NONE)
    | _ => NONE
  (* the records of the declaration, the newest per position (the static semantics may have typed a constant on a branch
     it then left: the last record is the derivation's) *)
  fun takeScons () : (int * term * term) list =
    let val rs = List.foldl (fn ((p, sc, ty), acc) => if List.exists (fn (q, _, _) => q = p) acc then acc else (p, sc, ty) :: acc) [] (!B.sconRecords)
    in B.sconRecords := []; rs end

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
      val scons = takeScons ()
      val _ = settledScons := scons
      val _ = (settledOvls := List.foldl (fn ((p, vid, v), acc) => if List.exists (fn (q, w, _) => q = p andalso w = vid) acc then acc else (p, vid, v) :: acc) [] (!B.ovlRecords);
               B.ovlRecords := [])
      (* the overloaded variables of the declaration's constants and identifiers that reach no binding of E (a constant
         in a use of an earlier declaration's open row, `!g {x = (), y = 1}`) are defaulted here too, as Rune defaults
         every pending overload of the declaration *)
      val _ = (List.app (fn (_, _, ty) => B.defaultOverloadedIn ty) scons; List.app (fn (_, _, v) => B.defaultOverloadedIn v) (!settledOvls))
      val pendingFail = E.resolvePending ()
      fun rejectAt (pos, reason) = (E.lastFailure := SOME {pos = pos, rule = 0, label = "", inst = 0, text = "", reason = reason, phrase = derivPhrase d}; false)
      fun reject reason = rejectAt (posOfPhrase (derivPhrase d), reason)
      (* reading E.classes: every constant is one its type can hold *)
      val badLiteral = List.foldl (fn ((p, sc, ty), acc) => case acc of SOME _ => acc | NONE => Option.map (fn m => (p, m)) (checkLiteral (sc, ty))) NONE (List.rev scons)
      (* restriction 2.9.bindings, over the derivation where identifier status is known *)
      val dup = SpecExhaust.duplicateBinding d
      val _ = if !SpecUnify.rowsSharedRef then openRowsSeen := !openRowsSeen @ SpecExhaust.openRows d else ()
    in
      case (dup, pendingFail, openRow, badLiteral) of
        (SOME (p, msg), _, _, _) => rejectAt (p, msg)
      | (NONE, SOME (text, reason), _, _) => reject (reason ^ " (delayed side condition " ^ text ^ ")")
      | (NONE, NONE, SOME msg, _) => reject msg
      | (NONE, NONE, NONE, SOME (p, msg)) => rejectAt (p, msg)
      | _ => (if !checkWarnings then List.app (fn (pos, msg) => eprint (Errors.warningLine (pos, msg) ^ "\n")) (SpecExhaust.check d) else ();
              true)
    end

  (* the crossing into the dynamic semantics: the reduced phrase (6.1), with every constant of a via type replaced by
     the value the library's function gives its text, evaluated in the dynamic basis the declaration starts from, and
     every overloaded identifier at a type the library added by the structure's value *)
  val topdecPos = ref 0           (* the position of the declaration being evaluated: an oracle gap met inside the library's code is reported there *)
  fun crossing (ins : term list, sIn : term option, phrase : term) : term * term option =
    let
      val reduced = FromAst.reduce phrase
      val _ = topdecPos := posOfPhrase phrase
      val vias = List.mapPartial (fn (p, sc, ty) =>
                   case deref ty of
                     Con ("con", [_, tn]) =>
                       (case Option.map (String.tokens Char.isSpace) (literalForm (tyNameKey tn)) of
                          SOME ["via", f] => SOME (p, sc, f)
                        | _ => NONE)
                   | _ => NONE) (!settledScons)
      val state = ref sIn
      (* the overloaded identifiers at a type the library added: the structure's value for the identifier *)
      val ops = List.mapPartial (fn (p, vid, ty) =>
                  case deref ty of
                    Con ("con", [_, tn]) =>
                      (case opsOf (tyNameKey tn) of
                         SOME m => (case deref m of Map mm => (case mapFind (mm, Str vid) of SOME v => SOME (p, vid, v) | NONE => NONE) | _ => NONE)
                       | NONE => NONE)
                  | _ => NONE) (!settledOvls)
    in
      if List.null vias andalso List.null ops then (reduced, sIn)
      else
        let
          val env = (case ins of [bd] => B.envOfAny bd | _ => raise E.EngineError "the crossing's basis")
          fun valueOf (sc : term, f : string) : term =
            let val path = String.fields (fn c => c = #".") f
                val fid = (case path of [x] => Str x | _ => Con ("long", List.map Str path))
                val call = Con ("exp/exp atexp", [Con ("exp/atexp", [Con ("atexp/longvid", [fid])]), Con ("atexp/scon", [Con ("scon", [Str "string", Str (sconText sc)])])])
            in case E.solveFirst ("dynamic/exp", [env], call, !state, 1, 0) of
                 SOME ([v], s', _) => (state := s'; if isPack v then raise E.EngineError ("the constant " ^ sconShown sc ^ " cannot be read by " ^ f) else v)
               | _ => raise E.EngineError ("the constant " ^ sconShown sc ^ " cannot be read by " ^ f)
            end
          fun rewrite (t : term) : term =
            case t of
              Con ("@pos", [Int p, Con ("scon", [k, v])]) =>
                (case List.find (fn (q, _, _) => IntInf.fromInt q = p) vias of
                   SOME (_, sc, f) => Con ("@pos", [Int p, Con ("scon", [k, v, valueOf (sc, f)])])
                 | NONE => t)
            | Con ("@pos", [Int p, Con ("exp/atexp", [Con ("atexp/longvid", [Str vid])])]) =>
                (case List.find (fn (q, w, _) => IntInf.fromInt q = p andalso w = vid) ops of
                   SOME (_, _, v) => Con ("@pos", [Int p, Con ("exp/atexp", [Con ("atexp/scon", [Con ("scon", [Str "op", Str vid, v])])])])
                 | NONE => t)
            | Con (c, xs) => Con (c, List.map rewrite xs)
            | _ => t
          val r = rewrite reduced
        in (r, !state) end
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
            E.reduceHook := crossing)

  (* ---- the program as the phrase of Chapter 8: topdec ; topdec ; ... ---- *)
  val none = Con ("<>", [])
  fun some x = Con ("<>", [x])
  (* a topdec the front end rejected (a restriction of 2.9 or 3.5 in fromast.sml, or a _prim the run does not allow):
     the engine fails its elaboration with the message (engine.sml, solve) *)
  fun rejectedTerm (pos : int, msg : string) : term = withPos (pos, Con ("topdec/rejected", [Int (IntInf.fromInt pos), Str msg]))
  fun topdecTerm (td : FromAst.topdec) : term =
    let fun wrap (inner, t) = withPos (posOfPhrase inner, t)
    in case td of
         FromAst.TopDec d => wrap (d, Con ("topdec/strdec <topdec>", [wrap (d, Con ("strdec/dec", [d])), none]))
       | FromAst.TopStrDec sd => wrap (sd, Con ("topdec/strdec <topdec>", [sd, none]))
       | FromAst.TopSigDec sg => wrap (sg, Con ("topdec/sigdec <topdec>", [sg, none]))
       | FromAst.TopFunBind f => wrap (f, Con ("topdec/fundec <topdec>", [wrap (f, Con ("fundec/functor funbind", [f])), none]))
       | FromAst.TopOverload {pos, ...} => rejectedTerm (pos, "not supported by the oracle: _overload here")
    end
  fun programTerm (tds : term list) : term =
    case tds of
      [] => raise Fail "empty program"
    | [td] => Con ("program/topdec ; <program>", [td, none])
    | td :: rest => Con ("program/topdec ; <program>", [td, some (programTerm rest)])
  (* the chains of Figure 8: the members between two semicolons, each converted as a topdec of its own (specparse.sml,
     topdecsOf, which flags a member that continues the chain before it), nested back into the book's one topdec
     `strdec <topdec>` so that rules 87 and 187 see the chain as a whole; a member the front end rejected ends its chain
     (the members before it elaborate first, as the rule's premises do, and the rejection is the chain's failure) *)
  val chainReading = ref true          (* reading 8.chain (the book's): a chain is one topdec; 8.declarations (Rune's): each member its own *)
  fun chains (tds : (bool * term) list) : term list =
    if not (!chainReading) then List.map #2 tds else
    let
      fun isRejected t = (case deref t of Con ("topdec/rejected", _) => true | _ => false)
      fun withTail (t : term, tail : term) : term =
        (case t of
           Con ("@pos", [p, inner]) => Con ("@pos", [p, withTail (inner, tail)])
         | Con (c, [x, _]) => Con (c, [x, some tail])
         | _ => t)
      fun nest [] = raise Fail "chains: empty"
        | nest [t] = t
        | nest (t :: rest) = if isRejected t then t else withTail (t, nest rest)
      fun group ([], cur, acc) = List.rev (List.map (fn c => nest (List.rev c)) (if List.null cur then acc else cur :: acc))
        | group ((cont, t) :: more, cur, acc) =
            if cont andalso not (List.null cur) then group (more, t :: cur, acc)
            else group (more, [t], if List.null cur then acc else cur :: acc)
    in group (tds, [], []) end

  (* reading 8.batch in Rune's form: the whole program is elaborated before any of it runs, so a rejected program prints
     nothing.  The driver elaborates every topdec first (B_STAT |- topdec => B_STAT' by rules 87-89, each settling as it
     would under the Programs rules) and keeps the derivations; the Programs rules then take each |-STAT premise's
     derivation from this memo (engine.sml, staticMemo) instead of elaborating again, with the records the crossing
     into the dynamic semantics needs (settledScons, settledOvls).  The library's files are run without the pass. *)
  val prepass = ref false
  val memo : (int * term list * E.deriv * (int * term * term) list * (int * string * term) list) list ref = ref []
  fun elaborateAll (bs : term, tds : term list) : bool =        (* false: a topdec failed, lastFailure says where *)
    let fun go (_, []) = true
          | go (bs, td :: rest) =
              (E.dynamicPhase := false; E.lastFailure := NONE;
               case (E.solveFirst ("static/topdec", [bs], td, NONE, 1, posOfPhrase td) handle E.SettleFailed => NONE) of
                 SOME ([bs'], _, d) => (memo := !memo @ [(posOfPhrase td, [bs'], d, !settledScons, !settledOvls)];
                                        (* rule 87's B'' is the declaration's own bindings; the next topdec sees B (+) B'' (rule 189) *)
                                        go (B.oplus (bs, bs'), rest))
               | SOME _ => raise E.EngineError "the topdec's outputs"
               | NONE => false)
    in go (bs, tds) end
  fun memoLookup (key : string, phrase : term) : (term list * term option * E.deriv) option =
    if key <> "static/topdec" then NONE
    else (case !memo of
            (p, outs, d, scons, ovls) :: rest =>
              (* the Programs rules elaborate the topdecs in program order, so the head is the one asked for; its
                 position is checked when the phrase carries one *)
              if p = posOfPhrase phrase orelse not (isSome (posOf phrase)) then (memo := rest; settledScons := scons; settledOvls := ovls; SOME (outs, NONE, d))
              else (eprint ("runespec: internal: the memo of reading 8.batch is out of step at " ^ Errors.position p ^ "\n"); NONE)
          | [] => NONE)

  (* rules 187-189 from their text: s, (B_STAT, B_DYN) |- program => B', s'; NONE when the program has no derivation
     (under 8.batch the hooks have raised Rejected or Uncaught before that) *)
  fun program (bs : term, bd : term, s : term, tds : term list) : (term * term * term) option =
    case tds of
      [] => SOME (bs, bd, s)
    | _ =>
        let
          val _ = (phaseMark := now (); attemptMark := !E.attempts; E.dynamicPhase := false)
          val _ = if !batch andalso !prepass then
                    (memo := [];
                     if elaborateAll (bs, tds) then () else (let val (pos, msg) = failureLine () in raise Rejected (pos, msg) end);
                     (case checkOpenRows () of SOME (pos, msg) => raise Rejected (pos, msg) | NONE => ());
                     staticMs := !staticMs + (now () - !phaseMark); staticAttempts := !staticAttempts + (!E.attempts - !attemptMark);
                     phaseMark := now (); attemptMark := !E.attempts;
                     E.staticMemo := memoLookup)
                  else ()
          val result =
            (case E.solveFirst ("programs/program", [s, Con ("tuple", [bs, bd])], programTerm tds, NONE, 0, 0) of
               SOME ([b', s'], _, d) =>
                 (programDeriv := SOME d;
                  case deref b' of Con ("tuple", [bs', bd']) => SOME (bs', bd', s') | _ => raise E.EngineError "the program's basis is not a pair")
             | SOME _ => raise E.EngineError "the program's outputs"
             | NONE => NONE)
            handle e => (E.staticMemo := (fn _ => NONE); raise e)
          val _ = E.staticMemo := (fn _ => NONE)
        in result end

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

  (* ---- --deviations --out DIR [--exhibits FILE]: the generated tables of M10 (docs/generated/spec), consumed by
     scripts/check-docs.sh: deviations.md, one row per reading a layer over the base replaces or adds, with the book's
     section, the reading replaced (the book's or the sml97 layer's), the layer's, and the programs that show it (the
     reading's `section`, `programs` and `book` lines, docs/spec.md); appendix-b.md, the eighteen cases of Appendix B
     (specparse.sml, cases) with the `parsing` line of the loaded spec that settles each and the programs that exhibit
     it, from the exhibits file tests/spec/parse-compare.sh writes (`NAME CASE ...` per program). ---- *)
  val deviations = ref false
  val exhibitsPath = ref ""
  fun deviationsReport (dir : string) : string =
    let
      fun write (name : string, text : string) =
        let val f = TextIO.openOut (dir ^ "/" ^ name) in TextIO.output (f, text); TextIO.closeOut f end
      fun cell s = String.translate (fn #"|" => "\\|" | #"\n" => " " | c => String.str c) s
      fun code s = "`" ^ s ^ "`"
      val baseLayers = List.filter (fn l => #base l = "") (!P.layers)
      val layers = List.filter (fn l => #base l <> "") (!P.layers)
      fun readingNamed n = List.find (fn r => #name r = n) (!P.readings)
      fun firstWord s = (case String.tokens Char.isSpace s of w :: _ => w | [] => "")
      (* the book's section from the name when the reading gives none: 126.rebind is rule 126, 8.batch Chapter 8, E.x Appendix E *)
      fun sectionOf (r : R.reading) =
        if #section r <> "" then #section r
        else let val parts = String.fields (fn c => c = #".") (#name r)
                 val pre = String.concatWith "." (List.take (parts, List.length parts - 1)) handle Subscript => #name r
             in if pre = "E" then "Appendix E"
                else if List.all Char.isDigit (String.explode pre) andalso pre <> "" then (if String.size pre = 1 then "Chapter " ^ pre else "rule " ^ pre)
                else pre end
      fun titled (r : R.reading) = cell (#title r) ^ (if #engine r = "" then "" else " (engine " ^ #engine r ^ ")")
      fun programsOf (r : R.reading) =
        (case String.tokens (fn c => Char.isSpace c orelse c = #",") (#programs r) of
           [] => "--"
         | ps => String.concatWith ", " (List.map code ps))
      (* the layer's readings in the order of its log: a replacement names the new reading first in its `new` text, an
         addition its name after `reading ` *)
      fun rowsOf (l : P.layer) : string list =
        List.mapPartial (fn (kind, old, new) =>
          case kind of
            "reading" =>
              (case List.find (fn (ly, _, n) => ly = #name l andalso #name n = firstWord new) (!P.replaced) of
                 SOME (_, prev, n) =>
                   SOME ("| " ^ code (#name n) ^ " | " ^ cell (sectionOf n) ^ " | " ^ code (#name prev) ^ " " ^ titled prev ^ " | " ^ titled n ^ " | " ^ programsOf n ^ " |")
               | NONE => NONE)
          | "adds" =>
              if String.isPrefix "reading " old then
                (case readingNamed (firstWord (String.extract (old, 8, NONE))) of
                   SOME n => SOME ("| " ^ code (#name n) ^ " | " ^ cell (sectionOf n) ^ " | " ^ (if #book n = "" then "(the book is silent)" else cell (#book n)) ^ " | " ^ titled n ^ " | " ^ programsOf n ^ " |")
                 | NONE => NONE)
              else NONE
          | _ => NONE) (!(#log l))
      val specList = String.concatWith " " (!P.files)
      val dev =
        "# Deviations: the readings of the layers\n\n" ^
        "Generated by `runespec " ^ specList ^ " --deviations` (`make spec`; `make check-spec` compares it); do not edit.\n" ^
        "One row per reading a layer over the base (" ^ String.concatWith ", " (List.map #name baseLayers) ^ ") replaces or adds: " ^
        "the reading's name, the book's section or rule, the reading of the book or of the sml97 layer that it replaces " ^
        "(with the engine's form, docs/spec.md `reading`), the layer's reading, and the programs that show the difference " ^
        "(`tests/lang`, `tests/errors`, or `defects/NAME` for `tests/spec/defects/NAME.sml`). " ^
        "`scripts/check-docs.sh` holds the Deviations table of `docs/language.md` to these names.\n\n" ^
        String.concat (List.map (fn l =>
          "## Layer " ^ #name l ^ " (" ^ String.concatWith " " (!(#files l)) ^ ")\n\n" ^
          "| Reading | Section | The book, or the " ^ #base l ^ " layer | " ^ #name l ^ " | Shown by |\n|---|---|---|---|---|\n" ^
          String.concatWith "\n" (rowsOf l) ^ "\n\n") layers)
      (* the exhibits: NAME CASE CASE ... per line *)
      val exhibits : (string * string list) list =
        if !exhibitsPath = "" then []
        else let val f = TextIO.openIn (!exhibitsPath)
                 fun lines acc = (case TextIO.inputLine f of
                                    NONE => List.rev acc
                                  | SOME l => (case String.tokens Char.isSpace l of
                                                 n :: cs => if String.isPrefix "#" n then lines acc else lines ((n, cs) :: acc)
                                               | [] => lines acc))
                 val r = lines []
             in TextIO.closeIn f; r end
      fun exhibiting (code' : string) : string list =
        let fun ins (x, []) = [x] | ins (x, y :: ys) = if x <= y then x :: y :: ys else y :: ins (x, ys)
        in List.foldl ins [] (List.mapPartial (fn (n, cs) => if List.exists (fn c => c = code') cs then SOME n else NONE) exhibits) end
      fun programsCell (code' : string) =
        (case exhibiting code' of
           [] => if List.null exhibits then "--" else "none"
         | ps => let val n = List.length ps
                 in if n > 8 then Int.toString n ^ " programs (" ^ String.concatWith ", " (List.map code (List.take (ps, 5))) ^ ", ...)"
                    else String.concatWith ", " (List.map code ps) end)
      fun parsingLinesOf (kind : string) =
        String.concatWith "; " (List.map (fn pl => code (#kind pl ^ " " ^ #text pl)) (List.filter (fn pl => #kind pl = kind) (!P.parsing)))
      fun settledBy (by : string) =
        let val k = firstWord by
        in if List.exists (fn x => x = k) P.parsingKinds then (cell by, parsingLinesOf k) else (cell by, "--") end
      val appb =
        "# Appendix B: the checklist\n\n" ^
        "Generated by `runespec " ^ specList ^ " --deviations" ^ (if !exhibitsPath = "" then "" else " --exhibits " ^ !exhibitsPath) ^ "` (`make spec`; `make check-spec` compares it); do not edit.\n" ^
        "The eighteen cases where Appendix B's grammar with its notes gives a program no tree or more than one " ^
        "(`spec/notes/M6-parser.md`; `runespec --parse-report` names them per program), the `parsing` line of the " ^
        "specification that settles each (docs/spec.md, `parsing`) or what settles it instead, and the programs of " ^
        "`tests/lang`, `tests/errors` and `tests/spec/ext` whose tree exhibits the case" ^
        (if !exhibitsPath = "" then "" else " (from `" ^ !exhibitsPath ^ "`, written by `tests/spec/parse-compare.sh`)") ^ ".\n\n" ^
        "| # | The case | Settled by | The `parsing` line | Programs |\n|---|---|---|---|---|\n" ^
        String.concatWith "\n" (List.map (fn (c, what, by) =>
          let val (byText, lines) = settledBy by
          in "| " ^ c ^ " | " ^ cell what ^ " | " ^ byText ^ " | " ^ lines ^ " | " ^ programsCell c ^ " |" end) SpecParse.cases) ^ "\n"
    in
      write ("deviations.md", dev); write ("appendix-b.md", appb);
      "deviations: " ^ dir ^ "/deviations.md (" ^ Int.toString (List.foldl (fn (l, n) => n + List.length (rowsOf l)) 0 layers) ^ " rows), " ^
      dir ^ "/appendix-b.md (" ^ Int.toString (List.length SpecParse.cases) ^ " cases" ^ (if List.null exhibits then "" else ", " ^ Int.toString (List.length exhibits) ^ " programs") ^ ")"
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

  (* ---- parsing: Rune's lexer and parser; their errors are rejections with Rune's wording ---- *)
  fun parseProgram (file : Source.file, fix : Fixity.env) : Ast.program * Fixity.env =
    Parser.parseTokensWith (Lexer.tokenize file, fix)

  (* ---- the program's front end: the reference parser of the spec (--parser spec), or Rune's lexer and parser with
     fromast.sml's conversion (--parser rune); the file's topdecs come as thunks, each of which may raise FromAst.Rejected
     (a restriction of 2.9 or 3.5, or Rune's _overload in a program), and the fixity environment after the file carries on;
     a lexical or syntax error rejects the whole file.  The reference parser starts from the environment Rune's parser
     left after the library (the image's), converted. ---- *)
  datatype fixstate = RuneFix of Fixity.env | SpecFix of SpecParse.fixenv
  fun specFixOf (fix : Fixity.env) : SpecParse.fixenv =
    SpecParse.extend (SpecParse.emptyEnv,
                      List.rev (List.map (fn (n, Fixity.Nonfix) => (n, NONE) | (n, Fixity.Infix p) => (n, SOME (p, false)) | (n, Fixity.Infixr p) => (n, SOME (p, true))) (#list fix)))
  fun fixstateOf (fix : Fixity.env) : fixstate = if !parser = "rune" then RuneFix fix else SpecFix (specFixOf fix)
  fun frontEnd (file : Source.file, fs : fixstate) : (bool * (unit -> term)) list * fixstate =
    case fs of
      RuneFix fix =>
        let val (prog, fix') = Parser.parseTokensWith (Lexer.tokenize file, fix)
            fun one (d : Ast.dec) () =
              (case FromAst.topdec d of
                 FromAst.TopOverload {pos, ...} =>
                   raise FromAst.Rejected (pos, if !allowPrim then "not supported by the oracle: _overload in a program (the library's declarations are)"
                                                else "_overload is only allowed when compiling with --allow-prim")
               | td => topdecTerm td)
            (* Rune's parser keeps no chains: every declaration is a topdec of its own *)
        in (List.map (fn d => (false, one d)) prog, RuneFix fix') end
    | SpecFix fix =>
        let val (thunks, fix') = SpecParse.parseFile (file, fix)
        in (thunks, SpecFix fix') end

  (* ---- --parse-compare: the program through both parsers, the phrase terms compared without and with positions ---- *)
  datatype side = Terms of term list | Rejects of int * string
  fun sideOf (file : Source.file, fs : fixstate) : side =
    (FromAst.selCounter := 0; FromAst.scope := []; FromAst.sigTable := []; SpecParse.sigTable := [];
     let val (thunks, _) = frontEnd (file, fs)
     in Terms (List.map (fn (_, th) => th () handle FromAst.Rejected (p, m) => rejectedTerm (p, m)) thunks) end)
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
      val ok =
        (case (rune, spec) of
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
         | (Terms _, Rejects (q, m)) => (line ("spec rejects, rune parses: " ^ Errors.position q ^ " " ^ m); false))
      (* a second line: the cases of Appendix B the spec's tree exhibits (tests/spec/parse-compare.sh collects them into
         tests/spec/appendix-b-exhibits.txt for --deviations) *)
      val _ = (case spec of Terms _ => line ("exhibits " ^ String.concatWith " " (SpecParse.exhibits ())) | _ => ())
    in ok end

  (* ---- the library: a file of SML run through the rules before the program ----
     What the compiler's driver does with the files of lib/basis/MANIFEST (src/driver/main.sml): `_prim` allowed, and the
     `_overload` declarations applied where they stand, between the top-level declarations before and after them. *)
  exception LibraryFailed of string
  type loaded = {bs : term, bd : term, s : term, fix : Fixity.env, known : string list}
  val fileStaticMs = ref 0.0 val fileDynMs = ref 0.0      (* --count: the time the library's files took *)

  (* reading E.classes: `_overload kind Strid [bits | via f]` adds the type Strid.kind to the class of the kind, with the form
     of its constants *)
  fun applyOverload (bs : term, bd : term, {kind, strid, literal, pos} : {kind : string, strid : string list, literal : Ast.ovliteral, pos : int}) : unit =
    let
      fun fail m = raise Rejected (pos, m)
      val _ = if !classesExtend then () else fail "not supported by the oracle: _overload (reading E.classes is not in force)"
      val cls = (case kind of "int" => "Int" | "word" => "Word" | "real" => "Real" | "char" => "Char" | "string" => "String" | _ => fail ("_overload: unknown kind " ^ kind))
      val name = String.concatWith "." strid
      val longid = Con ("long", List.map Str strid @ [Str kind])
      val ts = (B.lookupTE (B.envOfAny bs, longid) handle B.Undefined m => fail (m))
      val tn = (case deref ts of
                  Con ("tuple", [theta, _]) =>
                    (case deref theta of
                       Atom ("t", _) => theta
                     | Con ("Lambda", [Con ("tys", []), body]) => (case deref body of Con ("con", [Con ("tys", []), t]) => t | _ => fail ("_overload: " ^ name ^ "." ^ kind ^ " is not a type name"))
                     | _ => fail ("_overload: " ^ name ^ "." ^ kind ^ " is not a type name"))
                | _ => fail ("_overload: structure " ^ name ^ " has no type " ^ kind))
      val key = tyNameKey tn
      val form = (case literal of Ast.OvBits n => "bits " ^ Int.toString n | Ast.OvVia (path, f) => "via " ^ String.concatWith "." (path @ [f]))
      (* the structure's values for the operators of the kind, as the dynamic basis has them now *)
      fun valueOf (vid : string) : term =
        (case B.lookupVE (B.envOfAny bd, Con ("long", List.map Str strid @ [Str vid])) of
           Con ("tuple", [v, _]) => v
         | _ => fail ("_overload: " ^ name ^ "." ^ vid ^ " is not a top-level value"))
        handle B.Undefined _ => fail ("_overload: " ^ name ^ "." ^ vid ^ " is not a top-level value")
    in
      if isSome (literalForm key) andalso B.classMembers cls <> [] andalso List.exists (fn m => m = key) (B.classMembers cls) then ()      (* registered already (structure Int64 = Int) *)
      else (ignore (B.extendClass (cls, key)); setLiteralForm (key, form); setOps (key, List.map (fn v => (v, valueOf v)) (operators kind)))
    end

  (* the file's declarations, run as a program from the loaded bases: the batches between the _overload declarations *)
  fun loadLibraryFile (path : string, l : loaded) : loaded =
    let
      val file = Source.load path handle IO.Io _ => raise LibraryFailed ("cannot read " ^ path)
      val () = Errors.file := SOME file
      val (prog, fix) = parseProgram (file, #fix l) handle Error.CompileError (sp, m) => raise LibraryFailed (Error.format (sp, m))
      val () = (batch := true; E.keepProgDeriv := false)
      fun run (bs, bd, s, tds : term list) =
        if List.null tds then (bs, bd, s)
        else (case program (bs, bd, s, List.rev tds) of
                SOME r => r
              | NONE => raise LibraryFailed (Errors.errorLine (failureLine ())))
      fun go ([], bs, bd, s, known, batchTds) = let val (bs, bd, s) = run (bs, bd, s, batchTds) in {bs = bs, bd = bd, s = s, fix = fix, known = known} end
        | go (d :: ds, bs, bd, s, known, batchTds) =
            (case FromAst.topdec d of
               FromAst.TopOverload ov =>
                 let val (bs, bd, s) = run (bs, bd, s, batchTds)
                 in applyOverload (bs, bd, ov); go (ds, bs, bd, s, known, []) end
             | td =>
                 let val t = topdecTerm td
                     val new = List.filter (fn n => not (List.exists (fn k => k = n) known)) (!FromAst.primsUsed)
                     val _ = (case List.filter (fn n => not (Basis.hasPrim n)) new of [] => () | m :: _ => raise LibraryFailed (Errors.errorLine (posOfPhrase t, "unknown primitive '" ^ m ^ "'")))
                     val (bs, bd) = if List.null new then (bs, bd) else Basis.withPrims (bs, bd, new)
                 in go (ds, bs, bd, s, new @ known, t :: batchTds) end)
    in
      go (prog, #bs l, #bd l, #s l, #known l, [])
      handle FromAst.Rejected (p, m) => raise LibraryFailed (Errors.errorLine (p, m))
           | Rejected (p, m) => raise LibraryFailed (Errors.errorLine (p, m))
           | Uncaught pk => raise LibraryFailed (uncaughtLine pk)
           | E.UnsupportedAt (p, n) => raise LibraryFailed (Errors.errorLine (p, "oracle gap: unsupported primitive " ^ n))
    end

  fun fmt1 x = Real.fmt (StringCvt.FIX (SOME 1)) x
  fun loadLibrary (dir : string, l : loaded) : loaded * string list =
    let
      val entries = BasisManifest.readManifest dir handle BasisManifest.Usage m => raise LibraryFailed m
      val (final, files) = List.partition (fn e => #when e = BasisManifest.Final) entries
      val l = List.foldl (fn (e, l) =>
                let val t0 = now () val (s0, d0) = (!staticMs, !dynMs)
                    val l' = loadLibraryFile (BasisManifest.path e, l)
                in if !count then eprint ("basis: " ^ #file e ^ " " ^ fmt1 (now () - t0) ^ " ms (static " ^ fmt1 (!staticMs - s0) ^ ", dynamic " ^ fmt1 (!dynMs - d0) ^ ")\n") else ();
                   l' end) l files
    in (l, List.map BasisManifest.path final) end

  fun main (_ : string, args : string list) : OS.Process.status =
    let
      fun parse ([], acc, oargs) = (List.rev acc, List.rev oargs)
        | parse ("--derive" :: "static" :: r, acc, oa) = (deriveStatic := true; parse (r, acc, oa))
        | parse ("--derive" :: "dyn" :: r, acc, oa) = (deriveDyn := true; parse (r, acc, oa))
        | parse ("--derive" :: "both" :: r, acc, oa) = (deriveStatic := true; deriveDyn := true; parse (r, acc, oa))
        | parse ("--derive-full" :: r, acc, oa) = (Deriv.full := true; E.keepBinds := true; parse (r, acc, oa))
        | parse ("--hol" :: r, acc, oa) = (prover := "hol"; parse (r, acc, oa))
        | parse ("--rocq" :: r, acc, oa) = (prover := "rocq"; parse (r, acc, oa))
        | parse ("--lean" :: r, acc, oa) = (prover := "lean"; parse (r, acc, oa))
        | parse ("--isabelle" :: r, acc, oa) = (prover := "isabelle"; parse (r, acc, oa))
        | parse ("--rules" :: rs :: r, acc, oa) = (ruleSet := rs; parse (r, acc, oa))
        | parse ("--replay" :: p :: r, acc, oa) = (replay := p; parse (r, acc, oa))
        | parse ("--latex" :: r, acc, oa) = (latexDoc := true; parse (r, acc, oa))
        | parse ("--book-sources" :: d :: r, acc, oa) = (bookSources := d; parse (r, acc, oa))
        | parse ("--book-prose" :: r, acc, oa) = (bookProse := true; parse (r, acc, oa))
        | parse ("--errata" :: r, acc, oa) = (errata := true; parse (r, acc, oa))
        | parse ("--names" :: f :: r, acc, oa) = (namesPath := f; parse (r, acc, oa))
        | parse ("--out" :: d :: r, acc, oa) = (outDir := d; parse (r, acc, oa))
        | parse ("--prelude" :: f :: r, acc, oa) = (preludePath := f; parse (r, acc, oa))
        | parse ("--basis" :: d :: r, acc, oa) = (basisDir := d; parse (r, acc, oa))
        | parse ("--image" :: f :: r, acc, oa) = (imagePath := f; parse (r, acc, oa))
        | parse ("--write-image" :: f :: r, acc, oa) = (writeImage := f; parse (r, acc, oa))
        | parse ("--gen-apply" :: f :: r, acc, oa) = (genApply := f; parse (r, acc, oa))
        | parse ("--derive-cap" :: n :: r, acc, oa) = (E.dynDerivCap := valOf (Int.fromString n); parse (r, acc, oa))
        | parse ("--count" :: r, acc, oa) = (count := true; parse (r, acc, oa))
        | parse ("--trace-defines" :: r, acc, oa) = (Defines.debug := true; parse (r, acc, oa))
        | parse ("--trace" :: r, acc, oa) = (E.trace := true; parse (r, acc, oa))
        | parse ("--static-only" :: r, acc, oa) = (staticOnly := true; parse (r, acc, oa))
        | parse ("--no-prelude" :: r, acc, oa) = (noPrelude := true; parse (r, acc, oa))
        | parse ("--check-spec" :: r, acc, oa) = (checkSpec := true; parse (r, acc, oa))
        | parse ("--layers" :: r, acc, oa) = (layersOnly := true; parse (r, acc, oa))
        | parse ("--deviations" :: r, acc, oa) = (deviations := true; parse (r, acc, oa))
        | parse ("--exhibits" :: f :: r, acc, oa) = (exhibitsPath := f; parse (r, acc, oa))
        | parse ("--allow-prim" :: r, acc, oa) = (allowPrim := true; parse (r, acc, oa))
        | parse ("--parser" :: p :: r, acc, oa) = (if p = "spec" orelse p = "rune" then parser := p else die "runespec: --parser takes spec or rune\n"; parse (r, acc, oa))
        | parse ("--parse-report" :: r, acc, oa) = (parseReport := true; parse (r, acc, oa))
        | parse ("--parse-compare" :: r, acc, oa) = (parseCompare := true; parse (r, acc, oa))
        | parse ("--self-parse" :: r, acc, oa) =
            (* the .rs files after it are the files checked, not spec files to load; the options among them are read *)
            let val (files, opts) = List.partition (fn a => String.isSuffix ".rs" a) r
            in selfParse := SOME files; parse (opts, acc, oa) end
        | parse ("--oracle" :: r, acc, oa) = (oracle := true; (List.rev acc, r))
        | parse (x :: r, acc, oa) = parse (r, x :: acc, oa)
      val (files, oargs) = parse (args, [], [])
      val () = if !genApply = "" then ()
               else ((print (GenApply.generate (!genApply)); TextIO.flushOut TextIO.stdOut; OS.Process.exit OS.Process.success)
                     handle IO.Io {name, ...} => die ("runespec: cannot read " ^ name ^ "\n") | Fail m => die (m ^ "\n"))
      val (specPaths, progs) = List.partition (fn f => String.isSuffix ".rs" f) files
      val progPath = (case progs of [pp] => SOME pp | [] => NONE
                      | _ => die "usage: runespec SPEC.rs ... [PROG.sml] [--check-spec] [--layers] [--deviations --out DIR [--exhibits FILE]] [--derive static|dyn|both] [--count] [--static-only] [--basis DIR] [--image FILE] [--write-image FILE] [--prelude FILE] [--allow-prim] [--hol|--rocq|--lean|--isabelle [--rules RULES] --out DIR] [--replay hol --out DIR] [--derive-full] [--gen-apply CENSUS] [--latex --out DIR [--book-sources DIR] [--book-prose] [--errata] [--names FILE]] [--oracle [ARGS...]]\n")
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
      val () = initLiteralForms ()
      (* --self-parse: the loaded files are the self-specification; the files named are parsed with its grammar and
         compared with the loader's reading of them (selfparse.sml); --parse-report prints the parse report of each,
         --count the tokens and the time on standard error *)
      val () = (case !selfParse of
                  NONE => ()
                | SOME files =>
                    let val _ = if List.null files then die "runespec: --self-parse needs the .rs files to check\n" else ()
                        val ok = SelfParse.run {files = files, report = !parseReport, count = !count, print = print, eprint = eprint}
                    in TextIO.flushOut TextIO.stdOut; TextIO.flushOut TextIO.stdErr; OS.Process.exit (if ok then OS.Process.success else OS.Process.failure) end)
      val () = if !layersOnly then (layersReport (); TextIO.flushOut TextIO.stdOut; OS.Process.exit OS.Process.success) else ()
      val () = if !deviations then
                 (print (deviationsReport (if !outDir = "" then "docs/generated/spec" else !outDir) ^ "\n"); TextIO.flushOut TextIO.stdOut; OS.Process.exit OS.Process.success)
                 handle IO.Io {name, ...} => die ("runespec: cannot write " ^ name ^ " (--out DIR must exist)\n")
               else ()
      val () = if !checkSpec then (checkSpecReport (); TextIO.flushOut TextIO.stdOut; OS.Process.exit OS.Process.success) else ()
      val () = if !prover = "" then ()
               else (print (Prover.export ((case !prover of "hol" => PIR.HOL | "rocq" => PIR.Rocq | "lean" => PIR.Lean | _ => PIR.Isabelle), !ruleSet,
                                           if !outDir = "" then "spec/generated/" ^ !prover else !outDir) ^ "\n");
                     TextIO.flushOut TextIO.stdOut; OS.Process.exit OS.Process.success)
                    handle Prover.Export m => die (m ^ "\n")
      (* --replay: the static derivations are kept with every node's bindings and written as a proof script after the run *)
      val () = if !replay = "" then () else (deriveStatic := true; E.keepBinds := true)
      (* the document (latex.sml): the name map and the preamble are read from spec/doc beside the spec files *)
      val () = if not (!latexDoc) then ()
               else let val docDir = dirOf (List.hd specPaths) ^ "../doc/"
                        val book = if !bookSources <> "" then !bookSources else (case OS.Process.getEnv "RUNESPEC_BOOK_SOURCES" of SOME d => d | NONE => "")
                    in print (Latex.export {out = if !outDir = "" then "spec/generated/doc" else !outDir, docDir = docDir,
                                            names = if !namesPath = "" then docDir ^ "names.txt" else !namesPath,
                                            bookSources = book, bookProse = !bookProse, errata = !errata} ^ "\n");
                       TextIO.flushOut TextIO.stdOut; OS.Process.exit OS.Process.success
                    end
                    handle Latex.Export m => die (m ^ "\n") | TexNames.Tex m => die (m ^ "\n")
      val quiet = !oracle orelse !parseReport orelse !parseCompare
      val () = if quiet then () else List.app (fn w => eprint ("spec-warning: " ^ w ^ "\n")) (List.rev (!RsParse.warnings))
      val () = if quiet orelse List.null (!RsParse.modeViolations) then () else List.app (fn v => eprint ("mode: " ^ v ^ "\n")) (List.rev (!RsParse.modeViolations))
      val () = E.keepDynDeriv := (!deriveDyn)
      (* the readings in force that the engine and the driver switch on (docs/spec.md, `reading`: the `engine` word):
         8.interactive / 8.batch, 126.rebind's form, E.classes *)
      val programBatch = (case RsParse.engineWordOf ["8.interactive", "8.batch"] of "continue" => false | _ => true)
      val () = chainReading := (RsParse.engineWordOf ["8.chain", "8.declarations"] <> "single")
      val () = E.rebind := (RsParse.engineWord "126.rebind" = "variable")
      val () = classesExtend := (RsParse.engineWord "E.classes" = "extend")
      (* the readings of M10 (spec/rune/rune.rs): the flexible records of 4.11.program, the overloading bound of E.default
         or E.topdec, the type variables of a typbind or datbind (4.4.closed or 4.4.scoped) and of an exbind
         (2.9.exn-tyvars), the identity of exception constructors in 4.11's redundancy (4.11.exn-syntactic or 4.11.exn-names) *)
      val () = SpecUnify.rowsSharedRef := (RsParse.engineWordOf ["4.11.records", "4.11.program"] = "program")
      val () = E.ovlBound := RsParse.engineWordOf ["E.default", "E.topdec"]
      val () = FromAst.closedScoped := (RsParse.engineWord "4.4." = "scoped")
      val () = FromAst.exnTyvarsBound := (RsParse.engineWord "2.9.exn" = "bound")
      val () = SpecExhaust.exnNames := (RsParse.engineWord "4.11.exn" = "names")
      val tLoad = ms ()
      (* --parse-report and --parse-compare: the program's parse alone, from the fixity environment of Rune's initial table
         (the library's own directives would need the image; the programs of the suite use none) *)
      val () =
        if !parseReport orelse !parseCompare then
          let
            val p = (case progPath of SOME p => p | NONE => die "runespec: --parse-report and --parse-compare need a program\n")
            val file = Source.load p handle IO.Io _ => die ("runespec: cannot read " ^ p ^ "\n")
            val () = Errors.file := SOME file
            val ok =
              if !parseReport then
                (SpecParse.report (file, specFixOf Fixity.initial, print)
                 handle Error.CompileError (sp, m) => (print (Error.format (sp, m) ^ "\n"); false))
              else compareSides (p, sideOf (file, RuneFix Fixity.initial), sideOf (file, SpecFix (specFixOf Fixity.initial)))
          in TextIO.flushOut TextIO.stdOut; OS.Process.exit (if ok then OS.Process.success else OS.Process.failure) end
        else ()
      (* the program's primitives and exit (primimpl.sml, the routed OS primitives) *)
      val () = (PrimImpl.progArgs := oargs; PrimImpl.progName := (case progPath of SOME p => p | NONE => "runespec");
                PrimImpl.exitHook := (fn code => exitWith (Word8.fromInt (code mod 256))))
      val l0 : loaded = {bs = Basis.staticBasis (), bd = Basis.dynBasis (), s = Basis.initialState (), fix = Fixity.initial, known = []}
      (* the library: the image, or the files of --basis and --prelude, run through the rules without reports *)
      val (ds, dd) = (!deriveStatic, !deriveDyn)
      val () = (deriveStatic := false; deriveDyn := false; checkWarnings := false)
      val (l, finalFiles) =
        (if !imagePath <> "" then
           let val {static, dynamic, state, ops, literals, prims, fix, finals} = Image.read (!imagePath) handle Image.Image m => die ("runespec: " ^ m ^ " (the image " ^ !imagePath ^ ")\n")
               val () = (literalForms := literals; FromAst.primsUsed := prims; opsTable := ops)
               (* the basis entries of a layer the image was written without (spec/ext/lazy.rs over the harness's image) *)
               val (static, dynamic) = Basis.supplement (static, dynamic)
           in ({bs = static, bd = dynamic, s = state, fix = fix, known = prims}, finals) end
         else
           let val (l, finals) = if !basisDir = "" then (l0, []) else loadLibrary (!basisDir, l0)
               (* with nothing named, the prelude beside the first spec file (spec/sml97/prelude.sml: the Core programs' part
                  of the Basis Library, M3's) when there is one; the harness names the image *)
               val prelude = if !preludePath <> "" then !preludePath
                             else if !basisDir = "" andalso not (!noPrelude) then
                               let val p = dirOf (List.hd specPaths) ^ "prelude.sml" in (TextIO.closeIn (TextIO.openIn p); p) handle IO.Io _ => "" end
                             else ""
               val l = if prelude = "" then l else loadLibraryFile (prelude, l)
           in (l, finals) end)
        handle LibraryFailed m => die ("runespec: the library: " ^ m ^ "\n")
      val tLibrary = ms ()
      val (libStatic, libDyn) = (!staticMs, !dynMs)
      val () = if !writeImage = "" then ()
               else let val t0 = now ()
                        val n = Image.write (!writeImage, #bs l, #bd l, #s l, !opsTable, !literalForms, #known l, #fix l, finalFiles)
                    in eprint ("basis: image " ^ !writeImage ^ ": " ^ Int.toString n ^ " nodes, written in " ^ fmt1 (now () - t0) ^ " ms; the library took " ^
                               tLibrary ^ " ms (static " ^ fmt1 libStatic ^ ", dynamic " ^ fmt1 libDyn ^ ")\n");
                       if isSome progPath then () else (TextIO.flushOut TextIO.stdOut; TextIO.flushOut TextIO.stdErr; OS.Process.exit OS.Process.success) end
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
                 val (thunks, fs') = frontEnd (file, fixstateOf (#fix l))
                 (* every topdec is converted (the restrictions of 2.9 and 3.5 are checked here: a rejected one becomes a
                    phrase whose elaboration fails with the message), the program is the phrase of Chapter 8, and rules
                    187-189 run it from their text under the reading in force (8.batch stops at the first failure) *)
                 val known = ref (#known l)
                 val newPrims = ref []
                 val (bs, bd, s) = (#bs l, #bd l, #s l)
                 fun convert (th : unit -> term) : term =
                   (FromAst.primForms := 0;
                    let val td = th ()
                        (* a program's primitives (Rune: --allow-prim) join the basis as the library's did *)
                        val new = List.filter (fn n => not (List.exists (fn k => k = n) (!known))) (!FromAst.primsUsed)
                    in if !FromAst.primForms = 0 then td
                       else if not (!allowPrim) then rejectedTerm (posOfPhrase td, "_prim is only allowed when compiling with --allow-prim")
                       else if List.null new then td
                       else (case List.filter (fn n => not (Basis.hasPrim n)) new of
                               [] => (known := new @ !known; newPrims := !newPrims @ new; td)
                             | m :: _ => rejectedTerm (posOfPhrase td, "unknown primitive '" ^ m ^ "'"))
                    end)
                   handle FromAst.Rejected (pos, m) => rejectedTerm (pos, m)
                 val tds = chains (List.map (fn (cont, th) => (cont, convert th)) thunks)
                 val () = (prepass := true; openRowsSeen := []; SpecExhaust.exnAliases := [])
                 (* the final file of the library (epilogue.sml: what a program does when it ends) runs after the program,
                    parsed as the library was, from the environment after the program (Rune's parser's) or the library's *)
                 val fixFinal = (case fs' of RuneFix f => f | SpecFix _ => #fix l)
                 val finals = List.concat (List.map (fn f =>
                                let val ff = Source.load f
                                    val (fprog, _) = parseProgram (ff, fixFinal)
                                in List.map (fn d => case FromAst.topdec d of FromAst.TopOverload _ => raise Fail "final" | td => topdecTerm td) fprog end) finalFiles)
                 val () = Errors.file := SOME file
                 val (bs, bd) = if List.null (!newPrims) then (bs, bd) else Basis.withPrims (bs, bd, !newPrims)
                 val result = program (bs, bd, s, tds @ finals)
                 val () = if !replay = "" then (if ds orelse dd then printDerivations () else ())
                          else (Replay.write (!replay, if !outDir = "" then "spec/generated/replay" else !outDir, p, List.map #2 (List.filter (fn (k, _) => k = "static/topdec") (!derivs)))
                                handle Replay.Fail m => die ("replay: " ^ m ^ "\n") | Prover.Export m => die ("replay: " ^ m ^ "\n"))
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
                    | E.UnsupportedAt (_, n) => rejected (Errors.errorLine (!topdecPos, "oracle gap: unsupported primitive " ^ n))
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
                         " ms-load=" ^ tLoad ^ " ms-library=" ^ tPrelude ^ " (static " ^ fmt1 libStatic ^ ", dynamic " ^ fmt1 libDyn ^ ")" ^
                         " ms-static=" ^ Real.fmt (StringCvt.FIX (SOME 1)) (!staticMs) ^ " ms-dynamic=" ^ Real.fmt (StringCvt.FIX (SOME 1)) (!dynMs) ^ " ms-total=" ^ tEnd ^ "\n")
               else ()
    in TextIO.flushOut TextIO.stdOut; TextIO.flushOut TextIO.stdErr; status end
end
