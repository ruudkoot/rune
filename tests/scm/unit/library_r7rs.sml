(* libraries: test/unit collections unicode rational math/float random *)
(* Unit tests for Milestone M14:
   Unified ScmLibrary IR, R7RS-small (define-library ...), export/rename,
   import (only/except/prefix/rename), include/include-ci/
   include-library-declarations, cond-expand (zero SRFI leakage vs --ext=srfi-1,
   (library (scheme base))), circular import detection, strict --language
   segregation ((rnrs ...) rejected in R7RS), .sld search across -I and --share,
   and execution via ScmInterp on both bin/runevm and bin/runevm-stack
   (docs/plans/language/scheme.md). *)
structure ScmLibraryR7rsTest =
struct
  structure S = ScmSource
  structure D = ScmDialect
  structure Da = ScmDatum
  structure R = ScmReader
  structure Sc = ScmScopes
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

  val r7 = D.configFor D.R7rsSmall
  val r7Srfi1 : D.config = {std = D.R7rsSmall, phasing = D.Explicit, exts = {srfi = [1], r4rsMacros = false}}
  val r6 = D.configFor D.R6rs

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

  fun isExpandErr (Ex.ExpandError _) = true
    | isExpandErr _ = false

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

  (* ---- 1. Unified ScmLibrary IR, names, R6RS-ready versions & phasing ---- *)

  fun testUnifiedIrAndVersions () =
    let
      val () = check ("libNameToString", Lib.libNameToString ["scheme", "base"] = "(scheme base)")
      val () = check ("libNameEq", Lib.libNameEq (["srfi", "1"], ["srfi", "1"]))
      val () = check ("libNameCompare", Lib.libNameCompare (["a", "b"], ["a", "c"]) = LESS)
      val () = check ("libNameKey collision-free",
        Lib.libNameKey ["a:b", "c"] <> Lib.libNameKey ["a", "b:c"])

      (* R6RS-ready version matching *)
      val () = check ("VerAny matches NONE and SOME",
        Lib.versionMatches (NONE, Lib.VerAny) andalso Lib.versionMatches (SOME [6], Lib.VerAny))
      val () = check ("VerExact prefix",
        Lib.versionMatches (SOME [1, 2, 3], Lib.VerExact [1, 2])
        andalso not (Lib.versionMatches (SOME [1], Lib.VerExact [1, 2]))
        andalso not (Lib.versionMatches (NONE, Lib.VerExact [1])))
      val () = check ("VerSub >= <= and or not",
        Lib.versionMatches (SOME [2, 3],
          Lib.VerSub [Lib.SubVerGe 2, Lib.SubVerAnd [Lib.SubVerGe 1, Lib.SubVerLe 5]])
        andalso not (Lib.versionMatches (SOME [1, 3], Lib.VerSub [Lib.SubVerGe 2]))
        andalso Lib.versionMatches (SOME [3, 0],
          Lib.VerNot (Lib.VerExact [2])))

      (* parseLibName & validation *)
      val sGood = Stx.fromSpanned (hd (R.readSpanned (r7, "<t>", "(srfi 1)")))
      val () = check ("parseLibName (srfi 1)", Lib.parseLibName sGood = ["srfi", "1"])
      val sNeg = Stx.fromSpanned (hd (R.readSpanned (r7, "<t>", "(srfi -1)")))
      val () = Expect.raises ("reject negative int in lib name", isLibErr, fn () => Lib.parseLibName sNeg)
      val sDot = Stx.fromSpanned (hd (R.readSpanned (r7, "<t>", "(a .. b)")))
      val () = Expect.raises ("reject .. in lib name", isLibErr, fn () => Lib.parseLibName sDot)
      val sVerInR7 = Stx.fromSpanned (hd (R.readSpanned (r7, "<t>", "(foo (6))")))
      val () = Expect.raises ("R7RS rejects version in name", isLibErr,
        fn () => Lib.parseLibNameAndVersion (false, sVerInR7))
      val (r6Nm, r6Ver) = Lib.parseLibNameAndVersion (true, sVerInR7)
      val () = check ("R6RS allows version in name", r6Nm = ["foo"] andalso r6Ver = SOME [6])

      (* Phased import sets (for ... (meta N)) ready for M18, rejected in R7RS *)
      val sFor = Stx.fromSpanned (hd (R.readSpanned (r6, "<t>", "(for (rnrs base) run expand (meta 2))")))
      val () = Expect.raises ("R7RS rejects (for ...)", isLibErr, fn () => Lib.parseImportSet (r7, sFor))
      val impFor = Lib.parseImportSet (r6, sFor)
      val sampleBs : Ex.exported_binding list = [
        {name = "lambda", phase = 0, scopes = Sc.empty, target = Ex.ExpCore "lambda"}
      ]
      val shifted = Lib.applyImportSet (impFor, sampleBs)
      val phases = List.map (fn (b, sh) => #phase b + sh) shifted
      val () = check ("applyImportSet ImpFor shifts to [0,1,2]", phases = [0, 1, 2])
    in
      ()
    end

  (* ---- 2. define-library, export/rename, private helpers & mutable state ---- *)

  fun testDefineLibraryAndExports () =
    let
      val opts = Lib.defaultOptions r7

      (* Basic define-library + export rename + define-values + private helper + mutation *)
      val () = expectStr ("define-library export rename + state + define-values", opts,
        "(define-library (my counter)\n\
        \  (export count (rename bump! inc!) get-pair)\n\
        \  (import (scheme base))\n\
        \  (begin\n\
        \    (define step 2)\n\
        \    (define count 10)\n\
        \    (define (bump!) (set! count (+ count step)) count)\n\
        \    (define-values (p1 p2) (values 100 200))\n\
        \    (define (get-pair) (list p1 p2))))\n\
        \(import (scheme base) (my counter))\n\
        \(define a (inc!))\n\
        \(define b count)\n\
        \(list a b (get-pair))",
        "(12 12 (100 200))")

      (* Re-exporting imported value and macro with rename *)
      val () = expectStr ("re-export imported value and macro with rename", opts,
        "(define-library (lib base-x)\n\
        \  (export base-val add-base)\n\
        \  (import (scheme base))\n\
        \  (begin\n\
        \    (define secret 7)\n\
        \    (define base-val 35)\n\
        \    (define-syntax add-base\n\
        \      (syntax-rules () ((_ n) (+ n base-val secret))))))\n\
        \(define-library (lib mid)\n\
        \  (export (rename base-val bv) (rename add-base plus-b))\n\
        \  (import (lib base-x)))\n\
        \(import (only (scheme base) list) (lib mid))\n\
        \(list bv (plus-b 8))",
        "(35 50)")

      (* Unexported helper is encapsulated (cannot be accessed directly), even when macro uses it *)
      val () = Expect.raises ("unexported library helper is hidden from importer", isExpandErr, fn () =>
        Lib.compileProgram (opts, "<test>",
          "(define-library (lib priv)\n\
          \  (export mac)\n\
          \  (import (scheme base))\n\
          \  (begin\n\
          \    (define hidden 99)\n\
          \    (define-syntax mac (syntax-rules () ((_) hidden)))))\n\
          \(import (lib priv))\n\
          \hidden"))

      (* Exported macro works even when caller shadows helper name and does NOT import + *)
      val () = expectInt ("macro hygiene protects private helper against caller shadowing", opts,
        "(define-library (lib mac)\n\
        \  (export mk)\n\
        \  (import (scheme base))\n\
        \  (begin\n\
        \    (define (helper x) (+ x 40))\n\
        \    (define-syntax mk (syntax-rules () ((_ v) (helper v))))))\n\
        \(import (only (scheme base) let lambda) (lib mac))\n\
        \(let ((helper (lambda (x) 0)))\n\
        \  (mk 2))",
        42)

      (* Shadowing an imported binding inside a library and exporting the new binding *)
      val () = expectInt ("library define shadows import and exports new binding", opts,
        "(define-library (lib shadow)\n\
        \  (export +)\n\
        \  (import (rename (scheme base) (+ real+)) (only (scheme base) define))\n\
        \  (begin\n\
        \    (define (+ a b) (real+ a (real+ b 10)))))\n\
        \(import (lib shadow))\n\
        \(+ 1 2)",
        13)

      (* Export errors: duplicate export, undefined export, unknown decl *)
      val () = expectLibErrMsg ("duplicate export rejected", "duplicate export", fn () =>
        Lib.compileProgram (opts, "<test>",
          "(define-library (bad dup) (export a (rename b a)) (import (scheme base)) (begin (define a 1) (define b 2)))"))
      val () = expectLibErrMsg ("undefined export rejected", "not defined", fn () =>
        Lib.compileProgram (opts, "<test>",
          "(define-library (bad undef) (export nope) (import (scheme base)))"))
      val () = expectLibErrMsg ("unknown library declaration rejected", "unknown library declaration", fn () =>
        Lib.compileProgram (opts, "<test>",
          "(define-library (bad decl) (bogus 1 2))"))
    in
      ()
    end

  (* ---- 3. import modifiers (only, except, prefix, rename), literals, conflicts ---- *)

  fun testImportModifiers () =
    let
      val opts = Lib.defaultOptions r7

      (* only, except, prefix, rename including simultaneous swap *)
      val () = expectStr ("import only/except/prefix/rename swap", opts,
        "(define-library (lib ops)\n\
        \  (export a b c d)\n\
        \  (import (scheme base))\n\
        \  (begin (define a 1) (define b 2) (define c 3) (define d 4)))\n\
        \(import (only (scheme base) list)\n\
        \        (prefix (only (lib ops) a b) p:)\n\
        \        (rename (except (lib ops) a b) (c d) (d c)))\n\
        \(list p:a p:b c d)",
        "(1 2 4 3)")

      (* only restricts scope: unimported binding is unbound *)
      val () = Expect.raises ("import (only (scheme base) +) excludes -", isExpandErr, fn () =>
        Lib.compileProgram (opts, "<test>",
          "(import (only (scheme base) +))\n\
          \(- 5 2)"))

      (* except removes binding *)
      val () = Expect.raises ("import (except (scheme base) -) excludes -", isExpandErr, fn () =>
        Lib.compileProgram (opts, "<test>",
          "(import (except (scheme base) -))\n\
          \(- 5 2)"))

      (* syntax-rules literals (else) match across libraries & respect local shadowing *)
      val () = expectStr ("syntax-rules literal else across libraries + shadow", opts,
        "(define-library (lib cond)\n\
        \  (export my-cond)\n\
        \  (import (scheme base))\n\
        \  (begin\n\
        \    (define-syntax my-cond\n\
        \      (syntax-rules (else)\n\
        \        ((_) #f)\n\
        \        ((_ (else e)) e)\n\
        \        ((_ (t e) rest ...) (if t e (my-cond rest ...)))))))\n\
        \(import (scheme base) (lib cond))\n\
        \(list (my-cond (#f 1) (else 2))\n\
        \      (let ((else #f)) (my-cond (else 1) (#t 3))))",
        "(2 3)")

      (* Idempotent diamond import of same binding succeeds; conflicting import fails *)
      val () = expectInt ("idempotent diamond re-import succeeds", opts,
        "(define-library (d a) (export v) (import (scheme base)) (begin (define v 21)))\n\
        \(define-library (d b) (export v) (import (d a)))\n\
        \(define-library (d c) (export v) (import (d a)))\n\
        \(import (scheme base) (d b) (d c))\n\
        \(+ v v)",
        42)

      val () = expectLibErrMsg ("conflicting duplicate import rejected", "conflicting duplicate import", fn () =>
        Lib.compileProgram (opts, "<test>",
          "(define-library (d1) (export x) (import (scheme base)) (begin (define x 1)))\n\
          \(define-library (d2) (export x) (import (scheme base)) (begin (define x 2)))\n\
          \(import (d1) (d2))\n\
          \x"))

      (* Import modifier errors *)
      val () = expectLibErrMsg ("import only missing id rejected", "not exported", fn () =>
        Lib.compileProgram (opts, "<test>",
          "(define-library (m1) (export a) (import (scheme base)) (begin (define a 1)))\n\
          \(import (only (m1) missing))\n\
          \1"))
      val () = expectLibErrMsg ("import rename collision rejected", "collision", fn () =>
        Lib.compileProgram (opts, "<test>",
          "(define-library (m2) (export a b) (import (scheme base)) (begin (define a 1) (define b 2)))\n\
          \(import (rename (m2) (a b)))\n\
          \b"))
    in
      ()
    end

  (* ---- 4. include, include-ci, and include-library-declarations ---- *)

  fun testIncludeAndIncludeCi () =
    let
      val dir = mkTempDir "scm_lib_inc"
      val sub = OS.Path.concat (dir, "sub")
      val () = ensureDir sub
      val () = writeFile (OS.Path.concat (dir, "vals.scm"),
        "(define CaseSensitive 100)\n\
        \(define casesensitivenot 1)\n")
      val () = writeFile (OS.Path.concat (dir, "folded.scm"),
        "(define FOO 10)\n\
        \(define (ADD_STRA\195\159E x) (+ Foo x))\n\
        \(define |KeepCase| 77)\n\
        \#!no-fold-case\n\
        \(define MixedAfter 55)\n")
      val () = writeFile (OS.Path.concat (sub, "decls.sldinc"),
        "(export from-decl ci-res sensitive-res keep-case mixed-after)\n\
        \(import (scheme base))\n\
        \(include \"../vals.scm\")\n\
        \(include-ci \"../folded.scm\")\n\
        \(begin\n\
        \  (define from-decl 5)\n\
        \  (define ci-res (add_strasse 32))\n\
        \  (define sensitive-res CaseSensitive)\n\
        \  (define keep-case |KeepCase|)\n\
        \  (define mixed-after MixedAfter))\n")

      val mainFile = OS.Path.concat (dir, "main.scm")
      val sldSrc =
        "(define-library (inc test)\n\
        \  (include-library-declarations \"sub/decls.sldinc\"))\n\
        \(import (scheme base) (inc test))\n\
        \(list from-decl ci-res sensitive-res keep-case mixed-after)"

      val opts = {
        dialect = r7,
        libDirs = [dir],
        shareDir = NONE,
        version = "0.1.0",
        littleEndian = NONE,
        isWindows = NONE,
        builtinLibs = [],
        includeBuiltinDefaults = true,
        defaultEnvWhenNoImport = true
      }

      val () =
        let val got = I.valueToString (evalProg (opts, mainFile, sldSrc)) in
          Expect.eq (fn s => s) ("include / include-ci / include-library-declarations",
            "(5 42 100 77 55)", fn () => got)
        end

      (* Top-level / begin include & include-ci *)
      val () = expectStr ("begin include-ci", opts,
        "(import (scheme base))\n\
        \(begin (include-ci \"folded.scm\"))\n\
        \(list foo (add_strasse 1))",
        "(10 11)")

      (* Circular include-library-declarations rejected *)
      val () = writeFile (OS.Path.concat (dir, "cyc1.inc"),
        "(include-library-declarations \"cyc2.inc\")\n")
      val () = writeFile (OS.Path.concat (dir, "cyc2.inc"),
        "(include-library-declarations \"cyc1.inc\")\n")
      val () = expectLibErrMsg ("circular include-library-declarations rejected", "circular", fn () =>
        Lib.compileProgram (opts, mainFile,
          "(define-library (cyc inc) (include-library-declarations \"cyc1.inc\"))"))

      (* Missing include file rejected *)
      val () = expectLibErrMsg ("missing include file rejected", "include file not found", fn () =>
        Lib.compileProgram (opts, mainFile,
          "(define-library (miss inc) (include \"does_not_exist.scm\"))"))
    in
      ()
    end

  (* ---- 5. cond-expand, strict zero-SRFI-leakage, --ext=srfi-1, (library ...) ---- *)

  fun testCondExpandAndSrfiGating () =
    let
      val dir = mkTempDir "scm_lib_ce"
      val srfiDir = OS.Path.concat (dir, "srfi")
      val () = ensureDir srfiDir
      val () = writeFile (OS.Path.concat (srfiDir, "1.sld"),
        "(define-library (srfi 1)\n\
        \  (export first second)\n\
        \  (import (scheme base))\n\
        \  (begin\n\
        \    (define (first xs) (car xs))\n\
        \    (define (second xs) (car (cdr xs)))))\n")

      val strictOpts : Lib.options = {
        dialect = r7,
        libDirs = [dir],
        shareDir = NONE,
        version = "1.2.3",
        littleEndian = SOME true,
        isWindows = SOME false,
        builtinLibs = [],
        includeBuiltinDefaults = true,
        defaultEnvWhenNoImport = true
      }

      (* Zero SRFI leakage in standardFeatures *)
      val strictFeats = Lib.standardFeatures strictOpts
      val () = check ("strict mode has zero srfi-* features",
        not (List.exists (fn f => String.isPrefix "srfi-" f) strictFeats))
      val () = check ("strict mode advertises standard features",
        List.exists (fn f => f = "r7rs") strictFeats andalso
        List.exists (fn f => f = "exact-closed") strictFeats andalso
        List.exists (fn f => f = "exact-complex") strictFeats andalso
        List.exists (fn f => f = "ieee-float") strictFeats andalso
        List.exists (fn f => f = "full-unicode") strictFeats andalso
        List.exists (fn f => f = "ratios") strictFeats andalso
        List.exists (fn f => f = "posix") strictFeats andalso
        List.exists (fn f => f = "little-endian") strictFeats andalso
        List.exists (fn f => f = "rscheme") strictFeats andalso
        List.exists (fn f => f = "rscheme-1.2.3") strictFeats)

      (* Test cond-expand features & (library ...) predicates in strict mode *)
      val () = expectStr ("cond-expand strict features + (library ...) predicates", strictOpts,
        "(define-library (ce check)\n\
        \  (export ans)\n\
        \  (import (scheme base))\n\
        \  (cond-expand\n\
        \    (srfi-1 (begin (define ans 'leaked-srfi-1)))\n\
        \    ((library (srfi 1)) (begin (define ans 'leaked-lib-srfi-1)))\n\
        \    ((library (rnrs base)) (begin (define ans 'leaked-rnrs)))\n\
        \    ((library (scheme no-such-lib)) (begin (define ans 'bad-missing)))\n\
        \    ((and r7rs exact-closed exact-complex ieee-float full-unicode ratios\n\
        \          posix little-endian rscheme rscheme-1.2.3\n\
        \          (library (scheme base))\n\
        \          (not windows)\n\
        \          (not big-endian)\n\
        \          (not srfi-1)\n\
        \          (or nonexistent r7rs))\n\
        \     (begin (define ans 'strict-ok)))\n\
        \    (else (begin (define ans 'else-branch)))))\n\
        \(import (scheme base) (ce check))\n\
        \ans",
        "strict-ok")

      (* Windows + big-endian simulated options *)
      val winBeOpts : Lib.options = {
        dialect = r7,
        libDirs = [],
        shareDir = NONE,
        version = "0.9",
        littleEndian = SOME false,
        isWindows = SOME true,
        builtinLibs = [],
        includeBuiltinDefaults = true,
        defaultEnvWhenNoImport = true
      }
      val () = expectStr ("cond-expand windows + big-endian", winBeOpts,
        "(define-library (ce win)\n\
        \  (export res)\n\
        \  (import (scheme base))\n\
        \  (cond-expand\n\
        \    ((and windows big-endian (not posix) (not little-endian) rscheme-0.9)\n\
        \     (begin (define res 'win-be)))\n\
        \    (else (begin (define res 'wrong)))))\n\
        \(import (ce win)) res",
        "win-be")

      (* Strict mode rejects (import (srfi 1)) even though srfi/1.sld exists on disk *)
      val () = expectLibErrMsg ("strict mode rejects (import (srfi 1))", "disabled in strict mode", fn () =>
        Lib.compileProgram (strictOpts, "<test>",
          "(import (scheme base) (srfi 1)) (first '(1 2))"))

      (* --ext=srfi-1 enables srfi-1 feature, (library (srfi 1)), and (import (srfi 1)),
         while srfi-2 remains disabled! *)
      val srfi1Opts : Lib.options = {
        dialect = r7Srfi1,
        libDirs = [dir],
        shareDir = NONE,
        version = "1.2.3",
        littleEndian = SOME true,
        isWindows = SOME false,
        builtinLibs = [],
        includeBuiltinDefaults = true,
        defaultEnvWhenNoImport = true
      }
      val () = expectStr ("--ext=srfi-1 enables srfi-1 and leaves srfi-2 disabled", srfi1Opts,
        "(import (scheme base))\n\
        \(cond-expand\n\
        \  ((and srfi-1 (library (srfi 1)) (not srfi-2) (not (library (srfi 2))))\n\
        \   (import (srfi 1))))\n\
        \(list (first '(10 20 30)) (second '(10 20 30)))",
        "(10 20)")

      (* Unsatisfied cond-expand & non-last else errors *)
      val () = expectLibErrMsg ("unsatisfied cond-expand rejected", "no matching clause", fn () =>
        Lib.compileProgram (strictOpts, "<test>",
          "(define-library (ce fail) (cond-expand (no-such-feature (begin 1))))"))
      val () = expectLibErrMsg ("cond-expand else must be last", "else clause must be last", fn () =>
        Lib.compileProgram (strictOpts, "<test>",
          "(define-library (ce badelse) (cond-expand (else (begin 1)) (r7rs (begin 2))))"))

      (* Expression-level cond-expand (library ...) queries ScmLibrary via setHasLibraryHook *)
      val () = expectStr ("expression-level cond-expand (library ...) in strict mode", strictOpts,
        "(import (scheme base))\n\
        \(list (cond-expand ((library (scheme base)) #t) (else #f))\n\
        \      (cond-expand ((library (srfi 1)) #t) (else #f))\n\
        \      (cond-expand ((library (rnrs base)) #t) (else #f)))",
        "(#t #f #f)")
      val () = expectStr ("expression-level cond-expand (library (srfi 1)) with --ext=srfi-1", srfi1Opts,
        "(import (scheme base))\n\
        \(list (cond-expand ((library (scheme base)) #t) (else #f))\n\
        \      (cond-expand ((library (srfi 1)) #t) (else #f))\n\
        \      (cond-expand ((library (srfi 2)) #t) (else #f)))",
        "(#t #t #f)")

      (* --ext=srfi-13 allows internal (srfi 14) dependency while rejecting direct (srfi 14) *)
      val srfi13OnlyOpts : Lib.options = {
        dialect = {std = D.R7rsSmall, phasing = D.Explicit, exts = {srfi = [13], r4rsMacros = false}},
        libDirs = [dir],
        shareDir = NONE,
        version = "1.2.3",
        littleEndian = SOME true,
        isWindows = SOME false,
        builtinLibs = [],
        includeBuiltinDefaults = true,
        defaultEnvWhenNoImport = true
      }
      val srfi13And14Opts : Lib.options = {
        dialect = {std = D.R7rsSmall, phasing = D.Explicit, exts = {srfi = [13, 14], r4rsMacros = false}},
        libDirs = [dir],
        shareDir = NONE,
        version = "1.2.3",
        littleEndian = SOME true,
        isWindows = SOME false,
        builtinLibs = [],
        includeBuiltinDefaults = true,
        defaultEnvWhenNoImport = true
      }
      val () = expectStr ("--ext=srfi-13 allows internal (srfi 14) import", srfi13OnlyOpts,
        "(import (srfi 13)) (string-contains \"hello\" \"ell\")", "1")
      val () = expectStr ("--ext=srfi-13,srfi-14 preserves shared char-set record identity", srfi13And14Opts,
        "(import (srfi 13) (srfi 14)) (string-index \"abc\" char-set:letter)", "0")
      val () = expectLibErrMsg ("--ext=srfi-13 rejects direct user (import (srfi 14))", "disabled in strict mode", fn () =>
        Lib.compileProgram (srfi13OnlyOpts, "<test>",
          "(import (srfi 13) (srfi 14)) 1"))
    in
      ()
    end

  (* ---- 6. .sld search across -I and --share, multiple libs per file, cycles, segregation ---- *)

  fun testSldSearchCyclesAndSegregation () =
    let
      val dir1 = mkTempDir "scm_lib_i1"
      val dir2 = mkTempDir "scm_lib_i2"
      val share = mkTempDir "scm_lib_share"

      (* dir1 overrides dir2 for (pkg util); dir2 holds (pkg extra); share holds (share mod) *)
      val () = writeFile (OS.Path.concat (dir1, "pkg/util.sld"),
        "(define-library (pkg util)\n\
        \  (export origin)\n\
        \  (import (scheme base))\n\
        \  (begin (define origin 'from-i1)))\n")
      val () = writeFile (OS.Path.concat (dir2, "pkg/util.sld"),
        "(define-library (pkg util)\n\
        \  (export origin)\n\
        \  (import (scheme base))\n\
        \  (begin (define origin 'from-i2)))\n")
      val () = writeFile (OS.Path.concat (dir2, "pkg/extra.sld"),
        "(define-library (pkg extra)\n\
        \  (export val-extra)\n\
        \  (import (scheme base) (pkg util))\n\
        \  (begin (define val-extra (list origin 'from-extra))))\n")

      (* Multiple define-library declarations in a single .sld file under share/r7rs/ *)
      val () = writeFile (OS.Path.concat (share, "r7rs/share/mod.sld"),
        "(define-library (share mod)\n\
        \  (export combined)\n\
        \  (cond-expand\n\
        \    ((library (share mod helper))\n\
        \     (import (scheme base) (share mod helper))\n\
        \     (begin (define combined (+ helper-val 2))))\n\
        \    (else\n\
        \     (import (scheme base))\n\
        \     (begin (define combined 0)))))\n\
        \(define-library (share mod helper)\n\
        \  (export helper-val)\n\
        \  (import (scheme base))\n\
        \  (begin (define helper-val 40)))\n")

      val searchOpts : Lib.options = {
        dialect = r7,
        libDirs = [dir1, dir2],
        shareDir = SOME share,
        version = "0.1.0",
        littleEndian = NONE,
        isWindows = NONE,
        builtinLibs = [],
        includeBuiltinDefaults = true,
        defaultEnvWhenNoImport = true
      }

      val res = Lib.compileProgram (searchOpts, "<main>",
        "(import (scheme base) (pkg extra) (share mod))\n\
        \(list val-extra combined)")

      (* Verify per-library compiled_unit topological order and ScmIface metadata *)
      val unitNames = List.map (fn (u : Lib.compiled_unit) => #name (#iface u)) (#units res)
      val () = check ("topological order has (pkg util) before (pkg extra)",
        unitNames = [["pkg", "util"], ["pkg", "extra"], ["share", "mod", "helper"], ["share", "mod"]])

      val fixed = L.fixProgram (#linkedProgram res)
      val conv = A.convertProgram fixed
      val () = CL.checkPhase CL.PostLower conv
      val outVal =
        case I.runProgram (conv, I.defaultConfig) of
          I.Done v => I.valueToString v
        | other => Expect.fail "expected Done"
      val () = Expect.eq (fn s => s) ("-I precedence + --share + multi-lib .sld",
        "((from-i1 from-extra) 42)", fn () => outVal)

      (* Cross-standard segregation (D10): (rnrs ...) rejected in R7RS mode *)
      val () = expectLibErrMsg ("R7RS rejects (rnrs base)", "cannot be imported in r7rs-small mode", fn () =>
        Lib.compileProgram (searchOpts, "<bad>", "(import (rnrs base)) 1"))
      val () = expectLibErrMsg ("R7RS rejects (rnrs io ports)", "cannot be imported in r7rs-small mode", fn () =>
        Lib.compileProgram (searchOpts, "<bad>", "(import (rnrs io ports)) 1"))

      (* Cross-standard segregation (D10): (scheme ...) rejected in R6RS mode *)
      val r6Opts = Lib.defaultOptions r6
      val () = expectLibErrMsg ("R6RS rejects (scheme base)", "cannot be imported in r6rs mode", fn () =>
        Lib.compileProgram (r6Opts, "<bad>", "(import (scheme base)) 1"))

      (* Circular library import rejection: inline and on-disk *)
      val () = expectLibErrMsg ("circular inline import rejected", "circular library import", fn () =>
        Lib.compileProgram (searchOpts, "<cyc>",
          "(define-library (cyc a) (export x) (import (scheme base) (cyc b)) (begin (define x 1)))\n\
          \(define-library (cyc b) (export y) (import (scheme base) (cyc a)) (begin (define y 2)))\n\
          \(import (cyc a)) x"))

      val () = writeFile (OS.Path.concat (dir1, "loop/p.sld"),
        "(define-library (loop p) (export a) (import (loop q)) (begin))\n")
      val () = writeFile (OS.Path.concat (dir1, "loop/q.sld"),
        "(define-library (loop q) (export b) (import (loop r)) (begin))\n")
      val () = writeFile (OS.Path.concat (dir1, "loop/r.sld"),
        "(define-library (loop r) (export c) (import (loop p)) (begin))\n")
      val () = expectLibErrMsg ("circular 3-way .sld import rejected", "circular library import", fn () =>
        Lib.compileProgram (searchOpts, "<cyc3>", "(import (loop p)) 1"))

      (* Direct topoSort check *)
      val lA : Lib.library_def = {
        name = ["t", "a"], version = NONE, exports = [],
        imports = [Lib.ImpLib {name = ["t", "b"], verRef = Lib.VerAny, span = S.noSpan}],
        body = [], isR6rs = false, sourceFile = "", span = S.noSpan
      }
      val lB : Lib.library_def = {
        name = ["t", "b"], version = NONE, exports = [], imports = [],
        body = [], isR6rs = false, sourceFile = "", span = S.noSpan
      }
      val sorted = Lib.topoSort ([lA, lB], [["t", "a"]])
      val () = check ("topoSort puts dependency first",
        List.map #name sorted = [["t", "b"], ["t", "a"]])
    in
      ()
    end

  val tests =
    Test.describe "scm/unit/library_r7rs" [
      Test.it "unified-ir-and-versions" testUnifiedIrAndVersions,
      Test.it "define-library-and-exports" testDefineLibraryAndExports,
      Test.it "import-modifiers" testImportModifiers,
      Test.it "include-and-include-ci" (fn () =>
        (testIncludeAndIncludeCi (); cleanupTempDirs ())
        handle e => (cleanupTempDirs (); raise e)),
      Test.it "cond-expand-and-srfi-gating" (fn () =>
        (testCondExpandAndSrfiGating (); cleanupTempDirs ())
        handle e => (cleanupTempDirs (); raise e)),
      Test.it "sld-search-cycles-and-segregation" (fn () =>
        (testSldSearchCyclesAndSegregation (); cleanupTempDirs ())
        handle e => (cleanupTempDirs (); raise e))
    ]
end

structure ScmLibraryR7rsMain = Main (struct val name = "scm/unit/library_r7rs" val tests = ScmLibraryR7rsTest.tests end)
val () = ScmLibraryR7rsMain.main ()
