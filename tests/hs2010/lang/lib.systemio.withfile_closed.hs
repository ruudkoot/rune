-- rows: lib.systemio.readfile lib.systemio.writefile lib.systemio.appendfile lib.systemio.htell lib.systemio.inst.functorio lib.systemio.inst.monadio lib.systemio.inst.eqiomode lib.systemio.inst.ordiomode lib.systemio.inst.enumiomode lib.systemio.inst.ixiomode lib.systemio.inst.readiomode lib.systemio.inst.showiomode lib.systemio.inst.eqseekmode lib.systemio.inst.ordseekmode lib.systemio.inst.enumseekmode lib.systemio.inst.ixseekmode lib.systemio.inst.readseekmode lib.systemio.inst.showseekmode lib.systemio.inst.eqbuffermode lib.systemio.inst.ordbuffermode lib.systemio.inst.readbuffermode lib.systemio.inst.showbuffermode
-- Report 2010 41: withFile passes the handle openFile gives to its action and closes it on the way out, whether the
-- action ends or raises an error (a handle open for writing would refuse another); writeFile, appendFile and
-- readFile; hTell is the number of bytes from the file's beginning; IOMode, SeekMode and BufferMode have the
-- instances 41 lists, with the derived meaning in the order the constructors are declared; IO's Functor and Monad.
module Main (main) where

import System.IO
import System.IO.Error
import Data.Ix (range, index, inRange)

main :: IO ()
main = do
  h <- withFile "w.txt" WriteMode (\h -> hPutStr h "abc" >> return h)
  closed <- hIsClosed h
  s <- readFile "w.txt"
  print (closed, s)
  r <- try (withFile "w.txt" AppendMode (\h' -> hPutStr h' "d" >> ioError (userError "inside") >> return ()))
  again <- try (openFile "w.txt" AppendMode >>= hClose)
  s' <- readFile "w.txt"
  print (either ioeGetErrorString (const "none") r, either (const "refused") (const "opened") again, s')
  writeFile "f.txt" "one\n"
  appendFile "f.txt" "two\n"
  appendFile "g.txt" "made\n"
  f <- readFile "f.txt"
  g <- readFile "g.txt"
  print (f, g)
  writeFile "f.txt" "three"
  f' <- readFile "f.txt"
  print f'
  t <- openFile "t.txt" WriteMode
  p0 <- hTell t
  hPutStr t "hello, \8364"
  p1 <- hTell t
  hClose t
  u <- openFile "t.txt" ReadMode
  _ <- hGetChar u >> hGetChar u
  p2 <- hTell u
  hSeek u AbsoluteSeek 4
  p3 <- hTell u
  hSeek u SeekFromEnd 0
  p4 <- hTell u
  hClose u
  print (p0, p1, p2, p3, p4)
  print ([ReadMode ..], ReadMode < AppendMode, succ WriteMode, fromEnum ReadWriteMode, toEnum 1 :: IOMode)
  print (range (WriteMode, ReadWriteMode), index (ReadMode, ReadWriteMode) AppendMode, inRange (ReadMode, WriteMode) AppendMode)
  print (read "AppendMode" :: IOMode, show ReadWriteMode, ReadMode == ReadMode, compare ReadWriteMode WriteMode)
  print ([AbsoluteSeek ..], SeekFromEnd > RelativeSeek, pred SeekFromEnd, fromEnum AbsoluteSeek, toEnum 2 :: SeekMode)
  print (range (AbsoluteSeek, RelativeSeek), index (AbsoluteSeek, SeekFromEnd) SeekFromEnd, inRange (RelativeSeek, SeekFromEnd) AbsoluteSeek)
  print (read " RelativeSeek " :: SeekMode, show SeekFromEnd, AbsoluteSeek /= RelativeSeek, max AbsoluteSeek SeekFromEnd)
  let modes = [BlockBuffering (Just 2), NoBuffering, BlockBuffering Nothing, LineBuffering, BlockBuffering (Just 1)]
  print (maximum modes, minimum modes, LineBuffering < BlockBuffering Nothing, BlockBuffering Nothing < BlockBuffering (Just 0))
  print (NoBuffering == NoBuffering, BlockBuffering (Just 1) == BlockBuffering Nothing, show (BlockBuffering (Just (-3))))
  print (read "BlockBuffering (Just 512)" :: BufferMode, read "[NoBuffering,LineBuffering]" :: [BufferMode], showsPrec 11 (BlockBuffering Nothing) "")
  n <- fmap length (return "four")
  m <- return 3 >>= \x -> return (x * n) >>= \y -> return y
  k <- return () >> return 'k'
  failed <- try (fail "monadic" :: IO ())
  print (n, m, k, either isUserError (const False) failed, either ioeGetErrorString (const "") failed)
