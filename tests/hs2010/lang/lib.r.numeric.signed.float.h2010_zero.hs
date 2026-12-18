-- rows: lib.r.numeric.showefloat.h2010 lib.r.numeric.showffloat.h2010 lib.r.numeric.digs.nothing.h2010 lib.r.numeric.digs.just.h2010
-- Report 2010 38.1: 0 and -0, Double and Float, in each of the three formats with no precision and with 0, 1 and 2
-- digits, showFloat, show and showsPrec, and read of what they show. rhc's Numeric of 2010 takes base 4.3's
-- floatToDigits of 0, ([0],0) (lib.r.numeric.floattodigits.n.h2010_zero), and with it base's two cases of 0 in the
-- exponent format (provenance.tsv, readings.md R163), so 0 shows as it did with 98's ([],0): 0.0e0, and with Just d
-- 0. and max d 1 zeros, e0 (lib.r.numeric.digs.just.h2010_ties); the fixed and general formats need no case of it.
-- -0 shows its sign; showGFloat and showFloat show 0 in decimal notation, as 98's code, base and GHC do. The expected
-- output is GHC 9.4.7's under the 2010 shim, whose Numeric is 98's code (GHC over its own base shows showEFloat
-- (Just 0) of 0 as 0e0, base 4.17's, which shows no point there).
module Main (main) where

import Numeric (showEFloat, showFFloat, showGFloat, showFloat)

decs :: [Maybe Int]
decs = [Nothing, Just 0, Just 1, Just 2]

formats :: (RealFloat a, Show a) => a -> [String]
formats x =
  [unwords [f d x "" | d <- decs] | f <- [showEFloat, showFFloat, showGFloat]]
  ++ [unwords [showFloat x "", show x, showsPrec 6 x ""]]

back :: (Read a, Show a, RealFloat a) => a -> [(a, Bool)]
back x = [(y, isNegativeZero y) | s <- shown, let y = read s]
  where shown = [show x, showFloat x "", showEFloat Nothing x "", showEFloat (Just 2) x "", showFFloat (Just 1) x ""]

main :: IO ()
main = do
  let d0 = 0 :: Double
      dn = -0.0 :: Double
      f0 = 0 :: Float
      fn = -0.0 :: Float
  print (isNegativeZero d0, isNegativeZero dn, isNegativeZero f0, isNegativeZero fn)
  mapM_ putStrLn (formats d0 ++ formats dn ++ formats f0 ++ formats fn)
  print (showsPrec 7 d0 "", showsPrec 11 d0 "", Just d0, Just f0)
  print ([d0, dn], [f0, fn], (dn, fn))
  print (back d0, back dn)
  print (back f0, back fn)
  print (read (show [d0, dn]) :: [Double], read (show (fn, f0)) :: (Float, Float))
