(* libraries: test/unit collections unicode rational math/float random *)
(* Unit and oracle differential tests for Milestone M18:
   R6RS (library (name ... [(ver)]) (export ...) (import ...) body ...),
   version & sub-version reference matching, (for ... run | expand | (meta N))
   explicit vs --phasing=implicit phasing, (meta -1) and (meta 2), .sls search
   across -I and --share, #!r6rs directive, (rnrs ... (6)) versioned names,
   strict --language=r6rs segregation ((scheme ...) rejected), export/import
   set! immutability, R6RS library body & top-level program semantics,
   and cross-checks against /usr/bin/plt-r6rs and /usr/bin/chezscheme on both
   bin/runevm and bin/runevm-stack (docs/plans/language/scheme.md). *)
structure ScmLibraryR6rsTest =
struct
  structure S = ScmSource
  structure D = ScmDialect
  structure R = ScmReader
  structure Stx = ScmSyntaxObj
  structure C = ScmCore
  structure L = ScmLetrec
  structure A = ScmAssignConv
  structure CL = ScmCoreLint
  structure I = ScmInterp
  structure Ex = ScmExpand
  structure Lib = ScmLibrary

  val check = Expect.that
  fun z n = IntInf.fromInt n

  val r6 : D.config = D.configFor D.R6rs
  val r6Imp : D.config = {std = D.R6rs, phasing = D.Implicit, exts = D.emptyExts}
  val r6Srfi1 : D.config = {std = D.R6rs, phasing = D.Explicit, exts = {srfi = [1], r4rsMacros = false}}
  val r7 : D.config = D.configFor D.R7rsSmall

  fun mkOpts (cfg : D.config, libDirs : string list, shareDir : string option) : Lib.options = {
    dialect = cfg,
    libDirs = libDirs,
    shareDir = shareDir,
    version = "0.1.0",
    littleEndian = NONE,
    isWindows = NONE,
    builtinLibs = [],
    includeBuiltinDefaults = true,
    defaultEnvWhenNoImport = true
  }

  val tempDirs : string list ref = ref []

  fun rmrf path =
    if OS.FileSys.isDir path handle OS.SysErr _ => false then
      let val ds = OS.FileSys.openDir path in
        (let
           fun loop () =
             case OS.FileSys.readDir ds of
               NONE => ()
             | SOME "." => loop ()
             | SOME ".." => loop ()
             | SOME name => (rmrf (OS.Path.concat (path, name)); loop ())
         in
           loop ()
         end
         handle e => (OS.FileSys.closeDir ds; raise e));
        OS.FileSys.closeDir ds;
        OS.FileSys.remove path handle OS.SysErr _ => ()
      end
    else
      OS.FileSys.remove path handle OS.SysErr _ => ()

  fun cleanupTempDirs () =
    (List.app rmrf (!tempDirs); tempDirs := [])

  fun mkTempDir (prefix : string) : string =
    let
      val base =
        case OS.Process.getEnv "TMPDIR" of
          SOME d => d
        | NONE => "/tmp"
      val ms = LargeInt.toString (Time.toMilliseconds (Time.now ()))
      fun tryMk n =
        let val dir = OS.Path.concat (base, prefix ^ "_" ^ ms ^ "_" ^ Int.toString n) in
          if OS.FileSys.access (dir, []) then tryMk (n + 1)
          else (OS.FileSys.mkDir dir; dir)
               handle e as OS.SysErr _ => if OS.FileSys.access (dir, []) then tryMk (n + 1) else raise e   (* made meanwhile *)
        end
      val dir = tryMk 0
    in
      tempDirs := dir :: !tempDirs;
      dir
    end

  fun ensureDir (dir : string) : unit =
    if dir = "" orelse dir = "/" then ()
    else if (OS.FileSys.isDir dir handle OS.SysErr _ => false) then ()
    else
      let val parent = OS.Path.dir dir in
        if parent <> "" andalso parent <> dir then ensureDir parent else ();
        OS.FileSys.mkDir dir handle OS.SysErr _ => ()
      end

  fun writeFile (path : string, text : string) : unit =
    let
      val parent = OS.Path.dir path
      val () = if parent <> "" then ensureDir parent else ()
      val outs = TextIO.openOut path
    in
      TextIO.output (outs, text);
      TextIO.closeOut outs
    end

  fun isLibErr (Lib.LibraryError _) = true
    | isLibErr _ = false

  fun isAnyCompileErr (Lib.LibraryError _) = true
    | isAnyCompileErr (Ex.ExpandError _) = true
    | isAnyCompileErr (R.ReadError _) = true
    | isAnyCompileErr _ = false

  fun evalProg (opts : Lib.options, file : string, src : string) : I.value =
    let
      val res = Lib.compileProgram (opts, file, src)
        handle Lib.LibraryError (sp, msg) => Expect.fail (Lib.formatError (sp, msg) ^ "\nin:\n" ^ src)
             | Ex.ExpandError (sp, msg) => Expect.fail (Ex.formatError (sp, msg) ^ "\nin:\n" ^ src)
             | R.ReadError (sp, msg) => Expect.fail (R.formatError (sp, msg) ^ "\nin:\n" ^ src)
      val () = List.app (fn (u : Lib.compiled_unit) => CL.checkPhase CL.Raw (#program u)) (#units res)
      val fixed = L.fixProgram (#linkedProgram res)
      val conv = A.convertProgram fixed
      val () = CL.checkPhase CL.PostLower conv
    in
      case I.runProgram (conv, I.defaultConfig) of
        I.Done v => v
      | I.Uncaught ex => Expect.fail ("uncaught Scheme exception: " ^ I.valueToString ex ^ "\nin:\n" ^ src)
      | I.StepLimit => Expect.fail "unexpected StepLimit"
    end

  fun expectStr (label : string, opts : Lib.options, src : string, want : string) : unit =
    let val got = I.valueToString (evalProg (opts, "<test>", src)) in
      Expect.eq (fn s => s) (label, want, fn () => got)
    end

  fun expectInt (label : string, opts : Lib.options, src : string, want : int) : unit =
    case evalProg (opts, "<test>", src) of
      I.VInt k => check (label ^ " = " ^ Int.toString want, k = z want)
    | other => Expect.fail (label ^ ": expected int " ^ Int.toString want ^ ", got " ^ I.valueToString other)

  fun expectLibErrMsg (label : string, substr : string, f : unit -> 'a) : unit =
    let
      val got = (ignore (f ()); NONE) handle Lib.LibraryError (_, msg) => SOME msg
    in
      case got of
        SOME msg =>
          check (label ^ " (msg=" ^ msg ^ ")", String.isSubstring substr msg)
      | NONE => Expect.fail (label ^ ": expected LibraryError containing '" ^ substr ^ "'")
    end

  fun expectExpandErrMsg (label : string, substr : string, f : unit -> 'a) : unit =
    let
      val got = (ignore (f ()); NONE) handle Ex.ExpandError (_, msg) => SOME msg
    in
      case got of
        SOME msg =>
          check (label ^ " (msg=" ^ msg ^ ")", String.isSubstring substr msg)
      | NONE => Expect.fail (label ^ ": expected ExpandError containing '" ^ substr ^ "'")
    end

  fun hasExe (exe : string) : bool =
    OS.Process.isSuccess (OS.Process.system ("command -v " ^ exe ^ " >/dev/null 2>&1"))

  fun trim (s : string) : string =
    let
      val n = String.size s
      fun isWs c = c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"
      fun left i = if i < n andalso isWs (String.sub (s, i)) then left (i + 1) else i
      fun right j = if j > 0 andalso isWs (String.sub (s, j - 1)) then right (j - 1) else j
      val i = left 0
      val j = right n
    in
      if j <= i then "" else String.substring (s, i, j - i)
    end

  fun runExtScheme (cmdPrefix : string, src : string) : bool * string =
    let
      val dir = mkTempDir "scm_r6_ext"
      val p = OS.Path.concat (dir, "prog.scm")
      val outP = OS.Path.concat (dir, "out.txt")
      val () = writeFile (p, src)
      val st = OS.Process.system ("timeout -k 2 20 " ^ cmdPrefix ^ " " ^ p ^ " >" ^ outP ^ " 2>&1")
      val ins = TextIO.openIn outP
      val txt = TextIO.inputAll ins
      val () = TextIO.closeIn ins
    in
      (OS.Process.isSuccess st, trim txt)
    end

  fun runExtWithLibDir (cmdPrefix : string, libDir : string, src : string) : bool * string =
    let
      val p = OS.Path.concat (libDir, "main.scm")
      val outP = OS.Path.concat (libDir, "out.txt")
      val () = writeFile (p, src)
      val st = OS.Process.system ("timeout -k 2 20 " ^ cmdPrefix ^ " " ^ p ^ " >" ^ outP ^ " 2>&1")
      val ins = TextIO.openIn outP
      val txt = TextIO.inputAll ins
      val () = TextIO.closeIn ins
    in
      (OS.Process.isSuccess st, trim txt)
    end

  (* ---- 1. R6RS (library ...) versions and sub-version references ---- *)

  fun testVersionsAndSubVersions () =
    let
      val opts = mkOpts (r6, [], NONE)

      fun parseVR s =
        Lib.parseVersionRef (Stx.fromSpanned (hd (R.readSpanned (r6, "<ver>", s))))

      (* Direct versionMatches & parseVersionRef coverage *)
      val () = check ("empty () version ref matches NONE, SOME [], and SOME [1 2 3]",
        Lib.versionMatches (NONE, parseVR "()")
        andalso Lib.versionMatches (SOME [], parseVR "()")
        andalso Lib.versionMatches (SOME [1, 2, 3], parseVR "()"))

      val () = check ("exact prefix (1 2 3) matches [1 2 3] and [1 2 3 4], not [1 2] or NONE",
        Lib.versionMatches (SOME [1, 2, 3], parseVR "(1 2 3)")
        andalso Lib.versionMatches (SOME [1, 2, 3, 4], parseVR "(1 2 3)")
        andalso not (Lib.versionMatches (SOME [1, 2], parseVR "(1 2 3)"))
        andalso not (Lib.versionMatches (NONE, parseVR "(1 2 3)")))

      val () = check ("sub-version >=, <=, and, or, not",
        Lib.versionMatches (SOME [1, 2, 3], parseVR "((>= 1))")
        andalso not (Lib.versionMatches (SOME [0, 9], parseVR "((>= 1))"))
        andalso not (Lib.versionMatches (NONE, parseVR "((>= 1))"))
        andalso Lib.versionMatches (SOME [2, 5], parseVR "((<= 2))")
        andalso not (Lib.versionMatches (SOME [3, 0], parseVR "((<= 2))"))
        andalso Lib.versionMatches (SOME [1, 5], parseVR "(and ((>= 1)) (not (2)))")
        andalso not (Lib.versionMatches (SOME [2, 0], parseVR "(and ((>= 1)) (not (2)))"))
        andalso Lib.versionMatches (SOME [3, 0], parseVR "((and (>= 1) (<= 3)) (or 0 (not 1)))")
        andalso not (Lib.versionMatches (SOME [3, 1], parseVR "((and (>= 1) (<= 3)) (or 0 (not 1)))"))
        andalso Lib.versionMatches (NONE, parseVR "(not (2))")
        andalso Lib.versionMatches (SOME [1], parseVR "(or (2) (1))")
        andalso not (Lib.versionMatches (SOME [1], parseVR "(or)")))

      (* Malformed version references rejected *)
      val () = Expect.raises ("reject bare (>= 1) as version ref", isLibErr, fn () => parseVR "(>= 1)")
      val () = Expect.raises ("reject (and (>= 1) (not (2))) missing outer parens", isLibErr,
        fn () => parseVR "(and (>= 1) (not (2)))")
      val () = Expect.raises ("reject negative version in (library ...)", isLibErr, fn () =>
        Lib.compileProgram (opts, "<t>", "(library (bad (-1)) (export) (import)) (import (rnrs base)) 1"))
      val () = Expect.raises ("reject version on empty lib name", isLibErr, fn () =>
        Lib.compileProgram (opts, "<t>", "(library ((1)) (export) (import)) (import (rnrs base)) 1"))

      (* Full library compilation with version constraints *)
      val () = expectStr ("compileProgram with (1 2 3), ((>= 1)), (and ((>= 1)) (not (2))), ()", opts,
        "(library (v a (1 2 3)) (export va) (import (rnrs base)) (define va 10))\n\
        \(library (v b ()) (export vb) (import (rnrs base)) (define vb 20))\n\
        \(library (v c) (export vc) (import (rnrs base)) (define vc 12))\n\
        \(import (rnrs base)\n\
        \        (v a (1 2 3))\n\
        \        (v b ())\n\
        \        (v c (not (1))))\n\
        \(list va vb vc)",
        "(10 20 12)")

      val () = expectInt ("compileProgram with ((>= 1)) and (and ((>= 1)) (not (2)))", opts,
        "(library (ver mod (1 2 3)) (export ans) (import (rnrs base)) (define ans 42))\n\
        \(import (rnrs base) (ver mod (and ((>= 1)) (not (2)))))\n\
        \ans",
        42)

      val () = expectInt ("(library (only (1 2 3))) disambiguation", opts,
        "(library (only (1 2 3)) (export k) (import (rnrs base)) (define k 77))\n\
        \(import (rnrs base) (library (only (1 2 3))))\n\
        \k",
        77)

      (* Version mismatch rejected *)
      val () = expectLibErrMsg ("version mismatch rejected", "does not match required version", fn () =>
        Lib.compileProgram (opts, "<t>",
          "(library (ver m (1 2 3)) (export x) (import (rnrs base)) (define x 1))\n\
          \(import (ver m (1 2 4))) x"))
      val () = expectLibErrMsg ("(not (1)) rejects (1 2 3)", "does not match required version", fn () =>
        Lib.compileProgram (opts, "<t>",
          "(library (ver m (1 2 3)) (export x) (import (rnrs base)) (define x 1))\n\
          \(import (ver m (and ((>= 1)) (not (1))))) x"))
    in
      ()
    end

  (* ---- 2. Exports, imports, R6RS body ordering & top-level interleaving ---- *)

  fun testExportsImportsAndSplicing () =
    let
      val opts = mkOpts (r6, [], NONE)

      (* R6RS export (rename (int ext) ...) + zero-expression library body + empty library *)
      val () = expectStr ("R6RS export rename pairs + zero-expr body + empty lib", opts,
        "(library (empty lib) (export) (import))\n\
        \(library (ren lib (1 0))\n\
        \  (export a (rename (priv-b b) (priv-c c)))\n\
        \  (import (rnrs base) (empty lib))\n\
        \  (define a 10)\n\
        \  (define priv-b 20)\n\
        \  (define priv-c 12))\n\
        \(import (rnrs base) (ren lib))\n\
        \(list a b c)",
        "(10 20 12)")

      (* R7RS-style (export (rename a b)) without inner parens MUST be rejected in R6RS *)
      val () = expectLibErrMsg ("R6RS rejects R7RS-style export rename", "export rename expects", fn () =>
        Lib.compileProgram (opts, "<t>",
          "(library (bad exp) (export (rename a b)) (import (rnrs base)) (define a 1))\n\
          \(import (bad exp)) 1"))

      (* R6RS import modifiers + (for ... ) with zero levels + nested for rejection *)
      val () = expectStr ("R6RS import only/except/prefix/rename + zero-level for", opts,
        "(library (m ops) (export x y z w) (import (rnrs base))\n\
        \  (define x 1) (define y 2) (define z 3) (define w 4))\n\
        \(import (only (rnrs base) list)\n\
        \        (for (m ops))\n\
        \        (prefix (only (m ops) x y) p:)\n\
        \        (rename (except (m ops) x y) (z w) (w z)))\n\
        \(list p:x p:y z w)",
        "(1 2 4 3)")

      val () = expectLibErrMsg ("R6RS rejects (only (for ...))", "cannot be nested", fn () =>
        Lib.compileProgram (opts, "<t>",
          "(import (only (for (rnrs base) run) +)) (+ 1 2)"))

      (* R6RS library body splicing: define-syntax, begin, let-syntax, macro-generated defs *)
      val () = expectStr ("R6RS library body letrec* and macro-splicing", opts,
        "(library (splice lib)\n\
        \  (export res)\n\
        \  (import (rnrs base))\n\
        \  (define-syntax def-pair\n\
        \    (syntax-rules ()\n\
        \      ((_ a b v)\n\
        \       (begin\n\
        \         (define a v)\n\
        \         (define-syntax b (syntax-rules () ((_) (+ a 1))))))))\n\
        \  (def-pair x m1 20)\n\
        \  (let-syntax ((def-y (syntax-rules () ((_ n) (define n (+ (m1) 1))))))\n\
        \    (def-y y))\n\
        \  (define (even? n) (if (= n 0) #t (odd? (- n 1))))\n\
        \  (define (odd? n) (if (= n 0) #f (even? (- n 1))))\n\
        \  (define res (list x y (even? 6))))\n\
        \(import (rnrs base) (splice lib))\n\
        \res",
        "(20 22 #t)")

      (* R6RS library body MUST reject definitions after an expression *)
      val () = expectLibErrMsg ("R6RS library body rejects define after expression", "not allowed after expression", fn () =>
        Lib.compileProgram (opts, "<t>",
          "(library (bad order) (export x) (import (rnrs base))\n\
          \  (define a 1)\n\
          \  (+ a 2)\n\
          \  (define x 3))\n\
          \(import (bad order)) x"))

      val () = expectLibErrMsg ("R6RS library body rejects define-syntax after expression", "not allowed after expression", fn () =>
        Lib.compileProgram (opts, "<t>",
          "(library (bad order2) (export a) (import (rnrs base))\n\
          \  (define a 1)\n\
          \  (+ a 2)\n\
          \  (define-syntax m (syntax-rules () ((_) 3))))\n\
          \(import (bad order2)) a"))

      (* R6RS top-level program ALLOWS interleaved expressions, define, define-syntax, forward refs *)
      val () = expectStr ("R6RS top-level program allows interleaved exprs, define, define-syntax", opts,
        "(import (rnrs base))\n\
        \(define (get-z) z)\n\
        \(define acc '())\n\
        \(set! acc (cons 1 acc))\n\
        \(define-syntax add-ten (syntax-rules () ((_ v) (+ v 10))))\n\
        \(set! acc (cons (add-ten 5) acc))\n\
        \(define z (add-ten 32))\n\
        \(list (get-z) acc)",
        "(42 (15 1))")

      (* R6RS top-level program rejects a second (import ...) form *)
      val () = expectExpandErrMsg ("R6RS top-level program rejects second import form", "unbound identifier", fn () =>
        Lib.compileProgram (opts, "<t>",
          "(import (rnrs base))\n\
          \(import (rnrs control))\n\
          \1"))
    in
      ()
    end

  (* ---- 2b. Macro-generated top-level defines across libraries (records & conditions) ---- *)

  fun testMacroGenDefsAndRecordsConditions () =
    let
      val opts = mkOpts (r6, [], NONE)

      val () = expectStr ("cross-library define-record-type parent, record-type-descriptor, and define-condition-type", opts,
        "(library (rec base-lib)\n\
        \  (export point make-point point? point-x point-y\n\
        \          &base-err make-base-err base-err? base-err-code)\n\
        \  (import (rnrs base)\n\
        \          (rnrs records syntactic)\n\
        \          (rnrs conditions))\n\
        \  (define-record-type point (fields x y))\n\
        \  (define-condition-type &base-err &serious\n\
        \    make-base-err base-err?\n\
        \    (code base-err-code)))\n\
        \(library (rec child-lib)\n\
        \  (export cpoint make-cpoint cpoint? cpoint-color\n\
        \          &sub-err make-sub-err sub-err? sub-err-detail)\n\
        \  (import (rnrs base)\n\
        \          (rnrs records syntactic)\n\
        \          (rnrs conditions)\n\
        \          (rec base-lib))\n\
        \  (define-record-type cpoint (parent point) (fields color))\n\
        \  (define-condition-type &sub-err &base-err\n\
        \    make-sub-err sub-err?\n\
        \    (detail sub-err-detail)))\n\
        \(import (rnrs base)\n\
        \        (rnrs records procedural)\n\
        \        (rnrs records syntactic)\n\
        \        (rnrs records inspection)\n\
        \        (rnrs conditions)\n\
        \        (rec base-lib)\n\
        \        (rec child-lib))\n\
        \(let ((cp (make-cpoint 3 4 'red))\n\
        \      (e (make-sub-err 99 'oops)))\n\
        \  (list (point? cp)\n\
        \        (cpoint? cp)\n\
        \        (point-x cp)\n\
        \        (cpoint-color cp)\n\
        \        (eq? (record-rtd cp) (record-type-descriptor cpoint))\n\
        \        (eq? (record-type-parent (record-type-descriptor cpoint))\n\
        \             (record-type-descriptor point))\n\
        \        (serious-condition? e)\n\
        \        (base-err? e)\n\
        \        (sub-err? e)\n\
        \        (base-err-code e)\n\
        \        (sub-err-detail e)))",
        "(#t #t 3 red #t #t #t #t #t 99 oops)")
    in
      ()
    end

  (* ---- 3. Phased imports: (for ... expand), (meta 2), (meta -1) ---- *)

  fun testPhasedImportsAndMeta () =
    let
      val expOpts = mkOpts (r6, [], NONE)
      val impOpts = mkOpts (r6Imp, [], NONE)

      (* Explicit phasing: missing (for ... expand) rejects lambda/syntax-case at phase 1 *)
      val () = expectExpandErrMsg ("explicit phasing rejects phase-0 lambda at expand time", "out of phase", fn () =>
        Lib.compileProgram (expOpts, "<t>",
          "(import (rnrs base) (rnrs syntax-case))\n\
          \(define-syntax m (lambda (s) (syntax-case s () ((_) #'42))))\n\
          \(m)"))

      (* Implicit phasing accepts the same program *)
      val () = expectInt ("implicit phasing accepts phase-0 lambda/syntax-case at phase 1", impOpts,
        "(import (rnrs base) (rnrs syntax-case))\n\
        \(define-syntax m (lambda (s) (syntax-case s () ((_) #'42))))\n\
        \(m)",
        42)

      (* Explicit phasing succeeds when (for ... expand) is specified *)
      val () = expectInt ("explicit phasing with (for ... expand) succeeds", expOpts,
        "(import (rnrs base) (for (rnrs base) expand) (for (rnrs syntax-case) expand))\n\
        \(define-syntax m (lambda (s) (syntax-case s () ((_) #'42))))\n\
        \(m)",
        42)

      (* Cross-library helper called at expand time via (for H expand), with transitive K -> H *)
      val () = expectInt ("cross-library (for H expand) calls H & transitive K at expand time", expOpts,
        "(library (ph k (1))\n\
        \  (export base-n)\n\
        \  (import (rnrs base))\n\
        \  (define base-n 40))\n\
        \(library (ph h (1))\n\
        \  (export add-base)\n\
        \  (import (rnrs base) (ph k (1)))\n\
        \  (define (add-base x) (+ x base-n)))\n\
        \(library (ph m (1))\n\
        \  (export make-const)\n\
        \  (import (rnrs base)\n\
        \          (for (rnrs base) expand)\n\
        \          (for (rnrs syntax-case) expand)\n\
        \          (for (ph h) expand))\n\
        \  (define-syntax make-const\n\
        \    (let ((pre (add-base 2)))\n\
        \      (lambda (stx)\n\
        \        (syntax-case stx ()\n\
        \          ((_ n) (datum->syntax #'_ (+ pre (syntax->datum #'n)))))))))\n\
        \(import (rnrs base) (ph m))\n\
        \(make-const 0)",
        42)

      (* Phase 2: (for ... (meta 2)) for nested define-syntax inside transformer RHS *)
      val phase2Prog =
        "(import (rnrs base)\n\
        \        (for (rnrs base) expand)\n\
        \        (for (rnrs syntax-case) expand))\n\
        \(define-syntax m\n\
        \  (lambda (stx)\n\
        \    (let ()\n\
        \      (define-syntax inner (lambda (s) #'#'42))\n\
        \      (inner))))\n\
        \(m)"
      val () = expectExpandErrMsg ("explicit phasing rejects nested define-syntax without (meta 2)", "out of phase", fn () =>
        Lib.compileProgram (expOpts, "<t>", phase2Prog))
      val () = expectInt ("implicit phasing accepts nested define-syntax from phase-0 imports", impOpts,
        "(import (rnrs base) (rnrs syntax-case))\n\
        \(define-syntax m\n\
        \  (lambda (stx)\n\
        \    (let ()\n\
        \      (define-syntax inner (lambda (s) #'#'42))\n\
        \      (inner))))\n\
        \(m)",
        42)
      val () = expectInt ("explicit phasing with (meta 2) accepts nested define-syntax", expOpts,
        "(import (rnrs base)\n\
        \        (for (rnrs base) expand (meta 2))\n\
        \        (for (rnrs syntax-case) expand (meta 2)))\n\
        \(define-syntax m\n\
        \  (lambda (stx)\n\
        \    (let ()\n\
        \      (define-syntax inner (lambda (s) #'#'42))\n\
        \      (inner))))\n\
        \(m)",
        42)

      (* Negative phase (meta -1):
         H exports double at phase 0; M imports (for H (meta -1)) and exports emit-call;
         P imports (for M expand) and expands (use-emit) -> (double 21) = 42! *)
      val () = expectInt ("negative phase (meta -1) across libraries", expOpts,
        "(library (neg h (1))\n\
        \  (export double)\n\
        \  (import (rnrs base))\n\
        \  (define (double x) (+ x x)))\n\
        \(library (neg m (1))\n\
        \  (export emit-call)\n\
        \  (import (rnrs base)\n\
        \          (for (rnrs base) expand)\n\
        \          (for (rnrs syntax-case) expand)\n\
        \          (for (neg h) (meta -1)))\n\
        \  (define-syntax emit-call\n\
        \    (lambda (stx) #'#'(double 21))))\n\
        \(import (rnrs base)\n\
        \        (for (rnrs base) expand)\n\
        \        (for (rnrs syntax-case) expand)\n\
        \        (for (neg m) expand))\n\
        \(define-syntax use-emit\n\
        \  (lambda (stx) (emit-call)))\n\
        \(use-emit)",
        42)

      (* (meta 0) equals run *)
      val () = expectInt ("(for (rnrs base) (meta 0)) works as run", expOpts,
        "(import (for (rnrs base) (meta 0))) (+ 20 22)", 42)

      (* Multi-phase composite (rnrs) duplicate same-binding imports merge cleanly *)
      val () = expectInt ("(import (rnrs) (for (rnrs) (meta 1) (meta 2))) merges cleanly", expOpts,
        "(import (rnrs) (for (rnrs) (meta 1) (meta 2))) (+ 40 2)", 42)
      val () = expectInt ("(import (rnrs) (for (rnrs) (meta 2))) merges cleanly", expOpts,
        "(import (rnrs) (for (rnrs) (meta 2))) (+ 40 2)", 42)
      val () = expectInt ("(import (for (rnrs) run expand (meta 2))) merges cleanly", expOpts,
        "(import (for (rnrs) run expand (meta 2))) (+ 40 2)", 42)
      val () = expectInt ("(import (rnrs) (for (rnrs syntax-case) (meta 1) (meta 2))) merges cleanly", expOpts,
        "(import (rnrs) (for (rnrs syntax-case) (meta 1) (meta 2)))\n\
        \(define-syntax m (lambda (s) (syntax-case s () ((_) #'42))))\n\
        \(m)",
        42)
      val () = expectLibErrMsg ("genuine conflicting duplicate import still rejected", "conflicting duplicate import", fn () =>
        Lib.compileProgram (expOpts, "<t>",
          "(library (dup a) (export x) (import (rnrs base)) (define x 1))\n\
          \(library (dup b) (export x) (import (rnrs base)) (define x 2))\n\
          \(import (dup a) (dup b)) x"))

      (* --phasing=implicit initializes phase-0 library helpers for expand-time transformers *)
      val () = expectInt ("--phasing=implicit initializes phase-0 library helpers for transformers", impOpts,
        "(library (imp base) (export base-add1) (import (rnrs base)) (define (base-add1 n) (+ n 1)))\n\
        \(library (imp mid) (export helper) (import (rnrs base) (imp base)) (define (helper n) (base-add1 n)))\n\
        \(import (rnrs base) (rnrs syntax-case) (imp mid))\n\
        \(define-syntax add1-ct\n\
        \  (lambda (stx)\n\
        \    (syntax-case stx ()\n\
        \      ((_ n) (datum->syntax #'_ (helper (syntax->datum #'n)))))))\n\
        \(add1-ct 41)",
        42)

      (* --ext=srfi-13 allows internal (srfi 14) dependency while blocking direct (srfi 14) *)
      val r6Srfi13 = {std = D.R6rs, phasing = D.Explicit, exts = {srfi = [13], r4rsMacros = false}}
      val r6Srfi13_14 = {std = D.R6rs, phasing = D.Explicit, exts = {srfi = [13, 14], r4rsMacros = false}}
      val () = expectInt ("R6RS --ext=srfi-13 allows internal (srfi 14) import", mkOpts (r6Srfi13, [], NONE),
        "(import (srfi 13)) (string-contains \"hello\" \"ell\")", 1)
      val () = expectInt ("R6RS --ext=srfi-13,srfi-14 preserves shared char-set record identity", mkOpts (r6Srfi13_14, [], NONE),
        "(import (srfi 13) (srfi 14)) (string-index \"abc\" char-set:letter)", 0)
      val () = expectLibErrMsg ("R6RS --ext=srfi-13 rejects direct user (import (srfi 14))", "disabled in strict mode", fn () =>
        Lib.compileProgram (mkOpts (r6Srfi13, [], NONE), "<t>",
          "(import (srfi 13) (srfi 14)) 1"))
    in
      ()
    end

  (* ---- 4. Immutability, .sls resolution, #!r6rs, segregation, cycles ---- *)

  fun testImmutabilitySlsAndSegregation () =
    let
      val dir1 = mkTempDir "scm_r6_i1"
      val dir2 = mkTempDir "scm_r6_i2"
      val share = mkTempDir "scm_r6_share"

      (* Write .sls files with #!r6rs, brackets, #vu8, and (rnrs ... (6)) *)
      val () = writeFile (OS.Path.concat (dir1, "pkg/util.sls"),
        "#!fold-case\n\
        \#!r6rs\n\
        \(library (pkg util (1 2 3))\n\
        \  (export origin bv-sum)\n\
        \  (import (rnrs base (6)))\n\
        \  (define origin 'FromI1)\n\
        \  (define (bv-sum)\n\
        \    (let ([bv #vu8(10 20 12)])\n\
        \      (+ (bytevector-u8-ref bv 0)\n\
        \         (bytevector-u8-ref bv 1)\n\
        \         (bytevector-u8-ref bv 2)))))\n")
      val () = writeFile (OS.Path.concat (dir2, "pkg/util.sls"),
        "#!r6rs\n\
        \(library (pkg util (1 2 3))\n\
        \  (export origin bv-sum)\n\
        \  (import (rnrs base (6)))\n\
        \  (define origin 'FromI2)\n\
        \  (define (bv-sum) 0))\n")
      val () = writeFile (OS.Path.concat (share, "r6rs/share/mod.sls"),
        "#!r6rs\n\
        \(library (share mod (6))\n\
        \  (export shared-val)\n\
        \  (import (rnrs base (6)))\n\
        \  (define shared-val 99))\n")
      val () = writeFile (OS.Path.concat (share, "srfi/1.sls"),
        "#!r6rs\n\
        \(library (srfi 1)\n\
        \  (export first)\n\
        \  (import (rnrs base (6)))\n\
        \  (define (first xs) (car xs)))\n")

      val slsOpts = mkOpts (r6, [dir1, dir2], SOME share)
      val slsSrfi1Opts = mkOpts (r6Srfi1, [dir1, dir2], SOME share)

      val () = expectStr (".sls search across -I and --share + #!r6rs + brackets + #vu8", slsOpts,
        "#!r6rs\n\
        \(import (rnrs base (6)) (pkg util ((>= 1))) (share mod (and ((>= 6)) (not (7)))))\n\
        \(list origin [bv-sum] shared-val)",
        "(FromI1 42 99)")

      (* #!r6rs rejected in R7RS mode *)
      val () = Expect.raises ("#!r6rs rejected in r7rs-small mode", isAnyCompileErr, fn () =>
        Lib.compileProgram (mkOpts (r7, [], NONE), "<t>", "#!r6rs\n(import (scheme base)) 1"))

      (* (rnrs base (5)) fails version check against builtin (rnrs base (6)) *)
      val () = expectLibErrMsg ("(rnrs base (5)) fails version check", "does not match required version", fn () =>
        Lib.compileProgram (slsOpts, "<t>", "(import (rnrs base (5))) 1"))

      (* Cross-standard segregation (D10 & D12) *)
      val () = expectLibErrMsg ("R6RS rejects (scheme base)", "cannot be imported in r6rs mode", fn () =>
        Lib.compileProgram (slsOpts, "<t>", "(import (scheme base)) 1"))
      val () = expectLibErrMsg ("R6RS rejects defining (library (scheme foo) ...)", "cannot be imported in r6rs mode", fn () =>
        Lib.compileProgram (slsOpts, "<t>",
          "(library (scheme foo) (export x) (import (rnrs base)) (define x 1))\n\
          \(import (scheme foo)) x"))
      val () = expectLibErrMsg ("strict R6RS rejects (srfi 1)", "disabled in strict mode", fn () =>
        Lib.compileProgram (slsOpts, "<t>", "(import (rnrs base) (srfi 1)) (first '(10 20))"))
      val () = expectInt ("R6RS with --ext=srfi-1 loads srfi/1.sls", slsSrfi1Opts,
        "(import (rnrs base) (srfi 1)) (first '(42 99))", 42)
      val () = expectLibErrMsg ("R7RS rejects (rnrs base)", "cannot be imported in r7rs-small mode", fn () =>
        Lib.compileProgram (mkOpts (r7, [], NONE), "<t>", "(import (rnrs base)) 1"))

      (* Export & import set! immutability (R6RS sec. 7.1) *)
      val () = expectLibErrMsg ("R6RS library rejects set! on exported var inside proc", "cannot mutate exported binding", fn () =>
        Lib.compileProgram (slsOpts, "<t>",
          "(library (mut exp1) (export x f) (import (rnrs base))\n\
          \  (define x 1)\n\
          \  (define (f) (set! x 2)))\n\
          \(import (mut exp1)) x"))

      val () = expectLibErrMsg ("R6RS library rejects set! on exported var at top of body", "cannot mutate exported binding", fn () =>
        Lib.compileProgram (slsOpts, "<t>",
          "(library (mut exp2) (export x) (import (rnrs base))\n\
          \  (define x 1)\n\
          \  (set! x 2))\n\
          \(import (mut exp2)) x"))

      val () = expectLibErrMsg ("R6RS library rejects set! on renamed export", "cannot mutate exported binding", fn () =>
        Lib.compileProgram (slsOpts, "<t>",
          "(library (mut exp3) (export (rename (x pub-x)) bump) (import (rnrs base))\n\
          \  (define x 1)\n\
          \  (define (bump) (set! x 2)))\n\
          \(import (mut exp3)) pub-x"))

      val () = expectLibErrMsg ("R6RS program rejects set! on imported var", "cannot mutate imported binding", fn () =>
        Lib.compileProgram (slsOpts, "<t>",
          "(library (mut imp1) (export x) (import (rnrs base)) (define x 1))\n\
          \(import (rnrs base) (mut imp1))\n\
          \(set! x 2) x"))

      val () = expectLibErrMsg ("R6RS library rejects set! on imported var", "cannot mutate imported binding", fn () =>
        Lib.compileProgram (slsOpts, "<t>",
          "(library (mut imp2a) (export x) (import (rnrs base)) (define x 1))\n\
          \(library (mut imp2b) (export f) (import (rnrs base) (mut imp2a))\n\
          \  (define (f) (set! x 2)))\n\
          \(import (mut imp2b)) (f)"))

      val () = expectLibErrMsg ("R6RS rejects set! on exported var via macro in importer", "cannot mutate imported binding", fn () =>
        Lib.compileProgram (slsOpts, "<t>",
          "(library (mut mac) (export x bad!) (import (rnrs base))\n\
          \  (define x 1)\n\
          \  (define-syntax bad! (syntax-rules () ((_) (set! x 2)))))\n\
          \(import (rnrs base) (mut mac))\n\
          \(bad!) x"))

      val () = expectExpandErrMsg ("R6RS rejects set! on imported primitive", "immutable binding", fn () =>
        Lib.compileProgram (slsOpts, "<t>",
          "(import (rnrs base)) (set! + (lambda (a b) 0))"))

      (* Mutating private (unexported) variable via exported setter + variable transformer IS allowed *)
      val () = expectStr ("R6RS allows mutating private unexported var via setter & var-transformer", slsOpts,
        "(library (priv mut)\n\
        \  (export get-v inc! vt)\n\
        \  (import (rnrs base) (for (rnrs base) expand) (for (rnrs syntax-case) expand))\n\
        \  (define v 10)\n\
        \  (define (get-v) v)\n\
        \  (define (set-v! n) (set! v n))\n\
        \  (define (inc!) (set! v (+ v 1)) v)\n\
        \  (define-syntax vt\n\
        \    (make-variable-transformer\n\
        \      (lambda (stx)\n\
        \        (syntax-case stx (set!)\n\
        \          ((set! _ val) #'(set-v! val))\n\
        \          (_ #'(get-v)))))))\n\
        \(import (rnrs base) (priv mut))\n\
        \(define a (inc!))\n\
        \(set! vt 41)\n\
        \(define b (inc!))\n\
        \(list a vt b)",
        "(11 42 42)")

      (* Circular .sls import rejection *)
      val () = writeFile (OS.Path.concat (dir1, "cyc/a.sls"),
        "#!r6rs\n(library (cyc a) (export x) (import (rnrs base) (cyc b)) (define x 1))\n")
      val () = writeFile (OS.Path.concat (dir1, "cyc/b.sls"),
        "#!r6rs\n(library (cyc b) (export y) (import (rnrs base) (cyc a)) (define y 2))\n")
      val () = expectLibErrMsg ("circular .sls import rejected", "circular library import", fn () =>
        Lib.compileProgram (slsOpts, "<t>", "(import (cyc a)) 1"))
    in
      ()
    end

  (* ---- 5. Differential cross-checks vs. /usr/bin/plt-r6rs and /usr/bin/chezscheme ---- *)

  fun testDifferentialOracles () =
    let
      val hasPlt = hasExe "plt-r6rs"
      val hasChez = hasExe "chezscheme"
      val expOpts = mkOpts (r6, [], NONE)
      val impOpts = mkOpts (r6Imp, [], NONE)

      (* 1. Explicit-phasing rejection vs plt-r6rs, implicit-phasing acceptance vs chezscheme *)
      val implicitOnlyProg =
        "(import (rnrs base) (rnrs syntax-case))\n\
        \(define-syntax m (lambda (s) (syntax-case s () ((_) #'42))))\n\
        \(m)"
      val implicitOnlyExt =
        "#!r6rs\n\
        \(import (rnrs base) (rnrs io simple) (rnrs syntax-case))\n\
        \(define-syntax m (lambda (s) (syntax-case s () ((_) #'42))))\n\
        \(display (m))(newline)\n"

      val () = expectExpandErrMsg ("rscheme explicit rejects phase-0 syntax-case", "out of phase", fn () =>
        Lib.compileProgram (expOpts, "<t>", implicitOnlyProg))
      val () = expectInt ("rscheme implicit accepts phase-0 syntax-case", impOpts, implicitOnlyProg, 42)

      val () =
        if hasPlt then
          let val (ok, _) = runExtScheme ("plt-r6rs", implicitOnlyExt) in
            check ("plt-r6rs rejects phase-0 syntax-case (explicit)", not ok)
          end
        else ()
      val () =
        if hasChez then
          let val (ok, out) = runExtScheme ("chezscheme --program", implicitOnlyExt) in
            check ("chezscheme accepts phase-0 syntax-case (implicit) = 42", ok andalso out = "42")
          end
        else ()

      (* 2. Explicit (for ... expand) accepted by BOTH plt-r6rs and chezscheme *)
      val explicitOkProg =
        "(import (rnrs base) (for (rnrs base) expand) (for (rnrs syntax-case) expand))\n\
        \(define-syntax m (lambda (s) (syntax-case s () ((_) #'42))))\n\
        \(m)"
      val explicitOkExt =
        "#!r6rs\n\
        \(import (rnrs base) (rnrs io simple) (for (rnrs base) expand) (for (rnrs syntax-case) expand))\n\
        \(define-syntax m (lambda (s) (syntax-case s () ((_) #'42))))\n\
        \(display (m))(newline)\n"
      val () = expectInt ("rscheme explicit with (for ... expand) = 42", expOpts, explicitOkProg, 42)
      val () =
        if hasPlt then
          let val (ok, out) = runExtScheme ("plt-r6rs", explicitOkExt) in
            check ("plt-r6rs accepts explicit (for ... expand) = 42", ok andalso out = "42")
          end
        else ()
      val () =
        if hasChez then
          let val (ok, out) = runExtScheme ("chezscheme --program", explicitOkExt) in
            check ("chezscheme accepts explicit (for ... expand) = 42", ok andalso out = "42")
          end
        else ()

      (* 3. Phase 2 (meta 2) differential test *)
      val meta2MissingExt =
        "#!r6rs\n\
        \(import (rnrs base) (rnrs io simple) (for (rnrs base) expand) (for (rnrs syntax-case) expand))\n\
        \(define-syntax m (lambda (stx) (let () (define-syntax inner (lambda (s) #'#'42)) (inner))))\n\
        \(display (m))(newline)\n"
      val meta2PresentExt =
        "#!r6rs\n\
        \(import (rnrs base) (rnrs io simple) (for (rnrs base) expand (meta 2)) (for (rnrs syntax-case) expand (meta 2)))\n\
        \(define-syntax m (lambda (stx) (let () (define-syntax inner (lambda (s) #'#'42)) (inner))))\n\
        \(display (m))(newline)\n"
      val () =
        if hasPlt then
          let
            val (okMiss, _) = runExtScheme ("plt-r6rs", meta2MissingExt)
            val (okPres, outPres) = runExtScheme ("plt-r6rs", meta2PresentExt)
          in
            check ("plt-r6rs rejects missing (meta 2)", not okMiss);
            check ("plt-r6rs accepts present (meta 2) = 42", okPres andalso outPres = "42")
          end
        else ()
      val () =
        if hasChez then
          let
            val (okMiss, outMiss) = runExtScheme ("chezscheme --program", meta2MissingExt)
            val (okPres, outPres) = runExtScheme ("chezscheme --program", meta2PresentExt)
          in
            check ("chezscheme accepts missing (meta 2) = 42", okMiss andalso outMiss = "42");
            check ("chezscheme accepts present (meta 2) = 42", okPres andalso outPres = "42")
          end
        else ()

      (* 4. On-disk .sls multi-library (meta -1), version matching, and set! immutability vs Chez/Racket *)
      val libDir = mkTempDir "scm_r6_diff"
      val () = writeFile (OS.Path.concat (libDir, "sub/h.sls"),
        "#!r6rs\n\
        \(library (sub h (1 2 3))\n\
        \  (export double (rename (priv pub)))\n\
        \  (import (rnrs base))\n\
        \  (define (double x) (+ x x))\n\
        \  (define priv 1))\n")
      val () = writeFile (OS.Path.concat (libDir, "sub/m.sls"),
        "#!r6rs\n\
        \(library (sub m (2))\n\
        \  (export emit-call)\n\
        \  (import (rnrs base)\n\
        \          (for (rnrs base) expand)\n\
        \          (for (rnrs syntax-case) expand)\n\
        \          (for (sub h (and ((>= 1)) (not (2)))) (meta -1)))\n\
        \  (define-syntax emit-call (lambda (stx) #'#'(double 21))))\n")

      val localOpts = mkOpts (r6, [libDir], NONE)
      val got = I.valueToString (evalProg (localOpts, OS.Path.concat (libDir, "main.scm"),
        "#!r6rs\n\
        \(import (rnrs base)\n\
        \        (for (rnrs base) expand)\n\
        \        (for (rnrs syntax-case) expand)\n\
        \        (for (sub m ((>= 2))) expand))\n\
        \(define-syntax use-emit (lambda (stx) (emit-call)))\n\
        \(use-emit)"))
      val () = Expect.eq (fn s => s) ("rscheme .sls (meta -1) + versions = 42", "42", fn () => got)

      val () =
        if hasChez then
          let
            val (ok, out) = runExtWithLibDir ("chezscheme --libdirs " ^ libDir ^ " --program", libDir,
              "#!r6rs\n\
              \(import (rnrs base) (rnrs io simple)\n\
              \        (for (rnrs base) expand)\n\
              \        (for (rnrs syntax-case) expand)\n\
              \        (for (sub m ((>= 2))) expand))\n\
              \(define-syntax use-emit (lambda (stx) (emit-call)))\n\
              \(display (use-emit))(newline)\n")
          in
            check ("chezscheme .sls (meta -1) + versions = 42", ok andalso out = "42")
          end
        else ()

      (* 5. Immutability rejection cross-check with plt-r6rs and chezscheme *)
      val () = writeFile (OS.Path.concat (libDir, "sub/imm.sls"),
        "#!r6rs\n\
        \(library (sub imm)\n\
        \  (export x)\n\
        \  (import (rnrs base))\n\
        \  (define x 1)\n\
        \  (define (bad) (set! x 2)))\n")
      val () = expectLibErrMsg ("rscheme rejects set! on exported var in .sls", "cannot mutate exported binding", fn () =>
        Lib.compileProgram (localOpts, "<t>", "(import (sub imm)) x"))
      val () =
        if hasChez then
          let
            val (ok, _) = runExtWithLibDir ("chezscheme --libdirs " ^ libDir ^ " --program", libDir,
              "#!r6rs\n(import (rnrs base) (sub imm)) x\n")
          in
            check ("chezscheme rejects set! on exported var in .sls", not ok)
          end
        else ()
      val () =
        if hasPlt then
          let
            val (ok, _) = runExtWithLibDir ("plt-r6rs ++path " ^ libDir, libDir,
              "#!r6rs\n(import (rnrs base) (sub imm)) x\n")
          in
            check ("plt-r6rs rejects set! on exported var in .sls", not ok)
          end
        else ()
    in
      ()
    end

  val tests =
    Test.describe "scm/unit/library_r6rs" [
      Test.it "versions-and-sub-versions" testVersionsAndSubVersions,
      Test.it "exports-imports-and-splicing" testExportsImportsAndSplicing,
      Test.it "macro-gen-defs-and-records-conditions" testMacroGenDefsAndRecordsConditions,
      Test.it "phased-imports-and-meta" testPhasedImportsAndMeta,
      Test.it "immutability-sls-and-segregation" (fn () =>
        (testImmutabilitySlsAndSegregation (); cleanupTempDirs ())
        handle e => (cleanupTempDirs (); raise e)),
      Test.it "differential-oracles-plt-and-chez" (fn () =>
        (testDifferentialOracles (); cleanupTempDirs ())
        handle e => (cleanupTempDirs (); raise e))
    ]
end

structure ScmLibraryR6rsMain = Main (struct val name = "scm/unit/library_r6rs" val tests = ScmLibraryR6rsTest.tests end)
val () = ScmLibraryR6rsMain.main ()
