(* Fork and join: a map and a reduce over a tree of SIZE leaves, a task for a
   subtree of more than GRAIN. The tree is a document whose leaves hold word
   numbers; the map looks every word up in a vector of weights and in a search
   tree of word classes, and the reduce merges small histograms, fresh lists,
   upwards. Tasks share the document and the two tables, which all read and
   none writes, and a child's histogram is read by its parent. *)
structure Program =
struct
  datatype document = Leaf of int | Node of int * document * document   (* the leaves below; left; right *)
  datatype 'a tree = Empty | Tree of 'a tree * int * 'a * 'a tree

  val words = 997
  val classes = 8

  fun run (fibers, grain, size) =
    let
      val () = Task.limit fibers
      val weights = Vector.tabulate (words, fn i => (i * 37 + 11) mod 101)
      fun classify (lo, hi) =
        if lo >= hi then Empty
        else
          let val m = (lo + hi) div 2
          in Tree (classify (lo, m), m, (m * 7 + m div 3) mod classes, classify (m + 1, hi)) end
      val classOf = classify (0, words)
      fun lookup (Empty, _) = 0
        | lookup (Tree (l, k', v, r), k) = if k < k' then lookup (l, k) else if k > k' then lookup (r, k) else v
      val seed = ref (0w99 : Word32.word)
      fun build n =
        if n <= 1 then (seed := Concurrent.next (!seed); Leaf (Concurrent.high (!seed, 0w16) mod words))
        else let val l = n div 2 val left = build l in Node (n, left, build (n - l)) end
      val document = build size
      (* a histogram: pairs of a class and a weight, by class *)
      fun merge ([], h) = h
        | merge (h, []) = h
        | merge (h1 as (c1, w1) :: r1, h2 as (c2, w2) :: r2) =
            if c1 = c2 then (c1, w1 + w2) :: merge (r1, r2)
            else if c1 < c2 then (c1, w1) :: merge (r1, h2)
            else (c2, w2) :: merge (h1, r2)
      fun here (Leaf w) = [(lookup (classOf, w), Vector.sub (weights, w))]
        | here (Node (_, l, r)) = let val a = here l in merge (a, here r) end
      fun tasks (d as Leaf _) = here d
        | tasks (d as Node (n, l, r)) =
            if n <= grain then here d else merge (Task.par (fn () => tasks l, fn () => tasks r))
    in
      "mapreduce " ^ Int.toString size ^ ":"
      ^ String.concat (List.map (fn (c, w) => " " ^ Int.toString c ^ "=" ^ Int.toString w) (tasks document))
    end
end
