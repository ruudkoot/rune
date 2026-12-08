module Main (main) where
f :: Eq [a] => a -> Bool
f _ = True
main :: IO ()
main = print (f (1 :: Int))
