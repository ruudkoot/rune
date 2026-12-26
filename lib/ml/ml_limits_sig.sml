(* Pre-allocation resource bounds shared across `lib/ml`, `lib/ml/io`,
   `lib/ml/relation`, and `lib/ml/plot` to guard against oversized datasets,
   deep trees, and serialization bombs.

   Area: Machine learning, NLP, and vision

   Equivalents: `TensorLimits`, `StatsLimits`, and `SparseLimits` resource
   guards; scikit-learn / XGBoost allocation caps.

   See also: `ML_ERROR` *)
signature ML_LIMITS =
sig
  (* Resource ceilings protecting ML estimators and codecs against adversarial inputs. *)
  type t = {
    maxSamples : int,         (* Maximum number of training or inference samples. *)
    maxFeatures : int,        (* Maximum number of input or expanded features. *)
    maxClasses : int,         (* Maximum number of distinct classification labels. *)
    maxTrees : int,           (* Maximum number of trees in an ensemble. *)
    maxTreeDepth : int,       (* Maximum allowed decision/GBDT tree depth. *)
    maxNodes : int,           (* Maximum number of nodes across decoded trees. *)
    maxSupportVectors : int,  (* Maximum number of support vectors in an SVM model. *)
    maxBins : int,            (* Maximum histogram bin count for GBDT / discretizers. *)
    maxClusters : int,        (* Maximum clusters or mixture components. *)
    maxComponents : int,      (* Maximum dimensionality-reduction or latent components. *)
    maxIter : int,            (* Maximum solver or EM iterations. *)
    maxBytes : IntInf.int,    (* Maximum serialized `.rml`, JSON, or LIBSVM payload byte size. *)
    maxJsonDepth : int,       (* Maximum nested JSON depth for model codecs. *)
    maxPmmlDepth : int        (* Maximum XML tree depth for PMML export. *)
  }

  (* Backwards-compatible alias for `t`. *)
  type limits = t

  (* Default resource bounds rejecting adversarial bombs while allowing large datasets. *)
  val default : t

  (* Tight resource limits proven safe inside a 16 MiB fixed-heap VM. *)
  val strict : t

  (* Generous positive resource bounds for trusted large-scale ML workloads. *)
  val unlimited : t

  (* `validate lim` checks that every cap in `lim` is strictly positive (`> 0`).

     Raises: `MlError.Error` with `MlError.InvalidConfig` if any cap is `<= 0`.

     Example: `(validate default; true)` *)
  val validate : t -> unit
end
