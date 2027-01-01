(* What a function may do (ir-and-optimization M4, D5 A; docs/ir.md,
   Effects): a summary of each function of a program, global or local, by
   its stamp, in a side table beside Mid that the pass which asks makes
   (Simplify, for its CSE), and that MidLint, at level 2, makes again of
   the program each pass leaves and holds the table to (check).

   A summary says, of a call of the function: its effects, as bits (below:
   those of the primitives' lattice, Isa.effectBits, and of Mid's own
   steps); the kinds of mutable object it may read and write
   (Isa.readKinds); and whether it certainly returns or raises (term: no
   loop, no call of itself, no call of a function it does not know, and none
   of one that may not). An unknown call -- of a parameter, of what a tuple
   held, of a global of another unit whose basis gave no summary -- is the
   top: it may do anything. A unit gives the summaries of its functions of
   the top level to the units after it, in its basis (imported; UnitBasis,
   docs/units.md).

   They are worked out over the call graph, a strongly connected component
   at a time, the callees' first (Tarjan): the effects and kinds are the
   union of the component's own and its callees', and term is false in a
   component that calls itself. *)
structure Effects =
struct
  open Mid

  (* ---- the effects, as bits ---- *)
  val raises = 1
  val reads = 2
  val writes = 4
  val allocates = 8           (* an object no primitive changes: a tuple, a constructor, a closure, a string *)
  val allocatesMutable = 16   (* one a primitive may change: a ref, an array, a suspension *)
  val rounding = 32           (* reads the rounding mode *)
  val system = 64             (* anything outside the program: I/O, the clock, the runtime *)
  val unknown = 128           (* a call of a function it does not know *)
  val newExn = 256            (* a new exception, which no other is *)
  val setGlobal = 512         (* a global set *)
  val loops = 1024            (* a loop, or a comparison that may become a call of one (poly_eq) *)
  val everything = 2047
  (* the kinds of object read and written, as Isa's: 1 a ref, 2 an array,
     4 a bytearray, 8 a realarray, 16 the rest, 32 the rounding mode *)
  val allKinds = 63

  fun orb (x : int, y : int) : int = Word.toInt (Word.orb (Word.fromInt x, Word.fromInt y))
  fun andb (x : int, y : int) : int = Word.toInt (Word.andb (Word.fromInt x, Word.fromInt y))
  fun has (x : int, b : int) : bool = andb (x, b) <> 0
  (* x without the bits of y *)
  fun minus (x : int, y : int) : int = Word.toInt (Word.andb (Word.fromInt x, Word.notb (Word.fromInt y)))

  type summary = {fx : int, reads : int, writes : int, term : bool}
  val top : summary = {fx = everything, reads = allKinds, writes = allKinds, term = false}

  (* A primitive's facts, found once for each name and kept (primFacts): a
     pass asks them at every step, where a map of strings is slow. id is
     its number among the VM's (Prims.find), or one below 0 of the
     compiler's own. fx, reads and writes are its effects and the kinds it
     reads and writes: the VM's from its description (Prims.effectsOf),
     and the compiler's own (IrRules.own) none -- a cast, a view of
     a record, a test of a layout, eq_walk, the runtime's walk, and unreachable, which nothing
     reaches. poly_eq may loop: Simplify's equality makes it a call of a
     function of the type's equality, which calls itself where the type
     recurses. A primitive neither knows has every effect. vm is the
     effects of the VM's description alone, every effect for a primitive
     the VM does not know (Gvn's, on Low). A name is hashed by its size and
     three of its characters. *)
  type primFacts = {id : int, fx : int, reads : int, writes : int, vm : int}
  (* the kind of a global that is set again (Ty.setAgain), one of the rest:
     global_read reads it, and SetGlobal writes it *)
  val ofGlobals = 16
  val primCache : (string * primFacts) list array = Array.array (512, [])
  val () = CompilerState.arrayRoot ("Effects.primCache", primCache)
  (* the numbers given the primitives the VM does not know *)
  val primOwn = ref 0
  val () = CompilerState.cellRoot ("Effects.primOwn", primOwn)
  fun factsOf (name : string) : primFacts =
    let
      val id = case Prims.find name of SOME (i, _) => i | NONE => (primOwn := !primOwn + 1; ~ (!primOwn))
    in
      case Prims.effectsOf name of
        SOME (b, r, w) => {id = id, fx = if name = "poly_eq" then orb (b, loops) else b, reads = r, writes = w, vm = b}
      | NONE =>
          if name = "global_read" then {id = id, fx = reads, reads = ofGlobals, writes = 0, vm = everything}
          else if IrRules.own name then {id = id, fx = 0, reads = 0, writes = 0, vm = everything}
          else {id = id, fx = everything, reads = allKinds, writes = allKinds, vm = everything}
    end
  fun primFacts (name : string) : primFacts =
    let
      val n = String.size name
      val h = if n = 0 then 0
              else (n * 31 + Char.ord (String.sub (name, 0)) * 7 + Char.ord (String.sub (name, n div 2)) * 131
                    + Char.ord (String.sub (name, n - 1))) mod 512
      fun look [] = let val f = factsOf name in Array.update (primCache, h, (name, f) :: Array.sub (primCache, h)); f end
        | look ((m, f) :: rest) = if m = name then f else look rest
    in
      look (Array.sub (primCache, h))
    end
  fun prim (name : string) : int * int * int =
    let val {fx, reads, writes, ...} = primFacts name in (fx, reads, writes) end

  (* ---- what a summary lets a pass do with a call ---- *)
  (* the same arguments give the same result, unless the call raises, or
     never returns: two calls may be one *)
  fun csePure ({fx, ...} : summary) : bool = minus (fx, orb (raises, loops)) = 0
  (* as csePure, but for the immutable objects it makes, which two equal
     calls may share (Runtime.same, R39) *)
  fun shareable ({fx, ...} : summary) : bool = minus (fx, orb (raises, orb (loops, allocates))) = 0
  (* a call whose result nothing uses may go: it returns, raises nothing
     and changes nothing anything may see *)
  fun dropOk ({fx, term, ...} : summary) : bool =
    term andalso minus (fx, orb (allocates, orb (allocatesMutable, orb (reads, orb (rounding, newExn))))) = 0
  fun noRaise ({fx, ...} : summary) : bool = not (has (fx, raises))

  (* ---- the table ---- *)
  val table : summary StampTable.table ref = ref (StampTable.table 1)
  val () = CompilerState.refRoot ("Effects.table", table, StampTable.copy)
  (* whether the table holds the summaries of a program (MidLint's check
     asks it before it works them out again) *)
  val made = ref false
  val () = CompilerState.cellRoot ("Effects.made", made)
  fun clear () : unit = (table := StampTable.table 1; made := false)

  (* the summaries of the functions of the units before this one, by their
     stamps, as their bases gave them (UnitBasis): what a call of one of
     them does. Empty where the program is whole. *)
  val imported : summary StampTable.table ref = ref (StampTable.table 16)
  val () = CompilerState.refRoot ("Effects.imported", imported, StampTable.copy)

  (* a summary as one number, for a unit's basis: the effects, then the
     kinds read and those written, then term, in 24 bits *)
  fun pack ({fx, reads, writes, term} : summary) : int =
    fx + 2048 * (reads + 64 * (writes + 64 * (if term then 1 else 0)))
  fun unpack (n : int) : summary =
    {fx = n mod 2048, reads = n div 2048 mod 64, writes = n div 131072 mod 64, term = n div 8388608 mod 2 = 1}

  (* the summary of the function of the stamp: the table's, or a unit's
     before *)
  fun find (x : var) : summary option =
    case StampTable.find (!table, x) of
      SOME s => SOME s
    | NONE => StampTable.find (!imported, x)

  (* the summary of the function an application calls: its own where it is
     known, else the top *)
  fun ofCallee (f : atom) : summary =
    case f of
      Var (x, _) => getOpt (find x, top)
    | Global (g, _) => getOpt (find g, top)
    | _ => top
  fun known (f : atom) : bool =
    case f of
      Var (x, _) => isSome (find x)
    | Global (g, _) => isSome (find g)
    | _ => false
  (* the summary of the function an application calls, where it is known *)
  fun callee (f : atom) : summary option =
    case f of
      Var (x, _) => find x
    | Global (g, _) => find g
    | _ => NONE

  (* ---- working them out ---- *)
  (* A function's own facts: the effects and kinds of its own steps (not
     those of the functions made in it, but for the closures it makes),
     and the stamps it calls *)
  type own = {fx : int, reads : int, writes : int, calls : var list}

  fun summaries (p : program) : summary StampTable.table =
    let
      (* every function, by an index in the order they are met, and its
         own facts *)
      val index : int StampTable.table = StampTable.table 1024
      val count = ref 0
      val found : (int * fundef * own) list ref = ref []
      fun walk (body : exp) : own =
        let
          val fx = ref 0
          val rd = ref 0
          val wr = ref 0
          val calls = ref []
          fun add (b, r, w) = (fx := orb (!fx, b); rd := orb (!rd, r); wr := orb (!wr, w))
          fun step r =
            case r of
              App (Var (x, _), _) => calls := x :: !calls
            | App (Global (g, _), _) => calls := g :: !calls
            | App _ => add (everything, allKinds, allKinds)
            | Prim (name, _, _) => add (prim name)
            | Tuple _ => fx := orb (!fx, allocates)
            | Con _ => fx := orb (!fx, allocates)
            | MkExn _ => fx := orb (!fx, allocates)
            | NewExn _ => fx := orb (!fx, newExn)
            | SetGlobal _ => add (setGlobal, 0, ofGlobals)
            | _ => ()
          fun go e =
            case e of
              Let (_, _, r, b) => (step r; go b)
            | Fun (fs, b) => (fx := orb (!fx, allocates); List.app func fs; go b)
            | Join (_, _, jb, sc) => (go jb; go sc)
            | JoinRec (_, _, jb, sc) => (fx := orb (!fx, loops); go jb; go sc)
            | Jump _ => ()
            | If (_, t, f) => (go t; go f)
            | Handle (a, _, h) => (go a; go h)
            | Raise _ => fx := orb (!fx, raises)
            | Return r => step r
            | Mark (_, a) => go a
            | Case (_, arms, d) => (List.app (fn (_, a) => go a) arms; Option.app go d)
        in
          go body;
          {fx = !fx, reads = !rd, writes = !wr, calls = !calls}
        end
      and func (f : fundef) : unit =
        let
          val i = !count
          val () = (StampTable.insert (index, #name f, i); count := i + 1)
        in
          found := (i, f, walk (#body f)) :: !found
        end
      (* the functions of the top level, and those made in a value's or a
         Do's code, which is no function's *)
      val () =
        List.app (fn Funs fs => List.app func fs
                   | Val (_, _, e) => ignore (walk e)
                   | Do (_, e) => ignore (walk e)) p
      val n = !count
      val dummy = ({name = ~1, label = NONE, place = NONE, tyvars = [], params = [], result = Ty.unit, body = Return (Atom Unit)} : fundef,
                   {fx = 0, reads = 0, writes = 0, calls = []} : own)
      val funs = Array.array (n, dummy)
      val () = List.app (fn (i, f, ow) => Array.update (funs, i, (f, ow))) (!found)
      (* each function's callees by index; a stamp that is no function's, a
         unit's before (imported), else the top *)
      val callees = Array.array (n, [] : int list)
      val ownFx = Array.array (n, 0)
      val ownReads = Array.array (n, 0)
      val ownWrites = Array.array (n, 0)
      val ownTerm = Array.array (n, true)
      val () =
        Array.appi (fn (i, (_, {fx, reads = r, writes = w, calls})) =>
                      let
                        val fx = ref fx
                        val r = ref r
                        val w = ref w
                        val t = ref true
                        val cs =
                          List.foldl (fn (x, cs) =>
                                        case StampTable.find (index, x) of
                                          SOME j => j :: cs
                                        | NONE =>
                                            (case StampTable.find (!imported, x) of
                                               SOME (s : summary) =>
                                                 (fx := orb (!fx, #fx s); r := orb (!r, #reads s); w := orb (!w, #writes s);
                                                  if #term s then () else t := false)
                                             | NONE => (fx := orb (!fx, everything); r := allKinds; w := allKinds);
                                             cs))
                                     [] calls
                      in
                        Array.update (callees, i, cs); Array.update (ownFx, i, !fx);
                        Array.update (ownReads, i, !r); Array.update (ownWrites, i, !w); Array.update (ownTerm, i, !t)
                      end) funs
      (* the results *)
      val fxA = Array.array (n, 0)
      val readsA = Array.array (n, 0)
      val writesA = Array.array (n, 0)
      val termA = Array.array (n, false)
      (* a component, its members' indices: its summary, from its callees' *)
      fun component (members : int list) : unit =
        let
          val recursive =
            case members of
              [i] => List.exists (fn j => j = i) (Array.sub (callees, i))
            | _ => true
          val fx = ref 0
          val rd = ref 0
          val wr = ref 0
          val term = ref (not recursive)
          (* one of the component itself adds nothing: its results are not
             written yet, and term is false where there is one *)
          fun callee j =
            (fx := orb (!fx, Array.sub (fxA, j)); rd := orb (!rd, Array.sub (readsA, j));
             wr := orb (!wr, Array.sub (writesA, j)); if Array.sub (termA, j) then () else term := false)
          val () =
            List.app (fn i => (fx := orb (!fx, Array.sub (ownFx, i)); rd := orb (!rd, Array.sub (ownReads, i));
                               wr := orb (!wr, Array.sub (ownWrites, i)); if Array.sub (ownTerm, i) then () else term := false;
                               List.app callee (Array.sub (callees, i))))
                     members
          val () = if has (!fx, orb (loops, unknown)) then term := false else ()
        in
          List.app (fn i => (Array.update (fxA, i, !fx); Array.update (readsA, i, !rd);
                             Array.update (writesA, i, !wr); Array.update (termA, i, !term))) members
        end
      (* Tarjan's components, each found after those it calls *)
      val number = Array.array (n, ~1)
      val low = Array.array (n, 0)
      val onStack = Array.array (n, false)
      val stack = ref []
      val next = ref 0
      fun strong (v : int) : unit =
        let
          val () = (Array.update (number, v, !next); Array.update (low, v, !next); next := !next + 1;
                    stack := v :: !stack; Array.update (onStack, v, true))
          fun edge w =
            if Array.sub (number, w) < 0 then (strong w; Array.update (low, v, Int.min (Array.sub (low, v), Array.sub (low, w))))
            else if Array.sub (onStack, w) then Array.update (low, v, Int.min (Array.sub (low, v), Array.sub (number, w)))
            else ()
          val () = List.app edge (Array.sub (callees, v))
        in
          if Array.sub (low, v) = Array.sub (number, v) then
            let
              fun pop acc =
                case !stack of
                  w :: rest => (stack := rest; Array.update (onStack, w, false); if w = v then w :: acc else pop (w :: acc))
                | [] => acc
            in component (pop []) end
          else ()
        end
      val () = Array.appi (fn (i, _) => if Array.sub (number, i) < 0 then strong i else ()) number
      val t : summary StampTable.table = StampTable.table (2 * n)
      val () =
        Array.appi (fn (i, (f, _)) =>
                      StampTable.insert (t, #name f, {fx = Array.sub (fxA, i), reads = Array.sub (readsA, i),
                                                      writes = Array.sub (writesA, i), term = Array.sub (termA, i)})) funs
    in
      t
    end

  (* the summaries of p, made the table's *)
  fun make (p : program) : unit = (table := summaries p; made := true)

  (* ---- the lint (MidLint, level 2) ---- *)
  (* What is wrong with the table, of the program p: a function of both
     whose summary in the table says more than p's own does -- that two
     calls may be one where they may not, that a call may go, that it never
     raises, or that it reads or writes fewer kinds of object. A function the table does not know is the top, which is
     never wrong; one it knows that p has not is gone. *)
  fun check (p : program) : string option =
    if not (!made) then NONE
    else
      let
        val fresh = summaries p
        val wrong = ref NONE
        fun fault (f : int, what : string) =
          case !wrong of
            NONE => wrong := SOME ("the effects of f" ^ Int.toString f ^ ": " ^ what)
          | SOME _ => ()
        fun same (f, old : summary) =
          case StampTable.find (fresh, f) of
            NONE => ()
          | SOME now =>
              if csePure old andalso not (csePure now) then fault (f, "pure but for raising, and its body is not")
              else if shareable old andalso not (shareable now) then fault (f, "pure but for raising and allocating, and its body is not")
              else if dropOk old andalso not (dropOk now) then fault (f, "a call may go, and its body may not")
              else if noRaise old andalso not (noRaise now) then fault (f, "never raises, and its body may")
              else if minus (#reads now, #reads old) <> 0 then fault (f, "reads fewer kinds than its body")
              else if minus (#writes now, #writes old) <> 0 then fault (f, "writes fewer kinds than its body")
              else ()
      in
        StampTable.app same (!table);
        !wrong
      end
end
