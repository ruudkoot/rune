(* The native back end's driver (docs/plans/performance/
   ir-and-optimization.md, M13): where --native asks, the Low of a whole
   program and its register code (MidPipeline.nativeHook, after
   Regs.program: the hook's place, variant 2 of the milestone) made into an
   image of x86-64 code -- each function selected, allocated and, from
   level 2 of the lint, checked; those it takes emitted, again without any
   whose emission fails -- and the image written beside the program's file
   once that is written (MidPipeline.nativeWrite), named by the file's hash.
   A function the back end does not take is left to the JIT. The stage is
   "native" for --pass-stats; RUNE_NATIVE_STATS=1 says what it took, 2 why
   it left each function it left. RUNE_NATIVE_ONLY=LO-HI makes functions LO
   to HI alone, =odd or =even every other one, as runevm's --jit-only does,
   and =~K all but K:
   for finding by halving a function whose code is wrong, and for calls
   and returns between native code and the JIT's both ways. *)
structure NativeBackend =
struct
  structure L = Low
  open NativeItems

  (* What the driver asks of a machine's back end: its selection, its
     registers and spills, its emission and layout, how many places of the
     return area its convention has registers for, and how its landings lie
     (NATIVE_MACHINE), and the flag its images carry (aot.c); forget lets go
     of what these keep of the last function and the program. *)
  type ('env, 'fixup) machine =
    {select : progInfo * L.func -> {items : 'env item vector, positions : places, handlers : int list, nblocks : int},
     spills : 'env NativeAlloc.target,
     emitter : unit -> progInfo * int * int * int * (int -> bool) * places * 'env NativeAlloc.alloc -> 'fixup fnOut,
     layout : 'fixup fnOut list -> {code : Word8Vector.vector, placed : (int * 'fixup fnOut) list, stubs : (string * int * int) list,
                                    helpers : (int * string) list, reals : (int * int) list, slotBase : int,
                                    slotRefs : NativeObject.slot_reference list},
     forget : unit -> unit, maxResultRegs : int, oddLandings : bool, flag : int}
  structure SelectX64 = NativeSelectFn (NativeX64)
  structure EmitX64 = NativeEmitFn (NativeX64)
  val x86_64 : (SelectX64.env, NativeX64.fixup) machine =
    {select = SelectX64.selectFunc, spills = SelectX64.spills,
     emitter = EmitX64.emitter, layout = EmitX64.layout,
     forget = fn () => (SelectX64.forget (); EmitX64.fresh ()), maxResultRegs = NativeX64.maxResultRegs,
     oddLandings = NativeX64.oddLandings, flag = 0}
  structure SelectA64 = NativeSelectFn (NativeA64)
  structure EmitA64 = NativeEmitFn (NativeA64)
  val aarch64 : (SelectA64.env, NativeA64.fixup) machine =
    {select = SelectA64.selectFunc, spills = SelectA64.spills,
     emitter = EmitA64.emitter, layout = EmitA64.layout,
     forget = fn () => (SelectA64.forget (); EmitA64.fresh ()), maxResultRegs = NativeA64.maxResultRegs,
     oddLandings = NativeA64.oddLandings, flag = 4}

  (* a position as Regs puts it into the code (Code.Pos: the file's index,
     line, column, the inlined frames' index), looked up and never added:
     NONE where the tables have it not *)
  type key = int * int * int * int
  fun posKey ((sp, frames) : L.pos) : key option =
    let
      fun file name = StringMap.find (!Code.fileIndex, name)
    in
      case Source.lineColOf sp of
        NONE => NONE
      | SOME (fl, line, col) =>
          case (file fl, Code.inlineFound frames) of
            (SOME f, SOME i) => SOME (f, line, col, i)
          | _ => NONE
    end
  (* the runs of pcs that a function's bytecode has of each position, in their order, in buckets by a hash of the position *)
  type regions = (key * (int * int) list ref) list array
  fun bucket (table : regions, (f, line, col, i) : key) =
    ((line mod 65536) * 61 + (col mod 65536) * 7 + i mod 65536 * 3 + f mod 65536) mod Array.length table
  fun runsAt (table : regions, k as (f, line, col, i) : key) : (int * int) list ref option =
    Option.map #2 (List.find (fn ((f', line', col', i'), _) => line' = line andalso col' = col andalso i' = i andalso f' = f)
                             (Array.sub (table, bucket (table, k))))

  (* Results in registers (D29 B): a function whose callers read places
     of the return area past its first result (Extra) gives the first four
     in registers (NATIVE_MACHINE.resultRegs) where every function that its
     return can reach is native code -- its callers' code reads them --
     and the area otherwise, as tier 2 and the interpreter read it. A
     return reaches the callers of a function through its tail calls, and
     through a return that passes on what the block's last call filled
     (LowLint.results): the functions so joined are a group, which gives
     its places one way, as many as any of its returns fills or any of its
     callers reads. A group with a tail call through a closure keeps the
     area: what its callee leaves in the registers is no value. *)
  type groups = {calls : (int * int) list, rootOf : int -> int, width : int array, closureTail : bool array,
                 members : int list array, callers : int list array}
  fun resultGroups (low : L.program) : groups =
    let
      val nf = 1 + List.foldl (fn (f : L.func, m) => Int.max (m, #id f)) 0 low
      val parent = Array.tabulate (nf, fn i => i)
      fun find i = let val p = Array.sub (parent, i)
                   in if p = i then i else let val r = find p in Array.update (parent, i, r); r end end
      val ctail = Array.array (nf, false)
      fun union (a, b) =
        if a < nf andalso b >= nf then Array.update (ctail, a, true)
        else if b < nf andalso a >= nf then Array.update (ctail, b, true)
        else if a >= nf orelse b >= nf then ()
        else let val ra = find a val rb = find b in if ra = rb then () else Array.update (parent, ra, rb) end
      val width = Array.array (nf, 0)
      val calls = ref []
      fun widen (g, k) = if g < nf andalso k > Array.sub (width, g) then Array.update (width, g, k) else ()
      fun func ({id, blocks, ...} : L.func) =
        List.app (fn ({instrs, transfer, ...} : L.block) =>
          let
            (* the call the Extras read after, and the block's last call *)
            fun scan ([], _, last) = last
              | scan (i :: rest, after, last) =
                  case i of
                    L.At _ => scan (rest, after, last)
                  | L.Def (x, L.CallK (g, _)) => (calls := (id, g) :: !calls; scan (rest, SOME g, SOME (x, g)))
                  | L.Def (_, L.Extra k) => ((case after of SOME g => widen (g, k) | NONE => ()); scan (rest, after, last))
                  | L.Def (_, L.Call _) => scan (rest, NONE, NONE)
                  | L.Def (_, L.CallN _) => scan (rest, NONE, NONE)
                  | _ => scan (rest, NONE, last)
            val last = scan (instrs, NONE, NONE)
          in
            case transfer of
              L.Return v => (case last of SOME (x, g) => if x = v then union (id, g) else () | NONE => ())
            | L.ReturnN vs => widen (id, List.length vs - 1)
            | L.TailCallK (g, _) => if g = id then () else union (id, g)
            | L.TailCall _ => Array.update (ctail, id, true)
            | L.TailCallN _ => Array.update (ctail, id, true)
            | _ => ()
          end) blocks
      val () = List.app func low
      val gw = Array.array (nf, 0) val gct = Array.array (nf, false)
      val mem = Array.array (nf, []) val cal = Array.array (nf, [])
      val () = Array.appi (fn (i, _) =>
                             let val r = find i
                             in Array.update (gw, r, Int.max (Array.sub (gw, r), Array.sub (width, i)));
                                if Array.sub (ctail, i) then Array.update (gct, r, true) else ();
                                Array.update (mem, r, i :: Array.sub (mem, r))
                             end) parent
      val () = List.app (fn (c, g) => if g < nf then let val r = find g in Array.update (cal, r, c :: Array.sub (cal, r)) end
                                      else ()) (!calls)
    in {calls = !calls, rootOf = find, width = gw, closureTail = gct, members = mem, callers = cal} end
  (* each function's places in registers, where isNative says which are native code *)
  fun resultRegsOf (most, {rootOf, width, closureTail, members, callers, ...} : groups, isNative : int -> bool) : int array =
    let
      val nf = Array.length width
      val ok = Array.tabulate (nf, fn r =>
                 rootOf r = r andalso Array.sub (width, r) > 0 andalso not (Array.sub (closureTail, r))
                 andalso List.all isNative (Array.sub (members, r)) andalso List.all isNative (Array.sub (callers, r)))
    in
      Array.tabulate (nf, fn g => let val r = rootOf g
                                  in if Array.sub (ok, r) then Int.min (Array.sub (width, r), most) else 0 end)
    end
  val resultRegsA : int array ref = ref (Array.array (0, 0))

  (* Whether a program can have more than one fiber, so that a call into C
     may give the worker to another: one names the primitive that spawns
     one, or takes in units while it runs, which may. (The one that parks
     says nothing: the end of a program names it, RuneExit.waits.) Asked of the bytecode, which of a program linked of units
     has every function, those of the units too that the code of
     another run is kept of (MidNative). RUNE_NATIVE_FIBERS=1 makes any
     program's code so, to measure what that costs and to test it. *)
  fun spawns (code : Code.program) =
    let
      val those = List.map Code.primIdx ["fiber_spawn", "rt_link"]
      fun names (Code.Op (oper, p :: _)) = (oper = RegCodes.PRIMPUSH orelse oper = RegCodes.PRIM) andalso List.exists (fn q => q = p) those
        | names _ = false
    in
      OS.Process.getEnv "RUNE_NATIVE_FIBERS" = SOME "1"
      orelse List.exists (fn (f : Code.func) => List.exists names (#code f)) (#funcs code)
    end

  fun progInfoOf (low : L.program, code : Code.program) : progInfo =
    let
      val arities = List.foldl (fn (f : L.func, m) => IntMap.insert (m, #id f, List.length (#params f))) IntMap.empty low
      (* the code laid out as Emit lays it out: the functions in order, each
         item its size; and each position's runs, of a function there is
         Low of (a program linked of units has it of some alone: MidNative),
         worked out as its code is made and kept of the last alone *)
      fun layout ([], _, ranges) = ranges
        | layout ((f : Code.func) :: fs, off, ranges) =
            let val stop = List.foldl (fn (Code.Pos _, at) => at | (it, at) => at + Code.itemSize it) off (#code f)
            in layout (fs, stop, IntMap.insert (ranges, #id f, (off, stop))) end
      val ranges = layout (#funcs code, 0, IntMap.empty)
      val codes = List.foldl (fn (f : Code.func, m) => if IntMap.member (arities, #id f) then IntMap.insert (m, #id f, #code f) else m)
                             IntMap.empty (#funcs code)
      fun regionsIn (off, items) =
        let
          fun walk ([], at, cur, acc) = close (cur, at, acc)
            | walk (it :: rest, at, cur, acc) =
                case it of
                  Code.Pos p => walk (rest, at, SOME (p, at), close (cur, at, acc))
                | _ => walk (rest, at + Code.itemSize it, cur, acc)
          and close (SOME (k, s), e, acc) = if e > s then (k, (s, e)) :: acc else acc
            | close (NONE, _, acc) = acc
        in
          let
            val runs = walk (items, off, NONE, [])
            val table : regions = Array.array (List.length runs + 1, [])
          in
            List.app (fn (k, r) =>
                        case runsAt (table, k) of
                          SOME rs => rs := r :: !rs
                        | NONE => let val b = bucket (table, k) in Array.update (table, b, (k, ref [r]) :: Array.sub (table, b)) end) runs;
            table
          end
        end
      val last = ref (~1, Array.array (1, []) : regions)
      fun regions g =
        if #1 (!last) = g then SOME (#2 (!last))
        else case (IntMap.find (codes, g), IntMap.find (ranges, g)) of
               (SOME items, SOME (off, _)) => let val m = regionsIn (off, items) in last := (g, m); SOME m end
             | _ => NONE
    in
      {arity = fn g => IntMap.find (arities, g),
       globalIx = fn g => case IntMap.find (!Code.globals, g) of SOME i => i | NONE => unsup "a global the code has not",
       constIx = fn c => StringMap.find (!Code.constIndex, Code.constKey c),
       primIx = Code.primIdx,
       nprog = List.length (#funcs code),
       fibers = spawns code,
       codeRange = fn g => case IntMap.find (ranges, g) of SOME r => r | NONE => unsup "a function with no code",
       resultRegs = fn g => if g >= 0 andalso g < Array.length (!resultRegsA) then Array.sub (!resultRegsA, g) else 0,
       pcRegions = fn (g, po) =>
                     case (po, regions g) of
                       (SOME p, SOME m) => (case posKey p of
                                              SOME k => (case runsAt (m, k) of SOME rs => !rs | NONE => [])
                                            | NONE => [])
                     | _ => []}
    end

  (* the size a function's cost is counted by: its blocks and definitions *)
  fun lowOpsOf (f : L.func) =
    List.foldl (fn ({instrs, ...} : L.block, n) => n + 1 + List.length (List.filter (fn L.Def _ => true | _ => false) instrs))
               0 (#blocks f)

  (* what RUNE_NATIVE_STATS asks for *)
  fun statsLevel () = case OS.Process.getEnv "RUNE_NATIVE_STATS" of
                        SOME s => (case Int.fromString s of SOME k => k | NONE => 1)
                      | NONE => 0
  val reasons : (string * int) list ref = ref []
  fun note (level, f : L.func, s) =
    let val k = case String.tokens (fn c => c = #":") s of k :: _ => k | [] => s
    in
      if level >= 2 then
        TextIO.output (TextIO.stdErr, "native: not " ^ Int.toString (#id f) ^ " " ^ #name f ^ ": " ^ s ^ "\n")
      else ();
      reasons := (case List.find (fn (r, _) => r = k) (!reasons) of
                    SOME _ => List.map (fn (r, n) => if r = k then (r, n + 1) else (r, n)) (!reasons)
                  | NONE => (k, 1) :: !reasons)
    end

  (* whether RUNE_NATIVE_ONLY leaves function g in *)
  fun onlyOf () : int -> bool =
    case OS.Process.getEnv "RUNE_NATIVE_ONLY" of
      NONE => (fn _ => true)
    | SOME "odd" => (fn g => g mod 2 = 1)
    | SOME "even" => (fn g => g mod 2 = 0)
    | SOME s =>
        case (String.isPrefix "~" s, List.map Int.fromString (String.fields (fn c => c = #"-") s)) of
          (false, [SOME lo, SOME hi]) => (fn g => lo <= g andalso g <= hi)
        | (true, [SOME k]) => (fn g => g <> ~ k)   (* all but one *)
        | _ => raise Error.Bug ("RUNE_NATIVE_ONLY is LO-HI, ~K, odd or even, not " ^ s)

  (* the instructions each phase took (Pass.instructions, where the
     process counts them), for RUNE_NATIVE_STATS: selection, allocation,
     the allocation's check, emission, the verifier and the image's layout *)
  val phases = Array.array (6, 0)
  fun phase (k, th) =
    let val i0 = !Pass.instructions ()
        val r = th ()
    in Array.update (phases, k, Array.sub (phases, k) + (!Pass.instructions () - i0)); r end

  (* a function selected and allocated, with the vregs' state its emission reads *)
  type 'env made = {fid : int, alloc : 'env NativeAlloc.alloc, nblocks : int, most : int, lowOps : int, positions : places,
               vstate : cls array * int array * bool array * int, handlers : int list, nparams : int}

  (* the most arguments a call of the function passes, whose places are
     above its frame (NativeEmit): of a tail call too, whose general path
     has them there first *)
  fun mostArgs ({blocks, ...} : L.func) : int =
    let
      fun instr (L.Def (_, L.CallK (_, xs)), m) = Int.max (List.length xs, m)
        | instr (L.Def (_, L.CallN (_, xs)), m) = Int.max (List.length xs, m)
        | instr (_, m) = m
      fun transfer (L.TailCallK (_, xs), m) = Int.max (List.length xs, m)
        | transfer (L.TailCallN (_, xs), m) = Int.max (List.length xs, m)
        | transfer (_, m) = m
    in List.foldl (fn ({instrs, transfer = t, ...} : L.block, m) => transfer (t, List.foldl instr m instrs)) 1 blocks end

  fun compileFunc ({select, spills, ...} : ('env, 'fixup) machine, level, info, f : L.func) : 'env made option =
    (resetV ();
     let
       val {items, positions, handlers, nblocks} = phase (0, fn () => select (info, f))
       val a = phase (1, fn () => NativeAlloc.allocate (spills, items, handlers, List.length (#params f)))
       val () = phase (2, fn () => Pass.checkAt ("native", 2)
                  (fn a => (NativeAlloc.bounded items; NativeAlloc.check (a, handlers))
                           handle NativeAlloc.CheckFailed m => raise Error.Bug ("the allocation of " ^ #name f ^ ": " ^ m)) a)
     in SOME {fid = #id f, alloc = a, nblocks = nblocks, most = mostArgs f, lowOps = lowOpsOf f, positions = positions,
              vstate = (!clsA, !originA, !tempA, !nv), handlers = handlers, nparams = List.length (#params f)} end)
    handle Unsupported s => (note (level, f, s); NONE)

  (* a function made, emitted *)
  fun emitMade (emit, info, isNative,
                {fid, alloc, nblocks, most, positions, vstate = (c, og, t, n), ...} : 'env made) : 'fixup fnOut =
    (clsA := c; originA := og; tempA := t; nv := n; emit (info, fid, nblocks, most, isNative, positions, alloc))

  (* the functions made, emitted, in their order; where one's emission
     fails, those whose code took it for native (a known call jumps into
     its code) are emitted again without it, until none fails *)
  fun emitAll ({emitter, ...} : ('env, 'fixup) machine, level, info, mades : 'env made list, byId : L.func IntMap.map) =
    let
      val emit = emitter ()
      fun one isNative (m : 'env made) =
        let
          val took = ref []
          fun isNative' g = isNative g andalso (took := g :: !took; true)
        in
          SOME (m, emitMade (emit, info, isNative', m), !took)
          handle Unsupported s => (note (level, valOf (IntMap.find (byId, #fid m)), s); NONE)
        end
      (* outs: the functions emitted, with those they took for native;
         todo: those to emit, with outs taken for native *)
      fun attempt (outs, todo : 'env made list) =
        let
          val set = List.foldl (fn (m : 'env made, s) => IntMap.insert (s, #fid m, ()))
                               (List.foldl (fn ((m : 'env made, _, _), s) => IntMap.insert (s, #fid m, ())) IntMap.empty outs) todo
          val results = List.map (fn m => (m, one (fn g => isSome (IntMap.find (set, g))) m)) todo
          val failed = List.foldl (fn ((m : 'env made, NONE), s) => IntMap.insert (s, #fid m, ()) | (_, s) => s) IntMap.empty results
          val all = outs @ List.mapPartial #2 results
        in
          if IntMap.isEmpty failed then all
          else
            let val (stale, keep) = List.partition (fn (_, _, took) => List.exists (fn g => isSome (IntMap.find (failed, g))) took) all
            in attempt (keep, List.map #1 stale) end
        end
      val order = List.foldl (fn ((m : 'env made), (k, s)) => (k + 1, IntMap.insert (s, #fid m, k))) (0, IntMap.empty) mades
      fun rank (m : 'env made) = valOf (IntMap.find (#2 order, #fid m))
    in
      List.map (fn (m, out, _) => (m, out)) (msort (fn ((a, _, _), (b, _, _)) => rank a < rank b) (attempt ([], mades)))
    end

  (* what the stage makes: the image, and where its slots begin and each
     reference to one, which an executable's object relocates
     (NativeObject), its functions and stubs with their names, and the
     lines of its code, worked out where they are asked for *)
  type native = {image : NativeImage.image, slotBase : int, slotRefs : NativeObject.slot_reference list,
                 pieces : NativeObject.piece list, source : unit -> NativeObject.source}

  (* The functions' names for the tools that read symbols: the name with no white space, which those tools end a
     symbol at (a functor's function is named "functor F"), and the
     function's index, since names repeat. *)
  fun plainName name = String.translate (fn c => if Char.isSpace c then "_" else String.str c) name
  fun symbolName (name, fid) = plainName name ^ "#" ^ Int.toString fid
  fun piecesOf (code : Code.program, placed : (int * 'fixup fnOut) list, stubs) : NativeObject.piece list =
    let
      val names = List.foldl (fn (f : Code.func, m) => IntMap.insert (m, #id f, #name f)) IntMap.empty (#funcs code)
      fun stub name = "rune_native_" ^ String.extract (name, 1, NONE)   (* Ssync, Sreload *)
    in
      List.map (fn (start, {fid, code = c, size, regEntry, depths, ...} : 'fixup fnOut) =>
                  let val name = case IntMap.find (names, fid) of SOME n => n | NONE => "?"
                  in {name = symbolName (name, fid), start = start, entry = regEntry, size = size, tables = Word8Vector.length c - size,
                      stack = NativeObject.Entered depths} end) placed
      @ List.map (fn (name, start, size) => {name = stub name, start = start, entry = 0, size = size, tables = 0,
                                             stack = NativeObject.Called {makesBase = name = "Sreload"}}) stubs
    end

  (* A place of a line table's rows, the last first: left out where it is
     the row's before, and in that row's place where that has no code. Line
     0 is of the file before it: gdb, which passes over its rows, ends a
     file's lines where it next sees another's, and would take one of
     another file for that end and leave the lines before it without. *)
  fun row ((at, (file, line, column)), acc : NativeObject.line list) =
    let
      val acc = case acc of {at = at', ...} :: rest => if at' = at then rest else acc | [] => []
      fun after file = {at = at, file = file, line = line, column = column} :: acc
    in
      case acc of
        {file = f, line = l, column = c, ...} :: _ =>
          if l = line andalso c = column andalso (f = file orelse line = 0) then acc else after (if line = 0 then f else file)
      | [] => after file
    end

  (* what .debug_info says of the bytecode of the functions that have no
     native code (NativeObject.bytecode): their names and their lines, as
     the bytecode's own table has them *)
  fun bytecodeOf ({codeRange, ...} : progInfo, code : Code.program, placed : (int * 'fixup fnOut) list) : NativeObject.bytecode =
    let
      val native = List.foldl (fn ((_, {fid, ...} : 'fixup fnOut), s) => IntMap.insert (s, fid, ())) IntMap.empty placed
      fun one (f : Code.func, (_, functions, rows)) =
        let val (start, stop) = codeRange (#id f)
        in
          if isSome (IntMap.find (native, #id f)) then (stop, functions, rows)
          else
            let
              val (_, rows) =
                List.foldl (fn (Code.Pos (file, line, column, _), (at, rows)) => (at, row ((at, (file + 1, line, column)), rows))
                             | (it, (at, rows)) => (at + Code.itemSize it, rows)) (start, row ((start, (1, 0, 0)), rows)) (#code f)
            in (stop, {name = symbolName (#name f, #id f), start = start, size = stop - start} :: functions, row ((stop, (1, 0, 0)), rows)) end
        end
      val (size, functions, rows) = List.foldl one (0, [], []) (#funcs code)
    in
      {size = size, functions = List.rev functions,
       files = case #files code of [] => ["rune"] | fs => fs, lines = List.rev rows}
    end

  (* the lines of the code, from its functions' rows (NativeEmit): the file,
     line and column its position starts at, an inlined function's in its
     own source, and line 0 for code of no position, and for what a
     function does before the place every call of it passes
     (NativeObject.piece), where its first line begins; the files as the
     compiler was given them, relative to the directory it runs in, and the
     unit named after the last of them that is no library's: the program's
     files run in their order in its top level, function 0 *)
  fun sourceOf (info : progInfo, code : Code.program, placed : (int * 'fixup fnOut) list) () : NativeObject.source =
    let
      val files : string list ref = ref []
      val nfiles = ref 0
      val index = ref StringMap.empty
      fun fileOf name =
        case StringMap.find (!index, name) of
          SOME k => k
        | NONE => (files := name :: !files; nfiles := !nfiles + 1; index := StringMap.insert (!index, name, !nfiles); !nfiles)
      fun place (NONE : L.pos option) = (1, 0, 0)
        | place (SOME (sp, _)) =
            case Source.lineColOf sp of
              SOME (name, line, col) => (fileOf name, line, col)
            | NONE => (1, 0, 0)
      (* A function begins at the place of its declaration (Lower.placeOf),
         or, where it has none, at the first place after it, or gdb would
         take its beginning for the last line of the function before. *)
      fun begun ((at, NONE) :: (_, SOME p) :: rest) = (at, SOME p) :: rest
        | begun rows = rows
      val rows = List.foldl (fn ((start, {rows, regEntry, ...} : 'fixup fnOut), acc) =>
                               List.foldl (fn ((at, p), acc) => row ((start + Int.max (at, regEntry), place p), acc))
                                          (if regEntry > 0 then row ((start, (1, 0, 0)), acc) else acc) (begun rows)) [] placed
      fun ofLibrary f = case !CompilerSettings.libDir of SOME d => String.isPrefix d f | NONE => false
      val unit = case List.find (not o ofLibrary) (!files) of
                   SOME f => f
                 | NONE => (case !files of f :: _ => f | [] => "rune")
      val files = case !files of [] => [unit] | fs => List.rev fs   (* (a row names one) *)
    in
      {unit = unit, directory = OS.FileSys.getDir (),
       files = files, lines = List.rev rows, bytecode = bytecodeOf (info, code, placed)}
    end

  (* the image of a program, all but the hash and size of its file *)
  fun imageOf (machine as {layout, maxResultRegs, oddLandings, flag, emitter, ...} : ('env, 'fixup) machine)
              (low : L.program, code : Code.program) : native option =
    let
      val level = statsLevel ()
      val funcs = #funcs code
      val nprog = List.length funcs
      (* the bytecode's functions numbered by Low's ids, densely (a whole
         program), each with its arity in the representations section *)
      val whole = #2 (List.foldl (fn (f : Code.func, (i, ok)) => (i + 1, ok andalso #id f = i andalso isSome (#meta f))) (0, true) funcs)
    in
      if not whole then NONE
      else
        let
          val info = progInfoOf (low, code)
          val () = (reasons := []; Array.modify (fn _ => 0) phases)
          val byId = List.foldl (fn (f : L.func, m) => IntMap.insert (m, #id f, f)) IntMap.empty low
          val only = onlyOf ()
          val groups = resultGroups low
          (* (of a program linked of units, Low has some functions alone: MidNative) *)
          fun native g = only g andalso IntMap.member (byId, g)
          val () = resultRegsA := resultRegsOf (maxResultRegs, groups, native)
          (* the verifier (D9), from level 2 of the lint *)
          fun verified (m : 'env made, out : 'fixup fnOut) =
            (phase (4, fn () => Pass.checkAt ("nativeverify", 2)
               NativeVerify.func {name = #name (valOf (IntMap.find (byId, #fid m))), items = #items (#alloc m),
                                  nslots = #nslots (#alloc m), nraw = #nraw (#alloc m), handlers = #handlers m, nparams = #nparams m,
                                  codeRange = #codeRange info (#fid m),
                                  oddLandings = oddLandings, out = out});
             ((#lowOps m, #nraw (#alloc m) > 0), out))
          fun leftOut () = List.app (fn f : L.func => if only (#id f) then () else note (level, f, "left out by RUNE_NATIVE_ONLY")) low
          (* each function made, emitted and dropped but for its code before
             the next, every one taken for native: what a program comes to
             but where the back end leaves a function to the interpreter
             (NONE), and what settles it below would come to then. Kept
             until all were made, those of a large program are most of what
             its compile has in memory at its peak. *)
          fun inTurn () =
            let
              val emit = emitter ()
              fun go ([], acc) = SOME (List.rev acc)
                | go ((f : L.func) :: fs, acc) =
                    if not (only (#id f)) then go (fs, acc)
                    else
                      case compileFunc (machine, 0, info, f) of
                        NONE => NONE
                      | SOME m =>
                          case SOME (phase (3, fn () => emitMade (emit, info, native, m))) handle Unsupported _ => NONE of
                            NONE => NONE
                          | SOME out => go (fs, verified (m, out) :: acc)
            in go (low, []) end
          (* the results in registers as the functions made say: where a
             function of a group was not made, the group's functions and
             their callers made again with the area, until none changes --
             before the emission, then after it as the functions emitted say *)
          val order = List.foldl (fn (f : L.func, (k, s)) => (k + 1, IntMap.insert (s, #id f, k))) (0, IntMap.empty) low
          fun rank (m : 'env made) = valOf (IntMap.find (#2 order, #fid m))
          fun setOf fids = List.foldl (fn (g, s) => IntMap.insert (s, g, ())) IntMap.empty fids
          fun inSet s g = isSome (IntMap.find (s, g))
          fun changedOf rr' =
            Array.foldli (fn (g, k, s) => if k <> Array.sub (!resultRegsA, g) then IntMap.insert (s, g, ()) else s) IntMap.empty rr'
          (* the functions of the groups that changed, and their callers *)
          fun againOf changed =
            List.foldl (fn ((c, g), s) => if inSet changed g then IntMap.insert (s, c, ()) else s) changed (#calls groups)
          fun redo (ms : 'env made list, again) =
            msort (fn (a, b) => rank a < rank b)
                  (List.filter (fn m => not (inSet again (#fid m))) ms
                   @ List.mapPartial (fn m => if inSet again (#fid m)
                                              then compileFunc (machine, level, info, valOf (IntMap.find (byId, #fid m))) else NONE) ms)
          fun settleMade (ms : 'env made list) : 'env made list =
            let val rr' = resultRegsOf (maxResultRegs, groups, inSet (setOf (List.map #fid ms)))
                val changed = changedOf rr'
            in if IntMap.isEmpty changed then ms else (resultRegsA := rr'; settleMade (redo (ms, againOf changed))) end
          fun settle (ms : 'env made list) =
            let
              val outs = phase (3, fn () => emitAll (machine, level, info, ms, byId))
              val emitted = setOf (List.map (fn (m : 'env made, _) => #fid m) outs)
              val rr' = resultRegsOf (maxResultRegs, groups, inSet emitted)
              val changed = changedOf rr'
            in
              if IntMap.isEmpty changed then outs
              else
                (* those emitted, and those that failed for these groups alone, made again *)
                let val again = againOf changed
                in
                  resultRegsA := rr';
                  settle (settleMade (redo (List.filter (fn m => inSet emitted (#fid m) orelse inSet again (#fid m)) ms, again)))
                end
            end
          (* the functions' sizes in Low's operations, whether they have raw
             slots, and what each became *)
          val outs =
            case inTurn () of
              SOME outs => (leftOut (); outs)
            | NONE =>
                (reasons := []; leftOut ();
                 List.map verified
                   (settle (settleMade (List.mapPartial (fn f => if only (#id f) then compileFunc (machine, level, info, f) else NONE) low))))
          val {code = bytes, placed, stubs, helpers, reals, slotBase, slotRefs} =
            phase (5, fn () => layout (List.map #2 outs))
          val fs = List.map (fn (start, {fid, code = c, regEntry, frame, need, lands, syncs, sets, ...} : 'fixup fnOut) =>
                               {id = fid, start = start, size = Word8Vector.length c, regEntry = regEntry, frame = frame,
                                need = need, landings = lands, syncs = syncs, sets = sets}) placed
          val () =
            if level >= 1 then
              let
                val ops = List.foldl (fn (((k, _), _), n) => n + k) 0 outs
                val all = List.foldl (fn (f, n) => n + lowOpsOf f) 0 low
              in
                TextIO.output (TextIO.stdErr,
                  "native: " ^ Int.toString (List.length outs) ^ " of " ^ Int.toString (List.length low) ^ " functions, "
                  ^ Int.toString ops ^ " of " ^ Int.toString all ^ " Low operations, "
                  ^ Int.toString (Word8Vector.length bytes) ^ " bytes\n");
                if !Pass.instructions () >= 0 then
                  TextIO.output (TextIO.stdErr,
                    "native: instructions: "
                    ^ String.concatWith ", " (ListPair.map (fn (w, k) => w ^ " " ^ Int.toString (Array.sub (phases, k)))
                                                           (["select", "allocate", "check", "emit", "verify", "layout"],
                                                            List.tabulate (6, fn k => k))) ^ "\n")
                else ();
                List.app (fn (r, k) => TextIO.output (TextIO.stdErr, "native:   " ^ Int.toString k ^ " " ^ r ^ "\n"))
                         (msort (fn ((_, a), (_, b)) => a > b) (!reasons))
              end
            else ()
          (* flag 1: results in registers, which no frame begun in the
             interpreter reads; flag 2: C called by Windows's convention; the
             machine's; flag 8: raw slots, whose area the loader makes; and
             flag 16: made for fibers *)
          val inRegs = List.exists (fn (_, out : 'fixup fnOut) => #resultRegs info (#fid out) > 0) outs
          val raws = List.exists (fn ((_, raw), _) => raw) outs
          val image = {layoutKey = NativeLayout.layoutKey, programHash = 0, programSize = 0, nprog = nprog, funcs = fs,
                       code = bytes, helpers = helpers, reals = reals,
                       flags = flag + (if inRegs then 1 else 0) + (if !NativeTarget.windows then 2 else 0) + (if raws then 8 else 0)
                               + (if #fibers info then 16 else 0)}
        in
          Pass.checkAt ("nativeverify", 2) NativeVerify.image image;
          SOME {image = image, slotBase = slotBase, slotRefs = slotRefs, pieces = piecesOf (code, placed, stubs),
                source = sourceOf (info, code, placed)}
        end
    end

  (* the image made, until the program's file is written *)
  val pending : native option ref = ref NONE
  val () = CompilerState.cellRoot ("NativeBackend.pending", pending)
  (* why there is none where there can be none of this program: write's error *)
  val refused : string option ref = ref NONE
  val () = CompilerState.cellRoot ("NativeBackend.refused", refused)

  (* the stage's dump: the functions made, by the bytecode's names, and the
     helpers their code calls, a primitive's (P<index>) by its name *)
  (* the dump after the stage, its last line without its newline (Pass.stage adds one) *)
  fun show (program : Code.program) (i : native option) =
    case i of
      NONE => "no image: the program is not one whole"
    | SOME {image = {funcs, code, helpers, reals, nprog, ...}, pieces, ...} =>
        let
          fun hex k = IntInf.fmt StringCvt.HEX k
          fun hex' k = Int.fmt StringCvt.HEX k
          val names = List.foldl (fn (f : Code.func, m) => IntMap.insert (m, #id f, #name f)) IntMap.empty (#funcs program)
          fun helperName h =
            case (String.isPrefix "P" h, Int.fromString (String.extract (h, 1, NONE))) of
              (true, SOME n) => (case List.find (fn (_, k, _) => k = n) Prims.table of
                                   SOME (name, _, _) => "prim " ^ name
                                 | NONE => h)
            | _ => h
          (* how much of a function are tables, by where it starts *)
          val tables = List.foldl (fn ({start, tables, ...} : NativeObject.piece, m) => IntMap.insert (m, start, tables)) IntMap.empty pieces
          fun tablesAt start = getOpt (IntMap.find (tables, start), 0)
          fun landing sets ({offset, pc, mask, set} : NativeImage.landing) =
            "  landing +" ^ Int.toString offset ^ ": pc " ^ Int.toString pc ^ ", live " ^ hex mask
            ^ (if null sets then "" else " and past the 64th " ^ String.concatWith " " (List.map hex' (Vector.foldr op:: [] (List.nth (sets, set)))))
          fun func ({id, start, size, regEntry, frame, need, landings, sets, ...} : NativeImage.func) =
            ("function " ^ Int.toString id ^ " (" ^ (case IntMap.find (names, id) of SOME n => n | NONE => "?") ^ "): "
             ^ Int.toString (size - tablesAt start) ^ " bytes at " ^ Int.toString start
             ^ (case tablesAt start of 0 => "" | n => ", " ^ Int.toString n ^ " of tables")
             ^ (if regEntry >= 0 then ", register entry +" ^ Int.toString regEntry else "")
             ^ ", frame " ^ Int.toString frame ^ ", room " ^ Int.toString need)
            :: List.map (landing sets) landings
        in
          String.concatWith "\n"
            ((Int.toString (List.length funcs) ^ " of " ^ Int.toString nprog ^ " functions, "
              ^ Int.toString (Word8Vector.length code) ^ " bytes; helpers "
              ^ String.concatWith ", " (msort (fn (a, b) => a < b) (List.map (helperName o #2) helpers)) ^ "; "
              ^ Int.toString (List.length reals) ^ " reals")
             :: List.concat (List.map func funcs))
        end

  (* the machine the code is for: --native=TARGET's, else this one *)
  fun target () : string =
    case !CompilerSettings.nativeTarget of
      SOME t => t
    | NONE =>
        if Color.onWindows () then "x86_64-windows"
        else case List.find (fn (k, _) => k = "machine") (Posix.ProcEnv.uname ()) of
               SOME (_, "aarch64") => "aarch64-linux"
             | _ => "x86_64-linux"

  fun image "aarch64-linux" = imageOf aarch64
    | image _ = imageOf x86_64

  (* the tables of a large program, and of a large function that was its
     last, do not stay for the rest of a session *)
  fun forget () = (#forget x86_64 (); #forget aarch64 (); resetV (); resultRegsA := Array.array (0, 0))

  fun make (low : L.program, code : Code.program) : unit =
    (NativeTarget.windows := (target () = "x86_64-windows");
    refused := NONE;
    (pending :=
      Pass.stage {name = "native", showIn = NONE, show = show code, check = fn _ => (),
                  size = fn i => case i of SOME (n : native) => List.length (#funcs (#image n)) | NONE => 0}
                 (fn p => image (target ()) p handle TooLarge why => (refused := SOME why; NONE)) (low, code))
    handle e => (forget (); raise e);
    forget ())

  (* P.nat beside P.rbc *)
  fun nativePath (out : string) : string = String.substring (out, 0, size out - 4) ^ ".nat"

  fun readFile (path : string) : Word8Vector.vector =
    let val ins = BinIO.openIn path
    in BinIO.inputAll ins before BinIO.closeIn ins end

  (* The runtime an executable is linked with (Makefile, native-runtime,
     native-runtime-windows and native-runtime-aarch64): in --runtime's
     directory, else the build directory beside the library's
     (LIB/../build, as in the tree); for another target than Linux on
     x86-64, in the directory of its name there. It is the register VM as an
     archive, librunevm.a, and native-link.txt (scripts/native-link.sh,
     native-link-windows.sh): what the archive imports of the system's
     libraries. *)
  fun runtimeDir () : string =
    let
      val dir = case (!CompilerSettings.runtimeDir, !CompilerSettings.libDir) of
                  (SOME d, _) => d
                | (NONE, SOME lib) => OS.Path.mkCanonical (OS.Path.concat (lib, OS.Path.concat (OS.Path.parentArc, "build")))
                | (NONE, NONE) => "build"
    in case target () of "x86_64-linux" => dir | t => OS.Path.concat (dir, t) end

  (* the archive, and the table read by the target's linker *)
  fun runtime (dir : string, table : string -> 'table) : (string * Word8Vector.vector) * 'table =
    let
      fun read name =
        let val file = OS.Path.concat (dir, name)
        in (file, readFile file)
           handle IO.Io _ => raise Fail ("no runtime for native executables in " ^ dir
                                         ^ " (make native-runtime"
                                         ^ (case target () of "x86_64-linux" => "" | "aarch64-linux" => "-aarch64" | _ => "-windows")
                                         ^ ", or name one with --runtime)")
        end
      val (file, text) = read "native-link.txt"
      val table = table (Byte.bytesToString text)
                  handle ElfLink.Error why => raise Fail (file ^ ": " ^ why)
                       | PeLink.Error why => raise Fail (file ^ ": " ^ why)
      val (archive, bytes) = read "librunevm.a"
    in ((archive, bytes), table) end

  (* The file may be run by whom it may be read by, as a linker makes one:
     it was made as any other, less what the umask takes away. *)
  fun runnable (path : string) : unit =
    let
      val mode = Posix.FileSys.ST.mode (Posix.FileSys.stat path)
      (* a flag of one bit: anySet says what allSet does, whose arguments
         MLton takes the other way round (tests/basis/deviations.txt) *)
      fun run (r, x) = if Posix.FileSys.S.anySet (r, mode) then SOME x else NONE
    in
      Posix.FileSys.chmod (path, Posix.FileSys.S.flags (mode :: List.mapPartial run
        [(Posix.FileSys.S.irusr, Posix.FileSys.S.ixusr), (Posix.FileSys.S.irgrp, Posix.FileSys.S.ixgrp),
         (Posix.FileSys.S.iroth, Posix.FileSys.S.ixoth)]))
    end

  (* what a link made, for RUNE_NATIVE_STATS *)
  fun counts cs = String.concatWith ", " (List.map (fn (k, what) => Int.toString k ^ " " ^ what) cs)
  fun linuxStats (ls : ElfLink.stats) () =
    counts [(#outputBytes ls, "bytes"), (#objects ls, "objects (" ^ Int.toString (#members ls) ^ " members)"),
            (#relocations ls, "relocations (" ^ Int.toString (#relaxed ls) ^ " relaxed)"), (#imports ls, "imports"),
            (#gotSlots ls, "slots"), (#pltEntries ls, "stubs"),
            (#dynamicRelocations ls, "dynamic relocations (" ^ Int.toString (#relativeRelocations ls) ^ " relative)"),
            (#frames ls, "frame descriptions"), (#symbols ls, "symbols"), (#debugBytes ls, "bytes of debug sections")]
  fun windowsStats (ls : PeLink.stats) () =
    counts [(#outputBytes ls, "bytes"), (#objects ls, "objects (" ^ Int.toString (#members ls) ^ " members)"),
            (#relocations ls, "relocations"), (#imports ls, "imports of " ^ Int.toString (#dlls ls) ^ " DLLs"), (#stubs ls, "stubs"),
            (#baseRelocations ls, "base relocations"), (#unwindEntries ls, "unwind entries"), (#symbols ls, "symbols"),
            (#debugBytes ls, "bytes of debug sections")]

  (* the executable of the program in out, written over it: its object
     (NativeObject) linked with the runtime by lib/link; no assembler,
     linker or C compiler is run *)
  fun writeExecutable (out : string, n : native) : unit =
    let
      (* RUNE_NATIVE_STATS: each step's instructions, where the runtime
         counts them, and its time *)
      val stats = statsLevel () >= 1
      fun step (what, th) =
        if not stats then th ()
        else
          let
            val i0 = !Pass.instructions ()
            val t0 = Time.now ()
            val r = th ()
            val i = !Pass.instructions () - i0
            val ms = Time.toMilliseconds (Time.- (Time.now (), t0))
          in
            TextIO.output (TextIO.stdErr, "native: executable: " ^ what ^ " " ^ LargeInt.toString ms ^ " ms"
                                          ^ (if i0 >= 0 then ", " ^ Int.toString i ^ " instructions" else "") ^ "\n");
            r
          end
      val program = readFile out
      (* what the executable says of its source: nothing where a debugger's
         sections are not wanted *)
      val debug = !CompilerSettings.nativeDebug
      val source = if debug then SOME (step ("source lines", #source n)) else NONE
      val obj = step ("object", fn () =>
                  NativeObject.object {target = case target () of
                                                  "aarch64-linux" => NativeObject.linuxAArch64
                                                | "x86_64-windows" => NativeObject.windowsX86_64
                                                | _ => NativeObject.linuxX86_64,
                                       image = #image n, slotBase = #slotBase n, slotRefs = #slotRefs n, program = program,
                                       pieces = #pieces n, source = source})
      val (exe, linked) = step ("link", fn () =>
                        (if !NativeTarget.windows then
                           let val ((archive, bytes), table) = runtime (runtimeDir (), PeLink.table)
                               val (exe, ls) = PeLink.link {inputs = [{name = "the program", bytes = obj, made = true},
                                                                      {name = archive, bytes = bytes, made = false}],
                                                            table = table, debug = debug}
                           in (exe, windowsStats ls) end
                         else
                           let val ((archive, bytes), table) = runtime (runtimeDir (), ElfLink.table)
                               val (exe, ls) = ElfLink.link {inputs = [{name = "the program", bytes = obj, digest = NONE, made = true},
                                                                       {name = archive, bytes = bytes, digest = #digest table, made = false}],
                                                             table = table, entry = "_start", debug = debug}
                           in (exe, linuxStats ls) end)
                        handle ElfLink.Error why => raise Fail ("linking the executable: " ^ why)
                             | PeLink.Error why => raise Fail ("linking the executable: " ^ why))
      val () = step ("write", fn () =>
                 let val os = BinIO.openOut out
                 in BinIO.output (os, exe); BinIO.closeOut os end)
      val () = if stats then
                 TextIO.output (TextIO.stdErr, "native: executable: " ^ Int.toString (Word8Vector.length obj) ^ " bytes of object, "
                                               ^ linked () ^ "\n")
               else ()
    in
      (* (Windows has no such mode, whatever system the executable is for) *)
      if Color.onWindows () then runnable out handle OS.SysErr _ => () else runnable out
    end

  (* An executable where the program's file is not P.rbc (rune --native -o
     PROG), else P.nat beside it. Where no executable can be made, the
     program's file is taken away and Fail says why. *)
  fun write (out : string) : unit =
    let
      fun refuse e = ((OS.FileSys.remove out handle OS.SysErr _ => ()); raise e)
    in
    case (!refused, !pending) of
      (SOME why, _) => (refused := NONE; refuse (Fail ("--native: " ^ why)))
    | (NONE, NONE) =>
        if String.isSuffix ".rbc" out then ()
        else refuse (Fail "--native: no native code was made of the program (not one whole), so no executable")
    | (NONE, SOME (n : native)) =>
        let val () = pending := NONE
        in
          if not (String.isSuffix ".rbc" out) then writeExecutable (out, n) handle e => refuse e
          else
            let
              val i = #image n
              val bytes = readFile out
              val i' = {layoutKey = #layoutKey i, programHash = NativeImage.hash bytes, programSize = Word8Vector.length bytes,
                        nprog = #nprog i, funcs = #funcs i, code = #code i, helpers = #helpers i, reals = #reals i,
                        flags = #flags i}
              val os = BinIO.openOut (nativePath out)
            in BinIO.output (os, NativeImage.encode i'); BinIO.closeOut os end
        end
    end

  val () = MidPipeline.nativeHook := make
  val () = MidPipeline.nativeWrite := write
end
