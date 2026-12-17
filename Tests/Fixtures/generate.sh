#!/bin/sh
# Optional local tooling. No input files, camera access or network required.
set -eu
cd "$(dirname "$0")"
command -v ffmpeg >/dev/null || { echo "FFmpeg with libx264 required" >&2; exit 1; }
# The target is 144 px wide. x=288 centers it and x=720 hides it.
ffmpeg -nostdin -v error -n \
  -f lavfi -i 'color=c=0x172737:s=720x960:r=30:d=12' \
  -f lavfi -i 'color=c=0xffbf47:s=144x144:r=30:d=12' \
  -filter_complex "
    [0:v]drawgrid=w=120:h=120:t=2:c=white@0.12[bg];
    [1:v]drawbox=x=12:y=12:w=120:h=120:c=0x253147:t=6,
      drawbox=x=32:y=32:w=28:h=28:c=white:t=fill[target];
    [bg][target]overlay=x='if(lt(t,3),540-84*t,
      if(lt(t,5),288,if(lt(t,6),288+432*(t-5),
      if(lt(t,8),720,max(288,720-432*(t-8))))))':y=408
  " -c:v libx264 -pix_fmt yuv420p -crf 16 -movflags +faststart guidance.mp4
