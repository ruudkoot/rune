(* Dynamic modules (docs/units.md, Dynamic modules; the incremental roadmap's
   M9, D17 and D18): RuneDynamic is the boundary that a program's `_dynamic`
   and `_virtual` and a module's `_export` compile to. A module's top level
   ends by handing its slots, as a tuple, and the fingerprint of its
   signature's ABI to export; load runs the module's unit and takes what it
   handed, where the fingerprints agree. The slots cross as a function that
   gives them, cast to one that gives a unit and back (slots): the
   fingerprints say that the two sides give them the same type, and a cast
   of the slots themselves would say of a tuple that it is a unit, which no
   code that is made from it need treat as an object. *)
structure RuneDynamic =
struct
  exception Mismatch of string
  val cast = _prim "unsafe_cast" : 'a -> 'b
  type slots = unit -> unit
  fun crossing (slots : 'a) : slots = cast (fn () => slots)
  fun crossed (slots : slots) : 'a = (cast slots : unit -> 'a) ()
  (* what the module whose top level runs in a fiber has exported, by the
     fiber: another may load a module at the same time *)
  val self = _prim "fiber_self" : unit -> unit ref
  val exported : (unit ref * (string * slots)) list ref = ref []
  (* what the program's modules exported, by name, the last first: a virtual
     module's implementation is the one of its name (docs/build.md), and a
     virtual functor's, "functor NAME", the record of its function *)
  val named : (string * (string * slots)) list ref = ref []
  (* what a name is, in a message *)
  fun described (name : string) : string * string =
    if String.isPrefix "functor " name then ("functor", String.extract (name, 8, NONE)) else ("module", name)

  fun others (me, all) = List.filter (fn (fiber, _) => fiber <> me) all
  (* what the running fiber has exported last, which is taken from there *)
  fun taken () : (string * slots) option =
    let val me = self ()
    in
      RuneLock.change (exported, fn all =>
        (others (me, all), Option.map (fn (_, e) => e) (List.find (fn (fiber, _) => fiber = me) all)))
    end

  (* set (crossed slots) as one change for every other fiber, on this worker and
     on the others: a reader sees the slots of one module and never some of
     another's (docs/runtime.md, Workers) *)
  val alone = _prim "rt_alone" : bool -> unit
  fun atOnce (set : 'a -> unit, slots : slots) : unit =
    (alone true; set (crossed slots); alone false)
    handle e => (alone false; raise e)

  fun export (name : string, fingerprint : string, slots : 'a) : unit =
    let val me = self () val slots = crossing slots
    in
      RuneLock.change (exported, fn all => ((me, (fingerprint, slots)) :: others (me, all), ()));
      RuneLock.change (named, fn ns => ((name, (fingerprint, slots)) :: ns, ()))
    end

  fun take (name : string, fingerprint : string) : 'a =
    let val (kind, bare) = described name
    in
      case List.find (fn (n, _) => n = name) (!named) of
        SOME (_, (f, slots)) =>
          if f = fingerprint then crossed slots
          else raise Mismatch ("the implementation of the virtual " ^ kind ^ " " ^ bare ^ " implements another signature ("
                               ^ f ^ ") than the program wants (" ^ fingerprint ^ ")")
      | NONE => raise Mismatch ("the virtual " ^ kind ^ " " ^ bare ^ " has no implementation (implements " ^ bare
                                ^ " = ... end, before it in the build file, or a library whose header says implements)")
    end

  (* the unit at path run, and what it exported, where the fingerprints
     agree, as it is to be given to set, which sets the slots of the
     declaration *)
  fun run (path : string, fingerprint : string, set : 'a -> unit) : unit -> unit =
    let
      val _ = taken ()
      val () = Runtime.load path ()
    in
      case taken () of
        SOME (f, slots) =>
          if f = fingerprint then fn () => atOnce (set, slots)
          else raise Mismatch (path ^ " implements another signature (" ^ f ^ ") than the program wants (" ^ fingerprint ^ ")")
      | NONE => raise Mismatch (path ^ " exports no structure (_export)")
    end

  (* the declarations that loaded each file, the last first, as they load
     it again (run): NONE for one whose signature has an abstract type *)
  val loaded : (string * (unit -> unit -> unit) option) list ref = ref []

  fun load (path : string, fingerprint : string, reloadable : bool, set : 'a -> unit) : unit =
    (run (path, fingerprint, set) ();
     RuneLock.change (loaded, fn ls => ((path, if reloadable then SOME (fn () => run (path, fingerprint, set)) else NONE) :: ls, ())))

  (* Dynamic.reload: the file loaded again for every declaration that loaded
     it, and then, where it is what each of them wants, each declaration's
     slots set to the new module's *)
  fun reload (path : string) : unit =
    case List.filter (fn (p, _) => p = path) (!loaded) of
      [] => raise Mismatch (path ^ " was loaded by no _dynamic declaration")
    | ds =>
        if List.exists (fn (_, again) => not (isSome again)) ds
        then raise Mismatch (path ^ " is loaded through a signature with an abstract type, whose values the program holds"
                             ^ " could be of another representation in the new module: it is not reloaded")
        else List.app (fn set => set ()) (List.map (fn (_, again) => valOf again ()) (List.rev ds))
end

structure Dynamic : DYNAMIC =
struct
  exception Mismatch = RuneDynamic.Mismatch
  fun load file = Runtime.load file ()
  val reload = RuneDynamic.reload
end
