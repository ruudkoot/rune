-- Without OrPatterns a pattern in parentheses cannot go on with `;`
-- (3.17.1's apat). GHC 9.4.7 has no OrPatterns, and refuses it as a
-- parse error.
module Main (main) where

data Sweet = Cupcake | Liquorice | Cookie | Raisins

tasty :: Sweet -> Bool
tasty (Cupcake; Cookie) = True
tasty _ = False

main :: IO ()
main = print (tasty Cookie)
