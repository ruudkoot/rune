(* The emission of the native back end (docs/plans/performance/
   ir-and-optimization.md, M13, D27), for the machine it is given (M21):
   a function's items in order into the machine's buffer (X64Buffer,
   A64Buffer: its jumps relaxed or lengthened, its labels resolved),
   their slow paths after; the landings, whose words are odd, with the slots
   live there (the frames' walk and the collector read them); the syncs and
   reloads through two stubs every function shares. A jump to the next
   item's label is left out only where it is the last instruction an item
   emits. Then the image: the functions, the stubs, the helpers' slots and
   the real constants' slots, the references between them patched. Beside
   the code, for an executable's debug information (NativeObject, M17):
   where the source's position changes and where the machine stack's
   pointer moves, both told by the labels put there as the code is made. *)
functor NativeEmitFn (M : NATIVE_MACHINE) =
struct
  structure N = M.N
  open NativeItems

  type env = (N.t, N.instr, M.place, M.symbol, N.cond) NativeItems.env

  (* the helpers and the real constants the functions name, for the image *)
  val helpers : string list ref = ref []
  val helperSet : unit StringMap.map ref = ref StringMap.empty
  val reals : int list ref = ref []
  val realSet : unit IntMap.map ref = ref IntMap.empty
  fun fresh () = (helpers := []; helperSet := StringMap.empty; reals := []; realSet := IntMap.empty)
  fun noteHelper x =
    if StringMap.member (!helperSet, x) then ()
    else (helperSet := StringMap.insert (!helperSet, x, ()); helpers := x :: !helpers)
  fun noteReal x =
    if IntMap.member (!realSet, x) then ()
    else (realSet := IntMap.insert (!realSet, x, ()); reals := x :: !reals)

  val slotSize = NativeLayout.VALUE_SIZE
  (* past every item *)
  val far = getOpt (Int.maxInt, 1073741823)
  (* b: the buffer its code is made in; most: the most arguments a call of the function passes *)
  fun emitFunc b (info : progInfo, fid : int, nblocks : int, most : int, isNative : int -> bool, {number, position = places} : places,
                {regOf, slotOf = _, nslots, nraw, items = its, origOf, start, stop, maskAt, liveAcross} : env NativeAlloc.alloc) : M.fixup fnOut =
    let
      val () = N.clear b
      fun here () = let val l = N.label b in N.bind (b, l); l end
      (* the blocks' labels are their numbers, and the body's nblocks *)
      val () = List.app (fn _ => ignore (N.label b)) (List.tabulate (nblocks + 1, fn i => i))
      val frame = frameSlots (nslots, nraw)
      (* the room it asks for: above the frame, the header of a callee's and
         the arguments of a call, written there before the callee asks, or
         those of a primitive; in code made for fibers no less than a call
         that may leave the fiber keeps there (leaves), two words of each
         real. For 69 arguments whatever the function does, so that the
         frames are few that want more than the slack the VM keeps. *)
      val fibers = #fibers info
      val kept = if fibers then List.length M.gPool + 2 * List.length (M.fPool ()) + 8 else 0
      val need = frame + Int.max (Int.max (72, NativeLayout.REG_HEADER + most), kept)
      val regEntry = ref NONE
      val lands = ref []
      val told = ref []
      val slows = ref []
      (* the slow paths yet to be made, each its label, its item, the place it is of and its code; and the blocks they share, by their keys *)
      val shares : (string * int) list ref = ref []
      (* the tables, each with its item, its label and those of its entries *)
      val tables : (int * int * int vector) list ref = ref []
      (* the labels that the item being emitted has jumped to, and those of
         each item that has tables *)
      val jumps : int list ref = ref []
      val jumpsOf : int list IntMap.map ref = ref IntMap.empty
      (* the pcs the frame has where it waits or runs: within the
         bytecode's code of the item's position, so that a trace names its
         line; a landing's its own, which the collector's table of the
         function is keyed by (outside the function's code where its
         position's runs have none left) *)
      val (cstart, cend) = #codeRange info fid
      (* the number of the place the selection's item k is of, ~1 for none, and the place of a number, each's runs of pcs looked up once *)
      fun placeOf k = if k >= 0 andalso k < Vector.length number then Vector.sub (number, k) else ~1
      fun placeAt p = if p < 0 then NONE else Vector.sub (places, p)
      val runs : (int * int) list option array = Array.array (Vector.length places + 1, NONE)
      fun runsOf k =
        let val p = placeOf k
        in
          case Array.sub (runs, p + 1) of
            SOME rs => rs
          | NONE => let val rs = #pcRegions info (fid, placeAt p) in Array.update (runs, p + 1, SOME rs); rs end
        end
      fun pcAt k = case runsOf k of (s, _) :: _ => s + 1 | [] => cstart + 1
      val taken = ref (IntMap.empty : unit IntMap.map)
      (* a pc of the runs that no landing or sync has *)
      fun freeOf [] = NONE
        | freeOf ((s, e) :: rs) = if s >= e then freeOf rs
                                  else if isSome (IntMap.find (!taken, s + 1)) then freeOf ((s + 1, e) :: rs) else SOME (s + 1)
      fun take p = (taken := IntMap.insert (!taken, p, ()); p)
      (* What a sync's word has no room for, in a frame of more than 64
         slots: which past the 64th are live there, that the collector finds
         by the pc the sync writes (NativeImage.sync, vm_top_far). So
         syncs that differ in them have each a pc of their own among those
         of their position; where that has none left they share its first,
         which is therefore no landing's, and what is live at any of them. *)
      val long = frame > 64
      fun free k = freeOf (if long then List.map (fn (s, e) => (s + 1, e)) (runsOf k) else runsOf k)
      (* the function's sets, the last first, each once: its number *)
      val sets : NativeImage.set list ref = ref []
      val nsets = ref 0
      val buckets = Array.array (if long then 257 else 0, [] : (NativeImage.set * int) list)
      fun setNumber set =
        if not long then 0
        else
          let val h = Vector.foldl (fn (n, h) => (h * 31 + n) mod 65521) 0 set mod 257
          in
            case List.find (fn (s, _) => s = set) (Array.sub (buckets, h)) of
              SOME (_, n) => n
            | NONE => (Array.update (buckets, h, (set, !nsets) :: Array.sub (buckets, h));
                       sets := set :: !sets; nsets := !nsets + 1; !nsets - 1)
          end
      val syncs : NativeImage.set IntMap.map ref = ref IntMap.empty
      (* by the first pc of their position: the numbers of the sets, and the pc given each *)
      val synced : (int * int) list IntMap.map ref = ref IntMap.empty
      fun both (a : NativeImage.set, b) =
        Vector.mapi (fn (k, n) => Word.toInt (Word.orb (Word.fromInt n, Word.fromInt (Vector.sub (b, k))))) a
      fun syncPc (k, set) =
        if not long then pcAt k
        else
          let val at = pcAt k val number = setNumber set
              val given = getOpt (IntMap.find (!synced, at), [])
          in
            case List.find (fn (n, _) => n = number) given of
              SOME (_, pc) => pc
            | NONE =>
                let val pc = case free k of SOME p => take p | NONE => at
                in
                  synced := IntMap.insert (!synced, at, (number, pc) :: given);
                  syncs := IntMap.insert (!syncs, pc, case IntMap.find (!syncs, pc) of SOME s => both (s, set) | NONE => set);
                  pc
                end
          end
      val beyond = ref cend
      fun landPc k =
        let fun past () = (beyond := !beyond + 1; !beyond)
        in
          take (case free k of
                  SOME p => p
                | NONE => if long then past () else (case freeOf [(cstart, cend)] of SOME p => p | NONE => past ()))
        end
      (* an entry's, of whose position, the function's, the bytecode has no
         instruction as a rule: one of the first instruction's position, by
         which a trace names the line that the bytecode's does; past the code
         it would name the next function's *)
      fun entryPc k =
        let
          fun first j = if j >= Vector.length number then NONE
                        else case List.find (fn (s, _) => s = cstart) (runsOf j) of SOME run => SOME run | NONE => first (j + 1)
        in
          case free k of
            SOME _ => landPc k
          | NONE =>
              (case first 0 of
                 NONE => landPc k
               | SOME (s, e) => (case freeOf [(if long then s + 1 else s, e)] of SOME p => take p | NONE => landPc k))
        end
      (* the line table's rows: a label where the position is another than
         the row's before, the last first *)
      val rows : (int * Low.pos option) list ref = ref []
      fun samePlace (NONE : Low.pos option, NONE : Low.pos option) = true
        | samePlace (SOME ({start = a, file = f, ...}, _), SOME ({start = b, file = g, ...}, _)) = a = b andalso f = g
        | samePlace _ = false
      val lastPlace = ref ~2   (* the number of the last place told, which the last row is of *)
      fun position n =
        if n = !lastPlace then ()
        else
          let val p = placeAt n
          in
            lastPlace := n;
            case !rows of
              (_, q) :: _ => if samePlace (p, q) then () else rows := (here (), p) :: !rows
            | [] => rows := [(here (), p)]
          end
      (* The bytes the code has on the machine stack: what is pushed or
         taken off by the instructions emitted, told at a label a jump goes
         to by the jump, and nothing known (and nothing told) between a jump
         and the next label, where no code runs. Where the code leaves the
         function there is none: what it left would stay there. depths: a
         label where it changes, the last first. *)
      val depth = ref 0
      val dead = ref false
      val depthAt : int IntMap.map ref = ref IntMap.empty
      val depths : (int * int) list ref = ref []
      fun setDepth d = if d = !depth then () else (depth := d; depths := (here (), d) :: !depths)
      fun jumped l = if !depth = 0 orelse !dead then () else depthAt := IntMap.insert (!depthAt, l, !depth)
      (* at a label just bound *)
      fun reached l =
        case IntMap.find (!depthAt, l) of
          SOME d => (dead := false; setDepth d)
        | NONE => if !dead then (dead := false; setDepth 0) else ()
      (* a jump not yet emitted: left out where the next item is its label *)
      val pending : int option ref = ref NONE
      fun flush () = case !pending of
                       SOME l => (pending := NONE; N.jmp (b, l))
                     | NONE => ()
      (* an instruction; what it pushes or takes off told after it *)
      fun moved k = if !dead then () else setDepth (!depth + k)
      fun ins i =
        (flush ();
         N.emit (b, i);
         case M.effect i of
           M.Nothing => ()
         | M.Takes k => moved k
         | M.Leaves =>
             if !dead orelse !depth = 0 then dead := true
             else raise Error.Bug ("native: function " ^ Int.toString fid ^ " leaves " ^ Int.toString (!depth) ^ " bytes on the machine stack"))
      fun jcc (c, l) = (flush (); jumped l; jumps := l :: !jumps; N.jcc (b, c, l))
      fun jmp l = (flush (); jumped l; jumps := l :: !jumps; dead := true; pending := SOME l)
      fun bind l = (flush (); if l = ~2 then regEntry := SOME (here ()) else (N.bind (b, l); reached l))
      fun lab () = N.label b
      fun seq () = (flush (); b)
      (* whether s1 holds what the raw slots are taken by (rawBase), left
         by the item before: one access after another makes it once *)
      val rawsMade = ref false
      fun raws () = if !rawsMade then () else (M.rawBase (seq (), M.s1); rawsMade := true)
      fun helperOp name = (noteHelper name; M.place ("H" ^ name))
      fun real (ix, d) = (noteReal ix; M.loadReal (ins, M.place ("R" ^ Int.toString ix), d))
      fun syncCode (sp, mask : IntInf.int, pc) = M.sync (seq (), {pc = pc, func = fid, top = sp, live = mask})
      fun reloadCode () = M.reload ins
      (* the registers live across item i: the vregs whose ranges cover it,
         from a sweep over them by their starts *)
      val byStart = msort (fn (u, v) => Array.sub (start, u) < Array.sub (start, v))
                          (List.filter (fn v => Array.sub (start, v) >= 0) (List.tabulate (Array.length start, fn v => v)))
      val rest = ref byStart
      val active = ref ([] : int list)
      (* the first place where a range of the active ends: none has before it *)
      val soonest = ref far
      fun advance i =
        let
          fun take () =
            case !rest of
              v :: vs => if Array.sub (start, v) <= 2 * i
                         then (active := v :: !active; soonest := Int.min (!soonest, Array.sub (stop, v)); rest := vs; take ())
                         else ()
            | [] => ()
        in
          take ();
          if !soonest >= 2 * i then ()
          else
            (active := List.filter (fn v => Array.sub (stop, v) >= 2 * i) (!active);
             soonest := List.foldl (fn (v, m) => Int.min (m, Array.sub (stop, v))) far (!active))
        end
      (* The item whose code is made: its number, and the selection's; where
         the spill's rewrite put what it uses and what it defines; its own
         definitions and temporaries; and the registers live across it, taken
         as the emission comes to it: nothing of the registers across a call,
         whose live out the allocation spilled, nor across a tail call or a
         return, a range that spans the item over a hole in it being no
         value. One environment serves all the function's items, each of whose
         services reads this; a slow path, which is made after the last item,
         makes its item the one again. *)
      val cur = ref {i = 0, orig = ~1, usub = [], dsub = [], defs = [], temps = [], act = []}
      fun mapSub ([], v) = v
        | mapSub ((a, w) :: sub, v) = if a = v then w else mapSub (sub, v)
      fun r v = regOf (mapSub (#usub (!cur), v))
      fun opnd v = let val w = mapSub (#usub (!cur), v) in if w <= ~2 then InSlot (~2 - w) else InReg (regOf w) end
      fun d v = regOf (mapSub (#dsub (!cur), v))
      fun into v = let val w = mapSub (#dsub (!cur), v) in if w <= ~2 then InSlot (~2 - w) else InReg (regOf w) end
      fun across also =
        let
          val {i, orig, usub, defs, temps, act, ...} = !cur
          val out = liveAcross (orig, List.filter (fn v => Array.sub (stop, v) >= 2 * i + 1 andalso
                                                          not (List.exists (fn w => w = v) defs) andalso
                                                          not (List.exists (fn w => w = v) temps)) act)
          val also' = List.filter (fn w => w >= 0) (List.map (fn v => mapSub (usub, v)) also)
        in out @ List.filter (fn v => not (List.exists (fn w => w = v) out)) also' end
      fun uniq [] = [] | uniq (x :: xs) = x :: uniq (List.filter (fn y => y <> x) xs)
      fun safe {pre, pushed, helper, sync, also, post} =
        let
          val {i, orig, ...} = !cur
          val all = across also
          val gl = uniq (List.map regOf (List.filter (fn v => clsOf v = G) all))
          val gl = if sync then gl else List.filter M.callerSaved gl
          val fl = List.filter M.callerSavedReal (uniq (List.map regOf (List.filter (fn v => clsOf v = F) all)))
          val k = List.length gl
          val () = ignore (List.foldl (fn (g, j) => (N.st64 (seq (), N.base, slotSize * (frame + j), g); j + 1)) 0 gl)
          val fsz = M.keepReals (ins, fl)
        in
          pre k;
          if sync then
            let val live as (mask, set) = maskAt (orig, false)
            in told := (i, Sync, live) :: !told; syncCode (frame + k + pushed, mask, syncPc (orig, set)) end
          else ();
          M.callC (ins, helperOp helper);
          if sync then reloadCode () else ();
          post fsz;
          M.takeReals (ins, fl, fsz);
          ignore (List.foldl (fn (g, j) => (N.ld64 (seq (), g, N.base, slotSize * (frame + j)); j + 1)) 0 gl)
        end
      (* What leaves and entered share: C called with where the fiber
         goes on, should it leave it, and the pc its frame has there --
         the call's own stays the position's, by which a raise names its
         line -- and that landing, which the code comes to as well where
         the call comes back. live: the frame's slots that the collector
         is told of at both. *)
      fun leaving (kind, top, live as (mask, set), helper, arg, post) =
        let
          val {i, orig, ...} = !cur
          val at = N.label b
          val pc = case kind of Entry => entryPc orig | _ => landPc orig
        in
          N.leaLabel (seq (), M.cArg arg, at);
          N.movRI (seq (), M.cArg (arg + 1), IntInf.fromInt pc);
          told := (i, kind, live) :: !told;
          syncCode (top, mask, syncPc (orig, set));
          M.callC (ins, helperOp helper);
          reloadCode ();
          post ();
          flush ();
          M.landing b;
          N.bind (b, at); setDepth 0;
          lands := (at, pc, mask, setNumber set) :: !lands
        end
      fun leaves {pre, pushed, helper, arg, also, post, after} =
        let
          val all = across also
          val gl = uniq (List.map regOf (List.filter (fn v => clsOf v = G) all))
          val fl = uniq (List.map regOf (List.filter (fn v => clsOf v = F) all))
          val ng = List.length gl
          val k = ng + 2 * List.length fl
          fun at j = slotSize * (frame + j)
          fun each (f, from, step) xs = ignore (List.foldl (fn (x, j) => (f (x, j); j + step)) from xs)
        in
          each (fn (g, j) => N.st64 (seq (), N.base, at j, g), 0, 1) gl;
          pre k;
          (* a real's bits as two odd words: but the lowest, and but the highest *)
          each (fn (f, j) =>
                  (N.fmovRF (seq (), M.s0, f);
                   N.leax (seq (), M.s1, M.s0, M.s0, 1, 1);
                   N.orRI (seq (), M.s0, 1);
                   N.st64 (seq (), N.base, at j, M.s0);
                   N.st64 (seq (), N.base, at (j + 1), M.s1)), ng, 2) fl;
          leaving (Sync, frame + k + pushed, maskAt (#orig (!cur), false), helper, arg, post);
          each (fn (f, j) =>
                  (N.ld64 (seq (), M.s0, N.base, at j);
                   N.ld64 (seq (), M.s1, N.base, at (j + 1));
                   N.shrRI (seq (), M.s1, 1);
                   N.shrRI (seq (), M.s0, 63);
                   N.shlRI (seq (), M.s0, 63);
                   N.orRR (seq (), M.s0, M.s1);
                   N.fmovFR (seq (), f, M.s0)), ng, 2) fl;
          after k;
          each (fn (g, j) => N.ld64 (seq (), g, N.base, at j), 0, 1) gl
        end
      fun landing l =
        (flush ();
         M.landing b;
         N.bind (b, l); dead := false; setDepth 0;
         let val {i, orig, ...} = !cur
             val live as (mask, set) = maskAt (orig, true)
         in lands := (l, landPc orig, mask, setNumber set) :: !lands; told := (i, Landing, live) :: !told end)
      fun slow th = let val l = N.label b val item = !cur in slows := (l, item, placeOf (#orig item), th) :: !slows; l end
      fun shared (key, th) =
        case List.find (fn (k, _) => k = key) (!shares) of
          SOME (_, l) => l
        | NONE => let val l = N.label b in shares := (key, l) :: !shares; slows := (l, !cur, ~1, th) :: !slows; l end
      fun table ls = let val l = N.label b in tables := (#i (!cur), l, ls) :: !tables; l end
      (* the first nargs slots *)
      fun arguments nargs : live =
        let fun args add = let fun go s = if s < nargs then (add s; go (s + 1)) else () in go 64 end
        in (IntInf.- (IntInf.<< (1, Word.fromInt (Int.min (nargs, 64))), 1), setOf (frame, args)) end
      (* the frame ends at its arguments there, past which its room is yet to be claimed (nat_claim, aot.c) *)
      fun sync nargs =
        let val {i, orig, ...} = !cur
            val live as (mask, set) = arguments nargs
        in told := (i, Entry, live) :: !told; syncCode (nargs, mask, syncPc (orig, set)) end
      fun entered {nargs, helper, arg, post} = leaving (Entry, nargs, arguments nargs, helper, arg, post)
      val env =
        Env {seq = seq, r = r, d = d, opnd = opnd, into = into, ins = ins, jcc = jcc, jmp = jmp, bind = bind, lab = lab,
             raws = raws, landing = landing, need = need, frame = frame, fid = fid, slow = slow, shared = shared, table = table, safe = safe, real = real,
             raw = nraw > 0, leaves = if fibers then SOME leaves else NONE, entered = entered,
             helperOp = helperOp, funcRef = M.function, native = isNative, sync = sync, reload = reloadCode}
      val n = Vector.length its
      fun one (i, it) =
        (advance i;
         case it of
           Lab l => (rawsMade := false; bind l)
         | Op {usub, dsub, defs, temps, emit, clobAll, exit, targets, kind, ...} =>
             let val orig = origOf i
             in
              jumps := [];
              cur := {i = i, orig = orig, usub = usub, dsub = dsub, defs = defs, temps = temps,
                      act = if clobAll orelse (exit andalso null targets) then [] else !active};
              position (placeOf orig);
              emit env;
              (case !tables of
                 (i', _, _) :: _ => if i' = i then jumpsOf := IntMap.insert (!jumpsOf, i, !jumps) else ()
               | [] => ());
              (* (the spills' own code but for this writes no s1) *)
              case kind of Load _ => () | Store _ => () | _ => rawsMade := false;
              (* a jump to the next item's label, the item's last, left out *)
              case (!pending, if i + 1 < n then SOME (Vector.sub (its, i + 1)) else NONE) of
                (SOME l, SOME (Lab l')) => if l = l' then pending := NONE else flush ()
              | _ => flush ()
             end)
      fun drain () =
        case !slows of
          [] => ()
        | ss => (slows := [];
                 List.app (fn (l, item, place, th) =>
                             (dead := true; rawsMade := false; N.bind (b, l); reached l; cur := item; position place; th (); flush ()))
                          (List.rev ss);
                 drain ())
      (* a refusal says which item's code it was *)
      val () = (Vector.appi one its; drain ())
               handle Unsupported s =>
                 raise Unsupported (s ^ ", in item " ^ Int.toString (#i (!cur)) ^ " (selected as " ^ Int.toString (#orig (!cur)) ^ ")")
      (* the tables after the code: their room, which the labels' places fill *)
      val tables = List.rev (!tables)
      val codeEnd = if null tables then NONE else (position ~1; SOME (here ()))
      val () = List.app (fn (_, l, ls) => M.table (b, l, Vector.length ls)) tables
      val {code, fixups, labelOffset} = M.finish b
      val () = List.app (fn f => if isSome (M.named f) then () else unsup "a jump to a label never bound") fixups
      fun offsetOf l = case labelOffset l of SOME k => k | NONE => unsup "a landing never bound"
      val landings = List.rev (List.map (fn (l, pc, mask, set) =>
                                           let val off = offsetOf l
                                           in if (off mod 2 = 1) = M.oddLandings then {offset = off, pc = pc, mask = mask, set = set}
                                              else unsup "a landing at an offset that is not a landing's"
                                           end) (!lands))
      val syncs = List.map (fn (pc, set) => {pc = pc, set = setNumber set}) (IntMap.toList (!syncs))
      (* by offset, the last of those at one place alone: the others are of
         no code *)
      fun placed xs =
        List.foldl (fn ((l, x), acc) => let val at = offsetOf l
                                        in case acc of (at', _) :: _ => if at' = at then acc else (at, x) :: acc | [] => [(at, x)] end) [] xs
      fun startOf l = case labelOffset l of SOME k => k | NONE => unsup "a switch to a label never bound"
      val code =
        if null tables then code
        else
          let
            val a = Word8Array.array (Word8Vector.length code, 0w0)
          in
            Word8Array.copyVec {src = code, dst = a, di = 0};
            List.app (fn (_, l, ls) =>
                        let val at = startOf l
                        in Vector.appi (fn (k, l') => Binary.setU32LE (a, at + 4 * k, Word32.fromInt (startOf l' - at))) ls end) tables;
            Word8Array.vector a
          end
      val blocks = Array.array (if null tables then 0 else nblocks + 1, ~1)
      val () = List.app (fn (_, _, ls) => Vector.app (fn l => Array.update (blocks, l, startOf l)) ls) tables
    in
      {fid = fid, code = code, fixups = fixups, regEntry = case !regEntry of SOME l => offsetOf l | NONE => 0,
       frame = frame, need = need, lands = landings,
       syncs = syncs, sets = List.rev (!sets), told = List.rev (!told), rows = placed (!rows), depths = placed (!depths),
       size = case codeEnd of SOME l => offsetOf l | NONE => Word8Vector.length code,
       tables = List.map (fn (i, l, ls) => {item = i, at = startOf l, entries = Vector.length ls, jumps = getOpt (IntMap.find (!jumpsOf, i), [])}) tables,
       blocks = Array.foldri (fn (l, k, bs) => if k < 0 then bs else (l, k) :: bs) [] blocks}
    end

    handle M.Encode s => raise Unsupported ("encode: " ^ s)

  (* what emits the functions of a program, one after another, each in the
     room that the largest before it took; the helpers and the constants
     noted are then this program's *)
  fun emitter () = (fresh (); emitFunc (N.new ()))

  (* the image's code: each function at a multiple of 16, the stubs, the
     helpers' slots and the reals', the references patched; and where the
     slots begin and each reference to one (its offset, the slot's with its
     addend added, and the relocation of the machine's that fills it), which
     an executable's object relocates, its slots being apart from its code
     (NativeObject), and where each stub is and its size *)
  fun layout (outs : M.fixup fnOut list) =
    let
      fun align16 k = let val r = k mod 16 in if r = 0 then k else k + (16 - r) end
      fun align8 k = let val r = k mod 8 in if r = 0 then k else k + (8 - r) end
      val starts = List.foldl (fn (f : M.fixup fnOut, (at, acc)) =>
                                 let val s = align16 at in (s + Word8Vector.length (#code f), (s, f) :: acc) end)
                              (0, []) outs
      val (fend, placed) = (#1 starts, List.rev (#2 starts))
      val stubs = List.map (fn (name, code) =>
                              let val sb = N.new ()
                              in code (fn i => N.emit (sb, i)); (name, #code (M.finish sb)) end) M.stubs
      val (stubEnd, stubAt) =
        List.foldl (fn ((name, c), (at, acc)) =>
                      let val s = align16 at in (s + Word8Vector.length c, (name, s, c) :: acc) end) (fend, []) stubs
      val slotBase = align8 stubEnd
      val hs = List.rev (!helpers)
      val rs = List.rev (!reals)
      val helperAt = ListPair.zip (hs, List.tabulate (List.length hs, fn k => slotBase + 8 * k))
      val realBase = slotBase + 8 * List.length hs
      val realAt = ListPair.zip (rs, List.tabulate (List.length rs, fn k => realBase + 8 * k))
      val total = realBase + 8 * List.length rs
      val out = Word8Array.array (total, 0w0)
      fun put (at, v) = Word8Array.copyVec {src = v, dst = out, di = at}
      val funcAt = List.foldl (fn ((at, f : M.fixup fnOut), m) => IntMap.insert (m, #fid f, at + #regEntry f)) IntMap.empty placed
      val helperMap = List.foldl (fn ((h, a), m) => StringMap.insert (m, h, a)) StringMap.empty helperAt
      val realMap = List.foldl (fn ((r, a), m) => IntMap.insert (m, r, a)) IntMap.empty realAt
      (* F<g>, a function's entry for a known call; H<name>, a helper's
         slot; R<ix>, a real constant's; and the stubs *)
      fun symAt s =
        let
          fun tail () = String.extract (s, 1, NONE)
          fun number () = valOf (Int.fromString (tail ()))
        in
          case String.sub (s, 0) of
            #"F" => IntMap.find (funcAt, number ())
          | #"H" => StringMap.find (helperMap, tail ())
          | #"R" => IntMap.find (realMap, number ())
          | _ => Option.map #2 (List.find (fn (n, _, _) => n = s) stubAt)
        end
      (* (a place is often named by two fixups, one after the other) *)
      val before' = ref ("", 0)
      fun target s =
        if s = #1 (!before') then #2 (!before')
        else case symAt s of SOME a => (before' := (s, a); a) | NONE => unsup ("an unbound symbol " ^ s)
      val slotRefs = ref []
      fun patch (start, fixup) =
        case M.named fixup of
          NONE => unsup "a place of a label"
        | SOME {offset, symbol = s, add} =>
            let val t = target s + add val site = start + offset
            in
              (* a helper's slot (H) or a real's (R) *)
              if String.sub (s, 0) = #"H" orelse String.sub (s, 0) = #"R"
              then slotRefs := {site = site, slot = t, relocation = M.relocation fixup} :: !slotRefs else ();
              M.fill (out, site, fixup, t)
              handle M.Encode why => raise TooLarge (Int.toString total ^ " bytes of native code, more than the machine's calls reach: " ^ why)
            end
      val () =
        List.app (fn (at, f : M.fixup fnOut) => (put (at, #code f); List.app (fn x => patch (at, x)) (#fixups f))) placed
      val () = List.app (fn (_, a, c) => put (a, c)) stubAt
    in
      {code = Word8Array.vector out, placed = placed, stubs = List.map (fn (name, a, c) => (name, a, Word8Vector.length c)) (List.rev stubAt),
       helpers = List.map (fn (h, a) => (a, h)) helperAt, reals = List.map (fn (r, a) => (a, r)) realAt,
       slotBase = slotBase, slotRefs = List.rev (!slotRefs)}
    end
    handle Overflow => raise TooLarge "native code size overflows int"
         | Size => raise TooLarge "native code exceeds maximum array size"
end
