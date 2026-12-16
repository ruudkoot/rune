-- Without DuplicateRecordFields a module's fields of one name are two
-- definitions of it (2010's 4.2.1), with D11's hint. GHC 9.4.7 refuses it
-- too.
module Main (main) where

data Person = Person { name :: String }
data Pet = Pet { name :: String }

main :: IO ()
main = putStrLn "unreached"
