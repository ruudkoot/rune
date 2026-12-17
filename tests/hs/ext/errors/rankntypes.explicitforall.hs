-- With ExplicitForAll and without RankNTypes, `forall` begins a
-- signature's type only: one inside it is a type of higher rank, which
-- RankNTypes reads (D11's hint). GHC 9.4.7 refuses it too.
module Main (main) where

both :: (forall a. a -> a) -> (Int, Bool)
both f = (f 1, f True)

main :: IO ()
main = print (both id)
