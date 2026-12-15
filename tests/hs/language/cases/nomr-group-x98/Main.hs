module Main where
-- in Haskell 98 a signature cuts no dependency: f and k are one group, which k restricts,
-- so f's signature may have no context (4.5.5, Rule 1)
f :: Num a => a -> a
f x = const x k
k = f 1
main :: IO ()
main = print (f 2 :: Int, f 2.5 :: Double, k :: Integer)
