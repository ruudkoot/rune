module Main (main) where
class Container (f :: * -> *) where
  empty :: f a
main :: IO ()
main = return ()
