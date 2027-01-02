(* The items of the native back end (docs/plans/performance/
   ir-and-optimization.md, M13, D26 A): machine code over virtual
   registers, each item what one Low operation or transfer makes, with the
   runtime's sequences (NativeSequences) expanded in it; what the
   allocation and the emission know of an item is its uses, definitions,
   temporaries and jumps, and its code is a function of the registers it
   was given (env). Nothing here is one machine's: an item is of the type
   of what its code is given, which each target's selection fills in (M21). *)
structure NativeItems =
struct
  exception Unsupported of string
  fun unsup s = raise Unsupported s
  (* the program's code is more than the machine's distances reach: an
     error of the program's compile, where Unsupported leaves a function to
     the interpreter *)
  exception TooLarge of string

  (* ---- virtual registers: G (a general register: a value, tagged) or F
     (a floating-point one: a real's bits) ---- *)
  datatype cls = G | F
  val clsA : cls array ref = ref (Array.array (0, G))
  val originA : int array ref = ref (Array.array (0, 0))
  val tempA : bool array ref = ref (Array.array (0, false))
  val nv = ref 0
  (* a register a vreg would like (a parameter's or a call argument's): the allocation's hint *)
  val hintR : int IntMap.map ref = ref IntMap.empty
  fun hintReg (v, r) = if isSome (IntMap.find (!hintR, v)) then () else hintR := IntMap.insert (!hintR, v, r)
  fun resetV () =
    (clsA := Array.array (256, G); originA := Array.array (256, 0); tempA := Array.array (256, false); nv := 0;
     hintR := IntMap.empty)
  fun growV () =
    if !nv < Array.length (!clsA) then ()
    else
      let
        val n = 2 * Array.length (!clsA)
        fun g (a, d) = Array.tabulate (n, fn i => if i < Array.length a then Array.sub (a, i) else d)
      in clsA := g (!clsA, G); originA := g (!originA, 0); tempA := g (!tempA, false) end
  fun newV' (c, origin, temp) =
    (growV ();
     let val v = !nv
     in Array.update (!clsA, v, c); Array.update (!originA, v, if origin < 0 then v else origin);
        Array.update (!tempA, v, temp); nv := v + 1; v
     end)
  fun newV c = newV' (c, ~1, false)
  fun clsOf v = Array.sub (!clsA, v)
  fun originOf v = Array.sub (!originA, v)
  fun isTemp v = Array.sub (!tempA, v)

  (* a stable merge sort, rising by lt *)
  fun msort (lt : 'a * 'a -> bool) (xs : 'a list) : 'a list =
    let
      fun merge (a, b, acc) =
        case (a, b) of
          ([], ys) => List.revAppend (acc, ys)
        | (xs, []) => List.revAppend (acc, xs)
        | (x :: xs, y :: ys) =>
            if lt (y, x) then merge (a, ys, y :: acc) else merge (xs, b, x :: acc)
      fun split (xs, a, b) =
        case xs of
          x :: y :: r => split (r, x :: a, y :: b)
        | [x] => (List.rev (x :: a), List.rev b)
        | [] => (List.rev a, List.rev b)
      fun sort [] = []
        | sort [x] = [x]
        | sort l = let val (a, b) = split (l, [], []) in merge (sort a, sort b, []) end
    in sort xs end

  (* ---- the items of a function ---- *)
  (* What an item's code is given: r, a used vreg's register; d, a defined
     one's (a spill may give the two sides of one vreg two temporaries); into,
     where a jump's move puts a vreg it defines, a register or the slot it
     was spilled to; seq,
     the function's buffer for NativeAsm and NativeSequences; and the
     emitter's services: slow, a slow path's label, its code after the
     function's items; shared, the label of a block of code the function's
     slow paths share, by its key, made once; table, the label of a table of
     the labels given, after the function's code: 32 bits each, its distance
     from the table's start. Block labels are the blocks'
     numbers, the others lab's. The types are the target's: its code buffer,
     its instructions, a place the layout fills (that of a helper's address),
     a symbol of the code and a condition. A used vreg's value is in a
     register or, where the item takes it so (memOk), in a slot of the
     frame, a raw one for a real's bits (opnd). raws makes in s1 what the frame's raw slots are read and
     written by (NATIVE_MACHINE.rawBase), which the item before may have
     left there; raw, whether the frame has any.
     safe is a call into C from a slow path, the registers live across it
     kept: pre is given how many values of them lie above the frame, below
     what it pushes. leaves, in code made for fibers alone, is one that may
     give the worker to another fiber (docs/native.md, Fibers): C is given
     as its arguments arg and arg + 1 where the code goes on with this one
     and the pc of that place, a landing right after the call, where nothing
     is in a register: what is live is above the frame, a real as two words
     that are no pointers. post, before it, takes C's answer; after, behind
     it, is given what pre was, and may leave a value in s1. entered is the
     same at the function's entry, whose first nargs slots hold its
     arguments. *)
  datatype operand = InReg of int | InSlot of int
  datatype ('buffer, 'instr, 'place, 'symbol, 'cond) env = Env of {
      seq : unit -> 'buffer,
      r : int -> int,
      d : int -> int,
      opnd : int -> operand,
      into : int -> operand,
      ins : 'instr -> unit,
      jcc : 'cond * int -> unit,
      jmp : int -> unit,
      bind : int -> unit,
      lab : unit -> int,
      raws : unit -> unit,
      raw : bool,
      landing : int -> unit,
      need : int,
      frame : int,
      fid : int,
      slow : (unit -> unit) -> int,
      shared : string * (unit -> unit) -> int,
      table : int vector -> int,
      safe : {pre : int -> unit, pushed : int, helper : string, sync : bool, also : int list,
              post : int -> unit} -> unit,
      leaves : ({pre : int -> unit, pushed : int, helper : string, arg : int, also : int list,
                 post : unit -> unit, after : int -> unit} -> unit) option,
      entered : {nargs : int, helper : string, arg : int, post : unit -> unit} -> unit,
      real : int * int -> unit,
      helperOp : string -> 'place,
      funcRef : int -> 'symbol,
      native : int -> bool,
      sync : int -> unit,
      reload : unit -> unit
    }
  (* what the spill's rewrite made an item: a reload of a slot into its
     temporary, or a store into a slot of the vreg it holds; and what the
     selection made one that installs a handler of the function, the block of
     that label, or takes the last installed away *)
  datatype kind = Plain | Load of int | Store of int * int | Push of int | Pop
  (* usub and dsub: where the rewrite put a used and a defined vreg that was
     spilled, a temporary or, ~2 - s, slot s itself *)
  datatype 'env item =
      Lab of int
    | Op of {name : string, uses : int list, defs : int list, temps : int list, early : bool, clobAll : bool,
             suse : int list, pairs : (int * int) list, targets : int list, exit : bool,
             usub : (int * int) list, dsub : (int * int) list, kind : kind, orig : int, emit : 'env -> unit}

  (* an item some of whose uses (suse) may be read from their slots where spilled (env's opnd) *)
  fun memOk (Op {name, uses, defs, temps, early, clobAll, pairs, targets, exit, usub, dsub, kind, orig, emit, ...}, mu) =
        Op {name = name, uses = uses, defs = defs, temps = temps, early = early, clobAll = clobAll, suse = mu,
            pairs = pairs, targets = targets, exit = exit, usub = usub, dsub = dsub, kind = kind, orig = orig, emit = emit}
    | memOk (it, _) = it
  (* a move's pairs, destination then source, kept beside its uses and definitions (the spill's rewrite) *)
  fun withPairs (Op {name, uses, defs, temps, early, clobAll, suse, targets, exit, usub, dsub, kind, orig, emit, ...}, ps) =
        Op {name = name, uses = uses, defs = defs, temps = temps, early = early, clobAll = clobAll, suse = suse,
            pairs = ps, targets = targets, exit = exit, usub = usub, dsub = dsub, kind = kind, orig = orig, emit = emit}
    | withPairs (it, _) = it
  fun withKind (Op {name, uses, defs, temps, early, clobAll, suse, pairs, targets, exit, usub, dsub, orig, emit, ...}, k) =
        Op {name = name, uses = uses, defs = defs, temps = temps, early = early, clobAll = clobAll, suse = suse,
            pairs = pairs, targets = targets, exit = exit, usub = usub, dsub = dsub, kind = k, orig = orig, emit = emit}
    | withKind (it, _) = it
  fun op' {name, uses, defs, temps, early, clobAll, targets, exit, emit} =
    Op {name = name, uses = uses, defs = defs, temps = temps, early = early, clobAll = clobAll, suse = [], pairs = [],
        targets = targets, exit = exit, usub = [], dsub = [], kind = Plain, orig = ~1, emit = emit}
  (* an ordinary item: no branch, no call *)
  fun plain (name, uses, defs, early, emit) =
    op' {name = name, uses = uses, defs = defs, temps = [], early = early, clobAll = false, targets = [], exit = false,
         emit = emit}
  (* The most registers of each class that an item may want with every vreg
     spilled that can be: those it reads but may not read from a slot, its
     temporaries and what it writes. An item of any number of values takes
     them from their slots (memOk). Each machine gives out as many at least
     (tests/compiler/native-registers.sml), so that an allocation always
     ends; the allocation's check holds the items to it (lint level 2). *)
  val mostG = 8
  val mostF = 4
  fun itemUses (Op r) = #uses r | itemUses (Lab _) = []
  fun itemDefs (Op r) = #defs r @ #temps r | itemDefs (Lab _) = []

  (* an int's word: its payload tagged *)
  fun tagged (i : IntInf.int) = IntInf.+ (IntInf.* (i, 2), 1)

  (* a sequential order for moves in parallel (dst, src): none reads what an
     earlier wrote; a cycle through the scratch *)
  fun parMoves (moves : (int * int) list, mv : int * int -> unit, scratch : int) =
    let
      fun go [] = ()
        | go ms =
            let val ms = List.filter (fn (d, s) => d <> s) ms
            in
              case ms of
                [] => ()
              | _ =>
                case List.find (fn (d, _) => not (List.exists (fn (_, s) => s = d) ms)) ms of
                  SOME (d, s) => (mv (s, d); go (List.filter (fn (d', _) => d' <> d) ms))
                | NONE =>
                    (* every destination is read: one kept in the scratch, its readers read that *)
                    let val (d, _) = hd ms
                    in mv (d, scratch);
                       go (List.map (fn (d', s') => if s' = d then (d', scratch) else (d', s')) ms)
                    end
            end
    in go moves end
  (* the same between places of any kind, each a number of its own, and of
     any number of them: a place once nothing is left to read it, then the
     one it was given, if that was its last reader; what is left are cycles,
     each through the scratch place *)
  fun parPlaces (moves : (int * int) list, mv : int * int -> unit, scratch : int) =
    let
      val moves = List.filter (fn (d, s) => d <> s) moves
      (* where each place left to fill is given its value from, and how many of them read a place *)
      val from = ref (List.foldl (fn ((d, s), m) => IntMap.insert (m, d, s)) IntMap.empty moves)
      val reads = ref (IntMap.empty : int IntMap.map)
      fun readers s = getOpt (IntMap.find (!reads, s), 0)
      fun count (s, k) = reads := IntMap.insert (!reads, s, readers s + k)
      fun take d = let val s = IntMap.find (!from, d) in from := IntMap.remove (!from, d); s end
      fun fill d =
        case take d of
          NONE => ()
        | SOME s => (mv (s, d); count (s, ~1); if readers s = 0 then fill s else ())
      (* d's own value is in the scratch place, and p is the next to fill of the cycle *)
      fun cycle (d, p) =
        case take p of
          NONE => ()
        | SOME s => if s = d then mv (scratch, p) else (mv (s, p); cycle (d, s))
    in
      List.app (fn (_, s) => count (s, 1)) moves;
      List.app (fn (d, _) => if readers d = 0 then fill d else ()) moves;
      List.app (fn (d, _) => if IntMap.member (!from, d) then (mv (d, scratch); cycle (d, d)) else ()) moves
    end

  (* ---- the slots of a frame: those of its values, from 0, which the
     collector reads by the masks; and its raw slots, from rawSlot 0, each
     the 64 bits of a real, in the frame's part of the area beside the
     stack that the collector never reads (VM.raw, vm.h; D27 B). A frame
     has fewer than mostSlots of each, as many as the register VM takes
     (NAT_FRAME_MOST, aot.c): no program's function comes near, and one that
     did would be refused as code too large is ---- *)
  val firstRaw = 16777216
  val mostSlots = firstRaw
  fun rawSlot r = firstRaw + r
  fun isRaw s = s >= firstRaw
  fun rawIndex s = s - firstRaw

  (* the program's tables, as the code made of it has them; how many
     functions it has (nprog), numbered from 0; whether the code is made
     for fibers (fibers), of a program that can have more than one
     (NativeBackend.spawns); and where the bytecode has
     each function's code (codeRange: its first pc and the one past its
     last) and in it the code of a position (pcRegions: each run of pcs the
     line table gives that position, first and one past the last), whose pcs
     native code gives its frames, so that a trace names the lines the
     bytecode's would; and how many of the places of the return area a
     function's results fill go in registers (resultRegs, 0 to
     NATIVE_MACHINE.maxResultRegs: those of calls between native code only,
     D29 B) *)
  type progInfo = {arity : int -> int option, globalIx : int -> int, constIx : Literal.const -> int option,
                   primIx : string -> int, nprog : int, fibers : bool,
                   codeRange : int -> int * int, pcRegions : int * Low.pos option -> (int * int) list,
                   resultRegs : int -> int}

  (* The slots of a function's frame: those its parameters and its spills
     take, not the registers of its bytecode, which this code has no use for
     and a deep recursion the memory of (the interpreter's frames of it, in
     a callback and from an image, keep theirs: Function.native_slots, vm.h).
     No fewer than its raw slots: raw slot r of the frame at base b is word
     b + r of the area beside the stack, and what is above the frame, a
     callee's among it, begins past them. *)
  fun frameSlots (nslots, nraw) = Int.max (Int.max (nslots, nraw), 1)

  (* The places in the source that a function's items are of: each item's
     number, and by it the position. An item's is the last L.At before it, so
     that a run of items has one number. *)
  type places = {number : int vector, position : Low.pos option vector}

  (* What the collector is told of a frame: which of its first 64 slots are
     live, a mask, and of the others in a set as the image has it
     (NativeImage.set), of no numbers where the frame has no more; whether
     slot s is among them *)
  type live = IntInf.int * NativeImage.set
  val noSet : NativeImage.set = Vector.fromList []
  fun isLive ((mask, set) : live, s) =
    if s < 0 then false
    else if s < 64 then IntInf.andb (IntInf.~>> (mask, Word.fromInt s), 1) = 1
    else
      let val k = (s - 64) div 16
      in k < Vector.length set andalso Word.andb (Word.>> (Word.fromInt (Vector.sub (set, k)), Word.fromInt (s mod 16)), 0w1) = 0w1 end
  (* the set of a frame's slots past the 64th that slots yields to add (it is given what adds one) *)
  fun setOf (frame, slots : (int -> unit) -> unit) : NativeImage.set =
    case NativeImage.setLength frame of
      0 => noSet
    | n =>
        let
          val a = Array.array (n, 0w0 : word)
          fun add s = if s < 64 orelse isRaw s then ()
                      else let val k = (s - 64) div 16 in Array.update (a, k, Word.orb (Array.sub (a, k), Word.<< (0w1, Word.fromInt (s mod 16)))) end
        in slots add; Vector.tabulate (n, fn k => Word.toInt (Array.sub (a, k))) end

  (* ---- what the emission makes of a function (NativeEmitFn) ---- *)
  (* what the code tells the collector at each place it may collect, for
     the verifier (NativeVerify): the item of the allocation's items that
     makes it, and the frame's slots it says are live -- at a landing, after
     the item's call; at a sync, before the item; at the entry's (Entry),
     the parameters that the frame's grow keeps in their slots *)
  datatype told = Landing | Sync | Entry
  (* fixups: the places the code leaves for the layout to fill, the
     target's; rows: from where in the code it is of which position, by
     offset; depths: from where the code has how many bytes on the machine
     stack below what it was entered with (none at its start); size: of
     the code, which the tables follow, no instruction of theirs, each with
     its item, where it is, and the labels that the item's instructions jump
     to beside it; and blocks where the labels are that the tables name *)
  type 'fixup fnOut = {fid : int, code : Word8Vector.vector, fixups : 'fixup list, regEntry : int, frame : int, need : int,
                       lands : NativeImage.landing list, syncs : NativeImage.sync list, sets : NativeImage.set list,
                       told : (int * told * live) list,
                       rows : (int * Low.pos option) list, depths : (int * int) list,
                       size : int, tables : {item : int, at : int, entries : int, jumps : int list} list, blocks : (int * int) list}
end
