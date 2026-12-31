(* Mutable dynamically resizing polymorphic arrays.

   Implements: DYN_ARRAY *)
structure DynArray :> DYN_ARRAY =
struct
  type 'a t = {
    data : 'a array ref,
    len : int ref,
    dummy : 'a option ref,
    pendingCap : int ref
  }

  fun new (initialCap, dummy) =
    let
      val cap = if initialCap < 0 then 0 else initialCap
    in
      {data = ref (Array.array (cap, dummy)),
       len = ref 0,
       dummy = ref (SOME dummy),
       pendingCap = ref 0}
    end

  fun fromList [] =
        {data = ref (Array.fromList []),
         len = ref 0,
         dummy = ref NONE,
         pendingCap = ref 0}
    | fromList (xs as x :: _) =
        let
          val arr = Array.fromList xs
        in
          {data = ref arr,
           len = ref (Array.length arr),
           dummy = ref (SOME x),
           pendingCap = ref 0}
        end

  fun fromVector v =
    let
      val n = Vector.length v
    in
      if n = 0 then
        {data = ref (Array.fromList []),
         len = ref 0,
         dummy = ref NONE,
         pendingCap = ref 0}
      else
        {data = ref (Array.tabulate (n, fn i => Vector.sub (v, i))),
         len = ref n,
         dummy = ref (SOME (Vector.sub (v, 0))),
         pendingCap = ref 0}
    end

  fun length ({len, ...} : 'a t) = !len

  fun isEmpty ({len, ...} : 'a t) = !len = 0

  fun sub ({data, len, ...} : 'a t, i) =
    if i < 0 orelse i >= !len then raise Subscript
    else Array.sub (!data, i)

  fun update ({data, len, ...} : 'a t, i, x) =
    if i < 0 orelse i >= !len then raise Subscript
    else Array.update (!data, i, x)

  fun ensure ({data, len, dummy, pendingCap} : 'a t, minCap) =
    let
      val arr = !data
      val cur = Array.length arr
    in
      if minCap <= cur then
        ()
      else if minCap > Array.maxLen then
        raise Size
      else
        case !dummy of
          NONE =>
            if minCap > !pendingCap then pendingCap := minCap else ()
        | SOME d =>
            let
              val needed = Int.max (minCap, !pendingCap)
              fun nextCap c =
                if c >= needed then c
                else if c <= Array.maxLen div 2 then nextCap (c * 2)
                else Array.maxLen
              val newCap = nextCap (Int.max (4, cur))
              val newArr = Array.array (newCap, d)
            in
              ArraySlice.copy {src = ArraySlice.slice (arr, 0, SOME (!len)), dst = newArr, di = 0};
              data := newArr;
              pendingCap := 0
            end
    end

  fun push (a as {data, len, dummy, ...} : 'a t, x) =
    let
      val n = !len
      val arr = !data
      val () = case !dummy of NONE => dummy := SOME x | SOME _ => ()
    in
      if n < Array.length arr then
        (Array.update (arr, n, x); len := n + 1)
      else if n >= Array.maxLen then
        raise Size
      else
        (ensure (a, n + 1); Array.update (!data, n, x); len := n + 1)
    end

  fun pop ({data, len, dummy, ...} : 'a t) =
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
          val () = case !dummy of SOME d => Array.update (arr, last, d) | NONE => ()
        in
          len := last;
          SOME x
        end
    end

  fun truncate ({data, len, dummy, ...} : 'a t, n) =
    let
      val oldLen = !len
      val target = if n < 0 then 0 else if n > oldLen then oldLen else n
      val arr = !data
    in
      if target < oldLen then
        (case !dummy of
           SOME d =>
             let
               fun zero i =
                 if i >= oldLen then ()
                 else (Array.update (arr, i, d); zero (i + 1))
             in
               zero target
             end
         | NONE => ();
         len := target)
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

  (* The walks: each looks at the array and its length anew before every
     element, since the function that it calls may change them; an element
     pushed meanwhile is not reached. *)
  fun app f ({data, len, ...} : 'a t) =
    let
      val n = !len
      fun go i =
        if i >= n orelse i >= !len then ()
        else (f (Array.sub (!data, i)); go (i + 1))
    in
      go 0
    end

  fun appi f ({data, len, ...} : 'a t) =
    let
      val n = !len
      fun go i =
        if i >= n orelse i >= !len then ()
        else (f (i, Array.sub (!data, i)); go (i + 1))
    in
      go 0
    end

  fun foldl f init ({data, len, ...} : 'a t) =
    let
      val n = !len
      fun go (i, acc) =
        if i >= n orelse i >= !len then acc
        else go (i + 1, f (Array.sub (!data, i), acc))
    in
      go (0, init)
    end

  fun foldli f init ({data, len, ...} : 'a t) =
    let
      val n = !len
      fun go (i, acc) =
        if i >= n orelse i >= !len then acc
        else go (i + 1, f (i, Array.sub (!data, i), acc))
    in
      go (0, init)
    end

  fun foldr f init ({data, len, ...} : 'a t) =
    let
      fun go (i, acc) =
        if i < 0 then acc
        else if i >= !len then go (!len - 1, acc)
        else go (i - 1, f (Array.sub (!data, i), acc))
    in
      go (!len - 1, init)
    end

  fun peek p ({data, len, ...} : 'a t) =
    let
      val n = !len
      fun go i =
        if i >= n orelse i >= !len then NONE
        else
          let
            val x = Array.sub (!data, i)
          in
            if p x then SOME x else go (i + 1)
          end
    in
      go 0
    end
end
