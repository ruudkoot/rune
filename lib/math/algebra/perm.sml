(* Finite permutations on `{1, ..., n}` with Lehmer coding, disjoint cycle
   decomposition, order, and parity. *)

structure Perm :> PERM =
struct
  type t = int vector

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1

  fun gcdInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    let
      fun go (x, y) = if y = zeroI then x else go (y, IntInf.rem (x, y))
    in
      go (IntInf.abs a, IntInf.abs b)
    end

  fun lcmInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    if a = zeroI orelse b = zeroI then zeroI
    else IntInf.* (IntInf.quot (a, gcdInf (a, b)), b)

  fun factInf (n : int) : IntInf.int =
    let
      fun prodRange (lo : int, hi : int) : IntInf.int =
        if lo > hi then oneI
        else if lo = hi then IntInf.fromInt lo
        else if hi - lo <= 16 then
          let
            fun go (i, acc) =
              if i > hi then acc
              else go (i + 1, IntInf.* (acc, IntInf.fromInt i))
          in
            go (lo, oneI)
          end
        else
          let
            val mid = lo + (hi - lo) div 2
          in
            IntInf.* (prodRange (lo, mid), prodRange (mid + 1, hi))
          end
    in
      prodRange (2, n)
    end

  fun identity (n : int) : t =
    if n < 0 then
      MathError.raiseError
        (MathError.Domain, "Perm.identity",
         "degree must be >= 0, got " ^ Int.toString n)
    else
      Vector.tabulate (n, fn i => i + 1)

  fun fromImages (v : int vector) : t =
    let
      val n = Vector.length v
      val seen = Array.array (n, false)
      fun check i =
        if i >= n then ()
        else
          let
            val x = Vector.sub (v, i)
          in
            if x < 1 orelse x > n orelse Array.sub (seen, x - 1) then
              MathError.raiseError
                (MathError.Domain, "Perm.fromImages",
                 "vector is not a bijection on {1, ..., " ^ Int.toString n ^ "}")
            else
              (Array.update (seen, x - 1, true); check (i + 1))
          end
      val () = check 0
    in
      v
    end

  fun toImages (p : t) : int vector = p

  fun degree (p : t) : int = Vector.length p

  fun apply (p : t, i : int) : int =
    if i < 1 orelse i > Vector.length p then
      MathError.raiseError
        (MathError.Domain, "Perm.apply",
         "index " ^ Int.toString i ^ " out of range 1.." ^ Int.toString (Vector.length p))
    else
      Vector.sub (p, i - 1)

  fun compose (p : t, q : t) : t =
    let
      val n = Vector.length p
    in
      if n <> Vector.length q then
        MathError.raiseError
          (MathError.DimensionMismatch, "Perm.compose",
           "permutation degree mismatch: " ^ Int.toString n ^ " vs " ^ Int.toString (Vector.length q))
      else
        Vector.tabulate (n, fn i => Vector.sub (p, Vector.sub (q, i) - 1))
    end

  fun inv (p : t) : t =
    let
      val n = Vector.length p
      val arr = Array.array (n, 0)
      fun fill i =
        if i >= n then ()
        else
          (Array.update (arr, Vector.sub (p, i) - 1, i + 1);
           fill (i + 1))
      val () = fill 0
    in
      Array.vector arr
    end

  fun cycles (p : t) : int list list =
    let
      val n = Vector.length p
      val seen = Array.array (n, false)
      fun traceCycle (start : int, cur : int, acc : int list) : int list =
        let
          val () = Array.update (seen, cur - 1, true)
          val nxt = Vector.sub (p, cur - 1)
          val acc' = cur :: acc
        in
          if nxt = start then List.rev acc'
          else traceCycle (start, nxt, acc')
        end
      fun collect (i : int, acc : int list list) : int list list =
        if i >= n then List.rev acc
        else if Array.sub (seen, i) then collect (i + 1, acc)
        else
          let
            val cyc = traceCycle (i + 1, i + 1, [])
          in
            collect (i + 1, cyc :: acc)
          end
    in
      collect (0, [])
    end

  fun order (p : t) : IntInf.int =
    List.foldl (fn (c, acc) => lcmInf (acc, IntInf.fromInt (List.length c))) oneI (cycles p)

  fun sign (p : t) : int =
    let
      val n = Vector.length p
      val numCycs = List.length (cycles p)
    in
      if (n - numCycs) mod 2 = 0 then 1 else ~1
    end

  fun numToPerm (n : int, k : IntInf.int) : t =
    if n < 0 then
      MathError.raiseError
        (MathError.Domain, "Perm.numToPerm",
         "degree must be >= 0, got " ^ Int.toString n)
    else if IntInf.< (k, zeroI) then
      MathError.raiseError
        (MathError.Domain, "Perm.numToPerm",
         "Lehmer index out of range [0, n!)")
    else if n = 0 then
      if k = zeroI then Vector.fromList []
      else
        MathError.raiseError
          (MathError.Domain, "Perm.numToPerm",
           "Lehmer index out of range [0, n!)")
    else if n = 1 then
      if k = zeroI then Vector.fromList [1]
      else
        MathError.raiseError
          (MathError.Domain, "Perm.numToPerm",
           "Lehmer index out of range [0, n!)")
    else
      let
        val lim = factInf n
      in
        if IntInf.>= (k, lim) then
          MathError.raiseError
            (MathError.Domain, "Perm.numToPerm",
             "Lehmer index out of range [0, n!)")
        else
          let
            val arr = Array.array (n, 0)
            val () = Array.update (arr, n - 1, 1)
            fun loop (r : int, x : IntInf.int) : unit =
              if r < 0 then ()
              else
                let
                  val radix = IntInf.fromInt (n - r)
                  val (q, rem) = IntInf.quotRem (x, radix)
                  val a = IntInf.toInt rem
                  fun shift i =
                    if i >= n then ()
                    else
                      let
                        val v = Array.sub (arr, i)
                      in
                        if v > a then Array.update (arr, i, v + 1) else ();
                        shift (i + 1)
                      end
                in
                  shift (r + 1);
                  Array.update (arr, r, a + 1);
                  loop (r - 1, q)
                end
            val () = loop (n - 2, k)
          in
            Array.vector arr
          end
      end

  fun permToNum (p : t) : IntInf.int =
    let
      val n = Vector.length p
      val arr = Array.tabulate (n, fn i => Vector.sub (p, i))
      fun step (i : int, acc : IntInf.int) : IntInf.int =
        if i >= n then acc
        else
          let
            val vi = Array.sub (arr, i)
            val acc' =
              if i = 0 then IntInf.fromInt (vi - 1)
              else IntInf.+ (IntInf.* (acc, IntInf.fromInt (n - i)), IntInf.fromInt (vi - 1))
            fun dec j =
              if j >= n then ()
              else
                let
                  val vj = Array.sub (arr, j)
                in
                  if vj > vi then Array.update (arr, j, vj - 1) else ();
                  dec (j + 1)
                end
            val () = dec (i + 1)
          in
            step (i + 1, acc')
          end
    in
      step (0, zeroI)
    end
end
