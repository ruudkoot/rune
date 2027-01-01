(* What a session keeps of a unit's functions that a later unit copies
   (Expand.importedValues; docs/units.md, The export basis): the bytes of
   the unit's basis, and nothing of what the unit declared for that basis
   nor of what a unit read to copy; types made in a table of their own
   (Ty.apart); and nothing of the types a unit was compiled through
   (Ty.forget), none of which is a part of a later one's. *)
structure KeptValuesTests =
struct
  fun need (ok, message) = if ok then () else raise Fail message
  (* a unit compiled after env's, its basis loaded: env after it *)
  fun compile (env, name, text) =
    let
      val file = Source.fromString (name, text)
      val () = Source.register file
      val (decs, fixity) = Parser.parseTokensWith (Lexer.tokenize file, Fixity.initial)
      val e = ref env
      val start = UnitBasis.begin (env, Fixity.initial)
      val () = Elaborate.elabTop (e, decs)
      val () = Elaborate.finish ()
      val {loaded, ...} = Pipeline.unitThrough {start = start, name = name, file = name, text = fn () => text, mode = Source.Ascii,
                                                decs = decs, delta = !Elaborate.lastDelta, fixity = fixity, used = [], fresh = false}
      val () = UnitBasis.bind loaded
    in Env.plus (env, #delta loaded) end
  fun size t = let val n = ref 0 in StampTable.app (fn _ => n := !n + 1) t; !n end
  fun kept (env, name) : bool =
    case StringMap.find (Env.vals env, name) of
      SOME (Env.Val {stamp, ...}) => isSome (StampTable.find (!Expand.importedValues, stamp))
    | _ => raise Fail (name ^ " is no value")
  fun begin () =
    (UnitBasis.startSession (); UnitBasis.startLazy false; UnitBasis.staticOnly := false; Elaborate.makesCode := true;
     Pass.whole := false; Pass.level := 1; CompilerSettings.target := "registers"; Env.beyond := Env.nowhere)

  fun session () =
    let
      val () = begin ()
      val env = compile (Env.initial, "a.sml", "fun twice f x = f (f x)\nfun both f g x = (f x, g x)\n")
      fun declared () = size (!Expand.declaredValues) + size (!Expand.declaredBodies) + length (!Expand.declaredOrder)
      val () = need (declared () = 0, "a unit's functions stay after its basis is written")
      val () = need (kept (env, "twice") andalso kept (env, "both"), "a function is not kept for a later unit to copy")
      val env = compile (env, "b.sml", "fun thrice f x = f (twice f x)\n")
      val () = need (kept (env, "twice") andalso kept (env, "thrice"), "a function is kept no more once a unit has copied it")
      val () = need (size (!Expand.readValues) = 0, "a function that a unit read to copy stays read")
      val () = need (declared () = 0, "the second unit's functions stay")
    in () end

  fun apart () =
    let
      val () = need (Ty.id (Ty.apart (fn () => Ty.tuple [Ty.var ~101])) <> Ty.id (Ty.tuple [Ty.var ~101]),
                     "a type made apart is in the table")
      val t = Ty.tuple [Ty.var ~102]
      val () = Ty.apart (fn () => raise Fail "") handle Fail _ => ()
    in need (Ty.id (Ty.tuple [Ty.var ~102]) = Ty.id t, "the table is lost where what is made apart raises") end

  (* units compiled one after another, each through types of its own -- a
     datatype of its function's, its name new at each -- that give a value
     of a type they all have: the table is as large after thirty as after
     three *)
  fun types () =
    let
      val () = begin ()
      val text = "fun f (x : int) = let datatype 'a t = A of 'a * 'a t | B in case A ((x, x), B) of A ((y, _), _) => y | B => 0 end\n"
      fun after (n, upTo, env) =
        if n = upTo then env else after (n + 1, upTo, compile (env, "u" ^ Int.toString n ^ ".sml", text))
      val env = after (0, 3, Env.initial)
      val few = Ty.nodes ()
      val _ = after (3, 30, env)
    in
      need (Ty.nodes () = few, "27 units more left " ^ Int.toString (Ty.nodes () - few) ^ " types in the table")
    end

  (* a type taken out of the table, as a part of a new one and beside one,
     is refused where that is looked at; kept, it is the one it was *)
  fun forgotten () =
    let
      fun refused f = (ignore (f ()); false) handle Error.Bug _ => true
      val () = Ty.mark true
      val t = Ty.tuple [Ty.var ~103]
      val () = Ty.forget ()
      val () = need (refused (fn () => Ty.arrow (t, t)), "a type is made of one the table has no more")
      val () = need (refused (fn () => Ty.equal (t, Ty.tuple [Ty.var ~103])), "a type is compared with one the table has no more")
      val () = Ty.mark true
      val t = Ty.tuple [Ty.var ~103]
      val () = (Ty.keep (); Ty.forget ())
    in need (Ty.equal (t, Ty.tuple [Ty.var ~103]), "a type kept is made again") end

  fun main () =
    (CompilerState.withSession (CompilerState.session (), session);
     CompilerState.withSession (CompilerState.session (), apart);
     CompilerState.withSession (CompilerState.session (), types);
     CompilerState.withSession (CompilerState.session (), forgotten);
     print "PASS compiler kept values: their bytes, nothing of what a unit declared or read, and none of the types it was compiled through\n")
end
val () = KeptValuesTests.main ()
