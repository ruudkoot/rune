-- The classic, in Haskell 98. Run it on rhc's interpreter, or compile and run:
--   bin/rhc examples/hello.hs
--   bin/rhc examples/hello.hs -o hello.rbc && bin/runevm hello.rbc
main :: IO ()
main = putStrLn "Hello, world!"
