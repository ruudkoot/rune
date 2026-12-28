(* Internal strided tensor representation, storage bounds validation,
   zero-copy reshape/broadcasting/slicing, and coalesced strided iterators. *)
structure TensorInternal :>
sig
  type 'a dtype = 'a TensorDtypeInternal.dtype
  datatype dtype_id = datatype TensorDtypeInternal.dtype_id
  datatype vec_store = datatype TensorDtypeInternal.vec_store
  datatype mut_store = datatype TensorDtypeInternal.mut_store

  datatype order = COrder | FOrder

  datatype slice_item =
      All
    | Idx of int
    | Range of {start : int option, stop : int option, step : int option}
    | NewAxis
    | Ellipsis

  type 'a t
  type 'a mut

  (* ---- Layout & Bounds Helpers ---- *)
  val prodShapeInf : int list -> IntInf.int
  val validateShape : int list -> int
  val validateShapeForDtype : 'a dtype * int list -> int
  val cStrides : int list -> int list
  val fStrides : int list -> int list
  val checkBounds : int list * int list * int * int -> unit
  val normAxis : int * int -> int
  val sameId : dtype_id * dtype_id -> bool
  val linearIndex : int list * int list * int * int list -> int
  val coalesce2 : int list * int list * int list -> int list * int list * int list
  val coalesce3 : int list * int list * int list * int list -> int list * int list * int list * int list
  val forEach2 : int list * int list * int * int list * int * (int * int -> unit) -> unit
  val forEach3 : int list * int list * int * int list * int * int list * int * (int * int * int -> unit) -> unit
  val forEach4 : int list * int list * int * int list * int * int list * int * int list * int * (int * int * int * int -> unit) -> unit

  (* ---- Tensor Inspection & Construction ---- *)
  val dtype : 'a t -> 'a dtype
  val dtypeId : 'a t -> dtype_id
  val shape : 'a t -> int list
  val shapeVec : 'a t -> int vector
  val strides : 'a t -> int list
  val rank : 'a t -> int
  val dim : 'a t * int -> int
  val size : 'a t -> int
  val offset : 'a t -> int
  val cap : 'a t -> int
  val store : 'a t -> vec_store
  val makeRaw : {
    dtype : 'a dtype,
    shape : int list,
    strides : int list,
    offset : int,
    size : int,
    cap : int,
    store : vec_store
  } -> 'a t

  val isScalar : 'a t -> bool
  val isEmpty : 'a t -> bool
  val isCContiguous : 'a t -> bool
  val isFContiguous : 'a t -> bool
  val isContiguous : 'a t -> bool
  val contiguous : 'a t -> 'a t
  val asOrder : order -> 'a t -> 'a t
  val copy : 'a t -> 'a t

  (* ---- Constructors ---- *)
  val scalar : 'a dtype -> 'a -> 'a t
  val zeros : 'a dtype -> int list -> 'a t
  val ones : 'a dtype -> int list -> 'a t
  val full : 'a dtype -> int list * 'a -> 'a t
  val fromList : 'a dtype -> int list * 'a list -> 'a t
  val fromVector : 'a dtype -> int list * 'a vector -> 'a t
  val fromRealVector : int list * RealVector.vector -> real t
  val toRealVector : real t -> RealVector.vector
  val fromComplex128RealVector : int list * RealVector.vector -> TensorDtypeInternal.complex128 t
  val toComplex128RealVector : TensorDtypeInternal.complex128 t -> RealVector.vector
  val fromBytes : 'a dtype -> {shape : int list, order : order, bytes : Word8Vector.vector} -> 'a t
  val toCompactBytes : 'a t -> Word8Vector.vector
  val tabulate : 'a dtype -> int list * (int list -> 'a) -> 'a t

  (* ---- Element Access ---- *)
  val item : 'a t -> 'a
  val get : 'a t * int list -> 'a
  val toList : 'a t -> 'a list
  val toVector : 'a t -> 'a vector

  (* ---- Views & Broadcasting ---- *)
  val reshape : 'a t * int list -> 'a t
  val flatten : 'a t -> 'a t
  val ravel : 'a t -> 'a t
  val transpose : 'a t -> 'a t
  val transpose2d : 'a t -> 'a t
  val permute : 'a t * int list -> 'a t
  val swapAxes : 'a t * int * int -> 'a t
  val moveAxis : 'a t * int * int -> 'a t
  val squeeze : 'a t * int list option -> 'a t
  val unsqueeze : 'a t * int -> 'a t
  val broadcastShapes : int list * int list -> int list
  val broadcastTo : 'a t * int list -> 'a t
  val broadcastArrays : 'a t list -> 'a t list
  val slice : 'a t * slice_item list -> 'a t
  val flip : 'a t * int list -> 'a t
  val diagonal : {offset : int, axis1 : int, axis2 : int} -> 'a t -> 'a t
  val asStrided : {shape : int list, strides : int list, offset : int} -> 'a t -> 'a t
  val unfold : {axis : int, size : int, step : int} -> 'a t -> 'a t

  (* ---- Elementwise & Casting ---- *)
  val cast : 'b dtype -> 'a t -> 'b t
  val add : 'a t * 'a t -> 'a t
  val sub : 'a t * 'a t -> 'a t
  val mul : 'a t * 'a t -> 'a t
  val op div : 'a t * 'a t -> 'a t

  (* ---- Mutable Tensors ---- *)
  val mutZeros : 'a dtype -> int list -> 'a mut
  val mutFull : 'a dtype -> int list * 'a -> 'a mut
  val mutEmpty : 'a dtype -> int list -> 'a mut
  val mutThaw : 'a t -> 'a mut
  val mutFreeze : 'a mut -> 'a t
  val mutWithMut : 'a dtype -> int list -> ('a mut -> unit) -> 'a t
  val mutShape : 'a mut -> int list
  val mutStrides : 'a mut -> int list
  val mutRank : 'a mut -> int
  val mutSize : 'a mut -> int
  val mutOffset : 'a mut -> int
  val mutDtype : 'a mut -> 'a dtype
  val mutStore : 'a mut -> mut_store
  val mutGet : 'a mut * int list -> 'a
  val mutSet : 'a mut * int list * 'a -> unit
  val mutFill : 'a mut * 'a -> unit
  val mutSliceView : 'a mut * slice_item list -> 'a mut
  val mutTransposeView : 'a mut * int list -> 'a mut
  val mutCopyInto : {src : 'a t, dst : 'a mut} -> unit
  val mutAddInto : {a : 'a t, b : 'a t, dst : 'a mut} -> unit
  val mutMulInto : {a : 'a t, b : 'a t, dst : 'a mut} -> unit
  val mutScaleInto : {alpha : 'a, x : 'a t, dst : 'a mut} -> unit

  (* ---- Shared F64 GEMM Kernel & Backend Hook ---- *)
  val mcBlock : int
  val kcBlock : int
  val ncBlock : int
  val gemmNoTrans : int
  val gemmTrans : int
  val gemmConjTrans : int
  type dgemm_hook_args = {
    transA : int, transB : int,
    m : int, n : int, k : int,
    alpha : real, a : RealVector.vector, aOff : int, lda : int,
    b : RealVector.vector, bOff : int, ldb : int,
    beta : real, c : RealArray.array, cOff : int, ldc : int
  }
  val dgemmHook : (dgemm_hook_args -> bool) option ref
  val scaleC64 : RealArray.array * int * int * int * int * int * real -> unit
  val pureDgemm :
    int * int * int * int * int * real *
    RealVector.vector * int * int * int *
    RealVector.vector * int * int * int *
    real * RealArray.array * int * int * int -> unit
  val dgemm : dgemm_hook_args -> unit
end =
struct
  structure D = TensorDtypeInternal

  type 'a dtype = 'a D.dtype
  datatype dtype_id = datatype D.dtype_id
  datatype vec_store = datatype D.vec_store
  datatype mut_store = datatype D.mut_store

  datatype order = COrder | FOrder

  datatype slice_item =
      All
    | Idx of int
    | Range of {start : int option, stop : int option, step : int option}
    | NewAxis
    | Ellipsis

  type 'a t = {
    dtype : 'a dtype,
    shape : int list,
    strides : int list,
    offset : int,
    size : int,
    cap : int,
    store : vec_store
  }

  type 'a mut = {
    dtype : 'a dtype,
    shape : int list,
    strides : int list,
    offset : int,
    size : int,
    cap : int,
    store : mut_store
  }

  val maxIntInf : IntInf.int =
    case Int.maxInt of
      SOME m => IntInf.fromInt m
    | NONE => IntInf.fromInt 1073741823

  val minIntInf : IntInf.int =
    case Int.minInt of
      SOME m => IntInf.fromInt m
    | NONE => IntInf.fromInt ~1073741824

  fun prodShapeInf (shp : int list) : IntInf.int =
    let
      fun loop ([], acc) = acc
        | loop (d :: ds, acc) =
            if d < 0 then
              TensorError.fail (TensorError.InvalidShape,
                "negative dimension " ^ Int.toString d ^ " in shape")
            else
              loop (ds, IntInf.* (acc, IntInf.fromInt d))
    in
      loop (shp, IntInf.fromInt 1)
    end

  fun validateShape (shp : int list) : int =
    let
      val r = List.length shp
      val lim = TensorError.defaultLimits
      val () =
        if r > #maxRank lim then
          TensorError.fail (TensorError.LimitExceeded,
            "tensor rank " ^ Int.toString r ^ " exceeds maxRank " ^ Int.toString (#maxRank lim))
        else ()
      val p = prodShapeInf shp
      val () =
        if IntInf.> (p, #maxElements lim) orelse IntInf.> (p, maxIntInf) then
          TensorError.fail (TensorError.LimitExceeded,
            "tensor element count " ^ IntInf.toString p ^ " exceeds limit")
        else ()
    in
      IntInf.toInt p
    end

  fun validateShapeForDtype (dt : 'a dtype, shp : int list) : int =
    let
      val n = validateShape shp
      val lim = TensorError.defaultLimits
      val () =
        case D.itemSize (D.id dt) of
          NONE => ()
        | SOME sz =>
            let
              val bytes = IntInf.* (IntInf.fromInt n, IntInf.fromInt sz)
            in
              if IntInf.> (bytes, #maxBytes lim) orelse IntInf.> (bytes, maxIntInf) then
                TensorError.fail (TensorError.LimitExceeded,
                  "tensor byte size " ^ IntInf.toString bytes ^ " exceeds maxBytes limit")
              else ()
            end
    in
      n
    end

  fun cStrides (shp : int list) : int list =
    let
      val revD = List.rev shp
      fun build ([], _, acc) = acc
        | build (d :: ds, strideInf, acc) =
            let
              val st =
                if IntInf.> (strideInf, maxIntInf) then 0
                else IntInf.toInt strideInf
              val next =
                if d <= 0 then IntInf.fromInt 0
                else IntInf.* (strideInf, IntInf.fromInt d)
            in
              build (ds, next, st :: acc)
            end
    in
      build (revD, IntInf.fromInt 1, [])
    end

  fun fStrides (shp : int list) : int list =
    let
      fun build ([], _, acc) = List.rev acc
        | build (d :: ds, strideInf, acc) =
            let
              val st =
                if IntInf.> (strideInf, maxIntInf) then 0
                else IntInf.toInt strideInf
              val next =
                if d <= 0 then IntInf.fromInt 0
                else IntInf.* (strideInf, IntInf.fromInt d)
            in
              build (ds, next, st :: acc)
            end
    in
      build (shp, IntInf.fromInt 1, [])
    end

  fun checkBounds (shp : int list, str : int list, off : int, capacity : int) : unit =
    let
      val () =
        if List.length shp <> List.length str then
          TensorError.fail (TensorError.InvalidStride, "shape and strides rank mismatch")
        else ()
      val () =
        if off < 0 then
          TensorError.fail (TensorError.InvalidStride, "negative base offset")
        else ()
      val n = prodShapeInf shp
    in
      if n = IntInf.fromInt 0 then
        if off > capacity then
          TensorError.fail (TensorError.OutOfBounds, "empty view offset exceeds store capacity")
        else ()
      else
        let
          fun loop ([], [], mn, mx) = (mn, mx)
            | loop (d :: ds, s :: ss, mn, mx) =
                if d <= 1 then loop (ds, ss, mn, mx)
                else
                  let
                    val span = IntInf.* (IntInf.fromInt (d - 1), IntInf.fromInt s)
                  in
                    if s < 0 then loop (ds, ss, IntInf.+ (mn, span), mx)
                    else loop (ds, ss, mn, IntInf.+ (mx, span))
                  end
            | loop _ = TensorError.fail (TensorError.InvalidStride, "rank mismatch")
          val offInf = IntInf.fromInt off
          val (mn, mx) = loop (shp, str, offInf, offInf)
        in
          if IntInf.< (mn, IntInf.fromInt 0) orelse IntInf.>= (mx, IntInf.fromInt capacity) then
            TensorError.fail (TensorError.OutOfBounds,
              "strided view accesses out-of-bounds indices [" ^ IntInf.toString mn
              ^ ", " ^ IntInf.toString mx ^ "] for capacity " ^ Int.toString capacity)
          else ()
        end
    end

  fun normAxis (rk : int, ax : int) : int =
    let
      val a = if ax < 0 then rk + ax else ax
    in
      if a < 0 orelse a >= rk then
        TensorError.fail (TensorError.InvalidAxis,
          "axis " ^ Int.toString ax ^ " out of bounds for rank " ^ Int.toString rk)
      else a
    end

  fun sameId (a : dtype_id, b : dtype_id) : bool =
    case (a, b) of
      (Boxed x, Boxed y) => #id x = #id y
    | (Boxed _, _) => false
    | (_, Boxed _) => false
    | _ => a = b

  fun checkSameDtype (t1 : 'a t, t2 : 'b t) : unit =
    if sameId (D.id (#dtype t1), D.id (#dtype t2)) then ()
    else
      TensorError.fail (TensorError.DtypeMismatch,
        "dtype mismatch: " ^ D.name (#dtype t1) ^ " vs " ^ D.name (#dtype t2))

  fun checkSameDtypeMut (t1 : 'a t, m2 : 'b mut) : unit =
    if sameId (D.id (#dtype t1), D.id (#dtype m2)) then ()
    else
      TensorError.fail (TensorError.DtypeMismatch,
        "dtype mismatch: " ^ D.name (#dtype t1) ^ " vs " ^ D.name (#dtype m2))

  (* ---- Contiguity & Axis Coalescing ---- *)

  fun isCContiguous (x : 'a t) : bool =
    if #size x <= 1 then true
    else
      let
        fun check ([], [], _) = true
          | check (d :: ds, s :: ss, expS) =
              if d = 1 then check (ds, ss, expS)
              else s = expS andalso check (ds, ss, expS * d)
          | check _ = false
      in
        check (List.rev (#shape x), List.rev (#strides x), 1)
      end

  fun isFContiguous (x : 'a t) : bool =
    if #size x <= 1 then true
    else
      let
        fun check ([], [], _) = true
          | check (d :: ds, s :: ss, expS) =
              if d = 1 then check (ds, ss, expS)
              else s = expS andalso check (ds, ss, expS * d)
          | check _ = false
      in
        check (#shape x, #strides x, 1)
      end

  fun isContiguous (x : 'a t) : bool = isCContiguous x

  fun strideMatches (dIn : int, sIn : int, sOut : int) : bool =
    IntInf.fromInt sOut = IntInf.* (IntInf.fromInt dIn, IntInf.fromInt sIn)

  fun canMulDims (d1 : int, d2 : int) : bool =
    IntInf.<= (IntInf.* (IntInf.fromInt d1, IntInf.fromInt d2), maxIntInf)

  (* Coalesce non-unit adjacent contiguous axes for fast 2/3/4-operand loops *)
  fun coalesce2 (shp : int list, s1 : int list, s2 : int list) : int list * int list * int list =
    let
      fun drop1 ([], [], [], accD, acc1, acc2) = (accD, acc1, acc2)
        | drop1 (d :: ds, a :: aa, b :: bb, accD, acc1, acc2) =
            if d = 1 then drop1 (ds, aa, bb, accD, acc1, acc2)
            else drop1 (ds, aa, bb, d :: accD, a :: acc1, b :: acc2)
        | drop1 _ = ([], [], [])
      (* Right-to-left merging because drop1 reversed the lists! *)
      val (rD, r1, r2) = drop1 (shp, s1, s2, [], [], [])
      fun merge ([], [], [], accD, acc1, acc2) = (accD, acc1, acc2)
        | merge ([d], [a], [b], accD, acc1, acc2) = (d :: accD, a :: acc1, b :: acc2)
        | merge (d_in :: d_out :: ds, a_in :: a_out :: aa, b_in :: b_out :: bb, accD, acc1, acc2) =
            if strideMatches (d_in, a_in, a_out)
               andalso strideMatches (d_in, b_in, b_out)
               andalso canMulDims (d_in, d_out) then
              merge ((d_in * d_out) :: ds, a_in :: aa, b_in :: bb, accD, acc1, acc2)
            else
              merge (d_out :: ds, a_out :: aa, b_out :: bb, d_in :: accD, a_in :: acc1, b_in :: acc2)
        | merge _ = ([], [], [])
    in
      merge (rD, r1, r2, [], [], [])
    end

  fun coalesce3 (shp : int list, s1 : int list, s2 : int list, s3 : int list)
    : int list * int list * int list * int list =
    let
      fun drop1 ([], [], [], [], accD, acc1, acc2, acc3) = (accD, acc1, acc2, acc3)
        | drop1 (d :: ds, a :: aa, b :: bb, c :: cc, accD, acc1, acc2, acc3) =
            if d = 1 then drop1 (ds, aa, bb, cc, accD, acc1, acc2, acc3)
            else drop1 (ds, aa, bb, cc, d :: accD, a :: acc1, b :: acc2, c :: acc3)
        | drop1 _ = ([], [], [], [])
      val (rD, r1, r2, r3) = drop1 (shp, s1, s2, s3, [], [], [], [])
      fun merge ([], [], [], [], accD, acc1, acc2, acc3) = (accD, acc1, acc2, acc3)
        | merge ([d], [a], [b], [c], accD, acc1, acc2, acc3) =
            (d :: accD, a :: acc1, b :: acc2, c :: acc3)
        | merge (d_in :: d_out :: ds, a_in :: a_out :: aa, b_in :: b_out :: bb, c_in :: c_out :: cc,
                 accD, acc1, acc2, acc3) =
            if strideMatches (d_in, a_in, a_out)
               andalso strideMatches (d_in, b_in, b_out)
               andalso strideMatches (d_in, c_in, c_out)
               andalso canMulDims (d_in, d_out) then
              merge ((d_in * d_out) :: ds, a_in :: aa, b_in :: bb, c_in :: cc, accD, acc1, acc2, acc3)
            else
              merge (d_out :: ds, a_out :: aa, b_out :: bb, c_out :: cc,
                     d_in :: accD, a_in :: acc1, b_in :: acc2, c_in :: acc3)
        | merge _ = ([], [], [], [])
    in
      merge (rD, r1, r2, r3, [], [], [], [])
    end

  fun coalesce4 (shp : int list, s1 : int list, s2 : int list, s3 : int list, s4 : int list)
    : int list * int list * int list * int list * int list =
    let
      fun drop1 ([], [], [], [], [], accD, acc1, acc2, acc3, acc4) =
            (accD, acc1, acc2, acc3, acc4)
        | drop1 (d :: ds, a :: aa, b :: bb, c :: cc, e :: ee, accD, acc1, acc2, acc3, acc4) =
            if d = 1 then drop1 (ds, aa, bb, cc, ee, accD, acc1, acc2, acc3, acc4)
            else drop1 (ds, aa, bb, cc, ee, d :: accD, a :: acc1, b :: acc2, c :: acc3, e :: acc4)
        | drop1 _ = ([], [], [], [], [])
      val (rD, r1, r2, r3, r4) = drop1 (shp, s1, s2, s3, s4, [], [], [], [], [])
      fun merge ([], [], [], [], [], accD, acc1, acc2, acc3, acc4) =
            (accD, acc1, acc2, acc3, acc4)
        | merge ([d], [a], [b], [c], [e], accD, acc1, acc2, acc3, acc4) =
            (d :: accD, a :: acc1, b :: acc2, c :: acc3, e :: acc4)
        | merge (d_in :: d_out :: ds, a_in :: a_out :: aa, b_in :: b_out :: bb,
                 c_in :: c_out :: cc, e_in :: e_out :: ee, accD, acc1, acc2, acc3, acc4) =
            if strideMatches (d_in, a_in, a_out)
               andalso strideMatches (d_in, b_in, b_out)
               andalso strideMatches (d_in, c_in, c_out)
               andalso strideMatches (d_in, e_in, e_out)
               andalso canMulDims (d_in, d_out) then
              merge ((d_in * d_out) :: ds, a_in :: aa, b_in :: bb, c_in :: cc, e_in :: ee,
                     accD, acc1, acc2, acc3, acc4)
            else
              merge (d_out :: ds, a_out :: aa, b_out :: bb, c_out :: cc, e_out :: ee,
                     d_in :: accD, a_in :: acc1, b_in :: acc2, c_in :: acc3, e_in :: acc4)
        | merge _ = ([], [], [], [], [])
    in
      merge (rD, r1, r2, r3, r4, [], [], [], [], [])
    end

  fun forEach2 (shp : int list, s1 : int list, o1 : int, s2 : int list, o2 : int,
                f : int * int -> unit) : unit =
    let
      val (cD, c1, c2) = coalesce2 (shp, s1, s2)
      fun recLoop ([], [], [], p1, p2) = f (p1, p2)
        | recLoop ([d], [st1], [st2], p1, p2) =
            let
              fun inner (k, q1, q2) =
                if k >= d then ()
                else (f (q1, q2); inner (k + 1, q1 + st1, q2 + st2))
            in
              inner (0, p1, p2)
            end
        | recLoop (d :: ds, st1 :: ss1, st2 :: ss2, p1, p2) =
            let
              fun outer (k, q1, q2) =
                if k >= d then ()
                else (recLoop (ds, ss1, ss2, q1, q2); outer (k + 1, q1 + st1, q2 + st2))
            in
              outer (0, p1, p2)
            end
        | recLoop _ = ()
    in
      recLoop (cD, c1, c2, o1, o2)
    end

  fun forEach3 (shp : int list, s1 : int list, o1 : int, s2 : int list, o2 : int,
                s3 : int list, o3 : int, f : int * int * int -> unit) : unit =
    let
      val (cD, c1, c2, c3) = coalesce3 (shp, s1, s2, s3)
      fun recLoop ([], [], [], [], p1, p2, p3) = f (p1, p2, p3)
        | recLoop ([d], [st1], [st2], [st3], p1, p2, p3) =
            let
              fun inner (k, q1, q2, q3) =
                if k >= d then ()
                else (f (q1, q2, q3); inner (k + 1, q1 + st1, q2 + st2, q3 + st3))
            in
              inner (0, p1, p2, p3)
            end
        | recLoop (d :: ds, st1 :: ss1, st2 :: ss2, st3 :: ss3, p1, p2, p3) =
            let
              fun outer (k, q1, q2, q3) =
                if k >= d then ()
                else (recLoop (ds, ss1, ss2, ss3, q1, q2, q3);
                      outer (k + 1, q1 + st1, q2 + st2, q3 + st3))
            in
              outer (0, p1, p2, p3)
            end
        | recLoop _ = ()
    in
      recLoop (cD, c1, c2, c3, o1, o2, o3)
    end

  fun forEach4 (shp : int list, s1 : int list, o1 : int, s2 : int list, o2 : int,
                s3 : int list, o3 : int, s4 : int list, o4 : int,
                f : int * int * int * int -> unit) : unit =
    let
      val (cD, c1, c2, c3, c4) = coalesce4 (shp, s1, s2, s3, s4)
      fun recLoop ([], [], [], [], [], p1, p2, p3, p4) = f (p1, p2, p3, p4)
        | recLoop ([d], [st1], [st2], [st3], [st4], p1, p2, p3, p4) =
            let
              fun inner (k, q1, q2, q3, q4) =
                if k >= d then ()
                else (f (q1, q2, q3, q4);
                      inner (k + 1, q1 + st1, q2 + st2, q3 + st3, q4 + st4))
            in
              inner (0, p1, p2, p3, p4)
            end
        | recLoop (d :: ds, st1 :: ss1, st2 :: ss2, st3 :: ss3, st4 :: ss4, p1, p2, p3, p4) =
            let
              fun outer (k, q1, q2, q3, q4) =
                if k >= d then ()
                else (recLoop (ds, ss1, ss2, ss3, ss4, q1, q2, q3, q4);
                      outer (k + 1, q1 + st1, q2 + st2, q3 + st3, q4 + st4))
            in
              outer (0, p1, p2, p3, p4)
            end
        | recLoop _ = ()
    in
      recLoop (cD, c1, c2, c3, c4, o1, o2, o3, o4)
    end

  (* ---- Metadata ---- *)

  fun dtype (x : 'a t) = #dtype x
  fun dtypeId (x : 'a t) = D.id (#dtype x)
  fun shape (x : 'a t) = #shape x
  fun shapeVec (x : 'a t) = Vector.fromList (#shape x)
  fun strides (x : 'a t) = #strides x
  fun rank (x : 'a t) = List.length (#shape x)
  fun dim (x : 'a t, ax : int) = List.nth (#shape x, normAxis (rank x, ax))
  fun size (x : 'a t) = #size x
  fun offset (x : 'a t) = #offset x
  fun cap (x : 'a t) = #cap x
  fun store (x : 'a t) = #store x
  fun makeRaw r : 'a t = r
  fun isScalar (x : 'a t) = null (#shape x)
  fun isEmpty (x : 'a t) = #size x = 0

  (* ---- Copying / Materializing ---- *)

  fun materializeOrder (ord : order) (x : 'a t) : 'a t =
    let
      val dt = #dtype x
      val shp = #shape x
      val n = #size x
      val dstStr = case ord of COrder => cStrides shp | FOrder => fStrides shp
    in
      if n = 0 then
        {dtype = dt, shape = shp, strides = dstStr, offset = 0, size = 0, cap = 0,
         store = D.allocVec dt (0, D.zeroOf dt)}
      else
        let
          val _ = validateShapeForDtype (dt, shp)
        in
          case (ord, #store x, D.id dt) of
            (COrder, SReal64 v, F64) =>
              if isCContiguous x andalso #offset x = 0 andalso RealVector.length v = n then x
              else
                let
                  val dst = RealArray.array (n, 0.0)
                  val () =
                    if isCContiguous x then
                      let
                        val off = #offset x
                        fun loop i =
                          if i >= n then ()
                          else (RealArray.update (dst, i, RealVector.sub (v, off + i)); loop (i + 1))
                      in
                        loop 0
                      end
                    else
                      forEach2 (shp, #strides x, #offset x, dstStr, 0, fn (si, di) =>
                        RealArray.update (dst, di, RealVector.sub (v, si)))
                in
                  {dtype = dt, shape = shp, strides = dstStr, offset = 0, size = n, cap = n,
                   store = SReal64 (RealArray.vector dst)}
                end
          | (COrder, SReal64 v, C128) =>
              if isCContiguous x andalso #offset x = 0 andalso RealVector.length v = 2 * n then x
              else
                let
                  val dst = RealArray.array (2 * n, 0.0)
                  val () =
                    forEach2 (shp, #strides x, #offset x, dstStr, 0, fn (si, di) =>
                      (RealArray.update (dst, 2 * di, RealVector.sub (v, 2 * si));
                       RealArray.update (dst, 2 * di + 1, RealVector.sub (v, 2 * si + 1))))
                in
                  {dtype = dt, shape = shp, strides = dstStr, offset = 0, size = n, cap = n,
                   store = SReal64 (RealArray.vector dst)}
                end
          | _ =>
              let
                val m = D.allocArr dt (n, D.zeroOf dt)
                val () =
                  forEach2 (shp, #strides x, #offset x, dstStr, 0, fn (si, di) =>
                    D.updateArr dt (m, di, D.subVec dt (#store x, si)))
              in
                {dtype = dt, shape = shp, strides = dstStr, offset = 0, size = n, cap = n,
                 store = D.freezeArr dt m}
              end
        end
    end

  fun copy (x : 'a t) : 'a t =
    let
      val dt = #dtype x
      val shp = #shape x
      val n = #size x
      val dstStr = cStrides shp
    in
      if n = 0 then
        {dtype = dt, shape = shp, strides = dstStr, offset = 0, size = 0, cap = 0,
         store = D.allocVec dt (0, D.zeroOf dt)}
      else
        let
          val _ = validateShapeForDtype (dt, shp)
        in
          case (#store x, D.id dt) of
            (SReal64 v, F64) =>
              let
                val dst = RealArray.array (n, 0.0)
                val () =
                  if isCContiguous x then
                    let
                      val off = #offset x
                      fun loop i =
                        if i >= n then ()
                        else (RealArray.update (dst, i, RealVector.sub (v, off + i)); loop (i + 1))
                    in
                      loop 0
                    end
                  else
                    forEach2 (shp, #strides x, #offset x, dstStr, 0, fn (si, di) =>
                      RealArray.update (dst, di, RealVector.sub (v, si)))
              in
                {dtype = dt, shape = shp, strides = dstStr, offset = 0, size = n, cap = n,
                 store = SReal64 (RealArray.vector dst)}
              end
          | _ =>
              let
                val m = D.allocArr dt (n, D.zeroOf dt)
                val () =
                  forEach2 (shp, #strides x, #offset x, dstStr, 0, fn (si, di) =>
                    D.updateArr dt (m, di, D.subVec dt (#store x, si)))
              in
                {dtype = dt, shape = shp, strides = dstStr, offset = 0, size = n, cap = n,
                 store = D.freezeArr dt m}
              end
        end
    end

  fun contiguous (x : 'a t) : 'a t =
    if isCContiguous x andalso #offset x = 0 andalso #cap x = #size x then x
    else if isCContiguous x andalso #size x = 0 then
      {dtype = #dtype x, shape = #shape x, strides = cStrides (#shape x), offset = 0, size = 0, cap = 0,
       store = D.allocVec (#dtype x) (0, D.zeroOf (#dtype x))}
    else materializeOrder COrder x

  fun asOrder (COrder) (x : 'a t) = if isCContiguous x andalso #offset x = 0 andalso #cap x = #size x then x else materializeOrder COrder x
    | asOrder (FOrder) (x : 'a t) = if isFContiguous x andalso #offset x = 0 andalso #cap x = #size x then x else materializeOrder FOrder x

  (* ---- Constructors ---- *)

  fun scalar (dt : 'a dtype) (v : 'a) : 'a t =
    {dtype = dt, shape = [], strides = [], offset = 0, size = 1, cap = 1,
     store = D.allocVec dt (1, v)}

  fun full (dt : 'a dtype) (shp : int list, v : 'a) : 'a t =
    let
      val n = validateShapeForDtype (dt, shp)
    in
      {dtype = dt, shape = shp, strides = cStrides shp, offset = 0, size = n, cap = n,
       store = D.allocVec dt (n, v)}
    end

  fun zeros (dt : 'a dtype) (shp : int list) : 'a t =
    full dt (shp, D.zeroOf dt)

  fun ones (dt : 'a dtype) (shp : int list) : 'a t =
    case D.oneOf dt of
      SOME oneVal => full dt (shp, oneVal)
    | NONE =>
        TensorError.fail (TensorError.UnsupportedDtype,
          "dtype " ^ D.name dt ^ " has no multiplicative identity `one`")

  fun fromList (dt : 'a dtype) (shp : int list, xs : 'a list) : 'a t =
    let
      val n = validateShapeForDtype (dt, shp)
      val m = List.length xs
    in
      if m <> n then
        TensorError.fail (TensorError.ShapeMismatch,
          "fromList: expected " ^ Int.toString n ^ " elements for shape, got " ^ Int.toString m)
      else
        {dtype = dt, shape = shp, strides = cStrides shp, offset = 0, size = n, cap = n,
         store = D.fromListVec dt xs}
    end

  fun fromVector (dt : 'a dtype) (shp : int list, v : 'a vector) : 'a t =
    let
      val n = validateShapeForDtype (dt, shp)
      val m = Vector.length v
    in
      if m <> n then
        TensorError.fail (TensorError.ShapeMismatch,
          "fromVector: expected " ^ Int.toString n ^ " elements for shape, got " ^ Int.toString m)
      else
        {dtype = dt, shape = shp, strides = cStrides shp, offset = 0, size = n, cap = n,
         store = D.fromVecVec dt v}
    end

  fun fromRealVector (shp : int list, v : RealVector.vector) : real t =
    let
      val n = validateShapeForDtype (D.f64, shp)
      val m = RealVector.length v
    in
      if m <> n then
        TensorError.fail (TensorError.ShapeMismatch,
          "fromRealVector: expected " ^ Int.toString n ^ " elements, got " ^ Int.toString m)
      else
        {dtype = D.f64, shape = shp, strides = cStrides shp, offset = 0, size = n, cap = n,
         store = SReal64 v}
    end

  fun toRealVector (x : real t) : RealVector.vector =
    let
      val c = contiguous x
    in
      case #store c of
        SReal64 v =>
          if RealVector.length v = #size c then v
          else RealVector.tabulate (#size c, fn i => RealVector.sub (v, #offset c + i))
      | _ => TensorError.fail (TensorError.DtypeMismatch, "expected float64 tensor")
    end

  fun fromComplex128RealVector (shp : int list, v : RealVector.vector) : D.complex128 t =
    let
      val n = validateShapeForDtype (D.c128, shp)
      val expectedLen = IntInf.* (IntInf.fromInt 2, IntInf.fromInt n)
      val actualLen = IntInf.fromInt (RealVector.length v)
    in
      if actualLen <> expectedLen then
        TensorError.fail (TensorError.ShapeMismatch,
          "fromComplex128RealVector: expected " ^ IntInf.toString expectedLen
          ^ " real elements, got " ^ IntInf.toString actualLen)
      else
        {dtype = D.c128, shape = shp, strides = cStrides shp, offset = 0, size = n, cap = n,
         store = SReal64 v}
    end

  fun toComplex128RealVector (x : D.complex128 t) : RealVector.vector =
    let
      val c = contiguous x
      val n = #size c
    in
      if n = 0 then RealVector.fromList []
      else
        case #store c of
          SReal64 v =>
            if #offset c = 0 andalso RealVector.length v = 2 * n then v
            else RealVector.tabulate (2 * n, fn i => RealVector.sub (v, 2 * (#offset c) + i))
        | _ => TensorError.fail (TensorError.DtypeMismatch, "expected complex128 tensor")
    end

  fun fromBytes (dt : 'a dtype) {shape = shp : int list, order = ord : order, bytes : Word8Vector.vector} : 'a t =
    let
      val id = D.id dt
      val sz =
        case D.itemSize id of
          SOME s => s
        | NONE =>
            TensorError.fail (TensorError.UnsupportedDtype,
              "fromBytes: boxed dtype " ^ D.name dt ^ " has no byte layout")
      val n = validateShapeForDtype (dt, shp)
      val expectedBytes = IntInf.* (IntInf.fromInt n, IntInf.fromInt sz)
      val actualBytes = IntInf.fromInt (Word8Vector.length bytes)
      val () =
        if expectedBytes <> actualBytes then
          TensorError.fail (TensorError.ShapeMismatch,
            "fromBytes: expected " ^ IntInf.toString expectedBytes ^ " bytes, got " ^ IntInf.toString actualBytes)
        else ()
      val str = case ord of COrder => cStrides shp | FOrder => fStrides shp
      val st =
        case id of
          F64 => SReal64 (RealVector.tabulate (n, fn i => BinaryFloat.getF64LE (bytes, i * 8)))
        | C128 => SReal64 (RealVector.tabulate (2 * n, fn i => BinaryFloat.getF64LE (bytes, i * 8)))
        | _ => SBytes bytes
    in
      {dtype = dt, shape = shp, strides = str, offset = 0, size = n, cap = n, store = st}
    end

  fun toCompactBytes (x : 'a t) : Word8Vector.vector =
    let
      val dt = #dtype x
      val id = D.id dt
      val sz =
        case D.itemSize id of
          SOME s => s
        | NONE =>
            TensorError.fail (TensorError.UnsupportedDtype,
              "toCompactBytes: boxed dtype " ^ D.name dt ^ " has no byte layout")
      val c = contiguous x
      val n = #size c
    in
      if n = 0 then Word8Vector.fromList []
      else
        case (#store c, id) of
          (SBytes v, _) =>
            if #offset c = 0 andalso Word8Vector.length v = n * sz then v
            else
              let
                val a = Word8Array.array (n * sz, 0w0)
                val offB = #offset c * sz
                fun loop i =
                  if i >= n * sz then ()
                  else (Word8Array.update (a, i, Word8Vector.sub (v, offB + i)); loop (i + 1))
                val () = loop 0
              in
                Word8Array.vector a
              end
        | (SReal64 v, F64) =>
            let
              val a = Word8Array.array (n * 8, 0w0)
              val off = #offset c
              fun loop i =
                if i >= n then ()
                else (BinaryFloat.setF64LE (a, i * 8, RealVector.sub (v, off + i)); loop (i + 1))
              val () = loop 0
            in
              Word8Array.vector a
            end
        | (SReal64 v, C128) =>
            let
              val a = Word8Array.array (n * 16, 0w0)
              val off = #offset c * 2
              fun loop i =
                if i >= 2 * n then ()
                else (BinaryFloat.setF64LE (a, i * 8, RealVector.sub (v, off + i)); loop (i + 1))
              val () = loop 0
            in
              Word8Array.vector a
            end
        | _ => TensorError.fail (TensorError.UnsupportedDtype, "unsupported backing store for toCompactBytes")
    end

  fun tabulate (dt : 'a dtype) (shp : int list, f : int list -> 'a) : 'a t =
    let
      val n = validateShapeForDtype (dt, shp)
    in
      if n = 0 then zeros dt shp
      else if null shp then scalar dt (f [])
      else
        let
          val rk = List.length shp
          val coords = Array.array (rk, 0)
          val shpArr = Vector.fromList shp
          val m = D.allocArr dt (n, D.zeroOf dt)
          fun bump k =
            if k < 0 then ()
            else
              let
                val next = Array.sub (coords, k) + 1
              in
                if next < Vector.sub (shpArr, k) then Array.update (coords, k, next)
                else (Array.update (coords, k, 0); bump (k - 1))
              end
          fun loop i =
            if i >= n then ()
            else
              let
                val cl = List.tabulate (rk, fn k => Array.sub (coords, k))
                val () = D.updateArr dt (m, i, f cl)
                val () = bump (rk - 1)
              in
                loop (i + 1)
              end
          val () = loop 0
        in
          {dtype = dt, shape = shp, strides = cStrides shp, offset = 0, size = n, cap = n,
           store = D.freezeArr dt m}
        end
    end

  (* ---- Element Access ---- *)

  fun item (x : 'a t) : 'a =
    if #size x <> 1 then
      TensorError.fail (TensorError.ShapeMismatch,
        "item requires tensor of size 1, got size " ^ Int.toString (#size x))
    else
      D.subVec (#dtype x) (#store x, #offset x)

  fun linearIndex (shp : int list, str : int list, off : int, coords : int list) : int =
    if List.length coords <> List.length shp then
      TensorError.fail (TensorError.ShapeMismatch,
        "index rank " ^ Int.toString (List.length coords) ^ " does not match tensor rank "
        ^ Int.toString (List.length shp))
    else
      let
        fun loop ([], [], [], acc) = acc
          | loop (d :: ds, s :: ss, c :: cs, acc) =
              let
                val idx = if c < 0 then d + c else c
              in
                if idx < 0 orelse idx >= d then
                  TensorError.fail (TensorError.OutOfBounds,
                    "index " ^ Int.toString c ^ " out of bounds for axis size " ^ Int.toString d)
                else
                  loop (ds, ss, cs, acc + idx * s)
              end
          | loop _ = TensorError.fail (TensorError.ShapeMismatch, "index rank mismatch")
      in
        loop (shp, str, coords, off)
      end

  fun get (x : 'a t, coords : int list) : 'a =
    let
      val idx = linearIndex (#shape x, #strides x, #offset x, coords)
    in
      D.subVec (#dtype x) (#store x, idx)
    end

  fun toVector (x : 'a t) : 'a vector =
    let
      val n = #size x
      val dt = #dtype x
    in
      if n = 0 then Vector.fromList []
      else if isCContiguous x then
        let
          val off = #offset x
          val st = #store x
        in
          Vector.tabulate (n, fn i => D.subVec dt (st, off + i))
        end
      else
        let
          val arr = Array.array (n, D.zeroOf dt)
          val dstStr = cStrides (#shape x)
          val st = #store x
          val () =
            forEach2 (#shape x, #strides x, #offset x, dstStr, 0, fn (si, di) =>
              Array.update (arr, di, D.subVec dt (st, si)))
        in
          Array.vector arr
        end
    end

  fun toList (x : 'a t) : 'a list =
    let
      val v = toVector x
    in
      List.tabulate (Vector.length v, fn i => Vector.sub (v, i))
    end

  (* ---- Zero-Copy Reshape (`PyArray_AttemptNoCopyReshape`) ---- *)

  fun tryNoCopyReshape (oldShape : int list, oldStrides : int list, oldSize : int,
                        newShape : int list) : int list option =
    if oldSize = 0 then SOME (cStrides newShape)
    else if oldSize = 1 then SOME (List.map (fn _ => 0) newShape)
    else
      let
        (* Drop singleton axes from oldShape/oldStrides *)
        fun filterSingletons ([], []) = []
          | filterSingletons (d :: ds, s :: ss) =
              if d = 1 then filterSingletons (ds, ss)
              else (d, s) :: filterSingletons (ds, ss)
          | filterSingletons _ = []
        (* Coalesce adjacent contiguous old blocks *)
        fun coalesceOld [] = []
          | coalesceOld [(d, s)] = [(d, s)]
          | coalesceOld ((d1, s1) :: (d2, s2) :: rest) =
              if strideMatches (d2, s2, s1) andalso canMulDims (d1, d2) then
                coalesceOld ((d1 * d2, s2) :: rest)
              else (d1, s1) :: coalesceOld ((d2, s2) :: rest)
        val oldBlocks = coalesceOld (filterSingletons (oldShape, oldStrides))

        fun safeMulStride (f : int, s : int) : int option =
          let val p = IntInf.* (IntInf.fromInt f, IntInf.fromInt s)
          in if IntInf.>= (p, minIntInf) andalso IntInf.<= (p, maxIntInf) then SOME (IntInf.toInt p) else NONE end

        fun assignChunk (ns, 1, _, acc) = SOME (List.rev acc, ns)
          | assignChunk (1 :: ns, target, baseStride, acc) =
              let val st = case safeMulStride (target, baseStride) of SOME v => v | NONE => 0
              in assignChunk (ns, target, baseStride, st :: acc) end
          | assignChunk (n :: ns, target, baseStride, acc) =
              if target mod n <> 0 then NONE
              else
                let
                  val rem = target div n
                in
                  case safeMulStride (rem, baseStride) of
                    NONE => NONE
                  | SOME st => assignChunk (ns, rem, baseStride, st :: acc)
                end
          | assignChunk ([], _, _, _) = NONE

        fun matchAll ([], []) = SOME []
          | matchAll ([], 1 :: ns) =
              (case matchAll ([], ns) of SOME ss => SOME (0 :: ss) | NONE => NONE)
          | matchAll ([], _) = NONE
          | matchAll ((cd, cs) :: blocks, ns) =
              (case assignChunk (ns, cd, cs, []) of
                 NONE => NONE
               | SOME (chunkStr, restNs) =>
                   (case matchAll (blocks, restNs) of
                      NONE => NONE
                    | SOME tailStr => SOME (chunkStr @ tailStr)))
      in
        matchAll (oldBlocks, newShape)
      end

  fun resolveReshape (oldSize : int, spec : int list) : int list =
    let
      val lim = TensorError.defaultLimits
      val () =
        if List.length spec > #maxRank lim then
          TensorError.fail (TensorError.LimitExceeded, "reshape rank exceeds maxRank")
        else ()
      fun scan ([], negCount, knownProd) = (negCount, knownProd)
        | scan (d :: ds, negCount, knownProd) =
            if d = ~1 then scan (ds, negCount + 1, knownProd)
            else if d < 0 then
              TensorError.fail (TensorError.InvalidShape,
                "invalid dimension " ^ Int.toString d ^ " in reshape")
            else scan (ds, negCount, IntInf.* (knownProd, IntInf.fromInt d))
      val (negCount, knownProd) = scan (spec, 0, IntInf.fromInt 1)
      val oldInf = IntInf.fromInt oldSize
    in
      if negCount > 1 then
        TensorError.fail (TensorError.InvalidShape, "can only specify one unknown dimension (-1)")
      else if negCount = 0 then
        if knownProd <> oldInf then
          TensorError.fail (TensorError.ShapeMismatch,
            "cannot reshape size " ^ Int.toString oldSize ^ " into size " ^ IntInf.toString knownProd)
        else spec
      else if knownProd = IntInf.fromInt 0 then
        TensorError.fail (TensorError.InvalidShape,
          "cannot infer unknown dimension (-1) when other dimensions have size 0")
      else if IntInf.mod (oldInf, knownProd) <> IntInf.fromInt 0 then
        TensorError.fail (TensorError.ShapeMismatch,
          "cannot reshape size " ^ Int.toString oldSize ^ " with known factor " ^ IntInf.toString knownProd)
      else
        let
          val inferred = IntInf.toInt (IntInf.div (oldInf, knownProd))
        in
          List.map (fn d => if d = ~1 then inferred else d) spec
        end
    end

  fun reshape (x : 'a t, spec : int list) : 'a t =
    let
      val newShp = resolveReshape (#size x, spec)
    in
      case tryNoCopyReshape (#shape x, #strides x, #size x, newShp) of
        SOME newStr =>
          {dtype = #dtype x, shape = newShp, strides = newStr,
           offset = #offset x, size = #size x, cap = #cap x, store = #store x}
      | NONE =>
          let
            val c = contiguous x
          in
            {dtype = #dtype c, shape = newShp, strides = cStrides newShp,
             offset = #offset c, size = #size c, cap = #cap c, store = #store c}
          end
    end

  fun flatten (x : 'a t) : 'a t =
    let
      val c = copy x
    in
      {dtype = #dtype c, shape = [#size c], strides = [1],
       offset = 0, size = #size c, cap = #cap c, store = #store c}
    end

  fun ravel (x : 'a t) : 'a t = reshape (x, [~1])

  fun permute (x : 'a t, axes : int list) : 'a t =
    let
      val rk = rank x
      val () =
        if List.length axes <> rk then
          TensorError.fail (TensorError.InvalidAxis,
            "permute: expected " ^ Int.toString rk ^ " axes, got " ^ Int.toString (List.length axes))
        else ()
      val norm = List.map (fn a => normAxis (rk, a)) axes
      val seen = Array.array (rk, false)
      val () =
        List.app (fn a =>
          if Array.sub (seen, a) then
            TensorError.fail (TensorError.InvalidAxis, "permute: duplicate axis " ^ Int.toString a)
          else Array.update (seen, a, true)) norm
      val shpV = Vector.fromList (#shape x)
      val strV = Vector.fromList (#strides x)
    in
      {dtype = #dtype x,
       shape = List.map (fn a => Vector.sub (shpV, a)) norm,
       strides = List.map (fn a => Vector.sub (strV, a)) norm,
       offset = #offset x,
       size = #size x,
       cap = #cap x,
       store = #store x}
    end

  fun transpose (x : 'a t) : 'a t =
    {dtype = #dtype x,
     shape = List.rev (#shape x),
     strides = List.rev (#strides x),
     offset = #offset x,
     size = #size x,
     cap = #cap x,
     store = #store x}

  fun transpose2d (x : 'a t) : 'a t =
    let
      val rk = rank x
    in
      if rk < 2 then
        TensorError.fail (TensorError.InvalidShape,
          "transpose2d requires rank >= 2, got rank " ^ Int.toString rk)
      else
        let
          val axes = List.tabulate (rk, fn i =>
            if i = rk - 2 then rk - 1
            else if i = rk - 1 then rk - 2
            else i)
        in
          permute (x, axes)
        end
    end

  fun swapAxes (x : 'a t, a : int, b : int) : 'a t =
    let
      val rk = rank x
      val na = normAxis (rk, a)
      val nb = normAxis (rk, b)
      val axes = List.tabulate (rk, fn i =>
        if i = na then nb else if i = nb then na else i)
    in
      permute (x, axes)
    end

  fun moveAxis (x : 'a t, src : int, dst : int) : 'a t =
    let
      val rk = rank x
      val ns = normAxis (rk, src)
      val nd = normAxis (rk, dst)
      val without = List.filter (fn i => i <> ns) (List.tabulate (rk, fn i => i))
      fun insertAt (0, xs) = ns :: xs
        | insertAt (k, y :: ys) = y :: insertAt (k - 1, ys)
        | insertAt (_, []) = [ns]
    in
      permute (x, insertAt (nd, without))
    end

  fun squeeze (x : 'a t, axesOpt : int list option) : 'a t =
    let
      val rk = rank x
      val drop = Array.array (rk, false)
      val () =
        case axesOpt of
          NONE =>
            let
              fun mark (_, []) = ()
                | mark (i, d :: ds) = (if d = 1 then Array.update (drop, i, true) else (); mark (i + 1, ds))
            in
              mark (0, #shape x)
            end
        | SOME axes =>
            let
              val shpV = Vector.fromList (#shape x)
            in
              List.app (fn a =>
                let
                  val na = normAxis (rk, a)
                in
                  if Array.sub (drop, na) then
                    TensorError.fail (TensorError.InvalidAxis, "squeeze: duplicate axis " ^ Int.toString a)
                  else if Vector.sub (shpV, na) <> 1 then
                    TensorError.fail (TensorError.InvalidShape,
                      "cannot squeeze axis " ^ Int.toString na ^ " of size " ^ Int.toString (Vector.sub (shpV, na)))
                  else Array.update (drop, na, true)
                end) axes
            end
      fun keep (_, [], [], accD, accS) = (List.rev accD, List.rev accS)
        | keep (i, d :: ds, s :: ss, accD, accS) =
            if Array.sub (drop, i) then keep (i + 1, ds, ss, accD, accS)
            else keep (i + 1, ds, ss, d :: accD, s :: accS)
        | keep _ = ([], [])
      val (newShp, newStr) = keep (0, #shape x, #strides x, [], [])
    in
      {dtype = #dtype x, shape = newShp, strides = newStr,
       offset = #offset x, size = #size x, cap = #cap x, store = #store x}
    end

  fun unsqueeze (x : 'a t, ax : int) : 'a t =
    let
      val rk = rank x
      val rk1 = rk + 1
      val lim = TensorError.defaultLimits
      val () =
        if rk1 > #maxRank lim then
          TensorError.fail (TensorError.LimitExceeded, "unsqueeze rank exceeds maxRank")
        else ()
      val na = if ax < 0 then rk1 + ax else ax
      val () =
        if na < 0 orelse na > rk then
          TensorError.fail (TensorError.InvalidAxis,
            "unsqueeze axis " ^ Int.toString ax ^ " out of bounds for rank " ^ Int.toString rk)
        else ()
      fun ins (0, xs, v) = v :: xs
        | ins (k, y :: ys, v) = y :: ins (k - 1, ys, v)
        | ins (_, [], v) = [v]
    in
      {dtype = #dtype x,
       shape = ins (na, #shape x, 1),
       strides = ins (na, #strides x, 0),
       offset = #offset x,
       size = #size x,
       cap = #cap x,
       store = #store x}
    end

  (* ---- Broadcasting ---- *)

  fun broadcastShapes (s1 : int list, s2 : int list) : int list =
    let
      val _ = validateShape s1
      val _ = validateShape s2
      val r1 = List.length s1
      val r2 = List.length s2
      val r = Int.max (r1, r2)
      fun pad (len, s) = List.tabulate (r - len, fn _ => 1) @ s
      val p1 = pad (r1, s1)
      val p2 = pad (r2, s2)
      val res =
        ListPair.map (fn (a, b) =>
          if a = b then a
          else if a = 1 then b
          else if b = 1 then a
          else
            TensorError.fail (TensorError.BroadcastError,
              "shapes cannot broadcast along dimensions " ^ Int.toString a ^ " and " ^ Int.toString b))
          (p1, p2)
      val _ = validateShape res
    in
      res
    end

  fun broadcastTo (x : 'a t, target : int list) : 'a t =
    let
      val newSize = validateShape target
      val rSrc = rank x
      val rDst = List.length target
      val () =
        if rSrc > rDst then
          TensorError.fail (TensorError.BroadcastError,
            "cannot broadcast rank " ^ Int.toString rSrc ^ " to rank " ^ Int.toString rDst)
        else ()
      val pad = rDst - rSrc
      val srcShp = List.tabulate (pad, fn _ => 1) @ #shape x
      val srcStr = List.tabulate (pad, fn _ => 0) @ #strides x
      val newStr =
        ListPair.map (fn ((ds, ss), dt) =>
          if ds = dt then ss
          else if ds = 1 then 0
          else
            TensorError.fail (TensorError.BroadcastError,
              "cannot broadcast axis size " ^ Int.toString ds ^ " to " ^ Int.toString dt))
          (ListPair.zip (srcShp, srcStr), target)
    in
      {dtype = #dtype x, shape = target, strides = newStr,
       offset = #offset x, size = newSize, cap = #cap x, store = #store x}
    end

  fun broadcastArrays ([] : 'a t list) : 'a t list = []
    | broadcastArrays (ts as (t0 :: rest)) =
        let
          val target = List.foldl (fn (t, acc) => broadcastShapes (acc, #shape t)) (#shape t0) rest
        in
          List.map (fn t => broadcastTo (t, target)) ts
        end

  (* ---- Strided Slicing ---- *)

  fun sliceMeta (shp : int list, str : int list, off : int, items : slice_item list)
    : int list * int list * int =
    let
      val rk = List.length shp
      fun countConsumable ([], ellCount, acc) = (ellCount, acc)
        | countConsumable (NewAxis :: rest, ellCount, acc) = countConsumable (rest, ellCount, acc)
        | countConsumable (Ellipsis :: rest, ellCount, acc) = countConsumable (rest, ellCount + 1, acc)
        | countConsumable (_ :: rest, ellCount, acc) = countConsumable (rest, ellCount, acc + 1)
      val (ellCount, consumed) = countConsumable (items, 0, 0)
      val () =
        if ellCount > 1 then
          TensorError.fail (TensorError.InvalidAxis, "slice: at most one Ellipsis is allowed")
        else if consumed > rk then
          TensorError.fail (TensorError.InvalidAxis,
            "slice: too many indices (" ^ Int.toString consumed ^ ") for rank " ^ Int.toString rk)
        else ()
      val ellLen = rk - consumed
      fun expand [] =
            if ellCount = 0 then List.tabulate (ellLen, fn _ => All) else []
        | expand (Ellipsis :: rest) =
            List.tabulate (ellLen, fn _ => All) @ expand rest
        | expand (it :: rest) = it :: expand rest
      val fullItems =
        if ellCount > 0 then expand items
        else items @ List.tabulate (ellLen, fn _ => All)

      fun adjustRange (d : int, startOpt : int option, stopOpt : int option, stepOpt : int option)
        : int * int * int =
        let
          val stp =
            case stepOpt of
              NONE => 1
            | SOME s =>
                if s = 0 then TensorError.fail (TensorError.InvalidStride, "slice step cannot be zero")
                else s
        in
          if stp > 0 then
            let
              val st0 = case startOpt of NONE => 0 | SOME a => if a < 0 then d + a else a
              val st = Int.max (0, Int.min (d, st0))
              val sp0 = case stopOpt of NONE => d | SOME b => if b < 0 then d + b else b
              val sp = Int.max (0, Int.min (d, sp0))
              val len = if sp <= st then 0 else 1 + (sp - st - 1) div stp
            in
              (if len = 0 then 0 else st, len, stp)
            end
          else
            let
              val st0 = case startOpt of NONE => d - 1 | SOME a => if a < 0 then d + a else a
              val st = if st0 < 0 then ~1 else if st0 >= d then d - 1 else st0
              val sp0 = case stopOpt of NONE => ~1 | SOME b => if b < 0 then d + b else b
              val sp = if sp0 < 0 then ~1 else if sp0 >= d then d - 1 else sp0
              val astpInf = IntInf.~ (IntInf.fromInt stp)
              val len =
                if st <= sp then 0
                else 1 + IntInf.toInt (IntInf.div (IntInf.fromInt (st - sp - 1), astpInf))
            in
              (if len = 0 then 0 else st, len, stp)
            end
        end

      fun step ([], [], [], curOff, accD, accS) =
            (List.rev accD, List.rev accS, curOff)
        | step (NewAxis :: its, ds, ss, curOff, accD, accS) =
            step (its, ds, ss, curOff, 1 :: accD, 0 :: accS)
        | step (All :: its, d :: ds, s :: ss, curOff, accD, accS) =
            step (its, ds, ss, curOff, d :: accD, s :: accS)
        | step (Idx idx :: its, d :: ds, s :: ss, curOff, accD, accS) =
            let
              val i = if idx < 0 then d + idx else idx
              val () =
                if i < 0 orelse i >= d then
                  TensorError.fail (TensorError.OutOfBounds,
                    "slice index " ^ Int.toString idx ^ " out of bounds for axis size " ^ Int.toString d)
                else ()
            in
              step (its, ds, ss, curOff + i * s, accD, accS)
            end
        | step (Range {start, stop, step = stp} :: its, d :: ds, s :: ss, curOff, accD, accS) =
            let
              val (st, len, effStep) = adjustRange (d, start, stop, stp)
              val strInf = IntInf.* (IntInf.fromInt s, IntInf.fromInt effStep)
              val newS =
                if IntInf.>= (strInf, minIntInf) andalso IntInf.<= (strInf, maxIntInf) then
                  IntInf.toInt strInf
                else if len <= 1 then 0
                else TensorError.fail (TensorError.InvalidStride, "slice: stride overflow")
            in
              step (its, ds, ss, curOff + st * s, len :: accD, newS :: accS)
            end
        | step _ = TensorError.fail (TensorError.InvalidAxis, "slice item mismatch")

      val (newShp, newStr, newOff) = step (fullItems, shp, str, off, [], [])
      val _ = validateShape newShp
    in
      (newShp, newStr, newOff)
    end

  fun slice (x : 'a t, items : slice_item list) : 'a t =
    let
      val (newShp, newStr, newOff0) = sliceMeta (#shape x, #strides x, #offset x, items)
      val newSize = validateShape newShp
      val newOff = if newSize = 0 then 0 else newOff0
      val () = checkBounds (newShp, newStr, newOff, #cap x)
    in
      {dtype = #dtype x, shape = newShp, strides = newStr,
       offset = newOff, size = newSize, cap = #cap x, store = #store x}
    end

  fun flip (x : 'a t, axes : int list) : 'a t =
    let
      val rk = rank x
      val flipArr = Array.array (rk, false)
      val () =
        List.app (fn a =>
          let
            val na = normAxis (rk, a)
          in
            if Array.sub (flipArr, na) then
              TensorError.fail (TensorError.InvalidAxis, "flip: duplicate axis " ^ Int.toString a)
            else Array.update (flipArr, na, true)
          end) axes
      fun walk (_, [], [], curOff, accS) = (List.rev accS, curOff)
        | walk (i, d :: ds, s :: ss, curOff, accS) =
            if Array.sub (flipArr, i) then
              let
                val off' = if d > 0 then curOff + (d - 1) * s else curOff
              in
                walk (i + 1, ds, ss, off', (~s) :: accS)
              end
            else
              walk (i + 1, ds, ss, curOff, s :: accS)
        | walk _ = ([], 0)
      val (newStr, newOff0) = walk (0, #shape x, #strides x, #offset x, [])
      val newOff = if #size x = 0 then 0 else newOff0
      val () = checkBounds (#shape x, newStr, newOff, #cap x)
    in
      {dtype = #dtype x, shape = #shape x, strides = newStr,
       offset = newOff, size = #size x, cap = #cap x, store = #store x}
    end

  fun diagonal {offset = diagOff : int, axis1 : int, axis2 : int} (x : 'a t) : 'a t =
    let
      val rk = rank x
      val () =
        if rk < 2 then
          TensorError.fail (TensorError.InvalidShape, "diagonal requires rank >= 2")
        else ()
      val a1 = normAxis (rk, axis1)
      val a2 = normAxis (rk, axis2)
      val () =
        if a1 = a2 then
          TensorError.fail (TensorError.InvalidAxis, "diagonal: axis1 and axis2 must be distinct")
        else ()
      val shpV = Vector.fromList (#shape x)
      val strV = Vector.fromList (#strides x)
      val d1 = Vector.sub (shpV, a1)
      val d2 = Vector.sub (shpV, a2)
      val s1 = Vector.sub (strV, a1)
      val s2 = Vector.sub (strV, a2)
      val diagInf = IntInf.fromInt diagOff
      val d1Inf = IntInf.fromInt d1
      val d2Inf = IntInf.fromInt d2
      val zeroInf = IntInf.fromInt 0
      val (diagLen, newOff0) =
        if diagOff >= 0 then
          let
            val l = IntInf.toInt (IntInf.max (zeroInf, IntInf.min (d1Inf, IntInf.- (d2Inf, diagInf))))
            val off' = if l > 0 then #offset x + diagOff * s2 else #offset x
          in
            (l, off')
          end
        else
          let
            val kInf = IntInf.~ diagInf
            val l = IntInf.toInt (IntInf.max (zeroInf, IntInf.min (IntInf.- (d1Inf, kInf), d2Inf)))
            val off' = if l > 0 then #offset x + IntInf.toInt kInf * s1 else #offset x
          in
            (l, off')
          end
      fun keep (i, accD, accS) =
        if i >= rk then (List.rev (diagLen :: accD), List.rev ((s1 + s2) :: accS))
        else if i = a1 orelse i = a2 then keep (i + 1, accD, accS)
        else keep (i + 1, Vector.sub (shpV, i) :: accD, Vector.sub (strV, i) :: accS)
      val (newShp, newStr) = keep (0, [], [])
      val newSize = validateShape newShp
      val newOff = if newSize = 0 then 0 else newOff0
      val () = checkBounds (newShp, newStr, newOff, #cap x)
    in
      {dtype = #dtype x, shape = newShp, strides = newStr,
       offset = newOff, size = newSize, cap = #cap x, store = #store x}
    end

  fun asStrided {shape = newShp : int list, strides = newStr : int list, offset = newOff : int} (x : 'a t) : 'a t =
    let
      val newSize = validateShape newShp
      val () = checkBounds (newShp, newStr, newOff, #cap x)
    in
      {dtype = #dtype x, shape = newShp, strides = newStr,
       offset = newOff, size = newSize, cap = #cap x, store = #store x}
    end

  fun unfold {axis : int, size = winSize : int, step : int} (x : 'a t) : 'a t =
    let
      val rk = rank x
      val ax = normAxis (rk, axis)
      val () =
        if winSize <= 0 then
          TensorError.fail (TensorError.InvalidShape, "unfold: window size must be positive")
        else if step <= 0 then
          TensorError.fail (TensorError.InvalidStride, "unfold: step must be positive")
        else ()
      val shpV = Vector.fromList (#shape x)
      val strV = Vector.fromList (#strides x)
      val dAx = Vector.sub (shpV, ax)
      val sAx = Vector.sub (strV, ax)
      val () =
        if winSize > dAx then
          TensorError.fail (TensorError.InvalidShape,
            "unfold: window size " ^ Int.toString winSize ^ " exceeds axis size " ^ Int.toString dAx)
        else ()
      val nWin = (dAx - winSize) div step + 1
      val stepStr =
        let val p = IntInf.* (IntInf.fromInt sAx, IntInf.fromInt step)
        in
          if IntInf.>= (p, minIntInf) andalso IntInf.<= (p, maxIntInf) then IntInf.toInt p
          else if nWin <= 1 then 0
          else TensorError.fail (TensorError.InvalidStride, "unfold: stride overflow")
        end
      val newShp =
        List.tabulate (rk, fn i => if i = ax then nWin else Vector.sub (shpV, i)) @ [winSize]
      val newStr =
        List.tabulate (rk, fn i => if i = ax then stepStr else Vector.sub (strV, i)) @ [sAx]
      val newSize = validateShape newShp
      val newOff = if newSize = 0 then 0 else #offset x
      val () = checkBounds (newShp, newStr, newOff, #cap x)
    in
      {dtype = #dtype x, shape = newShp, strides = newStr,
       offset = newOff, size = newSize, cap = #cap x, store = #store x}
    end

  (* ---- Casting & Elementwise Ops ---- *)

  fun cast (dstDt : 'b dtype) (x : 'a t) : 'b t =
    let
      val srcDt = #dtype x
      val srcId = D.id srcDt
      val dstId = D.id dstDt
      val shp = #shape x
      val n = validateShapeForDtype (dstDt, shp)
      val isBoxedSrc = case srcId of Boxed _ => true | _ => false
      val isBoxedDst = case dstId of Boxed _ => true | _ => false
    in
      if isBoxedSrc orelse isBoxedDst then
        if sameId (srcId, dstId) then
          if n = 0 then zeros dstDt shp
          else
            let
              val c = copy x
            in
              case #store c of
                SBoxed ex =>
                  (case D.unpackBoxed dstDt ex of
                     SOME v =>
                       {dtype = dstDt, shape = #shape c, strides = #strides c,
                        offset = 0, size = n, cap = n, store = D.fromVecVec dstDt v}
                   | NONE => TensorError.fail (TensorError.DtypeMismatch, "boxed witness mismatch in cast"))
              | _ => TensorError.fail (TensorError.DtypeMismatch, "expected boxed store")
            end
        else
          TensorError.fail (TensorError.UnsupportedDtype,
            "cannot cast " ^ D.name srcDt ^ " to " ^ D.name dstDt)
      else if n = 0 then zeros dstDt shp
      else if sameId (srcId, dstId) andalso srcId = D.F64 then
        let
          val c = copy x
        in
          {dtype = dstDt, shape = #shape c, strides = #strides c,
           offset = 0, size = n, cap = n, store = #store c}
        end
      else
        let
          val conv : 'a -> 'b =
            if sameId (srcId, dstId) then
              if D.isInt srcId then
                (case (D.toIntInfOpt srcDt, D.fromIntInfOpt dstDt) of
                   (SOME f, SOME g) => g o f
                 | _ => fn _ => D.zeroOf dstDt)
              else if srcId = D.Rational then
                (case (D.toRationalOpt srcDt, D.fromRationalOpt dstDt) of
                   (SOME f, SOME g) => g o f
                 | _ => fn _ => D.zeroOf dstDt)
              else if D.isBool srcId then
                (case (D.toBoolOpt srcDt, D.fromBoolOpt dstDt) of
                   (SOME f, SOME g) => g o f
                 | _ => fn _ => D.zeroOf dstDt)
              else if D.isFloat srcId then
                (case (D.toRealOpt srcDt, D.fromRealOpt dstDt) of
                   (SOME f, SOME g) => g o f
                 | _ => fn _ => D.zeroOf dstDt)
              else
                (case (D.toC128Opt srcDt, D.fromC128Opt dstDt) of
                   (SOME f, SOME g) => g o f
                 | _ => fn _ => D.zeroOf dstDt)
            else if D.isBool dstId then
              (case D.toBoolOpt srcDt of
                 SOME f =>
                   (case D.fromBoolOpt dstDt of
                      SOME g => g o f
                    | NONE => TensorError.fail (TensorError.UnsupportedDtype, "cannot cast to bool"))
               | NONE => TensorError.fail (TensorError.UnsupportedDtype, "cannot cast " ^ D.name srcDt ^ " to bool"))
            else if D.isBool srcId then
              (case (D.toBoolOpt srcDt, D.fromBoolOpt dstDt) of
                 (SOME f, SOME g) => g o f
               | _ => TensorError.fail (TensorError.UnsupportedDtype, "cannot cast bool to " ^ D.name dstDt))
            else if D.isComplex srcId orelse D.isComplex dstId then
              (case (D.toC128Opt srcDt, D.fromC128Opt dstDt) of
                 (SOME f, SOME g) => g o f
               | _ => TensorError.fail (TensorError.UnsupportedDtype,
                        "cannot cast " ^ D.name srcDt ^ " to " ^ D.name dstDt))
            else if D.isInt srcId andalso D.isInt dstId then
              (case (D.toIntInfOpt srcDt, D.fromIntInfOpt dstDt) of
                 (SOME f, SOME g) => g o f
               | _ => TensorError.fail (TensorError.UnsupportedDtype,
                        "cannot cast " ^ D.name srcDt ^ " to " ^ D.name dstDt))
            else
              case (srcId, dstId) of
                (Rational, _) =>
                  (case (D.toRationalOpt srcDt, D.fromRationalOpt dstDt) of
                     (SOME f, SOME g) => g o f
                   | _ => TensorError.fail (TensorError.UnsupportedDtype,
                            "cannot cast rational to " ^ D.name dstDt))
              | (_, D.Rational) =>
                  (case D.fromRationalOpt dstDt of
                     SOME g =>
                       if D.isInt srcId then
                         (case D.toIntInfOpt srcDt of
                            SOME ti => g o Rational.fromIntInf o ti
                          | NONE => TensorError.fail (TensorError.UnsupportedDtype, "cannot cast to rational"))
                       else
                         (case D.toRealOpt srcDt of
                            SOME rFn => (fn a =>
                              case Rational.fromRealExact (rFn a) of
                                SOME q => g q
                              | NONE => TensorError.fail (TensorError.NonFiniteInput, "non-finite real to rational"))
                          | NONE => TensorError.fail (TensorError.UnsupportedDtype, "cannot cast to rational"))
                   | NONE => TensorError.fail (TensorError.UnsupportedDtype,
                               "cannot cast " ^ D.name srcDt ^ " to rational"))
              | _ =>
                  (case (D.toRealOpt srcDt, D.fromRealOpt dstDt) of
                     (SOME f, SOME g) => g o f
                   | _ => TensorError.fail (TensorError.UnsupportedDtype,
                            "cannot cast " ^ D.name srcDt ^ " to " ^ D.name dstDt))
          val m = D.allocArr dstDt (n, D.zeroOf dstDt)
          val dstStr = cStrides shp
          val st = #store x
          val () =
            forEach2 (shp, #strides x, #offset x, dstStr, 0, fn (si, di) =>
              D.updateArr dstDt (m, di, conv (D.subVec srcDt (st, si))))
        in
          {dtype = dstDt, shape = shp, strides = dstStr, offset = 0, size = n, cap = n,
           store = D.freezeArr dstDt m}
        end
    end

  fun binRingOp (opName : string, getFn : 'a D.ring_ops -> ('a * 'a -> 'a))
                (a : 'a t, b : 'a t) : 'a t =
    let
      val () = checkSameDtype (a, b)
      val dt = #dtype a
      val rops =
        case D.ringOps dt of
          SOME r => r
        | NONE => TensorError.fail (TensorError.UnsupportedDtype,
                    opName ^ ": dtype " ^ D.name dt ^ " does not support ring arithmetic")
      val f = getFn rops
      val outShp = broadcastShapes (#shape a, #shape b)
      val n = validateShapeForDtype (dt, outShp)
      val ba = broadcastTo (a, outShp)
      val bb = broadcastTo (b, outShp)
      val dstStr = cStrides outShp
    in
      if n = 0 then zeros dt outShp
      else
        case (D.id dt, #store ba, #store bb) of
          (F64, SReal64 va, SReal64 vb) =>
            let
              val dst = RealArray.array (n, 0.0)
              val f64Op : real * real -> real =
                case opName of
                  "add" => Real.+
                | "sub" => Real.-
                | _ => Real.*
              val () =
                if isCContiguous ba andalso isCContiguous bb then
                  let
                    val offA = #offset ba
                    val offB = #offset bb
                    fun loop i =
                      if i >= n then ()
                      else
                        (RealArray.update (dst, i,
                           f64Op (RealVector.sub (va, offA + i), RealVector.sub (vb, offB + i)));
                         loop (i + 1))
                  in
                    loop 0
                  end
                else
                  forEach3 (outShp, #strides ba, #offset ba, #strides bb, #offset bb, dstStr, 0,
                    fn (ia, ib, ic) =>
                      RealArray.update (dst, ic, f64Op (RealVector.sub (va, ia), RealVector.sub (vb, ib))))
            in
              {dtype = dt, shape = outShp, strides = dstStr, offset = 0, size = n, cap = n,
               store = SReal64 (RealArray.vector dst)}
            end
        | _ =>
            let
              val dst = D.allocArr dt (n, D.zeroOf dt)
              val sa = #store ba
              val sb = #store bb
              val () =
                forEach3 (outShp, #strides ba, #offset ba, #strides bb, #offset bb, dstStr, 0,
                  fn (ia, ib, ic) =>
                    D.updateArr dt (dst, ic, f (D.subVec dt (sa, ia), D.subVec dt (sb, ib))))
            in
              {dtype = dt, shape = outShp, strides = dstStr, offset = 0, size = n, cap = n,
               store = D.freezeArr dt dst}
            end
    end

  fun add (a, b) = binRingOp ("add", #add) (a, b)
  fun sub (a, b) = binRingOp ("sub", #sub) (a, b)
  fun mul (a, b) = binRingOp ("mul", #mul) (a, b)

  fun op div (a : 'a t, b : 'a t) : 'a t =
    let
      val () = checkSameDtype (a, b)
      val dt = #dtype a
      val outShp = broadcastShapes (#shape a, #shape b)
      val n = validateShapeForDtype (dt, outShp)
      val ba = broadcastTo (a, outShp)
      val bb = broadcastTo (b, outShp)
      val dstStr = cStrides outShp
    in
      if n = 0 then zeros dt outShp
      else
        case (D.id dt, #store ba, #store bb) of
          (F64, SReal64 va, SReal64 vb) =>
            let
              val dst = RealArray.array (n, 0.0)
              val () =
                if isCContiguous ba andalso isCContiguous bb then
                  let
                    val offA = #offset ba
                    val offB = #offset bb
                    fun loop i =
                      if i >= n then ()
                      else
                        (RealArray.update (dst, i,
                           RealVector.sub (va, offA + i) / RealVector.sub (vb, offB + i));
                         loop (i + 1))
                  in
                    loop 0
                  end
                else
                  forEach3 (outShp, #strides ba, #offset ba, #strides bb, #offset bb, dstStr, 0,
                    fn (ia, ib, ic) =>
                      RealArray.update (dst, ic, RealVector.sub (va, ia) / RealVector.sub (vb, ib)))
            in
              {dtype = dt, shape = outShp, strides = dstStr, offset = 0, size = n, cap = n,
               store = SReal64 (RealArray.vector dst)}
            end
        | _ =>
            case D.fieldOps dt of
              SOME fops =>
                let
                  val f = #div fops
                  val dst = D.allocArr dt (n, D.zeroOf dt)
                  val sa = #store ba
                  val sb = #store bb
                  val () =
                    forEach3 (outShp, #strides ba, #offset ba, #strides bb, #offset bb, dstStr, 0,
                      fn (ia, ib, ic) =>
                        D.updateArr dt (dst, ic, f (D.subVec dt (sa, ia), D.subVec dt (sb, ib))))
                in
                  {dtype = dt, shape = outShp, strides = dstStr, offset = 0, size = n, cap = n,
                   store = D.freezeArr dt dst}
                end
            | NONE =>
                TensorError.fail (TensorError.UnsupportedDtype,
                  "div: dtype " ^ D.name dt ^ " does not support field division")
    end

  (* ---- Mutable Tensor Handles ---- *)

  fun mutFull (dt : 'a dtype) (shp : int list, v : 'a) : 'a mut =
    let
      val n = validateShapeForDtype (dt, shp)
    in
      {dtype = dt, shape = shp, strides = cStrides shp, offset = 0, size = n, cap = n,
       store = D.allocArr dt (n, v)}
    end

  fun mutZeros (dt : 'a dtype) (shp : int list) : 'a mut =
    mutFull dt (shp, D.zeroOf dt)

  fun mutEmpty (dt : 'a dtype) (shp : int list) : 'a mut =
    mutZeros dt shp

  fun mutThaw (x : 'a t) : 'a mut =
    let
      val c = copy x
    in
      {dtype = #dtype c, shape = #shape c, strides = #strides c,
       offset = 0, size = #size c, cap = #cap c, store = D.thawVec (#dtype c) (#store c)}
    end

  fun mutFreeze (m : 'a mut) : 'a t =
    let
      val dt = #dtype m
      val shp = #shape m
      val n = #size m
      val dstStr = cStrides shp
    in
      if n = 0 then zeros dt shp
      else
        let
          val out = D.allocArr dt (n, D.zeroOf dt)
          val st = #store m
          val () =
            forEach2 (shp, #strides m, #offset m, dstStr, 0, fn (si, di) =>
              D.updateArr dt (out, di, D.subArr dt (st, si)))
        in
          {dtype = dt, shape = shp, strides = dstStr, offset = 0, size = n, cap = n,
           store = D.freezeArr dt out}
        end
    end

  fun mutWithMut (dt : 'a dtype) (shp : int list) (f : 'a mut -> unit) : 'a t =
    let
      val m = mutZeros dt shp
      val () = f m
    in
      mutFreeze m
    end

  fun mutShape (m : 'a mut) = #shape m
  fun mutStrides (m : 'a mut) = #strides m
  fun mutRank (m : 'a mut) = List.length (#shape m)
  fun mutSize (m : 'a mut) = #size m
  fun mutOffset (m : 'a mut) = #offset m
  fun mutDtype (m : 'a mut) = #dtype m
  fun mutStore (m : 'a mut) = #store m

  fun mutGet (m : 'a mut, coords : int list) : 'a =
    let
      val idx = linearIndex (#shape m, #strides m, #offset m, coords)
    in
      D.subArr (#dtype m) (#store m, idx)
    end

  fun mutSet (m : 'a mut, coords : int list, v : 'a) : unit =
    let
      val idx = linearIndex (#shape m, #strides m, #offset m, coords)
    in
      D.updateArr (#dtype m) (#store m, idx, v)
    end

  fun mutFill (m : 'a mut, v : 'a) : unit =
    if #size m = 0 then ()
    else
      let
        val dt = #dtype m
        val st = #store m
      in
        forEach2 (#shape m, #strides m, #offset m, #strides m, #offset m, fn (i, _) =>
          D.updateArr dt (st, i, v))
      end

  fun mutSliceView (m : 'a mut, items : slice_item list) : 'a mut =
    let
      val (newShp, newStr, newOff0) = sliceMeta (#shape m, #strides m, #offset m, items)
      val newSize = validateShape newShp
      val newOff = if newSize = 0 then 0 else newOff0
      val () = checkBounds (newShp, newStr, newOff, #cap m)
    in
      {dtype = #dtype m, shape = newShp, strides = newStr,
       offset = newOff, size = newSize, cap = #cap m, store = #store m}
    end

  fun mutTransposeView (m : 'a mut, axes : int list) : 'a mut =
    let
      val rk = mutRank m
      val () =
        if List.length axes <> rk then
          TensorError.fail (TensorError.InvalidAxis,
            "transposeView: expected " ^ Int.toString rk ^ " axes, got " ^ Int.toString (List.length axes))
        else ()
      val norm = List.map (fn a => normAxis (rk, a)) axes
      val seen = Array.array (rk, false)
      val () =
        List.app (fn a =>
          if Array.sub (seen, a) then
            TensorError.fail (TensorError.InvalidAxis, "transposeView: duplicate axis " ^ Int.toString a)
          else Array.update (seen, a, true)) norm
      val shpV = Vector.fromList (#shape m)
      val strV = Vector.fromList (#strides m)
    in
      {dtype = #dtype m,
       shape = List.map (fn a => Vector.sub (shpV, a)) norm,
       strides = List.map (fn a => Vector.sub (strV, a)) norm,
       offset = #offset m,
       size = #size m,
       cap = #cap m,
       store = #store m}
    end

  fun mutCopyInto {src : 'a t, dst : 'a mut} : unit =
    let
      val () = checkSameDtypeMut (src, dst)
      val bSrc = broadcastTo (src, #shape dst)
      val dt = #dtype dst
      val ms = #store dst
      val ss = #store bSrc
    in
      if #size dst = 0 then ()
      else
        forEach2 (#shape dst, #strides bSrc, #offset bSrc, #strides dst, #offset dst,
          fn (si, di) => D.updateArr dt (ms, di, D.subVec dt (ss, si)))
    end

  fun mutBinInto (opName : string, getFn : 'a D.ring_ops -> ('a * 'a -> 'a))
                 {a : 'a t, b : 'a t, dst : 'a mut} : unit =
    let
      val () = checkSameDtype (a, b)
      val () = checkSameDtypeMut (a, dst)
      val dt = #dtype dst
      val rops =
        case D.ringOps dt of
          SOME r => r
        | NONE => TensorError.fail (TensorError.UnsupportedDtype,
                    opName ^ ": dtype " ^ D.name dt ^ " does not support ring arithmetic")
      val f = getFn rops
      val _ = broadcastShapes (#shape a, #shape b)
      val ba = broadcastTo (a, #shape dst)
      val bb = broadcastTo (b, #shape dst)
      val sa = #store ba
      val sb = #store bb
      val ms = #store dst
    in
      if #size dst = 0 then ()
      else
        forEach3 (#shape dst, #strides ba, #offset ba, #strides bb, #offset bb,
                  #strides dst, #offset dst, fn (ia, ib, ic) =>
          D.updateArr dt (ms, ic, f (D.subVec dt (sa, ia), D.subVec dt (sb, ib))))
    end

  fun mutAddInto args = mutBinInto ("addInto", #add) args
  fun mutMulInto args = mutBinInto ("mulInto", #mul) args

  fun mutScaleInto {alpha : 'a, x : 'a t, dst : 'a mut} : unit =
    let
      val () = checkSameDtypeMut (x, dst)
      val dt = #dtype dst
      val rops =
        case D.ringOps dt of
          SOME r => r
        | NONE => TensorError.fail (TensorError.UnsupportedDtype,
                    "scaleInto: dtype " ^ D.name dt ^ " does not support ring arithmetic")
      val mulOp = #mul rops
      val bx = broadcastTo (x, #shape dst)
      val sx = #store bx
      val ms = #store dst
    in
      if #size dst = 0 then ()
      else
        forEach2 (#shape dst, #strides bx, #offset bx, #strides dst, #offset dst, fn (si, di) =>
          D.updateArr dt (ms, di, mulOp (alpha, D.subVec dt (sx, si))))
    end

  (* ---- Shared F64 GEMM Kernel & Backend Hook ---- *)

  val mcBlock : int = 64
  val kcBlock : int = 64
  val ncBlock : int = 64

  val gemmNoTrans : int = 0
  val gemmTrans : int = 1
  val gemmConjTrans : int = 2

  type dgemm_hook_args = {
    transA : int, transB : int,
    m : int, n : int, k : int,
    alpha : real, a : RealVector.vector, aOff : int, lda : int,
    b : RealVector.vector, bOff : int, ldb : int,
    beta : real, c : RealArray.array, cOff : int, ldc : int
  }

  val dgemmHook : (dgemm_hook_args -> bool) option ref = ref NONE

  fun scaleC64 (cArr : RealArray.array, m : int, n : int, cOff : int, cs0 : int, cs1 : int, beta : real) : unit =
    if Real.== (beta, 1.0) then ()
    else if Real.== (beta, 0.0) then
      let
        fun row i =
          if i >= m then ()
          else
            let
              val rb = cOff + i * cs0
              fun col j = if j >= n then () else (RealArray.update (cArr, rb + j * cs1, 0.0); col (j + 1))
            in col 0; row (i + 1) end
      in row 0 end
    else
      let
        fun row i =
          if i >= m then ()
          else
            let
              val rb = cOff + i * cs0
              fun col j =
                if j >= n then ()
                else let val p = rb + j * cs1
                     in RealArray.update (cArr, p, beta * RealArray.sub (cArr, p)); col (j + 1) end
            in col 0; row (i + 1) end
      in row 0 end

  fun pureDgemm (transA : int, transB : int,
                 m : int, n : int, k : int,
                 alpha : real,
                 aVec : RealVector.vector, aOff : int, sa0 : int, sa1 : int,
                 bVec : RealVector.vector, bOff : int, sb0 : int, sb1 : int,
                 beta : real,
                 cArr : RealArray.array, cOff : int, sc0 : int, sc1 : int) : unit =
    if m = 0 orelse n = 0 then ()
    else if k = 0 orelse Real.== (alpha, 0.0) then
      scaleC64 (cArr, m, n, cOff, sc0, sc1, beta)
    else
      let
        val (rsA, csA) = if transA = gemmNoTrans then (sa0, sa1) else (sa1, sa0)
        val (rsB, csB) = if transB = gemmNoTrans then (sb0, sb1) else (sb1, sb0)
        val flops = IntInf.* (IntInf.fromInt m, IntInf.* (IntInf.fromInt n, IntInf.fromInt k))
      in
        if IntInf.<= (flops, IntInf.fromInt 512) then
          let
            val () = scaleC64 (cArr, m, n, cOff, sc0, sc1, beta)
            fun row i =
              if i >= m then ()
              else
                let
                  val ab = aOff + i * rsA
                  val cb = cOff + i * sc0
                  fun col j =
                    if j >= n then ()
                    else
                      let
                        val bb = bOff + j * csB
                        fun dotLoop (p, acc) =
                          if p >= k then acc
                          else dotLoop (p + 1, acc + RealVector.sub (aVec, ab + p * csA)
                                                    * RealVector.sub (bVec, bb + p * rsB))
                        val cp = cb + j * sc1
                      in
                        RealArray.update (cArr, cp, RealArray.sub (cArr, cp) + alpha * dotLoop (0, 0.0));
                        col (j + 1)
                      end
                in col 0; row (i + 1) end
          in
            row 0
          end
        else
          let
            val () = scaleC64 (cArr, m, n, cOff, sc0, sc1, beta)
            val packA = RealArray.array (mcBlock * kcBlock, 0.0)
            val packB = RealArray.array (kcBlock * ncBlock, 0.0)

            fun doPackB (pc : int, kb : int, jc : int, nb : int) : unit =
              let
                fun strip j0 =
                  if j0 >= nb then ()
                  else
                    let
                      val base = Int.div (j0, 4) * (kb * 4)
                      val c0 = jc + j0
                      val c1 = c0 + 1
                      val c2 = c0 + 2
                      val c3 = c0 + 3
                      val v1 = c1 < jc + nb
                      val v2 = c2 < jc + nb
                      val v3 = c3 < jc + nb
                      fun row p =
                        if p >= kb then ()
                        else
                          let
                            val rb = bOff + (pc + p) * rsB
                            val dp = base + p * 4
                          in
                            RealArray.update (packB, dp, RealVector.sub (bVec, rb + c0 * csB));
                            RealArray.update (packB, dp + 1, if v1 then RealVector.sub (bVec, rb + c1 * csB) else 0.0);
                            RealArray.update (packB, dp + 2, if v2 then RealVector.sub (bVec, rb + c2 * csB) else 0.0);
                            RealArray.update (packB, dp + 3, if v3 then RealVector.sub (bVec, rb + c3 * csB) else 0.0);
                            row (p + 1)
                          end
                    in
                      row 0;
                      strip (j0 + 4)
                    end
              in
                strip 0
              end

            fun doPackA (ic : int, mb : int, pc : int, kb : int) : unit =
              let
                fun strip i0 =
                  if i0 >= mb then ()
                  else
                    let
                      val base = Int.div (i0, 4) * (kb * 4)
                      val r0 = ic + i0
                      val r1 = r0 + 1
                      val r2 = r0 + 2
                      val r3 = r0 + 3
                      val v1 = r1 < ic + mb
                      val v2 = r2 < ic + mb
                      val v3 = r3 < ic + mb
                      fun col p =
                        if p >= kb then ()
                        else
                          let
                            val cb = aOff + (pc + p) * csA
                            val dp = base + p * 4
                          in
                            RealArray.update (packA, dp, RealVector.sub (aVec, r0 * rsA + cb));
                            RealArray.update (packA, dp + 1, if v1 then RealVector.sub (aVec, r1 * rsA + cb) else 0.0);
                            RealArray.update (packA, dp + 2, if v2 then RealVector.sub (aVec, r2 * rsA + cb) else 0.0);
                            RealArray.update (packA, dp + 3, if v3 then RealVector.sub (aVec, r3 * rsA + cb) else 0.0);
                            col (p + 1)
                          end
                    in
                      col 0;
                      strip (i0 + 4)
                    end
              in
                strip 0
              end

            fun microKernel (kb : int, ap0 : int, bp0 : int, ciBase : int, mr : int, nr : int) : unit =
              let
                fun loop (p, ap, bp, c00, c01, c02, c03,
                                     c10, c11, c12, c13,
                                     c20, c21, c22, c23,
                                     c30, c31, c32, c33) =
                  if p >= kb then
                    (c00, c01, c02, c03, c10, c11, c12, c13,
                     c20, c21, c22, c23, c30, c31, c32, c33)
                  else
                    let
                      val a0 = RealArray.sub (packA, ap)
                      val a1 = RealArray.sub (packA, ap + 1)
                      val a2 = RealArray.sub (packA, ap + 2)
                      val a3 = RealArray.sub (packA, ap + 3)
                      val b0 = RealArray.sub (packB, bp)
                      val b1 = RealArray.sub (packB, bp + 1)
                      val b2 = RealArray.sub (packB, bp + 2)
                      val b3 = RealArray.sub (packB, bp + 3)
                    in
                      loop (p + 1, ap + 4, bp + 4,
                        c00 + a0 * b0, c01 + a0 * b1, c02 + a0 * b2, c03 + a0 * b3,
                        c10 + a1 * b0, c11 + a1 * b1, c12 + a1 * b2, c13 + a1 * b3,
                        c20 + a2 * b0, c21 + a2 * b1, c22 + a2 * b2, c23 + a2 * b3,
                        c30 + a3 * b0, c31 + a3 * b1, c32 + a3 * b2, c33 + a3 * b3)
                    end
                val (c00, c01, c02, c03,
                     c10, c11, c12, c13,
                     c20, c21, c22, c23,
                     c30, c31, c32, c33) =
                  loop (0, ap0, bp0, 0.0, 0.0, 0.0, 0.0,
                                     0.0, 0.0, 0.0, 0.0,
                                     0.0, 0.0, 0.0, 0.0,
                                     0.0, 0.0, 0.0, 0.0)
                fun upd (ii, jj, v) =
                  let val pos = ciBase + ii * sc0 + jj * sc1
                  in RealArray.update (cArr, pos, RealArray.sub (cArr, pos) + alpha * v) end
              in
                if mr = 4 andalso nr = 4 andalso sc1 = 1 then
                  let
                    val r0 = ciBase
                    val r1 = ciBase + sc0
                    val r2 = ciBase + 2 * sc0
                    val r3 = ciBase + 3 * sc0
                  in
                    RealArray.update (cArr, r0, RealArray.sub (cArr, r0) + alpha * c00);
                    RealArray.update (cArr, r0 + 1, RealArray.sub (cArr, r0 + 1) + alpha * c01);
                    RealArray.update (cArr, r0 + 2, RealArray.sub (cArr, r0 + 2) + alpha * c02);
                    RealArray.update (cArr, r0 + 3, RealArray.sub (cArr, r0 + 3) + alpha * c03);
                    RealArray.update (cArr, r1, RealArray.sub (cArr, r1) + alpha * c10);
                    RealArray.update (cArr, r1 + 1, RealArray.sub (cArr, r1 + 1) + alpha * c11);
                    RealArray.update (cArr, r1 + 2, RealArray.sub (cArr, r1 + 2) + alpha * c12);
                    RealArray.update (cArr, r1 + 3, RealArray.sub (cArr, r1 + 3) + alpha * c13);
                    RealArray.update (cArr, r2, RealArray.sub (cArr, r2) + alpha * c20);
                    RealArray.update (cArr, r2 + 1, RealArray.sub (cArr, r2 + 1) + alpha * c21);
                    RealArray.update (cArr, r2 + 2, RealArray.sub (cArr, r2 + 2) + alpha * c22);
                    RealArray.update (cArr, r2 + 3, RealArray.sub (cArr, r2 + 3) + alpha * c23);
                    RealArray.update (cArr, r3, RealArray.sub (cArr, r3) + alpha * c30);
                    RealArray.update (cArr, r3 + 1, RealArray.sub (cArr, r3 + 1) + alpha * c31);
                    RealArray.update (cArr, r3 + 2, RealArray.sub (cArr, r3 + 2) + alpha * c32);
                    RealArray.update (cArr, r3 + 3, RealArray.sub (cArr, r3 + 3) + alpha * c33)
                  end
                else
                  (if mr > 0 then
                     (if nr > 0 then upd (0, 0, c00) else ();
                      if nr > 1 then upd (0, 1, c01) else ();
                      if nr > 2 then upd (0, 2, c02) else ();
                      if nr > 3 then upd (0, 3, c03) else ())
                   else ();
                   if mr > 1 then
                     (if nr > 0 then upd (1, 0, c10) else ();
                      if nr > 1 then upd (1, 1, c11) else ();
                      if nr > 2 then upd (1, 2, c12) else ();
                      if nr > 3 then upd (1, 3, c13) else ())
                   else ();
                   if mr > 2 then
                     (if nr > 0 then upd (2, 0, c20) else ();
                      if nr > 1 then upd (2, 1, c21) else ();
                      if nr > 2 then upd (2, 2, c22) else ();
                      if nr > 3 then upd (2, 3, c23) else ())
                   else ();
                   if mr > 3 then
                     (if nr > 0 then upd (3, 0, c30) else ();
                      if nr > 1 then upd (3, 1, c31) else ();
                      if nr > 2 then upd (3, 2, c32) else ();
                      if nr > 3 then upd (3, 3, c33) else ())
                   else ())
              end

            fun loopJc jc =
              if jc >= n then ()
              else
                let
                  val nb = Int.min (ncBlock, n - jc)
                  fun loopPc pc =
                    if pc >= k then ()
                    else
                      let
                        val kb = Int.min (kcBlock, k - pc)
                        val () = doPackB (pc, kb, jc, nb)
                        fun loopIc ic =
                          if ic >= m then ()
                          else
                            let
                              val mb = Int.min (mcBlock, m - ic)
                              val () = doPackA (ic, mb, pc, kb)
                              fun loopJ0 j0 =
                                if j0 >= nb then ()
                                else
                                  let
                                    val nr = Int.min (4, nb - j0)
                                    val bp0 = Int.div (j0, 4) * (kb * 4)
                                    fun loopI0 i0 =
                                      if i0 >= mb then ()
                                      else
                                        let
                                          val mr = Int.min (4, mb - i0)
                                          val ap0 = Int.div (i0, 4) * (kb * 4)
                                          val ciBase = cOff + (ic + i0) * sc0 + (jc + j0) * sc1
                                        in
                                          microKernel (kb, ap0, bp0, ciBase, mr, nr);
                                          loopI0 (i0 + 4)
                                        end
                                  in
                                    loopI0 0;
                                    loopJ0 (j0 + 4)
                                  end
                            in
                              loopJ0 0;
                              loopIc (ic + mcBlock)
                            end
                      in
                        loopIc 0;
                        loopPc (pc + kcBlock)
                      end
                in
                  loopPc 0;
                  loopJc (jc + ncBlock)
                end
          in
            loopJc 0
          end
      end

  fun dgemm (args as {transA, transB, m, n, k, alpha, a, aOff, lda, b, bOff, ldb, beta, c, cOff, ldc} : dgemm_hook_args) : unit =
    let
      val handled =
        if m > 0 andalso n > 0 andalso k > 0 then
          case !dgemmHook of
            SOME f => f args
          | NONE => false
        else false
    in
      if handled then ()
      else pureDgemm (transA, transB, m, n, k, alpha, a, aOff, lda, 1, b, bOff, ldb, 1, beta, c, cOff, ldc, 1)
    end
end
