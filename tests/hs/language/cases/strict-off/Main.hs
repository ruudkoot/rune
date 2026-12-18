-- X1's probe (results/E6/X1-probes/strict.hs) without Strict: g never
-- evaluates its argument (1)
module Main where
g :: Int -> Int
g x = 1
main :: IO ()
main = print (g undefined)
