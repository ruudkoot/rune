-- NumDecimals: GHC's rule (GHC/Rename/Pat.hs, generalizeOverLitVal): a
-- floating literal is an integer literal where its value is an integer and
-- its exponent, less the digits after its point, is -100 to 100, so
-- `1.5e3` is an Int, an argument of replicate and a pattern; `1e-2` and
-- `1e101` stay Fractional.
-- GHC 9.4.7 prints the same.
module Main (main) where

n :: Int
n = 1.5e3

big :: Integer
big = 1e100

main :: IO ()
main = do
  print (n, replicate 3e0 'x', take 2 [1e0 .. 5e0 :: Int])
  print (big == 10 ^ 100, 1e-2 :: Double, 2.50e1 :: Int, 1e101 :: Double)
  print (case 2e0 :: Int of { 2e0 -> "two"; _ -> "other" })
