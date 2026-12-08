-- -XOverloadedStrings in Haskell 98's mode: -X turns a feature on in every
-- edition (M19's rule), and Haskell 98's library has no Data.String, whose
-- IsString the literals would be of
module Main (main) where
main :: IO ()
main = print "hello"
