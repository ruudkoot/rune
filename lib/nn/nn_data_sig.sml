(* Immutable dataset abstractions (`Dataset`) and deterministic batched
   iteration (`DataLoader`) using `Random.gen`.

   External equivalents: PyTorch torch.utils.data.{Dataset, DataLoader},
   TensorFlow tf.data.Dataset.

   Area: Machine learning, NLP, and vision *)
signature NN_DATA =
sig
  (* Indexed immutable sequence of training or evaluation examples. *)
  structure Dataset :
  sig
    (* Immutable dataset holding items of type `'a`. *)
    type 'a t

    (* `fromList xs` constructs a dataset from list `xs`. *)
    val fromList : 'a list -> 'a t

    (* `fromVector v` constructs a dataset backed by vector `v`. *)
    val fromVector : 'a vector -> 'a t

    (* `fromFn (len, f)` constructs a lazy/tabulated dataset of length `len`.

       Raises: `NnError` with `InvalidArgument` if `len < 0`. *)
    val fromFn : int * (int -> 'a) -> 'a t

    (* `length ds` returns the number of items in `ds`. *)
    val length : 'a t -> int

    (* `get (ds, idx)` returns item `idx` of `ds`.

       Raises: `NnError` with `InvalidArgument` if `idx` is out of bounds. *)
    val get : 'a t * int -> 'a

    (* `map f ds` lazily transforms every element of `ds` with `f`. *)
    val map : ('a -> 'b) -> 'a t -> 'b t

    (* `take (n, ds)` returns a dataset of the first `min(n, length ds)` items.

       Raises: `NnError` with `InvalidArgument` if `n < 0`. *)
    val take : int * 'a t -> 'a t

    (* `slice {start, stop} ds` extracts items `[start, stop)` from `ds`.

       Raises: `NnError` with `InvalidArgument` if bounds are invalid. *)
    val slice : {start : int, stop : int} -> 'a t -> 'a t
  end

  (* Deterministic mini-batch loader supporting shuffling and custom collation. *)
  structure DataLoader :
  sig
    (* Configured data loader yielding batches of type `'b` from `'a Dataset.t`. *)
    type ('a, 'b) t

    (* `make cfg` creates a loader over `dataset` with `batchSize`, `shuffle`, `dropLast`, and `collate`.

       Raises: `NnError` with `InvalidArgument` if `batchSize <= 0`. *)
    val make : {
      dataset : 'a Dataset.t,
      batchSize : int,
      shuffle : bool,
      dropLast : bool,
      collate : 'a list -> 'b
    } -> ('a, 'b) t

    (* `numBatches loader` returns the number of batches yielded per epoch. *)
    val numBatches : ('a, 'b) t -> int

    (* `foldBatches f init rng loader` folds `f` over one epoch's batches deterministically. *)
    val foldBatches : ('b * 'acc -> 'acc) -> 'acc -> Random.gen -> ('a, 'b) t -> 'acc * Random.gen

    (* `toList rng loader` materializes one epoch's batches as a list and updated `Random.gen`. *)
    val toList : Random.gen -> ('a, 'b) t -> 'b list * Random.gen

    (* `collateTensors xs` stacks equal-shape tensors `xs` along leading batch axis `0`. *)
    val collateTensors : 'a Tensor.t list -> 'a Tensor.t

    (* `collateTensorPairs pairs` stacks input and target tensors separately along axis `0`. *)
    val collateTensorPairs : ('a Tensor.t * 'b Tensor.t) list -> 'a Tensor.t * 'b Tensor.t
  end
end
