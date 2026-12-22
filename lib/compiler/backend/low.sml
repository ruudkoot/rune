(* Low, the representation both targets are made from (docs/ir.md;
   docs/plans/middle-end.md, D2 and M4): each function is blocks with
   parameters, in SSA form -- every variable is defined once, by an
   instruction or as a parameter of a block, and every use is where its
   definition dominates it. What Mid leaves implicit is explicit here:
   closures, their captured values and the running closure itself, and
   the handlers, which a block pushes and pops around a region whose raises
   go to the handler's block (an exceptional edge to each block of the
   region).

   The stack target (Stack) makes the bytecode of runevm-stack from it; the
   register target (M5) will make runtime/register's. *)
structure Low =
struct
  type var = int
  type label = int

  (* What a variable holds, from the type Mid gave it (Lower, repOfTy): a
     target that keeps values out of their tagged slots (the JIT's tier 2,
     docs/plans/jit.md M8, M9) needs to know. Any is a variable of a
     polymorphic type, or one nothing is known of; Con0 a datatype of
     nullary constructors only (bool, order: a T_CON0 value); Ptr a value
     in the heap (a tuple, a string, an array, a ref, a closure, an
     exception, a datatype of non-nullary constructors only), or any word
     where a front end's unsafe_cast made a datatype's value of another
     type's, as rhc's transparent newtype's is its field's; Con a datatype
     with both kinds of constructor (a list). The numbers are the file's
     (docs/bytecode.md, The representations). *)
  datatype rep = RAny | RInt | RWord | RReal | RChar | RCon0 | RPtr | RCon | RUnit | RInt64 | RWord64
  fun repCode r = case r of RAny => 0 | RInt => 1 | RWord => 2 | RReal => 3 | RChar => 4 | RCon0 => 5 | RPtr => 6 | RCon => 7 | RUnit => 8
                          | RInt64 => 9 | RWord64 => 10
  fun repOfCode c =
    case c of 1 => RInt | 2 => RWord | 3 => RReal | 4 => RChar | 5 => RCon0 | 6 => RPtr | 7 => RCon | 8 => RUnit
            | 9 => RInt64 | 10 => RWord64 | _ => RAny
  fun repName r = case r of RAny => "any" | RInt => "int" | RWord => "word" | RReal => "real" | RChar => "char"
                          | RCon0 => "con0" | RPtr => "ptr" | RCon => "con" | RUnit => "unit"
                          | RInt64 => "int64" | RWord64 => "word64"

  (* A place in the source, and the functions its code was inlined from on
     the way, innermost first (Mid.pos). *)
  type pos = Source.span * {name : string, site : Source.span option} list

  datatype operation =
      Const of Literal.const
    | Unit
    | Con0 of int                         (* a nullary constructor, by its tag *)
    | Global of int
    | Slot of int                         (* a global read here, not again where it is used: a result a
                                             known call left there (Lower, performance M8) *)
    | Extra of int                        (* place i of the return area, from 1: a value the known call
                                             just before returned beside its first (ReturnN), read at
                                             once (Lower, mid-proposals M6; the register target only) *)
    | SetGlobal of int * var              (* unit *)
    | Env of int                          (* a value the running closure captured *)
    | Self                                (* the running closure *)
    | Call of var * var                   (* closure, argument *)
    | CallN of var * var list             (* closure, two or more arguments: as many calls of one would be
                                             (D15 C, eval/apply proper; the register target only) *)
    | CallK of int * var list             (* a known function, by its id, and its arguments: no closure *)
    | Prim of string * var list
    | Tuple of var list
    | Select of int * var
    | Con of int * var list               (* a constructor by its tag, of its argument, or of the fields of
                                             its argument where that is a tuple (Rep, M11) *)
    | Decon of int * var                  (* the argument of var, made by the constructor with the tag *)
    | Field of int * int * var            (* field i of var, made by the constructor with the tag of the
                                             fields of its argument (Rep) *)
    | ConTag of var
    | NewExn of string
    | BuiltinExn of int
    | MkExn of var * var
    | ExnCon of var
    | ExnArg of var
    | Closure of int * var option list    (* a function, what it captures; NONE: a closure of its group not
                                             made yet, set by a SetEnv after *)
    | SetEnv of var * int * var           (* the closure's i-th captured value; unit *)

  datatype instr =
      Def of var * operation                     (* var := op *)
    | Push of label                       (* push the handler whose code is the block *)
    | Pop                                 (* pop the handler pushed last *)
    | At of pos                           (* where the instructions that follow came from *)

  datatype transfer =
      Goto of label * var list
    | If of var * label * label           (* on a bool *)
    | IfTag of var * int * label * label  (* whether var's constructor has the tag *)
    | Switch of var * (int * label) list * label  (* by var's constructor's tag: the block of each tag,
                                                     and the one for the rest *)
    | SwitchInt of var * (int * label) list * label  (* by var's value, an int's or a char's: the block
                                                        of each value, and the one for the rest
                                                        (big-adts M9) *)
    | SwitchWord of var * (int * label) list * label  (* the same of a word's (big-adts F3) *)
    | Return of var
    | ReturnN of var list                 (* two to 16 values: the first as Return returns it, the
                                             others into the return area, at 1 to n - 1, for the
                                             caller's Extras (mid-proposals M6; the register target only) *)
    | TailCall of var * var
    | TailCallN of var * var list          (* closure, two or more arguments (D15 C) *)
    | TailCallK of int * var list
    | Raise of var

  type block = {label : label, params : var list, instrs : instr list, transfer : transfer}

  (* A function: its parameters -- one, where it is called through a
     closure; any number where only a known call (CallK) calls it -- how
     many values it captures, how many variables it has -- they are numbered
     from 0 in each function, so that a target keeps what it knows of them
     in arrays -- and its blocks, the entry first. The top level of the
     program is a function too, whose parameter is never used. What it
     returns and what each value it captures holds are declared, from
     their types (Lower), for a check of the code made of it (RegVerify):
     its result, and its captures, ncaptured of them. *)
  type func = {id : int, name : string, params : var list, ncaptured : int, nvars : int, blocks : block list,
               pos : Source.span option, reps : rep vector,   (* by variable; nvars long *)
               result : rep, captures : rep list}

  type program = func list

  fun succs (t : transfer) : label list =
    case t of
      Goto (l, _) => [l]
    | If (_, a, b) => [a, b]
    | IfTag (_, _, a, b) => [a, b]
    | Switch (_, cases, d) => List.map #2 cases @ [d]
    | SwitchInt (_, cases, d) => List.map #2 cases @ [d]
    | SwitchWord (_, cases, d) => List.map #2 cases @ [d]
    | _ => []

  (* The variables an operation reads. *)
  fun uses (oper : operation) : var list =
    case oper of
      SetGlobal (_, v) => [v]
    | Call (f, a) => [f, a]
    | CallN (f, xs) => f :: xs
    | CallK (_, vs) => vs
    | Prim (_, vs) => vs
    | Tuple vs => vs
    | Select (_, v) => [v]
    | Con (_, vs) => vs
    | Decon (_, v) => [v]
    | Field (_, _, v) => [v]
    | ConTag v => [v]
    | MkExn (c, p) => [c, p]
    | ExnCon v => [v]
    | ExnArg v => [v]
    | Closure (_, vs) => List.mapPartial (fn x => x) vs
    | SetEnv (c, _, v) => [c, v]
    | _ => []

  fun transferUses (t : transfer) : var list =
    case t of
      Goto (_, vs) => vs
    | If (v, _, _) => [v]
    | IfTag (v, _, _, _) => [v]
    | Switch (v, _, _) => [v]
    | SwitchInt (v, _, _) => [v]
    | SwitchWord (v, _, _) => [v]
    | Return v => [v]
    | ReturnN vs => vs
    | TailCall (f, a) => [f, a]
    | TailCallN (f, xs) => f :: xs
    | TailCallK (_, vs) => vs
    | Raise v => [v]

  (* Whether what an operation reads of an object never changes once the
     operation can run (ir-and-optimization M4, D3 A): Lower makes no
     object whose fields change but a closure, whose fields of its group
     not made yet (Closure's NONE) its group's SetEnv gives, before any
     function of the group runs -- so a field of a tuple, a constructor or
     an exception, a tag, and what the running closure captured (Env) are
     the same wherever they are read. A ref, an array, a bytearray, a
     realarray and a suspension change by primitives alone, whose
     effects say so (Isa.effect). The value numbering (Gvn) reads this. *)
  fun fixedRead (oper : operation) : bool =
    case oper of
      Select _ => true
    | Field _ => true
    | Decon _ => true
    | ConTag _ => true
    | ExnCon _ => true
    | ExnArg _ => true
    | Env _ => true
    | _ => false

  (* An operation and a transfer with each variable they read given by f. *)
  fun mapOperation (f : var -> var) (oper : operation) : operation =
    case oper of
      Const c => Const c
    | Unit => Unit
    | Con0 t => Con0 t
    | Global g => Global g
    | Slot g => Slot g
    | Extra i => Extra i
    | SetGlobal (g, v) => SetGlobal (g, f v)
    | Env i => Env i
    | Self => Self
    | Call (c, a) => Call (f c, f a)
    | CallN (c, xs) => CallN (f c, List.map f xs)
    | CallK (k, vs) => CallK (k, List.map f vs)
    | Prim (p, vs) => Prim (p, List.map f vs)
    | Tuple vs => Tuple (List.map f vs)
    | Select (i, v) => Select (i, f v)
    | Con (t, vs) => Con (t, List.map f vs)
    | Decon (t, v) => Decon (t, f v)
    | Field (t, i, v) => Field (t, i, f v)
    | ConTag v => ConTag (f v)
    | NewExn n => NewExn n
    | BuiltinExn k => BuiltinExn k
    | MkExn (c, p) => MkExn (f c, f p)
    | ExnCon v => ExnCon (f v)
    | ExnArg v => ExnArg (f v)
    | Closure (k, vs) => Closure (k, List.map (Option.map f) vs)
    | SetEnv (c, i, v) => SetEnv (f c, i, f v)
  fun mapTransfer (f : var -> var) (t : transfer) : transfer =
    case t of
      Goto (l, vs) => Goto (l, List.map f vs)
    | If (v, a, b) => If (f v, a, b)
    | IfTag (v, tag, a, b) => IfTag (f v, tag, a, b)
    | Switch (v, cases, d) => Switch (f v, cases, d)
    | SwitchInt (v, cases, d) => SwitchInt (f v, cases, d)
    | SwitchWord (v, cases, d) => SwitchWord (f v, cases, d)
    | Return v => Return (f v)
    | ReturnN vs => ReturnN (List.map f vs)
    | TailCall (c, a) => TailCall (f c, f a)
    | TailCallN (c, xs) => TailCallN (f c, List.map f xs)
    | TailCallK (k, vs) => TailCallK (k, List.map f vs)
    | Raise v => Raise (f v)

  (* A unit's Low with its functions and its globals renumbered, as Link
     renumbers the code made of it. *)
  fun renumber {func : int -> int, global : int -> int} (p : program) : program =
    let
      fun operation oper =
        case oper of
          Global g => Global (global g)
        | Slot g => Slot (global g)
        | SetGlobal (g, v) => SetGlobal (global g, v)
        | CallK (k, vs) => CallK (func k, vs)
        | Closure (k, vs) => Closure (func k, vs)
        | _ => oper
      fun instr i = case i of Def (x, oper) => Def (x, operation oper) | _ => i
      fun transfer t = case t of TailCallK (k, vs) => TailCallK (func k, vs) | _ => t
      fun block ({label, params, instrs, transfer = t} : block) : block =
        {label = label, params = params, instrs = List.map instr instrs, transfer = transfer t}
    in
      List.map (fn ({id, name, params, ncaptured, nvars, blocks, pos, reps, result, captures} : func) =>
                  {id = func id, name = name, params = params, ncaptured = ncaptured, nvars = nvars,
                   blocks = List.map block blocks, pos = pos, reps = reps, result = result, captures = captures}) p
    end

  (* Whether a function is a suspension's code (docs/ir.md, Suspensions):
     one that says thunk_blackhole in its entry block, where it goes under
     evaluation. *)
  (* a suspension's code: Haskell's says thunk_blackhole at its entry; lazy
     ML's never goes under evaluation, and says thunk_self_update, after
     which its closure may be an indirection already, which a force from
     inside it made (D57, M26) *)
  fun suspensionCode (f : func) : bool =
    case #blocks f of
      {instrs, ...} :: _ =>
        List.exists (fn Def (_, Prim ("thunk_blackhole", _)) => true | _ => false) instrs
        orelse List.exists (fn ({instrs, ...} : block) =>
                              List.exists (fn Def (_, Prim ("thunk_self_update", _)) => true | _ => false) instrs) (#blocks f)
    | [] => false

  (* A suspension's code with what it captured read at its entry, before it
     goes under evaluation, after which the collector follows none of its
     closure's fields (BLACKHOLE), or before a lazy ML one's closure may have
     become an indirection, of which it follows the first alone: each slot
     read once, by the first read of it, moved to the entry block's start,
     and every other read of the slot that variable. Any other function as
     it is. *)
  fun hoistEnv (f : func) : func =
    if not (suspensionCode f) then f
    else
      let
        (* the variable read of each slot, and what each other read is *)
        val reads : (int * var) list ref = ref []
        val renamed : var IntMap.map ref = ref IntMap.empty
        val () =
          List.app (fn ({instrs, ...} : block) =>
                      List.app (fn Def (x, Env i) =>
                                     (case List.find (fn (j, _) => j = i) (!reads) of
                                        SOME (_, y) => renamed := IntMap.insert (!renamed, x, y)
                                      | NONE => reads := (i, x) :: !reads)
                                 | _ => ()) instrs)
                   (#blocks f)
        fun name x = case IntMap.find (!renamed, x) of SOME y => y | NONE => x
        fun instr (Def (_, Env _)) = NONE
          | instr (Def (x, oper)) = SOME (Def (x, mapOperation name oper))
          | instr i = SOME i
        val blocks =
          List.map (fn {label, params, instrs, transfer} =>
                      {label = label, params = params, instrs = List.mapPartial instr instrs,
                       transfer = mapTransfer name transfer})
                   (#blocks f)
        val hoisted = List.map (fn (i, x) => Def (x, Env i)) (List.rev (!reads))
        val blocks =
          case blocks of
            {label, params, instrs, transfer} :: rest =>
              {label = label, params = params, instrs = hoisted @ instrs, transfer = transfer} :: rest
          | [] => []
      in
        {id = #id f, name = #name f, params = #params f, ncaptured = #ncaptured f, nvars = #nvars f, blocks = blocks,
         pos = #pos f, reps = #reps f, result = #result f, captures = #captures f}
      end

  (* An operation of no effect that makes nothing in the heap, whose value
     the stack target gives where it is used and never keeps (Stack.remat);
     but a captured value, since a function reads each it captures
     (LowLint). Where nothing reads its value, Lower leaves it out
     (Lower.resolve). *)
  fun idle (oper : operation) : bool =
    case oper of
      Const _ => true | Unit => true | Con0 _ => true | Global _ => true | Self => true
    | _ => false

  (* Which variables of a function something reads: an operation, a
     transfer, or a jump that gives one to a parameter something reads --
     so not a loop's that only its own jump back reads -- and a handler's
     exception, which its block takes, read or not. And the parameters of
     each block, by its label. *)
  fun reads (f : func) : {read : bool array, params : var list array} =
    let
      val blocks = #blocks f
      val read : bool array = Array.array (Int.max (#nvars f, 1), false)
      fun mark [] = ()
        | mark (x :: xs) = (Array.update (read, x, true); mark xs)
      val params : var list array =
        Array.array (1 + List.foldl (fn ({label, ...} : block, m) => Int.max (label, m)) 0 blocks, [])
      val () = List.app (fn {label, params = ps, ...} : block => Array.update (params, label, ps)) blocks
      fun instrs [] = ()
        | instrs (Def (_, oper) :: rest) = (mark (uses oper); instrs rest)
        | instrs (Push l :: rest) = (mark (Array.sub (params, l)); instrs rest)
        | instrs (_ :: rest) = instrs rest
      (* the jumps that give something, the last first *)
      fun walk ([], jumps) = jumps
        | walk (({instrs = is, transfer, ...} : block) :: rest, jumps) =
            (instrs is;
             case transfer of
               Goto (_, []) => walk (rest, jumps)
             | Goto (l, xs) => walk (rest, (Array.sub (params, l), xs) :: jumps)
             | t => (mark (transferUses t); walk (rest, jumps)))
      (* what one gives a parameter read, until none marks a variable: once
         round, but for a jump back to a loop's head *)
      fun give ([], _, more) = more
        | give (_, [], more) = more
        | give (p :: ps, x :: xs, more) =
            if Array.sub (read, p) andalso not (Array.sub (read, x)) then (Array.update (read, x, true); give (ps, xs, true))
            else give (ps, xs, more)
      fun round jumps = if List.foldl (fn ((ps, xs), more) => give (ps, xs, more)) false jumps then round jumps else ()
      val () = round (walk (blocks, []))
    in
      {read = read, params = params}
    end

  fun size (p : program) : int =
    List.foldl (fn ({blocks, ...} : func, n) =>
                  List.foldl (fn ({instrs, ...} : block, n) => n + 1 + List.length instrs) n blocks) 0 p

  (* ---- printing (--dump-after=lower) ---- *)

  fun show (p : program) : string =
    let
      (* variables numbered afresh in each function, and globals in the
       program, as a dump of Mid numbers them *)
      fun counter () = (ref IntMap.empty, ref 0)
      fun number ((m, c), x) =
        case IntMap.find (!m, x) of
          SOME n => n
        | NONE => (c := !c + 1; m := IntMap.insert (!m, x, !c); !c)
      val vars = counter ()
      fun restart () = (#1 vars := IntMap.empty; #2 vars := 0)
      val globals = counter ()
      fun v x = "v" ^ Int.toString (number (vars, x))
      fun numbered x = isSome (IntMap.find (!(#1 vars), x))
      fun g x = "g" ^ Int.toString (number (globals, x))
      fun l x = "b" ^ Int.toString x
      fun vs xs = String.concatWith " " (List.map v xs)
      fun opText oper =
        case oper of
          Const c => "const " ^ Literal.toString c
        | Unit => "()"
        | Con0 t => "con0 " ^ Int.toString t
        | Global x => "global " ^ g x
        | Slot x => "slot " ^ g x
        | Extra i => "extra " ^ Int.toString i
        | SetGlobal (y, x) => let val y = g y in "setglobal " ^ y ^ " " ^ v x end
        | Env i => "env " ^ Int.toString i
        | Self => "self"
        | Call (f, a) => "call " ^ vs [f, a]
        | CallN (f, xs) => "calln " ^ vs (f :: xs)
        | CallK (f, xs) => "callk f" ^ Int.toString f ^ (if null xs then "" else " " ^ vs xs)
        | Prim (p, xs) => "prim " ^ p ^ " " ^ vs xs
        | Tuple xs => "tuple " ^ vs xs
        | Select (i, x) => "select " ^ Int.toString i ^ " " ^ v x
        | Con (t, xs) => "con " ^ Int.toString t ^ " " ^ vs xs
        | Decon (t, x) => "decon " ^ Int.toString t ^ " " ^ v x
        | Field (t, i, x) => "field " ^ Int.toString t ^ " " ^ Int.toString i ^ " " ^ v x
        | ConTag x => "tag " ^ v x
        | NewExn n => "newexn " ^ n
        | BuiltinExn k => "builtinexn " ^ Int.toString k
        | MkExn (c, x) => "mkexn " ^ vs [c, x]
        | ExnCon x => "exncon " ^ v x
        | ExnArg x => "exnarg " ^ v x
        | Closure (f, xs) =>
            "closure f" ^ Int.toString f ^ " " ^ String.concatWith " " (List.map (fn SOME x => v x | NONE => "_") xs)
        | SetEnv (c, i, x) => "setenv " ^ v c ^ " " ^ Int.toString i ^ " " ^ v x
      fun instr i =
        case i of
          Def (x, oper) => let val x = v x in "    " ^ x ^ " = " ^ opText oper end
        | Push h => "    push " ^ l h
        | Pop => "    pop"
        | At _ => ""
      fun transfer t =
        case t of
          Goto (b, xs) => "    goto " ^ l b ^ (if null xs then "" else " " ^ vs xs)
        | If (x, a, b) => "    if " ^ v x ^ " " ^ l a ^ " " ^ l b
        | IfTag (x, tag, a, b) => "    iftag " ^ v x ^ " " ^ Int.toString tag ^ " " ^ l a ^ " " ^ l b
        | Switch (x, cases, d) =>
            "    switch " ^ v x ^ String.concat (List.map (fn (t, b) => " " ^ Int.toString t ^ ":" ^ l b) cases) ^ " else " ^ l d
        | SwitchInt (x, cases, d) =>
            "    switchint " ^ v x ^ String.concat (List.map (fn (k, b) => " " ^ Int.toString k ^ ":" ^ l b) cases) ^ " else " ^ l d
        | SwitchWord (x, cases, d) =>
            "    switchword " ^ v x ^ String.concat (List.map (fn (k, b) => " " ^ Int.toString k ^ ":" ^ l b) cases) ^ " else " ^ l d
        | Return x => "    return " ^ v x
        | ReturnN xs => "    returnn " ^ vs xs
        | TailCall (f, a) => "    tailcall " ^ vs [f, a]
        | TailCallN (f, xs) => "    tailcalln " ^ vs (f :: xs)
        | TailCallK (f, xs) => "    tailcallk f" ^ Int.toString f ^ (if null xs then "" else " " ^ vs xs)
        | Raise x => "    raise " ^ v x
      fun block ({label, params, instrs, transfer = t} : block) =
        let val head = "  " ^ l label ^ (if null params then "" else "(" ^ vs params ^ ")") ^ ":"
        in head :: List.filter (fn s => s <> "") (List.map instr instrs) @ [transfer t] end
      fun func ({id, name, params, ncaptured, blocks, reps, ...} : func) =
        let
          val () = restart ()
          val head = "function f" ^ Int.toString id ^ " " ^ name ^ " (" ^ vs params ^ ", " ^ Int.toString ncaptured ^ " captured)"
          val body = List.concat (List.map block blocks)
          (* each variable's representation, where it is not any and the
             variable is there (one hoistEnv or Lower left out is not):
             after the blocks, which number the variables as they did *)
          val typed =
            Vector.foldri (fn (x, r, acc) => if r = RAny orelse not (numbered x) then acc else (v x ^ ":" ^ repName r) :: acc) [] reps
        in
          head :: body @ (if null typed then [] else ["  reps " ^ String.concatWith " " typed])
        end
    in
      String.concatWith "\n" (List.concat (List.map func p))
    end
end
