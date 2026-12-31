(* Visibility for scoped builds, shared by batch compilation and static
   analysis. These records switch visibility; they do not undo unification. *)
structure CompilerBuildContext =
struct
  type exports=(BuildFile.kind*string) list
  type snapshot={env:Env.env,fixity:Fixity.env,sigs:SigMatch.sigma StringMap.map,
    funs:Elaborate.funinfo StringMap.map,binders:string StringMap.map,declared:int,bound:int,changes:int}
  type delta={env:Env.env,directives:(string*Fixity.fixity) list,declared:(string*string) list,
    bound:string list,sigs:SigMatch.sigma StringMap.map,funs:Elaborate.funinfo StringMap.map,binders:string StringMap.map}
  (* A build file used: what it declared, the boundaries around its first use
     that are open, and whether one of them has closed, which a later use
     outside it then sees nothing of (replay). A boundary that closes before
     the plan ends is an `implements`, which exports nothing: a library's is
     around all of its plan, and a library is imported, never used *)
  type used={file:string,change:delta,within:int list,hidden:bool}
  (* What the units have declared so far, last first: changes, each one's
     environment, and declared, its functors and signatures (and of a unit's
     keys, UnitBasis.bindLog). What changed is what was declared, not what is
     otherwise than it was: a name can be bound to what it was, structure S =
     S, or to that under a narrower type. boundaries: the open ones, the
     innermost first *)
  type t={env:Env.env ref,fixity:Fixity.env ref,changes:Env.env list ref,declared:(string*string) list ref,boundaries:int list ref,
    next:int ref,used:used list ref}
  fun new (env,fixity):t={env=env,fixity=fixity,changes=ref [],declared=ref [],boundaries=ref [],next=ref 0,used=ref []}
  fun noteNames ({changes,declared,...}:t,env,funs,sigs)=
    (changes:=env :: !changes;
     declared:=List.map (fn n => ("fun",n)) funs @ List.map (fn n => ("sig",n)) sigs @ !declared)
  fun note (t,result:UnitBasis.result)=noteNames (t,#delta result,#funs result,#sigs result)
  fun snap ({env,fixity,changes,declared,...}:t):snapshot={env= !env,fixity= !fixity,sigs= !Elaborate.sigs,funs= !Elaborate.funs,
    binders= !UnitBasis.binders,declared=length (!declared),bound=length (!UnitBasis.bindLog),changes=length (!changes)}
  fun delta ({changes,declared,...}:t,before':snapshot,after:snapshot):delta=
    {env=List.foldr (fn (change,all) => Env.plus (all,change)) Env.empty
           (List.take (!changes,length (!changes)- #changes before')),
     directives=List.take (#list (#fixity after),length (#list (#fixity after))-length (#list (#fixity before'))),
     declared=List.rev (List.take (!declared,length (!declared)- #declared before')),
     bound=List.rev (List.take (!UnitBasis.bindLog,length (!UnitBasis.bindLog)- #bound before')),
     sigs= #sigs after,funs= #funs after,binders= #binders after}
  (* a change made at before', through exports: what was declared since is
     then what they let out *)
  fun apply ({env,fixity,changes,declared,...}:t,before':snapshot,change:delta,exports) =
    let fun visible (kind,name)=case exports of NONE => true | SOME values => List.exists (fn value => value=(kind,name)) values
        val Env.Env {vals,tys,strs,...}= #env change
        val exported=Env.make {origins=Env.origins (#env change),vals=if isSome exports then StringMap.empty else vals,
          tys=StringMap.filteri (fn (n,_) => visible (BuildFile.Ty,n)) tys,
          strs=StringMap.filteri (fn (n,_) => visible (BuildFile.Str,n)) strs}
        fun keyVisible key=case String.fields (fn c => c= #" ") key of
          ["s",name] => visible (BuildFile.Str,name) | ["t",name] => visible (BuildFile.Ty,name)
        | ["sig",name] => visible (BuildFile.Sig,name) | ["fun",name] => visible (BuildFile.Fun,name)
        | ["fix",name] => visible (BuildFile.Fix,name)
        | _ => not (isSome exports)
        fun named (kind,map,base)=List.foldl (fn ((k,n),base) =>
          if k=kind andalso visible ((if kind="sig" then BuildFile.Sig else BuildFile.Fun),n) then
            (case StringMap.find (map,n) of SOME value => StringMap.insert (base,n,value) | NONE => base) else base) base (#declared change)
        fun noted (new,log,was)=List.revAppend (new,List.drop (log,length log-was))
    in env:=Env.plus (#env before',exported);
       fixity:=Fixity.extend (#fixity before',List.filter (fn (n,_) => visible (BuildFile.Fix,n)) (#directives change));
       Elaborate.sigs:=named ("sig",#sigs change,#sigs before');
       Elaborate.funs:=named ("fun",#funs change,#funs before');
       UnitBasis.binders:=List.foldl (fn (key,base) => if keyVisible key then
         (case StringMap.find (#binders change,key) of SOME id => StringMap.insert (base,key,id) | NONE => base) else base)
         (#binders before') (#bound change);
       changes:=noted ([exported],!changes,#changes before');
       declared:=noted (List.filter (fn (kind,n) => keyVisible (kind ^ " " ^ n)) (#declared change),!declared,#declared before');
       UnitBasis.bindLog:=noted (List.filter keyVisible (#bound change),!UnitBasis.bindLog,#bound before')
    end

  (* a name's key (UnitBasis.binders) by its kind, and back *)
  fun kindKey k=case k of BuildFile.Str => "s" | BuildFile.Ty => "t" | BuildFile.Sig => "sig"
                        | BuildFile.Fun => "fun" | BuildFile.Fix => "fix"
  fun keyKind k=case k of "s" => SOME BuildFile.Str | "t" => SOME BuildFile.Ty | "sig" => SOME BuildFile.Sig
                        | "fun" => SOME BuildFile.Fun | "fix" => SOME BuildFile.Fix | _ => NONE
  (* What a change declares, by each name's key: the units' own say (bound),
     from the cache too, and where no unit is made, --typecheck-only, what its
     environment and its noted names do. A name's binding can be the one it
     had, `structure List = List`, which only the first shows. *)
  fun declaredBy (change:delta) : (string*string) list =
    let val Env.Env {tys,strs,...}= #env change
        val keys=List.mapPartial (fn key => case String.fields (fn c => c= #" ") key of
            [kind,name] => if isSome (keyKind kind) then SOME (kind,name) else NONE
          | _ => NONE) (#bound change)
    in keys @ #declared change @ List.map (fn n => ("s",n)) (StringMap.keys strs)
       @ List.map (fn n => ("t",n)) (StringMap.keys tys) @ List.map (fn (n,_) => ("fix",n)) (#directives change) end

  (* ---- boundaries, and what a second use sees through them (docs/build.md,
     D8) ---- *)

  fun enter ({boundaries,next,...}:t):int =
    let val id= !next in next:=id+1;boundaries:=id :: !boundaries;id end
  (* the boundary over: a build file first used inside it is hidden outside
     it *)
  fun leave ({used,boundaries,...}:t,id:int)=
    (boundaries:=List.filter (fn other => other<>id) (!boundaries);
     used:=List.map (fn u as {file,change,within,...} =>
       if List.exists (fn other => other=id) within
       then {file=file,change=change,within=List.filter (fn other => other<>id) within,hidden=true}
       else u) (!used))
  fun record ({used,boundaries,...}:t,file,change)=
    used:={file=file,change=change,within= !boundaries,hidden=false} :: !used
  (* a build file used again: what its first use declared, or nothing where a
     boundary has closed around that use; false where it is the first *)
  fun replay (t as {used,...}:t,file) : bool =
    case List.find (fn u:used => #file u=file) (!used) of
      NONE => false
    | SOME ({hidden=true,...}:used) => true
    | SOME ({change,...}:used) =>
        (* a boundary around this use has declared it, as around the first *)
        (apply (t,snap t,change,NONE);true)

  (* Where units are loaded by need (a compile's warm path, an analysis that
     loads by need) the environment holds none of a unit taken without its
     basis, and what was bound is what the binders say (bound): of the types
     a boundary exports, the environment is the binders' units' *)
  fun bindersChange (change : delta, exports : exports) : delta =
    let
      val bound = List.foldl (fn (k, m) => StringMap.insert (m, k, ())) StringMap.empty (#bound change)
      val tys = List.foldl (fn ((BuildFile.Ty, n), m) =>
                               if not (StringMap.member (bound, "t " ^ n)) then m
                               else (case UnitBasis.boundType n of SOME t => StringMap.insert (m, n, t) | NONE => m)
                             | (_, m) => m) StringMap.empty exports
    in
      {env = Env.make {vals = StringMap.empty, tys = tys, strs = StringMap.empty, origins = StringMap.empty},
       directives = #directives change, declared = #declared change, bound = #bound change, sigs = #sigs change,
       funs = #funs change, binders = #binders change}
    end

  (* What is wrong with a boundary's exports, if anything, change being what
     its inside declared. An export names what a file inside it declares, or
     a build file used there (D6): a name that was only in scope is not the
     library's, a client has it anyway, and a library that means to pass one
     on declares it, `structure List = List`. And `type` is a type
     abbreviation's, as the index asks: through a datatype's it would lend its
     constructors to a replication, which the boundary hides. *)
  fun exportProblem (change:delta,exports:exports) : string option =
    let
      val found=List.foldl (fn ((kind,name),all) => StringMap.insert (all,kind ^ " " ^ name,())) StringMap.empty (declaredBy change)
      fun kindName k=case k of BuildFile.Str => "structure" | BuildFile.Sig => "signature"
                             | BuildFile.Fun => "functor" | BuildFile.Ty => "type" | BuildFile.Fix => "fixity"
      fun declared (kind,name)=StringMap.member (found,kindKey kind ^ " " ^ name)
      fun problem (kind,name)=
        if not (declared (kind,name))
        then SOME ("a library exports " ^ kindName kind ^ " " ^ name ^ ", which no source declares")
        else
          case (kind,StringMap.find (Env.tys (#env change),name)) of
            (BuildFile.Ty,SOME (Env.TyStr {cons=_ :: _,...})) =>
              SOME ("a library exports type " ^ name ^ ", which is a datatype: a `type` export is a type abbreviation's")
          | _ => NONE
    in List.foldl (fn (e,found) => case found of SOME _ => found | NONE => problem e) NONE exports end
end
