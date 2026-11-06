#!/bin/zsh
# Synthesizes the UI sound set with ffmpeg. Each note: freq, dur(s), gain; sequences are concatenated.
set -e
T=tmp
note() { # $1 out $2 freq $3 dur $4 gain $5 wave(sine|tri|sq)
  local wave="sine=frequency=$2:duration=$3"
  case "$5" in tri) wave="aevalsrc=2/PI*asin(sin(2*PI*$2*t)):d=$3";; sq) wave="aevalsrc=0.4*sgn(sin(2*PI*$2*t)):d=$3";; esac
  ffmpeg -loglevel error -y -f lavfi -i "$wave" -af "afade=t=in:st=0:d=0.005,afade=t=out:st=$(printf "%.3f" $(echo "$3-0.03"|bc -l)):d=0.03,volume=$4" -ar 44100 -ac 1 "$T/$1.wav"
}
seq() { # $1 out, rest: files
  local out=$1; shift; local list=$T/list_$out.txt; : > $list
  for f in "$@"; do echo "file '$f.wav'" >> $list; done
  ffmpeg -loglevel error -y -f concat -safe 0 -i $list -c copy "$T/$out.raw.wav"
}
finish() { # $1 name $2 ext $3 extra filter
  if [ "$2" = "m4a" ]; then ffmpeg -loglevel error -y -i "$T/$1.raw.wav" -af "${3:-anull}" -c:a aac -b:a 96k "$1.m4a"; else ffmpeg -loglevel error -y -i "$T/$1.raw.wav" -af "${3:-anull}" -ar 44100 -ac 1 -sample_fmt s16 "$1.wav"; fi
}
single() { note "$1" "$2" "$3" "$4" "$5"; cp "$T/$1.wav" "$T/$1.raw.wav"; finish "$1" wav "$6"; }
single tap 1400 0.045 0.35 tri
single correct_short 1046 0.09 0.5 tri
single tick 2200 0.03 0.3 sine
single hint 1760 0.09 0.3 sine
single buzz 140 0.3 0.5 sq
single eliminated 110 0.45 0.5 sq "afade=t=out:st=0.2:d=0.25"
note c1 880 0.09 0.5 tri; note c2 1320 0.16 0.5 tri; seq correct c1 c2; finish correct wav
note w1 196 0.12 0.5 sq; note w2 165 0.2 0.5 sq; seq wrong w1 w2; finish wrong wav
note s1 660 0.07 0.45 tri; note s2 880 0.07 0.45 tri; note s3 1100 0.14 0.45 tri; seq streak s1 s2 s3; finish streak wav
note te1 440 0.18 0.5 tri; note te2 330 0.18 0.5 tri; note te3 220 0.3 0.5 tri; seq timer_end te1 te2 te3; finish timer_end wav
single countdown 660 0.12 0.45 tri
single go 990 0.28 0.5 tri
note r1 523 0.08 0.4 tri; note r2 784 0.14 0.4 tri; seq reveal r1 r2; finish reveal wav
note k1 1568 0.06 0.45 tri; note k2 2093 0.12 0.45 tri; seq coin k1 k2; finish coin wav
note n1 1046 0.1 0.4 tri; note n2 1318 0.16 0.4 tri; seq notify n1 n2; finish notify wav
note b1 523 0.12 0.45 tri; note b2 659 0.12 0.45 tri; note b3 784 0.12 0.45 tri; note b4 1046 0.12 0.45 tri; note b5 1318 0.5 0.45 tri; seq badge b1 b2 b3 b4 b5; finish badge m4a "aecho=0.8:0.6:120:0.3"
note p1 523 0.2 0.5 tri; note p2 523 0.12 0.5 tri; note p3 659 0.2 0.5 tri; note p4 784 0.6 0.5 tri; note p5 1046 0.8 0.5 tri; seq podium p1 p2 p3 p4 p5; finish podium m4a "aecho=0.8:0.6:150:0.3"
note m1 659 0.15 0.45 tri; note m2 880 0.15 0.45 tri; note m3 1318 0.6 0.45 tri; seq promote m1 m2 m3; finish promote m4a "aecho=0.8:0.6:120:0.25"
note g1 784 0.1 0.45 tri; note g2 988 0.1 0.45 tri; note g3 1175 0.1 0.45 tri; note g4 1568 0.5 0.45 tri; seq bingo g1 g2 g3 g4; finish bingo m4a "aecho=0.8:0.6:120:0.25"
ls -la *.wav *.m4a
