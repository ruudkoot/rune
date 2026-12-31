(* Ordered static compilation with explicit execution and artifact I/O.

   Implements: COMPILER_API *)
structure CompilerApi :> COMPILER_API =
struct
  structure C = CompilerSession
  structure W = Workspace
  datatype session = Session of {compiler : C.session, mode : Source.mode}
  type compiled = C.compiled
  type diagnostic = C.diagnostic
  exception Failed = C.Failed
  exception Closed = C.Closed
  val version = Config.version
  fun invalid message = raise Failed [{severity="error",file="",start=0,stop=0,line=1,column=1,message=message}]
  fun guard file action = action ()
    handle Failed diagnostics => raise Failed diagnostics
         | Closed => raise Closed
         | IO.Io {function,name,cause} => raise Failed [{severity="error",file=file,start=0,stop=0,line=1,column=1,
             message=function ^ " " ^ name ^ ": " ^ General.exnMessage cause}]
         | Pickle.Bad message => invalid message
         | UnitFile.Bad message => invalid message
         | UnitMid.Bad message => invalid message
         | UnitBasis.Missing identity => invalid ("missing unit dependency: " ^ identity)
         | BasisManifest.Usage message => invalid message
         | W.Invalid message => invalid message
         | Fail message => invalid message
  fun session {lib,flags} =
    let
      (* --no-inline-functors, as rune takes it (docs/build.md, Inline
         functors and functions) *)
      val noInline=ref false
      (* --overloading=MODE and --free-tyvars=MODE, as rune takes them
         (docs/language.md) *)
      val overloading=ref Elaborate.OverDeclaration val freeTyvars=ref Elaborate.FreeRefuse
      val orPatterns=ref false
      fun choice (prefix,named,cell) flag =
        String.isPrefix prefix flag andalso
        (case named (String.extract (flag,size prefix,NONE)) of
           SOME m => (cell:=m;true)
         | NONE => invalid ("unsupported compiler-library flag: " ^ flag))
      fun prototype flag =
        if flag="--no-inline-functors" then (noInline:=true;true)
        else if flag="--or-patterns" then (orPatterns:=true;true)
        else choice ("--overloading=",Elaborate.overloadModeOf,overloading) flag
             orelse choice ("--free-tyvars=",Elaborate.freeModeOf,freeTyvars) flag
      fun options ([],target,allow,mode,libraries) = (target,allow,mode,List.rev libraries)
        | options ("--target=registers" :: rest,_,allow,mode,libraries) = options (rest,"registers",allow,mode,libraries)
        | options ("--target=stack" :: rest,_,allow,mode,libraries) = options (rest,"stack",allow,mode,libraries)
        | options ("--allow-prim" :: rest,target,_,mode,libraries) = options (rest,target,true,mode,libraries)
        | options ("--unicode" :: rest,target,allow,_,libraries) = options (rest,target,allow,Source.Unicode Source.Utf8,libraries)
        | options ("--unicode=utf8" :: rest,target,allow,_,libraries) = options (rest,target,allow,Source.Unicode Source.Utf8,libraries)
        | options ("--unicode=latin1" :: rest,target,allow,_,libraries) = options (rest,target,allow,Source.Unicode Source.Latin1,libraries)
        | options ("--library" :: name :: rest,target,allow,mode,libraries) =
            options (rest,target,allow,mode,(BuildFile.importText name handle BuildFile.Error why => invalid why) :: libraries)
        | options (flag :: rest,target,allow,mode,libraries) =
            if prototype flag then options (rest,target,allow,mode,libraries)
            else invalid ("unsupported compiler-library flag: " ^ flag)
      val (target,allow,mode,libraries)=options (flags,"registers",false,Source.Ascii,[])
    in Session {compiler=C.session ({target=target,allowPrim=allow,lib=lib,libraries=libraries,
                                     functors={noInline= !noInline},
                                     language={overloading= !overloading,freeTyvars= !freeTyvars,orPatterns= !orPatterns}},
      {link=CompilerApiPlatform.link,inherited=CompilerApiPlatform.inherited,
       prepare=CompilerApiPlatform.prepare,current=CompilerApiPlatform.current}),mode=mode} end
  fun close (Session {compiler,...}) = C.close compiler
  fun compileText (Session {compiler,mode},{file,text}) = guard file (fn () => C.compileText (compiler,{file=file,text=text,mode=mode}))
  fun compileFile (Session {compiler,mode},file) =
    guard file (fn () =>
      let val source=C.owned (fn () => Source.readFile (mode,file))
      in C.compileText (compiler,{file=file,text= #text source,mode=mode}) end)
  fun readUnit (Session {compiler,...},file) = guard file (fn () => C.readUnit (compiler,file))
  fun readMid (Session {compiler,...},files as {basis,...}) = guard basis (fn () => C.readMid (compiler,files))
  val run = C.run
  fun writeUnit (unit,file) = guard file (fn () => C.writeUnit (unit,file))
  fun writeMid (unit,file) = guard file (fn () => C.writeMid (unit,file))
  fun writeProgram (units,file) = guard file (fn () => C.writeProgram (units,file))
  fun typeAt (Session {compiler,...},position as {file,...}) =
    guard file (fn () => CompilerQuery.typeAt (compiler,position))

  structure Syntax =
  struct
    type t=CompilerSyntax.t
    type fixities=Fixity.env
    type piece={kind:string,start:int,stop:int,text:string}
    type event={kind:string,start:int,stop:int,values:string list}
    type work=CompilerSyntax.work
    val initial=Fixity.initial
    fun parse {file,text,mode,orPatterns,fixity} = guard file (fn () => C.owned (fn () =>
      case Source.modeNamed mode of NONE => invalid "unknown source mode" | SOME mode =>
        CompilerSyntax.parse {file=file,text=text,mode=mode,orPatterns=orPatterns,fixity=fixity}))
    fun edit (snapshot,change)=C.owned (fn () => CompilerSyntax.edit (snapshot,change))
    val text=CompilerSyntax.text
    val fixities=CompilerSyntax.fixity
    val pieces=CompilerSyntax.pieces
    val work=CompilerSyntax.work
    fun events snapshot=List.map (fn (kind,span:Source.span,values) =>
      {kind=kind,start= #start span,stop= #stop span,values=values}) (SyntaxAst.shape (CompilerSyntax.bridge snapshot))
    (* the names of a unit, read from its syntax (Deps; docs/units.md,
       Well-formed units) *)
    fun names snapshot=C.owned (fn () =>
      let val found=Deps.analyse ("",CompilerSyntax.bridge snapshot)
          fun named (kind,name)={kind=Deps.kindName kind,name=name}
      in {declares=List.map named (#declares found),uses=List.map named (#uses found)} end)
    fun diagnostics (snapshot as CompilerSyntax.Syntax {file,text,mode,...}) =
      let val source=Source.fromStringIn (mode,file,text)
      in List.map (fn (span:Source.span,message) =>
        let val (line,column)=Source.lineCol (source,#start span)
        in {severity="error",file=file,start= #start span,stop= #stop span,line=line,column=column,message=message} end)
        (CompilerSyntax.problems snapshot) end
  end

  structure Workspace =
  struct
    type t=W.t
    type target=W.target
    fun find (request as {file,...})=guard file (fn () => W.find request)
    fun read (request as {file,...})=guard file (fn () => W.parse request)
    val candidates=W.candidates
    fun root (workspace : t)= #root workspace
    fun libraryRoots (workspace : t)= #libraryRoots workspace
    fun targets (workspace : t)= #targets workspace
    (* where a compile of file keeps its store (StorePolicy.directory), where
       it is there: an analysis makes none *)
    fun store {file,windows}=
      let fun there dir=if (OS.FileSys.isDir dir handle OS.SysErr _ => false) then SOME dir else NONE
      in case OS.Process.getEnv "RUNE_CACHE" of
           SOME "" => NONE
         | SOME dir => there dir
         | NONE => there (StorePolicy.storeIn (getOpt (W.rootOf {file=file,windows=windows},OS.Path.dir file))) end
  end

  structure Project =
  struct
    structure P=CompilerProject
    type source={file:string,annotations:string list,mode:string,ordinal:int}
    type input={file:string,text:string,mode:string,kind:string,revision:string}
    type buildReference=CompilerBuildQuery.reference
    type pathCompletion=CompilerBuildQuery.completion
    type buildLink=CompilerBuildQuery.link
    datatype t=Project of {owner:unit ref,plan:P.plan,sources:source list,inputs:input list,fingerprint:string,scope:W.scope}
    fun sources (Project {sources,...})=sources
    fun inputs (Project {inputs,...})=inputs
    fun libraries (Project {plan,...})= #libraries plan
    fun exports (Project {plan,...})=
      case #steps plan of
        [P.SLibrary (es,_)] => SOME (List.map (fn (k,n) => {kind=case k of BuildFile.Str => "structure" | BuildFile.Sig => "signature"
                                                                    | BuildFile.Fun => "functor" | BuildFile.Ty => "type"
                                                                    | BuildFile.Fix => "fixity",name=n}) es)
      | _ => NONE
    fun fingerprint (Project {fingerprint,...})=fingerprint
    fun buildSyntax (request as {file,...})=guard file (fn () => C.owned (fn () =>
      let val result=CompilerBuildQuery.inspect request
      in {references= #references result,diagnostics= #diagnostics result} end))
    fun buildLinks (Session {compiler=compiler as C.Session {config,...},...},{file,text,variables,windows})=
      guard file (fn () => C.owned (fn () =>
        (C.checked compiler;BuildFile.variables:=StringMap.fromList variables;
         CompilerBuildQuery.links {file=file,text=text,windows=windows,lib= #lib config})))
    fun pathCompletions (Session {compiler=compiler as C.Session {config,...},...},
                         {file,text,offset,variables,windows})=guard file (fn () => C.owned (fn () =>
      let val ()=C.checked compiler
          val bindings=StringMap.fromList variables
          val ()=BuildFile.variables:=bindings
      in CompilerBuildQuery.completions {file=file,text=text,offset=offset,variables=StringMap.toList bindings,
           windows=windows,lib= #lib config} end))
    fun readHolding (Session {compiler=compiler as C.Session {config,token,...},mode},{file,workspace,variables,overlays,windows},
                     {held,read}) =
      guard file (fn () => C.owned (fn () =>
        let
          val ()=C.checked compiler
          val ()=(Error.silent:=true;Error.keep:=true;Error.kept:=[])
          val ()=BuildFile.variables:=StringMap.fromList variables
          val overlays=List.map (fn {file,text} => (P.inputKey windows file,text)) overlays
          fun fileId path = SOME (OS.FileSys.fileId path) handle OS.SysErr _ => NONE
          val overlayIds=List.map (fn (file,text) => (file,text,fileId file)) overlays
          fun load (mode,path) =
            let val key=P.inputKey windows path
                val id=fileId path
                fun matches (file,_,other) = file=key orelse
                  (case (id,other) of (SOME a,SOME b) => OS.FileSys.compare (a,b)=EQUAL | _ => false)
                val found=List.filter matches overlayIds
            in case found of
               [] => (case held path of
                 SOME text => let val source=Source.fromStringIn (mode,path,text) in Source.register source;source end
               | NONE => let val source=Source.load (mode,path) in read (path,#text source);source end)
             | (_,text,_) :: rest =>
                if List.exists (fn (_,other,_) => other<>text) rest then invalid "multiple open overlays refer to the same project input"
                else let val source=Source.fromStringIn (mode,path,text)
                     in Source.register source;source end end
          fun build path =
            let val source=load (Source.Ascii,path)
            in {text= #text source,revision=Pickle.hash ("ascii:" ^ #text source)} end
          val plan=P.plan {file=file,windows=windows,readBuild=build}
          val inputs=List.map (fn {path,text,revision} =>
            {file=path,text=text,revision=revision,mode="ascii",kind="build"}) (#inputs plan)
          val units=P.units (#steps plan)
          val sources=ListPair.map (fn ((path,annotations),ordinal) =>
            {file=path,annotations=annotations,mode=Source.modeName (P.modeOf (mode,annotations)),ordinal=ordinal})
            (units,List.tabulate (length units,fn i => i))
          val writer=Pickle.writer ()
          fun text value=Pickle.string (writer,value)
          val ()=List.app text [Config.identity,#target config,Source.modeName mode,
            getOpt (#lib config,""),Bool.toString windows,Bool.toString (#allowPrim config),
            Bool.toString (#noInline (#functors config)),Elaborate.overloadModeName (#overloading (#language config)),
            Elaborate.freeModeName (#freeTyvars (#language config)),Bool.toString (#orPatterns (#language config))]
          val ()=Pickle.list Pickle.string (writer,#libraries config)
          val ()=List.app (fn ({file,annotations,mode,...}:source) =>
            (text file;text mode;Pickle.list Pickle.string (writer,annotations))) sources
          val ()=List.app (fn ({file,text=body,mode,kind,...}:input) =>
            (text file;text mode;text kind;text body)) inputs
          val ()=Pickle.list Pickle.string (writer,#libraries plan)
          val scope=W.ofBuild {file=file,workspace=workspace,lib= #lib config,windows=windows}
          val ()=text (#root scope)
          val ()=Pickle.list Pickle.string (writer,#libraries scope)
        in Project {owner=token,plan=plan,sources=sources,inputs=inputs,fingerprint=Pickle.hash (Pickle.contents writer),scope=scope} end
        handle CompilerProject.Invalid message => invalid message
             | Error.CompileError (span,message) => raise Failed [C.sourceError ("error",span,message)]))
    fun read (session,request)=readHolding (session,request,{held=fn _ => NONE,read=fn _ => ()})
  end

  structure Analysis =
  struct
    structure A=CompilerAnalysis
    datatype t=Analysis of {analysis:A.t,mode:Source.mode,owner:unit ref,lib:string option}
    type snapshot=A.snapshot
    type checkpoint=A.checkpoint
    type input=A.input
    type location=A.location
    type occurrence=A.occurrence
    type fact=A.fact
    type typeDefinition=A.typeDefinition
    type candidate=A.candidate
    type call=A.call
    type typeHint=A.typeHint
    type observation=A.observation
    exception Cancelled=A.Cancelled
    exception Busy=A.Busy
    fun create (Session {compiler=compiler as C.Session {token,config,...},mode},{context}) =
      Analysis {analysis=A.new (compiler,context),mode=mode,owner=token,lib= #lib config}
    fun close (Analysis {analysis,...})=A.close analysis
    fun observe (Analysis {analysis,...},callback)=A.observe(analysis,callback)
    fun focus (Analysis {analysis,...},files)=A.focus(analysis,files)
    type pool=A.pool
    val pool=A.pool
    fun share (Analysis {analysis,...},value)=A.share(analysis,value)
    fun store (Analysis {analysis,...},value)=A.store(analysis,value)
    fun lazy (Analysis {analysis,...},value)=A.lazy(analysis,value)
    fun compact (Analysis {analysis,...})=A.compact analysis
    fun checkpoint (Analysis {analysis,...})=A.checkpoint analysis
    fun restore (Analysis {analysis,...},checkpoint)=guard "" (fn () => A.restore (analysis,checkpoint))
    fun check (Analysis {analysis,mode,owner,lib},{project,inputs,cancelled}) = guard "" (fn () =>
      let fun normalize (input:input):input=
            {file= #file input,text= #text input,mode=Source.modeName (CompilerProject.modeOf
              (case Source.modeNamed (#mode input) of SOME mode => mode
               | NONE => if #mode input="" then mode else invalid "unknown analysis source mode",#annotations input)),
             annotations= #annotations input,revision= #revision input}
          val inputs=List.map normalize inputs
          val (steps,fingerprint,libraries,scope,building,view)=case project of NONE =>
              (List.map (fn input:input => CompilerProject.SUnit (#file input,#annotations input)) inputs,NONE,[],
               W.ofFiles {file=case inputs of first :: _ => #file first | [] => ".",workspace=NONE,lib=lib,windows=W.onWindows ()},NONE,NONE)
            | SOME (Project.Project {owner=projectOwner,plan,sources,fingerprint,scope,...}) =>
                let val ()=if owner=projectOwner then () else invalid "project belongs to another compiler context"
                    val ()=if length inputs=length sources then () else invalid "analysis input count differs from the project"
                    val ()=ListPair.app (fn (input:input,source:Project.source) =>
                      if #file input= #file source andalso #mode input= #mode source andalso #annotations input= #annotations source
                      then () else invalid "analysis inputs differ from the project's ordered source occurrences") (inputs,sources)
                in (#steps plan,SOME fingerprint,#libraries plan,scope,Option.map #path (List.find (fn _ => true) (#inputs plan)),#view plan) end
      in A.check (analysis,{inputs=inputs,steps=steps,project=fingerprint,libraries=libraries,scope=scope,building=building,view=view,
           cancelled=cancelled}) end)
      handle Error.CompileError (span,message) => raise Failed [C.sourceError ("error",span,message)]
    fun id (snapshot:snapshot)= #id snapshot
    fun context (snapshot:snapshot)= #context snapshot
    fun project (snapshot:snapshot)= #project snapshot
    fun inputs (snapshot:snapshot)= #inputs snapshot
    val unitAt=A.unitAt
    val syntaxAt=A.syntaxAt
    fun dependencies (snapshot:snapshot)= #dependencies snapshot
    fun diagnostics (snapshot:snapshot)= #diagnostics snapshot
    val occurrences=A.occurrences
    val occurrencesIn=A.occurrencesIn
    val implementationsOf=A.implementationsOf
    val versionOf=A.versionOf
    val interfaceOf=A.interfaceOf
    val types=A.types
    val facts=A.facts
    val factsIn=A.factsIn
    fun work (snapshot:snapshot)={checked= #checked snapshot,reused= #reused snapshot}
    fun route (snapshot:snapshot)= #route snapshot
    val typeAt=A.typeAt
    val typeAtOccurrence=A.typeAtOccurrence
    val typeHints=A.typeHints
    val visibleAt=A.visibleAt
    val signatureAt=A.signatureAt
    val completionAt=A.completionAt
    val documentationAt=A.documentationAt
  end
end
