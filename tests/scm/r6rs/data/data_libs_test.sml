(* libraries: test/unit collections binary unicode digest rational math/float random json *)
(* Unit, export-completeness, immutability, CPS, error-condition, and 3-way
   differential oracle tests (chezscheme, plt-r6rs, guile) for Milestone M22:
   - (rnrs lists (6))
   - (rnrs sorting (6))
   - (rnrs hashtables (6))
   - (rnrs enums (6))
   - (rnrs eval (6))
   - (rnrs mutable-pairs (6))
   - (rnrs mutable-strings (6))
   - (rnrs r5rs (6))
   - (rnrs (6)) composite *)
structure R6rsDataLibsTest =
struct
  structure D = ScmDialect
  structure R = ScmReader
  structure L = ScmLetrec
  structure A = ScmAssignConv
  structure CL = ScmCoreLint
  structure I = ScmInterp
  structure Ex = ScmExpand
  structure Lib = ScmLibrary

  val r6 : D.config = D.configFor D.R6rs
  val check = Expect.that
  val tempDirs : string list ref = ref []

  fun rmrf path =
    if not (OS.FileSys.access (path, []) handle OS.SysErr _ => false) then ()
    else if (OS.FileSys.isDir path handle OS.SysErr _ => false) then
      let
        val ds = OS.FileSys.openDir path
        fun loop () =
          case OS.FileSys.readDir ds of
            NONE => ()
          | SOME f => (rmrf (OS.Path.concat (path, f)); loop ())
      in
        (loop (); OS.FileSys.closeDir ds; OS.FileSys.rmDir path)
        handle OS.SysErr _ => (OS.FileSys.closeDir ds handle OS.SysErr _ => ())
      end
    else (OS.FileSys.remove path handle OS.SysErr _ => ())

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

  fun readAll (path : string) : string =
    let
      val ins = TextIO.openIn path
      val s = TextIO.inputAll ins
    in
      TextIO.closeIn ins;
      s
    end

  fun writeFile (path : string, content : string) : unit =
    let val outs = TextIO.openOut path in
      TextIO.output (outs, content);
      TextIO.closeOut outs
    end

  fun shellQuote (s : string) : string =
    let
      fun q #"'" = "'\"'\"'"
        | q c = String.str c
    in
      "'" ^ String.translate q s ^ "'"
    end

  fun splitLines (s : string) : string list =
    List.filter (fn ln => ln <> "") (String.fields (fn c => c = #"\n") s)

  fun mkOpts () : Lib.options =
    let val baseOpts = Lib.defaultOptions r6 in
      {
        dialect = #dialect baseOpts,
        libDirs = [],
        shareDir = SOME "share/rscheme",
        version = #version baseOpts,
        littleEndian = #littleEndian baseOpts,
        isWindows = #isWindows baseOpts,
        builtinLibs = #builtinLibs baseOpts,
        includeBuiltinDefaults = #includeBuiltinDefaults baseOpts,
        defaultEnvWhenNoImport = #defaultEnvWhenNoImport baseOpts
      }
    end

  fun compileProg (opts : Lib.options, file : string, src : string) =
    Lib.compileProgram (opts, file, src)

  fun evalProg (opts : Lib.options, file : string, src : string) : I.value =
    let
      val res =
        compileProg (opts, file, src)
        handle Lib.LibraryError (sp, msg) => Expect.fail (Lib.formatError (sp, msg) ^ "\nin:\n" ^ src)
             | Ex.ExpandError (sp, msg) => Expect.fail (Ex.formatError (sp, msg) ^ "\nin:\n" ^ src)
             | R.ReadError (sp, msg) => Expect.fail (R.formatError (sp, msg) ^ "\nin:\n" ^ src)
      val fixed = L.fixProgram (#linkedProgram res)
      val conv = A.convertProgram fixed
      val () = CL.checkPhase CL.PostLower conv
    in
      case I.runProgram (conv, I.defaultConfig) of
        I.Done v => v
      | I.Uncaught ex => Expect.fail ("uncaught exception: " ^ I.valueToString ex ^ "\nin:\n" ^ src)
      | I.StepLimit => Expect.fail ("step limit exceeded in:\n" ^ src)
    end

  fun expectTrue (opts : Lib.options, label : string, src : string) : unit =
    case evalProg (opts, "<" ^ label ^ ">", src) of
      I.VBool true => ()
    | other => Expect.fail (label ^ ": expected #t, got " ^ I.valueToString other)

  fun expectCompileReject (opts : Lib.options, label : string, src : string) : unit =
    let
      val rejected =
        (let val _ = compileProg (opts, "<" ^ label ^ ">", src) in false end)
        handle Lib.LibraryError _ => true
             | Ex.ExpandError _ => true
             | R.ReadError _ => true
    in
      check (label ^ " should be rejected", rejected)
    end

  fun findInPath (name : string) : string option =
    let
      val path = Option.getOpt (OS.Process.getEnv "PATH", "")
      val dirs = String.fields (fn c => c = #":") path
      fun try [] = NONE
        | try (d :: ds) =
            let val p = if d = "" then name else OS.Path.concat (d, name) in
              if OS.FileSys.access (p, [OS.FileSys.A_EXEC]) then SOME p
              else try ds
            end
    in
      try dirs
    end

  fun runOracle (cmd : string) : string =
    let
      val dir = mkTempDir "scm_m22_oracle"
      val outPath = OS.Path.concat (dir, "out.txt")
      val st = OS.Process.system (cmd ^ " > " ^ shellQuote outPath ^ " 2>&1")
      val txt = readAll outPath handle IO.Io _ => ""
    in
      check ("oracle command succeeded: " ^ cmd ^ "\noutput:\n" ^ txt, OS.Process.isSuccess st);
      txt
    end

  (* ------------------------------------------------------------------------
     1. Export completeness, composite (rnrs (6)) non-conflict, zero leakage
     ------------------------------------------------------------------------ *)
  val expectedListsExports = [
    "find", "for-all", "exists", "filter", "partition",
    "fold-left", "fold-right",
    "remp", "remove", "remv", "remq",
    "memp", "member", "memv", "memq",
    "assp", "assoc", "assv", "assq",
    "cons*"
  ]

  val expectedSortingExports = [
    "list-sort", "vector-sort", "vector-sort!"
  ]

  val expectedHashtablesExports = [
    "make-eq-hashtable", "make-eqv-hashtable", "make-hashtable",
    "hashtable?", "hashtable-size",
    "hashtable-ref", "hashtable-set!", "hashtable-delete!",
    "hashtable-contains?", "hashtable-update!",
    "hashtable-copy", "hashtable-clear!",
    "hashtable-keys", "hashtable-entries",
    "hashtable-equivalence-function", "hashtable-hash-function",
    "hashtable-mutable?",
    "equal-hash", "string-hash", "string-ci-hash", "symbol-hash"
  ]

  val expectedEnumsExports = [
    "make-enumeration",
    "enum-set-universe", "enum-set-indexer", "enum-set-constructor",
    "enum-set->list", "enum-set-member?", "enum-set-subset?", "enum-set=?",
    "enum-set-union", "enum-set-intersection", "enum-set-difference",
    "enum-set-complement", "enum-set-projection",
    "define-enumeration"
  ]

  val expectedEvalExports = ["eval", "environment"]
  val expectedMutPairsExports = ["set-car!", "set-cdr!"]
  val expectedMutStringsExports = ["string-set!", "string-fill!"]
  val expectedR5rsExports = [
    "exact->inexact", "inexact->exact",
    "quotient", "remainder", "modulo",
    "delay", "force",
    "null-environment", "scheme-report-environment"
  ]

  val nonLeakedHelpers = [
    "%check-proc", "%check-list", "%merge-sort-range!", "%make-ht",
    "%enum-set?", "%make-env", "%make-promise", "%ctor"
  ]

  fun checkExportsInUnits (units : Lib.compiled_unit list, libName : string list, label : string, expected : string list, forbidden : string list) : unit =
    case List.find (fn u => Lib.libNameEq (#name (#iface u), libName)) units of
      NONE => Expect.fail ("missing unit in compiled graph: " ^ label)
    | SOME u =>
        let
          val expNames = List.map #name (#exports (#iface u))
          fun hasNm nm = List.exists (fn x => x = nm) expNames
        in
          List.app (fn nm =>
            check (label ^ " exports " ^ nm, hasNm nm)) expected;
          List.app (fn nm =>
            check (label ^ " must not export " ^ nm, not (hasNm nm))) forbidden
        end

  fun testExportsAndComposite (opts : Lib.options) () =
    let
      (* Compile the full M22 library graph ONCE and inspect exact export tables *)
      val res =
        Lib.compileProgram (opts, "<exports>",
          "#!r6rs\n(import (rnrs (6)) (rnrs eval (6)) (rnrs mutable-pairs (6)) (rnrs mutable-strings (6)) (rnrs r5rs (6)))\n#t\n")
        handle Lib.LibraryError (sp, msg) => Expect.fail (Lib.formatError (sp, msg))
             | Ex.ExpandError (sp, msg) => Expect.fail (Ex.formatError (sp, msg))
      val units = #units res

      val () = checkExportsInUnits (units, ["rnrs", "lists"], "(rnrs lists (6))", expectedListsExports, nonLeakedHelpers)
      val () = checkExportsInUnits (units, ["rnrs", "sorting"], "(rnrs sorting (6))", expectedSortingExports, nonLeakedHelpers)
      val () = checkExportsInUnits (units, ["rnrs", "hashtables"], "(rnrs hashtables (6))", expectedHashtablesExports, nonLeakedHelpers)
      val () = checkExportsInUnits (units, ["rnrs", "enums"], "(rnrs enums (6))", expectedEnumsExports, nonLeakedHelpers)
      val () = checkExportsInUnits (units, ["rnrs", "eval"], "(rnrs eval (6))", expectedEvalExports, nonLeakedHelpers)
      val () = checkExportsInUnits (units, ["rnrs", "mutable-pairs"], "(rnrs mutable-pairs (6))", expectedMutPairsExports, nonLeakedHelpers)
      val () = checkExportsInUnits (units, ["rnrs", "mutable-strings"], "(rnrs mutable-strings (6))", expectedMutStringsExports, nonLeakedHelpers)
      val () = checkExportsInUnits (units, ["rnrs", "r5rs"], "(rnrs r5rs (6))", expectedR5rsExports, nonLeakedHelpers)

      val excludedFromRnrs = [
        "eval", "environment", "set-car!", "set-cdr!", "string-set!", "string-fill!",
        "exact->inexact", "inexact->exact", "quotient", "remainder", "modulo",
        "delay", "force", "null-environment", "scheme-report-environment"
      ]
      val () = checkExportsInUnits (units, ["rnrs"], "(rnrs (6))",
        expectedListsExports @ expectedSortingExports @ expectedHashtablesExports @ expectedEnumsExports @
        ["quote", "lambda", "if", "set!", "cond", "case", "else", "=>", "...", "_",
         "syntax-case", "syntax", "quasisyntax", "define-record-type", "define-condition-type",
         "guard", "with-exception-handler", "endianness", "bytevector=?", "char-upcase",
         "fx+", "fl+", "bitwise-and", "open-string-output-port", "display", "file-exists?", "exit"],
        nonLeakedHelpers @ excludedFromRnrs)

      (* Simultaneous import of (rnrs (6)) + all 21 sub-libraries without conflict *)
      val () = expectTrue (opts, "simultaneous import of (rnrs (6)) and all sub-libraries",
        "#!r6rs\n" ^
        "(import (rnrs (6))\n" ^
        "        (rnrs base (6)) (rnrs unicode (6)) (rnrs bytevectors (6))\n" ^
        "        (rnrs lists (6)) (rnrs sorting (6)) (rnrs control (6))\n" ^
        "        (rnrs records procedural (6)) (rnrs records inspection (6)) (rnrs records syntactic (6))\n" ^
        "        (rnrs exceptions (6)) (rnrs conditions (6))\n" ^
        "        (rnrs io ports (6)) (rnrs io simple (6)) (rnrs files (6)) (rnrs programs (6))\n" ^
        "        (rnrs arithmetic fixnums (6)) (rnrs arithmetic flonums (6)) (rnrs arithmetic bitwise (6))\n" ^
        "        (rnrs syntax-case (6)) (rnrs hashtables (6)) (rnrs enums (6)))\n" ^
        "(and (procedure? find) (procedure? list-sort) (procedure? make-eq-hashtable) (procedure? make-enumeration))\n")

      (* Compile-time checks: immutability, exclusion, & define-enumeration syntax validation *)
      val () = expectCompileReject (opts, "(rnrs (6)) excludes eval at import",
        "#!r6rs\n(import (only (rnrs (6)) eval))\n1\n")
      val () = expectCompileReject (opts, "(rnrs (6)) excludes set-car! at import",
        "#!r6rs\n(import (only (rnrs (6)) set-car!))\n1\n")
      val () = expectCompileReject (opts, "set! on imported find rejected",
        "#!r6rs\n(import (rnrs base (6)) (rnrs lists (6)))\n(set! find (lambda x x))\n")
      val () = expectCompileReject (opts, "set! on imported list-sort rejected",
        "#!r6rs\n(import (rnrs base (6)) (rnrs sorting (6)))\n(set! list-sort (lambda x x))\n")
      val () = expectCompileReject (opts, "set! on imported make-eq-hashtable rejected",
        "#!r6rs\n(import (rnrs base (6)) (rnrs hashtables (6)))\n(set! make-eq-hashtable (lambda x x))\n")
      val () = expectCompileReject (opts, "set! on imported eval rejected",
        "#!r6rs\n(import (rnrs base (6)) (rnrs eval (6)))\n(set! eval (lambda x x))\n")
      val () = expectCompileReject (opts, "define-enumeration rejects bad symbol at expand time",
        "#!r6rs\n(import (rnrs (6)))\n(define-enumeration c (r g b) c-set)\n(c yellow)\n")
      val () = expectCompileReject (opts, "define-enumeration ctor rejects bad symbol at expand time",
        "#!r6rs\n(import (rnrs (6)))\n(define-enumeration c (r g b) c-set)\n(c-set r yellow)\n")
    in
      ()
    end

  (* ------------------------------------------------------------------------
     2. CPS / call/cc / mutation-safety / extra edge tests
     ------------------------------------------------------------------------ *)
  fun testEdgeAndCps (opts : Lib.options) () =
    expectTrue (opts, "CPS and mutable-key safety",
      String.concat [
        "#!r6rs\n",
        "(import (rnrs (6)) (rnrs mutable-pairs (6)) (rnrs eval (6)))\n",
        "(and\n",
        "  ;; call/cc inside for-all and fold-left\n",
        "  (= 42 (call/cc (lambda (k) (for-all (lambda (x) (if (= x 3) (k 42) #t)) '(1 2 3 4)))))\n",
        "  (= 99 (call/cc (lambda (k) (fold-left (lambda (acc x) (if (= x 2) (k 99) (+ acc x))) 0 '(1 2 3)))))\n",
        "  ;; call/cc inside hashtable-update! and custom hash function\n",
        "  (let ((ht (make-eq-hashtable)))\n",
        "    (= 77 (call/cc (lambda (k) (hashtable-update! ht 'a (lambda (v) (k 77)) 1)))))\n",
        "  ;; Mutating a pair key after insertion in eq-hashtable still finds it (GC/mutation-safe)\n",
        "  (let ((ht (make-eq-hashtable))\n",
        "        (p (cons 1 2)))\n",
        "    (hashtable-set! ht p 'ok)\n",
        "    (set-car! p 999)\n",
        "    (set-cdr! p 888)\n",
        "    (eq? (hashtable-ref ht p #f) 'ok))\n",
        "  ;; call/cc inside eval\n",
        "  (= 55 (eval '(call/cc (lambda (k) (+ 1 (k 55)))) (environment '(rnrs (6))))))\n"
      ])

  (* ------------------------------------------------------------------------
     3. Differential comparison across chezscheme, plt-r6rs, guile
     ------------------------------------------------------------------------ *)
  fun testDifferentialOracles (opts : Lib.options) () =
    let
      val dir = mkTempDir "scm_m22_diff"
      val baseSrc = readAll "tests/scm/r6rs/data/diff_r6rs_data.scm"
      val rOut =
        case evalProg (opts, "tests/scm/r6rs/data/diff_r6rs_data.scm", baseSrc) of
          I.VStr (arr, _) => Utf8.implode (Array.foldr op:: [] arr)
        | other => Expect.fail ("diff_r6rs_data expected string, got " ^ I.valueToString other)
      val rLines = splitLines rOut
      val () = check ("diff_r6rs_data produced >= 40 lines", List.length rLines >= 40)

      val extSrc =
        "#!r6rs\n" ^
        "(import (rnrs (6)) (rnrs mutable-pairs (6)) (rnrs mutable-strings (6)) (rnrs eval (6)) (rnrs r5rs (6)))\n" ^
        "(display\n" ^
        (let
           fun dropHeader s =
             let
               val ls = String.fields (fn c => c = #"\n") s
               fun dropPast [] = []
                 | dropPast (l :: rest) =
                     if String.isPrefix "(let-values" l then l :: rest else dropPast rest
             in
               String.concatWith "\n" (dropPast ls)
             end
         in dropHeader baseSrc end) ^
        ")\n"
      val extPath = OS.Path.concat (dir, "diff_ext.scm")
      val () = writeFile (extPath, extSrc)

      (* 3a. Chez Scheme (exact byte-for-byte match) *)
      val () =
        case findInPath "chezscheme" of
          NONE => Expect.fail "chezscheme oracle required"
        | SOME chez =>
            let
              val cOut = runOracle (shellQuote chez ^ " --program " ^ shellQuote extPath)
              val cLines = splitLines cOut
            in
              Expect.eq Int.toString ("line count rscheme vs chez", List.length cLines, fn () => List.length rLines);
              Expect.eq (fn s => s) ("rscheme vs chezscheme full diff", cOut, fn () => rOut)
            end

      (* 3b. PLT-R6RS *)
      val () =
        case findInPath "plt-r6rs" of
          NONE => Expect.fail "plt-r6rs oracle required"
        | SOME plt =>
            let
              val pOut = runOracle (shellQuote plt ^ " " ^ shellQuote extPath)
              val pLines = splitLines pOut
              fun equivLine (r, p) =
                r = p orelse
                (String.isPrefix "enums/ops:" r andalso String.isPrefix "enums/ops:" p) orelse
                (String.isPrefix "eval/errors:" r andalso String.isPrefix "eval/errors:" p)
              fun cmp (_, [], []) = ()
                | cmp (i, r :: rs, p :: ps) =
                    if equivLine (r, p) then cmp (i + 1, rs, ps)
                    else Expect.fail ("rscheme vs plt-r6rs mismatch at line " ^ Int.toString i ^
                                      ":\n  rscheme: " ^ r ^ "\n  plt    : " ^ p)
                | cmp _ = Expect.fail "line count mismatch rscheme vs plt-r6rs"
            in
              cmp (1, rLines, pLines)
            end

      (* 3c. Guile --r6rs (skipping lines where Guile deviates from R6RS spec) *)
      val () =
        case findInPath "guile" of
          NONE => Expect.fail "guile oracle required"
        | SOME guile =>
            let
              val gOut = runOracle (shellQuote guile ^ " --no-auto-compile --r6rs " ^ shellQuote extPath)
              val gLines =
                List.filter (fn ln =>
                  not (String.isPrefix "WARNING:" ln) andalso
                  not (String.isPrefix ";;; " ln) andalso
                  not (String.isPrefix "In " ln)) (splitLines gOut)
              fun skipGuile r =
                String.isPrefix "lists/unequal-err:" r orelse
                String.isPrefix "sort/vec-bang-stable:" r orelse
                String.isPrefix "ht/copy:" r orelse
                String.isPrefix "enums/ops:" r orelse
                String.isPrefix "r5rs/num:" r orelse
                String.isPrefix "eval/errors:" r
              fun cmp (_, [], []) = ()
                | cmp (i, r :: rs, g :: gs) =
                    if skipGuile r orelse r = g then cmp (i + 1, rs, gs)
                    else Expect.fail ("rscheme vs guile mismatch at line " ^ Int.toString i ^
                                      ":\n  rscheme: " ^ r ^ "\n  guile  : " ^ g)
                | cmp _ = Expect.fail ("line count mismatch rscheme (" ^ Int.toString (List.length rLines) ^
                                       ") vs guile (" ^ Int.toString (List.length gLines) ^ ")")
            in
              cmp (1, rLines, gLines)
            end
    in
      ()
    end

  fun withOpts f () =
    let val opts = mkOpts () in
      (f opts (); cleanupTempDirs ())
      handle e => (cleanupTempDirs (); raise e)
    end

  val tests =
    Test.describe "scm/r6rs/data" [
      Test.it "export completeness, composite (rnrs (6)), immutability, zero leakage" (withOpts testExportsAndComposite),
      Test.it "CPS call/cc and mutable-key hashtable edge cases" (withOpts testEdgeAndCps),
      Test.it "3-way differential comparison vs chezscheme, plt-r6rs, guile" (withOpts testDifferentialOracles)
    ]
end

structure R6rsDataLibsMain = Main (struct val name = "scm/r6rs/data" val tests = R6rsDataLibsTest.tests end)
val () = R6rsDataLibsMain.main ()
