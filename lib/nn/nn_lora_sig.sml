(* Parameter-efficient fine-tuning via Low-Rank Adaptation (`LoRA`):
   `loraLinear`, adapter freezing/extraction, and lossless weight merge/unmerge.

   External equivalents: HuggingFace PEFT `LoraLinear` / `merge_and_unload`,
   Hu et al. (2021) LoRA.

   Area: Machine learning, NLP, and vision *)
signature NN_LORA =
sig
  (* `loraApply opts (vt, ctx, x)` evaluates `x W^T + b + (alpha/r) * drop(x) A^T B^T`.

     Raises: `NnError` with `MissingParameter`, `ShapeMismatch`, or `InvalidArgument`. *)
  val loraApply :
    {rank : int, alpha : real, dropout : real}
    -> 'a ParamTree.var_tree * NnContext.t * 'a Autograd.var
    -> 'a Autograd.var * NnContext.t

  (* `loraLinear cfg` constructs a LoRA-adapted linear `('a, unit) NnLayer.module`.

     Initializes `"weight"`, optional `"bias"`, `"lora_A"`, and zero `"lora_B"`.

     Raises: `NnError` with `InvalidArgument` on invalid dimensions, rank, alpha, or dropout. *)
  val loraLinear :
    {inFeatures : int, outFeatures : int, rank : int, alpha : real,
     dropout : real, bias : bool}
    -> ('a, unit) NnLayer.module

  (* `isLoraKey key` returns `true` iff `key` names a LoRA adapter parameter (`lora_A`/`lora_B`). *)
  val isLoraKey : string -> bool

  (* `trainableMask tree` filters `tree` to retain only LoRA adapter parameters. *)
  val trainableMask : 'a ParamTree.t -> 'a ParamTree.t

  (* `freezeBase grads` zeros all non-LoRA leaves in `grads`, keeping LoRA gradients intact. *)
  val freezeBase : 'a ParamTree.t -> 'a ParamTree.t

  (* `extractAdapter tree` returns a `ParamTree` containing only LoRA adapter weights. *)
  val extractAdapter : 'a ParamTree.t -> 'a ParamTree.t

  (* `mergeWeights {rank, alpha} tree` folds `(alpha / rank) * B @ A` into each base `"weight"`.

     Raises: `NnError` with `MissingParameter`, `ShapeMismatch`, or `InvalidArgument`. *)
  val mergeWeights : {rank : int, alpha : real} -> 'a ParamTree.t -> 'a ParamTree.t

  (* `unmergeWeights {rank, alpha} tree` subtracts `(alpha / rank) * B @ A` from each `"weight"`.

     Raises: `NnError` with `MissingParameter`, `ShapeMismatch`, or `InvalidArgument`. *)
  val unmergeWeights : {rank : int, alpha : real} -> 'a ParamTree.t -> 'a ParamTree.t
end
