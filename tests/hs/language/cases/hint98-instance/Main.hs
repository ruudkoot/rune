module Main (main) where
class C a where c :: a -> Int
instance C [Int] where c = length
main :: IO ()
main = print (c [1 :: Int])
