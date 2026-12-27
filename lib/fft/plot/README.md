# Spectral, time-frequency, and wavelet plots

<!-- Area: Numerical computing and statistics -->

Publication-ready spectral, harmonic, time-frequency, and wavelet
visualizations built over `lib/fft`, `lib/plot`, `lib/viz`, `lib/draw`,
`lib/font`, `lib/image`, `lib/geom2d`, and `lib/color`, providing
`FftPlotTheme` domain presets (`publication`, `dark`, `scientific`, `audio`)
and `FftPlot` figures (`Plot.figure`, unified with `VizFigure.t`).

`FftPlot` covers power spectral density curves with chi-square confidence
bands and peak markers (`psdPlot`), dual-panel Bode magnitude, unwrapped phase,
and optional group delay plots (`bodePlot`), magnitude-squared coherence plots
with threshold lines (`coherencePlot`), rasterized STFT/CQT/Mel spectrograms
with dB colorbars (`spectrogramPlot`), CWT scalograms with Torrence-Compo
Cone-of-Influence overlays (`scalogramPlot`), stacked DWT detail and
approximation subband waterfalls (`waveletSubbandsPlot`), dual-panel window
time-envelope and dB sidelobe response comparisons (`windowResponsePlot`), and
2-D shifted log-magnitude FFT heatmaps (`spectrum2dPlot`).

`lib/fft/plot` is 100% pure Standard ML '97 with zero C FFI (`no _prim`), and
is `RuneOnly` per `docs/plans/lib/fft.md` (`D2`, `D9`).
