(* Pluggable sparse accelerator backend hook registry with pure-SML fallback.

   Implements: SPARSE_BACKEND *)
structure SparseBackend :> SPARSE_BACKEND =
struct
  type csr_f64_desc = {
    nrows : int,
    ncols : int,
    rowPtr : int vector,
    colIdx : int vector,
    values : RealVector.vector
  }

  type csr_c128_desc = {
    nrows : int,
    ncols : int,
    rowPtr : int vector,
    colIdx : int vector,
    values : RealVector.vector
  }

  type backend = {
    name : string,
    minNnz : int,
    minFlops : IntInf.int,
    spmvF64 : csr_f64_desc * RealVector.vector -> RealVector.vector option,
    spmmF64 : csr_f64_desc * Tensor.f64 -> Tensor.f64 option,
    spgemmF64 : csr_f64_desc * csr_f64_desc -> csr_f64_desc option,
    cholSolveF64 : csr_f64_desc * RealVector.vector -> RealVector.vector option,
    luSolveF64 : csr_f64_desc * RealVector.vector -> RealVector.vector option,
    qrSolveF64 : csr_f64_desc * RealVector.vector -> RealVector.vector option,
    eigshF64 : {mat : csr_f64_desc, k : int, which : string, tol : real} -> {values : RealVector.vector, vectors : Tensor.f64} option,
    eigsF64 : {mat : csr_f64_desc, k : int, which : string, tol : real} -> {values : Tensor.c128, vectors : Tensor.c128} option
  }

  val pureBackend : backend = {
    name = "pure-sml",
    minNnz = 0,
    minFlops = IntInf.fromInt 0,
    spmvF64 = fn _ => NONE,
    spmmF64 = fn _ => NONE,
    spgemmF64 = fn _ => NONE,
    cholSolveF64 = fn _ => NONE,
    luSolveF64 = fn _ => NONE,
    qrSolveF64 = fn _ => NONE,
    eigshF64 = fn _ => NONE,
    eigsF64 = fn _ => NONE
  }

  val activeRef : backend ref = ref pureBackend

  fun currentBackend () : backend = !activeRef

  fun registerBackend (b : backend) : unit =
    activeRef := b

  fun withBackend (b : backend) (f : unit -> 'a) : 'a =
    let
      val prev = !activeRef
      val () = activeRef := b
      val res = f () handle ex => (activeRef := prev; raise ex)
    in
      activeRef := prev;
      res
    end
end
