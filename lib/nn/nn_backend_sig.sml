(* Pluggable accelerator hook registry for convolutions, Flash attention,
   quantized GEMV/GEMM, and ONNX operator dispatch.

   External equivalents: Blas.backend / Lapack.backend in `lib/tensor`,
   PyTorch custom C++/CUDA dispatch backends.

   Area: Machine learning, NLP, and vision *)
signature NN_BACKEND =
sig
  (* Pluggable accelerator hook record; hooks returning `NONE` fall back to pure SML. *)
  type backend = {
    name : string,
    conv2dForward :
      ({input : DynTensor.t,
        weight : DynTensor.t,
        bias : DynTensor.t option,
        stride : int * int,
        padding : int * int,
        dilation : int * int,
        groups : int} -> DynTensor.t option),
    sdpaForward :
      ({q : DynTensor.t,
        k : DynTensor.t,
        v : DynTensor.t,
        mask : DynTensor.t option,
        scale : real,
        causal : bool} -> (DynTensor.t * DynTensor.t) option),
    qgemv :
      ({qtype : string,
        rows : int,
        cols : int,
        qweights : Word8Vector.vector,
        x : Tensor.f32} -> Tensor.f32 option),
    qgemm :
      ({qtype : string,
        rows : int,
        cols : int,
        qweights : Word8Vector.vector,
        x : Tensor.f32} -> Tensor.f32 option),
    onnxEvalNode :
      ({opType : string,
        domain : string,
        attrs : (string * string) list,
        inputs : DynTensor.t list} -> DynTensor.t list option)
  }

  (* Built-in pure-SML backend whose hooks decline (`NONE`) in favor of SML kernels. *)
  val pureBackend : backend

  (* `currentBackend ()` returns the currently active neural-network backend. *)
  val currentBackend : unit -> backend

  (* `registerBackend b` sets the global active neural-network backend to `b`. *)
  val registerBackend : backend -> unit

  (* `withBackend b f` runs `f ()` with backend `b` and restores the prior backend on return or raise. *)
  val withBackend : backend -> (unit -> 'a) -> 'a
end
