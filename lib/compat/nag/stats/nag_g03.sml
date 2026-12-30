(* NAG Mark 31.1 Chapter G03 compatibility facade.

   Implements: NAG_G03 *)
structure NagG03 :> NAG_G03 =
struct
  val g03aa = StatsMultivar.pca
  val nag_mv_prin_comp = g03aa

  val g03ac = StatsMultivar.manova
  val nag_mv_manova = g03ac

  val g03ad = StatsMultivar.cca
  val nag_mv_canon_corr = g03ad

  val g03ba = StatsMultivar.rotateLoadings
  val nag_mv_orthog_rot = g03ba

  val g03bc = StatsMultivar.procrustes
  val nag_mv_proc_rot = g03bc

  val g03ca = StatsMultivar.factorAnalysis
  val nag_mv_factor = g03ca

  val g03da = StatsDiscrim.fitLda
  val nag_mv_discrim_lda = g03da

  val g03db = StatsDiscrim.fitQda
  val nag_mv_discrim_qda = g03db

  val g03dc = StatsMultivar.hotellingT2
  val nag_mv_discrim_hotelling_t2 = g03dc

  val g03dd = StatsMultivar.boxM
  val nag_mv_box_m = g03dd

  val g03ea = StatsMultivar.correspondenceAnalysis
  val nag_mv_corresp = g03ea

  val g03eb = StatsMultivar.multipleCorrespondenceAnalysis
  val nag_mv_mca = g03eb

  val g03ec = StatsMultivar.hierarchicalCluster
  val nag_mv_hierar_cluster_analysis = g03ec

  val g03ef = StatsMultivar.kmeans
  val nag_mv_kmeans_cluster_analysis = g03ef

  val g03eg = StatsCluster.fitGmm
  val nag_mv_gmm_cluster = g03eg

  val g03fa = StatsMultivar.mdsClassical
  val nag_mv_mds = g03fa
end
