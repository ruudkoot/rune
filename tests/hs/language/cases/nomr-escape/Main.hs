module Main where
-- k is restricted, its type one variable, which f's signature would make its own
k = 1
f :: Num a => a -> a
f x = x + k
main :: IO ()
main = print (f 2 :: Int, f 2.5 :: Double)
