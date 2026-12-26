(* Differentiable recurrent neural-network cells (`rnnCell`, `lstmCell`,
   `gruCell`) and multi-layer bidirectional sequence layers (`rnn`, `lstm`, `gru`).

   Equivalents: PyTorch `torch.nn.RNN` / `LSTM` / `GRU`,
   JAX `flax.linen.RNN` / `LSTMCell` / `GRUCell`.

   Area: Machine learning, NLP, and vision *)
signature NN_RNN =
sig
  (* Nonlinearity applied in vanilla Elman RNN cells. *)
  datatype rnn_nonlinearity =
      RnnTanh  (* Hyperbolic tangent nonlinearity. *)
    | RnnRelu  (* Rectified linear unit nonlinearity. *)

  (* ---- Single-Step Recurrent Cells ---- *)

  (* `rnnCell {nonlinearity} args` applies one vanilla RNN step to `[N, in]` or `[in]`.

     Raises: `NnError` with `ShapeMismatch` or `DtypeMismatch`. *)
  val rnnCell :
    {nonlinearity : rnn_nonlinearity}
    -> {input : 'a Autograd.var,
        hx : 'a Autograd.var,
        weightIh : 'a Autograd.var,
        weightHh : 'a Autograd.var,
        biasIh : 'a Autograd.var option,
        biasHh : 'a Autograd.var option}
    -> 'a Autograd.var

  (* `lstmCell args` applies one LSTM step returning `(hy, cy)`.

     Gate weights follow `(input, forget, cell, output)` order of size `4 * H`.

     Raises: `NnError` with `ShapeMismatch` or `DtypeMismatch`. *)
  val lstmCell :
    {input : 'a Autograd.var,
     hx : 'a Autograd.var,
     cx : 'a Autograd.var,
     weightIh : 'a Autograd.var,
     weightHh : 'a Autograd.var,
     biasIh : 'a Autograd.var option,
     biasHh : 'a Autograd.var option}
    -> 'a Autograd.var * 'a Autograd.var

  (* `gruCell args` applies one GRU step returning `hy`.

     Gate weights follow `(reset, update, new)` order of size `3 * H`.

     Raises: `NnError` with `ShapeMismatch` or `DtypeMismatch`. *)
  val gruCell :
    {input : 'a Autograd.var,
     hx : 'a Autograd.var,
     weightIh : 'a Autograd.var,
     weightHh : 'a Autograd.var,
     biasIh : 'a Autograd.var option,
     biasHh : 'a Autograd.var option}
    -> 'a Autograd.var

  (* ---- Multi-Layer & Bidirectional Sequence Layers ---- *)

  (* `rnnForward cfg args` evaluates a multi-layer (bi-)RNN returning `(out, hn, ctx')`.

     Raises: `NnError` with `ShapeMismatch`, `InvalidArgument`, or `MissingParameter`. *)
  val rnnForward :
    {inputSize : int, hiddenSize : int, numLayers : int,
     nonlinearity : rnn_nonlinearity, bias : bool, bidirectional : bool,
     dropout : real, batchFirst : bool}
    -> {params : 'a ParamTree.var_tree,
        hx : 'a Autograd.var option,
        ctx : NnContext.t,
        input : 'a Autograd.var}
    -> 'a Autograd.var * 'a Autograd.var * NnContext.t

  (* `rnn cfg` builds a multi-layer (bi-)RNN `('a, unit) NnLayer.module`.

     Raises: `NnError` with `InvalidArgument` on invalid dimensions or dropout. *)
  val rnn :
    {inputSize : int, hiddenSize : int, numLayers : int,
     nonlinearity : rnn_nonlinearity, bias : bool, bidirectional : bool,
     dropout : real, batchFirst : bool}
    -> ('a, unit) NnLayer.module

  (* `lstmForward cfg args` evaluates a multi-layer (bi-)LSTM returning `(out, (hn, cn), ctx')`.

     Raises: `NnError` with `ShapeMismatch`, `InvalidArgument`, or `MissingParameter`. *)
  val lstmForward :
    {inputSize : int, hiddenSize : int, numLayers : int,
     bias : bool, bidirectional : bool, dropout : real, batchFirst : bool}
    -> {params : 'a ParamTree.var_tree,
        hx : ('a Autograd.var * 'a Autograd.var) option,
        ctx : NnContext.t,
        input : 'a Autograd.var}
    -> 'a Autograd.var * ('a Autograd.var * 'a Autograd.var) * NnContext.t

  (* `lstm cfg` builds a multi-layer (bi-)LSTM `('a, unit) NnLayer.module`.

     Raises: `NnError` with `InvalidArgument` on invalid dimensions or dropout. *)
  val lstm :
    {inputSize : int, hiddenSize : int, numLayers : int,
     bias : bool, bidirectional : bool, dropout : real, batchFirst : bool}
    -> ('a, unit) NnLayer.module

  (* `gruForward cfg args` evaluates a multi-layer (bi-)GRU returning `(out, hn, ctx')`.

     Raises: `NnError` with `ShapeMismatch`, `InvalidArgument`, or `MissingParameter`. *)
  val gruForward :
    {inputSize : int, hiddenSize : int, numLayers : int,
     bias : bool, bidirectional : bool, dropout : real, batchFirst : bool}
    -> {params : 'a ParamTree.var_tree,
        hx : 'a Autograd.var option,
        ctx : NnContext.t,
        input : 'a Autograd.var}
    -> 'a Autograd.var * 'a Autograd.var * NnContext.t

  (* `gru cfg` builds a multi-layer (bi-)GRU `('a, unit) NnLayer.module`.

     Raises: `NnError` with `InvalidArgument` on invalid dimensions or dropout. *)
  val gru :
    {inputSize : int, hiddenSize : int, numLayers : int,
     bias : bool, bidirectional : bool, dropout : real, batchFirst : bool}
    -> ('a, unit) NnLayer.module
end
