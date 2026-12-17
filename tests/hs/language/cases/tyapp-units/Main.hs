{-# LANGUAGE Haskell2010, TypeApplications #-}
module Main (main) where
import Order

main :: IO ()
main = do
  print (pick @Bool @Int 1 True)
  print (retag @Char @Int @Bool (Tagged 2))
  print (Tagged @Bool @Int 3)
  print (def @Bool)
  print (defs @Bool @Integer 2)
