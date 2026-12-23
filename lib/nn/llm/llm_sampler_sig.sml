(* Composable pure-functional token sampling pipeline over deterministic
   `Random.gen`, including greedy, temperature, top-k, top-p, min-p,
   typical-p, Mirostat v2, penalties, logit bias, and grammar masking.

   External equivalents: llama.cpp `llama_sampler`, HuggingFace `LogitsProcessorList`.

   Area: Machine learning, NLP, and vision *)
signature LLM_SAMPLER =
sig
  (* Sampling hyperparameters controlling logit filtering, penalties, and randomness. *)
  type config = {
    greedy : bool,                                   (* Always pick argmax token regardless of temperature. *)
    temperature : real,                              (* Softmax temperature (`<= 0.0` acts as greedy). *)
    topK : int,                                      (* Keep at most top `k` logits (`<= 0` disables). *)
    topP : real,                                     (* Nucleus cumulative probability cutoff in `(0, 1]`. *)
    minP : real,                                     (* Minimum probability ratio relative to top token. *)
    typicalP : real,                                 (* Locally typical sampling cutoff in `(0, 1]`. *)
    mirostatV2 : {tau : real, eta : real} option,    (* Optional Mirostat v2 adaptive surprise sampler. *)
    repetitionPenalty : real,                        (* Multiplicative penalty for previously seen tokens (`1.0` off). *)
    frequencyPenalty : real,                         (* Additive penalty proportional to token occurrence count. *)
    presencePenalty : real,                          (* Additive one-time penalty for any previously seen token. *)
    penaltyLastN : int,                              (* Trailing history window length for repetition penalties. *)
    logitBias : (int * real) list                    (* Explicit `(tokenId, bias)` logit adjustments. *)
  }

  (* Default balanced stochastic sampling configuration. *)
  val defaultConfig : config

  (* Deterministic greedy argmax sampling configuration. *)
  val greedyConfig : config

  (* `sample cfg args rng` selects the next token ID and advances `rng`.

     Applies `logitBias`, optional `grammarMask`, repetition/frequency/presence
     penalties over `history`, and temperature / top-k / min-p / top-p /
     typical-p / Mirostat v2 filtering.

     Raises: `NnError` with `ShapeMismatch`, `InvalidArgument`, or `NumericalError`. *)
  val sample :
    config
    -> {logits : Tensor.f32,
        history : int vector,
        mirostatState : real ref option,
        grammarMask : (int -> bool) option}
    -> Random.gen -> int * Random.gen
end
