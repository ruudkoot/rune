(* Static dtype witnesses, IEEE binary16 (`Float16`) and bfloat16 (`BFloat16`)
   scalars, complex scalar aliases, open boxed algebraic traits, and NEP-50
   promotion rules.

   Implements: TENSOR_DTYPE *)

structure TensorDtypeInternal :>
sig
  structure Float16 :
  sig
    eqtype t
    val zero : t
    val one : t
    val fromBits : Word16.word -> t
    val toBits : t -> Word16.word
    val fromReal : real -> t
    val toReal : t -> real
    val fromReal32 : Real32.real -> t
    val toReal32 : t -> Real32.real
    val isNan : t -> bool
    val isFinite : t -> bool
    val toString : t -> string
  end
  structure BFloat16 :
  sig
    eqtype t
    val zero : t
    val one : t
    val fromBits : Word16.word -> t
    val toBits : t -> Word16.word
    val fromReal : real -> t
    val toReal : t -> real
    val fromReal32 : Real32.real -> t
    val toReal32 : t -> Real32.real
    val isNan : t -> bool
    val isFinite : t -> bool
    val toString : t -> string
  end

  type complex128 = {re : real, im : real}
  type complex64 = {re : Real32.real, im : Real32.real}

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

  type 'a field_ops = {
    ring : 'a ring_ops,
    div : 'a * 'a -> 'a,
    inv : 'a -> 'a,
    isZero : 'a -> bool,
    abs : ('a -> real) option
  }

  type 'a ord_ops = {
    compare : 'a * 'a -> order,
    eq : 'a * 'a -> bool,
    toString : 'a -> string
  }

  type 'a custom_ops = {
    name : string,
    zero : 'a,
    exact : bool,
    ring : 'a ring_ops option,
    field : 'a field_ops option,
    ord : 'a ord_ops option,
    toString : 'a -> string
  }

  datatype dtype_id =
      F64 | F32 | F16 | BF16
    | C128 | C64
    | I64 | I32 | I16 | I8
    | U64 | U32 | U16 | U8
    | Bool
    | IntInf
    | Rational
    | Boxed of {id : int, name : string, exact : bool}

  datatype vec_store =
      SReal64 of RealVector.vector
    | SBytes of Word8Vector.vector
    | SBoxed of exn

  datatype mut_store =
      MReal64 of RealArray.array
    | MBytes of Word8Array.array
    | MBoxed of exn

  type 'a dtype

  val f64 : real dtype
  val f32 : Real32.real dtype
  val f16 : Float16.t dtype
  val bf16 : BFloat16.t dtype
  val c128 : complex128 dtype
  val c64 : complex64 dtype
  val i64 : Int64.int dtype
  val i32 : Int32.int dtype
  val i16 : Int16.int dtype
  val i8 : Int8.int dtype
  val u64 : Word64.word dtype
  val u32 : Word32.word dtype
  val u16 : Word16.word dtype
  val u8 : Word8.word dtype
  val bool : bool dtype
  val intInf : IntInf.int dtype
  val rational : Rational.t dtype

  val boxed : 'a custom_ops -> 'a dtype
  val ring : string * 'a ring_ops -> 'a dtype
  val field : string * 'a field_ops -> 'a dtype
  val exactRing : string * 'a ring_ops -> 'a dtype
  val exactField : string * 'a field_ops -> 'a dtype

  val id : 'a dtype -> dtype_id
  val name : 'a dtype -> string
  val idName : dtype_id -> string
  val itemSize : dtype_id -> int option
  val isFloat : dtype_id -> bool
  val isComplex : dtype_id -> bool
  val isSignedInt : dtype_id -> bool
  val isUnsignedInt : dtype_id -> bool
  val isInt : dtype_id -> bool
  val isBool : dtype_id -> bool
  val isExact : dtype_id -> bool
  val isUnboxed : dtype_id -> bool
  val ringOps : 'a dtype -> 'a ring_ops option
  val fieldOps : 'a dtype -> 'a field_ops option
  val ordOps : 'a dtype -> 'a ord_ops option
  val zeroOf : 'a dtype -> 'a
  val formatElem : 'a dtype -> 'a -> string
  val promoteId : dtype_id * dtype_id -> dtype_id option
  val canSafeCast : dtype_id * dtype_id -> bool

  (* ---- Internal Storage & Conversion Operations ---- *)
  val oneOf : 'a dtype -> 'a option
  val allocVec : 'a dtype -> int * 'a -> vec_store
  val tabVec : 'a dtype -> int * (int -> 'a) -> vec_store
  val fromListVec : 'a dtype -> 'a list -> vec_store
  val fromVecVec : 'a dtype -> 'a vector -> vec_store
  val subVec : 'a dtype -> vec_store * int -> 'a
  val allocArr : 'a dtype -> int * 'a -> mut_store
  val subArr : 'a dtype -> mut_store * int -> 'a
  val updateArr : 'a dtype -> mut_store * int * 'a -> unit
  val freezeArr : 'a dtype -> mut_store -> vec_store
  val thawVec : 'a dtype -> vec_store -> mut_store
  val storeCap : dtype_id -> vec_store -> int
  val mutCap : dtype_id -> mut_store -> int
  val packBoxed : 'a dtype -> 'a vector -> exn
  val unpackBoxed : 'a dtype -> exn -> 'a vector option
  val packBoxedArr : 'a dtype -> 'a array -> exn
  val unpackBoxedArr : 'a dtype -> exn -> 'a array option

  val toRealOpt : 'a dtype -> ('a -> real) option
  val fromRealOpt : 'a dtype -> (real -> 'a) option
  val toC128Opt : 'a dtype -> ('a -> complex128) option
  val fromC128Opt : 'a dtype -> (complex128 -> 'a) option
  val toIntInfOpt : 'a dtype -> ('a -> IntInf.int) option
  val fromIntInfOpt : 'a dtype -> (IntInf.int -> 'a) option
  val toBoolOpt : 'a dtype -> ('a -> bool) option
  val fromBoolOpt : 'a dtype -> (bool -> 'a) option
  val toRationalOpt : 'a dtype -> ('a -> Rational.t) option
  val fromRationalOpt : 'a dtype -> (Rational.t -> 'a) option
end where type Float16.t = TensorFloat16.Float16.t
    where type BFloat16.t = TensorFloat16.BFloat16.t =
struct
  structure Float16 = TensorFloat16.Float16
  structure BFloat16 = TensorFloat16.BFloat16

  type complex128 = {re : real, im : real}
  type complex64 = {re : Real32.real, im : Real32.real}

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

  type 'a field_ops = {
    ring : 'a ring_ops,
    div : 'a * 'a -> 'a,
    inv : 'a -> 'a,
    isZero : 'a -> bool,
    abs : ('a -> real) option
  }

  type 'a ord_ops = {
    compare : 'a * 'a -> order,
    eq : 'a * 'a -> bool,
    toString : 'a -> string
  }

  type 'a custom_ops = {
    name : string,
    zero : 'a,
    exact : bool,
    ring : 'a ring_ops option,
    field : 'a field_ops option,
    ord : 'a ord_ops option,
    toString : 'a -> string
  }

  datatype dtype_id =
      F64 | F32 | F16 | BF16
    | C128 | C64
    | I64 | I32 | I16 | I8
    | U64 | U32 | U16 | U8
    | Bool
    | IntInf
    | Rational
    | Boxed of {id : int, name : string, exact : bool}

  datatype vec_store =
      SReal64 of RealVector.vector
    | SBytes of Word8Vector.vector
    | SBoxed of exn

  datatype mut_store =
      MReal64 of RealArray.array
    | MBytes of Word8Array.array
    | MBoxed of exn

  type 'a dtype = {
    id : dtype_id,
    name : string,
    zero : 'a,
    one : 'a option,
    ring : 'a ring_ops option,
    field : 'a field_ops option,
    ord : 'a ord_ops option,
    toString : 'a -> string,
    allocVec : int * 'a -> vec_store,
    tabVec : int * (int -> 'a) -> vec_store,
    fromListVec : 'a list -> vec_store,
    fromVecVec : 'a vector -> vec_store,
    subVec : vec_store * int -> 'a,
    allocArr : int * 'a -> mut_store,
    subArr : mut_store * int -> 'a,
    updateArr : mut_store * int * 'a -> unit,
    freezeArr : mut_store -> vec_store,
    thawVec : vec_store -> mut_store,
    packBoxed : 'a vector -> exn,
    unpackBoxed : exn -> 'a vector option,
    packBoxedArr : 'a array -> exn,
    unpackBoxedArr : exn -> 'a array option,
    toReal : ('a -> real) option,
    fromReal : (real -> 'a) option,
    toC128 : ('a -> complex128) option,
    fromC128 : (complex128 -> 'a) option,
    toIntInf : ('a -> IntInf.int) option,
    fromIntInf : (IntInf.int -> 'a) option,
    toBool : ('a -> bool) option,
    fromBool : (bool -> 'a) option,
    toRational : ('a -> Rational.t) option,
    fromRational : (Rational.t -> 'a) option
  }

  local
    val nextId = ref 1
  in
    fun allocBoxedId () : int =
      let
        val n = !nextId
      in
        nextId := n + 1;
        n
      end
  end

  fun idName (d : dtype_id) : string =
    case d of
      F64 => "float64"
    | F32 => "float32"
    | F16 => "float16"
    | BF16 => "bfloat16"
    | C128 => "complex128"
    | C64 => "complex64"
    | I64 => "int64"
    | I32 => "int32"
    | I16 => "int16"
    | I8 => "int8"
    | U64 => "uint64"
    | U32 => "uint32"
    | U16 => "uint16"
    | U8 => "uint8"
    | Bool => "bool"
    | IntInf => "intinf"
    | Rational => "rational"
    | Boxed {name, ...} => name

  fun itemSize (d : dtype_id) : int option =
    case d of
      F64 => SOME 8
    | F32 => SOME 4
    | F16 => SOME 2
    | BF16 => SOME 2
    | C128 => SOME 16
    | C64 => SOME 8
    | I64 => SOME 8
    | I32 => SOME 4
    | I16 => SOME 2
    | I8 => SOME 1
    | U64 => SOME 8
    | U32 => SOME 4
    | U16 => SOME 2
    | U8 => SOME 1
    | Bool => SOME 1
    | IntInf => NONE
    | Rational => NONE
    | Boxed _ => NONE

  fun isFloat (d : dtype_id) : bool =
    case d of
      F64 => true | F32 => true | F16 => true | BF16 => true
    | _ => false

  fun isComplex (d : dtype_id) : bool =
    case d of
      C128 => true | C64 => true
    | _ => false

  fun isSignedInt (d : dtype_id) : bool =
    case d of
      I64 => true | I32 => true | I16 => true | I8 => true | IntInf => true
    | _ => false

  fun isUnsignedInt (d : dtype_id) : bool =
    case d of
      U64 => true | U32 => true | U16 => true | U8 => true
    | _ => false

  fun isInt (d : dtype_id) : bool =
    isSignedInt d orelse isUnsignedInt d

  fun isBool (d : dtype_id) : bool =
    case d of Bool => true | _ => false

  fun isExact (d : dtype_id) : bool =
    case d of
      IntInf => true | Rational => true | Boxed {exact, ...} => exact
    | _ => false

  fun isUnboxed (d : dtype_id) : bool =
    Option.isSome (itemSize d)

  fun storeCap (d : dtype_id) (s : vec_store) : int =
    case s of
      SReal64 v =>
        (case d of
           C128 => RealVector.length v div 2
         | _ => RealVector.length v)
    | SBytes v =>
        (case itemSize d of
           SOME sz => Word8Vector.length v div sz
         | NONE => 0)
    | SBoxed _ => 0

  fun mutCap (d : dtype_id) (m : mut_store) : int =
    case m of
      MReal64 a =>
        (case d of
           C128 => RealArray.length a div 2
         | _ => RealArray.length a)
    | MBytes a =>
        (case itemSize d of
           SOME sz => Word8Array.length a div sz
         | NONE => 0)
    | MBoxed _ => 0

  (* ---- Byte-Store Helpers ---- *)

  fun mkBytesVec (itemBytes : int, n : int, put : Word8Array.array * int * 'a -> unit, tab : int -> 'a) : vec_store =
    let
      val a = Word8Array.array (n * itemBytes, 0w0)
      fun loop i =
        if i >= n then ()
        else (put (a, i * itemBytes, tab i); loop (i + 1))
      val () = loop 0
    in
      SBytes (Word8Array.vector a)
    end

  fun mkBytesVecList (itemBytes : int, xs : 'a list, put : Word8Array.array * int * 'a -> unit) : vec_store =
    let
      val n = List.length xs
      val a = Word8Array.array (n * itemBytes, 0w0)
      fun loop (_, []) = ()
        | loop (i, x :: rest) = (put (a, i * itemBytes, x); loop (i + 1, rest))
      val () = loop (0, xs)
    in
      SBytes (Word8Array.vector a)
    end

  fun mkBytesVecFromVec (itemBytes : int, v : 'a vector, put : Word8Array.array * int * 'a -> unit) : vec_store =
    let
      val n = Vector.length v
      val a = Word8Array.array (n * itemBytes, 0w0)
      fun loop i =
        if i >= n then ()
        else (put (a, i * itemBytes, Vector.sub (v, i)); loop (i + 1))
      val () = loop 0
    in
      SBytes (Word8Array.vector a)
    end

  fun mkBytesArr (itemBytes : int, n : int, x : 'a, put : Word8Array.array * int * 'a -> unit) : mut_store =
    let
      val a = Word8Array.array (n * itemBytes, 0w0)
      fun loop i =
        if i >= n then ()
        else (put (a, i * itemBytes, x); loop (i + 1))
      val () = loop 0
    in
      MBytes a
    end

  fun freezeBytes (MBytes a) : vec_store = SBytes (Word8Array.vector a)
    | freezeBytes _ = TensorError.fail (TensorError.DtypeMismatch, "expected byte backing store")

  fun thawBytes (SBytes v) : mut_store =
    let
      val n = Word8Vector.length v
      val a = Word8Array.array (n, 0w0)
      val () = Word8Array.copyVec {src = v, dst = a, di = 0}
    in
      MBytes a
    end
    | thawBytes _ = TensorError.fail (TensorError.DtypeMismatch, "expected byte backing store")

  fun noBoxedVec _ = TensorError.fail (TensorError.UnsupportedDtype, "unboxed dtype has no boxed vector")
  fun noUnpack _ = NONE

  (* ---- Complex Arithmetic Helpers ---- *)

  fun hypot (a : real, b : real) : real =
    let
      val aa = Real.abs a
      val bb = Real.abs b
    in
      if not (Real.isFinite aa) orelse not (Real.isFinite bb) then
        if Real.isNan aa orelse Real.isNan bb then Real.posInf - Real.posInf
        else Real.posInf
      else if aa < bb then
        if Real.== (bb, 0.0) then 0.0
        else let val r = aa / bb in bb * Math.sqrt (1.0 + r * r) end
      else
        if Real.== (aa, 0.0) then 0.0
        else let val r = bb / aa in aa * Math.sqrt (1.0 + r * r) end
    end

  fun ldexp (x : real, e : int) : real =
    Real.fromManExp {man = x, exp = e}

  fun c128Div ({re = a, im = b} : complex128, {re = c, im = d} : complex128) : complex128 =
    let
      val ac = Real.abs c
      val ad = Real.abs d
      val cInf = not (Real.isFinite c) andalso not (Real.isNan c)
      val dInf = not (Real.isFinite d) andalso not (Real.isNan d)
    in
      if (cInf orelse dInf) andalso Real.isFinite a andalso Real.isFinite b then
        let
          val sc = if cInf then Real.copySign (1.0, c) else 0.0
          val sd = if dInf then Real.copySign (1.0, d) else 0.0
        in
          {re = 0.0 * (a * sc + b * sd), im = 0.0 * (b * sc - a * sd)}
        end
      else if Real.== (c, 0.0) andalso Real.== (d, 0.0) then
        if Real.isNan a andalso Real.isNan b then {re = a, im = b}
        else
          let
            val sc = Real.copySign (Real.posInf, c)
          in
            {re = sc * a, im = sc * b}
          end
      else if Real.isNan a orelse Real.isNan b orelse Real.isNan c orelse Real.isNan d then
        let val qn = 0.0 / 0.0 in {re = qn, im = qn} end
      else
        let
          val mc = Real.max (ac, ad)
          val (c', d', ec) =
            if Real.isFinite mc andalso (mc > 1.0e150 orelse (mc > 0.0 andalso mc < 1.0e~150)) then
              let val e = #exp (Real.toManExp mc)
              in (ldexp (c, ~e), ldexp (d, ~e), e) end
            else (c, d, 0)
          val (a', b', ea) =
            if Real.isFinite a andalso Real.isFinite b then
              let
                val ma = Real.max (Real.abs a, Real.abs b)
              in
                if ma > 1.0e150 orelse (ma > 0.0 andalso ma < 1.0e~150) then
                  let val e = #exp (Real.toManExp ma)
                  in (ldexp (a, ~e), ldexp (b, ~e), e) end
                else (a, b, 0)
              end
            else (a, b, 0)
          val (qr, qi) =
            if Real.abs d' <= Real.abs c' then
              let
                val r = d' / c'
                val den = c' + d' * r
              in
                ((a' + b' * r) / den, (b' - a' * r) / den)
              end
            else
              let
                val r = c' / d'
                val den = d' + c' * r
              in
                ((a' * r + b') / den, (b' * r - a') / den)
              end
        in
          if ea = ec then {re = qr, im = qi}
          else {re = ldexp (qr, ea - ec), im = ldexp (qi, ea - ec)}
        end
    end

  fun r32 (x : real) : Real32.real = Real32.fromLarge IEEEReal.TO_NEAREST x

  fun c64Div ({re = a, im = b} : complex64, {re = c, im = d} : complex64) : complex64 =
    let
      val res = c128Div ({re = Real32.toLarge a, im = Real32.toLarge b},
                         {re = Real32.toLarge c, im = Real32.toLarge d})
    in
      {re = r32 (#re res), im = r32 (#im res)}
    end

  fun r64ToIntInf (x : real) : IntInf.int =
    if not (Real.isFinite x) then
      TensorError.fail (TensorError.NonFiniteInput,
        "cannot convert non-finite real to integer")
    else
      Real.toLargeInt IEEEReal.TO_ZERO x

  val pow2_64 = IntInf.<< (IntInf.fromInt 1, 0w64)
  val pow2_63 = IntInf.<< (IntInf.fromInt 1, 0w63)
  fun wrapI64 (z : IntInf.int) : Int64.int =
    let val u = IntInf.mod (z, pow2_64)
    in Int64.fromLarge (if IntInf.>= (u, pow2_63) then IntInf.- (u, pow2_64) else u) end

  val pow2_32 = IntInf.<< (IntInf.fromInt 1, 0w32)
  val pow2_31 = IntInf.<< (IntInf.fromInt 1, 0w31)
  fun wrapI32 (z : IntInf.int) : Int32.int =
    let val u = IntInf.mod (z, pow2_32)
    in Int32.fromLarge (if IntInf.>= (u, pow2_31) then IntInf.- (u, pow2_32) else u) end

  val pow2_16 = IntInf.<< (IntInf.fromInt 1, 0w16)
  val pow2_15 = IntInf.<< (IntInf.fromInt 1, 0w15)
  fun wrapI16 (z : IntInf.int) : Int16.int =
    let val u = IntInf.mod (z, pow2_16)
    in Int16.fromLarge (if IntInf.>= (u, pow2_15) then IntInf.- (u, pow2_16) else u) end

  val pow2_8 = IntInf.<< (IntInf.fromInt 1, 0w8)
  val pow2_7 = IntInf.<< (IntInf.fromInt 1, 0w7)
  fun wrapI8 (z : IntInf.int) : Int8.int =
    let val u = IntInf.mod (z, pow2_8)
    in Int8.fromLarge (if IntInf.>= (u, pow2_7) then IntInf.- (u, pow2_8) else u) end

  (* ---- Built-In Dtype Witnesses ---- *)

  (* 1. F64 *)
  val f64Ring : real ring_ops = {
    zero = 0.0,
    one = 1.0,
    add = Real.+,
    sub = Real.-,
    mul = Real.*,
    neg = Real.~,
    eq = Real.==,
    toString = Real.toString
  }

  val f64Field : real field_ops = {
    ring = f64Ring,
    div = Real./,
    inv = fn x => 1.0 / x,
    isZero = fn x => Real.== (x, 0.0),
    abs = SOME Real.abs
  }

  val f64Ord : real ord_ops = {
    compare = Real.compare,
    eq = Real.==,
    toString = Real.toString
  }

  val f64 : real dtype = {
    id = F64,
    name = "float64",
    zero = 0.0,
    one = SOME 1.0,
    ring = SOME f64Ring,
    field = SOME f64Field,
    ord = SOME f64Ord,
    toString = Real.toString,
    allocVec = fn (n, x) => SReal64 (RealVector.tabulate (n, fn _ => x)),
    tabVec = fn (n, f) => SReal64 (RealVector.tabulate (n, f)),
    fromListVec = fn xs => SReal64 (RealVector.fromList xs),
    fromVecVec = fn v => SReal64 (RealVector.tabulate (Vector.length v, fn i => Vector.sub (v, i))),
    subVec = fn (SReal64 v, i) => RealVector.sub (v, i)
                | _ => TensorError.fail (TensorError.DtypeMismatch, "expected Real64 backing store"),
    allocArr = fn (n, x) => MReal64 (RealArray.array (n, x)),
    subArr = fn (MReal64 a, i) => RealArray.sub (a, i)
                | _ => TensorError.fail (TensorError.DtypeMismatch, "expected Real64 mutable store"),
    updateArr = fn (MReal64 a, i, x) => RealArray.update (a, i, x)
                   | _ => TensorError.fail (TensorError.DtypeMismatch, "expected Real64 mutable store"),
    freezeArr = fn (MReal64 a) => SReal64 (RealArray.vector a)
                   | _ => TensorError.fail (TensorError.DtypeMismatch, "expected Real64 mutable store"),
    thawVec = fn (SReal64 v) =>
                  let val a = RealArray.array (RealVector.length v, 0.0)
                  in RealArray.copyVec {src = v, dst = a, di = 0}; MReal64 a end
                | _ => TensorError.fail (TensorError.DtypeMismatch, "expected Real64 backing store"),
    packBoxed = noBoxedVec,
    unpackBoxed = noUnpack,
    packBoxedArr = noBoxedVec,
    unpackBoxedArr = noUnpack,
    toReal = SOME (fn x => x),
    fromReal = SOME (fn x => x),
    toC128 = SOME (fn x => {re = x, im = 0.0}),
    fromC128 = SOME (fn {re, ...} => re),
    toIntInf = SOME r64ToIntInf,
    fromIntInf = SOME Real.fromLargeInt,
    toBool = SOME (fn x => not (Real.== (x, 0.0))),
    fromBool = SOME (fn b => if b then 1.0 else 0.0),
    toRational = NONE,
    fromRational = SOME Rational.toReal
  }

  (* 2. F32 *)
  fun getF32Vec (SBytes v, i) = r32 (BinaryFloat.getF32LE (v, i * 4))
    | getF32Vec _ = TensorError.fail (TensorError.DtypeMismatch, "expected bytes store for float32")
  fun getF32Arr (MBytes a, i) = r32 (BinaryFloat.getF32LEArr (a, i * 4))
    | getF32Arr _ = TensorError.fail (TensorError.DtypeMismatch, "expected bytes mutable store for float32")
  fun putF32 (a, off, x : Real32.real) = BinaryFloat.setF32LE (a, off, Real32.toLarge x)
  fun setF32Arr (MBytes a, i, x) = putF32 (a, i * 4, x)
    | setF32Arr _ = TensorError.fail (TensorError.DtypeMismatch, "expected bytes mutable store for float32")

  val f32Ring : Real32.real ring_ops = {
    zero = r32 0.0,
    one = r32 1.0,
    add = Real32.+,
    sub = Real32.-,
    mul = Real32.*,
    neg = Real32.~,
    eq = Real32.==,
    toString = Real32.toString
  }
  val f32Field : Real32.real field_ops = {
    ring = f32Ring,
    div = Real32./,
    inv = fn x => Real32./ (r32 1.0, x),
    isZero = fn x => Real32.== (x, r32 0.0),
    abs = SOME (fn x => Real.abs (Real32.toLarge x))
  }
  val f32Ord : Real32.real ord_ops = {
    compare = Real32.compare,
    eq = Real32.==,
    toString = Real32.toString
  }

  val f32 : Real32.real dtype = {
    id = F32,
    name = "float32",
    zero = r32 0.0,
    one = SOME (r32 1.0),
    ring = SOME f32Ring,
    field = SOME f32Field,
    ord = SOME f32Ord,
    toString = Real32.toString,
    allocVec = fn (n, x) => mkBytesVec (4, n, putF32, fn _ => x),
    tabVec = fn (n, f) => mkBytesVec (4, n, putF32, f),
    fromListVec = fn xs => mkBytesVecList (4, xs, putF32),
    fromVecVec = fn v => mkBytesVecFromVec (4, v, putF32),
    subVec = getF32Vec,
    allocArr = fn (n, x) => mkBytesArr (4, n, x, putF32),
    subArr = getF32Arr,
    updateArr = setF32Arr,
    freezeArr = freezeBytes,
    thawVec = thawBytes,
    packBoxed = noBoxedVec,
    unpackBoxed = noUnpack,
    packBoxedArr = noBoxedVec,
    unpackBoxedArr = noUnpack,
    toReal = SOME Real32.toLarge,
    fromReal = SOME r32,
    toC128 = SOME (fn x => {re = Real32.toLarge x, im = 0.0}),
    fromC128 = SOME (fn {re, ...} => r32 re),
    toIntInf = SOME (r64ToIntInf o Real32.toLarge),
    fromIntInf = SOME (r32 o Real.fromLargeInt),
    toBool = SOME (fn x => not (Real32.== (x, r32 0.0))),
    fromBool = SOME (fn b => if b then r32 1.0 else r32 0.0),
    toRational = NONE,
    fromRational = SOME Rational.toReal32
  }

  (* 3. F16 *)
  fun getF16Vec (SBytes v, i) = Float16.fromBits (Word16.fromInt (Binary.getU16LE (v, i * 2)))
    | getF16Vec _ = TensorError.fail (TensorError.DtypeMismatch, "expected bytes store for float16")
  fun getF16Arr (MBytes a, i) = Float16.fromBits (Word16.fromInt (Binary.getU16LEArr (a, i * 2)))
    | getF16Arr _ = TensorError.fail (TensorError.DtypeMismatch, "expected bytes mutable store for float16")
  fun putF16 (a, off, x : Float16.t) = Binary.setU16LE (a, off, Word16.toInt (Float16.toBits x))
  fun setF16Arr (MBytes a, i, x) = putF16 (a, i * 2, x)
    | setF16Arr _ = TensorError.fail (TensorError.DtypeMismatch, "expected bytes mutable store for float16")

  val f16Ring : Float16.t ring_ops = {
    zero = Float16.zero,
    one = Float16.one,
    add = fn (a, b) => Float16.fromReal (Float16.toReal a + Float16.toReal b),
    sub = fn (a, b) => Float16.fromReal (Float16.toReal a - Float16.toReal b),
    mul = fn (a, b) => Float16.fromReal (Float16.toReal a * Float16.toReal b),
    neg = fn a => Float16.fromBits (Word16.xorb (Float16.toBits a, 0wx8000)),
    eq = fn (a, b) => Real.== (Float16.toReal a, Float16.toReal b),
    toString = Float16.toString
  }
  val f16Field : Float16.t field_ops = {
    ring = f16Ring,
    div = fn (a, b) => Float16.fromReal (Float16.toReal a / Float16.toReal b),
    inv = fn a => Float16.fromReal (1.0 / Float16.toReal a),
    isZero = fn a => Real.== (Float16.toReal a, 0.0),
    abs = SOME (fn a => Real.abs (Float16.toReal a))
  }
  val f16Ord : Float16.t ord_ops = {
    compare = fn (a, b) => Real.compare (Float16.toReal a, Float16.toReal b),
    eq = fn (a, b) => Real.== (Float16.toReal a, Float16.toReal b),
    toString = Float16.toString
  }

  val f16 : Float16.t dtype = {
    id = F16,
    name = "float16",
    zero = Float16.zero,
    one = SOME Float16.one,
    ring = SOME f16Ring,
    field = SOME f16Field,
    ord = SOME f16Ord,
    toString = Float16.toString,
    allocVec = fn (n, x) => mkBytesVec (2, n, putF16, fn _ => x),
    tabVec = fn (n, f) => mkBytesVec (2, n, putF16, f),
    fromListVec = fn xs => mkBytesVecList (2, xs, putF16),
    fromVecVec = fn v => mkBytesVecFromVec (2, v, putF16),
    subVec = getF16Vec,
    allocArr = fn (n, x) => mkBytesArr (2, n, x, putF16),
    subArr = getF16Arr,
    updateArr = setF16Arr,
    freezeArr = freezeBytes,
    thawVec = thawBytes,
    packBoxed = noBoxedVec,
    unpackBoxed = noUnpack,
    packBoxedArr = noBoxedVec,
    unpackBoxedArr = noUnpack,
    toReal = SOME Float16.toReal,
    fromReal = SOME Float16.fromReal,
    toC128 = SOME (fn x => {re = Float16.toReal x, im = 0.0}),
    fromC128 = SOME (fn {re, ...} => Float16.fromReal re),
    toIntInf = SOME (r64ToIntInf o Float16.toReal),
    fromIntInf = SOME (Float16.fromReal o Real.fromLargeInt),
    toBool = SOME (fn x => not (Real.== (Float16.toReal x, 0.0))),
    fromBool = SOME (fn b => if b then Float16.one else Float16.zero),
    toRational = NONE,
    fromRational = SOME (Float16.fromReal o Rational.toReal)
  }

  (* 4. BF16 *)
  fun getBF16Vec (SBytes v, i) = BFloat16.fromBits (Word16.fromInt (Binary.getU16LE (v, i * 2)))
    | getBF16Vec _ = TensorError.fail (TensorError.DtypeMismatch, "expected bytes store for bfloat16")
  fun getBF16Arr (MBytes a, i) = BFloat16.fromBits (Word16.fromInt (Binary.getU16LEArr (a, i * 2)))
    | getBF16Arr _ = TensorError.fail (TensorError.DtypeMismatch, "expected bytes mutable store for bfloat16")
  fun putBF16 (a, off, x : BFloat16.t) = Binary.setU16LE (a, off, Word16.toInt (BFloat16.toBits x))
  fun setBF16Arr (MBytes a, i, x) = putBF16 (a, i * 2, x)
    | setBF16Arr _ = TensorError.fail (TensorError.DtypeMismatch, "expected bytes mutable store for bfloat16")

  val bf16Ring : BFloat16.t ring_ops = {
    zero = BFloat16.zero,
    one = BFloat16.one,
    add = fn (a, b) => BFloat16.fromReal (BFloat16.toReal a + BFloat16.toReal b),
    sub = fn (a, b) => BFloat16.fromReal (BFloat16.toReal a - BFloat16.toReal b),
    mul = fn (a, b) => BFloat16.fromReal (BFloat16.toReal a * BFloat16.toReal b),
    neg = fn a => BFloat16.fromBits (Word16.xorb (BFloat16.toBits a, 0wx8000)),
    eq = fn (a, b) => Real.== (BFloat16.toReal a, BFloat16.toReal b),
    toString = BFloat16.toString
  }
  val bf16Field : BFloat16.t field_ops = {
    ring = bf16Ring,
    div = fn (a, b) => BFloat16.fromReal (BFloat16.toReal a / BFloat16.toReal b),
    inv = fn a => BFloat16.fromReal (1.0 / BFloat16.toReal a),
    isZero = fn a => Real.== (BFloat16.toReal a, 0.0),
    abs = SOME (fn a => Real.abs (BFloat16.toReal a))
  }
  val bf16Ord : BFloat16.t ord_ops = {
    compare = fn (a, b) => Real.compare (BFloat16.toReal a, BFloat16.toReal b),
    eq = fn (a, b) => Real.== (BFloat16.toReal a, BFloat16.toReal b),
    toString = BFloat16.toString
  }

  val bf16 : BFloat16.t dtype = {
    id = BF16,
    name = "bfloat16",
    zero = BFloat16.zero,
    one = SOME BFloat16.one,
    ring = SOME bf16Ring,
    field = SOME bf16Field,
    ord = SOME bf16Ord,
    toString = BFloat16.toString,
    allocVec = fn (n, x) => mkBytesVec (2, n, putBF16, fn _ => x),
    tabVec = fn (n, f) => mkBytesVec (2, n, putBF16, f),
    fromListVec = fn xs => mkBytesVecList (2, xs, putBF16),
    fromVecVec = fn v => mkBytesVecFromVec (2, v, putBF16),
    subVec = getBF16Vec,
    allocArr = fn (n, x) => mkBytesArr (2, n, x, putBF16),
    subArr = getBF16Arr,
    updateArr = setBF16Arr,
    freezeArr = freezeBytes,
    thawVec = thawBytes,
    packBoxed = noBoxedVec,
    unpackBoxed = noUnpack,
    packBoxedArr = noBoxedVec,
    unpackBoxedArr = noUnpack,
    toReal = SOME BFloat16.toReal,
    fromReal = SOME BFloat16.fromReal,
    toC128 = SOME (fn x => {re = BFloat16.toReal x, im = 0.0}),
    fromC128 = SOME (fn {re, ...} => BFloat16.fromReal re),
    toIntInf = SOME (r64ToIntInf o BFloat16.toReal),
    fromIntInf = SOME (BFloat16.fromReal o Real.fromLargeInt),
    toBool = SOME (fn x => not (Real.== (BFloat16.toReal x, 0.0))),
    fromBool = SOME (fn b => if b then BFloat16.one else BFloat16.zero),
    toRational = NONE,
    fromRational = SOME (BFloat16.fromReal o Rational.toReal)
  }

  (* 5. C128 (interleaved RealVector/RealArray: 2 * len doubles) *)
  fun fmtC128 ({re, im} : complex128) : string =
    if Real.< (im, 0.0) then
      "(" ^ Real.toString re ^ "-" ^ Real.toString (Real.abs im) ^ "j)"
    else
      "(" ^ Real.toString re ^ "+" ^ Real.toString im ^ "j)"

  val c128Ring : complex128 ring_ops = {
    zero = {re = 0.0, im = 0.0},
    one = {re = 1.0, im = 0.0},
    add = fn ({re = a, im = b}, {re = c, im = d}) => {re = a + c, im = b + d},
    sub = fn ({re = a, im = b}, {re = c, im = d}) => {re = a - c, im = b - d},
    mul = fn ({re = a, im = b}, {re = c, im = d}) => {re = a * c - b * d, im = a * d + b * c},
    neg = fn {re, im} => {re = ~re, im = ~im},
    eq = fn ({re = a, im = b}, {re = c, im = d}) => Real.== (a, c) andalso Real.== (b, d),
    toString = fmtC128
  }
  val c128Field : complex128 field_ops = {
    ring = c128Ring,
    div = c128Div,
    inv = fn z => c128Div ({re = 1.0, im = 0.0}, z),
    isZero = fn {re, im} => Real.== (re, 0.0) andalso Real.== (im, 0.0),
    abs = SOME (fn {re, im} => hypot (re, im))
  }

  fun c128ListToRealVec (xs : complex128 list) : RealVector.vector =
    let
      val n = List.length xs
      val a = RealArray.array (2 * n, 0.0)
      fun loop (_, []) = ()
        | loop (i, {re, im} :: rest) =
            (RealArray.update (a, 2 * i, re);
             RealArray.update (a, 2 * i + 1, im);
             loop (i + 1, rest))
      val () = loop (0, xs)
    in
      RealArray.vector a
    end

  val c128 : complex128 dtype = {
    id = C128,
    name = "complex128",
    zero = {re = 0.0, im = 0.0},
    one = SOME {re = 1.0, im = 0.0},
    ring = SOME c128Ring,
    field = SOME c128Field,
    ord = NONE,
    toString = fmtC128,
    allocVec = fn (n, {re, im}) =>
      SReal64 (RealVector.tabulate (2 * n, fn k => if k mod 2 = 0 then re else im)),
    tabVec = fn (n, f) =>
      let
        val a = RealArray.array (2 * n, 0.0)
        fun loop i =
          if i >= n then ()
          else
            let val {re, im} = f i
            in RealArray.update (a, 2 * i, re); RealArray.update (a, 2 * i + 1, im); loop (i + 1) end
        val () = loop 0
      in
        SReal64 (RealArray.vector a)
      end,
    fromListVec = fn xs => SReal64 (c128ListToRealVec xs),
    fromVecVec = fn v =>
      let
        val n = Vector.length v
        val a = RealArray.array (2 * n, 0.0)
        fun loop i =
          if i >= n then ()
          else
            let val {re, im} = Vector.sub (v, i)
            in RealArray.update (a, 2 * i, re); RealArray.update (a, 2 * i + 1, im); loop (i + 1) end
        val () = loop 0
      in
        SReal64 (RealArray.vector a)
      end,
    subVec = fn (SReal64 v, i) => {re = RealVector.sub (v, 2 * i), im = RealVector.sub (v, 2 * i + 1)}
                | _ => TensorError.fail (TensorError.DtypeMismatch, "expected Real64 backing store for complex128"),
    allocArr = fn (n, {re, im}) =>
      let
        val a = RealArray.array (2 * n, 0.0)
        fun loop i =
          if i >= n then ()
          else (RealArray.update (a, 2 * i, re); RealArray.update (a, 2 * i + 1, im); loop (i + 1))
        val () = loop 0
      in
        MReal64 a
      end,
    subArr = fn (MReal64 a, i) => {re = RealArray.sub (a, 2 * i), im = RealArray.sub (a, 2 * i + 1)}
                | _ => TensorError.fail (TensorError.DtypeMismatch, "expected Real64 mutable store for complex128"),
    updateArr = fn (MReal64 a, i, {re, im}) =>
                     (RealArray.update (a, 2 * i, re); RealArray.update (a, 2 * i + 1, im))
                   | _ => TensorError.fail (TensorError.DtypeMismatch, "expected Real64 mutable store for complex128"),
    freezeArr = fn (MReal64 a) => SReal64 (RealArray.vector a)
                   | _ => TensorError.fail (TensorError.DtypeMismatch, "expected Real64 mutable store for complex128"),
    thawVec = fn (SReal64 v) =>
                  let val a = RealArray.array (RealVector.length v, 0.0)
                  in RealArray.copyVec {src = v, dst = a, di = 0}; MReal64 a end
                | _ => TensorError.fail (TensorError.DtypeMismatch, "expected Real64 backing store for complex128"),
    packBoxed = noBoxedVec,
    unpackBoxed = noUnpack,
    packBoxedArr = noBoxedVec,
    unpackBoxedArr = noUnpack,
    toReal = SOME (fn {re, ...} => re),
    fromReal = SOME (fn x => {re = x, im = 0.0}),
    toC128 = SOME (fn z => z),
    fromC128 = SOME (fn z => z),
    toIntInf = SOME (fn {re, ...} => r64ToIntInf re),
    fromIntInf = SOME (fn n => {re = Real.fromLargeInt n, im = 0.0}),
    toBool = SOME (fn {re, im} => not (Real.== (re, 0.0) andalso Real.== (im, 0.0))),
    fromBool = SOME (fn b => if b then {re = 1.0, im = 0.0} else {re = 0.0, im = 0.0}),
    toRational = NONE,
    fromRational = SOME (fn q => {re = Rational.toReal q, im = 0.0})
  }

  (* 6. C64 *)
  fun fmtC64 ({re, im} : complex64) : string =
    fmtC128 {re = Real32.toLarge re, im = Real32.toLarge im}
  fun getC64Vec (SBytes v, i) : complex64 =
    {re = r32 (BinaryFloat.getF32LE (v, i * 8)),
     im = r32 (BinaryFloat.getF32LE (v, i * 8 + 4))}
    | getC64Vec _ = TensorError.fail (TensorError.DtypeMismatch, "expected bytes store for complex64")
  fun getC64Arr (MBytes a, i) : complex64 =
    {re = r32 (BinaryFloat.getF32LEArr (a, i * 8)),
     im = r32 (BinaryFloat.getF32LEArr (a, i * 8 + 4))}
    | getC64Arr _ = TensorError.fail (TensorError.DtypeMismatch, "expected bytes mutable store for complex64")
  fun putC64 (a, off, {re, im} : complex64) =
    (BinaryFloat.setF32LE (a, off, Real32.toLarge re);
     BinaryFloat.setF32LE (a, off + 4, Real32.toLarge im))
  fun setC64Arr (MBytes a, i, x) = putC64 (a, i * 8, x)
    | setC64Arr _ = TensorError.fail (TensorError.DtypeMismatch, "expected bytes mutable store for complex64")

  val c64Ring : complex64 ring_ops = {
    zero = {re = r32 0.0, im = r32 0.0},
    one = {re = r32 1.0, im = r32 0.0},
    add = fn ({re = a, im = b}, {re = c, im = d}) => {re = Real32.+ (a, c), im = Real32.+ (b, d)},
    sub = fn ({re = a, im = b}, {re = c, im = d}) => {re = Real32.- (a, c), im = Real32.- (b, d)},
    mul = fn ({re = a, im = b}, {re = c, im = d}) =>
            {re = Real32.- (Real32.* (a, c), Real32.* (b, d)),
             im = Real32.+ (Real32.* (a, d), Real32.* (b, c))},
    neg = fn {re, im} => {re = Real32.~ re, im = Real32.~ im},
    eq = fn ({re = a, im = b}, {re = c, im = d}) => Real32.== (a, c) andalso Real32.== (b, d),
    toString = fmtC64
  }
  val c64Field : complex64 field_ops = {
    ring = c64Ring,
    div = c64Div,
    inv = fn z => c64Div ({re = r32 1.0, im = r32 0.0}, z),
    isZero = fn {re, im} => Real32.== (re, r32 0.0) andalso Real32.== (im, r32 0.0),
    abs = SOME (fn {re, im} => hypot (Real32.toLarge re, Real32.toLarge im))
  }

  val c64 : complex64 dtype = {
    id = C64,
    name = "complex64",
    zero = {re = r32 0.0, im = r32 0.0},
    one = SOME {re = r32 1.0, im = r32 0.0},
    ring = SOME c64Ring,
    field = SOME c64Field,
    ord = NONE,
    toString = fmtC64,
    allocVec = fn (n, x) => mkBytesVec (8, n, putC64, fn _ => x),
    tabVec = fn (n, f) => mkBytesVec (8, n, putC64, f),
    fromListVec = fn xs => mkBytesVecList (8, xs, putC64),
    fromVecVec = fn v => mkBytesVecFromVec (8, v, putC64),
    subVec = getC64Vec,
    allocArr = fn (n, x) => mkBytesArr (8, n, x, putC64),
    subArr = getC64Arr,
    updateArr = setC64Arr,
    freezeArr = freezeBytes,
    thawVec = thawBytes,
    packBoxed = noBoxedVec,
    unpackBoxed = noUnpack,
    packBoxedArr = noBoxedVec,
    unpackBoxedArr = noUnpack,
    toReal = SOME (fn {re, ...} => Real32.toLarge re),
    fromReal = SOME (fn x => {re = r32 x, im = r32 0.0}),
    toC128 = SOME (fn {re, im} => {re = Real32.toLarge re, im = Real32.toLarge im}),
    fromC128 = SOME (fn {re, im} => {re = r32 re, im = r32 im}),
    toIntInf = SOME (fn {re, ...} => r64ToIntInf (Real32.toLarge re)),
    fromIntInf = SOME (fn n => {re = r32 (Real.fromLargeInt n), im = r32 0.0}),
    toBool = SOME (fn {re, im} => not (Real32.== (re, r32 0.0) andalso Real32.== (im, r32 0.0))),
    fromBool = SOME (fn b => if b then {re = r32 1.0, im = r32 0.0} else {re = r32 0.0, im = r32 0.0}),
    toRational = NONE,
    fromRational = SOME (fn q => {re = Rational.toReal32 q, im = r32 0.0})
  }

  (* 7. I64 *)
  fun getI64Vec (SBytes v, i) = Int64.fromLarge (Binary.getI64LE (v, i * 8))
    | getI64Vec _ = TensorError.fail (TensorError.DtypeMismatch, "expected bytes store for int64")
  fun getI64Arr (MBytes a, i) = Int64.fromLarge (Binary.getI64LEArr (a, i * 8))
    | getI64Arr _ = TensorError.fail (TensorError.DtypeMismatch, "expected bytes mutable store for int64")
  fun putI64 (a, off, x : Int64.int) = Binary.setI64LE (a, off, Int64.toLarge x)
  fun setI64Arr (MBytes a, i, x) = putI64 (a, i * 8, x)
    | setI64Arr _ = TensorError.fail (TensorError.DtypeMismatch, "expected bytes mutable store for int64")

  val i64Ring : Int64.int ring_ops = {
    zero = Int64.fromInt 0, one = Int64.fromInt 1,
    add = Int64.+, sub = Int64.-, mul = Int64.*, neg = Int64.~,
    eq = op =, toString = Int64.toString
  }
  val i64Ord : Int64.int ord_ops = {
    compare = Int64.compare, eq = op =, toString = Int64.toString
  }
  val i64 : Int64.int dtype = {
    id = I64, name = "int64",
    zero = Int64.fromInt 0, one = SOME (Int64.fromInt 1),
    ring = SOME i64Ring, field = NONE, ord = SOME i64Ord, toString = Int64.toString,
    allocVec = fn (n, x) => mkBytesVec (8, n, putI64, fn _ => x),
    tabVec = fn (n, f) => mkBytesVec (8, n, putI64, f),
    fromListVec = fn xs => mkBytesVecList (8, xs, putI64),
    fromVecVec = fn v => mkBytesVecFromVec (8, v, putI64),
    subVec = getI64Vec,
    allocArr = fn (n, x) => mkBytesArr (8, n, x, putI64),
    subArr = getI64Arr, updateArr = setI64Arr, freezeArr = freezeBytes, thawVec = thawBytes,
    packBoxed = noBoxedVec, unpackBoxed = noUnpack, packBoxedArr = noBoxedVec, unpackBoxedArr = noUnpack,
    toReal = SOME (Real.fromLargeInt o Int64.toLarge),
    fromReal = SOME (wrapI64 o r64ToIntInf),
    toC128 = SOME (fn x => {re = Real.fromLargeInt (Int64.toLarge x), im = 0.0}),
    fromC128 = SOME (fn {re, ...} => wrapI64 (r64ToIntInf re)),
    toIntInf = SOME Int64.toLarge,
    fromIntInf = SOME wrapI64,
    toBool = SOME (fn x => x <> Int64.fromInt 0),
    fromBool = SOME (fn b => Int64.fromInt (if b then 1 else 0)),
    toRational = SOME (Rational.fromIntInf o Int64.toLarge),
    fromRational = SOME (wrapI64 o Rational.trunc)
  }

  (* 8. I32 *)
  fun getI32Vec (SBytes v, i) = Binary.getI32LE (v, i * 4)
    | getI32Vec _ = TensorError.fail (TensorError.DtypeMismatch, "expected bytes store for int32")
  fun getI32Arr (MBytes a, i) = Binary.getI32LEArr (a, i * 4)
    | getI32Arr _ = TensorError.fail (TensorError.DtypeMismatch, "expected bytes mutable store for int32")
  fun putI32 (a, off, x : Int32.int) = Binary.setI32LE (a, off, x)
  fun setI32Arr (MBytes a, i, x) = putI32 (a, i * 4, x)
    | setI32Arr _ = TensorError.fail (TensorError.DtypeMismatch, "expected bytes mutable store for int32")

  val i32Ring : Int32.int ring_ops = {
    zero = Int32.fromInt 0, one = Int32.fromInt 1,
    add = Int32.+, sub = Int32.-, mul = Int32.*, neg = Int32.~,
    eq = op =, toString = Int32.toString
  }
  val i32Ord : Int32.int ord_ops = {
    compare = Int32.compare, eq = op =, toString = Int32.toString
  }
  val i32 : Int32.int dtype = {
    id = I32, name = "int32",
    zero = Int32.fromInt 0, one = SOME (Int32.fromInt 1),
    ring = SOME i32Ring, field = NONE, ord = SOME i32Ord, toString = Int32.toString,
    allocVec = fn (n, x) => mkBytesVec (4, n, putI32, fn _ => x),
    tabVec = fn (n, f) => mkBytesVec (4, n, putI32, f),
    fromListVec = fn xs => mkBytesVecList (4, xs, putI32),
    fromVecVec = fn v => mkBytesVecFromVec (4, v, putI32),
    subVec = getI32Vec,
    allocArr = fn (n, x) => mkBytesArr (4, n, x, putI32),
    subArr = getI32Arr, updateArr = setI32Arr, freezeArr = freezeBytes, thawVec = thawBytes,
    packBoxed = noBoxedVec, unpackBoxed = noUnpack, packBoxedArr = noBoxedVec, unpackBoxedArr = noUnpack,
    toReal = SOME (Real.fromLargeInt o Int32.toLarge),
    fromReal = SOME (wrapI32 o r64ToIntInf),
    toC128 = SOME (fn x => {re = Real.fromLargeInt (Int32.toLarge x), im = 0.0}),
    fromC128 = SOME (fn {re, ...} => wrapI32 (r64ToIntInf re)),
    toIntInf = SOME Int32.toLarge,
    fromIntInf = SOME wrapI32,
    toBool = SOME (fn x => x <> Int32.fromInt 0),
    fromBool = SOME (fn b => Int32.fromInt (if b then 1 else 0)),
    toRational = SOME (Rational.fromIntInf o Int32.toLarge),
    fromRational = SOME (wrapI32 o Rational.trunc)
  }

  (* 9. I16 *)
  fun getI16Vec (SBytes v, i) = Int16.fromInt (Binary.getI16LE (v, i * 2))
    | getI16Vec _ = TensorError.fail (TensorError.DtypeMismatch, "expected bytes store for int16")
  fun getI16Arr (MBytes a, i) = Int16.fromInt (Binary.getI16LEArr (a, i * 2))
    | getI16Arr _ = TensorError.fail (TensorError.DtypeMismatch, "expected bytes mutable store for int16")
  fun putI16 (a, off, x : Int16.int) = Binary.setI16LE (a, off, Int16.toInt x)
  fun setI16Arr (MBytes a, i, x) = putI16 (a, i * 2, x)
    | setI16Arr _ = TensorError.fail (TensorError.DtypeMismatch, "expected bytes mutable store for int16")

  val i16Ring : Int16.int ring_ops = {
    zero = Int16.fromInt 0, one = Int16.fromInt 1,
    add = Int16.+, sub = Int16.-, mul = Int16.*, neg = Int16.~,
    eq = op =, toString = Int16.toString
  }
  val i16Ord : Int16.int ord_ops = {
    compare = Int16.compare, eq = op =, toString = Int16.toString
  }
  val i16 : Int16.int dtype = {
    id = I16, name = "int16",
    zero = Int16.fromInt 0, one = SOME (Int16.fromInt 1),
    ring = SOME i16Ring, field = NONE, ord = SOME i16Ord, toString = Int16.toString,
    allocVec = fn (n, x) => mkBytesVec (2, n, putI16, fn _ => x),
    tabVec = fn (n, f) => mkBytesVec (2, n, putI16, f),
    fromListVec = fn xs => mkBytesVecList (2, xs, putI16),
    fromVecVec = fn v => mkBytesVecFromVec (2, v, putI16),
    subVec = getI16Vec,
    allocArr = fn (n, x) => mkBytesArr (2, n, x, putI16),
    subArr = getI16Arr, updateArr = setI16Arr, freezeArr = freezeBytes, thawVec = thawBytes,
    packBoxed = noBoxedVec, unpackBoxed = noUnpack, packBoxedArr = noBoxedVec, unpackBoxedArr = noUnpack,
    toReal = SOME (Real.fromLargeInt o Int16.toLarge),
    fromReal = SOME (wrapI16 o r64ToIntInf),
    toC128 = SOME (fn x => {re = Real.fromLargeInt (Int16.toLarge x), im = 0.0}),
    fromC128 = SOME (fn {re, ...} => wrapI16 (r64ToIntInf re)),
    toIntInf = SOME Int16.toLarge,
    fromIntInf = SOME wrapI16,
    toBool = SOME (fn x => x <> Int16.fromInt 0),
    fromBool = SOME (fn b => Int16.fromInt (if b then 1 else 0)),
    toRational = SOME (Rational.fromIntInf o Int16.toLarge),
    fromRational = SOME (wrapI16 o Rational.trunc)
  }

  (* 10. I8 *)
  fun getI8Vec (SBytes v, i) = Int8.fromInt (Binary.getI8 (v, i))
    | getI8Vec _ = TensorError.fail (TensorError.DtypeMismatch, "expected bytes store for int8")
  fun getI8Arr (MBytes a, i) = Int8.fromInt (Binary.getI8Arr (a, i))
    | getI8Arr _ = TensorError.fail (TensorError.DtypeMismatch, "expected bytes mutable store for int8")
  fun putI8 (a, off, x : Int8.int) = Binary.setI8 (a, off, Int8.toInt x)
  fun setI8Arr (MBytes a, i, x) = putI8 (a, i, x)
    | setI8Arr _ = TensorError.fail (TensorError.DtypeMismatch, "expected bytes mutable store for int8")

  val i8Ring : Int8.int ring_ops = {
    zero = Int8.fromInt 0, one = Int8.fromInt 1,
    add = Int8.+, sub = Int8.-, mul = Int8.*, neg = Int8.~,
    eq = op =, toString = Int8.toString
  }
  val i8Ord : Int8.int ord_ops = {
    compare = Int8.compare, eq = op =, toString = Int8.toString
  }
  val i8 : Int8.int dtype = {
    id = I8, name = "int8",
    zero = Int8.fromInt 0, one = SOME (Int8.fromInt 1),
    ring = SOME i8Ring, field = NONE, ord = SOME i8Ord, toString = Int8.toString,
    allocVec = fn (n, x) => mkBytesVec (1, n, putI8, fn _ => x),
    tabVec = fn (n, f) => mkBytesVec (1, n, putI8, f),
    fromListVec = fn xs => mkBytesVecList (1, xs, putI8),
    fromVecVec = fn v => mkBytesVecFromVec (1, v, putI8),
    subVec = getI8Vec,
    allocArr = fn (n, x) => mkBytesArr (1, n, x, putI8),
    subArr = getI8Arr, updateArr = setI8Arr, freezeArr = freezeBytes, thawVec = thawBytes,
    packBoxed = noBoxedVec, unpackBoxed = noUnpack, packBoxedArr = noBoxedVec, unpackBoxedArr = noUnpack,
    toReal = SOME (Real.fromLargeInt o Int8.toLarge),
    fromReal = SOME (wrapI8 o r64ToIntInf),
    toC128 = SOME (fn x => {re = Real.fromLargeInt (Int8.toLarge x), im = 0.0}),
    fromC128 = SOME (fn {re, ...} => wrapI8 (r64ToIntInf re)),
    toIntInf = SOME Int8.toLarge,
    fromIntInf = SOME wrapI8,
    toBool = SOME (fn x => x <> Int8.fromInt 0),
    fromBool = SOME (fn b => Int8.fromInt (if b then 1 else 0)),
    toRational = SOME (Rational.fromIntInf o Int8.toLarge),
    fromRational = SOME (wrapI8 o Rational.trunc)
  }

  (* 11. U64 *)
  fun getU64Vec (SBytes v, i) = Binary.getU64LEW (v, i * 8)
    | getU64Vec _ = TensorError.fail (TensorError.DtypeMismatch, "expected bytes store for uint64")
  fun getU64Arr (MBytes a, i) = Binary.getU64LEWArr (a, i * 8)
    | getU64Arr _ = TensorError.fail (TensorError.DtypeMismatch, "expected bytes mutable store for uint64")
  fun putU64 (a, off, x : Word64.word) = Binary.setU64LEW (a, off, x)
  fun setU64Arr (MBytes a, i, x) = putU64 (a, i * 8, x)
    | setU64Arr _ = TensorError.fail (TensorError.DtypeMismatch, "expected bytes mutable store for uint64")

  val u64Ring : Word64.word ring_ops = {
    zero = 0w0, one = 0w1,
    add = Word64.+, sub = Word64.-, mul = Word64.*, neg = fn w => Word64.- (0w0, w),
    eq = op =, toString = Word64.toString
  }
  val u64Ord : Word64.word ord_ops = {
    compare = Word64.compare, eq = op =, toString = Word64.toString
  }
  val u64 : Word64.word dtype = {
    id = U64, name = "uint64",
    zero = 0w0, one = SOME 0w1,
    ring = SOME u64Ring, field = NONE, ord = SOME u64Ord, toString = Word64.toString,
    allocVec = fn (n, x) => mkBytesVec (8, n, putU64, fn _ => x),
    tabVec = fn (n, f) => mkBytesVec (8, n, putU64, f),
    fromListVec = fn xs => mkBytesVecList (8, xs, putU64),
    fromVecVec = fn v => mkBytesVecFromVec (8, v, putU64),
    subVec = getU64Vec,
    allocArr = fn (n, x) => mkBytesArr (8, n, x, putU64),
    subArr = getU64Arr, updateArr = setU64Arr, freezeArr = freezeBytes, thawVec = thawBytes,
    packBoxed = noBoxedVec, unpackBoxed = noUnpack, packBoxedArr = noBoxedVec, unpackBoxedArr = noUnpack,
    toReal = SOME (Real.fromLargeInt o Word64.toLargeInt),
    fromReal = SOME (Word64.fromLargeInt o r64ToIntInf),
    toC128 = SOME (fn x => {re = Real.fromLargeInt (Word64.toLargeInt x), im = 0.0}),
    fromC128 = SOME (fn {re, ...} => Word64.fromLargeInt (r64ToIntInf re)),
    toIntInf = SOME Word64.toLargeInt,
    fromIntInf = SOME Word64.fromLargeInt,
    toBool = SOME (fn x => x <> 0w0),
    fromBool = SOME (fn b => if b then 0w1 else 0w0),
    toRational = SOME (Rational.fromIntInf o Word64.toLargeInt),
    fromRational = SOME (Word64.fromLargeInt o Rational.trunc)
  }

  (* 12. U32 *)
  fun getU32Vec (SBytes v, i) = Binary.getU32LE (v, i * 4)
    | getU32Vec _ = TensorError.fail (TensorError.DtypeMismatch, "expected bytes store for uint32")
  fun getU32Arr (MBytes a, i) = Binary.getU32LEArr (a, i * 4)
    | getU32Arr _ = TensorError.fail (TensorError.DtypeMismatch, "expected bytes mutable store for uint32")
  fun putU32 (a, off, x : Word32.word) = Binary.setU32LE (a, off, x)
  fun setU32Arr (MBytes a, i, x) = putU32 (a, i * 4, x)
    | setU32Arr _ = TensorError.fail (TensorError.DtypeMismatch, "expected bytes mutable store for uint32")

  val u32Ring : Word32.word ring_ops = {
    zero = 0w0, one = 0w1,
    add = Word32.+, sub = Word32.-, mul = Word32.*, neg = fn w => Word32.- (0w0, w),
    eq = op =, toString = Word32.toString
  }
  val u32Ord : Word32.word ord_ops = {
    compare = Word32.compare, eq = op =, toString = Word32.toString
  }
  val u32 : Word32.word dtype = {
    id = U32, name = "uint32",
    zero = 0w0, one = SOME 0w1,
    ring = SOME u32Ring, field = NONE, ord = SOME u32Ord, toString = Word32.toString,
    allocVec = fn (n, x) => mkBytesVec (4, n, putU32, fn _ => x),
    tabVec = fn (n, f) => mkBytesVec (4, n, putU32, f),
    fromListVec = fn xs => mkBytesVecList (4, xs, putU32),
    fromVecVec = fn v => mkBytesVecFromVec (4, v, putU32),
    subVec = getU32Vec,
    allocArr = fn (n, x) => mkBytesArr (4, n, x, putU32),
    subArr = getU32Arr, updateArr = setU32Arr, freezeArr = freezeBytes, thawVec = thawBytes,
    packBoxed = noBoxedVec, unpackBoxed = noUnpack, packBoxedArr = noBoxedVec, unpackBoxedArr = noUnpack,
    toReal = SOME Binary.word32ToReal,
    fromReal = SOME (Word32.fromLargeInt o r64ToIntInf),
    toC128 = SOME (fn x => {re = Binary.word32ToReal x, im = 0.0}),
    fromC128 = SOME (fn {re, ...} => Word32.fromLargeInt (r64ToIntInf re)),
    toIntInf = SOME Word32.toLargeInt,
    fromIntInf = SOME Word32.fromLargeInt,
    toBool = SOME (fn x => x <> 0w0),
    fromBool = SOME (fn b => if b then 0w1 else 0w0),
    toRational = SOME (Rational.fromIntInf o Word32.toLargeInt),
    fromRational = SOME (Word32.fromLargeInt o Rational.trunc)
  }

  (* 13. U16 *)
  fun getU16Vec (SBytes v, i) = Word16.fromInt (Binary.getU16LE (v, i * 2))
    | getU16Vec _ = TensorError.fail (TensorError.DtypeMismatch, "expected bytes store for uint16")
  fun getU16Arr (MBytes a, i) = Word16.fromInt (Binary.getU16LEArr (a, i * 2))
    | getU16Arr _ = TensorError.fail (TensorError.DtypeMismatch, "expected bytes mutable store for uint16")
  fun putU16 (a, off, x : Word16.word) = Binary.setU16LE (a, off, Word16.toInt x)
  fun setU16Arr (MBytes a, i, x) = putU16 (a, i * 2, x)
    | setU16Arr _ = TensorError.fail (TensorError.DtypeMismatch, "expected bytes mutable store for uint16")

  val u16Ring : Word16.word ring_ops = {
    zero = 0w0, one = 0w1,
    add = Word16.+, sub = Word16.-, mul = Word16.*, neg = fn w => Word16.- (0w0, w),
    eq = op =, toString = Word16.toString
  }
  val u16Ord : Word16.word ord_ops = {
    compare = Word16.compare, eq = op =, toString = Word16.toString
  }
  val u16 : Word16.word dtype = {
    id = U16, name = "uint16",
    zero = 0w0, one = SOME 0w1,
    ring = SOME u16Ring, field = NONE, ord = SOME u16Ord, toString = Word16.toString,
    allocVec = fn (n, x) => mkBytesVec (2, n, putU16, fn _ => x),
    tabVec = fn (n, f) => mkBytesVec (2, n, putU16, f),
    fromListVec = fn xs => mkBytesVecList (2, xs, putU16),
    fromVecVec = fn v => mkBytesVecFromVec (2, v, putU16),
    subVec = getU16Vec,
    allocArr = fn (n, x) => mkBytesArr (2, n, x, putU16),
    subArr = getU16Arr, updateArr = setU16Arr, freezeArr = freezeBytes, thawVec = thawBytes,
    packBoxed = noBoxedVec, unpackBoxed = noUnpack, packBoxedArr = noBoxedVec, unpackBoxedArr = noUnpack,
    toReal = SOME (Real.fromInt o Word16.toInt),
    fromReal = SOME (Word16.fromLargeInt o r64ToIntInf),
    toC128 = SOME (fn x => {re = Real.fromInt (Word16.toInt x), im = 0.0}),
    fromC128 = SOME (fn {re, ...} => Word16.fromLargeInt (r64ToIntInf re)),
    toIntInf = SOME Word16.toLargeInt,
    fromIntInf = SOME Word16.fromLargeInt,
    toBool = SOME (fn x => x <> 0w0),
    fromBool = SOME (fn b => if b then 0w1 else 0w0),
    toRational = SOME (Rational.fromIntInf o Word16.toLargeInt),
    fromRational = SOME (Word16.fromLargeInt o Rational.trunc)
  }

  (* 14. U8 *)
  fun getU8Vec (SBytes v, i) = Word8Vector.sub (v, i)
    | getU8Vec _ = TensorError.fail (TensorError.DtypeMismatch, "expected bytes store for uint8")
  fun getU8Arr (MBytes a, i) = Word8Array.sub (a, i)
    | getU8Arr _ = TensorError.fail (TensorError.DtypeMismatch, "expected bytes mutable store for uint8")
  fun putU8 (a, off, x : Word8.word) = Word8Array.update (a, off, x)
  fun setU8Arr (MBytes a, i, x) = Word8Array.update (a, i, x)
    | setU8Arr _ = TensorError.fail (TensorError.DtypeMismatch, "expected bytes mutable store for uint8")

  val u8Ring : Word8.word ring_ops = {
    zero = 0w0, one = 0w1,
    add = Word8.+, sub = Word8.-, mul = Word8.*, neg = fn w => Word8.- (0w0, w),
    eq = op =, toString = Word8.toString
  }
  val u8Ord : Word8.word ord_ops = {
    compare = Word8.compare, eq = op =, toString = Word8.toString
  }
  val u8 : Word8.word dtype = {
    id = U8, name = "uint8",
    zero = 0w0, one = SOME 0w1,
    ring = SOME u8Ring, field = NONE, ord = SOME u8Ord, toString = Word8.toString,
    allocVec = fn (n, x) => SBytes (Word8Vector.tabulate (n, fn _ => x)),
    tabVec = fn (n, f) => SBytes (Word8Vector.tabulate (n, f)),
    fromListVec = fn xs => SBytes (Word8Vector.fromList xs),
    fromVecVec = fn v => SBytes (Word8Vector.tabulate (Vector.length v, fn i => Vector.sub (v, i))),
    subVec = getU8Vec,
    allocArr = fn (n, x) => MBytes (Word8Array.array (n, x)),
    subArr = getU8Arr, updateArr = setU8Arr, freezeArr = freezeBytes, thawVec = thawBytes,
    packBoxed = noBoxedVec, unpackBoxed = noUnpack, packBoxedArr = noBoxedVec, unpackBoxedArr = noUnpack,
    toReal = SOME (Real.fromInt o Word8.toInt),
    fromReal = SOME (Word8.fromLargeInt o r64ToIntInf),
    toC128 = SOME (fn x => {re = Real.fromInt (Word8.toInt x), im = 0.0}),
    fromC128 = SOME (fn {re, ...} => Word8.fromLargeInt (r64ToIntInf re)),
    toIntInf = SOME Word8.toLargeInt,
    fromIntInf = SOME Word8.fromLargeInt,
    toBool = SOME (fn x => x <> 0w0),
    fromBool = SOME (fn b => if b then 0w1 else 0w0),
    toRational = SOME (Rational.fromIntInf o Word8.toLargeInt),
    fromRational = SOME (Word8.fromLargeInt o Rational.trunc)
  }

  (* 15. Bool *)
  fun getBoolVec (SBytes v, i) = Word8Vector.sub (v, i) <> 0w0
    | getBoolVec _ = TensorError.fail (TensorError.DtypeMismatch, "expected bytes store for bool")
  fun getBoolArr (MBytes a, i) = Word8Array.sub (a, i) <> 0w0
    | getBoolArr _ = TensorError.fail (TensorError.DtypeMismatch, "expected bytes mutable store for bool")
  fun setBoolArr (MBytes a, i, b) = Word8Array.update (a, i, if b then 0w1 else 0w0)
    | setBoolArr _ = TensorError.fail (TensorError.DtypeMismatch, "expected bytes mutable store for bool")

  val boolOrd : bool ord_ops = {
    compare = fn (false, false) => EQUAL | (false, true) => LESS
              | (true, false) => GREATER | (true, true) => EQUAL,
    eq = op =,
    toString = Bool.toString
  }
  val bool : bool dtype = {
    id = Bool, name = "bool",
    zero = false, one = SOME true,
    ring = NONE, field = NONE, ord = SOME boolOrd, toString = Bool.toString,
    allocVec = fn (n, b) => SBytes (Word8Vector.tabulate (n, fn _ => if b then 0w1 else 0w0)),
    tabVec = fn (n, f) => SBytes (Word8Vector.tabulate (n, fn i => if f i then 0w1 else 0w0)),
    fromListVec = fn xs => SBytes (Word8Vector.fromList (List.map (fn b => if b then 0w1 else 0w0) xs)),
    fromVecVec = fn v => SBytes (Word8Vector.tabulate (Vector.length v, fn i => if Vector.sub (v, i) then 0w1 else 0w0)),
    subVec = getBoolVec,
    allocArr = fn (n, b) => MBytes (Word8Array.array (n, if b then 0w1 else 0w0)),
    subArr = getBoolArr, updateArr = setBoolArr, freezeArr = freezeBytes, thawVec = thawBytes,
    packBoxed = noBoxedVec, unpackBoxed = noUnpack, packBoxedArr = noBoxedVec, unpackBoxedArr = noUnpack,
    toReal = SOME (fn b => if b then 1.0 else 0.0),
    fromReal = SOME (fn x => not (Real.== (x, 0.0))),
    toC128 = SOME (fn b => {re = if b then 1.0 else 0.0, im = 0.0}),
    fromC128 = SOME (fn {re, im} => not (Real.== (re, 0.0) andalso Real.== (im, 0.0))),
    toIntInf = SOME (fn b => IntInf.fromInt (if b then 1 else 0)),
    fromIntInf = SOME (fn n => n <> IntInf.fromInt 0),
    toBool = SOME (fn b => b),
    fromBool = SOME (fn b => b),
    toRational = SOME (fn b => if b then Rational.one else Rational.zero),
    fromRational = SOME (fn q => not (Rational.isZero q))
  }

  (* ---- Boxed Witness Builder ---- *)

  fun makeBoxedDtype {
    dtypeId : dtype_id,
    dtypeName : string,
    zero : 'a,
    one : 'a option,
    ring : 'a ring_ops option,
    field : 'a field_ops option,
    ord : 'a ord_ops option,
    toString : 'a -> string,
    toReal : ('a -> real) option,
    fromReal : (real -> 'a) option,
    toC128 : ('a -> complex128) option,
    fromC128 : (complex128 -> 'a) option,
    toIntInf : ('a -> IntInf.int) option,
    fromIntInf : (IntInf.int -> 'a) option,
    toBool : ('a -> bool) option,
    fromBool : (bool -> 'a) option,
    toRational : ('a -> Rational.t) option,
    fromRational : (Rational.t -> 'a) option
  } : 'a dtype =
    let
      exception BVec of 'a vector
      exception BArr of 'a array
      fun unVec (SBoxed (BVec v)) = v
        | unVec _ = TensorError.fail (TensorError.DtypeMismatch, "boxed dtype mismatch for " ^ dtypeName)
      fun unArr (MBoxed (BArr a)) = a
        | unArr _ = TensorError.fail (TensorError.DtypeMismatch, "boxed mutable dtype mismatch for " ^ dtypeName)
    in
      {
        id = dtypeId,
        name = dtypeName,
        zero = zero,
        one = one,
        ring = ring,
        field = field,
        ord = ord,
        toString = toString,
        allocVec = fn (n, x) => SBoxed (BVec (Vector.tabulate (n, fn _ => x))),
        tabVec = fn (n, f) => SBoxed (BVec (Vector.tabulate (n, f))),
        fromListVec = fn xs => SBoxed (BVec (Vector.fromList xs)),
        fromVecVec = fn v => SBoxed (BVec v),
        subVec = fn (s, i) => Vector.sub (unVec s, i),
        allocArr = fn (n, x) => MBoxed (BArr (Array.array (n, x))),
        subArr = fn (m, i) => Array.sub (unArr m, i),
        updateArr = fn (m, i, x) => Array.update (unArr m, i, x),
        freezeArr = fn m => SBoxed (BVec (Array.vector (unArr m))),
        thawVec = fn s =>
          let
            val v = unVec s
            val n = Vector.length v
            val a = Array.array (n, zero)
            val () = Array.copyVec {src = v, dst = a, di = 0}
          in
            MBoxed (BArr a)
          end,
        packBoxed = fn v => BVec v,
        unpackBoxed = fn BVec v => SOME v | _ => NONE,
        packBoxedArr = fn a => BArr a,
        unpackBoxedArr = fn BArr a => SOME a | _ => NONE,
        toReal = toReal,
        fromReal = fromReal,
        toC128 = toC128,
        fromC128 = fromC128,
        toIntInf = toIntInf,
        fromIntInf = fromIntInf,
        toBool = toBool,
        fromBool = fromBool,
        toRational = toRational,
        fromRational = fromRational
      }
    end

  (* 16. IntInf *)
  val intInfZero = IntInf.fromInt 0
  val intInfOne = IntInf.fromInt 1
  val intInfRing : IntInf.int ring_ops = {
    zero = intInfZero, one = intInfOne,
    add = IntInf.+, sub = IntInf.-, mul = IntInf.*, neg = IntInf.~,
    eq = op =, toString = IntInf.toString
  }
  val intInfOrd : IntInf.int ord_ops = {
    compare = IntInf.compare, eq = op =, toString = IntInf.toString
  }
  val intInf : IntInf.int dtype = makeBoxedDtype {
    dtypeId = IntInf, dtypeName = "intinf",
    zero = intInfZero, one = SOME intInfOne,
    ring = SOME intInfRing, field = NONE, ord = SOME intInfOrd,
    toString = IntInf.toString,
    toReal = SOME Real.fromLargeInt,
    fromReal = SOME r64ToIntInf,
    toC128 = SOME (fn n => {re = Real.fromLargeInt n, im = 0.0}),
    fromC128 = SOME (fn {re, ...} => r64ToIntInf re),
    toIntInf = SOME (fn n => n),
    fromIntInf = SOME (fn n => n),
    toBool = SOME (fn n => n <> intInfZero),
    fromBool = SOME (fn b => if b then intInfOne else intInfZero),
    toRational = SOME Rational.fromIntInf,
    fromRational = SOME Rational.trunc
  }

  (* 17. Rational *)
  val ratRing : Rational.t ring_ops = {
    zero = Rational.zero, one = Rational.one,
    add = Rational.+, sub = Rational.-, mul = Rational.*, neg = Rational.~,
    eq = op =, toString = Rational.toString
  }
  val ratField : Rational.t field_ops = {
    ring = ratRing,
    div = Rational./,
    inv = Rational.inv,
    isZero = Rational.isZero,
    abs = SOME (fn q => Rational.toReal (Rational.abs q))
  }
  val ratOrd : Rational.t ord_ops = {
    compare = Rational.compare, eq = op =, toString = Rational.toString
  }
  val rational : Rational.t dtype = makeBoxedDtype {
    dtypeId = Rational, dtypeName = "rational",
    zero = Rational.zero, one = SOME Rational.one,
    ring = SOME ratRing, field = SOME ratField, ord = SOME ratOrd,
    toString = Rational.toString,
    toReal = SOME Rational.toReal,
    fromReal = SOME (fn x =>
      case Rational.fromRealExact x of
        SOME q => q
      | NONE => TensorError.fail (TensorError.NonFiniteInput, "cannot convert non-finite real to rational")),
    toC128 = SOME (fn q => {re = Rational.toReal q, im = 0.0}),
    fromC128 = SOME (fn {re, ...} =>
      case Rational.fromRealExact re of
        SOME q => q
      | NONE => TensorError.fail (TensorError.NonFiniteInput, "cannot convert non-finite real to rational")),
    toIntInf = SOME Rational.trunc,
    fromIntInf = SOME Rational.fromIntInf,
    toBool = SOME (fn q => not (Rational.isZero q)),
    fromBool = SOME (fn b => if b then Rational.one else Rational.zero),
    toRational = SOME (fn q => q),
    fromRational = SOME (fn q => q)
  }

  (* ---- Open Boxed Constructors ---- *)

  fun boxed (ops : 'a custom_ops) : 'a dtype =
    let
      val gid = allocBoxedId ()
      val ringOpt =
        case #ring ops of
          SOME r => SOME r
        | NONE => Option.map #ring (#field ops)
      val oneOpt = Option.map #one ringOpt
    in
      makeBoxedDtype {
        dtypeId = Boxed {id = gid, name = #name ops, exact = #exact ops},
        dtypeName = #name ops,
        zero = #zero ops,
        one = oneOpt,
        ring = ringOpt,
        field = #field ops,
        ord = #ord ops,
        toString = #toString ops,
        toReal = NONE, fromReal = NONE,
        toC128 = NONE, fromC128 = NONE,
        toIntInf = NONE, fromIntInf = NONE,
        toBool = NONE, fromBool = NONE,
        toRational = NONE, fromRational = NONE
      }
    end

  fun ring (nm : string, r : 'a ring_ops) : 'a dtype =
    boxed {
      name = nm,
      zero = #zero r,
      exact = false,
      ring = SOME r,
      field = NONE,
      ord = NONE,
      toString = #toString r
    }

  fun field (nm : string, f : 'a field_ops) : 'a dtype =
    let
      val r = #ring f
    in
      boxed {
        name = nm,
        zero = #zero r,
        exact = false,
        ring = SOME r,
        field = SOME f,
        ord = NONE,
        toString = #toString r
      }
    end

  fun exactRing (nm : string, r : 'a ring_ops) : 'a dtype =
    boxed {
      name = nm,
      zero = #zero r,
      exact = true,
      ring = SOME r,
      field = NONE,
      ord = NONE,
      toString = #toString r
    }

  fun exactField (nm : string, f : 'a field_ops) : 'a dtype =
    let
      val r = #ring f
    in
      boxed {
        name = nm,
        zero = #zero r,
        exact = true,
        ring = SOME r,
        field = SOME f,
        ord = NONE,
        toString = #toString r
      }
    end

  (* ---- Accessors ---- *)

  fun id (dt : 'a dtype) = #id dt
  fun name (dt : 'a dtype) = #name dt
  fun ringOps (dt : 'a dtype) = #ring dt
  fun fieldOps (dt : 'a dtype) = #field dt
  fun ordOps (dt : 'a dtype) = #ord dt
  fun zeroOf (dt : 'a dtype) = #zero dt
  fun oneOf (dt : 'a dtype) = #one dt
  fun formatElem (dt : 'a dtype) x = (#toString dt) x

  fun allocVec (dt : 'a dtype) args = (#allocVec dt) args
  fun tabVec (dt : 'a dtype) args = (#tabVec dt) args
  fun fromListVec (dt : 'a dtype) xs = (#fromListVec dt) xs
  fun fromVecVec (dt : 'a dtype) v = (#fromVecVec dt) v
  fun subVec (dt : 'a dtype) args = (#subVec dt) args
  fun allocArr (dt : 'a dtype) args = (#allocArr dt) args
  fun subArr (dt : 'a dtype) args = (#subArr dt) args
  fun updateArr (dt : 'a dtype) args = (#updateArr dt) args
  fun freezeArr (dt : 'a dtype) m = (#freezeArr dt) m
  fun thawVec (dt : 'a dtype) v = (#thawVec dt) v
  fun packBoxed (dt : 'a dtype) v = (#packBoxed dt) v
  fun unpackBoxed (dt : 'a dtype) e = (#unpackBoxed dt) e
  fun packBoxedArr (dt : 'a dtype) a = (#packBoxedArr dt) a
  fun unpackBoxedArr (dt : 'a dtype) e = (#unpackBoxedArr dt) e

  fun toRealOpt (dt : 'a dtype) = #toReal dt
  fun fromRealOpt (dt : 'a dtype) = #fromReal dt
  fun toC128Opt (dt : 'a dtype) = #toC128 dt
  fun fromC128Opt (dt : 'a dtype) = #fromC128 dt
  fun toIntInfOpt (dt : 'a dtype) = #toIntInf dt
  fun fromIntInfOpt (dt : 'a dtype) = #fromIntInf dt
  fun toBoolOpt (dt : 'a dtype) = #toBool dt
  fun fromBoolOpt (dt : 'a dtype) = #fromBool dt
  fun toRationalOpt (dt : 'a dtype) = #toRational dt
  fun fromRationalOpt (dt : 'a dtype) = #fromRational dt

  (* ---- NEP-50 Promotion & Safe Casting ---- *)

  fun eqId (a : dtype_id, b : dtype_id) : bool =
    case (a, b) of
      (Boxed x, Boxed y) => #id x = #id y
    | (Boxed _, _) => false
    | (_, Boxed _) => false
    | _ => a = b

  fun promoteId (a : dtype_id, b : dtype_id) : dtype_id option =
    if eqId (a, b) then SOME a
    else
      case (a, b) of
        (Boxed _, _) => NONE
      | (_, Boxed _) => NONE
      | (Bool, x) => SOME x
      | (x, Bool) => SOME x
      | (C128, _) => SOME C128
      | (_, C128) => SOME C128
      | (C64, x) =>
          (case x of
             F64 => SOME C128 | I64 => SOME C128 | I32 => SOME C128
           | U64 => SOME C128 | U32 => SOME C128 | IntInf => SOME C128 | Rational => SOME C128
           | _ => SOME C64)
      | (x, C64) => promoteId (C64, x)
      | (Rational, x) =>
          if isFloat x then SOME F64 else SOME Rational
      | (x, Rational) => promoteId (Rational, x)
      | (IntInf, x) =>
          if isFloat x then SOME F64 else SOME IntInf
      | (x, IntInf) => promoteId (IntInf, x)
      | (F64, _) => SOME F64
      | (_, F64) => SOME F64
      | (F32, x) =>
          (case x of
             I32 => SOME F64 | U32 => SOME F64 | I64 => SOME F64 | U64 => SOME F64
           | _ => SOME F32)
      | (x, F32) => promoteId (F32, x)
      | (F16, x) =>
          (case x of
             BF16 => SOME F32
           | I8 => SOME F16 | U8 => SOME F16
           | I16 => SOME F32 | U16 => SOME F32
           | _ => SOME F64)
      | (x, F16) => promoteId (F16, x)
      | (BF16, x) =>
          (case x of
             I8 => SOME BF16 | U8 => SOME BF16
           | I16 => SOME F32 | U16 => SOME F32
           | _ => SOME F64)
      | (x, BF16) => promoteId (BF16, x)
      (* Integer x Integer *)
      | (U64, U32) => SOME U64 | (U64, U16) => SOME U64 | (U64, U8) => SOME U64
      | (U32, U64) => SOME U64 | (U16, U64) => SOME U64 | (U8, U64) => SOME U64
      | (U64, _) => SOME F64 | (_, U64) => SOME F64
      | (I64, _) => SOME I64 | (_, I64) => SOME I64
      | (U32, I32) => SOME I64 | (U32, I16) => SOME I64 | (U32, I8) => SOME I64
      | (I32, U32) => SOME I64 | (I16, U32) => SOME I64 | (I8, U32) => SOME I64
      | (U32, _) => SOME U32 | (_, U32) => SOME U32
      | (I32, _) => SOME I32 | (_, I32) => SOME I32
      | (U16, I16) => SOME I32 | (U16, I8) => SOME I32
      | (I16, U16) => SOME I32 | (I8, U16) => SOME I32
      | (U16, _) => SOME U16 | (_, U16) => SOME U16
      | (I16, _) => SOME I16 | (_, I16) => SOME I16
      | (U8, I8) => SOME I16 | (I8, U8) => SOME I16
      | _ => NONE

  fun canSafeCast (src : dtype_id, dst : dtype_id) : bool =
    if eqId (src, dst) then true
    else
      case (src, dst) of
        (Boxed _, _) => false
      | (_, Boxed _) => false
      | (Bool, _) => true
      | (U8, x) =>
          (case x of
             U16 => true | U32 => true | U64 => true
           | I16 => true | I32 => true | I64 => true | IntInf => true | Rational => true
           | F16 => true | BF16 => true | F32 => true | F64 => true | C64 => true | C128 => true
           | _ => false)
      | (U16, x) =>
          (case x of
             U32 => true | U64 => true
           | I32 => true | I64 => true | IntInf => true | Rational => true
           | F32 => true | F64 => true | C64 => true | C128 => true
           | _ => false)
      | (U32, x) =>
          (case x of
             U64 => true | I64 => true | IntInf => true | Rational => true
           | F64 => true | C128 => true
           | _ => false)
      | (U64, x) =>
          (case x of IntInf => true | Rational => true | _ => false)
      | (I8, x) =>
          (case x of
             I16 => true | I32 => true | I64 => true | IntInf => true | Rational => true
           | F16 => true | BF16 => true | F32 => true | F64 => true | C64 => true | C128 => true
           | _ => false)
      | (I16, x) =>
          (case x of
             I32 => true | I64 => true | IntInf => true | Rational => true
           | F32 => true | F64 => true | C64 => true | C128 => true
           | _ => false)
      | (I32, x) =>
          (case x of
             I64 => true | IntInf => true | Rational => true
           | F64 => true | C128 => true
           | _ => false)
      | (I64, x) =>
          (case x of IntInf => true | Rational => true | _ => false)
      | (IntInf, Rational) => true
      | (F16, x) =>
          (case x of F32 => true | F64 => true | C64 => true | C128 => true | _ => false)
      | (BF16, x) =>
          (case x of F32 => true | F64 => true | C64 => true | C128 => true | _ => false)
      | (F32, x) =>
          (case x of F64 => true | C64 => true | C128 => true | _ => false)
      | (F64, C128) => true
      | (C64, C128) => true
      | _ => false
end

(* Implements: TENSOR_DTYPE *)
structure TensorDtype : TENSOR_DTYPE =
struct
  structure Float16 = TensorDtypeInternal.Float16
  structure BFloat16 = TensorDtypeInternal.BFloat16

  type complex128 = TensorDtypeInternal.complex128
  type complex64 = TensorDtypeInternal.complex64
  type 'a ring_ops = 'a TensorDtypeInternal.ring_ops
  type 'a field_ops = 'a TensorDtypeInternal.field_ops
  type 'a ord_ops = 'a TensorDtypeInternal.ord_ops
  type 'a custom_ops = 'a TensorDtypeInternal.custom_ops

  datatype dtype_id = datatype TensorDtypeInternal.dtype_id
  type 'a dtype = 'a TensorDtypeInternal.dtype

  val f64 = TensorDtypeInternal.f64
  val f32 = TensorDtypeInternal.f32
  val f16 = TensorDtypeInternal.f16
  val bf16 = TensorDtypeInternal.bf16
  val c128 = TensorDtypeInternal.c128
  val c64 = TensorDtypeInternal.c64
  val i64 = TensorDtypeInternal.i64
  val i32 = TensorDtypeInternal.i32
  val i16 = TensorDtypeInternal.i16
  val i8 = TensorDtypeInternal.i8
  val u64 = TensorDtypeInternal.u64
  val u32 = TensorDtypeInternal.u32
  val u16 = TensorDtypeInternal.u16
  val u8 = TensorDtypeInternal.u8
  val bool = TensorDtypeInternal.bool
  val intInf = TensorDtypeInternal.intInf
  val rational = TensorDtypeInternal.rational

  val boxed = TensorDtypeInternal.boxed
  val ring = TensorDtypeInternal.ring
  val field = TensorDtypeInternal.field
  val exactRing = TensorDtypeInternal.exactRing
  val exactField = TensorDtypeInternal.exactField

  val id = TensorDtypeInternal.id
  val name = TensorDtypeInternal.name
  val idName = TensorDtypeInternal.idName
  val itemSize = TensorDtypeInternal.itemSize
  val isFloat = TensorDtypeInternal.isFloat
  val isComplex = TensorDtypeInternal.isComplex
  val isSignedInt = TensorDtypeInternal.isSignedInt
  val isUnsignedInt = TensorDtypeInternal.isUnsignedInt
  val isInt = TensorDtypeInternal.isInt
  val isBool = TensorDtypeInternal.isBool
  val isExact = TensorDtypeInternal.isExact
  val isUnboxed = TensorDtypeInternal.isUnboxed
  val ringOps = TensorDtypeInternal.ringOps
  val fieldOps = TensorDtypeInternal.fieldOps
  val ordOps = TensorDtypeInternal.ordOps
  val zeroOf = TensorDtypeInternal.zeroOf
  val formatElem = TensorDtypeInternal.formatElem
  val promoteId = TensorDtypeInternal.promoteId
  val canSafeCast = TensorDtypeInternal.canSafeCast
end
