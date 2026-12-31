(* Tier-A portable immutable Sparse Table for O(1) idempotent range queries.

   Implements: SPARSE_TABLE *)
structure SparseTable :> SPARSE_TABLE =
struct
  type 'a t = {
    size : int,
    combine : 'a * 'a -> 'a,
    levels : 'a vector vector,
    logs : int vector,
    pow2 : int vector
  }

  fun build combine v =
    let
      val n = Vector.length v
    in
      if n = 0 then
        {size = 0,
         combine = combine,
         levels = Vector.fromList [],
         logs = Vector.fromList [0],
         pow2 = Vector.fromList []}
      else if n >= Array.maxLen then
        raise Size
      else
        let
          val logsArr = Array.array (n + 1, 0)
          fun fillLogs i =
            if i > n then ()
            else
              (Array.update (logsArr, i, Array.sub (logsArr, i div 2) + 1);
               fillLogs (i + 1))
          val () = fillLogs 2
          val logs = Array.vector logsArr
          val maxK = Vector.sub (logs, n)
          val numLevels = maxK + 1

          val pow2Arr = Array.array (numLevels, 1)
          fun fillPow2 (k, p) =
            if k >= numLevels then ()
            else
              (Array.update (pow2Arr, k, p);
               if k + 1 < numLevels then fillPow2 (k + 1, p * 2) else ())
          val () = fillPow2 (0, 1)
          val pow2 = Array.vector pow2Arr

          val levelsArr = Array.array (numLevels, v)
          fun fillLevels k =
            if k >= numLevels then ()
            else
              let
                val prev = Array.sub (levelsArr, k - 1)
                val half = Vector.sub (pow2, k - 1)
                val span = Vector.sub (pow2, k)
                val rowLen = n - span + 1
                val row =
                  Vector.tabulate (rowLen, fn i =>
                    combine (Vector.sub (prev, i), Vector.sub (prev, i + half)))
              in
                Array.update (levelsArr, k, row);
                fillLevels (k + 1)
              end
          val () = fillLevels 1
        in
          {size = n,
           combine = combine,
           levels = Array.vector levelsArr,
           logs = logs,
           pow2 = pow2}
        end
    end

  fun length ({size, ...} : 'a t) : int = size

  fun query ({size, combine, levels, logs, pow2} : 'a t, lo : int, hi : int) : 'a =
    if lo < 0 orelse hi >= size orelse lo > hi then
      raise Subscript
    else
      let
        val span = hi - lo + 1
        val k = Vector.sub (logs, span)
        val row = Vector.sub (levels, k)
        val w = Vector.sub (pow2, k)
      in
        if w = span then
          Vector.sub (row, lo)
        else
          combine (Vector.sub (row, lo), Vector.sub (row, hi - w + 1))
      end

  fun buildArgMin cmp v =
    let
      fun pickMin (i, j) =
        case cmp (Vector.sub (v, i), Vector.sub (v, j)) of
          LESS => i
        | GREATER => j
        | EQUAL => if i <= j then i else j
    in
      build pickMin (Vector.tabulate (Vector.length v, fn i => i))
    end

  fun buildArgMax cmp v =
    let
      fun pickMax (i, j) =
        case cmp (Vector.sub (v, i), Vector.sub (v, j)) of
          GREATER => i
        | LESS => j
        | EQUAL => if i <= j then i else j
    in
      build pickMax (Vector.tabulate (Vector.length v, fn i => i))
    end
end
