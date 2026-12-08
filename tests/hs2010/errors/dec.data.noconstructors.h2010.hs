-- Report 2010 4.2.1: `data [context =>] simpletype [= constrs] [deriving]`, constrs n >= 1 where `=` is written:
-- `data T =` with no constructor after it is refused (`data T` alone is a type with none).
module Main (main) where

data T =

main :: IO ()
main = return ()
