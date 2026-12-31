(* libraries: test/unit random compiler *)
(* Public API checks use no compiler implementation names. They also run
   on native SML hosts, where execution is deliberately unavailable. *)
structure CompilerApiTests =
struct
  structure C = CompilerApi
  val check = Expect.that
  fun session () = C.session {lib=NONE,flags=[]}
  fun text (context,file,source) = C.compileText (context,{file=file,text=source})
  fun fails action = (action ();false) handle C.Failed ds => not (null ds)
  fun read path =
    let val input=BinIO.openIn path
    in BinIO.inputAll input before BinIO.closeIn input end
  fun remove path = OS.FileSys.remove path handle _ => ()
  fun temporary action =
    let val dir=OS.FileSys.tmpName ()
        val ()=remove dir
        val ()=OS.FileSys.mkDir dir
        fun clean () =
          let val stream=OS.FileSys.openDir dir
              fun loop () = case OS.FileSys.readDir stream of
                NONE => () | SOME name => (remove (OS.Path.concat (dir,name));loop ())
          in loop ();OS.FileSys.closeDir stream;OS.FileSys.rmDir dir end
    in (action dir before clean ()) handle e => (clean () handle _ => ();raise e) end
  val generative = "signature S = sig type t val x:t end\n"
    ^ "functor F () = struct datatype t=C val x=C end\n"
    ^ "structure A :> S = F ()\nstructure B :> S = F ()\n"
    ^ "exception E of int\nexception E2=E\nval answer=42\n"
  fun isolation () = temporary (fn dir =>
    let val a=session ()
        val b=session ()
        val first=text (a,"first.sml",generative)
        val ()=check ("fresh context has no other context's names",
          fails (fn () => ignore (text (b,"missing.sml","val missing=answer\n"))))
        val ()=check ("opaque functor results remain distinct",
          fails (fn () => ignore (text (a,"generative.sml","val wrong:A.t=B.x\n"))))
        val second=text (b,"first.sml",generative)
        val ()=C.writeUnit (first,dir ^ "/a.rbu")
        val ()=C.writeUnit (second,dir ^ "/b.rbu")
        val ()=check ("independent contexts produce identical unit bytes",read (dir ^ "/a.rbu")=read (dir ^ "/b.rbu"))
        val ()=check ("mixed contexts cannot form a program",
          fails (fn () => C.writeProgram ([first,second],dir ^ "/mixed.rbc")))
        val _=text (a,"later.sml","val later=answer+1\nval replicated=E2 3\n")
        val ()=C.close a
        val ()=C.close a
        val ()=check ("closed context rejects compilation",
          (ignore (text (a,"closed.sml","val x=1"));false) handle C.Closed => true)
        val ()=check ("closed context rejects queries",
          (ignore (C.typeAt (a,{file="first.sml",offset=0}));false) handle C.Closed => true)
        val ()=C.writeUnit (first,dir ^ "/closed.rbu")
        val ()=check ("immutable artifact survives closing",read (dir ^ "/closed.rbu")=read (dir ^ "/a.rbu"))
    in C.close b end)
  fun located (context,file,source) = (ignore (text (context,file,source));[])
    handle C.Failed ds => List.map (fn d : C.diagnostic => (#line d,#column d,#message d)) ds
  fun diagnostics () =
    let val context=session ()
        val diagnostics=(ignore (text (context,"bad.sml","val bad:int=true\n"));[])
          handle C.Failed ds => ds
        val ()=check ("errors carry source and positions",List.exists (fn d : C.diagnostic =>
          #file d="bad.sml" andalso #severity d="error" andalso #line d=1 andalso #column d>=1
          andalso #start d>=0 andalso #stop d>= #start d andalso #message d<>"") diagnostics)
        val _=text (context,"good.sml","val answer=42\n")
        val ()=check ("a string that a line's end cuts off, whatever ends the line",
          List.all (fn stop => located (context,"cut.sml","val s = \"abc" ^ stop ^ "val x = 1" ^ stop)=
                               [(1,9,"unterminated string literal")]) ["\n","\r\n"])
        (* what the declaration that failed determined of an earlier one's type is undone with it *)
        val ()=check ("a declaration that failed leaves no trace in the types of those before it",
          List.map #1 (located (context,"trace.sml","val f = (fn x => x) (fn y => y)\nval bad = (f 1; 1 : string)\nval ok = f \"a\"\n"))=[2])
        val ()=check ("bad flag is a diagnostic",fails (fn () => ignore (C.session {lib=NONE,flags=["--unknown"]})))
    in C.close context end
  (* --overloading and --free-tyvars, as rune takes them: each session
     compiles and answers queries in its own modes *)
  fun language () =
    let val twoDeclarations="fun double x = x + x\nval y = double 2.0\n"
        val oneStructure="structure X = struct fun double x = x + x val y = double 2.0 end\n"
        val laterUse="val r = ref [];\nval () = r := [1];\n"
        val default=session ()
        val ()=check ("the default settles overloading where a declaration at structure level ends",
          fails (fn () => ignore (text (default,"two.sml",twoDeclarations)))
          andalso fails (fn () => ignore (text (default,"one.sml",oneStructure))))
        val ()=check ("the default refuses a free type variable where its topdec ends",
          fails (fn () => ignore (text (default,"later.sml",laterUse))))
        val topdec=C.session {lib=NONE,flags=["--overloading=topdec"]}
        val _=text (topdec,"two.sml",twoDeclarations)
        val ()=check ("a query answers in the session's mode",C.typeAt (topdec,{file="two.sml",offset=4})=SOME "real -> real")
        val toplevel=C.session {lib=NONE,flags=["--overloading=toplevel"]}
        val _=text (toplevel,"one.sml",oneStructure)
        val later=C.session {lib=NONE,flags=["--free-tyvars=later"]}
        val _=text (later,"later.sml",laterUse)
        val ()=check ("an unknown mode is a diagnostic",
          fails (fn () => ignore (C.session {lib=NONE,flags=["--overloading=program"]}))
          andalso fails (fn () => ignore (C.session {lib=NONE,flags=["--free-tyvars=open"]})))
        (* and --or-patterns, which reads what the default refuses *)
        val orPattern="fun small (0 | 1) = true | small _ = false\n"
        val ()=check ("the default has no or-patterns",fails (fn () => ignore (text (default,"or.sml",orPattern))))
        val patterns=C.session {lib=NONE,flags=["--or-patterns"]}
        val _=text (patterns,"or.sml",orPattern)
        val ()=check ("--or-patterns is a session's",C.typeAt (patterns,{file="or.sml",offset=4})=SOME "int -> bool")
        val analysis=C.Analysis.create (patterns,{context="or-patterns"})
        val snapshot=C.Analysis.check (analysis,{project=NONE,cancelled=fn () => false,
          inputs=[{file="or.sml",text=orPattern,mode="ascii",annotations=[],revision="1"}]})
        val ()=check ("and its analyses'",null (C.Analysis.diagnostics snapshot))
        val ()=C.Analysis.close analysis
    in List.app C.close [default,topdec,toplevel,later,patterns] end
  fun messages (context,file,source) = (ignore (text (context,file,source));[]) handle C.Failed ds => List.map (fn d : C.diagnostic => #message d) ds
  (* A let's local type is refused where it leaves the let, however it does,
     and nowhere else (rule 4) *)
  fun escapes () =
    let val context=session ()
        fun refused source = check ("escapes: " ^ source,
          List.exists (String.isSubstring "local datatype escapes its scope") (messages (context,"escape.sml",source ^ "\n")))
        fun taken source = check ("stays inside: " ^ source,null (messages (context,"inside.sml",source ^ "\n")))
        val ()=List.app refused
          ["val x=let datatype d=D in D end",
           "val x=let abstype t=T with val x=T end in x end",
           "fun f g=let datatype d=D in g D; () end",
           "fun f g=let val h=g in let datatype d=D in h D; () end end",
           "fun f g=let datatype d=D val h=fn x => (g x; x) in h D; () end",
           "fun f g=let local datatype d=D in val x=D end in g x; () end",
           "fun f r=let datatype d=D val {a, ...}=r in a := D; r = {a=a,b=1} end",
           "fun f ()=let val r=ref [] in let datatype d=D in r:=[D] end; r end",
           "fun f ()=let val r=ref [] val s=ref [] in let val _=r=s in let datatype d=D in r:=[D] end end; () end",
           "fun f ()=let val r=ref [] in let datatype d=D in let datatype e=E in r:=[D]; E; () end end end",
           "fun f r=let val _= #a r in let datatype d=D in #b r:=D; #a r end end",
           "fun f r=let datatype d=D fun h (s : d)= #b r=s in #a r end"]
    in List.app taken
         ["val n=let datatype d=D of int val D k=D 1 in k end",
          "val n=let datatype 'a d=D of 'a val D k=D (fn x => x) in k 1 end",
          "fun f g=let datatype d=D of int fun h (D n)=n in g (h (D 1)); () end",
          "fun f g=(let datatype d=D val _=D in g 1; () end; let datatype d=D val _=D in g 2; () end)",
          "val e=let datatype d=D exception E of d in E D end",
          "val n=let datatype d=D in let val r=ref [] in let datatype e=E in r:=[D]; E; 1 end end end",
          "fun f y=let datatype d=D val g=fn z => let datatype e=E val _=[z,D] in y end in g D end",
          "fun f g=let datatype d=D of int val r=ref D in r:=D; g (fn () => !r 1; 1); () end"];
       C.close context end
  fun queries () =
    let val context=session ()
        val _=text (context,"local.sml","val result=let val r=ref [] val _=r:=[1] in !r end\n")
        val _=text (context,"function.sml","fun id x=x\n")
        val ()=check ("local late constraints reach binder queries",
          C.typeAt (context,{file="local.sml",offset=19})=SOME "int list ref")
        val ()=check ("polymorphic parameter query",C.typeAt (context,{file="function.sml",offset=7})=SOME "'a")
        val ()=check ("non-occurrence query",C.typeAt (context,{file="absent.sml",offset=0})=NONE)
    in C.close context end
  fun artifacts () = temporary (fn dir =>
    let val context=session ()
        (* a cell, since a unit that names another's constant has the constant itself *)
        val first=text (context,"first.sml","val answer=ref 42\n")
        val second=text (context,"second.sml","val copy= !answer\n")
        val ()=C.writeUnit (first,dir ^ "/first.rbu")
        val ()=C.writeUnit (second,dir ^ "/second.rbu")
        val imported=session ()
        val ()=check ("missing dependency rejected",fails (fn () => ignore (C.readUnit (imported,dir ^ "/second.rbu"))))
        val _=C.readUnit (imported,dir ^ "/first.rbu")
        val loaded=C.readUnit (imported,dir ^ "/second.rbu")
        val ()=check ("duplicate imports are rejected",fails (fn () => ignore (C.readUnit (imported,dir ^ "/second.rbu"))))
        val ()=C.writeUnit (loaded,dir ^ "/loaded.rbu")
        val ()=check ("unit round trip preserves code",read (dir ^ "/loaded.rbu")=read (dir ^ "/second.rbu"))
        val _=text (imported,"later.sml","val later=copy+1\n")
        val midContext=session ()
        val _=C.readMid (midContext,{basis=dir ^ "/first.rbi",mid=dir ^ "/first.rbm"})
        val mid=C.readMid (midContext,{basis=dir ^ "/second.rbi",mid=dir ^ "/second.rbm"})
        val ()=C.writeProgram ([mid],dir ^ "/program.rbc")
        val ()=check ("Mid can produce a program",Word8Vector.length (read (dir ^ "/program.rbc"))>0)
        val stack=C.session {lib=NONE,flags=["--target=stack"]}
        val _=C.readMid (stack,{basis=dir ^ "/first.rbi",mid=dir ^ "/first.rbm"})
        val stackMid=C.readMid (stack,{basis=dir ^ "/second.rbi",mid=dir ^ "/second.rbm"})
        val ()=C.writeProgram ([stackMid],dir ^ "/stack.rbc")
        val ()=check ("Mid regenerates the other backend",read (dir ^ "/stack.rbc")<>read (dir ^ "/program.rbc"))
        (* a unit's Mid names a datatype that its basis does not, which the
           units after it meet in the functions it gives them *)
        val hidden=text (context,"hidden.sml","local datatype t=P of int|Q|R of string*int in\n" ^
          "fun f x=case (if x>5 then P x else if x=0 then Q else R (\"a\",x)) of P n => n | Q => 0 | R (_,k) => k+100 end\n")
        val ()=C.writeUnit (hidden,dir ^ "/hidden.rbu")
        val hiding=session ()
        val _=C.readMid (hiding,{basis=dir ^ "/hidden.rbi",mid=dir ^ "/hidden.rbm"})
        val using=text (hiding,"using.sml","val used=f 7+f 0+f 2\n")
        val ()=C.writeProgram ([using],dir ^ "/using.rbc")
        val ()=check ("a unit after a Mid with a datatype of its own compiles",Word8Vector.length (read (dir ^ "/using.rbc"))>0)
        val ()=C.close hiding
        val output=BinIO.openOut (dir ^ "/first.rbs")
        val ()=BinIO.output (output,Byte.stringToBytes "corrupt")
        val ()=BinIO.closeOut output
        val corrupt=session ()
        val ()=check ("corrupt source companion rejected",fails (fn () => ignore (C.readUnit (corrupt,dir ^ "/first.rbu"))))
        val output=BinIO.openOut (dir ^ "/first.rbs")
        val ()=BinIO.output (output,Byte.stringToBytes "RCS\002\255\255\255\255\127")
        val ()=BinIO.closeOut output
        val ()=check ("oversized metadata length is a diagnostic on every host",
          fails (fn () => ignore (C.readUnit (corrupt,dir ^ "/first.rbu"))))
        val _=text (corrupt,"after-corrupt.sml","val recovered=1\n")
    in List.app C.close [context,imported,midContext,corrupt,stack] end)
  fun projects () = temporary (fn dir =>
    let val context=session ()
        val hostWindows=OS.Path.validVolume {isAbs=true,vol="C:"}
        val dir=if hostWindows then String.map (fn #"\\" => #"/" | c => c) dir else dir
        val root=dir ^ "/root.build"
        val child=dir ^ "/child.build"
        val rootText="libraries json end\nannotate \"unicode\" \"allowPrim\" in use child.build end\nuse $(ROOT)/child.build\n"
        val overlays=[{file=root,text=rootText},{file=child,text="files first.sml second.sml end\n"}]
        fun plan overlays=C.Project.read (context,{file=root,workspace=NONE,variables=[("ROOT",dir)],overlays=overlays,windows=hostWindows})
        val first=plan overlays
        val second=plan overlays
        val sources=C.Project.sources first
        val ()=check ("project use/order",List.map #file sources=[dir ^ "/first.sml",dir ^ "/second.sml"])
        val ()=check ("project annotations through use",List.all (fn s:C.Project.source =>
          #mode s="unicode" andalso #annotations s=["unicode","allowPrim"]) sources)
        val ()=check ("project inputs captured once",length (C.Project.inputs first)=2)
        val ()=check ("project library metadata",C.Project.libraries first=["json"])
        val ()=check ("project fingerprint deterministic",C.Project.fingerprint first=C.Project.fingerprint second)
        val changed=plan [{file=root,text="files another.sml end\n"}]
        val ()=check ("project changes invalidate fingerprint",C.Project.fingerprint first<>C.Project.fingerprint changed)
        val prints=List.map (fn flags =>
          let val other=C.session {lib=NONE,flags=flags}
              val project=C.Project.read (other,{file=root,workspace=NONE,variables=[("ROOT",dir)],overlays=overlays,windows=hostWindows})
          in C.Project.fingerprint project before C.close other end)
          [[],["--no-inline-functors"],["--overloading=topdec"],["--free-tyvars=later"],["--or-patterns"]]
        val ()=check ("a project's fingerprint has what its session reads the language by",
          hd prints=C.Project.fingerprint first andalso
          List.all (fn print => length (List.filter (fn other => other=print) prints)=1) prints)
        val ()=check ("project path variables do not leak",fails (fn () => ignore (C.Project.read (context,
          {file=root,workspace=NONE,variables=[],overlays=overlays,windows=hostWindows}))))
        val ()=check ("a project refuses what the language no longer has",List.all (fn text => fails (fn () =>
          ignore (C.Project.read (context,{file=root,workspace=NONE,variables=[],windows=hostWindows,overlays=[{file=root,text=text}]}))))
          ["group first.sml end\n","local first.sml in second.sml end\n","cache here\n"])
        val posix=C.Project.read (context,{file="/Virtual/root.build",workspace=NONE,variables=[],windows=false,
          overlays=[{file="/Virtual/root.build",text="use sub/part.build\n"},
                    {file="/Virtual/sub/part.build",text="files ../Capital.sml end\n"}]})
        val ()=check ("POSIX project syntax is independent of the host",List.map #file (C.Project.sources posix)=
          ["/Virtual/sub/../Capital.sml"])
        val windows=C.Project.read (context,{file="C:\\project\\root.build",workspace=NONE,variables=[("DEP","D:\\dependency")],
          windows=true,overlays=[{file="C:/project/root.build",text="files $(DEP)/a.sml end\n"}]})
        val ()=check ("Windows absolute path variables",List.map #file (C.Project.sources windows)=["D:/dependency/a.sml"])
        val unc=C.Project.read (context,{file="//SERVER/share/root.build",workspace=NONE,variables=[],windows=true,
          overlays=[{file="//server/share/root.build",text="use sub/part.build\nfiles tail.sml end\n"},
                    {file="//server/share/sub/part.build",text="files head.sml end\n"}]})
        val ()=check ("UNC roots survive nested build resolution",List.map #file (C.Project.sources unc)=
          ["//server/share/sub/head.sml","//server/share/tail.sml"])
        val drive=C.Project.read (context,{file="C:/root.build",workspace=NONE,variables=[],windows=true,
          overlays=[{file="C:/root.build",text="use sub/part.build\n"},{file="C:/sub/part.build",text="files head.sml end\n"}]})
        val ()=check ("drive root survives nested build resolution",List.map #file (C.Project.sources drive)=["C:/sub/head.sml"])
        (* the root file: found upward, what a project's units are named from *)
        fun put (name,text)=let val output=TextIO.openOut (dir ^ "/" ^ name)
          in TextIO.output (output,text);TextIO.closeOut output end
        val ()=OS.FileSys.mkDir (dir ^ "/sub")
        val ()=check ("no root file above a directory that has none",
          case C.Workspace.find {file=dir ^ "/sub/a.build",windows=hostWindows} of
            NONE => true
          | SOME found => not (String.isPrefix dir (C.Workspace.root found)))
        val ()=put ("rune.workspace","(* root *)\nroots vendor ../other end\ntarget one = sub/a.build \"--target=stack\" end\n")
        val found=valOf (C.Workspace.find {file=dir ^ "/sub/a.build",windows=hostWindows})
        val ()=check ("a root file is found upward",C.Workspace.root found=dir)
        val ()=check ("a root file's directories, whole",C.Workspace.libraryRoots found=
          [dir ^ "/vendor",OS.Path.dir dir ^ "/other"])
        val ()=check ("a root file's targets",C.Workspace.targets found=
          [{name="one",build=dir ^ "/sub/a.build",options=["--target=stack"]}])
        val inRoot=C.Project.read (context,{file=dir ^ "/sub/a.build",workspace=SOME found,variables=[],
          windows=hostWindows,overlays=[{file=dir ^ "/sub/a.build",text="files a.sml end\n"}]})
        val alone=C.Project.read (context,{file=dir ^ "/sub/a.build",workspace=NONE,variables=[],
          windows=hostWindows,overlays=[{file=dir ^ "/sub/a.build",text="files a.sml end\n"}]})
        val ()=check ("a project holds its workspace",C.Project.fingerprint inRoot<>C.Project.fingerprint alone)
        val ()=put ("rune.workspace","frob\n")
        val ()=check ("a root file that is not well formed",fails (fn () =>
          ignore (C.Workspace.find {file=dir ^ "/sub/a.build",windows=hostWindows})))
        val ()=OS.FileSys.remove (dir ^ "/rune.workspace")
        val ()=OS.FileSys.rmDir (dir ^ "/sub")
        val ()=C.close context
    in check ("project value survives session close",length (C.Project.sources first)=2) end)
  fun absoluteLibrary () = temporary (fn root =>
    let val basis=OS.Path.concat (root,"basis")
        val library=OS.Path.concat (root,"custom")
        val ()=(OS.FileSys.mkDir basis;OS.FileSys.mkDir library)
        fun write (file,text)=let val output=TextIO.openOut file
          in TextIO.output (output,text);TextIO.closeOut output end
        val basisManifest=OS.Path.concat (basis,"library.build")
        val libraryManifest=OS.Path.concat (library,"library.build")
        val source=OS.Path.concat (library,"native.sml")
        val ()=(write (basisManifest,"");write (libraryManifest,"native.sml\n");
          write (source,"structure NativeLibrary=struct val value=42 end\n"))
        fun clean ()=(List.app remove [basisManifest,libraryManifest,source];OS.FileSys.rmDir basis;OS.FileSys.rmDir library)
        fun work () =
          let val absolute=OS.FileSys.fullPath library
              val parent=C.session {lib=SOME root,flags=["--library",absolute]}
              val context=C.Analysis.create (parent,{context="absolute-library"})
              val result=C.Analysis.check (context,{project=NONE,cancelled=fn () => false,
                inputs=[{file="main.sml",text="val answer=NativeLibrary.value\n",mode="ascii",annotations=[],revision="1"}]})
              val ()=check ("native absolute library paths retain their volume and do not get the library root prepended",
                OS.Path.isAbsolute absolute andalso null (C.Analysis.diagnostics result) andalso
                C.Analysis.typeAtOccurrence (result,{ordinal=0,offset=4})=SOME "int")
          in C.Analysis.close context;C.close parent end
    in (work () before clean ()) handle error => (clean () handle _ => ();raise error) end)
  fun buildQueries () = temporary (fn dir =>
    let val context=session ()
        val windows=(size dir>=2 andalso String.sub (dir,1)= #":") orelse String.isPrefix "\\\\" dir
          orelse String.isPrefix "//" dir orelse (size dir>=4 andalso String.sub (dir,0)= #"/" andalso String.sub (dir,2)= #":")
        fun write name=let val output=TextIO.openOut (dir ^ "/" ^ name)
          in TextIO.output (output,"val answer=42\n");TextIO.closeOut output end
        val ()=List.app write ["alpha.sml","alpha space.sml","end"]
        val sub=dir ^ "/sub"
        val ()=OS.FileSys.mkDir sub
        fun work () =
          let fun complete text=C.Project.pathCompletions (context,
                {file=dir ^ "/main.build",text=text,offset=size text,variables=[("ROOT",dir)],windows=windows})
              val plain=complete "files al"
              val ()=check ("path completion lists real files and quotes spaces",List.exists
                (fn item:C.Project.pathCompletion => #label item="alpha space.sml" andalso #text item="\"alpha space.sml\"") (#items plain))
              val quoted=complete "files \"alpha sp"
              val ()=check ("unfinished quote completion replaces the entire path token",case #items quoted of [item] =>
                #start item=6 andalso #stop item=15 andalso #text item="\"alpha space.sml\"" | _ => false)
              val variable=complete "files $(RO"
              val ()=check ("unfinished variables complete from configured bindings",case #items variable of [item] =>
                #text item="$(ROOT)" andalso #kind item="variable" | _ => false)
              val expanded=complete "files $(ROOT)/al"
              val ()=check ("path completion expands variables while preserving their spelling",List.exists
                (fn item:C.Project.pathCompletion => #text item="$(ROOT)/alpha.sml") (#items expanded))
              val directory=complete "use su"
              val ()=check ("path completion offers directories",case #items directory of [item] =>
                #kind item="directory" andalso #text item="sub/" | _ => false)
              val keyword=complete "files en"
              val ()=check ("keyword filenames are quoted",case #items keyword of [item] => #text item="\"end\"" | _ => false)
              val syntax=C.Project.buildSyntax {file="example.build",text="files a.sml end\nuse \"child.build\"\n"}
              val ()=check ("build syntax keeps compiler path roles and source spans",null (#diagnostics syntax) andalso
                List.map (fn item:C.Project.buildReference => (#kind item,#value item)) (#references syntax)=
                  [("source","a.sml"),("build","child.build")])
              val linkText="files \"alpha space.sml\" $(ROOT)/alpha.sml $(MISSING)/x end\nuse child.build\n"
              val links=C.Project.buildLinks (context,{file=dir ^ "/main.build",text=linkText,variables=[("ROOT",dir)],windows=windows})
              fun native path=if windows then String.map (fn #"\\" => #"/" | c => c) path else path
              val ()=check ("build links expand actual roles and variables without reading target files",
                List.map (fn item:C.Project.buildLink => (#kind item,#target item)) links=
                  [("source",native (dir ^ "/alpha space.sml")),("source",native (dir ^ "/alpha.sml")),
                   ("build",native (dir ^ "/child.build"))])
              val ()=check ("build link spans retain quotes",case links of first::_ =>
                String.substring (linkText,#start first,#stop first- #start first)="\"alpha space.sml\"" | _ => false)
              val ()=check ("unfinished path quotes have no links",null (C.Project.buildLinks (context,
                {file=dir ^ "/main.build",text="files \"alpha",variables=[],windows=windows})))
              val bad=C.Project.buildSyntax {file="bad.build",text="files $ end\n"}
              val ()=check ("stray dollar is a bounded located build diagnostic",case #diagnostics bad of [diagnostic] =>
                #start diagnostic=6 andalso #stop diagnostic=7 andalso #message diagnostic="unexpected '$'" | _ => false)
              val libraryContext=C.session {lib=SOME "lib",flags=[]}
              val libraries=C.Project.pathCompletions (libraryContext,{file=dir ^ "/main.build",text="libraries js",offset=12,variables=[],windows=windows})
              val libraryLinks=C.Project.buildLinks (libraryContext,
                {file=dir ^ "/main.build",text="libraries test/unit end\n",variables=[],windows=windows})
              val ()=check ("library links use the shared installed-library resolver",case libraryLinks of [item] =>
                #kind item="library" andalso #target item="lib/test/unit/library.build" | _ => false)
              val ()=check ("library completion uses installed library descriptors",List.exists
                (fn item:C.Project.pathCompletion => #label item="json" andalso #kind item="library") (#items libraries))
          in C.close libraryContext;C.close context end
    in (work () before OS.FileSys.rmDir sub) handle error => (OS.FileSys.rmDir sub handle _ => ();raise error) end)
end
structure CompilerApiTestMain = Main (struct
  val name="compiler-api"
  val tests=Test.describe "compiler-api"
    [Test.it "isolation" CompilerApiTests.isolation,
     Test.it "diagnostics" CompilerApiTests.diagnostics,
     Test.it "language" CompilerApiTests.language,
     Test.it "escapes" CompilerApiTests.escapes,
     Test.it "queries" CompilerApiTests.queries,
     Test.it "artifacts" CompilerApiTests.artifacts,
     Test.it "projects" CompilerApiTests.projects,
     Test.it "build-queries" CompilerApiTests.buildQueries,
     Test.it "native-absolute-library" CompilerApiTests.absoluteLibrary]
end)
val ()=CompilerApiTestMain.main ()
