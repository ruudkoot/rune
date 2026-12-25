(* Static dtype witnesses, IEEE binary16 (`Float16`) and bfloat16 (`BFloat16`)
   scalars, complex scalar aliases (`complex128` definitionally equal to
   Complex.t), open boxed algebraic traits, and NEP-50 promotion rules.

   External equivalents: NumPy numpy.dtype, PyTorch torch.dtype,
   Julia element types (`Float64`, `Float32`, `Float16`, `ComplexF64`, `BigInt`, `Rational`).

   Area: Mathematics, time, and finance *)
signature TENSOR_DTYPE =
sig
  (* Exact IEEE 754-2008 binary16 (1 sign, 5 exp, 10 frac) with RNE rounding. *)
  structure Float16 :
  sig
    (* Opaque 16-bit IEEE-754 binary16 scalar admitting bit-pattern equality. *)
    eqtype t

    (* Positive zero (`0x0000`). *)
    val zero : t

    (* One (`1.0`, `0x3C00`). *)
    val one : t

    (* `fromBits w` wraps raw IEEE-754 binary16 bits `w` as a `Float16.t`. *)
    val fromBits : Word16.word -> t

    (* `toBits x` returns the raw 16-bit IEEE-754 binary16 representation of `x`. *)
    val toBits : t -> Word16.word

    (* `fromReal x` converts binary64 `x` directly to `Float16.t` in a single RNE step. *)
    val fromReal : real -> t

    (* `toReal x` widens `Float16.t` `x` losslessly to binary64 `real`. *)
    val toReal : t -> real

    (* `fromReal32 x` converts binary32 `x` directly to `Float16.t` in a single RNE step. *)
    val fromReal32 : Real32.real -> t

    (* `toReal32 x` widens `Float16.t` `x` losslessly to `Real32.real`. *)
    val toReal32 : t -> Real32.real

    (* `isNan x` returns `true` iff `x` is an IEEE-754 binary16 NaN. *)
    val isNan : t -> bool

    (* `isFinite x` returns `true` iff `x` is neither infinite nor NaN. *)
    val isFinite : t -> bool

    (* `toString x` formats `x` as a decimal or non-finite string. *)
    val toString : t -> string
  end

  (* Brain floating point 16 (1 sign, 8 exp, 7 frac) with single-step RNE rounding. *)
  structure BFloat16 :
  sig
    (* Opaque 16-bit bfloat16 scalar admitting bit-pattern equality. *)
    eqtype t

    (* Positive zero (`0x0000`). *)
    val zero : t

    (* One (`1.0`, `0x3F80`). *)
    val one : t

    (* `fromBits w` wraps raw 16-bit bfloat16 bits `w` as a `BFloat16.t`. *)
    val fromBits : Word16.word -> t

    (* `toBits x` returns the raw 16-bit bfloat16 representation of `x`. *)
    val toBits : t -> Word16.word

    (* `fromReal x` converts binary64 `x` directly to `BFloat16.t` in a single RNE step. *)
    val fromReal : real -> t

    (* `toReal x` widens `BFloat16.t` `x` losslessly to binary64 `real`. *)
    val toReal : t -> real

    (* `fromReal32 x` converts binary32 `x` to `BFloat16.t` with RNE rounding. *)
    val fromReal32 : Real32.real -> t

    (* `toReal32 x` widens `BFloat16.t` `x` losslessly to `Real32.real`. *)
    val toReal32 : t -> Real32.real

    (* `isNan x` returns `true` iff `x` is a bfloat16 NaN. *)
    val isNan : t -> bool

    (* `isFinite x` returns `true` iff `x` is neither infinite nor NaN. *)
    val isFinite : t -> bool

    (* `toString x` formats `x` as a decimal or non-finite string. *)
    val toString : t -> string
  end

  (* Double-precision complex scalar, definitionally identical to Complex.t in `lib/math`. *)
  type complex128 = {re : real, im : real}

  (* Single-precision complex scalar (`2 x Real32.real`, matching BLAS `c*`). *)
  type complex64 = {re : Real32.real, im : Real32.real}

  (* Commutative or non-commutative ring operations dictionary for open boxed dtypes. *)
  type 'a ring_ops = {
    zero : 'a,
    one : 'a,
    add : 'a * 'a -> 'a,
    sub : 'a * 'a -> 'a,
    mul : 'a * 'a -> 'a,
    neg : 'a -> 'a,
    eq : 'a * 'a -> bool,
    toString : 'a -> string
  }

  (* Field operations dictionary extending `'a ring_ops` for exact/boxed division and norms. *)
  type 'a field_ops = {
    ring : 'a ring_ops,
    div : 'a * 'a -> 'a,
    inv : 'a -> 'a,
    isZero : 'a -> bool,
    abs : ('a -> real) option
  }

  (* Total ordering operations dictionary for sorting, `min`, and `max` on boxed dtypes. *)
  type 'a ord_ops = {
    compare : 'a * 'a -> order,
    eq : 'a * 'a -> bool,
    toString : 'a -> string
  }

  (* Descriptor record for constructing a custom boxed dtype witness via `boxed`. *)
  type 'a custom_ops = {
    name : string,
    zero : 'a,
    exact : bool,
    ring : 'a ring_ops option,
    field : 'a field_ops option,
    ord : 'a ord_ops option,
    toString : 'a -> string
  }

  (* Canonical runtime dtype identifier; custom boxed dtypes carry generative prism IDs. *)
  datatype dtype_id =
      F64                                                  (* 64-bit IEEE binary64 `real`. *)
    | F32                                                  (* 32-bit IEEE binary32 `Real32.real`. *)
    | F16                                                  (* 16-bit IEEE binary16 `Float16.t`. *)
    | BF16                                                 (* 16-bit brain float `BFloat16.t`. *)
    | C128                                                 (* 128-bit double-precision complex `complex128`. *)
    | C64                                                  (* 64-bit single-precision complex `complex64`. *)
    | I64                                                  (* 64-bit signed integer `Int64.int`. *)
    | I32                                                  (* 32-bit signed integer `Int32.int`. *)
    | I16                                                  (* 16-bit signed integer `Int16.int`. *)
    | I8                                                   (* 8-bit signed integer `Int8.int`. *)
    | U64                                                  (* 64-bit unsigned word `Word64.word`. *)
    | U32                                                  (* 32-bit unsigned word `Word32.word`. *)
    | U16                                                  (* 16-bit unsigned word `Word16.word`. *)
    | U8                                                   (* 8-bit unsigned byte `Word8.word`. *)
    | Bool                                                 (* Boolean mask stored as 1 byte per element. *)
    | IntInf                                               (* Arbitrary-precision integer `IntInf.int`. *)
    | Rational                                             (* Canonical exact rational `Rational.t`. *)
    | Boxed of {id : int, name : string, exact : bool}     (* Open boxed type with generative prism ID and exactness flag. *)

  (* Typed element witness linking static SML type `'a` to unboxed or boxed storage. *)
  type 'a dtype

  (* ---- Built-In Hardware & Exact Witnesses ---- *)

  (* Witness for 64-bit IEEE binary64 `real` backed by `RealVector`/`RealArray`. *)
  val f64 : real dtype

  (* Witness for 32-bit IEEE binary32 `Real32.real` packed in little-endian bytes. *)
  val f32 : Real32.real dtype

  (* Witness for 16-bit IEEE binary16 `Float16.t` packed in little-endian bytes. *)
  val f16 : Float16.t dtype

  (* Witness for 16-bit bfloat16 `BFloat16.t` packed in little-endian bytes. *)
  val bf16 : BFloat16.t dtype

  (* Witness for 128-bit complex `complex128` stored as interleaved `RealVector`/`RealArray` pairs. *)
  val c128 : complex128 dtype

  (* Witness for 64-bit complex `complex64` stored as interleaved little-endian binary32 pairs. *)
  val c64 : complex64 dtype

  (* Witness for 64-bit signed integer `Int64.int`. *)
  val i64 : Int64.int dtype

  (* Witness for 32-bit signed integer `Int32.int`. *)
  val i32 : Int32.int dtype

  (* Witness for 16-bit signed integer `Int16.int`. *)
  val i16 : Int16.int dtype

  (* Witness for 8-bit signed integer `Int8.int`. *)
  val i8 : Int8.int dtype

  (* Witness for 64-bit unsigned word `Word64.word`. *)
  val u64 : Word64.word dtype

  (* Witness for 32-bit unsigned word `Word32.word`. *)
  val u32 : Word32.word dtype

  (* Witness for 16-bit unsigned word `Word16.word`. *)
  val u16 : Word16.word dtype

  (* Witness for 8-bit unsigned byte `Word8.word`. *)
  val u8 : Word8.word dtype

  (* Witness for `bool` stored as 1 byte per element (`0w0`/`0w1`) for O(1) strided views. *)
  val bool : bool dtype

  (* Witness for exact arbitrary-precision `IntInf.int` stored in boxed vectors. *)
  val intInf : IntInf.int dtype

  (* Witness for exact `Rational.t` stored in boxed vectors. *)
  val rational : Rational.t dtype

  (* ---- Open Boxed / Algebraic Witnesses (Generative Prism IDs) ---- *)

  (* `boxed ops` creates a generative open boxed witness with custom traits `ops`. *)
  val boxed : 'a custom_ops -> 'a dtype

  (* `ring (name, ops)` creates a generative non-exact ring-equipped boxed witness named `name`. *)
  val ring : string * 'a ring_ops -> 'a dtype

  (* `field (name, ops)` creates a generative non-exact field-equipped boxed witness named `name`. *)
  val field : string * 'a field_ops -> 'a dtype

  (* `exactRing (name, ops)` creates a generative exact algebraic ring-equipped boxed witness named `name`. *)
  val exactRing : string * 'a ring_ops -> 'a dtype

  (* `exactField (name, ops)` creates a generative exact algebraic field-equipped boxed witness named `name`. *)
  val exactField : string * 'a field_ops -> 'a dtype

  (* ---- Metadata, Queries & NEP-50 Promotion ---- *)

  (* `id dt` returns the `dtype_id` of witness `dt`. *)
  val id : 'a dtype -> dtype_id

  (* `name dt` returns the human-readable dtype name of witness `dt`. *)
  val name : 'a dtype -> string

  (* `idName d` returns the canonical string name of runtime identifier `d`. *)
  val idName : dtype_id -> string

  (* `itemSize d` returns `SOME bytes` for unboxed hardware dtypes or `NONE` for boxed dtypes. *)
  val itemSize : dtype_id -> int option

  (* `isFloat d` returns `true` iff `d` is a real floating-point dtype (`F64`, `F32`, `F16`, `BF16`). *)
  val isFloat : dtype_id -> bool

  (* `isComplex d` returns `true` iff `d` is a complex floating-point dtype (`C128`, `C64`). *)
  val isComplex : dtype_id -> bool

  (* `isSignedInt d` returns `true` iff `d` is a signed integer dtype (`I8`..`I64` or `IntInf`). *)
  val isSignedInt : dtype_id -> bool

  (* `isUnsignedInt d` returns `true` iff `d` is an unsigned integer dtype (`U8`..`U64`). *)
  val isUnsignedInt : dtype_id -> bool

  (* `isInt d` returns `true` iff `d` is any signed or unsigned integer dtype. *)
  val isInt : dtype_id -> bool

  (* `isBool d` returns `true` iff `d` is `Bool`. *)
  val isBool : dtype_id -> bool

  (* `isExact d` returns `true` iff `d` is `IntInf`, `Rational`, or a `Boxed` witness with `exact = true`. *)
  val isExact : dtype_id -> bool

  (* `isUnboxed d` returns `true` iff `d` uses unboxed `RealVector` or `Word8Vector` storage. *)
  val isUnboxed : dtype_id -> bool

  (* `ringOps dt` returns `SOME ops` if `dt` supports ring arithmetic, else `NONE`. *)
  val ringOps : 'a dtype -> 'a ring_ops option

  (* `fieldOps dt` returns `SOME ops` if `dt` supports field division, else `NONE`. *)
  val fieldOps : 'a dtype -> 'a field_ops option

  (* `ordOps dt` returns `SOME ops` if `dt` supports total ordering, else `NONE`. *)
  val ordOps : 'a dtype -> 'a ord_ops option

  (* `zeroOf dt` returns the zero (or default) element value of `dt`. *)
  val zeroOf : 'a dtype -> 'a

  (* `formatElem dt x` formats element `x` using `dt`'s formatter. *)
  val formatElem : 'a dtype -> 'a -> string

  (* `promoteId (a, b)` computes the NEP-50 common dtype for `a` and `b`, or `NONE` if incompatible. *)
  val promoteId : dtype_id * dtype_id -> dtype_id option

  (* `canSafeCast (src, dst)` returns `true` iff values of `src` embed losslessly into `dst`. *)
  val canSafeCast : dtype_id * dtype_id -> bool
end
