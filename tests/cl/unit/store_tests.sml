(* libraries: test/unit collections json *)
(* CLI-only unit and end-to-end verification tests for Milestone M26 & E7:
   Separate compilation (`ClIface`, `ClStore`, `ClUnits`), `bin/rlisp.stdlib.layer`,
   `bin/rlisp.layer` snapshot, `--whole` byte-identity across targets/opt-levels/
   dialects/pass-gates, `--verify-store` mutation checks, and < 300 MiB E7 peak RSS
   (docs/plans/language/lisp.md, M26, E7). *)
structure ClStoreTest =
struct
  val check = Expect.that
  val vmHeapLimitFlag = "--heap-limit 536870912"
  val maxRssKib = 307200 (* 300 MiB = 300 * 1024 KiB *)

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
             | SOME name => (rmrf (path ^ "/" ^ name); loop ())
         in
           loop ()
         end
         handle e => (OS.FileSys.closeDir ds; raise e));
        OS.FileSys.closeDir ds;
        OS.FileSys.remove path handle OS.SysErr _ => ()
      end
    else
      OS.FileSys.remove path handle OS.SysErr _ => ()

  fun cleanupTempDirs () : unit =
    (List.app rmrf (!tempDirs); tempDirs := [])

  val tempSeq : int ref = ref 0

  fun mkTempDir (prefix : string) : string =
    let
      val base =
        case OS.Process.getEnv "TMPDIR" of
          SOME d => d
        | NONE => "/tmp"
      val us = LargeInt.toString (Time.toMicroseconds (Time.now ()))
      val seq = !tempSeq before tempSeq := !tempSeq + 1
      fun tryMk n =
        let val dir = base ^ "/" ^ prefix ^ "_" ^ us ^ "_" ^ Int.toString seq ^ "_" ^ Int.toString n in
          if OS.FileSys.access (dir, []) then tryMk (n + 1)
          else
            (OS.FileSys.mkDir dir; dir)
            handle e as OS.SysErr _ =>
              if n < 1000 then tryMk (n + 1) else raise e
        end
      val dir = tryMk 0
    in
      tempDirs := dir :: !tempDirs;
      dir
    end

  fun ensureDir (d : string) : unit =
    if OS.FileSys.isDir d handle OS.SysErr _ => false then ()
    else OS.FileSys.mkDir d

  fun dirExists (d : string) : bool =
    OS.FileSys.isDir d handle OS.SysErr _ => false

  fun shellQuote (s : string) : string =
    "'" ^ String.translate (fn #"'" => "'\\''" | c => String.str c) s ^ "'"

  fun readAll (path : string) : string =
    let val ins = TextIO.openIn path in
      TextIO.inputAll ins before TextIO.closeIn ins
    end handle IO.Io _ => ""

  fun readBytes (path : string) : Word8Vector.vector =
    let val ins = BinIO.openIn path in
      BinIO.inputAll ins before BinIO.closeIn ins
    end

  fun writeBytes (path : string, v : Word8Vector.vector) : unit =
    let val outs = BinIO.openOut path in
      BinIO.output (outs, v);
      BinIO.closeOut outs
    end

  fun writeFile (path : string, text : string) : unit =
    let val outs = TextIO.openOut path in
      TextIO.output (outs, text);
      TextIO.closeOut outs
    end

  fun runCmd (cmd : string) : bool * string =
    let
      val dir = mkTempDir "cl_store_cmd"
      val outFile = dir ^ "/out.txt"
      val st = OS.Process.system (cmd ^ " </dev/null >" ^ shellQuote outFile ^ " 2>&1")
      val out = readAll outFile
    in
      (OS.Process.isSuccess st, out)
    end

  fun needCmd (label : string, cmd : string) : string =
    let val (ok, out) = runCmd cmd in
      if ok then out
      else Expect.fail (label ^ " failed (" ^ cmd ^ "): " ^ out)
    end

  fun contains (needle : string, hay : string) : bool =
    let
      val nlen = String.size needle
      val hlen = String.size hay
      fun go i =
        if i + nlen > hlen then false
        else if String.substring (hay, i, nlen) = needle then true
        else go (i + 1)
    in
      if nlen = 0 then true else go 0
    end

  fun trim (s : string) : string =
    let
      fun isWs c = c = #" " orelse c = #"\n" orelse c = #"\r" orelse c = #"\t"
      val n = String.size s
      fun lo i = if i < n andalso isWs (String.sub (s, i)) then lo (i + 1) else i
      fun hi i = if i > 0 andalso isWs (String.sub (s, i - 1)) then hi (i - 1) else i
      val a = lo 0
      val b = hi n
    in
      if b <= a then "" else String.substring (s, a, b - a)
    end

  fun assertBytesEq (label : string, p1 : string, p2 : string) : unit =
    let
      val b1 = readBytes p1
      val b2 = readBytes p2
    in
      if b1 = b2 then ()
      else Expect.fail (label ^ ": .rbc files differ (" ^ p1 ^ " vs " ^ p2 ^ ")")
    end

  fun bytesContainsAscii (v : Word8Vector.vector, needle : string) : bool =
    let
      val n = String.size needle
      val m = Word8Vector.length v
      fun matchAt i =
        let
          fun go j =
            if j >= n then true
            else if Word8.toInt (Word8Vector.sub (v, i + j)) = Char.ord (String.sub (needle, j)) then
              go (j + 1)
            else false
        in
          go 0
        end
      fun search i =
        if i + n > m then false
        else if matchAt i then true
        else search (i + 1)
    in
      n = 0 orelse search 0
    end

  fun listFilesRec (dir : string) : string list =
    let
      fun walk (p, acc) =
        if OS.FileSys.isDir p handle OS.SysErr _ => false then
          let val ds = OS.FileSys.openDir p
              fun loop a =
                case OS.FileSys.readDir ds of
                  NONE => a
                | SOME "." => loop a
                | SOME ".." => loop a
                | SOME nm => loop (walk (p ^ "/" ^ nm, a))
          in
            loop acc before OS.FileSys.closeDir ds
          end
        else p :: acc
    in
      List.rev (walk (dir, []))
    end

  fun copyTree (src : string, dst : string) : unit =
    ignore (needCmd ("copyTree " ^ src, "cp -a " ^ shellQuote src ^ " " ^ shellQuote dst))

  val rlispComp = "env -u GC_STRESS -u RLISP_STORE bin/rlisp"
  val directRlisp =
    "env -u GC_STRESS -u RLISP_STORE bin/runevm bin/rlisp.rbc"
    ^ " --share share/rlisp"
    ^ " --support bin/rlisp.support.layer"
    ^ " --eval-support bin/rlisp.eval.layer"

  fun parseTimeRssKib (output : string) : int option =
    let
      val lines = String.fields (fn c => c = #"\n") output
      val target = "Maximum resident set size (kbytes):"
      fun parseLine l =
        if contains (target, l) then
          let
            val fields = String.tokens (fn c => c = #":") l
          in
            case List.rev fields of
              numStr :: _ => Int.fromString (trim numStr)
            | [] => NONE
          end
        else NONE
    in
      List.foldl (fn (l, SOME x) => SOME x | (l, NONE) => parseLine l) NONE lines
    end

  fun flipByteAt (path : string, offset : int) : unit =
    let
      val v = readBytes path
      val n = Word8Vector.length v
      val idx = if offset >= 0 andalso offset < n then offset else n div 2
      val b = Word8Vector.sub (v, idx)
      val b' = Word8.xorb (b, Word8.fromInt 1)
      val v' = Word8Vector.tabulate (n, fn i => if i = idx then b' else Word8Vector.sub (v, i))
    in
      writeBytes (path, v')
    end

  (* ---- Shared multi-file CL project fixture ---- *)
  (* Exercises DEFPACKAGE, DEFMACRO, CLOS (DEFCLASS/DEFGENERIC/DEFMETHOD),
     COMPILE-FILE (.rlf) + LOAD, EVAL reachability, and optional modern EXT. *)
  fun writeProject (dir : string, factor : int, useModern : bool) : {pkgFile : string, mainFile : string, faslSrc : string, expected : string} =
    let
      val pkgFile = dir ^ "/pkg.lisp"
      val mainFile = dir ^ "/main.lisp"
      val faslSrc = dir ^ "/fasl_mod.lisp"
      val faslOut = dir ^ "/fasl_mod.rlf"
      val () = writeFile (faslSrc,
        "(in-package :cl-user)\n"
        ^ "(defun fasl-scale (x) (* x " ^ Int.toString factor ^ "))\n")
      val () = writeFile (pkgFile,
        "(defpackage :m26-demo\n"
        ^ "  (:use :cl)\n"
        ^ (if useModern then "  (:local-nicknames (:u :cl-user))\n" else "")
        ^ "  (:export #:widget #:make-widget #:widget-score #:with-bonus))\n"
        ^ "(in-package :m26-demo)\n"
        ^ "(defclass widget ()\n"
        ^ "  ((base :initarg :base :reader widget-base)))\n"
        ^ "(defgeneric widget-score (w))\n"
        ^ "(defmethod widget-score ((w widget))\n"
        ^ "  (+ (widget-base w) 10))\n"
        ^ "(defun make-widget (b) (make-instance 'widget :base b))\n"
        ^ "(defmacro with-bonus (n form)\n"
        ^ "  `(+ ,n ,form))\n")
      val () = writeFile (mainFile,
        "(in-package :cl-user)\n"
        ^ "(let* ((w (m26-demo:make-widget 5))\n"
        ^ "       (s1 (m26-demo:with-bonus 7 (m26-demo:widget-score w)))\n"
        ^ "       (_cf (compile-file \"" ^ faslSrc ^ "\" :output-file \"" ^ faslOut ^ "\" :verbose nil))\n"
        ^ "       (_ld (load \"" ^ faslOut ^ "\"))\n"
        ^ "       (s2 (fasl-scale s1))\n"
        ^ "       (s3 (eval (list '+ s2 1))))\n"
        ^ "  (princ s3)\n"
        ^ "  (terpri))\n")
      (* widget-score(5) = 15, with-bonus(7, 15) = 22, fasl-scale = 22 * factor, + 1 *)
      val expVal = Int.toString (22 * factor + 1)
    in
      {pkgFile = pkgFile, mainFile = mainFile, faslSrc = faslSrc, expected = expVal}
    end

  (* ---- 1. Format invariants (.cli / .rbu / RLB1 / RLC v1) & CLI isolation ---- *)

  fun testFormatsAndIsolation () : unit =
    let
      val dir = mkTempDir "cl_store_fmt"
      (* Verify bin/rlisp.stdlib.layer artifacts on disk *)
      val bootCli = readBytes "bin/rlisp.stdlib.layer/ifaces/ansi_boot.cli"
      val () = check ("ansi_boot.cli has CLB2 magic", bytesContainsAscii (bootCli, "CLB2"))
      val bootRegRbu = readBytes "bin/rlisp.stdlib.layer/registers/ansi_boot.rbu"
      val bootStkRbu = readBytes "bin/rlisp.stdlib.layer/stack/ansi_boot.rbu"
      val () = check ("ansi_boot.rbu (registers) non-empty", Word8Vector.length bootRegRbu > 32)
      val () = check ("ansi_boot.rbu (stack) non-empty", Word8Vector.length bootStkRbu > 32)
      val () = check ("ansi_boot.rbu registers contains ansi/boot id", bytesContainsAscii (bootRegRbu, "ansi/boot"))
      val baseReg = readBytes "bin/rlisp.stdlib.layer/registers/base_eval.rbl"
      val baseStk = readBytes "bin/rlisp.stdlib.layer/stack/base_eval.rbl"
      val () = check ("base_eval.rbl (registers) has RLB1 magic", bytesContainsAscii (baseReg, "RLB1"))
      val () = check ("base_eval.rbl (stack) has RLB1 magic", bytesContainsAscii (baseStk, "RLB1"))

      (* Deterministic --identity *)
      val id1 = trim (needCmd ("--identity 1", rlispComp ^ " --identity"))
      val id2 = trim (needCmd ("--identity 2", rlispComp ^ " --identity"))
      val () = check ("--identity non-empty", String.size id1 > 8)
      val () = Expect.eq (fn s => s) ("--identity deterministic", id1, fn () => id2)

      (* --no-store does not create store dir *)
      val nsStore = dir ^ "/never-created"
      val nsOut = needCmd ("--no-store parse-only",
        "timeout 30 " ^ rlispComp ^ " --store " ^ shellQuote nsStore
        ^ " --no-store --parse-only -e '(+ 1 2)'")
      val _ = nsOut
      val () = check ("--no-store does not create store dir", not (OS.FileSys.access (nsStore, [])))

      (* --no-snapshot and --no-stdlib isolation flags accepted cleanly *)
      val _ = needCmd ("--no-snapshot --no-stdlib parse-only",
        "timeout 30 " ^ rlispComp ^ " --no-snapshot --no-stdlib --no-store --parse-only -e '(+ 1 2)'")

      (* Inspect bin/rlisp.layer RLC v1 entries & about metadata *)
      val snapFiles = listFilesRec "bin/rlisp.layer"
      val aboutFiles = List.filter (fn p => String.isSuffix "/units/about" p) snapFiles
      val () = check ("bin/rlisp.layer has units/about", not (null aboutFiles))
      val aboutSample = readAll (List.hd aboutFiles)
      val () = check ("units/about records tool rlisp", contains ("tool rlisp", aboutSample))
      val () = check ("units/about records store 1", contains ("store 1", aboutSample))
      val rlcFiles = List.filter (fn p =>
        not (String.isSuffix "/units/about" p)
        andalso not (String.isSuffix "/.done" p)
        andalso String.size p > 3) snapFiles
      val () = check ("bin/rlisp.layer has RLC entries", not (null rlcFiles))
      val sampleRlc = readBytes (List.hd rlcFiles)
      val () = check ("RLC entry starts with RLC magic + v1",
        Word8Vector.length sampleRlc >= 4
        andalso Word8.toInt (Word8Vector.sub (sampleRlc, 0)) = Char.ord #"R"
        andalso Word8.toInt (Word8Vector.sub (sampleRlc, 1)) = Char.ord #"L"
        andalso Word8.toInt (Word8Vector.sub (sampleRlc, 2)) = Char.ord #"C"
        andalso Word8.toInt (Word8Vector.sub (sampleRlc, 3)) = 1)
    in
      ()
    end

  (* ---- 2. Cold -> Warm --store lifecycle, --prune-store, RLC inspection, and E7 RSS ---- *)

  fun testLifecycleAndE7Rss () : unit =
    let
      val dir = mkTempDir "cl_store_life"
      val projDir = dir ^ "/proj"
      val storeDir = dir ^ "/store"
      val () = ensureDir projDir
      val {pkgFile, mainFile, expected, ...} = writeProject (projDir, 2, false)
      val rbc1 = dir ^ "/out1.rbc"
      val rbc2 = dir ^ "/out2.rbc"

      (* Cold compile with --store + /usr/bin/time -v for E7 peak RSS *)
      val coldOut = needCmd ("cold --store (E7 RSS)",
        "timeout 180 /usr/bin/time -v " ^ rlispComp
        ^ " --store " ^ shellQuote storeDir
        ^ " --show-units -o " ^ shellQuote rbc1
        ^ " " ^ shellQuote pkgFile ^ " " ^ shellQuote mainFile)
      val () = check ("cold uses stdlib snapshot/cli",
        contains ("rlisp: ansi/boot: cached", coldOut)
        orelse contains ("rlisp: ansi/boot: stdlib.cli", coldOut))
      val () = check ("cold main expanded", contains ("rlisp: main: expanded", coldOut))
      val () = check ("cold link compiled", contains ("rlisp: link: compiled", coldOut))
      val () = check ("store dir created", OS.FileSys.isDir storeDir)
      val rssKib =
        case parseTimeRssKib coldOut of
          SOME k => k
        | NONE => Expect.fail ("E7: could not parse Maximum resident set size from:\n" ^ coldOut)
      val () = print ("INFO E7 peak compile RSS: " ^ Int.toString rssKib ^ " KiB ("
                      ^ Real.fmt (StringCvt.FIX (SOME 1)) (Real.fromInt rssKib / 1024.0) ^ " MiB)\n")
      val () = check ("E7 peak compile RSS < 300 MiB (" ^ Int.toString rssKib ^ " KiB < 307200 KiB)",
        rssKib < maxRssKib)

      (* Execute compiled output on runevm *)
      val runOut1 = trim (needCmd ("run cold rbc",
        "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " " ^ shellQuote rbc1))
      val () = Expect.eq (fn s => s) ("cold rbc output", expected, fn () => runOut1)

      (* Inspect written RLC v1 entries and units/about in storeDir *)
      val storeFiles = listFilesRec storeDir
      val storeAbouts = List.filter (fn p => String.isSuffix "/units/about" p) storeFiles
      val () = check ("store has units/about", not (null storeAbouts))
      val aboutAll = String.concatWith "\n" (List.map readAll storeAbouts)
      val () = check ("store about has language ansi", contains ("language ansi", aboutAll))
      val () = check ("store about has level 1", contains ("level 1", aboutAll))
      val () = check ("store about has intbits 63", contains ("intbits 63", aboutAll))

      (* Warm compile hits user unit cache and link cache *)
      val warmOut = needCmd ("warm --store",
        "timeout 60 " ^ rlispComp
        ^ " --store " ^ shellQuote storeDir
        ^ " --show-units -o " ^ shellQuote rbc2
        ^ " " ^ shellQuote pkgFile ^ " " ^ shellQuote mainFile)
      val () = check ("warm main cached (unit)", contains ("rlisp: main: cached (unit)", warmOut))
      val () = check ("warm link cached", contains ("rlisp: link: cached", warmOut))
      val () = assertBytesEq ("cold vs warm .rbc", rbc1, rbc2)

      (* --prune-store removes stale identity config while preserving active store *)
      val staleCfg = storeDir ^ "/stale-rlisp-cfg"
      val () = ensureDir staleCfg
      val () = ensureDir (staleCfg ^ "/units")
      val () = writeFile (staleCfg ^ "/units/about", "identity stale-old-id\n")
      val pruneOut = needCmd ("--prune-store",
        "timeout 30 " ^ rlispComp ^ " --prune-store " ^ shellQuote storeDir)
      val () = check ("--prune-store dropped 1", contains ("1 other configurations dropped", pruneOut))
      val () = check ("stale config removed", not (OS.FileSys.access (staleCfg, [])))
      val afterPrune = needCmd ("after prune warm",
        "timeout 60 " ^ rlispComp
        ^ " --store " ^ shellQuote storeDir
        ^ " --show-units -o " ^ shellQuote (dir ^ "/out3.rbc")
        ^ " " ^ shellQuote pkgFile ^ " " ^ shellQuote mainFile)
      val () = check ("active store preserved after prune", contains ("rlisp: link: cached", afterPrune))
    in
      ()
    end

  (* ---- 3. Single-file edit, RLISP_STORE, default .rlisp, prior invalidation & pass gating ---- *)

  fun testEditPriorAndPassGating () : unit =
    let
      val dir = mkTempDir "cl_store_edit"
      val projDir = dir ^ "/proj"
      val storeDir = dir ^ "/store"
      val envStore = dir ^ "/env-store"
      val () = ensureDir projDir
      val {pkgFile, mainFile, expected, ...} = writeProject (projDir, 2, false)
      val rbc1 = dir ^ "/e1.rbc"
      val rbc2 = dir ^ "/e2.rbc"

      (* Cold with RLISP_STORE env var, then single-file user edit *)
      val _ = needCmd ("edit cold (RLISP_STORE)",
        "env -u GC_STRESS RLISP_STORE=" ^ shellQuote envStore
        ^ " timeout 180 bin/rlisp -o " ^ shellQuote rbc1
        ^ " " ^ shellQuote pkgFile ^ " " ^ shellQuote mainFile)
      val () = check ("RLISP_STORE created envStore", dirExists envStore)

      val () = writeFile (mainFile,
        "(in-package :cl-user)\n"
        ^ "(let* ((w (m26-demo:make-widget 6))\n"
        ^ "       (s1 (m26-demo:with-bonus 7 (m26-demo:widget-score w)))\n"
        ^ "       (s3 (eval (list '+ (* s1 3) 1))))\n"
        ^ "  (princ s3)\n"
        ^ "  (terpri))\n")
      val expected2 = "70" (* (6+10+7)*3 + 1 = 70 *)
      val editOut = needCmd ("edit recompile",
        "env -u GC_STRESS RLISP_STORE=" ^ shellQuote envStore
        ^ " timeout 180 bin/rlisp --show-units -o " ^ shellQuote rbc2
        ^ " " ^ shellQuote pkgFile ^ " " ^ shellQuote mainFile)
      val () = check ("edit keeps stdlib cached",
        contains ("rlisp: ansi/boot: cached", editOut)
        orelse contains ("rlisp: ansi/boot: stdlib.cli", editOut))
      val () = check ("edit re-expands main", contains ("rlisp: main: expanded", editOut))
      val () = check ("edit recompiles link", contains ("rlisp: link: compiled", editOut))
      val runEdit = trim (needCmd ("run edited rbc",
        "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " " ^ shellQuote rbc2))
      val () = Expect.eq (fn s => s) ("edited project output", expected2, fn () => runEdit)

      (* Default .rlisp directory when RLISP_STORE is unset *)
      val _ = needCmd ("default .rlisp compile",
        "env -u GC_STRESS -u RLISP_STORE timeout 180 bin/rlisp -o " ^ shellQuote (dir ^ "/def_out.rbc")
        ^ " " ^ shellQuote pkgFile ^ " " ^ shellQuote mainFile)
      val () = check ("default .rlisp created next to first input", dirExists (projDir ^ "/.rlisp"))

      (* Pass-setting & intbits gating: --fuel, --passes, --int-bits=64 bypass -O1 stdlib.rbu/base*.rbl *)
      val smallFile = dir ^ "/small.lisp"
      val () = writeFile (smallFile, "(print (+ 20 22))\n")
      val fuelOut = needCmd ("--fuel=50 --no-snapshot --show-units",
        "timeout 180 " ^ rlispComp ^ " --no-snapshot --no-store --fuel=50 --show-units -o "
        ^ shellQuote (dir ^ "/fuel.rbc") ^ " " ^ shellQuote smallFile)
      val () = check ("--fuel bypasses stdlib.rbu", not (contains ("stdlib.rbu", fuelOut)))
      val () = check ("--fuel compiles stdlib code", contains ("rlisp: ansi/boot: compiled code", fuelOut))

      val passOut = needCmd ("--passes=shake,lift --no-snapshot --show-units",
        "timeout 180 " ^ rlispComp ^ " --no-snapshot --no-store --passes=shake,lift --show-units -o "
        ^ shellQuote (dir ^ "/pass.rbc") ^ " " ^ shellQuote smallFile)
      val () = check ("--passes bypasses stdlib.rbu", not (contains ("stdlib.rbu", passOut)))

      val bitsOut = needCmd ("--int-bits=64 --no-snapshot --show-units",
        "env RUNE_LINT=0 timeout 180 " ^ rlispComp ^ " --no-snapshot --no-store --int-bits=64 --show-units -o "
        ^ shellQuote (dir ^ "/bits64.rbc") ^ " " ^ shellQuote smallFile)
      val () = check ("--int-bits=64 bypasses stdlib.rbu", not (contains ("stdlib.rbu", bitsOut)))

      (* prior rolling digest invalidation across --no-stdlib --no-snapshot --store *)
      val isoStore = dir ^ "/iso-store"
      val ansiIso = needCmd ("--no-stdlib --no-snapshot ansi",
        "timeout 240 " ^ rlispComp ^ " --no-stdlib --no-snapshot --store " ^ shellQuote isoStore
        ^ " --show-units --check-only " ^ shellQuote smallFile)
      val () = check ("--no-stdlib compiled ansi/boot", contains ("rlisp: ansi/boot: compiled", ansiIso))
      val ansiWarm = needCmd ("--no-stdlib --no-snapshot ansi warm",
        "timeout 60 " ^ rlispComp ^ " --no-stdlib --no-snapshot --store " ^ shellQuote isoStore
        ^ " --show-units --check-only " ^ shellQuote smallFile)
      val () = check ("--no-stdlib warm cached ansi/boot", contains ("rlisp: ansi/boot: cached (unit)", ansiWarm))
      val modIso = needCmd ("--no-stdlib --no-snapshot --ext=pln",
        "timeout 240 " ^ rlispComp ^ " --no-stdlib --no-snapshot --ext=pln --store " ^ shellQuote isoStore
        ^ " --show-units --check-only " ^ shellQuote smallFile)
      val () = check ("--ext=pln compiles ext/pln without hitting ansi-only prior",
        contains ("rlisp: ext/pln: compiled", modIso))
    in
      ()
    end

  (* ---- 4. --verify-store succeeds on valid store and fails cleanly on mutated .cli / .rbu / base.rbl / store entries ---- *)

  fun testVerifyStoreAndMutations () : unit =
    let
      val dir = mkTempDir "cl_store_ver"
      val projDir = dir ^ "/proj"
      val storeDir = dir ^ "/store"
      val stdCopy = dir ^ "/stdlib_copy"
      val () = ensureDir projDir
      val () = copyTree ("bin/rlisp.stdlib.layer", stdCopy)
      val {pkgFile, mainFile, ...} = writeProject (projDir, 2, false)
      val rbc1 = dir ^ "/v1.rbc"
      val rbc2 = dir ^ "/v2.rbc"

      (* Populate store using stdCopy + --no-snapshot *)
      val _ = needCmd ("populate for verify",
        "timeout 180 " ^ directRlisp ^ " --stdlib " ^ shellQuote stdCopy
        ^ " --store " ^ shellQuote storeDir
        ^ " -o " ^ shellQuote rbc1 ^ " " ^ shellQuote pkgFile ^ " " ^ shellQuote mainFile)

      (* Valid --verify-store succeeds and produces byte-identical output *)
      val verOut = needCmd ("valid --verify-store",
        "timeout 300 " ^ directRlisp ^ " --stdlib " ^ shellQuote stdCopy
        ^ " --store " ^ shellQuote storeDir ^ " --verify-store --show-units"
        ^ " -o " ^ shellQuote rbc2 ^ " " ^ shellQuote pkgFile ^ " " ^ shellQuote mainFile)
      val () = check ("--verify-store verified ansi/boot", contains ("rlisp: ansi/boot: compiled (verified)", verOut))
      val () = check ("--verify-store verified main", contains ("rlisp: main: expanded (verified)", verOut))
      val () = check ("--verify-store verified link", contains ("rlisp: link: compiled (verified)", verOut))
      val () = assertBytesEq ("valid --verify-store .rbc", rbc1, rbc2)

      (* The library is right for a program that asks for an extension, though it
         was made with that one's features not there yet, and that one with the
         library read and not expanded in the same run. *)
      val extOut = needCmd ("valid --verify-store --ext=os",
        "timeout 300 " ^ directRlisp ^ " --stdlib " ^ shellQuote stdCopy
        ^ " --store " ^ shellQuote storeDir ^ " --verify-store --show-units --ext=os"
        ^ " -o " ^ shellQuote (dir ^ "/ext.rbc") ^ " " ^ shellQuote pkgFile ^ " " ^ shellQuote mainFile)
      val () = check ("--verify-store --ext=os verified ansi/env",
                      contains ("rlisp: ansi/env: compiled (verified)", extOut))
      val () = check ("--verify-store --ext=os verified ext/os",
                      contains ("rlisp: ext/os: compiled (verified)", extOut))

      (* Mutation 1: corrupt .cli in stdCopy *)
      val cliPath = stdCopy ^ "/ifaces/ansi_boot.cli"
      val origCli = readBytes cliPath
      val () = flipByteAt (cliPath, Word8Vector.length origCli div 2)
      val (okCli, _) = runCmd
        ("timeout 240 " ^ directRlisp ^ " --stdlib " ^ shellQuote stdCopy
         ^ " --store " ^ shellQuote storeDir ^ " --verify-store"
         ^ " -o " ^ shellQuote (dir ^ "/bad_cli.rbc") ^ " " ^ shellQuote pkgFile ^ " " ^ shellQuote mainFile)
      val () = check ("--verify-store fails on mutated .cli", not okCli)
      val () = writeBytes (cliPath, origCli)

      (* Mutation 2: corrupt .rbu in stdCopy *)
      val rbuPath = stdCopy ^ "/registers/ansi_boot.rbu"
      val origRbu = readBytes rbuPath
      val () = flipByteAt (rbuPath, Word8Vector.length origRbu div 2)
      val (okRbu, _) = runCmd
        ("timeout 240 " ^ directRlisp ^ " --stdlib " ^ shellQuote stdCopy
         ^ " --store " ^ shellQuote storeDir ^ " --verify-store"
         ^ " -o " ^ shellQuote (dir ^ "/bad_rbu.rbc") ^ " " ^ shellQuote pkgFile ^ " " ^ shellQuote mainFile)
      val () = check ("--verify-store fails on mutated .rbu", not okRbu)
      val () = writeBytes (rbuPath, origRbu)

      (* Mutation 3: corrupt base_eval.rbl in stdCopy *)
      val rblPath = stdCopy ^ "/registers/base_eval.rbl"
      val origRbl = readBytes rblPath
      val () = flipByteAt (rblPath, Word8Vector.length origRbl div 2)
      val (okRbl, _) = runCmd
        ("timeout 240 " ^ directRlisp ^ " --stdlib " ^ shellQuote stdCopy
         ^ " --store " ^ shellQuote storeDir ^ " --verify-store"
         ^ " -o " ^ shellQuote (dir ^ "/bad_rbl.rbc") ^ " " ^ shellQuote pkgFile ^ " " ^ shellQuote mainFile)
      val () = check ("--verify-store fails on mutated base_eval.rbl", not okRbl)
      val () = writeBytes (rblPath, origRbl)

      (* Mutation 4: corrupt an RLC entry inside storeDir (pick smallest entry for fast detection) *)
      val storeEntries = List.filter (fn p =>
        not (String.isSuffix "/units/about" p)
        andalso (case OS.FileSys.isDir p of true => false | false => true)) (listFilesRec storeDir)
      val () = check ("storeDir has entries to mutate", not (null storeEntries))
      fun smallestEntry (best, []) = best
        | smallestEntry (best, p :: rest) =
            if Position.< (OS.FileSys.fileSize p, OS.FileSys.fileSize best) then smallestEntry (p, rest)
            else smallestEntry (best, rest)
      val targetEntry = smallestEntry (List.hd storeEntries, List.tl storeEntries)
      val () = flipByteAt (targetEntry, 48)
      val (okStore, _) = runCmd
        ("timeout 240 " ^ directRlisp ^ " --stdlib " ^ shellQuote stdCopy
         ^ " --store " ^ shellQuote storeDir ^ " --verify-store"
         ^ " -o " ^ shellQuote (dir ^ "/bad_store.rbc") ^ " " ^ shellQuote pkgFile ^ " " ^ shellQuote mainFile)
      val () = check ("--verify-store fails on mutated store entry", not okStore)
    in
      ()
    end

  (* ---- 5. Byte-identical --whole vs stdlib+snapshot across targets, opt levels & extensions ---- *)

  fun testWholeVsSeparateByteIdentity () : unit =
    let
      val dir = mkTempDir "cl_store_whole"
      fun checkCase (label : string, tgt : string, vmBin : string, optFlag : string, useModern : bool, withStore : bool) =
        let
          val projDir = dir ^ "/proj_" ^ label
          val storeDir = dir ^ "/store_" ^ label
          val () = ensureDir projDir
          val {pkgFile, mainFile, expected, ...} = writeProject (projDir, 2, useModern)
          val wRbc = dir ^ "/whole_" ^ label ^ ".rbc"
          val sRbc = dir ^ "/snap_" ^ label ^ ".rbc"
          val cRbc = dir ^ "/cold_" ^ label ^ ".rbc"
          val uRbc = dir ^ "/warm_" ^ label ^ ".rbc"
          val extFlag = if useModern then " --extensions=modern" else " --language=ansi"
          val flags = " --target=" ^ tgt ^ " " ^ optFlag ^ extFlag

          val _ = needCmd ("whole " ^ label,
            "timeout 360 " ^ rlispComp ^ " --whole" ^ flags
            ^ " -o " ^ shellQuote wRbc ^ " " ^ shellQuote pkgFile ^ " " ^ shellQuote mainFile)
          val _ = needCmd ("snapshot+no-store " ^ label,
            "timeout 240 " ^ rlispComp ^ " --no-store" ^ flags
            ^ " -o " ^ shellQuote sRbc ^ " " ^ shellQuote pkgFile ^ " " ^ shellQuote mainFile)
          val () = assertBytesEq (label ^ " whole vs snapshot", wRbc, sRbc)
          val () =
            if withStore then
              let
                val _ = needCmd ("cold store " ^ label,
                  "timeout 240 " ^ rlispComp ^ " --store " ^ shellQuote storeDir ^ flags
                  ^ " -o " ^ shellQuote cRbc ^ " " ^ shellQuote pkgFile ^ " " ^ shellQuote mainFile)
                val warmLog = needCmd ("warm store " ^ label,
                  "timeout 60 " ^ rlispComp ^ " --store " ^ shellQuote storeDir ^ " --show-units" ^ flags
                  ^ " -o " ^ shellQuote uRbc ^ " " ^ shellQuote pkgFile ^ " " ^ shellQuote mainFile)
              in
                check (label ^ " warm link cached", contains ("rlisp: link: cached", warmLog));
                assertBytesEq (label ^ " whole vs cold", wRbc, cRbc);
                assertBytesEq (label ^ " whole vs warm", wRbc, uRbc)
              end
            else ()

          val outW = trim (needCmd ("exec whole " ^ label,
            "timeout 60 " ^ vmBin ^ " " ^ vmHeapLimitFlag ^ " " ^ shellQuote wRbc))
          val outS = trim (needCmd ("exec snapshot " ^ label,
            "timeout 60 " ^ vmBin ^ " " ^ vmHeapLimitFlag ^ " " ^ shellQuote sRbc))
          val () = Expect.eq (fn s => s) (label ^ " whole output", expected, fn () => outW)
          val () = Expect.eq (fn s => s) (label ^ " snapshot output", expected, fn () => outS)
        in
          ()
        end
    in
      checkCase ("reg_O1_ansi", "registers", "bin/runevm", "-O1", false, true);
      checkCase ("stk_O0_ansi", "stack", "bin/runevm-stack", "-O0", false, false);
      checkCase ("reg_O0_ansi", "registers", "bin/runevm", "-O0", false, false);
      checkCase ("stk_O1_modern", "stack", "bin/runevm-stack", "-O1", true, false)
    end

  fun parseRunevmCount (output : string) : (IntInf.int * IntInf.int) option =
    let
      val lines = String.fields (fn c => c = #"\n") output
      val target = "runevm: count:"
      fun parseLine l =
        if not (contains (target, l)) then NONE
        else
          let
            val toks = String.tokens (fn c => c = #" " orelse c = #"," orelse c = #"\t") l
            fun findBefore (word : string, []) = NONE
              | findBefore (_, [_]) = NONE
              | findBefore (word, a :: b :: rest) =
                  if b = word then IntInf.fromString a
                  else findBefore (word, b :: rest)
          in
            case (findBefore ("instructions", toks), findBefore ("bytes", toks)) of
              (SOME ins, SOME bytes) => SOME (ins, bytes)
            | _ => NONE
          end
    in
      List.foldl (fn (l, SOME x) => SOME x | (l, NONE) => parseLine l) NONE lines
    end

  fun testWholeO2Optimization () : unit =
    let
      val dir = mkTempDir "cl_store_whole_o2"
      val modA = dir ^ "/mod_a.lisp"
      val modMain = dir ^ "/main.lisp"
      val () = writeFile (modA,
        "(defpackage :m9-lib (:use :cl) (:export #:step-acc #:compute-sum))\n"
        ^ "(in-package :m9-lib)\n"
        ^ "(defun step-acc (acc i)\n"
        ^ "  (+ acc (* (1+ i) 3) (- (mod i 5) 1)))\n"
        ^ "(defun compute-sum (n)\n"
        ^ "  (let ((acc 0))\n"
        ^ "    (dotimes (i n acc)\n"
        ^ "      (setq acc (step-acc acc i)))))\n")
      val () = writeFile (modMain,
        "(in-package :cl-user)\n"
        ^ "(let ((total 0))\n"
        ^ "  (dotimes (k 80)\n"
        ^ "    (setq total (+ total (m9-lib:compute-sum 50))))\n"
        ^ "  (princ total)\n"
        ^ "  (terpri))\n")

      val incO1 = dir ^ "/inc_o1.rbc"
      val wholeO2 = dir ^ "/whole_o2.rbc"
      val wholeO2Stk = dir ^ "/whole_o2_stk.rbc"
      val wholeO2Mod = dir ^ "/whole_o2_mod.rbc"
      val evalMain = dir ^ "/eval_main.lisp"
      val wholeO2Eval = dir ^ "/whole_o2_eval.rbc"

      val _ = needCmd ("inc -O1 ansi",
        "timeout 180 " ^ rlispComp ^ " --no-store -O1 --language=ansi -o "
        ^ shellQuote incO1 ^ " " ^ shellQuote modA ^ " " ^ shellQuote modMain)
      val _ = needCmd ("whole -O2 ansi",
        "timeout 240 " ^ rlispComp ^ " --whole -O2 --language=ansi -o "
        ^ shellQuote wholeO2 ^ " " ^ shellQuote modA ^ " " ^ shellQuote modMain)
      val _ = needCmd ("whole -O2 stack",
        "timeout 240 " ^ rlispComp ^ " --whole --target=stack -O2 --language=ansi -o "
        ^ shellQuote wholeO2Stk ^ " " ^ shellQuote modA ^ " " ^ shellQuote modMain)
      val _ = needCmd ("whole -O2 modern",
        "timeout 240 " ^ rlispComp ^ " --whole -O2 --extensions=modern -o "
        ^ shellQuote wholeO2Mod ^ " " ^ shellQuote modA ^ " " ^ shellQuote modMain)

      val outInc = trim (needCmd ("run inc -O1",
        "timeout 60 bin/runevm --count " ^ vmHeapLimitFlag ^ " " ^ shellQuote incO1))
      val outWO2 = trim (needCmd ("run whole -O2",
        "timeout 60 bin/runevm --count " ^ vmHeapLimitFlag ^ " " ^ shellQuote wholeO2))
      val outWO2Stk = trim (needCmd ("run whole -O2 stk",
        "timeout 60 bin/runevm-stack " ^ vmHeapLimitFlag ^ " " ^ shellQuote wholeO2Stk))
      val outWO2Mod = trim (needCmd ("run whole -O2 modern",
        "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " " ^ shellQuote wholeO2Mod))

      fun firstLine s =
        case String.fields (fn c => c = #"\n") s of
          h :: _ => trim h
        | [] => ""

      val expectedAns = "310000"
      val () = Expect.eq (fn s => s) ("inc -O1 output", expectedAns, fn () => firstLine outInc)
      val () = Expect.eq (fn s => s) ("whole -O2 reg output", expectedAns, fn () => firstLine outWO2)
      val () = Expect.eq (fn s => s) ("whole -O2 stk output", expectedAns, fn () => firstLine outWO2Stk)
      val () = Expect.eq (fn s => s) ("whole -O2 modern output", expectedAns, fn () => firstLine outWO2Mod)

      val szInc = OS.FileSys.fileSize incO1
      val szWO2 = OS.FileSys.fileSize wholeO2
      val () = check ("--whole -O2 .rbc smaller than incremental -O1 ("
                      ^ Position.toString szWO2 ^ " < " ^ Position.toString szInc ^ ")",
                      Position.< (szWO2, szInc))

      val (insInc, bytesInc) =
        case parseRunevmCount outInc of
          SOME p => p
        | NONE => Expect.fail ("could not parse --count from inc -O1:\n" ^ outInc)
      val (insWO2, bytesWO2) =
        case parseRunevmCount outWO2 of
          SOME p => p
        | NONE => Expect.fail ("could not parse --count from whole -O2:\n" ^ outWO2)
      val () = check ("--whole -O2 executes fewer instructions than incremental -O1 ("
                      ^ IntInf.toString insWO2 ^ " < " ^ IntInf.toString insInc ^ ")",
                      IntInf.< (insWO2, insInc))
      val () = check ("--whole -O2 allocates <= incremental -O1 ("
                      ^ IntInf.toString bytesWO2 ^ " <= " ^ IntInf.toString bytesInc ^ ")",
                      IntInf.<= (bytesWO2, bytesInc))

      val () = writeFile (evalMain, "(in-package :cl-user)\n(princ (eval '(+ 40 2)))\n(terpri)\n")
      val _ = needCmd ("whole -O2 eval",
        "timeout 240 " ^ rlispComp ^ " --whole -O2 --language=ansi -o "
        ^ shellQuote wholeO2Eval ^ " " ^ shellQuote evalMain)
      val outEval = trim (needCmd ("run whole -O2 eval",
        "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " " ^ shellQuote wholeO2Eval))
      val () = Expect.eq (fn s => s) ("whole -O2 eval output", "42", fn () => outEval)
    in
      ()
    end
end

structure ClStoreTestMain =
struct
  fun withClean f () =
    (f (); ClStoreTest.cleanupTempDirs ())
    handle e => (ClStoreTest.cleanupTempDirs (); raise e)

  val tests = Test.describe "cl/unit/store" [
    Test.tag "short" (Test.it "formats-and-isolation" (withClean ClStoreTest.testFormatsAndIsolation)),
    Test.tag "short" (Test.it "lifecycle-and-e7-rss" (withClean ClStoreTest.testLifecycleAndE7Rss)),
    Test.it "edit-prior-and-pass-gating" (withClean ClStoreTest.testEditPriorAndPassGating),
    Test.it "verify-store-and-mutations" (withClean ClStoreTest.testVerifyStoreAndMutations),
    Test.it "whole-vs-separate-byte-identity" (withClean ClStoreTest.testWholeVsSeparateByteIdentity),
    Test.it "whole-o2-optimization" (withClean ClStoreTest.testWholeO2Optimization)
  ]

  fun main () =
    let
      val rawArgs = CommandLine.arguments ()
      val isShort = List.exists (fn a => a = "--short") rawArgs
      val stripped = List.filter (fn a => a <> "--short") rawArgs
      val hasFilter = List.exists (fn a => a = "--filter" orelse a = "--run" orelse a = "--list" orelse a = "--list-meta") stripped
      val finalArgs =
        if isShort andalso not hasFilter then stripped @ ["--filter", "tag:short"]
        else stripped
      val {failed, ...} = Suite.run {args = finalArgs, print = print} tests
    in
      if failed > 0 then OS.Process.exit OS.Process.failure else ()
    end
end

val () = ClStoreTestMain.main ()
