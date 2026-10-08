(* An Earley parser over a grammar given as data, counting the derivations of
   a token sequence.  The chart records, for every item (production, dot,
   origin) in every set, the causes that created it (a scan, or a completion
   from a left item and a completed right item); the count of derivations is
   a dynamic programme over the items, memoised per item, saturating at MANY
   and reporting a cycle (an item that depends on itself) as INF.  Each
   derivation carries an attribute (Grammar.stepFor) so that the filters can
   test the shape of a child (Grammar.filter: attr), and production-level
   restrictions (prune, disable) are applied while the chart is built. *)
structure Grow =
struct
  type 'a t = {arr : 'a array ref, n : int ref}
  fun new (dflt : 'a) : 'a t = {arr = ref (Array.array (16, dflt)), n = ref 0}
  fun length ({n, ...} : 'a t) = !n
  fun sub ({arr, ...} : 'a t, i) = Array.sub (!arr, i)
  fun update ({arr, ...} : 'a t, i, x) = Array.update (!arr, i, x)
  fun push (g as {arr, n} : 'a t, x) =
    (if !n = Array.length (!arr) then
       let val a = Array.array (2 * !n, x) in Array.copy {src = !arr, dst = a, di = 0}; arr := a end
     else ();
     Array.update (!arr, !n, x); n := !n + 1)
end

structure Earley =
struct
  datatype sym = T of string | N of int
  type prod = {name : string, lhs : int, rhs : sym vector}
  type grammar = {prods : prod vector, nts : string vector, byLhs : int list vector,
                  start : int, prodId : string -> int, ntName : int -> string}

  exception Grammar of string

  fun compile (productions : (string * string) list) : grammar =
    let
      val parsed = List.map (fn (name, text) =>
        case String.tokens Char.isSpace text of
          lhs :: "::=" :: rhs => (name, lhs, rhs)
        | _ => raise Grammar ("bad production " ^ name)) productions
      val ntNames = List.foldl (fn ((_, lhs, _), acc) => if List.exists (fn x => x = lhs) acc then acc else acc @ [lhs]) [] parsed
      val nts = Vector.fromList ntNames
      fun ntId s = case Vector.findi (fn (_, x) => x = s) nts of SOME (i, _) => i | NONE => raise Grammar ("no nonterminal " ^ s)
      fun isNt s = Vector.exists (fn x => x = s) nts
      val prods = Vector.fromList (List.map (fn (name, lhs, rhs) =>
        {name = name, lhs = ntId lhs, rhs = Vector.fromList (List.map (fn s => if isNt s then N (ntId s) else T s) rhs)}) parsed)
      val byLhs = Vector.tabulate (Vector.length nts, fn x =>
        List.rev (Vector.foldli (fn (i, p, acc) => if #lhs p = x then i :: acc else acc) [] prods))
      fun prodId s = case Vector.findi (fn (_, p) => #name p = s) prods of SOME (i, _) => i | NONE => raise Grammar ("no production " ^ s)
    in
      {prods = prods, nts = nts, byLhs = byLhs, start = ntId "start", prodId = prodId,
       ntName = fn i => Vector.sub (nts, i)}
    end

  (* ---- The chart ---- *)
  datatype cause = Scan of int                 (* the left item in set j-1 *)
                 | Comp of int * int * int     (* k, left item in set k, completed item in set j *)
  type set = {prod : int Grow.t, dot : int Grow.t, orig : int Grow.t, causes : cause list Grow.t,
              index : int IntTable.table, waiting : int list array, emptyDone : int list array,
              predicted : bool array}
  type chart = {sets : set vector, n : int}

  fun newSet nnt : set =
    {prod = Grow.new 0, dot = Grow.new 0, orig = Grow.new 0, causes = Grow.new [],
     index = IntTable.table 64, waiting = Array.array (nnt, []), emptyDone = Array.array (nnt, []),
     predicted = Array.array (nnt, false)}

  fun item (s : set, i) = (Grow.sub (#prod s, i), Grow.sub (#dot s, i), Grow.sub (#orig s, i))

  (* matches (class, position); pruned (parent, child index, child
     production, child start, child end); disabled production. *)
  fun parse (g : grammar, n : int, matches : string * int -> bool,
             pruned : int * int * int * int * int -> bool, disabled : int -> bool) : chart =
    let
      val prods = #prods g
      val nnt = Vector.length (#nts g)
      val sets = Vector.tabulate (n + 1, fn _ => newSet nnt)
      fun key (p, d, org) = (p * 16 + d) * (n + 1) + org
      fun add (j, p, d, org, cause) =
        let val s = Vector.sub (sets, j) val k = key (p, d, org) in
          case IntTable.find (#index s, k) of
            SOME i => (case cause of NONE => () | SOME c => Grow.update (#causes s, i, c :: Grow.sub (#causes s, i)))
          | NONE =>
              let val i = Grow.length (#prod s) in
                Grow.push (#prod s, p); Grow.push (#dot s, d); Grow.push (#orig s, org);
                Grow.push (#causes s, case cause of NONE => [] | SOME c => [c]);
                IntTable.insert (#index s, k, i)
              end
        end
      val () = List.app (fn q => add (0, q, 0, 0, NONE)) (Vector.sub (#byLhs g, #start g))
      fun run j =
        if j > n then () else
        let
          val s = Vector.sub (sets, j)
          fun loop i =
            if i >= Grow.length (#prod s) then () else
            let
              val (p, d, org) = item (s, i)
              val rhs = #rhs (Vector.sub (prods, p))
            in
              if d < Vector.length rhs then
                (case Vector.sub (rhs, d) of
                   N x =>
                     (Array.update (#waiting s, x, i :: Array.sub (#waiting s, x));
                      if Array.sub (#predicted s, x) then ()
                      else (Array.update (#predicted s, x, true);
                            List.app (fn q => if disabled q then () else add (j, q, 0, j, NONE)) (Vector.sub (#byLhs g, x)));
                      List.app (fn e => if pruned (p, d, Grow.sub (#prod s, e), j, j) then ()
                                        else add (j, p, d + 1, org, SOME (Comp (j, i, e))))
                               (Array.sub (#emptyDone s, x)))
                 | T cls => if j < n andalso matches (cls, j) then add (j + 1, p, d + 1, org, SOME (Scan i)) else ())
              else
                let val x = #lhs (Vector.sub (prods, p)) val so = Vector.sub (sets, org) in
                  if org = j then Array.update (#emptyDone s, x, i :: Array.sub (#emptyDone s, x)) else ();
                  List.app (fn li =>
                    let val (pl, dl, ol) = item (so, li) in
                      if pruned (pl, dl, p, org, j) then () else add (j, pl, dl + 1, ol, SOME (Comp (org, li, i)))
                    end) (Array.sub (#waiting so, x))
                end;
              loop (i + 1)
            end
        in loop 0; run (j + 1) end
      val () = run 0
    in {sets = sets, n = n} end

  fun chartStats ({sets, ...} : chart) =
    Vector.foldl (fn (s, (items, causes)) =>
      let
        val m = Grow.length (#prod s)
        fun go (i, acc) = if i >= m then acc else go (i + 1, acc + List.length (Grow.sub (#causes s, i)))
      in (items + m, go (0, causes)) end) (0, 0) sets

  (* The last set that holds an item: where a failed parse stopped. *)
  fun furthest ({sets, n} : chart) : int =
    let fun go j = if j < 0 then 0 else if Grow.length (#prod (Vector.sub (sets, j))) > 0 then j else go (j - 1)
    in go n end

  fun rootItem (g : grammar, {sets, n} : chart) : int option =
    let
      val s = Vector.sub (sets, n)
      val m = Grow.length (#prod s)
      fun go i = if i >= m then NONE
                 else let val (p, d, org) = item (s, i)
                      in if #lhs (Vector.sub (#prods g, p)) = #start g andalso org = 0
                            andalso d = Vector.length (#rhs (Vector.sub (#prods g, p))) then SOME i else go (i + 1) end
    in go 0 end

  (* ---- Counting ---- *)
  val INF = ~1
  val MANY = 1000000000
  (* Saturating at MANY without overflowing MLton's 32-bit default int. *)
  fun addC (a, b) = if a = INF orelse b = INF then INF else if a >= MANY - b then MANY else a + b
  fun mulC (a, b) = if a = 0 orelse b = 0 then 0 else if a = INF orelse b = INF then INF
                    else if a >= MANY orelse b >= MANY orelse a > MANY div b then MANY else a * b
  fun showC c = if c = INF then "inf" else if c >= MANY then "many" else Int.toString c

  type vec = (int * int) list    (* (attribute, count), attributes distinct *)
  fun vadd (v : vec, a, c) : vec =
    case v of
      [] => [(a, c)]
    | (a', c') :: rest => if a = a' then (a, addC (c, c')) :: rest else (a', c') :: vadd (rest, a, c)
  fun total (v : vec) = List.foldl (fn ((_, c), acc) => addC (c, acc)) 0 v

  datatype memo = Unknown | Busy | Done of vec
  val trace = ref false
  datatype child = NT of int * int | TT of int

  type config = {step : int -> int * int * child -> int,          (* production -> step *)
                 allow : int * int * int * int -> bool,           (* parent, child index, acc, child attr *)
                 pruned : int * int * int * int * int -> bool,
                 opClassAt : int -> int}

  fun counter (g : grammar, {sets, n} : chart, cfg : config) =
    let
      val memos = Vector.map (fn s => Array.array (Grow.length (#prod s), Unknown)) sets
      fun count (j, i) : vec =
        let val m = Vector.sub (memos, j) in
          case Array.sub (m, i) of
            Done v => v
          | Busy => (if !trace then
                       let val (p, d, org) = item (Vector.sub (sets, j), i)
                       in TextIO.output (TextIO.stdErr, "cycle at " ^ #name (Vector.sub (#prods g, p)) ^ " dot " ^ Int.toString d ^ " [" ^ Int.toString org ^ "," ^ Int.toString j ^ ")\n") end
                     else (); [(Grammar.ANY, INF)])
          | Unknown =>
              let
                val () = Array.update (m, i, Busy)
                val s = Vector.sub (sets, j)
                val (p, d, org) = item (s, i)
                val step = #step cfg p
                val v =
                  if d = 0 then [(0, 1)] else
                  List.foldl (fn (cause, acc) =>
                    case cause of
                      Scan li =>
                        let val c = TT (#opClassAt cfg (j - 1)) in
                          List.foldl (fn ((a0, cl), acc) => vadd (acc, step (d - 1, a0, c), cl)) acc (count (j - 1, li))
                        end
                    | Comp (k, li, ri) =>
                        let val q = Grow.sub (#prod s, ri) in
                          if #pruned cfg (p, d - 1, q, k, j) then acc else
                          let val lv = count (k, li) val rv = count (j, ri) in
                            List.foldl (fn ((a0, cl), acc) =>
                              List.foldl (fn ((a, cr), acc) =>
                                if #allow cfg (p, d - 1, a0, a) then vadd (acc, step (d - 1, a0, NT (q, a)), mulC (cl, cr)) else acc)
                                acc rv) acc lv
                          end
                        end) [] (List.rev (Grow.sub (#causes s, i)))
              in Array.update (m, i, Done v); v end
        end
    in count end

  (* ---- Derivations ---- *)
  datatype tree = Node of int * int * int * tree list   (* production, start, end, children *)
                | Leaf of int                            (* token position *)

  (* The n-th derivation (n = 0 or 1) of the item i of set j whose
     accumulated attribute is attr: the trees of its children so far. *)
  fun derivation (g : grammar, {sets, n = _} : chart, cfg : config, count) =
    let
      fun deriv (j, i, attr, nth) : tree list =
        let
          val s = Vector.sub (sets, j)
          val (p, d, org) = item (s, i)
          val step = #step cfg p
          exception Found of tree list
          val remaining = ref nth
          fun take (block, k) = if !remaining < block then raise Found (k ()) else remaining := !remaining - block
        in
          if d = 0 then [] else
          (List.app (fn cause =>
             case cause of
               Scan li =>
                 let val c = TT (#opClassAt cfg (j - 1)) in
                   List.app (fn (a0, cl) =>
                     if step (d - 1, a0, c) = attr then
                       take (cl, fn () => deriv (j - 1, li, a0, !remaining) @ [Leaf (j - 1)])
                     else ()) (count (j - 1, li))
                 end
             | Comp (k, li, ri) =>
                 let val q = Grow.sub (#prod s, ri) in
                   if #pruned cfg (p, d - 1, q, k, j) then () else
                   List.app (fn (a0, cl) =>
                     List.app (fn (a, cr) =>
                       if #allow cfg (p, d - 1, a0, a) andalso step (d - 1, a0, NT (q, a)) = attr then
                         take (mulC (cl, cr), fn () =>
                           let val r = !remaining
                               val cr' = if cr = INF then MANY else Int.max (cr, 1)
                           in deriv (k, li, a0, r div cr') @ [Node (q, k, j, deriv (j, ri, a, r mod cr'))] end)
                       else ()) (count (j, ri))) (count (k, li))
                 end) (List.rev (Grow.sub (#causes s, i)));
           raise Fail "derivation: index out of range")
          handle Found t => t
        end
    in deriv end

  (* The first node, in preorder, at which two derivations of the same span
     differ: (token position, production of the first, of the second, parent). *)
  fun diff (g : grammar, t1, t2) : (int * string * string * string) option =
    let
      fun name p = #name (Vector.sub (#prods g, p))
      fun go (parent, Node (p1, s1, _, c1), Node (p2, s2, _, c2)) =
            if p1 <> p2 orelse s1 <> s2 then SOME (Int.min (s1, s2), name p1, name p2, parent)
            else goList (name p1, c1, c2)
        | go (parent, Leaf a, Leaf b) = if a = b then NONE else SOME (Int.min (a, b), "token", "token", parent)
        | go (parent, Node (p1, s1, _, _), Leaf b) = SOME (Int.min (s1, b), name p1, "token", parent)
        | go (parent, Leaf a, Node (p2, s2, _, _)) = SOME (Int.min (a, s2), "token", name p2, parent)
      and goList (parent, x :: xs, y :: ys) = (case go (parent, x, y) of SOME r => SOME r | NONE => goList (parent, xs, ys))
        | goList (_, [], []) = NONE
        | goList (parent, _, _) = SOME (~1, "?", "?", parent)
    in go ("start", t1, t2) end
end
