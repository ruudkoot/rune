(* Ranking with tie-breaking, sort-order index vectors, and permutation utilities.

   Implements: RANK *)
structure Rank :> RANK =
struct
  datatype tie_method =
      Average
    | Min
    | Max
    | Dense
    | Ordinal

  fun checkNoNan (v : real vector) : unit =
    let
      val n = Vector.length v
      fun go i =
        if i >= n then ()
        else if Real.isNan (Vector.sub (v, i)) then raise Domain
        else go (i + 1)
    in
      go 0
    end

  fun orderBy cmp v =
    let
      val n = Vector.length v
    in
      if n = 0 then
        Vector.fromList []
      else if n = 1 orelse VectorSort.isSorted cmp v then
        Vector.tabulate (n, fn i => i)
      else
        let
          val idx = Array.tabulate (n, fn i => i)
          fun cmpIdx (i, j) = cmp (Vector.sub (v, i), Vector.sub (v, j))
        in
          ArraySort.sort cmpIdx idx;
          Array.vector idx
        end
    end

  fun orderReal v =
    (checkNoNan v;
     orderBy Real.compare v)

  fun rankBy tie cmp v =
    let
      val n = Vector.length v
    in
      if n = 0 then
        Vector.fromList []
      else
        let
          val perm = orderBy cmp v
          val out = Array.array (n, 0.0)
          fun rankGroups groupVal =
            let
              fun fill (k, stop, r) =
                if k >= stop then ()
                else
                  (Array.update (out, Vector.sub (perm, k), r);
                   fill (k + 1, stop, r))
              fun go (start, denseRank) =
                if start >= n then ()
                else
                  let
                    val anchor = Vector.sub (v, Vector.sub (perm, start))
                    fun findStop k =
                      if k < n andalso cmp (anchor, Vector.sub (v, Vector.sub (perm, k))) = EQUAL then
                        findStop (k + 1)
                      else
                        k
                    val stop = findStop (start + 1)
                    val r = groupVal (start, stop, denseRank)
                  in
                    fill (start, stop, r);
                    go (stop, denseRank + 1)
                  end
            in
              go (0, 1);
              Array.vector out
            end
        in
          case tie of
            Ordinal =>
              let
                fun go k =
                  if k >= n then ()
                  else
                    (Array.update (out, Vector.sub (perm, k), Real.fromInt (k + 1));
                     go (k + 1))
              in
                go 0;
                Array.vector out
              end
          | Average =>
              rankGroups (fn (start, stop, _) =>
                0.5 * (Real.fromInt (start + 1) + Real.fromInt stop))
          | Min =>
              rankGroups (fn (start, _, _) => Real.fromInt (start + 1))
          | Max =>
              rankGroups (fn (_, stop, _) => Real.fromInt stop)
          | Dense =>
              rankGroups (fn (_, _, denseRank) => Real.fromInt denseRank)
        end
    end

  fun rankReal tie v =
    (checkNoNan v;
     rankBy tie Real.compare v)

  fun isValidPerm p =
    let
      val n = Vector.length p
      val seen = Array.array (n, false)
      fun go i =
        if i >= n then true
        else
          let
            val x = Vector.sub (p, i)
          in
            if x < 0 orelse x >= n orelse Array.sub (seen, x) then
              false
            else
              (Array.update (seen, x, true); go (i + 1))
          end
    in
      go 0
    end

  fun invertPerm p =
    let
      val n = Vector.length p
      val inv = Array.array (n, ~1)
      fun go i =
        if i >= n then ()
        else
          let
            val x = Vector.sub (p, i)
          in
            if x < 0 orelse x >= n orelse Array.sub (inv, x) <> ~1 then
              raise Domain
            else
              (Array.update (inv, x, i); go (i + 1))
          end
    in
      go 0;
      Array.vector inv
    end

  fun applyPerm (p, v) =
    let
      val n = Vector.length v
    in
      if Vector.length p <> n orelse not (isValidPerm p) then
        raise Domain
      else
        Vector.tabulate (n, fn i => Vector.sub (v, Vector.sub (p, i)))
    end

  fun applyPermInPlace (p, a) =
    let
      val n = Array.length a
      val () = if Vector.length p <> n then raise Domain else ()
      val pending = Array.array (n, false)
      fun validate i =
        if i >= n then ()
        else
          let
            val x = Vector.sub (p, i)
          in
            if x < 0 orelse x >= n orelse Array.sub (pending, x) then
              raise Domain
            else
              (Array.update (pending, x, true); validate (i + 1))
          end
      val () = validate 0
      fun follow (start, saved, curr) =
        let
          val () = Array.update (pending, curr, false)
          val next = Vector.sub (p, curr)
        in
          if next = start then
            Array.update (a, curr, saved)
          else
            (Array.update (a, curr, Array.sub (a, next));
             follow (start, saved, next))
        end
      fun outer i =
        if i >= n then ()
        else
          (if Array.sub (pending, i) then
             if Vector.sub (p, i) = i then
               Array.update (pending, i, false)
             else
               follow (i, Array.sub (a, i), i)
           else ();
           outer (i + 1))
    in
      outer 0
    end
end
