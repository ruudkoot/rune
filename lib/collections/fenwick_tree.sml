(* Tier-A portable 0-based Fenwick Tree (Binary Indexed Tree).

   Implements: FENWICK_TREE *)
structure FenwickTree :> FENWICK_TREE =
struct
  type 'a t = {
    size : int,
    zero : 'a,
    add : 'a * 'a -> 'a,
    tree : 'a array
  }

  fun lowbit (w : word) : word =
    Word.andb (w, Word.- (0w0, w))

  fun create {size, zero, add} =
    if size < 0 orelse size >= Array.maxLen then
      raise Size
    else
      {size = size,
       zero = zero,
       add = add,
       tree = Array.array (size + 1, zero)}

  fun fromVector {zero, add} v =
    let
      val n = Vector.length v
    in
      if n >= Array.maxLen then
        raise Size
      else
        let
          val tree =
            Array.tabulate (n + 1, fn i =>
              if i = 0 then zero else Vector.sub (v, i - 1))
          val limit = Word.fromInt n
          fun build i =
            if i > n then ()
            else
              let
                val w = Word.fromInt i
                val parentW = Word.+ (w, lowbit w)
              in
                if Word.> (parentW, w) andalso Word.<= (parentW, limit) then
                  let
                    val p = Word.toInt parentW
                  in
                    Array.update (tree, p, add (Array.sub (tree, p), Array.sub (tree, i)))
                  end
                else ();
                build (i + 1)
              end
        in
          build 1;
          {size = n, zero = zero, add = add, tree = tree}
        end
    end

  fun length ({size, ...} : 'a t) : int = size

  fun addAt ({size, add, tree, ...} : 'a t, idx : int, delta : 'a) : unit =
    if idx < 0 orelse idx >= size then
      raise Subscript
    else
      let
        val limit = Word.fromInt size
        fun go w =
          let
            val i = Word.toInt w
            val () = Array.update (tree, i, add (Array.sub (tree, i), delta))
            val next = Word.+ (w, lowbit w)
          in
            if Word.> (next, w) andalso Word.<= (next, limit) then
              go next
            else
              ()
          end
      in
        go (Word.fromInt (idx + 1))
      end

  fun prefixSum ({size, zero, add, tree} : 'a t, idx : int) : 'a =
    if idx >= size then
      raise Subscript
    else if idx < 0 then
      zero
    else
      let
        val w0 = Word.fromInt (idx + 1)
        val init = Array.sub (tree, idx + 1)
        fun go (w, acc) =
          if w = 0w0 then acc
          else
            let
              val next = Word.- (w, lowbit w)
            in
              go (next, add (Array.sub (tree, Word.toInt w), acc))
            end
      in
        go (Word.- (w0, lowbit w0), init)
      end

  fun rangeSum sub (t as {size, zero, ...} : 'a t, lo : int, hi : int) : 'a =
    if lo > hi then
      zero
    else if lo < 0 orelse hi >= size then
      raise Subscript
    else if lo = 0 then
      prefixSum (t, hi)
    else
      sub (prefixSum (t, hi), prefixSum (t, lo - 1))
end
