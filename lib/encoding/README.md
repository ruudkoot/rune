# Text encodings

<!-- Area: Text and terminals -->

Streaming and whole-buffer character encodings over `lib/unicode`:
UTF-8, UTF-16 (with RFC 2781 BOM sniffing or explicit endianness),
UTF-32, US-ASCII, ISO-8859-1 through ISO-8859-16, Windows code pages,
MacRoman / Macintosh, CP437, and WHATWG legacy CJK encodings (`GBK`,
`gb18030`, `Big5`, `Shift_JIS`, `EUC-JP`, `ISO-2022-JP`, `EUC-KR`)
sharing one internal table and codec core (`Encoding` and compatibility
facade `WhatwgEncoding`), with Byte Order Mark detection (`sniffBom`,
`bomBytes`, `decodeWithBom`), IANA charset lookup (`fromName`), and
WHATWG label resolution (`fromWhatwgLabel`).
