module Main (main) where
type S = Maybe Int
class C a where c :: a -> Int
instance C S where c _ = 1
main :: IO ()
main = print (c (Just (1 :: Int)))
