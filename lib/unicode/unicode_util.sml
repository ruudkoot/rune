(* Internal memoization and sorting helpers for lib/unicode (not exported). *)
(* Area: Text and terminals *)
structure UnicodeUtil =
struct
  fun once (build : unit -> 'a) : unit -> 'a =
    let
      val made = ref NONE
    in
      fn () =>
        case !made of
          SOME v => v
        | NONE =>
            let
              val v = build ()
            in
              made := SOME v;
              v
            end
    end

  fun sortBy (lessEq : 'a * 'a -> bool) (xs : 'a list) : 'a list =
    let
      fun merge ([], ys, acc) = List.revAppend (acc, ys)
        | merge (xs, [], acc) = List.revAppend (acc, xs)
        | merge (x :: xs', y :: ys', acc) =
            if lessEq (x, y) then merge (xs', y :: ys', x :: acc)
            else merge (x :: xs', ys', y :: acc)
      fun sort [] = []
        | sort [x] = [x]
        | sort ys =
            let
              fun split ([], a, b) = (a, b)
                | split ([x], a, b) = (x :: a, b)
                | split (x :: y :: rest, a, b) = split (rest, x :: a, y :: b)
              val (a, b) = split (ys, [], [])
            in
              merge (sort a, sort b, [])
            end
    in
      sort xs
    end
end
