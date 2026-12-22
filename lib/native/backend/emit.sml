(* The emission of the native back end (docs/plans/performance/
   ir-and-optimization.md, M13, D27 A): a function's items in order into a
   buffer of lib/x64 (X64Buffer: its jumps relaxed, its labels resolved),
   their slow paths after; the landings at odd offsets with the slots live
   there (the frames' walk and the collector read them); the syncs and
   reloads through two stubs every function shares. A jump to the next
   item's label is left out only where it is the last instruction an item
   emits. Then the image: the functions, the stubs, the helpers' slots and
   the real constants' slots, the references between them patched. Beside
   the code, for an executable's debug information (NativeObject, M17):
   where the source's position changes and where the machine stack's
   pointer moves, both told by the labels put there as the code is made. *)
structure NativeEmit =
struct
  structure X = X64
  structure B = X64Buffer
  structure T = NativeTarget
  structure NL = NativeLayout
  open NativeItems

  (* what the code tells the collector at each place it may collect, for
     the verifier (NativeVerify): the item of the allocation's items that
     makes it, and the frame's slots it says are live -- at a landing, after
     the item's call; at a sync, before the item; at the entry's (Entry),
     the parameters that the frame's grow keeps in their slots *)
  datatype told = Landing | Sync | Entry
  (* rows: from where in the code it is of which position, by offset;
     depths: from where the code has how many bytes on the machine stack
     below what it was entered with (none at its start) *)
  type fnOut = {fid : int, code : Word8Vector.vector, fixups : B.fixup list, regEntry : int, frame : int, need : int,
                lands : NativeImage.landing list, told : (int * told * IntInf.int) list,
                rows : (int * Low.pos option) list, depths : (int * int) list}

  (* the stubs every function's syncs and reloads call (eax the function
     and the top's slot, fid << 12 | sp; r11 the live mask; the pc written
     before the call); they clobber rax and r11 alone *)
  fun stubCode () : (string * ((X.instr -> unit) -> unit)) list =
    let val vmf = T.vmf val rax = T.rax val r11 = T.r11 val BASE = T.base val HP = T.heap
    in
      [("Ssync", fn ins =>
          (ins (X.Mov (X.Q, X.R r11, vmf NL.VM_TOP_LIVE));
           ins (X.Mov (X.L, X.R rax, X.R r11)); ins (X.Shift (X.SHR, X.L, X.Count T.syncTopBits, X.R r11));
           ins (X.Mov (X.L, X.R r11, vmf NL.VM_FUNC));
           ins (X.Alu (X.AND, X.L, T.imm (IntInf.toInt (IntInf.pow (2, T.syncTopBits)) - 1), X.R rax));
           ins (X.Mov (X.Q, X.R BASE, X.R r11)); ins (X.Alu (X.SUB, X.Q, vmf NL.VM_STACK, X.R r11));
           ins (X.Shift (X.SAR, X.Q, X.Count 3, X.R r11));
           ins (X.Mov (X.Q, X.R r11, vmf NL.VM_FP));
           ins (X.Alu (X.ADD, X.Q, X.R r11, X.R rax)); ins (X.Mov (X.Q, X.R rax, vmf NL.VM_SP));
           ins (X.Mov (X.Q, X.R BASE, vmf NL.VM_TOP_FRAME));
           (* the allocation pointer written back (native-frames.md, M8) *)
           ins (X.Mov (X.Q, X.R HP, X.R rax)); ins (X.Alu (X.SUB, X.Q, vmf NL.VM_HEAP_FROM, X.R rax));
           ins (X.Alu (X.SUB, X.Q, vmf NL.VM_HEAP_USED, X.R rax));
           ins (X.Alu (X.ADD, X.Q, X.R rax, vmf NL.VM_BYTES_ALLOCATED)); ins (X.Alu (X.ADD, X.Q, X.R rax, vmf NL.VM_HEAP_USED));
           ins X.Ret)),
       ("Sreload", fn ins =>
          (ins (X.Mov (X.Q, vmf NL.VM_FP, X.R BASE)); ins (X.Shift (X.SHL, X.Q, X.Count 3, X.R BASE));
           ins (X.Alu (X.ADD, X.Q, vmf NL.VM_STACK, X.R BASE));
           ins (X.Mov (X.Q, vmf NL.VM_HEAP_FROM, X.R HP)); ins (X.Alu (X.ADD, X.Q, vmf NL.VM_HEAP_USED, X.R HP));
           ins X.Ret))]
    end

  (* the helpers and the real constants the functions name, for the image *)
  val helpers : string list ref = ref []
  val reals : int list ref = ref []
  fun note (r, x) = if List.exists (fn y => y = x) (!r) then () else r := x :: !r

  val syncTop = IntInf.pow (2, T.syncTopBits)
  val syncTopInt = IntInf.toInt syncTop
  fun emitFunc (info : progInfo, fid : int, nblocks : int, isNative : int -> bool, positions : Low.pos option vector,
                {regOf, slotOf = _, nslots, items = its, start, stop, maskAt, liveAcross} : NativeAlloc.alloc) : fnOut =
    let
      val b = B.new ()
      (* the blocks' labels are their numbers, and the body's nblocks *)
      val () = List.app (fn _ => ignore (B.newLabel b)) (List.tabulate (nblocks + 1, fn i => i))
      val frame = Int.max (Int.max (nslots, #bcLocals info fid), 1)
      val () = if frame > T.maxFrame then unsup ("a frame of more than " ^ Int.toString T.maxFrame ^ " slots") else ()
      val need = frame + 32
      val regEntry = ref NONE
      val lands = ref []
      val told = ref []
      val slows = ref []
      (* the blocks the slow paths share, by their keys *)
      val shares : (string * int) list ref = ref []
      (* the pcs the frame has where it waits or runs: within the
         bytecode's code of the item's position, so that a trace names its
         line; a landing's its own, which the collector's table of the
         function is keyed by (outside the function's code where its
         position's runs have none left) *)
      val (cstart, cend) = #codeRange info fid
      fun runsOf k = #pcRegions info (fid, if k >= 0 andalso k < Vector.length positions then Vector.sub (positions, k)
                                           else NONE)
      fun pcAt k = case runsOf k of (s, _) :: _ => s + 1 | [] => cstart + 1
      val taken = ref (IntMap.empty : unit IntMap.map)
      val beyond = ref cend
      fun landPc k =
        let
          fun free (s, e) = if s >= e then NONE
                            else if isSome (IntMap.find (!taken, s + 1)) then free (s + 1, e) else SOME (s + 1)
          fun first [] = NONE
            | first (r :: rs) = case free r of SOME p => SOME p | NONE => first rs
          val p = case first (runsOf k @ [(cstart, cend)]) of
                    SOME p => p
                  | NONE => (beyond := !beyond + 1; !beyond)
        in taken := IntMap.insert (!taken, p, ()); p end
      (* the line table's rows: a label where the position is another than
         the row's before, the last first *)
      val rows : (int * Low.pos option) list ref = ref []
      fun samePlace (NONE : Low.pos option, NONE : Low.pos option) = true
        | samePlace (SOME ({start = a, file = f, ...}, _), SOME ({start = b, file = g, ...}, _)) = a = b andalso f = g
        | samePlace _ = false
      fun position p =
        case !rows of
          (_, q) :: _ => if samePlace (p, q) then () else rows := (B.here b, p) :: !rows
        | [] => rows := [(B.here b, p)]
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
      fun setDepth d = if d = !depth then () else (depth := d; depths := (B.here b, d) :: !depths)
      fun jumped l = if !depth = 0 orelse !dead then () else depthAt := IntMap.insert (!depthAt, l, !depth)
      (* at a label just bound *)
      fun reached l =
        case IntMap.find (!depthAt, l) of
          SOME d => (dead := false; setDepth d)
        | NONE => if !dead then (dead := false; setDepth 0) else ()
      (* a jump not yet emitted: left out where the next item is its label *)
      val pending : int option ref = ref NONE
      fun flush () = case !pending of
                       SOME l => (pending := NONE; B.jump (b, NONE, X.Lab {label = l, add = 0}))
                     | NONE => ()
      (* an instruction; what it pushes or takes off told after it *)
      fun moved k = if !dead then () else setDepth (!depth + k)
      fun ins (X.Mov (X.Q, X.I (X.Int k), X.R d)) =
            (flush ();
             if IntInf.>= (k, 0) andalso IntInf.<= (k, 2147483647) then B.emit (b, X.Mov (X.L, X.I (X.Int k), X.R d))
             else B.emit (b, X.Mov (X.Q, X.I (X.Int k), X.R d)))
        | ins (i as X.Alu (oper, _, X.I (X.Int k), X.R 4 (* rsp *))) =
            (flush (); B.emit (b, i);
             case oper of X.SUB => moved (IntInf.toInt k) | X.ADD => moved (~ (IntInf.toInt k)) | _ => unsup "the stack's pointer changed otherwise")
        | ins (i as X.Push _) = (flush (); B.emit (b, i); moved 8)
        | ins (i as X.Pop _) = (flush (); B.emit (b, i); moved ~8)
        | ins (i as X.Jmp _) =
            (flush (); B.emit (b, i);
             if !dead orelse !depth = 0 then dead := true
             else raise Error.Bug ("native: function " ^ Int.toString fid ^ " leaves " ^ Int.toString (!depth) ^ " bytes on the machine stack"))
        | ins i = (flush (); B.emit (b, i))
      fun jcc (c, l) = (flush (); jumped l; B.jump (b, SOME c, X.Lab {label = l, add = 0}))
      fun jmp l = (flush (); jumped l; dead := true; pending := SOME l)
      fun bind l = (flush (); if l = ~2 then regEntry := SOME (B.here b) else (B.bind (b, l); reached l))
      fun lab () = B.newLabel b
      fun seq () = (flush (); b)
      fun helperOp name = (note (helpers, name); T.rip ("H" ^ name))
      fun funcRef g = T.sym ("F" ^ Int.toString g)
      fun real (ix, d) = (note (reals, ix); ins (X.MovSd (T.rip ("R" ^ Int.toString ix), X.X d)))
      (* the function's part of the sync's word, in an IntInf: past a 31-bit int (R41) *)
      val fidWord = IntInf.* (IntInf.fromInt fid, syncTop)
      fun syncCode (sp, mask : IntInf.int, pc) =
        (if sp >= syncTopInt then unsup "a sync's top past its bits" else ();
         if fid >= T.maxFunctions then unsup "a function past the sync's bits" else ();
         ins (X.Mov (X.L, T.imm pc, T.vmf NL.VM_PC));
         ins (X.Mov (X.L, X.I (X.Int (IntInf.+ (fidWord, IntInf.fromInt sp))), X.R T.rax));
         loadImm (ins, mask, T.r11);
         ins (X.Call (X.Near (T.sym "Ssync"))))
      fun reloadCode () = ins (X.Call (X.Near (T.sym "Sreload")))
      (* the registers live across item i: the vregs whose ranges cover it,
         from a sweep over them by their starts *)
      val byStart = msort (fn (u, v) => Array.sub (start, u) < Array.sub (start, v))
                          (List.filter (fn v => Array.sub (start, v) >= 0) (List.tabulate (Array.length start, fn v => v)))
      val rest = ref byStart
      val active = ref ([] : int list)
      fun advance i =
        let
          fun take () =
            case !rest of
              v :: vs => if Array.sub (start, v) <= 2 * i then (active := v :: !active; rest := vs; take ()) else ()
            | [] => ()
        in take (); active := List.filter (fn v => Array.sub (stop, v) >= 2 * i) (!active) end
      (* what item i (the selection's item orig) emits, a refusal saying which *)
      fun at (i, orig, th) =
        (position (if orig >= 0 andalso orig < Vector.length positions then Vector.sub (positions, orig) else NONE); th ())
        handle Unsupported s => raise Unsupported (s ^ ", in item " ^ Int.toString i ^ " (selected as " ^ Int.toString orig ^ ")")
      fun envFor (i, orig, usub, dsub, defs, temps, none) =
        let
          (* the slow paths run after the last item: what is live across them is
             taken now -- nothing of the registers across a call, whose live
             out the allocation spilled, nor across a tail call or a return,
             a range that spans the item over a hole in it being no value *)
          val act = if none then [] else !active
          fun r v = regOf (mapSub (usub, v))
          and mapSub (sub, v) = case List.find (fn (a, _) => a = v) sub of SOME (_, w) => w | NONE => v
          fun opnd v = let val w = mapSub (usub, v) in if w <= ~2 then T.slotOp (~2 - w) else X.R (regOf w) end
          fun d v = let val w = mapSub (dsub, v) in if w < 0 then ~1 else regOf w end
          fun across also =
            let
              val out = liveAcross (orig, List.filter (fn v => Array.sub (stop, v) >= 2 * i + 1 andalso
                                                              not (List.exists (fn w => w = v) defs) andalso
                                                              not (List.exists (fn w => w = v) temps)) act)
              val also' = List.filter (fn w => w >= 0) (List.map (fn v => mapSub (usub, v)) also)
            in out @ List.filter (fn v => not (List.exists (fn w => w = v) out)) also' end
          fun uniq [] = [] | uniq (x :: xs) = x :: uniq (List.filter (fn y => y <> x) xs)
          fun safe {pre, pushed, helper, sync, also, post} =
            let
              val all = across also
              val gl = uniq (List.map regOf (List.filter (fn v => clsOf v = G) all))
              val gl = if sync then gl else List.filter T.callerSaved gl
              val fl = List.filter T.callerSavedF (uniq (List.map regOf (List.filter (fn v => clsOf v = F) all)))
              val k = List.length gl
              (* the xmm registers' room: below rsp, or on Windows the frame's own (NativeTarget.keptAt) *)
              val (fsz, fat) = if !T.windows then (0, T.keptAt) else (16 * ((List.length fl + 1) div 2), 0)
            in
              ignore (List.foldl (fn (g, j) => (ins (X.Mov (X.Q, X.R g, T.slotOp (frame + j))); j + 1)) 0 gl);
              if fsz > 0 then ins (X.Alu (X.SUB, X.Q, T.imm fsz, X.R T.rsp)) else ();
              ignore (List.foldl (fn (x, j) => (ins (X.MovSd (X.X x, T.mb (T.rsp, fat + 8 * j))); j + 1)) 0 fl);
              pre k;
              if sync then
                let val mask = maskAt (orig, false)
                in told := (i, Sync, mask) :: !told; syncCode (frame + k + pushed, mask, pcAt orig) end
              else ();
              ins (X.Mov (X.Q, X.R T.vm, X.R (T.cArg 0)));
              ins (X.Call (X.Ind (helperOp helper)));
              if sync then reloadCode () else ();
              post fsz;
              ignore (List.foldl (fn (x, j) => (ins (X.MovSd (T.mb (T.rsp, fat + 8 * j), X.X x)); j + 1)) 0 fl);
              if fsz > 0 then ins (X.Alu (X.ADD, X.Q, T.imm fsz, X.R T.rsp)) else ();
              ignore (List.foldl (fn (g, j) => (ins (X.Mov (X.Q, T.slotOp (frame + j), X.R g)); j + 1)) 0 gl)
            end
          fun landing l =
            (flush ();
             B.align (b, 2, B.Nops); B.emit (b, X.Nop);
             B.bind (b, l); dead := false; setDepth 0;
             let val mask = maskAt (orig, true)
             in lands := (l, landPc orig, mask) :: !lands; told := (i, Landing, mask) :: !told end)
          fun slow th = let val l = B.newLabel b in slows := (l, fn () => at (i, orig, th)) :: !slows; l end
          fun shared (key, th) =
            case List.find (fn (k, _) => k = key) (!shares) of
              SOME (_, l) => l
            | NONE => let val l = B.newLabel b
                      in shares := (key, l) :: !shares; slows := (l, fn () => (position NONE; th ())) :: !slows; l end
          fun sync nargs =
            let val mask = IntInf.- (IntInf.<< (1, Word.fromInt (Int.min (nargs, 64))), 1)
            in told := (i, Entry, mask) :: !told; syncCode (frame, mask, pcAt orig) end
        in
          Env {seq = seq, r = r, d = d, opnd = opnd, ins = ins, jcc = jcc, jmp = jmp, bind = bind, lab = lab,
               landing = landing, need = need, frame = frame, fid = fid, slow = slow, shared = shared, safe = safe, real = real,
               helperOp = helperOp, funcRef = funcRef, native = isNative, sync = sync, reload = reloadCode}
        end
      val n = Vector.length its
      fun one (i, it) =
        (advance i;
         case it of
           Lab l => bind l
         | Op {usub, dsub, defs, temps, emit, orig, clobAll, exit, targets, ...} =>
             (at (i, orig, fn () => emit (envFor (i, orig, usub, dsub, defs, temps, clobAll orelse (exit andalso null targets))));
              (* a jump to the next item's label, the item's last, left out *)
              case (!pending, if i + 1 < n then SOME (Vector.sub (its, i + 1)) else NONE) of
                (SOME l, SOME (Lab l')) => if l = l' then pending := NONE else flush ()
              | _ => flush ()))
      val () = Vector.appi one its
      fun drain () =
        case !slows of
          [] => ()
        | ss => (slows := []; List.app (fn (l, th) => (dead := true; B.bind (b, l); reached l; th (); flush ())) (List.rev ss); drain ())
      val () = drain ()
      val {code, fixups, labelOffset, ...} = B.finish (b, fn _ => true)
      val () = List.app (fn {referent = X.ToLabel _, ...} => unsup "a jump to a label never bound" | _ => ()) fixups
      fun offsetOf l = case labelOffset l of SOME k => k | NONE => unsup "a landing never bound"
      val landings = List.rev (List.map (fn (l, pc, mask) =>
                                           let val off = offsetOf l
                                           in if off mod 2 = 1 then {offset = off, pc = pc, mask = mask}
                                              else unsup "a landing at an even offset"
                                           end) (!lands))
      (* by offset, the last of those at one place alone: the others are of
         no code *)
      fun placed xs =
        List.foldl (fn ((l, x), acc) => let val at = offsetOf l
                                        in case acc of (at', _) :: _ => if at' = at then acc else (at, x) :: acc | [] => [(at, x)] end) [] xs
    in
      {fid = fid, code = code, fixups = fixups, regEntry = case !regEntry of SOME l => offsetOf l | NONE => 0,
       frame = frame, need = need, lands = landings, told = List.rev (!told), rows = placed (!rows), depths = placed (!depths)}
    end

  (* the image's code: each function at a multiple of 16, the stubs, the
     helpers' slots and the reals', the references patched; and where the
     slots begin and each reference to one (its offset and the slot's, its
     addend added), which an executable's object relocates, its slots
     being apart from its code (NativeObject), and where each stub is and
     its size *)
  fun layout (outs : fnOut list) =
    let
      fun align16 k = (k + 15) div 16 * 16
      val starts = List.foldl (fn (f : fnOut, (at, acc)) => (align16 at + Word8Vector.length (#code f), (align16 at, f) :: acc))
                              (0, []) outs
      val (fend, placed) = (#1 starts, List.rev (#2 starts))
      val stubs = List.map (fn (name, code) =>
                              let val sb = B.new ()
                              in code (fn i => B.emit (sb, i)); (name, #code (B.finish (sb, fn _ => true))) end) (stubCode ())
      val (stubEnd, stubAt) =
        List.foldl (fn ((name, c), (at, acc)) => (align16 at + Word8Vector.length c, (name, align16 at, c) :: acc)) (fend, []) stubs
      val slotBase = (stubEnd + 7) div 8 * 8
      val hs = List.rev (!helpers)
      val rs = List.rev (!reals)
      val helperAt = ListPair.zip (hs, List.tabulate (List.length hs, fn k => slotBase + 8 * k))
      val realBase = slotBase + 8 * List.length hs
      val realAt = ListPair.zip (rs, List.tabulate (List.length rs, fn k => realBase + 8 * k))
      val total = realBase + 8 * List.length rs
      val out = Word8Array.array (total, 0w0)
      fun put (at, v) = Word8Array.copyVec {src = v, dst = out, di = at}
      val funcAt = List.foldl (fn ((at, f : fnOut), m) => IntMap.insert (m, #fid f, at + #regEntry f)) IntMap.empty placed
      (* F<g>, a function's entry for a known call; H<name>, a helper's
         slot; R<ix>, a real constant's; and the stubs *)
      fun symAt s =
        let val tail = String.extract (s, 1, NONE)
        in
          case (String.sub (s, 0), Int.fromString tail) of
            (#"F", SOME g) => IntMap.find (funcAt, g)
          | (#"H", _) => Option.map #2 (List.find (fn (h, _) => h = tail) helperAt)
          | (#"R", SOME ix) => Option.map #2 (List.find (fn (r, _) => r = ix) realAt)
          | _ => (case List.find (fn (n, _, _) => n = s) stubAt of SOME (_, a, _) => SOME a | NONE => NONE)
        end
      fun target s = case symAt s of SOME a => a | NONE => unsup ("an unbound symbol " ^ s)
      fun put32 (at, v) =
        let val w = Word32.fromInt v
        in List.app (fn k => Word8Array.update (out, at + k, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, Word.fromInt (8 * k)), 0wxFF)))))
                    [0, 1, 2, 3]
        end
      val slotRefs = ref []
      fun patch (site, s, addend) =
        let val t = target s + IntInf.toInt addend
        in
          (* a helper's slot (H) or a real's (R) *)
          if String.sub (s, 0) = #"H" orelse String.sub (s, 0) = #"R" then slotRefs := (site, t) :: !slotRefs else ();
          put32 (site, t - site)
        end
      val () =
        List.app (fn (at, f : fnOut) =>
                    (put (at, #code f);
                     List.app (fn {offset, kind, referent, addend, ...} =>
                                 case (kind, referent) of
                                   (X.PC32, X.ToSymbol s) => patch (at + offset, s, addend)
                                 | (X.PLT32, X.ToSymbol s) => patch (at + offset, s, addend)
                                 | _ => unsup "a fixup not PC-relative to a symbol") (#fixups f)))
                 placed
      val () = List.app (fn (_, a, c) => put (a, c)) stubAt
    in
      {code = Word8Array.vector out, placed = placed, stubs = List.map (fn (name, a, c) => (name, a, Word8Vector.length c)) (List.rev stubAt),
       helpers = List.map (fn (h, a) => (a, h)) helperAt, reals = List.map (fn (r, a) => (a, r)) realAt,
       slotBase = slotBase, slotRefs = List.rev (!slotRefs)}
    end
end
