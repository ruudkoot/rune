(* Mutable dynamically resizing polymorphic arrays.

   Implements: DYN_ARRAY *)
structure DynArray :> DYN_ARRAY =
struct
  type 'a t = {data : 'a array ref, len : int ref, dummy : 'a}

  fun new (initialCap, dummy) =
    let
      val cap = if initialCap < 0 then 0 else initialCap
    in
      {data = ref (Array.array (cap, dummy)), len = ref 0, dummy = dummy}
    end

  fun length ({len, ...} : 'a t) = !len

  fun isEmpty ({len, ...} : 'a t) = !len = 0

  fun sub ({data, len, ...} : 'a t, i) =
    if i < 0 orelse i >= !len then raise Subscript
    else Array.sub (!data, i)

  fun update ({data, len, ...} : 'a t, i, x) =
    if i < 0 orelse i >= !len then raise Subscript
    else Array.update (!data, i, x)

  fun ensure ({data, len, dummy} : 'a t, minCap) =
    let
      val arr = !data
      val cur = Array.length arr
    in
      if minCap <= cur then
        ()
      else if minCap > Array.maxLen then
        raise Size
      else
        let
          fun nextCap c =
            if c >= minCap then c
            else if c <= Array.maxLen div 2 then nextCap (c * 2)
            else Array.maxLen
          val newCap = nextCap (Int.max (4, cur))
          val newArr = Array.array (newCap, dummy)
        in
          ArraySlice.copy {src = ArraySlice.slice (arr, 0, SOME (!len)), dst = newArr, di = 0};
          data := newArr
        end
    end

  fun push (a as {data, len, ...} : 'a t, x) =
    let
      val n = !len
      val arr = !data
    in
      if n < Array.length arr then
        (Array.update (arr, n, x); len := n + 1)
      else
        (ensure (a, n + 1); Array.update (!data, n, x); len := n + 1)
    end

  fun pop ({data, len, dummy} : 'a t) =
    let
      val n = !len
    in
      if n = 0 then
        NONE
      else
        let
          val last = n - 1
          val arr = !data
          val x = Array.sub (arr, last)
        in
          Array.update (arr, last, dummy);
          len := last;
          SOME x
        end
    end

  fun truncate ({data, len, dummy} : 'a t, n) =
    let
      val oldLen = !len
      val target = if n < 0 then 0 else if n > oldLen then oldLen else n
      val arr = !data
      fun zero i =
        if i >= oldLen then ()
        else (Array.update (arr, i, dummy); zero (i + 1))
    in
      if target < oldLen then
        (zero target; len := target)
      else
        ()
    end

  fun clear a = truncate (a, 0)

  fun toVector ({data, len, ...} : 'a t) =
    ArraySlice.vector (ArraySlice.slice (!data, 0, SOME (!len)))

  fun toList ({data, len, ...} : 'a t) =
    let
      val arr = !data
      fun go (i, acc) =
        if i < 0 then acc
        else go (i - 1, Array.sub (arr, i) :: acc)
    in
      go (!len - 1, [])
    end

  fun app f ({data, len, ...} : 'a t) =
    let
      val arr = !data
      val n = !len
      fun go i =
        if i >= n then ()
        else (f (Array.sub (arr, i)); go (i + 1))
    in
      go 0
    end

  fun foldl f init ({data, len, ...} : 'a t) =
    let
      val arr = !data
      val n = !len
      fun go (i, acc) =
        if i >= n then acc
        else go (i + 1, f (Array.sub (arr, i), acc))
    in
      go (0, init)
    end
end
