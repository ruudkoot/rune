(* Stable natural bottom-up mergesort and sorted-list utilities for lists.

   Implements: LIST_SORT *)
structure ListSort :> LIST_SORT =
struct
  fun revAppend ([], acc) = acc
    | revAppend (x :: xs, acc) = revAppend (xs, x :: acc)

  fun isSorted _ [] = true
    | isSorted _ [_] = true
    | isSorted cmp (x :: (ys as y :: _)) =
        cmp (x, y) <> GREATER andalso isSorted cmp ys

  fun merge cmp (xs, ys) =
    let
      fun go ([], bs, acc) = revAppend (acc, bs)
        | go (aList, [], acc) = revAppend (acc, aList)
        | go (aList as a :: aRest, bList as b :: bRest, acc) =
            (case cmp (a, b) of
               GREATER => go (aList, bRest, b :: acc)
             | _ => go (aRest, bList, a :: acc))
    in
      go (xs, ys, [])
    end

  fun dedupSorted cmp xs =
    let
      fun go ([], acc) = List.rev acc
        | go (x :: rest, []) = go (rest, [x])
        | go (x :: rest, acc as prev :: _) =
            (case cmp (prev, x) of
               EQUAL => go (rest, acc)
             | _ => go (rest, x :: acc))
    in
      go (xs, [])
    end

  fun mergeUnique cmp (xs, ys) =
    let
      fun push (z, []) = [z]
        | push (z, acc as prev :: _) =
            (case cmp (prev, z) of
               EQUAL => acc
             | _ => z :: acc)
      fun drain ([], acc) = List.rev acc
        | drain (z :: zs, acc) = drain (zs, push (z, acc))
      fun go ([], bs, acc) = drain (bs, acc)
        | go (aList, [], acc) = drain (aList, acc)
        | go (aList as a :: aRest, bList as b :: bRest, acc) =
            (case cmp (a, b) of
               LESS => go (aRest, bList, push (a, acc))
             | EQUAL => go (aRest, bRest, push (a, acc))
             | GREATER => go (aList, bRest, push (b, acc)))
    in
      go (xs, ys, [])
    end

  (* Split input into maximal ascending (non-decreasing) and strictly descending
     natural runs, reversing only strictly descending runs to preserve stability. *)
  fun naturalRuns cmp xs =
    let
      fun asc (prev, x :: rest, acc) =
            (case cmp (prev, x) of
               GREATER => (List.rev acc, x :: rest)
             | _ => asc (x, rest, x :: acc))
        | asc (_, [], acc) = (List.rev acc, [])

      fun desc (prev, x :: rest, acc) =
            (case cmp (prev, x) of
               GREATER => desc (x, rest, x :: acc)
             | _ => (acc, x :: rest))
        | desc (_, [], acc) = (acc, [])

      fun split ([], acc) = List.rev acc
        | split ([x], acc) = List.rev ([x] :: acc)
        | split (a :: b :: rest, acc) =
            (case cmp (a, b) of
               GREATER =>
                 let
                   val (run, rem) = desc (b, rest, [b, a])
                 in
                   split (rem, run :: acc)
                 end
             | _ =>
                 let
                   val (run, rem) = asc (b, rest, [b, a])
                 in
                   split (rem, run :: acc)
                 end)
    in
      split (xs, [])
    end

  fun mergeAll mergeFn runs =
    let
      fun pass ([], acc) = List.rev acc
        | pass ([r], acc) = List.rev (r :: acc)
        | pass (r1 :: r2 :: rest, acc) = pass (rest, mergeFn (r1, r2) :: acc)
      fun loop [] = []
        | loop [r] = r
        | loop rs = loop (pass (rs, []))
    in
      loop runs
    end

  fun sort cmp xs =
    case xs of
      [] => []
    | [_] => xs
    | [a, b] => (case cmp (a, b) of GREATER => [b, a] | _ => xs)
    | _ => mergeAll (merge cmp) (naturalRuns cmp xs)

  fun sortUnique cmp xs =
    case xs of
      [] => []
    | [_] => xs
    | [a, b] =>
        (case cmp (a, b) of
           LESS => xs
         | EQUAL => [a]
         | GREATER => [b, a])
    | _ =>
        (case naturalRuns cmp xs of
           [] => []
         | [r] => dedupSorted cmp r
         | rs => mergeAll (mergeUnique cmp) rs)
end
