-- The 2010 library's eighteen modules compiled (the haskell2010 roadmap's M12, M13 and M14, M22's Data.String and
-- M19's Data.Kind): each imported and a name of each used, so that rhc checks, desugars and compiles every module's
-- code, and its exports are read (hs2010/library/compile, hs2010/library/exports).
module Main (main) where
import Control.Monad
import Data.Array
import Data.Bits
import Data.Char
import Data.Complex
import Data.Int
import Data.Ix
import Data.Kind
import Data.List
import Data.Maybe
import Data.Ratio
import Data.String
import Data.Word
import Numeric
import System.Environment
import System.Exit
import System.IO
import System.IO.Error
main :: IO ()
main = do
  print (subsequences "abc", permutations "ab", foldl' (+) 0 [1..10 :: Int])
  print (listArray (0, 2) "xyz" ! (1 :: Int), range (UppercaseLetter, TitlecaseLetter))
  print (showHex (255 :: Int) "", fst (head (readHex "ff" :: [(Integer, String)])), 3 % (9 :: Integer))
  print (magnitude (3 :+ 4 :: Complex Double), mapMaybe (\x -> if x > 1 then Just x else Nothing) [1, 2, 3 :: Int])
  print (shiftL (1 :: Int8) 7, complement (0 :: Word16), testBit (5 :: Word) 2, (maxBound :: Int64) .&. 255)
  r <- try (ioError (userError "boom"))
  print (either (\e -> isUserError e) (const False) (r :: Either IOError ()))
  args <- getArgs
  hPutStrLn stderr ("args " ++ show args)
  withFile "/dev/null" WriteMode (\h -> hPutStr h "x")
  forM_ [1, 2 :: Int] print
  putStrLn (fromString "fromString")
  print (length ([] :: [Type]))
  hSetBuffering stdout LineBuffering
  t <- hTell stdin `catch` (\_ -> return (-1))
  when (t < -1) exitFailure
  exitWith (ExitFailure 3)
