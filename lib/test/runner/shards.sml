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

  fun split {count, cost, after} (tests : {path : string, meta : Test.meta, leaf : 'a} list) =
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
        let val p = Array.sub (parent, i)
        in if p = i then i else let val r = find p in Array.update (parent, i, r); r end end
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
                                   in Array.update (unitCost, r, Array.sub (unitCost, r) + Real.max (cost path, 0.01)) end)
                           tv
      val units = List.filter (fn i => not (Vector.sub (always, i)) andalso find i = i) (List.tabulate (n, fn i => i))
      val units = ListSort.sort (fn (a, b) =>
                                   case Real.compare (Array.sub (unitCost, b), Array.sub (unitCost, a)) of
                                     EQUAL => Int.compare (a, b)
                                   | other => other)
                                units
      val load = Array.array (Int.max (count, 1), 0.0)
      val shardOf = Array.array (n, 0)
      fun least () =
        Array.foldli (fn (s, l, best) => if l < Array.sub (load, best) then s else best) 0 load
      val () = List.app (fn u =>
                           let val s = least ()
                           in Array.update (shardOf, u, s); Array.update (load, s, Array.sub (load, s) + Array.sub (unitCost, u)) end)
                        units
      fun inShard s i = Vector.sub (always, i) orelse Array.sub (shardOf, find i) = s
    in
      List.tabulate (count, fn s => List.rev (Vector.foldli (fn (i, t, acc) => if inShard s i then t :: acc else acc) [] tv))
    end
end
