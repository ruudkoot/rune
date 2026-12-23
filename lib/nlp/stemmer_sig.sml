(* Multi-language Snowball 2.2/3.0 stemmers plus Porter1, Lancaster, and Lovins
   English stemmers.

   Area: Machine learning, NLP, and vision

   See also: `LEMMATIZER`, `NLP_DOC` *)
signature STEMMER =
sig
  (* Supported stemming algorithms across 30 Snowball languages and 3 classical English stemmers. *)
  datatype language =
      Arabic      (* Arabic Snowball 2.2 stemmer. *)
    | Armenian    (* Armenian Snowball 2.2 stemmer. *)
    | Basque      (* Basque Snowball 2.2 stemmer. *)
    | Catalan     (* Catalan Snowball 2.2 stemmer. *)
    | Danish      (* Danish Snowball 2.2 stemmer. *)
    | Dutch       (* Dutch Snowball 2.2 stemmer. *)
    | English     (* English Porter2 (Snowball 2.2) stemmer. *)
    | Esperanto   (* Esperanto Snowball 3.0 stemmer. *)
    | Estonian    (* Estonian Snowball 3.0 stemmer. *)
    | Finnish     (* Finnish Snowball 2.2 stemmer. *)
    | French      (* French Snowball 2.2 stemmer. *)
    | German      (* German Snowball 2.2 stemmer. *)
    | Greek       (* Greek Snowball 2.2 stemmer. *)
    | Hindi       (* Hindi Snowball 2.2 stemmer. *)
    | Hungarian   (* Hungarian Snowball 2.2 stemmer. *)
    | Indonesian  (* Indonesian Snowball 2.2 stemmer. *)
    | Irish       (* Irish Snowball 2.2 stemmer. *)
    | Italian     (* Italian Snowball 2.2 stemmer. *)
    | Lithuanian  (* Lithuanian Snowball 2.2 stemmer. *)
    | Nepali      (* Nepali Snowball 2.2 stemmer. *)
    | Norwegian   (* Norwegian Snowball 2.2 stemmer. *)
    | Portuguese  (* Portuguese Snowball 2.2 stemmer. *)
    | Romanian    (* Romanian Snowball 2.2 stemmer. *)
    | Russian     (* Russian Snowball 2.2 stemmer. *)
    | Serbian     (* Serbian Snowball 2.2 stemmer. *)
    | Spanish     (* Spanish Snowball 2.2 stemmer. *)
    | Swedish     (* Swedish Snowball 2.2 stemmer. *)
    | Tamil       (* Tamil Snowball 2.2 stemmer. *)
    | Turkish     (* Turkish Snowball 2.2 stemmer. *)
    | Yiddish     (* Yiddish Snowball 2.2 stemmer. *)
    | Porter1     (* Classical Porter (1980) Snowball stemmer for English. *)
    | Lancaster   (* Paice/Husk (1990) iterative Lancaster stemmer for English. *)
    | Lovins      (* Lovins (1968) longest-match stemmer for English. *)

  (* `fromBcp47 tag` maps a BCP 47 or ISO 639 language tag to its Snowball stemmer, if supported.

     Example: `Stemmer.fromBcp47 "en-US" = SOME Stemmer.English andalso Stemmer.fromBcp47 "zz" = NONE` *)
  val fromBcp47 : string -> language option

  (* All 33 supported stemming algorithms in canonical declaration order.

     Example: `List.length Stemmer.allLanguages = 33` *)
  val allLanguages : language list

  (* `stem lang word` applies stemming algorithm `lang` to UTF-8 word `word`.

     Example: `Stemmer.stem Stemmer.English "generously" = "generous"` *)
  val stem : language -> string -> string

  (* `stemWords lang words` stems every word in `words` using algorithm `lang`.

     Example: `Stemmer.stemWords Stemmer.English ["running", "flies"] = ["run", "fli"]` *)
  val stemWords : language -> string list -> string list
end
