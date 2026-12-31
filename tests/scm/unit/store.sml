(* libraries: test/unit *)
(* Unit and end-to-end CLI tests for Milestone M24:
   Separate compilation (`ScmIface`, `ScmStore`, `ScmUnits`, `bin/rscheme.layer`)
   (docs/plans/language/scheme.md, M24). *)
structure ScmStoreTest =
struct
  val check = Expect.that
  val vmHeapLimitFlag = "--heap-limit 536870912"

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

  fun mkTempDir (prefix : string) : string =
    let
      val base =
        case OS.Process.getEnv "TMPDIR" of
          SOME d => d
        | NONE => "/tmp"
      val ms = LargeInt.toString (Time.toMilliseconds (Time.now ()))
      fun tryMk n =
        let val dir = base ^ "/" ^ prefix ^ "_" ^ ms ^ "_" ^ Int.toString n in
          if OS.FileSys.access (dir, []) then tryMk (n + 1)
          else (OS.FileSys.mkDir dir; dir)
               handle e as OS.SysErr _ => if OS.FileSys.access (dir, []) then tryMk (n + 1) else raise e   (* made meanwhile *)
        end
      val dir = tryMk 0
    in
      tempDirs := dir :: !tempDirs;
      dir
    end

  fun ensureDir (d : string) : unit =
    if OS.FileSys.isDir d handle OS.SysErr _ => false then ()
    else OS.FileSys.mkDir d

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

  fun writeFile (path : string, text : string) : unit =
    let val outs = TextIO.openOut path in
      TextIO.output (outs, text);
      TextIO.closeOut outs
    end

  fun runCmd (cmd : string) : bool * string =
    let
      val dir = mkTempDir "scm_store_cmd"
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

  fun trimTrailingNl (s : string) : string =
    let
      fun trim i =
        if i > 0 andalso (String.sub (s, i - 1) = #"\n" orelse String.sub (s, i - 1) = #"\r") then
          trim (i - 1)
        else String.substring (s, 0, i)
    in
      trim (String.size s)
    end

  val directRscheme =
    "env -u GC_STRESS bin/runevm bin/rscheme.rbc"
    ^ " --share share/rscheme"
    ^ " --support bin/rscheme.support.layer"
    ^ " --eval-support bin/rscheme.eval.layer"
  val rschemeComp = "env -u GC_STRESS bin/rscheme"

  fun assertBytesEq (label : string, p1 : string, p2 : string) : unit =
    let
      val b1 = readBytes p1
      val b2 = readBytes p2
    in
      if b1 = b2 then ()
      else Expect.fail (label ^ ": .rbc files differ (" ^ p1 ^ " vs " ^ p2 ^ ")")
    end

  (* ---- 1. Store lifecycle: --store, --no-store, RSCHEME_STORE, default .rscheme, --verify-store, --prune-store, --layer ---- *)

  fun testStoreLifecycle () : unit =
    let
      val dir = mkTempDir "scm_store_life"
      val libDir = dir ^ "/libs"
      val storeDir = dir ^ "/custom-store"
      val layerDir = dir ^ "/snap-layer"
      val envStore = dir ^ "/env-store"
      val subDir = dir ^ "/proj"
      val () = ensureDir libDir
      val () = ensureDir (libDir ^ "/demo")
      val () = ensureDir subDir

      val () = writeFile (libDir ^ "/demo/a.sld",
        "(define-library (demo a)\n"
        ^ "  (import (scheme base))\n"
        ^ "  (export a-val)\n"
        ^ "  (begin (define a-val 10)))\n")
      val () = writeFile (libDir ^ "/demo/b.sld",
        "(define-library (demo b)\n"
        ^ "  (import (scheme base) (demo a))\n"
        ^ "  (export b-val)\n"
        ^ "  (begin (define b-val (+ a-val 32))))\n")
      val mainPath = subDir ^ "/main.scm"
      val () = writeFile (mainPath,
        "(import (scheme base) (scheme write) (demo b))\n"
        ^ "(display b-val)\n")

      val rbc1 = dir ^ "/out1.rbc"
      val rbc2 = dir ^ "/out2.rbc"

      (* Cold compile with --store (bypassing bin/rscheme.layer) *)
      val coldOut = needCmd ("cold --store",
        "timeout 120 " ^ directRscheme
        ^ " --store " ^ shellQuote storeDir
        ^ " --show-units -I " ^ shellQuote libDir
        ^ " -o " ^ shellQuote rbc1 ^ " " ^ shellQuote mainPath)
      val () = check ("cold compiled (demo a)", contains ("rscheme: unit (demo a): compiled", coldOut))
      val () = check ("cold compiled (demo b)", contains ("rscheme: unit (demo b): compiled", coldOut))
      val () = check ("cold compiled link", contains ("rscheme: link: compiled", coldOut))
      val () = check ("store dir exists", OS.FileSys.isDir storeDir)

      (* Warm compile hits both unit cache and link cache *)
      val warmOut = needCmd ("warm --store",
        "timeout 120 " ^ directRscheme
        ^ " --store " ^ shellQuote storeDir
        ^ " --show-units -I " ^ shellQuote libDir
        ^ " -o " ^ shellQuote rbc2 ^ " " ^ shellQuote mainPath)
      val () = check ("warm cached (demo a)", contains ("rscheme: unit (demo a): cached", warmOut))
      val () = check ("warm cached (demo b)", contains ("rscheme: unit (demo b): cached", warmOut))
      val () = check ("warm cached link", contains ("rscheme: link: cached", warmOut))
      val () = assertBytesEq ("warm vs cold rbc", rbc1, rbc2)

      (* --verify-store succeeds against populated store *)
      val verifyOut = needCmd ("--verify-store",
        "timeout 120 " ^ directRscheme
        ^ " --store " ^ shellQuote storeDir
        ^ " --verify-store --show-units -I " ^ shellQuote libDir
        ^ " -o " ^ shellQuote (dir ^ "/out_ver.rbc") ^ " " ^ shellQuote mainPath)
      val () = check ("verify (demo a)", contains ("rscheme: unit (demo a): compiled (verified)", verifyOut))
      val () = check ("verify link", contains ("rscheme: link: compiled (verified)", verifyOut))
      val () = assertBytesEq ("verify vs cold rbc", rbc1, dir ^ "/out_ver.rbc")

      (* --no-store ignores and does not create store *)
      val noStoreDir = dir ^ "/never-created"
      val noStoreOut = needCmd ("--no-store",
        "timeout 120 " ^ directRscheme
        ^ " --store " ^ shellQuote noStoreDir ^ " --no-store"
        ^ " --show-units -I " ^ shellQuote libDir
        ^ " -o " ^ shellQuote (dir ^ "/out_ns.rbc") ^ " " ^ shellQuote mainPath)
      val () = check ("--no-store compiled (demo a)", contains ("rscheme: unit (demo a): compiled", noStoreOut))
      val () = check ("--no-store skips creation", not (OS.FileSys.access (noStoreDir, [])))

      (* RSCHEME_STORE env var *)
      val envCold = needCmd ("RSCHEME_STORE cold",
        "env -u GC_STRESS RSCHEME_STORE=" ^ shellQuote envStore
        ^ " timeout 120 bin/rscheme --show-units -I " ^ shellQuote libDir
        ^ " --check-only " ^ shellQuote mainPath)
      val () = check ("env store uses bin/rscheme.layer for (scheme base)",
        contains ("rscheme: unit (scheme base): cached", envCold))
      val () = check ("env store compiled (demo a)",
        contains ("rscheme: unit (demo a): compiled", envCold))
      val envWarm = needCmd ("RSCHEME_STORE warm",
        "env -u GC_STRESS RSCHEME_STORE=" ^ shellQuote envStore
        ^ " timeout 120 bin/rscheme --show-units -I " ^ shellQuote libDir
        ^ " --check-only " ^ shellQuote mainPath)
      val () = check ("env store warm cached (demo a)",
        contains ("rscheme: unit (demo a): cached", envWarm))

      (* Default .rscheme directory when RSCHEME_STORE is unset *)
      val defOut = needCmd ("default .rscheme",
        "env -u GC_STRESS -u RSCHEME_STORE timeout 120 bin/rscheme --show-units -I " ^ shellQuote libDir
        ^ " --check-only " ^ shellQuote mainPath)
      val () = check ("default .rscheme created next to main",
        OS.FileSys.isDir (subDir ^ "/.rscheme"))
      val () = check ("default .rscheme compiled (demo a)",
        contains ("rscheme: unit (demo a): compiled", defOut))

      (* --layer / --snapshot layering: layer stays read-only when used via --layer/--snapshot *)
      val () = ensureDir layerDir
      val _ = needCmd ("--store populate layer",
        "timeout 120 " ^ directRscheme
        ^ " --store " ^ shellQuote layerDir
        ^ " --check-only -I " ^ shellQuote libDir ^ " " ^ shellQuote (subDir ^ "/main.scm"))
      val () = check ("--layer dir populated", OS.FileSys.isDir layerDir)
      val snapOut = needCmd ("--layer + --no-store",
        "timeout 120 " ^ directRscheme
        ^ " --layer " ^ shellQuote layerDir ^ " --no-store"
        ^ " --show-units -I " ^ shellQuote libDir
        ^ " --check-only " ^ shellQuote mainPath)
      val () = check ("snapshot hit (demo b)", contains ("rscheme: unit (demo b): cached", snapOut))

      (* --prune-store removes stale identity configurations while preserving active config *)
      val staleCfg = storeDir ^ "/stale-cfg-xyz"
      val () = ensureDir staleCfg
      val () = ensureDir (staleCfg ^ "/units")
      val () = writeFile (staleCfg ^ "/units/about", "identity old-broken-id\n")
      val pruneOut = needCmd ("--prune-store",
        "timeout 60 " ^ rschemeComp ^ " --prune-store " ^ shellQuote storeDir)
      val () = check ("--prune-store dropped 1", contains ("1 other configurations dropped", pruneOut))
      val () = check ("stale config removed", not (OS.FileSys.access (staleCfg, [])))
      val afterPrune = needCmd ("after prune warm",
        "timeout 120 " ^ directRscheme
        ^ " --store " ^ shellQuote storeDir
        ^ " --show-units -I " ^ shellQuote libDir
        ^ " -o " ^ shellQuote (dir ^ "/out3.rbc") ^ " " ^ shellQuote mainPath)
      val () = check ("active config still cached after prune", contains ("rscheme: link: cached", afterPrune))
    in
      ()
    end

  (* ---- 2. Key isolation & invalidation ---- *)

  fun testIsolationAndInvalidation () : unit =
    let
      val dir = mkTempDir "scm_store_iso"
      val dirA = dir ^ "/dirA"
      val dirB = dir ^ "/dirB"
      val incDir = dir ^ "/inc"
      val storeDir = dir ^ "/store"
      val () = ensureDir dirA
      val () = ensureDir (dirA ^ "/iso")
      val () = ensureDir dirB
      val () = ensureDir (dirB ^ "/iso")
      val () = ensureDir incDir
      val () = ensureDir (incDir ^ "/iso")

      (* 2a. -I search path isolation *)
      val () = writeFile (dirA ^ "/iso/pick.sld",
        "(define-library (iso pick)\n"
        ^ "  (import (scheme base))\n"
        ^ "  (export picked)\n"
        ^ "  (begin (define picked \"from-A\")))\n")
      val () = writeFile (dirB ^ "/iso/pick.sld",
        "(define-library (iso pick)\n"
        ^ "  (import (scheme base))\n"
        ^ "  (export picked)\n"
        ^ "  (begin (define picked \"from-B\")))\n")
      val pickMain = dir ^ "/pick_main.scm"
      val () = writeFile (pickMain,
        "(import (scheme base) (scheme write) (iso pick))\n"
        ^ "(display picked)\n")
      val rbcA = dir ^ "/pickA.rbc"
      val rbcB = dir ^ "/pickB.rbc"
      val _ = needCmd ("compile -I A",
        "timeout 120 " ^ rschemeComp ^ " --store " ^ shellQuote storeDir
        ^ " -I " ^ shellQuote dirA ^ " -I " ^ shellQuote dirB
        ^ " -o " ^ shellQuote rbcA ^ " " ^ shellQuote pickMain)
      val outBUnits = needCmd ("compile -I B first",
        "timeout 120 " ^ rschemeComp ^ " --store " ^ shellQuote storeDir
        ^ " --show-units -I " ^ shellQuote dirB ^ " -I " ^ shellQuote dirA
        ^ " -o " ^ shellQuote rbcB ^ " " ^ shellQuote pickMain)
      val () = check ("-I order switch compiled fresh", contains ("rscheme: unit (iso pick): compiled", outBUnits))
      val runA = trimTrailingNl (needCmd ("run A", "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " " ^ shellQuote rbcA))
      val runB = trimTrailingNl (needCmd ("run B", "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " " ^ shellQuote rbcB))
      val () = Expect.eq (fn s => s) ("-I A before B", "from-A", fn () => runA)
      val () = Expect.eq (fn s => s) ("-I B before A", "from-B", fn () => runB)

      (* 2b. --phasing isolation (R6RS explicit vs implicit) *)
      val r6Dir = dir ^ "/r6iso"
      val () = ensureDir r6Dir
      val () = ensureDir (r6Dir ^ "/iso")
      val () = writeFile (r6Dir ^ "/iso/ph.sls",
        "#!r6rs\n"
        ^ "(library (iso ph)\n"
        ^ "  (export ph-val)\n"
        ^ "  (import (rnrs base (6)))\n"
        ^ "  (define ph-val 77))\n")
      val r6Main = dir ^ "/r6iso_main.scm"
      val () = writeFile (r6Main,
        "#!r6rs\n(import (rnrs base (6)) (iso ph))\nph-val\n")
      val uExp = needCmd ("r6rs explicit",
        "timeout 120 " ^ rschemeComp ^ " --language=r6rs --phasing=explicit --store " ^ shellQuote storeDir
        ^ " --show-units -I " ^ shellQuote r6Dir ^ " --check-only " ^ shellQuote r6Main)
      val () = check ("explicit compiled (iso ph)", contains ("rscheme: unit (iso ph): compiled", uExp))
      val uImp = needCmd ("r6rs implicit",
        "timeout 120 " ^ rschemeComp ^ " --language=r6rs --phasing=implicit --store " ^ shellQuote storeDir
        ^ " --show-units -I " ^ shellQuote r6Dir ^ " --check-only " ^ shellQuote r6Main)
      val () = check ("implicit does not hit explicit cache", contains ("rscheme: unit (iso ph): compiled", uImp))
      val uExp2 = needCmd ("r6rs explicit 2nd",
        "timeout 120 " ^ rschemeComp ^ " --language=r6rs --phasing=explicit --store " ^ shellQuote storeDir
        ^ " --show-units -I " ^ shellQuote r6Dir ^ " --check-only " ^ shellQuote r6Main)
      val () = check ("explicit hits its own cache", contains ("rscheme: unit (iso ph): cached", uExp2))

      (* 2c. --ext isolation (strict vs --ext=srfi) *)
      val srfiMain = dir ^ "/srfi_main.scm"
      val () = writeFile (srfiMain,
        "(import (scheme base) (scheme write) (iso pick))\n"
        ^ "(display picked)\n")
      val uNoExt = needCmd ("no ext",
        "timeout 120 " ^ rschemeComp ^ " --language=r7rs-small --store " ^ shellQuote storeDir
        ^ " --show-units -I " ^ shellQuote dirA ^ " --check-only " ^ shellQuote srfiMain)
      val () = check ("no-ext compiled (iso pick)", contains ("rscheme: unit (iso pick): compiled", uNoExt))
      val uSrfiExt = needCmd ("--ext=srfi",
        "timeout 120 " ^ rschemeComp ^ " --language=r7rs-small --ext=srfi --store " ^ shellQuote storeDir
        ^ " --show-units -I " ^ shellQuote dirA ^ " --check-only " ^ shellQuote srfiMain)
      val () = check ("--ext=srfi misses strict cache", contains ("rscheme: unit (iso pick): compiled", uSrfiExt))

      (* 2d. -O0 vs -O2 codeSettings isolation: units stay cached, link recompiles *)
      val o0Rbc = dir ^ "/o0.rbc"
      val o2Rbc = dir ^ "/o2.rbc"
      val o2Out = needCmd ("-O2 compile",
        "timeout 120 " ^ rschemeComp ^ " --store " ^ shellQuote storeDir
        ^ " -O2 --show-units -I " ^ shellQuote dirA
        ^ " -o " ^ shellQuote o2Rbc ^ " " ^ shellQuote pickMain)
      val () = check ("-O2 link compiled", contains ("rscheme: link: compiled", o2Out))
      val o0Out = needCmd ("-O0 compile",
        "timeout 120 " ^ rschemeComp ^ " --store " ^ shellQuote storeDir
        ^ " -O0 --show-units -I " ^ shellQuote dirA
        ^ " -o " ^ shellQuote o0Rbc ^ " " ^ shellQuote pickMain)
      val () = check ("-O0 reuses ScmCore unit cache", contains ("rscheme: unit (iso pick): cached", o0Out))
      val () = check ("-O0 misses -O2 link cache", contains ("rscheme: link: compiled", o0Out))

      (* 2e. Source & include file edits invalidate affected unit + dependents *)
      val () = writeFile (incDir ^ "/iso/val.scm", "(define inc-num 100)\n")
      val () = writeFile (incDir ^ "/iso/inc-base.sld",
        "(define-library (iso inc-base)\n"
        ^ "  (import (scheme base))\n"
        ^ "  (export inc-num)\n"
        ^ "  (include \"val.scm\"))\n")
      val () = writeFile (incDir ^ "/iso/inc-top.sld",
        "(define-library (iso inc-top)\n"
        ^ "  (import (scheme base) (iso inc-base))\n"
        ^ "  (export inc-double)\n"
        ^ "  (begin (define (inc-double) (* 2 inc-num))))\n")
      val incMain = dir ^ "/inc_main.scm"
      val () = writeFile (incMain,
        "(import (scheme base) (scheme write) (iso inc-top))\n"
        ^ "(display (inc-double))\n")
      val incRbc1 = dir ^ "/inc1.rbc"
      val incRbc2 = dir ^ "/inc2.rbc"
      val _ = needCmd ("inc warm",
        "timeout 120 " ^ rschemeComp ^ " --store " ^ shellQuote storeDir
        ^ " -I " ^ shellQuote incDir ^ " -o " ^ shellQuote incRbc1 ^ " " ^ shellQuote incMain)
      val () = writeFile (incDir ^ "/iso/val.scm", "(define inc-num 250)\n")
      val incOut2 = needCmd ("inc edit recompile",
        "timeout 120 " ^ rschemeComp ^ " --store " ^ shellQuote storeDir
        ^ " --show-units -I " ^ shellQuote incDir ^ " -o " ^ shellQuote incRbc2 ^ " " ^ shellQuote incMain)
      val () = check ("edited include invalidates (iso inc-base)",
        contains ("rscheme: unit (iso inc-base): compiled", incOut2))
      val incRun = trimTrailingNl (needCmd ("inc run",
        "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " " ^ shellQuote incRbc2))
      val () = Expect.eq (fn s => s) ("edited include output", "500", fn () => incRun)
    in
      ()
    end

  (* ---- 3. Byte-identical --whole vs separate vs bin/rscheme.layer (R7RS macro-heavy) ---- *)

  fun testR7rsWholeVsSeparateByteIdentity () : unit =
    let
      val dir = mkTempDir "scm_store_r7"
      val libDir = dir ^ "/libs"
      val storeDir = dir ^ "/store"
      val () = ensureDir libDir
      val () = ensureDir (libDir ^ "/m24")

      val () = writeFile (libDir ^ "/m24/inner_body.scm",
        "(define secret-scale 7)\n"
        ^ "(define-syntax with-scaled\n"
        ^ "  (syntax-rules ::: (_)\n"
        ^ "    ((with-scaled x ::: body)\n"
        ^ "     (let ((tmp (+ x :::)))\n"
        ^ "       (* secret-scale (+ tmp body))))))\n")
      val () = writeFile (libDir ^ "/m24/r7-inner.sld",
        "(define-library (m24 r7-inner)\n"
        ^ "  (import (scheme base))\n"
        ^ "  (export with-scaled)\n"
        ^ "  (include \"inner_body.scm\"))\n")
      val () = writeFile (libDir ^ "/m24/r7-outer.sld",
        "(define-library (m24 r7-outer)\n"
        ^ "  (import (scheme base) (m24 r7-inner))\n"
        ^ "  (export compute-macro)\n"
        ^ "  (begin\n"
        ^ "    (define (helper-add x y) (+ x y 3))\n"
        ^ "    (define-syntax compute-macro\n"
        ^ "      (syntax-rules ()\n"
        ^ "        ((compute-macro a b)\n"
        ^ "         (let ((tmp 1000))\n"
        ^ "           (+ tmp (with-scaled a b (helper-add a b)))))))))\n")
      val mainPath = dir ^ "/r7_main.scm"
      val () = writeFile (mainPath,
        "(import (scheme base) (scheme write) (m24 r7-outer))\n"
        ^ "(display (compute-macro 2 4))\n")

      fun checkTarget (tgt : string, vmBin : string) =
        let
          val wholeRbc = dir ^ "/whole_" ^ tgt ^ ".rbc"
          val coldRbc = dir ^ "/cold_" ^ tgt ^ ".rbc"
          val warmRbc = dir ^ "/warm_" ^ tgt ^ ".rbc"
          val layerRbc = dir ^ "/layer_" ^ tgt ^ ".rbc"
          val tgtFlag = " --target=" ^ tgt

          val _ = needCmd ("r7 whole " ^ tgt,
            "timeout 120 " ^ directRscheme ^ tgtFlag ^ " --whole -I " ^ shellQuote libDir
            ^ " -o " ^ shellQuote wholeRbc ^ " " ^ shellQuote mainPath)
          val coldLog = needCmd ("r7 cold " ^ tgt,
            "timeout 120 " ^ directRscheme ^ tgtFlag ^ " --show-units --store " ^ shellQuote storeDir
            ^ " -I " ^ shellQuote libDir ^ " -o " ^ shellQuote coldRbc ^ " " ^ shellQuote mainPath)
          val () =
            if tgt = "stack" then
              check ("r7 cold stack reuses target-independent (m24 r7-outer) unit",
                     contains ("rscheme: unit (m24 r7-outer): cached", coldLog))
            else ()
          val warmLog = needCmd ("r7 warm " ^ tgt,
            "timeout 120 " ^ directRscheme ^ tgtFlag ^ " --store " ^ shellQuote storeDir
            ^ " --show-units -I " ^ shellQuote libDir ^ " -o " ^ shellQuote warmRbc ^ " " ^ shellQuote mainPath)
          val () = check ("r7 warm cached outer " ^ tgt, contains ("rscheme: unit (m24 r7-outer): cached", warmLog))
          val () = check ("r7 warm cached link " ^ tgt, contains ("rscheme: link: cached", warmLog))
          val layerLog = needCmd ("r7 layer " ^ tgt,
            "timeout 120 " ^ rschemeComp ^ tgtFlag ^ " --store " ^ shellQuote (dir ^ "/layer_overlay")
            ^ " --show-units -I " ^ shellQuote libDir ^ " -o " ^ shellQuote layerRbc ^ " " ^ shellQuote mainPath)
          val () = check ("r7 layer cached (scheme base) " ^ tgt,
            contains ("rscheme: unit (scheme base): cached", layerLog))

          val () = assertBytesEq ("r7 whole vs cold " ^ tgt, wholeRbc, coldRbc)
          val () = assertBytesEq ("r7 whole vs warm " ^ tgt, wholeRbc, warmRbc)
          val () = assertBytesEq ("r7 whole vs layer " ^ tgt, wholeRbc, layerRbc)

          val outW = trimTrailingNl (needCmd ("exec whole " ^ tgt,
            "timeout 60 " ^ vmBin ^ " " ^ vmHeapLimitFlag ^ " " ^ shellQuote wholeRbc))
          val outL = trimTrailingNl (needCmd ("exec layer " ^ tgt,
            "timeout 60 " ^ vmBin ^ " " ^ vmHeapLimitFlag ^ " " ^ shellQuote layerRbc))
          (* (+ 2 4) = 6, helper-add = 9, (+ 6 9) = 15, 7 * 15 = 105, 1000 + 105 = 1105 *)
          val () = Expect.eq (fn s => s) ("r7 output whole " ^ tgt, "1105", fn () => outW)
          val () = Expect.eq (fn s => s) ("r7 output layer " ^ tgt, "1105", fn () => outL)
        in
          ()
        end
    in
      checkTarget ("registers", "bin/runevm");
      checkTarget ("stack", "bin/runevm-stack")
    end

  (* ---- 4. Byte-identical --whole vs separate vs bin/rscheme.layer (R6RS explicit phasing + syntax-case) ---- *)

  fun testR6rsWholeVsSeparateByteIdentity () : unit =
    let
      val dir = mkTempDir "scm_store_r6"
      val libDir = dir ^ "/libs"
      val storeDir = dir ^ "/store"
      val () = ensureDir libDir
      val () = ensureDir (libDir ^ "/m24")

      val () = writeFile (libDir ^ "/m24/r6-meta.sls",
        "#!r6rs\n"
        ^ "(library (m24 r6-meta (1))\n"
        ^ "  (export make-tagged)\n"
        ^ "  (import (for (rnrs base (6)) run expand)\n"
        ^ "          (for (rnrs syntax-case (6)) expand))\n"
        ^ "  (define (runtime-combine x y) (+ (* x 10) y))\n"
        ^ "  (define-syntax make-tagged\n"
        ^ "    (lambda (stx)\n"
        ^ "      (syntax-case stx ()\n"
        ^ "        ((k a b)\n"
        ^ "         (with-syntax ((bonus (datum->syntax #'k 5)))\n"
        ^ "           #'(let ((tmp bonus))\n"
        ^ "               (+ tmp (runtime-combine a b)))))))))\n")
      val () = writeFile (libDir ^ "/m24/r6-client.sls",
        "#!r6rs\n"
        ^ "(library (m24 r6-client (1))\n"
        ^ "  (export run-tagged)\n"
        ^ "  (import (for (rnrs base (6)) run expand)\n"
        ^ "          (for (rnrs syntax-case (6)) expand)\n"
        ^ "          (for (m24 r6-meta (1)) run expand))\n"
        ^ "  (define-syntax run-tagged\n"
        ^ "    (lambda (stx)\n"
        ^ "      (syntax-case stx ()\n"
        ^ "        ((_ x y)\n"
        ^ "         #'(let ((tmp 900))\n"
        ^ "             (+ tmp (make-tagged x y))))))))\n")
      val mainPath = dir ^ "/r6_main.scm"
      val () = writeFile (mainPath,
        "#!r6rs\n"
        ^ "(import (rnrs base (6)) (rnrs io simple (6)) (m24 r6-client (1)))\n"
        ^ "(display (run-tagged 4 2))\n")

      fun checkTarget (tgt : string, vmBin : string) =
        let
          val wholeRbc = dir ^ "/r6_whole_" ^ tgt ^ ".rbc"
          val coldRbc = dir ^ "/r6_cold_" ^ tgt ^ ".rbc"
          val warmRbc = dir ^ "/r6_warm_" ^ tgt ^ ".rbc"
          val layerRbc = dir ^ "/r6_layer_" ^ tgt ^ ".rbc"
          val commonFlags = " --language=r6rs --phasing=explicit --target=" ^ tgt

          val _ = needCmd ("r6 whole " ^ tgt,
            "timeout 120 " ^ directRscheme ^ commonFlags ^ " --whole -I " ^ shellQuote libDir
            ^ " -o " ^ shellQuote wholeRbc ^ " " ^ shellQuote mainPath)
          val _ = needCmd ("r6 cold " ^ tgt,
            "timeout 120 " ^ directRscheme ^ commonFlags ^ " --store " ^ shellQuote storeDir
            ^ " -I " ^ shellQuote libDir ^ " -o " ^ shellQuote coldRbc ^ " " ^ shellQuote mainPath)
          val warmLog = needCmd ("r6 warm " ^ tgt,
            "timeout 120 " ^ directRscheme ^ commonFlags ^ " --store " ^ shellQuote storeDir
            ^ " --show-units -I " ^ shellQuote libDir ^ " -o " ^ shellQuote warmRbc ^ " " ^ shellQuote mainPath)
          val () = check ("r6 warm cached client " ^ tgt, contains ("rscheme: unit (m24 r6-client): cached", warmLog))
          val () = check ("r6 warm cached link " ^ tgt, contains ("rscheme: link: cached", warmLog))
          val layerLog = needCmd ("r6 layer " ^ tgt,
            "timeout 120 " ^ rschemeComp ^ commonFlags ^ " --store " ^ shellQuote (dir ^ "/layer_overlay")
            ^ " --show-units -I " ^ shellQuote libDir ^ " -o " ^ shellQuote layerRbc ^ " " ^ shellQuote mainPath)
          val () = check ("r6 layer cached (rnrs base) " ^ tgt,
            contains ("rscheme: unit (rnrs base): cached", layerLog))

          val () = assertBytesEq ("r6 whole vs cold " ^ tgt, wholeRbc, coldRbc)
          val () = assertBytesEq ("r6 whole vs warm " ^ tgt, wholeRbc, warmRbc)
          val () = assertBytesEq ("r6 whole vs layer " ^ tgt, wholeRbc, layerRbc)

          val outW = trimTrailingNl (needCmd ("r6 exec whole " ^ tgt,
            "timeout 60 " ^ vmBin ^ " " ^ vmHeapLimitFlag ^ " " ^ shellQuote wholeRbc))
          val outL = trimTrailingNl (needCmd ("r6 exec layer " ^ tgt,
            "timeout 60 " ^ vmBin ^ " " ^ vmHeapLimitFlag ^ " " ^ shellQuote layerRbc))
          (* 900 + (5 + (4 * 10 + 2)) = 947 *)
          val () = Expect.eq (fn s => s) ("r6 output whole " ^ tgt, "947", fn () => outW)
          val () = Expect.eq (fn s => s) ("r6 output layer " ^ tgt, "947", fn () => outL)
        in
          ()
        end
    in
      checkTarget ("registers", "bin/runevm");
      checkTarget ("stack", "bin/runevm-stack")
    end

  (* ---- 5. R6RS Challenger regressions: duplicate multi-phase imports & implicit-phasing .sls transformers ---- *)

  fun testR6rsChallengerRegressions () : unit =
    let
      val dir = mkTempDir "scm_store_r6chal"
      val libDir = dir ^ "/libs"
      val storeDir = dir ^ "/store"
      val () = ensureDir libDir
      val () = ensureDir (libDir ^ "/chal")

      (* 1. Duplicate multi-phase imports: `(import (rnrs) (for (rnrs) (meta 1) (meta 2)))` *)
      val dupMain = dir ^ "/dup_phase.scm"
      val () = writeFile (dupMain,
        "#!r6rs\n"
        ^ "(import (rnrs) (for (rnrs) (meta 1) (meta 2)))\n"
        ^ "(define-syntax m2\n"
        ^ "  (lambda (stx)\n"
        ^ "    (syntax-case stx ()\n"
        ^ "      ((_ x) #'(* x 2)))))\n"
        ^ "(display (m2 21))\n")
      val dupInterp = needCmd ("r6rs dup multi-phase interp",
        "timeout 60 " ^ rschemeComp ^ " --language=r6rs " ^ shellQuote dupMain)
      val () = Expect.eq (fn s => s) ("r6rs dup multi-phase interp", "42", fn () => dupInterp)
      val dupRbc = dir ^ "/dup_phase.rbc"
      val _ = needCmd ("r6rs dup multi-phase compile",
        "timeout 120 " ^ rschemeComp ^ " --language=r6rs --store " ^ shellQuote storeDir
        ^ " -o " ^ shellQuote dupRbc ^ " " ^ shellQuote dupMain)
      val dupVm = trimTrailingNl (needCmd ("r6rs dup multi-phase runevm",
        "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " " ^ shellQuote dupRbc))
      val () = Expect.eq (fn s => s) ("r6rs dup multi-phase runevm", "42", fn () => dupVm)

      (* 2. `--phasing=implicit`: transformer in `.sls` calls imported phase-0 library proc (`--phasing=explicit` rejects) *)
      val () = writeFile (libDir ^ "/chal/p0-helper.sls",
        "#!r6rs\n"
        ^ "(library (chal p0-helper)\n"
        ^ "  (export compute-tag)\n"
        ^ "  (import (rnrs base (6)))\n"
        ^ "  (define (compute-tag n) (+ n 100)))\n")
      val () = writeFile (libDir ^ "/chal/imp-mac.sls",
        "#!r6rs\n"
        ^ "(library (chal imp-mac)\n"
        ^ "  (export emit-tag)\n"
        ^ "  (import (rnrs base (6)) (rnrs syntax-case (6)) (chal p0-helper))\n"
        ^ "  (define-syntax emit-tag\n"
        ^ "    (lambda (stx)\n"
        ^ "      (syntax-case stx ()\n"
        ^ "        ((k n)\n"
        ^ "         (with-syntax ((v (datum->syntax #'k (compute-tag (syntax->datum #'n)))))\n"
        ^ "           #'v))))))\n")
      val impMain = dir ^ "/imp_main.scm"
      val () = writeFile (impMain,
        "#!r6rs\n"
        ^ "(import (rnrs base (6)) (rnrs io simple (6)) (chal imp-mac))\n"
        ^ "(display (emit-tag 23))\n")

      val (okExp, _) = runCmd
        ("timeout 60 " ^ rschemeComp ^ " --language=r6rs --phasing=explicit --store " ^ shellQuote storeDir
         ^ " -I " ^ shellQuote libDir ^ " --check-only " ^ shellQuote impMain)
      val () = check ("explicit phasing rejects phase-0 helper in transformer", not okExp)

      val impInterp = needCmd ("r6rs implicit phasing interp",
        "timeout 60 " ^ rschemeComp ^ " --language=r6rs --phasing=implicit -I " ^ shellQuote libDir ^ " " ^ shellQuote impMain)
      val () = Expect.eq (fn s => s) ("r6rs implicit phasing interp", "123", fn () => impInterp)
      val impRbc = dir ^ "/imp_main.rbc"
      val _ = needCmd ("r6rs implicit phasing compile",
        "timeout 120 " ^ rschemeComp ^ " --language=r6rs --phasing=implicit --store " ^ shellQuote storeDir
        ^ " -I " ^ shellQuote libDir ^ " -o " ^ shellQuote impRbc ^ " " ^ shellQuote impMain)
      val impVm = trimTrailingNl (needCmd ("r6rs implicit phasing runevm",
        "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " " ^ shellQuote impRbc))
      val () = Expect.eq (fn s => s) ("r6rs implicit phasing runevm", "123", fn () => impVm)

      (* 3. R6RS `expt` NaN edge cases & 1-clause `identifier-syntax` (bare-id + call-position) *)
      val r6IdMain = dir ^ "/r6_expt_idsyn.scm"
      val () = writeFile (r6IdMain,
        "#!r6rs\n"
        ^ "(import (rnrs base (6)) (rnrs io simple (6)))\n"
        ^ "(let* ((id-target 999)\n"
        ^ "       (e1 (expt 1 +nan.0))\n"
        ^ "       (e2 (expt +nan.0 0))\n"
        ^ "       (e3 (expt 0 +nan.0)))\n"
        ^ "  (let-syntax ((id (identifier-syntax id-target))\n"
        ^ "               (fn (identifier-syntax +)))\n"
        ^ "    (display\n"
        ^ "      (list\n"
        ^ "        (and (inexact? e1) (= e1 1.0))\n"
        ^ "        (and (exact? e2) (= e2 1))\n"
        ^ "        (nan? e3)\n"
        ^ "        (= id 999)\n"
        ^ "        (= (fn 20 22) 42)))))\n")
      val r6IdInterp = needCmd ("r6rs expt-nan + identifier-syntax interp",
        "timeout 60 " ^ rschemeComp ^ " --language=r6rs " ^ shellQuote r6IdMain)
      val () = Expect.eq (fn s => s) ("r6rs expt-nan + identifier-syntax interp",
        "(#t #t #t #t #t)", fn () => r6IdInterp)
      val r6IdRbc = dir ^ "/r6_expt_idsyn.rbc"
      val _ = needCmd ("r6rs expt-nan + identifier-syntax compile",
        "timeout 120 " ^ rschemeComp ^ " --language=r6rs --store " ^ shellQuote storeDir
        ^ " -o " ^ shellQuote r6IdRbc ^ " " ^ shellQuote r6IdMain)
      val r6IdVm = trimTrailingNl (needCmd ("r6rs expt-nan + identifier-syntax runevm",
        "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " " ^ shellQuote r6IdRbc))
      val () = Expect.eq (fn s => s) ("r6rs expt-nan + identifier-syntax runevm",
        "(#t #t #t #t #t)", fn () => r6IdVm)
    in
      ()
    end

  (* ---- 6. M2: Per-unit .rbu, --emit-stdlib, --stdlib, RLB1 bases, $boot ownership, -O0/-O1 byte-identity ---- *)

  fun testStdlibPerUnitAndByteIdentity () : unit =
    let
      val dir = mkTempDir "scm_stdlib_m2"
      val stdDir = dir ^ "/stdlib.layer"
      val libDir = dir ^ "/libs"
      val storeDir = dir ^ "/store"
      val () = ensureDir libDir
      val () = ensureDir (libDir ^ "/m2")

      (* 6a. --emit-stdlib emits ifaces, per-target (-O1 and -O2) .rbu/.meta units, and RLB1 prelinked bases *)
      val _ = needCmd ("--emit-stdlib",
        "timeout 300 " ^ directRscheme ^ " --emit-stdlib " ^ shellQuote stdDir)
      val () = check ("stdlib manifest exists", OS.FileSys.access (stdDir ^ "/stdlib.manifest", []))
      val () = check ("stdlib ifaces dir exists", OS.FileSys.isDir (stdDir ^ "/ifaces"))
      val () = check ("registers base_support.rbl exists", OS.FileSys.access (stdDir ^ "/registers/base_support.rbl", []))
      val () = check ("registers base_r7rs.rbl exists", OS.FileSys.access (stdDir ^ "/registers/base_r7rs.rbl", []))
      val () = check ("registers base_r6rs_exp.rbl exists", OS.FileSys.access (stdDir ^ "/registers/base_r6rs_exp.rbl", []))
      val () = check ("registers base_r6rs_io_exp.rbl exists", OS.FileSys.access (stdDir ^ "/registers/base_r6rs_io_exp.rbl", []))
      val () = check ("registers base_r6rs_imp.rbl exists", OS.FileSys.access (stdDir ^ "/registers/base_r6rs_imp.rbl", []))
      val () = check ("registers base_r7rs_eval.rbl exists", OS.FileSys.access (stdDir ^ "/registers/base_r7rs_eval.rbl", []))
      val () = check ("registers-O2 base_r7rs.rbl exists", OS.FileSys.access (stdDir ^ "/registers-O2/base_r7rs.rbl", []))
      val () = check ("registers-O2 base_r6rs_exp.rbl exists", OS.FileSys.access (stdDir ^ "/registers-O2/base_r6rs_exp.rbl", []))
      val () = check ("registers-O2 base_r6rs_io_exp.rbl exists", OS.FileSys.access (stdDir ^ "/registers-O2/base_r6rs_io_exp.rbl", []))
      val () = check ("stack base_support.rbl exists", OS.FileSys.access (stdDir ^ "/stack/base_support.rbl", []))
      val () = check ("stack-O2 base_support.rbl exists", OS.FileSys.access (stdDir ^ "/stack-O2/base_support.rbl", []))

      (* 6b. Multi-unit R7RS program with EntryLibrary proc + mutable state: -O1 and -O0 byte-identity *)
      val () = writeFile (libDir ^ "/m2/helper.sld",
        "(define-library (m2 helper)\n"
        ^ "  (import (scheme base))\n"
        ^ "  (export bump-and-add! get-total)\n"
        ^ "  (begin\n"
        ^ "    (define total 10)\n"
        ^ "    (define (bump-and-add! n)\n"
        ^ "      (set! total (+ total n))\n"
        ^ "      total)\n"
        ^ "    (define (get-total) total)))\n")
      val r7Main = dir ^ "/m2_r7.scm"
      val () = writeFile (r7Main,
        "(import (scheme base) (scheme write) (m2 helper))\n"
        ^ "(display (list (bump-and-add! 5) (bump-and-add! 27) (get-total)))\n")

      fun checkLevelsR7 (optFlag : string, tag : string) =
        let
          val wholeOut = dir ^ "/r7_whole_" ^ tag ^ ".rbc"
          val coldOut = dir ^ "/r7_cold_" ^ tag ^ ".rbc"
          val stdOut = dir ^ "/r7_std_" ^ tag ^ ".rbc"
          val warmOut = dir ^ "/r7_warm_" ^ tag ^ ".rbc"
          val _ = needCmd ("r7 whole " ^ tag,
            "timeout 120 " ^ directRscheme ^ " " ^ optFlag ^ " --whole --no-store --no-stdlib -I "
            ^ shellQuote libDir ^ " -o " ^ shellQuote wholeOut ^ " " ^ shellQuote r7Main)
          val _ = needCmd ("r7 cold " ^ tag,
            "timeout 120 " ^ directRscheme ^ " " ^ optFlag ^ " --no-store --no-stdlib -I "
            ^ shellQuote libDir ^ " -o " ^ shellQuote coldOut ^ " " ^ shellQuote r7Main)
          val _ = needCmd ("r7 stdlib " ^ tag,
            "timeout 120 " ^ directRscheme ^ " " ^ optFlag ^ " --no-store --stdlib " ^ shellQuote stdDir
            ^ " -I " ^ shellQuote libDir ^ " -o " ^ shellQuote stdOut ^ " " ^ shellQuote r7Main)
          val _ = needCmd ("r7 warm1 " ^ tag,
            "timeout 120 " ^ directRscheme ^ " " ^ optFlag ^ " --store " ^ shellQuote storeDir
            ^ " --stdlib " ^ shellQuote stdDir ^ " -I " ^ shellQuote libDir
            ^ " -o " ^ shellQuote (dir ^ "/r7_w1_" ^ tag ^ ".rbc") ^ " " ^ shellQuote r7Main)
          val _ = needCmd ("r7 warm2 " ^ tag,
            "timeout 120 " ^ directRscheme ^ " " ^ optFlag ^ " --verify-store --store " ^ shellQuote storeDir
            ^ " --stdlib " ^ shellQuote stdDir ^ " -I " ^ shellQuote libDir
            ^ " -o " ^ shellQuote warmOut ^ " " ^ shellQuote r7Main)
          val () = assertBytesEq ("r7 " ^ tag ^ " whole==cold", wholeOut, coldOut)
          val () = assertBytesEq ("r7 " ^ tag ^ " whole==stdlib", wholeOut, stdOut)
          val () = assertBytesEq ("r7 " ^ tag ^ " whole==warm", wholeOut, warmOut)
          val vmOut = trimTrailingNl (needCmd ("r7 vm " ^ tag,
            "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " " ^ shellQuote stdOut))
          val () = Expect.eq (fn s => s) ("r7 vm " ^ tag, "(15 42 42)", fn () => vmOut)
        in
          wholeOut
        end

      val r7O1Whole = checkLevelsR7 ("-O1", "o1")
      val _ = checkLevelsR7 ("-O0", "o0")

      (* An option that changes the code (MidOptions) changes the library's
         units too: they are not taken from the layer, compiled without it *)
      val inlWhole = dir ^ "/r7_whole_inl.rbc"
      val inlStd = dir ^ "/r7_std_inl.rbc"
      val _ = needCmd ("r7 whole --inline-size",
        "timeout 120 " ^ directRscheme ^ " -O1 --inline-size=0 --whole --no-store --no-stdlib -I "
        ^ shellQuote libDir ^ " -o " ^ shellQuote inlWhole ^ " " ^ shellQuote r7Main)
      val _ = needCmd ("r7 stdlib --inline-size",
        "timeout 120 " ^ directRscheme ^ " -O1 --inline-size=0 --no-store --stdlib " ^ shellQuote stdDir
        ^ " -I " ^ shellQuote libDir ^ " -o " ^ shellQuote inlStd ^ " " ^ shellQuote r7Main)
      val () = assertBytesEq ("r7 --inline-size=0 whole==stdlib", inlWhole, inlStd)
      val () = check ("--inline-size=0 changes the code", readBytes inlWhole <> readBytes r7O1Whole)

      (* Check -O2 stdlib + --verify-store on multi-unit transitive deps including (scheme char) *)
      val charMain = dir ^ "/m2_char.scm"
      val () = writeFile (charMain,
        "(import (scheme base) (scheme char) (scheme write))\n"
        ^ "(display (char-upcase #\\a))\n")
      val charO2Out = dir ^ "/m2_char_o2.rbc"
      val charStore = dir ^ "/char_store"
      val _ = needCmd ("r7 char -O2 warm",
        "timeout 120 " ^ directRscheme ^ " -O2 --store " ^ shellQuote charStore
        ^ " --stdlib " ^ shellQuote stdDir ^ " -o " ^ shellQuote (dir ^ "/m2_char_w.rbc") ^ " " ^ shellQuote charMain)
      val _ = needCmd ("r7 char -O2 verify-store",
        "timeout 120 " ^ directRscheme ^ " -O2 --verify-store --store " ^ shellQuote charStore
        ^ " --stdlib " ^ shellQuote stdDir ^ " -o " ^ shellQuote charO2Out ^ " " ^ shellQuote charMain)
      val charVm = trimTrailingNl (needCmd ("r7 char -O2 vm",
        "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " " ^ shellQuote charO2Out))
      val () = Expect.eq (fn s => s) ("r7 char -O2 vm", "A", fn () => charVm)

      (* 6c. Corrupt RLB1 header fallback & --verify-store failure *)
      val badStdDir = dir ^ "/bad_stdlib"
      val _ = needCmd ("copy stdlib for corrupt base check",
        "cp -R " ^ shellQuote stdDir ^ " " ^ shellQuote badStdDir)
      val () = writeFile (badStdDir ^ "/registers/base_r7rs.rbl", "CORRUPT_RLB1_HEADER")
      val fallbackOut = dir ^ "/r7_fallback.rbc"
      val _ = needCmd ("corrupt base fallback",
        "timeout 120 " ^ directRscheme ^ " -O1 --no-store --stdlib " ^ shellQuote badStdDir
        ^ " -I " ^ shellQuote libDir ^ " -o " ^ shellQuote fallbackOut ^ " " ^ shellQuote r7Main)
      val () = assertBytesEq ("corrupt base fallback == whole", r7O1Whole, fallbackOut)
      val (verOk, verOut) = runCmd
        ("timeout 120 " ^ directRscheme ^ " -O1 --verify-store --store " ^ shellQuote storeDir
         ^ " --stdlib " ^ shellQuote badStdDir ^ " -I " ^ shellQuote libDir
         ^ " -o " ^ shellQuote (dir ^ "/r7_bad_verify.rbc") ^ " " ^ shellQuote r7Main)
      val () = check ("--verify-store rejects corrupt base_r7rs.rbl",
        not verOk andalso (contains ("--verify-store", verOut) orelse contains ("mismatch", verOut)))

      (* 6d. Single-owner $boot globals across sibling units importing (scheme eval)/(scheme repl)/(scheme r5rs) *)
      val () = writeFile (libDir ^ "/m2/ev1.sld",
        "(define-library (m2 ev1)\n"
        ^ "  (import (scheme base) (scheme eval) (scheme r5rs))\n"
        ^ "  (export run-ev1)\n"
        ^ "  (begin (define (run-ev1) (eval '(+ 10 20) (scheme-report-environment 5)))))\n")
      val () = writeFile (libDir ^ "/m2/ev2.sld",
        "(define-library (m2 ev2)\n"
        ^ "  (import (scheme base) (scheme eval) (scheme load) (scheme repl))\n"
        ^ "  (export run-ev2)\n"
        ^ "  (begin (define (run-ev2) (+ (eval '(* 2 6) (interaction-environment)) 0))))\n")
      val bootMain = dir ^ "/m2_boot.scm"
      val () = writeFile (bootMain,
        "(import (scheme base) (scheme write) (scheme eval) (scheme repl) (m2 ev1) (m2 ev2))\n"
        ^ "(display (list (run-ev1) (run-ev2) (eval '(+ 1 2) (interaction-environment))))\n")
      val bootWhole = dir ^ "/boot_whole.rbc"
      val bootStd = dir ^ "/boot_std.rbc"
      val _ = needCmd ("boot multi-unit whole",
        "timeout 120 " ^ directRscheme ^ " -O1 --whole --no-store --no-stdlib -I "
        ^ shellQuote libDir ^ " -o " ^ shellQuote bootWhole ^ " " ^ shellQuote bootMain)
      val _ = needCmd ("boot multi-unit stdlib",
        "timeout 120 " ^ directRscheme ^ " -O1 --no-store --stdlib " ^ shellQuote stdDir
        ^ " -I " ^ shellQuote libDir ^ " -o " ^ shellQuote bootStd ^ " " ^ shellQuote bootMain)
      val () = assertBytesEq ("boot multi-unit whole==stdlib", bootWhole, bootStd)
      val bootVm = trimTrailingNl (needCmd ("boot multi-unit vm",
        "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " " ^ shellQuote bootStd))
      val () = Expect.eq (fn s => s) ("boot multi-unit vm", "(30 12 3)", fn () => bootVm)

      (* 6e. R6RS explicit & implicit phasing with --stdlib vs --whole byte identity *)
      val () = writeFile (libDir ^ "/m2/r6lib.sls",
        "#!r6rs\n"
        ^ "(library (m2 r6lib)\n"
        ^ "  (export add-k)\n"
        ^ "  (import (rnrs base (6)))\n"
        ^ "  (define (add-k x) (+ x 40)))\n")
      val r6Main = dir ^ "/m2_r6.scm"
      val () = writeFile (r6Main,
        "#!r6rs\n"
        ^ "(import (rnrs base (6)) (rnrs io simple (6)) (m2 r6lib))\n"
        ^ "(display (add-k 2))\n")
      val r6Whole = dir ^ "/r6_m2_whole.rbc"
      val r6Std = dir ^ "/r6_m2_std.rbc"
      val _ = needCmd ("r6 m2 whole",
        "timeout 120 " ^ directRscheme ^ " -O1 --language=r6rs --phasing=explicit --whole --no-store --no-stdlib -I "
        ^ shellQuote libDir ^ " -o " ^ shellQuote r6Whole ^ " " ^ shellQuote r6Main)
      val _ = needCmd ("r6 m2 stdlib",
        "timeout 120 " ^ directRscheme ^ " -O1 --language=r6rs --phasing=explicit --no-store --stdlib " ^ shellQuote stdDir
        ^ " -I " ^ shellQuote libDir ^ " -o " ^ shellQuote r6Std ^ " " ^ shellQuote r6Main)
      val () = assertBytesEq ("r6 m2 whole==stdlib", r6Whole, r6Std)
      val r6Vm = trimTrailingNl (needCmd ("r6 m2 vm",
        "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " " ^ shellQuote r6Std))
      val () = Expect.eq (fn s => s) ("r6 m2 vm", "42", fn () => r6Vm)
    in
      ()
    end
end

structure ScmStoreTestMain = Main (struct
  val name = "scm-store"
  val tests = Test.describe "scm-store" [
    Test.it "store-lifecycle" (fn () =>
      (ScmStoreTest.testStoreLifecycle (); ScmStoreTest.cleanupTempDirs ())
      handle e => (ScmStoreTest.cleanupTempDirs (); raise e)),
    Test.it "isolation-and-invalidation" (fn () =>
      (ScmStoreTest.testIsolationAndInvalidation (); ScmStoreTest.cleanupTempDirs ())
      handle e => (ScmStoreTest.cleanupTempDirs (); raise e)),
    Test.it "r7rs-whole-vs-separate" (fn () =>
      (ScmStoreTest.testR7rsWholeVsSeparateByteIdentity (); ScmStoreTest.cleanupTempDirs ())
      handle e => (ScmStoreTest.cleanupTempDirs (); raise e)),
    Test.it "r6rs-whole-vs-separate" (fn () =>
      (ScmStoreTest.testR6rsWholeVsSeparateByteIdentity (); ScmStoreTest.cleanupTempDirs ())
      handle e => (ScmStoreTest.cleanupTempDirs (); raise e)),
    Test.it "r6rs-challenger-regressions" (fn () =>
      (ScmStoreTest.testR6rsChallengerRegressions (); ScmStoreTest.cleanupTempDirs ())
      handle e => (ScmStoreTest.cleanupTempDirs (); raise e)),
    Test.it "stdlib-per-unit-and-byte-identity" (fn () =>
      (ScmStoreTest.testStdlibPerUnitAndByteIdentity (); ScmStoreTest.cleanupTempDirs ())
      handle e => (ScmStoreTest.cleanupTempDirs (); raise e))
  ]
end)
val () = ScmStoreTestMain.main ()
