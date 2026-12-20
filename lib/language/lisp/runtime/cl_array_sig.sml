(* Specialized packed and general multi-dimensional Common Lisp arrays: `BIT`
   (`Word8Array`), `(UNSIGNED-BYTE 8)` (`Word8Array`), `CHARACTER` (`int array`),
   `DOUBLE-FLOAT` (`RealArray`), and `T` (`cl_val array`), with fill-pointers,
   adjustability, displacement, `adjust-array`, and all 16 `bit-*` boolean ops
   (docs/plans/language/lisp.md, M7, M15).

   Area: Compiler and languages *)
signature CL_ARRAY =
sig
  (* Target selector for destructive or allocating `bit-*` operations. *)
  datatype bit_target =
      BitFresh                 (* allocate a fresh result bit array *)
    | BitInPlace               (* write result into the first input array *)
    | BitInto of ClVal.cl_array (* write result into the specified array *)

  (* ---- Constructors ---- *)

  (* `makeArray spec` constructs a rank >= 0 specialized or general array.

     Raises: `ClControl.ClCondition` on invalid dimensions, fill-pointer, or
     displacement bounds. *)
  val makeArray : {
    dims : int list,
    elemType : ClVal.cl_array_elem_type,
    initialElement : ClVal.cl_val option,
    initialContents : ClVal.cl_val option,
    fillPtr : int option,
    adjustable : bool,
    displacedTo : ClVal.cl_array option,
    displacedOffset : int
  } -> ClVal.cl_array

  (* `makeString (len, fillCp)` constructs a mutable `CHARACTER` vector of length `len`. *)
  val makeString : int * int -> ClVal.cl_array

  (* `stringFromUtf8 s` creates a mutable `CHARACTER` vector from UTF-8 string `s`. *)
  val stringFromUtf8 : string -> ClVal.cl_array

  (* `stringToUtf8 a` encodes active characters of `a` into a UTF-8 string. *)
  val stringToUtf8 : ClVal.cl_array -> string

  (* `makeBitVector bits` creates a packed `BIT` vector from `bits`. *)
  val makeBitVector : bool list -> ClVal.cl_array

  (* `makeVector elems` creates a general `T` simple vector from `elems`. *)
  val makeVector : ClVal.cl_val list -> ClVal.cl_array

  (* ---- Predicates and metadata ---- *)

  (* `isVector a` returns `true` iff `a` has rank `1`. *)
  val isVector : ClVal.cl_array -> bool

  (* `isSimpleArray a` returns `true` iff `a` has no fill-pointer, is not adjustable, and is not displaced. *)
  val isSimpleArray : ClVal.cl_array -> bool

  (* `isString a` returns `true` iff `a` is a rank-1 `CHARACTER` array. *)
  val isString : ClVal.cl_array -> bool

  (* `isBitVector a` returns `true` iff `a` is a rank-1 `BIT` array. *)
  val isBitVector : ClVal.cl_array -> bool

  (* `elemType a` returns the specialized `cl_array_elem_type` of `a`. *)
  val elemType : ClVal.cl_array -> ClVal.cl_array_elem_type

  (* `rank a` returns the number of dimensions of `a`. *)
  val rank : ClVal.cl_array -> int

  (* `dimensions a` returns the dimension list of `a`. *)
  val dimensions : ClVal.cl_array -> int list

  (* `dimension (a, axis)` returns the size of `axis` of `a`.

     Raises: `ClControl.ClCondition` if `axis` is out of range. *)
  val dimension : ClVal.cl_array * int -> int

  (* `totalSize a` returns the total number of elements of `a`. *)
  val totalSize : ClVal.cl_array -> int

  (* `length a` returns the active length of vector `a` (respecting `fill-pointer`). *)
  val length : ClVal.cl_array -> int

  (* `hasFillPointer a` returns `true` iff `a` has a fill-pointer. *)
  val hasFillPointer : ClVal.cl_array -> bool

  (* `fillPointer a` returns the current fill-pointer of `a`.

     Raises: `ClControl.ClCondition` if `a` has no fill-pointer. *)
  val fillPointer : ClVal.cl_array -> int

  (* `setFillPointer (a, fp)` sets the fill-pointer of `a` to `fp`.

     Raises: `ClControl.ClCondition` if `a` has no fill-pointer or `fp` is out of bounds. *)
  val setFillPointer : ClVal.cl_array * int -> int

  (* `adjustableP a` returns `true` iff `a` is adjustable. *)
  val adjustableP : ClVal.cl_array -> bool

  (* `displacement a` returns `(displacedTo, displacedOffset)` of `a`. *)
  val displacement : ClVal.cl_array -> ClVal.cl_array option * int

  (* ---- Indexing, mutation, fill-pointer ops, and adjust-array ---- *)

  (* `rowMajorIndex (a, subscripts)` computes the row-major linear index for `subscripts`.

     Raises: `ClControl.ClCondition` on rank mismatch or out-of-bounds subscript. *)
  val rowMajorIndex : ClVal.cl_array * int list -> int

  (* `rowMajorAref (a, idx)` reads element at linear row-major index `idx` (following displacement). *)
  val rowMajorAref : ClVal.cl_array * int -> ClVal.cl_val

  (* `rowMajorAset (a, idx, v)` writes `v` at linear row-major index `idx` (following displacement). *)
  val rowMajorAset : ClVal.cl_array * int * ClVal.cl_val -> ClVal.cl_val

  (* `aref (a, subscripts)` reads the element at `subscripts`. *)
  val aref : ClVal.cl_array * int list -> ClVal.cl_val

  (* `aset (a, subscripts, v)` writes `v` at `subscripts` and returns `v`. *)
  val aset : ClVal.cl_array * int list * ClVal.cl_val -> ClVal.cl_val

  (* `vectorPush (v, a)` appends `v` at the fill-pointer if room remains, returning old pointer or `NONE`. *)
  val vectorPush : ClVal.cl_val * ClVal.cl_array -> int option

  (* `vectorPushExtend (v, a, extOpt)` appends `v` at the fill-pointer, growing `a` if full. *)
  val vectorPushExtend : ClVal.cl_val * ClVal.cl_array * int option -> int

  (* `vectorPop a` decrements the fill-pointer and returns the popped element. *)
  val vectorPop : ClVal.cl_array -> ClVal.cl_val

  (* `adjustArray (a, spec)` resizes or re-displaces `a`, returning the adjusted array. *)
  val adjustArray : ClVal.cl_array * {
    dims : int list,
    initialElement : ClVal.cl_val option,
    initialContents : ClVal.cl_val option,
    fillPtr : int option option,
    displacedTo : ClVal.cl_array option,
    displacedOffset : int
  } -> ClVal.cl_array

  (* ---- Bit-array boolean operations (all 16 ops) ---- *)

  (* `bitOp (opCode, a1, a2, target)` applies 2-input boolean op `0..15` elementwise to bit arrays. *)
  val bitOp : int * ClVal.cl_array * ClVal.cl_array * bit_target -> ClVal.cl_array

  (* `bitNot (a, target)` complements every bit of bit array `a`. *)
  val bitNot : ClVal.cl_array * bit_target -> ClVal.cl_array
end
