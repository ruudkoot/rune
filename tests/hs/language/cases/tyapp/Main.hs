{-# LANGUAGE Haskell2010, TypeApplications, ScopedTypeVariables #-}
-- TypeApplications (M24): a type argument to a variable, a method, a
-- constructor, a field, in the order the signature writes, its context's
-- variables first, a `forall`'s in its order; `@_` leaves one to
-- inference; a scoped variable in a type argument
module Main (main) where

data P a b = P { first :: a, second :: b } deriving Show

swap :: forall b a. (a, b) -> (b, a)
swap (x, y) = (y, x)

conv :: (Integral a, Num b) => a -> b
conv = fromIntegral

sizes :: forall t. Show t => [t] -> [Int]
sizes = map (length . show @t)

main :: IO ()
main = do
  print (read @Int "42")
  print (show @Integer 7)
  print (swap @Bool @Char ('c', True))
  print (conv @Int @Double 3)
  print (conv @_ @Double (4 :: Integer))
  print (Just @Int 5)
  print (P @Char @Bool 'p' False)
  print (first @Int @() (P 6 ()))
  print (maxBound @Int > 0)
  print ((,) @Int @Bool 8 True)
  print ((:) @Char 'h' "i")
  print (sizes [10, 200 :: Int])
