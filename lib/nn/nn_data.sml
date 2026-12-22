(* Immutable dataset abstractions (`Dataset`) and deterministic batched
   iteration (`DataLoader`) using `Random.gen`.

   Implements: NN_DATA *)
structure NnData :> NN_DATA =
struct
  structure Dataset =
  struct
    type 'a t = {
      len : int,
      getFn : int -> 'a
    }

    fun fromVector (v : 'a vector) : 'a t = {
      len = Vector.length v,
      getFn = fn i => Vector.sub (v, i)
    }

    fun fromList (xs : 'a list) : 'a t = fromVector (Vector.fromList xs)

    fun fromFn (len : int, f : int -> 'a) : 'a t =
      if len < 0 then
        NnError.argError ("NnData.Dataset.fromFn", "length must be non-negative")
      else
        {len = len, getFn = f}

    fun length ({len, ...} : 'a t) : int = len

    fun get ({len, getFn} : 'a t, idx : int) : 'a =
      if idx < 0 orelse idx >= len then
        NnError.argError ("NnData.Dataset.get",
          "index " ^ Int.toString idx ^ " out of bounds [0, " ^ Int.toString len ^ ")")
      else getFn idx

    fun map (f : 'a -> 'b) ({len, getFn} : 'a t) : 'b t =
      {len = len, getFn = fn i => f (getFn i)}

    fun take (n : int, ds as {len, getFn} : 'a t) : 'a t =
      if n < 0 then NnError.argError ("NnData.Dataset.take", "count must be non-negative")
      else (ignore ds; {len = Int.min (n, len), getFn = getFn})

    fun slice {start : int, stop : int} ({len, getFn} : 'a t) : 'a t =
      if start < 0 orelse stop < start orelse stop > len then
        NnError.argError ("NnData.Dataset.slice",
          "invalid slice [" ^ Int.toString start ^ ", " ^ Int.toString stop
          ^ ") for length " ^ Int.toString len)
      else
        {len = stop - start, getFn = fn i => getFn (start + i)}
  end

  structure DataLoader =
  struct
    type ('a, 'b) t = {
      dataset : 'a Dataset.t,
      batchSize : int,
      shuffle : bool,
      dropLast : bool,
      collate : 'a list -> 'b
    }

    fun make {dataset, batchSize, shuffle, dropLast, collate} : ('a, 'b) t =
      if batchSize <= 0 then
        NnError.argError ("NnData.DataLoader.make", "batchSize must be positive")
      else
        {dataset = dataset, batchSize = batchSize, shuffle = shuffle,
         dropLast = dropLast, collate = collate}

    fun numBatches ({dataset, batchSize, dropLast, ...} : ('a, 'b) t) : int =
      let
        val n = Dataset.length dataset
      in
        if n = 0 then 0
        else if dropLast then n div batchSize
        else (n + batchSize - 1) div batchSize
      end

    fun foldBatches (f : 'b * 'acc -> 'acc) (init : 'acc) (rng : Random.gen)
        ({dataset, batchSize, shuffle, dropLast, collate} : ('a, 'b) t)
      : 'acc * Random.gen =
      let
        val n = Dataset.length dataset
        val (indices, rng') =
          if n = 0 then (Vector.fromList [], rng)
          else if shuffle then
            let
              val (perm, g') = Tensor.randPerm n rng
              val pv = Tensor.toVector perm
            in
              (Vector.tabulate (n, fn i => Int64.toInt (Vector.sub (pv, i))), g')
            end
          else
            (Vector.tabulate (n, fn i => i), rng)

        fun loop (pos, acc) =
          if pos >= n then acc
          else
            let
              val rem = n - pos
            in
              if dropLast andalso rem < batchSize then acc
              else
                let
                  val takeN = Int.min (batchSize, rem)
                  val items =
                    List.tabulate (takeN, fn k =>
                      Dataset.get (dataset, Vector.sub (indices, pos + k)))
                  val batch = collate items
                in
                  loop (pos + takeN, f (batch, acc))
                end
            end
      in
        (loop (0, init), rng')
      end

    fun toList (rng : Random.gen) (loader : ('a, 'b) t) : 'b list * Random.gen =
      let
        val (revList, rng') = foldBatches (fn (b, acc) => b :: acc) [] rng loader
      in
        (List.rev revList, rng')
      end

    fun collateTensors (xs : 'a Tensor.t list) : 'a Tensor.t =
      Tensor.stack {axis = 0} xs

    fun collateTensorPairs (pairs : ('a Tensor.t * 'b Tensor.t) list) : 'a Tensor.t * 'b Tensor.t =
      (Tensor.stack {axis = 0} (List.map #1 pairs),
       Tensor.stack {axis = 0} (List.map #2 pairs))
  end
end
