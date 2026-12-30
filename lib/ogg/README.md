# RFC 3533 Ogg Container and Vorbis Comment Metadata

<!-- Area: Audio and MIDI -->

Pure Standard ML '97 implementation of **IETF RFC 3533 Ogg** page and logical
bitstream packet framing (`OggS`, 64-bit granule position, segment lacing,
unreflected Ogg CRC-32 `0x04C11DB7`, and capture-pattern resynchronization)
together with the shared **Vorbis Comment** UTF-8 tag codec used identically by
FLAC (`VORBIS_COMMENT`), Ogg FLAC, and future Ogg Vorbis / Ogg Opus codecs.

## Modules

- `Ogg` (`OGG`) — Ogg page parser/encoder, multi-page packet reassembly & segmentation, and Vorbis Comment codec.
