(* IpSet: a set as the vector of its fewest prefixes, in order.

   Implements: IP_SET *)
structure IpSet :> IP_SET =
struct
  datatype t = S of IpPrefix.t vector

  fun ofList ps = S (Vector.fromList ps)
  fun toPrefixes (S v) = Vector.foldr op :: [] v

  val empty = S (Vector.fromList [])

  fun fromPrefixes ps = ofList (IpPrefix.aggregate ps)

  fun isEmpty (S v) = Vector.length v = 0

  fun member (S v, a) =
    let
      (* the last prefix whose network is not after `a`, in [lo, hi) *)
      fun search (lo, hi) =
        if hi - lo <= 1 then lo
        else
          let val mid = lo + (hi - lo) div 2
          in
            if IpAddr.compare (IpPrefix.network (Vector.sub (v, mid)), a) = GREATER then search (lo, mid)
            else search (mid, hi)
          end
      val n = Vector.length v
    in n > 0 andalso IpPrefix.contains (Vector.sub (v, search (0, n)), a) end

  fun size (S v) = Vector.foldl (fn (p, n) => IntInf.+ (n, IpPrefix.size p)) (IntInf.fromInt 0) v

  (* whether `p`, which shares no address with `q`, comes before it *)
  fun precedes (p, q) = IpAddr.compare (IpPrefix.network p, IpPrefix.network q) = LESS

  fun union (s, t) =
    if isEmpty s then t
    else if isEmpty t then s
    else
      let
        fun merge ([], ys, acc) = List.revAppend (acc, ys)
          | merge (xs, [], acc) = List.revAppend (acc, xs)
          | merge (xs as x :: xs', ys as y :: ys', acc) =
              case IpPrefix.compare (x, y) of
                GREATER => merge (xs, ys', y :: acc)
              | _ => merge (xs', ys, x :: acc)
        fun outer ([], acc) = List.rev acc
          | outer (p :: rest, acc as q :: _) = outer (rest, if IpPrefix.subsumes (q, p) then acc else p :: acc)
          | outer (p :: rest, []) = outer (rest, [p])
        fun halves (q, p) =
          IpPrefix.length q = IpPrefix.length p
          andalso IpPrefix.version q = IpPrefix.version p
          andalso (case Option.mapPartial IpPrefix.split (IpPrefix.supernet q) of
                     SOME (lo, hi) => lo = q andalso hi = p
                   | NONE => false)
        fun push (p, q :: stack) =
              if halves (q, p) then push (valOf (IpPrefix.supernet q), stack) else p :: q :: stack
          | push (p, []) = [p]
      in ofList (List.rev (List.foldl push [] (outer (merge (toPrefixes s, toPrefixes t, []), [])))) end

  fun intersection (s, t) =
    if isEmpty s orelse isEmpty t then empty
    else
      let
        fun go ([], _, acc) = List.rev acc
          | go (_, [], acc) = List.rev acc
          | go (ps as p :: ps', qs as q :: qs', acc) =
              if IpPrefix.subsumes (p, q) then go (ps, qs', q :: acc)
              else if IpPrefix.subsumes (q, p) then go (ps', qs, p :: acc)
              else if precedes (p, q) then go (ps', qs, acc)
              else go (ps, qs', acc)
      in ofList (go (toPrefixes s, toPrefixes t, [])) end

  fun difference (s, t) =
    if isEmpty s orelse isEmpty t then s
    else
      let
        (* Subtract every prefix in `qs` inside `p` from `[cur, hi]`, emitting
           each remaining gap directly via `IpPrefix.fromRange`. *)
        fun subtract (p, hi, cur, qs, acc) =
          case qs of
            q :: qs' =>
              if IpPrefix.subsumes (p, q) then
                let
                  val ql = IpPrefix.first q
                  val qr = IpPrefix.last q
                  val acc =
                    if IpAddr.compare (cur, ql) = LESS then
                      List.revAppend (IpPrefix.fromRange (cur, valOf (IpAddr.pred ql)), acc)
                    else acc
                in
                  if qr = hi then (qs', acc)
                  else subtract (p, hi, valOf (IpAddr.succ qr), qs', acc)
                end
              else (qs, List.revAppend (IpPrefix.fromRange (cur, hi), acc))
          | [] => ([], List.revAppend (IpPrefix.fromRange (cur, hi), acc))

        fun go ([], _, acc) = List.rev acc
          | go (ps, [], acc) = List.revAppend (acc, ps)
          | go (ps as p :: ps', qs as q :: qs', acc) =
              if IpPrefix.subsumes (q, p) then go (ps', qs, acc)
              else if IpPrefix.subsumes (p, q) then
                let val (rest, acc') = subtract (p, IpPrefix.last p, IpPrefix.first p, qs, acc)
                in go (ps', rest, acc') end
              else if precedes (p, q) then go (ps', qs, p :: acc)
              else go (ps, qs', acc)
      in ofList (go (toPrefixes s, toPrefixes t, [])) end
end
