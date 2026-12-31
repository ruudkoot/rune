-- A loop inside a suspension, `go` in `s`, that reads what the suspension
-- captured, and whose variables take more registers than the code before
-- it does: the value captured is carried by the loop, since the suspension's
-- fields are gone once it is under evaluation (docs/ir.md, Low), and no turn
-- of the loop puts another in its register.
module Main where

data S = S S Double Double Double          -- a stream, which has no end
data P = P Double Double

mk :: Double -> Double -> Int -> S -> P
mk k z n ys =
  let s = k * go 0.0 n ys + z
      go :: Double -> Int -> S -> Double
      go acc i xs
        | i <= 0 = acc
        | otherwise = case xs of
            S zs y u w -> go (acc * 0.5 + y * u - w) (i - 1) zs
  in P k s

from :: Double -> S
from x = S (from (x + 1)) x (x + 0.5) (x * 0.25)

showP :: P -> String
showP (P a b) = show a ++ " " ++ show b

main :: IO ()
main = do
  let ps = [mk (fromIntegral k) (fromIntegral k + 0.5) (k + 2) (from (fromIntegral k)) | k <- [1..5 :: Int]]
  mapM_ (putStrLn . showP) ps
