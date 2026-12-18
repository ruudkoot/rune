(* Constant-memory frame-by-frame streaming FLAC reader (with `SEEKTABLE`
   sample-accurate seeking) and streaming FLAC writer with in-place
   `STREAMINFO` + MD5 backpatching (docs/plans/lib/flac.md, M6).

   Area: Audio and MIDI

   See also: `FLAC`, `AUDIO` *)
signature FLAC_STREAM =
sig
  (* Streaming Native FLAC file reader. *)
  type reader

  (* Streaming Native FLAC file writer supporting incremental block writes. *)
  type writer

  (* `openReader limits path` opens a Native FLAC file, parses its metadata headers without decoding audio frames, and returns a streaming `reader`. *)
  val openReader : Flac.limits -> string -> reader

  (* `readerHeader r` returns the `Flac.header_info` parsed when `r` was opened. *)
  val readerHeader : reader -> Flac.header_info

  (* `readerMetadata r` returns the `Flac.metadata` parsed when `r` was opened. *)
  val readerMetadata : reader -> Flac.metadata

  (* `currentSample r` returns the 0-based sample index of the next frame to be read. *)
  val currentSample : reader -> IntInf.int

  (* `readFrame r` decodes and returns the next FLAC frame as `SOME clip`, or `NONE` at end-of-stream. *)
  val readFrame : reader -> Audio.t option

  (* `seekToSample (r, targetSample)` seeks `r` to `targetSample` using `SEEKTABLE` and frame sync.

     Trims cleanly so the next `readFrame` begins at exact sample `targetSample`. *)
  val seekToSample : reader * IntInf.int -> unit

  (* `closeReader r` closes the underlying binary file handle (idempotent). *)
  val closeReader : reader -> unit

  (* `foldFrames limits path f init` folds `f (frameClip, acc)` over every frame of `path` in O(1) memory and always closes the file. *)
  val foldFrames : Flac.limits -> string -> (Audio.t * 'a -> 'a) -> 'a -> 'a

  (* `openWriter spec` opens `path` for constant-memory streaming Native FLAC encoding. *)
  val openWriter : {
    path : string,
    sampleRate : int,
    format : Audio.sample_format,
    layout : Audio.channel_layout,
    level : int,
    blockSize : int option,
    metadata : Flac.metadata
  } -> writer

  (* `writeFrames (w, clip)` encodes and streams frames from `clip` into `w`, updating the running RFC 1321 MD5 digest. *)
  val writeFrames : writer * Audio.t -> unit

  (* `samplesWritten w` returns the total sample frames written to `w` so far. *)
  val samplesWritten : writer -> IntInf.int

  (* `closeWriter w` flushes any buffered partial block, backpatches `STREAMINFO` (totalSamples, min/maxFrameSize, MD5) in-place, and closes `w`. *)
  val closeWriter : writer -> unit
end
