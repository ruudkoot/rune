(* Tier-A portable iterative power-of-2 bottom-up Segment Tree for associative
   (possibly non-commutative) monoids.

   Implements: SEGMENT_TREE *)
structure SegmentTree :> SEGMENT_TREE =
struct
  type 'a t = {
    size : int,
    cap : int,
    identity : 'a,
    combine : 'a * 'a -> 'a,
    nodes : 'a array
  }

  val maxCap : int = Array.maxLen div 2
  val halfMaxCap : int = maxCap div 2

  fun nextPow2 (n : int) : int =
    if n <= 1 then 1
    else if n > maxCap then raise Size
    else
      let
        fun go p =
          if p >= n then p
          else if p > halfMaxCap then raise Size
          else go (p * 2)
      in
        go 1
      end

  fun create {size, identity, combine} =
    if size < 0 then
      raise Size
    else
      let
        val cap = nextPow2 size
        val nodes = Array.array (cap * 2, identity)
      in
        {size = size,
         cap = cap,
         identity = identity,
         combine = combine,
         nodes = nodes}
      end

  fun fromVector {identity, combine} v =
    let
      val n = Vector.length v
      val cap = nextPow2 n
      val nodes = Array.array (cap * 2, identity)
      fun copyLeaves i =
        if i >= n then ()
        else
          (Array.update (nodes, cap + i, Vector.sub (v, i));
           copyLeaves (i + 1))
      fun buildInternal p =
        if p < 1 then ()
        else
          (Array.update (nodes, p,
             combine (Array.sub (nodes, p * 2), Array.sub (nodes, p * 2 + 1)));
           buildInternal (p - 1))
    in
      copyLeaves 0;
      buildInternal (cap - 1);
      {size = n,
       cap = cap,
       identity = identity,
       combine = combine,
       nodes = nodes}
    end

  fun length ({size, ...} : 'a t) : int = size

  fun sub ({size, cap, nodes, ...} : 'a t, idx : int) : 'a =
    if idx < 0 orelse idx >= size then
      raise Subscript
    else
      Array.sub (nodes, cap + idx)

  fun update ({size, cap, combine, nodes, ...} : 'a t, idx : int, value : 'a) : unit =
    if idx < 0 orelse idx >= size then
      raise Subscript
    else
      let
        val leafPos = cap + idx
        val () = Array.update (nodes, leafPos, value)
        fun climb p =
          if p < 1 then ()
          else
            (Array.update (nodes, p,
               combine (Array.sub (nodes, p * 2), Array.sub (nodes, p * 2 + 1)));
             climb (p div 2))
      in
        climb (leafPos div 2)
      end

  fun query ({size, cap, identity, combine, nodes} : 'a t, lo : int, hi : int) : 'a =
    if lo > hi then
      identity
    else if lo < 0 orelse hi >= size then
      raise Subscript
    else
      let
        fun addLeft (NONE, x) = SOME x
          | addLeft (SOME a, x) = SOME (combine (a, x))

        fun addRight (x, NONE) = SOME x
          | addRight (x, SOME b) = SOME (combine (x, b))

        fun go (l, r, accL, accR) =
          if l > r then
            case (accL, accR) of
              (NONE, NONE) => identity
            | (SOME a, NONE) => a
            | (NONE, SOME b) => b
            | (SOME a, SOME b) => combine (a, b)
          else
            let
              val (l', accL') =
                if l mod 2 = 1 then
                  (l + 1, addLeft (accL, Array.sub (nodes, l)))
                else
                  (l, accL)
              val (r', accR') =
                if r mod 2 = 0 then
                  (r - 1, addRight (Array.sub (nodes, r), accR))
                else
                  (r, accR)
            in
              go (l' div 2, r' div 2, accL', accR')
            end
      in
        go (cap + lo, cap + hi, NONE, NONE)
      end

  fun result ({nodes, ...} : 'a t) : 'a =
    Array.sub (nodes, 1)
end
