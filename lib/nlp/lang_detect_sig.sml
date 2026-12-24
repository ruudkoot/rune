(* Multi-script and character n-gram language identification over Unicode scripts
   and demand-loaded profiles for 77 languages.

   Area: Machine learning, NLP, and vision

   See also: `NLP_SEGMENT`, `NLP_SPAN`, `NLP_ERROR` *)
signature LANG_DETECT =
sig
  (* Predicted language candidate with ISO 639-1, ISO 639-3, ISO 15924 script
     code, calibrated posterior confidence in `[0.0, 1.0]`, and reliability flag. *)
  type prediction = {
    iso639_1 : string,
    iso639_3 : string,
    script : string,
    confidence : real,
    reliable : bool
  }

  (* Immutable language detector holding language profiles and optional allow-list. *)
  type detector

  (* Default detector loaded lazily on demand with 77 built-in language profiles.

     Example: `Option.map #iso639_1 (LangDetect.detect LangDetect.defaultDetector "The quick brown fox jumps over the lazy dog.") = SOME "en"` *)
  val defaultDetector : detector

  (* `withAllowList langs det` restricts `det` to languages matching `langs`
     (accepting ISO 639-1, ISO 639-3, or BCP-47 prefixes).

     Raises: `NlpError.Error` with `Vocab` if `langs` matches no known profile in `det`.

     Example: `List.length (LangDetect.supportedLanguages (LangDetect.withAllowList ["en", "fr"] LangDetect.defaultDetector)) = 2` *)
  val withAllowList : string list -> detector -> detector

  (* `supportedLanguages det` returns the sorted list of ISO 639-1 codes active in `det`.

     Example: `List.length (LangDetect.supportedLanguages LangDetect.defaultDetector) >= 70` *)
  val supportedLanguages : detector -> string list

  (* `detect det s` identifies the most probable language of `s`, or `NONE` if `s`
     contains no classifiable linguistic characters.

     Raises: `NlpError.Error` with `LimitExceeded` if `s` exceeds `NlpLimits.defaults`.

     Example: `Option.map #iso639_1 (LangDetect.detect LangDetect.defaultDetector "Les \195\169tudiants pr\195\169parent leurs examens dans la grande biblioth\195\168que.") = SOME "fr"` *)
  val detect : detector -> string -> prediction option

  (* `detectTopK det k s` returns up to `k` candidate predictions ordered by
     descending confidence.

     Raises: `NlpError.Error` with `Format` if `k < 0`, and `LimitExceeded` if `s`
     exceeds `NlpLimits.defaults`.

     Example: `List.length (LangDetect.detectTopK LangDetect.defaultDetector 3 "Die Verarbeitung nat\195\188rlicher Sprache analysiert deutsche Texte.") <= 3` *)
  val detectTopK : detector -> int -> string -> prediction list

  (* `detectSegments det {windowChars} s` segments `s` by script runs and windows
     of `windowChars` scalars, merging adjacent equal-language spans.

     Raises: `NlpError.Error` with `Format` if `windowChars <= 0`, and
     `LimitExceeded` if `s` exceeds `NlpLimits.defaults`.

     Example: `not (List.null (LangDetect.detectSegments LangDetect.defaultDetector {windowChars = 25} "Hello world, this is English. Bonjour tout le monde, ceci est en fran\195\167ais."))` *)
  val detectSegments : detector -> {windowChars : int} -> string -> (NlpSpan.byte_span * prediction) list

  (* `trainProfile meta docs det` builds or updates a language profile from sample
     texts `docs` and inserts it into `det`.

     Raises: `NlpError.Error` with `Format` if `meta` has empty codes or `docs`
     yields no n-grams, and `LimitExceeded` if `docs` exceeds `NlpLimits.defaults`.

     Example: `List.exists (fn c => c = "xx") (LangDetect.supportedLanguages (LangDetect.trainProfile {iso639_1 = "xx", iso639_3 = "xxx", script = "Latn"} ["qzx qzx qzx vwq"] LangDetect.defaultDetector))` *)
  val trainProfile : {iso639_1 : string, iso639_3 : string, script : string} -> string list -> detector -> detector
end
