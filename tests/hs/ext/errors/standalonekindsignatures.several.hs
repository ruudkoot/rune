-- StandaloneKindSignatures: a kind signature names one type; several, `T1,
-- T2 :: k`, are refused. GHC 9.4.7 refuses them too: its standalone kind
-- signatures do not support multiple names.
module Main (main) where

type Pair, Both :: * -> * -> *
data Pair a b = Pair a b
newtype Both a b = Both (a, b)

main :: IO ()
main = return ()
