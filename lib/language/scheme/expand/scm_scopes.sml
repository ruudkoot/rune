(* Implements: SCM_SCOPES *)
structure ScmScopes :> SCM_SCOPES =
struct
  type scope = int
  type t = int vector
  type gen = int ref

  fun newGen (start : scope) : gen = ref start

  fun fresh (g : gen) : scope =
    let
      val s = !g
      val () = g := s + 1
    in
      s
    end

  fun peekNext (g : gen) : scope = !g

  val empty : t = Vector.fromList []

  fun singleton (s : scope) : t = Vector.fromList [s]

  fun size (v : t) : int = Vector.length v

  fun toList (v : t) : scope list =
    Vector.foldr op:: [] v

  fun toVector (v : t) : scope vector = v

  (* Binary search returning `(found, insertIdx)`. *)
  fun bsearch (v : t, s : scope) : bool * int =
    let
      val idx = BinarySearch.lowerBound Int.compare (v, s)
      val found = idx < Vector.length v andalso Vector.sub (v, idx) = s
    in
      (found, idx)
    end

  fun member (v : t, s : scope) : bool = #1 (bsearch (v, s))

  fun insertAt (v : t, idx : int, s : scope) : t =
    let
      val n = Vector.length v
    in
      Vector.tabulate (n + 1, fn i =>
        if i < idx then Vector.sub (v, i)
        else if i = idx then s
        else Vector.sub (v, i - 1))
    end

  fun deleteAt (v : t, idx : int) : t =
    let
      val n = Vector.length v
    in
      Vector.tabulate (n - 1, fn i =>
        if i < idx then Vector.sub (v, i)
        else Vector.sub (v, i + 1))
    end

  fun add (v : t, s : scope) : t =
    case bsearch (v, s) of
      (true, _) => v
    | (false, idx) => insertAt (v, idx, s)

  fun remove (v : t, s : scope) : t =
    case bsearch (v, s) of
      (false, _) => v
    | (true, idx) => deleteAt (v, idx)

  fun flip (v : t, s : scope) : t =
    case bsearch (v, s) of
      (true, idx) => deleteAt (v, idx)
    | (false, idx) => insertAt (v, idx, s)

  fun union (a : t, b : t) : t =
    let
      val na = Vector.length a
      val nb = Vector.length b
      fun merge (i, j, acc) =
        if i >= na andalso j >= nb then Vector.fromList (List.rev acc)
        else if i >= na then merge (i, j + 1, Vector.sub (b, j) :: acc)
        else if j >= nb then merge (i + 1, j, Vector.sub (a, i) :: acc)
        else
          let
            val x = Vector.sub (a, i)
            val y = Vector.sub (b, j)
          in
            if x < y then merge (i + 1, j, x :: acc)
            else if y < x then merge (i, j + 1, y :: acc)
            else merge (i + 1, j + 1, x :: acc)
          end
    in
      if na = 0 then b
      else if nb = 0 then a
      else merge (0, 0, [])
    end

  fun symDiff (a : t, b : t) : t =
    let
      val na = Vector.length a
      val nb = Vector.length b
      fun merge (i, j, acc) =
        if i >= na andalso j >= nb then Vector.fromList (List.rev acc)
        else if i >= na then merge (i, j + 1, Vector.sub (b, j) :: acc)
        else if j >= nb then merge (i + 1, j, Vector.sub (a, i) :: acc)
        else
          let
            val x = Vector.sub (a, i)
            val y = Vector.sub (b, j)
          in
            if x < y then merge (i + 1, j, x :: acc)
            else if y < x then merge (i, j + 1, y :: acc)
            else merge (i + 1, j + 1, acc)
          end
    in
      if na = 0 then b
      else if nb = 0 then a
      else merge (0, 0, [])
    end

  fun subtract (a : t, b : t) : t =
    let
      val na = Vector.length a
      val nb = Vector.length b
      fun diff (i, j, acc) =
        if i >= na then Vector.fromList (List.rev acc)
        else if j >= nb then diff (i + 1, j, Vector.sub (a, i) :: acc)
        else
          let
            val x = Vector.sub (a, i)
            val y = Vector.sub (b, j)
          in
            if x < y then diff (i + 1, j, x :: acc)
            else if y < x then diff (i, j + 1, acc)
            else diff (i + 1, j + 1, acc)
          end
    in
      if na = 0 orelse nb = 0 then a
      else diff (0, 0, [])
    end

  fun isSubset (a : t, b : t) : bool =
    let
      val na = Vector.length a
      val nb = Vector.length b
      fun loop (i, j) =
        if i >= na then true
        else if j >= nb then false
        else if na - i > nb - j then false
        else
          let
            val x = Vector.sub (a, i)
            val y = Vector.sub (b, j)
          in
            if x < y then false
            else if x = y then loop (i + 1, j + 1)
            else loop (i, j + 1)
          end
    in
      na <= nb andalso loop (0, 0)
    end

  fun equal (a : t, b : t) : bool =
    let
      val na = Vector.length a
      val nb = Vector.length b
      fun loop i =
        if i >= na then true
        else Vector.sub (a, i) = Vector.sub (b, i) andalso loop (i + 1)
    in
      na = nb andalso loop 0
    end

  fun compare (a : t, b : t) : order =
    let
      val na = Vector.length a
      val nb = Vector.length b
      val n = Int.min (na, nb)
      fun loop i =
        if i >= n then Int.compare (na, nb)
        else
          case Int.compare (Vector.sub (a, i), Vector.sub (b, i)) of
            EQUAL => loop (i + 1)
          | ord => ord
    in
      loop 0
    end

  fun dedupSorted [] = []
    | dedupSorted [x] = [x]
    | dedupSorted (x :: (rest as y :: _)) =
        if x = y then dedupSorted rest else x :: dedupSorted rest

  fun fromList (xs : scope list) : t =
    case xs of
      [] => empty
    | [x] => singleton x
    | _ => Vector.fromList (dedupSorted (ListSort.sort Int.compare xs))

  fun fromVector (v : scope vector) : t =
    let
      val n = Vector.length v
      fun isCanonical (i, prev) =
        if i >= n then true
        else
          let val x = Vector.sub (v, i) in
            x > prev andalso isCanonical (i + 1, x)
          end
    in
      if n = 0 then empty
      else if isCanonical (1, Vector.sub (v, 0)) then v
      else fromList (Vector.foldr op:: [] v)
    end

  fun shift (v : t, delta : int) : t =
    if delta = 0 orelse Vector.length v = 0 then v
    else Vector.map (fn s => s + delta) v

  fun maxScope (v : t) : scope option =
    let val n = Vector.length v in
      if n = 0 then NONE else SOME (Vector.sub (v, n - 1))
    end

  fun hash (v : t) : word =
    let
      val n = Vector.length v
      val mix : Word32.word = 0wx9e3779b9
      val prime : Word32.word = 0w16777619
      val init : Word32.word = 0w2166136261
      fun loop (i, h) =
        if i >= n then Word.fromLarge (Word32.toLarge h)
        else
          let
            val w = Word32.fromInt (Vector.sub (v, i))
            val h1 = Word32.xorb (h, Word32.+ (w, mix))
            val h2 = Word32.* (h1, prime)
          in
            loop (i + 1, h2)
          end
    in
      loop (0, init)
    end

  fun toString (v : t) : string =
    "{" ^ String.concatWith "," (List.map Int.toString (toList v)) ^ "}"

  fun encode (v : t) : string =
    String.concatWith "," (List.map Int.toString (toList v))

  fun decode (s : string) : t option =
    if s = "" then SOME empty
    else
      let
        val parts = String.fields (fn c => c = #",") s
        fun parseAll ([], acc) = SOME (fromList (List.rev acc))
          | parseAll (p :: rest, acc) =
              if p = "" then NONE
              else
                case Int.fromString p of
                  SOME n =>
                    if Int.toString n = p then parseAll (rest, n :: acc)
                    else NONE
                | NONE => NONE
      in
        parseAll (parts, [])
      end
end
