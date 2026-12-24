# Unicode

<!-- Area: Text and terminals -->

UTF-8, read and written strictly, the display width of a code point,
grapheme clusters, word boundaries (`WordBreak`) and sentence boundaries
(`SentenceBreak`) as Unicode Standard Annex #29 defines them, the
normalisation forms NFC, NFD, NFKC and NFKD of Annex #15, the identifiers
of Annex #31 with the profile that Rune takes for Standard ML, the security
mechanisms of Unicode Technical Standard #39, the general category, the
simple case mappings and the white space of a code point, full Unicode case
folding and special casing, the bidirectional algorithm of Annex #9
(`Bidi`), the line breaking algorithm of Annex #14 (`LineBreak`), the
scripts, script extensions, joining types and blocks of Annex #24
(`Script`), and IETF BCP 47 / RFC 5646 language tags (`Bcp47`).

The tables are made from the Unicode Character Database by
`bin/rune-generate unicode`, all of one version. The profile of
`Identifier` leaves out two sets that the script writes down and freezes
at Unicode 18.0.0, so that no later version of Unicode changes which names
are valid; the data of `UnicodeSecurity` change with every version, and
suit warnings rather than rules. The categories, case mappings and white
space of `CodePoint`, and the foldings of `CaseFold`, are those of the
version too.
