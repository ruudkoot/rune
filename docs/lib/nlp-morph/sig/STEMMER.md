# signature STEMMER

[NLP Morphology and Spellchecking](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **STEMMER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 5 of 5 entries documented |
| Tests | not listed |
| Source | [lib/nlp/morph/stemmer\_sig.sml](../../../../lib/nlp/morph/stemmer_sig.sml) |

## Synopsis

```sml
signature STEMMER
structure Stemmer :> STEMMER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Stemmer`](../str/Stemmer.md) | Multi-language Snowball 2.2/3.0 stemmers plus Porter1, Lancaster, and Lovins English stemmers (docs/plans/lib/nlp.md, M7). | [lib/nlp/morph/stemmer.sml](../../../../lib/nlp/morph/stemmer.sml) |

Multi-language Snowball 2.2/3.0 stemmers plus Porter1, Lancaster, and Lovins
English stemmers.

## Interface

<pre>
signature STEMMER =
sig
  datatype <a href="#type-language">language</a> =
      <a href="#con-arabic">Arabic</a>
    | <a href="#con-armenian">Armenian</a>
    | <a href="#con-basque">Basque</a>
    | <a href="#con-catalan">Catalan</a>
    | <a href="#con-danish">Danish</a>
    | <a href="#con-dutch">Dutch</a>
    | <a href="#con-english">English</a>
    | <a href="#con-esperanto">Esperanto</a>
    | <a href="#con-estonian">Estonian</a>
    | <a href="#con-finnish">Finnish</a>
    | <a href="#con-french">French</a>
    | <a href="#con-german">German</a>
    | <a href="#con-greek">Greek</a>
    | <a href="#con-hindi">Hindi</a>
    | <a href="#con-hungarian">Hungarian</a>
    | <a href="#con-indonesian">Indonesian</a>
    | <a href="#con-irish">Irish</a>
    | <a href="#con-italian">Italian</a>
    | <a href="#con-lithuanian">Lithuanian</a>
    | <a href="#con-nepali">Nepali</a>
    | <a href="#con-norwegian">Norwegian</a>
    | <a href="#con-portuguese">Portuguese</a>
    | <a href="#con-romanian">Romanian</a>
    | <a href="#con-russian">Russian</a>
    | <a href="#con-serbian">Serbian</a>
    | <a href="#con-spanish">Spanish</a>
    | <a href="#con-swedish">Swedish</a>
    | <a href="#con-tamil">Tamil</a>
    | <a href="#con-turkish">Turkish</a>
    | <a href="#con-yiddish">Yiddish</a>
    | <a href="#con-porter1">Porter1</a>
    | <a href="#con-lancaster">Lancaster</a>
    | <a href="#con-lovins">Lovins</a>
  val <a href="#val-frombcp47">fromBcp47</a> : string -&gt; language option
  val <a href="#val-alllanguages">allLanguages</a> : language list
  val <a href="#val-stem">stem</a> : language -&gt; string -&gt; string
  val <a href="#val-stemwords">stemWords</a> : language -&gt; string list -&gt; string list
end
</pre>

### <a name="type-language"></a>`language`

```sml
datatype language =
    Arabic
  | Armenian
  | Basque
  | Catalan
  | Danish
  | Dutch
  | English
  | Esperanto
  | Estonian
  | Finnish
  | French
  | German
  | Greek
  | Hindi
  | Hungarian
  | Indonesian
  | Irish
  | Italian
  | Lithuanian
  | Nepali
  | Norwegian
  | Portuguese
  | Romanian
  | Russian
  | Serbian
  | Spanish
  | Swedish
  | Tamil
  | Turkish
  | Yiddish
  | Porter1
  | Lancaster
  | Lovins
```

Supported stemming algorithms across 30 Snowball languages and 3 classical English stemmers.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-arabic"></a>`Arabic` |  | Arabic Snowball 2.2 stemmer. |
| <a name="con-armenian"></a>`Armenian` |  | Armenian Snowball 2.2 stemmer. |
| <a name="con-basque"></a>`Basque` |  | Basque Snowball 2.2 stemmer. |
| <a name="con-catalan"></a>`Catalan` |  | Catalan Snowball 2.2 stemmer. |
| <a name="con-danish"></a>`Danish` |  | Danish Snowball 2.2 stemmer. |
| <a name="con-dutch"></a>`Dutch` |  | Dutch Snowball 2.2 stemmer. |
| <a name="con-english"></a>`English` |  | English Porter2 (Snowball 2.2) stemmer. |
| <a name="con-esperanto"></a>`Esperanto` |  | Esperanto Snowball 3.0 stemmer. |
| <a name="con-estonian"></a>`Estonian` |  | Estonian Snowball 3.0 stemmer. |
| <a name="con-finnish"></a>`Finnish` |  | Finnish Snowball 2.2 stemmer. |
| <a name="con-french"></a>`French` |  | French Snowball 2.2 stemmer. |
| <a name="con-german"></a>`German` |  | German Snowball 2.2 stemmer. |
| <a name="con-greek"></a>`Greek` |  | Greek Snowball 2.2 stemmer. |
| <a name="con-hindi"></a>`Hindi` |  | Hindi Snowball 2.2 stemmer. |
| <a name="con-hungarian"></a>`Hungarian` |  | Hungarian Snowball 2.2 stemmer. |
| <a name="con-indonesian"></a>`Indonesian` |  | Indonesian Snowball 2.2 stemmer. |
| <a name="con-irish"></a>`Irish` |  | Irish Snowball 2.2 stemmer. |
| <a name="con-italian"></a>`Italian` |  | Italian Snowball 2.2 stemmer. |
| <a name="con-lithuanian"></a>`Lithuanian` |  | Lithuanian Snowball 2.2 stemmer. |
| <a name="con-nepali"></a>`Nepali` |  | Nepali Snowball 2.2 stemmer. |
| <a name="con-norwegian"></a>`Norwegian` |  | Norwegian Snowball 2.2 stemmer. |
| <a name="con-portuguese"></a>`Portuguese` |  | Portuguese Snowball 2.2 stemmer. |
| <a name="con-romanian"></a>`Romanian` |  | Romanian Snowball 2.2 stemmer. |
| <a name="con-russian"></a>`Russian` |  | Russian Snowball 2.2 stemmer. |
| <a name="con-serbian"></a>`Serbian` |  | Serbian Snowball 2.2 stemmer. |
| <a name="con-spanish"></a>`Spanish` |  | Spanish Snowball 2.2 stemmer. |
| <a name="con-swedish"></a>`Swedish` |  | Swedish Snowball 2.2 stemmer. |
| <a name="con-tamil"></a>`Tamil` |  | Tamil Snowball 2.2 stemmer. |
| <a name="con-turkish"></a>`Turkish` |  | Turkish Snowball 2.2 stemmer. |
| <a name="con-yiddish"></a>`Yiddish` |  | Yiddish Snowball 2.2 stemmer. |
| <a name="con-porter1"></a>`Porter1` |  | Classical Porter (1980) Snowball stemmer for English. |
| <a name="con-lancaster"></a>`Lancaster` |  | Paice/Husk (1990) iterative Lancaster stemmer for English. |
| <a name="con-lovins"></a>`Lovins` |  | Lovins (1968) longest-match stemmer for English. |

### <a name="val-frombcp47"></a>`fromBcp47`

```sml
val fromBcp47 : string -> language option
```

`fromBcp47 tag` maps a BCP 47 or ISO 639 language tag to its Snowball stemmer, if supported.

**Example** `Stemmer.fromBcp47 "en-US" = SOME Stemmer.English andalso Stemmer.fromBcp47 "zz" = NONE`

### <a name="val-alllanguages"></a>`allLanguages`

```sml
val allLanguages : language list
```

All 33 supported stemming algorithms in canonical declaration order.

**Example** `List.length Stemmer.allLanguages = 33`

### <a name="val-stem"></a>`stem`

```sml
val stem : language -> string -> string
```

`stem lang word` applies stemming algorithm `lang` to UTF-8 word `word`.

**Example** `Stemmer.stem Stemmer.English "generously" = "generous"`

### <a name="val-stemwords"></a>`stemWords`

```sml
val stemWords : language -> string list -> string list
```

`stemWords lang words` stems every word in `words` using algorithm `lang`.

**Example** `Stemmer.stemWords Stemmer.English ["running", "flies"] = ["run", "fli"]`

## See also

[`LEMMATIZER`](../sig/LEMMATIZER.md), `NLP_DOC`

---

<sub>Generated by runedoc from lib/nlp/morph/stemmer\_sig.sml; do not edit.</sub>
