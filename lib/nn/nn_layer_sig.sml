(* Core composable neural-network module abstraction (`('a, 's) module`),
   dense/embedding/dropout/flatten layers, structural combinators, activation
   checkpointing, and parameter summaries.

   Equivalents: Equinox `Module`, Flax `nnx.Module`, PyTorch `nn.Module` /
   `Sequential` / `Linear` / `Embedding` / `Dropout`.

   Area: Machine learning, NLP, and vision *)
signature NN_LAYER =
sig
  (* Composable pure-functional layer threading explicit parameters and state. *)
  type ('a, 's) module = {
    init : 'a TensorDtype.dtype -> Random.gen -> 'a ParamTree.t * 's * Random.gen,
    apply : 'a ParamTree.var_tree * 's * NnContext.t * 'a Autograd.var
            -> 'a Autograd.var * 's * NnContext.t
  }

  (* ---- Core Parameterized & Stateless Layers ---- *)

  (* `linear {inFeatures, outFeatures, bias}` builds an affine layer `x W^T + b`.

     Raises: `NnError` with `InvalidArgument` if feature dimensions are <= 0. *)
  val linear : {inFeatures : int, outFeatures : int, bias : bool} -> ('a, unit) module

  (* `bilinearApply (vt, x1, x2)` applies bilinear weights from `vt` to `(x1, x2)`.

     Raises: `NnError` with `MissingParameter` or `ShapeMismatch`. *)
  val bilinearApply :
    'a ParamTree.var_tree * 'a Autograd.var * 'a Autograd.var -> 'a Autograd.var

  (* `bilinear {in1Features, in2Features, outFeatures, bias}` builds a bilinear layer.

     Raises: `NnError` with `InvalidArgument` if feature dimensions are <= 0. *)
  val bilinear :
    {in1Features : int, in2Features : int, outFeatures : int, bias : bool}
    -> {init : 'a TensorDtype.dtype -> Random.gen -> 'a ParamTree.t * Random.gen,
        apply : 'a ParamTree.var_tree * NnContext.t * ('a Autograd.var * 'a Autograd.var)
                -> 'a Autograd.var * NnContext.t}

  (* `embeddingLookup {paddingIdx} (weight, indices)` gathers rows of `weight` at `indices`.

     Raises: `NnError` with `ShapeMismatch` or `InvalidArgument` on bad indices or shape. *)
  val embeddingLookup :
    {paddingIdx : int option} -> 'a Autograd.var * Tensor.i64 -> 'a Autograd.var

  (* `embedding {numEmbeddings, embeddingDim, paddingIdx}` builds a lookup table layer.

     Raises: `NnError` with `InvalidArgument` if dimensions or `paddingIdx` are invalid. *)
  val embedding :
    {numEmbeddings : int, embeddingDim : int, paddingIdx : int option}
    -> {init : 'a TensorDtype.dtype -> Random.gen -> 'a ParamTree.t * Random.gen,
        lookup : 'a ParamTree.var_tree * Tensor.i64 -> 'a Autograd.var}

  (* `dropoutFn p (ctx, x)` applies inverted dropout with drop probability `p` in `Train` mode.

     Raises: `NnError` with `InvalidArgument` if `p` is outside `[0.0, 1.0]`. *)
  val dropoutFn : real -> NnContext.t * 'a Autograd.var -> 'a Autograd.var * NnContext.t

  (* `dropout p` wraps `dropoutFn p` as a stateless module.

     Raises: `NnError` with `InvalidArgument` if `p` is outside `[0.0, 1.0]`. *)
  val dropout : real -> ('a, unit) module

  (* `dropout2dFn p (ctx, x)` drops entire 2-D feature channels with probability `p`.

     Raises: `NnError` with `InvalidArgument` or `ShapeMismatch`. *)
  val dropout2dFn : real -> NnContext.t * 'a Autograd.var -> 'a Autograd.var * NnContext.t

  (* `dropout2d p` wraps `dropout2dFn p` as a stateless module.

     Raises: `NnError` with `InvalidArgument` if `p` is outside `[0.0, 1.0]`. *)
  val dropout2d : real -> ('a, unit) module

  (* `flattenFn {startAxis, endAxis} x` collapses axes `startAxis .. endAxis` into one axis.

     Raises: `NnError` with `InvalidArgument` or `ShapeMismatch` if axes are out of range. *)
  val flattenFn : {startAxis : int, endAxis : int} -> 'a Autograd.var -> 'a Autograd.var

  (* `flatten {startAxis, endAxis}` wraps `flattenFn` as a stateless module. *)
  val flatten : {startAxis : int, endAxis : int} -> ('a, unit) module

  (* Stateless identity module returning its input unchanged. *)
  val identity : ('a, unit) module

  (* `lambda f` wraps an arbitrary `Autograd.var` transformation as a stateless module. *)
  val lambda : ('a Autograd.var -> 'a Autograd.var) -> ('a, unit) module

  (* ---- Combinators, Checkpointing & Inspection ---- *)

  (* `sequential ms` composes stateless modules under `"0"`, `"1"`, ... key prefixes. *)
  val sequential : ('a, unit) module list -> ('a, unit) module

  (* `pair (m1, m2)` composes two modules sequentially under `"0"` and `"1"`, pairing states. *)
  val pair : ('a, 's1) module * ('a, 's2) module -> ('a, 's1 * 's2) module

  (* `liftUnit m` lifts a stateless module to carry an empty `'a ParamTree.t` state. *)
  val liftUnit : ('a, unit) module -> ('a, 'a ParamTree.t) module

  (* `sequentialState ms` composes stateful modules under `"0"`, `"1"`, ... threading state list. *)
  val sequentialState : ('a, 'a ParamTree.t) module list -> ('a, 'a ParamTree.t list) module

  (* `residual m` wraps `m` with a skip connection returning `x + m(x)`. *)
  val residual : ('a, 's) module -> ('a, 's) module

  (* `parallelAdd (m1, m2)` runs `m1` and `m2` on `x` under `"0"`/`"1"` and returns `y1 + y2`. *)
  val parallelAdd : ('a, 's1) module * ('a, 's2) module -> ('a, 's1 * 's2) module

  (* `parallelConcat axis (m1, m2)` runs `m1` and `m2` on `x` and concatenates along `axis`. *)
  val parallelConcat : int -> ('a, 's1) module * ('a, 's2) module -> ('a, 's1 * 's2) module

  (* `checkpointed m` wraps `m` with `Autograd.checkpoint` and deterministic PRNG replay. *)
  val checkpointed : ('a, unit) module -> ('a, unit) module

  (* `summary tree` renders a pretty-printed table of parameter keys, shapes, dtypes, and totals. *)
  val summary : 'a ParamTree.t -> unit Pretty.doc
end
