(* Distribution scenarios around the production packager and installer.
   Their independent fixture bytes and archive assertions are SML. *)
structure DistChecks =
struct
  open Sh
  exception Failed of string
  fun need (ok, why) = if ok then () else raise Failed why
  fun directory () = run ^ "/distribution"
  fun put dir path text = (mkdirs (OS.Path.dir (dir ^ "/" ^ path)); write (dir ^ "/" ^ path, text))
  val linuxArchitectures = ["x86_64", "i686", "aarch64", "ppc64"]
  val windowsArchitectures = ["x86_64", "i686"]
  fun setup () =
    let val dir = directory ()
        val () = InstallChecks.openTree dir
        val () = rmTree dir
        val () = mkdirs dir
        val () = List.app (fn (path, text) => put dir path text)
          [("lib/basis/list.sml", "structure List = struct end\n"), ("lib/basis/README.md", "# Basis\n"),
           ("lib/basis/library.build", "files list.sml end\n"),
           ("lib/basis/.cm/amd64-unix/list.sml", "binary cm\n"), ("lib/basis/.cm/GUID/list.sml", "guid\n"),
           ("lib/json/json.sml", "structure Json = struct end\n"), ("lib/json/pkg/extra.sml", "structure Extra = struct end\n"),
           ("lib/json/README.md", "# Json\n"), ("lib/json/library.build", "files json.sml end\n"),
           ("lib/json/.rune/cfg/key/entry", "stale cache\n"), ("lib/json/MLB/RI_GC/json.sml", "mlkit\n"),
           ("lib/json/__pycache__/x.pyc", "pyc\n"), ("lib/json/stray.rbc", "bytecode\n"),
           ("lib/stray.sml", "not a library\n"), ("lib/cache/made", "cached\n"),
           ("native/x86_64-linux/librunevm.a", "linux archive\n"), ("native/x86_64-linux/native-link.txt", "linux table\n"),
           ("native/x86_64-windows/librunevm.a", "windows archive\n"), ("native/x86_64-windows/native-link.txt", "windows table\n"),
           ("native/aarch64-linux/librunevm.a", "arm archive\n"), ("native/aarch64-linux/native-link.txt", "arm table\n"),
           ("native/tableless/librunevm.a", "no table beside it\n"),
           ("gmp-license/COPYING", "GMP's\n"), ("gmp-license/COPYING.LESSERv3", "LGPL\n"), ("gmp-license/other", "no licence\n"),
           ("rune.rbc", "compiler\n"), ("rune-repl.img", "repl\n"),
           ("nolibrary/lib/gone/gone.sml", "structure Gone = struct end\n"), ("script-vm", "#!/bin/sh\necho no\n")]
        val () = List.app (fn arch => put dir ("vm-" ^ arch) ("vm-" ^ arch ^ "\n")) linuxArchitectures
        val () = List.app (fn arch => put dir ("exe-" ^ arch) ("exe-" ^ arch ^ "\n")) windowsArchitectures
        fun interpreter "x86_64" = "/lib64/ld-linux-x86-64.so.2"
          | interpreter "i686" = "/lib/ld-linux.so.2"
          | interpreter "aarch64" = "/lib/ld-linux-aarch64.so.1"
          | interpreter "ppc64" = "/lib64/ld64.so.1"
          | interpreter _ = raise Failed "unknown fixture architecture"
        val () = List.app (fn arch => BinaryFixtures.write (dir ^ "/good-" ^ arch)
                      (BinaryFixtures.elf arch (interpreter arch) ["libc.so.6"])) linuxArchitectures
        val () = BinaryFixtures.write (dir ^ "/good-win64") (BinaryFixtures.pe 34404)
        val () = BinaryFixtures.write (dir ^ "/good-win32") (BinaryFixtures.pe 332)
        val () = BinaryFixtures.write (dir ^ "/bad-arm-pe") (BinaryFixtures.pe 43620)
        val () = BinaryFixtures.write (dir ^ "/bad-gmp") (BinaryFixtures.elf "x86_64" (interpreter "x86_64") ["libgmp.so.10"])
        val () = BinaryFixtures.write (dir ^ "/bad-arm-loader")
                (BinaryFixtures.elf "aarch64" "/usr/aarch64-linux-gnu/lib/ld-linux-aarch64.so.1" ["libc.so.6"])
        val () = BinaryFixtures.write (dir ^ "/bad-ppc-loader")
                (BinaryFixtures.elf "ppc64" "/usr/powerpc64-linux-gnu/lib/ld64.so.1" ["libc.so.6"])
    in () end
  fun packWith extra label fixture version library linux windows =
    let val dir = directory ()
        val flags = List.concat (List.map (fn (arch, file) => ["--linux", arch ^ "=" ^ file]) linux)
                    @ List.concat (List.map (fn (arch, file) => ["--windows", arch ^ "=" ^ file]) windows)
    in InstallChecks.execute dir label root ""
       ([fromRoot "bin/rune-build", "make-dist", "--version", version, "--out", dir ^ (if fixture then "/archives" else "/checked-" ^ label), "--lib", library,
          "--license", fromRoot "LICENSE", "--compiler", dir ^ "/rune.rbc", "--repl", dir ^ "/rune-repl.img"]
          @ (if fixture then ["--fixture"] else ["--gmp-license", dir ^ "/gmp-license"]) @ flags @ extra) end
  fun pack label fixture version library linux windows=packWith [] label fixture version library linux windows
  fun maps good =
    let val dir = directory ()
    in (List.map (fn arch => (arch, dir ^ (if good then "/good-" else "/vm-") ^ arch)) linuxArchitectures,
        List.map (fn arch => (arch, dir ^ (if good then if arch = "x86_64" then "/good-win64" else "/good-win32" else "/exe-" ^ arch))) windowsArchitectures) end
  (* what rune --native links with, of each target (make-dist --native), and
     where the archives have it *)
  fun natives () = List.concat (List.map (fn target => ["--native", target ^ "=" ^ directory () ^ "/native/" ^ target])
                                         ["x86_64-linux", "x86_64-windows", "aarch64-linux"])
  val nativeMembers =
    List.concat (List.map (fn (at, target) => [("lib/rune/runtime/" ^ at ^ "librunevm.a", target ^ "/librunevm.a"),
                                               ("lib/rune/runtime/" ^ at ^ "native-link.txt", target ^ "/native-link.txt")])
                          [("", "x86_64-linux"), ("x86_64-windows/", "x86_64-windows"), ("aarch64-linux/", "aarch64-linux")])
  (* GMP's licence (make-dist --gmp-license): its texts, and what of the
     archive has GMP in it *)
  fun licenses () = ["--gmp-license", directory () ^ "/gmp-license"]
  val licenseMembers = List.map (fn text => ("lib/rune/licenses/gmp/" ^ text, "gmp-license/" ^ text)) ["COPYING", "COPYING.LESSERv3"]
  val licenseNotice = "lib/rune/licenses/gmp/NOTICE"
  val libraryMembers = ["LICENSE", "VERSION", "lib/rune/basis/library.build", "lib/rune/basis/README.md", "lib/rune/basis/list.sml",
       "lib/rune/json/library.build", "lib/rune/json/README.md", "lib/rune/json/json.sml", "lib/rune/json/pkg/extra.sml",
       "lib/rune/rune-repl.img", "lib/rune/rune.rbc"]
  fun ffiArchives ()=
    let val dir=directory() val assets=dir ^ "/ffi-assets"
        val ()=put dir "ffi-assets/sdl/core.ffi" "original sidecar\n"
        val ()=put dir "ffi-assets/sdl/upstream/original.h" "original header\n"
        val ()=put dir "ffi-assets/win32/.rune/old/entry" "stale unit cache\n"
        val ()=put dir "ffi-assets/sdl/stray.rbc" "bytecode\n"
        val library=dir ^ "/ffi-library"
        val ()=List.app(fn(path,text)=>put library path text)
          [("basis/library.build","files list.sml end\n"),("basis/list.sml","structure List = struct end\n"),
           ("ffi/sdl/generated/native/.cm/amd64-unix/raw.sml","binary cm\n"),
           ("ffi/sdl/generated/native/.rune/old/entry","stale cache\n")]
        val generated=List.concat(List.map(fn(family,target)=>
          let val prefix="ffi/" ^ family ^ "/generated/" ^ target ^ "/"
          in List.map(fn(name,text)=>(prefix ^ name,text))
            [("current.build","use sets/identity/native.build\n"),("api/api/public_sig.sml","signature GENERATED = sig end\n"),
             ("sets/identity/library.build","files raw.sml end\n"),
             ("sets/identity/raw.sml","structure Generated = struct end\n"),("sets/identity/native.build","raw.sml\n"),
             ("sets/identity/shims.c","/* generated typed C shim */\n"),("sets/identity/ffi-manifest.json","{\"declarations\":[]}\n"),
             ("sets/identity/dependencies.json","{\"headers\":[]}\n")]
          end)[("sdl","native"),("sdl","windows32"),("sdl","windows64"),("win32","32"),("win32","64")])
        val ()=List.app(fn(path,text)=>put library path text)generated
        val(linux,windows)=maps false
        val ()=Scenarios.success(packWith["--ffi",dir ^ "/rune.rbc","--ffi-assets",assets]
          "ffi-pack" true "ffi1" library linux windows)
        val tarfile=dir ^ "/archives/rune-ffi1-linux.tar.gz"
        val tar=ArchiveCheck.tar(ArchiveCheck.decode dir "ffi.tar"["gzip","-dc",tarfile])
        fun member name=case List.find(fn(m:ArchiveCheck.member)=> #name m="rune-ffi1-linux/" ^ name)tar of
          SOME m=> #data m | NONE=>raise Failed("missing FFI archive member " ^ name)
        val ()=need(member "lib/rune/runeffi.rbc"="compiler\n" andalso
          member "lib/rune/ffi-assets/sdl/core.ffi"="original sidecar\n" andalso
          member "lib/rune/ffi-assets/sdl/upstream/original.h"="original header\n","FFI archive bytes differ")
        val ()=List.app(fn(path,text)=>need(member("lib/rune/" ^ path)=text,"generated FFI source missing or changed: " ^ path))generated
        val ()=need(not(List.exists(fn(m:ArchiveCheck.member)=>
          String.isSubstring "/.cm/" (#name m) orelse String.isSubstring "/.rune/" (#name m) orelse String.isSuffix "/stray.rbc" (#name m))tar),
          "build or cache artifacts leaked into FFI Linux archive")
        val zip=dir ^ "/archives/rune-ffi1-windows.zip"
        val zipped=ArchiveCheck.zip(ArchiveCheck.binary zip)
        val ()=need(List.exists(fn(m:ArchiveCheck.zipped)=> #name m="rune-ffi1-windows/wrappers/runeffi.cmd")zipped,"missing Windows runeffi launcher")
        val ()=need(not(List.exists(fn(m:ArchiveCheck.zipped)=>
          String.isSubstring "/.cm/" (#name m) orelse String.isSubstring "/.rune/" (#name m) orelse String.isSuffix "/stray.rbc" (#name m))zipped),
          "build or cache artifacts leaked into FFI Windows archive")
        val ()=List.app(fn(path,_)=>need(List.exists(fn(m:ArchiveCheck.zipped)=>
          #name m="rune-ffi1-windows/lib/rune/" ^ path)zipped,"generated FFI source missing from Windows archive: " ^ path))generated
        val out=dir ^ "/ffi-extracted" val ()=mkdirs out
        val ()=Scenarios.success(InstallChecks.execute dir "ffi-extract" root ""["tar","-xzf",tarfile,"-C",out])
        val prefix=dir ^ "/FFI relocated prefix" val script=out ^ "/rune-ffi1-linux/install.sh"
        val ()=Scenarios.success(InstallChecks.execute dir "ffi-install" root ""["sh",script,"--prefix",prefix,"--arch","x86_64"])
        val wrapper=read(prefix ^ "/bin/runeffi")
        val ()=need(String.isSubstring "../lib/rune/runeffi.rbc" wrapper andalso not(String.isSubstring root wrapper),"runeffi launcher is not relocatable")
        val ()=need(read(prefix ^ "/lib/rune/ffi-assets/sdl/upstream/original.h")="original header\n","installer omitted original header")
        val ()=List.app(fn(path,text)=>need(read(prefix ^ "/lib/rune/" ^ path)=text,"installed generated FFI source differs: " ^ path))generated
        val ()=write(prefix ^ "/bin/unrelated","keep\n")
        val ()=Scenarios.success(InstallChecks.execute dir "ffi-uninstall" root ""["sh",script,"--prefix",prefix,"--uninstall"])
        val ()=need(not(exists(prefix ^ "/bin/runeffi")) andalso not(exists(prefix ^ "/lib/rune/ffi-assets")) andalso
          read(prefix ^ "/bin/unrelated")="keep\n","FFI uninstall retained owned files or removed unrelated files")
    in say "PASS distribution/ffi-generator-assets-install-uninstall\n" end
  fun rhcArchives () =
    let val dir = directory () ^ "/rhc"
        val () = InstallChecks.openTree dir
        val () = rmTree dir
        val () = mkdirs dir
        val share = dir ^ "/share"
        val () = List.app (fn (path, text) => put share path text)
          [("haskell98/Prelude.hs", "module Prelude where\n"),
           ("haskell98/LICENSE", "Report notice\n"),
           ("haskell98/.rhc/stale/entry", "stale\n"),
           ("haskell98/.cm/Prelude.sml", "cm\n"),
           ("haskell98/stray.rbc", "bytecode\n")]
        val snap = dir ^ "/snap"
        val () = List.app (fn (path, text) => put snap path text)
          [("c1/k1/e1", "unit1\n"), ("c1/units/about", "tool rhc\n"),
           ("memo/units/trimmed", "memo\n"), ("steps/pre-1", "step\n"), ("c1/k1/e2.tmp-x", "half\n")]
        val (linux, windows) = maps false
        fun runPack label extra =
          InstallChecks.execute dir label root ""
            ([fromRoot "bin/rune-build", "make-dist", "--version", "rhc1", "--out", dir ^ "/archives",
              "--lib", directory () ^ "/lib", "--license", fromRoot "LICENSE",
              "--compiler", directory () ^ "/rune.rbc", "--repl", directory () ^ "/rune-repl.img", "--fixture"]
             @ List.concat (List.map (fn (arch, file) => ["--linux", arch ^ "=" ^ file]) linux)
             @ List.concat (List.map (fn (arch, file) => ["--windows", arch ^ "=" ^ file]) windows)
             @ extra)
        val noShare = runPack "no-share" ["--rhc", directory () ^ "/rune.rbc"]
        val () = need (#status noShare <> 0 andalso String.isSubstring "--rhc-share" (#errors noShare),
                       "packaged --rhc without --rhc-share")
        val noRhc = runPack "no-rhc" ["--rhc-share", share]
        val () = need (#status noRhc <> 0 andalso String.isSubstring "--rhc" (#errors noRhc),
                       "packaged --rhc-share without --rhc")
        val () = put dir "empty-share/haskell98/README.md" "no prelude\n"
        val noPrelude = runPack "no-prelude" ["--rhc", directory () ^ "/rune.rbc", "--rhc-share", dir ^ "/empty-share"]
        val () = need (#status noPrelude <> 0 andalso String.isSubstring "Prelude" (#errors noPrelude),
                       "packaged --rhc-share without Prelude.hs")
        val () = Scenarios.success (runPack "pack-fixture" ["--rhc", directory () ^ "/rune.rbc", "--rhc-share", share, "--rhc-snapshot", snap])
        val tarfile = dir ^ "/archives/rune-rhc1-linux.tar.gz"
        val tar = ArchiveCheck.tar (ArchiveCheck.decode dir "rhc.tar" ["gzip", "-dc", tarfile])
        val top = "rune-rhc1-linux/"
        val rhcMembers = List.map (fn m : ArchiveCheck.member => String.extract (#name m, size top, NONE))
          (List.filter (fn m : ArchiveCheck.member => String.isPrefix (top ^ "lib/rhc/") (#name m)) tar)
        val () = ArchiveCheck.memberNames
          ["lib/rhc/rhc.rbc", "lib/rhc/haskell98/LICENSE", "lib/rhc/haskell98/Prelude.hs",
           "lib/rhc/rhc.layer/c1/k1/e1", "lib/rhc/rhc.layer/c1/units/about"] rhcMembers
        val () = need (List.all (fn m : ArchiveCheck.member =>
          not (String.isPrefix (top ^ "lib/rhc/rhc.layer/") (#name m)) orelse #mode m = 292) tar,
          "rhc.layer in Linux tar is not read-only")
        val zipfile = dir ^ "/archives/rune-rhc1-windows.zip"
        val zipped = ArchiveCheck.zip (ArchiveCheck.binary zipfile)
        val wtop = "rune-rhc1-windows/"
        val wrhc = List.map (fn m : ArchiveCheck.zipped => String.extract (#name m, size wtop, NONE))
          (List.filter (fn m : ArchiveCheck.zipped =>
            String.isPrefix (wtop ^ "lib/rhc/") (#name m) orelse #name m = wtop ^ "wrappers/rhc.cmd") zipped)
        val () = ArchiveCheck.memberNames
          ["lib/rhc/rhc.rbc", "lib/rhc/haskell98/LICENSE", "lib/rhc/haskell98/Prelude.hs",
           "lib/rhc/rhc.layer/c1/k1/e1", "lib/rhc/rhc.layer/c1/units/about", "wrappers/rhc.cmd"] wrhc
        val cmdData = ArchiveCheck.decode dir "rhc-cmd" ["unzip", "-p", zipfile, wtop ^ "wrappers/rhc.cmd"]
        val () = need (String.isSubstring "\r\n" cmdData andalso String.isSubstring "..\\lib\\rhc\\rhc.rbc" cmdData
                       andalso String.isSubstring "..\\lib\\rhc\\rhc.layer" cmdData, "Windows rhc.cmd is missing CRLF or launcher commands")
        (* real end-to-end check: pack real rhc, share/rhc, bin/rhc.layer and bin/runevm *)
        val () = need (exists (fromRoot "bin/rhc.rbc") andalso isDir (fromRoot "bin/rhc.layer"),
                       "no built rhc or rhc.layer to ship (make rhc)")
        val result = InstallChecks.execute dir "pack-real" root ""
          ([fromRoot "bin/rune-build", "make-dist", "--version", "rhc2", "--out", dir ^ "/real",
            "--lib", directory () ^ "/lib", "--license", fromRoot "LICENSE",
            "--compiler", directory () ^ "/rune.rbc", "--repl", directory () ^ "/rune-repl.img",
            "--rhc", fromRoot "bin/rhc.rbc", "--rhc-share", fromRoot "share/rhc", "--rhc-snapshot", fromRoot "bin/rhc.layer",
            "--fixture"]
           @ List.concat (List.map (fn (arch, file) => ["--linux", arch ^ "=" ^ (if arch = "x86_64" then fromRoot "bin/runevm" else file)]) linux)
           @ List.concat (List.map (fn (arch, file) => ["--windows", arch ^ "=" ^ file]) windows))
        val () = Scenarios.success result
        val tree = dir ^ "/tree"
        val () = mkdirs tree
        val () = Scenarios.success (InstallChecks.execute dir "extract" root "" ["tar", "-xzf", dir ^ "/real/rune-rhc2-linux.tar.gz", "-C", tree])
        val prefix = dir ^ "/RHC relocated prefix"
        val script = tree ^ "/rune-rhc2-linux/install.sh"
        val () = Scenarios.success (InstallChecks.execute dir "install" root "" ["sh", script, "--prefix", prefix, "--arch", "x86_64"])
        val wrapper = read (prefix ^ "/bin/rhc")
        val () = need (String.isSubstring "../lib/rhc/rhc.rbc" wrapper andalso not (String.isSubstring root wrapper),
                       "rhc launcher is not relocatable")
        val layer = prefix ^ "/lib/rhc/rhc.layer"
        fun filesOf d = if isDir d then List.concat (List.map (fn n => filesOf (d ^ "/" ^ n)) (entries d)) else [d]
        val shipped = filesOf layer
        val () = need (not (List.null shipped) andalso List.all (fn f => not (OS.FileSys.access (f, [OS.FileSys.A_WRITE]))) shipped,
                       "installed rhc.layer is missing or not read-only")
        val work = dir ^ "/work"
        val () = put work "Main.hs" "import List (sort)\nmain :: IO ()\nmain = putStrLn (show (sum (map (+1) (sort [3, 1, 2]))))\n"
        val () = Scenarios.success (InstallChecks.execute dir "rhc-version" work "" [prefix ^ "/bin/rhc", "--version"])
        val compiled = InstallChecks.execute dir "rhc-compile" work ""
          [prefix ^ "/bin/rhc", "--show-units", "--store", dir ^ "/own-store", "Main.hs", "-o", "main.rbc"]
        val () = Scenarios.success compiled
        val () = need (String.isSubstring "taken" (#errors compiled) orelse String.isSubstring "taken" (#output compiled),
                       "installed rhc did not take Haskell 98 library units from rhc.layer")
        val () = need (filesOf layer = shipped, "installed rhc wrote into read-only rhc.layer")
        val () = Scenarios.output (InstallChecks.execute dir "rhc-run" work "" [prefix ^ "/bin/runevm", "main.rbc"]) "9\n"
        val () = Scenarios.output (InstallChecks.execute dir "rhc-interp" work ""
          [prefix ^ "/bin/rhc", "--store", dir ^ "/own-store", "Main.hs"]) "9\n"
        val () = write (prefix ^ "/bin/unrelated", "keep\n")
        val () = Scenarios.success (InstallChecks.execute dir "uninstall" root "" ["sh", script, "--prefix", prefix, "--uninstall"])
        val () = need (not (exists (prefix ^ "/bin/rhc")) andalso not (exists (prefix ^ "/lib/rhc"))
                       andalso not (exists (prefix ^ "/lib/rune"))
                       andalso read (prefix ^ "/bin/unrelated") = "keep\n",
                       "rhc uninstall retained owned files or removed unrelated files")
    in say "PASS distribution/rhc-install-run-uninstall\n" end
  fun rschemeArchives () =
    let val dir = directory () ^ "/rscheme"
        val () = InstallChecks.openTree dir
        val () = rmTree dir
        val () = mkdirs dir
        val share = dir ^ "/share"
        val () = List.app (fn (path, text) => put share path text)
          [("r7rs/scheme/base.sld", "(define-library (scheme base) (export))\n"),
           ("r6rs/rnrs/base.sls", "(library (rnrs base (6)) (export) (import))\n"),
           ("r7rs/.rscheme/stale/entry", "stale\n"),
           ("r7rs/.cm/base.sml", "cm\n"),
           ("r7rs/stray.rbc", "bytecode\n")]
        val sup = dir ^ "/support"
        val () = List.app (fn (path, text) => put sup path text)
          [("registers/units", "u1.rbu\n"), ("registers/u1.rbu", "unit-reg\n"),
           ("stack/units", "u1.rbu\n"), ("stack/u1.rbu", "unit-stk\n"),
           (".done", ""), ("registers/u1.tmp-x", "half\n")]
        val evl = dir ^ "/eval-support"
        val () = List.app (fn (path, text) => put evl path text)
          [("registers/units", "e1.rbu\n"), ("registers/e1.rbu", "eval-reg\n"),
           ("stack/units", "e1.rbu\n"), ("stack/e1.rbu", "eval-stk\n"),
           (".done", ""), ("registers/e1.tmp-x", "half\n")]
        val std = dir ^ "/stdlib"
        val () = List.app (fn (path, text) => put std path text)
          [("stdlib.manifest", "scheme/base.sld\n"), ("ifaces/scheme_base.cli", "iface\n"),
           ("registers/scheme_base.rbu", "std-reg\n"), ("registers/base_r7rs.rbl", "link-reg\n"),
           ("stack/scheme_base.rbu", "std-stk\n"), ("stack/base_r7rs.rbl", "link-stk\n"),
           (".done", ""), ("registers/scheme_base.tmp-x", "half\n")]
        val snap = dir ^ "/snap"
        val () = List.app (fn (path, text) => put snap path text)
          [("c1/k1/e1", "unit1\n"), ("c1/units/about", "tool rscheme\n"),
           ("memo/units/trimmed", "memo\n"), ("steps/pre-1", "step\n"), ("c1/k1/e2.tmp-x", "half\n")]
        val (linux, windows) = maps false
        fun runPack label extra =
          InstallChecks.execute dir label root ""
            ([fromRoot "bin/rune-build", "make-dist", "--version", "rscheme1", "--out", dir ^ "/archives",
              "--lib", directory () ^ "/lib", "--license", fromRoot "LICENSE",
              "--compiler", directory () ^ "/rune.rbc", "--repl", directory () ^ "/rune-repl.img", "--fixture"]
             @ List.concat (List.map (fn (arch, file) => ["--linux", arch ^ "=" ^ file]) linux)
             @ List.concat (List.map (fn (arch, file) => ["--windows", arch ^ "=" ^ file]) windows)
             @ extra)
        val noShare = runPack "no-share" ["--rscheme", directory () ^ "/rune.rbc"]
        val () = need (#status noShare <> 0 andalso String.isSubstring "--rscheme-share" (#errors noShare),
                       "packaged --rscheme without --rscheme-share")
        val noRscheme = runPack "no-rscheme" ["--rscheme-share", share]
        val () = need (#status noRscheme <> 0 andalso String.isSubstring "--rscheme" (#errors noRscheme),
                       "packaged --rscheme-share without --rscheme")
        val () = put dir "empty-share/r7rs/README.md" "no base.sld\n"
        val noBase = runPack "no-base" ["--rscheme", directory () ^ "/rune.rbc", "--rscheme-share", dir ^ "/empty-share"]
        val () = need (#status noBase <> 0 andalso String.isSubstring "base.sld" (#errors noBase),
                       "packaged --rscheme-share without base.sld")
        val () = Scenarios.success (runPack "pack-fixture"
          ["--rscheme", directory () ^ "/rune.rbc", "--rscheme-share", share,
           "--rscheme-support", sup, "--rscheme-eval-support", evl, "--rscheme-stdlib", std, "--rscheme-snapshot", snap])
        val tarfile = dir ^ "/archives/rune-rscheme1-linux.tar.gz"
        val tar = ArchiveCheck.tar (ArchiveCheck.decode dir "rscheme.tar" ["gzip", "-dc", tarfile])
        val top = "rune-rscheme1-linux/"
        val rsMembers = List.map (fn m : ArchiveCheck.member => String.extract (#name m, size top, NONE))
          (List.filter (fn m : ArchiveCheck.member => String.isPrefix (top ^ "lib/rscheme/") (#name m)) tar)
        val () = ArchiveCheck.memberNames
          ["lib/rscheme/rscheme.rbc", "lib/rscheme/r6rs/rnrs/base.sls", "lib/rscheme/r7rs/scheme/base.sld",
           "lib/rscheme/rscheme.support.layer/registers/u1.rbu", "lib/rscheme/rscheme.support.layer/registers/units",
           "lib/rscheme/rscheme.support.layer/stack/u1.rbu", "lib/rscheme/rscheme.support.layer/stack/units",
           "lib/rscheme/rscheme.eval.layer/registers/e1.rbu", "lib/rscheme/rscheme.eval.layer/registers/units",
           "lib/rscheme/rscheme.eval.layer/stack/e1.rbu", "lib/rscheme/rscheme.eval.layer/stack/units",
           "lib/rscheme/rscheme.stdlib.layer/stdlib.manifest", "lib/rscheme/rscheme.stdlib.layer/ifaces/scheme_base.cli",
           "lib/rscheme/rscheme.stdlib.layer/registers/scheme_base.rbu", "lib/rscheme/rscheme.stdlib.layer/registers/base_r7rs.rbl",
           "lib/rscheme/rscheme.stdlib.layer/stack/scheme_base.rbu", "lib/rscheme/rscheme.stdlib.layer/stack/base_r7rs.rbl",
           "lib/rscheme/rscheme.layer/c1/k1/e1", "lib/rscheme/rscheme.layer/c1/units/about"] rsMembers
        val () = need (List.all (fn m : ArchiveCheck.member =>
          (not (String.isPrefix (top ^ "lib/rscheme/rscheme.layer/") (#name m))
           andalso not (String.isPrefix (top ^ "lib/rscheme/rscheme.support.layer/") (#name m))
           andalso not (String.isPrefix (top ^ "lib/rscheme/rscheme.eval.layer/") (#name m))
           andalso not (String.isPrefix (top ^ "lib/rscheme/rscheme.stdlib.layer/") (#name m)))
          orelse #mode m = 292) tar,
          "rscheme layers in Linux tar are not read-only")
        val zipfile = dir ^ "/archives/rune-rscheme1-windows.zip"
        val zipped = ArchiveCheck.zip (ArchiveCheck.binary zipfile)
        val wtop = "rune-rscheme1-windows/"
        val wrs = List.map (fn m : ArchiveCheck.zipped => String.extract (#name m, size wtop, NONE))
          (List.filter (fn m : ArchiveCheck.zipped =>
            String.isPrefix (wtop ^ "lib/rscheme/") (#name m) orelse #name m = wtop ^ "wrappers/rscheme.cmd") zipped)
        val () = ArchiveCheck.memberNames
          ["lib/rscheme/rscheme.rbc", "lib/rscheme/r6rs/rnrs/base.sls", "lib/rscheme/r7rs/scheme/base.sld",
           "lib/rscheme/rscheme.support.layer/registers/u1.rbu", "lib/rscheme/rscheme.support.layer/registers/units",
           "lib/rscheme/rscheme.support.layer/stack/u1.rbu", "lib/rscheme/rscheme.support.layer/stack/units",
           "lib/rscheme/rscheme.eval.layer/registers/e1.rbu", "lib/rscheme/rscheme.eval.layer/registers/units",
           "lib/rscheme/rscheme.eval.layer/stack/e1.rbu", "lib/rscheme/rscheme.eval.layer/stack/units",
           "lib/rscheme/rscheme.stdlib.layer/stdlib.manifest", "lib/rscheme/rscheme.stdlib.layer/ifaces/scheme_base.cli",
           "lib/rscheme/rscheme.stdlib.layer/registers/scheme_base.rbu", "lib/rscheme/rscheme.stdlib.layer/registers/base_r7rs.rbl",
           "lib/rscheme/rscheme.stdlib.layer/stack/scheme_base.rbu", "lib/rscheme/rscheme.stdlib.layer/stack/base_r7rs.rbl",
           "lib/rscheme/rscheme.layer/c1/k1/e1", "lib/rscheme/rscheme.layer/c1/units/about",
           "wrappers/rscheme.cmd"] wrs
        val cmdData = ArchiveCheck.decode dir "rscheme-cmd" ["unzip", "-p", zipfile, wtop ^ "wrappers/rscheme.cmd"]
        val () = need (String.isSubstring "\r\n" cmdData andalso String.isSubstring "..\\lib\\rscheme\\rscheme.rbc" cmdData
                       andalso String.isSubstring "..\\lib\\rscheme\\rscheme.support.layer" cmdData
                       andalso String.isSubstring "..\\lib\\rscheme\\rscheme.eval.layer" cmdData
                       andalso String.isSubstring "..\\lib\\rscheme\\rscheme.stdlib.layer" cmdData
                       andalso String.isSubstring "..\\lib\\rscheme\\rscheme.layer" cmdData,
                       "Windows rscheme.cmd is missing CRLF or launcher commands")
        (* real end-to-end check: pack real rscheme, share/rscheme, support/eval/snapshot layers and bin/runevm *)
        val () = need (exists (fromRoot "bin/rscheme.rbc")
                       andalso isDir (fromRoot "bin/rscheme.support.layer")
                       andalso isDir (fromRoot "bin/rscheme.eval.layer")
                       andalso isDir (fromRoot "bin/rscheme.stdlib.layer")
                       andalso isDir (fromRoot "bin/rscheme.layer"),
                       "no built rscheme or layers to ship (make rscheme)")
        val result = InstallChecks.execute dir "pack-real" root ""
          ([fromRoot "bin/rune-build", "make-dist", "--version", "rscheme2", "--out", dir ^ "/real",
            "--lib", directory () ^ "/lib", "--license", fromRoot "LICENSE",
            "--compiler", directory () ^ "/rune.rbc", "--repl", directory () ^ "/rune-repl.img",
            "--rscheme", fromRoot "bin/rscheme.rbc", "--rscheme-share", fromRoot "share/rscheme",
            "--rscheme-support", fromRoot "bin/rscheme.support.layer",
            "--rscheme-eval-support", fromRoot "bin/rscheme.eval.layer",
            "--rscheme-stdlib", fromRoot "bin/rscheme.stdlib.layer",
            "--rscheme-snapshot", fromRoot "bin/rscheme.layer",
            "--fixture"]
           @ List.concat (List.map (fn (arch, file) => ["--linux", arch ^ "=" ^ (if arch = "x86_64" then fromRoot "bin/runevm" else file)]) linux)
           @ List.concat (List.map (fn (arch, file) => ["--windows", arch ^ "=" ^ file]) windows))
        val () = Scenarios.success result
        val tree = dir ^ "/tree"
        val () = mkdirs tree
        val () = Scenarios.success (InstallChecks.execute dir "extract" root "" ["tar", "-xzf", dir ^ "/real/rune-rscheme2-linux.tar.gz", "-C", tree])
        val prefix = dir ^ "/RScheme relocated prefix"
        val script = tree ^ "/rune-rscheme2-linux/install.sh"
        val () = Scenarios.success (InstallChecks.execute dir "install" root "" ["sh", script, "--prefix", prefix, "--arch", "x86_64"])
        val wrapper = read (prefix ^ "/bin/rscheme")
        val () = need (String.isSubstring "../lib/rscheme/rscheme.rbc" wrapper andalso not (String.isSubstring root wrapper),
                       "rscheme launcher is not relocatable")
        val layer = prefix ^ "/lib/rscheme/rscheme.layer"
        fun filesOf d = if isDir d then List.concat (List.map (fn n => filesOf (d ^ "/" ^ n)) (entries d)) else [d]
        val shipped = filesOf layer
        val () = need (not (List.null shipped) andalso List.all (fn f => not (OS.FileSys.access (f, [OS.FileSys.A_WRITE]))) shipped,
                       "installed rscheme.layer is missing or not read-only")
        val stdlibLayer = prefix ^ "/lib/rscheme/rscheme.stdlib.layer"
        val stdlibShipped = filesOf stdlibLayer
        val () = need (not (List.null stdlibShipped) andalso List.all (fn f => not (OS.FileSys.access (f, [OS.FileSys.A_WRITE]))) stdlibShipped,
                       "installed rscheme.stdlib.layer is missing or not read-only")
        val work = dir ^ "/work"
        val () = put work "main.scm" "(import (scheme base) (scheme write))\n(write (+ 20 22))\n(newline)\n"
        val () = Scenarios.success (InstallChecks.execute dir "rscheme-version" work "" [prefix ^ "/bin/rscheme", "--version"])
        val compiled = InstallChecks.execute dir "rscheme-compile" work ""
          [prefix ^ "/bin/rscheme", "--language=r7rs-small", "--show-units", "--store", dir ^ "/own-store", "main.scm", "-o", "main.rbc"]
        val () = Scenarios.success compiled
        val () = need (String.isSubstring "cached" (#errors compiled) orelse String.isSubstring "cached" (#output compiled),
                       "installed rscheme did not take R7RS library units from its layers")
        val () = need (filesOf layer = shipped andalso filesOf stdlibLayer = stdlibShipped,
                       "installed rscheme wrote into a read-only layer")
        val () = Scenarios.output (InstallChecks.execute dir "rscheme-run" work "" [prefix ^ "/bin/runevm", "main.rbc"]) "42\n"
        val () = Scenarios.output (InstallChecks.execute dir "rscheme-interp" work ""
          [prefix ^ "/bin/rscheme", "--language=r7rs-small", "--store", dir ^ "/own-store", "main.scm"]) "42\n"
        val () = Scenarios.output (InstallChecks.execute dir "rscheme-r6rs" work ""
          [prefix ^ "/bin/rscheme", "--language=r6rs", "--no-store", "-e", "#!r6rs (import (rnrs base) (rnrs io simple)) (write (+ 40 2)) (newline)"]) "42\n"
        val () = Scenarios.output (InstallChecks.execute dir "rscheme-srfi" work ""
          [prefix ^ "/bin/rscheme", "--language=r7rs-small", "--ext=srfi", "--no-store", "-e", "(import (scheme base) (srfi 1)) (fold + 0 (iota 5))"]) "10\n"
        val () = write (prefix ^ "/bin/unrelated", "keep\n")
        val () = Scenarios.success (InstallChecks.execute dir "uninstall" root "" ["sh", script, "--prefix", prefix, "--uninstall"])
        val () = need (not (exists (prefix ^ "/bin/rscheme")) andalso not (exists (prefix ^ "/lib/rscheme"))
                       andalso not (exists (prefix ^ "/lib/rune"))
                       andalso read (prefix ^ "/bin/unrelated") = "keep\n",
                       "rscheme uninstall retained owned files or removed unrelated files")
    in say "PASS distribution/rscheme-install-run-uninstall\n" end
  fun rlispArchives () =
    let val dir = directory () ^ "/rlisp"
        val () = InstallChecks.openTree dir
        val () = rmTree dir
        val () = mkdirs dir
        val share = dir ^ "/share"
        val () = List.app (fn (path, text) => put share path text)
          [("ansi/boot.lisp", "(in-package :cl)\n"),
           ("ext/mop.lisp", "(defpackage :mop)\n"),
           ("ansi/.rlisp/stale/entry", "stale\n"),
           ("ansi/.cm/boot.sml", "cm\n"),
           ("ansi/stray.rbc", "bytecode\n")]
        val sup = dir ^ "/support"
        val () = List.app (fn (path, text) => put sup path text)
          [("registers/units", "/tmp/build/u1.rbu\n"), ("registers/u1.rbu", "unit-reg\n"),
           ("stack/units", "/tmp/build/u1.rbu\n"), ("stack/u1.rbu", "unit-stk\n"),
           (".done", ""), ("registers/u1.tmp-x", "half\n")]
        val evl = dir ^ "/eval-support"
        val () = List.app (fn (path, text) => put evl path text)
          [("registers/units", "e1.rbu\n"), ("registers/e1.rbu", "eval-reg\n"),
           ("stack/units", "e1.rbu\n"), ("stack/e1.rbu", "eval-stk\n"),
           (".done", ""), ("registers/e1.tmp-x", "half\n")]
        val std = dir ^ "/stdlib"
        val () = List.app (fn (path, text) => put std path text)
          [("stdlib.manifest", "ansi/boot.lisp\n"),
           ("ifaces/ansi_boot.cli", "iface\n"),
           ("registers/units", "ansi_boot.rbu\n"), ("registers/ansi_boot.rbu", "std-reg\n"), ("registers/base.rbl", "link-reg\n"),
           ("stack/units", "ansi_boot.rbu\n"), ("stack/ansi_boot.rbu", "std-stk\n"), ("stack/base.rbl", "link-stk\n"),
           (".done", ""), ("registers/ansi_boot.tmp-x", "half\n")]
        val snap = dir ^ "/snap"
        val () = List.app (fn (path, text) => put snap path text)
          [("c1/k1/e1", "unit1\n"), ("c1/units/about", "tool rlisp\n"),
           ("memo/units/trimmed", "memo\n"), ("steps/pre-1", "step\n"), ("c1/k1/e2.tmp-x", "half\n")]
        val (linux, windows) = maps false
        fun runPack label extra =
          InstallChecks.execute dir label root ""
            ([fromRoot "bin/rune-build", "make-dist", "--version", "rlisp1", "--out", dir ^ "/archives",
              "--lib", directory () ^ "/lib", "--license", fromRoot "LICENSE",
              "--compiler", directory () ^ "/rune.rbc", "--repl", directory () ^ "/rune-repl.img", "--fixture"]
             @ List.concat (List.map (fn (arch, file) => ["--linux", arch ^ "=" ^ file]) linux)
             @ List.concat (List.map (fn (arch, file) => ["--windows", arch ^ "=" ^ file]) windows)
             @ extra)
        val noShare = runPack "no-share" ["--rlisp", directory () ^ "/rune.rbc"]
        val () = need (#status noShare <> 0 andalso String.isSubstring "--rlisp-share" (#errors noShare),
                       "packaged --rlisp without --rlisp-share")
        val noRlisp = runPack "no-rlisp" ["--rlisp-share", share]
        val () = need (#status noRlisp <> 0 andalso String.isSubstring "--rlisp" (#errors noRlisp),
                       "packaged --rlisp-share without --rlisp")
        val () = put dir "empty-share/ansi/README.md" "no boot.lisp\n"
        val noBase = runPack "no-base" ["--rlisp", directory () ^ "/rune.rbc", "--rlisp-share", dir ^ "/empty-share"]
        val () = need (#status noBase <> 0 andalso String.isSubstring "boot.lisp" (#errors noBase),
                       "packaged --rlisp-share without boot.lisp")
        val () = Scenarios.success (runPack "pack-fixture"
          ["--rlisp", directory () ^ "/rune.rbc", "--rlisp-share", share,
           "--rlisp-support", sup, "--rlisp-eval-support", evl, "--rlisp-stdlib", std, "--rlisp-snapshot", snap])
        val tarfile = dir ^ "/archives/rune-rlisp1-linux.tar.gz"
        val tar = ArchiveCheck.tar (ArchiveCheck.decode dir "rlisp.tar" ["gzip", "-dc", tarfile])
        val top = "rune-rlisp1-linux/"
        val rlMembers = List.map (fn m : ArchiveCheck.member => String.extract (#name m, size top, NONE))
          (List.filter (fn m : ArchiveCheck.member => String.isPrefix (top ^ "lib/rlisp/") (#name m)) tar)
        val () = ArchiveCheck.memberNames
          ["lib/rlisp/ansi/boot.lisp", "lib/rlisp/ext/mop.lisp",
           "lib/rlisp/rlisp.eval.layer/registers/e1.rbu", "lib/rlisp/rlisp.eval.layer/registers/units",
           "lib/rlisp/rlisp.eval.layer/stack/e1.rbu", "lib/rlisp/rlisp.eval.layer/stack/units",
           "lib/rlisp/rlisp.layer/c1/k1/e1", "lib/rlisp/rlisp.layer/c1/units/about",
           "lib/rlisp/rlisp.rbc",
           "lib/rlisp/rlisp.stdlib.layer/ifaces/ansi_boot.cli",
           "lib/rlisp/rlisp.stdlib.layer/registers/ansi_boot.rbu", "lib/rlisp/rlisp.stdlib.layer/registers/base.rbl", "lib/rlisp/rlisp.stdlib.layer/registers/units",
           "lib/rlisp/rlisp.stdlib.layer/stack/ansi_boot.rbu", "lib/rlisp/rlisp.stdlib.layer/stack/base.rbl", "lib/rlisp/rlisp.stdlib.layer/stack/units",
           "lib/rlisp/rlisp.stdlib.layer/stdlib.manifest",
           "lib/rlisp/rlisp.support.layer/registers/u1.rbu", "lib/rlisp/rlisp.support.layer/registers/units",
           "lib/rlisp/rlisp.support.layer/stack/u1.rbu", "lib/rlisp/rlisp.support.layer/stack/units"] rlMembers
        val () = need (List.all (fn m : ArchiveCheck.member =>
          (not (String.isPrefix (top ^ "lib/rlisp/rlisp.layer/") (#name m))
           andalso not (String.isPrefix (top ^ "lib/rlisp/rlisp.support.layer/") (#name m))
           andalso not (String.isPrefix (top ^ "lib/rlisp/rlisp.eval.layer/") (#name m))
           andalso not (String.isPrefix (top ^ "lib/rlisp/rlisp.stdlib.layer/") (#name m)))
          orelse #mode m = 292) tar,
          "rlisp layers in Linux tar are not read-only")
        val zipfile = dir ^ "/archives/rune-rlisp1-windows.zip"
        val zipped = ArchiveCheck.zip (ArchiveCheck.binary zipfile)
        val wtop = "rune-rlisp1-windows/"
        val wrl = List.map (fn m : ArchiveCheck.zipped => String.extract (#name m, size wtop, NONE))
          (List.filter (fn m : ArchiveCheck.zipped =>
            String.isPrefix (wtop ^ "lib/rlisp/") (#name m) orelse #name m = wtop ^ "wrappers/rlisp.cmd") zipped)
        val () = ArchiveCheck.memberNames
          ["lib/rlisp/ansi/boot.lisp", "lib/rlisp/ext/mop.lisp",
           "lib/rlisp/rlisp.eval.layer/registers/e1.rbu", "lib/rlisp/rlisp.eval.layer/registers/units",
           "lib/rlisp/rlisp.eval.layer/stack/e1.rbu", "lib/rlisp/rlisp.eval.layer/stack/units",
           "lib/rlisp/rlisp.layer/c1/k1/e1", "lib/rlisp/rlisp.layer/c1/units/about",
           "lib/rlisp/rlisp.rbc",
           "lib/rlisp/rlisp.stdlib.layer/ifaces/ansi_boot.cli",
           "lib/rlisp/rlisp.stdlib.layer/registers/ansi_boot.rbu", "lib/rlisp/rlisp.stdlib.layer/registers/base.rbl", "lib/rlisp/rlisp.stdlib.layer/registers/units",
           "lib/rlisp/rlisp.stdlib.layer/stack/ansi_boot.rbu", "lib/rlisp/rlisp.stdlib.layer/stack/base.rbl", "lib/rlisp/rlisp.stdlib.layer/stack/units",
           "lib/rlisp/rlisp.stdlib.layer/stdlib.manifest",
           "lib/rlisp/rlisp.support.layer/registers/u1.rbu", "lib/rlisp/rlisp.support.layer/registers/units",
           "lib/rlisp/rlisp.support.layer/stack/u1.rbu", "lib/rlisp/rlisp.support.layer/stack/units",
           "wrappers/rlisp.cmd"] wrl
        val unitsData = ArchiveCheck.decode dir "rlisp-units" ["unzip", "-p", zipfile, wtop ^ "lib/rlisp/rlisp.support.layer/registers/units"]
        val () = need (unitsData = "u1.rbu\n", "rlisp support layer units manifest retained build-tree path")
        val cmdData = ArchiveCheck.decode dir "rlisp-cmd" ["unzip", "-p", zipfile, wtop ^ "wrappers/rlisp.cmd"]
        val () = need (List.all (fn text => String.isSubstring text cmdData)
                         ["\r\n", "\"L=%~dp0..\\lib\\rlisp\"", "runevm.exe\" --heap-size 67108864 \"%L%\\rlisp.rbc\"", "%L%\\rlisp.support.layer",
                          "%L%\\rlisp.eval.layer", "%L%\\rlisp.stdlib.layer", "%L%\\rlisp.layer"],
                       "Windows rlisp.cmd is missing CRLF or launcher commands")
        (* real end-to-end check: pack real rlisp, share/rlisp, support/eval/stdlib/snapshot layers and bin/runevm *)
        val () = need (exists (fromRoot "bin/rlisp.rbc")
                       andalso isDir (fromRoot "bin/rlisp.support.layer")
                       andalso isDir (fromRoot "bin/rlisp.eval.layer")
                       andalso isDir (fromRoot "bin/rlisp.stdlib.layer")
                       andalso isDir (fromRoot "bin/rlisp.layer"),
                       "no built rlisp or layers to ship (make rlisp)")
        val result = InstallChecks.execute dir "pack-real" root ""
          ([fromRoot "bin/rune-build", "make-dist", "--version", "rlisp2", "--out", dir ^ "/real",
            "--lib", directory () ^ "/lib", "--license", fromRoot "LICENSE",
            "--compiler", directory () ^ "/rune.rbc", "--repl", directory () ^ "/rune-repl.img",
            "--rlisp", fromRoot "bin/rlisp.rbc", "--rlisp-share", fromRoot "share/rlisp",
            "--rlisp-support", fromRoot "bin/rlisp.support.layer",
            "--rlisp-eval-support", fromRoot "bin/rlisp.eval.layer",
            "--rlisp-stdlib", fromRoot "bin/rlisp.stdlib.layer",
            "--rlisp-snapshot", fromRoot "bin/rlisp.layer",
            "--fixture"]
           @ List.concat (List.map (fn (arch, file) => ["--linux", arch ^ "=" ^ (if arch = "x86_64" then fromRoot "bin/runevm" else file)]) linux)
           @ List.concat (List.map (fn (arch, file) => ["--windows", arch ^ "=" ^ file]) windows))
        val () = Scenarios.success result
        val tree = dir ^ "/tree"
        val () = mkdirs tree
        val () = Scenarios.success (InstallChecks.execute dir "extract" root "" ["tar", "-xzf", dir ^ "/real/rune-rlisp2-linux.tar.gz", "-C", tree])
        val prefix = dir ^ "/RLisp relocated prefix"
        val script = tree ^ "/rune-rlisp2-linux/install.sh"
        val () = Scenarios.success (InstallChecks.execute dir "install" root "" ["sh", script, "--prefix", prefix, "--arch", "x86_64"])
        val wrapper = read (prefix ^ "/bin/rlisp")
        val () = need (String.isSubstring "/lib/rlisp" wrapper andalso not (String.isSubstring root wrapper),
                       "rlisp launcher is not relocatable")
        fun filesOf d = if isDir d then List.concat (List.map (fn n => filesOf (d ^ "/" ^ n)) (entries d)) else [d]
        val layer = prefix ^ "/lib/rlisp/rlisp.layer"
        val shipped = filesOf layer
        val () = need (not (List.null shipped) andalso List.all (fn f => not (OS.FileSys.access (f, [OS.FileSys.A_WRITE]))) shipped,
                       "installed rlisp.layer is missing or not read-only")
        val stdlibLayer = prefix ^ "/lib/rlisp/rlisp.stdlib.layer"
        val shippedStdlib = filesOf stdlibLayer
        val () = need (not (List.null shippedStdlib) andalso List.all (fn f => not (OS.FileSys.access (f, [OS.FileSys.A_WRITE]))) shippedStdlib,
                       "installed rlisp.stdlib.layer is missing or not read-only")
        val work = dir ^ "/work"
        val () = put work "main.lisp" "(format t \"~D~%\" (+ 20 22))\n"
        val () = Scenarios.success (InstallChecks.execute dir "rlisp-version" work "" [prefix ^ "/bin/rlisp", "--version"])
        val compiled = InstallChecks.execute dir "rlisp-compile" work ""
          [prefix ^ "/bin/rlisp", "--show-units", "--store", dir ^ "/own-store", "main.lisp", "-o", "main.rbc"]
        val () = Scenarios.success compiled
        val () = need (filesOf layer = shipped, "installed rlisp wrote into read-only rlisp.layer")
        val () = Scenarios.output (InstallChecks.execute dir "rlisp-run" work "" [prefix ^ "/bin/runevm", "main.rbc"]) "42\n"
        val () = Scenarios.output (InstallChecks.execute dir "rlisp-interp" work ""
          [prefix ^ "/bin/rlisp", "--store", dir ^ "/own-store", "main.lisp"]) "42\n"
        val () = Scenarios.output (InstallChecks.execute dir "rlisp-ext" work ""
          [prefix ^ "/bin/rlisp", "--ext=mop", "--no-store", "-e", "(class-name (find-class 'standard-class))"]) "STANDARD-CLASS\n"
        val () = write (prefix ^ "/bin/unrelated", "keep\n")
        val () = Scenarios.success (InstallChecks.execute dir "uninstall" root "" ["sh", script, "--prefix", prefix, "--uninstall"])
        val () = need (not (exists (prefix ^ "/bin/rlisp")) andalso not (exists (prefix ^ "/lib/rlisp"))
                       andalso not (exists (prefix ^ "/lib/rune"))
                       andalso read (prefix ^ "/bin/unrelated") = "keep\n",
                       "rlisp uninstall retained owned files or removed unrelated files")
    in say "PASS distribution/rlisp-install-run-uninstall\n" end
  fun archives () =
    let val dir = directory ()
        val (linux, windows) = maps false
        val () = Scenarios.success (packWith (natives () @ licenses ()) "fixture-pack" true "test1" (dir ^ "/lib") linux windows)
        val tarfile = dir ^ "/archives/rune-test1-linux.tar.gz"
        val zipfile = dir ^ "/archives/rune-test1-windows.zip"
        val () = need (exists tarfile andalso exists zipfile, "distribution archive names differ")
        val raw = ArchiveCheck.decode dir "uncompressed.tar" ["gzip", "-dc", tarfile]
        val tar = ArchiveCheck.tar raw
        val top = "rune-test1-linux/"
        val expected = sort (List.map (fn name => top ^ name)
                 ("install.sh" :: licenseNotice :: libraryMembers @ List.map #1 (nativeMembers @ licenseMembers) @ List.map (fn arch => "runtime/" ^ arch ^ "/runevm") linuxArchitectures))
        val () = ArchiveCheck.memberNames expected (List.map (fn m : ArchiveCheck.member => #name m) tar)
        fun rejects name f = need (((f (); false) handle ArchiveCheck.Invalid _ => true), "archive checker accepted planted " ^ name)
        val first = 512 + ((size (#data (hd tar)) + 511) div 512) * 512
        val missing = ArchiveCheck.tar (String.extract (raw, first, NONE))
        val () = rejects "missing member" (fn () => ArchiveCheck.memberNames expected (List.map (fn m : ArchiveCheck.member => #name m) missing))
        val duplicated = ArchiveCheck.tar (String.substring (raw, 0, first) ^ raw)
        val () = rejects "duplicate member" (fn () => ArchiveCheck.memberNames expected (List.map (fn m : ArchiveCheck.member => #name m) duplicated))
        val corrupt = "X" ^ String.extract (raw, 1, NONE)
        val () = rejects "tar checksum" (fn () => ignore (ArchiveCheck.tar corrupt))
        val () = List.app (fn m : ArchiveCheck.member =>
          let val name = String.extract (#name m, size top, NONE)
              val executable = name = "install.sh" orelse String.isPrefix "runtime/" name
          in need (#mode m = (if executable then 493 else 420) andalso #uid m = 0 andalso #gid m = 0 andalso #mtime m = 0,
                   "noncanonical tar metadata: " ^ name);
             if String.isSuffix ".sh" name orelse String.isSuffix ".sml" name orelse name = "VERSION"
             then need (not (String.isSubstring "\r" (#data m)), "CR in Unix archive text: " ^ name) else ();
             case List.find (fn (member, _) => member = name) nativeMembers of
               SOME (_, from) => need (#data m = read (dir ^ "/native/" ^ from), "wrong bytes of a native runtime: " ^ name)
             | NONE => ();
             case List.find (fn (member, _) => member = name) licenseMembers of
               SOME (_, from) => need (#data m = read (dir ^ "/" ^ from), "wrong bytes of GMP's licence: " ^ name)
             | NONE => () end) tar
        val entries = ArchiveCheck.zip (ArchiveCheck.binary zipfile)
        val top = "rune-test1-windows/"
        val expected = sort (List.map (fn name => top ^ name)
           (libraryMembers @ List.map #1 (nativeMembers @ licenseMembers) @ [licenseNotice, "install.bat", "uninstall.bat", "register.ps1", "share/rune.ico", "wrappers/rune.cmd", "wrappers/rune-repl.cmd"]
            @ List.map (fn arch => "runtime/" ^ arch ^ "/runevm.exe") windowsArchitectures))
        val () = ArchiveCheck.memberNames expected (List.map (fn m : ArchiveCheck.zipped => #name m) entries)
        fun crlf text =
          let fun loop i = i = size text orelse
                  ((String.sub (text, i) <> #"\n" orelse (i > 0 andalso String.sub (text, i - 1) = #"\r")) andalso loop (i + 1))
          in String.isSubstring "\r\n" text andalso loop 0 end
        val () = List.app (fn (i, m : ArchiveCheck.zipped) =>
          let val name = String.extract (#name m, size top, NONE)
              val data = ArchiveCheck.decode dir ("zip-member-" ^ Int.toString i) ["unzip", "-p", zipfile, #name m]
              val () = need (IntInf.fromInt (size data) = #size m, "zip member length differs")
          in if String.isSuffix ".bat" name orelse String.isSuffix ".cmd" name then need (crlf data, "batch file is not CRLF: " ^ name)
             else if String.isPrefix "runtime/" name then need (String.isPrefix "exe-" data, "wrong Windows runtime bytes")
             else if name = "share/rune.ico" then need (String.isPrefix "\000\000\001\000" data, "invalid Windows icon") else () end)
                       (ListPair.zip (List.tabulate (length entries, fn i => i), entries))
    in say "PASS distribution/archive-metadata\n" end
  (* The frozen layer of the store, shipped (docs/units.md, The store; the
     build-system roadmap's M7). With --cache, an archive holds each
     configuration's files under lib/rune/cache, read-only in the tar, and
     neither the store's memos nor make's mark; without it, none, whatever
     --lib holds. Then a real one: the compiler and the store make
     basis-cache made, packed and installed, compile a program in units for
     the first time, through a store of its own that is empty, and build no
     unit of the Basis Library, each taken from the layer the archive
     brought, which the compile does not write *)
  fun frozen () =
    let val dir = directory () ^ "/frozen"
        val () = InstallChecks.openTree dir
        val () = rmTree dir
        val () = mkdirs dir
        val store = dir ^ "/store"
        val () = List.app (fn (path, text) => put store path text)
          [("c1/k1/e1", "entry\n"), ("c1/units/about", "identity x\n"), ("c2/k2/e2", "another\n"), ("made", ""),
           ("memo/units/copy-1", "a copy\n"), ("steps/pre-1", "a step's\n"), ("c1/k1/e3.tmp-x", "half\n")]
        val (linux, windows) = maps false
        val result = InstallChecks.execute dir "pack" root ""
          ([fromRoot "bin/rune-build", "make-dist", "--version", "frozen1", "--out", dir ^ "/archives", "--lib", directory () ^ "/lib",
            "--license", fromRoot "LICENSE", "--compiler", directory () ^ "/rune.rbc", "--repl", directory () ^ "/rune-repl.img",
            "--cache", store, "--fixture"]
           @ List.concat (List.map (fn (arch, file) => ["--linux", arch ^ "=" ^ file]) linux)
           @ List.concat (List.map (fn (arch, file) => ["--windows", arch ^ "=" ^ file]) windows))
        val () = Scenarios.success result
        val tar = ArchiveCheck.tar (ArchiveCheck.decode dir "frozen.tar" ["gzip", "-dc", dir ^ "/archives/rune-frozen1-linux.tar.gz"])
        val top = "rune-frozen1-linux/lib/rune/cache/"
        val cached = List.filter (fn m : ArchiveCheck.member => String.isPrefix top (#name m)) tar
        val () = need (List.map (fn m : ArchiveCheck.member => String.extract (#name m, size top, NONE)) cached
                       = ["c1/k1/e1", "c1/units/about", "c2/k2/e2"], "the archive's frozen layer is not the store's configurations")
        val () = need (List.all (fn m : ArchiveCheck.member => #mode m = 292) cached, "the archive's frozen layer is not read-only")
        val zipped = ArchiveCheck.zip (ArchiveCheck.binary (dir ^ "/archives/rune-frozen1-windows.zip"))
        val () = need (List.length (List.filter (fn m : ArchiveCheck.zipped => String.isPrefix "rune-frozen1-windows/lib/rune/cache/" (#name m))
                                                zipped) = 3, "the Windows archive's frozen layer")
        (* a real one, of the Basis Library alone, which is what the program needs *)
        val () = need (exists (fromRoot "lib/cache/made"), "no frozen layer to ship (make basis-cache)")
        fun copyDir (from, to) =
          if isDir from then (mkdirs to; List.app (fn n => copyDir (from ^ "/" ^ n, to ^ "/" ^ n)) (entries from))
          else write (to, read from)
        val () = copyDir (fromRoot "lib/basis", dir ^ "/real-lib/basis")
        val result = InstallChecks.execute dir "pack-real" root ""
          ([fromRoot "bin/rune-build", "make-dist", "--version", "frozen2", "--out", dir ^ "/real", "--lib", dir ^ "/real-lib",
            "--license", fromRoot "LICENSE", "--compiler", fromRoot "bin/rune.rbc", "--repl", directory () ^ "/rune-repl.img",
            "--cache", fromRoot "lib/cache", "--fixture"]
           @ List.concat (List.map (fn (arch, file) => ["--linux", arch ^ "=" ^ (if arch = "x86_64" then fromRoot "bin/runevm" else file)])
                                   linux)
           @ List.concat (List.map (fn (arch, file) => ["--windows", arch ^ "=" ^ file]) windows))
        val () = Scenarios.success result
        val tree = dir ^ "/tree"
        val () = mkdirs tree
        val () = Scenarios.success (InstallChecks.execute dir "extract" root ""
                                     ["tar", "-xzf", dir ^ "/real/rune-frozen2-linux.tar.gz", "-C", tree])
        val prefix = dir ^ "/prefix"
        val () = Scenarios.success (InstallChecks.execute dir "install" root ""
                                     ["sh", tree ^ "/rune-frozen2-linux/install.sh", "--prefix", prefix, "--arch", "x86_64"])
        val layer = prefix ^ "/lib/rune/cache"
        fun files d = if isDir d then List.concat (List.map (fn n => files (d ^ "/" ^ n)) (entries d)) else [d]
        val shipped = files layer
        val () = need (not (List.null shipped) andalso List.all (fn f => not (OS.FileSys.access (f, [OS.FileSys.A_WRITE]))) shipped,
                       "the installed frozen layer is missing or not read-only")
        val work = dir ^ "/work"
        val () = put work "hello.sml" "val () = print \"Hello from a first compile\\n\"\n"
        val compiled = InstallChecks.execute dir "first-compile" work ""
          [prefix ^ "/bin/rune", "--units", "--explain-rebuild", "--cache-dir", dir ^ "/own-store", "hello.sml", "-o", "hello.rbc"]
        val () = Scenarios.success compiled
        val said = String.tokens (fn c => c = #"\n") (#errors compiled)
        val built = List.filter (String.isPrefix "rune: compiled ") said
        val taken = List.filter (String.isPrefix "rune: from the cache ") said
        val () = need (built = ["rune: compiled hello.sml: no entry"],
                       "a dist's first compile in units built more than its program: " ^ String.concatWith "; " built)
        val () = need (List.length taken >= 1, "a dist's first compile took nothing from the frozen layer")
        val () = need (files layer = shipped, "a compile wrote into the frozen layer")
        val ran = InstallChecks.execute dir "run" work "" [prefix ^ "/bin/runevm", "hello.rbc"]
        val () = Scenarios.output ran "Hello from a first compile\n"
        val () = Scenarios.success (InstallChecks.execute dir "uninstall" root ""
                                     ["sh", tree ^ "/rune-frozen2-linux/install.sh", "--prefix", prefix, "--uninstall"])
        val () = need (not (exists prefix), "the uninstall left the frozen layer")
    in say "PASS distribution/frozen-layer\n" end
  (* An executable made from an unpacked release (rune --native;
     docs/building.md, Distribution), and run: the compiler, the Basis Library
     and the runtimes that are built, packed, installed, and moved, so that
     nothing of the place it was installed in is found by its old name; with
     no other program in reach than the ones the wrapper runs, so that no
     compiler, assembler or linker helps. For Linux on x86-64, where it is
     run, and for each other target whose runtime this tree has built, of
     which the kind of file is looked at (they are run by exe-aarch64/* and,
     from a release installed on Windows, by dist/windows-native). A target
     whose runtime the release lacks is refused by the name of what is
     missing. *)
  fun packRelease dir version runtimes (vm, exe) =
    let val (linux, windows) = maps false
        fun copyDir (from, to) =
          if isDir from then (mkdirs to; List.app (fn n => copyDir (from ^ "/" ^ n, to ^ "/" ^ n)) (entries from))
          else write (to, read from)
        val () = InstallChecks.openTree dir
        val () = rmTree dir
        val () = mkdirs dir
        val () = copyDir (fromRoot "lib/basis", dir ^ "/real-lib/basis")
        fun real (map, option, file) = List.concat (List.map (fn (arch, other) =>
              [option, arch ^ "=" ^ (if arch = "x86_64" then getOpt (Option.map fromRoot file, other) else other)]) map)
    in Scenarios.success (InstallChecks.execute dir "pack-real" root ""
         ([fromRoot "bin/rune-build", "make-dist", "--version", version, "--out", dir ^ "/real", "--lib", dir ^ "/real-lib",
           "--license", fromRoot "LICENSE", "--compiler", fromRoot "bin/rune.rbc", "--repl", directory () ^ "/rune-repl.img", "--fixture"]
          @ List.concat (List.map (fn (target, at) => ["--native", target ^ "=" ^ fromRoot at]) runtimes)
          @ real (linux, "--linux", vm) @ real (windows, "--windows", exe))) end
  val hello = "val () = print (\"Hello from a release: \" ^ IntInf.toString (IntInf.pow (3, 100)) ^ \"\\n\")\n"
  val helloOutput = "Hello from a release: 515377520732011331036461129765621272702107522001\n"
  fun native () =
    let val dir = directory () ^ "/native-release"
        val built = List.filter (fn (_, at) => exists (fromRoot (at ^ "/native-link.txt")))
                                [("x86_64-linux", "build"), ("x86_64-windows", "build/x86_64-windows"), ("aarch64-linux", "build/aarch64-linux")]
        fun has target = List.exists (fn (t, _) => t = target) built
        val () = need (has "x86_64-linux", "no runtime of rune --native to ship (make native-runtime)")
        val () = packRelease dir "native1" built (SOME "bin/runevm", NONE)
        val tree = dir ^ "/tree"
        val () = mkdirs tree
        val () = Scenarios.success (InstallChecks.execute dir "extract" root "" ["tar", "-xzf", dir ^ "/real/rune-native1-linux.tar.gz", "-C", tree])
        val () = Scenarios.success (InstallChecks.execute dir "install" root ""
                   ["sh", tree ^ "/rune-native1-linux/install.sh", "--prefix", dir ^ "/first prefix", "--arch", "x86_64"])
        val prefix = dir ^ "/moved prefix"
        val () = OS.FileSys.rename {old = dir ^ "/first prefix", new = prefix}
        val () = rmTree tree
        val work = dir ^ "/work"
        val () = put work "hello.sml" hello
        (* the executables it makes start where its VM does: on glibc 2.34
           (runtime/sys/glibc_floor.h), whatever it was built on *)
        val table = read (prefix ^ "/lib/rune/runtime/native-link.txt")
        val () = List.app (fn line => case String.tokens Char.isSpace line of
            [_, symbol, _, version] =>
              (case List.map Int.fromString (String.tokens (fn c => c = #".") (if String.isPrefix "GLIBC_" version then String.extract (version, 6, NONE) else "")) of
                 SOME major :: SOME minor :: _ => need (major < 2 orelse (major = 2 andalso minor <= 34), "an executable would need " ^ symbol ^ "@" ^ version)
               | _ => ())
          | _ => ()) (String.fields (fn c => c = #"\n") table)
        (* what the wrapper's shell asks for, and nothing else *)
        val tools = dir ^ "/tools"
        val () = mkdirs tools
        val () = Scenarios.success (InstallChecks.execute dir "tools" root "" ["sh", "-c", "ln -s \"$(command -v dirname)\" \"$1/dirname\"", "sh", tools])
        fun make label args = InstallChecks.execute dir label work ""
              (["/usr/bin/env", "PATH=" ^ tools, "/bin/sh", prefix ^ "/bin/rune"] @ args)
        val () = Scenarios.success (make "make-linux" ["--native", "hello.sml", "-o", "hello"])
        val () = OS.FileSys.rename {old = prefix, new = dir ^ "/away"}
        val () = Scenarios.output (InstallChecks.execute dir "run-linux" work "" [work ^ "/hello"]) helloOutput
        val () = OS.FileSys.rename {old = dir ^ "/away", new = prefix}
        fun other (target, file, kind) =
          let val result = make ("make-" ^ target) ["--native=" ^ target, "hello.sml", "-o", file]
          in if has target then (Scenarios.success result; need (kind (read (work ^ "/" ^ file)), "not an executable of " ^ target))
             else need (#status result <> 0 andalso String.isSubstring ("/lib/rune/runtime/" ^ target) (#errors result),
                        "a release without the runtime of " ^ target ^ " does not name it: " ^ #errors result) end
        val () = other ("x86_64-windows", "hello.exe", fn s => String.isPrefix "MZ" s)
        val () = other ("aarch64-linux", "hello-arm", fn s => String.isPrefix "\127ELF" s andalso String.sub (s, 18) = #"\183")
    in say ("PASS distribution/native-executable: " ^ String.concatWith ", " (List.map #1 built) ^ "\n") end
  (* the same on Windows, where the release is installed by install.bat and
     its rune.cmd makes the executable of the machine it runs on; and what
     the wrappers of the other front ends give theirs, with a program in the
     place of each that prints it *)
  fun windowsNative () =
    let val dir = directory () ^ "/native-windows"
        val () = packRelease dir "native2" [("x86_64-windows", "build/x86_64-windows")] (NONE, SOME "bin/runevm.exe")
        val stage = WindowsDir.directory () ^ "/dist-native-" ^ SysWord.toString (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
        val () = need (not (exists stage), "Windows staging path already exists")
        val () = mkdirs (stage ^ "/work")
        val () = Scenarios.success (InstallChecks.execute dir "extract" root "" ["unzip", "-q", dir ^ "/real/rune-native2-windows.zip", "-d", stage])
        val () = Scenarios.success (InstallChecks.execute dir "install" stage ""
              ["cmd.exe", "/c", "set RUNE_INSTALL_PAUSE=1&& call rune-native2-windows\\install.bat --prefix prefix --arch x86_64 --no-register"])
        val () = put stage "work/hello.sml" hello
        val () = Scenarios.success (InstallChecks.execute dir "make" (stage ^ "/work") ""
              ["cmd.exe", "/c", "call ..\\prefix\\bin\\rune.cmd --native hello.sml -o hello.exe"])
        val () = put stage "work/words.sml" "val () = List.app (fn a => print (a ^ \"\\n\")) (CommandLine.arguments ())\n"
        val () = Scenarios.success (InstallChecks.execute dir "words" (stage ^ "/work") ""
              ["cmd.exe", "/c", "call ..\\prefix\\bin\\rune.cmd words.sml -o words.rbc"])
        val () = List.app (fn name =>
          let val lib = stage ^ "/prefix/lib/" ^ name
              val cmd = stage ^ "/prefix/bin/" ^ name ^ ".cmd"
              val () = mkdirs lib
              val () = write (lib ^ "/" ^ name ^ ".rbc", read (stage ^ "/work/words.rbc"))
              val () = write (cmd, String.translate (fn #"\n" => "\r\n" | c => str c) (read (fromRoot ("scripts/dist-" ^ name ^ ".cmd"))))
              val given = InstallChecks.execute dir ("wrapper-" ^ name) (stage ^ "/work") ""
                    ["cmd.exe", "/c", "call ..\\prefix\\bin\\" ^ name ^ ".cmd --native hello -o out"]
              val () = Scenarios.success given
              val words = String.tokens (fn c => c = #"\n" orelse c = #"\r") (#output given)
              fun named option at = (case List.drop (words, at) of w :: dir :: _ => w = option andalso String.isSuffix (if at = 0 then "\\lib\\" ^ name else "\\lib\\rune\\runtime") dir
                                                                 | _ => false) handle Subscript => false
              val () = need (named "--share" 0 andalso named "--runtime" 2 andalso List.drop (words, 4) = ["--native", "hello", "-o", "out"],
                             name ^ ".cmd gives " ^ String.concatWith " " words)
              val () = OS.FileSys.remove cmd
          in rmTree lib end) ["rhc", "rprolog", "rscheme", "rlisp"]
        val () = Scenarios.success (InstallChecks.execute dir "uninstall" (stage ^ "/prefix") "" ["cmd.exe", "/c", "uninstall.bat"])
        val ran = InstallChecks.execute dir "run" (stage ^ "/work") "" [stage ^ "/work/hello.exe"]
        val () = Scenarios.success ran
        val () = need (Hosts.trim (#output ran) = Hosts.trim helloOutput, "the executable of an installed release on Windows said " ^ #output ran)
        val () = need (not (exists (stage ^ "/prefix")), "Windows uninstall left the runtime of rune --native")
        val () = rmTree stage
    in say "PASS distribution/windows-native-executable\n" end
  fun rejectedMetadata () =
    let val dir = directory ()
        val (linux, windows) = maps false
        val missing = pack "no-library" true "test1" (dir ^ "/nolibrary/lib") linux windows
        val () = need (#status missing <> 0 andalso String.isSubstring "no library.build" (#errors missing), "packaged libraries with no build")
        val version = pack "bad-version" true "../x" (dir ^ "/lib") linux windows
        val () = need (#status version <> 0, "packaged an unsafe version")
        fun rejects label fixture value message =
          let val (linux, windows) = maps (not fixture)
              val result = packWith ["--native", value] label fixture "test1" (dir ^ "/lib") linux windows
          in need (#status result <> 0 andalso String.isSubstring message (#errors result), "accepted or misdiagnosed a native runtime: " ^ label) end
        (* (a real one is an archive, and has GMP in it, as a VM is shipped) *)
        val ar = "!<arch>\nintinf.o __gmpz_mul\n"
        val () = List.app (fn (path, text) => put dir path text)
          [("bad-native/text/librunevm.a", "no archive\n"), ("bad-native/text/native-link.txt", "needed libc.so.6\n"),
           ("bad-native/shared/librunevm.a", ar), ("bad-native/shared/native-link.txt", "needed libgmp.so.10\nfunc __gmpz_mul\n"),
           ("bad-native/none/librunevm.a", "!<arch>\nintinf.o\n"), ("bad-native/none/native-link.txt", "needed libc.so.6\n"),
           ("good-native/librunevm.a", ar), ("good-native/native-link.txt", "needed libc.so.6\n")]
    in rejects "native-target" true ("x86_64-macos=" ^ dir ^ "/native/x86_64-linux") "not of x86_64-macos";
       rejects "native-table" true ("aarch64-linux=" ^ dir ^ "/native/tableless") "native-link.txt (make native-runtime-dist)";
       rejects "native-text" false ("x86_64-linux=" ^ dir ^ "/bad-native/text") "is not an archive";
       rejects "native-shared-gmp" false ("x86_64-linux=" ^ dir ^ "/bad-native/shared") "has no GMP linked in";
       rejects "native-no-gmp" false ("x86_64-linux=" ^ dir ^ "/bad-native/none") "has no GMP linked in";
       let val (linux, windows) = maps true
       in Scenarios.success (packWith ["--native", "x86_64-linux=" ^ dir ^ "/good-native"] "native-good" false "test1" (dir ^ "/lib") linux windows) end;
       (* GMP goes in no archive without its licence *)
       List.app (fn (label, texts, message) =>
                   let val (linux, windows) = maps true
                       val result = packWith ["--gmp-license", texts] label false "test1" (dir ^ "/lib") linux windows
                   in need (#status result <> 0 andalso String.isSubstring message (#errors result), "packaged GMP without its licence: " ^ label) end)
                [("license-missing", "", "the archives have GMP in them"), ("license-none", dir ^ "/lib", "no texts of GMP's licence")];
       say "PASS distribution/rejected-metadata\n" end
  fun binaryHeaders () =
    let val dir = directory ()
        val (linux, windows) = maps true
        val () = Scenarios.success (pack "valid-binaries" false "test1" (dir ^ "/lib") linux windows)
        fun replace key value rows = List.map (fn (name, original) => (name, if key = name then value else original)) rows
        fun rejects (name, system, arch, file, message) =
          let val result = pack ("binary-" ^ name) false "test1" (dir ^ "/lib")
                    (if system = "linux" then replace arch (dir ^ "/" ^ file) linux else linux)
                    (if system = "windows" then replace arch (dir ^ "/" ^ file) windows else windows)
          in need (#status result <> 0 andalso String.isSubstring message (#errors result), "accepted or misdiagnosed binary fixture " ^ name) end
    in List.app rejects
       [("gmp", "linux", "x86_64", "bad-gmp", "libgmp"),
        ("arm-loader", "linux", "aarch64", "bad-arm-loader", "interpreter"),
        ("ppc-loader", "linux", "ppc64", "bad-ppc-loader", "interpreter"),
        ("script", "linux", "x86_64", "script-vm", "script"),
        ("wrong-class", "linux", "i686", "good-x86_64", "not a i686"),
        ("arm-pe", "windows", "x86_64", "bad-arm-pe", "PE machine"),
        ("script-pe", "windows", "i686", "script-vm", "script")];
       say "PASS distribution/binary-headers\n" end
  fun installer () =
    let val dir = directory ()
        val linux = dir ^ "/archives/rune-test1-linux.tar.gz"
        val tree = dir ^ "/tree"
        val () = mkdirs tree
        val () = Scenarios.success (InstallChecks.execute dir "extract" root ""
                                   ["tar", "-xzf", linux, "-C", tree])
        val stage = tree ^ "/rune-test1-linux"
        val script = stage ^ "/install.sh"
        val prefix = dir ^ "/installed"
        fun invoke label environment args =
          let val output = dir ^ "/" ^ label ^ ".out"
              val errors = dir ^ "/" ^ label ^ ".err"
              val status = Children.exec {addressSpace = NONE, cpuTime = SOME 120,
                                          fileSize = SOME (64 * 1024 * 1024), core = SOME 0} environment
                  {cmd = script :: args, dir = SOME root, stdin = "", stdout = output, stderr = errors, timeout = 120}
          in {status = status, output = read output, errors = read errors} : Scenarios.result end
        val (machine, bits) =
          let val machine = #2 (valOf (List.find (fn (name, _) => name = "machine") (Posix.ProcEnv.uname ())))
              val result = InstallChecks.execute dir "user-bits" root "" ["getconf", "LONG_BIT"]
              val () = Scenarios.success result
          in (machine, Hosts.trim (#output result)) end
        val arch = case machine of "x86_64" => if bits = "32" then "i686" else "x86_64"
           | "amd64" => if bits = "32" then "i686" else "x86_64" | "i386" => "i686" | "i686" => "i686"
           | "aarch64" => "aarch64" | "arm64" => "aarch64" | name => name
        val user = invoke "dry-run-user" (setEnv ("RUNE_DIST_EUID", "1000")) ["--dry-run"]
        val () = Scenarios.output user ("prefix=" ^ env ("HOME", "") ^ "/.local\narch=" ^ arch ^ "\n")
        val superuser = invoke "dry-run-root" (setEnv ("RUNE_DIST_EUID", "0")) ["--dry-run"]
        val () = Scenarios.output superuser ("prefix=/usr/local\narch=" ^ arch ^ "\n")
        val unsupported = invoke "ppc64le" (fn e => e) ["--dry-run", "--arch", "ppc64le"]
        val () = need (#status unsupported <> 0 andalso String.isSubstring "ppc64le" (#errors unsupported), "accepted ppc64le runtime")
        val arm = invoke "armv7" (fn e => e) ["--dry-run", "--arch", "armv7l"]
        val () = need (#status arm <> 0, "accepted unsupported armv7 runtime")
        val installed = invoke "install" (fn e => e) ["--prefix", prefix, "--arch", "aarch64"]
        val () = Scenarios.success installed
        val () = need (same (stage ^ "/runtime/aarch64/runevm", prefix ^ "/bin/runevm"), "installed the wrong architecture")
        val () = List.app (fn path => need (same (dir ^ "/lib/" ^ path, prefix ^ "/lib/rune/" ^ path), "installed library differs: " ^ path))
                       ["basis/list.sml", "json/pkg/extra.sml"]
        (* a library's build file is what its index is derived from where it
           is compiled; a store not asked for is not shipped *)
        val () = need (exists (prefix ^ "/lib/rune/basis/library.build") andalso not (exists (prefix ^ "/lib/rune/cache")),
                       "installed no build file of a library, or an unrelated cache")
        val wrapper = read (prefix ^ "/bin/rune")
        val () = need (not (String.isSubstring root wrapper) andalso not (String.isSubstring dir wrapper), "installed wrapper depends on archive/source tree")
        val () = need (String.isSubstring ("note: " ^ prefix ^ "/bin is not on your PATH") (#output installed), "installer omitted the PATH note")
        val expectedRune = "#!/bin/sh\nd=$(dirname \"$0\")\n[ \"$1\" = -i ] && shift && exec \"$d/rune-repl\" \"$@\"\n"
                         ^ "exec \"$d/runevm\" --heap-size 67108864 \"$d/../lib/rune/rune.rbc\" --lib \"$d/../lib/rune\" "
                         ^ "--runtime \"$d/../lib/rune/runtime\" \"$@\"\n"
        val expectedRepl = "#!/bin/sh\nd=$(dirname \"$0\")\nexec \"$d/runevm\" --heap-size 67108864 --restore \"$d/../lib/rune/rune-repl.img\" -- \"$@\"\n"
        val () = need (wrapper = expectedRune andalso read (prefix ^ "/bin/rune-repl") = expectedRepl, "distribution wrapper bytes differ")
        val () = List.app (fn (member, from) => need (same (dir ^ "/native/" ^ from, prefix ^ "/" ^ member), "installed native runtime differs: " ^ member))
                          nativeMembers
        val () = List.app (fn (member, from) => need (same (dir ^ "/" ^ from, prefix ^ "/" ^ member), "installed licence differs: " ^ member)) licenseMembers
        val () = need (String.isSubstring "librunevm.a" (read (prefix ^ "/" ^ licenseNotice)), "the installed notice does not say what has GMP in it")
        val () = Scenarios.success (invoke "reinstall" (fn e => e) ["--prefix", prefix, "--arch", "ppc64"])
        val () = need (same (stage ^ "/runtime/ppc64/runevm", prefix ^ "/bin/runevm"), "reinstall did not replace the runtime")
        val () = Scenarios.success (invoke "uninstall" (fn e => e) ["--prefix", prefix, "--uninstall"])
        val () = need (not (exists prefix), "distribution uninstall left its prefix")
        val again = invoke "uninstall-again" (fn e => e) ["--prefix", prefix, "--uninstall"]
        val () = Scenarios.success again
    in need (String.isSubstring "nothing installed" (#output again), "repeated uninstall was not idempotent");
       say "PASS distribution/installer\n" end
  fun windows () =
    let val dir = directory ()
        val choice = {status=0,output=WindowsDir.directory () ^ "\n",errors=""} : Scenarios.result
        val () = Scenarios.success choice
        val windowsRoot = Hosts.trim (#output choice)
        val () = need (windowsRoot <> "" andalso isDir windowsRoot, "Windows staging directory is unavailable")
        val stage = windowsRoot ^ "/dist-test-" ^ SysWord.toString (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
        val () = need (not (exists stage), "Windows staging path already exists")
        val () = mkdirs stage
        val zip = dir ^ "/archives/rune-test1-windows.zip"
        (* Member validation precedes extraction, including path safety. *)
        val entries = ArchiveCheck.zip (ArchiveCheck.binary zip)
        val () = need (List.all (fn m : ArchiveCheck.zipped =>
                  String.isPrefix "rune-test1-windows/" (#name m)
                  andalso not (String.isSubstring "/../" (#name m))) entries, "unsafe Windows archive member")
        val extracted = InstallChecks.execute dir "windows-extract" root "" ["unzip", "-q", zip, "-d", stage]
        val () = Scenarios.success extracted
        val generated = "/lib/rune/ffi/sdl/generated/windows64/sets/"
                      ^ String.implode (List.tabulate (64, fn _ => #"a")) ^ "/native.build"
        val generatedBytes = "files raw_sig.sml raw.sml end\n"
        val () = put (stage ^ "/rune-test1-windows") generated generatedBytes
        val refusedPrefix = "rejected-" ^ String.implode (List.tabulate (80, fn _ => #"x"))
        val refused = InstallChecks.execute dir "windows-long-target" stage ""
            ["cmd.exe", "/c", "set RUNE_INSTALL_PAUSE=1&& call rune-test1-windows\\install.bat --prefix "
                              ^ refusedPrefix ^ " --arch x86_64 --no-register"]
        val () = need (#status refused <> 0 andalso String.isSubstring "preflight failed" (#errors refused)
                       andalso not (exists (stage ^ "/" ^ refusedPrefix)), "long target did not reject before installation")
        val longSource = "source-" ^ String.implode (List.tabulate (120, fn _ => #"x"))
        val () = put stage (longSource ^ "/install.bat") (read (stage ^ "/rune-test1-windows/install.bat"))
        val () = put stage (longSource ^ generated) generatedBytes
        val refusedSource = InstallChecks.execute dir "windows-long-source" stage ""
            ["cmd.exe", "/c", "set RUNE_INSTALL_PAUSE=1&& call " ^ longSource
                              ^ "\\install.bat --prefix rejected-source --arch x86_64 --no-register"]
        val () = need (#status refusedSource <> 0 andalso String.isSubstring "preflight failed" (#errors refusedSource)
                       andalso not (exists (stage ^ "/rejected-source")), "long source did not reject before installation")
        val noPowerShell = InstallChecks.execute dir "windows-no-powershell" stage ""
            ["cmd.exe", "/c", "set RUNE_INSTALL_PAUSE=1&& set PATH=Z:\\rune-missing&& call rune-test1-windows\\install.bat --prefix rejected-tool --arch x86_64 --no-register"]
        val () = need (#status noPowerShell <> 0 andalso String.isSubstring "preflight failed" (#errors noPowerShell)
                       andalso not (exists (stage ^ "/rejected-tool")), "missing PowerShell did not reject before installation")
        (* Parse options from outside the archive: SHIFT must not replace %0,
           which the installer uses to find VERSION, runtimes and libraries. *)
        val installed = InstallChecks.execute dir "windows-install" stage ""
            ["cmd.exe", "/c", "set RUNE_INSTALL_PAUSE=1&& call rune-test1-windows\\install.bat --prefix prefix --arch x86_64 --no-register"]
        val () = Scenarios.success installed
        val () = need (same (dir ^ "/exe-x86_64", stage ^ "/prefix/bin/runevm.exe"), "Windows installer chose wrong runtime bytes")
        val () = need (exists (stage ^ "/prefix/share/rune.ico"), "Windows installer omitted the icon")
        val () = need (read (stage ^ "/prefix" ^ generated) = generatedBytes, "Windows installer omitted a generated build file")
        val generatedName = String.translate (fn #"/" => "\\" | c => str c) generated
        val () = need (String.isSubstring generatedName (read (stage ^ "/prefix/DISTMANIFEST")),
                       "Windows uninstall manifest omitted a generated build file")
        val originalManifest = read (stage ^ "/prefix/DISTMANIFEST")
        val () = OS.FileSys.rename {old = stage ^ "/prefix", new = stage ^ "/moved-prefix"}
        val moved = InstallChecks.execute dir "windows-moved-uninstall" stage ""
            ["cmd.exe", "/c", "call moved-prefix\\uninstall.bat"]
        val () = need (#status moved <> 0 andalso String.isSubstring "manifest preflight failed" (#errors moved)
                       andalso read (stage ^ "/moved-prefix" ^ generated) = generatedBytes
                       andalso exists (stage ^ "/moved-prefix/bin/runevm.exe"), "moved Windows uninstall did not preserve installed files")
        val () = OS.FileSys.rename {old = stage ^ "/moved-prefix", new = stage ^ "/prefix"}
        val outside = stage ^ "/outside-marker"
        val () = write (outside, "keep\n")
        val outsidePath = InstallChecks.execute dir "windows-outside-path" root "" ["wslpath", "-w", outside]
        val () = Scenarios.success outsidePath
        val () = write (stage ^ "/prefix/DISTMANIFEST", originalManifest ^ Hosts.trim (#output outsidePath) ^ "\r\n")
        val stale = InstallChecks.execute dir "windows-stale-uninstall" stage ""
            ["cmd.exe", "/c", "call prefix\\uninstall.bat"]
        val () = need (#status stale <> 0 andalso String.isSubstring "manifest preflight failed" (#errors stale)
                       andalso read outside = "keep\n" andalso read (stage ^ "/prefix" ^ generated) = generatedBytes
                       andalso exists (stage ^ "/prefix/bin/runevm.exe"), "stale Windows manifest changed installed or outside files")
        val () = write (stage ^ "/prefix/DISTMANIFEST", originalManifest)
        (* The fixture VM is inert; a neighbouring stub observes -i forwarding. *)
        val () = write (stage ^ "/prefix/bin/rune-repl.cmd", "@echo off\r\necho FORWARDED %*\r\n")
        val interactive = InstallChecks.execute dir "windows-interactive" stage ""
            ["cmd.exe", "/c", "prefix\\bin\\rune.cmd -i one two"]
        val () = Scenarios.success interactive
        val () = need (Hosts.trim (#output interactive) = "FORWARDED \"one\" \"two\""
                       andalso #errors interactive = "", "Windows -i forwarding lost its neighbouring launcher or arguments")
        (* A missing owned leaf directory must not strand its empty parents. *)
        val () = OS.FileSys.remove (stage ^ "/prefix" ^ generated)
        val () = OS.FileSys.rmDir (OS.Path.dir (stage ^ "/prefix" ^ generated))
        val uninstalled = InstallChecks.execute dir "windows-uninstall" (stage ^ "/prefix") "" ["cmd.exe", "/c", "uninstall.bat"]
        val () = Scenarios.success uninstalled
        val () = need (not (exists (stage ^ "/prefix")), "Windows uninstall left its prefix")
        val () = need (read outside = "keep\n", "Windows uninstall removed an unrelated file")
        (* Verify rhc.cmd and rhc library installation and clean uninstall on Windows. *)
        val rhcZip = dir ^ "/rhc/archives/rune-rhc1-windows.zip"
        val () = Scenarios.success (InstallChecks.execute dir "windows-rhc-extract" root "" ["unzip", "-q", rhcZip, "-d", stage])
        val () = Scenarios.success (InstallChecks.execute dir "windows-rhc-install" stage ""
            ["cmd.exe", "/c", "set RUNE_INSTALL_PAUSE=1&& call rune-rhc1-windows\\install.bat --prefix rhc-prefix --arch x86_64 --no-register"])
        val () = need (exists (stage ^ "/rhc-prefix/bin/rhc.cmd") andalso exists (stage ^ "/rhc-prefix/lib/rhc/rhc.rbc")
                       andalso exists (stage ^ "/rhc-prefix/lib/rhc/haskell98/Prelude.hs")
                       andalso exists (stage ^ "/rhc-prefix/lib/rhc/rhc.layer/c1/k1/e1"),
                       "Windows installer omitted rhc launcher, Prelude, or snapshot")
        val () = Scenarios.success (InstallChecks.execute dir "windows-rhc-uninstall" (stage ^ "/rhc-prefix") "" ["cmd.exe", "/c", "uninstall.bat"])
        val () = need (not (exists (stage ^ "/rhc-prefix")), "Windows rhc uninstall left its prefix")
        (* Verify rscheme.cmd and rscheme library installation and clean uninstall on Windows. *)
        val rschemeZip = dir ^ "/rscheme/archives/rune-rscheme1-windows.zip"
        val () = Scenarios.success (InstallChecks.execute dir "windows-rscheme-extract" root "" ["unzip", "-q", rschemeZip, "-d", stage])
        val () = Scenarios.success (InstallChecks.execute dir "windows-rscheme-install" stage ""
            ["cmd.exe", "/c", "set RUNE_INSTALL_PAUSE=1&& call rune-rscheme1-windows\\install.bat --prefix rscheme-prefix --arch x86_64 --no-register"])
        val () = need (exists (stage ^ "/rscheme-prefix/bin/rscheme.cmd") andalso exists (stage ^ "/rscheme-prefix/lib/rscheme/rscheme.rbc")
                       andalso exists (stage ^ "/rscheme-prefix/lib/rscheme/r7rs/scheme/base.sld")
                       andalso exists (stage ^ "/rscheme-prefix/lib/rscheme/rscheme.support.layer/registers/u1.rbu")
                       andalso exists (stage ^ "/rscheme-prefix/lib/rscheme/rscheme.eval.layer/registers/e1.rbu")
                       andalso exists (stage ^ "/rscheme-prefix/lib/rscheme/rscheme.layer/c1/k1/e1"),
                       "Windows installer omitted rscheme launcher, base.sld, or layers")
        val () = Scenarios.success (InstallChecks.execute dir "windows-rscheme-uninstall" (stage ^ "/rscheme-prefix") "" ["cmd.exe", "/c", "uninstall.bat"])
        val () = need (not (exists (stage ^ "/rscheme-prefix")), "Windows rscheme uninstall left its prefix")
        (* Verify rlisp.cmd and rlisp library installation and clean uninstall on Windows. *)
        val rlispZip = dir ^ "/rlisp/archives/rune-rlisp1-windows.zip"
        val () = Scenarios.success (InstallChecks.execute dir "windows-rlisp-extract" root "" ["unzip", "-q", rlispZip, "-d", stage])
        val () = Scenarios.success (InstallChecks.execute dir "windows-rlisp-install" stage ""
            ["cmd.exe", "/c", "set RUNE_INSTALL_PAUSE=1&& call rune-rlisp1-windows\\install.bat --prefix rlisp-prefix --arch x86_64 --no-register"])
        val () = need (exists (stage ^ "/rlisp-prefix/bin/rlisp.cmd") andalso exists (stage ^ "/rlisp-prefix/lib/rlisp/rlisp.rbc")
                       andalso exists (stage ^ "/rlisp-prefix/lib/rlisp/ansi/boot.lisp")
                       andalso exists (stage ^ "/rlisp-prefix/lib/rlisp/rlisp.support.layer/registers/u1.rbu")
                       andalso exists (stage ^ "/rlisp-prefix/lib/rlisp/rlisp.eval.layer/registers/e1.rbu")
                       andalso exists (stage ^ "/rlisp-prefix/lib/rlisp/rlisp.stdlib.layer/stdlib.manifest")
                       andalso exists (stage ^ "/rlisp-prefix/lib/rlisp/rlisp.layer/c1/k1/e1"),
                       "Windows installer omitted rlisp launcher, boot.lisp, or layers")
        val () = Scenarios.success (InstallChecks.execute dir "windows-rlisp-uninstall" (stage ^ "/rlisp-prefix") "" ["cmd.exe", "/c", "uninstall.bat"])
        val () = need (not (exists (stage ^ "/rlisp-prefix")), "Windows rlisp uninstall left its prefix")
        val () = rmTree stage
    in say "PASS distribution/windows-installer\n" end
end
