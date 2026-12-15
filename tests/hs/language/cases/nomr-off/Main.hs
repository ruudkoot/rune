module Main where
-- X2's example: under the restriction big is one type, Int by f's use
big = 2^64
f :: Int -> Int
f x = x
main :: IO ()
main = print (f big, big)
