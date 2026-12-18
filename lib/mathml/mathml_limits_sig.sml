(* Explicit memory, nesting, `<share>` DAG, table-cell, `<mstack>`, `intent`,
   and evaluation bounds enforced across `lib/mathml`.

   Area: XML and Web

   See also: `MATHML_ERROR`, `MATHML_XML`, `MATHML_CONTENT`, `MATHML_EVAL` *)
signature MATHML_LIMITS =
sig
  (* Resource-safety bounds defending against XML, `<share>` DAG, table-span, layout, and evaluation bombs. *)
  type limits = {
    maxDepth : int,
    maxNodes : int,
    maxTokenChars : int,
    maxShareExpansions : int,
    maxTableCells : int,
    maxMstackCells : int,
    maxIntentDepth : int,
    maxEvalSteps : int
  }

  (* Production-safe defaults (`maxDepth = 128`, `maxNodes = 100000`, `maxShareExpansions = 1000`, `maxTableCells = 10000`, `maxEvalSteps = 100000`).

     Example: `#maxDepth MathmlLimits.defaults = 128` *)
  val defaults : limits

  (* Tight limits suitable for untrusted public inputs and 16 MiB fixed-heap testing.

     Example: `#maxNodes MathmlLimits.strict <= #maxNodes MathmlLimits.defaults` *)
  val strict : limits
end
