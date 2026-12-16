-- StandaloneKindSignatures with KindSignatures: a parameter's written
-- kind agrees with the signature's, a synonym's right-hand side has the
-- kind left after its parameters, and types of one group, each
-- signed, use each other. GHC 9.4.7 accepts it too.
module Main (main) where

type Rose :: (* -> *) -> * -> *
data Rose (f :: * -> *) a = Rose a (f (Rose f a))

type Forest :: (* -> *) -> * -> *
type Forest f = Rose f

type Tree :: * -> *
data Tree a = Node (Leaf a) (Tree a) | Tip

type Leaf :: * -> *
newtype Leaf a = Leaf a

grove :: Forest [] Int
grove = Rose 1 []

main :: IO ()
main = return ()
