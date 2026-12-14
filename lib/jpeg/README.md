# JPEG Codec

<!-- Area: Graphics -->

Pure-SML ITU-T T.81 JPEG, JFIF 1.02, Exif `APP1`, multi-chunk ICC `APP2`, and
Adobe `APP14` raster image codec.

`Jpeg` provides O(1) non-decoding header inspection (`inspectHeader`), bounded
decoding (`decode`, `decodeWith`, `decodeDocument`), and encoding (`encode`,
`encodeWith`) over `Image.t`, `Exif.t`, and `Icc.profile`. It implements
Huffman Baseline DCT (`SOF0`), Extended Sequential DCT (`SOF1`, both 8-bit and
12-bit into `Gray16`/`Rgb16`), Progressive DCT (`SOF2` spectral selection and
successive approximation for both decoding and encoding), and Lossless Spatial
DPCM (`SOF3`, predictors 1..7 and 2..16-bit precision); `DRI`/`RST0..7` restart
intervals and `DNL`; 13-bit fixed-point Loeffler-Ligtenberg-Moschytz (`FastIntLlm`)
and IEEE-754 double-precision (`FloatReference`) 8x8 FDCT/IDCT; separable
`[3/4, 1/4]` triangle (`FancyTriangle`) and `BoxNearest` chroma upsampling;
multi-chunk `APP2` ICC profiles exceeding 64 KiB; Adobe `APP14` `RGB`, `YCbCr`,
inverted `CMYK`, and inverted `YCCK`; and 2-pass ITU-T T.81 Annex K.2 16-bit
length-limited optimal Huffman coding.
