structure BuildDist =
struct
  open BuildCommon
  structure O=BuildOptions
  val linuxArchitectures=["x86_64","i686","aarch64","ppc64"]
  val windowsArchitectures=["x86_64","i686"]
  fun pathLess (a,b) =
    let fun loop ([],[])=false | loop ([],_)=true | loop (_,[])=false | loop (a::ar,b::br)=if a=b then loop (ar,br) else a<b
    in loop (fields #"/" a,fields #"/" b) end
  fun libraryFiles library =
    let val builds=sort pathLess (List.filter (fn file => OS.Path.file file="library.build") (sourceTree library))
        val ()=need (not (null builds),"no library.build under " ^ library)
        fun relative file=String.extract (file,size library+1,NONE)
        (* A library is its directory, but for the libraries nested in it:
           its build files, its sources and its README. Its index is derived
           from them where it is compiled (docs/build.md), so no list says
           which (D13) *)
        val dirs=List.map OS.Path.dir builds
        fun one build =
          let val parent=OS.Path.dir build
              fun nested file=List.exists (fn dir => dir<>parent andalso String.isPrefix (parent ^ "/") dir
                                                     andalso String.isPrefix (dir ^ "/") file) dirs
              fun kept file=not (nested file) andalso
                (OS.Path.file file="README.md" andalso OS.Path.dir file=parent orelse
                 List.exists (fn suffix => String.isSuffix suffix file) [".sml",".build"])
          in List.map relative (List.filter kept (sourceTree parent)) end
        (* Complete immutable FFI sets include non-SML outputs and pointers
           beside their sources. Keep the same source tree as the source
           installer, including future regenerated set identities. *)
        val assets=List.concat(List.map(fn name=>
          let val generated=library ^ "/" ^ name
          in if isDir generated then List.map relative (sourceTree generated) else [] end)
          ["ffi/sdl","ffi/win32/generated"])
    in sort pathLess(unique(List.concat(List.map one builds) @ assets)) end
  (* A frozen layer of a unit store (docs/units.md, The store; docs/rhc.md,
     The snapshot): each configuration's entries and what is kept beside
     them, which every compile in units reads after its own store and never
     writes, so that a first compile builds neither the Basis Library nor
     rhc's Haskell 98 library. Not the memos of the build that made it, nor
     a mark of make's *)
  fun storeFiles hint cache =
    let val configs=List.filter (fn name => isDir (cache ^ "/" ^ name) andalso not (isLink (cache ^ "/" ^ name))
                                            andalso name<>"memo" andalso name<>"steps" andalso not (String.isPrefix "." name))
                                (sorted (entries cache))
        val ()=need (not (null configs),"no configuration in the store " ^ cache ^ " (" ^ hint ^ ")")
    in sort pathLess (List.concat (List.map (fn config =>
         List.map (fn path => String.extract (path,size cache+1,NONE))
                  (List.filter (fn path => not (isDir path) andalso not (isLink path) andalso not (String.isSubstring ".tmp-" path))
                               (tree (cache ^ "/" ^ config)))) configs)) end
  (* What `rune --native` links an executable of a target with (docs/native.md,
     The targets), DIR's librunevm.a and native-link.txt, where an installed
     rune looks for them. They are for the target whatever machine runs rune,
     and small, so each archive has every target's. As the VMs beside them they
     have to run where there is no libgmp: GMP is in the archive, and not
     among the libraries the table says an executable needs *)
  val nativeTargets=["x86_64-linux","x86_64-windows","aarch64-linux"]
  fun nativeFiles fixture (target,dir) =
    let val ()=need (List.exists (fn t => t=target) nativeTargets,"native runtimes are of " ^ String.concatWith ", " nativeTargets ^ ", not of " ^ target)
        val at="lib/rune/runtime/" ^ (if target="x86_64-linux" then "" else target ^ "/")
        fun file name=let val path=dir ^ "/" ^ name val ()=need (exists path,"no " ^ path ^ " (make native-runtime-dist)") in read path end
        val archive=file "librunevm.a" val table=file "native-link.txt"
        val ()=need (fixture orelse String.isPrefix "!<arch>\n" archive,dir ^ "/librunevm.a is not an archive")
        val ()=need (fixture orelse (String.isSubstring "__gmpz_" archive andalso not (String.isSubstring "libgmp" table)),
                     "the native runtime of " ^ target ^ " in " ^ dir ^ " has no GMP linked in (make native-runtime-dist)")
    in [(at ^ "librunevm.a",archive),(at ^ "native-link.txt",table)] end
  (* GMP's licence, whose texts (--gmp-license DIR) go where GMP goes: the VMs
     and the native runtimes have it linked in *)
  fun gmpLicense dir =
    let val names=sorted (List.filter (fn n => String.isPrefix "COPYING" n) (entries dir)) handle OS.SysErr _ => []
        val ()=need (not (null names),"no texts of GMP's licence in " ^ dir)
        val notice="runevm and the files librunevm.a, which rune --native links into an\n\
                   \executable, contain the GNU Multiple Precision Arithmetic Library, GMP\n\
                   \(https://gmplib.org), which is under the GNU LGPL, version 3, or the GNU GPL,\n\
                   \version 2: the texts beside this file. `runevm --version` says which GMP it is.\n"
    in ("lib/rune/licenses/gmp/NOTICE",notice) :: List.map (fn n => ("lib/rune/licenses/gmp/" ^ n,read (dir ^ "/" ^ n))) names end
  fun crlf data =
    let val n=size data
        fun loop i acc=if i=n then String.concat (List.rev acc) else
             if String.sub (data,i) = #"\r" andalso i+1<n andalso String.sub (data,i+1) = #"\n" then loop (i+2) ("\r\n"::acc)
             else if String.sub (data,i) = #"\n" then loop (i+1) ("\r\n"::acc) else loop (i+1) (String.str (String.sub (data,i))::acc)
    in loop 0 [] end
  fun icon () =
    let val branding=readJson (fromRoot "tools/builder/data/branding.json")
        val source=fromRoot (text (field "source" branding)) val icon=fromRoot (text (field "icon" branding))
        val ()=need (hash source=text (field "source_sha256" branding),"branding PNG changed; update its canonical ICO alongside it")
        val ()=need (hash icon=text (field "icon_sha256" branding),"canonical branding ICO checksum differs")
        val data=read icon val ()=need (size data>=6 andalso String.isPrefix "\000\000\001\000" data andalso BuildFormats.uint data false 4 2=4,"invalid canonical ICO")
    in data end
  fun parseMap values =
    let fun one item entries =case Substring.position "=" (Substring.full item) of (a,b) =>
           if Substring.isEmpty b then raise Usage ("expected ARCH=PATH, got " ^ item) else
              let val key=Substring.string a val value=Substring.string (Substring.triml 1 b)
              in (key,value)::List.filter (fn (old,_) => old<>key) entries end
    in List.foldl (fn (value,entries) => one value entries) [] values end
  fun selfTest () =
    let val fixtures=readJson (fromRoot "tools/builder/data/formats-v1.json")
        fun one value=
          let val data=case Hex.decodeString (text (field "hex" value)) of SOME data => data | NONE => raise Failed "invalid format fixture bytes"
              val arch=text (field "arch" value) val expected=boolean (field "accepted" value) val message=text (field "message" value)
              val refused=(if text (field "system" value)="linux" then BuildFormats.linux data arch else BuildFormats.windows data arch;NONE) handle Failed why => SOME why
          in case (expected,refused) of (true,NONE) => () | (false,SOME why) => need (String.isSubstring message why,"format refusal lacks expected diagnostic: " ^ why)
               | (true,SOME why) => raise Failed ("format self-test rejected valid " ^ arch ^ ": " ^ why) | _ => raise Failed ("format self-test accepted invalid " ^ arch) end
    in List.app one (array (field "cases" fixtures)) end
  fun main args =
    let val specifications=[("--self-test",O.Flag),("--write-ico",O.Value),("--version",O.Value),("--out",O.Value),("--lib",O.Value),("--license",O.Value),("--gmp-license",O.Value),("--compiler",O.Value),("--repl",O.Value),("--ffi",O.Value),("--ffi-assets",O.Value),("--rhc",O.Value),("--rhc-share",O.Value),("--rhc-snapshot",O.Value),("--rprolog",O.Value),("--rprolog-share",O.Value),("--rprolog-support",O.Value),("--rprolog-snapshot",O.Value),("--rscheme",O.Value),("--rscheme-share",O.Value),("--rscheme-support",O.Value),("--rscheme-eval-support",O.Value),("--rscheme-snapshot",O.Value),("--rlisp",O.Value),("--rlisp-share",O.Value),("--rlisp-support",O.Value),("--rlisp-eval-support",O.Value),("--rlisp-stdlib",O.Value),("--rlisp-snapshot",O.Value),("--cache",O.Value),("--fixture",O.Flag)]
        (* Repeated runtime maps have append semantics. *)
        fun separate [] regular linux windows native=(List.rev regular,List.rev linux,List.rev windows,List.rev native)
          | separate ("--linux"::value::rest) regular linux windows native=separate rest regular (value::linux) windows native
          | separate ("--windows"::value::rest) regular linux windows native=separate rest regular linux (value::windows) native
          | separate ("--native"::value::rest) regular linux windows native=separate rest regular linux windows (value::native)
          | separate (arg::rest) regular linux windows native=separate rest (arg::regular) linux windows native
        val (args,linux,windows,native)=separate args [] [] [] [] val options=O.parse specifications [] args
        val ico=O.get options "--write-ico" ""
    in if ico<>"" then (mkdirs (OS.Path.dir ico);atomic ico (icon ());0)
       else if O.flag options "--self-test" then (selfTest ();0)
       else
        let val version=O.require options "--version" val out=O.require options "--out" val library=O.require options "--lib"
            val license=O.get options "--license" (fromRoot "LICENSE") val compiler=O.require options "--compiler" val repl=O.require options "--repl"
            val ()=need (version<>"" andalso CharVector.all (fn c => (c>= #"A" andalso c<= #"Z") orelse (c>= #"a" andalso c<= #"z") orelse Char.isDigit c orelse Char.contains "._+-" c) version,"version is not made of letters, digits, and . _ + -")
            val linux=parseMap linux val windows=parseMap windows
            val ()=need (sorted (List.map #1 linux)=sorted linuxArchitectures,"linux runtimes must be " ^ String.concatWith ", " linuxArchitectures)
            val ()=need (sorted (List.map #1 windows)=sorted windowsArchitectures,"windows runtimes must be " ^ String.concatWith ", " windowsArchitectures)
            val libs=libraryFiles library
            fun entry name data mode : BuildArchive.entry={name=name,data=data,mode=mode}
            val nativeRuntimes=List.map (fn (name,data) => entry name data 420)
              (List.concat (List.map (nativeFiles (O.flag options "--fixture")) (sort (fn ((a,_),(b,_)) => a<b) (parseMap native))))
            val gmpTexts=O.get options "--gmp-license" ""
            val ()=need (O.flag options "--fixture" orelse gmpTexts<>"","the archives have GMP in them (the VMs): --gmp-license DIR, its licence's texts")
            val licenses=if gmpTexts="" then [] else List.map (fn (name,data) => entry name data 420) (gmpLicense gmpTexts)
            val ffi=O.get options "--ffi" "" val assets=O.get options "--ffi-assets" ""
            val ffiFiles=if ffi="" then [] else [entry "lib/rune/runeffi.rbc" (read ffi) 420]
            val ffiFiles=ffiFiles @ (if assets="" then [] else
              List.map(fn file=>entry("lib/rune/ffi-assets/" ^ String.extract(file,size assets+1,NONE))(read file)420)
                (sort pathLess (sourceTree assets)))
            val rhc=O.get options "--rhc" "" val rhcShare=O.get options "--rhc-share" "" val rhcSnapshot=O.get options "--rhc-snapshot" ""
            val ()=need (rhc="" orelse rhcShare<>"","--rhc requires --rhc-share")
            val ()=need (rhc<>"" orelse (rhcShare="" andalso rhcSnapshot=""),"--rhc-share and --rhc-snapshot require --rhc")
            val rhcFiles=if rhc="" then [] else
              let val ()=need (exists (rhcShare ^ "/haskell98/Prelude.hs"),"no Haskell 98 Prelude under " ^ rhcShare)
                  val shareEntries=List.map (fn file => entry ("lib/rhc/" ^ String.extract (file,size rhcShare+1,NONE)) (read file) 420)
                    (sort pathLess (sourceTree rhcShare))
              in entry "lib/rhc/rhc.rbc" (read rhc) 420 :: shareEntries end
            val rhcFrozen=if rhcSnapshot="" then [] else List.map (fn name => (name,read (rhcSnapshot ^ "/" ^ name))) (storeFiles "make bin/rhc.layer" rhcSnapshot)
            fun rhcFrozenAs mode=List.map (fn (name,data) => entry ("lib/rhc/rhc.layer/" ^ name) data mode) rhcFrozen
            val rprolog=O.get options "--rprolog" "" val rprologShare=O.get options "--rprolog-share" ""
            val rprologSupport=O.get options "--rprolog-support" "" val rprologSnapshot=O.get options "--rprolog-snapshot" ""
            val ()=need (rprolog="" orelse rprologShare<>"","--rprolog requires --rprolog-share")
            val ()=need (rprolog<>"" orelse (rprologShare="" andalso rprologSupport="" andalso rprologSnapshot=""),
                         "--rprolog-share, --rprolog-support, and --rprolog-snapshot require --rprolog")
            val rprologFiles=if rprolog="" then [] else
              let val ()=need (exists (rprologShare ^ "/iso/boot.pl"),"no ISO Prolog boot.pl under " ^ rprologShare)
                  val shareEntries=List.map (fn file => entry ("lib/rprolog/" ^ String.extract (file,size rprologShare+1,NONE)) (read file) 420)
                    (sort pathLess (sourceTree rprologShare))
              in entry "lib/rprolog/rprolog.rbc" (read rprolog) 420 :: shareEntries end
            val rprologSupportFrozen=if rprologSupport="" then [] else
              let val files=List.filter (fn path => not (isDir path) andalso not (isLink path)
                                                    andalso not (String.isPrefix "." (OS.Path.file path))
                                                    andalso not (String.isSubstring ".tmp-" path))
                                        (tree rprologSupport)
                  val ()=need (not (null files),"no support units under " ^ rprologSupport ^ " (make bin/rprolog.support.layer/.done)")
              in List.map (fn path => (String.extract (path,size rprologSupport+1,NONE),read path)) (sort pathLess files) end
            fun rprologSupportAs mode=List.map (fn (name,data) => entry ("lib/rprolog/rprolog.support.layer/" ^ name) data mode) rprologSupportFrozen
            val rprologFrozen=if rprologSnapshot="" then [] else List.map (fn name => (name,read (rprologSnapshot ^ "/" ^ name))) (storeFiles "make bin/rprolog.layer" rprologSnapshot)
            fun rprologFrozenAs mode=List.map (fn (name,data) => entry ("lib/rprolog/rprolog.layer/" ^ name) data mode) rprologFrozen
            val rscheme=O.get options "--rscheme" "" val rschemeShare=O.get options "--rscheme-share" ""
            val rschemeSupport=O.get options "--rscheme-support" "" val rschemeEvalSupport=O.get options "--rscheme-eval-support" ""
            val rschemeSnapshot=O.get options "--rscheme-snapshot" ""
            val ()=need (rscheme="" orelse rschemeShare<>"","--rscheme requires --rscheme-share")
            val ()=need (rscheme<>"" orelse (rschemeShare="" andalso rschemeSupport="" andalso rschemeEvalSupport="" andalso rschemeSnapshot=""),
                         "--rscheme-share, --rscheme-support, --rscheme-eval-support, and --rscheme-snapshot require --rscheme")
            val rschemeFiles=if rscheme="" then [] else
              let val ()=need (exists (rschemeShare ^ "/r7rs/scheme/base.sld"),"no R7RS base.sld under " ^ rschemeShare)
                  val shareEntries=List.map (fn file => entry ("lib/rscheme/" ^ String.extract (file,size rschemeShare+1,NONE)) (read file) 420)
                    (sort pathLess (sourceTree rschemeShare))
              in entry "lib/rscheme/rscheme.rbc" (read rscheme) 420 :: shareEntries end
            val rschemeSupportFrozen=if rschemeSupport="" then [] else
              let val files=List.filter (fn path => not (isDir path) andalso not (isLink path)
                                                    andalso not (String.isPrefix "." (OS.Path.file path))
                                                    andalso not (String.isSubstring ".tmp-" path))
                                        (tree rschemeSupport)
                  val ()=need (not (null files),"no support units under " ^ rschemeSupport ^ " (make bin/rscheme.support.layer/.done)")
                  fun readSupport path =
                    let val rel = String.extract (path,size rschemeSupport+1,NONE)
                        val data = read path
                    in if OS.Path.file path = "units" then
                         (rel, String.concatWith "\n" (List.map (fn "" => "" | l => OS.Path.file (trim l)) (fields #"\n" data)))
                       else (rel, data)
                    end
              in List.map readSupport (sort pathLess files) end
            fun rschemeSupportAs mode=List.map (fn (name,data) => entry ("lib/rscheme/rscheme.support.layer/" ^ name) data mode) rschemeSupportFrozen
            val rschemeEvalSupportFrozen=if rschemeEvalSupport="" then [] else
              let val files=List.filter (fn path => not (isDir path) andalso not (isLink path)
                                                    andalso not (String.isPrefix "." (OS.Path.file path))
                                                    andalso not (String.isSubstring ".tmp-" path))
                                        (tree rschemeEvalSupport)
                  val ()=need (not (null files),"no eval support units under " ^ rschemeEvalSupport ^ " (make bin/rscheme.eval.layer/.done)")
              in List.map (fn path => (String.extract (path,size rschemeEvalSupport+1,NONE),read path)) (sort pathLess files) end
            fun rschemeEvalSupportAs mode=List.map (fn (name,data) => entry ("lib/rscheme/rscheme.eval.layer/" ^ name) data mode) rschemeEvalSupportFrozen
            val rschemeFrozen=if rschemeSnapshot="" then [] else List.map (fn name => (name,read (rschemeSnapshot ^ "/" ^ name))) (storeFiles "make bin/rscheme.layer/.done" rschemeSnapshot)
            fun rschemeFrozenAs mode=List.map (fn (name,data) => entry ("lib/rscheme/rscheme.layer/" ^ name) data mode) rschemeFrozen
            val rlisp=O.get options "--rlisp" "" val rlispShare=O.get options "--rlisp-share" ""
            val rlispSupport=O.get options "--rlisp-support" "" val rlispEvalSupport=O.get options "--rlisp-eval-support" ""
            val rlispStdlib=O.get options "--rlisp-stdlib" "" val rlispSnapshot=O.get options "--rlisp-snapshot" ""
            val ()=need (rlisp="" orelse rlispShare<>"","--rlisp requires --rlisp-share")
            val ()=need (rlisp<>"" orelse (rlispShare="" andalso rlispSupport="" andalso rlispEvalSupport="" andalso rlispStdlib="" andalso rlispSnapshot=""),
                         "--rlisp-share, --rlisp-support, --rlisp-eval-support, --rlisp-stdlib, and --rlisp-snapshot require --rlisp")
            val rlispFiles=if rlisp="" then [] else
              let val ()=need (exists (rlispShare ^ "/ansi/boot.lisp"),"no ANSI Common Lisp boot.lisp under " ^ rlispShare)
                  val shareEntries=List.map (fn file => entry ("lib/rlisp/" ^ String.extract (file,size rlispShare+1,NONE)) (read file) 420)
                    (sort pathLess (sourceTree rlispShare))
              in entry "lib/rlisp/rlisp.rbc" (read rlisp) 420 :: shareEntries end
            fun collectLayer dir hint =
              let val files=List.filter (fn path => not (isDir path) andalso not (isLink path)
                                                    andalso not (String.isPrefix "." (OS.Path.file path))
                                                    andalso not (String.isSubstring ".tmp-" path))
                                        (tree dir)
                  val ()=need (not (null files),hint)
                  fun readEntry path =
                    let val rel = String.extract (path,size dir+1,NONE)
                        val data = read path
                    in if OS.Path.file path = "units" then
                         (rel, String.concatWith "\n" (List.map (fn "" => "" | l => OS.Path.file (trim l)) (fields #"\n" data)))
                       else (rel, data)
                    end
              in List.map readEntry (sort pathLess files) end
            val rlispSupportFrozen=if rlispSupport="" then [] else collectLayer rlispSupport ("no support units under " ^ rlispSupport ^ " (make bin/rlisp.support.layer/.done)")
            fun rlispSupportAs mode=List.map (fn (name,data) => entry ("lib/rlisp/rlisp.support.layer/" ^ name) data mode) rlispSupportFrozen
            val rlispEvalSupportFrozen=if rlispEvalSupport="" then [] else collectLayer rlispEvalSupport ("no eval support units under " ^ rlispEvalSupport ^ " (make bin/rlisp.eval.layer/.done)")
            fun rlispEvalSupportAs mode=List.map (fn (name,data) => entry ("lib/rlisp/rlisp.eval.layer/" ^ name) data mode) rlispEvalSupportFrozen
            val rlispStdlibFrozen=if rlispStdlib="" then [] else collectLayer rlispStdlib ("no stdlib layer under " ^ rlispStdlib ^ " (make bin/rlisp.stdlib.layer/.done)")
            fun rlispStdlibAs mode=List.map (fn (name,data) => entry ("lib/rlisp/rlisp.stdlib.layer/" ^ name) data mode) rlispStdlibFrozen
            val rlispFrozen=if rlispSnapshot="" then [] else List.map (fn name => (name,read (rlispSnapshot ^ "/" ^ name))) (storeFiles "make bin/rlisp.layer/.done" rlispSnapshot)
            fun rlispFrozenAs mode=List.map (fn (name,data) => entry ("lib/rlisp/rlisp.layer/" ^ name) data mode) rlispFrozen
            (* read-only where the archive says modes (the tar), as an install makes it *)
            val cache=O.get options "--cache" ""
            val frozen=if cache="" then [] else List.map (fn name => (name,read (cache ^ "/" ^ name))) (storeFiles "make basis-cache" cache)
            fun frozenAs mode=List.map (fn (name,data) => entry ("lib/rune/cache/" ^ name) data mode) frozen
            val common=List.map (fn name => entry ("lib/rune/" ^ name) (read (library ^ "/" ^ name)) 420) libs @
                 [entry "lib/rune/rune.rbc" (read compiler) 420,entry "lib/rune/rune-repl.img" (read repl) 420,entry "LICENSE" (read license) 420,entry "VERSION" (version ^ "\n") 420] @ nativeRuntimes @ licenses @ ffiFiles @ rhcFiles @ rprologFiles @ rschemeFiles @ rlispFiles
            fun runtimes system vms =List.map (fn (arch,path) =>
              let val data=read path val ()=if O.flag options "--fixture" then () else if system="linux" then BuildFormats.linux data arch else BuildFormats.windows data arch
              in entry ("runtime/" ^ arch ^ "/" ^ (if system="windows" then "runevm.exe" else "runevm")) data 493 end) (sort (fn ((a,_),(b,_)) => a<b) vms)
            val linuxFiles=common @ frozenAs 292 @ rhcFrozenAs 292 @ rprologSupportAs 292 @ rprologFrozenAs 292 @ rschemeSupportAs 292 @ rschemeEvalSupportAs 292 @ rschemeFrozenAs 292 @ rlispSupportAs 292 @ rlispEvalSupportAs 292 @ rlispStdlibAs 292 @ rlispFrozenAs 292 @ runtimes "linux" linux @ [entry "install.sh" (read (fromRoot "scripts/dist-install.sh")) 493]
            val windowsFiles=common @ frozenAs 420 @ rhcFrozenAs 420 @ rprologSupportAs 420 @ rprologFrozenAs 420 @ rschemeSupportAs 420 @ rschemeEvalSupportAs 420 @ rschemeFrozenAs 420 @ rlispSupportAs 420 @ rlispEvalSupportAs 420 @ rlispStdlibAs 420 @ rlispFrozenAs 420 @ runtimes "windows" windows @
                  List.map (fn name => entry name (crlf (read (fromRoot ("scripts/dist-" ^ name)))) 420) ["install.bat","uninstall.bat"] @
                  [entry "register.ps1" (read (fromRoot "scripts/dist-register.ps1")) 420,entry "share/rune.ico" (icon ()) 420] @
                  List.map (fn name => entry ("wrappers/" ^ name) (crlf (read (fromRoot ("scripts/dist-" ^ name)))) 420)
                    (["rune.cmd","rune-repl.cmd"] @ (if ffi="" then [] else ["runeffi.cmd"]) @ (if rhc="" then [] else ["rhc.cmd"]) @ (if rprolog="" then [] else ["rprolog.cmd"]) @ (if rscheme="" then [] else ["rscheme.cmd"]) @ (if rlisp="" then [] else ["rlisp.cmd"]))
            val ()=mkdirs out val linuxName="rune-" ^ version ^ "-linux" val windowsName="rune-" ^ version ^ "-windows"
            val ()=BuildArchive.tar (out ^ "/" ^ linuxName ^ ".tar.gz") linuxName linuxFiles
            val ()=BuildArchive.zip (out ^ "/" ^ windowsName ^ ".zip") windowsName windowsFiles
        in say (out ^ "/" ^ linuxName ^ ".tar.gz\n" ^ out ^ "/" ^ windowsName ^ ".zip\n");0 end end
end
