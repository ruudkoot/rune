-- DeriveFunctor: the derived instance's context is Functor of what applies to the last parameter,
-- `instance Functor f => Functor (Ap f)`; GHC 9.4.7 prints the same.
module Main (main) where

newtype Ap f a = Ap (f a)

data Two f a = Two (Ap f a) (f [a]) deriving (Functor)

instance Functor f => Functor (Ap f) where
  fmap g (Ap x) = Ap (fmap g x)

out :: Two Maybe a -> (Maybe a, Maybe [a])
out (Two (Ap x) y) = (x, y)

main :: IO ()
main = print (out (fmap succ (Two (Ap (Just 'a')) (Just "bc"))))
