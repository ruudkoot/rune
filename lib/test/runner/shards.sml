(* The shards of a run: units of tests joined by waiting, placed the
   costliest first on the least loaded shard. *)
structure Shards :> SHARDS =
struct
  fun parse text =
    let
      fun bad () = raise Fail ("a shard is I/N with 1 <= I <= N, not " ^ text)
      fun number s = if s <> "" andalso List.all Char.isDigit (String.explode s) then Int.fromString s else NONE
    in
      case String.fields (fn c => c = #"/") text of
        [i, n] => (case (number i, number n) of
                     (SOME i, SOME n) => if 1 <= i andalso i <= n then {index = i, count = n} else bad ()
                   | _ => bad ())
      | _ => bad ()
    end
    handle Overflow => raise Fail ("a shard is I/N with 1 <= I <= N, not " ^ text)

  fun cleanUnitCost (c : real) : real =
    if Real.isFinite c andalso c > 0.01 then c else 0.01

  fun split {count, cost, after} (tests : {path : string, meta : Test.meta, leaf : 'a} list) =
    if count < 1 then raise Fail ("shard count must be at least 1, not " ^ Int.toString count)
    else
      let
        val tv = Vector.fromList tests
        val n = Vector.length tv
        val index = Vector.foldli (fn (i, {path, ...} : {path : string, meta : Test.meta, leaf : 'a}, m) =>
                                     StringMap.insert (m, path, i))
                                  StringMap.empty tv
        val always = Vector.map (fn {meta, ...} => List.exists (fn t => t = "always") (#tags meta)) tv
        (* the units: sets joined by waiting, each named by its first test *)
        val parent = Array.tabulate (n, fn i => i)
        fun find i =
          let
            fun root x =
              let val p = Array.sub (parent, x)
              in if p = x then x else root p end
            val r = root i
            fun compress x =
              let val p = Array.sub (parent, x)
              in if p = r then () else (Array.update (parent, x, r); compress p) end
          in compress i; r end
        fun join (a, b) =
          let val (ra, rb) = (find a, find b)
          in if ra < rb then Array.update (parent, rb, ra) else if rb < ra then Array.update (parent, ra, rb) else () end
        val () = Vector.appi (fn (i, {leaf, ...}) =>
                                if Vector.sub (always, i) then ()
                                else List.app (fn p => case StringMap.find (index, p) of
                                                         SOME j => if Vector.sub (always, j) then () else join (i, j)
                                                       | NONE => ())
                                              (after leaf))
                             tv
        (* each test at least 0.01 s, the start of its process, so that
           tests of no known cost spread over the shards too *)
        val unitCost = Array.array (n, 0.0)
        val () = Vector.appi (fn (i, {path, ...}) =>
                                if Vector.sub (always, i) then ()
                                else let val r = find i
                                     in Array.update (unitCost, r, Array.sub (unitCost, r) + cleanUnitCost (cost path)) end)
                             tv
        val units = List.filter (fn i => not (Vector.sub (always, i)) andalso find i = i) (List.tabulate (n, fn i => i))
        val units = ListSort.sort (fn (a, b) =>
                                     let val ca = Array.sub (unitCost, a) and cb = Array.sub (unitCost, b)
                                     in if cb < ca then LESS else if ca < cb then GREATER else Int.compare (a, b) end)
                                  units
        fun cmpShard ((l1 : real, s1 : int), (l2 : real, s2 : int)) =
          if l1 < l2 then LESS else if l2 < l1 then GREATER else Int.compare (s1, s2)
        val pq : (real * int) PriorityQueue.t = PriorityQueue.new cmpShard
        val () =
          let fun init s = if s >= count then () else (PriorityQueue.push (pq, (0.0, s)); init (s + 1))
          in init 0 end
        val shardOf = Array.array (n, 0)
        val () = List.app (fn u =>
                             case PriorityQueue.peek pq of
                               NONE => ()
                             | SOME (l, s) =>
                                 (Array.update (shardOf, u, s);
                                  ignore (PriorityQueue.replaceTop (pq, (l + Array.sub (unitCost, u), s)))))
                          units
        val buckets = Array.array (count, [] : {path : string, meta : Test.meta, leaf : 'a} list)
        val () = Vector.appi (fn (i, t) =>
                                if Vector.sub (always, i) then
                                  let fun pushAll s =
                                        if s >= count then ()
                                        else (Array.update (buckets, s, t :: Array.sub (buckets, s)); pushAll (s + 1))
                                  in pushAll 0 end
                                else
                                  let val s = Array.sub (shardOf, find i)
                                  in Array.update (buckets, s, t :: Array.sub (buckets, s)) end)
                             tv
      in
        List.tabulate (count, fn s => rev (Array.sub (buckets, s)))
      end
end
