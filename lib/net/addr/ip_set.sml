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

  fun union (s, t) = fromPrefixes (toPrefixes s @ toPrefixes t)

  (* whether `p`, which shares no address with `q`, comes before it *)
  fun precedes (p, q) = IpAddr.compare (IpPrefix.network p, IpPrefix.network q) = LESS

  fun intersection (s, t) =
    let
      fun go ([], _, acc) = acc
        | go (_, [], acc) = acc
        | go (ps as p :: ps', qs as q :: qs', acc) =
            if IpPrefix.subsumes (p, q) then go (ps, qs', q :: acc)
            else if IpPrefix.subsumes (q, p) then go (ps', qs, p :: acc)
            else if precedes (p, q) then go (ps', qs, acc)
            else go (ps, qs', acc)
    in fromPrefixes (go (toPrefixes s, toPrefixes t, [])) end

  (* the addresses of `p` but for those of `qs`, prefixes inside `p` *)
  fun minus (p, []) = [p]
    | minus (p, qs) =
        if List.exists (fn q => IpPrefix.subsumes (q, p)) qs then []
        else
          case IpPrefix.split p of
            NONE => [p]
          | SOME (lo, hi) =>
              minus (lo, List.filter (fn q => IpPrefix.subsumes (lo, q)) qs)
              @ minus (hi, List.filter (fn q => IpPrefix.subsumes (hi, q)) qs)

  fun difference (s, t) =
    let
      fun go ([], _, acc) = List.rev acc
        | go (ps, [], acc) = List.revAppend (acc, ps)
        | go (ps as p :: ps', qs as q :: qs', acc) =
            if IpPrefix.subsumes (q, p) then go (ps', qs, acc)
            else if IpPrefix.subsumes (p, q) then
              let
                fun inside (r :: rs, taken) = if IpPrefix.subsumes (p, r) then inside (rs, r :: taken) else (List.rev taken, r :: rs)
                  | inside ([], taken) = (List.rev taken, [])
                val (taken, rest) = inside (qs, [])
              in go (ps', rest, List.revAppend (minus (p, taken), acc)) end
            else if precedes (p, q) then go (ps', qs, p :: acc)
            else go (ps, qs', acc)
    in fromPrefixes (go (toPrefixes s, toPrefixes t, [])) end
end
