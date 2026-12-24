(* What a session keeps of a unit's functions that a later unit copies
   (Expand.importedValues; docs/units.md, The export basis): the bytes of
   the unit's basis until one copies the function, and nothing of what the
   unit declared for that basis; and types made in a table of their own
   (Ty.apart). *)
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
  fun kept (env, name) : Expand.kept =
    case StringMap.find (Env.vals env, name) of
      SOME (Env.Val {stamp, ...}) => (case StampTable.find (!Expand.importedValues, stamp) of
                                        SOME k => k
                                      | NONE => raise Fail (name ^ " is not kept for a later unit to copy"))
    | _ => raise Fail (name ^ " is no value")
  fun isRead k = case k of Expand.Read _ => true | Expand.Bytes _ => false

  fun session () =
    let
      val () = UnitBasis.startSession ()
      val () = (UnitBasis.startLazy false; UnitBasis.staticOnly := false; Elaborate.makesCode := true)
      val () = (Pass.whole := false; Pass.level := 1; CompilerSettings.target := "registers"; Env.beyond := Env.nowhere)
      val env = compile (Env.initial, "a.sml", "fun twice f x = f (f x)\nfun both f g x = (f x, g x)\n")
      fun declared () = size (!Expand.declaredValues) + size (!Expand.declaredBodies) + length (!Expand.declaredOrder)
      val () = need (declared () = 0, "a unit's functions stay after its basis is written")
      val () = need (not (isRead (kept (env, "twice"))) andalso not (isRead (kept (env, "both"))),
                     "a function no unit has copied is kept as read")
      val env = compile (env, "b.sml", "fun thrice f x = f (twice f x)\n")
      val () = need (isRead (kept (env, "twice")), "a function a unit has copied is not kept as read")
      val () = need (not (isRead (kept (env, "both"))), "a function the unit does not name is read")
      val () = need (not (isRead (kept (env, "thrice"))), "the unit's own is read")
      val () = need (declared () = 0, "the second unit's functions stay")
    in () end

  fun apart () =
    let
      val () = need (Ty.id (Ty.apart (fn () => Ty.tuple [Ty.var ~101])) <> Ty.id (Ty.tuple [Ty.var ~101]),
                     "a type made apart is in the table")
      val t = Ty.tuple [Ty.var ~102]
      val () = Ty.apart (fn () => raise Fail "") handle Fail _ => ()
    in need (Ty.id (Ty.tuple [Ty.var ~102]) = Ty.id t, "the table is lost where what is made apart raises") end

  fun main () =
    (CompilerState.withSession (CompilerState.session (), session);
     CompilerState.withSession (CompilerState.session (), apart);
     print "PASS compiler kept values: bytes until a unit copies them, nothing of what a unit declared\n")
end
val () = KeptValuesTests.main ()
