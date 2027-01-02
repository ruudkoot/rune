(* The shapes of Low's values, and the layouts of constructors across the
   functions of a program (the linting roadmap's D8, D14 and M6): checked
   after the pass lower, from level 1 of the lint, beside LowLint, which
   holds each value to a representation and each layout to what made it in
   the same function.

   A shape is what a value is in the heap or out of it: a tuple of n
   fields, a value of a datatype (by its stamp), a closure, an object of
   another kind (a string, an array, a ref, an exception...), or a value no
   object (an int, a word, a char, a real, unit); or unknown -- a type
   variable, an abstract type, nothing said. Each Low variable has the one
   its Mid type says, which Lower keeps (Lower.lastTys) but for a variable
   it shares between types on purpose (defAny), or else the one the
   operation that makes it says. Two agree where they are the same or one is
   unknown. The rules:
   * what makes a variable agrees with its type; a jump's arguments with the
     block's parameters, a known call's with the function's, the values a
     closure captures with what its function reads of them (Env), and a
     field read of a tuple or a constructor made in the function with what
     it was made of;
   * a Select is of a tuple of more fields than its index; a Call and a
     TailCall of a closure; ConTag, IfTag and Switch of a datatype's value;
   * what an IfTag or a Switch says of its datatype's constructors is what
     the datatype's table says: how many are constants and how many objects,
     and which each tag it asks for is, the datatype the value's own, and
     none of a constructor's object seen whatever its datatype (Ty.flatOf),
     since native code leaves out the tests that they answer and takes what
     they say is an object for an address;
   * a Field and a Decon are of a datatype's value; every Con of a (stamp,
     tag) in the program is of one number of fields, which every Field of
     it is below, two or more, and every Decon is 1 of: the producers of a
     layout held to its consumers, wherever they are, which is what a
     constructor built boxed in one function and taken apart flat in another
     breaks (Rep says the layout, and both are made from it: not compared);
     and each field a Con makes, a Field reads or a Decon takes agrees with
     what the datatype declares of it, where the layout is the declaration's
     (Ty.layoutOf): a field of a type variable's is unknown;
   * a Field and a Decon of a datatype of more than one constructor are of
     a value whose tag is known to be theirs, where they are: a test of its
     tag comes first on every way there (IfTag, Switch, or ConTag compared
     with a constant by imm_eq, poly_eq or int_eq, then If), or it was made
     by that constructor, or it is a block's parameter every jump to which
     passes such a value; the ways into a handler's block are those to
     where it was pushed, and a way out of a test on which the value
     tested has no tag left is a way no value takes, into no block. A
     captured value, or one of the top level, is one value whichever of its
     reads is tested: Lower reads it again at each use. A datatype open to a
     functor's argument, whose layout a descriptor says (Ty.isOpen,
     Ty.flatOf), is left out.
   --pass-stats counts what was checked against a known shape and what was
   not ("shaped", "unshaped" on the line of `shapes`). RUNE_SHAPES=1 runs it
   at every level, 0 at none. A breach is a bug of the compiler, raised as
   Error.Bug. *)
structure LowShapes =
struct
  open Low

  datatype shape = Unknown | Imm | Tup of int | Data of int | Clo | Opaque of string
  (* what a test of tags says on its way where it holds *)
  datatype test = OfTag of var * int | Same of var * var

  fun show s =
    case s of
      Unknown => "unknown" | Imm => "no object" | Tup n => "a tuple of " ^ Int.toString n
    | Data st => "a value of datatype " ^ Int.toString st | Clo => "a closure" | Opaque k => "an object (" ^ k ^ ")"

  val immediates = List.map (fn (c : Types.tycon) => #stamp c)
                            [Types.intTycon, Types.wordTycon, Types.int64Tycon, Types.word64Tycon, Types.realTycon, Types.charTycon]
  (* a type's shape, given each datatype's tags by its stamp (NONE: no
     datatype) *)
  fun ofTy (consOf : int -> int list option) (t : Ty.ty) : shape =
    case Ty.view t of
      Ty.Tuple [] => Imm
    | Ty.Tuple ts => Tup (List.length ts)
    | Ty.Arrow _ => Clo
    | Ty.ExnCon => Opaque "exception constructor"
    | Ty.Gen _ => Unknown
    | Ty.Var _ => Unknown
    | Ty.App _ => Unknown
    | Ty.Forall (_, b) => ofTy consOf b
    | Ty.Con (stamp, _, _) =>
        if List.exists (fn s => s = stamp) immediates
           orelse Types.isInt64Stamp stamp orelse Types.isWord64Stamp stamp
        then Imm
        else if stamp = #stamp Types.stringTycon orelse stamp = #stamp Types.bytearrayTycon then Opaque "bytes"
        else if stamp = #stamp Types.realarrayTycon then Opaque "reals"
        else if stamp = #stamp Types.exnTycon then Opaque "exception"
        else
          case consOf stamp of
            SOME _ => Data stamp
          | NONE =>
              if stamp = #stamp Types.arrayTycon then Opaque "array"
              else if stamp = #stamp Types.vectorTycon then Opaque "vector"
              else if stamp = #stamp Types.refTycon then Opaque "ref"
              else Unknown

  fun agree (a, b) = a = Unknown orelse b = Unknown orelse a = b

  (* what an operation makes, where it alone says *)
  fun made (oper : operation) : shape =
    case oper of
      Const (Literal.CString _) => Opaque "bytes"
    | Const _ => Imm
    | Unit => Imm
    | Tuple [] => Imm
    | Tuple vs => Tup (List.length vs)
    | Self => Clo
    | Closure _ => Clo
    | NewExn _ => Opaque "exception constructor"
    | BuiltinExn _ => Opaque "exception constructor"
    | ExnCon _ => Opaque "exception constructor"
    | MkExn _ => Opaque "exception"
    | ConTag _ => Imm
    | SetGlobal _ => Imm
    | SetEnv _ => Imm
    | _ => Unknown


  (* A set of tags, with how many there are. *)
  type set = int * unit IntMap.map
  val empty : set = (0, IntMap.empty)
  fun member ((_, m) : set, t) = IntMap.member (m, t)
  fun add (s as (n, m) : set, t) = if IntMap.member (m, t) then s else (n + 1, IntMap.insert (m, t, ()))
  fun drop (s as (n, m) : set, t) = if IntMap.member (m, t) then (n - 1, IntMap.remove (m, t)) else s
  fun ofList ts = List.foldl (fn (t, s) => add (s, t)) empty ts
  fun keys ((_, m) : set) = IntMap.keys m
  fun foldSet f acc ((_, m) : set) = IntMap.foldli (fn (t, (), acc) => f (t, acc)) acc m
  (* each of these walks the smaller set, and finds in the larger *)
  fun setUnion (a : set, b : set) = if #1 a < #1 b then foldSet (fn (t, s) => add (s, t)) b a else foldSet (fn (t, s) => add (s, t)) a b
  fun setInter (a : set, b : set) =
    if #1 a > #1 b then setInter (b, a) else foldSet (fn (t, s) => if member (b, t) then add (s, t) else s) empty a
  fun setDiff (a : set, b : set) =
    if #1 a <= #1 b then foldSet (fn (t, s) => if member (b, t) then s else add (s, t)) empty a
    else foldSet (fn (t, s) => drop (s, t)) a b
  fun subset (a : set, b : set) = #1 a <= #1 b andalso foldSet (fn (t, ok) => ok andalso member (b, t)) true a

  (* The tags a value may have: a set's, or all of its datatype's (by its
     stamp) but a set's, which holds only tags of the datatype; so that a
     test of one tag among n is not a copy of the other n - 1, as a list
     of them was (big-adts, M8); or, of tags below 30, bits of a word, as
     cheap as the list of a datatype of a few. A variable not in a map of
     them may have any. *)
  datatype tags = Bits of word | Only of set | AllBut of (int * set) * set
  val bitTags = 30
  fun bit t = Word.<< (0w1, Word.fromInt t)
  fun bitHas (w, t) = t >= 0 andalso t < bitTags andalso Word.andb (w, bit t) <> 0w0
  fun bitList w = List.filter (fn t => bitHas (w, t)) (List.tabulate (bitTags, fn t => t))
  fun bitCount w = if w = 0w0 then 0 else 1 + bitCount (Word.andb (w, w - 0w1))
  (* tags of t alone *)
  fun one t = if t >= 0 andalso t < bitTags then Bits (bit t) else Only (add (empty, t))
  fun has (Bits w, t) = bitHas (w, t)
    | has (Only s, t) = member (s, t)
    | has (AllBut ((_, all), out), t) = member (all, t) andalso not (member (out, t))
  fun count (Bits w) = bitCount w
    | count (Only s) = #1 s
    | count (AllBut ((_, all), out)) = #1 all - #1 out
  fun listed (Bits w) = bitList w
    | listed (Only s) = keys s
    | listed (AllBut ((_, all), out)) = List.filter (fn t => not (member (out, t))) (keys all)
  fun only' ts = case ts of Bits w => ofList (bitList w) | Only s => s | AllBut ((_, all), out) => setDiff (all, out)
  (* of ts, the tag t alone, or none *)
  fun just (ts, t) =
    case ts of
      Bits w => Bits (if bitHas (w, t) then bit t else 0w0)
    | _ => Only (if has (ts, t) then add (empty, t) else empty)
  (* of ts, those not in out *)
  fun without (ts, out : set) =
    case ts of
      Bits w => Bits (foldSet (fn (t, w) => if bitHas (w, t) then Word.andb (w, Word.notb (bit t)) else w) w out)
    | Only s => Only (setDiff (s, out))
    | AllBut (u as (_, all), out') => AllBut (u, setUnion (out', setInter (out, all)))
  (* of ts, those but t *)
  fun but (ts, t) =
    case ts of
      Bits w => if bitHas (w, t) then Bits (Word.andb (w, Word.notb (bit t))) else ts
    | Only s => Only (drop (s, t))
    | AllBut (u as (_, all), out) => if member (all, t) then AllBut (u, add (out, t)) else ts
  fun union (a, b) =
    case (a, b) of
      (Bits w, Bits w') => Bits (Word.orb (w, w'))
    | (Bits _, _) => union (Only (only' a), b)
    | (_, Bits _) => union (a, Only (only' b))
    | (Only s, Only s') => Only (setUnion (s, s'))
    | (AllBut (u as (st, _), out), AllBut ((st', _), out')) =>
        if st = st' then AllBut (u, setInter (out, out')) else Only (setUnion (only' a, only' b))
    | (Only s, AllBut (u as (_, all), out)) => if subset (s, all) then AllBut (u, setDiff (out, s)) else Only (setUnion (s, only' b))
    | (AllBut _, Only _) => union (b, a)
  fun inter (a, b) =
    case (a, b) of
      (Bits w, Bits w') => Bits (Word.andb (w, w'))
    | (AllBut (u as (st, _), out), AllBut ((st', _), out')) =>
        if st = st' then AllBut (u, setUnion (out, out')) else Only (setInter (only' a, only' b))
    | (AllBut _, _) => inter (b, a)
    | _ => Only (List.foldl (fn (t, s') => if has (b, t) then add (s', t) else s') empty (listed a))

  (* What is known of tags where a block begins: the tags each variable may
     have, and the variables whose tags are each one's, as a test of the
     two said (imm_eq of their ConTags) *)
  type facts = {tags : tags IntMap.map, eqs : int list IntMap.map}
  val nothing : facts = {tags = IntMap.empty, eqs = IntMap.empty}
  (* what holds on every way of two: what each knows, the tags of either;
     of the variables keep says are still read where it holds, where it
     says (what is known of one never read again is never asked, and kept,
     every join of a chain of n tests would be a walk of the n variables it
     tested; big-adts, M8) *)
  fun meet (keep : (var -> bool) option) ({tags = a, eqs = ea} : facts, {tags = b, eqs = eb} : facts) : facts =
    let val keep = case keep of SOME k => k | NONE => (fn _ => true)
    in
      {tags = IntMap.foldli (fn (x, ts, m) =>
                               if not (keep x) then m
                               else case IntMap.find (b, x) of SOME us => IntMap.insert (m, x, union (ts, us)) | NONE => m)
                            IntMap.empty a,
       eqs = IntMap.foldli (fn (x, ys, m) =>
                              if not (keep x) then m
                              else
                                case IntMap.find (eb, x) of
                                  SOME zs => (case List.filter (fn y => List.exists (fn z => z = y) zs) ys of
                                                [] => m
                                              | both => IntMap.insert (m, x, both))
                                | NONE => m)
                           IntMap.empty ea}
    end

  fun setting () = case OS.Process.getEnv "RUNE_SHAPES" of SOME s => s | NONE => ""
  (* the level of lint it runs from: LowLint's, 1, unless RUNE_SHAPES says
     always (any level, off too) or never *)
  fun level () = case setting () of "" => SOME 1 | "0" => NONE | _ => SOME Pass.off
  val () = Lower.shapesChecked := (fn () => case level () of SOME l => Pass.linting' l | NONE => false)

  (* The check, given each function's types by variable (tysOf, by its
     id): Lower's (check), or a test's. *)
  fun checkWith (tysOf : int -> var -> Ty.ty option) (p : program) : unit =
    let
      fun bug msg = Error.bug msg
      (* each datatype's tags, by its stamp, once *)
      val consMemo : int list option StampTable.table = StampTable.table 64
      fun consOf (stamp : int) : int list option =
        case StampTable.find (consMemo, stamp) of
          SOME c => c
        | NONE =>
            let
              val c = Option.map (fn {cons, ...} => List.tabulate (Vector.length cons, fn tag => tag)) (Ty.datatypeOf stamp)
            in StampTable.insert (consMemo, stamp, c); c end
      (* a datatype's table, with how many of its constructors are constants
         and how many objects, once *)
      val kindsMemo = StampTable.table 64
      fun kindsOf (stamp : int) =
        case StampTable.find (kindsMemo, stamp) of
          SOME k => k
        | NONE =>
            let
              val k = Option.map (fn {cons, ...} =>
                                    let val n = Vector.foldl (fn ((_, arg), n) => if isSome arg then n + 1 else n) 0 cons
                                    in (cons, Vector.length cons - n, n) end) (Ty.datatypeOf stamp)
            in StampTable.insert (kindsMemo, stamp, k); k end
      (* the tags of a datatype's constructors, where it has more than one
         and its layout is its own *)
      fun tagsOf (stamp : int) : int list option =
        case Ty.flatOf stamp of
          SOME _ => NONE
        | NONE =>
            if Ty.isOpen stamp then NONE
            else case consOf stamp of SOME (ts as _ :: _ :: _) => SOME ts | _ => NONE
      (* tagsOf's, as tags a value may have, once *)
      val universes : tags option StampTable.table = StampTable.table 64
      fun universe (stamp : int) : tags option =
        case StampTable.find (universes, stamp) of
          SOME u => u
        | NONE => let val u = Option.map (fn ts => if List.all (fn t => t >= 0 andalso t < bitTags) ts
                                                   then Bits (List.foldl (fn (t, w) => Word.orb (w, bit t)) 0w0 ts)
                                                   else AllBut ((stamp, ofList ts), empty))
                                         (tagsOf stamp)
                  in StampTable.insert (universes, stamp, u); u end
      val ofTy = ofTy consOf
      (* the shapes of a constructor's fields as its datatype declares them,
         where its layout is the declaration's: n of them, for one laid out
         flat; one, its argument, for one boxed *)
      (* by stamp, then tag: no int need hold the two together *)
      val declMemo : shape list option IntMap.map StampTable.table = StampTable.table 64
      (* each datatype's layout by tag, the first of a tag in Ty.layoutOf's
         list, made once (big-adts, M8: a search of the list for each tag
         was quadratic in a datatype's constructors) *)
      val layoutMemo : (int * int option) option vector StampTable.table = StampTable.table 64
      fun layoutAt (stamp : int, tag : int) : (int * int option) option =
        let
          val v =
            case StampTable.find (layoutMemo, stamp) of
              SOME v => v
            | NONE =>
                let
                  val l = Ty.layoutOf stamp
                  val a = Array.array (List.foldl (fn ((t, _), m) => Int.max (t + 1, m)) 0 l, NONE)
                  val () = List.app (fn (x as (t, _)) => if t >= 0 andalso not (isSome (Array.sub (a, t))) then Array.update (a, t, SOME x)
                                                         else ()) l
                  val v = Array.vector a
                in StampTable.insert (layoutMemo, stamp, v); v end
        in if tag >= 0 andalso tag < Vector.length v then Vector.sub (v, tag) else NONE end
      fun declared (stamp : int, tag : int) : shape list option =
        case Option.mapPartial (fn m => IntMap.find (m, tag)) (StampTable.find (declMemo, stamp)) of
          SOME d => d
        | NONE =>
            let
              val d =
                case (Ty.datatypeOf stamp, layoutAt (stamp, tag)) of
                  (SOME info, SOME (_, lay)) =>
                    (case (Ty.conOfTag (info, tag), lay) of
                       (SOME (_, SOME arg), SOME n) =>
                         (case Ty.view (Ty.argOf arg) of
                            Ty.Tuple ts => if List.length ts = n then SOME (List.map ofTy ts) else NONE
                          | _ => NONE)
                     | (SOME (_, SOME arg), NONE) => SOME [ofTy (Ty.argOf arg)]
                     | _ => NONE)
                | _ => NONE
            in
              StampTable.insert (declMemo, stamp, IntMap.insert (case StampTable.find (declMemo, stamp) of SOME m => m | NONE => IntMap.empty,
                                                               tag, d));
              d
            end
      val shaped = ref 0
      val unshaped = ref 0
      val byId : func StampTable.table = StampTable.table 256
      val () = List.app (fn (f : func) => StampTable.insert (byId, #id f, f)) p
      fun named (f : func) = "function f" ^ Int.toString (#id f) ^ " (" ^ #name f ^ ")"
      fun v x = "v" ^ Int.toString x

      (* each function's shapes, by variable: its type's, else what makes it,
         which agrees with its type *)
      (* and what made each of its variables, and of those that read one
         captured value or one global, the one that stands for all: the first
         of a datatype whose tags are known, since Lower gives a read that is
         an argument no type, and else the first *)
      val shapesOf : (shape vector * operation option array * var IntMap.map) StampTable.table = StampTable.table 256
      fun info (f : func) : shape vector * operation option array * var IntMap.map =
        case StampTable.find (shapesOf, #id f) of
          SOME s => s
        | NONE =>
            let
              val tyOf = tysOf (#id f)
              val n = Int.max (#nvars f, 1)
              val a = Array.tabulate (n, fn x => case tyOf x of SOME t => ofTy t | NONE => Unknown)
              val makes = Array.array (n, NONE)
              val captured : var list IntMap.map ref = ref IntMap.empty
              val globals : var list IntMap.map ref = ref IntMap.empty
              fun reading (seen, i, x) = seen := IntMap.insert (!seen, i, x :: getOpt (IntMap.find (!seen, i), []))
              fun standing ([_], m) = m
                | standing (xs, m) =
                    let
                      val xs = List.rev xs
                      fun tagsKnown x = case Array.sub (a, x) of Data st => isSome (universe st) | _ => false
                      val y = getOpt (List.find tagsKnown xs, hd xs)
                    in List.foldl (fn (x, m) => if x = y then m else IntMap.insert (m, x, y)) m xs end
              val () =
                List.app (fn ({label, instrs, ...} : block) =>
                            List.app (fn Def (x, oper) =>
                                           if x < 0 orelse x >= n then ()
                                           else
                                             let val m = made oper
                                             in
                                               Array.update (makes, x, SOME oper);
                                               (case oper of Env i => reading (captured, i, x) | Global g => reading (globals, g, x) | _ => ());
                                               if agree (m, Array.sub (a, x)) then
                                                 (if Array.sub (a, x) = Unknown then Array.update (a, x, m) else ())
                                               else bug (named f ^ ", b" ^ Int.toString label ^ ": " ^ v x ^ " is made " ^ show m
                                                         ^ " where its type says " ^ show (Array.sub (a, x)))
                                             end
                                       | _ => ()) instrs)
                         (#blocks f)
              val s = (Array.vector a, makes, IntMap.foldl standing (IntMap.foldl standing IntMap.empty (!captured)) (!globals))
            in StampTable.insert (shapesOf, #id f, s); s end
      fun shapes f = #1 (info f)
      fun shapeIn (s : shape vector, x : var) = if x >= 0 andalso x < Vector.length s then Vector.sub (s, x) else Unknown

      (* the number of fields each (stamp, tag) is made of, by the program's
         Cons, and where first *)
      val fieldsMade : (int * func * int) IntMap.map StampTable.table = StampTable.table 64
      fun madeOf (stamp, tag) = Option.mapPartial (fn m => IntMap.find (m, tag)) (StampTable.find (fieldsMade, stamp))
      val () =
        List.app (fn (f : func) =>
                    let val s = shapes f
                    in
                      List.app (fn ({label, instrs, ...} : block) =>
                                  List.app (fn Def (x, Con (tag, vs)) =>
                                                 (case shapeIn (s, x) of
                                                    Data st =>
                                                      let val n = List.length vs
                                                      in
                                                        case madeOf (st, tag) of
                                                          NONE => StampTable.insert (fieldsMade, st,
                                                                                   IntMap.insert (case StampTable.find (fieldsMade, st) of
                                                                                                    SOME m => m | NONE => IntMap.empty,
                                                                                                  tag, (n, f, label)))
                                                        | SOME (m, g, l) =>
                                                            if m = n then ()
                                                            else bug (named f ^ ", b" ^ Int.toString label ^ ": constructor " ^ Int.toString tag
                                                                      ^ " of datatype " ^ Int.toString st ^ " made of " ^ Int.toString n
                                                                      ^ " fields, where " ^ named g ^ ", b" ^ Int.toString l ^ " makes it of "
                                                                      ^ Int.toString m)
                                                      end
                                                  | _ => unshaped := !unshaped + 1)
                                             | _ => ()) instrs)
                               (#blocks f)
                    end)
                 p
      fun fieldsOf (st, tag) = Option.map #1 (madeOf (st, tag))

      (* what each function reads of each value it captures, where its
         shape is known *)
      val envShapes : (int * shape) list StampTable.table = StampTable.table 256
      fun envOf g =
        case StampTable.find (envShapes, g) of
          SOME l => l
        | NONE =>
            (case StampTable.find (byId, g) of
               NONE => []
             | SOME gf =>
                 let
                   val s = shapes gf
                   val l = List.concat (List.map (fn ({instrs, ...} : block) =>
                                                    List.mapPartial (fn Def (x, Env i) => (case shapeIn (s, x) of Unknown => NONE | sh => SOME (i, sh))
                                                                      | _ => NONE) instrs)
                                                 (#blocks gf))
                 in StampTable.insert (envShapes, g, l); l end)

      fun func (f : func) =
        let
          val s = shapes f
          fun sh x = shapeIn (s, x)
          val bv = Vector.fromList (#blocks f)
          val nb = Vector.length bv
          val index : int IntMap.map = #1 (Vector.foldl (fn ({label, ...} : block, (m, i)) => (IntMap.insert (m, label, i), i + 1))
                                                       (IntMap.empty, 0) bv)
          fun blockOf l = IntMap.find (index, l)
          (* what made each variable defined in the function *)
          val makesA = #2 (info f)
          fun makesOf x = if x >= 0 andalso x < Array.length makesA then Array.sub (makesA, x) else NONE
          (* the variable that stands for x's value in what is known of tags *)
          val standsFor = #3 (info f)
          fun readOf x = case IntMap.find (standsFor, x) of SOME y => y | NONE => x
          (* here and what are made where a breach is said, as are all the
             words of where it is and of what *)
          fun agreeing (here, x, wanted, what) =
            if agree (sh x, wanted) then ()
            else bug (here () ^ ": " ^ v x ^ " is " ^ show (sh x) ^ " where " ^ what () ^ " is " ^ show wanted)
          fun args (here, xs, ps, pshape, what) =
            let
              fun go (k, x :: xs, p :: ps) = (agreeing (here, x, pshape p, fn () => what k); go (k + 1, xs, ps))
                | go _ = ()
            in go (0, xs, ps) end
          fun callee (here, g, xs) =
            case StampTable.find (byId, g) of
              SOME gf => let val gs = shapes gf
                         in args (here, xs, #params gf, fn p => shapeIn (gs, p), fn k => "parameter " ^ Int.toString k ^ " of f" ^ Int.toString g) end
            | NONE => ()
          fun captured (here, g, k, y) =
            List.app (fn (j, wanted) => if j = k then agreeing (here, y, wanted, fn () => "env " ^ Int.toString k ^ " of f" ^ Int.toString g) else ())
                     (envOf g)
          (* a subject of what wants a shape: ok says of a known one *)
          fun subject (here, what, x, ok) =
            case sh x of
              Unknown => unshaped := !unshaped + 1
            | s' => if ok s' then shaped := !shaped + 1 else bug (here () ^ ": " ^ what () ^ " of " ^ v x ^ ", which is " ^ show s')
          fun isData (Data _) = true
            | isData _ = false
          (* what a test of y's tag is told of the constructors of its datatype *)
          fun told (here, what, y, known : constructors option, tags) =
            case known of
              NONE => ()
            | SOME {stamp, constant, constants, objects} =>
                let
                  fun wrong m = bug (here () ^ ": " ^ what ^ " of " ^ v y ^ " is told of datatype " ^ Int.toString stamp ^ " " ^ m)
                  fun say (c, n) = Int.toString c ^ " constants and " ^ Int.toString n ^ " objects"
                  fun kind c = if c then "a constant" else "an object"
                in
                  agreeing (here, y, Data stamp, fn () => "what " ^ what ^ " is told of");
                  case (Ty.flatOf stamp, kindsOf stamp) of
                    (NONE, SOME (cons, cs, n)) =>
                      (if constants = cs andalso objects = n then ()
                       else wrong (say (constants, objects) ^ " where it has " ^ say (cs, n));
                       List.app (fn t =>
                                   if t < 0 orelse t >= Vector.length cons orelse t >= Vector.length constant
                                   then wrong ("with no constructor " ^ Int.toString t)
                                   else
                                     let val c = not (isSome (#2 (Vector.sub (cons, t))))
                                     in if Vector.sub (constant, t) = c then ()
                                        else wrong ("that constructor " ^ Int.toString t ^ " is " ^ kind (not c) ^ ", which is " ^ kind c)
                                     end) tags)
                  | _ => wrong "which has no constructors of its own"
                end

          (* what tags each variable may have where each block begins, from
             the ways into it, in their order (every way goes forward but a
             jump back to a loop's head, where what holds was known before
             it: a variable's tag never changes) *)
          val entries : facts option array = Array.array (Int.max (nb, 1), NONE)
          (* a loop's head, which a jump back goes to, and a handler's block
             pushed after it: what holds there is not worked out. A
             handler's block pushed before it knows what held where each push
             was: its region, where it is entered from, comes after the push,
             and a variable's tag never changes *)
          val backInto = Array.array (Int.max (nb, 1), false)
          (* of those, a handler's block, and of a loop's head (a loop of
             Mid.JoinRec, whose head is no function's entry; mid-proposals M4)
             each parameter every jump back passes on as it is: its tags are
             those the ways in from before give it, a variable's tag never
             changing *)
          val handlerInto = Array.array (Int.max (nb, 1), false)
          val passedOn : bool list option array = Array.array (Int.max (nb, 1), NONE)
          (* reached on a way from the entry: a block that is not is dead,
             and nothing is known of its tags *)
          val reached = Array.array (Int.max (nb, 1), false)
          val () = if nb > 0 then Array.update (reached, 0, true) else ()
          (* the jumps into each block's parameters so far: the tags of each
             argument, or NONE where one may have any *)
          val paramTags : tags option list option array = Array.array (Int.max (nb, 1), NONE)
          fun tagsOfShape x = case sh x of Data st => universe st | _ => NONE
          (* a test of tags: If on imm_eq of a ConTag of y and a constant,
             or of the ConTags of two values *)
          fun tagTest c =
            case makesOf (c) of
              SOME (Prim (eq, [a, b])) =>
                if eq = "imm_eq" orelse eq = "poly_eq" orelse eq = "int_eq" then
                  let
                    fun parts (t, k) =
                      case (makesOf (t), makesOf (k)) of
                        (SOME (ConTag y), SOME (Const (Literal.CInt n))) =>
                          if IntInf.>= (n, IntInf.fromInt 0) andalso IntInf.< (n, IntInf.fromInt 65536)
                          then SOME (OfTag (readOf y, IntInf.toInt n)) else NONE
                      | (SOME (ConTag y), SOME (ConTag z)) => SOME (Same (readOf y, readOf z))
                      | _ => NONE
                  in case parts (a, b) of SOME r => SOME r | NONE => parts (b, a) end
                else NONE
            | _ => NONE
          (* the last block each variable is read in, as a test of tags reads
             what it tests: past it, nothing known of it is asked. Worked
             out where a join first meets many (meet) *)
          val lastRead : int array option ref = ref NONE
          fun lastReads () =
            case !lastRead of
              SOME a => a
            | NONE =>
                let
                  val a = Array.array (Int.max (#nvars f, 1), ~1)
                  fun read i x = let val x = readOf x in if x >= 0 andalso x < Array.length a then Array.update (a, x, i) else () end
                in
                  Vector.appi (fn (i, {instrs, transfer, ...} : block) =>
                                 (List.app (fn Def (_, oper) => List.app (read i) (uses oper) | _ => ()) instrs;
                                  List.app (read i) (transferUses transfer);
                                  case transfer of
                                    If (c, _, _) => (case tagTest c of
                                                       SOME (OfTag (y, _)) => read i y
                                                     | SOME (Same (y, z)) => (read i y; read i z)
                                                     | NONE => ())
                                  | _ => ()))
                              bv;
                  lastRead := SOME a;
                  a
                end
          (* how many variables have been said to have tags in the function:
             past a few, a join keeps only those still read *)
          val said = ref 0
          fun say () = said := !said + 1
          fun keepAt j =
            if !said <= 32 then NONE
            else let val a = lastReads () in SOME (fn x => x < 0 orelse x >= Array.length a orelse Array.sub (a, x) >= j) end
          fun arrive (from, j, facts, argTags) =
            if j <= from then ()
            else if not (Array.sub (reached, from)) then ()
            else
              (Array.update (reached, j, true);
               Array.update (entries, j, SOME (case Array.sub (entries, j) of NONE => facts | SOME m => meet (keepAt j) (m, facts)));
               case argTags of
                 NONE => ()
               | SOME ts =>
                   Array.update (paramTags, j,
                                 SOME (case Array.sub (paramTags, j) of
                                         NONE => ts
                                       | SOME us => ListPair.map (fn (SOME a, SOME b) => SOME (union (a, b)) | _ => NONE) (us, ts))))
          (* the tags of x that facts know, or what made it *)
          fun known ({tags, ...} : facts, x) =
            case IntMap.find (tags, x) of
              SOME ts => SOME ts
            | NONE =>
                case makesOf (x) of
                  SOME (Con (tag, _)) => SOME (one tag)
                | SOME (Con0 tag) => SOME (one tag)
                | _ => NONE
          fun possible (facts, x) = case known (facts, x) of SOME ts => SOME ts | NONE => tagsOfShape x
          fun equals ({eqs, ...} : facts, x) = case IntMap.find (eqs, x) of SOME ys => ys | NONE => []
          (* x's tags, and those of the variables whose tags are its, as f
             says of each *)
          fun narrow (facts as {tags, eqs} : facts, x, f : tags -> tags) : facts =
            {tags = List.foldl (fn (z, m) => case possible (facts, z) of SOME ts => (say (); IntMap.insert (m, z, f ts)) | NONE => m)
                               tags (x :: equals (facts, x)),
             eqs = eqs}
          (* a and b have one tag: each knows what the other does *)
          fun equate (facts as {tags, eqs} : facts, a, b) : facts =
            let
              val both =
                case (possible (facts, a), possible (facts, b)) of
                  (SOME ta, SOME tb) => SOME (inter (ta, tb))
                | (SOME ta, NONE) => SOME ta
                | (NONE, SOME tb) => SOME tb
                | (NONE, NONE) => NONE
              val group = a :: b :: equals (facts, a) @ equals (facts, b)
              fun others x = List.filter (fn y => y <> x) group
            in
              {tags = case both of SOME ts => List.foldl (fn (z, m) => (say (); IntMap.insert (m, z, ts))) tags group | NONE => tags,
               eqs = List.foldl (fn (z, m) => (say (); IntMap.insert (m, z, others z))) eqs group}
            end
          (* where a Field's or a Decon's tag is known to be the one *)
          fun tagged (here, live, what, x, tag, facts) =
            case (live, sh x) of
              (true, Data st) =>
                (case tagsOf st of
                   NONE => ()
                 | SOME _ =>
                     case known (facts, readOf x) of
                       SOME ts =>
                         (case count ts of
                            0 => ()          (* no value has a tag here: a way no value takes *)
                          | 1 => if has (ts, tag) then ()
                                 else bug (here () ^ ": " ^ what () ^ " of " ^ v x ^ ", whose tag is " ^ Int.toString (hd (listed ts)))
                          | _ => bug (here () ^ ": " ^ what () ^ " of " ^ v x ^ ", whose tag may be any of "
                                      ^ String.concatWith ", " (List.map Int.toString (listed ts)) ^ " here"))
                     | NONE => bug (here () ^ ": " ^ what () ^ " of " ^ v x ^ ", where no test of its tag comes first"))
            | _ => ()

          fun instr (here, live, facts) i =
            case i of
              Def (x, oper) =>
                (case oper of
                   Select (k, y) =>
                     (subject (here, fn () => "a Select of field " ^ Int.toString k, y, fn Tup n => k < n | _ => false);
                      case makesOf (y) of
                        SOME (Tuple parts) =>
                          if k < List.length parts then agreeing (here, x, sh (List.nth (parts, k)), fn () => "field " ^ Int.toString k ^ " of " ^ v y)
                          else ()
                      | _ => ())
                 | Field (tag, k, y) =>
                     (subject (here, fn () => "a Field of constructor " ^ Int.toString tag, y,
                               fn Data st =>
                                    (case fieldsOf (st, tag) of
                                       SOME n =>
                                         if k < n andalso n > 1 then true
                                         else bug (here () ^ ": field " ^ Int.toString k ^ " of constructor " ^ Int.toString tag
                                                   ^ " of datatype " ^ Int.toString st ^ " read from " ^ v y ^ ", which the program makes of "
                                                   ^ Int.toString n ^ (if n = 1 then " field, its argument boxed" else " fields"))
                                     | NONE => true)
                                | _ => false);
                      tagged (here, live, fn () => "a Field of constructor " ^ Int.toString tag, y, tag, facts);
                      case sh y of
                        Data st =>
                          (case declared (st, tag) of
                             SOME fs => if k < List.length fs
                                        then agreeing (here, x, List.nth (fs, k), fn () => "field " ^ Int.toString k ^ " of constructor "
                                                                                          ^ Int.toString tag ^ " of datatype " ^ Int.toString st
                                                                                          ^ " as it is declared")
                                        else ()
                           | NONE => ())
                      | _ => ();
                      case makesOf (y) of
                        SOME (Con (tag', parts)) =>
                          if tag = tag' andalso k < List.length parts
                          then agreeing (here, x, sh (List.nth (parts, k)), fn () => "field " ^ Int.toString k ^ " of " ^ v y)
                          else ()
                      | _ => ())
                 | Decon (tag, y) =>
                     (subject (here, fn () => "a Decon of constructor " ^ Int.toString tag, y,
                               fn Data st =>
                                    (case fieldsOf (st, tag) of
                                       SOME 1 => true
                                     | SOME n => bug (here () ^ ": the argument of constructor " ^ Int.toString tag ^ " of datatype "
                                                      ^ Int.toString st ^ " taken whole from " ^ v y ^ ", which the program makes of "
                                                      ^ Int.toString n ^ " fields, laid out flat")
                                     | NONE => true)
                                | _ => false);
                      tagged (here, live, fn () => "a Decon of constructor " ^ Int.toString tag, y, tag, facts);
                      case sh y of
                        Data st =>
                          (case declared (st, tag) of
                             SOME [a] => agreeing (here, x, a, fn () => "the argument of constructor " ^ Int.toString tag ^ " of datatype "
                                                                      ^ Int.toString st ^ " as it is declared")
                           | _ => ())
                      | _ => ())
                 | Con (tag, vs) =>
                     (case sh x of
                        Data st =>
                          (case declared (st, tag) of
                             SOME fs => if List.length fs = List.length vs
                                        then ignore (ListPair.foldl (fn (y, a, k) =>
                                                                       (agreeing (here, y, a, fn () => "field " ^ Int.toString k ^ " of constructor "
                                                                                                    ^ Int.toString tag ^ " of datatype " ^ Int.toString st
                                                                                                    ^ " as it is declared");
                                                                        k + 1)) 0 (vs, fs))
                                        else ()
                           | NONE => ())
                      | _ => ())
                 | ConTag y => subject (here, fn () => "a ConTag", y, isData)
                 | Call (fv, _) => subject (here, fn () => "a Call", fv, fn Clo => true | _ => false)
                 | CallN (fv, _) => subject (here, fn () => "a CallN", fv, fn Clo => true | _ => false)
                 | CallK (g, xs) => callee (here, g, xs)
                 | Closure (g, vs) =>
                     ignore (List.foldl (fn (SOME y, k) => (captured (here, g, k, y); k + 1) | (NONE, k) => k + 1) 0 vs)
                 | SetEnv (c, k, y) => (case makesOf (c) of SOME (Closure (g, _)) => captured (here, g, k, y) | _ => ())
                 | _ => ())
            | _ => ()

          fun zip3 (a :: r, b :: s, c :: t) = (a, b, c) :: zip3 (r, s, t)
            | zip3 _ = []
          fun block (i, {label, params, instrs, transfer} : block) =
            let
              fun here () = named f ^ ", b" ^ Int.toString label
              (* what holds where it begins: nothing at the function's
                 entry, at a handler's block (its region may raise anywhere)
                 or where no way in was seen; a parameter's tags, where every
                 jump into it says *)
              val facts = case Array.sub (entries, i) of SOME m => m | NONE => nothing
              val facts =
                case Array.sub (paramTags, i) of
                  SOME ts =>
                    if Array.sub (backInto, i) then
                      if Array.sub (handlerInto, i) then facts
                      else
                        (case Array.sub (passedOn, i) of
                           SOME ks =>
                             {tags = List.foldl (fn ((p, SOME t, true), m) => (say (); IntMap.insert (m, p, t)) | (_, m) => m)
                                                (#tags facts) (zip3 (params, ts, ks)),
                              eqs = #eqs facts}
                         | NONE => facts)
                    else {tags = ListPair.foldl (fn (p, SOME t, m) => (say (); IntMap.insert (m, p, t)) | (_, NONE, m) => m) (#tags facts) (params, ts),
                          eqs = #eqs facts}
                | NONE => facts
              val live = Array.sub (reached, i)
              val () = List.app (instr (here, live, facts)) instrs
              fun argTags xs = SOME (List.map (fn x => known (facts, readOf x)) xs)
              fun goto (l, xs, facts') = case blockOf l of SOME j => arrive (i, j, facts', argTags xs) | NONE => ()
              fun edge (l, facts') = case blockOf l of SOME j => arrive (i, j, facts', NONE) | NONE => ()
              (* a way out of a test of y's tag on which y has none left is a
                 way no value takes, as a test of a value whose tag a test
                 before fixed, or that was made with another, makes: the
                 block it leads to is not reached by it, so that a Decon
                 there of another value of that test is not asked (Simplify,
                 which folds a ConTag of a value it made, drops such an arm
                 where it also folds the test, a rewrite of its own;
                 ir-and-optimization M2) *)
              fun tested (l, y, facts' : facts) =
                case IntMap.find (#tags facts', y) of
                  SOME ts => if count ts = 0 then () else edge (l, facts')
                | NONE => edge (l, facts')
              val () = List.app (fn Push h => edge (h, facts) | _ => ()) instrs
            in
              case transfer of
                Goto (l, xs) =>
                  (case blockOf l of
                     SOME j =>
                       (args (here, xs, #params (Vector.sub (bv, j)), sh, fn k => "parameter " ^ Int.toString k ^ " of b" ^ Int.toString l);
                        goto (l, xs, facts))
                   | NONE => ())
              | If (c, a, b) =>
                  (case tagTest c of
                     SOME (OfTag (y, t)) => (tested (a, y, narrow (facts, y, fn ts => just (ts, t)));
                                             tested (b, y, narrow (facts, y, fn ts => but (ts, t))))
                   | SOME (Same (y, z)) => (tested (a, y, equate (facts, y, z)); edge (b, facts))
                   | NONE => (edge (a, facts); edge (b, facts)))
              | IfTag (y, t, known, a, b) =>
                  (subject (here, fn () => "an IfTag", y, isData);
                   told (here, "an IfTag", y, known, [t]);
                   let val y = readOf y
                   in
                     tested (a, y, narrow (facts, y, fn ts => just (ts, t)));
                     tested (b, y, narrow (facts, y, fn ts => but (ts, t)))
                   end)
              | Switch (y, known, cases, d) =>
                  (subject (here, fn () => "a Switch", y, isData);
                   told (here, "a Switch", y, known, List.map #1 cases);
                   let val y = readOf y
                   in
                     List.app (fn (t, l) => tested (l, y, narrow (facts, y, fn ts => just (ts, t)))) cases;
                     tested (d, y, narrow (facts, y, fn ts => without (ts, ofList (List.map #1 cases))))
                   end)
              | SwitchInt (y, cases, d) =>
                  (subject (here, fn () => "a SwitchInt", y, fn Imm => true | _ => false);
                   List.app (fn (_, l) => edge (l, facts)) cases; edge (d, facts))
              | SwitchWord (y, cases, d) =>
                  (subject (here, fn () => "a SwitchWord", y, fn Imm => true | _ => false);
                   List.app (fn (_, l) => edge (l, facts)) cases; edge (d, facts))
              | TailCallK (g, xs) => callee (here, g, xs)
              | TailCall (fv, _) => subject (here, fn () => "a TailCall", fv, fn Clo => true | _ => false)
              | TailCallN (fv, _) => subject (here, fn () => "a TailCallN", fv, fn Clo => true | _ => false)
              | _ => ()
            end
          (* the loops' heads and the handlers' blocks *)
          val () = Vector.appi (fn (i, {instrs, transfer, ...} : block) =>
                                  (List.app (fn Push h => (case blockOf h of
                                                             SOME j => if j <= i then (Array.update (backInto, j, true);
                                                                                       Array.update (handlerInto, j, true))
                                                                       else ()
                                                         | NONE => ())
                                              | _ => ()) instrs;
                                   (case transfer of
                                      Goto (l, xs) =>
                                        (case blockOf l of
                                           SOME j =>
                                             if j <= i then
                                               let val ps = #params (Vector.sub (bv, j))
                                                   val same = if List.length ps = List.length xs then ListPair.map (op =) (ps, xs)
                                                              else List.map (fn _ => false) ps
                                               in Array.update (passedOn, j, SOME (case Array.sub (passedOn, j) of
                                                                                     NONE => same
                                                                                   | SOME ks => ListPair.map (fn (a, b) => a andalso b) (ks, same)))
                                               end
                                             else ()
                                         | NONE => ())
                                    | _ => ());
                                   List.app (fn l => case blockOf l of SOME j => if j <= i then Array.update (backInto, j, true) else ()
                                                                     | NONE => ())
                                            (succs transfer)))
                               bv
          (* a handler's block is reached where a reached block pushes it *)
          fun pushes i =
            List.app (fn Push h => (case blockOf h of SOME j => if Array.sub (reached, i) then Array.update (reached, j, true) else ()
                                                     | NONE => ())
                       | _ => ()) (#instrs (Vector.sub (bv, i)))
          val () = Vector.appi (fn (i, b) =>
                                  (* a loop's head keeps what held on the ways in from before
                                     it (mid-proposals M4): a variable made before the head is not made again
                                     on the way round, and its tag never changes *)
                                  (if Array.sub (backInto, i) andalso (Array.sub (handlerInto, i) orelse not (isSome (Array.sub (passedOn, i))))
                                   then Array.update (entries, i, SOME nothing) else ();
                                   block (i, b);
                                   pushes i))
                               bv
        in
          ()
        end
    in
      List.app func p;
      Pass.tally ("shaped", !shaped);
      Pass.tally ("unshaped", !unshaped)
    end

  fun check (p : program) : unit =
    checkWith (fn id => case StampTable.find (!Lower.lastTys, id) of
                          SOME r => let val a = !r in fn x => if x >= 0 andalso x < Array.length a then Array.sub (a, x) else NONE end
                        | NONE => fn _ => NONE)
              p

  (* the types let go of: nothing after the last stage whose shapes are
     checked reads them (MidPipeline.lowOfMid) *)
  fun forget () : unit = Lower.lastTys := StampTable.table 1

  (* after lower, beside LowLint, at its level *)
  fun stage (p : program) : unit =
    case level () of
      SOME l => Pass.checkAt ("shapes", l) check p
    | NONE => ()
end
