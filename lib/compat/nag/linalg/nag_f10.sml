(* NAG Mark 31.1 Chapter F10 compatibility facade.

   Implements: NAG_F10 *)
structure NagF10 :> NAG_F10 =
struct
  type sketch_kind = RandLinAlg.sketch_kind

  val f10ca = RandLinAlg.rsvd
  val nag_rand_svd = RandLinAlg.rsvd
  val f10da = RandLinAlg.dctProjection
  val nag_rand_dct_proj = RandLinAlg.dctProjection
  val f10cb = RandLinAlg.randQb
  val nag_rand_qb = RandLinAlg.randQb
  val f10cc = RandLinAlg.nystrom
  val nag_rand_nystrom = RandLinAlg.nystrom
end
