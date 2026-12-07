-- rows: lib.datamaybe.data.maybe lib.datamaybe.inst.eqaeqgteqmaybea lib.datamaybe.inst.functormaybe lib.datamaybe.inst.monadmaybe lib.datamaybe.inst.monadplusmaybe lib.datamaybe.inst.ordaeqgtordmaybea lib.datamaybe.inst.readaeqgtreadmaybea lib.datamaybe.inst.showaeqgtshowmaybea N11
-- Report 2010 21: Data.Maybe exports Maybe, its constructors and its instances, and maybe, with the meaning its
-- prose gives, taken through `D.` so that they are Data.Maybe's exports; and maybe, which 21.1's code defines again
-- beside the Prelude's, is one entity with it (N11: rhc's Data.Maybe exports the Prelude's), so that importing both
-- leaves it unambiguous.
module Main (main) where

import qualified Data.Maybe as D
import Control.Monad (mplus, mzero)
import Data.Maybe (maybe)

main :: IO ()
main = do
  let j = D.Just 3 :: D.Maybe Int
      n = D.Nothing :: D.Maybe Int
  print (D.maybe 0 (+ 1) j, D.maybe 0 (+ 1) n, j == D.Just 3, j /= n, compare n j, max j (D.Just 4))
  print (fmap (* 2) j, fmap (* 2) n, j >>= \x -> if x > 2 then D.Just (x * 10) else D.Nothing, n >> j, return 'r' :: D.Maybe Char)
  print (n `mplus` j, j `mplus` D.Just 9, mzero :: D.Maybe Int)
  print (read "Just (-5)" :: D.Maybe Int, read " Nothing" :: D.Maybe Bool, show (D.Just (D.Just (-1 :: Int))))
  print (maybe 0 (* 2) (D.Just (21 :: Int)), D.maybe "none" show (D.Nothing :: D.Maybe Int))
