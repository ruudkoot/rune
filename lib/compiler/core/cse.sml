(* What Simplify's walk knows of the values a function has made, for its
   CSE (ir-and-optimization M4, D10 B; docs/ir.md, Simplify): a step whose
   value a step before it on every path made already -- the same operation
   on the same atoms -- is that step's variable.

   Of a step's kind (step):
   * pure, or pure but for raising and making immutable objects: a field,
     a tag, an exception's parts, a tuple, a constructor, a primitive whose
     effects are at most Raises and Allocates (and a loop's), and a call of
     a function whose summary says as much (Effects.shareable), but in a
     Do, whose calls may come before a global they read is set -- each
     made once where the walk has it in scope (two equal immutable objects
     may be one, Runtime.same, R39);
   * a read of a mutable object, or of the rounding mode: by the kinds of
     object it reads (Isa.readKinds), forgotten at a step that may write one
     of those kinds -- a primitive by its description, a call by its
     callee's summary, an unknown call any -- and at the start of a join
     point's body, a loop's and a handler, by what may run before them
     (every kind, where that is more than a few steps: writesOf).
   A function made in the walk's code starts with nothing known: what its
   code would share of the code around it it would capture, a closure's
   field, where it now makes it again.

   A step is keyed by integers (key): its operation and fields, its type,
   and its atoms, a variable or a global by its stamp, any other by its
   kind and what tells it from others -- its constant (a small number by
   its value, another by its text's number: intern) and its types' ids. The
   known values are a table of keys, each to the variables that made it,
   innermost first, so that the walk adds one as it enters a step's scope
   and takes it away as it leaves (step, leave); a read is seen while no
   write of a kind it reads came after it (fresh). Nothing here is undone by an exception: none
   passes through Simplify's walk but one that ends the compile. *)
structure Cse =
struct
  open Mid

  (* whether the walk shares values: Simplify's cse part *)
  val on = ref false
  val () = CompilerState.cellRoot ("Cse.on", on)
  (* whether a call may be shared: not in a Do *)
  val calls = ref true
  val () = CompilerState.cellRoot ("Cse.calls", calls)

  (* ---- keys, and a table of them ---- *)
  (* Four numbers -- the operation with a field, then what tells two steps
     of it apart, noAtom where there is nothing -- and the rest, none for
     most steps, so that a key is one object, hashed and compared without a
     loop *)
  datatype key = Key of int * int * int * int * int list
  val noAtom = ~8
  (* a key's hash, in the machine's word, which wraps, its high bits mixed
     into its low ones *)
  fun hash (Key (a, b, c, d, rest)) : word =
    let
      fun add (h, v) = Word.+ (Word.* (h, 0w31), Word.fromInt v)
      fun more ([], h) = h
        | more (v :: vs, h) = more (vs, add (h, v))
      val h = add (add (add (Word.fromInt a, b), c), d)
      val h = case rest of [] => h | _ => more (rest, h)
    in
      Word.xorb (h, Word.>> (h, 0w15))
    end
  fun sameList ([] : int list, [] : int list) : bool = true
    | sameList (a :: x, b :: y) = a = b andalso sameList (x, y)
    | sameList _ = false
  fun same (Key (a, b, c, d, r), Key (a', b', c', d', r')) : bool =
    c = c' andalso a = a' andalso b = b' andalso d = d' andalso sameList (r, r')

  (* A table of keys, each to its bindings: a binding is pushed as the
     scope it is known in is entered and popped as it is left, so that a
     key's first in its bucket is its innermost, and the binding popped is
     the first of its bucket, the last pushed (pop). A key's hash is worked
     out once, by its user, for the three. *)
  type 'a table = {buckets : (word * key * 'a) list array ref, mask : word ref, count : int ref}
  fun table (n : int) : 'a table =
    let fun cap c = if c >= n then c else cap (2 * c)
        val c = cap 16
    in {buckets = ref (Array.array (c, [])), mask = ref (Word.fromInt (c - 1)), count = ref 0} end
  fun find ({buckets, mask, ...} : 'a table, h : word, k : key) : 'a option =
    let
      fun look [] = NONE
        | look ((h', k', v) :: rest) = if h' = h andalso same (k, k') then SOME v else look rest
    in
      look (Array.sub (!buckets, Word.toInt (Word.andb (h, !mask))))
    end
  (* twice the buckets, each binding after those of its bucket pushed
     before it, as they were *)
  fun grow ({buckets, mask, ...} : 'a table) : unit =
    let
      val old = !buckets
      val a = Array.array (2 * Array.length old, [])
      val m = Word.fromInt (Array.length a - 1)
      fun put (e as (h, _, _)) = let val i = Word.toInt (Word.andb (h, m)) in Array.update (a, i, e :: Array.sub (a, i)) end
    in
      Array.app (fn b => List.app put (List.rev b)) old;
      buckets := a;
      mask := m
    end
  fun push (t as {buckets, mask, count} : 'a table, h : word, k : key, v : 'a) : unit =
    let
      val b = !buckets
      val i = Word.toInt (Word.andb (h, !mask))
      val n = !count + 1
    in
      Array.update (b, i, (h, k, v) :: Array.sub (b, i));
      count := n;
      if n > 2 * Array.length b then grow t else ()
    end
  (* the last binding pushed and not popped, whose key's hash is h *)
  fun pop ({buckets, mask, count} : 'a table, h : word) : unit =
    let
      val b = !buckets
      val i = Word.toInt (Word.andb (h, !mask))
    in
      case Array.sub (b, i) of
        (h', _, _) :: rest => if h' = h then (Array.update (b, i, rest); count := !count - 1)
                              else Error.bug "Cse: a binding popped that was not the last pushed"
      | [] => Error.bug "Cse: a binding popped that was never pushed"
    end

  (* The constants that are no small number, each by a number of its own:
     a table of their texts, hashed by five of their characters and their
     size (a string's hash in lib/collections, a functor's Word32, cost a
     third of what CSE cost the compile) *)
  val texts : (string * int) list array ref = ref (Array.array (64, []))
  val () = CompilerState.refRoot ("Cse.texts", texts, CompilerState.copyArray)
  val ntexts = ref 0
  val () = CompilerState.cellRoot ("Cse.ntexts", ntexts)
  fun textHash (s : string, m : int) : int =
    let
      val n = String.size s
      fun at i = Char.ord (String.sub (s, i))
    in
      if n = 0 then 0
      else ((n mod 4096) * 31 + at 0 * 7 + at (n div 4) * 17 + at (n div 2) * 131 + at (n - 1 - n div 4) * 59 + at (n - 1))
           mod m
    end
  fun growTexts () : unit =
    let
      val old = !texts
      val a = Array.array (2 * Array.length old, [])
      val m = Array.length a
      fun put (e as (t, _)) = let val h = textHash (t, m) in Array.update (a, h, e :: Array.sub (a, h)) end
    in
      Array.app (fn b => List.app put (List.rev b)) old;
      texts := a
    end
  fun intern (s : string) : int =
    let
      val a = !texts
      val h = textHash (s, Array.length a)
      fun look [] =
            let val i = !ntexts
            in
              ntexts := i + 1;
              Array.update (a, h, (s, i) :: Array.sub (a, h));
              if i + 1 > 2 * Array.length a then growTexts () else ();
              i
            end
        | look ((t, i) :: rest) = if t = s then i else look rest
    in
      look (Array.sub (a, h))
    end

  val small = IntInf.fromInt 268435456
  fun smallInt (i : IntInf.int) : int option =
    if IntInf.< (i, small) andalso IntInf.> (i, IntInf.~ small) then SOME (IntInf.toInt i) else NONE
  (* a constant's code: a small number or a character by its value, any
     other by its text's number *)
  fun constCode (c : Literal.const) : int * int =
    case c of
      Literal.CInt i => (case smallInt i of SOME v => (0, v) | NONE => (4, intern ("i" ^ Literal.toString c)))
    | Literal.CWord w => (case smallInt w of SOME v => (1, v) | NONE => (4, intern ("w" ^ Literal.toString c)))
    | Literal.CChar ch => (2, ch)
    | Literal.CString s => (3, intern s)
    | Literal.CInt64 _ => (4, intern ("I" ^ Literal.toString c))
    | Literal.CWord64 _ => (4, intern ("W" ^ Literal.toString c))
    | Literal.CReal _ => (4, intern ("r" ^ Literal.toString c))

  (* a constant's code where it is a small number or a character, which
     no table is asked for *)
  fun smallCode (c : Literal.const) : (int * int) option =
    case c of
      Literal.CInt i => Option.map (fn v => (0, v)) (smallInt i)
    | Literal.CWord w => Option.map (fn v => (1, v)) (smallInt w)
    | Literal.CChar ch => SOME (2, ch)
    | _ => NONE

  (* An atom, as one number (code) and what follows it in the key's rest
     (extra), which the number says how to read: a variable without types
     its stamp, a global without types a number below noAtom, every other a
     number from ~1 to ~7 and what tells it from others of its kind *)
  fun code (a : atom) : int =
    case a of
      Var (x, []) => if x >= 0 then x else ~1
    | Global (g, []) => if g >= 0 then noAtom - 1 - g else ~2
    | Const _ => ~3
    | Con0 _ => ~4
    | Unit => ~5
    | Var _ => ~6
    | Global _ => ~7
  fun extra (a : atom, k : int list) : int list =
    case a of
      Var (x, []) => if x >= 0 then k else x :: k
    | Global (g, []) => if g >= 0 then k else g :: k
    | Const (c, t) => let val (kind, v) = constCode c in Ty.id t :: kind :: v :: k end
    | Con0 (tag, t) => tag :: Ty.id t :: k
    | Unit => k
    | Var (x, ts) => x :: List.length ts :: List.foldr (fn (t, k) => Ty.id t :: k) k ts
    | Global (g, ts) => g :: List.length ts :: List.foldr (fn (t, k) => Ty.id t :: k) k ts
  (* the key of the operation a, its type or its function b, of an atom,
     and of any number of them; rest comes last *)
  fun key1 (a : int, b : int, x : atom) : key =
    case x of
      Var (v, []) => if v >= 0 then Key (a, b, v, noAtom, []) else Key (a, b, code x, noAtom, extra (x, []))
    | _ => Key (a, b, code x, noAtom, extra (x, []))
  fun keyOf (a : int, b : int, xs : atom list) : key =
    case xs of
      [x] => key1 (a, b, x)
    | [x, y] => Key (a, b, code x, code y, extra (x, extra (y, [])))
    | x :: y :: more =>
        Key (a, b, code x, code y, extra (x, extra (y, List.foldr (fn (z, k) => code z :: extra (z, k)) [] more)))
    | [] => Key (a, b, noAtom, noAtom, [])

  (* ---- the kind of a step ---- *)
  (* what a step shared may do besides: raise, loop, and make immutable
     objects, which two equal steps may share (Runtime.same, R39) *)
  val free = Effects.orb (Effects.raises, Effects.orb (Effects.loops, Effects.allocates))
  val reading = Effects.orb (Effects.reads, Effects.rounding)
  val freeOrReading = Effects.orb (free, reading)

  (* the kinds of object a step may write *)
  fun writesOfRhs (r : rhs) : int =
    case r of
      App (f, _) => #writes (Effects.ofCallee f)
    | Prim (name, _, _) => #writes (Effects.primFacts name)
    | SetGlobal _ => Effects.ofGlobals
    | _ => 0

  (* the kinds the code of es may write, not that of the functions it
     makes: every kind past a few steps, where a walk of a join point's
     scope at every join point would be the square of a function's size *)
  exception Many
  fun writesOf (es : exp list) : int =
    let
      val budget = ref 48
      fun step (r, w) = (budget := !budget - 1; if !budget < 0 then raise Many else Effects.orb (w, writesOfRhs r))
      fun go (e, w) =
        case e of
          Let (_, _, r, b) => go (b, step (r, w))
        | Fun (_, b) => go (b, w)
        | Join (_, _, jb, sc) => go (sc, go (jb, w))
        | JoinRec (_, _, jb, sc) => go (sc, go (jb, w))
        | Jump _ => w
        | If (_, t, f) => go (f, go (t, w))
        | Handle (a, _, h) => go (h, go (a, w))
        | Raise _ => w
        | Return r => step (r, w)
        | Mark (_, a) => go (a, w)
        | Case (_, arms, d) => List.foldl (fn ((_, a), w) => go (a, w)) (case d of SOME a => go (a, w) | NONE => w) arms
    in
      List.foldl go 0 es handle Many => Effects.allKinds
    end

  (* ---- what the walk knows ---- *)
  (* The values made: each key's variables, innermost first, with the depth
     of the function each was made in, and for a read the kinds it reads
     (0 for a pure step) and the time it was made at. A read is known while
     no kind it reads has been written since: the time counts the reads
     made and the writes met, and lastWrite holds the time of the last
     write of each kind (Isa.readKinds' bits, 0 to 5) and of any (6) in the
     scope being walked, lastAll that of the last of every kind (an
     unknown call's), which a scope's end gives back. *)
  type entry = {var : var, depth : int, kinds : int, time : int}
  val known : entry table ref = ref (table 1)
  (* the cell alone: reset gives each program a table of its own, and
     nothing is pushed onto the one before it *)
  val () = CompilerState.cellRoot ("Cse.known", known)
  val depth = ref 0
  val () = CompilerState.cellRoot ("Cse.depth", depth)
  val now = ref 0
  val () = CompilerState.cellRoot ("Cse.now", now)
  val lastWrite : int array = Array.array (7, ~1)
  val () = CompilerState.arrayRoot ("Cse.lastWrite", lastWrite)
  val lastAll = ref ~1
  val () = CompilerState.cellRoot ("Cse.lastAll", lastAll)
  (* the reads in the table: none, and a write changes nothing *)
  val nreads = ref 0
  val () = CompilerState.cellRoot ("Cse.nreads", nreads)

  fun reset () : unit =
    (known := table 1024; texts := Array.array (64, []); ntexts := 0; depth := 0; now := 0; nreads := 0;
     Array.modify (fn _ => ~1) lastWrite; lastAll := ~1; calls := true)

  fun fresh ({kinds, time, ...} : entry) : bool =
    kinds = 0 orelse Array.sub (lastWrite, 6) < time orelse
    (!lastAll < time andalso
     let
       fun go (b, bit) =
         b > 5 orelse bit > kinds orelse
         ((not (Effects.has (kinds, bit)) orelse Array.sub (lastWrite, b) < time) andalso go (b + 1, bit + bit))
     in go (0, 1) end)

  (* What the walk finds of a step as it enters its scope, or what entering
     it did, which leaving it undoes: the variable of a step before it that
     made its value; nothing; the step made known, a pure one's or a
     read's, by its key's hash; or a write met, with the times it changed
     (each kind's, by its bit's place, 6 any) *)
  datatype step = Found of var | Nothing | Pushed of word | PushedRead of word | WroteAll of int * int
                | Wrote of (int * int) list

  (* the writes of the kinds w met, where a read is known *)
  fun write (w : int) : step =
    if w = 0 orelse !nreads = 0 then Nothing
    else
      let
        val t = !now + 1
        val any = Array.sub (lastWrite, 6)
        fun go (b, bit, saved) =
          if b > 5 orelse bit > w then saved
          else if Effects.has (w, bit) then
            let val old = Array.sub (lastWrite, b)
            in Array.update (lastWrite, b, t); go (b + 1, bit + bit, (b, old) :: saved) end
          else go (b + 1, bit + bit, saved)
      in
        now := t;
        Array.update (lastWrite, 6, t);
        if w = Effects.allKinds then let val all = !lastAll in lastAll := t; WroteAll (any, all) end
        else Wrote (go (0, 1, [(6, any)]))
      end

  (* the step of the key k, a read of the kinds or, 0, a pure one, whose
     variable is x: a step before it that made its value, or it made known,
     but where x is none (below 0) *)
  fun keyed (kinds : int, k : key, x : var) : step =
    let
      val h = hash k
      val t = !known
      fun new () =
        if x < 0 then Nothing
        else if kinds = 0 then (push (t, h, k, {var = x, depth = !depth, kinds = 0, time = 0}); Pushed h)
        else
          (now := !now + 1; nreads := !nreads + 1;
           push (t, h, k, {var = x, depth = !depth, kinds = kinds, time = !now}); PushedRead h)
    in
      case find (t, h, k) of
        SOME (e as {var, depth = d, ...}) => if d = !depth andalso fresh e then Found var else new ()
      | NONE => new ()
    end
  (* a step that is no other's, which may write the kinds w *)
  fun other (w : int, x : var) : step = if x < 0 then Nothing else write w

  (* the key of a call: how many arguments it has in the place of a field,
     its function's number in that of a type, and what follows it after
     what follows its arguments *)
  fun call (f : atom, xs : atom list) : key =
    let val Key (a, b, c, d, rest) = keyOf (16 + 32 * List.length xs, code f, xs)
    in case extra (f, []) of [] => Key (a, b, c, d, rest) | more => Key (a, b, c, d, rest @ more) end

  (* The scope of the step r entered, its variable x, none (below 0) where
     only its value is asked for; its primitive's facts and its callee's
     summary found once. A step's operation is a number below 32 and 32
     times its field, its tag or its primitive's number. *)
  fun step (r : rhs, x : var) : step =
    case r of
      Select (i, a) => keyed (0, key1 (10 + 32 * i, 0, a), x)
    | Decon (tag, t, a) => keyed (0, key1 (11 + 32 * tag, Ty.id t, a), x)
    | ConTag a => keyed (0, key1 (12, 0, a), x)
    | ExnCon a => keyed (0, key1 (13, 0, a), x)
    | ExnArg (t, a) => keyed (0, key1 (14, Ty.id t, a), x)
    | Prim (name, t, xs) =>
        let val {id, fx, reads = rk, writes = wk, ...} = Effects.primFacts name
        in
          if wk <> 0 orelse Effects.minus (fx, freeOrReading) <> 0 then other (wk, x)
          else keyed (if Effects.has (fx, reading) then rk else 0, keyOf (15 + 32 * id, Ty.id t, xs), x)
        end
    | App (f, xs) =>
        (case Effects.callee f of
           SOME s => if !calls andalso Effects.shareable s then keyed (0, call (f, xs), x) else other (#writes s, x)
         | NONE => other (Effects.allKinds, x))
    | Tuple xs => keyed (0, keyOf (17, 0, xs), x)
    | Con (tag, t, a) => keyed (0, key1 (18 + 32 * tag, Ty.id t, a), x)
    | SetGlobal _ => other (Effects.ofGlobals, x)
    | _ => Nothing

  (* the scope of a step entered whose value is not asked for *)
  fun unkeyed (r : rhs) : step = write (writesOfRhs r)

  fun leave (m : step) : unit =
    case m of
      Pushed h => pop (!known, h)
    | PushedRead h => (pop (!known, h); nreads := !nreads - 1)
    | Nothing => ()
    | Found _ => ()
    | WroteAll (any, all) => (Array.update (lastWrite, 6, any); lastAll := all)
    | Wrote saved => List.app (fn (b, t) => Array.update (lastWrite, b, t)) saved

  (* where code that may write what es write may have run first: a join
     point's body after its scope, a loop's after itself, a handler after
     its body *)
  fun after (es : exp list) : step =
    if !nreads = 0 then Nothing else write (writesOf es)

  (* the body of a function made in the walk's code, entered and left:
     nothing known in it *)
  fun inFunction () : unit = depth := !depth + 1
  fun outFunction () : unit = depth := !depth - 1

  (* a call whose value nothing uses, which may go (Effects.dropOk) *)
  fun dead (r : rhs) : bool =
    !on andalso
    (case r of
       App (f, _) => (case Effects.callee f of SOME s => Effects.dropOk s | NONE => false)
     | _ => false)
end
