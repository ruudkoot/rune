-- Report 2010 11, condition 6: "If the data declaration has no constructors (i.e. when n = 0), then no classes are
-- derivable (i.e. m = 0)": `data Void deriving Show` is refused.
module Main (main) where

data Void deriving Show

main :: IO ()
main = return ()
