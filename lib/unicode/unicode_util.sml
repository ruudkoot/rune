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

  (* Stable, tail-recursive bottom-up natural merge sort: O(n log n) worst-case,
     O(n) on already-sorted input, O(1) call stack. *)
  fun sortBy (lessEq : 'a * 'a -> bool) (xs : 'a list) : 'a list =
    let
      fun merge ([], ys, acc) = List.revAppend (acc, ys)
        | merge (xs, [], acc) = List.revAppend (acc, xs)
        | merge (x :: xs', y :: ys', acc) =
            if lessEq (x, y) then merge (xs', y :: ys', x :: acc)
            else merge (x :: xs', ys', y :: acc)

      fun takeAsc (prev, [], cur, runs) = List.rev (List.rev cur :: runs)
        | takeAsc (prev, x :: rest, cur, runs) =
            if lessEq (prev, x) then takeAsc (x, rest, x :: cur, runs)
            else takeAsc (x, rest, [x], List.rev cur :: runs)

      fun mergePass ([], acc) = List.rev acc
        | mergePass ([r], acc) = List.rev (r :: acc)
        | mergePass (r1 :: r2 :: rest, acc) =
            mergePass (rest, merge (r1, r2, []) :: acc)

      fun loop [] = []
        | loop [r] = r
        | loop rs = loop (mergePass (rs, []))
    in
      case xs of
        [] => []
      | [_] => xs
      | x :: rest => loop (takeAsc (x, rest, [x], []))
    end
end
