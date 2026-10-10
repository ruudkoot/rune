(* earley.sml -- the Earley parser of the reference parser (runespec M6,
   docs/plans/specification.md D5), moved from the experiment of M1
   (tools/spec-parse, whose REPORT.md's numbers are in spec/notes/M6-parser.md)
   and made grammar-neutral: the grammar is data that specgrammar.sml builds
   from the loaded specification, and the filters the `parsing` section
   declares reach it as two predicates (`pruned`, applied while the chart is
   built and again while counting, and `allow`, over the attributes of a
   derivation) and one function (`step`, the attribute of a derivation,
   computed left to right over its children).

   The chart records, for every item (production, dot, origin) of every set,
   the causes that created it (a scan, or a completion from a left item and a
   completed right item); the number of derivations is a dynamic programme
   over the items, memoised per item, saturating at MANY and reporting a
   cycle (an item that depends on itself) as INF.  The derivation extracted
   is the n-th in the order of the causes; `diff` names the first node at
   which two derivations differ, which is what the oracle reports when a
   program has more than one tree after every filter. *)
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
  datatype sym = T of string | N of string
  datatype csym = CT of string | CN of int      (* a compiled symbol: a terminal class, a nonterminal by id *)
  type prod = {name : string, lhs : int, rhs : csym vector}
  type grammar = {prods : prod vector, nts : string vector, byLhs : int list vector,
                  start : int, ntName : int -> string, ntId : string -> int}

  exception Grammar of string

  (* productions as (name, left-hand side, right-hand side); the symbols that are the left-hand side of some
     production are the nonterminals, every other symbol is a terminal class *)
  fun compile (productions : (string * string * sym list) list, start : string) : grammar =
    let
      val ntNames = List.foldl (fn ((_, lhs, _), acc) => if List.exists (fn x => x = lhs) acc then acc else acc @ [lhs]) [] productions
      val nts = Vector.fromList ntNames
      val ntTable : int StringMap.map = Vector.foldli (fn (i, s, m) => StringMap.insert (m, s, i)) StringMap.empty nts
      fun ntId s = case StringMap.find (ntTable, s) of SOME i => i | NONE => raise Grammar ("no nonterminal " ^ s)
      fun isNt s = isSome (StringMap.find (ntTable, s))
      val prods = Vector.fromList (List.map (fn (name, lhs, rhs) =>
        {name = name, lhs = ntId lhs, rhs = Vector.fromList (List.map (fn N s => if isNt s then CN (ntId s) else CT s | T s => CT s) rhs)}) productions)
      val byLhs = Vector.tabulate (Vector.length nts, fn x =>
        List.rev (Vector.foldli (fn (i, p, acc) => if #lhs p = x then i :: acc else acc) [] prods))
    in
      {prods = prods, nts = nts, byLhs = byLhs, start = ntId start, ntName = fn i => Vector.sub (nts, i), ntId = ntId}
    end

  (* ---- The chart ---- *)
  datatype cause = Scan of int                 (* the left item in set j-1 *)
                 | Comp of int * int * int     (* k, left item in set k, completed item in set j *)
  type set = {prod : int Grow.t, dot : int Grow.t, orig : int Grow.t, causes : cause list Grow.t,
              index : int IntTable.table, waiting : int list array, emptyDone : int list array,
              predicted : bool array,
              complete : int IntTable.table}     (* (production, origin) -> an item of this set that completed it *)
  type chart = {sets : set vector, n : int}

  fun newSet nnt : set =
    {prod = Grow.new 0, dot = Grow.new 0, orig = Grow.new 0, causes = Grow.new [],
     index = IntTable.table 64, waiting = Array.array (nnt, []), emptyDone = Array.array (nnt, []),
     predicted = Array.array (nnt, false), complete = IntTable.table 16}

  fun item (s : set, i) = (Grow.sub (#prod s, i), Grow.sub (#dot s, i), Grow.sub (#orig s, i))

  (* matches (class, position); pruned (parent, child index, child production, child start, child end);
     disabled production. *)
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
                IntTable.insert (#index s, k, i);
                if d = Vector.length (#rhs (Vector.sub (prods, p))) then IntTable.insert (#complete s, p * (n + 1) + org, i) else ()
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
                   CN x =>
                     (Array.update (#waiting s, x, i :: Array.sub (#waiting s, x));
                      if Array.sub (#predicted s, x) then ()
                      else (Array.update (#predicted s, x, true);
                            List.app (fn q => if disabled q then () else add (j, q, 0, j, NONE)) (Vector.sub (#byLhs g, x)));
                      List.app (fn e => if pruned (p, d, Grow.sub (#prod s, e), j, j) then ()
                                        else add (j, p, d + 1, org, SOME (Comp (j, i, e))))
                               (Array.sub (#emptyDone s, x)))
                 | CT cls => if j < n andalso matches (cls, j) then add (j + 1, p, d + 1, org, SOME (Scan i)) else ())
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

  (* whether a completed item of production p over [k, j) is in the chart *)
  fun completed ({sets, n} : chart, p, k, j) : bool =
    isSome (IntTable.find (#complete (Vector.sub (sets, j)), p * (n + 1) + k))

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
  val ANY = ~1   (* the attribute of an infinite family of derivations *)
  (* Saturating at MANY without overflowing a 32-bit int. *)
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
  datatype child = NT of int * int | TT      (* a nonterminal child (production, attribute); a terminal *)

  type config = {step : int -> int * int * child -> int,          (* production -> (child index, accumulated attribute, child) -> attribute *)
                 allow : int * int * int -> bool,                 (* parent, child index, child attribute *)
                 pruned : int * int * int * int * int -> bool}    (* parent, child index, child production, child start, child end *)

  fun counter (g : grammar, {sets, n} : chart, cfg : config) =
    let
      val memos = Vector.map (fn s => Array.array (Grow.length (#prod s), Unknown)) sets
      fun count (j, i) : vec =
        let val m = Vector.sub (memos, j) in
          case Array.sub (m, i) of
            Done v => v
          | Busy => [(ANY, INF)]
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
                        List.foldl (fn ((a0, cl), acc) => vadd (acc, step (d - 1, a0, TT), cl)) acc (count (j - 1, li))
                    | Comp (k, li, ri) =>
                        let val q = Grow.sub (#prod s, ri) in
                          if #pruned cfg (p, d - 1, q, k, j) then acc else
                          let val lv = count (k, li) val rv = count (j, ri) in
                            List.foldl (fn ((a0, cl), acc) =>
                              List.foldl (fn ((a, cr), acc) =>
                                if a = ANY orelse #allow cfg (p, d - 1, a) then vadd (acc, step (d - 1, a0, NT (q, a)), mulC (cl, cr)) else acc)
                                acc rv) acc lv
                          end
                        end) [] (List.rev (Grow.sub (#causes s, i)))
              in Array.update (m, i, Done v); v end
        end
    in count end

  (* ---- Derivations ---- *)
  datatype tree = Node of int * int * int * tree list   (* production, start, end, children *)
                | Leaf of int                            (* token position *)

  (* The n-th derivation of the item i of set j whose accumulated attribute is attr: the trees of its children. *)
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
                 List.app (fn (a0, cl) =>
                   if step (d - 1, a0, TT) = attr then
                     take (cl, fn () => deriv (j - 1, li, a0, !remaining) @ [Leaf (j - 1)])
                   else ()) (count (j - 1, li))
             | Comp (k, li, ri) =>
                 let val q = Grow.sub (#prod s, ri) in
                   if #pruned cfg (p, d - 1, q, k, j) then () else
                   List.app (fn (a0, cl) =>
                     List.app (fn (a, cr) =>
                       if (a = ANY orelse #allow cfg (p, d - 1, a)) andalso step (d - 1, a0, NT (q, a)) = attr then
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

  (* the n-th derivation (0 or 1) of a whole parse, given the root item's vector of attributes and counts *)
  fun nthTree (g : grammar, chart : chart, cfg : config, count, root : int, vec : vec, nth : int) : tree option =
    let
      val n = #n chart
      val deriv = derivation (g, chart, cfg, count)
      fun pick ([], _) = NONE
        | pick ((a, c) :: rest, k) = if k < c orelse c = INF then SOME (a, k) else pick (rest, k - c)
    in
      case pick (vec, nth) of
        NONE => NONE
      | SOME (a, k) => let val (p, _, _) = item (Vector.sub (#sets chart, n), root) in SOME (Node (p, 0, n, deriv (n, root, a, k))) end
    end

  (* The first node, in preorder, at which two derivations differ: (token position, production of the first, of the
     second, parent production). *)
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
