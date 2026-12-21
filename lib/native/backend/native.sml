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
   to HI alone, =odd or =even every other one, as runevm's --jit-only does:
   for finding by halving a function whose code is wrong, and for calls
   and returns between native code and the JIT's both ways. *)
structure NativeBackend =
struct
  structure L = Low
  open NativeItems

  (* a position as Regs puts it into the code (Code.Pos: the file's index,
     line, column, the inlined frames' index), looked up and never added:
     NONE where the tables have it not *)
  fun posKey ((sp, frames) : L.pos) : string option =
    let
      fun file name = StringMap.find (!Code.fileIndex, name)
      fun inline [] = SOME 0
        | inline ({name, site} :: rest) =
            case inline rest of
              NONE => NONE
            | SOME parent =>
                let
                  fun row (f, line, col) =
                    StringMap.find (!Code.inlineIndex,
                                    String.concatWith ":" [name, Int.toString f, Int.toString line, Int.toString col,
                                                           Int.toString parent])
                in
                  case site of
                    NONE => row (0, 0, 0)
                  | SOME s => (case Source.lineColOf s of
                                 NONE => SOME parent
                               | SOME (fl, line, col) => (case file fl of SOME f => row (f, line, col) | NONE => NONE))
                end
    in
      case Source.lineColOf sp of
        NONE => NONE
      | SOME (fl, line, col) =>
          case (file fl, inline frames) of
            (SOME f, SOME i) => SOME (keyOf (f, line, col, i))
          | _ => NONE
    end
  and keyOf (f, line, col, i) = String.concatWith ":" (List.map Int.toString [f, line, col, i])

  fun progInfoOf (low : L.program, code : Code.program) : progInfo =
    let
      val arities = List.foldl (fn (f : L.func, m) => IntMap.insert (m, #id f, List.length (#params f))) IntMap.empty low
      val locals = List.foldl (fn (f : Code.func, m) => IntMap.insert (m, #id f, #nlocals f)) IntMap.empty (#funcs code)
      (* the code laid out as Emit lays it out: the functions in order, each
         item its size; each position's runs, by function *)
      fun layout ([], _, ranges, regions) = (ranges, regions)
        | layout ((f : Code.func) :: fs, off, ranges, regions) =
            let
              fun walk ([], at, cur, acc) = (at, close (cur, at, acc))
                | walk (it :: rest, at, cur, acc) =
                    case it of
                      Code.Pos p => walk (rest, at, SOME (keyOf p, at), close (cur, at, acc))
                    | _ => walk (rest, at + Code.itemSize it, cur, acc)
              and close (SOME (k, s), e, acc) = if e > s then (k, (s, e)) :: acc else acc
                | close (NONE, _, acc) = acc
              val (stop, runs) = walk (#code f, off, NONE, [])
              val byKey = List.foldl (fn ((k, r), m) => StringMap.insert (m, k, r :: (case StringMap.find (m, k) of
                                                                                         SOME rs => rs | NONE => [])))
                                     StringMap.empty runs
            in
              layout (fs, stop, IntMap.insert (ranges, #id f, (off, stop)), IntMap.insert (regions, #id f, byKey))
            end
      val (ranges, regions) = layout (#funcs code, 0, IntMap.empty, IntMap.empty)
    in
      {arity = fn g => IntMap.find (arities, g),
       globalIx = fn g => case IntMap.find (!Code.globals, g) of SOME i => i | NONE => unsup "a global the code has not",
       constIx = fn c => StringMap.find (!Code.constIndex, Code.constKey c),
       primIx = Code.primIdx,
       bcLocals = fn g => case IntMap.find (locals, g) of SOME n => n | NONE => unsup "a function with no code",
       codeRange = fn g => case IntMap.find (ranges, g) of SOME r => r | NONE => unsup "a function with no code",
       pcRegions = fn (g, po) =>
                     case (po, IntMap.find (regions, g)) of
                       (SOME p, SOME m) => (case posKey p of
                                              SOME k => (case StringMap.find (m, k) of SOME rs => rs | NONE => [])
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
        case List.map Int.fromString (String.fields (fn c => c = #"-") s) of
          [SOME lo, SOME hi] => (fn g => lo <= g andalso g <= hi)
        | _ => raise Error.Bug ("RUNE_NATIVE_ONLY is LO-HI, odd or even, not " ^ s)

  (* a function selected and allocated, with the vregs' state its emission reads *)
  type made = {fid : int, alloc : NativeAlloc.alloc, nblocks : int, lowOps : int, positions : L.pos option vector,
               vstate : cls array * int array * bool array * int}

  fun compileFunc (level, info, f : L.func) : made option =
    (resetV ();
     let
       val {items, positions, handlers, nblocks} = NativeSelect.selectFunc (info, f)
       val a = NativeAlloc.allocate (items, handlers, List.length (#params f))
       (* the frame emitFunc makes: refused here, before the check and the emission *)
       val () = if Int.max (Int.max (#nslots a, #bcLocals info (#id f)), 1) > NativeTarget.maxFrame
                then unsup "a frame of more than 200 slots" else ()
       val () = Pass.checkAt ("native", 2)
                  (fn a => NativeAlloc.check (a, handlers)
                           handle NativeAlloc.CheckFailed m => raise Error.Bug ("the allocation of " ^ #name f ^ ": " ^ m)) a
     in SOME {fid = #id f, alloc = a, nblocks = nblocks, lowOps = lowOpsOf f, positions = positions,
              vstate = (!clsA, !originA, !tempA, !nv)} end)
    handle Unsupported s => (note (level, f, s); NONE)
         | X64.Encode s => (note (level, f, "encode: " ^ s); NONE)

  (* the functions made, emitted, in their order; where one's emission
     fails, those whose code took it for native (a known call jumps into
     its code) are emitted again without it, until none fails *)
  fun emitAll (level, info, mades : made list, byId : L.func IntMap.map) =
    let
      val () = (NativeEmit.helpers := []; NativeEmit.reals := [])
      fun one isNative (m as {fid, alloc, nblocks, positions, vstate = (c, og, t, n), ...} : made) =
        let
          val took = ref []
          fun isNative' g = isNative g andalso (took := g :: !took; true)
        in
          (clsA := c; originA := og; tempA := t; nv := n;
           SOME (m, NativeEmit.emitFunc (info, fid, nblocks, isNative', positions, alloc), !took))
          handle Unsupported s => (note (level, valOf (IntMap.find (byId, fid)), s); NONE)
               | X64.Encode s => (note (level, valOf (IntMap.find (byId, fid)), "encode: " ^ s); NONE)
        end
      (* outs: the functions emitted, with those they took for native;
         todo: those to emit, with outs taken for native *)
      fun attempt (outs, todo : made list) =
        let
          val set = List.foldl (fn (m : made, s) => IntMap.insert (s, #fid m, ()))
                               (List.foldl (fn ((m : made, _, _), s) => IntMap.insert (s, #fid m, ())) IntMap.empty outs) todo
          val results = List.map (fn m => (m, one (fn g => isSome (IntMap.find (set, g))) m)) todo
          val failed = List.foldl (fn ((m : made, NONE), s) => IntMap.insert (s, #fid m, ()) | (_, s) => s) IntMap.empty results
          val all = outs @ List.mapPartial #2 results
        in
          if IntMap.isEmpty failed then all
          else
            let val (stale, keep) = List.partition (fn (_, _, took) => List.exists (fn g => isSome (IntMap.find (failed, g))) took) all
            in attempt (keep, List.map #1 stale) end
        end
      val order = List.foldl (fn ((m : made), (k, s)) => (k + 1, IntMap.insert (s, #fid m, k))) (0, IntMap.empty) mades
      fun rank (m : made) = valOf (IntMap.find (#2 order, #fid m))
    in
      List.map (fn (m, out, _) => (m, out)) (msort (fn ((a, _, _), (b, _, _)) => rank a < rank b) (attempt ([], mades)))
    end

  (* the image of a program, all but the hash and size of its file *)
  fun image (low : L.program, code : Code.program) : NativeImage.image option =
    let
      val level = statsLevel ()
      val funcs = #funcs code
      val nprog = List.length funcs
      (* the bytecode's functions numbered by Low's ids, densely (a whole program) *)
      val dense = #2 (List.foldl (fn (f : Code.func, (i, ok)) => (i + 1, ok andalso #id f = i)) (0, true) funcs)
    in
      if not dense then NONE
      else
        let
          val info = progInfoOf (low, code)
          val () = reasons := []
          val byId = List.foldl (fn (f : L.func, m) => IntMap.insert (m, #id f, f)) IntMap.empty low
          val only = onlyOf ()
          val mades = List.mapPartial (fn f => if only (#id f) then compileFunc (level, info, f)
                                               else (note (level, f, "left out by RUNE_NATIVE_ONLY"); NONE)) low
          val outs = emitAll (level, info, mades, byId)
          val {code = bytes, placed, helpers, reals} = NativeEmit.layout (List.map #2 outs)
          val fs = List.map (fn (start, {fid, code = c, regEntry, frame, need, lands, ...} : NativeEmit.fnOut) =>
                               {id = fid, start = start, size = Word8Vector.length c, regEntry = regEntry, frame = frame,
                                need = need, landings = lands}) placed
          val () =
            if level >= 1 then
              let
                val ops = List.foldl (fn ((m : made, _), n) => n + #lowOps m) 0 outs
                val all = List.foldl (fn (f, n) => n + lowOpsOf f) 0 low
              in
                TextIO.output (TextIO.stdErr,
                  "native: " ^ Int.toString (List.length outs) ^ " of " ^ Int.toString (List.length low) ^ " functions, "
                  ^ Int.toString ops ^ " of " ^ Int.toString all ^ " Low operations, "
                  ^ Int.toString (Word8Vector.length bytes) ^ " bytes\n");
                List.app (fn (r, k) => TextIO.output (TextIO.stdErr, "native:   " ^ Int.toString k ^ " " ^ r ^ "\n"))
                         (msort (fn ((_, a), (_, b)) => a > b) (!reasons))
              end
            else ()
        in
          SOME {layoutKey = NativeLayout.layoutKey, programHash = 0, programSize = 0, nprog = nprog, funcs = fs,
                code = bytes, helpers = helpers, reals = reals, flags = 0}
        end
    end

  (* the image made, until the program's file is written *)
  val pending : NativeImage.image option ref = ref NONE
  val () = CompilerState.cellRoot ("NativeBackend.pending", pending)

  (* the stage's dump: the functions made, by the bytecode's names, and the
     helpers their code calls, a primitive's (P<index>) by its name *)
  (* the dump after the stage, its last line without its newline (Pass.stage adds one) *)
  fun show (program : Code.program) (i : NativeImage.image option) =
    case i of
      NONE => "no image: the program is not one whole"
    | SOME {funcs, code, helpers, reals, nprog, ...} =>
        let
          fun hex k = IntInf.fmt StringCvt.HEX k
          val names = List.foldl (fn (f : Code.func, m) => IntMap.insert (m, #id f, #name f)) IntMap.empty (#funcs program)
          fun helperName h =
            case (String.isPrefix "P" h, Int.fromString (String.extract (h, 1, NONE))) of
              (true, SOME n) => (case List.find (fn (_, k, _) => k = n) Prims.table of
                                   SOME (name, _, _) => "prim " ^ name
                                 | NONE => h)
            | _ => h
          fun landing ({offset, pc, mask} : NativeImage.landing) =
            "  landing +" ^ Int.toString offset ^ ": pc " ^ Int.toString pc ^ ", live " ^ hex mask
          fun func ({id, start, size, regEntry, frame, need, landings} : NativeImage.func) =
            ("function " ^ Int.toString id ^ " (" ^ (case IntMap.find (names, id) of SOME n => n | NONE => "?") ^ "): "
             ^ Int.toString size ^ " bytes at " ^ Int.toString start
             ^ (if regEntry >= 0 then ", register entry +" ^ Int.toString regEntry else "")
             ^ ", frame " ^ Int.toString frame ^ ", room " ^ Int.toString need)
            :: List.map landing landings
        in
          String.concatWith "\n"
            ((Int.toString (List.length funcs) ^ " of " ^ Int.toString nprog ^ " functions, "
              ^ Int.toString (Word8Vector.length code) ^ " bytes; helpers "
              ^ String.concatWith ", " (msort (fn (a, b) => a < b) (List.map (helperName o #2) helpers)) ^ "; "
              ^ Int.toString (List.length reals) ^ " reals")
             :: List.concat (List.map func funcs))
        end

  fun make (low : L.program, code : Code.program) : unit =
    pending :=
      Pass.stage {name = "native", showIn = NONE, show = show code, check = fn _ => (),
                  size = fn i => case i of SOME (i : NativeImage.image) => List.length (#funcs i) | NONE => 0}
                 image (low, code)

  (* P.nat beside P.rbc; FILE.nat beside a FILE of another name *)
  fun nativePath (out : string) : string =
    if String.isSuffix ".rbc" out then String.substring (out, 0, size out - 4) ^ ".nat" else out ^ ".nat"

  fun write (out : string) : unit =
    case !pending of
      NONE => ()
    | SOME (i : NativeImage.image) =>
        let
          val () = pending := NONE
          val ins = BinIO.openIn out
          val bytes = BinIO.inputAll ins before BinIO.closeIn ins
          val i' = {layoutKey = #layoutKey i, programHash = NativeImage.hash bytes, programSize = Word8Vector.length bytes,
                    nprog = #nprog i, funcs = #funcs i, code = #code i, helpers = #helpers i, reals = #reals i,
                    flags = #flags i}
          val os = BinIO.openOut (nativePath out)
        in BinIO.output (os, NativeImage.encode i'); BinIO.closeOut os end

  val () = MidPipeline.nativeHook := make
  val () = MidPipeline.nativeWrite := write
end
