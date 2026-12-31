(* libraries: test/unit collections binary unicode digest rational math/float random json *)
(* Unit, export-completeness, error-condition, and 3-way differential oracle
   tests (chezscheme, plt-r6rs, guile) for Milestone M21:
   - (rnrs io ports (6))
   - (rnrs io simple (6))
   - (rnrs files (6))
   - (rnrs programs (6)) *)
structure R6rsIoTest =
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

  fun writeFile (path : string, text : string) : unit =
    let
      val outs = TextIO.openOut path
    in
      TextIO.output (outs, text);
      TextIO.closeOut outs
    end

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
      handle Lib.LibraryError (sp, msg) => Expect.fail (Lib.formatError (sp, msg) ^ "\nin:\n" ^ src)
           | Ex.ExpandError (sp, msg) => Expect.fail (Ex.formatError (sp, msg) ^ "\nin:\n" ^ src)
           | R.ReadError (sp, msg) => Expect.fail (R.formatError (sp, msg) ^ "\nin:\n" ^ src)

  fun evalProg (opts : Lib.options, file : string, src : string) : I.value =
    let
      val res = compileProg (opts, file, src)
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

  fun expectTrue (opts : Lib.options, label : string, src : string) : unit =
    case evalProg (opts, "<test>", src) of
      I.VBool true => ()
    | other => Expect.fail (label ^ ": expected #t, got " ^ I.valueToString other)

  fun expectCompileReject (opts : Lib.options, label : string, src : string) : unit =
    let
      val rejected =
        (ignore (Lib.compileProgram (opts, "<reject>", src)); false)
        handle Lib.LibraryError _ => true
             | Ex.ExpandError _ => true
             | R.ReadError _ => true
    in
      check (label ^ " should reject", rejected)
    end

  fun splitLines (s : string) : string list =
    let
      val raw = String.fields (fn c => c = #"\n") s
      fun dropLast [] = []
        | dropLast [""] = []
        | dropLast (x :: xs) = x :: dropLast xs
    in
      dropLast raw
    end

  fun stripPrefix (pfx : string, s : string) : string option =
    if String.isPrefix pfx s then
      SOME (String.extract (s, String.size pfx, NONE))
    else NONE

  fun shellQuote (s : string) : string =
    let
      fun q #"'" = "'\"'\"'"
        | q c = String.str c
    in
      "'" ^ String.translate q s ^ "'"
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
      val dir = mkTempDir "scm_m21_oracle"
      val outPath = OS.Path.concat (dir, "out.txt")
      val st = OS.Process.system (cmd ^ " > " ^ shellQuote outPath ^ " 2>&1")
      val txt = readAll outPath handle IO.Io _ => ""
    in
      check ("oracle command succeeded: " ^ cmd ^ "\noutput:\n" ^ txt, OS.Process.isSuccess st);
      txt
    end

  (* ------------------------------------------------------------------------
     1. Export completeness, non-conflicting re-exports, zero leakage
     ------------------------------------------------------------------------ *)
  val expectedPortsExports = [
    "&i/o", "make-i/o-error", "i/o-error?",
    "&i/o-read", "make-i/o-read-error", "i/o-read-error?",
    "&i/o-write", "make-i/o-write-error", "i/o-write-error?",
    "&i/o-invalid-position", "make-i/o-invalid-position-error", "i/o-invalid-position-error?",
    "i/o-invalid-position-error-position",
    "&i/o-filename", "make-i/o-filename-error", "i/o-filename-error?",
    "i/o-filename-error-filename",
    "&i/o-file-protection", "make-i/o-file-protection-error", "i/o-file-protection-error?",
    "&i/o-file-is-read-only", "make-i/o-file-is-read-only-error", "i/o-file-is-read-only-error?",
    "&i/o-file-already-exists", "make-i/o-file-already-exists-error", "i/o-file-already-exists-error?",
    "&i/o-file-does-not-exist", "make-i/o-file-does-not-exist-error", "i/o-file-does-not-exist-error?",
    "&i/o-port", "make-i/o-port-error", "i/o-port-error?",
    "i/o-port-error-port",
    "&i/o-decoding", "make-i/o-decoding-error", "i/o-decoding-error?",
    "&i/o-encoding", "make-i/o-encoding-error", "i/o-encoding-error?",
    "i/o-encoding-error-char",
    "file-options", "buffer-mode", "buffer-mode?",
    "latin-1-codec", "utf-8-codec", "utf-16-codec",
    "eol-style", "native-eol-style", "error-handling-mode",
    "make-transcoder", "transcoder-codec", "transcoder-eol-style", "transcoder-error-handling-mode",
    "native-transcoder", "bytevector->string", "string->bytevector",
    "eof-object", "eof-object?",
    "port?", "port-transcoder", "textual-port?", "binary-port?", "transcoded-port",
    "port-has-port-position?", "port-position",
    "port-has-set-port-position!?", "set-port-position!",
    "close-port", "call-with-port",
    "input-port?", "port-eof?",
    "open-file-input-port", "open-bytevector-input-port", "open-string-input-port",
    "standard-input-port", "current-input-port",
    "make-custom-binary-input-port", "make-custom-textual-input-port",
    "get-u8", "lookahead-u8", "get-bytevector-n", "get-bytevector-n!", "get-bytevector-some", "get-bytevector-all",
    "get-char", "lookahead-char", "get-string-n", "get-string-n!", "get-string-all", "get-line", "get-datum",
    "output-port?", "flush-output-port", "output-port-buffer-mode",
    "open-file-output-port", "open-bytevector-output-port", "open-string-output-port",
    "standard-output-port", "standard-error-port", "current-output-port", "current-error-port",
    "make-custom-binary-output-port", "make-custom-textual-output-port",
    "put-u8", "put-bytevector", "put-char", "put-string", "put-datum",
    "open-file-input/output-port",
    "make-custom-binary-input/output-port", "make-custom-textual-input/output-port"
  ]

  val expectedSimpleExports = [
    "&i/o", "make-i/o-error", "i/o-error?",
    "&i/o-read", "make-i/o-read-error", "i/o-read-error?",
    "&i/o-write", "make-i/o-write-error", "i/o-write-error?",
    "&i/o-invalid-position", "make-i/o-invalid-position-error", "i/o-invalid-position-error?",
    "i/o-invalid-position-error-position",
    "&i/o-filename", "make-i/o-filename-error", "i/o-filename-error?",
    "i/o-filename-error-filename",
    "&i/o-file-protection", "make-i/o-file-protection-error", "i/o-file-protection-error?",
    "&i/o-file-is-read-only", "make-i/o-file-is-read-only-error", "i/o-file-is-read-only-error?",
    "&i/o-file-already-exists", "make-i/o-file-already-exists-error", "i/o-file-already-exists-error?",
    "&i/o-file-does-not-exist", "make-i/o-file-does-not-exist-error", "i/o-file-does-not-exist-error?",
    "&i/o-port", "make-i/o-port-error", "i/o-port-error?",
    "i/o-port-error-port",
    "&i/o-decoding", "make-i/o-decoding-error", "i/o-decoding-error?",
    "&i/o-encoding", "make-i/o-encoding-error", "i/o-encoding-error?",
    "i/o-encoding-error-char",
    "eof-object", "eof-object?",
    "call-with-input-file", "call-with-output-file",
    "input-port?", "output-port?",
    "current-input-port", "current-output-port", "current-error-port",
    "with-input-from-file", "with-output-to-file",
    "open-input-file", "open-output-file",
    "close-input-port", "close-output-port",
    "read-char", "peek-char", "read",
    "write-char", "newline", "display", "write"
  ]

  val expectedFilesExports = [
    "file-exists?", "delete-file",
    "&i/o", "make-i/o-error", "i/o-error?",
    "&i/o-read", "make-i/o-read-error", "i/o-read-error?",
    "&i/o-write", "make-i/o-write-error", "i/o-write-error?",
    "&i/o-invalid-position", "make-i/o-invalid-position-error", "i/o-invalid-position-error?",
    "i/o-invalid-position-error-position",
    "&i/o-filename", "make-i/o-filename-error", "i/o-filename-error?",
    "i/o-filename-error-filename",
    "&i/o-file-protection", "make-i/o-file-protection-error", "i/o-file-protection-error?",
    "&i/o-file-is-read-only", "make-i/o-file-is-read-only-error", "i/o-file-is-read-only-error?",
    "&i/o-file-already-exists", "make-i/o-file-already-exists-error", "i/o-file-already-exists-error?",
    "&i/o-file-does-not-exist", "make-i/o-file-does-not-exist-error", "i/o-file-does-not-exist-error?"
  ]

  val expectedProgramsExports = [
    "command-line", "exit"
  ]

  fun checkExportsExact (opts : Lib.options, libSpec : string, expected : string list) : unit =
    let
      val src =
        "#!r6rs\n" ^
        "(import (rnrs base (6)) (only " ^ libSpec ^ " " ^ String.concatWith " " expected ^ "))\n" ^
        "#t\n"
      val () = expectTrue (opts, "exports present for " ^ libSpec, src)
      val nonLeaked = ["%make-port", "%port-rtd", "%raise-assert", "%eof-val", "string-set!"]
      val () = List.app (fn sym =>
        expectCompileReject (opts, libSpec ^ " zero leakage of " ^ sym,
          "#!r6rs\n(import (rnrs base (6)) " ^ libSpec ^ ")\n" ^ sym ^ "\n")) nonLeaked
    in
      ()
    end

  fun testExportsAndImmutability (opts : Lib.options) () =
    (checkExportsExact (opts, "(rnrs io ports (6))", expectedPortsExports);
     checkExportsExact (opts, "(rnrs io simple (6))", expectedSimpleExports);
     checkExportsExact (opts, "(rnrs files (6))", expectedFilesExports);
     checkExportsExact (opts, "(rnrs programs (6))", expectedProgramsExports);
     (* Simultaneous import of all 4 libraries without export conflict *)
     expectTrue (opts, "simultaneous import of all 4 M21 libraries",
       "#!r6rs\n" ^
       "(import (rnrs base (6)) (rnrs io ports (6)) (rnrs io simple (6)) (rnrs files (6)) (rnrs programs (6)))\n" ^
       "(and (procedure? get-u8) (procedure? display) (procedure? file-exists?) (procedure? exit))\n");
     (* Syntax validation checks *)
     expectCompileReject (opts, "invalid eol-style rejected",
       "#!r6rs\n(import (rnrs base (6)) (rnrs io ports (6)))\n(eol-style bogus)\n");
     expectCompileReject (opts, "invalid error-handling-mode rejected",
       "#!r6rs\n(import (rnrs base (6)) (rnrs io ports (6)))\n(error-handling-mode bogus)\n");
     expectCompileReject (opts, "invalid buffer-mode rejected",
       "#!r6rs\n(import (rnrs base (6)) (rnrs io ports (6)))\n(buffer-mode bogus)\n");
     expectCompileReject (opts, "invalid file-options rejected",
       "#!r6rs\n(import (rnrs base (6)) (rnrs io ports (6)))\n(file-options bogus)\n");
     (* Export immutability *)
     expectCompileReject (opts, "mutating imported get-u8 rejected",
       "#!r6rs\n(import (rnrs base (6)) (rnrs io ports (6)))\n(set! get-u8 (lambda (x) x))\n"))

  (* ------------------------------------------------------------------------
     2. Custom textual ports, #!fold-case, position/seek, condition hierarchy,
        and missing OS primitive validation
     ------------------------------------------------------------------------ *)
  fun testPortsAndConditions (opts : Lib.options) () =
    let
      val dir = mkTempDir "scm_m21_files"
      val tmpFile = OS.Path.concat (dir, "probe_tmp.dat")
      val missingFile = OS.Path.concat (dir, "does_not_exist_m21.dat")
      val src = String.concat [
        "#!r6rs\n",
        "(import (rnrs base (6)) (rnrs control (6)) (rnrs conditions (6)) (rnrs exceptions (6))\n",
        "        (rnrs bytevectors (6)) (rnrs io ports (6)) (rnrs io simple (6))\n",
        "        (rnrs files (6)) (rnrs programs (6))\n",
        "        (rename (only (rscheme core) string-set!) (string-set! core:string-set!)))\n",
        "(let ((fail #f))\n",
        "  (define (chk tag ok?) (unless ok? (unless fail (set! fail tag))))\n",
        "  (chk 'ct-in\n",
        "  ;; Custom textual input port (partial reads) + custom textual i/o port\n",
        "  (let* ((src \"hello\\nworld\")\n",
        "         (pos 0)\n",
        "         (p (make-custom-textual-input-port\n",
        "              \"ct-in\"\n",
        "              (lambda (buf start count)\n",
        "                (if (>= pos (string-length src))\n",
        "                    0\n",
        "                    (begin\n",
        "                      (core:string-set! buf start (string-ref src pos))\n",
        "                      (set! pos (+ pos 1))\n",
        "                      1)))\n",
        "              (lambda () pos)\n",
        "              (lambda (np) (set! pos np))\n",
        "              #f)))\n",
        "    (and (textual-port? p) (input-port? p) (not (output-port? p)) (not (binary-port? p))\n",
        "         (string=? (get-line p) \"hello\")\n",
        "         (= (port-position p) 6)\n",
        "         (begin (set-port-position! p 0) (= (port-position p) 0))\n",
        "         (let ((buf (make-string 5 #\\space)))\n",
        "           (and (= (get-string-n! p buf 0 5) 5) (string=? buf \"hello\")))\n",
        "         (string=? (get-string-all p) \"\\nworld\")\n",
        "         (eof-object? (get-char p)))))\n",
        "  ;; Custom textual input/output port\n",
        "  (chk 'ct-io\n",
        "  (let* ((q '())\n",
        "         (io (make-custom-textual-input/output-port\n",
        "               \"ct-io\"\n",
        "               (lambda (buf start count)\n",
        "                 (if (null? q) 0\n",
        "                     (begin (core:string-set! buf start (car q)) (set! q (cdr q)) 1)))\n",
        "               (lambda (buf start count)\n",
        "                 (do ((i 0 (+ i 1))) ((= i count))\n",
        "                   (set! q (append q (list (string-ref buf (+ start i))))))\n",
        "                 count)\n",
        "               #f #f #f)))\n",
        "    (put-string io \"abc\")\n",
        "    (and (input-port? io) (output-port? io) (textual-port? io)\n",
        "         (string=? (get-string-all io) \"abc\"))))\n",
        "  ;; #!fold-case / #!no-fold-case in get-datum\n",
        "  (chk 'fold-case\n",
        "  (let ((sp (open-string-input-port \"Foo #!fold-case Bar Baz #!no-fold-case Qux\")))\n",
        "    (equal? (list (get-datum sp) (get-datum sp) (get-datum sp) (get-datum sp))\n",
        "            '(Foo bar baz Qux))))\n",
        "  ;; String output port set-port-position!\n",
        "  (chk 'str-pos\n",
        "  (let-values (((op ex) (open-string-output-port)))\n",
        "    (put-string op \"abcdef\")\n",
        "    (set-port-position! op 2)\n",
        "    (put-string op \"XY\")\n",
        "    (string=? (ex) \"abXYef\")))\n",
        "  ;; Bytevector output port set-port-position!\n",
        "  (chk 'bv-pos\n",
        "  (let-values (((bp bex) (open-bytevector-output-port)))\n",
        "    (put-bytevector bp #vu8(1 2 3 4))\n",
        "    (set-port-position! bp 1)\n",
        "    (put-u8 bp 99)\n",
        "    (bytevector=? (bex) #vu8(1 99 3 4))))\n",
        "  ;; Disjointness & output-port-buffer-mode & standard ports\n",
        "  (chk 'std-disjoint\n",
        "  (let ((si (standard-input-port))\n",
        "        (so (standard-output-port))\n",
        "        (se (standard-error-port))\n",
        "        (tc (native-transcoder)))\n",
        "    (and (binary-port? si) (input-port? si) (not (output-port? si))\n",
        "         (binary-port? so) (output-port? so) (buffer-mode? (output-port-buffer-mode so))\n",
        "         (binary-port? se) (output-port? se) (buffer-mode? (output-port-buffer-mode se))\n",
        "         (textual-port? (current-input-port))\n",
        "         (textual-port? (current-output-port))\n",
        "         (textual-port? (current-error-port))\n",
        "         (not (vector? tc)) (not (vector? si)) (not (vector? (eof-object)))\n",
        "         (not (procedure? si)) (not (pair? si)))))\n",
        "  ;; &i/o* condition inheritance hierarchy\n",
        "  (chk 'io-conds\n",
        "  (let ((c1 (make-i/o-file-is-read-only-error \"ro.txt\"))\n",
        "        (c2 (make-i/o-invalid-position-error -5))\n",
        "        (c3 (make-i/o-encoding-error #f #\\x03bb)))\n",
        "    (and (error? c1) (i/o-error? c1) (i/o-filename-error? c1)\n",
        "         (i/o-file-protection-error? c1) (i/o-file-is-read-only-error? c1)\n",
        "         (string=? (i/o-filename-error-filename c1) \"ro.txt\")\n",
        "         (i/o-error? c2) (i/o-invalid-position-error? c2)\n",
        "         (= (i/o-invalid-position-error-position c2) -5)\n",
        "         (i/o-error? c3) (i/o-port-error? c3) (i/o-encoding-error? c3)\n",
        "         (char=? (i/o-encoding-error-char c3) #\\x03bb))))\n",
        "  ;; UTF-16 odd trailing byte & lone high surrogate across ignore/replace/raise\n",
        "  (chk 'utf16-err\n",
        "  (let ((odd #vu8(#xfe #xff 0 65 66))\n",
        "        (lone-hi #vu8(#xfe #xff 0 65 #xd8 0 0 66)))\n",
        "    (and\n",
        "      (string=? (bytevector->string odd (make-transcoder (utf-16-codec) (eol-style none) (error-handling-mode ignore))) \"A\")\n",
        "      (string=? (bytevector->string odd (make-transcoder (utf-16-codec) (eol-style none) (error-handling-mode replace))) (string #\\A (integer->char #xFFFD)))\n",
        "      (guard (e ((i/o-decoding-error? e) #t) (else #f))\n",
        "        (bytevector->string odd (make-transcoder (utf-16-codec) (eol-style none) (error-handling-mode raise))) #f)\n",
        "      (string=? (bytevector->string lone-hi (make-transcoder (utf-16-codec) (eol-style none) (error-handling-mode ignore))) \"AB\")\n",
        "      (string=? (bytevector->string lone-hi (make-transcoder (utf-16-codec) (eol-style none) (error-handling-mode replace))) (string #\\A (integer->char #xFFFD) #\\B))\n",
        "      (guard (e ((i/o-decoding-error? e) #t) (else #f))\n",
        "        (bytevector->string lone-hi (make-transcoder (utf-16-codec) (eol-style none) (error-handling-mode raise))) #f))))\n",
        "  ;; Real (rscheme core) OS file, file-options, &i/o-file-*, command-line checks\n",
        "  (chk 'open-in-missing (guard (e ((i/o-file-does-not-exist-error? e) #t) (else #f))\n",
        "    (open-file-input-port \"", missingFile, "\") #f))\n",
        "  (chk 'open-simple-missing (guard (e ((i/o-file-does-not-exist-error? e) #t) (else #f))\n",
        "    (open-input-file \"", missingFile, "\") #f))\n",
        "  (chk 'open-bad-arg (guard (e ((assertion-violation? e) #t) (else #f))\n",
        "    (open-file-input-port 123) #f))\n",
        "  (chk 'file-exists-false (not (file-exists? \"", missingFile, "\")))\n",
        "  (chk 'file-exists-true (file-exists? \"share/rscheme/r6rs/rnrs/files.sls\"))\n",
        "  (chk 'file-exists-bad (guard (e ((assertion-violation? e) #t) (else #f))\n",
        "    (file-exists? 'not-a-string) #f))\n",
        "  (chk 'delete-missing (guard (e ((i/o-file-does-not-exist-error? e) #t) (else #f))\n",
        "    (delete-file \"", missingFile, "\") #f))\n",
        "  (let ((op (open-file-output-port \"", tmpFile, "\")))\n",
        "    (put-u8 op 10)\n",
        "    (put-bytevector op #vu8(20 30 40))\n",
        "    (flush-output-port op)\n",
        "    (close-port op)\n",
        "    (chk 'tmp-exists (file-exists? \"", tmpFile, "\"))\n",
        "    (chk 'already-exists (guard (e ((i/o-file-already-exists-error? e) #t) (else #f))\n",
        "      (open-file-output-port \"", tmpFile, "\") #f))\n",
        "    (chk 'bin-rt (let ((ip (open-file-input-port \"", tmpFile, "\")))\n",
        "      (let ((b0 (lookahead-u8 ip))\n",
        "            (b1 (get-u8 ip))\n",
        "            (rest (get-bytevector-all ip))\n",
        "            (at-eof (eof-object? (get-u8 ip))))\n",
        "        (close-port ip)\n",
        "        (and (= b0 10) (= b1 10) (bytevector=? rest #vu8(20 30 40)) at-eof))))\n",
        "    (chk 'utf16-rt (let ((tp (open-file-output-port \"", tmpFile, "\" (file-options no-fail) (buffer-mode block)\n",
        "                               (make-transcoder (utf-16-codec) (eol-style crlf)))))\n",
        "      (put-string tp \"hello\\n\")\n",
        "      (put-datum tp '(a 42 #\\x3bb \"xy\"))\n",
        "      (close-port tp)\n",
        "      (let ((ti (open-file-input-port \"", tmpFile, "\" (file-options) (buffer-mode block)\n",
        "                  (make-transcoder (utf-16-codec) (eol-style lf)))))\n",
        "        (let ((l1 (get-line ti))\n",
        "              (d1 (get-datum ti))\n",
        "              (at-eof (eof-object? (get-char ti))))\n",
        "          (close-port ti)\n",
        "          (and (string=? l1 \"hello\")\n",
        "               (equal? d1 '(a 42 #\\x3bb \"xy\"))\n",
        "               at-eof)))))\n",
        "    (delete-file \"", tmpFile, "\")\n",
        "    (chk 'deleted-ok (not (file-exists? \"", tmpFile, "\")))\n",
        "    (with-output-to-file \"", tmpFile, "\"\n",
        "      (lambda () (display \"xy\") (newline) (write '(1 \"a\" #\\z))))\n",
        "    (chk 'simple-rt (let ((got (with-input-from-file \"", tmpFile, "\"\n",
        "                                 (lambda () (list (peek-char) (read-char) (read-char) (read-char) (read) (eof-object? (read)))))))\n",
        "      (delete-file \"", tmpFile, "\")\n",
        "      (equal? got '(#\\x #\\x #\\y #\\newline (1 \"a\" #\\z) #t)))))\n",
        "  (chk 'no-create (guard (e ((i/o-file-does-not-exist-error? e) #t) (else #f))\n",
        "    (open-file-output-port \"", missingFile, "\" (file-options no-create)) #f))\n",
        "  (chk 'cmd-line (let ((cl (command-line))) (and (pair? cl) (string? (car cl)))))\n",
        "  (or (not fail) fail))\n"
      ]
    in
      expectTrue (opts, "M21 ports, custom textual ports, &i/o* & OS file/program validation", src)
    end

  (* ------------------------------------------------------------------------
     3. 3-way Differential comparison (chezscheme, plt-r6rs, guile)
     ------------------------------------------------------------------------ *)
  fun wrapForExternal (src : string) : string =
    let
      (* Replace trailing `(extract))` with `(display (extract)))` *)
      val target = "(extract))"
      val tlen = String.size target
      val slen = String.size src
      fun findLast i =
        if i < 0 then NONE
        else if String.isPrefix target (String.extract (src, i, NONE)) then SOME i
        else findLast (i - 1)
    in
      case findLast (slen - tlen) of
        SOME idx =>
          String.extract (src, 0, SOME idx) ^ "(display (extract)))" ^
          String.extract (src, idx + tlen, NONE)
      | NONE => Expect.fail "diff_io.scm missing trailing (extract))"
    end

  fun testDifferentialOracles (opts : Lib.options) () =
    let
      val src = readAll "tests/scm/r6rs/io/diff_io.scm"
      val rschemeOut =
        case evalProg (opts, "tests/scm/r6rs/io/diff_io.scm", src) of
          I.VStr (arr, _) => Utf8.implode (Array.foldr op:: [] arr)
        | other => Expect.fail ("diff_io.scm did not return string: " ^ I.valueToString other)
      val rLines = splitLines rschemeOut
      val wrapped = wrapForExternal src
      val dir = mkTempDir "scm_m21_diff"
      val extPath = OS.Path.concat (dir, "diff_ext.scm")
      val () = writeFile (extPath, wrapped)

      (* 3a. Compare 100% line-for-line against chezscheme *)
      val () =
        case findInPath "chezscheme" of
          NONE => Expect.fail "chezscheme oracle required"
        | SOME chez =>
            let
              val chezOut = runOracle (shellQuote chez ^ " -q --program " ^ shellQuote extPath)
              val cLines = splitLines chezOut
              fun cmp (i, [], []) = ()
                | cmp (i, r :: rs, c :: cs) =
                    if r = c then cmp (i + 1, rs, cs)
                    else Expect.fail ("rscheme vs chezscheme mismatch at line " ^ Int.toString i ^
                                      ":\n  rscheme: " ^ r ^ "\n  chez   : " ^ c)
                | cmp (i, rs, cs) =
                    Expect.fail ("line count mismatch rscheme=" ^ Int.toString (List.length rLines) ^
                                 " chez=" ^ Int.toString (List.length cLines))
            in
              check ("diff_io non-empty (" ^ Int.toString (List.length rLines) ^ " lines)",
                     List.length rLines > 140);
              cmp (1, rLines, cLines)
            end

      (* 3b. Compare portable subset against plt-r6rs (excluding PLT known non-R6RS quirks) *)
      val () =
        case findInPath "plt-r6rs" of
          NONE => Expect.fail "plt-r6rs oracle required"
        | SOME plt =>
            let
              val pltOut = runOracle (shellQuote plt ^ " " ^ shellQuote extPath)
              val pLines = splitLines pltOut
              fun skipForPlt line =
                String.isPrefix "latin1/" line orelse
                String.isPrefix "IGN/latin1/" line orelse
                (String.isPrefix "utf16/" line andalso String.isSubstring "/bad:" line) orelse
                (String.isPrefix "IGN/utf16/" line andalso String.isSubstring "/bad:" line) orelse
                String.isPrefix "utf16/stream-bom:" line orelse
                String.isPrefix "bv/n!:" line orelse
                String.isPrefix "cbin-io:" line orelse
                String.isPrefix "ctxt:" line orelse
                String.isPrefix "get-datum:" line orelse
                String.isPrefix "simple-out:" line orelse
                String.isPrefix "lex-errs:" line
              fun cmp (i, [], []) = ()
                | cmp (i, r :: rs, p :: ps) =
                    if skipForPlt r orelse r = p then cmp (i + 1, rs, ps)
                    else Expect.fail ("rscheme vs plt-r6rs mismatch at line " ^ Int.toString i ^
                                      ":\n  rscheme: " ^ r ^ "\n  plt    : " ^ p)
                | cmp (i, rs, ps) =
                    Expect.fail ("line count mismatch rscheme vs plt-r6rs")
            in
              cmp (1, rLines, pLines)
            end

      (* 3c. Compare core binary/string/custom/simple ports against guile --r6rs *)
      val () =
        case findInPath "guile" of
          NONE => Expect.fail "guile oracle required"
        | SOME guile =>
            let
              val guileSrc = String.concat [
                "#!r6rs\n",
                "(import (rnrs base (6)) (rnrs control (6)) (rnrs bytevectors (6))\n",
                "        (rnrs io ports (6)) (rnrs io simple (6)))\n",
                "(display\n",
                "  (let-values (((out extract) (open-string-output-port)))\n",
                "    (define (bv->u8-list bv)\n",
                "      (let lp ((i (- (bytevector-length bv) 1)) (acc '()))\n",
                "        (if (< i 0) acc (lp (- i 1) (cons (bytevector-u8-ref bv i) acc)))))\n",
                "    (let ((bp (open-bytevector-input-port #vu8(10 20 30))))\n",
                "      (write (list (get-u8 bp) (lookahead-u8 bp) (bv->u8-list (get-bytevector-all bp)) (eof-object? (get-u8 bp))) out))\n",
                "    (let-values (((bo bx) (open-bytevector-output-port)))\n",
                "      (put-u8 bo 1) (put-bytevector bo #vu8(2 3 4) 1 2)\n",
                "      (write (bv->u8-list (bx)) out))\n",
                "    (let ((sp (open-string-input-port \"a\\nb\\nc\")))\n",
                "      (write (list (get-line sp) (lookahead-char sp) (get-string-n sp 2) (get-string-all sp)) out))\n",
                "    (let ((dp (open-string-input-port \"(1 (2 . 3) #(4 5) \\\"xy\\\")\")))\n",
                "      (write (get-datum dp) out))\n",
                "    (extract)))\n"
              ]
              val gPath = OS.Path.concat (dir, "diff_guile.scm")
              val () = writeFile (gPath, guileSrc)
              val gOut = runOracle (shellQuote guile ^ " --no-auto-compile --r6rs " ^ shellQuote gPath)
              (* Also evaluate the inner expression on rscheme *)
              val rGuileSrc = String.concat [
                "#!r6rs\n",
                "(import (rnrs base (6)) (rnrs control (6)) (rnrs bytevectors (6))\n",
                "        (rnrs io ports (6)) (rnrs io simple (6)))\n",
                "(let-values (((out extract) (open-string-output-port)))\n",
                "  (define (bv->u8-list bv)\n",
                "    (let lp ((i (- (bytevector-length bv) 1)) (acc '()))\n",
                "      (if (< i 0) acc (lp (- i 1) (cons (bytevector-u8-ref bv i) acc)))))\n",
                "  (let ((bp (open-bytevector-input-port #vu8(10 20 30))))\n",
                "    (write (list (get-u8 bp) (lookahead-u8 bp) (bv->u8-list (get-bytevector-all bp)) (eof-object? (get-u8 bp))) out))\n",
                "  (let-values (((bo bx) (open-bytevector-output-port)))\n",
                "    (put-u8 bo 1) (put-bytevector bo #vu8(2 3 4) 1 2)\n",
                "    (write (bv->u8-list (bx)) out))\n",
                "  (let ((sp (open-string-input-port \"a\\nb\\nc\")))\n",
                "    (write (list (get-line sp) (lookahead-char sp) (get-string-n sp 2) (get-string-all sp)) out))\n",
                "  (let ((dp (open-string-input-port \"(1 (2 . 3) #(4 5) \\\"xy\\\")\")))\n",
                "    (write (get-datum dp) out))\n",
                "  (extract))\n"
              ]
              val rOut =
                case evalProg (opts, "<guile-cmp>", rGuileSrc) of
                  I.VStr (arr, _) => Utf8.implode (Array.foldr op:: [] arr)
                | other => Expect.fail ("guile cmp expected string, got " ^ I.valueToString other)
            in
              Expect.eq (fn s => s) ("rscheme vs guile --r6rs core ports", gOut, fn () => rOut)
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
    Test.describe "scm/r6rs/io" [
      Test.it "export completeness, simultaneous import, syntax checks, zero leakage" (withOpts testExportsAndImmutability),
      Test.it "custom textual ports, #!fold-case, seek, &i/o*, OS-stub validation" (withOpts testPortsAndConditions),
      Test.it "differential comparison vs chezscheme, plt-r6rs, guile" (withOpts testDifferentialOracles)
    ]
end

structure R6rsIoMain = Main (struct val name = "scm/r6rs/io" val tests = R6rsIoTest.tests end)
val () = R6rsIoMain.main ()
