(* Clause compiler from resolved Prolog modules to WAM-lite IR
   (docs/plans/language/prolog.md, D2, D4, and M9a).

   Compiles a `PlModule.resolved_program` (or raw Prolog source text through
   parsing, module resolution, DCG, tabling, and CHR expansion) into a
   `WamLint`-valid `Wam.program` with pre-interned atom and functor tables,
   first-argument indexing, ISO cut levels, control constructs, dynamic
   predicate hooks, determinism and shift-freedom analyses, optional
   `DirectCall` specialization, and source span annotations.

   Area: Compiler and languages *)
signature PL_COMPILE =
sig
  (* ---- Errors and configuration ---- *)

  (* Raised when a Prolog clause, goal, or directive cannot be compiled. *)
  exception CompileError of {span : PlSource.span, kind : string, message : string}

  (* Behaviour for calls targeting undefined predicates. *)
  datatype unknown_mode =
      UnknownError  (* synthesize a stub throwing ISO `existence_error` *)
    | UnknownFail   (* synthesize a stub executing `Wam.Fail` *)

  (* Compilation options controlling expansion and WAM-lite code generation. *)
  type config = {
    moduleConfig : PlModule.config,  (* module mode, parser state, and loader *)
    enableIndexing : bool,           (* emit first-argument `SwitchOn*` tables *)
    enableDirectCalls : bool,        (* rewrite eligible calls to `DirectCall` *)
    enableSpans : bool,              (* emit `Wam.Span` position annotations *)
    expandDcg : bool,                (* expand ISO TS 13211-3 DCG rules *)
    expandTable : bool,              (* expand `:- table/1` and incremental dynamics *)
    expandChr : bool,                (* expand CHR rules and directives *)
    unknown : unknown_mode           (* handling of undefined predicate calls *)
  }

  (* Feature flags gating non-ISO control constructs, built-ins, functional
     dict evaluation, and runtime metadata startup hooks. *)
  type ext_flags = {
    delimited : bool,            (* enable `reset/3`, `shift/1`, `call_continuation/1` *)
    attvar : bool,               (* enable attributed variable built-ins *)
    tabling : bool,              (* enable SLG tabling built-ins *)
    chr : bool,                  (* enable CHR built-ins *)
    swiStrings : bool,           (* enable SWI-7 string built-ins *)
    swiDicts : bool,             (* enable SWI-7 dict built-ins and functional `.` *)
    rationals : bool,            (* enable SWI-7 rational built-ins *)
    registerRuntimeMeta : bool   (* emit startup hooks for ops, modules, and predicate properties *)
  }

  (* Default strict ISO compilation configuration with indexing, direct calls,
     spans, and DCG, tabling, and CHR expansion enabled. *)
  val defaultConfig : config

  (* SWI-Prolog parity configuration using `PlModule.quintusConfig`. *)
  val swiConfig : config

  (* Strict ISO extension flags with all non-ISO extensions disabled. *)
  val strictIsoExtFlags : ext_flags

  (* Extension flags with all SWI-Prolog parity extensions enabled. *)
  val allExtFlags : ext_flags

  (* Compiled WAM-lite program bundled with a query entry point and its free
     variable names in left-to-right order. *)
  type query_program = {
    program : Wam.program,  (* compiled WAM-lite program including `queryPi` *)
    queryPi : Wam.pi,       (* compiled entry procedure for the query goal *)
    vars : string list      (* distinct named free variables of the query *)
  }

  (* Inferred per-parameter usage mode for a compiled procedure. *)
  datatype arg_mode =
      ModeIn   (* argument is inspected or matched as an input *)
    | ModeOut  (* argument receives deterministic/semidet output construction only *)
    | ModeAny  (* bidirectional, polymorphic, or unknown dataflow *)

  (* Inferred determinism and per-argument mode summary for one procedure. *)
  type proc_modes = {
    pi : Wam.pi,            (* procedure indicator *)
    det : Wam.det,          (* inferred determinism (`Det`, `Semidet`, `Nondet`) *)
    args : arg_mode list    (* inferred mode per parameter `0..arity-1` *)
  }

  (* ---- Entry points ---- *)

  (* `compile (cfg, resolved)` compiles `resolved` into a `WamLint`-valid
     `Wam.program`.

     Expands any unexpanded DCG rules, tabling declarations, and CHR rules
     according to `cfg`, compiles all static and dynamic procedures and
     initialization directives, computes shift-freedom and determinism
     fixpoints, and optionally specializes eligible calls to `Wam.DirectCall`.

     Raises: `CompileError` on invalid clauses or goals, or `PlDcg.DcgError`,
     `PlTableExpand.TableError`, or `PlChr.ChrError` on malformed extensions. *)
  val compile : config * PlModule.resolved_program -> Wam.program

  (* `compileWithExt (cfg, ext, resolved)` compiles `resolved` under `cfg` and
     explicit extension flags `ext` into a `WamLint`-valid `Wam.program`.

     Raises: `CompileError` on invalid clauses or goals, or `PlDcg.DcgError`,
     `PlTableExpand.TableError`, or `PlChr.ChrError` on malformed extensions. *)
  val compileWithExt : config * ext_flags * PlModule.resolved_program -> Wam.program

  (* `compileSource (cfg, file, src)` parses, resolves modules, expands, and
     compiles `src` (named `file`) into a `Wam.program`.

     Raises: `PlSource.SyntaxError`, `PlModule.ModuleError`, `PlDcg.DcgError`,
     `PlTableExpand.TableError`, `PlChr.ChrError`, or `CompileError`. *)
  val compileSource : config * string * string -> Wam.program

  (* `compileSourceWithExt (cfg, ext, file, src)` parses, resolves modules,
     expands, and compiles `src` (named `file`) under `cfg` and `ext`.

     Raises: `PlSource.SyntaxError`, `PlModule.ModuleError`, `PlDcg.DcgError`,
     `PlTableExpand.TableError`, `PlChr.ChrError`, or `CompileError`. *)
  val compileSourceWithExt : config * ext_flags * string * string -> Wam.program

  (* `compileWithQuery (cfg, resolved, goalSrc)` compiles `resolved` with an
     extra query procedure taking one argument per named free variable.

     The query goal `goalSrc` is parsed under the entry module's operator table
     and resolved in the entry module. Its free variables appear in `vars` in
     left-to-right first-occurrence order so callers can pass fresh variables
     to `WamInterp.runFirst` or `WamInterp.runAll`.

     Raises: `PlSource.SyntaxError`, `PlModule.ModuleError`, `PlDcg.DcgError`,
     `PlTableExpand.TableError`, `PlChr.ChrError`, or `CompileError`. *)
  val compileWithQuery : config * PlModule.resolved_program * string -> query_program

  (* `compileWithQueryExt (cfg, ext, resolved, goalSrc)` compiles `resolved`
     with a query procedure under `cfg` and explicit extension flags `ext`.

     Raises: `PlSource.SyntaxError`, `PlModule.ModuleError`, `PlDcg.DcgError`,
     `PlTableExpand.TableError`, `PlChr.ChrError`, or `CompileError`. *)
  val compileWithQueryExt : config * ext_flags * PlModule.resolved_program * string -> query_program

  (* `compileSourceWithQuery (cfg, file, src, goalSrc)` parses, resolves,
     expands, and compiles `src` together with query `goalSrc`.

     Raises: `PlSource.SyntaxError`, `PlModule.ModuleError`, `PlDcg.DcgError`,
     `PlTableExpand.TableError`, `PlChr.ChrError`, or `CompileError`. *)
  val compileSourceWithQuery : config * string * string * string -> query_program

  (* `compileWithQueryReport (cfg, resolved, goalSrc)` compiles `resolved` with
     a zero-arity query procedure reporting bindings via `$report_binding`.

     On each solution, the entry procedure invokes
     `Wam.Builtin ("$report_binding", [nameAtomReg, valReg], NONE)` for each
     variable in `vars` in left-to-right order, suitable for batch `-g Goal`
     and `--all-solutions` drivers.

     Raises: `PlSource.SyntaxError`, `PlModule.ModuleError`, `PlDcg.DcgError`,
     `PlTableExpand.TableError`, `PlChr.ChrError`, or `CompileError`. *)
  val compileWithQueryReport : config * PlModule.resolved_program * string -> query_program

  (* `compileWithQueryReportExt (cfg, ext, resolved, goalSrc)` compiles a
     binding-reporting query program under `cfg` and extension flags `ext`.

     Raises: `PlSource.SyntaxError`, `PlModule.ModuleError`, `PlDcg.DcgError`,
     `PlTableExpand.TableError`, `PlChr.ChrError`, or `CompileError`. *)
  val compileWithQueryReportExt : config * ext_flags * PlModule.resolved_program * string -> query_program

  (* `formatError {span, kind, message}` formats a compilation error diagnostic
     line. *)
  val formatError : {span : PlSource.span, kind : string, message : string} -> string

  (* `inferModes prog` infers per-parameter modes across all procedures in
     `prog` using whole-program fixpoint analysis. *)
  val inferModes : Wam.program -> proc_modes list

  (* `optimizeProgram (extraRoots, prog)` optimizes all procedures in `prog`
     and prunes procedures unreachable from `#init prog` and `extraRoots`. *)
  val optimizeProgram : Wam.pi list * Wam.program -> Wam.program
end
