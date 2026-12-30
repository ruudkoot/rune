(* Finite permutations on `{1, ..., n}` following Rune's global Magma/GAP
   right-action convention (`i^(p * q) = (i^p)^q = q(p(i))`). *)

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

  fun isIdentity (p : t) : bool =
    let
      val n = Vector.length p
      fun go i =
        if i >= n then true
        else Vector.sub (p, i) = i + 1 andalso go (i + 1)
    in
      go 0
    end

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
        Vector.tabulate (n, fn i => Vector.sub (q, Vector.sub (p, i) - 1))
    end

  fun composeLeft (p : t, q : t) : t =
    let
      val n = Vector.length p
    in
      if n <> Vector.length q then
        MathError.raiseError
          (MathError.DimensionMismatch, "Perm.composeLeft",
           "permutation degree mismatch: " ^ Int.toString n ^ " vs " ^ Int.toString (Vector.length q))
      else
        Vector.tabulate (n, fn i => Vector.sub (p, Vector.sub (q, i) - 1))
    end

  fun fromCycles (n : int, cycs : int list list) : t =
    if n < 0 then
      MathError.raiseError
        (MathError.Domain, "Perm.fromCycles",
         "degree must be >= 0, got " ^ Int.toString n)
    else
      let
        fun cycleToPerm (cyc : int list) : t =
          let
            val arr = Array.tabulate (n, fn i => i + 1)
            val seen = Array.array (n, false)
            fun validate [] = ()
              | validate (x :: xs) =
                  if x < 1 orelse x > n then
                    MathError.raiseError
                      (MathError.Domain, "Perm.fromCycles",
                       "cycle point " ^ Int.toString x ^ " out of range 1.." ^ Int.toString n)
                  else if Array.sub (seen, x - 1) then
                    MathError.raiseError
                      (MathError.Domain, "Perm.fromCycles",
                       "duplicate point " ^ Int.toString x ^ " in cycle")
                  else
                    (Array.update (seen, x - 1, true); validate xs)
            val () = validate cyc
            fun wire (first, prev, []) = Array.update (arr, prev - 1, first)
              | wire (first, prev, nxt :: rest) =
                  (Array.update (arr, prev - 1, nxt);
                   wire (first, nxt, rest))
            val () =
              case cyc of
                [] => ()
              | [_] => ()
              | first :: rest => wire (first, first, rest)
          in
            Array.vector arr
          end
      in
        List.foldl (fn (c, acc) => compose (acc, cycleToPerm c)) (identity n) cycs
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

  fun pow (p : t, k : IntInf.int) : t =
    let
      val n = Vector.length p
      val arr = Array.tabulate (n, fn i => i + 1)
      fun applyCycle (c : int list) : unit =
        let
          val len = List.length c
        in
          if len <= 1 then ()
          else
            let
              val cv = Vector.fromList c
              val shift = IntInf.toInt (IntInf.mod (k, IntInf.fromInt len))
              fun setPos j =
                if j >= len then ()
                else
                  let
                    val src = Vector.sub (cv, j)
                    val dst = Vector.sub (cv, (j + shift) mod len)
                  in
                    Array.update (arr, src - 1, dst);
                    setPos (j + 1)
                  end
            in
              setPos 0
            end
        end
      val () = List.app applyCycle (cycles p)
    in
      Array.vector arr
    end

  fun conjugate (p : t, g : t) : t =
    if Vector.length p <> Vector.length g then
      MathError.raiseError
        (MathError.DimensionMismatch, "Perm.conjugate",
         "permutation degree mismatch: " ^ Int.toString (Vector.length p)
         ^ " vs " ^ Int.toString (Vector.length g))
    else
      compose (compose (inv g, p), g)

  fun commutator (p : t, q : t) : t =
    if Vector.length p <> Vector.length q then
      MathError.raiseError
        (MathError.DimensionMismatch, "Perm.commutator",
         "permutation degree mismatch: " ^ Int.toString (Vector.length p)
         ^ " vs " ^ Int.toString (Vector.length q))
    else
      compose (compose (inv p, inv q), compose (p, q))

  fun support (p : t) : int list =
    let
      val n = Vector.length p
      fun collect (i, acc) =
        if i < 0 then acc
        else if Vector.sub (p, i) <> i + 1 then collect (i - 1, (i + 1) :: acc)
        else collect (i - 1, acc)
    in
      collect (n - 1, [])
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

  fun comparePerm (a : t, b : t) : order =
    let
      val na = Vector.length a
      val nb = Vector.length b
    in
      case Int.compare (na, nb) of
        EQUAL =>
          let
            fun go i =
              if i >= na then EQUAL
              else
                case Int.compare (Vector.sub (a, i), Vector.sub (b, i)) of
                  EQUAL => go (i + 1)
                | ord => ord
          in
            go 0
          end
      | ord => ord
    end

  fun toStringPerm (p : t) : string =
    let
      val nonTriv = List.filter (fn c => List.length c > 1) (cycles p)
    in
      case nonTriv of
        [] => "()"
      | cs =>
          String.concat
            (List.map
              (fn c => "(" ^ String.concatWith ", " (List.map Int.toString c) ^ ")")
              cs)
    end

  fun groupCtx (n : int) : t RingCtx.group_ctx =
    if n < 0 then
      MathError.raiseError
        (MathError.Domain, "Perm.groupCtx",
         "degree must be >= 0, got " ^ Int.toString n)
    else
      let
        val idP = identity n
        fun randomPerm (rng : Random.gen) : t * Random.gen =
          if n <= 1 then (idP, rng)
          else
            let
              val arr = Array.tabulate (n, fn i => i + 1)
              fun shuffle (i : int, g : Random.gen) : Random.gen =
                if i >= n - 1 then g
                else
                  let
                    val (j, g') = Random.int (i, n - 1) g
                    val tmp = Array.sub (arr, i)
                    val () = Array.update (arr, i, Array.sub (arr, j))
                    val () = Array.update (arr, j, tmp)
                  in
                    shuffle (i + 1, g')
                  end
              val rng' = shuffle (0, rng)
            in
              (Array.vector arr, rng')
            end
      in
        {
          name = "Sym(" ^ Int.toString n ^ ")",
          isAbelian = n <= 2,
          identity = idP,
          isIdentity = isIdentity,
          equal = fn (a, b) => a = b,
          compare = comparePerm,
          toString = toStringPerm,
          mul = compose,
          inv = inv,
          pow = pow,
          orderOpt = SOME (factInf n),
          randomOpt = SOME randomPerm
        }
      end
end
