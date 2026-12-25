(* Incremental mutable sparse matrix builders (`CooBuilder`, `Dok`, `Lil`)
   producing immutable `SparseMat.t` matrices.

   External equivalents: SciPy `dok_array` / `lil_array`, Eigen `Triplet`
   assembly, Julia `spzeros` incremental builders.

   Area: Mathematics, time, and finance *)
signature SPARSE_BUILD =
sig
  (* Policy governing duplicate `(row, col)` entries when freezing a builder. *)
  datatype duplicate_policy =
      Sum       (* Sum values sharing identical `(row, col)` coordinates. *)
    | KeepLast  (* Keep the last pushed value for each `(row, col)` coordinate. *)
    | Reject    (* Raise `SparseError` (`InvalidFormat`) on duplicate coordinates. *)

  (* Append-only coordinate triplet buffer freezing into CSR, CSC, COO, or BSR. *)
  structure CooBuilder :
  sig
    (* Mutable coordinate triplet accumulator for element type `'a`. *)
    type 'a t

    (* `create dt (rows, cols)` creates an empty builder for a `rows x cols` matrix of dtype `dt`.

       Raises: `SparseError.SparseError` if dimensions are negative or exceed `SparseLimits.default`. *)
    val create : 'a TensorDtype.dtype -> int * int -> 'a t

    (* `createWithLimits lim dt (rows, cols)` creates an empty builder enforcing resource limits `lim`.

       Raises: `SparseError.SparseError` if dimensions are negative or exceed `#maxDim lim`. *)
    val createWithLimits : SparseLimits.t -> 'a TensorDtype.dtype -> int * int -> 'a t

    (* `reserve (b, cap)` ensures `b` has capacity for at least `cap` entries without exceeding `maxNnz`.

       Raises: `SparseError.SparseError` (`InvalidOption` or `LimitExceeded`). *)
    val reserve : 'a t * int -> unit

    (* `push (b, r, c, v)` appends triplet `(r, c, v)` to `b` (preserving explicit zeros).

       Raises: `SparseError.SparseError` (`IndexOutOfBounds` or `LimitExceeded`). *)
    val push : 'a t * int * int * 'a -> unit

    (* `pushMany (b, xs)` appends all `(r, c, v)` triplets in `xs` to `b`.

       Raises: `SparseError.SparseError` (`IndexOutOfBounds` or `LimitExceeded`). *)
    val pushMany : 'a t * (int * int * 'a) list -> unit

    (* `nnz b` returns the number of triplets currently pushed into `b`. *)
    val nnz : 'a t -> int

    (* `toCsr policy b` freezes `b` into a canonical CSR `SparseMat.t` using `policy` for duplicates.

       Raises: `SparseError.SparseError` (`InvalidFormat`) if `policy = Reject` and duplicates exist. *)
    val toCsr : duplicate_policy -> 'a t -> 'a SparseMat.t

    (* `toCsc policy b` freezes `b` into a canonical CSC `SparseMat.t` using `policy` for duplicates.

       Raises: `SparseError.SparseError` (`InvalidFormat`) if `policy = Reject` and duplicates exist. *)
    val toCsc : duplicate_policy -> 'a t -> 'a SparseMat.t

    (* `toCoo b` freezes `b` into an immutable COO `SparseMat.t` preserving insertion order. *)
    val toCoo : 'a t -> 'a SparseMat.t

    (* `toBsr blockShape policy b` freezes `b` into a canonical BSR `SparseMat.t` with tile `blockShape`.

       Raises: `SparseError.SparseError` if `blockShape` or duplicate policy is violated. *)
    val toBsr : int * int -> duplicate_policy -> 'a t -> 'a SparseMat.t
  end

  (* Dictionary-of-Keys mutable sparse builder supporting O(1) expected random updates. *)
  structure Dok :
  sig
    (* Mutable hash-table keyed by `(row, col)` coordinates for element type `'a`. *)
    type 'a t

    (* `create dt (rows, cols)` creates an empty DOK builder of dtype `dt` and shape `(rows, cols)`.

       Raises: `SparseError.SparseError` if dimensions are negative or exceed `SparseLimits.default`. *)
    val create : 'a TensorDtype.dtype -> int * int -> 'a t

    (* `get (d, r, c)` returns the stored value at `(r, c)` or zero if absent.

       Raises: `SparseError.SparseError` (`IndexOutOfBounds`) if `(r, c)` is out of bounds. *)
    val get : 'a t * int * int -> 'a

    (* `set (d, r, c, v)` inserts or overwrites `(r, c)` with `v` (preserving explicit zeros).

       Raises: `SparseError.SparseError` (`IndexOutOfBounds` or `LimitExceeded`). *)
    val set : 'a t * int * int * 'a -> unit

    (* `addTo (d, r, c, v)` adds `v` to `(r, c)` (inserting `v` if `(r, c)` is absent).

       Raises: `SparseError.SparseError` (`IndexOutOfBounds` or `LimitExceeded`). *)
    val addTo : 'a t * int * int * 'a -> unit

    (* `delete (d, r, c)` removes `(r, c)` from `d` if present.

       Raises: `SparseError.SparseError` (`IndexOutOfBounds`) if `(r, c)` is out of bounds. *)
    val delete : 'a t * int * int -> unit

    (* `contains (d, r, c)` returns `true` iff `(r, c)` is explicitly stored in `d`.

       Raises: `SparseError.SparseError` (`IndexOutOfBounds`) if `(r, c)` is out of bounds. *)
    val contains : 'a t * int * int -> bool

    (* `nnz d` returns the number of keys currently stored in `d`. *)
    val nnz : 'a t -> int

    (* `toCsr d` freezes `d` into a canonical CSR `SparseMat.t`. *)
    val toCsr : 'a t -> 'a SparseMat.t

    (* `toCsc d` freezes `d` into a canonical CSC `SparseMat.t`. *)
    val toCsc : 'a t -> 'a SparseMat.t

    (* `toCoo d` freezes `d` into a COO `SparseMat.t`. *)
    val toCoo : 'a t -> 'a SparseMat.t
  end

  (* Row-based List-of-Lists mutable sparse builder efficient for row-by-row incremental construction. *)
  structure Lil :
  sig
    (* Mutable row-sorted list-of-lists builder for element type `'a`. *)
    type 'a t

    (* `create dt (rows, cols)` creates an empty LIL builder of dtype `dt` and shape `(rows, cols)`.

       Raises: `SparseError.SparseError` if dimensions are negative or exceed limits. *)
    val create : 'a TensorDtype.dtype -> int * int -> 'a t

    (* `get (l, r, c)` returns the entry at `(r, c)` or zero if absent.

       Raises: `SparseError.SparseError` (`IndexOutOfBounds`) if `(r, c)` is out of bounds. *)
    val get : 'a t * int * int -> 'a

    (* `set (l, r, c, v)` inserts or replaces `(r, c)` with `v` in sorted row `r`.

       Raises: `SparseError.SparseError` (`IndexOutOfBounds` or `LimitExceeded`). *)
    val set : 'a t * int * int * 'a -> unit

    (* `rowEntries (l, r)` returns the stored `(col, val)` pairs of row `r` in ascending column order.

       Raises: `SparseError.SparseError` (`IndexOutOfBounds`) if `r` is out of bounds. *)
    val rowEntries : 'a t * int -> (int * 'a) list

    (* `setRow (l, r, entries)` replaces row `r` with `(col, val)` pairs sorted by column.

       Raises: `SparseError.SparseError` (`IndexOutOfBounds` or `LimitExceeded`). *)
    val setRow : 'a t * int * (int * 'a) list -> unit

    (* `nnz l` returns the total number of entries currently stored in `l`. *)
    val nnz : 'a t -> int

    (* `toCsr l` freezes `l` into a canonical CSR `SparseMat.t`. *)
    val toCsr : 'a t -> 'a SparseMat.t

    (* `toCsc l` freezes `l` into a canonical CSC `SparseMat.t`. *)
    val toCsc : 'a t -> 'a SparseMat.t
  end
end
