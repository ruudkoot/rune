(* Native code of a program linked of units (`--native`; docs/native.md):
   the program of rprolog, rscheme and rlisp, a unit of its own linked with
   the units of a support layer, which is kept as bytecode. The Low of each
   unit compiled in this process is kept until its program is linked, then
   renumbered as the link renumbered its code and given to the native back
   end (MidPipeline.nativeHook) with the whole program's code. The other
   units' functions are functions the back end leaves: the JIT's.

   Area: Compiler and languages *)
signature MID_NATIVE =
sig
  (* `sessionCode {identity, low}` is the code of the unit `identity`,
     made of its Low, `low` (`MidPipeline.sessionCode`). With `--native`,
     `low` is kept for the link of its program; without it, nothing keeps
     it while its code is made. *)
  val sessionCode : {identity : string, low : Low.program} -> Link.sessionCode

  (* `linked prog` gives the back end the units kept, as `prog`, the
     program last linked (`Link.program`), has them. Without `--native`, or
     where no unit was kept, it does nothing. *)
  val linked : Code.program -> unit

  (* `write (out, error)` writes, with `--native`, the native code made of
     the program in the file `out`: beside it where it is `P.rbc`, else an
     executable over it.

     Raises: `error why` where none can be made; `out` is removed then. *)
  val write : string * (string -> exn) -> unit
end

(* Implements: MID_NATIVE *)
structure MidNative : MID_NATIVE =
struct
  (* the units kept, the last first, each with the index in its code of
     every global its Low names by stamp *)
  val kept : {identity : string, low : Low.program, globals : int IntMap.map} list ref = ref []
  val () = CompilerState.cellRoot ("MidNative.kept", kept)

  fun sessionCode {identity : string, low : Low.program} : Link.sessionCode =
    if !CompilerSettings.native then
      let val sc = MidPipeline.sessionCode low
      in kept := {identity = identity, low = low, globals = !Code.globals} :: !kept; sc end
    else MidPipeline.sessionCode low

  (* the numbers of xs from 0 by their keys, the first of a key *)
  fun numbered (key : 'a -> string) (xs : 'a list) : int StringMap.map =
    #2 (List.foldl (fn (x, (i, m)) =>
                      let val k = key x
                      in (i + 1, if StringMap.member (m, k) then m else StringMap.insert (m, k, i)) end)
                   (0, StringMap.empty) xs)

  (* The program's code with each inlined frame of a function in `ours` the
     first frame the same as it, and those frames' numbers by their keys: a
     position of Low finds its frame by its key (NativeBackend), where the
     link keeps every unit's frames apart. *)
  fun oneOfEach (ours : unit IntMap.map, prog : Code.program) : Code.program * int StringMap.map =
    let
      val first = Array.array (List.length (#inlines prog) + 1, 0)
      val (_, index) =
        List.foldl (fn ((name, f, line, col, parent), (i, m)) =>
                      let val key = Code.inlineKey (name, f, line, col, Array.sub (first, parent))
                      in
                        case StringMap.find (m, key) of
                          SOME j => (Array.update (first, i, j); (i + 1, m))
                        | NONE => (Array.update (first, i, i); (i + 1, StringMap.insert (m, key, i)))
                      end)
                   (1, StringMap.empty) (#inlines prog)
      fun item (Code.Pos (f, line, col, j)) = Code.Pos (f, line, col, Array.sub (first, j))
        | item it = it
      fun func (f as {id, nlocals, code, name, meta} : Code.func) : Code.func =
        if IntMap.member (ours, id)
        then {id = id, nlocals = nlocals, code = List.map item code, name = name, meta = meta} else f
    in
      ({consts = #consts prog, nglobals = #nglobals prog, funcs = List.map func (#funcs prog), files = #files prog,
        inlines = #inlines prog, nlabels = #nlabels prog, globalReps = #globalReps prog, expects = #expects prog}, index)
    end

  fun linked (prog : Code.program) : unit =
    case !kept of
      [] => ()
    | units =>
        let
          val places = List.foldl (fn ((u, p), m) => StringMap.insert (m, u, p)) StringMap.empty (!Link.placed)
          val () = (kept := []; Link.placed := [])
          (* a global the code has not, which nothing read, is no global *)
          fun placed {identity, low, globals} =
            case StringMap.find (places, identity) of
              NONE => []
            | SOME {func, global} =>
                Low.renumber {func = func,
                              global = fn g => case IntMap.find (globals, g) of SOME i => global i | NONE => ~1} low
          val low = List.concat (List.map placed (List.rev units))
          val ours = List.foldl (fn (f : Low.func, m) => IntMap.insert (m, #id f, ())) IntMap.empty low
          val (code, inlines) = oneOfEach (ours, prog)
        in
          (* the tables the back end reads a program's numbers in, as Code
             leaves them after a program compiled whole *)
          Code.constIndex := numbered Code.constKey (#consts prog);
          Code.fileIndex := numbered (fn f => f) (#files prog);
          Code.inlineIndex := inlines;
          Code.lastInline := ([], [], 0);
          Code.globals := List.foldl (fn (i, m) => IntMap.insert (m, i, i)) IntMap.empty
                                     (List.tabulate (#nglobals prog, fn i => i));
          if List.null low then () else !MidPipeline.nativeHook (low, code)
        end

  fun write (out : string, error : string -> exn) : unit =
    if not (!CompilerSettings.native) then ()
    else !MidPipeline.nativeWrite out handle Fail why => raise error why
end
