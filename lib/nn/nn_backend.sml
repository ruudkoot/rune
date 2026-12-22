(* Pluggable accelerator hook registry for `lib/nn`, `lib/nn/onnx`, and `lib/nn/llm`.

   Implements: NN_BACKEND *)
structure NnBackend :> NN_BACKEND =
struct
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

  val pureBackend : backend = {
    name = "pure-sml",
    conv2dForward = fn _ => NONE,
    sdpaForward = fn _ => NONE,
    qgemv = fn _ => NONE,
    qgemm = fn _ => NONE,
    onnxEvalNode = fn _ => NONE
  }

  val activeBackend : backend ref = ref pureBackend

  fun currentBackend () : backend = !activeBackend

  fun registerBackend (b : backend) : unit =
    activeBackend := b

  fun withBackend (b : backend) (f : unit -> 'a) : 'a =
    let
      val prev = !activeBackend
      val () = activeBackend := b
      val res = f () handle ex => (activeBackend := prev; raise ex)
    in
      activeBackend := prev;
      res
    end
end
