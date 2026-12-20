(* Constant-memory block-streaming WAVE and EBU Tech 3306 RF64 file reader and
   writer (docs/plans/lib/audio.md, M8).

   Streams arbitrarily large PCM / IEEE Float WAV and RF64 files block-by-block
   in O(blockFrames) memory, reserving a 28-byte `JUNK` header on write and
   promoting it to `RF64` + `ds64` automatically when requested or when the
   payload exceeds 4 GiB.

   Area: Audio and MIDI

   See also: `WAV`, `AUDIO` *)
signature WAV_STREAM =
sig
  (* Streaming WAV/RF64 file reader positioned at the `data` chunk. *)
  type reader

  (* Streaming WAV/RF64 file writer supporting incremental block writes. *)
  type writer

  (* `openReader limits path` opens a WAV/RF64 file, validates its header without loading `data`, and returns a streaming `reader`.

     Raises: `Wav.WavError` on malformed headers, unsupported streaming encodings, or limit violations. *)
  val openReader : Wav.limits -> string -> reader

  (* `readerHeader r` returns the `Wav.header_info` parsed when `r` was opened. *)
  val readerHeader : reader -> Wav.header_info

  (* `framesRemaining r` returns the number of unread sample frames left in `r`. *)
  val framesRemaining : reader -> IntInf.int

  (* `readFrames (r, maxFrames)` reads up to `maxFrames` sample frames from `r` into a compact `Audio.t`.

     Returns `NONE` at end-of-data, if `r` is closed, or if `maxFrames <= 0`. *)
  val readFrames : reader * int -> Audio.t option

  (* `closeReader r` closes the underlying binary file handle (idempotent). *)
  val closeReader : reader -> unit

  (* `foldFrames limits {path, blockFrames} f init` folds `f (block, acc)` over every non-empty block of `path` and always closes the file. *)
  val foldFrames : Wav.limits -> {path : string, blockFrames : int} -> (Audio.t * 'a -> 'a) -> 'a -> 'a

  (* `openWriter spec` opens `path` for streaming linear PCM or IEEE Float WAV/RF64 output.

     Reserves a 28-byte `JUNK` chunk immediately after the `RIFF` header so `closeWriter` can patch either standard `RIFF` or EBU Tech 3306 `RF64` (`ds64`) in-place. *)
  val openWriter : {
    path : string,
    sampleRate : int,
    format : Audio.sample_format,
    layout : Audio.channel_layout,
    rf64 : bool,
    metadata : Wav.metadata
  } -> writer

  (* `writeFrames (w, clip)` appends all frames of `clip` to `w` (converting format/packing automatically if needed).

     Raises: `Wav.WavError` if `clip` has mismatched sample rate or channel count or if `w` is closed. *)
  val writeFrames : writer * Audio.t -> unit

  (* `framesWritten w` returns the total frames written to `w` so far. *)
  val framesWritten : writer -> IntInf.int

  (* `closeWriter w` appends any 2-byte pad byte, backpatches the `RIFF`/`RF64` header sizes in-place, and closes `w`. *)
  val closeWriter : writer -> unit
end
