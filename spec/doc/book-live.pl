#!/usr/bin/perl
# spec/doc/book-live.pl FILE.tex > FILE.live.tex -- the 1997 branch of a
# chapter of the book's sources: the 1990 branches of \replacement,
# \adhocreplacementl, \adhocreplacementtexl, the arguments of \deletion,
# \adhocdeletion, \note and \ignore, and the % comments are blanked to
# spaces, so that every line number of the output is the source's.  The
# counters are all 1 in mac.tex (mac.tex:928-982; marginalnote is 0 and
# only marks the margin), which is what the printed book is.  This is the
# filter that produced the line numbers of structure.txt and that the
# backend's prose switch (README.md, --book-prose) must reimplement to pull
# a comment paragraph by line: the sources stay where they are, under their
# licence, and nothing of them is copied here.
use strict; use warnings;
local $/; my $s = <>; my @c = split //, $s; my $n = @c;
my @out = @c;
sub blank { my ($a,$b) = @_; for my $i ($a..$b-1) { $out[$i] = ' ' unless $c[$i] eq "\n"; } }
# find the brace group starting at position i (c[i] must be '{'); return index after the matching '}'
sub group { my ($i) = @_; my $d = 0; my $j = $i;
  while ($j < $n) { my $ch = $c[$j];
    if ($ch eq '\\') { $j += 2; next; }
    if ($ch eq '%') { $j++ while $j < $n && $c[$j] ne "\n"; next; }
    if ($ch eq '{') { $d++; } elsif ($ch eq '}') { $d--; if ($d == 0) { return $j+1; } }
    $j++; }
  return $n; }
sub skipws { my ($i) = @_; $i++ while $i < $n && $c[$i] =~ /\s/; return $i; }
# macro name -> (number of args, index of the live arg or -1 for none)
my %m = ( 'replacement' => [3,2], 'adhocreplacementl' => [4,3], 'adhocreplacementtexl' => [4,3],
          'insertion' => [2,1], 'adhocinsertion' => [3,2], 'deletion' => [2,-1], 'adhocdeletion' => [3,-1],
          'note' => [2,-1], 'ignore' => [1,-1] );
sub walk { my ($a,$b) = @_; my $i = $a;
  while ($i < $b) { my $ch = $c[$i];
    if ($ch eq '%') { my $j = $i; $j++ while $j < $b && $c[$j] ne "\n"; blank($i,$j); $i = $j; next; }
    if ($ch eq '\\') {
      my $j = $i+1; my $name = ''; while ($j < $b && $c[$j] =~ /[A-Za-z]/) { $name .= $c[$j]; $j++; }
      if ($name ne '' && exists $m{$name} && $c[skipws($j)] eq '{') {
        my ($k,$live) = @{$m{$name}}; my @g; my $p = skipws($j);
        for my $t (0..$k-1) { $p = skipws($p); last unless $p < $n && $c[$p] eq '{'; my $q = group($p); push @g, [$p,$q]; $p = $q; }
        if (@g == $k) { blank($i,$g[0][0]);
          for my $t (0..$k-1) { my ($p0,$q0) = @{$g[$t]};
            if ($t == $live) { $out[$p0] = ' '; $out[$q0-1] = ' '; walk($p0+1,$q0-1); } else { blank($p0,$q0); } }
          $i = $g[$k-1][1]; next; }
      }
      $i = $j > $i+1 ? $j : $i+2; next; }
    $i++; }
}
walk(0,$n); print join('', @out);
