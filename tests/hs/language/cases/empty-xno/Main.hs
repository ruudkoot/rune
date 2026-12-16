-- Empty data declarations (Haskell 2010's 4.2.1): a type with no constructors,
-- through the checker, Core, Mid and the VM. The last line is a bottom.
module Main where

data Void
data Phantom a
newtype Wrap = Wrap Void

absurd :: Void -> a
absurd v = v `seq` error "absurd: a value of Void"

count :: Phantom a -> Int
count _ = 1

unwrap :: Wrap -> Void
unwrap (Wrap v) = v

pick :: Either Void Int -> Int
pick (Left v) = absurd v
pick (Right n) = n

main :: IO ()
main = do
  print (count (undefined :: Phantom Bool))
  print (length ([] :: [Void]), length [undefined :: Void, undefined])
  putStrLn (case (undefined :: Void) of _ -> "a wildcard forces nothing")
  print (pick (Right 3))
  print (absurd (unwrap (Wrap undefined)) :: Int)
