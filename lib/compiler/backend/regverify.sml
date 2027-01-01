(* A check of the register code (src/isa/regs.sml): the code Regs makes, the
   program Link makes of units, and the units UnitFile reads back
   (docs/plans/correctness/linting.md, M8; D8-D10). It finds the bugs of
   Regs and Link that the VM's loader lets through and the JIT's tier 2
   would trust (docs/plans/correctness/linting.md, E7): it checks what the
   compiler says of the code, not that the code is safe, since a value read
   from the heap or a polymorphic function is of any representation and
   the compiler's types alone say what it is (a downcast, trusted and
   counted).

   What each instruction reads, writes, leaves and takes, what must come
   after it and which primitives it names are RegCodes' tables, generated
   from src/isa; what the program declares -- each register's
   representation, each function's arity, result and captures, each
   global's representation -- is the code's meta (Code.meta, from Lower).
   The dataflow is this, one forward pass over each function's items:
   * each register holds a representation (Low.repCode) under the order
     x <= x, x <= any, con0 <= con, ptr <= con, or is unset. A write of m
     into a register declared q is right where m <= q, a downcast where
     q < m, and a breach otherwise; a read that wants q of a register
     holding m the same, and a breach where it is unset;
   * at the entry, the parameters are set and nothing else; the scratch,
     the last register, holds nothing at a label;
   * a label's state is the meet of the ways into it, which go forward but
     a jump back to a loop head (meta.loops), whose registers are then what
     they are declared, as at a handler's block; a jump back sets every
     register the head has set; the handlers pushed are as many on every
     way in, and none where the frame is left;
   * a fact of a register's value: its constructor's tag (a constructor
     made, a tag tested), the tags it may have (made on the ways into a
     label), another tag than one, or a closure of a function. A tag test a
     fact answers leaves the other way untaken -- JUMPIFNOTTAG,
     a SWITCH, or a JUMPIF or JUMPIFNOT of an imm_eq of a tag and a small
     int or a tag a fact gives (tagTest: an inlined function of `=` with a
     constructor, ir-and-optimization M2). So a value that is one of two
     constant constructors is not taken apart where the program matches it
     against a third, with an argument: LowShapes knows such a way on Low by
     the same sets. FIELD and DECON of another tag than a fact says are
     breaches, and of one of the two or more it says;
   * which value each register holds, by a number, and of a value that is
     a tag, a small int or an imm_eq what it was made of (def): so such a
     test is known wherever its parts were made, since gvn takes a tag, and
     what a test of it said, from the first place that made it
     (ir-and-optimization M4); and which values have the same tag, on the
     way where two tags compared were equal: a test of one's tests the
     other's (same);
   * a known call passes the callee's parameters, a closure is of a
     function of one parameter and captures what each of its closures
     captures, ENV and SELF are only in a function closures are made of and
     no known call calls, a primitive's arguments and result are what its
     type says (Prims.repsOf);
   * which variable of Low each register holds, where Regs left notes
     (Code.noting): an instruction reads the register of a variable that
     the register was given for it and not written since, on every way here,
     the ways back to a loop's head among them. So what an instruction that
     was not made, or the sharing of a register too soon, leaves in a
     register is not read for another's value, though it was set and is of
     the same representation (holds);
   * a suspension's code says BLACKHOLE before anything that may give the
     worker to another fiber: a call, a jump back, a primitive on the
     stack (gives). So a suspension is claimed in one step, as every other
     fiber sees it (docs/ir.md, Suspensions; runtime/fiber.c).

   It runs from level 1 of the lint, the boundaries, by its cost (docs/ir.md,
   Levels: the compiler's compile 4.4% more, HaMLet's 1.6%, MLton's 0.8%),
   through Pass.checkAt, after the stage `registers` (stage, key regverify),
   each unit once when it is compiled: a link checks the units' interfaces
   (Link.Mismatch), and checks the whole program it makes only where
   level 2 or RUNE_REGVERIFY_LINK says (linked, key regverify-link).
   RUNE_REGVERIFY=1 runs it at every level, 0 at none, and census prints
   its counts.
   RUNE_REGVERIFY_INJECT corrupts the code Regs made, for its negative
   tests (inject). *)
structure RegVerify =
struct
  structure C = Code
  structure R = RegCodes

  fun i2s n = Int.toString n

  (* ---- representations ---- *)

  val UNSET = ~1
  val ANY = 0
  val RINT = 1
  val RWORD = 2
  val RREAL = 3
  val RCHAR = 4
  val RCON0 = 5
  val RPTR = 6
  val RCON = 7
  val RUNIT = 8
  val RINT64 = 9
  val RWORD64 = 10

  fun repName r = if r = UNSET then "unset" else Low.repName (Low.repOfCode r)

  fun le (a, b) = a = b orelse b = ANY orelse (b = RCON andalso (a = RCON0 orelse a = RPTR))
  fun conish a = a = RCON0 orelse a = RPTR orelse a = RCON
  fun lub (a, b) =
    if le (a, b) then b else if le (b, a) then a else if conish a andalso conish b then RCON else ANY

  (* A register's cell: its representation, or UNSET, and a fact of its
     value, in one int: (rep + 1) + 16 * fact. A fact is 0, none; ~1 - i, a
     constructor of a tag of the i-th set of the function's (sets), of two
     tags or more; else one of three of a number k, by its rest by 3: one of
     tag k, one of another tag than k, a closure of the function of index k.
     Of a number too large for a cell in an int of 31 bits it says nothing. *)
  val mostFact = 20000000
  fun factOfTag k = if k < 0 orelse k > mostFact then 0 else 3 * k + 1
  fun factOfOther k = if k < 0 orelse k > mostFact then 0 else 3 * k + 2
  fun factOfClosure k = if k < 0 orelse k > mostFact then 0 else 3 * k + 3
  fun isTag fact = fact > 0 andalso fact mod 3 = 1
  fun isOther fact = fact > 0 andalso fact mod 3 = 2
  fun isClosure fact = fact > 0 andalso fact mod 3 = 0
  (* the number of a fact above 0 *)
  fun numberOf fact = (fact - 1) div 3
  fun cRep x = x mod 16 - 1
  fun cFact x = x div 16
  fun cell (r, fact) = r + 1 + 16 * fact
  val cUnset = 0

  (* What a value is that a test of a tag may be made of: the tag of the
     value v (CONTAG), a small int (INT), or whether the values a and b are
     the same (imm_eq). *)
  datatype def = TagOf of int | Small of int | Equal of int * int
  (* What an imm_eq of tags says: whether the tag of the value x is k, or
     that of the value y. *)
  datatype tagTest = TagIs of int * int | TagsEqual of int * int

  (* ---- the switch ---- *)

  fun setting () = case OS.Process.getEnv "RUNE_REGVERIFY" of SOME s => s | NONE => ""
  (* the level of lint it runs from: 1, unless RUNE_REGVERIFY says always
     (any level, off too) or never *)
  fun level () = case setting () of "" => SOME 1 | "0" => NONE | _ => SOME Pass.off

  (* ---- the primitives, by number ---- *)

  val primTables : (string vector * int vector * int vector vector * int vector * bool vector) option ref = ref NONE
  val () = CompilerState.cellRoot ("RegVerify.primTables", primTables)
  fun prims () =
    case !primTables of
      SOME t => t
    | NONE =>
        let
          val n = List.foldl (fn ((_, i, _), m) => Int.max (m, i + 1)) 0 Prims.table
          val names = Array.array (n, "")
          val arities = Array.array (n, ~1)
          val () = List.app (fn (s, i, a) => (Array.update (names, i, s); Array.update (arities, i, a))) Prims.table
          val names = Array.vector names
          val rs = Vector.tabulate (n, fn i => case Prims.repsAt i of SOME (a, r) => (Vector.fromList a, r) | NONE => (Vector.fromList [], ANY))
          val image = Array.array (n, false)
          val () = List.app (fn s => case Prims.find s of SOME (i, _) => Array.update (image, i, true) | NONE => ()) R.imagePrims
          val t = (names, Array.vector arities, Vector.map #1 rs, Vector.map #2 rs, Array.vector image)
        in primTables := SOME t; t end

  (* ---- what the tables say of each opcode, worked out once ---- *)

  (* its operands before its list, and what each is to it; the position of
     the operand that says how long its list is (~1: none), whether that
     names a primitive, and what each register of the list holds; the
     positions of its label, its primitive, the function it calls known or
     makes a closure of, the tag of a constructor it makes, the count of the
     table after it (~1: none); whether it takes what the one before left,
     reads the running closure, names only image primitives (1) or none
     (0, ~1: either); what it leaves, for which opcode (~1: none); what a
     handler it installs begins with (~1: none); where control goes; what it
     does to the handlers *)
  type opinfo = {nfixed : int, roles : R.role list, listAt : int, listPrim : bool, listHolds : R.value option,
                 label : int, prim : int, known : int, closes : int, tag : int, table : int,
                 takes : bool, readsClosure : bool, image : int,
                 leavesFor : int, leaves : R.value, begins : int, flow : R.flow, handlers : R.handlers,
                 rd : (int * R.value) list, wr : (int * R.value) list, simple : bool}
  val opInfos : opinfo vector option ref = ref NONE
  val () = CompilerState.cellRoot ("RegVerify.opInfos", opInfos)
  fun opInfo () : opinfo vector =
    case !opInfos of
      SOME v => v
    | NONE =>
        let
          fun one opc : opinfo =
            let
              val kinds = Vector.sub (R.operandKinds, opc)
              fun find (_, []) = ~1
                | find (k, x :: rest) = if x = R.kindLabel orelse x = R.kindHandlerLabel then k else find (k + 1, rest)
              val implicit = Vector.sub (R.implicit, opc)
              val order = Vector.sub (R.order, opc)
              val leavesV = List.foldl (fn (R.Leaves v, _) => SOME v | (_, acc) => acc) NONE implicit
              val thenOp = List.foldl (fn (R.Then x, _) => x | (_, acc) => acc) ~1 order
              val roles = Vector.sub (R.roles, opc)
              fun pick f = List.rev (#2 (List.foldl (fn (r, (k, acc)) => (k + 1, case f r of SOME v => (k, v) :: acc | NONE => acc))
                                                    (0, []) roles))
              val rd = pick (fn R.Reads v => SOME v | _ => NONE)
              val wr = pick (fn R.Writes v => SOME v | _ => NONE)
              val tag = if opc = R.CON0 orelse opc = R.CON orelse opc = R.CONN then 1 else ~1
            in
              {nfixed = List.length kinds, roles = Vector.sub (R.roles, opc), listAt = Vector.sub (R.listAt, opc),
               listPrim = Vector.sub (R.listPrim, opc), listHolds = Vector.sub (R.listHolds, opc),
               label = find (0, kinds),
               prim = case Vector.sub (R.listHolds, opc) of SOME (R.ArgsOf k) => k | _ => ~1,
               known = List.foldl (fn (R.CallsKnown k, _) => k | (_, acc) => acc) ~1 implicit,
               closes = List.foldl (fn (R.MakesClosure k, _) => k | (_, acc) => acc) ~1 implicit,
               (* the facts it makes, by hand: a constructor's tag *)
               tag = tag,
               table = List.foldl (fn (R.Table (k, _), _) => k | (_, acc) => acc) ~1 order,
               takes = List.exists (fn R.Takes => true | _ => false) implicit,
               readsClosure = List.exists (fn R.ReadsClosure => true | _ => false) implicit,
               image = case Vector.sub (R.imageOnly, opc) of SOME true => 1 | SOME false => 0 | NONE => ~1,
               leavesFor = case leavesV of SOME _ => thenOp | NONE => ~1,
               leaves = case leavesV of SOME v => v | NONE => R.Is 0,
               begins = List.foldl (fn (R.Begins (_, x), _) => x | (_, acc) => acc) ~1 order,
               flow = Vector.sub (R.flow, opc), handlers = Vector.sub (R.handlers, opc),
               rd = rd, wr = wr,
               (* one that only reads and writes its operands -- making a
                  constructor, taking one apart, reading the closure at
                  most -- and goes on; but BLACKHOLE and RESULTX, whose places
                  have a rule *)
               simple = Vector.sub (R.listAt, opc) < 0 andalso opc <> R.BLACKHOLE andalso opc <> R.RESULTX
                        andalso List.all (fn R.ReadsClosure => true | _ => false) implicit andalso List.null order
                        andalso Vector.sub (R.imageOnly, opc) = NONE andalso Vector.sub (R.flow, opc) = R.Next
                        andalso Vector.sub (R.handlers, opc) = R.Keeps}
            end
          val v = Vector.tabulate (R.count, one)
        in opInfos := SOME v; v end

  fun nth (x :: _, 0) = x
    | nth (_ :: rest, k) = nth (rest, k - 1)
    | nth ([], _) = ~1
  fun drop (xs, 0) = SOME xs
    | drop (_ :: rest, k) = drop (rest, k - 1)
    | drop ([], _) = NONE

  fun copyCells (a : int array) : int array =
    let
      val n = Array.length a
      val b = Array.array (n, 0)
      fun go i = if i < n then (Array.update (b, i, Array.sub (a, i)); go (i + 1)) else ()
    in go 0; b end

  (* the opcode of an instruction in any of its forms, ~1 for what is none:
     Regs makes an Op of one that names no label, and a unit read back has an
     Ops of each (UnitFile), so a rule that knows one form alone holds a
     program fresh from the compiler and not the same one linked from the
     cache *)
  fun opcodeOf (it : C.item) : int =
    case it of
      C.Op (opc, _) => opc
    | C.Ops (opc, _) => opc
    | C.OpLab (opc, _) => opc
    | C.OpLabImm (opc, _, _) => opc
    | C.Lab _ => ~1
    | C.Pos _ => ~1
    | C.Note _ => ~1

  (* ---- the check of a program ---- *)

  (* What holds on the ways into a label that comes after them: the cells of
     the registers, the numbers of the values they hold, the pairs of values
     of the same tag, and the handlers pushed. *)
  type state = int array * int array * (int * int) list * int

  (* A set of tags, as the shapes' lint has it; that of a bool's two, which
     most ways that meet make. *)
  structure S = LowShapes
  val boolTags : S.set = S.ofList [0, 1]

  (* mode: "whole", a program whose every function and global is there;
     "unit", a unit's code, whose functions past its own are imports and
     whose globals another unit sets hold anything; "linked" *)
  fun verify (mode : string, p : C.program) : {breaches : int, messages : string list, counts : (string * int) list} =
    let
      val funcs = Vector.fromList (List.filter (fn (f : C.func) => isSome (#meta f)) (#funcs p))
      val nf = Vector.length funcs
      val unitMode = mode = "unit"
      val maxId = Vector.foldl (fn (f : C.func, m) => Int.max (#id f, m)) 0 funcs
      val indexOf = Array.array (maxId + 1, ~1)
      val () = Vector.appi (fn (i, f : C.func) => Array.update (indexOf, #id f, i)) funcs
      fun idx fid = if fid >= 0 andalso fid <= maxId then Array.sub (indexOf, fid) else ~1
      val metas : C.meta vector = Vector.map (fn (f : C.func) => valOf (#meta f)) funcs
      val repsV : int vector vector = Vector.map (fn (m : C.meta) => Vector.fromList (#reps m)) metas
      val captV : int vector vector = Vector.map (fn (m : C.meta) => Vector.fromList (#captures m)) metas
      val arities : int vector = Vector.map #arity metas
      val results : int vector = Vector.map #result metas
      fun arityOf i = Vector.sub (arities, i)
      fun resultOf i = Vector.sub (results, i)
      val consts = Vector.fromList (#consts p)
      val nconsts = Vector.length consts
      val nglobals = #nglobals p
      val greps = case #globalReps p of [] => Vector.tabulate (nglobals, fn _ => ANY) | rs => Vector.fromList rs
      fun globalRep g = if g >= 0 andalso g < Vector.length greps then Vector.sub (greps, g) else ANY
      val (primNames, primArities, primArgs, primRes, primImage) = prims ()
      val infos = opInfo ()
      val nprims = Vector.length primNames
      val immEq = case Prims.find "imm_eq" of SOME (i, _) => i | NONE => ~1
      fun primName pn = if pn >= 0 andalso pn < nprims then Vector.sub (primNames, pn) else "primitive " ^ i2s pn
      fun opName opc = if opc >= 0 andalso opc < R.count then Vector.sub (R.names, opc) else "opcode " ^ i2s opc
      fun constRep k =
        if k < 0 orelse k >= nconsts then ANY
        else case Vector.sub (consts, k) of
               Literal.CInt _ => RINT | Literal.CWord _ => RWORD | Literal.CInt64 _ => RINT64
             | Literal.CWord64 _ => RWORD64 | Literal.CReal _ => RREAL | Literal.CString _ => RPTR
             | Literal.CChar _ => RCHAR

      (* the labels of the program: the function that has it, where it is
         a handler's what its block begins with, the state of the ways into
         it, the function whose loop head it is, and the state there *)
      val nlabels = Int.max (#nlabels p, 0)
      val labelFn = Array.array (nlabels, ~1)
      (* and what gave the worker away on a way into it: an opcode, or ~1 *)
      val gaveAt = Array.array (nlabels, ~1)
      val handlerOf = Array.array (nlabels, ~1)
      val pending : state option array = Array.array (nlabels, NONE)
      val heads : (int array * int) option array = Array.array (nlabels, NONE)
      val loopOf = Array.array (nlabels, ~1)
      (* ... and the variables its registers hold on the ways into it, with
         the handlers pushed there (holds) *)
      val pendingHolds : (int array * int list) option array = Array.array (nlabels, NONE)

      (* what the functions do that a check of another needs: closures made
         of them, known calls of them, their closure read (by what) *)
      val closed = Array.array (nf, false)
      val calledKnown = Array.array (nf, false)
      val readsClosure : string option array = Array.array (nf, NONE)

      (* ---- the counts and the breaches ---- *)
      val nbreach = ref 0
      val msgs : string list ref = ref []
      val ninstr = ref 0
      val downcasts = Array.array (R.count, 0)
      val unchecked = ref 0

      fun func (fi : int) =
        let
          val f = Vector.sub (funcs, fi)
          val {arity, loops, result = declaredResult, ...} = Vector.sub (metas, fi)
          val reps = Vector.sub (repsV, fi)
          val capt = Vector.sub (captV, fi)
          val nl = #nlocals f
          val nl1 = Int.max (nl, 1)
          val scratch = nl - 1
          val pos = ref 0
          (* the instruction being checked, for the message (~1: none) *)
          val curOpc = ref ~1
          val curOps : int list ref = ref []
          fun breach msg =
            (nbreach := !nbreach + 1;
             if !nbreach <= 50
             then msgs := ("function " ^ #name f ^ " (f" ^ i2s (#id f) ^ "), item " ^ i2s (!pos)
                           ^ (if !curOpc < 0 then "" else " (" ^ String.concatWith " " (opName (!curOpc) :: List.map i2s (!curOps)) ^ ")")
                           ^ ": " ^ msg) :: !msgs
             else ())
          val () = if Vector.length reps <> nl then breach ("the meta has " ^ i2s (Vector.length reps) ^ " representations for "
                                                            ^ i2s nl ^ " registers") else ()
          val () = if arity > nl then breach ("arity " ^ i2s arity ^ " in a frame of " ^ i2s nl) else ()
          fun decl r = if r >= 0 andalso r < Vector.length reps then Vector.sub (reps, r) else ANY
          val () = List.app (fn l => if l >= 0 andalso l < nlabels then Array.update (loopOf, l, fi)
                                     else breach ("the loop head L" ^ i2s l ^ " is no label")) loops

          (* the state: the cells and the values' numbers, each shared with
             a label's pending state until one is written (copied then), the
             pairs of the same tag, and the handlers pushed *)
          val c : int array ref =
            ref (let val a = Array.array (nl1, cUnset)
                     fun go r = if r < arity andalso r < nl1 then (Array.update (a, r, cell (decl r, 0)); go (r + 1)) else ()
                 in go 0; a end)
          val shared = ref false
          fun mine () = (if !shared then (c := copyCells (!c); shared := false) else (); !c)
          fun setCell (r, x) = if r < 0 orelse r >= nl1 then () else Array.update (mine (), r, x)
          (* a value's number: where it is in defs, which says what it was
             made of, or one below 0, of which nothing is said (fresh). The
             same number is the same value, on whatever way: a register is
             given a new one where it is written, but by a MOVE, and where
             the ways into a label hold two values or the code comes back.
             Kept only in a function that takes a tag, since no other
             compares two *)
          val numbering = List.exists (fn it => opcodeOf it = R.CONTAG) (#code f)
          val nfresh = ref 0
          fun fresh () = (nfresh := !nfresh - 1; !nfresh)
          val defs : def array ref = ref (Array.array (8, Small 0))
          val ndefs = ref 0
          fun define (d : def) : int =
            let val n = !ndefs val old = !defs
            in
              if n < Array.length old then ()
              else defs := Array.tabulate (2 * n, fn i => if i < n then Array.sub (old, i) else d);
              Array.update (!defs, n, d);
              ndefs := n + 1;
              n
            end
          fun defOf v = if v < 0 then NONE else SOME (Array.sub (!defs, v))
          fun freshAll () = Array.tabulate (nl1, fn _ => fresh ())
          val vals : int array ref = ref (freshAll ())
          val sharedVals = ref false
          fun setVal (r, v) =
            if not numbering orelse r < 0 orelse r >= nl1 then ()
            else
              (if !sharedVals then (vals := copyCells (!vals); sharedVals := false) else ();
               Array.update (!vals, r, v))
          fun valueIn r = if r < 0 orelse r >= nl1 then fresh () else Array.sub (!vals, r)
          (* the value of each captured one (ENV) and global (GLOBAL) read so
             far, which Lower reads again at each use: a captured one's for
             good, a global's until a call or a SETGLOBAL may give it another
             (that of a result: Lower.sumGlobals) *)
          val captured : int IntMap.map ref = ref IntMap.empty
          val globals : int IntMap.map ref = ref IntMap.empty
          fun again (known : int IntMap.map ref, i) =
            if not numbering then fresh ()
            else
              case IntMap.find (!known, i) of
                SOME v => v
              | NONE => let val v = fresh () in known := IntMap.insert (!known, i, v); v end
          val same : (int * int) list ref = ref []
          val depth = ref 0

          (* ---- which variable of Low each register holds, by the notes of
             Regs: ~1, none that is known ---- *)
          val noted = case #code f of C.Note _ :: _ => true | _ => false
          val holds : int array ref = ref (Array.array (if noted then nl1 else 0, ~1))
          val sharedHolds = ref false
          fun ownHolds () = if !sharedHolds then copyCells (!holds) else (sharedHolds := true; !holds)
          (* where each variable is last read, by the items' places *)
          val lastRead : int array ref = ref (Array.array (0, ~1))
          (* the handlers pushed here, the last first: at a raise a register
             written since its push holds what it held or what it was given *)
          val region : int list ref = ref []
          (* what the instructions after the last note are to make, where *)
          val making = ref (~1, ~1)
          val isMade = ref true
          (* the variables held at each loop's head, and where the head is;
             and those held at each jump back to it, which are looked at once
             every read of the function is known *)
          val headHolds : (int * (int array * int)) list ref = ref []
          val backHolds : (int * int array * int) list ref = ref []
          fun held x = if x < 0 then "nothing known" else "v" ^ i2s x
          fun holdIn r = if noted andalso r >= 0 andalso r < nl1 then Array.sub (!holds, r) else ~1
          fun setHold (r, x) =
            if not noted orelse r < 0 orelse r >= nl1 then ()
            else
              (if !sharedHolds then (holds := copyCells (!holds); sharedHolds := false) else ();
               Array.update (!holds, r, x);
               List.app (fn l => case Array.sub (pendingHolds, l) of SOME (a, _) => Array.update (a, r, ~1) | NONE => ()) (!region))
          (* register d was written, with the variable from where the
             instruction only copies one *)
          fun gains (d, from) =
            if not noted then ()
            else if d = #1 (!making) then (isMade := true; setHold (d, #2 (!making)))
            else setHold (d, from)
          fun readFor x = if x >= 0 andalso x < Array.length (!lastRead) then Array.update (!lastRead, x, !pos) else ()
          fun endMaking () =
            (if !isMade then ()
             else breach ("nothing leaves v" ^ i2s (#2 (!making)) ^ " in register " ^ i2s (#1 (!making)));
             making := (~1, ~1); isMade := true)
          fun mergeHolds (a, b) =
            let fun go r = if r < nl1 then (if Array.sub (a, r) = Array.sub (b, r) then () else Array.update (a, r, ~1); go (r + 1)) else ()
            in go 0 end
          fun arriveHolds l =
            if not noted then ()
            else
              case Array.sub (pendingHolds, l) of
                NONE => Array.update (pendingHolds, l, SOME (ownHolds (), !region))
              | SOME (a, _) => if a = !holds then () else mergeHolds (a, !holds)
          fun labelHolds (l, fall, loop) =
            if not noted then ()
            else
              (case (fall, Array.sub (pendingHolds, l)) of
                 (_, NONE) => ()
               | (false, SOME (a, hs)) => (holds := a; sharedHolds := false; region := hs)
               | (true, SOME (a, _)) =>
                   (if a = !holds then () else mergeHolds (a, !holds);
                    holds := a; sharedHolds := false);
               Array.update (pendingHolds, l, NONE);
               if loop then headHolds := (l, (ownHolds (), !pos)) :: !headHolds else ())
          fun noteOf n =
            case n of
              C.Takes (nvars, l) =>
                (lastRead := Array.array (Int.max (nvars, 1), ~1); List.app setHold l)
            | C.Reads l =>
                (endMaking ();
                 List.app (fn (r, x) =>
                             (if holdIn r = x then ()
                              else breach ("register " ^ i2s r ^ " is read for v" ^ i2s x ^ " where it holds " ^ held (holdIn r));
                              readFor x)) l)
            | C.Makes (r, x) => (making := (r, x); isMade := false)
            | C.Gives l =>
                (List.app (fn (r, _, x) =>
                             (if holdIn r = x then ()
                              else breach ("a jump gives v" ^ i2s x ^ " in register " ^ i2s r ^ ", which holds " ^ held (holdIn r));
                              readFor x)) l;
                 List.app (fn (r, p, _) => setHold (r, p)) l)
          (* a loop's head holds, whenever the code comes back to it, each
             variable that is read at it or after it in the order of the
             items, for as long as which Regs keeps its register *)
          fun loopsHold () =
            List.app (fn (l, a, at) =>
                        case List.find (fn (l', _) => l' = l) (!headHolds) of
                          NONE => ()
                        | SOME (_, (h, from)) =>
                            let
                              fun go r =
                                if r >= nl1 then ()
                                else
                                  let val x = Array.sub (h, r)
                                  in
                                    if x < 0 orelse x >= Array.length (!lastRead) orelse Array.sub (!lastRead, x) < from
                                       orelse Array.sub (a, r) = x then ()
                                    else (pos := at;
                                          breach ("a jump back to L" ^ i2s l ^ " with " ^ held (Array.sub (a, r)) ^ " in register " ^ i2s r
                                                  ^ ", read after it for v" ^ i2s x));
                                    go (r + 1)
                                  end
                            in go 0 end)
                     (!backHolds)

          (* the last instruction on a way here where another fiber may have
             run, for the BLACKHOLE that must come before it (~1: none) *)
          val gives = ref ~1
          val reach = ref true
          (* what must come next: the opcode the instruction before wants
             (~1: none), what it left, and that instruction *)
          val dueOp = ref ~1
          val dueRep = ref ANY
          val dueFrom = ref ~1
          (* the instruction, by number, that last took a value of what a
             CALLK returned, its RESULT or a RESULTX, and which: the next
             may be a RESULTX of a later one *)
          val tookAt = ref ~1
          val took = ref 0
          fun taken k = (tookAt := !ninstr; took := k)
          (* what a handler's block begins with, where it is due *)
          val begins = ref ~1
          (* the JUMPs of a SWITCH's table still due, its subject, the tag
             of the next, and the subject's fact *)
          val table = ref 0
          val tableSubject = ref ~1
          val tableTag = ref 0
          val tableFact = ref 0
          val forwards : int list ref = ref []

          (* the sets of tags facts name, the first a bool's *)
          val sets : S.set array ref = ref (Array.array (4, boolTags))
          val nsets = ref 1
          fun setOf fact = Array.sub (!sets, ~1 - fact)
          (* the fact of one of the tags of a set of one or more *)
          fun oneOf (s : S.set) : int =
            if #1 s = 1 then factOfTag (hd (S.keys s))
            else
              let val n = !nsets val old = !sets
              in
                if n < Array.length old then () else sets := Array.tabulate (2 * n, fn i => if i < n then Array.sub (old, i) else s);
                Array.update (!sets, n, s);
                nsets := n + 1;
                ~1 - n
              end
          fun saysTags fact = fact < 0 orelse isTag fact
          (* what is known of a value of the one fact or the other, each a
             tag or a set *)
          fun either (fx, fy) =
            if fx > 0 andalso fy > 0 then
              (if numberOf fx + numberOf fy = 1 then ~1 else oneOf (S.ofList [numberOf fx, numberOf fy]))
            else if fx > 0 then either (fy, fx)
            else
              let val sx = setOf fx
              in
                if fy > 0 then (if S.member (sx, numberOf fy) then fx else oneOf (S.add (sx, numberOf fy)))
                else
                  let val sy = setOf fy
                  in if S.subset (sy, sx) then fx else if S.subset (sx, sy) then fy else oneOf (S.setUnion (sx, sy)) end
              end
          (* a fact of another tag than t joined with one of tags keeps
             the first: if any reaching path proved s <> t, an unguarded
             DECON/FIELD of tag t at the join is unsound *)
          fun meetFact (fx, fy) =
            if fx = fy then fx
            else if saysTags fx andalso saysTags fy then either (fx, fy)
            else if isOther fx andalso saysTags fy then fx
            else if isOther fy andalso saysTags fx then fy
            else 0
          (* the fact of a value of this one on the way where a test says its
             tag is t, and on that where it says another: NONE, where no
             value takes the way *)
          fun withTag (fact, t) =
            if fact < 0 then (if S.member (setOf fact, t) then SOME (factOfTag t) else NONE)
            else if isTag fact andalso numberOf fact <> t then NONE
            else SOME (factOfTag t)
          fun without (fact, t) =
            if fact < 0 then
              let val s = setOf fact in SOME (if S.member (s, t) then oneOf (S.drop (s, t)) else fact) end
            else if isTag fact then (if numberOf fact = t then NONE else SOME fact)
            else SOME (factOfOther t)
          fun meetCell (x, y) =
            if x = y then x
            else if cRep x = UNSET orelse cRep y = UNSET then cUnset
            else cell (lub (cRep x, cRep y), meetFact (cFact x, cFact y))
          fun merge (a, b) =
            let
              val n = Int.min (Array.length a, Array.length b)
              fun go i = if i < n then (let val x = Array.sub (a, i) val y = Array.sub (b, i)
                                        in if x = y then () else Array.update (a, i, meetCell (x, y)) end; go (i + 1))
                         else ()
            in go 0 end
          fun mergeVals (a, b) =
            let
              val n = Int.min (Array.length a, Array.length b)
              fun go i = if i < n then (if Array.sub (a, i) = Array.sub (b, i) then () else Array.update (a, i, fresh ()); go (i + 1))
                         else ()
            in go 0 end
          (* the pairs both ways have *)
          fun mergeSame ([], _) = []
            | mergeSame (_, []) = []
            | mergeSame (e, e') = List.filter (fn p => List.exists (fn p' => p' = p) e') e

          fun okLabel l = l >= 0 andalso l < nlabels
          fun what k = case k of 0 => "branch" | 1 => "jump" | 2 => "handler" | _ => "SWITCH's jump"

          (* an edge to l of kind k (what), with a fact of the registers rs
             on it *)
          fun arrive (l, k, rs, fact) =
            if not (okLabel l) then breach ("a " ^ what k ^ " to L" ^ i2s l ^ ", which is no label")
            else if Array.sub (labelFn, l) = fi then
              (* back: to a loop head, setting what it set *)
              (gives := !curOpc;
               if noted then backHolds := (l, ownHolds (), !pos) :: !backHolds else ();
               if Array.sub (loopOf, l) = fi then () else breach ("a " ^ what k ^ " back to L" ^ i2s l ^ ", which is no loop head of the meta");
               case Array.sub (heads, l) of
                 NONE => breach ("a " ^ what k ^ " back to L" ^ i2s l ^ ", which nothing reached before")
               | SOME (a, d) =>
                   let
                     val cur = !c
                     val n = Int.min (Array.length a, Array.length cur)
                     fun go r = if r < n then
                                  ((if cRep (Array.sub (a, r)) <> UNSET andalso cRep (Array.sub (cur, r)) = UNSET
                                    then breach ("a " ^ what k ^ " back to L" ^ i2s l ^ " without register " ^ i2s r ^ ", which is set there")
                                    else ());
                                   go (r + 1))
                                else ()
                   in
                     if d <> !depth then breach ("a " ^ what k ^ " back to L" ^ i2s l ^ " with " ^ i2s (!depth) ^ " handlers where it has " ^ i2s d) else ();
                     go 0
                   end)
            else if Array.sub (labelFn, l) >= 0 then breach ("a " ^ what k ^ " to L" ^ i2s l ^ ", a label of another function")
            else
              let
                val () = arriveHolds l
                val () = if !gives >= 0 then Array.update (gaveAt, l, !gives) else ()
                val out =
                  case List.filter (fn r => r >= 0 andalso r < nl1 andalso cFact (Array.sub (!c, r)) <> fact) rs of
                    [] => !c
                  | rs =>
                      let val a = copyCells (!c)
                      in List.app (fn r => Array.update (a, r, cell (cRep (Array.sub (a, r)), fact))) rs; a end
              in
                case Array.sub (pending, l) of
                  NONE =>
                    let
                      val out = if out <> !c then out else if !shared then copyCells out else (shared := true; out)
                      val v = if numbering andalso !sharedVals then copyCells (!vals) else (sharedVals := true; !vals)
                    in
                      forwards := l :: !forwards;
                      Array.update (pending, l, SOME (out, v, !same, !depth))
                    end
                | SOME (a, v, e, d) =>
                    (if d <> !depth then breach ("L" ^ i2s l ^ " is reached with " ^ i2s d ^ " and with " ^ i2s (!depth) ^ " handlers") else ();
                     if a = out then () else merge (a, out);
                     if v = !vals then () else mergeVals (v, !vals);
                     if null e then () else Array.update (pending, l, SOME (a, v, mergeSame (e, !same), d)))
              end

          fun widen a =
            let
              val n = Array.length a
              fun go r = if r < n then (let val x = Array.sub (a, r)
                                        in if cRep x = UNSET then () else Array.update (a, r, cell (decl r, 0)) end; go (r + 1))
                         else ()
            in go 0 end

          fun label l =
            if not (okLabel l) then breach ("L" ^ i2s l ^ " is no label")
            else
              let
                val fall = !reach
                val handler = Array.sub (handlerOf, l)
                val loop = Array.sub (loopOf, l) = fi
                val () = if Array.sub (labelFn, l) >= 0 then breach ("L" ^ i2s l ^ " is a label twice") else ()
                val () = Array.update (labelFn, l, fi)
                val () = if fall andalso handler >= 0 then breach ("the code falls into the handler's block L" ^ i2s l) else ()
                val () = if !dueOp >= 0
                         then (breach (opName (!dueOp) ^ " is due after " ^ opName (!dueFrom) ^ ", and a label comes"); dueOp := ~1)
                         else ()
                val () = if !table > 0 then (breach "a label in a SWITCH's table"; table := 0) else ()
                val () = if fall andalso !gives >= 0 then () else gives := Array.sub (gaveAt, l)
              in
                (case (fall, Array.sub (pending, l)) of
                   (false, NONE) => reach := false
                 | (true, NONE) => ()
                 | (false, SOME (a, v, e, d)) =>
                     (c := a; shared := false; vals := v; sharedVals := false; same := e; depth := d; reach := true)
                 | (true, SOME (a, v, e, d)) =>
                     (if d <> !depth then breach ("L" ^ i2s l ^ " is reached with " ^ i2s d ^ " and with " ^ i2s (!depth) ^ " handlers") else ();
                      if a = !c then () else merge (a, !c);
                      if v = !vals then () else mergeVals (v, !vals);
                      c := a; shared := false; vals := v; sharedVals := false; same := mergeSame (e, !same)));
                Array.update (pending, l, NONE);
                labelHolds (l, fall, loop);
                if !reach then
                  ((* the scratch holds nothing at a label *)
                   if scratch >= 0 andalso Array.sub (!c, scratch) <> cUnset then setCell (scratch, cUnset) else ();
                   if loop orelse handler >= 0
                   then (widen (mine ());
                         if numbering then (vals := freshAll (); sharedVals := false; same := []; globals := IntMap.empty) else ())
                   else ();
                   if loop then (Array.update (heads, l, SOME (!c, !depth)); shared := true) else ();
                   if handler >= 0 then begins := handler else ())
                else ()
              end

          fun okReg r =
            if r >= 0 andalso r < nl then true
            else (breach ("register " ^ i2s r ^ " is not of the frame of " ^ i2s nl); false)
          fun readCell r =
            if not (okReg r) then cell (ANY, 0)
            else
              let val x = Array.sub (!c, r)
              in if cRep x = UNSET then (breach ("reads register " ^ i2s r ^ ", which is not set on every way here"); cell (decl r, 0)) else x end
          fun read r = cRep (readCell r)
          (* what register r holds, unset or not (a read has said so) *)
          fun cellOf r =
            if r < 0 orelse r >= nl1 then cell (ANY, 0)
            else let val x = Array.sub (!c, r) in if cRep x = UNSET then cell (decl r, 0) else x end
          fun down opc = Array.update (downcasts, opc, Array.sub (downcasts, opc) + 1)
          (* which operand a read is, for a message: k < 100 the operand at
             k, 100 + j the j-th of the list *)
          fun operandName (opc, k) =
            if k < 100 then opName opc
            else
              let val j = k - 100
              in
                case #listHolds (Vector.sub (infos, opc)) of
                  SOME (R.ParamsOf _) => opName opc ^ " argument " ^ i2s j
                | SOME (R.CapturesOf _) => "slot " ^ i2s j ^ " of a closure"
                | SOME (R.ArgsOf p) => "argument " ^ i2s j ^ " of " ^ primName (nth (!curOps, p))
                | _ => opName opc ^ " register " ^ i2s j
              end
          (* a read of register r, which must hold q *)
          fun need (opc, r, q, k) =
            if q = ANY then ignore (readCell r)
            else
              let val x = read r
              in
                if x = q orelse le (x, q) then ()
                else if le (q, x) then down opc
                else breach (operandName (opc, k) ^ ": register " ^ i2s r ^ " holds " ^ repName x ^ " where " ^ repName q ^ " is wanted")
              end
          (* register d := the value of cell x and number v *)
          fun write (opc, d, x, v) =
            if not (okReg d) then ()
            else
              let val q = decl d val m = cRep x
              in
                setVal (d, v);
                if m = q orelse q = ANY orelse le (m, q) then setCell (d, x)
                else if le (q, m) then (down opc; setCell (d, cell (q, cFact x)))
                else (breach (opName opc ^ " writes " ^ repName m ^ " into register " ^ i2s d ^ ", which holds " ^ repName q);
                      setCell (d, cell (q, cFact x)))
              end
          fun factOf r = if r < 0 orelse r >= nl1 then 0 else cFact (Array.sub (!c, r))
          fun closOf r = let val f = factOf r in if isClosure f then numberOf f else ~1 end
          fun setFact (r, fact) = if r < 0 orelse r >= nl1 then () else setCell (r, cell (cRep (Array.sub (!c, r)), fact))
          fun stop () = reach := false
          fun leaving opc = if !depth = 0 then () else breach (opName opc ^ " with " ^ i2s (!depth) ^ " handlers pushed")

          (* the function an operand names: its index, or ~1 for an import
             (a unit's), after a breach where it is none *)
          fun callee (opc, fid) =
            case idx fid of
              ~1 => (if unitMode then unchecked := !unchecked + 1 else breach (opName opc ^ " of no function f" ^ i2s fid); ~1)
            | i => i

          (* a value, of the instruction with these operands: the
             representation a register must hold *)
          fun want (ops, v) : int =
            case v of
              R.Is r => r
            | R.GlobalOf k =>
                let val g = nth (ops, k)
                in if g < 0 orelse g >= nglobals then (breach ("no global " ^ i2s g); ANY) else globalRep g end
            | R.SlotOf (k, e) =>
                (case closOf (nth (ops, k)) of
                   ~1 => (unchecked := !unchecked + 1; ANY)
                 | i =>
                     let val capt = Vector.sub (captV, i) val e = nth (ops, e)
                     in
                       if e < 0 orelse e >= Vector.length capt
                       then (breach ("a slot " ^ i2s e ^ " of a closure that captures " ^ i2s (Vector.length capt)); ANY)
                       else Vector.sub (capt, e)
                     end)
            | R.Returned => declaredResult
            | R.ResultOf k => let val pn = nth (ops, k) in if pn >= 0 andalso pn < nprims then Vector.sub (primRes, pn) else ANY end
            | R.ReturnOf k => (case idx (nth (ops, k)) of ~1 => ANY | i => resultOf i)
            | _ => ANY
          (* ... and the cell a register is written: a representation and a
             fact *)
          fun made (opc, ops, v) : int =
            case v of
              R.Is r => cell (r, 0)
            | R.Like k => cellOf (nth (ops, k))
            | R.ConstOf k =>
                let val n = nth (ops, k)
                in if n < 0 orelse n >= nconsts then (breach ("no constant " ^ i2s n); cell (ANY, 0)) else cell (constRep n, 0) end
            | R.EnvOf k =>
                let val e = nth (ops, k)
                in
                  if e < 0 orelse e >= Vector.length capt
                  then (breach (opName opc ^ " " ^ i2s e ^ " of a function whose closures capture " ^ i2s (Vector.length capt)); cell (ANY, 0))
                  else cell (Vector.sub (capt, e), 0)
                end
            | R.Left => cell (!dueRep, 0)
            | R.UnitOr (k, r) => cell (if nth (ops, k) = 0 then RUNIT else r, 0)
            | v => cell (want (ops, v), 0)

          (* the reads of the operands before the list *)
          fun reads (opc, ops, rd) =
            case rd of
              [] => ()
            | (k, v) :: rd => (need (opc, nth (ops, k), want (ops, v), k); reads (opc, ops, rd))
          (* the number of what an instruction writes, v as made's: what is
             said of it where a test of a tag may be made of it *)
          fun numbered (opc, ops, v) : int =
            case v of
              R.Like k => valueIn (nth (ops, k))
            | _ =>
                if opc = R.CONTAG then define (TagOf (valueIn (nth (ops, 1))))
                else if opc = R.INT then
                  let val k = nth (ops, 1) in if k >= 0 then define (Small k) else fresh () end
                else if opc = R.ENV then again (captured, nth (ops, 1))
                else if opc = R.GLOBAL then again (globals, nth (ops, 1))
                else fresh ()
          (* the writes, with a fact of a constructor made or a closure *)
          fun writes (opc, ops, info : opinfo, wr) =
            case wr of
              [] => ()
            | (k, v) :: wr =>
                let
                  val y = made (opc, ops, v)
                  val y = if #tag info >= 0 then cell (cRep y, factOfTag (nth (ops, #tag info)))
                          else if #closes info >= 0 then (case idx (nth (ops, #closes info)) of ~1 => y | i => cell (cRep y, factOfClosure i))
                          else y
                  val from = case v of R.Like k => holdIn (nth (ops, k)) | _ => ~1
                in
                  write (opc, nth (ops, k), y, numbered (opc, ops, v));
                  gains (nth (ops, k), from);
                  writes (opc, ops, info, wr)
                end
          (* the reads of the list, each holding the same, or what the
             callee's parameter of its place does *)
          fun readsSame (opc, q, rs, j) =
            case rs of [] => () | r :: rs => (need (opc, r, q, 100 + j); readsSame (opc, q, rs, j + 1))
          fun readsEach (opc, qs : int vector, rs, j) =
            case rs of
              [] => ()
            | r :: rs => (need (opc, r, if j < Vector.length qs then Vector.sub (qs, j) else ANY, 100 + j); readsEach (opc, qs, rs, j + 1))
          fun readsSlots (opc, qs : int vector, rs, j) =
            case rs of
              [] => ()
            | r :: rs =>
                ((* a slot set after (SETENV): the scratch holds unit for it *)
                 if r = scratch andalso okReg r andalso cRep (Array.sub (!c, r)) = RUNIT then ()
                 else need (opc, r, if j < Vector.length qs then Vector.sub (qs, j) else ANY, 100 + j);
                 readsSlots (opc, qs, rs, j + 1))
          fun readsAny rs = List.app (fn r => ignore (readCell r)) rs
          (* a constructor taken apart: of the tag a fact says (by hand) *)
          fun untag (opc, ops) =
            let
              val r = nth (ops, 1)
              val want = nth (ops, 2)
              val fact = factOf r
            in
              if fact < 0 then
                breach (opName opc ^ " of tag " ^ i2s want ^ " where the ways here say "
                        ^ String.concatWith " or " (List.map i2s (S.keys (setOf fact))))
              else if isTag fact andalso numberOf fact <> want then
                breach (opName opc ^ " of tag " ^ i2s want ^ " where a test says " ^ i2s (numberOf fact))
              else if isOther fact andalso numberOf fact = want then
                breach (opName opc ^ " of tag " ^ i2s want ^ " where a test says not " ^ i2s want)
              else ()
            end

          (* the registers that hold the value v, or one of its tag *)
          fun holding (v : int) : int list =
            let
              fun closed vs =
                let
                  fun new (a, b, acc) = if List.exists (fn w => w = a) acc andalso not (List.exists (fn w => w = b) acc) then b :: acc else acc
                  val vs' = List.foldl (fn ((a, b), acc) => new (b, a, new (a, b, acc))) vs (!same)
                in if List.length vs' = List.length vs then vs else closed vs' end
              val vs = if null (!same) then [v] else closed [v]
              val a = !vals
              fun go r = if r < 0 then [] else if List.exists (fn w => w = Array.sub (a, r)) vs then r :: go (r - 1) else go (r - 1)
            in go (nl1 - 1) end
          (* those of the value in register s, or s alone where no other has
             its tag *)
          fun alike s = if null (!same) then [s] else holding (valueIn s)
          (* what the facts of the registers rs, of values of one tag, say of
             it: a tag, else a set, else nothing, or another than one of a
             single register's *)
          fun known [r] = factOf r
            | known rs =
                List.foldl (fn (r, f) =>
                              let val g = factOf r
                              in
                                if g < 0 then (if f > 0 orelse f < 0 andalso #1 (setOf f) <= #1 (setOf g) then f else g)
                                else if saysTags g then g else f
                              end) 0 rs
          fun learn (rs, fact) = List.app (fn r => if factOf r = fact then () else setFact (r, fact)) rs
          (* a test of whether the tag of what the registers rs hold is t,
             which goes to l where it is (jumps), or where it is not: a test a
             fact answers leaves one way untaken *)
          fun test (l, rs, t, jumps) =
            let
              val fact = known rs
              val (there, here) = if jumps then (withTag (fact, t), without (fact, t)) else (without (fact, t), withTag (fact, t))
            in
              case there of SOME fact => arrive (l, 0, rs, fact) | NONE => ();
              case here of SOME fact => learn (rs, fact) | NONE => stop ()
            end
          (* a test of whether the values x and y have one tag, likewise: the
             tag of the one a fact says of the other; else what the facts say
             of either holds of both where they are equal, and what a test
             then says of one *)
          fun testSame (l, x, y, jumps) =
            let
              val xs = holding x
              val ys = holding y
              val fx = known xs
              val fy = known ys
              fun equal () = same := (x, y) :: !same
              val both =
                if fx < 0 andalso fy < 0 then
                  let val s = S.setInter (setOf fx, setOf fy) in if #1 s = 0 then NONE else SOME (oneOf s) end
                else SOME (if fx < 0 then fx else if fy < 0 then fy else 0)
              val changed = case both of SOME 0 => [] | _ => xs @ ys
            in
              if isTag fy then test (l, xs, numberOf fy, jumps)
              else if isTag fx then test (l, ys, numberOf fx, jumps)
              else
                case (both, jumps) of
                  (SOME fact, true) => let val e = !same in equal (); arrive (l, 0, changed, fact); same := e end
                | (NONE, true) => ()
                | (SOME fact, false) => (arrive (l, 0, [], 0); equal (); learn (changed, fact))
                | (NONE, false) => (arrive (l, 0, [], 0); stop ())
            end

          (* A test of a tag that is a comparison, as Lower makes of the
             `=` of tags that Simplify's functions of `=` begin with
             (docs/ir.md, Equality): register d, which JUMPIF or JUMPIFNOT
             tests, compares the tag of a value with a small int, or with
             the tag of another *)
          fun tagTest d : tagTest option =
            case defOf (valueIn d) of
              SOME (Equal (a, b)) =>
                (case (defOf a, defOf b) of
                   (SOME (TagOf x), SOME (Small k)) => SOME (TagIs (x, k))
                 | (SOME (Small k), SOME (TagOf x)) => SOME (TagIs (x, k))
                 | (SOME (TagOf x), SOME (TagOf y)) => if x = y then NONE else SOME (TagsEqual (x, y))
                 | _ => NONE)
            | _ => NONE

          (* ---- one instruction, by RegCodes' tables ---- *)
          fun instr (opc, ops) =
            let val info : opinfo = Vector.sub (infos, opc)
            in
              if !dueOp = opc andalso opc = R.RESULT andalso !begins < 0 then
                (ninstr := !ninstr + 1; dueOp := ~1;
                 if !dueFrom = R.CALLK then taken 0 else ();
                 case ops of [d] => (write (opc, d, cell (!dueRep, 0), fresh ()); gains (d, ~1)) | _ => breach ("the operands of " ^ opName opc))
              else if !dueOp >= 0 orelse !begins >= 0 then instr' (opc, ops)
              else if #simple info then
                (ninstr := !ninstr + 1;
                 if List.length ops = #nfixed info then () else breach ("the operands of " ^ opName opc);
                 reads (opc, ops, #rd info);
                 if #readsClosure info andalso not (isSome (Array.sub (readsClosure, fi)))
                 then Array.update (readsClosure, fi, SOME (opName opc)) else ();
                 writes (opc, ops, info, #wr info);
                 if opc = R.DECON orelse opc = R.FIELD then untag (opc, ops)
                 else if opc = R.SETGLOBAL then globals := IntMap.empty else ())
              (* the commonest of the others, by hand, as their tables say *)
              else if opc = R.JUMP then
                (case ops of [l] => (ninstr := !ninstr + 1; arrive (l, 1, [], 0); stop ()) | _ => instr' (opc, ops))
              else if opc = R.RET then
                (case ops of [s] => (ninstr := !ninstr + 1; need (opc, s, declaredResult, 0); leaving opc; stop ())
                           | _ => instr' (opc, ops))
              else if opc = R.JUMPIF orelse opc = R.JUMPIFNOT then
                (case ops of
                   [s, l] =>
                     (ninstr := !ninstr + 1;
                      need (opc, s, RCON0, 0);
                      case tagTest s of
                        NONE => arrive (l, 0, [], 0)
                      | SOME (TagIs (x, k)) => test (l, holding x, k, opc = R.JUMPIF)
                      | SOME (TagsEqual (x, y)) => testSame (l, x, y, opc = R.JUMPIF))
                 | _ => instr' (opc, ops))
              else if opc = R.PRIM then
                (case ops of
                   pn :: d :: rs =>
                     if pn < 0 orelse pn >= nprims orelse Vector.sub (primArities, pn) <> List.length rs
                        orelse Vector.sub (primImage, pn) then instr' (opc, ops)
                     else (ninstr := !ninstr + 1;
                           readsEach (opc, Vector.sub (primArgs, pn), rs, 0);
                           write (opc, d, cell (Vector.sub (primRes, pn), 0),
                                  case rs of
                                    [a, b] => if pn = immEq then define (Equal (valueIn a, valueIn b)) else fresh ()
                                  | _ => fresh ());
                           gains (d, ~1))
                 | _ => instr' (opc, ops))
              else instr' (opc, ops)
            end
          and instr' (opc, ops) =
            let
              val () = ninstr := !ninstr + 1
              val info : opinfo = Vector.sub (infos, opc)
              val list = case drop (ops, #nfixed info) of SOME l => l | NONE => (breach ("the operands of " ^ opName opc); [])
              (* the list as long as it says *)
              val () =
                if #listAt info < 0 then (if List.null list then () else breach ("the operands of " ^ opName opc))
                else
                  let
                    val v = nth (ops, #listAt info)
                    val n = if #listPrim info then (if v >= 0 andalso v < nprims then Vector.sub (primArities, v) else ~1) else v
                  in
                    if n = List.length list then ()
                    else breach ("a list of " ^ i2s (List.length list) ^ " registers where " ^ opName opc ^ " says " ^ i2s n)
                  end
              (* what is due: the instruction the one before wants, or a
                 handler's first *)
              val left =
                if !dueOp < 0 then false
                else if !dueOp = opc then (dueOp := ~1; true)
                else (breach (opName (!dueOp) ^ " is due after " ^ opName (!dueFrom) ^ ", not " ^ opName opc); dueOp := ~1; false)
              val atHandler = !begins
              val () = begins := ~1
              val () = if atHandler >= 0 andalso atHandler <> opc
                       then breach ("a handler's block that does not begin with " ^ opName atHandler) else ()
              val () = if #takes info andalso not left andalso atHandler <> opc
                       then breach (opName opc ^ " where nothing left a value for it") else ()
              (* the reads *)
              val () = reads (opc, ops, #rd info)
              val () =
                case #listHolds info of
                  NONE => ()
                | SOME (R.Is q) => readsSame (opc, q, list, 0)
                | SOME (R.ParamsOf k) =>
                    (case callee (opc, nth (ops, k)) of
                       ~1 => readsAny list
                     | i =>
                         (if List.length list <> arityOf i
                          then breach (opName opc ^ " of f" ^ i2s (nth (ops, k)) ^ " with " ^ i2s (List.length list) ^ " arguments, whose arity is "
                                       ^ i2s (arityOf i))
                          else ();
                          readsEach (opc, Vector.sub (repsV, i), list, 0)))
                | SOME (R.CapturesOf k) =>
                    (case callee (opc, nth (ops, k)) of
                       ~1 => readsAny list
                     | i =>
                         let val capt = Vector.sub (captV, i)
                         in
                           if List.length list <> Vector.length capt
                           then breach ("a closure of f" ^ i2s (nth (ops, k)) ^ " capturing " ^ i2s (List.length list)
                                        ^ " where its closures capture " ^ i2s (Vector.length capt))
                           else ();
                           readsSlots (opc, capt, list, 0)
                         end)
                | SOME (R.ArgsOf k) =>
                    let val pn = nth (ops, k)
                    in readsEach (opc, if pn >= 0 andalso pn < nprims then Vector.sub (primArgs, pn) else Vector.fromList [], list, 0) end
                | SOME _ => readsAny list
              (* the values a RETN returns, the first where its caller takes a
                 RET's, and the places a caller takes the others from (VM_RETS
                 of them, runtime/vm.h) *)
              val () =
                if opc = R.RETN then
                  (if List.length list >= 2 andalso List.length list <= 16 then () else breach ("RETN of " ^ i2s (List.length list) ^ " values, not from 2 to 16");
                   case list of r :: _ => need (opc, r, declaredResult, 100) | [] => ())
                else if opc = R.RESULT then (if left andalso !dueFrom = R.CALLK then taken 0 else ())
                else if opc = R.RESULTX then
                  let val i = nth (ops, 1)
                  in
                    if !tookAt = !ninstr - 1 andalso i > !took andalso i < 16 then ()
                    else breach ("RESULTX of place " ^ i2s i
                                 ^ (if !tookAt = !ninstr - 1 then " after place " ^ i2s (!took) else " where no CALLK's RESULT comes just before"));
                    taken i
                  end
                else ()
              (* which primitives it names *)
              val () =
                if #image info < 0 orelse #prim info < 0 then ()
                else
                  let val pn = nth (ops, #prim info)
                  in
                    if pn < 0 orelse pn >= nprims then breach ("no primitive " ^ i2s pn)
                    else if Vector.sub (primImage, pn) = (#image info = 1) then ()
                    else if #image info = 1 then breach (opName opc ^ " of " ^ primName pn ^ ", which is no image primitive")
                    else breach ("the image primitive " ^ primName pn ^ " in " ^ opName opc)
                  end
              (* what it does beside its operands *)
              val () =
                if #readsClosure info andalso not (isSome (Array.sub (readsClosure, fi)))
                then Array.update (readsClosure, fi, SOME (opName opc)) else ()
              val () =
                if #closes info < 0 then ()
                else case idx (nth (ops, #closes info)) of
                       ~1 => ()
                     | i => (Array.update (closed, i, true);
                             (* CLOSUREN's function has the parameters it says (D15 C) *)
                             if arityOf i <> (if opc = R.CLOSUREN then nth (ops, 2) else 1)
                             then breach ("a closure of f" ^ i2s (nth (ops, #closes info)) ^ ", of arity " ^ i2s (arityOf i)) else ())
              val () = if #known info < 0 then () else case idx (nth (ops, #known info)) of ~1 => () | i => Array.update (calledKnown, i, true)
              (* the writes, a global's among them wherever code runs *)
              val () = writes (opc, ops, info, #wr info)
              val () = if #flow info = R.Call orelse opc = R.SETGLOBAL orelse opc = R.PRIMPUSH then globals := IntMap.empty else ()
              val () =
                if opc = R.BLACKHOLE then
                  (if !gives < 0 then () else breach ("BLACKHOLE after " ^ opName (!gives) ^ ", where another fiber may have run"))
                else if #flow info = R.Call orelse opc = R.PRIMPUSH then gives := opc
                else ()
              val () = if #leavesFor info >= 0 then (dueOp := #leavesFor info; dueRep := want (ops, #leaves info); dueFrom := opc) else ()
              val () = if opc = R.DECON orelse opc = R.FIELD then untag (opc, ops) else ()
              val l = if #label info < 0 then ~1 else nth (ops, #label info)
            in
              (* the handlers, then where control goes *)
              (case #handlers info of
                 R.Installs =>
                   (if okLabel l then
                      (if Array.sub (labelFn, l) >= 0 then breach ("a handler at L" ^ i2s l ^ ", before its PUSHHANDLER") else ();
                       Array.update (handlerOf, l, #begins info))
                    else ();
                    arrive (l, 2, [], 0);
                    (* a raise comes there from a call as well *)
                    if okLabel l then (Array.update (gaveAt, l, opc); region := l :: !region) else ();
                    depth := !depth + 1)
               | R.Removes =>
                   (case !region of _ :: hs => region := hs | [] => ();
                    if !depth = 0 then breach (opName opc ^ " with no handler") else depth := !depth - 1)
               | R.Keeps => ());
              case #flow info of
                R.Next => ()
              | R.Call => ()
              | R.Branch =>
                  if opc = R.JUMPIFNOTTAG then
                    (* by hand *)
                    test (l, alike (nth (ops, 0)), nth (ops, 2), false)
                  else if opc = R.FORCE then
                    (* FORCE writes its value where it jumps, and goes on only
                       where register s holds a suspension, a pointer, which
                       ENTER then reads: one declared to hold an int -- a
                       value cast into a suspension and captured, of the
                       closure's slot -- it never does (by hand; docs/ir.md,
                       Suspensions) *)
                    let val d = nth (ops, 0) val s = nth (ops, 1)
                    in
                      arrive (l, 0, [], 0);
                      if not (le (RPTR, decl s)) then stop ()
                      else
                        (if d <> s andalso okReg d then setCell (d, cUnset) else ();
                         if okReg s then setCell (s, cell (RPTR, 0)) else ())
                    end
                  else arrive (l, 0, [], 0)
              | R.Jump => (arrive (l, 1, [], 0); stop ())
              | R.Return => (leaving opc; stop ())
              | R.TailCall =>
                  (leaving opc;
                   (* a known one returns what this one does *)
                   if #known info < 0 then ()
                   else
                     (case idx (nth (ops, #known info)) of
                        ~1 => ()
                      | i => let val m = resultOf i
                             in
                               if le (m, declaredResult) then ()
                               else if le (declaredResult, m) then down opc
                               else breach (opName opc ^ " of f" ^ i2s (nth (ops, #known info)) ^ ", which returns " ^ repName m
                                            ^ " where this one returns " ^ repName declaredResult)
                             end);
                   stop ())
              | R.Raise => stop ()
              | R.Halt => stop ()
              | R.Switch =>
                  if #table info < 0 then ()
                  else if opc = R.SWITCHINT orelse opc = R.SWITCHWORD then
                    (* a value's table (big-adts M9, F3): no tag is known of it *)
                    (table := nth (ops, #table info); tableSubject := ~1; tableTag := 0; tableFact := 0)
                  else (table := nth (ops, #table info); tableSubject := nth (ops, 0); tableTag := 0;
                        tableFact := known (alike (nth (ops, 0))))
            end

          (* code no way reaches still says which closures and known calls
             the program has: what they are of may be entered by another
             way *)
          fun unreached (opc, ops) =
            if opc < 0 orelse opc >= R.count then ()
            else
              let val info : opinfo = Vector.sub (infos, opc)
              in
                if #closes info < 0 then () else (case idx (nth (ops, #closes info)) of ~1 => () | i => Array.update (closed, i, true));
                if #known info < 0 then () else (case idx (nth (ops, #known info)) of ~1 => () | i => Array.update (calledKnown, i, true))
              end
          fun ins (opc, ops) =
            if not (!reach) then unreached (opc, ops)
            else
              (curOpc := opc; curOps := ops;
               if opc < 0 orelse opc >= R.count then breach ("no opcode " ^ i2s opc)
               else if !table > 0 then
                 (* an entry of a SWITCH's table: a JUMP of the tag it is *)
                 (ninstr := !ninstr + 1;
                  if opc = R.JUMP then
                    (case ops of
                       [l] => if !tableSubject < 0 then arrive (l, 3, [], 0)
                              else if isSome (withTag (!tableFact, !tableTag)) then arrive (l, 3, alike (!tableSubject), factOfTag (!tableTag))
                              else ()
                     | _ => breach "the operands of a SWITCH's JUMP")
                  else breach ("a SWITCH's table that has " ^ opName opc);
                  table := !table - 1;
                  tableTag := !tableTag + 1;
                  (* past the table is a tag past it: untaken, where the
                     facts have none; otherwise clear a negated tag fact on
                     the default path, since an exhaustive SWITCH may route
                     its fallback to an arm already ruled out by an outer
                     test *)
                  if !table > 0 orelse !tableSubject < 0 then ()
                  else if saysTags (!tableFact) then
                    let
                      val s = if !tableFact < 0 then setOf (!tableFact) else S.ofList [numberOf (!tableFact)]
                      val past = S.foldSet (fn (t, s) => if t < !tableTag then S.drop (s, t) else s) s s
                    in if #1 past = 0 then stop () else learn (alike (!tableSubject), oneOf past) end
                  else List.app (fn r => if isOther (factOf r) then setFact (r, 0) else ()) (alike (!tableSubject)))
               else instr (opc, ops))

          fun items ([], _) = ()
            | items (it :: rest, k) =
                (pos := k;
                 (case it of
                    C.Lab l => (curOpc := ~1; label l)
                  | C.Pos _ => ()
                  | C.Note n => (curOpc := ~1; if !reach then noteOf n else (making := (~1, ~1); isMade := true))
                  | C.Op (opc, args) => ins (opc, args)
                  | C.Ops (opc, args) => ins (opc, List.map (fn C.I v => v | C.L l => l) args)
                  | C.OpLab (opc, l) => ins (opc, [l])
                  | C.OpLabImm (opc, l, x) => ins (opc, [l, x]));
                 items (rest, k + 1))
          val () = items (#code f, 0)
        in
          curOpc := ~1;
          if !reach then breach "the code falls off its end" else ();
          loopsHold ();
          if !dueOp >= 0 then breach (opName (!dueOp) ^ " is due after " ^ opName (!dueFrom) ^ " at the end") else ();
          if !table > 0 then breach "a SWITCH's table cut short" else ();
          List.app (fn l => if Array.sub (labelFn, l) = fi then () else breach ("a jump to L" ^ i2s l ^ ", which is no label of the function"))
                   (!forwards)
        end

      val () = Vector.appi (fn (i, _) => func i) funcs
      (* what one function's code says of another's *)
      val () =
        Vector.appi (fn (i, f : C.func) =>
                       case Array.sub (readsClosure, i) of
                         NONE => ()
                       | SOME what =>
                           (if Array.sub (closed, i) then ()
                            else (nbreach := !nbreach + 1;
                                  msgs := ("function " ^ #name f ^ " (f" ^ i2s (#id f) ^ "): " ^ what ^ " in a function no closure is made of") :: !msgs);
                            if Array.sub (calledKnown, i)
                            then (nbreach := !nbreach + 1;
                                  msgs := ("function " ^ #name f ^ " (f" ^ i2s (#id f) ^ "): " ^ what ^ " in a function CALLK calls, with no closure") :: !msgs)
                            else ()))
                    funcs
      val ndown = Array.foldl (op +) 0 downcasts
    in
      {breaches = !nbreach, messages = List.rev (!msgs),
       counts = [("functions", nf), ("instructions", !ninstr), ("downcasts", ndown), ("unchecked", !unchecked)]
                @ List.mapPartial (fn (opc, n) => if n = 0 then NONE else SOME ("downcasts " ^ opName opc, n))
                                  (List.tabulate (R.count, fn opc => (opc, Array.sub (downcasts, opc))))}
    end

  (* site: where it runs ("registers", "link"); mode as verify's *)
  fun run (site : string, mode : string, p : C.program) : unit =
    if List.all (fn (f : C.func) => not (isSome (#meta f))) (#funcs p) then ()
    else
      let
        val {breaches, messages, counts} = verify (mode, p)
      in
        if setting () = "census" then
          List.app (fn (k, n) => TextIO.output (TextIO.stdErr, "regverify\t" ^ site ^ "\t" ^ mode ^ "\t" ^ k ^ "\t" ^ i2s n ^ "\n")) counts
        else ();
        if breaches = 0 then ()
        else
          Error.bug ("regverify" ^ (if site = "link" then " at the link" else "") ^ ": " ^ i2s breaches
                     ^ (if breaches = 1 then " breach; " else " breaches; ")
                     ^ String.concatWith "; " (List.take (messages, Int.min (5, List.length messages))))
      end

  (* the stage's check, and the link's, each by its key and level *)
  fun checked (key : string, site : string, mode : unit -> string) (p : C.program) : unit =
    case level () of
      SOME l => Pass.checkAt (key, l) (fn p => run (site, mode (), p)) p
    | NONE => ()
  (* whether the stage's check runs, and has a use for Regs' notes *)
  fun reads () = case level () of SOME l => Pass.linting' l | NONE => false
  fun stage (p : C.program) = checked ("regverify", "registers", fn () => if !Pass.whole then "whole" else "unit") p
  (* the program a link makes, checked whole at level 2, and at this
     check's own level where RUNE_REGVERIFY_LINK is set and not empty: each
     unit is checked when it is compiled and the link checks their
     interfaces at every level, which sees no global misnumbered (Link; the
     linting roadmap's M9 and M16) *)
  fun linked (p : C.program) =
    let
      val asked = case OS.Process.getEnv "RUNE_REGVERIFY_LINK" of SOME s => s <> "" | NONE => false
    in
      case level () of
        SOME l => Pass.checkAt ("regverify-link", if asked then l else Int.max (l, 2))
                    (fn p => run ("link", "linked", p)) p
      | NONE => ()
    end

  (* ---- faults, for the negative tests of the check ----
     RUNE_REGVERIFY_INJECT=KIND or KIND@N corrupts the N-th place (from 0)
     of that kind in the code Regs made, before it is checked and written,
     so that the check, the loader and the JIT can each be asked what they
     make of it (tests/runner/regverify.sml; docs/plans/correctness/vm-verifier.md).
     It says on stderr what it did, or that it found no place. The kinds:
       rep-write  an INT into an int register made CON0
       rep-read   int_add's first argument made a ptr register of the frame
       unset      the first INT dropped, whose register is read later
       stale      an INT dropped into whose register an INT before it in its
                  block was, so that the register was set, for another
       noresult   the RESULT after a CALLK dropped
       arity      a CALLK given one argument more (where it calls an import,
                  what the unit expects of the import says so too)
       catch      a handler's CATCH dropped
       switch     the first JUMP of a SWITCH's table dropped
       branch     a JUMPIFNOTTAG made to jump to the block it goes on to,
                  which takes the value apart
       env        ENV d e made ENV d (e + 7)
       pop        a POPHANDLER dropped
       image      a PRIMPUSH made a PRIM
       closure    a CLOSURE made of a function of arity 2
       claim      a BLACKHOLE put after the RESULT of the next call
       retn       a RETN whose first value is a ptr register of the frame
       retn-one   a RETN of its first value alone
       resultx    a RESULTX of the place after VM_RETS's last
       resultx-late  a RESULTX put after the instruction that follows it
       force      the ENTER and the RESULT after a FORCE dropped
     and, the code left as it is, what the unit expects of the units
     before it (Code.expects), for the link's check of interfaces:
       import-arg     each argument of each call of an import
       import-result  each call's result
       import-read    each global read *)
  (* the switch is set: the code is not what compiling it gives, and
     UnitCache does not store it *)
  fun injecting () = case OS.Process.getEnv "RUNE_REGVERIFY_INJECT" of SOME s => s <> "" | NONE => false
  fun inject (p : C.program) : C.program =
    case OS.Process.getEnv "RUNE_REGVERIFY_INJECT" of
      NONE => p
    | SOME "" => p
    | SOME spec =>
        let
          val (kind, nth) =
            case String.tokens (fn ch => ch = #"@") spec of
              [k, n] => (k, case Int.fromString n of SOME n => n | NONE => 0)
            | _ => (spec, 0)
          val seen = ref 0
          val did = ref ""
          (* the function a CALLK given one argument more calls: where it is
             an import, the unit expects it to take one more too, as a unit
             compiled against another version of it would (Code.expects) *)
          val widened : int option ref = ref NONE
          fun hit () = (seen := !seen + 1; !seen - 1 = nth)
          (* a BLACKHOLE taken out and not put back yet *)
          val late = ref false
          val intAdd = case Prims.find "int_add" of SOME (i, _) => i | NONE => ~1
          val arity2 = List.find (fn (f : C.func) => case #meta f of SOME {arity, ...} => arity = 2 | NONE => false) (#funcs p)
          (* the two that leave a register without what it is read for are
             seen by the notes too; the others by what the code alone says *)
          val p = if kind = "unset" orelse kind = "stale" then p else C.unnoted p
          fun func (f : C.func) : C.func =
            case #meta f of
              NONE => f
            | SOME (meta as {reps, ...}) =>
                let
                  val rv = Vector.fromList reps
                  fun decl r = if r >= 0 andalso r < Vector.length rv then Vector.sub (rv, r) else ANY
                  val ptrReg =
                    let fun go i = if i >= Vector.length rv - 1 then NONE else if Vector.sub (rv, i) = RPTR then SOME i else go (i + 1)
                    in go 0 end
                  val scratch = #nlocals f - 1
                  (* the registers an INT was into since the last label *)
                  val ints : int list ref = ref []
                  fun takesApart (C.Op (opc, _) :: _) = opc = R.DECON orelse opc = R.FIELD
                    | takesApart (C.Pos _ :: rest) = takesApart rest
                    | takesApart _ = false
                  fun note what = did := what ^ " in " ^ #name f ^ " (f" ^ i2s (#id f) ^ ")"
                  fun go (prev, items) =
                    case items of
                      [] => []
                    | it :: rest =>
                        let
                          val ops = case it of
                                      C.Op (opc, a) => SOME (opc, a)
                                    | C.Ops (opc, a) => SOME (opc, List.map (fn C.I v => v | C.L l => l) a)
                                    | _ => NONE
                          val () = case it of C.Lab _ => ints := [] | _ => ()
                          fun keep () = it :: go (SOME it, rest)
                          val free = !did = ""
                        in
                          case (kind, ops) of
                            ("rep-write", SOME (opc, [d, _])) =>
                              if opc = R.INT andalso decl d = RINT andalso free andalso hit ()
                              then (note "CON0 into an int register"; C.Op (R.CON0, [d, 0]) :: go (SOME it, rest)) else keep ()
                          | ("rep-read", SOME (opc, pn :: d :: _ :: b)) =>
                              if opc = R.PRIM andalso pn = intAdd andalso isSome ptrReg andalso free andalso hit ()
                              then (note ("int_add of the ptr register " ^ i2s (valOf ptrReg));
                                    C.Op (R.PRIM, pn :: d :: valOf ptrReg :: b) :: go (SOME it, rest))
                              else keep ()
                          | ("unset", SOME (opc, [d, _])) =>
                              if opc = R.INT andalso d <> scratch andalso free andalso hit ()
                              then (note ("INT " ^ i2s d ^ " dropped"); go (prev, rest)) else keep ()
                          | ("stale", SOME (opc, [d, _])) =>
                              if opc <> R.INT orelse d = scratch then keep ()
                              else if List.exists (fn r => r = d) (!ints) andalso free andalso hit ()
                              then (note ("INT " ^ i2s d ^ " dropped, into a register set before"); go (prev, rest))
                              else (ints := d :: !ints; keep ())
                          | ("noresult", SOME (opc, _)) =>
                              if opc = R.RESULT andalso (case prev of SOME (C.Op (p', _)) => p' = R.CALLK | _ => false)
                                 andalso free andalso hit ()
                              then (note "RESULT dropped"; go (prev, rest)) else keep ()
                          | ("arity", SOME (opc, fid :: n :: a)) =>
                              if opc = R.CALLK andalso not (null a) andalso free andalso hit ()
                              then (note "CALLK given one argument more"; widened := SOME fid;
                                    C.Op (R.CALLK, fid :: (n + 1) :: a @ [hd a]) :: go (SOME it, rest))
                              else keep ()
                          | ("catch", SOME (opc, _)) =>
                              if opc = R.CATCH andalso free andalso hit () then (note "CATCH dropped"; go (prev, rest)) else keep ()
                          | ("switch", SOME (opc, _)) =>
                              if opc = R.SWITCH andalso free andalso hit ()
                              then (note "a SWITCH's first JUMP dropped";
                                    it :: (case rest of
                                             C.Ops (j, _) :: rest' => if j = R.JUMP then go (SOME it, rest') else go (SOME it, rest)
                                           | _ => go (SOME it, rest)))
                              else keep ()
                          | ("branch", SOME (opc, [v, _, t])) =>
                              (case rest of
                                 C.Lab l :: block =>
                                   if opc = R.JUMPIFNOTTAG andalso takesApart block andalso free andalso hit ()
                                   then (note "a JUMPIFNOTTAG that jumps to where it goes on";
                                         C.Ops (opc, [C.I v, C.L l, C.I t]) :: go (SOME it, rest))
                                   else keep ()
                               | _ => keep ())
                          | ("env", SOME (opc, [d, e])) =>
                              if opc = R.ENV andalso free andalso hit ()
                              then (note "ENV out of range"; C.Op (R.ENV, [d, e + 7]) :: go (SOME it, rest)) else keep ()
                          | ("pop", SOME (opc, _)) =>
                              if opc = R.POPHANDLER andalso free andalso hit () then (note "POPHANDLER dropped"; go (prev, rest)) else keep ()
                          | ("image", SOME (opc, pn :: a)) =>
                              if opc = R.PRIMPUSH andalso free andalso hit ()
                              then (note "PRIMPUSH made PRIM";
                                    C.Op (R.PRIM, pn :: scratch :: a)
                                    :: (case rest of
                                          C.Op (r, [_]) :: rest' => if r = R.RESULT then go (SOME it, rest') else go (SOME it, rest)
                                        | _ => go (SOME it, rest)))
                              else keep ()
                          | ("claim", SOME (opc, _)) =>
                              if opc = R.BLACKHOLE andalso free andalso hit ()
                              then (note "BLACKHOLE after a call"; late := true; go (prev, rest))
                              else if opc = R.RESULT andalso !late then (late := false; it :: C.Op (R.BLACKHOLE, []) :: go (SOME it, rest))
                              else keep ()
                          | ("retn", SOME (opc, n :: s :: a)) =>
                              if opc = R.RETN andalso isSome ptrReg andalso #result meta <> ANY andalso #result meta <> RPTR andalso #result meta <> RCON
                                 andalso free andalso hit ()
                              then (note ("RETN of the ptr register " ^ i2s (valOf ptrReg)); C.Op (opc, n :: valOf ptrReg :: a) :: go (SOME it, rest))
                              else keep ()
                          | ("retn-one", SOME (opc, _ :: s :: _)) =>
                              if opc = R.RETN andalso free andalso hit ()
                              then (note "RETN of one value"; C.Op (opc, [1, s]) :: go (SOME it, rest)) else keep ()
                          | ("resultx", SOME (opc, [d, _])) =>
                              if opc = R.RESULTX andalso free andalso hit ()
                              then (note "RESULTX of place 16"; C.Op (opc, [d, 16]) :: go (SOME it, rest)) else keep ()
                          | ("resultx-late", SOME (opc, _)) =>
                              (case rest of
                                 (next as C.Op (opc', _)) :: rest' =>
                                   if opc = R.RESULTX andalso opc' <> R.RESULTX andalso free andalso hit ()
                                   then (note "a RESULTX moved down"; next :: it :: go (SOME it, rest')) else keep ()
                               | _ => keep ())
                          | ("force", SOME (opc, _)) =>
                              (case rest of
                                 C.Op (u, _) :: C.Op (e, _) :: C.Op (r, _) :: rest' =>
                                   if opc = R.FORCE andalso u = R.UNIT andalso e = R.ENTER andalso r = R.RESULT andalso free andalso hit ()
                                   then (note "ENTER and RESULT dropped"; it :: go (SOME it, rest')) else keep ()
                               | _ => keep ())
                          | ("closure", SOME (opc, d :: _ :: n :: a)) =>
                              if opc = R.CLOSURE andalso isSome arity2 andalso free andalso hit ()
                              then (note ("CLOSURE of f" ^ i2s (#id (valOf arity2)) ^ ", of arity 2");
                                    C.Op (R.CLOSURE, d :: #id (valOf arity2) :: n :: a) :: go (SOME it, rest))
                              else keep ()
                          | _ => keep ()
                        end
                in
                  {id = #id f, nlocals = #nlocals f, code = go (NONE, #code f), name = #name f, meta = SOME meta}
                end
          val funcs = List.map func (#funcs p)
          val {calls, reads} = #expects p
          val calls = List.map (fn (c as (fid, n, masks, rm)) =>
                                  if SOME fid = !widened then (fid, n + 1, masks @ [case masks of m :: _ => m | [] => 1], rm) else c)
                               calls
          (* the import-* kinds: only what the unit expects, each mask
             made int's where it held no int, else ptr's *)
          fun other m = if (m div 2) mod 2 = 1 then 64 else 2
          val calls = case kind of
                        "import-arg" => List.map (fn (fid, n, masks, rm) => (fid, n, List.map other masks, rm)) calls
                      | "import-result" => List.map (fn (fid, n, masks, rm) => (fid, n, masks, other rm)) calls
                      | _ => calls
          val reads = if kind = "import-read" then List.map (fn m => if m = 0 then 0 else other m) reads else reads
          val () = if (kind = "import-arg" orelse kind = "import-result") andalso not (null calls)
                      orelse kind = "import-read" andalso List.exists (fn m => m <> 0) reads
                   then did := "what the unit expects of its imports changed" else ()
          val p' = {consts = #consts p, nglobals = #nglobals p, funcs = funcs, files = #files p,
                    inlines = #inlines p, nlabels = #nlabels p, globalReps = #globalReps p,
                    expects = {calls = calls, reads = reads}}
        in
          TextIO.output (TextIO.stdErr, "regverify inject " ^ spec ^ ": " ^ (if !did = "" then "no place found" else !did) ^ "\n");
          p'
        end
end
