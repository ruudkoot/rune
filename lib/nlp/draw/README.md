# NLP and Speech Drawing

<!-- Area: Machine learning, NLP, and vision -->

Pure Standard ML '97 linguistic and speech visualization over `lib/draw`,
`lib/viz`, `lib/nlp`, and `lib/nlp/speech`, emitting vector scenes and panels.

Produces scalable vector scenes (`Draw.scene`), raster images (`Image.t`), and
composable `VizFigure.panel` layouts (exportable to SVG via `SvgDraw`).

Provides `NlpVizTheme` for curated light, dark, monochrome, and colorblind-safe
palettes over UPOS tags, NER labels, subword bands, and spectrogram colormaps;
`NlpVizParse` for `displaCy`-style curved dependency arc diagrams and
hierarchical constituency trees; `NlpVizText` for color-coded NER/POS and
subword highlight strips, BPE merge dendrograms, and confusion matrix heatmaps;
and `NlpVizSpeech` for synchronized multi-tier speech displays combining
waveforms, log-Mel spectrograms, YIN F0 contours, VAD intervals, and Praat-style
word and phoneme alignment tiers.
