# WAVE, WAVEFORMATEXTENSIBLE, RF64, and Broadcast Wave Codec

<!-- Area: Audio and MIDI -->

Pure Standard ML '97 audio file codec counterpart to `lib/png`, built over
`lib/riff` and `lib/audio`. Supports standard RIFF `WAVE`, Microsoft
`WAVEFORMATEXTENSIBLE` (speaker masks and non-byte-multiple valid bit depths),
EBU Tech 3306 64-bit `RF64`/`BW64`, linear PCM (8/12/16/20/24/32-bit), IEEE-754
float (32/64-bit), ITU-T G.711 A-Law & u-Law, IMA/DVI ADPCM, Microsoft ADPCM,
EBU Tech 3285 Broadcast Wave (`bext` v0/v1/v2), `LIST/INFO`, `cue `+`LIST/adtl`
markers/regions, `smpl`/`inst` MIDI sampler chunks, `PEAK`, unknown chunk
preservation, surgical metadata updates, and $O(1)$-memory streaming.

## Modules

- `Wav` (`WAV`) — $O(1)$ header inspector, strict/lenient decoder, encoder, full metadata codec, and surgical metadata updater.
- `WavStream` (`WAV_STREAM`) — Constant-memory block-streaming WAV / RF64 file reader and writer with automatic `JUNK`-to-`ds64` 64-bit promotion.
