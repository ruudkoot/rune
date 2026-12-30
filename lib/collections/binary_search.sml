(* Index-based and sequence binary search over sorted ranges, vectors, and arrays.

   Implements: BINARY_SEARCH *)
structure BinarySearch :> BINARY_SEARCH =
struct
  fun midpoint (l : int, r : int) : int =
    if l < 0 andalso r >= 0 then (l + r) div 2
    else l + (r - l) div 2

  fun partitionPoint pred (lo, hi) =
    if lo >= hi then
      lo
    else
      let
        fun go (l, r) =
          if l >= r then l
          else
            let
              val mid = midpoint (l, r)
            in
              if pred mid then go (mid + 1, r) else go (l, mid)
            end
      in
        go (lo, hi)
      end

  fun lowerBound cmp (v, key) =
    let
      fun go (l, r) =
        if l >= r then l
        else
          let
            val mid = l + (r - l) div 2
          in
            if cmp (Vector.sub (v, mid), key) = LESS then go (mid + 1, r) else go (l, mid)
          end
    in
      go (0, Vector.length v)
    end

  fun upperBound cmp (v, key) =
    let
      fun go (l, r) =
        if l >= r then l
        else
          let
            val mid = l + (r - l) div 2
          in
            if cmp (Vector.sub (v, mid), key) <> GREATER then go (mid + 1, r) else go (l, mid)
          end
    in
      go (0, Vector.length v)
    end

  fun find cmp (v, key) =
    let
      fun go (l, r) =
        if l >= r then NONE
        else
          let
            val mid = l + (r - l) div 2
          in
            case cmp (Vector.sub (v, mid), key) of
              LESS => go (mid + 1, r)
            | GREATER => go (l, mid)
            | EQUAL => SOME mid
          end
    in
      go (0, Vector.length v)
    end

  fun lowerBoundArray cmp (a, key) =
    let
      fun go (l, r) =
        if l >= r then l
        else
          let
            val mid = l + (r - l) div 2
          in
            if cmp (Array.sub (a, mid), key) = LESS then go (mid + 1, r) else go (l, mid)
          end
    in
      go (0, Array.length a)
    end

  fun upperBoundArray cmp (a, key) =
    let
      fun go (l, r) =
        if l >= r then l
        else
          let
            val mid = l + (r - l) div 2
          in
            if cmp (Array.sub (a, mid), key) <> GREATER then go (mid + 1, r) else go (l, mid)
          end
    in
      go (0, Array.length a)
    end

  fun findArray cmp (a, key) =
    let
      fun go (l, r) =
        if l >= r then NONE
        else
          let
            val mid = l + (r - l) div 2
          in
            case cmp (Array.sub (a, mid), key) of
              LESS => go (mid + 1, r)
            | GREATER => go (l, mid)
            | EQUAL => SOME mid
          end
    in
      go (0, Array.length a)
    end
end
