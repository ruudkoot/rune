(* Parse and validate MathML 4.0 intent/arg accessibility annotations and
   generate ClearSpeak and SimpleSpeak speech strings. *)
structure Mathml4IntentSpeech =
struct
  fun main () =
    let
      val src =
        "<math xmlns=\"http://www.w3.org/1998/Math/MathML\">"
        ^ "<msup intent=\"transpose($M)\"><mi arg=\"M\">A</mi><mo>T</mo></msup>"
        ^ "</math>"
      val doc = MathmlXml.parse src
      val errs = MathmlValidate.validate MathmlTypes.Mathml4 doc
      val clear = MathmlIntent.documentToSpeech {style = MathmlIntent.ClearSpeak} doc
      val simple = MathmlIntent.documentToSpeech {style = MathmlIntent.SimpleSpeak} doc
    in
      if not (null errs) orelse clear <> "A transpose" then
        raise Fail ("mathml4_intent_speech: unexpected speech: " ^ clear)
      else
        print ("mathml/mathml4_intent_speech: ClearSpeak=\"" ^ clear
               ^ "\" SimpleSpeak=\"" ^ simple ^ "\"\n")
    end
end

val () = Mathml4IntentSpeech.main ()
